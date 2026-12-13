import CoreLocation
import Geomagnetism
import SwiftUI

@MainActor
final class FieldLocator: NSObject, ObservableObject {
    @Published var microtesla = ""
    @Published var nanotesla = ""
    @Published var place = ""
    @Published var modelLine = ""
    @Published var zoneNote: String?
    @Published var errorMessage: String?
    @Published var pending = false
    @Published var hasReading = false

    private let manager = CLLocationManager()
    private let field = GeomagneticField.shared
    private var generation = 0
    private var updating = false

    override init() {
        super.init()
        manager.delegate = self
        // A hundred metres is plenty: the main field barely changes across a city block,
        // and the watch gets a fix sooner than it does at best GPS accuracy.
        #if os(watchOS)
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        #else
        manager.desiredAccuracy = kCLLocationAccuracyBest
        #endif
    }

    func locate() {
        errorMessage = nil
        pending = true
        generation += 1
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            beginFix()
        case .denied, .restricted:
            finishDenied()
        @unknown default:
            finishUnavailable()
        }
    }

    /// The clock starts after permission is granted. iOS can sit on the
    /// permission sheet longer than a GPS timeout.
    private func beginFix() {
        let token = generation
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard token == self.generation, self.pending else { return }
            self.manager.stopUpdatingLocation()
            self.updating = false
            self.pending = false
            self.errorMessage = "The location request timed out. Try again."
        }
        manager.requestLocation()
    }

    private func finishDenied() {
        manager.stopUpdatingLocation()
        updating = false
        pending = false
        errorMessage = "Allow location for Magnetic Strength, then try again."
    }

    private func finishUnavailable() {
        manager.stopUpdatingLocation()
        updating = false
        pending = false
        errorMessage = "Your location is unavailable. Turn on Location Services and try again."
    }

    private func apply(_ location: CLLocation) {
        manager.stopUpdatingLocation()
        updating = false
        let altitude = location.verticalAccuracy >= 0 ? location.ellipsoidalAltitude : 0
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.year, .month, .day], from: Date())
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            finishUnavailable()
            return
        }
        do {
            let reading = try field.reading(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                altitudeM: altitude,
                year: year,
                month: month,
                day: day
            )
            let total = reading.field.total
            microtesla = String(format: "%.1f", total / 1000)
            nanotesla = Self.grouped(Int(total.rounded())) + " nT"
            let accuracy = location.horizontalAccuracy >= 0
                ? " · within \(Int(location.horizontalAccuracy.rounded())) m"
                : ""
            place = String(format: "%.4f°, %.4f°", location.coordinate.latitude, location.coordinate.longitude) + accuracy
            let sign = reading.field.declination > 0 ? "+" : ""
            modelLine = "\(reading.modelName) · declination \(sign)\(String(format: "%.1f", reading.field.declination))°"
            zoneNote = reading.zoneNote
            hasReading = true
            errorMessage = nil
            pending = false
        } catch {
            pending = false
            hasReading = false
            errorMessage = error.localizedDescription
        }
    }

    private static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

extension FieldLocator: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.pending else { return }
            switch status {
            case .authorizedAlways, .authorizedWhenInUse:
                self.beginFix()
            case .denied, .restricted:
                self.finishDenied()
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            self.apply(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let code = (error as? CLError)?.code
        Task { @MainActor in
            guard self.pending else { return }
            if code == .denied {
                self.finishDenied()
                return
            }
            if code == .locationUnknown {
                return
            }
            if !self.updating {
                self.updating = true
                manager.startUpdatingLocation()
                return
            }
            self.finishUnavailable()
        }
    }
}
