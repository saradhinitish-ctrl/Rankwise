import 'dart:async';

import 'package:flutter/foundation.dart';

import '../health/health.dart';

/// Voice and video calls (15), with screen sharing.
///
/// Signalling rides inside the encrypted mailbox bundles (9.4), so nothing about a call is readable on the relay.
/// Media goes peer to peer over WebRTC (DTLS-SRTP). This file holds the call logic only; the WebRTC parts sit behind
/// [CallMedia] so every rule here is testable without native code.
///
/// Flow, with any number of devices on each side:
/// 1. The caller sends `inv` to every linked device. The other person's devices ring.
/// 2. The first device to answer sends `acc` to every device; the caller takes that device, the others stop ringing.
/// 3. The caller sends an offer to that device only, the answer comes back (ICE candidates are inside the SDP, so the
///    whole set-up is two bundles each way).
/// 4. `st` carries mute, camera and screen state. `end` and `dec` close it everywhere.
enum CallPhase { idle, outgoing, incoming, connecting, live, ended }

enum CallEnd { none, hungUp, theyHungUp, declined, theyDeclined, missed, answeredElsewhere, failed, noMedia }

/// What the WebRTC layer does for a call. One instance per call.
abstract class CallMedia {
  /// Opens the microphone (and the camera when [video]) and makes an offer with every ICE candidate in it.
  Future<String> offer({required bool video});

  /// Takes an offer and returns the answer, ICE candidates included.
  Future<String> answer(String offer, {required bool video});

  /// Applies the other side's answer.
  Future<void> accept(String answer);

  /// Fires true once media flows, false when the connection fails for good.
  Stream<bool> get connected;

  Future<void> setMuted(bool muted);
  Future<bool> setCamera(bool on);
  Future<void> switchCamera();
  Future<void> setSpeaker(bool on);

  /// Replaces the outgoing video with a screen (or window). Returns false if the person cancelled the picker.
  Future<bool> startScreen(Object? source);
  Future<void> stopScreen();

  Future<void> dispose();
}

/// Sends one signal. [to] null means every linked device. [ping] asks the other person's locked phones to announce it.
typedef CallSend = Future<void> Function(Map<String, Object?> signal, {String? to, bool ping});

class CallSession extends ChangeNotifier {
  CallSession({
    required this.deviceId,
    required this.ownDevices,
    required this.send,
    required this.media,
    DateTime Function()? clock,
    this.ringFor = const Duration(seconds: 45),
    this.connectFor = const Duration(seconds: 25),
    this.health,
  }) : _now = clock ?? DateTime.now;

  final String deviceId;

  /// My own devices (this one included); calls never ring between them.
  final Set<String> Function() ownDevices;
  final CallSend send;
  final CallMedia Function() media;
  final DateTime Function() _now;
  final Duration ringFor, connectFor;
  final Health? health;

  /// Signals older than this when they arrive (a device that was away) are ignored.
  static const stale = Duration(seconds: 60);

  CallPhase phase = CallPhase.idle;
  CallEnd ended = CallEnd.none;
  String? callId;

  /// The device on the other side once someone answered.
  String? peer;
  bool video = false, mine = false;
  bool muted = false, cameraOn = false, sharing = false, speaker = false;

  /// What the other side is sending.
  bool theirMuted = false, theirCamera = false, theirSharing = false;
  DateTime? startedAt, liveAt;

  /// Called when a call finishes, for the timeline notice (11.25).
  void Function(({bool video, bool mine, CallEnd how, Duration? length}) summary)? onSummary;

  CallMedia? _media;
  Timer? _ring, _connect, _clear;
  StreamSubscription<bool>? _sub;
  String? _pendingOffer;
  int _n = 0;

  CallMedia? get currentMedia => _media;
  bool get busy => phase != CallPhase.idle && phase != CallPhase.ended;
  Duration get elapsed => liveAt == null ? Duration.zero : _now().difference(liveAt!);

  String _newId() => '${_now().millisecondsSinceEpoch.toRadixString(36)}${deviceId.hashCode.toUnsigned(20).toRadixString(36)}${_n++}';

  /// Starts a call to every device of the other person.
  Future<void> start({required bool video}) async {
    if (busy) return;
    _reset();
    callId = _newId();
    this.video = video;
    cameraOn = video;
    speaker = video;
    mine = true;
    phase = CallPhase.outgoing;
    startedAt = _now();
    notifyListeners();
    _ring = Timer(ringFor, () => _finish(CallEnd.missed, tell: true));
    await send({'k': 'inv', 'c': callId, 'v': video}, ping: true);
  }

