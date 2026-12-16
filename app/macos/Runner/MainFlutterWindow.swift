import AVFoundation
import Cocoa
import CoreAudio
import FlutterMacOS
import ServiceManagement
import SwiftUI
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
    ShareWatch.register(messenger: flutterViewController.engine.binaryMessenger)
    Updates.register(messenger: flutterViewController.engine.binaryMessenger)
    ShieldChannel.register(messenger: flutterViewController.engine.binaryMessenger)
    Updates.start()
    DeskCard.register(messenger: flutterViewController.engine.binaryMessenger)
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
      if call.method == "openLink" {
        // Study music links open in the browser or music app; only web links are opened.
        let s = (call.arguments as? [String: Any])?["url"] as? String ?? ""
        if let u = URL(string: s), u.scheme == "https" || u.scheme == "http" {
          result(NSWorkspace.shared.open(u))
        } else {
          result(false)
        }
        return
      }
      guard call.method == "remove" else { result(FlutterMethodNotImplemented); return }
      let removed = removeSelf()
      result(removed)
      if removed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { NSApp.terminate(nil) } }
    }
  }

  static func removeSelf() -> Bool {
    Quit.allowed = true
    try? SMAppService.mainApp.unregister()
    UserDefaults.standard.removeObject(forKey: DeskCard.cardOnlyKey)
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
    controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: relaunch, userDriverDelegate: nil)
    // Sparkle's own timer can't be shorter than an hour. Sparkle shows its usual "new version" window only when there is one.
    // Kira (15 Dec): every 2 minutes, and each time the app is opened or brought to the front, so the "new version"
    // window comes up by itself within a couple of minutes of a release, without going to Settings.
    timer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { _ in Updates.soon() }
    active = NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in Updates.soon() }
    #endif
  }

  static var timer: Timer?
  static var active: NSObjectProtocol?
  static var lastAsk = Date.distantPast

  /// A quiet check, at most every 20 s, and never while Sparkle is already busy with one.
  static func soon() {
    #if canImport(Sparkle)
    guard let u = controller?.updater, Date().timeIntervalSince(lastAsk) > 20, !u.sessionInProgress else { return }
    lastAsk = Date()
    u.checkForUpdatesInBackground()
    #endif
  }

  #if canImport(Sparkle)
  /// Installing an update quits and relaunches for real, even while Quit only closes to the desk card.
  static let relaunch = UpdateRelaunch()
  final class UpdateRelaunch: NSObject, SPUUpdaterDelegate {
    func updaterWillRelaunchApplication(_ updater: SPUUpdater) { Quit.allowed = true }
  }
  #endif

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
    Quit.allowed = true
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

/// The desk card (Kira, 15 Dec): a small JEE countdown in the Rankwise book style that sits on the desktop like a desktop widget (behind every app window, Kira 15 Dec)
/// and every Space. Dart (practice/desk_card.dart) sends what to draw; the card never receives anything but study
/// figures and one flag, `turn`, which only changes the colour of the full stop after the count (coral, or green).
/// A click (not a drag) brings Rankwise forward on Today.
enum DeskCard {
  static var panel: NSPanel?
  static let model = DeskModel()
  static var channel: FlutterMethodChannel?

  static func register(messenger: FlutterBinaryMessenger) {
    let ch = FlutterMethodChannel(name: "in.rankwise/desk", binaryMessenger: messenger)
    channel = ch
    ch.setMethodCallHandler { call, result in
      guard call.method == "show" else { result(FlutterMethodNotImplemented); return }
      let a = call.arguments as? [String: Any] ?? [:]
      setOn(a["on"] as? Bool == true)
      guard isOn else {
        panel?.orderOut(nil)
        result(nil)
        return
      }
      model.label = a["label"] as? String ?? ""
      model.figure = a["figure"] as? String ?? ""
      model.unit = a["unit"] as? String ?? ""
      model.done = a["done"] as? Int ?? 0
      model.goal = a["goal"] as? Int ?? 0
      model.streak = a["streak"] as? Int ?? 0
      model.turn = a["turn"] as? Bool ?? false
      model.counts = ((a["counts"] as? String) ?? "").split(separator: "\n").map { part in
        let bits = part.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        return (bits.first ?? "", bits.count > 1 ? bits[1] : "")
      }
      model.examDay = a["examDay"] as? String ?? ""
      model.days = a["days"] as? Int ?? 0
      model.formula = a["formulaText"] as? String ?? ""
      model.subject = a["formulaSubject"] as? String ?? ""
      show()
      result(nil)
    }
  }

