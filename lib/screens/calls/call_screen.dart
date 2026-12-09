import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/api_client.dart';
import '../../models/server_call.dart';
import '../../services/media_permission_service.dart';
import '../../services/zego_service.dart';

/// A live call, rendered by Flutter and carried by ZEGOCLOUD.
///
/// The room and the token come from the backend record ([call]); everything on
/// screen — timer, mute state, which stream to play — is local. The SDK's own
/// state arrives through [ZegoService.events] and is shown as a status line, so a
/// failed room login is visible instead of an endless spinner.
class CallScreen extends StatefulWidget {
  const CallScreen({
    super.key,
    required this.call,
    required this.userId,
    required this.userName,
  });

  final ServerCall call;
  final String userId;
  final String userName;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late AppServices _services;
  late ZegoService _zego;
  bool _bound = false;

  StreamSubscription<String>? _events;
  Timer? _timer;
  int _seconds = 0;

  String _status = 'Connecting…';
  String? _error;
  final List<String> _log = <String>[];

  Widget? _localView;
  Widget? _remoteView;

  bool _joined = false;
  bool _microphone = true;
  bool _speaker = true;
  bool _video = true;
  bool _cameraFront = true;

  ServerCall get _call => widget.call;

  /// A call record can legitimately carry no display name and no peer id yet,
  /// so an avatar must never assume a non-empty string.
  String get _initial {
    final String label = _call.peerLabel(widget.userId).trim();
    return label.isEmpty ? '?' : label.substring(0, 1).toUpperCase();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bound) return;
    _bound = true;
    _services = AppScope.of(context);
    _zego = _services.zego;
    _video = _call.type == CallType.video;
    _events = _zego.events.listen(_onEngineEvent);
    unawaited(_connect());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _events?.cancel();
    // Releasing the room is what turns the camera and microphone off. The call
    // itself is ended by the explicit hang-up path, not by a back gesture.
    unawaited(_zego.leave());
    super.dispose();
  }

  Future<void> _connect() async {
    if (!_zego.isConfigured) {
      _setStatus(
        'Signalling only: ZEGO_APP_ID is not set, so this call has no audio or video. '
        'Set it in dart_defines.json and rebuild.',
      );
      _startTimer();
      return;
    }
    if (!_call.canJoin) {
      setState(() {
        _error = 'This call record has no room id or room token. '
            'The backend must return both when the call is created or accepted.';
      });
      return;
    }

    final bool granted = await MediaPermissionService.request();
    if (!granted) {
      setState(() {
        _error = 'Camera and microphone permission is required for a call.';
      });
      return;
    }

    try {
      await _zego.join(
        callId: _call.id,
        roomId: _call.roomId!,
        token: _call.token!,
        userId: widget.userId,
        userName: widget.userName,
      );
      // Publishing covers the audio of an audio-only call as well, so it is not
      // conditional on video.
      await _zego.publish();
      if (!mounted) return;
      setState(() {
        _joined = true;
        _status = 'In the room';
      });
      _startTimer();

      if (_video) {
        final Widget? local = await _zego.createLocalView();
        if (!mounted) return;
        setState(() => _localView = local);
      }
      unawaited(_refreshRemote());
    } on ZegoException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  /// The peer's stream appears only after they publish, and it can appear before
  /// or after our own view is ready — so this runs from both places.
  Future<void> _refreshRemote() async {
    if (_remoteView != null || _zego.remoteStreams.isEmpty) return;
    final String streamId = _zego.remoteStreams.first;
    final Widget? remote = await _zego.createRemoteView(streamId);
    if (!mounted) return;
    setState(() {
      if (remote != null) _remoteView = remote;
      _status = 'Connected';
    });
  }

  void _onEngineEvent(String event) {
    if (!mounted) return;
    setState(() {
      _log.add(event);
      if (_log.length > 4) _log.removeAt(0);
    });
    if (event.startsWith('remote stream added')) unawaited(_refreshRemote());
    if (event.contains('LeavingRoom')) _setStatus('The other side left the room');
  }

  void _setStatus(String value) {
    if (!mounted) return;
    setState(() => _status = value);
  }

  void _startTimer() {
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  String get _elapsed {
    final String minutes = (_seconds ~/ 60).toString().padLeft(2, '0');
    final String rest = (_seconds % 60).toString().padLeft(2, '0');
    return '$minutes:$rest';
  }

  Future<void> _toggleMicrophone() async {
    setState(() => _microphone = !_microphone);
    await _zego.setMicrophoneEnabled(_microphone);
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speaker = !_speaker);
    await _zego.setSpeakerEnabled(_speaker);
  }

  Future<void> _toggleVideo() async {
    setState(() => _video = !_video);
    await _zego.setVideoEnabled(_video);
  }

  Future<void> _flipCamera() async {
    await _zego.switchCamera();
    if (mounted) setState(() => _cameraFront = !_cameraFront);
  }

  Future<void> _hangUp() async {
    _timer?.cancel();
    try {
      await _services.calls.end(_call.id);
    } on ApiException catch (error) {
      // Hanging up locally must win over a failed status update.
      debugPrint('Could not end the call on the server: ${error.message}');
    }
    await _zego.leave();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return PopScope(
      // Leaving with the back gesture still releases the camera, but the other
      // side keeps ringing, so make the intent explicit.
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) unawaited(_zego.leave());
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Stack(
            children: <Widget>[
              Positioned.fill(child: _background(theme)),
              Positioned(
                left: 16,
                right: 16,
                top: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      _call.type == CallType.video ? 'Video call' : 'Audio call',
                      style: theme.textTheme.labelMedium?.copyWith(color: Colors.white70),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _call.peerLabel(widget.userId),
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _joined ? _elapsed : _status,
                      style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              if (_video && _localView != null)
                Positioned(
                  right: 16,
                  bottom: 132,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(width: 108, height: 150, child: _localView),
                  ),
                ),
              if (_error != null)
                Positioned(
                  left: 16,
                  right: 16,
                  top: 96,
                  child: Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.onErrorContainer),
                      ),
                    ),
                  ),
                ),
              if (_log.isNotEmpty)
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 116,
                  child: Text(
                    _log.join('\n'),
                    style: const TextStyle(
                      color: Colors.white38,
                      fontSize: 10,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 24,
                child: _controls(theme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _background(ThemeData theme) {
    if (_video && _remoteView != null) return _remoteView!;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[Color(0xFF10241D), Color(0xFF06110D)],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            CircleAvatar(
              radius: 48,
              backgroundColor: theme.colorScheme.primaryContainer,
              child: Text(
                _initial,
                style: theme.textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _video && _remoteView == null
                  ? 'Waiting for the other side’s video…'
                  : 'Audio only',
              style: const TextStyle(color: Colors.white54),
            ),
          ],
        ),
      ),
    );
  }

  Widget _controls(ThemeData theme) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        _roundButton(
          icon: _microphone ? Icons.mic : Icons.mic_off,
          active: !_microphone,
          tooltip: _microphone ? 'Mute' : 'Unmute',
          onPressed: _toggleMicrophone,
        ),
        _roundButton(
          icon: _speaker ? Icons.volume_up : Icons.volume_off,
          active: !_speaker,
          tooltip: _speaker ? 'Speaker off' : 'Speaker on',
          onPressed: _toggleSpeaker,
        ),
        if (_call.type == CallType.video)
          _roundButton(
            icon: _video ? Icons.videocam : Icons.videocam_off,
            active: !_video,
            tooltip: _video ? 'Camera off' : 'Camera on',
            onPressed: _toggleVideo,
          ),
        if (_call.type == CallType.video)
          _roundButton(
            icon: Icons.cameraswitch,
            active: false,
            tooltip: _cameraFront ? 'Use back camera' : 'Use front camera',
            onPressed: _flipCamera,
          ),
        const SizedBox(width: 8),
        _roundButton(
          icon: Icons.call_end,
          active: true,
          danger: true,
          tooltip: 'End call',
          onPressed: _hangUp,
        ),
      ],
    );
  }

  Widget _roundButton({
    required IconData icon,
    required bool active,
    required String tooltip,
    required VoidCallback onPressed,
    bool danger = false,
  }) {
    final Color background = danger
        ? Colors.red
        : active
            ? Colors.white
            : Colors.white24;
    final Color foreground = danger
        ? Colors.white
        : active
            ? Colors.black
            : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor: background,
          foregroundColor: foreground,
          minimumSize: const Size(52, 52),
        ),
        icon: Icon(icon),
      ),
    );
  }
}
