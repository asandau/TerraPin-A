import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:terrapin/pins/maps_parse.dart';

void main() {
  final fixtures = jsonDecode(
    File('test/fixtures/maps_share.json').readAsStringSync(),
  ) as List;

  for (final raw in fixtures) {
    final fixture = raw as Map;
    test(fixture['name'] as String, () async {
      final redirects = fixture['redirects'] as Map? ?? {};
      Future<Uri?> follow(Uri uri) async {
        final next = redirects[uri.toString()];
        if (next is! String) return null;
        return Uri.parse(next);
      }

      final error = fixture['error'];
      if (error is String) {
        expect(
          () => parseMapsShare(
            url: fixture['url'] as String? ?? '',
            text: fixture['text'] as String? ?? '',
            title: fixture['title'] as String? ?? '',
            follow: follow,
          ),
          throwsA(isA<MapsParseException>().having((e) => e.message, 'message', error)),
        );
        return;
      }

      final draft = await parseMapsShare(
        url: fixture['url'] as String? ?? '',
        text: fixture['text'] as String? ?? '',
        title: fixture['title'] as String? ?? '',
        follow: follow,
      );
      final expectDraft = fixture['expect'] as Map;
      if (expectDraft.containsKey('name')) {
        expect(draft.name, expectDraft['name']);
      }
      if (expectDraft.containsKey('latitude')) {
        expect(draft.latitude, expectDraft['latitude']);
      }
      if (expectDraft.containsKey('longitude')) {
        expect(draft.longitude, expectDraft['longitude']);
      }
      if (expectDraft.containsKey('mapsUrl')) {
        expect(draft.mapsUrl, expectDraft['mapsUrl']);
      }
      if (expectDraft.containsKey('needsLocation')) {
        expect(draft.needsLocation, expectDraft['needsLocation']);
      }
      if (expectDraft.containsKey('isPrivate')) {
        expect(draft.isPrivate, expectDraft['isPrivate']);
      }
      if (expectDraft.containsKey('googlePlaceId')) {
        expect(draft.googlePlaceId, expectDraft['googlePlaceId']);
      }
      if (expectDraft.containsKey('googleCid')) {
        expect(draft.googleCid, expectDraft['googleCid']);
      }
    });
  }

  test('title is the name when the path has none', () async {
    final draft = await parseMapsShare(
      url: 'https://www.google.com/maps/search/?api=1&query=Cafe',
      title: 'Share title',
      follow: (_) async => null,
    );
    expect(draft.name, 'Cafe');
    expect(draft.needsLocation, isTrue);
  });

  test('a share title names a coordinate-only link', () async {
    final draft = await parseMapsShare(
      url: 'https://maps.google.com/?q=13.4,100.5',
      title: 'Pier',
      follow: (_) async => null,
    );
    expect(draft.name, 'Pier');
    expect(draft.latitude, 13.4);
    expect(draft.longitude, 100.5);
    expect(draft.isPrivate, isTrue);
  });

  test('query_place_id is kept and is not a search', () async {
    final draft = await parseMapsShare(
      url: 'https://www.google.com/maps/place/Cafe/@1.5,2.5,17z?query_place_id=ChIJfromQuery',
      follow: (_) async => null,
    );
    expect(draft.googlePlaceId, 'ChIJfromQuery');
    expect(draft.latitude, 1.5);
    expect(draft.longitude, 2.5);
  });

  test('null island is a missing location', () async {
    final draft = await parseMapsShare(
      url: 'https://www.google.com/maps/place/Cafe+Name/@0,0,17z/data=!3d0!4d0',
      follow: (_) async => null,
    );
    expect(draft.needsLocation, isTrue);
    expect(draft.latitude, isNull);
  });
}
