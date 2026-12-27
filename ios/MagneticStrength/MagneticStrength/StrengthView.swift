import SwiftUI
import UIKit

struct StrengthView: View {
    @StateObject private var locator = FieldLocator()
    @State private var exportLog: LogExport?
    @Environment(\.scenePhase) private var scenePhase

    private let paper = Color(red: 230 / 255, green: 223 / 255, blue: 210 / 255)
    private let ink = Color(red: 28 / 255, green: 36 / 255, blue: 48 / 255)
    private let muted = Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255)
    private let oxide = Color(red: 141 / 255, green: 52 / 255, blue: 36 / 255)

    var body: some View {
        ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            Text("WORLD MAGNETIC MODEL")
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(oxide)
            Text("Magnetic strength")
                .font(.custom("Iowan Old Style", size: 32))
                .foregroundStyle(ink)
                .padding(.top, 4)

            Color.clear.frame(height: 24)

            readout
                .frame(maxWidth: .infinity, alignment: .leading)

            Color.clear.frame(height: 24)

            // Swift 5.7 build: keep this explicit label closure, and keep
            // .buttonStyle on the following line.
            Button {
                locator.locate()
            } label: {
                Text(locator.pending ? "Finding you…" : locator.hasReading ? "Update location" : "Use my location")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }

            .buttonStyle(.borderedProminent)
            .tint(oxide)
            .disabled(locator.pending)

            issBanner

            recordControls

            Text("The large number is the modeled field. Delta is the root-mean-square of the north, east, and down differences. A recording and each ISS pass stay on this iPhone until you save them.")
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .multilineTextAlignment(.center)
                .padding(.top, 12)

            Text("WMM coefficients are U.S. Government material. IGRF-14 (CC BY 4.0) covers dates before 2010.")
                .font(.system(size: 11))
                .foregroundStyle(muted)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
        }
        .padding(.horizontal, 22)
        .padding(.top, 12)
        .padding(.bottom, 28)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .background(paper.ignoresSafeArea())
        .sheet(item: $exportLog) { export in
            ShareSheet(urls: export.urls)
        }
        .onAppear {
            locator.prepareISSTracking()
        }
        .onChange(of: scenePhase) { phase in
            locator.handleScenePhase(phase)
        }
    }

    private var recordControls: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: Binding(
                get: { locator.recording },
                set: { locator.setRecording($0) }
            )) {
                Text("Record as I move")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(ink)
            }
            .tint(oxide)
            .padding(.top, 20)

            Text(locator.recordStatus)
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .padding(.top, 6)

            Text("Recording continues if you lock the screen or leave the app. Samples stay on this iPhone until you save. Choose Google Drive in the share sheet and sign in if it asks, or keep the file in Files.")
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)

            Button {
                let urls = locator.logFileURLs()
                if !urls.isEmpty {
                    exportLog = LogExport(urls: urls)
                }
            } label: {
                Text("Save to Google Drive or Files")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
            }

            .buttonStyle(.bordered)
            .tint(oxide)
            .disabled(locator.recordedCount == 0 && !locator.issLogReady)
            .padding(.top, 12)

            Button {
                locator.clearLog()
            } label: {
                Text("Clear log")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .disabled(locator.recordedCount == 0 && !locator.issLogReady)
            .padding(.top, 4)
        }
    }

    @ViewBuilder
    private var readout: some View {
        if locator.hasReading {
            Text("Model")
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(muted)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(locator.microtesla)
                    .font(.custom("Iowan Old Style", size: 92))
                    .foregroundStyle(ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("µT")
                    .font(.custom("Iowan Old Style", size: 32))
                    .foregroundStyle(oxide)
            }
            Text(locator.nanotesla)
                .font(.system(size: 20))
                .foregroundStyle(ink)
                .padding(.top, 4)
            Text(locator.place)
                .font(.system(size: 15))
                .foregroundStyle(muted)
                .padding(.top, 8)
            Text(locator.modelLine)
                .font(.system(size: 15))
                .foregroundStyle(muted)
            phoneReading
            if let note = locator.zoneNote {
                Text(note)
                    .font(.system(size: 15))
                    .foregroundStyle(oxide)
                    .padding(.top, 8)
            }
        } else {
            Text("Use your location to read the modeled field here.")
                .font(.custom("Iowan Old Style", size: 22))
                .foregroundStyle(muted)
        }
        if let errorMessage = locator.errorMessage {
            Text(errorMessage)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(oxide)
                .padding(.top, 12)
        }
    }

    @ViewBuilder
    private var phoneReading: some View {
        if locator.hasPhoneReading {
            HStack(alignment: .firstTextBaseline, spacing: 28) {
                sensorValue(title: "iPhone sees", value: locator.phoneMicrotesla, color: ink)
                sensorValue(title: "Delta", value: locator.deltaMicrotesla, color: oxide)
            }
            .padding(.top, 18)
            if !locator.maxComponentDelta.isEmpty {
                Text("Max component \(locator.maxComponentDelta) µT")
                    .font(.system(size: 15))
                    .foregroundStyle(oxide)
                    .padding(.top, 6)
            }
            if let phoneNote = locator.phoneNote {
                Text(phoneNote)
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
                    .padding(.top, 6)
            }
        } else if let phoneNote = locator.phoneNote {
            Text(phoneNote)
                .font(.system(size: 15))
                .foregroundStyle(muted)
                .padding(.top, 18)
        }
    }

    private var issBanner: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                ISSLight(above: locator.issAbove, lit: oxide, steady: muted.opacity(0.35))
                Text(locator.issStatus)
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 16)
            HStack(alignment: .center, spacing: 8) {
                Text("Blink when ISS is within")
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
                Spacer(minLength: 8)
                Picker("ISS elevation", selection: Binding(
                    get: { locator.issAboveDegrees },
                    set: { locator.setISSAboveDegrees($0) }
                )) {
                    ForEach(ISSGeometry.aboveChoices, id: \.self) { degrees in
                        Text("\(degrees)°").tag(degrees)
                    }
                }
                .pickerStyle(.menu)
                .tint(oxide)
                Text("of vertical")
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
            }
            .padding(.top, 10)
            ISSSkyPicture(
                elevation: locator.issElevation,
                limitDegrees: locator.issAboveDegrees,
                lit: oxide,
                ink: ink,
                muted: muted
            )
            Text(locator.issPassStatus)
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
    }

    private func sensorValue(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(muted)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.custom("Iowan Old Style", size: 28))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("µT")
                    .font(.custom("Iowan Old Style", size: 16))
                    .foregroundStyle(color)
            }
        }
    }
}

