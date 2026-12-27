import Foundation

/// Where the ISS sits in the sky above a point on Earth.
enum ISSGeometry {
    /// Default maximum difference, in degrees, from straight up above the iPhone.
    /// 60° is the widest choice, so the light and the log get the longest window.
    static let aboveElevationDegrees = 60.0
    /// Menu choices for that difference: 10° through 60°, in steps of 10°.
    static let aboveChoices: [Int] = Array(stride(from: 10, through: 60, by: 10))

    /// Keep a saved or chosen angle on the menu. Anything else falls back to 60°.
    static func sanitizedAboveDegrees(_ value: Int) -> Int {
        aboveChoices.contains(value) ? value : Int(aboveElevationDegrees)
    }

    static func elevationDegrees(
        observerLatitude: Double,
        observerLongitude: Double,
        observerAltitudeM: Double,
        issLatitude: Double,
        issLongitude: Double,
        issAltitudeKm: Double
    ) -> Double {
        let observer = ecef(
            latitude: observerLatitude,
            longitude: observerLongitude,
            altitudeKm: observerAltitudeM / 1000
        )
        let station = ecef(
            latitude: issLatitude,
            longitude: issLongitude,
            altitudeKm: issAltitudeKm
        )
        let lookEast = station.x - observer.x
        let lookNorth = station.y - observer.y
        let lookUp = station.z - observer.z
        let lat = observerLatitude * .pi / 180
        let lon = observerLongitude * .pi / 180
        let east = -sin(lon) * lookEast + cos(lon) * lookNorth
        let north = -sin(lat) * cos(lon) * lookEast - sin(lat) * sin(lon) * lookNorth + cos(lat) * lookUp
        let up = cos(lat) * cos(lon) * lookEast + cos(lat) * sin(lon) * lookNorth + sin(lat) * lookUp
        let horizontal = (east * east + north * north).squareRoot()
        return atan2(up, horizontal) * 180 / .pi
    }

    /// Degrees away from the vertical above the iPhone. Zero means the station is directly overhead.
    static func degreesFromVertical(elevationDegrees: Double) -> Double {
        90 - elevationDegrees
    }

    /// True when the ISS is above the phone and no farther from vertical than the chosen angle.
    /// A station directly overhead can compute a hair under 90°, so a tiny slack keeps a 0° control able to match.
    static func isAbove(elevationDegrees: Double, thresholdDegrees: Double = aboveElevationDegrees) -> Bool {
        degreesFromVertical(elevationDegrees: elevationDegrees) <= thresholdDegrees + 1e-6
    }

    /// Spherical Earth is enough for an overhead check. Distances are kilometres.
    private static func ecef(latitude: Double, longitude: Double, altitudeKm: Double) -> (x: Double, y: Double, z: Double) {
        let radius = 6371.0 + altitudeKm
        let lat = latitude * .pi / 180
        let lon = longitude * .pi / 180
        return (
            radius * cos(lat) * cos(lon),
            radius * cos(lat) * sin(lon),
            radius * sin(lat)
        )
    }
}
