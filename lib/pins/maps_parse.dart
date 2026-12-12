import 'package:http/http.dart' as http;

/// A Maps link turned into a draft. [mapsUrl] is the link the person sent.
class MapsDraft {
  const MapsDraft({
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.mapsUrl,
    required this.needsLocation,
    required this.isPrivate,
    this.googlePlaceId,
    this.googleCid,
  });

  final String name;
  final double? latitude;
  final double? longitude;
  final String mapsUrl;
  final bool needsLocation;
  final bool isPrivate;
  final String? googlePlaceId;
  final String? googleCid;
}

class MapsParseException implements Exception {
  MapsParseException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Returns the next hop, or null when [uri] is the final page.
typedef RedirectLookup = Future<Uri?> Function(Uri uri);

const maxMapsRedirectHops = 5;

final _linkPattern = RegExp(r'https?://[^\s<>"\]]+', caseSensitive: false);
final _coordPair = RegExp(
  r'^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$',
);
final _atCoords = RegExp(r'@(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)');
final _pinCoords = RegExp(r'!3d(-?\d+(?:\.\d+)?)!4d(-?\d+(?:\.\d+)?)');
final _placeIdInData = RegExp(r'(?:!1s|%211s)(ChIJ[A-Za-z0-9_-]+)');
final _cidPair = RegExp(r'(0x[0-9a-fA-F]+:0x[0-9a-fA-F]+)');

/// Reads a share or a paste. The original link is kept; coordinates come
/// from the expanded URL. Redirects stay on Google hosts and send no cookies.
Future<MapsDraft> parseMapsShare({
  String url = '',
  String text = '',
  String title = '',
  RedirectLookup? follow,
}) async {
  final original = _firstLink(url, text);
  if (original == null) {
    throw MapsParseException('Paste a Google Maps link.');
  }
  final start = _parseUri(original);
  if (start == null) {
    throw MapsParseException('That is not a Google Maps link.');
  }

  final resolved = await _resolve(start, follow ?? followGoogleRedirect);
  final raw = resolved.toString();
  final placeId = _placeId(resolved, raw);
  final cidMatch = _cidPair.firstMatch(raw);
  final placeName = _placeName(resolved);
  final coords = _coordinates(resolved, raw);
  final named = placeName != null;

  final displayName = placeName ?? _cleanTitle(title) ?? (coords == null ? null : 'Dropped pin');
  if (displayName == null || displayName.isEmpty) {
    throw MapsParseException('That link has no place.');
  }

  final privateSpot = !named && placeId == null && coords != null;
  return MapsDraft(
    name: displayName,
    latitude: coords?.latitude,
    longitude: coords?.longitude,
    mapsUrl: original,
    needsLocation: coords == null,
    isPrivate: privateSpot,
    googlePlaceId: privateSpot ? null : placeId,
    googleCid: cidMatch?.group(1),
  );
}

/// One redirect hop. A new client is used each time, so no cookie is kept.
Future<Uri?> followGoogleRedirect(Uri uri) async {
  final client = http.Client();
  try {
    final request = http.Request('GET', uri);
    request.followRedirects = false;
    request.headers['User-Agent'] = 'TerraPin/1.0';
    final response = await client.send(request);
    await response.stream.drain<void>();
    if (response.statusCode < 300 || response.statusCode >= 400) return null;
    final location = response.headers['location'];
    if (location == null || location.isEmpty) return null;
    return uri.resolve(location);
  } finally {
    client.close();
  }
}

bool allowedGoogleHost(String host) {
  final normalized = host.toLowerCase().replaceAll(RegExp(r'\.$'), '');
  if (normalized == 'goo.gl' || normalized.endsWith('.goo.gl')) return true;
  final labels = normalized.split('.');
  final googleAt = labels.lastIndexOf('google');
  if (googleAt < 0 || googleAt == labels.length - 1) return false;
  final suffix = labels.sublist(googleAt + 1);
  if (suffix.length == 1 && _isTld(suffix[0])) return true;
  if (suffix.length == 2 &&
      const {'co', 'com', 'ac', 'org', 'net', 'gov'}.contains(suffix[0]) &&
      _isCountry(suffix[1])) {
    return true;
  }
  return false;
}

String? _firstLink(String url, String text) {
  final direct = url.trim();
  if (direct.isNotEmpty) return _stripTrailing(direct);
  final match = _linkPattern.firstMatch(text);
  if (match == null) return null;
  return _stripTrailing(match.group(0)!);
}

String _stripTrailing(String value) {
  return value.replaceFirst(RegExp(r'[),.;]+$'), '');
}

Uri? _parseUri(String raw) {
  final withScheme = raw.contains('://') ? raw : 'https://$raw';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) return null;
  return uri;
}

