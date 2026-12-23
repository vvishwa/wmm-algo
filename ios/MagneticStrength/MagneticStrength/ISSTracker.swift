import CoreLocation
import Foundation

/// Downloads the ISS position and checks whether it is above this iPhone.
/// The phone’s own location stays on the device.
@MainActor
final class ISSTracker: ObservableObject {
    @Published var above = false
    @Published var elevation: Double?
    @Published var status = "ISS tracking starts after this iPhone has a location."

    private var observer: CLLocation?
    private var timer: Timer?
    private var fetching = false
    private var lastElevation: Double?

    func updateObserver(_ location: CLLocation) {
        observer = location
        refreshFromLastElevation()
        start()
    }

    func start() {
        guard timer == nil else {
            Task { await fetch() }
            return
        }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                await self.fetch()
            }
        }
        Task { await fetch() }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func fetch() async {
        guard !fetching else { return }
        fetching = true
        defer { fetching = false }
        guard let url = URL(string: "https://api.wheretheiss.at/v1/satellites/25544") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200..<300).contains(code) else {
                noteUnavailable()
                return
            }
            let position = try JSONDecoder().decode(ISSPosition.self, from: data)
            apply(position)
        } catch {
            noteUnavailable()
        }
    }

    /// A failed download is not the station setting. Keep the last elevation
    /// so a pass already underway is not closed by a network error.
    private func noteUnavailable() {
        status = "ISS position is unavailable."
    }

    private func apply(_ position: ISSPosition) {
        guard let observer else {
            status = "ISS tracking starts after this iPhone has a location."
            above = false
            elevation = nil
            return
        }
        let altitude = observer.verticalAccuracy >= 0 ? observer.ellipsoidalAltitude : 0
        let elevation = ISSGeometry.elevationDegrees(
            observerLatitude: observer.coordinate.latitude,
            observerLongitude: observer.coordinate.longitude,
            observerAltitudeM: altitude,
            issLatitude: position.latitude,
            issLongitude: position.longitude,
            issAltitudeKm: position.altitude
        )
        lastElevation = elevation
        refreshFromLastElevation()
    }

    private func refreshFromLastElevation() {
        guard let nextElevation = lastElevation else { return }
        elevation = nextElevation
        above = ISSGeometry.isAbove(elevationDegrees: nextElevation)
        let angle = String(format: "%.0f", nextElevation)
        if above {
            status = "ISS is above this iPhone · elevation \(angle)°."
        } else {
            status = "ISS elevation \(angle)°. The light blinks when the station is above this iPhone."
        }
    }
}

private struct ISSPosition: Decodable {
    var latitude: Double
    var longitude: Double
    var altitude: Double
}
