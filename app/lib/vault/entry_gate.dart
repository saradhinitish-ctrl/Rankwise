import 'dart:async';
import 'dart:typed_data';
import '../crypto/pin_vault.dart';
import 'pin_set.dart';
import 'stores.dart';
import 'wipe.dart';

/// What the Practice screen shows after the entry gesture. Anything except [opensRoom] looks like an ordinary answer.
class EntryOutcome {
  const EntryOutcome({required this.showsCorrect, this.opensRoom = false, this.databaseKey, this.previousWrongAttempts = 0, this.newPin, this.reset = false,
      this.decoy = false})
      : startInvite = false;

  EntryOutcome.withInvite(EntryOutcome verified)
      : showsCorrect = verified.showsCorrect,
        opensRoom = verified.opensRoom,
        databaseKey = verified.databaseKey,
        previousWrongAttempts = verified.previousWrongAttempts,
        newPin = verified.newPin,
        reset = verified.reset,
        decoy = verified.decoy,
        startInvite = true;

  final bool showsCorrect;
  final bool startInvite;

  /// The decoy PIN (Kira, 15 Dec): opens a believable study notebook exactly the way the real PIN opens the notes,
  /// so whoever is watching sees the same thing happen. No key, nothing real behind it.
  final bool decoy;

  /// A forgotten-PIN reset was allowed from another device (17A.3): [newPin] becomes the PIN once the recovery
  /// phrase checks out; the old area on this device is erased first.
  final bool reset;

  /// Set when nothing is set up on this device yet: the typed value becomes the PIN on the first-run screen (10.1 step 1).
  final String? newPin;
  final bool opensRoom;
  final Uint8List? databaseKey;
  final int previousWrongAttempts; // shown once, inside the Room, after a correct unlock (7.2a)
}

/// The hidden door (7.1) with the wrong-PIN limit (7.2a). Only the entry gesture reaches [submit]; ordinary answers never do.
///
/// Order matters and is part of the spec: the counter is incremented and saved BEFORE the PIN is checked, so quitting or
/// pulling the plug mid-check cannot skip an attempt. Mac keeps two copies (Keychain and settings file) and uses the higher.
class EntryGate {
  EntryGate({
    required this.secure,
    required this.settings,
    required this.deviceKey,
    required this.pins,
    required this.wipe,
    required this.signWipeCommand,
    PinEngine? engine,
    this.limit = SignedCounter.limit,
    this.networkCheck = true,
    this.resetAllowed,
  })  : _engine = engine ?? PinEngine(),
        _counter = SignedCounter(deviceKey);

  final SecureStore secure;
  final SettingsStore settings;
  final Uint8List deviceKey;
  final PinEngine _engine;
  final SignedCounter _counter;
  final WipeCoordinator wipe;
  final Future<Uint8List> Function() signWipeCommand;
  final int limit;
  final bool networkCheck;

  /// Whether another device allowed a PIN reset for this device (17A.3). Asked only for the reset gesture.
  final Future<bool> Function()? resetAllowed;
  PinSet? pins;

  /// Lost device, hold (see `sync/lost_device.dart`).
  Future<bool> held() async {
    final b = await settings.read(holdKey);
    return b != null && b.isNotEmpty && b[0] == 1;
  }

  /// Same key as `HoldState.key`; kept here so the vault does not depend on sync.
  static const holdKey = 'syncPause';

  static const counterKey = 'wrongPinCounter';
  static const pinsKey = 'pins';

  /// Told after too many wrong PINs erased this device (the app stops its background watch).
  Future<void> Function()? onLocalWipe;

  /// Completes when a silent wipe triggered by the last attempt has finished (tests await it; the UI does not).
  Future<void> pendingWipe = Future.value();

  Future<void> initialiseCounter() async {
    if (await secure.read(counterKey) == null && await settings.read(counterKey) == null) await _store(0);
  }

  Future<void> _store(int v) async {
    final rec = await _counter.encode(v);
    await secure.write(counterKey, rec);
    await settings.write(counterKey, rec);
  }

