import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate, FlutterAppLifecycleDelegate {
  static var links: FlutterMethodChannel?
  static var pending: String?
  static var ready = false

  override init() {
    super.init()
    addApplicationLifecycleDelegate(self)
  }

  func handleOpenURLs(_ urls: [URL]) -> Bool {
    guard urls.count == 1, let link = urls.first?.absoluteString,
          link.hasPrefix("mochira://"), link.utf8.count <= 2048 else { return false }
    if Self.ready {
      Self.links?.invokeMethod("open", arguments: link)
    } else {
      Self.pending = link
    }
    mainFlutterWindow?.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    return true
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
