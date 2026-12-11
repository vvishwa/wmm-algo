import Foundation

/// World Magnetic Model and IGRF point evaluation.
///
/// The spherical-harmonic sum follows NOAA's Geomagnetism Library (public
/// domain): Schmidt semi-normalised coefficients, WGS 84, reference radius
/// 6371.2 km.

public enum Zone: String, Sendable {
    case none
    case caution
    case blackout
}

public struct FieldElements: Sendable {
    public var declination: Double
    public var inclination: Double
    public var horizontal: Double
    public var north: Double
    public var east: Double
    public var down: Double
    public var total: Double
    public var declinationRate: Double
    public var inclinationRate: Double
    public var horizontalRate: Double
    public var northRate: Double
    public var eastRate: Double
    public var downRate: Double
    public var totalRate: Double
    public var zone: Zone
}

struct Matrix {
    let size: Int
    var values: [Double]

    init(_ size: Int) {
        self.size = size
        values = Array(repeating: 0, count: size * size)
    }

    subscript(row: Int, column: Int) -> Double {
        get { values[row * size + column] }
        set { values[row * size + column] = newValue }
    }
}

struct SphericalModel {
    var maxDegree: Int
    var epochs: [Double]
    /// Schmidt g[n][m] at each epoch.
    var g: [Matrix]
    /// Schmidt h[n][m] at each epoch. Zero when m is 0.
    var h: [Matrix]
    /// Secular variation for a single-epoch WMM, nT/year.
    var dg: Matrix?
    var dh: Matrix?
}

private let aKm = 6378.137
private let bKm = 6356.7523142
private let reKm = 6371.2
private let a2 = aKm * aKm
private let b2 = bKm * bKm
private let c2 = a2 - b2
private let a4 = a2 * a2
private let b4 = b2 * b2
private let c4 = a4 - b4
private let radToDeg = 180.0 / Double.pi
private let degToRad = Double.pi / 180.0

private struct Prepared {
    var maxDegree: Int
    /// Unnormalized g at c[m][n], unnormalized h at c[n][m-1].
    var c: Matrix
    var cd: Matrix
    var k: Matrix
}

/// Schmidt coefficients for one epoch, plus their time derivatives.
private func prepare(
    maxDegree: Int,
    g: Matrix,
    h: Matrix,
    dg: Matrix,
    dh: Matrix
) -> Prepared {
    let size = maxDegree + 1
    var c = Matrix(size)
    var cd = Matrix(size)
    var snorm = Matrix(size)
    var k = Matrix(size)

    for n in 1...maxDegree {
        for m in 0...n {
            c[m, n] = g[n, m]
            cd[m, n] = dg[n, m]
            if m != 0 {
                c[n, m - 1] = h[n, m]
                cd[n, m - 1] = dh[n, m]
            }
        }
    }

    snorm[0, 0] = 1
    for n in 1...maxDegree {
        snorm[0, n] = (snorm[0, n - 1] * Double(2 * n - 1)) / Double(n)
        var j = 2.0
        for m in 0...n {
            let nn = Double(n)
            let mm = Double(m)
            k[m, n] = ((nn - 1) * (nn - 1) - mm * mm) / ((2 * nn - 1) * (2 * nn - 3))
            if m > 0 {
                let flnmj = ((nn - mm + 1) * j) / (nn + mm)
                snorm[m, n] = snorm[m - 1, n] * sqrt(flnmj)
                j = 1
                c[n, m - 1] = snorm[m, n] * c[n, m - 1]
                cd[n, m - 1] = snorm[m, n] * cd[n, m - 1]
            }
            c[m, n] = snorm[m, n] * c[m, n]
            cd[m, n] = snorm[m, n] * cd[m, n]
        }
    }
    k[1, 1] = 0
    return Prepared(maxDegree: maxDegree, c: c, cd: cd, k: k)
}