  /// Higher of the two copies. A copy that fails its MAC counts as the limit; a copy that is simply missing is ignored
  /// only when the other exists (fresh install after a Keychain-surviving reinstall, or the reverse).
  Future<int> _read() async {
    final a = await secure.read(counterKey), b = await settings.read(counterKey);
    if (a == null && b == null) return 0;
    final va = a == null ? 0 : await _counter.decode(a);
    final vb = b == null ? 0 : await _counter.decode(b);
    return SignedCounter.worse(va, vb);
  }

  /// Back to 0 after a completed PIN reset (17A.3).
  Future<void> clearCounter() => _store(0);

  /// [reset] is the forgotten-PIN gesture (⌥⇧Return, or holding Check for 2 s). It counts like any attempt; it only
  /// does something when a reset was allowed from another device, and otherwise behaves exactly like [submit].
  Future<EntryOutcome> submit(String typed, {bool reset = false}) async {
    // 17.4: after a wipe the gesture is dead; any value is just a wrong answer, with no checks and no timing difference.
    if (await wipe.isClosed) return const EntryOutcome(showsCorrect: false);

    // 17.5: a tombstone from another device is checked before anything else is shown.
    if (networkCheck && await wipe.checkTombstoneAndWipe()) return const EntryOutcome(showsCorrect: false);

    // Nothing set up on this device yet: a value in PIN format opens the first-run screen with it as the new PIN
    // (10.1 step 1). Anything else is an ordinary wrong answer. No counter: there is nothing to protect yet.
    if (pins == null) {
      if (RegExp(r'^\d{6,10}$').hasMatch(typed)) return EntryOutcome(showsCorrect: false, opensRoom: true, newPin: typed);
      return const EntryOutcome(showsCorrect: false);
    }

    final before = await _read();
    // A counter at or above the limit can only mean tampering (a bad MAC reads as the limit) or a wipe that was cut short
    // by a crash. Either way: finish the wipe, whatever was typed.
    if (before >= limit) {
      _startLocalWipe();
      return const EntryOutcome(showsCorrect: false);
    }
    final after = before + 1;
    await _store(after); // saved first (7.2a)

    if (reset && RegExp(r'^\d{6,10}$').hasMatch(typed) && resetAllowed != null) {
      bool ok;
      try {
        ok = await resetAllowed!().timeout(const Duration(seconds: 3));
      } catch (_) {
        ok = false;
      }
      if (ok) return EntryOutcome(showsCorrect: false, opensRoom: true, newPin: typed, reset: true, previousWrongAttempts: before);
    }

    final set = pins;
    PinCheck result;
    try {
      result = set == null ? PinCheck(PinKind.none, null) : await _engine.check(typed, set, deviceKey);
    } catch (_) {
      result = PinCheck(PinKind.none, null);
    }

    switch (result.kind) {
      case PinKind.main:
        // Held from another of my devices (lost device): the main PIN reads as a wrong one, without counting, until
        // that device releases the hold.
        if (await held()) {
          await _store(before);
          return const EntryOutcome(showsCorrect: false);
        }
        await _store(0);
        return EntryOutcome(showsCorrect: false, opensRoom: true, databaseKey: result.databaseKey, previousWrongAttempts: before);
      case PinKind.decoy:
        await _store(before); // neither counts as wrong nor resets the counter
        return const EntryOutcome(showsCorrect: false, opensRoom: true, decoy: true);
      case PinKind.wipe:
        await _store(before);
        _startWipe();
        return const EntryOutcome(showsCorrect: true);
      case PinKind.none:
        // The sixth wrong attempt in a row erases this device only (Kira, 15 Dec): the other devices keep the history.
        // The result still looks like any wrong answer.
        if (after >= limit) _startLocalWipe();
        return const EntryOutcome(showsCorrect: false);
    }
  }

  void _startLocalWipe() {
    pendingWipe = () async {
      await wipe.runLocal();
      await onLocalWipe?.call();
    }();
  }

  void _startWipe() {
    pendingWipe = () async {
      final cmd = await signWipeCommand();
      await wipe.run(cmd);
    }();
  }
}
