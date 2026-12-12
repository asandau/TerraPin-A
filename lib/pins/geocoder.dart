import 'package:supabase_flutter/supabase_flutter.dart';

class GeoSuggestion {
  const GeoSuggestion({
    required this.name,
    required this.latitude,
    required this.longitude,
  });

  final String name;
  final double latitude;
  final double longitude;
}

List<GeoSuggestion> suggestionsFromJson(Object? body) {
  final raw = body is Map ? body['suggestions'] : null;
  if (raw is! List) return const [];
  final suggestions = <GeoSuggestion>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final latitude = item['latitude'];
    final longitude = item['longitude'];
    if (latitude is! num || longitude is! num) continue;
    final name = item['name']?.toString().trim() ?? '';
    suggestions.add(
      GeoSuggestion(
        name: name.isEmpty ? 'Place' : name,
        latitude: latitude.toDouble(),
        longitude: longitude.toDouble(),
      ),
    );
  }
  return suggestions;
}

abstract class Geocoder {
  Future<List<GeoSuggestion>> suggest(String query);
}

class DisabledGeocoder implements Geocoder {
  const DisabledGeocoder();

  @override
  Future<List<GeoSuggestion>> suggest(String query) async => const [];
}

class SupabaseGeocoder implements Geocoder {
  SupabaseGeocoder(this._client);

  final SupabaseClient _client;

  @override
  Future<List<GeoSuggestion>> suggest(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final response = await _client.functions.invoke(
      'geocode',
      body: {'q': trimmed},
    );
    return suggestionsFromJson(response.data);
  }
}
