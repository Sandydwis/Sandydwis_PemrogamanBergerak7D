import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'ledger_repository.dart';

class AuthService {
  static const String baseUrl = String.fromEnvironment(
    'MONEYBOOK_API_URL',
    defaultValue: 'http://10.0.2.2:8000/api',
  );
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
    final response = await http
        .post(
          Uri.parse('$baseUrl/auth/login'),
          headers: _headers,
          body: jsonEncode({
            'email': email.trim(),
            'password': password,
            'device_name': 'MoneyBook Android',
          }),
        )
        .timeout(_timeout);

    return _handleAuthResponse(response);
  }

  Future<Map<String, dynamic>> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
  }) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/auth/register'),
          headers: _headers,
          body: jsonEncode({
            'name': name.trim(),
            'email': email.trim(),
            'password': password,
            'password_confirmation': passwordConfirmation,
            'device_name': 'MoneyBook Android',
          }),
        )
        .timeout(_timeout);

    return _handleAuthResponse(response);
  }

  Future<Map<String, dynamic>> _handleAuthResponse(
    http.Response response,
  ) async {
    final data = jsonDecode(response.body) as Map<String, dynamic>;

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

    final errors = data['errors'];

    if (errors is Map) {
      final messages = errors.values
          .expand((value) => value is List ? value : [value])
          .join('\n');

      throw Exception(messages);
    }

    throw Exception(data['message'] ?? 'Autentikasi gagal.');
  }

  Future<int> syncPending(SqliteLedgerRepository repository) async {
    final tokenAtStart = _token;
    final headers = _headers;
    if (tokenAtStart == null || repository.accountId != _accountId) return 0;
    final pending = await repository.pendingSyncChanges(limit: 50);
    if (pending.isEmpty || _token != tokenAtStart) return 0;

    final response = await http
        .post(
          Uri.parse('$baseUrl/sync/push'),
          headers: headers,
          body: jsonEncode({
            'operations': pending.map((change) => change.toJson()).toList(),
          }),
        )
        .timeout(_timeout);

    if (response.statusCode == 401) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }
    if (response.statusCode != 200) {
      throw Exception(
        'Sinkronisasi belum berhasil. Perubahan tetap tersimpan di perangkat.',
      );
    }

    final data = jsonDecode(response.body) as Map<String, dynamic>;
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
        .get(Uri.parse('$baseUrl/auth/me'), headers: _headers)
        .timeout(_timeout);

    if (response.statusCode == 200) {
      return jsonDecode(response.body) as Map<String, dynamic>;
    }

    if (response.statusCode == 401) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }

    throw Exception('Gagal mengambil informasi akun.');
  }

  Future<void> requestPasswordReset(
    String email, {
    required String language,
  }) async {
    final response = await http
        .post(
          Uri.parse('$baseUrl/auth/forgot-password'),
          headers: _headers,
          body: jsonEncode({'email': email.trim(), 'language': language}),
        )
        .timeout(_timeout);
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
          Uri.parse('$baseUrl/auth/change-password'),
          headers: _headers,
          body: jsonEncode({
            'current_password': current,
            'password': password,
            'password_confirmation': confirmation,
          }),
        )
        .timeout(_timeout);
    if (response.statusCode == 401) {
      await _expire(tokenAtStart);
      throw Exception('Sesi berakhir. Silakan login kembali.');
    }
    if (response.statusCode == 204) {
      await _clearToken();
      return;
    }
    if (response.statusCode == 422) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      throw Exception(data['message'] ?? 'Periksa kata sandi.');
    }
    throw Exception('Kata sandi belum bisa diperbarui.');
  }

  Future<void> logout() async {
    final headers = _headers;
    final hadSession = isLoggedIn;
    await _clearToken();
    if (hadSession) {
      final response = await http
          .post(Uri.parse('$baseUrl/auth/logout'), headers: headers)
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