  static func show() {
    if panel == nil {
      DeskFonts.register()
      let size = NSSize(width: 304, height: 164)
      let p = NSPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      // Desktop level: above the wallpaper and the desktop icons, below every app window, on every Space, and it stays
      // put in Mission Control and when windows are swept aside to show the desktop.
      p.isFloatingPanel = false
      p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
      p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
      p.hidesOnDeactivate = false
      p.isReleasedWhenClosed = false
      p.backgroundColor = .clear
      p.isOpaque = false
      p.hasShadow = true
      p.isMovableByWindowBackground = false
      p.contentView = DeskHost(rootView: DeskCardView(model: model))
      if !p.setFrameUsingName("RankwiseDeskCard"), let screen = NSScreen.main {
        let v = screen.visibleFrame
        p.setFrameOrigin(NSPoint(x: v.maxX - size.width - 28, y: v.maxY - size.height - 28))
      }
      p.setFrameAutosaveName("RankwiseDeskCard")
      panel = p
    }
    panel?.orderFrontRegardless()
    DispatchQueue.main.async { panel?.invalidateShadow() }
  }

  static func open() {
    wake()
    channel?.invokeMethod("open", arguments: nil)
  }

  // ------------------------------------------------------------ staying up (Kira, 15 Dec)

  /// While the card is on, Quit (Cmd-Q, Dock > Quit) closes Rankwise as far as anyone can see: the private area
  /// locks, every window goes, the Dock icon and menu bar go, and only the card stays, still watching. Rankwise
  /// also opens at login, straight back to just the card if that's how it was left, so it survives a restart.
  /// Turning the card off in Settings makes Quit quit again.
  static let cardOnlyKey = "deskCardOnly"
  static var isOn = false
  private static var activity: NSObjectProtocol?

  private static var known = false

  static func setOn(_ on: Bool) {
    guard !known || on != isOn else { return }
    known = true
    isOn = on
    if on {
      if SMAppService.mainApp.status != .enabled { try? SMAppService.mainApp.register() }
      // No App Nap while the card is up, so its checks keep their pace with every window closed.
      activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Study countdown")
    } else {
      try? SMAppService.mainApp.unregister()
      if let a = activity { ProcessInfo.processInfo.endActivity(a) }
      activity = nil
      if UserDefaults.standard.bool(forKey: cardOnlyKey) { wake() }
    }
  }

  /// Quit while the card is on: close down to just the card.
  static func closeToCard() {
    channel?.invokeMethod("quit", arguments: nil) // locks the private area and turns Practice back to Today
    UserDefaults.standard.set(true, forKey: cardOnlyKey)
    for w in NSApp.windows where w !== panel { w.orderOut(nil) }
    NSApp.setActivationPolicy(.accessory)
    panel?.orderFrontRegardless()
  }

  /// Back from card-only: Dock icon, menu bar and the window.
  static func wake() {
    UserDefaults.standard.set(false, forKey: cardOnlyKey)
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    for w in NSApp.windows where w is MainFlutterWindow {
      w.makeKeyAndOrderFront(nil)
    }
  }

  /// At launch (also at login): if Rankwise was left as just the card, come back the same way.
  static var startsCardOnly: Bool { UserDefaults.standard.bool(forKey: cardOnlyKey) }
}

/// When Quit really quits: logging out, restarting or shutting down, installing an update, a self-removal, a move to
/// Applications, or with the card off.
enum Quit {
  static var allowed = false

  static func systemIsEnding() -> Bool {
    guard let ev = NSAppleEventManager.shared().currentAppleEvent,
          let why = ev.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))?.typeCodeValue else { return false }
    return [kAELogOut, kAEReallyLogOut, kAEShowRestartDialog, kAEShowShutdownDialog, kAERestart, kAEShutDown]
      .map { OSType($0) }.contains(why)
  }
}

final class DeskModel: ObservableObject {
  @Published var label = ""
  @Published var figure = ""
  @Published var unit = ""
  @Published var done = 0
  @Published var goal = 0
  @Published var streak = 0
  @Published var turn = false
  /// The countdown in each unit (months, weeks, days); a click on it shows the next (Kira, 16 Dec: the card answers).
  @Published var counts: [(String, String)] = []
  @Published var examDay = ""
  @Published var days = 0
  @Published var formula = ""
  @Published var subject = ""
  @Published var countAt = 0
  @Published var infoAt = 0
  @Published var pressed: DeskZone? = nil

  var shownCount: (String, String) {
    counts.isEmpty ? (figure, unit) : counts[countAt % counts.count]
  }

  func step(_ zone: DeskZone) {
    withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
      switch zone {
      case .count: if counts.count > 1 { countAt = (countAt + 1) % counts.count }
      case .info: infoAt = (infoAt + 1) % 3
      case .open: break
      }
    }
  }
}

