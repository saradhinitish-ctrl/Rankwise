import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'call.dart';

/// The WebRTC side of a call (15): one peer connection, always with one audio and one video transceiver, so turning
/// the camera on later or sharing a screen only swaps the outgoing track and never renegotiates.
class RtcCallMedia implements CallMedia {
  RtcCallMedia({List<Map<String, Object?>>? iceServers}) : _ice = iceServers ?? defaultIce();

  final List<Map<String, Object?>> _ice;

  /// Free STUN only (15). A TURN relay for strict networks can be added at build time with
  /// `--dart-define=RW_TURN_URL=turns:…`, `RW_TURN_USER` and `RW_TURN_PASS`.
  static List<Map<String, Object?>> defaultIce() {
    const turn = String.fromEnvironment('RW_TURN_URL');
    return [
      {'urls': ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302']},
      if (turn.isNotEmpty)
        {'urls': turn.split(','), 'username': const String.fromEnvironment('RW_TURN_USER'), 'credential': const String.fromEnvironment('RW_TURN_PASS')},
    ];
  }

  static const _system = MethodChannel('in.rankwise/system');

  final local = RTCVideoRenderer();
  final remote = RTCVideoRenderer();

  /// Bumped when the renderers' sources change, so the call screen rebuilds.
  final ValueNotifier<int> frames = ValueNotifier(0);

  RTCPeerConnection? _pc;
  MediaStream? _mic, _cam, _screen, _remote;
  RTCRtpSender? _videoSender;
  final _connected = StreamController<bool>.broadcast();
  Timer? _dropTimer;
  bool _disposed = false, _rendering = false;

  @override
  Stream<bool> get connected => _connected.stream;

  bool get hasLocalVideo => _cam != null || _screen != null;
  bool get mirrorLocal => _screen == null;

  Future<void> _setUp() async {
    if (!_rendering) {
      await local.initialize();
      await remote.initialize();
      _rendering = true;
    }
    final pc = _pc = await createPeerConnection({'iceServers': _ice, 'sdpSemantics': 'unified-plan', 'bundlePolicy': 'max-bundle'});
    pc.onConnectionState = (s) {
      if (_disposed) return;
      switch (s) {
        case RTCPeerConnectionState.RTCPeerConnectionStateConnected:
          _dropTimer?.cancel();
          _connected.add(true);
        case RTCPeerConnectionState.RTCPeerConnectionStateFailed:
          _connected.add(false);
        case RTCPeerConnectionState.RTCPeerConnectionStateDisconnected:
          // Wi-Fi to mobile data and back: give ICE a few seconds to recover before calling it lost.
          _dropTimer?.cancel();
          _dropTimer = Timer(const Duration(seconds: 10), () => _connected.add(false));
        default:
      }
    };
    pc.onTrack = (e) async {
      final r = _remote ??= await createLocalMediaStream('remote');
      if (!r.getTracks().any((t) => t.id == e.track.id)) await r.addTrack(e.track);
      remote.srcObject = r;
      frames.value++;
    };
    _mic = await navigator.mediaDevices.getUserMedia({
      'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
      'video': false,
    });
    if (Platform.isAndroid) {
      // Keep the microphone alive if the person switches apps mid-call (Android 14 foreground-service rules).
      await _system.invokeMethod('callService', {'on': true, 'screen': false}).catchError((_) => null);
    }
  }

  Future<MediaStream?> _openCamera() async {
    try {
      return await navigator.mediaDevices.getUserMedia({
        'audio': false,
        'video': {'facingMode': 'user', 'width': 1280, 'height': 720, 'frameRate': 24},
      });
    } catch (_) {
      return null;
    }
  }

  Future<String> _gathered() async {
    final pc = _pc!;
    if (pc.iceGatheringState != RTCIceGatheringState.RTCIceGatheringStateComplete) {
      final done = Completer<void>();
      pc.onIceGatheringState = (s) {
        if (s == RTCIceGatheringState.RTCIceGatheringStateComplete && !done.isCompleted) done.complete();
      };
      // Host and STUN candidates come within a second; a slow interface must not hold the call up.
      await done.future.timeout(const Duration(milliseconds: 2500), onTimeout: () {});
    }
    final d = await pc.getLocalDescription();
    return d!.sdp!;
  }

  @override
  Future<String> offer({required bool video}) async {
    await _setUp();
    final pc = _pc!;
    final mic = _mic!;
    await pc.addTransceiver(track: mic.getAudioTracks().first, kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv, streams: [mic]));
    final vt = await pc.addTransceiver(kind: RTCRtpMediaType.RTCRtpMediaTypeVideo, init: RTCRtpTransceiverInit(direction: TransceiverDirection.SendRecv, streams: [mic]));
    _videoSender = vt.sender;
    if (video) await setCamera(true);
    final o = await pc.createOffer({});
    await pc.setLocalDescription(o);
    return _gathered();
  }

