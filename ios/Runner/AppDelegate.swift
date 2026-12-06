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
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NotificationSettings")
    let channel = FlutterMethodChannel(
      name: "com.venapp.app/notification_settings",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "openNotificationSettings" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let settingsUrl = URL(string: UIApplication.openSettingsURLString) else {
        result(FlutterError(
          code: "notification_settings_unavailable",
          message: "System notification settings are not available.",
          details: nil
        ))
        return
      }
      UIApplication.shared.open(settingsUrl) { opened in
        if opened {
          result(nil)
        } else {
          result(FlutterError(
            code: "notification_settings_unavailable",
            message: "System notification settings could not be opened.",
            details: nil
          ))
        }
      }
    }
  }
}