  /// Answers the ringing call on this device. [withVideo] false answers a video call with voice only.
  Future<void> answer({bool? withVideo}) async {
    if (phase != CallPhase.incoming) return;
    _ring?.cancel();
    final v = withVideo ?? video;
    cameraOn = v;
    speaker = v;
    phase = CallPhase.connecting;
    notifyListeners();
    _armConnect();
    await send({'k': 'acc', 'c': callId, 'd': deviceId});
  }

  Future<void> decline() async {
    if (phase != CallPhase.incoming) return;
    final c = callId;
    _finish(CallEnd.declined);
    await send({'k': 'dec', 'c': c});
  }

  Future<void> hangUp() async {
    if (!busy) return;
    final c = callId;
    final how = phase == CallPhase.outgoing ? CallEnd.missed : CallEnd.hungUp;
    _finish(how);
    await send({'k': 'end', 'c': c, 'r': how == CallEnd.missed ? 'm' : 'h'});
  }

  /// Ends at once with no network wait (quick hide, lock, wipe: 7.4, 17).
  void dropNow() {
    if (!busy) return;
    final c = callId;
    _finish(CallEnd.hungUp);
    unawaited(send({'k': 'end', 'c': c, 'r': 'h'}).catchError((_) {}));
  }

  Future<void> toggleMute() async {
    muted = !muted;
    notifyListeners();
    await _media?.setMuted(muted);
    await _state();
  }

  Future<void> toggleCamera() async {
    final want = !cameraOn;
    if (want && sharing) await stopScreen();
    final ok = await _media?.setCamera(want) ?? false;
    cameraOn = want && ok;
    notifyListeners();
    await _state();
  }

  Future<void> switchCamera() async => _media?.switchCamera();

  Future<void> toggleSpeaker() async {
    speaker = !speaker;
    notifyListeners();
    await _media?.setSpeaker(speaker);
  }

  /// Shares a screen or window in place of the camera. [source] comes from the platform picker (null on Android,
  /// where the system asks).
  Future<bool> startScreen([Object? source]) async {
    final m = _media;
    if (m == null || phase != CallPhase.live && phase != CallPhase.connecting) return false;
    final ok = await m.startScreen(source);
    if (!ok) return false;
    sharing = true;
    notifyListeners();
    await _state();
    return true;
  }

  Future<void> stopScreen() async {
    if (!sharing) return;
    sharing = false;
    notifyListeners();
    await _media?.stopScreen();
    if (cameraOn) await _media?.setCamera(true);
    await _state();
  }

  Future<void> _state() async {
    final p = peer;
    if (p == null || !busy) return;
    await send({'k': 'st', 'c': callId, 'mu': muted, 'cam': cameraOn, 'scr': sharing}, to: p);
  }

