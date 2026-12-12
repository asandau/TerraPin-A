import 'package:terrapin/pins/pin_models.dart';

Library libraryFromRows({
  required String tenantId,
  required List<dynamic> pinRows,
  required List<dynamic> listRows,
  required List<dynamic> tagRows,
}) {
  return Library(
    tenantId: tenantId,
    pins: [
      for (final row in pinRows)
        if (row is Map) pinFromRow(row),
    ],
    lists: [
      for (final row in listRows)
        if (row is Map) listFromRow(row),
    ],
    tags: [
      for (final row in tagRows)
        if (row is Map) tagFromRow(row),
    ],
  );
}

Pin pinFromRow(Map row) {
  final lists = <PinList>[];
  final memberships = row['list_pins'];
  if (memberships is List) {
    for (final membership in memberships) {
      if (membership is! Map) continue;
      final list = _oneMap(membership['lists']);
      if (list != null) lists.add(listFromRow(list));
    }
  }

  final tags = <PinTag>[];
  final links = row['pin_tags'];
  if (links is List) {
    for (final link in links) {
      if (link is! Map) continue;
      final tag = _oneMap(link['tags']);
      if (tag != null) tags.add(tagFromRow(tag));
    }
  }

  final placeRow = _oneMap(row['places']);
  return Pin(
    id: row['id'].toString(),
    customName: _text(row['custom_name']),
    notes: _text(row['notes']) ?? '',
    visitStatus: _text(row['visit_status']) ?? 'want_to_go',
    rating: _int(row['personal_rating']),
    visitedAt: _time(row['visited_at']),
    source: _text(row['source']) ?? 'manual',
    sourceUrl: _text(row['source_url']),
    importStatus: _text(row['import_status']) ?? 'pending_enrichment',
    createdAt: _time(row['created_at']) ?? DateTime.now(),
    archivedAt: _time(row['archived_at']),
    place: placeRow == null ? null : placeFromRow(placeRow),
    lists: lists,
    tags: tags,
  );
}

PlaceSummary placeFromRow(Map row) {
  return PlaceSummary(
    id: row['id'].toString(),
    name: _text(row['name']) ?? '',
    latitude: _double(row['latitude']),
    longitude: _double(row['longitude']),
    formattedAddress: _text(row['formatted_address']),
    city: _text(row['city']),
    primaryCategory: _text(row['primary_category']),
  );
}

PinList listFromRow(Map row) {
  return PinList(
    id: row['id'].toString(),
    name: _text(row['name']) ?? 'List',
    icon: _text(row['icon']) ?? '📍',
    parentId: _text(row['parent_id']),
    archivedAt: _time(row['archived_at']),
  );
}

PinTag tagFromRow(Map row) {
  final name = _text(row['name']) ?? 'Tag';
  return PinTag(
    id: row['id'].toString(),
    name: name,
    slug: _text(row['slug']) ?? slugify(name),
    color: _text(row['color']),
  );
}

/// Personal workspace when the person has one, otherwise the first membership.
String? tenantIdFromMemberships(List<dynamic> rows) {
  String? first;
  for (final row in rows) {
    if (row is! Map) continue;
    final id = _text(row['tenant_id']);
    if (id == null) continue;
    first ??= id;
    final tenant = _oneMap(row['tenants']);
    if (tenant != null && tenant['type'] == 'personal') return id;
  }
  return first;
}

Map? _oneMap(Object? value) {
  if (value is Map) return value;
  if (value is List && value.isNotEmpty && value.first is Map) {
    return value.first as Map;
  }
  return null;
}

String? _text(Object? value) {
  if (value == null) return null;
  final text = value.toString();
  return text.isEmpty ? null : text;
}

int? _int(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return null;
}

double? _double(Object? value) {
  if (value is num) return value.toDouble();
  return null;
}

DateTime? _time(Object? value) {
  final text = _text(value);
  if (text == null) return null;
  return DateTime.tryParse(text);
}
