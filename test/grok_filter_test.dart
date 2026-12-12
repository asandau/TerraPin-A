import 'package:flutter_test/flutter_test.dart';
import 'package:terrapin/config/grok_config.dart';
import 'package:terrapin/pins/grok_filter.dart';
import 'package:terrapin/pins/grok_question.dart';
import 'package:terrapin/pins/pin_models.dart';

void main() {
  const tags = [
    PinTag(id: 'breakfast', name: 'Breakfast', slug: 'breakfast', color: null),
    PinTag(id: 'market', name: 'Market', slug: 'market', color: null),
  ];

  test('a walking question becomes tags, a rating, and meters', () {
    final asked = filterFromGrokJson({
      'tagNames': ['breakfast', 'made-up'],
      'placeText': 'cafe',
      'noteText': 'co-working',
      'minRating': 4,
      'radiusMeters': 400,
      'visitStatus': 'want_to_go',
    }, tags);

    expect(asked.filter.tagIds, {'breakfast'});
    expect(asked.filter.query, isEmpty);
    expect(asked.filter.noteQuery, 'co-working');
    expect(asked.filter.minRating, 4);
    expect(asked.filter.radiusMeters, 400);
    expect(asked.filter.visitStatus, 'want_to_go');
    expect(
      asked.summary,
      'Breakfast · notes mention co-working · 4 and up · within 400 m · Want to go',
    );
  });

  test('a place name is used when no tag matches', () {
    final asked = filterFromGrokJson({
      'tagNames': [],
      'placeText': 'Khao Soi',
      'minRating': null,
      'radiusMeters': null,
      'visitStatus': null,
    }, tags);

    expect(asked.filter.query, 'Khao Soi');
    expect(asked.filter.tagIds, isEmpty);
    expect(asked.summary, 'named Khao Soi');
  });

  test('the request asks grok for a pin filter', () {
    final request = grokFilterRequest(
      question: 'cafes within 5 min walking',
      tags: tags,
      model: GrokConfig.model,
    );
    final input = request['input'] as List;
    final system = (input.first as Map)['content'] as String;

    expect(request['model'], 'grok-4.20-0309-non-reasoning');
    expect(system, contains('Breakfast'));
    expect(system, contains('noteText'));
    expect(system, contains('80 meters per minute'));
    expect((input.last as Map)['content'], 'cafes within 5 min walking');
    final format = (request['text'] as Map)['format'] as Map;
    expect(format['name'], 'pin_filter');
  });

  test('the interpreter reads the responses payload', () async {
    Map<String, Object?>? sent;
    final grok = GrokQuestionInterpreter(
      apiKey: 'test-key',
      send: (request) async {
        sent = request;
        return (
          status: 200,
          body: {
            'output': [
              {
                'type': 'message',
                'content': [
                  {
                    'type': 'output_text',
                    'text': '{"tagNames":["Market"],"placeText":"","minRating":null,"radiusMeters":1000,"visitStatus":null}',
                  },
                ],
              },
            ],
          },
        );
      },
    );

    final asked = await grok.interpret(question: 'markets nearby', tags: tags);

    expect(sent?['model'], 'grok-4.20-0309-non-reasoning');
    expect(asked.filter.tagIds, {'market'});
    expect(asked.filter.radiusMeters, 1000);
    expect(asked.summary, 'Market · within 1.0 km');
  });

  test('a missing key does not call grok', () async {
    var called = false;
    final grok = GrokQuestionInterpreter(
      apiKey: '',
      send: (_) async {
        called = true;
        return (status: 200, body: {});
      },
    );

    expect(
      grok.interpret(question: 'cafes', tags: tags),
      throwsA(
        isA<GrokQuestionException>().having(
          (error) => error.message,
          'message',
          'Add an XAI API key to ask Grok.',
        ),
      ),
    );
    expect(called, isFalse);
  });
}
