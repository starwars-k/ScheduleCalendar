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
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AppIconChannel")
    let channel = FlutterMethodChannel(
      name: "schedule_calendar/app_icon",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      guard call.method == "setAppIcon",
            let arguments = call.arguments as? [String: String],
            let style = arguments["icon"] else {
        result(FlutterMethodNotImplemented)
        return
      }

      let iconName: String?
      switch style {
      case "classic":
        iconName = nil
      case "white":
        iconName = "white"
      case "black":
        iconName = "black"
      case "slate":
        iconName = "slate"
      case "sand":
        iconName = "sand"
      case "green":
        iconName = "green"
      case "red":
        iconName = "red"
      case "pink":
        iconName = "pink"
      case "yellow":
        iconName = "yellow"
      case "purple":
        iconName = "purple"
      default:
        result(FlutterError(
          code: "invalid_icon",
          message: "Unsupported app icon style.",
          details: nil
        ))
        return
      }

      guard UIApplication.shared.supportsAlternateIcons else {
        result(false)
        return
      }
      UIApplication.shared.setAlternateIconName(iconName) { error in
        if let error {
          result(FlutterError(
            code: "icon_change_failed",
            message: error.localizedDescription,
            details: nil
          ))
        } else {
          result(true)
        }
      }
    }
  }
}
