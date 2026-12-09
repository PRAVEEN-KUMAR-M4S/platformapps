import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_services.dart';
import '../../core/api_client.dart';
import '../../state/session_controller.dart';

/// Account, password and this device's push registration.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _registering = false;

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Reload profile',
            icon: const Icon(Icons.refresh),
            onPressed: () => services.session.refreshUser(),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: services.session,
        builder: (BuildContext context, Widget? _) {
          final SessionController session = services.session;
          final String name = session.user?.displayName ?? 'Unknown user';

          return ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: <Widget>[
                      CircleAvatar(
                        radius: 28,
                        child: Text(
                          name.substring(0, 1).toUpperCase(),
                          style: theme.textTheme.titleLarge,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(name, style: theme.textTheme.titleMedium),
                            if (session.user?.email != null)
                              Text(
                                session.user!.email,
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(Icons.fingerprint),
                      title: const Text('User id'),
                      subtitle: SelectableText(
                        session.user?.id ?? 'not loaded',
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                      trailing: session.user?.id == null
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.copy),
                              tooltip: 'Copy',
                              onPressed: () async {
                                await Clipboard.setData(ClipboardData(text: session.user!.id));
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('User id copied')),
                                );
                              },
                            ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.lock_reset),
                      title: const Text('Change password'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _changePassword(services),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: Icon(
                        services.push.token == null
                            ? Icons.notifications_off_outlined
                            : Icons.notifications_active_outlined,
                      ),
                      title: const Text('Push notifications'),
                      subtitle: Text(
                        services.push.token == null
                            ? 'No FCM token yet — incoming calls are visible when the app is open and you refresh.'
                            : 'This device is registered for incoming-call pushes.',
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.sync),
                      title: const Text('Register this device again'),
                      subtitle: const Text('Safe to repeat: the backend refreshes the token'),
                      trailing: _registering
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right),
                      onTap: _registering
                          ? null
                          : () async {
                              setState(() => _registering = true);
                              final ScaffoldMessengerState messenger =
                                  ScaffoldMessenger.of(context);
                              try {
                                final String? token =
                                    services.push.token ?? await services.push.initialize();
                                if (token == null) {
                                  messenger.showSnackBar(const SnackBar(
                                    content: Text('No FCM token — check Firebase setup and notification permission.'),
                                  ));
                                  return;
                                }
                                await services.devices.register(fcmToken: token);
                                messenger.showSnackBar(
                                  const SnackBar(content: Text('Device registered')),
                                );
                              } on ApiException catch (error) {
                                messenger.showSnackBar(SnackBar(content: Text(error.message)));
                              } finally {
                                if (mounted) setState(() => _registering = false);
                              }
                            },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(Icons.dns_outlined),
                      title: const Text('API base URL'),
                      subtitle: SelectableText(
                        services.config.baseUrl,
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.video_settings),
                      title: const Text('ZEGO AppID'),
                      subtitle: Text(
                        services.config.zego.isConfigured
                            ? '${services.config.zego.appId}'
                            : 'not set — calls connect but carry no media',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => _confirmSignOut(session),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.logout),
                label: const Text('Sign out'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmSignOut(SessionController session) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('This device will stop receiving incoming calls.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) await session.logout();
  }

  Future<void> _changePassword(AppServices services) async {
    final TextEditingController current = TextEditingController();
    final TextEditingController next = TextEditingController();
    final GlobalKey<FormState> formKey = GlobalKey<FormState>();

    final bool? saved = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Change password'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                TextFormField(
                  controller: current,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Current password',
                    border: OutlineInputBorder(),
                  ),
                  validator: (String? value) =>
                      (value == null || value.isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: next,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'New password',
                    helperText: 'At least 8 characters',
                    border: OutlineInputBorder(),
                  ),
                  validator: (String? value) {
                    if (value == null || value.length < 8) return 'Use at least 8 characters';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(dialogContext).pop(true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (!(saved ?? false)) {
      current.dispose();
      next.dispose();
      return;
    }
    if (!mounted) {
      current.dispose();
      next.dispose();
      return;
    }

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await services.session.changePassword(
        currentPassword: current.text,
        newPassword: next.text,
      );
      messenger.showSnackBar(const SnackBar(content: Text('Password changed')));
    } on ApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      current.dispose();
      next.dispose();
    }
  }
}