Future<Uri> _resolve(Uri start, RedirectLookup follow) async {
  var current = start;
  var hops = 0;
  while (true) {
    final consent = _unwrapConsent(current);
    if (consent != null) {
      if (!allowedGoogleHost(consent.host)) {
        throw MapsParseException('That link leaves Google Maps.');
      }
      hops++;
      if (hops > maxMapsRedirectHops) {
        throw MapsParseException('That link redirected too many times.');
      }
      current = consent;
      continue;
    }
    if (!allowedGoogleHost(current.host)) {
      throw MapsParseException('That is not a Google Maps link.');
    }
    if (!_mightRedirect(current)) return current;
    final next = await follow(current);
    if (next == null) return current;
    hops++;
    if (hops > maxMapsRedirectHops) {
      throw MapsParseException('That link redirected too many times.');
    }
    current = next;
  }
}

bool _mightRedirect(Uri uri) {
  final host = uri.host.toLowerCase();
  if (host == 'goo.gl' || host.endsWith('.goo.gl')) return true;
  if (uri.path == '/url' && uri.queryParameters.containsKey('q')) return true;
  return false;
}

Uri? _unwrapConsent(Uri uri) {
  final host = uri.host.toLowerCase();
  final consent = host == 'consent.google.com' ||
      host.endsWith('.consent.google.com') ||
      host.startsWith('consent.google.');
  if (!consent) return null;
  final next = uri.queryParameters['continue'];
  if (next == null || next.isEmpty) {
    throw MapsParseException('That link leaves Google Maps.');
  }
  final parsed = Uri.tryParse(next);
  if (parsed == null || parsed.host.isEmpty) {
    throw MapsParseException('That link leaves Google Maps.');
  }
  return parsed;
}

class _Point {
  const _Point(this.latitude, this.longitude);

  final double latitude;
  final double longitude;
}

_Point? _coordinates(Uri uri, String raw) {
  final pin = _pinCoords.firstMatch(raw) ?? _pinCoords.firstMatch(Uri.decodeFull(raw));
  if (pin != null) {
    return _accepted(pin.group(1)!, pin.group(2)!);
  }
  final at = _atCoords.firstMatch(uri.path) ?? _atCoords.firstMatch(raw);
  if (at != null) {
    final point = _accepted(at.group(1)!, at.group(2)!);
    if (point != null) return point;
  }
  for (final key in ['q', 'query', 'll', 'center']) {
    final value = uri.queryParameters[key];
    if (value == null) continue;
    final pair = _coordPair.firstMatch(value);
    if (pair == null) continue;
    final point = _accepted(pair.group(1)!, pair.group(2)!);
    if (point != null) return point;
  }
  return null;
}

_Point? _accepted(String latText, String lngText) {
  final latitude = double.tryParse(latText);
  final longitude = double.tryParse(lngText);
  if (latitude == null || longitude == null) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  if (latitude == 0 && longitude == 0) return null;
  return _Point(latitude, longitude);
}

String? _placeName(Uri uri) {
  final decodedPath = uri.path.replaceAll('+', ' ');
  final place = RegExp(r'/maps/place/([^/]+)').firstMatch(decodedPath);
  if (place != null) {
    final name = _decode(place.group(1)!);
    if (name.isNotEmpty && _coordPair.firstMatch(name) == null) return name;
  }
  for (final key in ['q', 'query']) {
    final value = uri.queryParameters[key]?.trim() ?? '';
    if (value.isEmpty || value.startsWith('place_id:')) continue;
    if (_coordPair.hasMatch(value)) continue;
    return value;
  }
  return null;
}

String? _placeId(Uri uri, String raw) {
  for (final key in ['query_place_id', 'place_id']) {
    final value = uri.queryParameters[key];
    if (value != null && value.startsWith('ChIJ')) return value;
  }
  for (final key in ['q', 'query']) {
    final value = uri.queryParameters[key] ?? '';
    if (value.startsWith('place_id:ChIJ')) {
      return value.substring('place_id:'.length);
    }
  }
  return _placeIdInData.firstMatch(raw)?.group(1);
}

String _decode(String value) {
  try {
    return Uri.decodeComponent(value).trim();
  } on ArgumentError {
    return value.trim();
  }
}

String? _cleanTitle(String title) {
  final trimmed = title.trim();
  return trimmed.isEmpty ? null : trimmed;
}

bool _isTld(String label) {
  return RegExp(r'^[a-z]{2,24}$').hasMatch(label);
}

bool _isCountry(String label) {
  return RegExp(r'^[a-z]{2}$').hasMatch(label);
}
