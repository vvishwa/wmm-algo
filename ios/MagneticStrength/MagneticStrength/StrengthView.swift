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
            if let flashlightNote = locator.issFlashlightNote {
                Text(flashlightNote)
                    .font(.system(size: 13))
                    .foregroundStyle(muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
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
            ISSGlobePanel(
                observerLatitude: locator.observerLatitude,
                observerLongitude: locator.observerLongitude,
                issLatitude: locator.issLatitude,
                issLongitude: locator.issLongitude,
                issAltitudeKm: locator.issAltitudeKm,
                elevation: locator.issElevation,
                limitDegrees: locator.issAboveDegrees,
                above: locator.issAbove,
                trajectory: locator.issTrajectory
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
