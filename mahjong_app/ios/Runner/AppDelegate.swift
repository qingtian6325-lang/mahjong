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

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "MahjongPlatformChannel") {
      let channel = FlutterMethodChannel(
        name: "com.qingtian.mahjong/platform",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        switch call.method {
        case "getAppVersion":
          let shortVer =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "4.2.0"
          let buildNum =
            Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            ?? "1"
          result(["version": shortVer, "build": buildNum])

        case "openUrl":
          if let args = call.arguments as? [String: Any],
             let rawUrl = args["url"] as? String,
             let url = URL(string: rawUrl) {
            DispatchQueue.main.async {
              UIApplication.shared.open(url, options: [:]) { opened in
                result(opened)
              }
            }
          } else {
            result(false)
          }

        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }
}
