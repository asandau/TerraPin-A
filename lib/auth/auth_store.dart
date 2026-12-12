import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local accounts. Enough to exercise register, login, and logout
/// before a server exists. Passwords are stored as a salted hash.
class AuthStore extends ChangeNotifier {
  AuthStore(this._prefs);

  final SharedPreferences _prefs;

  static const _usersKey = 'users';
  static const _sessionKey = 'session_email';

  String? _email;

  String? get email => _email;

  bool get isLoggedIn => _email != null;

  void load() {
    _email = _prefs.getString(_sessionKey);
  }

  Future<String?> register(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    final validation = _validateNewAccount(normalized, password);
    if (validation != null) return validation;

    final users = _readUsers();
    if (users.containsKey(normalized)) {
      return 'An account with that email already exists.';
    }

    final salt = _salt();
    users[normalized] = {'salt': salt, 'hash': _hash(password, salt)};
    await _writeUsers(users);
    await _setSession(normalized);
    return null;
  }

  Future<String?> login(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty || password.isEmpty) {
      return 'Enter your email and password.';
    }

    final user = _readUsers()[normalized];
    if (user == null || user['hash'] != _hash(password, user['salt'] ?? '')) {
      return 'Email or password is wrong.';
    }

    await _setSession(normalized);
    return null;
  }

  Future<void> logout() async {
    await _prefs.remove(_sessionKey);
    _email = null;
    notifyListeners();
  }

  String? _validateNewAccount(String email, String password) {
    if (!_looksLikeEmail(email)) return 'Enter a valid email.';
    if (password.length < 8) return 'Use at least 8 characters.';
    return null;
  }

  bool _looksLikeEmail(String email) {
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email);
  }

  Map<String, Map<String, String>> _readUsers() {
    final raw = _prefs.getString(_usersKey);
    if (raw == null || raw.isEmpty) return {};
    final decoded = jsonDecode(raw);
    if (decoded is! Map) return {};
    return decoded.map((key, value) {
      final record = value is Map ? value : const {};
      return MapEntry(key.toString(), {
        'salt': record['salt']?.toString() ?? '',
        'hash': record['hash']?.toString() ?? '',
      });
    });
  }

  Future<void> _writeUsers(Map<String, Map<String, String>> users) {
    return _prefs.setString(_usersKey, jsonEncode(users));
  }

  Future<void> _setSession(String email) async {
    await _prefs.setString(_sessionKey, email);
    _email = email;
    notifyListeners();
  }

  String _salt() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hash(String password, String salt) {
    return sha256.convert(utf8.encode('$salt:$password')).toString();
  }
}
