import Foundation
import CoreLocation
import Flutter

@objc class AuraLocationManager: NSObject, CLLocationManagerDelegate {
    @objc static let shared = AuraLocationManager()
    private let locationManager = CLLocationManager()
    private var channel: FlutterMethodChannel?
    private var isSharing = false
    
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
    
    @objc func startTracking(background: Bool) {
        isSharing = true
        if background {
            locationManager.allowsBackgroundLocationUpdates = true
            locationManager.showsBackgroundLocationIndicator = true
        } else {
            locationManager.allowsBackgroundLocationUpdates = false
            locationManager.showsBackgroundLocationIndicator = false
        }
        
        // Request authorization if not yet determined
        let status = locationManager.authorizationStatus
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
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        if status == .authorizedAlways || status == .authorizedWhenInUse {
            if isSharing {
                manager.startUpdatingLocation()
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
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("AuraLocationManager didFailWithError: \(error.localizedDescription)")
        channel?.invokeMethod("onError", arguments: error.localizedDescription)
    }
}
