import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../lessons/lessons_screen.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

/// First screen for a signed-out user.
///
/// Lessons stay reachable without an account: they are teaching material, not a
/// feature of the calling product.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final AppServices services = AppScope.of(context);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
          children: <Widget>[
            Center(
              child: Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.video_call_rounded,
                  size: 44,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Platform Code Lab',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Sign in to make real audio and video calls. '
              'Signaling, tokens and history live on the backend; media goes peer-to-peer through ZEGOCLOUD.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 36),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LoginScreen()),
              ),
              icon: const Icon(Icons.login),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Log in'),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SignupScreen()),
              ),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('Create an account'),
              ),
            ),
            const SizedBox(height: 28),
            const Divider(),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.menu_book_outlined),
              title: const Text('Browse the lessons'),
              subtitle: const Text('Platform channels, sensors and the native call screen — no account needed'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LessonsScreen()),
              ),
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'API: ${services.config.baseUrl}',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  color: theme.colorScheme.outline,
                ),
              ),
            ),
            if (!services.config.zego.isConfigured)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'ZEGO_APP_ID is not set in dart_defines.json — calls will connect to the '
                  'backend but cannot carry audio or video.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
