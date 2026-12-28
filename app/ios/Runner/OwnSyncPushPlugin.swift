import CloudKit
import Flutter
import UIKit

/// Backs lib/balsm_app/own_sync/own_sync_push.dart: iCloud sends this iPhone a
/// silent message when another phone changed the zone `BalsmSync`. Dart asks
/// for it only behind the `own_cloud_sync_push` switch, which is off.
///
/// Without the Push Notifications capability registering fails, and without
/// the `remote-notification` background mode a message is given to Balsm only
/// while it is open. Both failures are quiet: sync goes on as before.
final class OwnSyncPushPlugin: NSObject, FlutterPlugin {
  private static let containerId = "iCloud.app.balsm.health"
  private static let zone = CKRecordZone.ID(zoneName: "BalsmSync", ownerName: CKCurrentUserDefaultName)
  private static let subscriptionId = "balsm-sync-changes"

  /// iOS allows about 30 seconds for a silent message.
  private static let longest: TimeInterval = 25

  private let channel: FlutterMethodChannel

  private init(channel: FlutterMethodChannel) { self.channel = channel }

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "balsm/sync_push", binaryMessenger: registrar.messenger())
    let plugin = OwnSyncPushPlugin(channel: channel)
    registrar.addMethodCallDelegate(plugin, channel: channel)
    registrar.addApplicationDelegate(plugin)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "start":
      subscribe()
      UIApplication.shared.registerForRemoteNotifications()
      result(nil)
    case "stop":
      // The subscription belongs to the iCloud account, so the patient's
      // other iPhones still use it. Only this one stops listening.
      UIApplication.shared.unregisterForRemoteNotifications()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Saving the one that is there already changes nothing. It is asked again
  /// at every start, so a failure needs no answer.
  private func subscribe() {
    let subscription = CKRecordZoneSubscription(zoneID: Self.zone, subscriptionID: Self.subscriptionId)
    let info = CKSubscription.NotificationInfo()
    // Silent: no text, sound or badge.
    info.shouldSendContentAvailable = true
    subscription.notificationInfo = info
    CKContainer(identifier: Self.containerId).privateCloudDatabase.save(subscription) { _, _ in }
  }

  func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) -> Bool {
    let message = CKNotification(fromRemoteNotificationDictionary: userInfo)
    guard message?.subscriptionID == Self.subscriptionId else { return false }
    var isOver = false
    func end(_ outcome: UIBackgroundFetchResult) {
      guard !isOver else { return }
      isOver = true
      completionHandler(outcome)
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.longest) { end(.failed) }
    // Dart answers when its run is over.
    channel.invokeMethod("changed", arguments: nil) { _ in end(.newData) }
    return true
  }
}