/// The card's parts: the label opens Rankwise, the countdown and the bottom line change in place.
enum DeskZone { case open, count, info }

/// Drag anywhere to move the card. A click that doesn't move: on the label, opens Rankwise; on the countdown, the
/// next unit; on the bar and bottom line, the next line (today, exam date, formula of the day).
final class DeskHost: NSHostingView<DeskCardView> {
  private var moved = false
  private var zone: DeskZone = .open
  var model: DeskModel? { rootView.model }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  private func zoneAt(_ event: NSEvent) -> DeskZone {
    let p = convert(event.locationInWindow, from: nil)
    let fromTop = isFlipped ? p.y : bounds.height - p.y
    return fromTop < 46 ? .open : (fromTop < 108 ? .count : .info)
  }

  override func mouseDown(with event: NSEvent) {
    moved = false
    zone = zoneAt(event)
    withAnimation(.spring(response: 0.18, dampingFraction: 0.7)) { model?.pressed = zone }
  }
  override func mouseDragged(with event: NSEvent) {
    moved = true
    withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { model?.pressed = nil }
    window?.performDrag(with: event)
  }
  override func mouseUp(with event: NSEvent) {
    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { model?.pressed = nil }
    if !moved {
      if zone == .open { DeskCard.open() } else { model?.step(zone) }
    }
    moved = false
  }
}

/// The app's own fonts, straight from the Flutter assets inside the bundle.
enum DeskFonts {
  static var done = false
  static func register() {
    guard !done else { return }
    done = true
    let fw = Bundle.main.privateFrameworksURL ?? Bundle.main.bundleURL.appendingPathComponent("Contents/Frameworks")
    for name in ["IMFellEnglish-Regular.ttf", "IMFellEnglishSC-Regular.ttf", "LibreCaslonText.ttf", "LibreCaslonText-Italic.ttf"] {
      for base in ["App.framework/Resources", "App.framework/Versions/A/Resources"] {
        let url = fw.appendingPathComponent("\(base)/flutter_assets/assets/fonts/\(name)")
        if FileManager.default.fileExists(atPath: url.path) {
          CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
          break
        }
      }
    }
  }

  static func fell(_ size: CGFloat) -> Font { pick("IM_FELL_English_Roman", size, .serif) }
  static func fellSC(_ size: CGFloat) -> Font { pick("IM_FELL_English_SC", size, .serif) }
  static func caslonItalic(_ size: CGFloat) -> Font { pick("LibreCaslonText-Italic", size, .serif).italic() }

  private static func pick(_ ps: String, _ size: CGFloat, _ design: Font.Design) -> Font {
    NSFont(name: ps, size: size) != nil ? .custom(ps, fixedSize: size) : .system(size: size, design: design)
  }
}

