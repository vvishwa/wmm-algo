import CoreLocation
#if os(iOS)
import CoreMotion
#endif
import SwiftUI

@MainActor
final class FieldLocator: NSObject, ObservableObject {
    @Published var microtesla = ""
    @Published var nanotesla = ""
    @Published var place = ""
    @Published var modelLine = ""
    @Published var zoneNote: String?
    @Published var errorMessage: String?
    @Published var pending = false
    @Published var hasReading = false
    /// Total field the iPhone magnetometer measures, in microteslas, one decimal.
    @Published var phoneMicrotesla = ""
    /// Root-mean-square of the north, east, and down deltas, in microteslas.
    @Published var deltaMicrotesla = ""
    /// Component delta with the largest magnitude, in microteslas, with a sign.
    @Published var maxComponentDelta = ""
    @Published var phoneNote: String?
    @Published var issAbove = false
    #if os(iOS)
    /// Maximum degrees from vertical at which the ISS light blinks and a pass is logged.
    @Published var issAboveDegrees = Int(ISSGeometry.aboveElevationDegrees)
    /// Latest station elevation, in degrees. Nil until the first position check.
    @Published var issElevation: Double?
    @Published var observerLatitude: Double?
    @Published var observerLongitude: Double?
    @Published var issLatitude: Double?
    @Published var issLongitude: Double?
    @Published var issAltitudeKm: Double?
    @Published var issTrajectory: [ISSTrackPoint] = []
    /// Shown when the ISS is in range but the flashlight cannot blink.
    @Published var issFlashlightNote: String?
    #endif
    @Published var issStatus = "ISS tracking starts after this iPhone has a location."
    @Published var issPassCount = 0
    @Published var issPassStatus = "ISS passes are logged after this iPhone has a location."
    @Published var issLogReady = false
    @Published var hasPhoneReading = false
    /// Opt-in log of magnetometer samples when the phone moves. iPhone only.
    @Published var recording = false
    @Published var recordedCount = 0
    @Published var recordStatus = "Off. Turn on to save a sample when you move."

    private let manager = CLLocationManager()
    private let field = GeomagneticField.shared
    private var generation = 0
    private var updating = false
    #if os(iOS)
    private let motion = CMMotionManager()
    private let trail = CLLocationManager()
    private var modeledMicrotesla: Double?
    private var modeledNorth: Double?
    private var modeledEast: Double?
    private var modeledDown: Double?
    private var modeledDeclination: Double?
    private var lastPhoneMicrotesla: Double?
    private var lastPhoneNorth: Double?
    private var lastPhoneEast: Double?
    private var lastPhoneDown: Double?
    private var lastDelta: FieldDelta.Result?
    private var lastRecordedLocation: CLLocation?
    private var lastRecordedAt = Date.distantPast
    private var latestLocation: CLLocation?
    private var motionFrame: CMAttitudeReferenceFrame?
    private let iss = ISSTracker()
    private let flashlight = ISSFlashlight()
    private var issWasAbove: Bool?
    private var openISSPass: OpenISSPass?
    private var appIsActive = true
    #endif

    override init() {
        super.init()
        manager.delegate = self
        #if os(iOS)
        trail.delegate = self
        trail.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        trail.distanceFilter = RecordingPolicy.minimumMoveMeters
        trail.activityType = .other
        trail.pausesLocationUpdatesAutomatically = false
        iss.onUpdate = { [weak self] in
            self?.applyISSUpdate()
        }
        flashlight.onUnavailable = { [weak self] message in
            self?.issFlashlightNote = message
        }
        let savedAbove = UserDefaults.standard.object(forKey: Self.issAboveDefaultsKey) as? Int
        issAboveDegrees = ISSGeometry.sanitizedAboveDegrees(savedAbove ?? Int(ISSGeometry.aboveElevationDegrees))
        iss.setAboveDegrees(issAboveDegrees)
        #endif
        // A hundred metres is plenty: the main field barely changes across a city block,
        // and the watch gets a fix sooner than it does at best GPS accuracy.
        #if os(watchOS)
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        #else
        manager.desiredAccuracy = kCLLocationAccuracyBest
        #endif
        #if os(iOS)
        restoreISSPasses()
        Task { @MainActor in
            self.restoreSavedSamples()
        }
        #endif
    }

