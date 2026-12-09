import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:zego_express_engine/zego_express_engine.dart';

import '../core/api_config.dart';

/// Thin wrapper over the ZEGO Express engine.
///
/// Why a wrapper: `ZegoExpressEngine` is a singleton whose callbacks are static
/// fields, so mixing engine calls into widget code leaks listeners across hot
/// reloads. One object owns the engine, the room and the callback wiring, and the
/// call screen only knows join/publish/preview.
///
/// Authentication is Token-only: the app never ships `ZEGO_SERVER_SECRET`. The
/// backend mints a token04 scoped to one room, and [join] passes it to the SDK.
class ZegoService {
  ZegoService(this._config);

  final ZegoConfig _config;

  ZegoExpressEngine get _engine => ZegoExpressEngine.instance;

  bool _engineCreated = false;
  bool _inRoom = false;
  bool _publishing = false;
  bool _frontCamera = true;

  String? _callId;
  String? _userId;

  /// Remote streams currently published in the room, in arrival order. For a
  /// one-to-one call the first one is the peer.
  final List<String> remoteStreams = <String>[];

  final StreamController<String> _events = StreamController<String>.broadcast();

  /// Human-readable engine events ("room login failed: 1002034"), so the call
  /// screen can show *why* it is not working instead of spinning forever.
  Stream<String> get events => _events.stream;

  bool get isConfigured => _config.isConfigured;
  bool get isInRoom => _inRoom;

  Future<void> ensureEngine() async {
    if (_engineCreated) return;
    // Token auth: appSign is intentionally empty. Passing an AppSign makes the
    // SDK validate that first and ignore the room token entirely.
    final ZegoEngineProfile profile = ZegoEngineProfile(
      _config.appId,
      ZegoScenario.StandardVideoCall,
      appSign: _config.appSign.isEmpty ? null : _config.appSign,
    );
    // Both lifecycle calls are static; everything after them goes through the
    // process-wide ZegoExpressEngine.instance.
    await ZegoExpressEngine.createEngineWithProfile(profile);
    _engineCreated = true;

    // Only after logging in do streams appear, and only then can they be played.
    ZegoExpressEngine.onRoomStreamUpdate = (
      String engine,
      ZegoUpdateType updateType,
      List<ZegoStream> streamList,
      Map<String, dynamic> extendedData,
    ) {
      for (final ZegoStream stream in streamList) {
        if (updateType == ZegoUpdateType.Add) {
          if (!remoteStreams.contains(stream.streamID)) {
            remoteStreams.add(stream.streamID);
          }
          _events.add('remote stream added: ${stream.streamID}');
        } else {
          remoteStreams.remove(stream.streamID);
          _events.add('remote stream removed: ${stream.streamID}');
        }
      }
    };

    ZegoExpressEngine.onRoomStateChanged = (
      String roomID,
      ZegoRoomStateChangedReason reason,
      int errorCode,
      Map<String, dynamic> extendedData,
    ) {
      _events.add('room $roomID: ${reason.name} ($errorCode)');
    };

    ZegoExpressEngine.onPublisherStateUpdate = (
      String streamID,
      ZegoPublisherState state,
      int errorCode,
      Map<String, dynamic> extendedData,
    ) {
      if (state == ZegoPublisherState.Publishing) {
        _events.add('publishing $streamID');
      } else if (errorCode != 0) {
        _events.add('publish $streamID failed ($errorCode)');
      }
    };
  }

  /// Both sides derive the peer's stream name from the same call record, so
  /// neither has to tell the other what it published.
  static String streamIdFor(String callId, String userId) => 'call_${callId}_$userId';

  Future<void> join({
    required String callId,
    required String roomId,
    required String token,
    required String userId,
    required String userName,
  }) async {
    await ensureEngine();
    _callId = callId;
    _userId = userId;

    final ZegoRoomConfig config = ZegoRoomConfig(
      0, // unlimited members; a one-to-one call never fills it
      true, // isUserStatusNotify: we want to know when the peer leaves
      token,
    );

    final ZegoRoomLoginResult result = await _engine.loginRoom(
      roomId,
      ZegoUser.id(userId),
      config: config,
    );
    if (result.errorCode != 0) {
      throw ZegoException(
        'ZEGO room login failed (${result.errorCode}). '
        'A wrong or expired room token, or an AppID that does not match the '
        'one the server signed the token for, is the usual cause.',
      );
    }
    _inRoom = true;
  }

  /// Audio and video both travel on one published stream, so this runs for an
  /// audio-only call too: forgetting it is why a "connected" call stays silent.
  Future<void> publish() async {
    final String? call = _callId;
    final String? user = _userId;
    if (!_inRoom || call == null || user == null || _publishing) return;
    await _engine.startPublishingStream(streamIdFor(call, user));
    _publishing = true;
  }

  /// A widget showing the local camera. The callback fires once the native view
  /// exists; preview is a render-only call and does not publish anything.
  ///
  /// Null means the platform refused to create a view (no texture/platform
  /// view available) — the caller then shows the audio layout instead.
  Future<Widget?> createLocalView() async {
    return _engine.createCanvasView((int viewID) async {
      await _engine.startPreview(canvas: ZegoCanvas.view(viewID));
    });
  }

  Future<Widget?> createRemoteView(String streamId) async {
    return _engine.createCanvasView((int viewID) async {
      await _engine.startPlayingStream(streamId, canvas: ZegoCanvas.view(viewID));
    });
  }

  /// Camera on/off without touching the audio stream, which is what the camera
  /// button on a call screen is supposed to do.
  Future<void> setVideoEnabled(bool enabled) async {
    if (!_inRoom) return;
    await _engine.enableCamera(enabled);
    await _engine.mutePublishStreamVideo(!enabled);
  }

  Future<void> setMicrophoneEnabled(bool enabled) async {
    if (!_inRoom) return;
    await _engine.muteMicrophone(!enabled);
  }

  Future<void> setSpeakerEnabled(bool enabled) async {
    if (!_inRoom) return;
    await _engine.muteSpeaker(!enabled);
  }

  Future<void> switchCamera() async {
    if (!_inRoom) return;
    await _engine.useFrontCamera(!_frontCamera);
    _frontCamera = !_frontCamera;
  }

  /// Leaving the room is what releases the camera and the microphone; skipping
  /// it is why sample apps keep the camera LED on after hang-up.
  Future<void> leave() async {
    if (!_engineCreated) return;
    try {
      if (_inRoom) {
        await _engine.stopPreview();
        if (_publishing) await _engine.stopPublishingStream();
        await _engine.logoutRoom();
      }
    } finally {
      _inRoom = false;
      _publishing = false;
      _callId = null;
      _userId = null;
      remoteStreams.clear();
    }
  }

  /// Called once when the app is disposed: the engine is process-wide.
  Future<void> destroy() async {
    if (!_engineCreated) return;
    await leave();
    await ZegoExpressEngine.destroyEngine();
    _engineCreated = false;
  }
}

class ZegoException implements Exception {
  ZegoException(this.message);

  final String message;

  @override
  String toString() => message;
}
