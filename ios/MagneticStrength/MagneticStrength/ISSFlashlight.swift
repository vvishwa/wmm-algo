import AVFoundation
import Foundation

/// Blinks the iPhone flashlight while the ISS is within the chosen angle of vertical.
/// The torch turns off when the pass ends or the app leaves the screen.
@MainActor
final class ISSFlashlight {
    /// Called when the torch cannot blink, for example if camera access is off.
    var onUnavailable: ((String) -> Void)?

    private var wanted = false
    private var blink: Task<Void, Never>?
    private var requestingAccess = false

    func setBlinking(_ blinking: Bool) {
        wanted = blinking
        guard blinking else {
            stop()
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            start()
        case .notDetermined:
            requestAccess()
        default:
            onUnavailable?("Allow camera access so the flashlight can blink.")
        }
    }

    private func requestAccess() {
        guard !requestingAccess else { return }
        requestingAccess = true
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor in
                self.requestingAccess = false
                guard self.wanted else { return }
                if granted {
                    self.start()
                } else {
                    self.onUnavailable?("Allow camera access so the flashlight can blink.")
                }
            }
        }
    }

    private func start() {
        guard blink == nil else { return }
        guard let device = Self.torchDevice(), device.hasTorch else {
            onUnavailable?("This iPhone has no flashlight to blink.")
            return
        }
        blink = Task { @MainActor in
            var on = true
            while !Task.isCancelled {
                Self.setTorch(device, on: on)
                on.toggle()
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
            Self.setTorch(device, on: false)
        }
    }

    private func stop() {
        blink?.cancel()
        blink = nil
        if let device = Self.torchDevice() {
            Self.setTorch(device, on: false)
        }
    }

    private static func torchDevice() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(for: .video)
    }

    private static func setTorch(_ device: AVCaptureDevice, on: Bool) {
        guard device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            if on, device.isTorchModeSupported(.on) {
                try device.setTorchModeOn(level: 1)
            } else if device.isTorchModeSupported(.off) {
                device.torchMode = .off
            }
            device.unlockForConfiguration()
        } catch {
            device.unlockForConfiguration()
        }
    }
}
