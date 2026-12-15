import AVFoundation
import Cocoa
import CoreAudio
import FlutterMacOS
#if canImport(Sparkle)
import Sparkle
#endif

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    SystemChannel.register(messenger: flutterViewController.engine.binaryMessenger)
    VoiceChannel.register(messenger: flutterViewController.engine.binaryMessenger)
    InstallChannel.register(messenger: flutterViewController.engine.binaryMessenger)
    Updates.register(messenger: flutterViewController.engine.binaryMessenger)
    ShieldChannel.register(messenger: flutterViewController.engine.binaryMessenger)
    Updates.start()
    // Closing hides the window; the app (and its connection) keeps running (14.4).
    self.isReleasedWhenClosed = false

    super.awakeFromNib()
  }
}

/// 17.3: after a wipe the app removes itself: login item, support files, caches, preferences, saved state, then
/// its own bundle, then quits. If the bundle can't be deleted (non-admin, read-only disk) it stays as a study app.
enum SystemChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "in.rankwise/system", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      if call.method == "copyConcealed" {
        // 24.5: marked concealed and transient so clipboard managers and Universal Clipboard skip it.
        let text = (call.arguments as? [String: Any])?["text"] as? String ?? ""
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.declareTypes([.string, NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
                         NSPasteboard.PasteboardType("org.nspasteboard.TransientType")], owner: nil)
        pb.setString(text, forType: .string)
        pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        pb.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
        result(true)
        return
      }
      guard call.method == "remove" else { result(FlutterMethodNotImplemented); return }
      let removed = removeSelf()
      result(removed)
      if removed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) } }
    }
  }

  static func removeSelf() -> Bool {
    let fm = FileManager.default
    let id = Bundle.main.bundleIdentifier ?? "in.rankwise.practice"
    let home = fm.homeDirectoryForCurrentUser
    for rel in ["Library/Application Support/\(id)", "Library/Caches/\(id)", "Library/Saved Application State/\(id).savedState",
                "Library/HTTPStorages/\(id)", "Library/WebKit/\(id)"] {
      try? fm.removeItem(at: home.appendingPathComponent(rel))
    }
    UserDefaults.standard.removePersistentDomain(forName: id)
    UserDefaults.standard.synchronize()
    try? fm.removeItem(at: home.appendingPathComponent("Library/Preferences/\(id).plist"))
    do {
      try fm.removeItem(at: Bundle.main.bundleURL)
      return true
    } catch {
      return false
    }
  }
}

/// 11.16: voice notes play from bytes in memory with AVAudioPlayer (leak row 8). Nothing is published to Now Playing
/// and no remote-command handlers are registered, so no media card appears anywhere (leak row 24). When the output
/// device changes mid-note (headphones unplugged) the note pauses instead of moving to the speakers.
final class VoiceChannel: NSObject, FlutterStreamHandler, AVAudioPlayerDelegate {
  static var shared: VoiceChannel?
  private var player: AVAudioPlayer?
  private var sink: FlutterEventSink?
  private var timer: Timer?

  static func register(messenger: FlutterBinaryMessenger) {
    let v = VoiceChannel()
    shared = v
    FlutterMethodChannel(name: "in.rankwise/voice", binaryMessenger: messenger).setMethodCallHandler { call, result in v.handle(call, result) }
    FlutterEventChannel(name: "in.rankwise/voice/events", binaryMessenger: messenger).setStreamHandler(v)
    v.watchOutput()
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let a = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "play":
      guard let d = (a["data"] as? FlutterStandardTypedData)?.data, let p = try? AVAudioPlayer(data: d) else { result(false); return }
      player?.stop()
      player = p
      p.delegate = self
      p.enableRate = true
      p.rate = Float(a["speed"] as? Double ?? 1)
      p.currentTime = Double(a["from"] as? Int ?? 0) / 1000
      p.play()
      startTimer()
      result(true)
    case "pause": player?.pause(); result(nil)
    case "resume": player?.play(); startTimer(); result(nil)
    case "seek": player?.currentTime = Double(a["ms"] as? Int ?? 0) / 1000; result(nil)
    case "speed": player?.rate = Float(a["speed"] as? Double ?? 1); result(nil)
    case "stop":
      player?.stop()
      player = nil
      timer?.invalidate()
      result(nil)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func startTimer() {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
      guard let self = self, let p = self.player, p.isPlaying else { return }
      self.sink?(["e": "pos", "ms": Int(p.currentTime * 1000)])
    }
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    timer?.invalidate()
    sink?(["e": "done"])
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  private func watchOutput() {
    var addr = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                          mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, DispatchQueue.main) { [weak self] _, _ in
      guard let self = self, let p = self.player, p.isPlaying else { return }
      p.pause()
      self.sink?(["e": "noisy"])
    }
  }
}