    #if os(iOS)
    private func restoreSavedSamples() {
        recordedCount = Self.countStoredRows()
        lastRecordedLocation = Self.lastStoredLocation()
        if recordedCount > 0 {
            recordStatus = "\(recordedCount) samples kept on this iPhone."
        }
        restoreISSPasses()
        if UserDefaults.standard.bool(forKey: Self.recordingDefaultsKey) {
            setRecording(true)
        }
    }

    /// Load completed passes, and any pass that was still open when the app last ran.
    /// A pass already started in this session is left alone.
    private func restoreISSPasses() {
        issPassCount = Self.countStoredISSPasses()
        if openISSPass == nil, let saved = Self.loadOpenISSPass() {
            openISSPass = saved
            issWasAbove = true
        }
        if let pass = openISSPass {
            Self.writeISSPassLog(completed: Self.completedISSPassLines(), open: pass)
        }
        publishISSPassStatus()
    }

    /// Start checking the station as soon as the screen is open, and ask
    /// for a location so the elevation can be computed.
    func prepareISSTracking() {
        iss.start()
        applyISSUpdate()
        if latestLocation == nil, !pending, !hasReading {
            locate()
        }
    }

    /// The light and the pass log both use this angle. A change is kept on the iPhone.
    func setISSAboveDegrees(_ degrees: Int) {
        let next = ISSGeometry.sanitizedAboveDegrees(degrees)
        guard next != issAboveDegrees else { return }
        issAboveDegrees = next
        UserDefaults.standard.set(next, forKey: Self.issAboveDefaultsKey)
        iss.setAboveDegrees(next)
        // Re-check the last elevation with the new angle so the light and the pass log change together.
        if let elevation = iss.elevation {
            noteISSElevation(elevation)
        }
    }
    #endif

