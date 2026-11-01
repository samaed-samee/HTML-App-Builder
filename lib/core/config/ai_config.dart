/// Configuration for the G4F AI Permission Detection engine.
///
/// Uses the specified G4F API endpoint and Gemini 3.5 Flash Lite model.
class AIConfig {
  /// The base URL for the G4F v1 endpoint.
  static const String baseUrl = 'https://g4f.space/v1/';

  /// The exact designated G4F chat completions endpoint.
  static const String endpoint = 'https://g4f.space/v1/chat/completions';

  /// The exact designated model ID for G4F.
  static const String model =
      'srv_mrgy0nmbc8a86c407f17:models/gemini-3.5-flash-lite';

  /// Model short name / path
  static const String modelName = 'models/gemini-3.5-flash-lite';

  /// Model display label
  static const String modelLabel =
      'gemini-v1beta:models/gemini-3.5-flash-lite';

  /// Model provider / owner
  static const String ownedBy = 'gemini-v1beta';

  /// Server routing ID
  static const String server = 'srv_mrgy0nmbc8a86c407f17';

  static const String method = 'POST';

  static const String contentType = 'application/json';

  /// Maximum duration to wait before timing out an AI permission analysis request.
  static const Duration requestTimeout = Duration(seconds: 45);

  /// Key identifier for storing the optional AI Token in Flutter Secure Storage.
  static const String secureStorageTokenKey = 'g4f_ai_token';
}
