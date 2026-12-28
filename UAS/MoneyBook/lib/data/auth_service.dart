import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:google_sign_in/google_sign_in.dart';

import 'ledger_repository.dart';

class AuthService {
  static final String baseUrl = const String.fromEnvironment(
    'MONEYBOOK_API_URL',
    defaultValue: kDebugMode ? 'http://10.0.2.2:8000/api' : '',
  ).trim().replaceFirst(RegExp(r'/+$'), '');

  Uri _api(String path) {
    final url = Uri.tryParse(baseUrl);
    if (url == null || url.host.isEmpty || url.userInfo.isNotEmpty ||
        url.hasQuery || url.hasFragment ||
        (url.scheme != 'https' && (url.scheme != 'http' || !kDebugMode))) {
      throw Exception('Alamat server belum dikonfigurasi. Build release memerlukan URL API HTTPS.');
    }
    return Uri.parse('$baseUrl$path');
  }

  Future<http.Response> _post(
    String path,
    Map<String, Object?> data, {
    Duration timeout = _timeout,
  }) async {
    try {
      return await http.post(_api(path), headers: _headers,
          body: jsonEncode(data)).timeout(timeout);
    } on TimeoutException {
      throw Exception('Server belum merespons. Periksa koneksi dan alamat API.');
    } on http.ClientException {
      throw Exception('Server tidak dapat dihubungi. Periksa koneksi dan alamat API.');
    }
  }

