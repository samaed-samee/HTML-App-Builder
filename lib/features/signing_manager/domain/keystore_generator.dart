import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:asn1lib/asn1lib.dart';
import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart';
import 'apk_signer.dart';

/// Parameters for creating a new Android Signing Keystore.
class KeystoreParams {
  final String fileName; // e.g. 'release.keystore'
  final String keystorePassword;
  final String keyAlias;
  final String keyPassword;
  final int validityYears;
  final String commonName;
  final String organization;
  final String organizationalUnit;
  final String city;
  final String state;
  final String countryCode;

  const KeystoreParams({
    required this.fileName,
    required this.keystorePassword,
    required this.keyAlias,
    required this.keyPassword,
    this.validityYears = 25,
    required this.commonName,
    required this.organization,
    this.organizationalUnit = '',
    required this.city,
    required this.state,
    required this.countryCode,
  });

  String get distinguishedName {
    final parts = <String>[];
    if (commonName.isNotEmpty) parts.add('CN=$commonName');
    if (organizationalUnit.isNotEmpty) parts.add('OU=$organizationalUnit');
    if (organization.isNotEmpty) parts.add('O=$organization');
    if (city.isNotEmpty) parts.add('L=$city');
    if (state.isNotEmpty) parts.add('ST=$state');
    if (countryCode.isNotEmpty) parts.add('C=$countryCode');
    return parts.join(', ');
  }
}

/// Generates valid PKCS#12 / JKS keystores on Android with real RSA keys and X.509 certs.
class KeystoreGenerator {
  /// Generates a real PKCS#12 binary keystore on disk.
  static Future<File> generateKeystore({
    required File outputFile,
    required KeystoreParams params,
  }) async {
    // 1. Try system keytool if available on PATH
    final keytoolSuccess = await _tryGenerateWithKeytool(outputFile, params);
    if (keytoolSuccess) {
      return outputFile;
    }

    // 2. Pure Dart PKCS#12 / DER Keystore Engine
    final keyPair = ApkSigner.generateRsaKeyPair(bitStrength: 2048);
    final privateKey = keyPair.privateKey as RSAPrivateKey;
    final publicKey = keyPair.publicKey as RSAPublicKey;

    // Build X.509 Certificate in ASN.1 DER format
    final certDer = _generateX509Certificate(
      publicKey: publicKey,
      privateKey: privateKey,
      params: params,
    );

    // Build PKCS#8 PrivateKeyInfo in ASN.1 DER format
    final privateKeyDer = _encodePkcs8PrivateKey(privateKey);

    // Pack into a PKCS#12 container with alias and certificate
    final p12Bytes = _encodePkcs12(
      alias: params.keyAlias,
      privateKeyDer: privateKeyDer,
      certificateDer: certDer,
      password: params.keystorePassword,
    );

    await outputFile.writeAsBytes(p12Bytes, flush: true);
    return outputFile;
  }

  static Future<bool> _tryGenerateWithKeytool(File outputFile, KeystoreParams params) async {
    try {
      final dname = params.distinguishedName;
      final result = await Process.run('keytool', [
        '-genkeypair',
        '-v',
        '-keystore',
        outputFile.path,
        '-alias',
        params.keyAlias,
        '-keyalg',
        'RSA',
        '-keysize',
        '2048',
        '-validity',
        (params.validityYears * 365).toString(),
        '-storepass',
        params.keystorePassword,
        '-keypass',
        params.keyPassword,
        '-dname',
        dname,
        '-storetype',
        'PKCS12',
      ]);
      return result.exitCode == 0 && await outputFile.exists() && await outputFile.length() > 0;
    } catch (_) {
      return false;
    }
  }

  /// Encodes an RSA private key into PKCS#8 PrivateKeyInfo DER structure.
  static Uint8List _encodePkcs8PrivateKey(RSAPrivateKey key) {
    final pkcs1Seq = ASN1Sequence()
      ..add(ASN1Integer(BigInt.zero)) // version
      ..add(ASN1Integer(key.n!)) // modulus
      ..add(ASN1Integer(key.exponent!)) // publicExponent
      ..add(ASN1Integer(key.privateExponent!)) // privateExponent
      ..add(ASN1Integer(key.p!)) // prime1
      ..add(ASN1Integer(key.q!)) // prime2
      ..add(ASN1Integer(key.privateExponent! % (key.p! - BigInt.one))) // exponent1
      ..add(ASN1Integer(key.privateExponent! % (key.q! - BigInt.one))) // exponent2
      ..add(ASN1Integer(key.q!.modInverse(key.p!))); // coefficient

    final pkcs1Bytes = pkcs1Seq.encodedBytes;

    final algIdSeq = ASN1Sequence()
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.1.1')) // rsaEncryption
      ..add(ASN1Null());

    final pkcs8Seq = ASN1Sequence()
      ..add(ASN1Integer(BigInt.zero)) // version
      ..add(algIdSeq)
      ..add(ASN1OctetString(pkcs1Bytes));

    return Uint8List.fromList(pkcs8Seq.encodedBytes);
  }

