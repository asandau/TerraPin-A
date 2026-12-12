import Flutter
import UIKit

enum ShareBridge {
  static let channelName = "terrapin/share"
  static var pending: [String: String]?
  static var channel: FlutterMethodChannel?
  private static var lastRaw = ""
  private static var lastAcceptedAt = Date.distantPast

  static func accept(_ url: URL) {
    guard url.scheme == "terrapin", url.host == "share" else { return }
    let raw = url.absoluteString
    let now = Date()
    if raw == lastRaw, now.timeIntervalSince(lastAcceptedAt) < 1 { return }
    lastRaw = raw
    lastAcceptedAt = now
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

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    ShareBridge.accept(url)
    return super.application(app, open: url, options: options)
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
