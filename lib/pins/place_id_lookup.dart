import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terrapin/pins/maps_parse.dart';

class PlaceCandidate {
  const PlaceCandidate({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String id;
  final String name;
  final double? latitude;
  final double? longitude;
}

class PlaceIdLookupResult {
  const PlaceIdLookupResult({
    this.placeId,
    this.candidates = const [],
    this.notice,
  });

  final String? placeId;
  final List<PlaceCandidate> candidates;
  final String? notice;

  bool get needsChoice => candidates.length > 1 && placeId == null;
}

/// A public place with no id in the URL needs Text Search. A private pin
/// and a link that already has an id do not.
bool shouldResolvePlaceId(MapsDraft draft) {
  if (draft.isPrivate) return false;
  final known = draft.googlePlaceId?.trim() ?? '';
  if (known.isNotEmpty) return false;
  return draft.name.trim().isNotEmpty && draft.name != 'Dropped pin';
}

PlaceIdLookupResult placeIdResultFromJson(Object? body) {
  if (body is! Map) {
    return const PlaceIdLookupResult(
      notice: 'Could not look up a Google place id.',
    );
  }
  final rawId = body['placeId']?.toString().trim() ?? '';
  final rawCandidates = body['candidates'];
  final candidates = <PlaceCandidate>[];
  if (rawCandidates is List) {
    for (final item in rawCandidates) {
      if (item is! Map) continue;
      final id = item['id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      candidates.add(
        PlaceCandidate(
          id: id,
          name: item['name']?.toString().trim().isNotEmpty == true
              ? item['name'].toString().trim()
              : 'Place',
          latitude: _number(item['latitude']),
          longitude: _number(item['longitude']),
        ),
      );
    }
  }
  if (candidates.length > 1) {
    return PlaceIdLookupResult(candidates: candidates);
  }
  if (rawId.isNotEmpty) return PlaceIdLookupResult(placeId: rawId);
  if (candidates.length == 1) {
    return PlaceIdLookupResult(placeId: candidates.first.id);
  }
  return const PlaceIdLookupResult();
}

double? _number(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

abstract class PlaceIdLookup {
  Future<PlaceIdLookupResult> resolve(MapsDraft draft);
}

class SkippingPlaceIdLookup implements PlaceIdLookup {
  const SkippingPlaceIdLookup();

  @override
  Future<PlaceIdLookupResult> resolve(MapsDraft draft) async {
    if (draft.isPrivate) return const PlaceIdLookupResult();
    final known = draft.googlePlaceId?.trim() ?? '';
    if (known.isEmpty) return const PlaceIdLookupResult();
    return PlaceIdLookupResult(placeId: known);
  }
}

class SupabasePlaceIdLookup implements PlaceIdLookup {
  SupabasePlaceIdLookup(this._client);

  final SupabaseClient _client;

  @override
  Future<PlaceIdLookupResult> resolve(MapsDraft draft) async {
    if (!shouldResolvePlaceId(draft)) {
      return const SkippingPlaceIdLookup().resolve(draft);
    }
    try {
      final response = await _client.functions.invoke(
        'resolve-place-id',
        body: {
          'name': draft.name,
          'latitude': draft.latitude,
          'longitude': draft.longitude,
          'isPrivate': draft.isPrivate,
        },
      );
      return placeIdResultFromJson(response.data);
    } on FunctionException catch (error) {
      final details = error.details?.toString() ?? '';
      if (details.isNotEmpty) {
        return PlaceIdLookupResult(notice: details);
      }
      return const PlaceIdLookupResult(
        notice: 'Could not look up a Google place id.',
      );
    } catch (_) {
      return const PlaceIdLookupResult(
        notice: 'Could not look up a Google place id.',
      );
    }
  }
}
