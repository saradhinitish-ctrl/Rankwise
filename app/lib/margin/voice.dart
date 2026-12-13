import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'media.dart';
import 'thread.dart';

/// What the player reports back.
sealed class VoiceEvent {}

class VoicePosition extends VoiceEvent {
  VoicePosition(this.ms);
  final int ms;
}

class VoiceDone extends VoiceEvent {}

/// The output route went away mid-note (headphones unplugged): the player has already paused (11.16).
class VoiceNoisy extends VoiceEvent {}

/// Plays a voice note from bytes in memory (leak row 8: nothing decrypted on disk) with no media session and nothing
/// published to Now Playing (leak row 24).
abstract class VoicePlayer {
  Future<void> play(Uint8List bytes, {int fromMs = 0, double speed = 1});
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(int ms);
  Future<void> setSpeed(double speed);
  Future<void> stop();
  Stream<VoiceEvent> get events;
}

class NativeVoicePlayer implements VoicePlayer {
  static const _ch = MethodChannel('in.rankwise/voice');
  static const _ev = EventChannel('in.rankwise/voice/events');
  late final Stream<VoiceEvent> _events = _ev.receiveBroadcastStream().map((e) {
    final m = (e as Map).cast<String, Object?>();
    return switch (m['e']) { 'pos' => VoicePosition(m['ms'] as int), 'done' => VoiceDone(), _ => VoiceNoisy() };
  });

  @override
  Stream<VoiceEvent> get events => _events;
  @override
  Future<void> play(Uint8List bytes, {int fromMs = 0, double speed = 1}) => _ch.invokeMethod('play', {'data': bytes, 'from': fromMs, 'speed': speed});
  @override
  Future<void> pause() => _ch.invokeMethod('pause');
  @override
  Future<void> resume() => _ch.invokeMethod('resume');
  @override
  Future<void> seek(int ms) => _ch.invokeMethod('seek', {'ms': ms});
  @override
  Future<void> setSpeed(double speed) => _ch.invokeMethod('speed', {'speed': speed});
  @override
  Future<void> stop() => _ch.invokeMethod('stop');
}

/// One voice note playing at a time, its position, the speed toggle, and chaining to the next consecutive note
/// from the same sender (11.16).
class VoiceDeck extends ChangeNotifier {
  VoiceDeck({required this.player, required this.store, required this.thread}) {
    _sub = player.events.listen(_on);
  }
  final VoicePlayer player;
  final MediaStore store;
  final Thread thread;
  late final StreamSubscription<VoiceEvent> _sub;

  String? current;
  bool playing = false;
  int positionMs = 0;
  double speed = 1;
  static const speeds = [1.0, 1.5, 2.0];

  /// Set when headphones were unplugged: the note paused instead of jumping to the speakers.
  bool pausedByRoute = false;

  Future<void> toggle(Line l) async {
    if (current == l.id && playing) return pause();
    if (current == l.id && !playing) {
      playing = true;
      pausedByRoute = false;
      notifyListeners();
      return player.resume();
    }
    await start(l);
  }

  Future<void> start(Line l, {int fromMs = 0}) async {
    final a = l.att.where((a) => a.kind == AttKind.voice).firstOrNull;
    if (a == null) return;
    final bytes = await store.bytes(a);
    if (bytes == null) return;
    current = l.id;
    playing = true;
    pausedByRoute = false;
    positionMs = fromMs;
    notifyListeners();
    await player.play(bytes, fromMs: fromMs, speed: speed);
    if (!l.mine) thread.markPlayed(l.id);
  }

  Future<void> pause() async {
    if (!playing) return;
    playing = false;
    notifyListeners();
    await player.pause();
  }

  /// Scrub to a fraction of the note (click or drag on the waveform).
  Future<void> scrub(Line l, double f) async {
    final a = l.att.firstWhere((a) => a.kind == AttKind.voice);
    final ms = (a.ms * f.clamp(0, 1)).round();
    if (current != l.id) return start(l, fromMs: ms);
    positionMs = ms;
    notifyListeners();
    await player.seek(ms);
  }

  Future<void> cycleSpeed() async {
    speed = speeds[(speeds.indexOf(speed) + 1) % speeds.length];
    notifyListeners();
    await player.setSpeed(speed);
  }

  /// Lock, quick hide or panic: stop at once (11.16, leak row 24).
  Future<void> halt() async {
    if (current == null) return;
    current = null;
    playing = false;
    notifyListeners();
    await player.stop();
  }

  /// The next line after [id] if it is a voice note from the same sender with nothing in between.
  Line? nextInChain(String id) {
    final ls = thread.lines;
    final i = ls.indexWhere((l) => l.id == id);
    if (i < 0 || i + 1 >= ls.length) return null;
    final a = ls[i], b = ls[i + 1];
    return b.mine == a.mine && !b.gone && b.att.any((x) => x.kind == AttKind.voice) ? b : null;
  }

  void _on(VoiceEvent e) {
    switch (e) {
      case VoicePosition(:final ms):
        positionMs = ms;
        notifyListeners();
      case VoiceNoisy():
        playing = false;
        pausedByRoute = true;
        notifyListeners();
      case VoiceDone():
        final id = current;
        playing = false;
        positionMs = 0;
        current = null;
        notifyListeners();
        final next = id == null ? null : nextInChain(id);
        if (next != null) unawaited(start(next));
    }
  }

  @override
  void dispose() {
    unawaited(_sub.cancel());
    unawaited(player.stop().catchError((_) {}));
    super.dispose();
  }
}

/// Records a voice note (11.16). The file is written inside the private folder only while recording, read into
/// memory when stopped, then deleted (leak rows 8 and 21); what is kept is the encrypted copy.
abstract class VoiceRecorder {
  Future<bool> permitted();
  Future<void> start();
  Future<void> pause();
  Future<void> resume();
  Future<Uint8List?> stop();
  Future<void> cancel();

  /// Loudness in dBFS (-160..0), about 10 times a second while recording.
  Stream<double> get levels;
}
