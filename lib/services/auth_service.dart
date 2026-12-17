import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'laravel_api_service.dart';

class AuthResult {
  final bool success;
  final String? message;
  final String? email;

  const AuthResult({
    required this.success,
    this.message,
    this.email,
  });
}

class AuthService extends ChangeNotifier {
  static final AuthService _instance = AuthService._internal();
  static AuthService get instance => _instance;

  AuthService._internal();

  static const String _prefKeyLoggedIn = 'auth_is_logged_in';
  static const String _prefKeyEmail = 'auth_user_email';
  static const String _prefKeyName = 'auth_user_name';

  bool _isAuthenticated = false;
  String? _currentUserEmail;
  String? _currentUserName;
  bool _isInitialized = false;

  bool get isAuthenticated => _isAuthenticated;
  String? get currentUserEmail => _currentUserEmail;
  String? get currentUserName => _currentUserName ?? 'Operator Smart City';
  bool get isInitialized => _isInitialized;

  // Preset dummy credentials for testing before real database is connected
  static const Map<String, String> dummyAccounts = {
    'user@gmail.com': 'pass1234',
    'admin@tegal.go.id': 'admin123',
    'operator@tegal.go.id': 'tegal2026',
  };

  /// Initialize auth state from SharedPreferences (Auto-Login)
  Future<void> init() async {
    if (_isInitialized) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _isAuthenticated = prefs.getBool(_prefKeyLoggedIn) ?? false;
      _currentUserEmail = prefs.getString(_prefKeyEmail);
      _currentUserName = prefs.getString(_prefKeyName);
      _isInitialized = true;
      notifyListeners();
    } catch (e) {
      debugPrint('[AuthService] Init error: $e');
      _isAuthenticated = false;
      _isInitialized = true;
    }
  }

  /// Login authentication method (terhubung ke API Laravel /api/mobile/login)
  Future<AuthResult> login({
    required String email,
    required String password,
  }) async {
    final cleanIdentifier = email.trim();
    final cleanPassword = password.trim();

    // 1. Basic validation
    if (cleanIdentifier.isEmpty) {
      return const AuthResult(
        success: false,
        message: 'Silakan masukkan username atau email kamu',
      );
    }

    if (cleanPassword.isEmpty) {
      return const AuthResult(
        success: false,
        message: 'Silakan masukkan password',
      );
    }

    if (cleanPassword.length < 4) {
      return const AuthResult(
        success: false,
        message: 'Password minimal 4 karakter',
      );
    }

    // 2. Autentikasi ke API Laravel (/api/mobile/login)
    final apiRes = await LaravelApiService.login(
      identifier: cleanIdentifier,
      password: cleanPassword,
    );

    if (!apiRes.success) {
      return AuthResult(
        success: false,
        message: apiRes.message,
      );
    }

    final resolvedUsername = apiRes.username ?? cleanIdentifier.split('@').first;
    final capitalizedName = resolvedUsername.isNotEmpty
        ? '${resolvedUsername[0].toUpperCase()}${resolvedUsername.substring(1)}'
        : 'User';

    // 3. Save session to SharedPreferences for persistent login
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKeyLoggedIn, true);
      await prefs.setString(_prefKeyEmail, cleanIdentifier);
      await prefs.setString(_prefKeyName, capitalizedName);

      _isAuthenticated = true;
      _currentUserEmail = cleanIdentifier;
      _currentUserName = capitalizedName;
      notifyListeners();

      return AuthResult(
        success: true,
        email: cleanIdentifier,
      );
    } catch (e) {
      debugPrint('[AuthService] Save session error: $e');
      return const AuthResult(
        success: false,
        message: 'Gagal menyimpan sesi login ke perangkat',
      );
    }
  }

  /// Logout and clear stored session
  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKeyLoggedIn);
      await prefs.remove(_prefKeyEmail);
      await prefs.remove(_prefKeyName);
    } catch (e) {
      debugPrint('[AuthService] Logout clear error: $e');
    }

    _isAuthenticated = false;
    _currentUserEmail = null;
    _currentUserName = null;
    notifyListeners();
  }
}
