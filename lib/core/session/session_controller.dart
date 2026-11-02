import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/token_store.dart';
import '../api/upcx_api.dart';
import '../models/models.dart';

enum SessionStatus { unknown, offline, signedOut, signedIn }

class SessionController extends ChangeNotifier {
  SessionController({required this.api, required this.tokens}) {
    api.onUnauthorized = _expire;
    api.onTermsRequired = _requireTerms;
  }

  final UpcxApi api;
  final TokenStore tokens;
  SessionStatus status = SessionStatus.unknown;
  final _statusChanges = ValueNotifier(SessionStatus.unknown);

  /// Fires only when [status] changes, which is all the router's redirect
  /// reads. Running it for other changes could undo a pop made right after them.
  Listenable get statusChanges => _statusChanges;
  Profile? me;

  /// Set when the terms must be put in front of the student: a session began
  /// without them, or the API refused an action for lack of them.
  bool termsPrompt = false;

  /// Set once this device deleted its account, so the access screen can say so.
  bool accountDeleted = false;

  Future<void> restore() async {
    api.token ??= await tokens.read();
    if (api.token == null) {
      return _set(SessionStatus.signedOut);
    }
    try {
      me = Profile.fromJson(await api.call('/auth/me') as Map<String, dynamic>);
      _enter();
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
    _enter();
  }

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final data = await api.call('/me/profile', method: 'PUT', body: body);
    me = Profile.fromJson(Map<String, dynamic>.from(data as Map));
    notifyListeners();
  }

  /// Records the acceptance of the terms this build shows.
  Future<void> acceptTerms() async {
    await api.call(
      '/me/terms',
      method: 'POST',
      body: {'version': currentTermsVersion},
    );
    me = me?.withTermsAccepted(true);
    termsPrompt = false;
    notifyListeners();
  }

  Future<String> requestDeletionCode() async {
    final result = await api.call('/me/deletion/code', method: 'POST');
    return (result as Map)['challengeId'] as String;
  }

  /// The API closes every session of the account, so there is nothing to sign
  /// out of afterwards.
  Future<void> deleteAccount(String challengeId, String code) async {
    await api.call(
      '/me/deletion',
      method: 'POST',
      body: {'challengeId': challengeId, 'code': code},
    );
    await _forget();
    accountDeleted = true;
    _set(SessionStatus.signedOut);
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

  void _enter() {
    termsPrompt = me?.termsAccepted == false;
    accountDeleted = false;
    _set(SessionStatus.signedIn);
  }

  void _requireTerms() {
    if (status != SessionStatus.signedIn) {
      return;
    }
    me = me?.withTermsAccepted(false);
    termsPrompt = true;
    notifyListeners();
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
    termsPrompt = false;
    await tokens.delete();
  }

  void _set(SessionStatus next) {
    status = next;
    _statusChanges.value = next;
    notifyListeners();
  }

  @override
  void dispose() {
    api.onUnauthorized = null;
    api.onTermsRequired = null;
    _statusChanges.dispose();
    super.dispose();
  }
}