  Map<String, dynamic> _json(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // A proxy or web server can send HTML in place of the API response.
    }
    throw Exception('Respons server tidak valid (HTTP ${response.statusCode}). Periksa alamat API.');
  }
  static const googleClientId = String.fromEnvironment('MONEYBOOK_GOOGLE_CLIENT_ID');
  static Future<void>? _googleInitialization;
  static bool get supportsGoogleLogin =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> loginWithGoogle() async {
    if (!supportsGoogleLogin || googleClientId.trim().isEmpty) {
      throw Exception('Google Sign-In belum dikonfigurasi pada build ini.');
    }
    final signIn = GoogleSignIn.instance;
    try {
      await (_googleInitialization ??= signIn.initialize(serverClientId: googleClientId));
    } catch (_) {
      _googleInitialization = null;
      throw Exception('Konfigurasi Google Sign-In belum berhasil. Periksa Client ID.');
    }
    try {
      final account = await signIn.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw Exception('Identitas Google tidak tersedia. Periksa konfigurasi OAuth.');
      }
      final response = await _post('/auth/google', {
        'id_token': token,
        'device_name': 'MoneyBook Android',
      }, timeout: const Duration(seconds: 30));
      await _handleAuthResponse(response);
      return true;
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) return false;
      throw Exception('Google Sign-In gagal. Periksa akun Google, koneksi, dan konfigurasi OAuth.');
    }
  }

  static const _timeout = Duration(seconds: 12);

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _tokenKey = 'moneybook_auth_token';

  static final serverScope = sha256
      .convert(utf8.encode(baseUrl))
      .toString()
      .substring(0, 16);
  static final _sessionKey = 'moneybook_session_v2_$serverScope';
  static final _accountsKey = 'moneybook_recent_accounts_$serverScope';
  String? _token;
  int? _accountId;
  String? _email;
  VoidCallback? onExpired;

  int? get accountId => _accountId;
  String? get email => _email;
  List<String> recentEmails = const [];
  bool _initialized = false;

  String? get token => _token;

  bool get isLoggedIn => _token != null && _token!.isNotEmpty;

  Future<void> initialize() async {
    if (_initialized) return;
    final session = await _storage.read(key: _sessionKey);
    final accounts = await _storage.read(key: _accountsKey);
    if (accounts != null) {
      recentEmails = (jsonDecode(accounts) as List)
          .whereType<String>()
          .toList();
    }
    if (session != null) {
      final data = jsonDecode(session) as Map<String, dynamic>;
      _token = data['token'] as String?;
      _accountId = data['id'] as int?;
      _email = data['email'] as String?;
    } else {
      // Older sessions had no owner recorded. Require sign-in to establish it.
      await _storage.delete(key: _tokenKey);
    }
    _initialized = true;
  }

  Map<String, String> get _headers => {
    'Accept': 'application/json',
    'Content-Type': 'application/json',
    if (isLoggedIn) 'Authorization': 'Bearer $_token',
  };

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final response = await _post('/auth/login', {
      'email': email.trim().toLowerCase(),
      'password': password,
      'device_name': 'MoneyBook Android',
    });
    return _handleAuthResponse(response);
  }

  Future<String> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final response = await _post('/auth/register', {
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'password_confirmation': passwordConfirmation,
      'device_name': 'MoneyBook Android',
    }, timeout: const Duration(seconds: 30));
    final data = _json(response);
    if (response.statusCode == 202 ||
        (response.statusCode == 503 && data['code'] == 'verification_delivery_failed')) {
      return data['message']?.toString() ?? 'Periksa email untuk verifikasi.';
    }
    throw Exception(_errorMessage(data));
  }

  Future<String> resendVerification(String email, String password) async {
    final response = await _post('/auth/resend-verification', {
      'email': email.trim().toLowerCase(),
      'password': password,
    }, timeout: const Duration(seconds: 30));
    final data = _json(response);
    if (response.statusCode == 200 || response.statusCode == 202) {
      return data['message'] as String;
    }
    throw Exception(_errorMessage(data));
  }

  Future<Map<String, dynamic>> _handleAuthResponse(
    http.Response response,
  ) async {
    final data = _json(response);

    if (response.statusCode == 200 || response.statusCode == 201) {
      final receivedToken = data['token'] as String?;

      if (receivedToken == null || receivedToken.isEmpty) {
        throw Exception('Token autentikasi tidak ditemukan.');
      }

      final user = data['user'] as Map<String, dynamic>;
      final id = user['id'] as int;
      final email = user['email'] as String;
      final recent = [
        email,
        ...recentEmails.where((e) => e != email),
      ].take(6).toList();
      await _storage.write(key: _accountsKey, value: jsonEncode(recent));
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode({'id': id, 'email': email, 'token': receivedToken}),
      );
      recentEmails = recent;
      _accountId = id;
      _email = email;
      _token = receivedToken;
      return data;
    }

    throw Exception(_errorMessage(data));
  }

  String _errorMessage(Map<String, dynamic> data) {
    final errors = data['errors'];

    if (errors is Map) {
      final messages = errors.values
          .expand((value) => value is List ? value : [value])
          .join('\n');

      return messages;
    }

    return data['message']?.toString() ?? 'Autentikasi gagal.';
  }

  Future<int> syncPending(SqliteLedgerRepository repository) async {
    final tokenAtStart = _token;
    final headers = _headers;
    if (tokenAtStart == null || repository.accountId != _accountId) return 0;
    final pending = await repository.pendingSyncChanges(limit: 50);
    if (pending.isEmpty || _token != tokenAtStart) return 0;

    final response = await http
        .post(
          _api('/sync/push'),
          headers: headers,
          body: jsonEncode({
            'operations': pending.map((change) => change.toJson()).toList(),
          }),
        )
        .timeout(_timeout);

    if (response.statusCode == 401 || response.statusCode == 403) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }
    if (response.statusCode != 200) {
      throw Exception(
        'Sinkronisasi belum berhasil. Perubahan tetap tersimpan di perangkat.',
      );
    }

    final data = _json(response);
    final accepted = (data['accepted_operation_ids'] as List? ?? const [])
        .whereType<String>()
        .toList();
    await repository.acknowledgeSyncChanges(accepted);
    return accepted.length;
  }

  Future<Map<String, dynamic>> getMe() async {
    if (!isLoggedIn) {
      throw Exception('Silakan login terlebih dahulu.');
    }

    final tokenAtStart = _token;
    final response = await http
        .get(_api('/auth/me'), headers: _headers)
        .timeout(_timeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    if (response.statusCode == 401 || response.statusCode == 403) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }

    throw Exception('Gagal mengambil informasi akun.');
  }

  Future<void> requestPasswordReset(
    String email, {
    required String language,
  }) async {
    final response = await _post('/auth/forgot-password', {
      'email': email.trim().toLowerCase(),
      'language': language,
    }, timeout: const Duration(seconds: 30));
    if (response.statusCode != 202) {
      throw Exception(
        'Permintaan belum berhasil. Periksa email atau coba lagi nanti.',
      );
    }
  }

  Future<void> changePassword(
    String current,
    String password,
    String confirmation,
  ) async {
    final tokenAtStart = _token;
    final response = await http
        .post(
          _api('/auth/change-password'),
          headers: _headers,
          body: jsonEncode({
            'current_password': current,
            'password': password,
            'password_confirmation': confirmation,
          }),
        )
        .timeout(_timeout);
    if (response.statusCode == 401 || response.statusCode == 403) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }
    if (response.statusCode == 204) {
      await _clearToken();
      return;
    }
    if (response.statusCode == 422) {
      final data = _json(response);
      throw Exception(data['message'] ?? 'Periksa kata sandi.');
    }
    throw Exception('Kata sandi belum bisa diperbarui.');
  }

  Future<void> logout() async {
    final headers = _headers;
    final hadSession = isLoggedIn;
    await _clearToken();
    if (_googleInitialization != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Local MoneyBook and server sessions are still cleared independently.
      }
    }
    if (hadSession) {
      final response = await http
          .post(_api('/auth/logout'), headers: headers)
          .timeout(_timeout);
      if (response.statusCode >= 400 && response.statusCode != 401) {
        throw Exception('Server belum mengakhiri sesi.');
      }
    }
  }

  Future<void> _expire(String? tokenAtStart) async {
    if (tokenAtStart == null || tokenAtStart != _token) return;
    await _clearToken();
    onExpired?.call();
  }

  Future<void> _clearToken() async {
    await _storage.delete(key: _sessionKey);
    _token = null;
    _accountId = null;
    _email = null;
  }
}