private func evaluatePrepared(
    _ prepared: Prepared,
    latitudeDeg: Double,
    longitudeDeg: Double,
    altitudeKm: Double,
    dtYears: Double
) -> FieldElements {
    let maxDegree = prepared.maxDegree
    let c = prepared.c
    let cd = prepared.cd
    let k = prepared.k
    let size = maxDegree + 1
    var p = Matrix(size)
    var dp = Matrix(size)
    var sp = Array(repeating: 0.0, count: size)
    var cp = Array(repeating: 0.0, count: size)
    var pp = Array(repeating: 0.0, count: size)
    p[0, 0] = 1
    cp[0] = 1
    pp[0] = 1

    let rlat = latitudeDeg * degToRad
    let rlon = longitudeDeg * degToRad
    let srlon = sin(rlon)
    let crlon = cos(rlon)
    let srlat = sin(rlat)
    let crlat = cos(rlat)
    let srlat2 = srlat * srlat
    let crlat2 = crlat * crlat
    let alt = altitudeKm

    let q = sqrt(a2 - c2 * srlat2)
    let q1 = alt * q
    let q2 = pow((q1 + a2) / (q1 + b2), 2)
    let ct = srlat / sqrt(q2 * crlat2 + srlat2)
    let st = sqrt(max(0, 1 - ct * ct))
    let r2 = alt * alt + 2 * q1 + (a4 - c4 * srlat2) / (q * q)
    let r = sqrt(r2)
    let d = sqrt(a2 * crlat2 + b2 * srlat2)
    let ca = (alt + d) / r
    let sa = (c2 * crlat * srlat) / (r * d)

    sp[1] = srlon
    cp[1] = crlon
    if maxDegree >= 2 {
        for m in 2...maxDegree {
            sp[m] = sp[1] * cp[m - 1] + cp[1] * sp[m - 1]
            cp[m] = cp[1] * cp[m - 1] - sp[1] * sp[m - 1]
        }
    }

    let aor = reKm / r
    var ar = aor * aor
    var br = 0.0
    var bt = 0.0
    var bp = 0.0
    var bpp = 0.0
    var brDot = 0.0
    var btDot = 0.0
    var bpDot = 0.0
    var bppDot = 0.0

    for n in 1...maxDegree {
        ar *= aor
        for m in 0...n {
            if n == m {
                p[m, n] = st * p[m - 1, n - 1]
                dp[m, n] = st * dp[m - 1, n - 1] + ct * p[m - 1, n - 1]
            } else if n == 1 && m == 0 {
                p[m, n] = ct * p[m, n - 1]
                dp[m, n] = ct * dp[m, n - 1] - st * p[m, n - 1]
            } else if n > 1 && n != m {
                if m > n - 2 {
                    p[m, n - 2] = 0
                    dp[m, n - 2] = 0
                }
                p[m, n] = ct * p[m, n - 1] - k[m, n] * p[m, n - 2]
                dp[m, n] = ct * dp[m, n - 1] - st * p[m, n - 1] - k[m, n] * dp[m, n - 2]
            }

            let gNow = c[m, n] + dtYears * cd[m, n]
            let hNow = m == 0 ? 0 : c[n, m - 1] + dtYears * cd[n, m - 1]
            let gRate = cd[m, n]
            let hRate = m == 0 ? 0 : cd[n, m - 1]

            let temp1 = m == 0 ? gNow * cp[m] : gNow * cp[m] + hNow * sp[m]
            let temp2 = m == 0 ? gNow * sp[m] : gNow * sp[m] - hNow * cp[m]
            let temp1Rate = m == 0 ? gRate * cp[m] : gRate * cp[m] + hRate * sp[m]
            let temp2Rate = m == 0 ? gRate * sp[m] : gRate * sp[m] - hRate * cp[m]

            let par = ar * p[m, n]
            bt -= ar * temp1 * dp[m, n]
            bp += Double(m) * temp2 * par
            br += Double(n + 1) * temp1 * par
            btDot -= ar * temp1Rate * dp[m, n]
            bpDot += Double(m) * temp2Rate * par
            brDot += Double(n + 1) * temp1Rate * par

            if st == 0 && m == 1 {
                if n == 1 {
                    pp[n] = pp[n - 1]
                } else {
                    pp[n] = ct * pp[n - 1] - k[m, n] * pp[n - 2]
                }
                let parp = ar * pp[n]
                bpp += Double(m) * temp2 * parp
                bppDot += Double(m) * temp2Rate * parp
            }
        }
    }

    if st == 0 {
        bp = bpp
        bpDot = bppDot
    } else {
        bp /= st
        bpDot /= st
    }

    let north = -bt * ca - br * sa
    let east = bp
    let down = bt * sa - br * ca
    let northRate = -btDot * ca - brDot * sa
    let eastRate = bpDot
    let downRate = btDot * sa - brDot * ca

    let horizontalSquared = north * north + east * east
    let horizontal = sqrt(horizontalSquared)
    let total = sqrt(horizontalSquared + down * down)
    let declination = atan2(east, north) * radToDeg
    let inclination = atan2(down, horizontal) * radToDeg

    var horizontalRate = 0.0
    var totalRate = 0.0
    var declinationRate = 0.0
    var inclinationRate = 0.0
    if horizontal > 0 && total > 0 {
        let planarRate = north * northRate + east * eastRate
        horizontalRate = planarRate / horizontal
        totalRate = (planarRate + down * downRate) / total
        declinationRate = ((north * eastRate - east * northRate) / horizontalSquared) * radToDeg
        inclinationRate = ((horizontal * downRate - down * horizontalRate) / (total * total)) * radToDeg
    }

    let zone: Zone = horizontal < 2000 ? .blackout : horizontal < 6000 ? .caution : .none
    return FieldElements(
        declination: declination,
        inclination: inclination,
        horizontal: horizontal,
        north: north,
        east: east,
        down: down,
        total: total,
        declinationRate: declinationRate,
        inclinationRate: inclinationRate,
        horizontalRate: horizontalRate,
        northRate: northRate,
        eastRate: eastRate,
        downRate: downRate,
        totalRate: totalRate,
        zone: zone
    )
}

