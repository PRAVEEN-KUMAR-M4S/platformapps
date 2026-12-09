import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/api_client.dart';
import '../core/token_store.dart';
import '../models/app_user.dart';
import '../services/auth_service.dart';
import '../services/device_service.dart';
import '../services/push_service.dart';

enum SessionStatus { loading, signedOut, signedIn }

/// Owns "who is using the app".
///
/// It is the only writer of [TokenStore], so there is exactly one place where a
/// session begins, is restored, or dies. Screens read [status] and never touch
/// tokens themselves.
class SessionController extends ChangeNotifier {
  SessionController({
    required ApiClient api,
    required TokenStore tokenStore,
    required AuthService auth,
    required DeviceService devices,
    required PushService push,
  })  : _api = api,
        _tokenStore = tokenStore,
        _auth = auth,
        _devices = devices,
        _push = push {
    // A token refresh that fails mid-screen logs the user out instead of
    // leaving every button returning 401.
    _api.onSessionExpired = _expireSession;
    // If the FCM token appears after sign-in (Firebase is async), register it
    // now rather than waiting for the next login.
    _push.tokenUpdates.listen((String token) {
      if (_status == SessionStatus.signedIn) {
        unawaited(_registerDevice(token));
      }
    });
  }

  final ApiClient _api;
  final TokenStore _tokenStore;
  final AuthService _auth;
  final DeviceService _devices;
  final PushService _push;

  SessionStatus _status = SessionStatus.loading;
  AppUser? _user;
  bool _busy = false;

  SessionStatus get status => _status;
  AppUser? get user => _user;
  bool get busy => _busy;

  bool get isSignedIn => _status == SessionStatus.signedIn;

  /// Cold start: restore the stored pair and ask the backend who it belongs to.
  ///
  /// A network failure does not sign the user out — the tokens may still be
  /// perfectly valid. Only an explicit 401 (after the client's single refresh
  /// attempt) means the session is over.
  Future<void> bootstrap() async {
    final AuthTokens? tokens = await _tokenStore.read();
    if (tokens == null) {
      _set(SessionStatus.signedOut);
      return;
    }
    try {
      _user = await _auth.me();
      _set(SessionStatus.signedIn);
      await _ensureDeviceRegistered();
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        await _tokenStore.clear();
        _set(SessionStatus.signedOut);
      } else {
        // Offline: keep the session, the calls screen shows the error.
        _set(SessionStatus.signedIn);
      }
    }
  }

  Future<void> login({required String email, required String password}) async {
    await _withBusy(() async {
      final AuthTokens tokens = await _auth.login(email: email, password: password);
      await _startSession(tokens);
    });
  }

  Future<void> signup({
    required String email,
    required String password,
    String? fullName,
  }) async {
    await _withBusy(() async {
      final AuthTokens tokens =
          await _auth.signup(email: email, password: password, fullName: fullName);
      await _startSession(tokens);
    });
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _withBusy(() => _auth.changePassword(
          currentPassword: currentPassword,
          newPassword: newPassword,
        ));
  }

  Future<void> refreshUser() async {
    try {
      _user = await _auth.me();
      notifyListeners();
    } on ApiException {
      // Keep the last known user; the screen that asked has its own error.
    }
  }

  Future<void> logout() async {
    final String? token = _push.token;
    if (token != null) {
      try {
        await _devices.remove(token);
      } on ApiException {
        // Ignored: the account is about to be signed out anyway.
      }
    }
    await _auth.logout();
    await _tokenStore.clear();
    _user = null;
    _set(SessionStatus.signedOut);
  }

  Future<void> _startSession(AuthTokens tokens) async {
    await _tokenStore.write(tokens);
    try {
      _user = await _auth.me();
    } on ApiException {
      // Signed in even if /me is flaky: the token pair is what matters.
      _user = null;
    }
    _set(SessionStatus.signedIn);
    await _ensureDeviceRegistered();
  }

  Future<void> _ensureDeviceRegistered() async {
    final String? token = _push.token ?? await _push.initialize();
    if (token != null) await _registerDevice(token);
  }

  Future<void> _registerDevice(String token) async {
    try {
      await _devices.register(fcmToken: token);
    } on ApiException catch (error) {
      debugPrint('Device registration failed: ${error.message}');
    }
  }

  void _expireSession() {
    if (_status == SessionStatus.signedOut) return;
    _user = null;
    unawaited(_tokenStore.clear());
    _set(SessionStatus.signedOut);
  }

  void _set(SessionStatus status) {
    _status = status;
    notifyListeners();
  }

  /// Keeps the "Signing in…" state in one place instead of one bool per screen.
  Future<void> _withBusy(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await action();
    } finally {
      _busy = false;
      notifyListeners();
    }
  }
}
