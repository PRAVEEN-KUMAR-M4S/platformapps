import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_services.dart';
import '../../core/api_client.dart';
import '../../models/server_call.dart';
import '../../services/push_service.dart';
import '../../state/session_controller.dart';
import 'call_screen.dart';

/// The calls home: who you are, how to start a call, and what happened recently.
///
/// Incoming calls are polled here rather than relying on push alone, so the flow
/// is testable on two devices with no FCM delivery, and a notification the user
/// swiped away is still visible in the list.
class CallsScreen extends StatefulWidget {
  const CallsScreen({super.key});

  @override
  State<CallsScreen> createState() => _CallsScreenState();
}

class _CallsScreenState extends State<CallsScreen> {
  final TextEditingController _callee = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  List<ServerCall> _calls = const <ServerCall>[];
  CallType _type = CallType.video;
  bool _loading = true;
  bool _starting = false;
  String? _error;
  StreamSubscription<IncomingCallPush>? _pushSubscription;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _listenToPushes();
    });
  }

  @override
  void dispose() {
    _pushSubscription?.cancel();
    _callee.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final AppServices services = AppScope.of(context);
    try {
      final List<ServerCall> calls = await services.calls.history();
      if (!mounted) return;
      setState(() {
        _calls = calls;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _loading = false;
      });
    }
  }

  /// A tapped incoming-call push opens the ringing call from the server, which
  /// is where the room token and the caller's id come from.
  void _listenToPushes() {
    final AppServices services = AppScope.of(context);
    _pushSubscription = services.push.openedCalls.listen((IncomingCallPush push) async {
      try {
        final ServerCall? call = await services.calls.get(push.callId);
        if (!mounted || call == null) return;
        await _openCall(call);
      } on ApiException catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
      }
    });
  }

  ServerCall? get _incoming {
    final String? myId = AppScope.of(context).session.user?.id;
    if (myId == null) return null;
    for (final ServerCall call in _calls) {
      if (call.status == ServerCallStatus.ringing && call.calleeId == myId) return call;
    }
    return null;
  }

  Future<void> _startCall() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final AppServices services = AppScope.of(context);
    final String? myId = services.session.user?.id;
    final String calleeId = _callee.text.trim();
    if (myId != null && calleeId == myId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('That is your own user id — call the other device.')),
      );
      return;
    }
    setState(() => _starting = true);
    try {
      final ServerCall call = await services.calls.create(calleeId: calleeId, type: _type);
      if (!mounted) return;
      await _openCall(call);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _openCall(ServerCall call) async {
    final AppServices services = AppScope.of(context);
    final SessionController session = services.session;
    final String? myId = session.user?.id;
    if (myId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your profile is not loaded yet. Pull to refresh.')),
      );
      return;
    }

    if (call.status == ServerCallStatus.ringing) {
      if (call.calleeId == myId) {
        // Accepting is what mints *this* device's room token.
        try {
          ServerCall accepted = await services.calls.accept(call.id);
          if (!accepted.canJoin) {
            accepted = await services.calls.get(call.id) ?? accepted;
          }
          if (!accepted.canJoin) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Accepted, but the server returned no room token.')),
            );
            await _load(silent: true);
            return;
          }
          await _pushCallScreen(accepted, myId);
        } on ApiException catch (error) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
        }
        return;
      }
      // The caller's own ring: jumping straight in lets them see the room even
      // before the callee answers, which is how a real caller UI behaves.
      if (call.callerId == myId && call.canJoin) {
        await _pushCallScreen(call, myId);
        return;
      }
    }

    if (call.status == ServerCallStatus.accepted && call.canJoin) {
      await _pushCallScreen(call, myId);
      return;
    }

    await _showActions(call, myId);
  }

  Future<void> _pushCallScreen(ServerCall call, String myId) async {
    final AppServices services = AppScope.of(context);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CallScreen(
          call: call,
          userId: myId,
          userName: services.session.user?.displayName ?? myId,
        ),
      ),
    );
    if (mounted) await _load(silent: true);
  }

  Future<void> _decline(ServerCall call) async {
    final AppServices services = AppScope.of(context);
    try {
      await services.calls.decline(call.id);
    } on ApiException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    }
    if (mounted) await _load(silent: true);
  }

  Future<void> _showActions(ServerCall call, String myId) async {
    final AppServices services = AppScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: Icon(
                  call.status == ServerCallStatus.accepted ? Icons.call : Icons.call_end,
                ),
                title: Text(call.peerLabel(myId)),
                subtitle: Text(
                  '${call.type.wireName} · ${call.status.label} · ${_when(call.createdAt)}',
                ),
              ),
              const Divider(height: 1),
              if (call.status == ServerCallStatus.ringing && call.calleeId == myId)
                ListTile(
                  leading: const Icon(Icons.call),
                  title: const Text('Accept and join'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openCall(call);
                  },
                ),
              if (call.status == ServerCallStatus.accepted && call.canJoin)
                ListTile(
                  leading: const Icon(Icons.login),
                  title: const Text('Join the room'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pushCallScreen(call, myId);
                  },
                ),
              if (!call.status.isTerminal)
                ListTile(
                  leading: const Icon(Icons.call_end, color: Colors.red),
                  title: const Text('End / decline'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _decline(call);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.refresh),
                title: const Text('Reload this call'),
                onTap: () async {
                  Navigator.of(sheetContext).pop();
                  try {
                    final ServerCall? fresh = await services.calls.get(call.id);
                    if (fresh != null && mounted) await _openCall(fresh);
                  } on ApiException catch (error) {
                    if (!mounted) return;
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(error.message)));
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final AppServices services = AppScope.of(context);
    final ThemeData theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calls'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(silent: true),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: <Widget>[
            _identityCard(services, theme),
            const SizedBox(height: 16),
            _newCallCard(theme),
            if (_incoming case final ServerCall incoming) ...<Widget>[
              const SizedBox(height: 16),
              _incomingCard(incoming, theme),
            ],
            const SizedBox(height: 24),
            Row(
              children: <Widget>[
                Text('Recent calls', style: theme.textTheme.titleMedium),
                const Spacer(),
                if (_loading) const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_error != null)
              Card(
                color: theme.colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.onErrorContainer),
                  ),
                ),
              ),
            if (!_loading && _error == null && _calls.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No calls yet. Create two accounts, sign in on two devices, and call '
                  'the user id shown above.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ),
            for (final ServerCall call in _calls) _callTile(call, theme),
          ],
        ),
      ),
    );
  }

  Widget _identityCard(AppServices services, ThemeData theme) {
    final SessionController session = services.session;
    final String? myId = session.user?.id;
    final String name = session.user?.displayName ?? 'Signed in';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            CircleAvatar(
              radius: 22,
              child: Text(
                name.trim().isEmpty ? '?' : name.trim().substring(0, 1).toUpperCase(),
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name, style: theme.textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    myId == null ? 'Loading your user id…' : 'User id: $myId',
                    style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
            if (myId != null)
              IconButton(
                tooltip: 'Copy your user id',
                icon: const Icon(Icons.copy),
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: myId));
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('User id copied — share it with the caller.')),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _newCallCard(ThemeData theme) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Start a call', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              TextFormField(
                controller: _callee,
                decoration: const InputDecoration(
                  labelText: 'Callee user id',
                  hintText: 'Paste the other device\'s user id',
                  prefixIcon: Icon(Icons.person_search),
                  border: OutlineInputBorder(),
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _starting ? null : _startCall(),
                validator: (String? value) =>
                    (value == null || value.trim().isEmpty) ? 'Enter the callee user id' : null,
              ),
              const SizedBox(height: 12),
              SegmentedButton<CallType>(
                segments: const <ButtonSegment<CallType>>[
                  ButtonSegment<CallType>(
                    value: CallType.audio,
                    icon: Icon(Icons.call),
                    label: Text('Audio'),
                  ),
                  ButtonSegment<CallType>(
                    value: CallType.video,
                    icon: Icon(Icons.videocam),
                    label: Text('Video'),
                  ),
                ],
                selected: <CallType>{_type},
                onSelectionChanged: (Set<CallType> selection) =>
                    setState(() => _type = selection.first),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _starting ? null : _startCall,
                  icon: _starting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.call),
                  label: Text(_starting ? 'Creating the call…' : 'Create and join'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _incomingCard(ServerCall call, ThemeData theme) {
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.ring_volume, color: theme.colorScheme.onPrimaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Incoming ${call.type.wireName} call',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'From ${call.callerId}',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: theme.colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openCall(call),
                    icon: const Icon(Icons.call),
                    label: const Text('Accept'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _decline(call),
                    icon: const Icon(Icons.call_end),
                    label: const Text('Decline'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _callTile(ServerCall call, ThemeData theme) {
    final String myId = AppScope.of(context).session.user?.id ?? '';
    final bool incoming = call.calleeId == myId;
    final bool missed = call.status == ServerCallStatus.missed ||
        (call.status == ServerCallStatus.ringing && incoming);
    final IconData icon = missed
        ? Icons.call_missed
        : incoming
            ? Icons.call_received
            : Icons.call_made;
    final Color color = missed ? theme.colorScheme.error : theme.colorScheme.primary;

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        child: Icon(icon, color: color, size: 20),
      ),
      title: Text(call.peerLabel(myId)),
      subtitle: Text(
        '${call.type.wireName} · ${call.status.label} · ${_when(call.createdAt)}',
      ),
      trailing: Badge(
        isLabelVisible: call.status == ServerCallStatus.ringing,
        label: const Text('new'),
        child: const Icon(Icons.chevron_right),
      ),
      onTap: () => _openCall(call),
    );
  }

  static String _when(DateTime? at) {
    if (at == null) return 'time unknown';
    final Duration ago = DateTime.now().difference(at);
    if (ago.inMinutes < 1) return 'just now';
    if (ago.inMinutes < 60) return '${ago.inMinutes} min ago';
    if (ago.inHours < 24) return '${ago.inHours} h ago';
    return '${ago.inDays} d ago';
  }
}