/// Colours from shared/design/tokens.json (day / night).
struct DeskInk {
  let paper, paperHi, ink, inkSoft, inkFaint, rule, coral, green, ribbon, ribbonLo, pencil: Color
  static func of(_ scheme: ColorScheme) -> DeskInk {
    func c(_ hex: UInt32) -> Color { Color(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
    return scheme == .dark
      ? DeskInk(paper: c(0x1C1A16), paperHi: c(0x25221C), ink: c(0xEDE3CF), inkSoft: c(0xB3A78E), inkFaint: c(0x867B66), rule: c(0x3A352C),
                coral: c(0xE69480), green: c(0x93C2A2), ribbon: c(0xA4382A), ribbonLo: c(0x6E2219), pencil: c(0xEDE3CF))
      : DeskInk(paper: c(0xF2EAD9), paperHi: c(0xF7F1E4), ink: c(0x1F1B16), inkSoft: c(0x5E5444), inkFaint: c(0x8B7C64), rule: c(0xD6C8AC),
                coral: c(0x9C2F1F), green: c(0x2F5A3E), ribbon: c(0xB23A2A), ribbonLo: c(0x7A2418), pencil: c(0x2A241C))
  }
}

struct DeskCardView: View {
  @ObservedObject var model: DeskModel
  @Environment(\.colorScheme) private var scheme

  var body: some View {
    let k = DeskInk.of(scheme)
    ZStack(alignment: .topLeading) {
      // Paper: a soft wash and a fixed grain, framed by the book's double rule.
      RoundedRectangle(cornerRadius: 7, style: .continuous)
        .fill(LinearGradient(colors: [k.paperHi, k.paper], startPoint: .top, endPoint: .bottom))
      DeskGrain(ink: k.ink).clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
      RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(k.rule, lineWidth: 1)
      RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(k.rule.opacity(0.55), lineWidth: 0.75).padding(4)
      DeskRibbon(face: k.ribbon, low: k.ribbonLo).frame(width: 14, height: 38).padding(.leading, 304 - 14 - 26)

      VStack(alignment: .leading, spacing: 0) {
        Text(model.label).font(DeskFonts.fellSC(11)).kerning(1.4).foregroundColor(k.coral).lineLimit(1)
          .scaleEffect(model.pressed == .open ? 0.97 : 1, anchor: .leading)
        Spacer(minLength: 2)
        let shown = model.shownCount
        let figure = shown.0, unit = shown.1
        ZStack(alignment: .leading) {
          // The number and its unit in full ink, "to go" a step softer, so the eye lands on the count.
          (Text(figure).font(DeskFonts.fell(unit.isEmpty ? 40 : 58)).foregroundColor(k.ink)
            + Text(unit.hasSuffix(" to go") ? String(unit.dropLast(6)) : unit).font(DeskFonts.fell(28)).foregroundColor(k.ink)
            + Text(unit.hasSuffix(" to go") ? " to go" : "").font(DeskFonts.fell(28)).foregroundColor(k.inkSoft)
            + Text(".").font(DeskFonts.fell(unit.isEmpty ? 40 : 58)).foregroundColor(model.turn ? k.green : k.coral))
            .kerning(-0.6)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .id(model.countAt)
            .transition(.asymmetric(
              insertion: .modifier(active: DeskFlip(angle: -80, lift: 10), identity: DeskFlip(angle: 0, lift: 0)).combined(with: .opacity),
              removal: .modifier(active: DeskFlip(angle: 80, lift: -10), identity: DeskFlip(angle: 0, lift: 0)).combined(with: .opacity)))
        }
        .scaleEffect(model.pressed == .count ? 0.965 : 1, anchor: .leading)
        Spacer(minLength: 4)
        VStack(spacing: 2) {
          Rectangle().fill(k.ink).frame(height: 1.4)
          Rectangle().fill(k.ink).frame(height: 0.7)
        }
        Spacer(minLength: 4)
        ZStack(alignment: .topLeading) {
          info(k).id(model.infoAt % 3)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .move(edge: .top).combined(with: .opacity)))
        }
        .frame(height: 10 + 5 + 15, alignment: .topLeading)
        .clipped()
        .scaleEffect(model.pressed == .info ? 0.975 : 1)
      }
      .padding(.horizontal, 24)
      .padding(.top, 18)
      .padding(.bottom, 16)
    }
    .frame(width: 304, height: 164)
  }
}

extension DeskCardView {
  /// Below the rules, each view is set the same way, like a page of the book: a small-caps heading with its bar (or
  /// a dotted leader) running to a folio numeral (i, ii, iii), then one line in Caslon. Same as the Android card.
  @ViewBuilder func info(_ k: DeskInk) -> some View {
    let which = model.infoAt % 3
    VStack(alignment: .leading, spacing: 5) {
      HStack(alignment: .center, spacing: 9) {
        Text(["TODAY", "THE EXAM", "FORMULA OF THE DAY"][which]).font(DeskFonts.fellSC(8)).kerning(1.4).foregroundColor(k.inkFaint)
        if which == 2 {
          DeskLeader(color: k.inkFaint.opacity(0.6)).frame(height: 2)
        } else {
          let frac = which == 1 ? (model.days <= 0 ? 1 : min(1, max(0, 1 - Double(model.days) / 730)))
            : (model.goal <= 0 ? 0 : min(1, Double(model.done) / Double(model.goal)))
          GeometryReader { g in
            ZStack(alignment: .leading) {
              Capsule().fill(k.inkFaint.opacity(0.2))
              Capsule().fill(k.pencil).frame(width: max(0, g.size.width * frac))
            }
          }
          .frame(height: 2.2)
        }
        Text(["i", "ii", "iii"][which]).font(DeskFonts.caslonItalic(9)).foregroundColor(k.inkFaint)
      }
      .frame(height: 10)
      HStack(alignment: .firstTextBaseline) {
        switch which {
        case 1:
          Text(model.examDay).font(DeskFonts.caslonItalic(12)).foregroundColor(k.inkSoft)
          Spacer()
          Text(model.days > 1 ? "\(model.days) days" : (model.days == 1 ? "1 day" : "today")).font(DeskFonts.caslonItalic(12)).foregroundColor(k.coral)
        case 2:
          Text(model.formula).font(DeskFonts.caslonItalic(12)).foregroundColor(k.ink).lineLimit(1).minimumScaleFactor(0.7)
          Spacer()
          Text(model.subject.uppercased()).font(DeskFonts.fellSC(8.5)).kerning(1.1).foregroundColor(k.inkFaint)
        default:
          (Text("\(model.done)").foregroundColor(k.ink) + Text(" of \(model.goal) questions").foregroundColor(k.inkSoft))
            .font(DeskFonts.caslonItalic(12))
          Spacer()
          Text(model.streak > 0 ? "\(model.streak)-day streak" : "No streak yet").font(DeskFonts.caslonItalic(12))
            .foregroundColor(model.streak > 0 ? k.coral : k.inkFaint)
        }
      }
    }
  }
}

