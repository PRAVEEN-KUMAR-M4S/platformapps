import 'package:flutter/widgets.dart';

import '../core/api_client.dart';
import '../core/api_config.dart';
import '../core/token_store.dart';
import '../services/auth_service.dart';
import '../services/calls_service.dart';
import '../services/device_service.dart';
import '../services/push_service.dart';
import '../services/zego_service.dart';
import '../state/session_controller.dart';

/// Everything the app needs, built once.
///
/// Plain constructor injection instead of a dependency-injection package: the
/// object graph is tiny, and a test can build the same graph with a fake client.
class AppServices {
  AppServices({
    required this.config,
    required this.tokenStore,
    required this.api,
    required this.auth,
    required this.calls,
    required this.devices,
    required this.push,
    required this.zego,
    required this.session,
  });

  factory AppServices.create({String? baseUrl}) {
    final ApiConfig config = ApiConfig.fromEnvironment();
    final TokenStore tokenStore = TokenStore();
    final ApiClient api = ApiClient(
      baseUrl: baseUrl ?? config.baseUrl,
      tokenStore: tokenStore,
    );
    final PushService push = PushService();
    final SessionController session = SessionController(
      api: api,
      tokenStore: tokenStore,
      auth: AuthService(api),
      devices: DeviceService(api),
      push: push,
    );
    return AppServices(
      config: config,
      tokenStore: tokenStore,
      api: api,
      auth: AuthService(api),
      calls: CallsService(api),
      devices: DeviceService(api),
      push: push,
      zego: ZegoService(config.zego),
      session: session,
    );
  }

  final ApiConfig config;
  final TokenStore tokenStore;
  final ApiClient api;
  final AuthService auth;
  final CallsService calls;
  final DeviceService devices;
  final PushService push;
  final ZegoService zego;
  final SessionController session;
}

/// Makes [AppServices] reachable from any screen without threading it through
/// every constructor.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final AppScope? scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget.');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
