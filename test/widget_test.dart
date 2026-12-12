import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terrapin/auth/auth_store.dart';
import 'package:terrapin/main.dart';

void main() {
  testWidgets('register, see hello world, then log out', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthStore(prefs)..load();

    await tester.pumpWidget(TerraPinApp(auth: auth));

    expect(find.text('Log in'), findsWidgets);
    expect(find.text('Hello world'), findsNothing);

    await tester.tap(find.byKey(const Key('toggle-mode')));
    await tester.pump();

    await tester.enterText(find.byKey(const Key('email')), 'ada@example.com');
    await tester.enterText(find.byKey(const Key('password')), 'password1');
    await tester.enterText(find.byKey(const Key('confirm')), 'password1');
    await tester.tap(find.byKey(const Key('submit')));
    await tester.pumpAndSettle();

    expect(find.text('Hello world'), findsOneWidget);
    expect(find.text('ada@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('logout')));
    await tester.pumpAndSettle();

    expect(find.text('Hello world'), findsNothing);
    expect(find.text('Log in'), findsWidgets);
  });
}
