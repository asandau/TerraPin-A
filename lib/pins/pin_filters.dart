import 'dart:math' as math;

import 'package:terrapin/pins/pin_models.dart';

/// Search and browse filters. Sharing lists are not part of this.
class PinFilter {
  const PinFilter({
    this.query = '',
    this.noteQuery = '',
    this.tagIds = const {},
    this.minRating,
    this.radiusMeters,
    this.visitStatus,
    this.needsLocationOnly = false,
    this.includeArchived = false,
    this.listId,
  });

  final String query;
  final String noteQuery;
  final Set<String> tagIds;
  final double? minRating;
  final double? radiusMeters;
  final String? visitStatus;
  final bool needsLocationOnly;
  final bool includeArchived;
  final String? listId;

  int get activeCount {
    var count = 0;
    if (tagIds.isNotEmpty) count++;
    if (noteQuery.trim().isNotEmpty) count++;
    if (minRating != null) count++;
    if (radiusMeters != null) count++;
    if (visitStatus != null) count++;
    if (needsLocationOnly) count++;
    if (includeArchived) count++;
    if (listId != null) count++;
    return count;
  }

  PinFilter copyWith({
    String? query,
    String? noteQuery,
    Set<String>? tagIds,
    double? minRating,
    bool clearRating = false,
    double? radiusMeters,
    bool clearRadius = false,
    String? visitStatus,
    bool clearVisit = false,
    bool? needsLocationOnly,
    bool? includeArchived,
    String? listId,
    bool clearList = false,
  }) {
    return PinFilter(
      query: query ?? this.query,
      noteQuery: noteQuery ?? this.noteQuery,
      tagIds: tagIds ?? this.tagIds,
      minRating: clearRating ? null : (minRating ?? this.minRating),
      radiusMeters: clearRadius ? null : (radiusMeters ?? this.radiusMeters),
      visitStatus: clearVisit ? null : (visitStatus ?? this.visitStatus),
      needsLocationOnly: needsLocationOnly ?? this.needsLocationOnly,
      includeArchived: includeArchived ?? this.includeArchived,
      listId: clearList ? null : (listId ?? this.listId),
    );
  }
}

const minFilterRadiusMeters = 200.0;
const maxFilterRadiusMeters = 100000.0;

/// Slider position 0 is anywhere. Above that, distance runs from 200 m to 100 km.
double? radiusMetersFromSlider(double position) {
  if (position <= 0) return null;
  final t = position.clamp(0.0, 1.0);
  final logMin = math.log(minFilterRadiusMeters);
  final logMax = math.log(maxFilterRadiusMeters);
  return math.exp(logMin + t * (logMax - logMin));
}

double sliderFromRadiusMeters(double? meters) {
  if (meters == null) return 0;
  final logMin = math.log(minFilterRadiusMeters);
  final logMax = math.log(maxFilterRadiusMeters);
  final clamped = meters.clamp(minFilterRadiusMeters, maxFilterRadiusMeters);
  return ((math.log(clamped) - logMin) / (logMax - logMin))
      .clamp(0.0, 1.0)
      .toDouble();
}

String minRatingLabel(double? rating) {
  if (rating == null || rating <= 0) return 'Any rating';
  final text = rating == rating.roundToDouble()
      ? rating.toStringAsFixed(0)
      : rating.toStringAsFixed(1);
  return '$text and up';
}

/// Newest first, or nearest first while a distance filter is on.
List<Pin> applyPinFilter(
  List<Pin> pins,
  PinFilter filter, {
  GeoPoint? origin,
  List<PinList> lists = const [],
}) {
  final query = filter.query.trim().toLowerCase();
  final noteQuery = filter.noteQuery.trim().toLowerCase();
  final matched = <Pin>[];

  for (final pin in pins) {
    if (!filter.includeArchived && pin.isArchived) continue;
    if (filter.needsLocationOnly && !pin.needsLocation) continue;
    if (filter.visitStatus != null && pin.visitStatus != filter.visitStatus) {
      continue;
    }
    if (filter.minRating != null) {
      final rating = pin.rating;
      if (rating == null || rating < filter.minRating!) continue;
    }
    if (filter.tagIds.isNotEmpty &&
        !filter.tagIds.every((id) => pin.tags.any((tag) => tag.id == id))) {
      continue;
    }
    if (filter.listId != null && !_onList(pin, filter.listId!, lists)) {
      continue;
    }
    if (query.isNotEmpty && !_matchesQuery(pin, query)) continue;
    if (noteQuery.isNotEmpty && !_matchesNote(pin, noteQuery)) continue;
    if (filter.radiusMeters != null) {
      if (origin == null || pin.needsLocation) continue;
      final meters = distanceMeters(
        origin,
        GeoPoint(pin.place!.latitude!, pin.place!.longitude!),
      );
      if (meters > filter.radiusMeters!) continue;
    }
    matched.add(pin);
  }

  if (filter.radiusMeters != null && origin != null) {
    matched.sort((a, b) {
      final aMeters = distanceMeters(
        origin,
        GeoPoint(a.place!.latitude!, a.place!.longitude!),
      );
      final bMeters = distanceMeters(
        origin,
        GeoPoint(b.place!.latitude!, b.place!.longitude!),
      );
      return aMeters.compareTo(bMeters);
    });
    return matched;
  }

  matched.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  return matched;
}

double? distanceToPin(Pin pin, GeoPoint? origin) {
  if (origin == null || pin.needsLocation) return null;
  return distanceMeters(
    origin,
    GeoPoint(pin.place!.latitude!, pin.place!.longitude!),
  );
}

String formatDistance(double meters) {
  if (meters < 950) return '${meters.round()} m';
  final kilometers = meters / 1000;
  if (kilometers < 10) return '${kilometers.toStringAsFixed(1)} km';
  return '${kilometers.round()} km';
}

double distanceMeters(GeoPoint from, GeoPoint to) {
  const earth = 6371000.0;
  final phi1 = from.latitude * math.pi / 180;
  final phi2 = to.latitude * math.pi / 180;
  final dPhi = (to.latitude - from.latitude) * math.pi / 180;
  final dLng = (to.longitude - from.longitude) * math.pi / 180;
  final a =
      math.pow(math.sin(dPhi / 2), 2) +
      math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dLng / 2), 2);
  return 2 * earth * math.asin(math.sqrt(a.toDouble()));
}

bool _onList(Pin pin, String listId, List<PinList> lists) {
  final selected = lists.where((list) => list.id == listId);
  final ids = <String>{listId};
  if (selected.isEmpty || !selected.first.isSublist) {
    for (final list in lists) {
      if (list.parentId == listId) ids.add(list.id);
    }
  }
  return pin.lists.any((list) => ids.contains(list.id));
}

bool _matchesQuery(Pin pin, String query) {
  if (pin.tags.any((tag) => tag.name.toLowerCase().contains(query))) {
    return true;
  }
  return pin.displayName.toLowerCase().contains(query) ||
      pin.placeName.toLowerCase().contains(query);
}

bool _matchesNote(Pin pin, String query) {
  final note = pin.notes.toLowerCase();
  final words = query
      .split(RegExp(r'[^a-z0-9]+'))
      .where((word) => word.length >= 3);
  if (words.isEmpty) return note.contains(query);
  return words.every(note.contains);
}
