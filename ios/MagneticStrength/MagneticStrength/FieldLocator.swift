import CoreLocation
#if os(iOS)
import CoreMotion
#endif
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
    /// Total field the iPhone magnetometer measures, in microteslas, one decimal.
    @Published var phoneMicrotesla = ""
    /// iPhone minus the model, in microteslas, with a sign.
    @Published var deltaMicrotesla = ""
    @Published var phoneNote: String?
    @Published var hasPhoneReading = false

    private let manager = CLLocationManager()
    private let field = GeomagneticField.shared
    private var generation = 0
    private var updating = false
    #if os(iOS)
    private let motion = CMMotionManager()
    private var modeledMicrotesla: Double?
    private var lastPhoneMicrotesla: Double?
    #endif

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
            #if os(iOS)
            modeledMicrotesla = total / 1000
            publishDelta()
            startPhoneField()
            #endif
        } catch {
            pending = false
            hasReading = false
            errorMessage = error.localizedDescription
        }
    }

    #if os(iOS)
    private func startPhoneField() {
        if motion.isDeviceMotionAvailable {
            guard !motion.isDeviceMotionActive else { return }
            if phoneNote == nil {
                phoneNote = "Reading this iPhone’s magnetometer…"
            }
            motion.deviceMotionUpdateInterval = 0.5
            motion.startDeviceMotionUpdates(to: .main) { [weak self] data, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        self.phoneNote = error.localizedDescription
                        return
                    }
                    guard let data else { return }
                    let field = data.magneticField.field
                    self.recordPhoneField(
                        x: field.x,
                        y: field.y,
                        z: field.z,
                        uncalibrated: data.magneticField.accuracy == .uncalibrated
                    )
                }
            }
            return
        }
        guard motion.isMagnetometerAvailable else {
            hasPhoneReading = false
            phoneMicrotesla = ""
            deltaMicrotesla = ""
            phoneNote = "This iPhone is not reporting a magnetic field."
            return
        }
        guard !motion.isMagnetometerActive else { return }
        phoneNote = "Reading this iPhone’s magnetometer…"
        motion.magnetometerUpdateInterval = 0.5
        motion.startMagnetometerUpdates(to: .main) { [weak self] data, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.phoneNote = error.localizedDescription
                    return
                }
                guard let data else { return }
                let field = data.magneticField
                self.recordPhoneField(x: field.x, y: field.y, z: field.z, uncalibrated: true)
            }
        }
    }

    private func recordPhoneField(x: Double, y: Double, z: Double, uncalibrated: Bool) {
        let micro = (x * x + y * y + z * z).squareRoot()
        lastPhoneMicrotesla = micro
        phoneMicrotesla = String(format: "%.1f", micro)
        hasPhoneReading = true
        phoneNote = uncalibrated ? "Move the iPhone in a figure eight so it can calibrate." : nil
        publishDelta()
    }

    private func publishDelta() {
        guard let phone = lastPhoneMicrotesla, let model = modeledMicrotesla else {
            deltaMicrotesla = ""
            return
        }
        deltaMicrotesla = String(format: "%+.1f", phone - model)
    }
    #endif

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
