import 'dart:convert';

import 'package:terrapin/pins/pin_filters.dart';
import 'package:terrapin/pins/pin_models.dart';

class GrokQuestionException implements Exception {
  const GrokQuestionException(this.message);

  final String message;
}

/// A filter produced from a plain-language question.
class AskedFilter {
  const AskedFilter({required this.filter, required this.summary});

  final PinFilter filter;
  final String summary;
}

abstract class QuestionInterpreter {
  Future<AskedFilter> interpret({
    required String question,
    required List<PinTag> tags,
  });
}

/// Uses the question itself as a tag or name search. No network.
class LiteralQuestionInterpreter implements QuestionInterpreter {
  const LiteralQuestionInterpreter();

  @override
  Future<AskedFilter> interpret({
    required String question,
    required List<PinTag> tags,
  }) async {
    final filter = PinFilter(query: question.trim());
    return AskedFilter(filter: filter, summary: describeFilter(filter, tags));
  }
}

const pinFilterSchema = <String, Object?>{
  'type': 'object',
  'additionalProperties': false,
  'required': [
    'tagNames',
    'placeText',
    'noteText',
    'minRating',
    'radiusMeters',
    'visitStatus',
  ],
  'properties': {
    'tagNames': {
      'type': 'array',
      'items': {'type': 'string'},
      'description': 'Tag names copied from the list in the prompt.',
    },
    'placeText': {
      'type': 'string',
      'description': 'A place-name fragment, or an empty string.',
    },
    'noteText': {
      'type': 'string',
      'description': 'Words to find in the private note, or an empty string.',
    },
    'minRating': {
      'type': ['number', 'null'],
      'description': 'Minimum rating from 1 to 5, or null.',
    },
    'radiusMeters': {
      'type': ['number', 'null'],
      'description': 'Radius in meters, or null for anywhere.',
    },
    'visitStatus': {
      'type': ['string', 'null'],
      'enum': ['want_to_go', 'visited', 'favorite', null],
      'description': 'Visit status, or null.',
    },
  },
};

String grokFilterPrompt(List<PinTag> tags) {
  final names = tags.map((tag) => tag.name).where((name) => name.isNotEmpty);
  final list = names.isEmpty ? '(none yet)' : names.join(', ');
  return '''
Map the question onto the filter fields below. Put each part of the question in the one field that fits, and leave every other field empty or null.

Tags they already use: $list.

tagNames: names copied exactly from that tag list. Use one only when the question asks for that kind of place. A cafe or coffee question can use Breakfast when Breakfast is in the list. A market question uses Market when Market is in the list. If none fit, use an empty array. Never invent a tag.
placeText: a short fragment of one specific place name. Use an empty string when they did not name a place.
noteText: words to find in the private note saved on the place. Use this for details they would write down, such as "window seat", "co-working", or "laptop". Use an empty string when the question says nothing that belongs in a note. Do not copy tag names, ratings, or distances into noteText.
minRating: 4 when they ask for a good, great, or highly rated place. Use the star count when they name one. Otherwise null.
radiusMeters: a distance in meters, or null when they do not mention distance or travel time. Walking is 80 meters per minute, so 5 minutes walking is 400 and 10 minutes walking is 800. Nearby, with no number, is 1000. Driving is 500 meters per minute.
visitStatus: want_to_go, visited, or favorite, or null. want_to_go means they still want to go. visited means they have been. favorite means they love it.

Question: "breakfast within a 5 minute walk, with a window seat"
noteText is "window seat", radiusMeters is 400, and tagNames includes Breakfast when that tag is in the list.
''';
}

Map<String, Object?> grokFilterRequest({
  required String question,
  required List<PinTag> tags,
  required String model,
}) {
  return {
    'model': model,
    'input': [
      {'role': 'system', 'content': grokFilterPrompt(tags)},
      {'role': 'user', 'content': question.trim()},
    ],
    'text': {
      'format': {
        'type': 'json_schema',
        'name': 'pin_filter',
        'schema': pinFilterSchema,
      },
    },
  };
}