  @override
  Future<String> answer(String offer, {required bool video}) async {
    await _setUp();
    final pc = _pc!;
    await pc.setRemoteDescription(RTCSessionDescription(offer, 'offer'));
    final mic = _mic!;
    for (final t in await pc.getTransceivers()) {
      final kind = t.receiver.track?.kind;
      await t.setDirection(TransceiverDirection.SendRecv);
      if (kind == 'audio') await t.sender.replaceTrack(mic.getAudioTracks().first);
      if (kind == 'video') _videoSender = t.sender;
    }
    if (video) await setCamera(true);
    final a = await pc.createAnswer({});
    await pc.setLocalDescription(a);
    return _gathered();
  }

  @override
  Future<void> accept(String answer) async => _pc?.setRemoteDescription(RTCSessionDescription(answer, 'answer'));

  @override
  Future<void> setMuted(bool muted) async {
    for (final t in _mic?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !muted;
    }
  }

  @override
  Future<bool> setCamera(bool on) async {
    if (on) {
      if (_screen != null) return false;
      final cam = _cam ??= await _openCamera();
      if (cam == null) return false;
      await _videoSender?.replaceTrack(cam.getVideoTracks().first);
      local.srcObject = cam;
    } else {
      final cam = _cam;
      _cam = null;
      if (_screen == null) {
        await _videoSender?.replaceTrack(null);
        local.srcObject = null;
      }
      await _stop(cam);
    }
    frames.value++;
    return true;
  }

  @override
  Future<void> switchCamera() async {
    final t = _cam?.getVideoTracks().firstOrNull;
    if (t != null) await Helper.switchCamera(t);
  }

  @override
  Future<void> setSpeaker(bool on) async {
    if (Platform.isAndroid) await Helper.setSpeakerphoneOn(on);
  }

  /// The screens and windows this Mac can share, with thumbnails, for the picker.
  static Future<List<DesktopCapturerSource>> sources() =>
      desktopCapturer.getSources(types: [SourceType.Screen, SourceType.Window], thumbnailSize: ThumbnailSize(320, 200));

  @override
  Future<bool> startScreen(Object? source) async {
    MediaStream s;
    try {
      if (Platform.isAndroid) {
        // Android 14: ask first, then start the capture service, then capture (the order the system requires).
        if (!await Helper.requestCapturePermission()) return false;
        await _system.invokeMethod('callService', {'on': true, 'screen': true});
        s = await navigator.mediaDevices.getDisplayMedia({'video': true, 'audio': false});
      } else {
        final src = source as DesktopCapturerSource?;
        if (src == null) return false;
        s = await navigator.mediaDevices.getDisplayMedia({
          'video': {'deviceId': {'exact': src.id}, 'mandatory': {'frameRate': 15.0}},
          'audio': false,
        });
      }
    } catch (_) {
      if (Platform.isAndroid) await _system.invokeMethod('callService', {'on': true, 'screen': false}).catchError((_) => null);
      return false;
    }
    final old = _screen;
    _screen = s;
    await _stop(old);
    final track = s.getVideoTracks().first;
    track.onEnded = () => unawaited(stopScreen());
    await _videoSender?.replaceTrack(track);
    local.srcObject = s;
    frames.value++;
    return true;
  }

  @override
  Future<void> stopScreen() async {
    final s = _screen;
    if (s == null) return;
    _screen = null;
    await _videoSender?.replaceTrack(_cam?.getVideoTracks().firstOrNull);
    local.srcObject = _cam;
    await _stop(s);
    if (Platform.isAndroid) await _system.invokeMethod('callService', {'on': true, 'screen': false}).catchError((_) => null);
    frames.value++;
  }

  Future<void> _stop(MediaStream? s) async {
    if (s == null) return;
    for (final t in s.getTracks()) {
      await t.stop();
    }
    await s.dispose();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _dropTimer?.cancel();
    if (Platform.isAndroid) {
      await _system.invokeMethod('callService', {'on': false}).catchError((_) => null);
      await Helper.setSpeakerphoneOn(false).catchError((_) {});
    }
    final pc = _pc;
    _pc = null;
    await pc?.close();
    for (final s in [_mic, _cam, _screen]) {
      await _stop(s);
    }
    _mic = _cam = _screen = null;
    local.srcObject = null;
    remote.srcObject = null;
    if (_rendering) {
      await local.dispose();
      await remote.dispose();
    }
    await _connected.close();
    frames.dispose();
  }
}
