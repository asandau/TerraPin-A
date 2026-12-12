import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoSearchTextField, CupertinoSlidingSegmentedControl;
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/auth/auth_backend.dart';
import 'package:terrapin/auth/auth_store.dart';
import 'package:terrapin/pins/grok_filter.dart';
import 'package:terrapin/pins/pin_filters.dart';
import 'package:terrapin/pins/organizer_screen.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';

void main() {
  testWidgets('search narrows the list and edit shows the note', (
    tester,
  ) async {
    final auth = AuthStore(_QuietAuth());
    final pins = _MemoryPins();

    await tester.pumpWidget(
      MaterialApp(
        home: OrganizerScreen(
          auth: auth,
          directory: pins,
          initialView: OrganizerView.list,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cafe'), findsOneWidget);
    expect(find.text('Park'), findsOneWidget);
    expect(find.byKey(const Key('navigate-cafe')), findsOneWidget);
    expect(find.byKey(const Key('navigate-park')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('search')), 'window');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Cafe'), findsOneWidget);
    expect(find.text('Park'), findsNothing);

    await tester.tap(find.byKey(const Key('pin-cafe')));
    await tester.pumpAndSettle();

    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('window seat'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save-pin')));
    await tester.pumpAndSettle();

    expect(pins.saved?.pinId, 'cafe');
    expect(pins.saved?.notes, 'window seat');
  });

  testWidgets('filters offer tags, sliders, and status, not sharing lists', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OrganizerScreen(
          auth: AuthStore(_QuietAuth()),
          directory: _MemoryPins(),
          initialView: OrganizerView.list,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('filter')));
    await tester.pumpAndSettle();

    expect(find.text('Tags'), findsOneWidget);
    expect(find.text('# quiet'), findsOneWidget);
    expect(find.text('Sharing'), findsNothing);
    expect(find.text('Cafes'), findsNothing);
    expect(find.byType(Slider), findsNWidgets(2));

    await tester.scrollUntilVisible(
      find.text('Visited'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Want to go'), findsOneWidget);
    expect(find.text('Visited'), findsOneWidget);
    expect(find.text('Favorite'), findsOneWidget);
    expect(find.text('🚩'), findsWidgets);
    expect(find.text('✅'), findsOneWidget);
    expect(find.text('❤️'), findsOneWidget);
  });

  testWidgets('submitting a question applies the filter Grok returns', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OrganizerScreen(
          auth: AuthStore(_QuietAuth()),
          directory: _MemoryPins(),
          questions: _QuietAsk(),
          initialView: OrganizerView.list,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('search')), 'quiet places');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('quiet · 4 and up'), findsOneWidget);
    expect(find.text('Cafe'), findsNothing);
    expect(find.text('Park'), findsNothing);
    expect(find.text('Nothing matches'), findsOneWidget);
  });

  testWidgets('ios uses the system search field and sliding map switch', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    await tester.pumpWidget(
      MaterialApp(
        home: OrganizerScreen(
          auth: AuthStore(_QuietAuth()),
          directory: _MemoryPins(),
          initialView: OrganizerView.list,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(CupertinoSearchTextField), findsOneWidget);
    expect(find.byType(CupertinoSlidingSegmentedControl<OrganizerView>), findsOneWidget);
    expect(find.text('Map'), findsOneWidget);
  });
}

class _QuietAsk implements QuestionInterpreter {
  @override
  Future<AskedFilter> interpret({
    required String question,
    required List<PinTag> tags,
  }) async {
    return const AskedFilter(
      filter: PinFilter(tagIds: {'quiet'}, minRating: 4),
      summary: 'quiet · 4 and up',
    );
  }
}

class _QuietAuth extends AuthBackend {
  @override
  String? get email => 'ada@example.com';

  @override
  bool get isLoggedIn => true;

  @override
  Future<AuthResult> register(String email, String password) async =>
      const AuthResult.ok();

  @override
  Future<AuthResult> login(String email, String password) async =>
      const AuthResult.ok();

  @override
  Future<void> logout() async {}

  @override
  Future<String?> workspaceLabel() async => null;
}

class _MemoryPins implements PinDirectory {
  PinUpdate? saved;

  @override
  Future<Library> load() async {
    return Library(
      tenantId: 'tenant',
      lists: const [
        PinList(
          id: 'cafes',
          name: 'Cafes',
          icon: '☕',
          parentId: null,
          archivedAt: null,
        ),
      ],
      tags: const [
        PinTag(id: 'quiet', name: 'quiet', slug: 'quiet', color: null),
      ],
      pins: [
        _sample('cafe', 'Cafe', 'window seat'),
        _sample('park', 'Park', 'long walk'),
      ],
    );
  }

  @override
  Future<void> save(PinUpdate update) async {
    saved = update;
  }

  @override
  Future<String> saveShared(SharedDraft draft) async => 'saved';

  @override
  Future<void> createList(NewList list) async {}

  @override
  Future<void> updateList({
    required String id,
    required String name,
    required String icon,
  }) async {}

  @override
  Future<void> deleteList(String id) async {}

  @override
  Future<void> renameTag({required String id, required String name}) async {}

  @override
  Future<TakeoutImportResult> importTakeout(List<TakeoutPlace> rows) async {
    return const TakeoutImportResult(imported: 0, kept: 0);
  }
}

Pin _sample(String id, String name, String notes) {
  return Pin(
    id: id,
    customName: null,
    notes: notes,
    visitStatus: 'want_to_go',
    rating: 4,
    visitedAt: null,
    source: 'manual',
    sourceUrl: null,
    importStatus: 'enriched',
    createdAt: DateTime.utc(2026, 1, 2),
    archivedAt: null,
    place: PlaceSummary(
      id: 'place-$id',
      name: name,
      latitude: 52.5,
      longitude: 13.4,
      formattedAddress: 'Berlin',
      city: 'Berlin',
      primaryCategory: null,
    ),
    lists: const [],
    tags: id == 'cafe'
        ? const [
            PinTag(id: 'window', name: 'window', slug: 'window', color: null),
          ]
        : const [],
  );
}
