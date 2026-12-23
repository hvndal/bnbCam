import CoreLocation
import Foundation

/// Keeps a fresh location, reverse-geocoded street address, and compass heading while the camera is open.
@MainActor
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var location: CLLocation?
    @Published private(set) var address: String?
    @Published private(set) var heading: CLHeading?
    @Published private(set) var authorization: CLAuthorizationStatus

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodedLocation: CLLocation?
    private var lastGeocodeTime: Date = .distantPast

    override init() {
        authorization = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = 1
    }

    func requestPermission() {
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
    }

    func start() {
        requestPermission()
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stop() {
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
        geocoder.cancelGeocode()
    }

    private func reverseGeocodeIfNeeded(_ loc: CLLocation) {
        guard loc.horizontalAccuracy >= 0 else { return }
        let movedFarEnough = lastGeocodedLocation.map { loc.distance(from: $0) >= 25 } ?? true
        let enoughTimeElapsed = Date().timeIntervalSince(lastGeocodeTime) >= 15
        guard (movedFarEnough || address == nil), enoughTimeElapsed, !geocoder.isGeocoding else { return }

        lastGeocodedLocation = loc
        lastGeocodeTime = Date()
        geocoder.reverseGeocodeLocation(loc) { [weak self] placemarks, _ in
            guard let place = placemarks?.first else { return }
            let street = [place.subThoroughfare, place.thoroughfare].compactMap { $0 }.joined(separator: " ")
            let parts = [street, place.locality, place.administrativeArea, place.isoCountryCode]
                .map { $0?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
                .filter { !$0.isEmpty }
            guard !parts.isEmpty else { return }
            let formatted = parts.joined(separator: ", ")
            Task { @MainActor [weak self] in
                self?.address = formatted
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        Task { @MainActor in
            self.location = last
            self.reverseGeocodeIfNeeded(last)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        Task { @MainActor in self.heading = newHeading }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.manager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}
