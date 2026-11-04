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
    unawaited(api.prewarm());
    api.token ??= await tokens.read();
    if (api.token == null) {
      return _set(SessionStatus.signedOut);
    }
    final restoredToken = api.token;
    final cached = _cachedProfile(await api.snapshot('/auth/me'));
    if (cached != null && api.token == restoredToken) {
      me = cached;
      _enter();
      unawaited(_validateRestored(restoredToken!));
      return;
    }
    try {
      final data = await api.call('/auth/me') as Map<String, dynamic>;
      if (api.token != restoredToken) return;
      me = Profile.fromJson(data);
      _enter();
    } catch (error) {
      if (api.token != restoredToken) return;
      if (error is ApiException && error.status == 401) {
        await _forget();
        return _set(SessionStatus.signedOut);
      }
      // Network or server trouble: keep the stored token and let the splash retry.
      _set(SessionStatus.offline);
    }
  }

  /// A snapshot this build cannot read counts as no snapshot, so it can never
  /// leave the student on the splash screen.
  static Profile? _cachedProfile(ApiResponse? cached) {
    if (cached?.data is! Map) return null;
    try {
      return Profile.fromJson(Map<String, dynamic>.from(cached!.data as Map));
    } catch (_) {
      return null;
    }
  }

  Future<void> _validateRestored(String restoredToken) async {
    try {
      final data = await api.call('/auth/me') as Map<String, dynamic>;
      if (api.token != restoredToken) return;
      me = Profile.fromJson(data);
      _enter();
    } catch (error) {
      if (api.token != restoredToken) return;
      if (error is ApiException && error.status == 401) {
        await _forget();
        _set(SessionStatus.signedOut);
      }
      // Offline access retains the last snapshot. Every write is authorized by the API.
    }
  }

  /// Sends no email: only registering and recovering access do.
  Future<void> signIn(String email, String password) async {
    final result = await api.call(
      '/auth/login',
      method: 'POST',
      body: {'email': email, 'password': password},
    );
    final token = (result as Map)['token'] as String;
    api.token = token;
    await tokens.write(token);
    try {
      final data = result['student'] is Map
          ? Map<String, dynamic>.from(result['student'] as Map)
          : Map<String, dynamic>.from(await api.call('/auth/me') as Map);
      me = Profile.fromJson(data);
      await api.saveSnapshot('/auth/me', data);
    } catch (_) {
      await _forget();
      rethrow;
    }
    _enter();
  }

  /// The acceptance counts once the code proves the mailbox is theirs.
  Future<String> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final result = await api.call(
      '/auth/register',
      method: 'POST',
      body: {
        'name': name,
        'email': email,
        'password': password,
        'termsVersion': currentTermsVersion,
      },
    );
    return (result as Map)['challengeId'] as String;
  }

  Future<void> confirmEmail(String challengeId, String code) => api.call(
    '/auth/verify',
    method: 'POST',
    body: {'challengeId': challengeId, 'code': code},
  );

  /// Carrying the previous challenge keeps the name and password of the sign-up.
  Future<String> resendConfirmation(String email, String challengeId) async {
    final result = await api.call(
      '/auth/resend',
      method: 'POST',
      body: {'email': email, 'challengeId': challengeId},
    );
    return (result as Map)['challengeId'] as String;
  }

  Future<String> requestRecovery(String email) async {
    final result = await api.call(
      '/auth/forgot',
      method: 'POST',
      body: {'email': email},
    );
    return (result as Map)['challengeId'] as String;
  }

  /// Also closes every session of the account, including a lost phone's.
  Future<void> resetPassword(
    String challengeId,
    String code,
    String password,
  ) => api.call(
    '/auth/reset',
    method: 'POST',
    body: {'challengeId': challengeId, 'code': code, 'password': password},
  );

  Future<void> updateProfile(Map<String, dynamic> body) async {
    final data = await api.call('/me/profile', method: 'PUT', body: body);
    me = Profile.fromJson(Map<String, dynamic>.from(data as Map));
    await api.saveSnapshot('/auth/me', data);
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
    if (me != null) await api.saveSnapshot('/auth/me', me!.toJson());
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
    await api.clearCache();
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