/// Earth, this iPhone, the ISS, and the chosen angle from vertical.
/// The wedge widens or narrows when the control changes. Not to scale.
private struct ISSSkyPicture: View {
    let elevation: Double?
    let limitDegrees: Int
    let lit: Color
    let ink: Color
    let muted: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Canvas { context, size in
                draw(context: &context, size: size)
            }
            .frame(height: 240)
            .accessibilityLabel(caption)
            Text(caption)
                .font(.system(size: 13))
                .foregroundStyle(muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 10)
    }

    private var caption: String {
        guard let elevation else {
            return "The picture waits for this iPhone’s location and the ISS position. The shaded wedge is \(limitDegrees)° from vertical."
        }
        let fromVertical = ISSGeometry.degreesFromVertical(elevationDegrees: elevation)
        let issAngle = String(format: "%.1f", fromVertical)
        return "ISS is \(issAngle)° from vertical. The shaded wedge is the control, \(limitDegrees)° from vertical. Not to scale."
    }

    private func draw(context: inout GraphicsContext, size: CGSize) {
        let earthRadius = min(size.width * 0.22, size.height * 0.20)
        let observer = CGPoint(x: size.width * 0.5, y: size.height - earthRadius * 2 - 10)
        let earthCenter = CGPoint(x: observer.x, y: observer.y + earthRadius)
        let reach = min(size.width * 0.42, observer.y - 18)

        var earth = Path()
        earth.addEllipse(in: CGRect(
            x: earthCenter.x - earthRadius,
            y: earthCenter.y - earthRadius,
            width: earthRadius * 2,
            height: earthRadius * 2
        ))
        context.fill(earth, with: .color(Color(red: 46 / 255, green: 90 / 255, blue: 122 / 255)))

        var horizon = Path()
        horizon.move(to: CGPoint(x: 12, y: observer.y))
        horizon.addLine(to: CGPoint(x: size.width - 12, y: observer.y))
        context.stroke(horizon, with: .color(muted.opacity(0.7)), lineWidth: 1)

        var wedge = Path()
        wedge.move(to: observer)
        var angle = -Double(limitDegrees)
        while angle <= Double(limitDegrees) {
            wedge.addLine(to: point(from: observer, degreesFromVertical: angle, length: reach))
            angle += 2
        }
        wedge.addLine(to: point(from: observer, degreesFromVertical: Double(limitDegrees), length: reach))
        wedge.closeSubpath()
        context.fill(wedge, with: .color(lit.opacity(0.18)))
        context.stroke(wedge, with: .color(lit.opacity(0.8)), lineWidth: 1)

        var vertical = Path()
        vertical.move(to: observer)
        vertical.addLine(to: CGPoint(x: observer.x, y: observer.y - reach))
        context.stroke(vertical, with: .color(ink.opacity(0.55)), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))

        context.draw(
            Text("\(limitDegrees)°").font(.system(size: 12, weight: .semibold)).foregroundColor(lit),
            at: CGPoint(x: observer.x + 16, y: observer.y - reach + 8)
        )

        if let elevation {
            let fromVertical = ISSGeometry.degreesFromVertical(elevationDegrees: elevation)
            let drawnAngle = min(max(fromVertical, -20), 160)
            let issPoint = point(from: observer, degreesFromVertical: drawnAngle, length: reach * 0.92)
            var look = Path()
            look.move(to: observer)
            look.addLine(to: issPoint)
            let inside = ISSGeometry.isAbove(elevationDegrees: elevation, thresholdDegrees: Double(limitDegrees))
            context.stroke(look, with: .color(inside ? lit : muted), lineWidth: 1.5)
            let dot = CGRect(x: issPoint.x - 5, y: issPoint.y - 5, width: 10, height: 10)
            context.fill(Path(ellipseIn: dot), with: .color(inside ? lit : ink))
            context.draw(
                Text("ISS").font(.system(size: 11, weight: .semibold)).foregroundColor(ink),
                at: CGPoint(x: issPoint.x + 16, y: issPoint.y - 8)
            )
        }

        let you = CGRect(x: observer.x - 4, y: observer.y - 4, width: 8, height: 8)
        context.fill(Path(ellipseIn: you), with: .color(lit))
        context.draw(
            Text("You").font(.system(size: 11, weight: .semibold)).foregroundColor(ink),
            at: CGPoint(x: observer.x - 18, y: observer.y + 14)
        )
        context.draw(
            Text("Earth").font(.system(size: 11)).foregroundColor(.white),
            at: CGPoint(x: earthCenter.x, y: observer.y + earthRadius * 0.7)
        )
    }

    /// 0° from vertical is straight up. Positive angles lean to the right.
    private func point(from observer: CGPoint, degreesFromVertical: Double, length: CGFloat) -> CGPoint {
        let radians = degreesFromVertical * .pi / 180
        return CGPoint(
            x: observer.x + CGFloat(sin(radians)) * length,
            y: observer.y - CGFloat(cos(radians)) * length
        )
    }
}

/// Flashes while the station is within the chosen angle of vertical.
/// A timer drives the flash so the light keeps changing even when the
/// rest of the screen is redrawn by the magnetometer.
private struct ISSLight: View {
    let above: Bool
    let lit: Color
    let steady: Color
    @State private var flashOn = true

    var body: some View {
        Circle()
            .fill(above ? lit : steady)
            .opacity(!above || flashOn ? 1 : 0.15)
            .frame(width: 18, height: 18)
            .accessibilityLabel(above ? "ISS light flashing" : "ISS light steady")
            .task(id: above) {
                flashOn = true
                guard above else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    guard !Task.isCancelled else { return }
                    flashOn.toggle()
                }
            }
    }
}

private struct LogExport: Identifiable {
    let id = UUID()
    let urls: [URL]
}

private struct ShareSheet: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
