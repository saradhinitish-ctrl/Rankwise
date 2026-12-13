import 'dart:io';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'voice.dart';

class RecordVoiceRecorder implements VoiceRecorder {
  RecordVoiceRecorder(this.dir);
  final Directory dir;
  final _r = AudioRecorder();
  String get _path => '${dir.path}/rec.tmp';

  @override
  Future<bool> permitted() => _r.hasPermission();
  @override
  Future<void> start() async {
    if (!await dir.exists()) return;
    await _r.start(const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000, sampleRate: 44100, numChannels: 1), path: _path);
  }

  @override
  Future<void> pause() => _r.pause();
  @override
  Future<void> resume() => _r.resume();

  @override
  Future<Uint8List?> stop() async {
    final p = await _r.stop();
    if (p == null) return null;
    final f = File(p);
    if (!await f.exists()) return null;
    final b = await f.readAsBytes();
    await f.delete();
    return b;
  }

  @override
  Future<void> cancel() async {
    await _r.cancel();
    final f = File(_path);
    if (await f.exists()) await f.delete();
  }

  @override
  Stream<double> get levels => _r.onAmplitudeChanged(const Duration(milliseconds: 100)).map((a) => a.current);
}
