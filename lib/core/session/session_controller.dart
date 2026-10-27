import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/token_store.dart';
import '../api/upcx_api.dart';
import '../models/models.dart';

enum SessionStatus { unknown, offline, signedOut, signedIn }

class SessionController extends ChangeNotifier {
  SessionController({required this.api, required this.tokens}) {
    api.onUnauthorized = _expire;
  }

  final UpcxApi api;
  final TokenStore tokens;
  SessionStatus status = SessionStatus.unknown;
  Profile? me;

  Future<void> restore() async {
    api.token ??= await tokens.read();
    if (api.token == null) {
      return _set(SessionStatus.signedOut);
    }
    try {
      me = Profile.fromJson(await api.call('/auth/me') as Map<String, dynamic>);
      _set(SessionStatus.signedIn);
    } catch (error) {
      if (error is ApiException && error.status == 401) {
        await _forget();
        return _set(SessionStatus.signedOut);
      }
      // Network or server trouble: keep the stored token and let the splash retry.
      _set(SessionStatus.offline);
    }
  }

  Future<String> requestCode(String email) async {
    final result = await api.call(
      '/auth/code',
      method: 'POST',
      body: {'email': email},
    );
    return (result as Map)['challengeId'] as String;
  }

  Future<void> verifyCode(String challengeId, String code) async {
    final result = await api.call(
      '/auth/code/verify',
      method: 'POST',
      body: {'challengeId': challengeId, 'code': code},
    );
    final token = (result as Map)['token'] as String;
    api.token = token;
    await tokens.write(token);
    try {
      me = Profile.fromJson(await api.call('/auth/me') as Map<String, dynamic>);
    } catch (_) {
      await _forget();
      rethrow;
    }
    _set(SessionStatus.signedIn);
  }

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final data = await api.call('/me/profile', method: 'PUT', body: body);
    me = Profile.fromJson(Map<String, dynamic>.from(data as Map));
    notifyListeners();
  }

  Future<void> signOut() async {
    try {
      await api.call('/auth/logout', method: 'POST');
    } catch (_) {
      // The local session is cleared even when the server cannot be reached.
    }
    await _forget();
    _set(SessionStatus.signedOut);
  }

  void _expire() {
    if (status != SessionStatus.signedIn) {
      return;
    }
    unawaited(_forget());
    _set(SessionStatus.signedOut);
  }

  Future<void> _forget() async {
    api.token = null;
    me = null;
    await tokens.delete();
  }

  void _set(SessionStatus next) {
    status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    api.onUnauthorized = null;
    super.dispose();
  }
}