    func locate() {
        errorMessage = nil
        pending = true
        generation += 1
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            beginFix()
        case .denied, .restricted:
            finishDenied()
        @unknown default:
            finishUnavailable()
        }
    }

    /// The clock starts after permission is granted. iOS can sit on the
    /// permission sheet longer than a GPS timeout.
    private func beginFix() {
        let token = generation
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 20_000_000_000)
            guard token == self.generation, self.pending else { return }
            self.manager.stopUpdatingLocation()
            self.updating = false
            self.pending = false
            self.errorMessage = "The location request timed out. Try again."
        }
        manager.requestLocation()
    }

    private func finishDenied() {
        manager.stopUpdatingLocation()
        updating = false
        pending = false
        errorMessage = "Allow location for Magnetic Strength, then try again."
    }

    private func finishUnavailable() {
        manager.stopUpdatingLocation()
        updating = false
        pending = false
        errorMessage = "Your location is unavailable. Turn on Location Services and try again."
    }

    private func apply(_ location: CLLocation) {
        manager.stopUpdatingLocation()
        updating = false
        updateReading(location)
    }

    @discardableResult
    private func updateReading(_ location: CLLocation) -> Bool {
        let altitude = location.verticalAccuracy >= 0 ? location.ellipsoidalAltitude : 0
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.year, .month, .day], from: Date())
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            finishUnavailable()
            return false
        }
        do {
            let reading = try field.reading(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude,
                altitudeM: altitude,
                year: year,
                month: month,
                day: day
            )
            let total = reading.field.total
            microtesla = String(format: "%.1f", total / 1000)
            nanotesla = Self.grouped(Int(total.rounded())) + " nT"
            let accuracy = location.horizontalAccuracy >= 0
                ? " · within \(Int(location.horizontalAccuracy.rounded())) m"
                : ""
            place = String(format: "%.4f°, %.4f°", location.coordinate.latitude, location.coordinate.longitude) + accuracy
            let sign = reading.field.declination > 0 ? "+" : ""
            modelLine = "\(reading.modelName) · declination \(sign)\(String(format: "%.1f", reading.field.declination))°"
            zoneNote = reading.zoneNote
            hasReading = true
            errorMessage = nil
            pending = false
            #if os(iOS)
            latestLocation = location
            observerLatitude = location.coordinate.latitude
            observerLongitude = location.coordinate.longitude
            modeledMicrotesla = total / 1000
            modeledNorth = reading.field.north / 1000
            modeledEast = reading.field.east / 1000
            modeledDown = reading.field.down / 1000
            modeledDeclination = reading.field.declination
            publishDelta()
            startPhoneField()
            startISSTracking(location)
            #endif
            return true
        } catch {
            pending = false
            hasReading = false
            errorMessage = error.localizedDescription
            return false
        }
    }

    #if os(iOS)
    private func startPhoneField() {
        // startDeviceMotionUpdates() with no frame uses xArbitraryZVertical.
        // That frame never powers the magnetometer, so magneticField stays
        // (0, 0, 0). A compass frame is required, and the system movement
        // display has to be on or calibration never finishes and the field
        // stays zero.
        if motion.isDeviceMotionAvailable, let frame = Self.magnetometerReferenceFrame() {
            guard !motion.isDeviceMotionActive else { return }
            if phoneNote == nil {
                phoneNote = "Reading this iPhone’s magnetometer…"
            }
            motion.deviceMotionUpdateInterval = 0.5
            motion.showsDeviceMovementDisplay = true
            motionFrame = frame
            motion.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] data, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let error {
                        if Self.needsMovement(error) {
                            self.phoneNote = "Move the iPhone in a figure eight so it can calibrate."
                            return
                        }
                        self.phoneNote = error.localizedDescription
                        return
                    }
                    guard let data else { return }
                    let field = data.magneticField.field
                    let acceleration = data.userAcceleration
                    let motionMagnitude = (
                        acceleration.x * acceleration.x
                            + acceleration.y * acceleration.y
                            + acceleration.z * acceleration.z
                    ).squareRoot()
                    self.recordPhoneField(
                        x: field.x,
                        y: field.y,
                        z: field.z,
                        uncalibrated: data.magneticField.accuracy == .uncalibrated,
                        motion: data
                    )
                    self.noteMotion(motionMagnitude)
                }
            }
            return
        }
        guard motion.isMagnetometerAvailable else {
            hasPhoneReading = false
            phoneMicrotesla = ""
            deltaMicrotesla = ""
            maxComponentDelta = ""
            phoneNote = "This iPhone is not reporting a magnetic field."
            return
        }
        guard !motion.isMagnetometerActive else { return }
        phoneNote = "Reading this iPhone’s magnetometer…"
        motion.magnetometerUpdateInterval = 0.5
        motion.startMagnetometerUpdates(to: .main) { [weak self] data, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.phoneNote = error.localizedDescription
                    return
                }
                guard let data else { return }
                let field = data.magneticField
                self.recordPhoneField(x: field.x, y: field.y, z: field.z, uncalibrated: true, motion: nil)
            }
        }
    }

    /// Reference frames that actually sample the magnetometer. The default
    /// arbitrary frame is intentionally excluded: it reports a zero field.
    private static func magnetometerReferenceFrame() -> CMAttitudeReferenceFrame? {
        let available = CMMotionManager.availableAttitudeReferenceFrames()
        if available.contains(.xTrueNorthZVertical) {
            return .xTrueNorthZVertical
        }
        if available.contains(.xMagneticNorthZVertical) {
            return .xMagneticNorthZVertical
        }
        if available.contains(.xArbitraryCorrectedZVertical) {
            return .xArbitraryCorrectedZVertical
        }
        return nil
    }

    private static func needsMovement(_ error: Error) -> Bool {
        let nsError = error as NSError
        // CMErrorDeviceRequiresMovement is 101. Current Xcode exposes it as a
        // global CMError value, and older Xcode only as CMError.deviceRequiresMovement.
        return nsError.domain == CMErrorDomain && nsError.code == 101
    }

    private func recordPhoneField(
        x: Double,
        y: Double,
        z: Double,
        uncalibrated: Bool,
        motion: CMDeviceMotion?
    ) {
        // Before calibration the calibrated field is exactly (0, 0, 0).
        // Showing that as 0 µT hides the fact that no sample exists yet.
        if uncalibrated && x == 0 && y == 0 && z == 0 {
            if !hasPhoneReading {
                phoneNote = "Move the iPhone in a figure eight so it can calibrate."
            }
            return
        }
        let micro = (x * x + y * y + z * z).squareRoot()
        lastPhoneMicrotesla = micro
        phoneMicrotesla = String(format: "%.1f", micro)
        hasPhoneReading = true
        phoneNote = uncalibrated ? "Move the iPhone in a figure eight so it can calibrate." : nil
        if let motion, let components = Self.northEastDown(from: motion, frame: motionFrame, declination: modeledDeclination) {
            lastPhoneNorth = components.north
            lastPhoneEast = components.east
            lastPhoneDown = components.down
        } else {
            lastPhoneNorth = nil
            lastPhoneEast = nil
            lastPhoneDown = nil
        }
        publishDelta()
    }

    private func publishDelta() {
        guard let phoneNorth = lastPhoneNorth,
              let phoneEast = lastPhoneEast,
              let phoneDown = lastPhoneDown,
              let modelNorth = modeledNorth,
              let modelEast = modeledEast,
              let modelDown = modeledDown else {
            deltaMicrotesla = ""
            maxComponentDelta = ""
            lastDelta = nil
            return
        }
        let result = FieldDelta.compare(
            phoneNorth: phoneNorth,
            phoneEast: phoneEast,
            phoneDown: phoneDown,
            modelNorth: modelNorth,
            modelEast: modelEast,
            modelDown: modelDown
        )
        lastDelta = result
        deltaMicrotesla = String(format: "%.1f", result.rms)
        maxComponentDelta = String(format: "%+.1f", result.maxComponent)
    }

    private func startISSTracking(_ location: CLLocation) {
        iss.updateObserver(location)
        applyISSUpdate()
    }

    private func applyISSUpdate() {
        if let elevation = iss.elevation {
            issElevation = elevation
            issLatitude = iss.latitude
            issLongitude = iss.longitude
            issAltitudeKm = iss.altitudeKm
            issTrajectory = iss.trajectory
            noteISSElevation(elevation)
            // Keep a failed download on screen. Otherwise the words follow
            // the same above/below decision as the flashing light.
            if iss.status.hasPrefix("ISS position is unavailable") {
                issStatus = iss.status
            } else {
                issStatus = Self.elevationStatus(
                    elevation: elevation,
                    above: issAbove,
                    threshold: issAboveDegrees
                )
            }
        } else {
            // No new elevation. Leave the light and the open pass as they are,
            // so both keep following the last shared decision.
            issTrajectory = iss.trajectory
            issStatus = iss.status
            publishISSPassStatus()
        }
    }

    private static func elevationStatus(elevation: Double, above: Bool, threshold: Int) -> String {
        let angle = String(format: "%.1f", elevation)
        if above {
            return "ISS is within \(threshold)° of vertical · elevation \(angle)°. The flashlight is blinking."
        }
        return "ISS elevation \(angle)°. The flashlight stays off until the station is within \(threshold)° of vertical."
    }

    /// One decision drives both the flashing light and the pass log:
    /// the station is within the chosen angle of vertical.
    /// The row is written when that becomes true and completed when it becomes false.
    private func noteISSElevation(_ elevation: Double) {
        let isAbove = ISSGeometry.isAbove(elevationDegrees: elevation, thresholdDegrees: Double(issAboveDegrees))
        issAbove = isAbove
        updateFlashlight()
        switch ISSPassLog.event(wasAbove: issWasAbove, isAbove: isAbove) {
        case .started:
            beginISSPass(elevation: elevation)
        case .continued:
            continueISSPass(elevation: elevation)
        case .ended:
            finishISSPass()
        case .none:
            break
        }
        // A restored pass can still be open from the last run. Close it or keep it
        // from this same decision, so the log never stays open while the light is steady.
        if isAbove {
            if openISSPass == nil {
                beginISSPass(elevation: elevation)
            }
        } else if openISSPass != nil {
            finishISSPass()
        }
        issWasAbove = isAbove
        publishISSPassStatus()
    }

    /// The flashlight blinks only while the app is on screen and the station is in range.
    private func updateFlashlight() {
        if appIsActive, issAbove {
            flashlight.setBlinking(true)
        } else {
            flashlight.setBlinking(false)
            if !issAbove {
                issFlashlightNote = nil
            }
        }
    }

    private func beginISSPass(elevation: Double) {
        let location = latestLocation
        let altitude = (location?.verticalAccuracy ?? -1) >= 0 ? (location?.ellipsoidalAltitude ?? 0) : 0
        openISSPass = OpenISSPass(
            startedAt: Date(),
            maxElevation: elevation,
            latitude: location?.coordinate.latitude ?? 0,
            longitude: location?.coordinate.longitude ?? 0,
            altitudeM: altitude
        )
        persistOpenISSPass()
        Self.writeISSPassLog(completed: Self.completedISSPassLines(), open: openISSPass)
        issLogReady = true
    }

    private func continueISSPass(elevation: Double) {
        guard var pass = openISSPass else {
            beginISSPass(elevation: elevation)
            return
        }
        if elevation > pass.maxElevation {
            pass.maxElevation = elevation
            openISSPass = pass
            persistOpenISSPass()
            Self.writeISSPassLog(completed: Self.completedISSPassLines(), open: pass)
        }
    }

    private func finishISSPass() {
        guard let pass = openISSPass else { return }
        let endedAt = Date()
        let duration = max(0, endedAt.timeIntervalSince(pass.startedAt))
        let line = [
            Self.timestamp.string(from: pass.startedAt),
            Self.timestamp.string(from: endedAt),
            String(format: "%.0f", duration),
            String(format: "%.1f", pass.maxElevation),
            String(format: "%.6f", pass.latitude),
            String(format: "%.6f", pass.longitude),
            String(format: "%.1f", pass.altitudeM),
        ].joined(separator: ",")
        var completed = Self.completedISSPassLines()
        completed.append(line)
        Self.writeISSPassLog(completed: completed, open: nil)
        openISSPass = nil
        UserDefaults.standard.removeObject(forKey: Self.openISSPassDefaultsKey)
        issPassCount = completed.count
        issLogReady = issPassCount > 0
    }

    private func persistOpenISSPass() {
        guard let pass = openISSPass, let data = try? JSONEncoder().encode(pass) else { return }
        UserDefaults.standard.set(data, forKey: Self.openISSPassDefaultsKey)
    }

    private func publishISSPassStatus() {
        issLogReady = openISSPass != nil || issPassCount > 0
        if latestLocation == nil && issPassCount == 0 && openISSPass == nil {
            issPassStatus = "ISS passes are logged after this iPhone has a location."
            return
        }
        if issAbove, openISSPass != nil {
            if issPassCount == 0 {
                issPassStatus = "Logging this ISS pass on this iPhone."
            } else {
                issPassStatus = "Logging this ISS pass. \(issPassCount) earlier passes kept on this iPhone."
            }
            return
        }
        if issPassCount == 0 {
            issPassStatus = "No ISS pass yet. A pass is logged when the station comes within \(issAboveDegrees)° of vertical."
        } else if issPassCount == 1 {
            issPassStatus = "1 ISS pass kept on this iPhone."
        } else {
            issPassStatus = "\(issPassCount) ISS passes kept on this iPhone."
        }
    }

    /// Rotate the device-frame magnetometer sample into north, east, and down.
    /// Core Motion’s north frames use x north, y west, and z up.
    private static func northEastDown(
        from motion: CMDeviceMotion,
        frame: CMAttitudeReferenceFrame?,
        declination: Double?
    ) -> (north: Double, east: Double, down: Double)? {
        guard let frame else { return nil }
        let field = motion.magneticField.field
        let gravity = motion.gravity
        let matrix = motion.attitude.rotationMatrix
        let transposed = (
            x: matrix.m11 * field.x + matrix.m21 * field.y + matrix.m31 * field.z,
            y: matrix.m12 * field.x + matrix.m22 * field.y + matrix.m32 * field.z,
            z: matrix.m13 * field.x + matrix.m23 * field.y + matrix.m33 * field.z
        )
        let direct = (
            x: matrix.m11 * field.x + matrix.m12 * field.y + matrix.m13 * field.z,
            y: matrix.m21 * field.x + matrix.m22 * field.y + matrix.m23 * field.z,
            z: matrix.m31 * field.x + matrix.m32 * field.y + matrix.m33 * field.z
        )
        let gravityTransposed = (
            x: matrix.m11 * gravity.x + matrix.m21 * gravity.y + matrix.m31 * gravity.z,
            y: matrix.m12 * gravity.x + matrix.m22 * gravity.y + matrix.m32 * gravity.z,
            z: matrix.m13 * gravity.x + matrix.m23 * gravity.y + matrix.m33 * gravity.z
        )
        let gravityDirect = (
            x: matrix.m11 * gravity.x + matrix.m12 * gravity.y + matrix.m13 * gravity.z,
            y: matrix.m21 * gravity.x + matrix.m22 * gravity.y + matrix.m23 * gravity.z,
            z: matrix.m31 * gravity.x + matrix.m32 * gravity.y + matrix.m33 * gravity.z
        )
        let reference: (x: Double, y: Double, z: Double)
        if abs(gravityTransposed.z + 1) <= abs(gravityDirect.z + 1) {
            reference = transposed
        } else {
            reference = direct
        }
        var north = reference.x
        var east = -reference.y
        let down = -reference.z
        if frame == .xMagneticNorthZVertical, let declination {
            let radians = declination * .pi / 180
            let magneticNorth = north
            let magneticEast = east
            north = magneticNorth * cos(radians) - magneticEast * sin(radians)
            east = magneticNorth * sin(radians) + magneticEast * cos(radians)
        } else if frame != .xTrueNorthZVertical && frame != .xMagneticNorthZVertical {
            return nil
        }
        return (north, east, down)
    }

    func setRecording(_ on: Bool) {
        recording = on
        UserDefaults.standard.set(on, forKey: Self.recordingDefaultsKey)
        if !on {
            stopTrailUpdates()
            if recordedCount > 0 {
                recordStatus = "\(recordedCount) samples kept on this iPhone."
            } else {
                recordStatus = "Off. Turn on to save a sample when you move."
            }
            return
        }
        startPhoneField()
        recordStatus = "Recording as you move, including when the screen is locked."
        switch trail.authorizationStatus {
        case .notDetermined:
            trail.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse:
            startTrailUpdates()
            if let location = latestLocation, shouldStore(location, trigger: "location") {
                appendSample(trigger: "location", location: location)
            }
        case .denied, .restricted:
            recording = false
            UserDefaults.standard.set(false, forKey: Self.recordingDefaultsKey)
            recordStatus = "Allow location to record samples."
        @unknown default:
            recording = false
            UserDefaults.standard.set(false, forKey: Self.recordingDefaultsKey)
            recordStatus = "Location is unavailable."
        }
    }

    /// Location updates stop when iOS suspends the app unless recording
    /// asked for background delivery. Restart them when the app is active.
    /// ISS checks also resume so a pass can still be logged.
    func handleScenePhase(_ phase: ScenePhase) {
        #if os(iOS)
        appIsActive = phase == .active
        updateFlashlight()
        if phase == .active {
            iss.start()
            if let location = latestLocation {
                iss.updateObserver(location)
            }
            applyISSUpdate()
        } else if phase == .background, !recording {
            iss.stop()
        }
        guard recording else { return }
        if phase == .active || phase == .background {
            startTrailUpdates()
        }
        #endif
    }

    func clearLog() {
        try? FileManager.default.removeItem(at: Self.logURL)
        try? FileManager.default.removeItem(at: Self.issPassLogURL)
        recordedCount = 0
        lastRecordedLocation = nil
        issPassCount = 0
        openISSPass = nil
        issWasAbove = issAbove
        issLogReady = false
        UserDefaults.standard.removeObject(forKey: Self.openISSPassDefaultsKey)
        recordStatus = recording
            ? "Recording as you move. The log is empty."
            : "Off. Turn on to save a sample when you move."
        publishISSPassStatus()
    }

    func logFileURLs() -> [URL] {
        var urls: [URL] = []
        if recordedCount > 0, FileManager.default.fileExists(atPath: Self.logURL.path) {
            urls.append(Self.logURL)
        }
        if issLogReady, FileManager.default.fileExists(atPath: Self.issPassLogURL.path) {
            urls.append(Self.issPassLogURL)
        }
        return urls
    }

    private func trailAuthorization(_ status: CLAuthorizationStatus) {
        guard recording else { return }
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            startTrailUpdates()
            if let location = latestLocation, shouldStore(location, trigger: "location") {
                appendSample(trigger: "location", location: location)
            }
        case .denied, .restricted:
            recording = false
            UserDefaults.standard.set(false, forKey: Self.recordingDefaultsKey)
            stopTrailUpdates()
            recordStatus = "Allow location to record samples."
        default:
            break
        }
    }

    private func startTrailUpdates() {
        // Background delivery keeps the trail alive after the screen locks
        // or the person switches apps. The blue indicator stays on while
        // recording is using location in the background.
        trail.allowsBackgroundLocationUpdates = true
        trail.showsBackgroundLocationIndicator = true
        trail.pausesLocationUpdatesAutomatically = false
        trail.startUpdatingLocation()
        trail.startMonitoringSignificantLocationChanges()
    }

    private func stopTrailUpdates() {
        trail.stopUpdatingLocation()
        trail.stopMonitoringSignificantLocationChanges()
        trail.allowsBackgroundLocationUpdates = false
    }

    private func noteTrail(_ location: CLLocation) {
        latestLocation = location
        observerLatitude = location.coordinate.latitude
        observerLongitude = location.coordinate.longitude
        startISSTracking(location)
        guard recording else { return }
        guard shouldStore(location, trigger: "location") else { return }
        appendSample(trigger: "location", location: location)
    }

    private func noteMotion(_ magnitude: Double) {
        guard recording, let location = latestLocation else { return }
        let age = Date().timeIntervalSince(location.timestamp)
        guard RecordingPolicy.shouldRecordMotion(
            magnitude: magnitude,
            secondsSinceLastSample: Date().timeIntervalSince(lastRecordedAt),
            locationAge: age
        ) else { return }
        appendSample(trigger: "motion", location: location)
    }

    private func shouldStore(_ location: CLLocation, trigger: String) -> Bool {
        let moved = lastRecordedLocation.map { location.distance(from: $0) }
        let elapsed = location.timestamp.timeIntervalSince(lastRecordedAt)
        if trigger == "location" {
            return RecordingPolicy.shouldRecordLocation(
                accuracy: location.horizontalAccuracy,
                movedMeters: moved,
                secondsSinceLastSample: elapsed
            )
        }
        return true
    }

    private func appendSample(trigger: String, location: CLLocation) {
        _ = updateReading(location)
        let altitude = location.verticalAccuracy >= 0 ? location.ellipsoidalAltitude : 0
        let accuracy = location.horizontalAccuracy >= 0 ? String(format: "%.0f", location.horizontalAccuracy) : ""
        let modelText = modeledMicrotesla.map { String(format: "%.1f", $0) } ?? ""
        let phoneText = lastPhoneMicrotesla.map { String(format: "%.1f", $0) } ?? ""
        let deltaText = lastDelta.map { String(format: "%.1f", $0.rms) } ?? ""
        let line = [
            Self.timestamp.string(from: Date()),
            trigger,
            String(format: "%.6f", location.coordinate.latitude),
            String(format: "%.6f", location.coordinate.longitude),
            String(format: "%.1f", altitude),
            accuracy,
            modelText,
            phoneText,
            deltaText,
        ].joined(separator: ",")
        Self.appendLine(line)
        lastRecordedLocation = location
        lastRecordedAt = location.timestamp
        recordedCount += 1
        if recording {
            recordStatus = "Recording. \(recordedCount) samples kept on this iPhone."
        } else if recordedCount > 0 {
            recordStatus = "\(recordedCount) samples kept on this iPhone."
        }
    }

    private static let recordingDefaultsKey = "magnetic-strength-recording"
    private static let openISSPassDefaultsKey = "magnetic-strength-open-iss-pass"
    private static let issAboveDefaultsKey = "magnetic-strength-iss-above-degrees"

    private static var logURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("magnetic-strength-log.csv")
    }

    private static var issPassLogURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("iss-pass-log.csv")
    }

    private static let timestamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static func countStoredRows() -> Int {
        storedRows().count
    }

    private static func storedRows() -> [Substring] {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        let rows = text.split(whereSeparator: \.isNewline).filter { !$0.isEmpty }
        guard rows.count > 1 else { return [] }
        return Array(rows.dropFirst())
    }

    private static func lastStoredLocation() -> CLLocation? {
        guard let last = storedRows().last else { return nil }
        let fields = last.split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count >= 4,
              let latitude = Double(fields[2]),
              let longitude = Double(fields[3]) else { return nil }
        return CLLocation(latitude: latitude, longitude: longitude)
    }

    private static func appendLine(_ line: String) {
        let url = logURL
        if !FileManager.default.fileExists(atPath: url.path) {
            let header = "time,trigger,latitude,longitude,altitude_m,accuracy_m,model_uT,iphone_uT,delta_uT\n"
            try? (header + line + "\n").data(using: .utf8)?.write(to: url, options: .atomic)
            return
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        if let data = (line + "\n").data(using: .utf8) {
            try? handle.write(contentsOf: data)
        }
    }

    private static func countStoredISSPasses() -> Int {
        completedISSPassLines().count
    }

    private static func storedISSPassRows() -> [Substring] {
        guard let text = try? String(contentsOf: issPassLogURL, encoding: .utf8) else { return [] }
        let rows = text.split(whereSeparator: \.isNewline).filter { !$0.isEmpty }
        guard rows.count > 1 else { return [] }
        return Array(rows.dropFirst())
    }

    /// A finished pass has an end time. An open pass leaves that field empty.
    private static func completedISSPassLines() -> [String] {
        storedISSPassRows().compactMap { row in
            let fields = row.split(separator: ",", omittingEmptySubsequences: false)
            guard fields.count >= 2, !fields[1].isEmpty else { return nil }
            return String(row)
        }
    }

    private static func openPassLine(_ pass: OpenISSPass) -> String {
        [
            timestamp.string(from: pass.startedAt),
            "",
            "",
            String(format: "%.1f", pass.maxElevation),
            String(format: "%.6f", pass.latitude),
            String(format: "%.6f", pass.longitude),
            String(format: "%.1f", pass.altitudeM),
        ].joined(separator: ",")
    }

    private static func writeISSPassLog(completed: [String], open: OpenISSPass?) {
        var rows = completed
        if let open {
            rows.append(openPassLine(open))
        }
        guard !rows.isEmpty else {
            try? FileManager.default.removeItem(at: issPassLogURL)
            return
        }
        let header = "start,end,duration_s,max_elevation_deg,latitude,longitude,altitude_m\n"
        let body = rows.map { $0 + "\n" }.joined()
        try? (header + body).data(using: .utf8)?.write(to: issPassLogURL, options: .atomic)
    }

    private static func loadOpenISSPass() -> OpenISSPass? {
        guard let data = UserDefaults.standard.data(forKey: openISSPassDefaultsKey) else { return nil }
        return try? JSONDecoder().decode(OpenISSPass.self, from: data)
    }

    #endif

    private static func grouped(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = ","
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}

#if os(iOS)
/// A pass that has started and has not yet moved farther from vertical than the chosen angle.
private struct OpenISSPass: Codable {
    var startedAt: Date
    var maxElevation: Double
    var latitude: Double
    var longitude: Double
    var altitudeM: Double
}
#endif

extension FieldLocator: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            #if os(iOS)
            if manager === self.trail {
                self.trailAuthorization(status)
                return
            }
            #endif
            guard self.pending else { return }
            switch status {
            case .authorizedAlways, .authorizedWhenInUse:
                self.beginFix()
            case .denied, .restricted:
                self.finishDenied()
            default:
                break
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor in
            #if os(iOS)
            if manager === self.trail {
                for update in locations {
                    self.noteTrail(update)
                }
                return
            }
            #endif
            self.apply(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let code = (error as? CLError)?.code
        Task { @MainActor in
            #if os(iOS)
            if manager === self.trail {
                if self.recording, code != .locationUnknown {
                    self.recordStatus = "Location is unavailable. Turn on Location Services so recording can continue."
                }
                return
            }
            #endif
            guard self.pending else { return }
            if code == .denied {
                self.finishDenied()
                return
            }
            if code == .locationUnknown {
                return
            }
            if !self.updating {
                self.updating = true
                manager.startUpdatingLocation()
                return
            }
            self.finishUnavailable()
        }
    }
}
