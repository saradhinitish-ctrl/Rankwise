import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    SystemChannel.register(messenger: flutterViewController.engine.binaryMessenger)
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
