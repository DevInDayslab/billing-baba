import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    watchForDeviceSleep(flutterViewController.engine.binaryMessenger)

    if let screen = NSScreen.main {
      setFrame(screen.visibleFrame, display: true)
    }

    super.awakeFromNib()
  }

  /// Tells the app lock when the Mac sleeps, its screen is locked or another
  /// user takes over.
  private func watchForDeviceSleep(_ messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "billing_baba/device_lock", binaryMessenger: messenger)
    let notify: (Notification) -> Void = { _ in
      channel.invokeMethod("deviceSlept", arguments: nil)
    }
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [
      NSWorkspace.willSleepNotification,
      NSWorkspace.sessionDidResignActiveNotification,
    ] {
      _ = workspace.addObserver(forName: name, object: nil, queue: .main, using: notify)
    }
    _ = DistributedNotificationCenter.default().addObserver(
      forName: Notification.Name("com.apple.screenIsLocked"),
      object: nil, queue: .main, using: notify)
  }
}
