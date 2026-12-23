import Foundation

/// Component-wise comparison of the iPhone field and the model.
/// Both vectors are north, east, and down, in microteslas.
enum FieldDelta {
    static let componentCount = 3.0

    struct Result: Equatable {
        /// Root-mean-square of the three component deltas.
        var rms: Double
        /// Component delta with the largest magnitude, keeping its sign.
        var maxComponent: Double
    }

    static func compare(
        phoneNorth: Double,
        phoneEast: Double,
        phoneDown: Double,
        modelNorth: Double,
        modelEast: Double,
        modelDown: Double
    ) -> Result {
        let north = phoneNorth - modelNorth
        let east = phoneEast - modelEast
        let down = phoneDown - modelDown
        let rms = ((north * north + east * east + down * down) / componentCount).squareRoot()
        let maxComponent = [north, east, down].max { abs($0) < abs($1) } ?? 0
        return Result(rms: rms, maxComponent: maxComponent)
    }
}
