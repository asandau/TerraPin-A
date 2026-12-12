/// Grok API settings. Pass the key at build time:
/// `flutter run --dart-define=XAI_API_KEY=...`
class GrokConfig {
  static const apiKey = String.fromEnvironment('XAI_API_KEY');
  static const model = 'grok-4.20-0309-non-reasoning';
  static const responsesUrl = 'https://api.x.ai/v1/responses';

  static bool get hasKey => apiKey.trim().isNotEmpty;
}