private func rateTable(
    _ model: SphericalModel,
    epochIndex: Int,
    span: Double,
    which: String
) -> Matrix {
    if which == "g", let explicit = model.dg { return explicit }
    if which == "h", let explicit = model.dh { return explicit }
    let from = which == "g" ? model.g : model.h
    var out = Matrix(model.maxDegree + 1)
    for n in 1...model.maxDegree {
        for m in 0...n {
            let a = from[epochIndex][n, m]
            let b = from[epochIndex + 1][n, m]
            out[n, m] = (b - a) / span
        }
    }
    return out
}

func evaluateModel(
    _ model: SphericalModel,
    latitudeDeg: Double,
    longitudeDeg: Double,
    altitudeM: Double,
    decimalYear: Double
) -> FieldElements {
    let epochs = model.epochs
    var epochIndex = 0
    if epochs.count == 1 {
        epochIndex = 0
    } else if decimalYear >= epochs[epochs.count - 1] {
        epochIndex = epochs.count - 2
    } else {
        while epochIndex + 1 < epochs.count - 1 && decimalYear >= epochs[epochIndex + 1] {
            epochIndex += 1
        }
    }
    let epoch = epochs[epochIndex]
    let span = epochs.count == 1 ? 1 : epochs[epochIndex + 1] - epochs[epochIndex]
    let prepared = prepare(
        maxDegree: model.maxDegree,
        g: model.g[epochIndex],
        h: model.h[epochIndex],
        dg: rateTable(model, epochIndex: epochIndex, span: span, which: "g"),
        dh: rateTable(model, epochIndex: epochIndex, span: span, which: "h")
    )
    return evaluatePrepared(
        prepared,
        latitudeDeg: latitudeDeg,
        longitudeDeg: longitudeDeg,
        altitudeKm: altitudeM / 1000,
        dtYears: decimalYear - epoch
    )
}
