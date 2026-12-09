import 'dart:async';

import 'package:flutter/material.dart';

import 'core/app_services.dart';
import 'screens/auth/welcome_screen.dart';
import 'screens/shell/app_shell.dart';
import 'state/session_controller.dart';

/// Three states, three roots: loading, signed out, signed in.
///
/// The signed-out root is a real screen rather than a redirect, so a 401 during
/// a call cannot leave the user on a call page with no account behind it.
class PlatformCodeLabApp extends StatelessWidget {
  const PlatformCodeLabApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      services: services,
      child: MaterialApp(
        title: 'Platform Code Lab',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B6E4F)),
          useMaterial3: true,
        ),
        darkTheme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF0B6E4F),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: ListenableBuilder(
          listenable: services.session,
          builder: (BuildContext context, Widget? _) {
            return switch (services.session.status) {
              SessionStatus.loading => const _SplashScreen(),
              SessionStatus.signedOut => const WelcomeScreen(),
              SessionStatus.signedIn => const AppShell(),
            };
          },
        ),
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.videocam_outlined, size: 56),
            SizedBox(height: 16),
            Text('Platform Code Lab'),
            SizedBox(height: 16),
            SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)),
          ],
        ),
      ),
    );
  }
}

/// Starts the app and both background services.
///
/// Push is initialized after `runApp` so a slow Firebase start cannot delay the
/// first frame; the session controller registers the device whenever the token
/// arrives.
Future<void> startApp() async {
  final AppServices services = AppServices.create();
  runApp(PlatformCodeLabApp(services: services));
  unawaited(services.push.initialize());
  await services.session.bootstrap();
}
