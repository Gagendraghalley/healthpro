import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // The number on the app icon: the unread notifications, as on the bell
    // (PushRepository.showUnread). Pushes set it while the app is closed.
    if let registrar = registrar(forPlugin: "KuzuBadge") {
      FlutterMethodChannel(name: "kuzu_help/badge", binaryMessenger: registrar.messenger())
        .setMethodCallHandler { call, result in
          guard call.method == "set", let count = call.arguments as? Int else {
            result(FlutterMethodNotImplemented)
            return
          }
          if #available(iOS 16.0, *) {
            UNUserNotificationCenter.current().setBadgeCount(count)
          } else {
            UIApplication.shared.applicationIconBadgeNumber = count
          }
          result(nil)
        }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}
