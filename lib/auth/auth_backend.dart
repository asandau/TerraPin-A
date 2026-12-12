import 'package:flutter/foundation.dart';

/// Result of register or login. A notice is not a failure: the account
/// exists, and the person still has to confirm their email.
class AuthResult {
  const AuthResult.ok() : error = null, notice = null;

  const AuthResult.error(this.error) : notice = null;

  const AuthResult.notice(this.notice) : error = null;

  final String? error;
  final String? notice;
}

/// Where accounts live. The screens talk to [AuthStore], which forwards here.
abstract class AuthBackend extends ChangeNotifier {
  String? get email;

  bool get isLoggedIn;

  Future<AuthResult> register(String email, String password);

  Future<AuthResult> login(String email, String password);

  Future<void> logout();

  /// Short label for the signed-in workspace, or null when none exists.
  Future<String?> workspaceLabel();
}
