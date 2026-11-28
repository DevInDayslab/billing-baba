import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var deviceLockChannel: FlutterMethodChannel?
  private var lockWatchTask = UIBackgroundTaskIdentifier.invalid

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(deviceDidLock),
      name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil)
    center.addObserver(
      self, selector: #selector(watchForDeviceLock),
      name: UIApplication.didEnterBackgroundNotification, object: nil)
    center.addObserver(
      self, selector: #selector(stopWatchingForDeviceLock),
      name: UIApplication.willEnterForegroundNotification, object: nil)
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Tells the app lock when the device is locked.
    deviceLockChannel = FlutterMethodChannel(
      name: "billing_baba/device_lock",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
  }

  @objc private func deviceDidLock() {
    deviceLockChannel?.invokeMethod("deviceSlept", arguments: nil)
    stopWatchingForDeviceLock()
  }

  /// iOS reports a lock about 10 seconds after the app leaves the screen, so
  /// stay awake long enough to hear it.
  @objc private func watchForDeviceLock() {
    stopWatchingForDeviceLock()
    lockWatchTask = UIApplication.shared.beginBackgroundTask { [weak self] in
      self?.stopWatchingForDeviceLock()
    }
    let task = lockWatchTask
    DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
      guard self?.lockWatchTask == task else { return }
      self?.stopWatchingForDeviceLock()
    }
  }

  @objc private func stopWatchingForDeviceLock() {
    guard lockWatchTask != .invalid else { return }
    UIApplication.shared.endBackgroundTask(lockWatchTask)
    lockWatchTask = .invalid
  }
}
