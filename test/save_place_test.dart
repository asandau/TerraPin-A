import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';
import 'package:terrapin/pins/save_place_screen.dart';

void main() {
  testWidgets('pasting a maps link saves a pin after a map tap', (tester) async {
    final directory = _MemoryDirectory();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => SavePlaceScreen(
                    library: Library.empty,
                    directory: directory,
                    showMap: false,
                  ),
                ),
              );
            },
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('paste-link')),
      'https://example.com/nope',
    );
    await tester.tap(find.byKey(const Key('parse-link')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('parser-error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('paste-link')),
      'https://www.google.com/maps/place/Cafe+Name',
    );
    await tester.tap(find.byKey(const Key('parse-link')));
    await tester.pumpAndSettle();
    expect(find.text('Cafe Name'), findsWidgets);
    expect(find.textContaining('needs a location'), findsOneWidget);

    await tester.tap(find.byKey(const Key('save-place')));
    await tester.pumpAndSettle();

    expect(directory.saved?.name, 'Cafe Name');
    expect(directory.saved?.mapsUrl, contains('Cafe+Name'));
    expect(directory.saved?.latitude, isNull);
    expect(find.text('Open'), findsOneWidget);
  });
}

class _MemoryDirectory implements PinDirectory {
  SharedDraft? saved;

  @override
  Future<Library> load() async => Library.empty;

  @override
  Future<void> save(PinUpdate update) async {}

  @override
  Future<String> saveShared(SharedDraft draft) async {
    saved = draft;
    return 'pin-1';
  }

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
    return TakeoutImportResult(imported: rows.length, kept: 0);
  }
}
