import Foundation

public enum GeomagnetismError: Error, LocalizedError, CustomStringConvertible {
    case message(String)

    public var description: String {
        switch self {
        case let .message(text):
            return text
        }
    }

    public var errorDescription: String? { description }
}

private func tokens(_ line: String) -> [String] {
    line.split(whereSeparator: \.isWhitespace).map(String.init)
}

func parseWmmCof(_ text: String) throws -> SphericalModel {
    let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    var index = 0
    while index < lines.count && lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
        index += 1
    }
    let header = index < lines.count ? tokens(lines[index]) : []
    guard header.count >= 2, let epoch = Double(header[0]) else {
        throw GeomagnetismError.message("WMM coefficient file has no epoch.")
    }

    var maxDegree = 0
    var rows: [(Int, Int, Double, Double, Double, Double)] = []
    index += 1
    while index < lines.count {
        let fields = tokens(lines[index])
        index += 1
        if fields.isEmpty { continue }
        if fields.count == 1, fields[0].allSatisfy({ $0 == "9" }), fields[0].count >= 10 {
            break
        }
        guard fields.count == 6,
              let degree = Int(fields[0]),
              let order = Int(fields[1]),
              let gv = Double(fields[2]),
              let hv = Double(fields[3]),
              let dgv = Double(fields[4]),
              let dhv = Double(fields[5])
        else {
            throw GeomagnetismError.message("WMM coefficient line \(index) is not n m g h ġ ḣ.")
        }
        maxDegree = max(maxDegree, degree)
        rows.append((degree, order, gv, hv, dgv, dhv))
    }

    let size = maxDegree + 1
    var g = Matrix(size)
    var h = Matrix(size)
    var dg = Matrix(size)
    var dh = Matrix(size)
    for (degree, order, gv, hv, dgv, dhv) in rows {
        g[degree, order] = gv
        h[degree, order] = hv
        dg[degree, order] = dgv
        dh[degree, order] = dhv
    }
    return SphericalModel(
        maxDegree: maxDegree,
        epochs: [epoch],
        g: [g],
        h: [h],
        dg: dg,
        dh: dh
    )
}

func parseIgrfShc(_ text: String) throws -> SphericalModel {
    var header: [String]?
    var values: [String] = []
    for line in text.split(whereSeparator: \.isNewline) {
        let content = line.trimmingCharacters(in: .whitespaces)
        if content.isEmpty || content.hasPrefix("#") { continue }
        let fields = tokens(String(content))
        if header == nil {
            header = fields
        } else {
            values.append(contentsOf: fields)
        }
    }
    guard let header, header.count >= 5,
          let minDegree = Int(header[0]),
          let maxDegree = Int(header[1]),
          let epochCount = Int(header[2]),
          let splineOrder = Int(header[3])
    else {
        throw GeomagnetismError.message("IGRF SHC file is missing its header.")
    }
    guard minDegree == 1, maxDegree >= 1, epochCount >= 2 else {
        throw GeomagnetismError.message("IGRF SHC header degrees or epoch count are unusable.")
    }
    guard splineOrder == 2 else {
        throw GeomagnetismError.message("Only piecewise-linear IGRF SHC files are supported.")
    }
    guard values.count >= epochCount else {
        throw GeomagnetismError.message("IGRF SHC file is missing its epoch line.")
    }
    let epochs = values.prefix(epochCount).map { Double($0) ?? .nan }
    let rest = Array(values.dropFirst(epochCount))
    let rowLength = 2 + epochCount
    guard rest.count % rowLength == 0 else {
        throw GeomagnetismError.message("IGRF SHC coefficients do not fill complete rows.")
    }

    let size = maxDegree + 1
    var g = Array(repeating: Matrix(size), count: epochCount)
    var h = Array(repeating: Matrix(size), count: epochCount)
    var start = 0
    while start < rest.count {
        guard let degree = Int(rest[start]), let signedOrder = Int(rest[start + 1]) else {
            throw GeomagnetismError.message("IGRF SHC coefficient row is not numeric.")
        }
        let order = abs(signedOrder)
        let sine = signedOrder < 0
        for epoch in 0..<epochCount {
            let value = Double(rest[start + 2 + epoch]) ?? .nan
            if sine {
                h[epoch][degree, order] = value
            } else {
                g[epoch][degree, order] = value
            }
        }
        start += rowLength
    }
    return SphericalModel(maxDegree: maxDegree, epochs: epochs, g: g, h: h, dg: nil, dh: nil)
}
