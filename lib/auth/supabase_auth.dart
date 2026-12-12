import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:terrapin/auth/auth_backend.dart';
import 'package:terrapin/auth/auth_messages.dart';
import 'package:terrapin/auth/workspace_label.dart';

/// Email and password accounts on Supabase Auth.
///
/// The password never lands in `public.users`. A database trigger creates
/// that row, the personal workspace, and the owner membership.
class SupabaseAuth extends AuthBackend {
  SupabaseAuth(this._client) {
    _subscription = _client.auth.onAuthStateChange.listen((_) {
      notifyListeners();
    });
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _subscription;

  @override
  String? get email => _client.auth.currentUser?.email;

  @override
  bool get isLoggedIn => _client.auth.currentSession != null;

  @override
  Future<AuthResult> register(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    try {
      final response = await _client.auth.signUp(
        email: normalized,
        password: password,
      );
      final identities = response.user?.identities;
      if (response.user != null && (identities == null || identities.isEmpty)) {
        return const AuthResult.error(
          'An account with that email already exists.',
        );
      }
      if (response.session == null) {
        return const AuthResult.notice(
          'Account created. Log in with the same email and password.',
        );
      }
      return const AuthResult.ok();
    } on AuthException catch (error) {
      return AuthResult.error(messageForAuthException(error));
    }
  }

  @override
  Future<AuthResult> login(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    try {
      await _client.auth.signInWithPassword(
        email: normalized,
        password: password,
      );
      return const AuthResult.ok();
    } on AuthException catch (error) {
      return AuthResult.error(messageForAuthException(error));
    }
  }

  @override
  Future<void> logout() => _client.auth.signOut();

  @override
  Future<String?> workspaceLabel() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return null;

    final rows = await _client
        .from('tenant_memberships')
        .select('tenants(name, type)')
        .eq('user_id', userId);
    return workspaceLabelFromMemberships(rows);
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