/// 19.4: Sparkle 2 with EdDSA. It starts only in release builds that carry a real feed and key, so debug builds and
/// anything built without tools/release.sh never check. Sparkle shows its own "A new version of Rankwise is available".
enum Updates {
  #if canImport(Sparkle)
  static var controller: SPUStandardUpdaterController?
  #endif

  static func start() {
    #if canImport(Sparkle)
    let info = Bundle.main.infoDictionary ?? [:]
    guard let feed = info["SUFeedURL"] as? String, feed.hasPrefix("https://"),
          let key = info["SUPublicEDKey"] as? String, !key.isEmpty else { return }
    controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
    // Sparkle's own timer can't be shorter than an hour. Ask quietly every 10 minutes too, so a new build shows up
    // soon after it is published (Kira's request); Sparkle shows its usual "new version" window only when there is one.
    timer = Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { _ in Updates.controller?.updater.checkForUpdatesInBackground() }
    #endif
  }

  static var timer: Timer?

  /// Settings > Check for updates: Sparkle's own window ("a new version" or "you're up to date").
  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "in.rankwise/update", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "check" else { result(FlutterMethodNotImplemented); return }
      #if canImport(Sparkle)
      if let c = Updates.controller { c.checkForUpdates(nil); result(true); return }
      #endif
      result(false)
    }
  }
}

/// 19.2: an app opened from the disk image or Downloads runs translocated from a random read-only path, where Sparkle
/// can't replace it. Dart asks once at launch and shows the "Move Rankwise to Applications" sheet.
enum InstallChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "in.rankwise/install", binaryMessenger: messenger).setMethodCallHandler { call, result in
      switch call.method {
      case "needsMove": result(needsMove())
      case "moveToApplications": result(moveToApplications())
      default: result(FlutterMethodNotImplemented)
      }
    }
  }

  static func needsMove() -> Bool {
    let path = Bundle.main.bundlePath
    return path.contains("/AppTranslocation/") || path.hasPrefix("/Volumes/")
  }

  /// Copies this bundle into /Applications (the old copy goes to the Bin), relaunches from there and quits.
  static func moveToApplications() -> Bool {
    let fm = FileManager.default
    let source = Bundle.main.bundleURL
    let target = URL(fileURLWithPath: "/Applications").appendingPathComponent(source.lastPathComponent)
    do {
      if fm.fileExists(atPath: target.path) { try fm.trashItem(at: target, resultingItemURL: nil) }
      try fm.copyItem(at: source, to: target)
      // The person already chose Open Anyway for this exact copy; the moved copy keeps that choice.
      let x = Process()
      x.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
      x.arguments = ["-d", "-r", "com.apple.quarantine", target.path]
      try? x.run(); x.waitUntilExit()
      let open = Process()
      open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
      open.arguments = ["-n", target.path]
      try open.run()
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { NSApp.terminate(nil) }
      return true
    } catch {
      return false
    }
  }
}

/// Screenshot shield (round 2): while the private area is open, every window of the app is left out of screenshots,
/// screen recordings and screen sharing (sharingType .none). The Mac has no screenshot notice, so nothing is reported.
enum ShieldChannel {
  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "in.rankwise/shield", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "set" else { result(FlutterMethodNotImplemented); return }
      let on = (call.arguments as? [String: Any])?["on"] as? Bool ?? false
      for w in NSApp.windows { w.sharingType = on ? .none : .readOnly }
      result(true)
    }
  }
}
