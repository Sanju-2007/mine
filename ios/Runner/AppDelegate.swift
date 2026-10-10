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
                let token = args["token"] as? String ?? ""
                let uploadUrl = args["uploadUrl"] as? String ?? ""
                AuraLocationManager.shared.startTracking(background: background, token: token, uploadUrl: uploadUrl)
                result(true)
            case "updateAuthToken":
                guard let args = call.arguments as? [String: Any] else {
                    result(FlutterError(code: "INVALID_ARGUMENTS", message: "arguments dictionary expected", details: nil))
                    return
                }
                let token = args["token"] as? String ?? ""
                let uploadUrl = args["uploadUrl"] as? String ?? ""
                AuraLocationManager.shared.updateToken(token: token, uploadUrl: uploadUrl)
                result(true)
            case "stopTracking":
                AuraLocationManager.shared.stopTracking()
                result(true)
            case "getAuthorizationStatus":
                let status: CLAuthorizationStatus
                if #available(iOS 14.0, *) {
                    status = CLLocationManager().authorizationStatus
                } else {
                    status = CLLocationManager.authorizationStatus()
                }
                result(status.rawValue)
            default:
                result(FlutterMethodNotImplemented)
            }
        })
        
        // Handle iOS relaunch from location changes in the background
        if launchOptions?[UIApplication.LaunchOptionsKey.location] != nil {
            AuraLocationManager.shared.startTracking(background: true, token: "", uploadUrl: "")
        }
        
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }
}

@objc class AuraLocationManager: NSObject, CLLocationManagerDelegate {
    @objc static let shared = AuraLocationManager()
    private let locationManager = CLLocationManager()
    private var channel: FlutterMethodChannel?
    private var isSharing = false
    private var authToken: String?
    private var uploadUrl: String?
    
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10 // Update every 10 meters to balance battery and cadence
        locationManager.pausesLocationUpdatesAutomatically = true
        locationManager.activityType = .fitness
    }
    
    @objc func setup(channel: FlutterMethodChannel) {
        self.channel = channel
    }

    @objc func updateToken(token: String, uploadUrl: String) {
        self.authToken = token
        self.uploadUrl = uploadUrl
    }
    
    @objc func startTracking(background: Bool, token: String, uploadUrl: String) {
        isSharing = true
        self.authToken = token
        self.uploadUrl = uploadUrl
        
        if background {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.showsBackgroundLocationIndicator = true
        } else {
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.showsBackgroundLocationIndicator = false
        }
        
        // Request authorization if not yet determined
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = locationManager.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }
        
        if status == .notDetermined {
            locationManager.requestAlwaysAuthorization()
        } else {
            locationManager.startUpdatingLocation()
        }
    }
    
    @objc func stopTracking() {
        isSharing = false
        locationManager.stopUpdatingLocation()
        locationManager.allowsBackgroundLocationUpdates = false
        locationManager.showsBackgroundLocationIndicator = false
    }
    
    // CLLocationManagerDelegate implementation
    // iOS 14+ delegate method
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status: CLAuthorizationStatus
        if #available(iOS 14.0, *) {
            status = manager.authorizationStatus
        } else {
            status = CLLocationManager.authorizationStatus()
        }
        handleAuthorizationChange(status)
    }

    // iOS 13 and below delegate method
    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        handleAuthorizationChange(status)
    }

    private func handleAuthorizationChange(_ status: CLAuthorizationStatus) {
        if status == .authorizedAlways || status == .authorizedWhenInUse {
            if isSharing {
                locationManager.startUpdatingLocation()
            }
        }
        channel?.invokeMethod("onPermissionChanged", arguments: status.rawValue)
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, isSharing else { return }
        
        // Get battery level & status
        UIDevice.current.isBatteryMonitoringEnabled = true
        let batteryLevel = Int(UIDevice.current.batteryLevel * 100)
        let batteryState = UIDevice.current.batteryState
        let isCharging = (batteryState == .charging || batteryState == .full)
        
        let payload: [String: Any] = [
            "latitude": location.coordinate.latitude,
            "longitude": location.coordinate.longitude,
            "accuracy": location.horizontalAccuracy,
            "timestamp": Int(location.timestamp.timeIntervalSince1970 * 1000),
            "speed": location.speed,
            "heading": location.course,
            "altitude": location.altitude,
            "batteryPercentage": batteryLevel >= 0 ? batteryLevel : 100,
            "isCharging": isCharging
        ]
        channel?.invokeMethod("onLocationUpdate", arguments: payload)
        uploadLocationDirectly(payload)
    }

    private func uploadLocationDirectly(_ payload: [String: Any]) {
        guard let token = authToken, let urlStr = uploadUrl, let url = URL(string: urlStr) else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        
        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])
            let task = URLSession.shared.dataTask(with: request) { data, response, error in
                if let error = error {
                    print("AuraLocationManager: Direct upload failed: \(error.localizedDescription)")
                } else if let httpResponse = response as? HTTPURLResponse {
                    print("AuraLocationManager: Direct upload response code: \(httpResponse.statusCode)")
                }
            }
            task.resume()
        } catch {
            print("AuraLocationManager: JSON serialization failed: \(error.localizedDescription)")
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("AuraLocationManager didFailWithError: \(error.localizedDescription)")
        channel?.invokeMethod("onError", arguments: error.localizedDescription)
    }
}
