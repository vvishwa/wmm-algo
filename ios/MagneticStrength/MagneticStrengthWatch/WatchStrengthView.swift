import SwiftUI

struct WatchStrengthView: View {
    @StateObject private var locator = FieldLocator()

    private let paper = Color(red: 230 / 255, green: 223 / 255, blue: 210 / 255)
    private let ink = Color(red: 28 / 255, green: 36 / 255, blue: 48 / 255)
    private let muted = Color(red: 92 / 255, green: 86 / 255, blue: 76 / 255)
    private let oxide = Color(red: 141 / 255, green: 52 / 255, blue: 36 / 255)

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                if locator.hasReading {
                    Text(locator.microtesla)
                        .font(.system(size: 46, weight: .medium, design: .serif))
                        .foregroundStyle(ink)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text("µT")
                        .font(.system(size: 16, weight: .semibold, design: .serif))
                        .foregroundStyle(oxide)
                    Text(locator.nanotesla)
                        .font(.footnote)
                        .foregroundStyle(ink)
                    Text(locator.modelLine)
                        .font(.caption2)
                        .foregroundStyle(muted)
                        .multilineTextAlignment(.center)
                    if let note = locator.zoneNote {
                        Text(note)
                            .font(.caption2)
                            .foregroundStyle(oxide)
                            .multilineTextAlignment(.center)
                    }
                } else {
                    Text("Modeled field at this watch.")
                        .font(.footnote)
                        .foregroundStyle(muted)
                        .multilineTextAlignment(.center)
                }
                if let errorMessage = locator.errorMessage {
                    Text(errorMessage)
                        .font(.caption2)
                        .foregroundStyle(oxide)
                        .multilineTextAlignment(.center)
                }
                Button {
                    locator.locate()
                } label: {
                    Text(locator.pending ? "Finding…" : locator.hasReading ? "Update" : "Use location")
                }
                .buttonStyle(.borderedProminent)
                .tint(oxide)
                .disabled(locator.pending)
                .padding(.top, 4)
            }
            .padding(.horizontal, 4)
        }
        .background(paper)
    }
}
