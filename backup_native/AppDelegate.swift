import UIKit
import Flutter
import CoreLocation

@main
@objc class AppDelegate: FlutterAppDelegate {
    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        GeneratedPluginRegistrant.register(with: self)
        
        let controller : FlutterViewController = window?.rootViewController as! FlutterViewController
        let locationChannel = FlutterMethodChannel(
            name: "com.aura.app/location",
            binaryMessenger: controller.binaryMessenger
        )
        
        AuraLocationManager.shared.setup(channel: locationChannel)
        
        locationChannel.setMethodCallHandler({
            (call: FlutterMethodCall, result: @escaping FlutterResult) -> Void in
            switch call.method {
            case "startTracking":
                guard let args = call.arguments as? [String: Any],
                      let background = args["background"] as? Bool else {
                    result(FlutterError(code: "INVALID_ARGUMENTS", message: "background boolean expected", details: nil))
                    return
                }
                AuraLocationManager.shared.startTracking(background: background)
                result(true)
            case "stopTracking":
                AuraLocationManager.shared.stopTracking()
                result(true)
            case "getAuthorizationStatus":
                let status = CLLocationManager().authorizationStatus
                result(status.rawValue)
            default:
                result(FlutterMethodNotImplemented)
            }
        })
        
        // Handle iOS relaunch from location changes in the background
        if launchOptions?[UIApplication.LaunchOptionsKey.location] != nil {
            AuraLocationManager.shared.startTracking(background: true)
        }
        
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}
