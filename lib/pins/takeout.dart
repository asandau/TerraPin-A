import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:terrapin/pins/maps_parse.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';

class TakeoutFile {
  const TakeoutFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// Reads a Takeout zip into places. CSV file names and KML map names
/// become lists. A second import matches on the Maps URL.
List<TakeoutPlace> readTakeoutZip(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final files = <TakeoutFile>[];
  for (final entry in archive) {
    if (!entry.isFile) continue;
    final name = entry.name;
    final data = entry.content;
    if (name.toLowerCase().endsWith('.kmz')) {
      files.addAll(_kmzFiles(name, data));
    } else {
      files.add(TakeoutFile(name: name, bytes: data));
    }
  }
  return readTakeoutFiles(files);
}

List<TakeoutFile> _kmzFiles(String name, List<int> bytes) {
  try {
    final inner = ZipDecoder().decodeBytes(bytes);
    return [
      for (final entry in inner)
        if (entry.isFile)
          TakeoutFile(
            name: '$name/${entry.name}',
            bytes: entry.content,
          ),
    ];
  } on Object {
    return const [];
  }
}

List<TakeoutPlace> readTakeoutFiles(List<TakeoutFile> files) {
  final rows = <TakeoutPlace>[];
  for (final file in files) {
    final lower = file.name.toLowerCase();
    if (lower.endsWith('.csv')) {
      rows.addAll(_csv(file));
    } else if (lower.endsWith('.json')) {
      rows.addAll(_json(file));
    } else if (lower.endsWith('.kml')) {
      rows.addAll(_kml(file));
    }
  }
  return rows;
}

List<TakeoutPlace> _csv(TakeoutFile file) {
  final text = utf8.decode(file.bytes, allowMalformed: true);
  final lines = const LineSplitter().convert(text);
  if (lines.isEmpty) return const [];
  final header = _csvCells(lines.first).map((cell) => cell.toLowerCase()).toList();
  final titleAt = header.indexOf('title');
  final urlAt = header.indexOf('url');
  if (titleAt < 0 || urlAt < 0) return const [];
  final noteAt = header.indexOf('note');
  final listName = _stem(file.name);
  final rows = <TakeoutPlace>[];
  for (final line in lines.skip(1)) {
    if (line.trim().isEmpty) continue;
    final cells = _csvCells(line);
    final title = _at(cells, titleAt);
    final url = _at(cells, urlAt);
    if (title.isEmpty && url.isEmpty) continue;
    rows.add(
      TakeoutPlace(
        name: title.isEmpty ? 'Untitled place' : title,
        mapsUrl: url.isEmpty ? _syntheticUrl(title, null, null) : url,
        latitude: null,
        longitude: null,
        note: noteAt < 0 ? '' : _at(cells, noteAt),
        isPrivate: false,
        listName: listName,
      ),
    );
  }
  return rows;
}

List<TakeoutPlace> _json(TakeoutFile file) {
  final decoded = jsonDecode(utf8.decode(file.bytes, allowMalformed: true));
  if (decoded is! Map) return const [];
  final features = decoded['features'];
  if (features is! List) return const [];
  final rows = <TakeoutPlace>[];
  for (final feature in features) {
    if (feature is! Map) continue;
    final properties = feature['properties'];
    final props = properties is Map ? properties : const {};
    final geometry = feature['geometry'];
    final point = _point(geometry);
    final name = _jsonName(props) ?? 'Untitled place';
    final url = _jsonUrl(props);
    rows.add(
      TakeoutPlace(
        name: name,
        mapsUrl: url.isEmpty ? _syntheticUrl(name, point?.$1, point?.$2) : url,
        latitude: point?.$1,
        longitude: point?.$2,
        note: '',
        isPrivate: false,
        listName: null,
      ),
    );
  }
  return rows;
}

List<TakeoutPlace> _kml(TakeoutFile file) {
  final text = utf8.decode(file.bytes, allowMalformed: true);
  final document = RegExp(
    r'<Document\b[^>]*>\s*<name>(.*?)</name>',
    dotAll: true,
  ).firstMatch(text);
  final listName = _xmlText(document?.group(1) ?? '') ?? _stem(file.name);
  final rows = <TakeoutPlace>[];
  final marks = RegExp(r'<Placemark\b[^>]*>(.*?)</Placemark>', dotAll: true);
  for (final mark in marks.allMatches(text)) {
    final body = mark.group(1) ?? '';
    final name = _xmlText(RegExp(r'<name>(.*?)</name>', dotAll: true).firstMatch(body)?.group(1) ?? '');
    final coords = RegExp(
      r'<coordinates>\s*([-\d.]+)\s*,\s*([-\d.]+)',
    ).firstMatch(body);
    final latitude = double.tryParse(coords?.group(2) ?? '');
    final longitude = double.tryParse(coords?.group(1) ?? '');
    final point = _keep(latitude, longitude);
    final urlMatch = RegExp(r'https?://[^\s<"]+').firstMatch(body);
    final url = urlMatch?.group(0) ?? '';
    final placeName = name ?? 'Untitled place';
    rows.add(
      TakeoutPlace(
        name: placeName,
        mapsUrl: url.isEmpty
            ? _syntheticUrl(placeName, point?.$1, point?.$2)
            : url,
        latitude: point?.$1,
        longitude: point?.$2,
        note: '',
        isPrivate: false,
        listName: listName,
      ),
    );
  }
  return rows;
}

(double, double)? _point(Object? geometry) {
  if (geometry is! Map) return null;
  final coordinates = geometry['coordinates'];
  if (coordinates is! List || coordinates.length < 2) return null;
  final longitude = coordinates[0];
  final latitude = coordinates[1];
  if (longitude is! num || latitude is! num) return null;
  return _keep(latitude.toDouble(), longitude.toDouble());
}

(double, double)? _keep(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return null;
  if (latitude == 0 && longitude == 0) return null;
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    return null;
  }
  return (latitude, longitude);
}

