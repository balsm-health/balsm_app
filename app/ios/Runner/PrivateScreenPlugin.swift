import Flutter
import LocalAuthentication
import UIKit

/// Backs lib/balsm_app/own_sync/private_screen.dart: asks for the iPhone's own
/// lock, and covers the screen in the app switcher while a code is on it. iOS
/// does not let an app prevent a screenshot or a recording: Dart is told of it
/// and ends the code. What is on the screen never comes here.
final class PrivateScreenPlugin {
  private let channel: FlutterMethodChannel
  private var observers: [NSObjectProtocol] = []
  private var cover: UIView?

  private init(channel: FlutterMethodChannel) { self.channel = channel }

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "balsm/private_screen", binaryMessenger: messenger)
    let plugin = PrivateScreenPlugin(channel: channel)
    channel.setMethodCallHandler { call, result in plugin.handle(call, result: result) }
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "unlock":
      unlock(reason: (call.arguments as? [String: Any])?["reason"] as? String ?? "", result: result)
    case "hide":
      hide()
      result(nil)
    case "show":
      show()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func unlock(reason: String, result: @escaping FlutterResult) {
    let context = LAContext()
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
      return result((error as? LAError)?.code == .passcodeNotSet ? "none" : "refused")
    }
    context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { isOpened, _ in
      DispatchQueue.main.async { result(isOpened ? "opened" : "refused") }
    }
  }

  private func hide() {
    show()
    let center = NotificationCenter.default
    func on(_ name: Notification.Name, _ body: @escaping (PrivateScreenPlugin) -> Void) {
      observers.append(
        center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
          if let self { body(self) }
        })
    }
    on(UIScene.willDeactivateNotification) { $0.coverScreen() }
    on(UIScene.didActivateNotification) { $0.uncover() }
    on(UIApplication.userDidTakeScreenshotNotification) { $0.tellOfPicture() }
    on(UIScreen.capturedDidChangeNotification) { $0.tellIfRecorded() }
    // It may have been recorded all along. Dart then shows no code at all.
    DispatchQueue.main.async { [weak self] in self?.tellIfRecorded() }
  }

  private func show() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    uncover()
  }

  private var window: UIWindow? {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first
  }

  private func coverScreen() {
    guard cover == nil, let window else { return }
    let view = UIView(frame: window.bounds)
    view.backgroundColor = .systemBackground
    view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(view)
    cover = view
  }

  private func uncover() {
    cover?.removeFromSuperview()
    cover = nil
  }

  private func tellIfRecorded() {
    if window?.screen.isCaptured ?? false { tellOfPicture() }
  }

  private func tellOfPicture() { channel.invokeMethod("picture", arguments: nil) }
}
