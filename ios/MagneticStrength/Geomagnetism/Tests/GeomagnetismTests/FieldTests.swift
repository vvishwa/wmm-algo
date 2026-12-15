import XCTest

@testable import Geomagnetism

final class FieldTests: XCTestCase {
    private var library: GeomagneticField!

    override func setUp() {
        super.setUp()
        library = GeomagneticField()
    }

    func testWMM2025PublishedPoints() throws {
        let fixture = repositoryRoot().appendingPathComponent("test/fixtures/WMM2025_TEST_VALUES.txt")
        let text = try String(contentsOf: fixture, encoding: .utf8)
        var rows = 0
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            let fields = trimmed.split(whereSeparator: \.isWhitespace).map { Double($0)! }
            let year = fields[0]
            let altitudeM = fields[1] * 1000
            let latitude = fields[2]
            let longitude = fields[3]
            let declination = fields[4]
            let inclination = fields[5]
            let north = fields[7]
            let field = try library.field(
                model: .wmm2025,
                latitude: latitude,
                longitude: longitude,
                altitudeM: altitudeM,
                decimalYear: year
            )
            XCTAssertEqual(field.declination, declination, accuracy: 0.01, "declination \(latitude),\(longitude)")
            XCTAssertEqual(field.inclination, inclination, accuracy: 0.01, "inclination \(latitude),\(longitude)")
            XCTAssertEqual(field.north, north, accuracy: 0.01, "north \(latitude),\(longitude)")
            rows += 1
        }
        XCTAssertEqual(rows, 100)
    }

    func testWMM2010Pole() throws {
        let field = try library.field(model: .wmm2010, latitude: 80, longitude: 0, altitudeM: 0, decimalYear: 2010)
        XCTAssertEqual(field.declination, -6.13, accuracy: 0.02)
        XCTAssertEqual(field.inclination, 82.98, accuracy: 0.02)
        XCTAssertEqual(field.horizontal, 6687.8, accuracy: 0.2)
    }

    func testIGRFSeattle1950() throws {
        let field = try library.field(model: .igrf14, latitude: 47.62, longitude: -122.35, altitudeM: 0, decimalYear: 1950)
        XCTAssertEqual(field.north, 17604.80874, accuracy: 0.01)
        XCTAssertEqual(field.east, 7352.748961, accuracy: 0.01)
        XCTAssertEqual(field.down, 53672.66215, accuracy: 0.01)
        XCTAssertEqual(field.zone, .none)
    }

    func testModelWindows() throws {
        XCTAssertEqual(try modelForDate(1900), .igrf14)
        XCTAssertEqual(try modelForDate(2009.9), .igrf14)
        XCTAssertEqual(try modelForDate(2010), .wmm2010)
        XCTAssertEqual(try modelForDate(2014.9), .wmm2010)
        XCTAssertEqual(try modelForDate(2015), .wmm2015v2)
        XCTAssertEqual(try modelForDate(2020), .wmm2020)
        XCTAssertEqual(try modelForDate(2025), .wmm2025)
        XCTAssertEqual(try modelForDate(2030), .wmm2025)
        XCTAssertThrowsError(try modelForDate(1899.9))
        XCTAssertThrowsError(try modelForDate(2030.1))
    }

    func testNamedWindow() {
        XCTAssertThrowsError(
            try library.field(model: .wmm2010, latitude: 40, longitude: -100, altitudeM: 0, decimalYear: 2017)
        ) { error in
            XCTAssertEqual((error as? LocalizedError)?.errorDescription, "WMM-2010 covers 2010.0 through 2015.0.")
        }
    }

    func testDecimalYear() throws {
        XCTAssertEqual(try decimalYear(year: 2025, month: 1, day: 1), 2025)
        let july = try decimalYear(year: 2024, month: 7, day: 1)
        XCTAssertEqual(july, 2024 + 182.0 / 366.0, accuracy: 1e-12)
    }

    func testTodayUsesWMM2025() throws {
        let reading = try library.reading(latitude: 47.6205, longitude: -122.3493, altitudeM: 0, year: 2026, month: 12, day: 10)
        XCTAssertEqual(reading.modelID, .wmm2025)
        XCTAssertEqual(reading.field.total / 1000, 52.6, accuracy: 0.15)
    }

    func testCoefficientDirectoryReadsWMMFile() throws {
        let library = GeomagneticField(coefficientRoot: resourcesDirectory())
        let field = try library.field(model: .wmm2025, latitude: 0, longitude: 0, altitudeM: 0, decimalYear: 2025)
        XCTAssertGreaterThan(field.total, 1000)
    }

    func testFlatAppBundleReadsWMMFile() throws {
        let field = try fieldFromCopiedBundle(relativePath: "WMM_2025.COF")
        XCTAssertGreaterThan(field.total, 1000)
    }

    func testWMMSubdirectoryBundleReadsWMMFile() throws {
        let field = try fieldFromCopiedBundle(relativePath: "wmm/WMM_2025.COF")
        XCTAssertGreaterThan(field.total, 1000)
    }

    func testNestedResourcesBundleReadsWMMFile() throws {
        let field = try fieldFromCopiedBundle(relativePath: "Resources/wmm/WMM_2025.COF")
        XCTAssertGreaterThan(field.total, 1000)
    }

    func testMissingBundleResourceNamesTheFile() throws {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let bundle = try XCTUnwrap(Bundle(url: root))
        let library = GeomagneticField(bundle: bundle)
        XCTAssertThrowsError(
            try library.field(model: .wmm2025, latitude: 0, longitude: 0, altitudeM: 0, decimalYear: 2025)
        ) { error in
            XCTAssertEqual(
                (error as? LocalizedError)?.errorDescription,
                "WMM-2025 coefficient file WMM_2025.COF is not in the application bundle."
            )
        }
    }

    private func fieldFromCopiedBundle(relativePath: String) throws -> FieldElements {
        let root = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: resourcesDirectory().appendingPathComponent("wmm/WMM_2025.COF"),
            to: destination
        )
        let bundle = try XCTUnwrap(Bundle(url: root))
        return try GeomagneticField(bundle: bundle).field(
            model: .wmm2025,
            latitude: 0,
            longitude: 0,
            altitudeM: 0,
            decimalYear: 2025
        )
    }

    private func resourcesDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Geomagnetism/Resources")
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func repositoryRoot() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
