import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../constants/app_constants.dart';
import '../models/auth_response.dart';
import 'database.dart';

class AuthService {
  final String baseUrl;
  final FlutterSecureStorage _storage;

  static const String _sessionKey = 'session_id';
  static const String _accountKey = 'account_email';

  AuthService({
    this.baseUrl = AppConstants.apiBaseUrl,
    FlutterSecureStorage? storage,
  }) : _storage =
           storage ?? const FlutterSecureStorage(aOptions: AndroidOptions());

  // Register new user
  Future<String> register(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'email': email, 'password': password}),
    );

    if (response.statusCode == 201) {
      final authResponse = AuthResponse.fromJson(json.decode(response.body));
      await _activateAccount(email);
      await _storage.write(key: _sessionKey, value: authResponse.sessionId);
      return authResponse.sessionId;
    } else if (response.statusCode == 409) {
      throw Exception('User already exists');
    } else if (response.statusCode == 400) {
      final error = json.decode(response.body);
      throw Exception(error['error'] ?? 'Invalid input');
    } else {
      throw Exception('Registration failed');
    }
  }

  // Login existing user
  Future<String> login(String email, String password) async {
    final response = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'email': email, 'password': password}),
    );

    if (response.statusCode == 200) {
      final authResponse = AuthResponse.fromJson(json.decode(response.body));
      await _activateAccount(email);
      await _storage.write(key: _sessionKey, value: authResponse.sessionId);
      return authResponse.sessionId;
    } else if (response.statusCode == 401) {
      throw Exception('Invalid email or password');
    } else if (response.statusCode == 400) {
      final error = json.decode(response.body);
      throw Exception(error['error'] ?? 'Invalid input');
    } else {
      throw Exception('Login failed');
    }
  }

  // Logout user
  Future<void> logout() async {
    final sessionId = await getSessionId();
    if (sessionId != null) {
      try {
        await http.post(
          Uri.parse('$baseUrl/auth/logout'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({'session_id': sessionId}),
        );
      } catch (e) {
        // Ignore errors, just clear local session
      }
    }
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _accountKey);
    await DatabaseService().clearAll();
  }

  // Get current session ID
  Future<String?> getSessionId() async {
    return await _storage.read(key: _sessionKey);
  }

  // Check if user is logged in
  Future<bool> isLoggedIn() async {
    final sessionId = await getSessionId();
    return sessionId != null && sessionId.isNotEmpty;
  }

  // Clear session (for testing or forced logout)
  Future<void> clearSession() async {
    await _storage.delete(key: _sessionKey);
  }

  /// Clears credentials and local account data after the server rejects a
  /// session. Network failures must use a different path and keep both.
  Future<void> invalidateSession() async {
    await _storage.delete(key: _sessionKey);
    await _storage.delete(key: _accountKey);
    await DatabaseService().clearAll();
  }

  Future<void> _activateAccount(String email) async {
    final account = email.trim().toLowerCase();
    final previousAccount = await _storage.read(key: _accountKey);
    if (previousAccount != account) {
      await DatabaseService().clearAll();
    }
    await _storage.write(key: _accountKey, value: account);
  }
}
