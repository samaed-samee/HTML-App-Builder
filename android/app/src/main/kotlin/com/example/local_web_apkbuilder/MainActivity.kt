package com.example.local_web_apkbuilder

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import androidx.core.content.FileProvider
import com.android.apksig.ApkSigner
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.FilterOutputStream
import java.io.IOException
import java.io.OutputStream
import java.math.BigInteger
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.security.spec.RSAKeyGenParameterSpec
import java.util.Date
import java.util.zip.CRC32
import java.util.zip.ZipEntry
import java.util.zip.ZipFile
import java.util.zip.ZipOutputStream
import javax.security.auth.x500.X500Principal

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.localbuilder.apkinstaller/channel"
    private var methodChannel: MethodChannel? = null
    private var activeInstallReceiver: BroadcastReceiver? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = channel

        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "canRequestPackageInstalls" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        result.success(packageManager.canRequestPackageInstalls())
                    } else {
                        result.success(true)
                    }
                }
                "openInstallPermissionSettings" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        try {
                            val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                                data = Uri.parse("package:$packageName")
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SETTINGS_ERROR", e.localizedMessage, null)
                        }
                    } else {
                        result.success(true)
                    }
                }
                "signApkNatively" -> {
                    val inputApkPath = call.argument<String>("inputApkPath")
                    val outputApkPath = call.argument<String>("outputApkPath")
                    val keystorePath = call.argument<String>("keystorePath")
                    val keystorePassword = call.argument<String>("keystorePassword")
                    val keyAlias = call.argument<String>("keyAlias")
                    val keyStoreAlias = call.argument<String>("keyStoreAlias")
                    val keyPassword = call.argument<String>("keyPassword")
                    val appName = call.argument<String>("appName")
                    val isDebug = call.argument<Boolean>("isDebug") ?: false

                    if (inputApkPath == null || outputApkPath == null) {
                        result.error("INVALID_ARGS", "inputApkPath and outputApkPath are required", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val inputFile = File(inputApkPath)
                            val outputFile = File(outputApkPath)

                            val success = signApkWithApkSig(
                                inputFile = inputFile,
                                outputFile = outputFile,
                                keystorePath = keystorePath,
                                keystorePassword = keystorePassword,
                                keyAlias = keyAlias,
                                keyStoreAlias = keyStoreAlias,
                                keyPassword = keyPassword,
                                appName = appName,
                                isDebug = isDebug
                            )

                            Handler(Looper.getMainLooper()).post {
                                if (success) {
                                    result.success(
                                        mapOf(
                                            "success" to true,
                                            "outputPath" to outputFile.absolutePath,
                                            "v1" to true,
                                            "v2" to true,
                                            "v3" to true
                                        )
                                    )
                                } else {
                                    result.error("SIGN_FAILED", "Failed to sign APK with official apksig", null)
                                }
                            }
                        } catch (e: Exception) {
                            Handler(Looper.getMainLooper()).post {
                                result.error("SIGN_ERROR", "Signing exception: ${e.message}", null)
                            }
                        }
                    }.start()
                }
                "installApk" -> {
                    val filePath = call.argument<String>("filePath")
                    if (filePath == null) {
                        result.error("INVALID_PATH", "File path cannot be null", null)
                        return@setMethodCallHandler
                    }

                    val apkFile = File(filePath)
                    if (!apkFile.exists()) {
                        result.error("FILE_NOT_FOUND", "APK file does not exist at $filePath", null)
                        return@setMethodCallHandler
                    }

                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                        result.error("PERMISSION_DENIED", "Install unknown apps permission not granted", null)
                        return@setMethodCallHandler
                    }

                    // Attempt PackageInstaller Session API with status broadcast
                    val sessionSuccess = installViaPackageInstallerSession(apkFile)
                    if (sessionSuccess) {
                        result.success(mapOf("success" to true, "mode" to "package_installer_session"))
                    } else {
                        // Fallback to FileProvider VIEW intent
                        try {
                            val apkUri: Uri = FileProvider.getUriForFile(
                                context,
                                "${applicationContext.packageName}.fileprovider",
                                apkFile
                            )

                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(apkUri, "application/vnd.android.package-archive")
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(intent)
                            result.success(mapOf("success" to true, "mode" to "intent_view", "uri" to apkUri.toString()))
                        } catch (e: Exception) {
                            result.error("INSTALL_ERROR", "Failed to launch package installer: ${e.localizedMessage}", null)
                        }
                    }
                }
                "saveToDownloads" -> {
                    val sourcePath = call.argument<String>("sourcePath")
                    val fileName = call.argument<String>("fileName")

                    if (sourcePath == null || fileName == null) {
                        result.error("INVALID_ARGS", "sourcePath and fileName are required", null)
                        return@setMethodCallHandler
                    }

                    Thread {
                        try {
                            val savedPath = saveFileToDownloads(sourcePath, fileName)
                            Handler(Looper.getMainLooper()).post {
                                result.success(savedPath)
                            }
                        } catch (e: Exception) {
                            Handler(Looper.getMainLooper()).post {
                                result.error("SAVE_FAILED", e.localizedMessage ?: "Failed to save file", null)
                            }
                        }
                    }.start()
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    /**
     * Saves an APK/AAB to the system public Downloads directory.
     * Uses MediaStore API on Android 10+ (API 29+) with full Scoped Storage compliance (no permission prompt needed),
     * and direct public file writing on Android 9 and lower.
     */
    private fun saveFileToDownloads(sourceFilePath: String, fileName: String): String {
        val sourceFile = File(sourceFilePath)
        if (!sourceFile.exists()) {
            throw FileNotFoundException("Source file not found at $sourceFilePath")
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val contentValues = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, "application/vnd.android.package-archive")
                put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }

            val resolver = applicationContext.contentResolver
            val collection = MediaStore.Downloads.EXTERNAL_CONTENT_URI
            val uri = resolver.insert(collection, contentValues)
                ?: throw IOException("Failed to create MediaStore entry in Downloads")

            try {
                resolver.openOutputStream(uri)?.use { outStream ->
                    FileInputStream(sourceFile).use { inStream ->
                        inStream.copyTo(outStream)
                    }
                } ?: throw IOException("Failed to open output stream for MediaStore URI")

                contentValues.clear()
                contentValues.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(uri, contentValues, null, null)
            } catch (t: Throwable) {
                try {
                    resolver.delete(uri, null, null)
                } catch (_: Exception) {}
                throw t
            }

            val downloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            return File(downloadsDir, fileName).absolutePath
        } else {
            val downloadsDir = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
            if (!downloadsDir.exists()) {
                downloadsDir.mkdirs()
            }
            val targetFile = File(downloadsDir, fileName)
            FileInputStream(sourceFile).use { inStream ->
                FileOutputStream(targetFile).use { outStream ->
                    inStream.copyTo(outStream)
                }
            }
            return targetFile.absolutePath
        }
    }

    /**
     * Signs the specified APK using Google's official com.android.apksig.ApkSigner library.
     * Generates standard v1, v2, and v3 signatures compliant with Android 15.
     */
    private fun signApkWithApkSig(
        inputFile: File,
        outputFile: File,
        keystorePath: String?,
        keystorePassword: String?,
        keyAlias: String?,
        keyStoreAlias: String? = null,
        keyPassword: String?,
        appName: String? = null,
        isDebug: Boolean = false
    ): Boolean {
        var privateKey: PrivateKey? = null
        var certificate: X509Certificate? = null
        var effectiveAlias = keyAlias

        // 1. Try loading from provided PKCS#12 / JKS keystore
        if (!keystorePath.isNullOrEmpty() && !keystorePassword.isNullOrEmpty() && !keyAlias.isNullOrEmpty()) {
            val ksFile = File(keystorePath)
            if (ksFile.exists()) {
                try {
                    val formats = listOf("PKCS12", "JKS", "BKS", KeyStore.getDefaultType())
                    var loadedKs: KeyStore? = null
                    for (fmt in formats) {
                        try {
                            val candidate = KeyStore.getInstance(fmt)
                            FileInputStream(ksFile).use { fis -> candidate.load(fis, keystorePassword.toCharArray()) }
                            loadedKs = candidate
                            break
                        } catch (_: Exception) {}
                    }
                    if (loadedKs != null) {
                        val pass = (keyPassword ?: keystorePassword).toCharArray()
                        privateKey = loadedKs.getKey(keyAlias, pass) as? PrivateKey
                        certificate = loadedKs.getCertificate(keyAlias) as? X509Certificate
                    }
                } catch (e: Exception) {
                    // Fall back to debug keystore below
                }
            }
        }

        // 2. If no keystore or failed, use a stable, per-app AndroidKeyStore key.
        if (privateKey == null || certificate == null) {
            if (isDebug) {
                effectiveAlias = "androiddebugkey"
                val debugPair = getOrCreateDefaultDebugKey()
                privateKey = debugPair.first
                certificate = debugPair.second
            } else {
                // A unique alias per app keeps signatures independent between
                // projects. Reusing one global alias for every build means all
                // generated APKs share a certificate — Play Protect then treats
                // each new app as the same repeatedly-seen unknown developer.
                val alias = if (!keyStoreAlias.isNullOrBlank()) {
                    keyStoreAlias
                } else {
                    "LocalAppBuilderReleaseKey_" + Integer.toHexString(
                        (appName ?: "HTML Web App").trim().lowercase().hashCode()
                    )
                }
                effectiveAlias = alias
                val releasePair = getOrCreateAppReleaseKey(alias, appName)
                privateKey = releasePair.first
                certificate = releasePair.second
            }
        }

        if (outputFile.exists()) {
            outputFile.delete()
        }

        // 3. Zip-align APK BEFORE signing (crucial for Android 11+ and Android 15 R+ uncompressed 4-byte boundary requirement)
        val alignedInputFile = File(inputFile.parentFile, "aligned_${System.currentTimeMillis()}_${inputFile.name}")
        return try {
            zipalignApk(inputFile, alignedInputFile)

            val signerConfig = ApkSigner.SignerConfig.Builder(
                effectiveAlias ?: keyAlias ?: if (isDebug) "androiddebugkey" else "release",
                privateKey,
                listOf(certificate)
            ).build()

            val apkSigner = ApkSigner.Builder(listOf(signerConfig))
                .setInputApk(alignedInputFile)
                .setOutputApk(outputFile)
                .setV1SigningEnabled(true)
                .setV2SigningEnabled(true)
                .setV3SigningEnabled(true)
                .build()

            apkSigner.sign()
            outputFile.exists() && outputFile.length() > 0
        } finally {
            if (alignedInputFile.exists()) {
                alignedInputFile.delete()
            }
        }
    }

    private class CountingOutputStream(out: OutputStream) : FilterOutputStream(out) {
        var count: Long = 0
            private set

        override fun write(b: Int) {
            out.write(b)
            count++
        }

        override fun write(b: ByteArray, off: Int, len: Int) {
            out.write(b, off, len)
            count += len.toLong()
        }
    }

    /**
     * Zip-aligns an APK so all uncompressed entries (such as resources.arsc) are stored uncompressed
     * and strictly aligned on a 4-byte boundary, meeting Android 11+ (API 30+) and Android 15 requirements.
     */
    private fun zipalignApk(inputFile: File, outputFile: File) {
        if (outputFile.exists()) {
            outputFile.delete()
        }

        val zipFile = ZipFile(inputFile)
        val countingStream = CountingOutputStream(FileOutputStream(outputFile))
        val zos = ZipOutputStream(countingStream)

        try {
            val entries = zipFile.entries()
            while (entries.hasMoreElements()) {
                val entry = entries.nextElement()
                if (entry.isDirectory) continue

                val data = zipFile.getInputStream(entry).use { it.readBytes() }
                val newEntry = ZipEntry(entry.name)
                newEntry.time = entry.time

                // Force resources.arsc and uncompressed assets to be STORED (uncompressed)
                val isArsc = entry.name == "resources.arsc"
                val isSo = entry.name.endsWith(".so")
                val isStored = isArsc || entry.method == ZipEntry.STORED

                if (isStored) {
                    val alignment = if (isSo) 4096 else 4
                    val existingExtra = entry.extra ?: ByteArray(0)
                    val nameBytes = entry.name.toByteArray(Charsets.UTF_8)
                    val headerSize = 30 + nameBytes.size + existingExtra.size
                    val currentPos = countingStream.count
                    val dataOffset = currentPos + headerSize
                    var padding = ((alignment - (dataOffset % alignment)) % alignment).toInt()

                    val newExtra = if (padding > 0) {
                        // Standard ZIP subfield specification requires 2-byte ID + 2-byte Length (minimum 4 bytes)
                        // AOSP zipalign uses tag 0xd935 with data size = (padding - 4)
                        while (padding < 4) {
                            padding += alignment
                        }
                        val dataLen = padding - 4
                        val alignField = ByteArray(padding)
                        alignField[0] = 0x35.toByte()
                        alignField[1] = 0xd9.toByte()
                        alignField[2] = (dataLen and 0xff).toByte()
                        alignField[3] = ((dataLen shr 8) and 0xff).toByte()

                        val combined = ByteArray(existingExtra.size + padding)
                        if (existingExtra.isNotEmpty()) {
                            System.arraycopy(existingExtra, 0, combined, 0, existingExtra.size)
                        }
                        System.arraycopy(alignField, 0, combined, existingExtra.size, padding)
                        combined
                    } else if (existingExtra.isNotEmpty()) {
                        existingExtra
                    } else {
                        null
                    }

                    newEntry.method = ZipEntry.STORED
                    newEntry.size = data.size.toLong()
                    newEntry.compressedSize = data.size.toLong()
                    val crc = CRC32()
                    crc.update(data)
                    newEntry.crc = crc.value
                    if (newExtra != null) {
                        newEntry.extra = newExtra
                    }
                } else {
                    newEntry.method = ZipEntry.DEFLATED
                    newEntry.extra = entry.extra
                }

                zos.putNextEntry(newEntry)
                zos.write(data)
                zos.closeEntry()
            }
            zos.finish()
        } finally {
            try { zos.close() } catch (_: Exception) {}
            try { zipFile.close() } catch (_: Exception) {}
        }
    }

    /**
     * Gets or generates a default RSA 2048-bit debug key and self-signed certificate using AndroidKeyStore.
     */
    private fun getOrCreateDefaultDebugKey(): Pair<PrivateKey, X509Certificate> {
        val alias = "LocalAppBuilderDebugKey"
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

        if (keyStore.containsAlias(alias)) {
            val entry = keyStore.getEntry(alias, null)
            if (entry is KeyStore.PrivateKeyEntry) {
                val cert = entry.certificate as? X509Certificate
                if (cert != null && cert.subjectDN.name.contains("Android Debug")) {
                    return Pair(entry.privateKey, cert)
                }
            }
            try { keyStore.deleteEntry(alias) } catch (_: Exception) {}
        }

        val kpg = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_RSA, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
        )
            .setAlgorithmParameterSpec(RSAKeyGenParameterSpec(2048, RSAKeyGenParameterSpec.F4))
            .setDigests(KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_SHA512)
            .setSignaturePaddings(KeyProperties.SIGNATURE_PADDING_RSA_PKCS1)
            .setCertificateSubject(X500Principal("CN=Android Debug, O=Android, C=US"))
            .setCertificateSerialNumber(BigInteger.valueOf(System.currentTimeMillis()))
            .setCertificateNotBefore(Date(System.currentTimeMillis() - 1000L * 60 * 60 * 24))
            .setCertificateNotAfter(Date(System.currentTimeMillis() + 1000L * 60 * 60 * 24 * 365 * 30))
            .build()

        kpg.initialize(spec)
        kpg.generateKeyPair()

        val cert = keyStore.getCertificate(alias) as X509Certificate
        val privKey = keyStore.getKey(alias, null) as PrivateKey
        return Pair(privKey, cert)
    }

    /**
     * Gets or generates an RSA 2048-bit release key and X.509 certificate in AndroidKeyStore
     * under the provided alias. The certificate subject uses the app's real name; if an
     * existing entry was created for a different app name it is replaced, so a certificate
     * never claims to belong to an unrelated application.
     */
    private fun getOrCreateAppReleaseKey(
        alias: String,
        appName: String?
    ): Pair<PrivateKey, X509Certificate> {
        val cleanName = if (!appName.isNullOrBlank()) appName.trim() else "HTML Web App"
        val cleanOrg = "$cleanName Studio"
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

        if (keyStore.containsAlias(alias)) {
            val entry = keyStore.getEntry(alias, null)
            if (entry is KeyStore.PrivateKeyEntry) {
                val cert = entry.certificate as? X509Certificate
                if (cert != null && !cert.subjectDN.name.contains("Android Debug")) {
                    return Pair(entry.privateKey, cert)
                }
            }
            try { keyStore.deleteEntry(alias) } catch (_: Exception) {}
        }

        val kpg = KeyPairGenerator.getInstance(KeyProperties.KEY_ALGORITHM_RSA, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            alias,
            KeyProperties.PURPOSE_SIGN or KeyProperties.PURPOSE_VERIFY
        )
            .setAlgorithmParameterSpec(RSAKeyGenParameterSpec(2048, RSAKeyGenParameterSpec.F4))
            .setDigests(KeyProperties.DIGEST_SHA256, KeyProperties.DIGEST_SHA512)
            .setSignaturePaddings(KeyProperties.SIGNATURE_PADDING_RSA_PKCS1)
            .setCertificateSubject(X500Principal("CN=$cleanName, OU=Release, O=$cleanOrg, C=US"))
            .setCertificateSerialNumber(BigInteger.valueOf(System.currentTimeMillis()))
            .setCertificateNotBefore(Date(System.currentTimeMillis() - 1000L * 60 * 60 * 24))
            .setCertificateNotAfter(Date(System.currentTimeMillis() + 1000L * 60 * 60 * 24 * 365 * 30))
            .build()

        kpg.initialize(spec)
        kpg.generateKeyPair()

        val cert = keyStore.getCertificate(alias) as X509Certificate
        val privKey = keyStore.getKey(alias, null) as PrivateKey
        return Pair(privKey, cert)
    }

    /** Legacy entry point kept for compatibility with older callers. */
    private fun getOrCreateDefaultReleaseKey(appName: String?): Pair<PrivateKey, X509Certificate> {
        return getOrCreateAppReleaseKey("LocalAppBuilderReleaseKey", appName)
    }

    /**
     * Installs the APK via Android's PackageInstaller session, listening for detailed status callbacks.
     */
    private fun installViaPackageInstallerSession(apkFile: File): Boolean {
        return try {
            val packageInstaller = packageManager.packageInstaller
            val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                params.setInstallReason(PackageManager.INSTALL_REASON_USER)
            }
            val sessionId = packageInstaller.createSession(params)
            val session = packageInstaller.openSession(sessionId)

            val outStream = session.openWrite("package", 0, apkFile.length())
            apkFile.inputStream().use { input ->
                input.copyTo(outStream)
            }
            session.fsync(outStream)
            outStream.close()

            val action = "com.localbuilder.apkinstaller.ACTION_INSTALL_STATUS"
            activeInstallReceiver?.let {
                try { unregisterReceiver(it) } catch (_: Exception) {}
            }

            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
                    val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: "Status code: $status"

                    when (status) {
                        PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                            val confirmIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
                            } else {
                                @Suppress("DEPRECATION")
                                intent.getParcelableExtra(Intent.EXTRA_INTENT)
                            }
                            if (confirmIntent != null) {
                                confirmIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                startActivity(confirmIntent)
                            }
                        }
                        PackageInstaller.STATUS_SUCCESS -> {
                            try { unregisterReceiver(this) } catch (_: Exception) {}
                            activeInstallReceiver = null
                            methodChannel?.invokeMethod(
                                "onInstallResult",
                                mapOf("success" to true, "status" to status, "message" to "Application installed successfully!")
                            )
                        }
                        else -> {
                            try { unregisterReceiver(this) } catch (_: Exception) {}
                            activeInstallReceiver = null
                            val friendlyMessage = if (
                                message.contains("INCOMPATIBLE", ignoreCase = true) ||
                                message.contains("signatures do not match", ignoreCase = true) ||
                                message.contains("SIGNATURE", ignoreCase = true)
                            ) {
                                "An older build of this app signed with a different key is installed. Uninstall it once, then install this APK."
                            } else {
                                message
                            }
                            methodChannel?.invokeMethod(
                                "onInstallResult",
                                mapOf("success" to false, "status" to status, "message" to friendlyMessage)
                            )
                        }
                    }
                }
            }
            activeInstallReceiver = receiver

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(receiver, IntentFilter(action), Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(receiver, IntentFilter(action))
            }

            val callbackIntent = Intent(action).setPackage(packageName)
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
            val pendingIntent = PendingIntent.getBroadcast(this, sessionId, callbackIntent, flags)

            session.commit(pendingIntent.intentSender)
            session.close()
            true
        } catch (e: Exception) {
            false
        }
    }

    override fun onDestroy() {
        activeInstallReceiver?.let {
            try { unregisterReceiver(it) } catch (_: Exception) {}
        }
        super.onDestroy()
    }
}
