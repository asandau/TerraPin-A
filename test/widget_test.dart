import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:terrapin/auth/auth_backend.dart';
import 'package:terrapin/auth/auth_store.dart';
import 'package:terrapin/main.dart';
import 'package:terrapin/pins/pin_directory.dart';
import 'package:terrapin/pins/pin_models.dart';

void main() {
  testWidgets('register, see hello world, then log out', (tester) async {
    final auth = AuthStore(_FakeAuth());

    await tester.pumpWidget(TerraPinApp(auth: auth, pins: _EmptyPins()));

    expect(find.text('Log in'), findsWidgets);
    expect(find.text('No places yet'), findsNothing);

    await tester.tap(find.byKey(const Key('toggle-mode')));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password1');
    await tester.enterText(find.byKey(const Key('confirm')), 'password1');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(find.text('No places yet'), findsOneWidget);
    expect(find.text('ada@example.com'), findsNothing);

    await tester.tap(find.byKey(const Key('account-menu')));
    await tester.pumpAndSettle();
    expect(find.text('ada@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout')));
    await tester.pumpAndSettle();

    expect(find.text('No places yet'), findsNothing);
    expect(find.text('Log in'), findsWidgets);
  });
}

class _FakeAuth extends AuthBackend {
  String? _email;

  @override
  String? get email => _email;

  @override
  bool get isLoggedIn => _email != null;

  @override
  Future<AuthResult> register(String email, String password) async {
    _email = email.trim().toLowerCase();
    notifyListeners();
    return const AuthResult.ok();
  }

  @override
  Future<AuthResult> login(String email, String password) async {
    _email = email.trim().toLowerCase();
    notifyListeners();
    return const AuthResult.ok();
  }

  @override
  Future<void> logout() async {
    _email = null;
    notifyListeners();
  }

  @override
  Future<String?> workspaceLabel() async => 'Personal workspace';
}

class _EmptyPins implements PinDirectory {
  @override
  Future<Library> load() async => Library.empty;

  @override
  Future<void> save(PinUpdate update) async {}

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
