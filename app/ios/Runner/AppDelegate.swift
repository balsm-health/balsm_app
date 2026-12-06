import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BalsmInstallSource") {
      Self.registerInstallSource(messenger: registrar.messenger())
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BalsmCloudKitBackup") {
      CloudKitBackupPlugin.register(messenger: registrar.messenger())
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
}
