import 'package:flutter_test/flutter_test.dart';
import 'package:terrapin/pins/maps_links.dart';
import 'package:terrapin/pins/pin_codec.dart';
import 'package:terrapin/pins/pin_filters.dart';
import 'package:terrapin/pins/pin_models.dart';

void main() {
  test('search uses tags and names, not notes or sharing lists', () {
    final tagged = _pin(
      id: 'cafe',
      notes: 'window seat',
      tags: const [
        PinTag(id: 'quiet', name: 'quiet', slug: 'quiet', color: null),
      ],
      lists: const [
        PinList(
          id: 'cafes',
          name: 'Cafes',
          icon: '☕',
          parentId: null,
          archivedAt: null,
        ),
      ],
    );
    final named = _pin(id: 'Park');

    expect(
      applyPinFilter([
        tagged,
      ], const PinFilter(query: 'quiet')).map((pin) => pin.id),
      ['cafe'],
    );
    expect(applyPinFilter([tagged], const PinFilter(query: 'window')), isEmpty);
    expect(
      applyPinFilter([
        tagged,
      ], const PinFilter(noteQuery: 'window seat')).map((pin) => pin.id),
      ['cafe'],
    );
    expect(applyPinFilter([tagged], const PinFilter(query: 'cafes')), isEmpty);
    expect(
      applyPinFilter([
        named,
      ], const PinFilter(query: 'park')).map((pin) => pin.id),
      ['Park'],
    );
  });

  test('tags require every selected tag and rating drops blanks', () {
    final quiet = _pin(
      id: 'quiet',
      rating: 4,
      tags: const [
        PinTag(id: 'quiet', name: 'quiet', slug: 'quiet', color: null),
        PinTag(id: 'wifi', name: 'wifi', slug: 'wifi', color: null),
      ],
    );
    final loud = _pin(
      id: 'loud',
      rating: null,
      tags: const [PinTag(id: 'wifi', name: 'wifi', slug: 'wifi', color: null)],
    );

    final matched = applyPinFilter([
      quiet,
      loud,
    ], const PinFilter(tagIds: {'quiet', 'wifi'}, minRating: 4));

    expect(matched.map((pin) => pin.id), ['quiet']);
  });

  test('a half-star minimum keeps only higher ratings', () {
    final four = _pin(id: 'four', rating: 4);
    final five = _pin(id: 'five', rating: 5);

    expect(
      applyPinFilter([
        four,
        five,
      ], const PinFilter(minRating: 3.5)).map((pin) => pin.id),
      ['four', 'five'],
    );
    expect(
      applyPinFilter([
        four,
        five,
      ], const PinFilter(minRating: 4.5)).map((pin) => pin.id),
      ['five'],
    );
  });

  test('distance keeps the nearest and the slider reaches 100 km', () {
    final near = _pin(
      id: 'near',
      latitude: 52.52,
      longitude: 13.40,
      notes: 'window seat',
    );
    final far = _pin(id: 'far', latitude: 48.13, longitude: 11.58);
    final none = _pin(id: 'none');
    const origin = GeoPoint(52.52, 13.405);

    expect(
      applyPinFilter(
        [far, none, near],
        const PinFilter(radiusMeters: 5000),
        origin: origin,
      ).map((pin) => pin.id),
      ['near'],
    );
    expect(radiusMetersFromSlider(0), isNull);
    expect(sliderFromRadiusMeters(null), 0);
    expect(radiusMetersFromSlider(1), closeTo(maxFilterRadiusMeters, 1));
    expect(sliderFromRadiusMeters(maxFilterRadiusMeters), closeTo(1, 0.001));
  });

  test('the map pin uses the sublist emoji, or a plain pin', () {
    final pin = _pin(
      id: 'cafe',
      lists: const [
        PinList(
          id: 'cafes',
          name: 'Cafes',
          icon: '☕',
          parentId: null,
          archivedAt: null,
        ),
        PinList(
          id: 'wifi',
          name: 'Wifi',
          icon: '💻',
          parentId: 'cafes',
          archivedAt: null,
        ),
      ],
    );

    expect(listEmoji(pin), '💻');
    expect(markerEmoji(pin), '💻');
    expect(markerEmoji(_pin(id: 'plain')), '📍');
    expect(visitStatusEmoji('favorite'), '❤️');
    expect(visitStatusEmoji('visited'), '✅');
  });

  test('a parent list filter includes its sublists', () {
    final parent = _pin(
      id: 'parent',
      lists: const [
        PinList(
          id: 'cafes',
          name: 'Cafes',
          icon: '☕',
          parentId: null,
          archivedAt: null,
        ),
      ],
    );
    final child = _pin(
      id: 'child',
      lists: const [
        PinList(
          id: 'wifi',
          name: 'Wifi',
          icon: '💻',
          parentId: 'cafes',
          archivedAt: null,
        ),
      ],
    );
    final other = _pin(id: 'other');
    const lists = [
      PinList(
        id: 'cafes',
        name: 'Cafes',
        icon: '☕',
        parentId: null,
        archivedAt: null,
      ),
      PinList(
        id: 'wifi',
        name: 'Wifi',
        icon: '💻',
        parentId: 'cafes',
        archivedAt: null,
      ),
    ];

    expect(
      applyPinFilter(
        [parent, child, other],
        const PinFilter(listId: 'cafes'),
        lists: lists,
      ).map((pin) => pin.id),
      ['parent', 'child'],
    );
    expect(
      applyPinFilter(
        [parent, child, other],
        const PinFilter(listId: 'wifi'),
        lists: lists,
      ).map((pin) => pin.id),
      ['child'],
    );
  });

  test('navigate URL aims Google Maps at the pin', () {
    final pin = _pin(id: 'cafe', latitude: 52.52, longitude: 13.405);
    final uri = navigateUri(pin, 'walking');

    expect(uri.scheme, 'https');
    expect(uri.host, 'www.google.com');
    expect(uri.path, '/maps/dir/');
    expect(uri.queryParameters['destination'], '52.52,13.405');
    expect(uri.queryParameters['travelmode'], 'walking');
    expect(uri.queryParameters['dir_action'], 'navigate');
    expect(uri.queryParameters['api'], '1');
  });

  test('open uses the stored link, then coordinates', () {
    final linked = _pin(
      id: 'linked',
      sourceUrl: 'https://maps.app.goo.gl/abc',
      latitude: 1,
      longitude: 2,
    );
    final coords = _pin(id: 'coords', latitude: 1, longitude: 2);

    expect(openInMapsUri(linked).toString(), 'https://maps.app.goo.gl/abc');
    expect(openInMapsUri(coords)!.queryParameters['query'], '1.0,2.0');
    expect(openInMapsUri(_pin(id: 'blank')), isNull);
  });

  test('rows become a pin with its sublist emoji source', () {
    final pin = pinFromRow({
      'id': 'pin-1',
      'custom_name': null,
      'notes': 'quiet',
      'visit_status': 'favorite',
      'personal_rating': 5,
      'visited_at': null,
      'source': 'share_link',
      'source_url': 'https://maps.app.goo.gl/abc',
      'import_status': 'enriched',
      'created_at': '2026-01-02T00:00:00Z',
      'archived_at': null,
      'places': {
        'id': 'place-1',
        'name': 'Cafe',
        'latitude': 52.52,
        'longitude': 13.405,
        'formatted_address': 'Berlin',
        'city': 'Berlin',
        'primary_category': 'Cafe',
      },
      'list_pins': [
        {
          'lists': {
            'id': 'wifi',
            'name': 'Wifi',
            'icon': '💻',
            'parent_id': 'cafes',
            'archived_at': null,
          },
        },
      ],
      'pin_tags': [
        {
          'tags': {
            'id': 'quiet',
            'name': 'quiet',
            'slug': 'quiet',
            'color': null,
          },
        },
      ],
    });

    expect(pin.displayName, 'Cafe');
    expect(pin.needsLocation, isFalse);
    expect(listEmoji(pin), '💻');
    expect(pin.tags.single.name, 'quiet');
    expect(
      tenantIdFromMemberships([
        {
          'tenant_id': 'team',
          'tenants': {'type': 'team'},
        },
        {
          'tenant_id': 'me',
          'tenants': {'type': 'personal'},
        },
      ]),
      'me',
    );
  });
}

Pin _pin({
  required String id,
  String notes = '',
  int? rating,
  double? latitude,
  double? longitude,
  String? sourceUrl,
  List<PinTag> tags = const [],
  List<PinList> lists = const [],
}) {
  return Pin(
    id: id,
    customName: null,
    notes: notes,
    visitStatus: 'want_to_go',
    rating: rating,
    visitedAt: null,
    source: 'share_link',
    sourceUrl: sourceUrl,
    importStatus: latitude == null ? 'pending_enrichment' : 'enriched',
    createdAt: DateTime.utc(2026, 1, 2),
    archivedAt: null,
    place: PlaceSummary(
      id: 'place-$id',
      name: id,
      latitude: latitude,
      longitude: longitude,
      formattedAddress: null,
      city: null,
      primaryCategory: null,
    ),
    lists: lists,
    tags: tags,
  );
}
