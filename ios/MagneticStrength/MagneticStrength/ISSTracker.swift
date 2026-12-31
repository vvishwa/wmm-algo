import CoreLocation
import Foundation

/// Downloads the ISS position and checks whether it is above this iPhone.
/// The phone’s own location stays on the device.
@MainActor
final class ISSTracker: ObservableObject {
    @Published var above = false
    @Published var elevation: Double?
    @Published var latitude: Double?
    @Published var longitude: Double?
    @Published var altitudeKm: Double?
    /// Coming orbit and the path just flown, as latitude and longitude.
    @Published var trajectory: [ISSTrackPoint] = []
    @Published var status = "Checking the ISS position…"

    /// Called on the main actor after every position check.
    var onUpdate: (() -> Void)?

    private var observer: CLLocation?
    private var poll: Task<Void, Never>?
    private var fetching = false
    private var lastElevation: Double?
    private var aboveDegrees = Int(ISSGeometry.aboveElevationDegrees)
    private var lastTrajectoryAt = Date.distantPast
    private var fetchingTrajectory = false

    func setAboveDegrees(_ degrees: Int) {
        aboveDegrees = ISSGeometry.sanitizedAboveDegrees(degrees)
        refreshFromLastElevation()
    }

    func updateObserver(_ location: CLLocation) {
        observer = location
        refreshFromLastElevation()
        start()
    }

    func start() {
        guard poll == nil else { return }
        poll = Task { @MainActor in
            while !Task.isCancelled {
                await fetch()
                // A pass within a few degrees of vertical can last only several seconds.
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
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
                noteUnavailable("ISS position is unavailable (HTTP \(code)).")
                return
            }
            let position = try JSONDecoder().decode(ISSPosition.self, from: data)
            apply(position)
            Task { await refreshTrajectory() }
        } catch {
            // Stopping or restarting the poll cancels the request in flight.
            // That is not a failed download, so keep the last elevation and status.
            if Task.isCancelled || Self.isCancellation(error) { return }
            noteUnavailable("ISS position is unavailable. \(error.localizedDescription)")
        }
    }

    private static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let urlError = error as? URLError
        return urlError?.code == .cancelled
    }

    /// A failed download is not the station setting. Keep the last elevation
    /// so a pass already underway is not closed by a network error.
    private func noteUnavailable(_ message: String) {
        status = message
        onUpdate?()
    }

    private func apply(_ position: ISSPosition) {
        guard let observer else {
            status = "ISS position received. Waiting for this iPhone’s location."
            above = false
            elevation = nil
            onUpdate?()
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
        latitude = position.latitude
        longitude = position.longitude
        altitudeKm = position.altitude
        refreshFromLastElevation()
    }

    private func refreshFromLastElevation() {
        guard let nextElevation = lastElevation else { return }
        elevation = nextElevation
        above = ISSGeometry.isAbove(elevationDegrees: nextElevation, thresholdDegrees: Double(aboveDegrees))
        let angle = String(format: "%.1f", nextElevation)
        if above {
            status = "ISS is within \(aboveDegrees)° of vertical · elevation \(angle)°. The flashlight is blinking."
        } else {
            status = "ISS elevation \(angle)°. The flashlight stays off until the station is within \(aboveDegrees)° of vertical."
        }
        onUpdate?()
    }

    /// One orbit is about 93 minutes. Refresh the drawn path every two minutes.
    private func refreshTrajectory() async {
        guard !fetchingTrajectory else { return }
        guard Date().timeIntervalSince(lastTrajectoryAt) > 120 || trajectory.isEmpty else { return }
        fetchingTrajectory = true
        defer { fetchingTrajectory = false }
        let now = Int(Date().timeIntervalSince1970)
        let stamps = stride(from: now - 12 * 60, through: now + 93 * 60, by: 3 * 60).map(String.init)
        var points: [ISSTrackPoint] = []
        for batch in stride(from: 0, to: stamps.count, by: 20) {
            let slice = stamps[batch..<min(batch + 20, stamps.count)].joined(separator: ",")
            guard let url = URL(string: "https://api.wheretheiss.at/v1/satellites/25544/positions?timestamps=\(slice)&units=kilometers") else { return }
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard (200..<300).contains(code) else { return }
                let positions = try JSONDecoder().decode([ISSPosition].self, from: data)
                points.append(contentsOf: positions.map {
                    ISSTrackPoint(latitude: $0.latitude, longitude: $0.longitude, timestamp: $0.timestamp ?? 0)
                })
            } catch {
                if Task.isCancelled || Self.isCancellation(error) { return }
                return
            }
        }
        guard points.count >= 2 else { return }
        trajectory = points.sorted { $0.timestamp < $1.timestamp }
        lastTrajectoryAt = Date()
        onUpdate?()
    }
}

/// One sample on the ISS path.
struct ISSTrackPoint: Equatable {
    var latitude: Double
    var longitude: Double
    var timestamp: TimeInterval
}

private struct ISSPosition: Decodable {
    var latitude: Double
    var longitude: Double
    var altitude: Double
    var timestamp: TimeInterval?
}
