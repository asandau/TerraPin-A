import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:terrapin/config/grok_config.dart';
import 'package:terrapin/pins/grok_filter.dart';
import 'package:terrapin/pins/pin_models.dart';

typedef GrokSender = Future<({int status, Object? body})> Function(
  Map<String, Object?> request,
);

/// Asks Grok to turn a question into the app's filter.
class GrokQuestionInterpreter implements QuestionInterpreter {
  GrokQuestionInterpreter({this.apiKey, this.model, this.send});

  final String? apiKey;
  final String? model;
  final GrokSender? send;

  String get _key => (apiKey ?? GrokConfig.apiKey).trim();

  @override
  Future<AskedFilter> interpret({
    required String question,
    required List<PinTag> tags,
  }) async {
    if (_key.isEmpty) {
      throw const GrokQuestionException('Add an XAI API key to ask Grok.');
    }
    final request = grokFilterRequest(
      question: question,
      tags: tags,
      model: model ?? GrokConfig.model,
    );
    final result = send == null ? await _post(request) : await send!(request);
    if (result.status == 401 || result.status == 403) {
      throw const GrokQuestionException('The Grok API key was rejected.');
    }
    if (result.status < 200 || result.status >= 300) {
      throw const GrokQuestionException('Grok could not answer just now.');
    }
    final text = responseOutputText(result.body);
    if (text == null) {
      throw const GrokQuestionException('Grok sent an empty answer.');
    }
    final decoded = decodeFilterJson(text);
    if (decoded is! Map) {
      throw const GrokQuestionException(
        'Grok sent an answer the app could not use.',
      );
    }
    return filterFromGrokJson(decoded, tags);
  }

  Future<({int status, Object? body})> _post(
    Map<String, Object?> request,
  ) async {
    final response = await http
        .post(
          Uri.parse(GrokConfig.responsesUrl),
          headers: {
            'Authorization': 'Bearer $_key',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(request),
        )
        .timeout(const Duration(seconds: 25));
    Object? body;
    try {
      body = jsonDecode(response.body);
    } catch (_) {
      body = null;
    }
    return (status: response.statusCode, body: body);
  }
}
