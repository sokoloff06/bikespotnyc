import AdSupport
import AppTrackingTransparency
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let attChannelName = "com.visokolov.bikespotnyc/att"
  private let destinationChannelName = "com.visokolov.bikespotnyc/incoming_destination"
  private var destinationChannel: FlutterMethodChannel?
  private var pendingDestination: String?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      pendingDestination = url.absoluteString
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    let raw = url.absoluteString
    if let channel = destinationChannel {
      channel.invokeMethod("onDestinationShared", arguments: raw)
    } else {
      pendingDestination = raw
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()

    let attChannel = FlutterMethodChannel(name: attChannelName, binaryMessenger: messenger)
    attChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result("notDetermined")
        return
      }
      switch call.method {
      case "getTrackingStatus":
        result(self.currentTrackingStatus())
      case "requestTrackingAuthorization":
        self.requestTrackingAuthorization(retriesRemaining: 10, completion: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    let destChannel = FlutterMethodChannel(name: destinationChannelName, binaryMessenger: messenger)
    destChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      if call.method == "consumeInitialDestination" {
        let value = self.pendingDestination
        self.pendingDestination = nil
        result(value)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    self.destinationChannel = destChannel
  }

  private func currentTrackingStatus() -> String {
    if #available(iOS 14, *) {
      let status = ATTrackingManager.trackingAuthorizationStatus
      if status == .authorized {
        // Ensures AdSupport.framework stays linked for Firebase Analytics IDFA access.
        _ = ASIdentifierManager.shared().advertisingIdentifier
      }
      return statusString(status)
    }
    return "authorized"
  }

  private func requestTrackingAuthorization(
    retriesRemaining: Int,
    completion: @escaping FlutterResult
  ) {
    DispatchQueue.main.async {
      if #available(iOS 14, *) {
        let current = ATTrackingManager.trackingAuthorizationStatus
        if current != .notDetermined {
          completion(self.statusString(current))
          return
        }
        guard UIApplication.shared.applicationState == .active else {
          if retriesRemaining > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
              self.requestTrackingAuthorization(
                retriesRemaining: retriesRemaining - 1,
                completion: completion
              )
            }
          } else {
            completion(self.statusString(current))
          }
          return
        }
        ATTrackingManager.requestTrackingAuthorization { status in
          if status == .authorized {
            _ = ASIdentifierManager.shared().advertisingIdentifier
          }
          DispatchQueue.main.async {
            completion(self.statusString(status))
          }
        }
      } else {
        completion("authorized")
      }
    }
  }

  @available(iOS 14, *)
  private func statusString(_ status: ATTrackingManager.AuthorizationStatus) -> String {
    switch status {
    case .authorized:
      return "authorized"
    case .denied:
      return "denied"
    case .restricted:
      return "restricted"
    case .notDetermined:
      return "notDetermined"
    @unknown default:
      return "notDetermined"
    }
  }
}