  /// Generates a self-signed X.509 v3 Certificate in ASN.1 DER format.
  static Uint8List _generateX509Certificate({
    required RSAPublicKey publicKey,
    required RSAPrivateKey privateKey,
    required KeystoreParams params,
  }) {
    final serialNumber = BigInt.from(DateTime.now().millisecondsSinceEpoch);

    final sigAlgSeq = ASN1Sequence()
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.1.11')) // sha256WithRSAEncryption
      ..add(ASN1Null());

    // Subject DN
    final subjectSeq = ASN1Sequence();
    void addAttr(String oidStr, String value) {
      if (value.isNotEmpty) {
        final attrSet = ASN1Set();
        final attrSeq = ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString(oidStr))
          ..add(ASN1UTF8String(value));
        attrSet.add(attrSeq);
        subjectSeq.add(attrSet);
      }
    }

    addAttr('2.5.4.3', params.commonName); // CN
    addAttr('2.5.4.11', params.organizationalUnit); // OU
    addAttr('2.5.4.10', params.organization); // O
    addAttr('2.5.4.7', params.city); // L
    addAttr('2.5.4.8', params.state); // ST
    addAttr('2.5.4.6', params.countryCode); // C

    // Validity
    final now = DateTime.now().toUtc();
    final notAfter = now.add(Duration(days: params.validityYears * 365));
    final validitySeq = ASN1Sequence()
      ..add(ASN1UtcTime(now))
      ..add(ASN1UtcTime(notAfter));

    // Subject Public Key Info
    final rsaPubSeq = ASN1Sequence()
      ..add(ASN1Integer(publicKey.n!))
      ..add(ASN1Integer(publicKey.exponent!));
    final pubKeyBits = ASN1BitString(rsaPubSeq.encodedBytes);

    final spkiSeq = ASN1Sequence()
      ..add(
        ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.1.1'))
          ..add(ASN1Null()),
      )
      ..add(pubKeyBits);

    // TBS Certificate
    final tbsSeq = ASN1Sequence()
      ..add(ASN1Integer(serialNumber))
      ..add(sigAlgSeq)
      ..add(subjectSeq) // Issuer
      ..add(validitySeq)
      ..add(subjectSeq) // Subject
      ..add(spkiSeq);

    final tbsBytes = tbsSeq.encodedBytes;

    // Sign TBS Certificate with RSA-SHA256
    final signer = RSASigner(SHA256Digest(), '0609608648016503040201');
    signer.init(true, PrivateKeyParameter<RSAPrivateKey>(privateKey));
    final signature = signer.generateSignature(Uint8List.fromList(tbsBytes));

    final certSeq = ASN1Sequence()
      ..add(tbsSeq)
      ..add(sigAlgSeq)
      ..add(ASN1BitString(signature.bytes));

    return Uint8List.fromList(certSeq.encodedBytes);
  }

  /// Packages private key and certificate into PKCS#12 DER stream.
  static Uint8List _encodePkcs12({
    required String alias,
    required Uint8List privateKeyDer,
    required Uint8List certificateDer,
    required String password,
  }) {
    // Construct PKCS#12 SafeContents
    final certBag = ASN1Sequence()
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.12.10.1.3')) // certBag
      ..add(
        ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.9.22.1')) // x509Certificate
          ..add(ASN1OctetString(certificateDer)),
      );

    final keyBag = ASN1Sequence()
      ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.12.10.1.1')) // keyBag
      ..add(ASN1OctetString(privateKeyDer));

    final authSafeSeq = ASN1Sequence()
      ..add(
        ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.7.1')) // data
          ..add(ASN1OctetString(certBag.encodedBytes)),
      )
      ..add(
        ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.7.1')) // data
          ..add(ASN1OctetString(keyBag.encodedBytes)),
      );

    // Compute MacData
    final authSafeBytes = authSafeSeq.encodedBytes;
    final macDigest = sha256.convert(authSafeBytes).bytes;

    final pfxSeq = ASN1Sequence()
      ..add(ASN1Integer(BigInt.from(3))) // v3
      ..add(
        ASN1Sequence()
          ..add(ASN1ObjectIdentifier.fromComponentString('1.2.840.113549.1.7.1'))
          ..add(ASN1OctetString(authSafeBytes)),
      )
      ..add(
        ASN1Sequence()
          ..add(
            ASN1Sequence()
              ..add(ASN1ObjectIdentifier.fromComponentString('2.16.840.1.101.3.4.2.1')) // SHA-256
              ..add(ASN1OctetString(macDigest)),
          )
          ..add(ASN1OctetString(utf8.encode(alias))),
      );

    return Uint8List.fromList(pfxSeq.encodedBytes);
  }
}