String? _jsonName(Map props) {
  final location = props['location'];
  if (location is Map) {
    final name = location['name']?.toString().trim() ?? '';
    if (name.isNotEmpty) return name;
  }
  for (final key in ['Title', 'title', 'name']) {
    final value = props[key]?.toString().trim() ?? '';
    if (value.isNotEmpty) return value;
  }
  return null;
}

String _jsonUrl(Map props) {
  for (final key in [
    'Google Maps URL',
    'google_maps_url',
    'URL',
    'url',
    'mapsUrl',
  ]) {
    final value = props[key]?.toString().trim() ?? '';
    if (value.startsWith('http')) return value;
  }
  return '';
}

String _stem(String path) {
  final slash = path.replaceAll('\\', '/');
  final base = slash.split('/').last;
  final dot = base.lastIndexOf('.');
  final stem = dot <= 0 ? base : base.substring(0, dot);
  return stem.trim().isEmpty ? 'Imported' : stem.trim();
}

String _at(List<String> cells, int index) {
  if (index < 0 || index >= cells.length) return '';
  return cells[index].trim();
}

List<String> _csvCells(String line) {
  final cells = <String>[];
  final buffer = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final char = line[i];
    if (char == '"') {
      if (quoted && i + 1 < line.length && line[i + 1] == '"') {
        buffer.write('"');
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (char == ',' && !quoted) {
      cells.add(buffer.toString());
      buffer.clear();
    } else {
      buffer.write(char);
    }
  }
  cells.add(buffer.toString());
  return cells;
}

String? _xmlText(String raw) {
  final text = raw
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();
  return text.isEmpty ? null : text;
}

String _syntheticUrl(String name, double? latitude, double? longitude) {
  final slug = slugify(name);
  if (latitude == null || longitude == null) return 'takeout://$slug';
  return 'takeout://$slug/$latitude,$longitude';
}

/// Runs Maps URLs through the parser when they are real links.
/// A synthetic Takeout key is left as-is. Parser failures keep the row.
Future<List<TakeoutPlace>> enrichTakeoutRows(
  List<TakeoutPlace> rows, {
  RedirectLookup? follow,
}) async {
  final enriched = <TakeoutPlace>[];
  for (final row in rows) {
    if (!row.mapsUrl.startsWith('http')) {
      enriched.add(row);
      continue;
    }
    try {
      final draft = await parseMapsShare(
        url: row.mapsUrl,
        title: row.name,
        follow: follow ?? (_) async => null,
      );
      enriched.add(
        TakeoutPlace(
          name: row.name.trim().isEmpty ? draft.name : row.name,
          mapsUrl: row.mapsUrl,
          latitude: draft.latitude ?? row.latitude,
          longitude: draft.longitude ?? row.longitude,
          note: row.note,
          isPrivate: draft.isPrivate,
          listName: row.listName,
          googlePlaceId: draft.googlePlaceId,
          googleCid: draft.googleCid,
        ),
      );
    } on MapsParseException {
      enriched.add(row);
    }
  }
  return enriched;
}
