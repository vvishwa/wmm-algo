import Foundation

public enum ConcreteModelID: String, CaseIterable, Sendable {
    case wmm2025
    case wmm2020
    case wmm2015v2
    case wmm2015
    case wmm2010
    case igrf14
}

struct ModelSpec {
    var id: ConcreteModelID
    var name: String
    var start: Double
    var end: Double
    var file: String
    var kind: String
}

let modelSpecs: [ConcreteModelID: ModelSpec] = [
    .wmm2025: ModelSpec(id: .wmm2025, name: "WMM-2025", start: 2025, end: 2030, file: "wmm/WMM_2025.COF", kind: "wmm"),
    .wmm2020: ModelSpec(id: .wmm2020, name: "WMM-2020", start: 2020, end: 2025, file: "wmm/WMM_2020.COF", kind: "wmm"),
    .wmm2015v2: ModelSpec(id: .wmm2015v2, name: "WMM-2015v2", start: 2015, end: 2020, file: "wmm/WMM_2015v2.COF", kind: "wmm"),
    .wmm2015: ModelSpec(id: .wmm2015, name: "WMM-2015", start: 2015, end: 2020, file: "wmm/WMM_2015.COF", kind: "wmm"),
    .wmm2010: ModelSpec(id: .wmm2010, name: "WMM-2010", start: 2010, end: 2015, file: "wmm/WMM_2010.COF", kind: "wmm"),
    .igrf14: ModelSpec(id: .igrf14, name: "IGRF-14", start: 1900, end: 2030, file: "igrf/IGRF14.shc", kind: "igrf"),
]

func modelForDate(_ decimalYear: Double) throws -> ConcreteModelID {
    if decimalYear >= 2025 && decimalYear <= 2030 { return .wmm2025 }
    if decimalYear >= 2020 && decimalYear < 2025 { return .wmm2020 }
    if decimalYear >= 2015 && decimalYear < 2020 { return .wmm2015v2 }
    if decimalYear >= 2010 && decimalYear < 2015 { return .wmm2010 }
    if decimalYear >= 1900 && decimalYear < 2010 { return .igrf14 }
    throw GeomagnetismError.message("Dates run from 1900.0 through 2030.0.")
}

func assertModelCovers(_ id: ConcreteModelID, _ decimalYear: Double) throws {
    let spec = modelSpecs[id]!
    if decimalYear < spec.start || decimalYear > spec.end {
        let start = String(format: "%.1f", spec.start)
        let end = String(format: "%.1f", spec.end)
        throw GeomagnetismError.message("\(spec.name) covers \(start) through \(end).")
    }
}

private func isLeap(_ year: Int) -> Bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

func decimalYear(year: Int, month: Int, day: Int) throws -> Double {
    var components = DateComponents()
    components.calendar = Calendar(identifier: .gregorian)
    components.timeZone = TimeZone(secondsFromGMT: 0)
    components.year = year
    components.month = month
    components.day = day
    guard let date = components.date,
          let check = components.calendar?.dateComponents([.year, .month, .day], from: date),
          check.year == year, check.month == month, check.day == day
    else {
        throw GeomagnetismError.message("That date does not exist.")
    }
    let start = components.calendar!.date(from: DateComponents(timeZone: TimeZone(secondsFromGMT: 0), year: year, month: 1, day: 1))!
    let dayIndex = date.timeIntervalSince(start) / 86_400
    let days = isLeap(year) ? 366.0 : 365.0
    return Double(year) + dayIndex / days
}

public struct FieldReading: Sendable {
    public var modelName: String
    public var modelID: ConcreteModelID
    public var field: FieldElements
    public var zoneNote: String?
}

public final class GeomagneticField {
    public static let shared = GeomagneticField()

    private var cache: [ConcreteModelID: SphericalModel] = [:]
    private let root: URL

    public init(coefficientRoot: URL? = nil) {
        if let coefficientRoot {
            root = coefficientRoot
        } else {
            #if SWIFT_PACKAGE
            let bundle = Bundle.module.bundleURL
            #else
            let bundle = Bundle.main.bundleURL
            #endif
            root = bundle.appendingPathComponent("Resources")
        }
    }

    public func field(
        model id: ConcreteModelID,
        latitude: Double,
        longitude: Double,
        altitudeM: Double,
        decimalYear: Double
    ) throws -> FieldElements {
        try assertModelCovers(id, decimalYear)
        return evaluateModel(
            try load(id),
            latitudeDeg: latitude,
            longitudeDeg: longitude,
            altitudeM: altitudeM,
            decimalYear: decimalYear
        )
    }

    /// Modeled main field for a calendar day at a WGS 84 point.
    /// Altitude is metres above the ellipsoid. The model is chosen from the date.
    public func reading(
        latitude: Double,
        longitude: Double,
        altitudeM: Double,
        year: Int,
        month: Int,
        day: Int
    ) throws -> FieldReading {
        let yearValue = try decimalYear(year: year, month: month, day: day)
        let id = try modelForDate(yearValue)
        let spec = modelSpecs[id]!
        let elements = try field(
            model: id,
            latitude: latitude,
            longitude: longitude,
            altitudeM: altitudeM,
            decimalYear: yearValue
        )
        return FieldReading(
            modelName: spec.name,
            modelID: id,
            field: elements,
            zoneNote: zoneNote(elements.zone)
        )
    }

    private func load(_ id: ConcreteModelID) throws -> SphericalModel {
        if let cached = cache[id] { return cached }
        let spec = modelSpecs[id]!
        let url = root.appendingPathComponent(spec.file)
        let text = try String(contentsOf: url, encoding: .utf8)
        let model = spec.kind == "wmm" ? try parseWmmCof(text) : try parseIgrfShc(text)
        cache[id] = model
        return model
    }
}

func zoneNote(_ zone: Zone) -> String? {
    switch zone {
    case .blackout:
        return "Horizontal intensity is under 2,000 nT. A compass is not reliable here."
    case .caution:
        return "Horizontal intensity is under 6,000 nT. Compass direction is uncertain here."
    case .none:
        return nil
    }
}
