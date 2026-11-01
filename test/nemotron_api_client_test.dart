import 'package:flutter_test/flutter_test.dart';
import 'package:local_web_apkbuilder/core/config/ai_config.dart';
import 'package:local_web_apkbuilder/features/ai_permissions/data/nemotron_api_client.dart';
import 'package:local_web_apkbuilder/features/ai_permissions/domain/permission_analysis.dart';
import 'package:local_web_apkbuilder/features/permission_manager/domain/android_permission_registry.dart';

void main() {
  group('G4F Gemini 3.5 Flash Lite Configuration Tests', () {
    test('AIConfig has expected G4F endpoint and Gemini model identifiers', () {
      expect(AIConfig.baseUrl, equals('https://g4f.space/v1/'));
      expect(AIConfig.endpoint, equals('https://g4f.space/v1/chat/completions'));
      expect(AIConfig.model, equals('srv_mrgy0nmbc8a86c407f17:models/gemini-3.5-flash-lite'));
      expect(AIConfig.modelName, equals('models/gemini-3.5-flash-lite'));
      expect(AIConfig.modelLabel, equals('gemini-v1beta:models/gemini-3.5-flash-lite'));
      expect(AIConfig.server, equals('srv_mrgy0nmbc8a86c407f17'));
      expect(AIConfig.ownedBy, equals('gemini-v1beta'));
    });

    test('NemotronApiClient.resolveEndpoint correctly formats chat completions URI', () {
      expect(
        NemotronApiClient.resolveEndpoint('https://g4f.space/v1/').toString(),
        equals('https://g4f.space/v1/chat/completions'),
      );
      expect(
        NemotronApiClient.resolveEndpoint('https://g4f.space/v1').toString(),
        equals('https://g4f.space/v1/chat/completions'),
      );
      expect(
        NemotronApiClient.resolveEndpoint('https://g4f.space/v1/chat/completions').toString(),
        equals('https://g4f.space/v1/chat/completions'),
      );
    });
  });
  group('NVIDIA Nemotron API & JSON Extraction Tests', () {
    test('Extracts structured JSON payload when wrapped in markdown code fence', () {
      const markdown = '''
Here is the permission analysis result:
```json
{
  "schema_version": "1.0",
  "analysis_status": "completed",
  "detected_features": [
    {
      "feature": "camera",
      "description": "Camera video stream detected",
      "evidence": [
        {
          "file": "app.js",
          "line": 4,
          "api": "navigator.mediaDevices.getUserMedia"
        }
      ]
    }
  ],
  "permissions": [
    {
      "permission": "android.permission.CAMERA",
      "status": "recommended",
      "confidence": 0.98,
      "reason": "Camera video API detected",
      "evidence_files": ["app.js"],
      "runtime_request": true,
      "min_android_api": 21
    }
  ],
  "plugin_findings": [],
  "warnings": []
}
```
Hope this helps!
''';

      final json = NemotronApiClient.extractJsonPayload(markdown);
      expect(json['schema_version'], equals('1.0'));
      expect((json['permissions'] as List).length, equals(1));

      final report = PermissionAnalysisReport.fromJson(
        json,
        isFromAi: true,
        projectHash: 'hash_123',
      );
      expect(report.permissions.first.permission, equals('android.permission.CAMERA'));
      expect(report.permissions.first.confidence, equals(0.98));
    });

    test('Extracts JSON from text without code fences', () {
      const rawText = '''
Analysis Output: {"schema_version":"1.0","permissions":[{"permission":"android.permission.ACCESS_FINE_LOCATION","status":"recommended","confidence":0.95,"reason":"GPS used"}]}
''';

      final json = NemotronApiClient.extractJsonPayload(rawText);
      expect(json['permissions'], isNotNull);
      final report = PermissionAnalysisReport.fromJson(
        json,
        isFromAi: true,
        projectHash: 'hash_456',
      );
      expect(report.permissions.first.permission, equals('android.permission.ACCESS_FINE_LOCATION'));
    });
  });

  group('Android Permission Registry Tests', () {
    test('Validates well-formed Android permission identifiers', () {
      expect(AndroidPermissionRegistry.isValidPermissionName('android.permission.CAMERA'), isTrue);
      expect(AndroidPermissionRegistry.isValidPermissionName('android.permission.RECORD_AUDIO'), isTrue);
      expect(AndroidPermissionRegistry.isValidPermissionName('invalid_permission'), isFalse);
      expect(AndroidPermissionRegistry.isValidPermissionName('android.permission.'), isFalse);
    });

    test('Generates correct uses-permission tags including maxSdkVersion', () {
      final cameraTag = AndroidPermissionRegistry.generateManifestTag('android.permission.CAMERA');
      expect(cameraTag, equals('<uses-permission android:name="android.permission.CAMERA" />'));

      final storageTag = AndroidPermissionRegistry.generateManifestTag('android.permission.WRITE_EXTERNAL_STORAGE');
      expect(storageTag, contains('android:maxSdkVersion="29"'));
    });
  });
}

