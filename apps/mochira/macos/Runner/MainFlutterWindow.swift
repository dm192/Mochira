import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    AppDelegate.links = FlutterMethodChannel(name: "mochira/links",
        binaryMessenger: flutterViewController.engine.binaryMessenger)
    AppDelegate.links?.setMethodCallHandler { _, reply in
      AppDelegate.ready = true
      reply(AppDelegate.pending)
      AppDelegate.pending = nil
    }
    super.awakeFromNib()
  }
}
