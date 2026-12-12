/// A saved place and the personal fields around it.
class Pin {
  const Pin({
    required this.id,
    required this.customName,
    required this.notes,
    required this.visitStatus,
    required this.rating,
    required this.visitedAt,
    required this.source,
    required this.sourceUrl,
    required this.importStatus,
    required this.createdAt,
    required this.archivedAt,
    required this.place,
    required this.lists,
    required this.tags,
  });

  final String id;
  final String? customName;
  final String notes;
  final String visitStatus;
  final int? rating;
  final DateTime? visitedAt;
  final String source;
  final String? sourceUrl;
  final String importStatus;
  final DateTime createdAt;
  final DateTime? archivedAt;
  final PlaceSummary? place;
  final List<PinList> lists;
  final List<PinTag> tags;

  bool get isArchived => archivedAt != null;

  /// True when the pin has no catalog place, or that place has no coordinates.
  bool get needsLocation {
    final place = this.place;
    if (place == null) return true;
    return place.latitude == null || place.longitude == null;
  }

  String get placeName {
    final name = place?.name.trim() ?? '';
    return name.isEmpty ? 'Untitled place' : name;
  }

  /// The name the person sees. A custom name wins over the catalog name.
  String get displayName {
    final custom = customName?.trim() ?? '';
    if (custom.isNotEmpty) return custom;
    return placeName;
  }

  String? get address {
    final formatted = place?.formattedAddress?.trim() ?? '';
    if (formatted.isNotEmpty) return formatted;
    final city = place?.city?.trim() ?? '';
    return city.isEmpty ? null : city;
  }
}

class PlaceSummary {
  const PlaceSummary({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.formattedAddress,
    required this.city,
    required this.primaryCategory,
  });

  final String id;
  final String name;
  final double? latitude;
  final double? longitude;
  final String? formattedAddress;
  final String? city;
  final String? primaryCategory;
}

class PinList {
  const PinList({
    required this.id,
    required this.name,
    required this.icon,
    required this.parentId,
    required this.archivedAt,
  });

  final String id;
  final String name;
  final String icon;
  final String? parentId;
  final DateTime? archivedAt;

  bool get isSublist => parentId != null;
}

class PinTag {
  const PinTag({
    required this.id,
    required this.name,
    required this.slug,
    required this.color,
  });

  final String id;
  final String name;
  final String slug;
  final String? color;
}

/// Lists and tags in the workspace, plus the signed-in person's pins.
class Library {
  const Library({
    required this.tenantId,
    required this.pins,
    required this.lists,
    required this.tags,
  });

  final String tenantId;
  final List<Pin> pins;
  final List<PinList> lists;
  final List<PinTag> tags;

  static const empty = Library(tenantId: '', pins: [], lists: [], tags: []);
}

class NewList {
  const NewList({required this.name, required this.icon, this.parentId});

  final String name;
  final String icon;
  final String? parentId;
}

class NewTag {
  const NewTag(this.name);

  final String name;
}

/// Fields the edit screen can change. Catalog place facts stay put.
class PinUpdate {
  const PinUpdate({
    required this.pinId,
    required this.tenantId,
    required this.customName,
    required this.notes,
    required this.visitStatus,
    required this.rating,
    required this.visitedAt,
    required this.sourceUrl,
    required this.archivedAt,
    required this.listIds,
    required this.tagIds,
    required this.newLists,
    required this.newTags,
  });

  final String pinId;
  final String tenantId;
  final String customName;
  final String notes;
  final String visitStatus;
  final int? rating;
  final DateTime? visitedAt;
  final String sourceUrl;
  final DateTime? archivedAt;
  final Set<String> listIds;
  final Set<String> tagIds;
  final List<NewList> newLists;
  final List<NewTag> newTags;
}

class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

const visitStatuses = ['want_to_go', 'visited', 'favorite'];

String visitStatusLabel(String status) {
  return switch (status) {
    'visited' => 'Visited',
    'favorite' => 'Favorite',
    _ => 'Want to go',
  };
}

String visitStatusEmoji(String status) {
  return switch (status) {
    'visited' => '✅',
    'favorite' => '❤️',
    _ => '🚩',
  };
}

String sourceLabel(String source) {
  return switch (source) {
    'manual' => 'Added in TerraPin',
    'google_takeout' => 'Google Takeout',
    _ => 'Shared link',
  };
}

String importStatusLabel(String status) {
  return switch (status) {
    'enriched' => 'Matched to a place',
    'failed' => 'Could not match a place',
    _ => 'Waiting for a place',
  };
}

/// Emoji of a sharing list. A sublist wins over its parent list.
String? listEmoji(Pin pin) {
  final active = pin.lists.where((list) => list.archivedAt == null).toList();
  for (final list in active) {
    if (list.isSublist && list.icon.trim().isNotEmpty) return list.icon;
  }
  for (final list in active) {
    if (list.icon.trim().isNotEmpty) return list.icon;
  }
  return null;
}

/// Emoji drawn on the map. A sublist wins, then its list. No list is a plain pin.
String markerEmoji(Pin pin) {
  final emoji = listEmoji(pin)?.trim() ?? '';
  return emoji.isEmpty ? '📍' : emoji;
}

String slugify(String name) {
  final slug = name
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'tag' : slug;
}
