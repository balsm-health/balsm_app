import Flutter
import UIKit
import workmanager_apple

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// lib/balsm_app/backup/backup_scheduler.dart (kBackupDailyTask); also in
  /// Info.plist BGTaskSchedulerPermittedIdentifiers.
  private static let backupTaskId = "health.balsm.backup.daily"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // BGTaskScheduler delivers a task only if its handler was registered
    // before launch finishes; with UIScene, plugins register too late.
    WorkmanagerPlugin.registerBGProcessingTask(withIdentifier: Self.backupTaskId)
    // The background task runs in its own engine: give it the plugins and the
    // app channels a backup needs (CloudKit store, free space).
    WorkmanagerPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
      AppDelegate.registerBackupChannels(registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BalsmInstallSource") {
      Self.registerInstallSource(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BalsmPrivateScreen") {
      PrivateScreenPlugin.register(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BalsmOwnSyncPush") {
      OwnSyncPushPlugin.register(with: registrar)
    }
    Self.registerBackupChannels(engineBridge.pluginRegistry)
  }

  private static func registerBackupChannels(_ registry: FlutterPluginRegistry) {
    if let registrar = registry.registrar(forPlugin: "BalsmCloudKitBackup") {
      CloudKitBackupPlugin.register(messenger: registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "BalsmCloudKitSync") {
      CloudKitSyncPlugin.register(messenger: registrar.messenger())
    }
    if let registrar = registry.registrar(forPlugin: "BalsmDisk") {
      registerDisk(messenger: registrar.messenger())
    }
  }

  /// Answers lib/brands/balsm/install_source.dart. A TestFlight build, and an
  /// App Store build under App Review, carry a sandbox receipt; an App Store
  /// install carries a production one. Product analytics skips the first two.
  private static func registerInstallSource(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "health.balsm.app/install_source", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "isTestDistribution" else {
        result(FlutterMethodNotImplemented)
        return
      }
      result(Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt")
    }
  }

  private static var locksObserver: NSObjectProtocol?

  /// Lets the daily background run read what secure storage holds while the
  /// device is locked: from the first unlock after a restart on. Changed in
  /// place, never deleted and written again, so no key can get lost. Repeated
  /// each time the app leaves the screen, for what was saved meanwhile (every
  /// attached file has its own key).
  private static func keepReadableWhenLocked() {
    let items: [CFString: Any] = [
      kSecClass: kSecClassGenericPassword,
      // flutter_secure_storage's own; the items iCloud Keychain syncs are
      // saved this way already.
      kSecAttrService: "flutter_secure_storage_service",
      kSecAttrSynchronizable: false,
    ]
    let readable: [CFString: Any] = [kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]
    // Fails while locked or with nothing saved: the next time does it.
    SecItemUpdate(items as CFDictionary, readable as CFDictionary)
    guard locksObserver == nil else { return }
    locksObserver = NotificationCenter.default.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
    ) { _ in keepReadableWhenLocked() }
  }

  /// Answers lib/balsm_app/backup/backup_wiring.dart (diskFreeBytes): bytes
  /// free for important (user-initiated) data on the documents volume.
  private static func registerDisk(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "balsm/disk", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "beginExtraTime":
        // iOS ends the app if a task outlives its time, so expiry ends it too.
        var task = UIBackgroundTaskIdentifier.invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "backup") {
          UIApplication.shared.endBackgroundTask(task)
        }
        result(NSNumber(value: task.rawValue))
        return
      case "endExtraTime":
        if let id = call.arguments as? NSNumber {
          UIApplication.shared.endBackgroundTask(UIBackgroundTaskIdentifier(rawValue: id.intValue))
        }
        result(nil)
        return
      case "keepReadableWhenLocked":
        keepReadableWhenLocked()
        result(nil)
        return
      case "freeBytes":
        break
      default:
        result(FlutterMethodNotImplemented)
        return
      }
      do {
        let docs = try FileManager.default.url(
          for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let values = try docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let bytes = values.volumeAvailableCapacityForImportantUsage else {
          result(FlutterError(code: "unavailable", message: "free space unknown", details: nil))
          return
        }
        result(NSNumber(value: bytes))
      } catch {
        result(FlutterError(code: "unavailable", message: error.localizedDescription, details: nil))
      }
    }
  }
}
