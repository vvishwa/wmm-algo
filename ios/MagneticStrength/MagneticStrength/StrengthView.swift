import SwiftUI

struct StrengthView: View {
    @StateObject private var locator = FieldLocator()

    private let paper = Color(red: 230 / 255, green: 223 / 255, blue: 210 / 255)
    private let ink = Color(red: 28 / 255, green: 36 / 255, blue: 48 / 255)
    private let muted = Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255)
    private let oxide = Color(red: 141 / 255, green: 52 / 255, blue: 36 / 255)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("WORLD MAGNETIC MODEL")
                .font(.system(size: 12, weight: .semibold))
                .tracking(1.4)
                .foregroundStyle(oxide)
            Text("Magnetic strength")
                .font(.custom("Iowan Old Style", size: 32))
                .foregroundStyle(ink)
                .padding(.top, 4)

            Spacer(minLength: 24)

            readout
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 24)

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

            Text("Position and the magnetometer reading stay on this iPhone. The large number is the modeled field. Delta is the iPhone minus that model, so nearby metal shows up there.")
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
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(paper.ignoresSafeArea())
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