AskedFilter filterFromGrokJson(Map json, List<PinTag> tags) {
  final tagIds = <String>{};
  final rawTags = json['tagNames'];
  if (rawTags is List) {
    for (final raw in rawTags) {
      final tag = _matchTag(raw?.toString() ?? '', tags);
      if (tag != null) tagIds.add(tag.id);
    }
  }

  final place = json['placeText']?.toString().trim() ?? '';
  final note = json['noteText']?.toString().trim() ?? '';
  final rating = _halfStep(_number(json['minRating']));
  final radius = _radius(_number(json['radiusMeters']));
  final status = _status(json['visitStatus']?.toString());
  final filter = PinFilter(
    query: tagIds.isEmpty ? place : '',
    noteQuery: note,
    tagIds: tagIds,
    minRating: rating,
    radiusMeters: radius,
    visitStatus: status,
  );
  return AskedFilter(filter: filter, summary: describeFilter(filter, tags));
}

String describeFilter(PinFilter filter, List<PinTag> tags) {
  final parts = <String>[];
  for (final id in filter.tagIds) {
    final matches = tags.where((tag) => tag.id == id);
    if (matches.isNotEmpty) parts.add(matches.first.name);
  }
  final query = filter.query.trim();
  if (query.isNotEmpty) parts.add('named $query');
  final note = filter.noteQuery.trim();
  if (note.isNotEmpty) parts.add('notes mention $note');
  if (filter.minRating != null) parts.add(minRatingLabel(filter.minRating));
  if (filter.radiusMeters != null) {
    parts.add('within ${formatDistance(filter.radiusMeters!)}');
  }
  if (filter.visitStatus != null) {
    parts.add(visitStatusLabel(filter.visitStatus!));
  }
  if (parts.isEmpty) return 'Showing every place';
  return parts.join(' · ');
}

String? responseOutputText(Object? body) {
  if (body is! Map) return null;
  final direct = body['output_text'];
  if (direct is String && direct.trim().isNotEmpty) return direct;
  final output = body['output'];
  if (output is! List) return null;
  for (final item in output) {
    if (item is! Map) continue;
    final content = item['content'];
    if (content is! List) continue;
    for (final part in content) {
      if (part is! Map) continue;
      if (part['type'] == 'output_text' && part['text'] is String) {
        final text = part['text'] as String;
        if (text.trim().isNotEmpty) return text;
      }
    }
  }
  return null;
}

Object? decodeFilterJson(String text) {
  final trimmed = text.trim();
  if (!trimmed.startsWith('```')) return jsonDecode(trimmed);
  final lines = trimmed.split('\n');
  final body = lines
      .skip(1)
      .take(lines.length - (lines.last.trim() == '```' ? 2 : 1))
      .join('\n');
  return jsonDecode(body.trim());
}

PinTag? _matchTag(String name, List<PinTag> tags) {
  final wanted = name.trim().toLowerCase();
  if (wanted.isEmpty) return null;
  final slug = slugify(wanted);
  for (final tag in tags) {
    if (tag.name.toLowerCase() == wanted || tag.slug == slug) return tag;
  }
  return null;
}

double? _number(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

double? _halfStep(double? value) {
  if (value == null || value <= 0) return null;
  final stepped = (value * 2).round() / 2;
  if (stepped < 0.5) return 0.5;
  if (stepped > 5) return 5;
  return stepped;
}

double? _radius(double? meters) {
  if (meters == null || meters <= 0) return null;
  if (meters < minFilterRadiusMeters) return minFilterRadiusMeters;
  if (meters > maxFilterRadiusMeters) return maxFilterRadiusMeters;
  return meters;
}

String? _status(String? value) {
  if (value == null) return null;
  return visitStatuses.contains(value) ? value : null;
}
