import Flutter
import UIKit

enum ShareBridge {
  static let channelName = "terrapin/share"
  static var pending: [String: String]?
  static var channel: FlutterMethodChannel?

  static func accept(_ url: URL) {
    guard url.scheme == "terrapin", url.host == "share" else { return }
    let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    let payload = [
      "title": items?.first(where: { $0.name == "title" })?.value ?? "",
      "text": items?.first(where: { $0.name == "text" })?.value ?? "",
      "url": items?.first(where: { $0.name == "url" })?.value ?? "",
    ]
    pending = payload
    channel?.invokeMethod("shared", arguments: payload)
  }
}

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
    let channel = FlutterMethodChannel(
      name: ShareBridge.channelName,
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    ShareBridge.channel = channel
    channel.setMethodCallHandler { call, result in
      if call.method == "initialShare" {
        result(ShareBridge.pending)
        ShareBridge.pending = nil
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }
}
