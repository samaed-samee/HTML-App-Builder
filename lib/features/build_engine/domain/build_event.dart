import 'apk_validator.dart';

/// Event representing build progress updates and log messages.
class BuildProgressEvent {
  final double progress; // 0.0 to 1.0
  final String stage;
  final String message;
  final bool isError;
  final String? artifactPath;
  final ApkValidationReport? validationReport;

  const BuildProgressEvent({
    required this.progress,
    required this.stage,
    required this.message,
    this.isError = false,
    this.artifactPath,
    this.validationReport,
  });

  @override
  String toString() => '[$stage] ${(progress * 100).toInt()}%: $message';
}