/// A dotted leader, as in a book's contents.
struct DeskLeader: View {
  let color: Color
  var body: some View {
    Canvas { ctx, size in
      var x: CGFloat = 0
      while x <= size.width {
        ctx.fill(Path(ellipseIn: CGRect(x: x, y: size.height / 2 - 0.45, width: 0.9, height: 0.9)), with: .color(color))
        x += 3.2
      }
    }
  }
}

/// The countdown turning over like a page corner: a tilt back and a small lift, in and out.
struct DeskFlip: ViewModifier {
  let angle: Double, lift: CGFloat
  func body(content: Content) -> some View {
    content
      .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), anchor: .center, perspective: 0.5)
      .offset(y: lift)
  }
}

/// The red bookmark ribbon from the book's spine, with a notched tail.
struct DeskRibbon: View {
  let face: Color, low: Color
  var body: some View {
    GeometryReader { g in
      let w = g.size.width, h = g.size.height
      Path { p in
        p.move(to: .zero)
        p.addLine(to: CGPoint(x: w, y: 0))
        p.addLine(to: CGPoint(x: w, y: h))
        p.addLine(to: CGPoint(x: w / 2, y: h - 6))
        p.addLine(to: CGPoint(x: 0, y: h))
        p.closeSubpath()
      }
      .fill(LinearGradient(colors: [low, face, face], startPoint: .top, endPoint: .bottom))
      .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
    }
  }
}

/// A fixed, faint paper grain (same speckles every launch).
struct DeskGrain: View {
  let ink: Color
  var body: some View {
    Canvas { ctx, size in
      var seed: UInt64 = 0x5EED_CA5E
      func next() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 33) / Double(1 << 31)
      }
      for _ in 0..<1400 {
        let r = CGRect(x: next() * size.width, y: next() * size.height, width: 0.6 + next() * 0.9, height: 0.6 + next() * 0.9)
        ctx.fill(Path(ellipseIn: r), with: .color(ink.opacity(0.025 + next() * 0.035)))
      }
    }
    .allowsHitTesting(false)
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

/// Panic switch (Kira, 15 Dec): the notes close the moment the screen is shared. Asked about once a second, only
/// while the notes are open. Signals that need no permission: macOS Screen Sharing / Remote Management, a mirrored
/// or AirPlayed display, Zoom's share helper (it only runs while sharing), and, when the app may read window titles,
/// a browser or meeting app's "sharing your screen" bar.
enum ShareWatch {
  static func register(messenger: FlutterBinaryMessenger) {
    FlutterMethodChannel(name: "in.rankwise/share", binaryMessenger: messenger).setMethodCallHandler { call, result in
      guard call.method == "shared" else { result(FlutterMethodNotImplemented); return }
      result(isShared())
    }
  }

  static let shareHelpers: Set<String> = ["CptHost", "caphost", "aomhost"]
  static let sharingTitles = ["sharing your screen", "is sharing a window", "is sharing your screen", "you are screen sharing",
                              "you're sharing", "you are sharing", "stop sharing"]

  static func isShared() -> Bool {
    if let dict = CGSessionCopyCurrentDictionary() as? [String: Any], (dict["CGSSessionScreenIsShared"] as? Bool) == true { return true }
    if CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0 { return true }
    for app in NSWorkspace.shared.runningApplications {
      if let name = app.localizedName, shareHelpers.contains(name) { return true }
      if let url = app.executableURL, shareHelpers.contains(url.lastPathComponent) { return true }
    }
    guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return false }
    let me = ProcessInfo.processInfo.processIdentifier
    for w in windows {
      if (w[kCGWindowOwnerPID as String] as? Int32) == me { continue }
      if let owner = w[kCGWindowOwnerName as String] as? String, shareHelpers.contains(owner) { return true }
      guard let title = (w[kCGWindowName as String] as? String)?.lowercased(), !title.isEmpty else { continue }
      if sharingTitles.contains(where: { title.contains($0) }) { return true }
    }
    return false
  }
}
