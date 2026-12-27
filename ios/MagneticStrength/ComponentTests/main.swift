import Foundation

func expect(_ condition: Bool, _ message: String) {
    if !condition {
        fputs("FAIL: \(message)\n", stderr)
        exit(1)
    }
}

let same = FieldDelta.compare(
    phoneNorth: 20,
    phoneEast: 2,
    phoneDown: 40,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
expect(same.rms == 0, "matching components give a zero delta")
expect(same.maxComponent == 0, "matching components give a zero max")

let shifted = FieldDelta.compare(
    phoneNorth: 23,
    phoneEast: 2,
    phoneDown: 40,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
let expected = (9.0 / 3.0).squareRoot()
expect(abs(shifted.rms - expected) < 1e-12, "delta is the RMS of the component differences")
expect(shifted.maxComponent == 3, "max component keeps the largest signed difference")

let mixed = FieldDelta.compare(
    phoneNorth: 21,
    phoneEast: -2,
    phoneDown: 43,
    modelNorth: 20,
    modelEast: 2,
    modelDown: 40
)
expect(mixed.maxComponent == -4, "max component keeps the largest signed difference")

let overhead = ISSGeometry.elevationDegrees(
    observerLatitude: 47.62,
    observerLongitude: -122.35,
    observerAltitudeM: 0,
    issLatitude: 47.62,
    issLongitude: -122.35,
    issAltitudeKm: 420
)
expect(overhead > 89, "the ISS directly overhead is near 90 degrees")
expect(ISSGeometry.isAbove(elevationDegrees: overhead), "an overhead pass is within the chosen angle of vertical")
expect(
    ISSGeometry.isAbove(elevationDegrees: overhead, thresholdDegrees: 10),
    "a station directly overhead counts when the control is 10"
)
expect(ISSGeometry.degreesFromVertical(elevationDegrees: 90) == 0, "straight up is 0 degrees from vertical")
expect(ISSGeometry.degreesFromVertical(elevationDegrees: 80) == 10, "80 degrees elevation is 10 degrees from vertical")
expect(
    ISSGeometry.aboveChoices == [10, 20, 30, 40, 50, 60],
    "the ISS angle menu runs from 10 to 60 in steps of 10"
)
expect(ISSGeometry.sanitizedAboveDegrees(10) == 10, "10 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(60) == 60, "60 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(30) == 30, "30 degrees stays on the menu")
expect(ISSGeometry.sanitizedAboveDegrees(5) == 60, "an old 5 degree setting falls back to 60")
expect(ISSGeometry.sanitizedAboveDegrees(-1) == 60, "a negative angle falls back to 60")
expect(ISSGeometry.sanitizedAboveDegrees(70) == 60, "an angle outside the menu falls back to 60")
expect(
    ISSGeometry.isAbove(elevationDegrees: 80, thresholdDegrees: 10),
    "a station 10 degrees from vertical counts when the control is 10"
)
expect(
    !ISSGeometry.isAbove(elevationDegrees: 79, thresholdDegrees: 10),
    "a station more than 10 degrees from vertical does not count"
)
expect(
    ISSGeometry.isAbove(elevationDegrees: 30, thresholdDegrees: 60),
    "a station 60 degrees from vertical counts when the control is 60"
)
expect(
    !ISSGeometry.isAbove(elevationDegrees: 29, thresholdDegrees: 60),
    "a station more than 60 degrees from vertical does not count"
)
expect(
    !ISSGeometry.isAbove(elevationDegrees: -39, thresholdDegrees: 60),
    "a negative elevation is far from vertical"
)

let opposite = ISSGeometry.elevationDegrees(
    observerLatitude: 47.62,
    observerLongitude: -122.35,
    observerAltitudeM: 0,
    issLatitude: -47.62,
    issLongitude: 57.65,
    issAltitudeKm: 420
)
expect(opposite < 0, "the ISS on the far side of Earth is below the horizon")
expect(!ISSGeometry.isAbove(elevationDegrees: opposite), "a station below the horizon is not within the chosen angle of vertical")

expect(
    ISSPassLog.event(wasAbove: nil, isAbove: true) == .started,
    "opening the app while the ISS is already up starts a pass"
)
expect(
    ISSPassLog.event(wasAbove: nil, isAbove: false) == .none,
    "the first check below 10 degrees is not a pass"
)
expect(
    ISSPassLog.event(wasAbove: false, isAbove: true) == .started,
    "rising through 10 degrees starts a pass"
)
expect(
    ISSPassLog.event(wasAbove: true, isAbove: true) == .continued,
    "staying above 10 degrees continues the same pass"
)
expect(
    ISSPassLog.event(wasAbove: true, isAbove: false) == .ended,
    "dropping below 10 degrees ends the pass"
)
expect(
    ISSPassLog.event(wasAbove: false, isAbove: false) == .none,
    "staying below 10 degrees is not a pass"
)

print("Component tests passed")