  /// A signal from another device. [from] is the sending device, [sentAt] its clock when sent.
  Future<void> receive(Map<String, Object?> s, {required String from, required DateTime sentAt}) async {
    final k = s['k'], c = s['c'] as String?;
    if (c == null) return;
    final own = ownDevices().contains(from);
    switch (k) {
      case 'inv':
        if (own) return; // my other device is calling: nothing rings here
        if (_now().difference(sentAt) > stale) return;
        if (busy) {
          // Both pressed call at once: the smaller id wins on both sides, the other becomes an answer.
          if (phase == CallPhase.outgoing && c.compareTo(callId!) < 0) {
            final mineId = callId;
            final v = video || s['v'] == true;
            _ring?.cancel();
            unawaited(send({'k': 'end', 'c': mineId, 'r': 'g'}));
            _reset();
            callId = c;
            video = v;
            mine = false;
            phase = CallPhase.incoming;
            startedAt = _now();
            await answer(withVideo: v);
          }
          return; // otherwise busy on another call: let it ring out elsewhere
        }
        _reset();
        callId = c;
        video = s['v'] == true;
        mine = false;
        phase = CallPhase.incoming;
        startedAt = _now();
        _ring = Timer(ringFor, () => _finish(CallEnd.missed));
        notifyListeners();
      case 'acc':
        if (c != callId) return;
        final d = s['d'] as String?;
        if (mine && phase == CallPhase.outgoing && d != null) {
          _ring?.cancel();
          peer = d;
          phase = CallPhase.connecting;
          notifyListeners();
          _armConnect();
          final m = _media = media();
          _listen(m);
          try {
            final offer = await m.offer(video: video);
            if (!busy || callId != c) return;
            if (cameraOn != video) await m.setCamera(cameraOn);
            await send({'k': 'sdp', 'c': c, 't': 'offer', 's': offer, 'v': video}, to: d);
          } catch (_) {
            _fail(CallEnd.noMedia);
          }
        } else if (!mine && phase == CallPhase.incoming && d != deviceId) {
          _finish(CallEnd.answeredElsewhere);
        }
      case 'sdp':
        if (c != callId || !busy) return;
        if (s['t'] == 'offer' && !mine && phase == CallPhase.connecting) {
          peer = from;
          _pendingOffer = s['s'] as String?;
          final m = _media = media();
          _listen(m);
          try {
            final ans = await m.answer(_pendingOffer!, video: cameraOn);
            if (!busy || callId != c) return;
            await send({'k': 'sdp', 'c': c, 't': 'answer', 's': ans}, to: from);
            await _state();
          } catch (_) {
            _fail(CallEnd.noMedia);
          }
        } else if (s['t'] == 'answer' && mine && from == peer) {
          try {
            await _media?.accept(s['s'] as String);
            await _state();
          } catch (_) {
            _fail(CallEnd.failed);
          }
        }
      case 'st':
        if (c != callId || from != peer) return;
        theirMuted = s['mu'] == true;
        theirCamera = s['cam'] == true;
        theirSharing = s['scr'] == true;
        notifyListeners();
      case 'dec':
        if (c != callId || !busy) return;
        if (mine && phase == CallPhase.outgoing) {
          // One of their devices declined: that is the answer, the others stop ringing on the same signal.
          _finish(CallEnd.theyDeclined);
          unawaited(send({'k': 'end', 'c': c, 'r': 'd'}));
        } else if (!mine && phase == CallPhase.incoming) {
          _finish(CallEnd.answeredElsewhere);
        }
      case 'end':
        if (c != callId || !busy) return;
        if (peer != null && from != peer && !own) return; // a device that isn't in the call can't end it
        final r = s['r'];
        _finish(switch (r) {
          'm' when phase == CallPhase.incoming => CallEnd.missed,
          'd' => CallEnd.theyDeclined,
          'f' => CallEnd.failed,
          _ => own && phase == CallPhase.incoming ? CallEnd.answeredElsewhere : CallEnd.theyHungUp,
        });
    }
  }

  void _armConnect() {
    _connect?.cancel();
    _connect = Timer(connectFor, () {
      if (phase == CallPhase.connecting) _fail(CallEnd.failed);
    });
  }

  void _listen(CallMedia m) {
    _sub?.cancel();
    _sub = m.connected.listen((up) {
      if (up && phase == CallPhase.connecting) {
        _connect?.cancel();
        phase = CallPhase.live;
        liveAt = _now();
        health?.ok(Part.calls);
        notifyListeners();
      } else if (!up && busy) {
        _fail(CallEnd.failed);
      }
    });
  }

  void _fail(CallEnd how) {
    if (!busy) return;
    final c = callId, p = peer;
    if (how == CallEnd.failed) health?.report(HCode.cal010);
    _finish(how);
    unawaited(send({'k': 'end', 'c': c, 'r': 'f'}, to: p).catchError((_) {}));
  }

  void _finish(CallEnd how, {bool tell = false}) {
    if (!busy) return;
    final c = callId;
    final length = liveAt == null ? null : _now().difference(liveAt!);
    ended = how;
    phase = CallPhase.ended;
    _ring?.cancel();
    _connect?.cancel();
    _sub?.cancel();
    _sub = null;
    final m = _media;
    _media = null;
    if (m != null) unawaited(m.dispose().catchError((_) {}));
    sharing = false;
    notifyListeners();
    if (tell) unawaited(send({'k': 'end', 'c': c, 'r': 'm'}).catchError((_) {}));
    if (how != CallEnd.answeredElsewhere) onSummary?.call((video: video, mine: mine, how: how, length: length));
    _clear?.cancel();
    _clear = Timer(const Duration(milliseconds: 1600), () {
      if (phase == CallPhase.ended) {
        phase = CallPhase.idle;
        notifyListeners();
      }
    });
  }

  void _reset() {
    _clear?.cancel();
    ended = CallEnd.none;
    peer = null;
    muted = false;
    sharing = false;
    theirMuted = false;
    theirCamera = false;
    theirSharing = false;
    liveAt = null;
    _pendingOffer = null;
  }

  @override
  void dispose() {
    dropNow();
    _ring?.cancel();
    _connect?.cancel();
    _clear?.cancel();
    super.dispose();
  }
}
