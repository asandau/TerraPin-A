import 'package:flutter_test/flutter_test.dart';
import 'package:terrapin/pins/maps_parse.dart';
import 'package:terrapin/pins/place_id_lookup.dart';

void main() {
  test('a known place id and a private pin skip search', () {
    final known = MapsDraft(
      name: 'Cafe',
      latitude: 1,
      longitude: 2,
      mapsUrl: 'https://maps.example',
      needsLocation: false,
      isPrivate: false,
      googlePlaceId: 'ChIJknown',
    );
    final dropped = MapsDraft(
      name: 'Dropped pin',
      latitude: 1,
      longitude: 2,
      mapsUrl: 'https://maps.example',
      needsLocation: false,
      isPrivate: true,
    );
    final named = MapsDraft(
      name: 'Cafe',
      latitude: null,
      longitude: null,
      mapsUrl: 'https://maps.example',
      needsLocation: true,
      isPrivate: false,
    );

    expect(shouldResolvePlaceId(known), isFalse);
    expect(shouldResolvePlaceId(dropped), isFalse);
    expect(shouldResolvePlaceId(named), isTrue);
  });

  test('several place ids ask the person to choose', () {
    final result = placeIdResultFromJson({
      'candidates': [
        {'id': 'ChIJa', 'name': 'One', 'latitude': 1, 'longitude': 2},
        {'id': 'ChIJb', 'name': 'Two', 'latitude': 3, 'longitude': 4},
      ],
    });
    expect(result.needsChoice, isTrue);
    expect(result.candidates.map((item) => item.id), ['ChIJa', 'ChIJb']);
  });

  test('one place id is stored', () {
    final result = placeIdResultFromJson({'placeId': 'ChIJonly'});
    expect(result.placeId, 'ChIJonly');
    expect(result.needsChoice, isFalse);
  });
}
