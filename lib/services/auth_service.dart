import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService extends ChangeNotifier {
  static const String _loggedInKey = 'vybeon_logged_in';
  static const String _nameKey = 'vybeon_user_name';
  static const String _emailKey = 'vybeon_user_email';
  static const String _providerKey = 'vybeon_auth_provider';
  static const String _accountsKey = 'vybeon_registered_accounts';
  static const String _ytCookieKey = 'vybeon_yt_cookie';
  static const String _ytSapisidKey = 'vybeon_yt_sapisid';

  bool _isLoggedIn = false;
  String _userName = 'Guest Listener';
  String _userEmail = '';
  String _provider = 'guest';
  String _ytCookie = '';
  String _ytSapisid = '';

  bool get isLoggedIn => _isLoggedIn;
  String get userName => _userName;
  String get userEmail => _userEmail;
  String get provider => _provider;
  bool get hasYouTubeSession =>
      _ytCookie.isNotEmpty && _ytSapisid.isNotEmpty;

  String get userInitial =>
      _userName.trim().isNotEmpty ? _userName.trim()[0].toUpperCase() : 'V';

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _isLoggedIn = prefs.getBool(_loggedInKey) ?? false;
    _userName = prefs.getString(_nameKey) ?? 'Guest Listener';
    _userEmail = prefs.getString(_emailKey) ?? '';
    _provider = prefs.getString(_providerKey) ?? 'guest';
    _ytCookie = prefs.getString(_ytCookieKey) ?? '';
    _ytSapisid = prefs.getString(_ytSapisidKey) ?? '';
    notifyListeners();
  }

  /// Generates YouTube Music Innertube SAPISIDHASH Authorization headers.
  Map<String, String> buildYouTubeAuthHeaders({
    String origin = 'https://music.youtube.com',
  }) {
    if (!hasYouTubeSession) return const {};
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final raw = '$ts $_ytSapisid $origin';
    final digest = sha1.convert(utf8.encode(raw)).toString();
    return {
      'Cookie': _ytCookie,
      'Authorization': 'SAPISIDHASH ${ts}_$digest',
      'X-Origin': origin,
    };
  }

  Future<void> saveYouTubeSession({
    required String cookieHeader,
    required String sapisid,
    String? displayName,
  }) async {
    _ytCookie = cookieHeader;
    _ytSapisid = sapisid;
    _isLoggedIn = true;
    _userName = (displayName != null && displayName.trim().isNotEmpty)
        ? displayName.trim()
        : 'Google Listener';
    _userEmail = 'Connected to YouTube Music';
    _provider = 'google_yt';

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_ytCookieKey, _ytCookie);
    await prefs.setString(_ytSapisidKey, _ytSapisid);
    await _persist();
    notifyListeners();
  }

  Future<void> disconnectYouTube() async {
    _ytCookie = '';
    _ytSapisid = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_ytCookieKey);
    await prefs.remove(_ytSapisidKey);
    if (_provider == 'google_yt') {
      _userEmail = '';
      _provider = 'guest';
      await _persist();
    }
    notifyListeners();
  }

  String _hashPassword(String email, String password) {
    final bytes = utf8.encode('${email.toLowerCase().trim()}::$password');
    var hash = 0x811c9dc5;
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16);
  }

  Future<Map<String, dynamic>> _loadAccounts(SharedPreferences prefs) async {
    final raw = prefs.getString(_accountsKey);
    if (raw == null || raw.isEmpty) return {};
    return jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> signUpWithEmail({
    required String displayName,
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final accounts = await _loadAccounts(prefs);

    if (accounts.containsKey(normalizedEmail)) {
      throw Exception('An account with this email already exists. Please log in.');
    }

    accounts[normalizedEmail] = {
      'name': displayName.trim(),
      'passwordHash': _hashPassword(normalizedEmail, password),
    };
    await prefs.setString(_accountsKey, jsonEncode(accounts));

    _isLoggedIn = true;
    _userName = displayName.trim();
    _userEmail = normalizedEmail;
    _provider = 'email';
    await _persist();
    notifyListeners();
  }

  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final prefs = await SharedPreferences.getInstance();
    final accounts = await _loadAccounts(prefs);

    final record = accounts[normalizedEmail] as Map<String, dynamic>?;
    if (record == null) {
      throw Exception('No account found for this email. Please sign up first.');
    }

    final expectedHash = record['passwordHash'] as String? ?? '';
    if (expectedHash != _hashPassword(normalizedEmail, password)) {
      throw Exception('Incorrect password. Please try again.');
    }

    _isLoggedIn = true;
    _userName = (record['name'] as String?) ?? normalizedEmail.split('@').first;
    _userEmail = normalizedEmail;
    _provider = 'email';
    await _persist();
    notifyListeners();
  }

  Future<void> continueAsGuest() async {
    _isLoggedIn = true;
    _userName = 'Guest';
    _userEmail = '';
    _provider = 'guest';
    await _persist();
    notifyListeners();
  }

  Future<void> signOut() async {
    _isLoggedIn = false;
    _userEmail = '';
    _ytCookie = '';
    _ytSapisid = '';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_loggedInKey, false);
    await prefs.remove(_ytCookieKey);
    await prefs.remove(_ytSapisidKey);
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_loggedInKey, _isLoggedIn);
    await prefs.setString(_nameKey, _userName);
    await prefs.setString(_emailKey, _userEmail);
    await prefs.setString(_providerKey, _provider);
  }
}
