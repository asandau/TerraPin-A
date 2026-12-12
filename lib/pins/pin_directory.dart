import 'package:terrapin/pins/pin_models.dart';

class PinDirectoryException implements Exception {
  PinDirectoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A new pin from paste, a share sheet, or Takeout.
class SharedDraft {
  const SharedDraft({
    required this.name,
    required this.mapsUrl,
    required this.latitude,
    required this.longitude,
    required this.isPrivate,
    required this.note,
    required this.rating,
    required this.listIds,
    required this.tagIds,
    required this.newLists,
    required this.newTags,
    this.googlePlaceId,
    this.googleCid,
    this.source = 'share_link',
  });

  final String name;
  final String mapsUrl;
  final double? latitude;
  final double? longitude;
  final bool isPrivate;
  final String? googlePlaceId;
  final String? googleCid;
  final String note;
  final int? rating;
  final Set<String> listIds;
  final Set<String> tagIds;
  final List<NewList> newLists;
  final List<NewTag> newTags;
  final String source;
}

class TakeoutPlace {
  const TakeoutPlace({
    required this.name,
    required this.mapsUrl,
    required this.latitude,
    required this.longitude,
    required this.note,
    required this.isPrivate,
    this.listName,
    this.googlePlaceId,
    this.googleCid,
  });

  final String name;
  final String mapsUrl;
  final double? latitude;
  final double? longitude;
  final String note;
  final bool isPrivate;
  final String? listName;
  final String? googlePlaceId;
  final String? googleCid;

  Map<String, Object?> toJson() {
    return {
      'name': name,
      'mapsUrl': mapsUrl,
      'latitude': latitude,
      'longitude': longitude,
      'note': note,
      'isPrivate': isPrivate,
      'listName': listName ?? '',
      'googlePlaceId': googlePlaceId ?? '',
      'googleCid': googleCid ?? '',
    };
  }
}

class TakeoutImportResult {
  const TakeoutImportResult({required this.imported, required this.kept});

  final int imported;
  final int kept;
}

/// Loads and saves the signed-in person's places.
abstract class PinDirectory {
  Future<Library> load();

  Future<void> save(PinUpdate update);

  /// Inserts a pin. Returns the pin id. An existing link is kept as-is.
  Future<String> saveShared(SharedDraft draft);

  Future<void> createList(NewList list);

  Future<void> updateList({
    required String id,
    required String name,
    required String icon,
  });

  Future<void> deleteList(String id);

  Future<void> renameTag({required String id, required String name});

  Future<TakeoutImportResult> importTakeout(List<TakeoutPlace> rows);
}
