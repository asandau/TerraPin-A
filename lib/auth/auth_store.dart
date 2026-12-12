import 'package:flutter/foundation.dart';
import 'package:terrapin/auth/auth_backend.dart';

/// Session the screens listen to. The backend is Supabase in the app
/// and a fake in widget tests.
class AuthStore extends ChangeNotifier {
  AuthStore(this._backend) {
    _backend.addListener(notifyListeners);
  }

  final AuthBackend _backend;

  String? get email => _backend.email;

  bool get isLoggedIn => _backend.isLoggedIn;

  Future<AuthResult> register(String email, String password) {
    return _backend.register(email, password);
  }

  Future<AuthResult> login(String email, String password) {
    return _backend.login(email, password);
  }

  Future<void> logout() => _backend.logout();

  Future<String?> workspaceLabel() => _backend.workspaceLabel();

  @override
  void dispose() {
    _backend.removeListener(notifyListeners);
    _backend.dispose();
    super.dispose();
  }
}
