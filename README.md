# Geomagnetic point

Magnetic Strength, the iPhone app, is documented in [ios/MagneticStrength/README.md](ios/MagneticStrength/README.md). That note covers the high-level features and the World Magnetic Model citation.

The home screen is a one-page phone view. Tap **Use my location** and the iPhone’s own location services supply the latitude and longitude. The page then shows the modeled magnetic field strength there in microteslas and nanoteslas. On an iPhone, add the page to the Home Screen to open it full screen.

The position never goes to Google. The strength is the World Magnetic Model (or IGRF-14 for dates before 2010) at that point. It is not the phone’s magnetometer, so nearby metal does not change the number.

## Which model is used

Auto selects a file from the date:

| Decimal year | Model |
| --- | --- |
| 2025.0–2030.0 | WMM-2025 |
| 2020.0–2025.0 | WMM-2020 |
| 2015.0–2020.0 | WMM-2015v2 |
| 2010.0–2015.0 | WMM-2010 |
| 1900.0–2010.0 | IGRF-14 |

The phone uses today’s date, so the current window is WMM-2025. A shared endpoint belongs to the newer World Magnetic Model, so 2020.0 is WMM-2020 and 2025.0 is WMM-2025. Altitude is the phone’s height above the WGS 84 ellipsoid when the device reports one. Horizontal intensity under 6,000 nT is the caution zone. Under 2,000 nT is the blackout zone.

## Run

```bash
npm install
npm test
npm run dev
```

Open the home page and tap **Use my location**. Allow location when the iPhone asks. The page reads the device position and does not call a maps service.

## App Store

The native iPhone app is in `ios/MagneticStrength`. It asks for this phone’s location and evaluates the World Magnetic Model on the device. Under that number it shows the field this iPhone’s magnetometer measures, and a component-wise delta: the north, east, and down differences are squared, summed, divided by 3, and square-rooted. The next line is the largest component difference. Nearby metal changes the iPhone number and the delta. The flashlight blinks when the ISS is above the iPhone and within the chosen angle of vertical. The menu runs from 10° to 60° in steps of 10°, and it starts at 60°. That same angle starts and ends both the blinking flashlight and the pass log. Straight up is 0° from vertical, so a control of 10° flashes once the elevation is at least 80°, and a control of 60° flashes once the elevation is at least 30°. The status shows the elevation to one decimal place, even when the station is farther from vertical, and the flashlight stays off then. The flashlight blinks only while the app is on screen. The iPhone checks the station every second so a short pass near vertical is not missed. Under the control, a globe shows a NASA Blue Marble image of Earth, this iPhone, the ISS above Earth, and a cone for the chosen angle from vertical. Swipe to turn the globe, and pinch to move closer. The cone changes when the control changes. A 2D control switches to a flat map with this iPhone and the ISS marked. On the 3D globe, a bright line shows the coming orbit and a faint line shows the path just flown. After the pass ends, the light stays steady and the completed pass remains in the log. When the station comes within the chosen angle of vertical, the iPhone writes the pass to `iss-pass-log.csv`. The row is completed with the end, the duration, the highest elevation, and the phone’s position when the station moves farther from vertical than that angle.

**Record as I move** is off until you turn it on. It stores a sample when you move about 20 metres or when the phone starts moving. Recording continues if you lock the screen or leave the app. Each row has the time, why it was stored, the position, the model, the iPhone reading, and the delta. The log stays on the iPhone. ISS checks start when the screen opens. A pass is logged after the iPhone has a location, while Magnetic Strength can still check the station. If recording is on, those checks continue with the screen locked. **Save to Google Drive or Files** opens the share sheet for the movement log, the ISS pass log, or both: choose Google Drive and sign in if it asks, or save the files in Files. The app does not upload a log on its own. The model sources are compiled into the iPhone and Watch targets, and each coefficient file is copied into that app bundle as a resource. The installed app reads `WMM_2025.COF` and the other model files from its own bundle. The Xcode project does not depend on a Swift package product or any other external library, and it does not pin an Xcode or SDK version. The deployment floor is iOS 16 and watchOS 9.

Keep the Swift 5.7 build as committed. `DEVELOPMENT_TEAM` is `693NQ98E2J` on MagneticStrength and MagneticStrengthWatch, for Debug and Release. Leave that team id in `project.pbxproj`. Leave `project.xcworkspace/contents.xcworkspacedata` and `project.xcworkspace/xcshareddata/IDEWorkspaceChecks.plist` in the project. The iPhone location button in `StrengthView.swift` uses `Button { } label: { }`, with `.buttonStyle` on the following line. Leave that button as it is.

The same Xcode project builds an Apple Watch app and embeds it in the iPhone app. Installing Magnetic Strength on a paired iPhone also installs it on the watch. The watch app uses the watch’s own location and calculates the field on the watch. Its bundle id is `com.vvishwa.magneticstrength.watchkitapp`.

On a Mac, open `ios/MagneticStrength/MagneticStrength.xcodeproj` in Xcode. Signing already uses team `693NQ98E2J` for both the MagneticStrength and MagneticStrengthWatch targets. Leave the iPhone bundle id as `com.vvishwa.magneticstrength` (or change both ids together before you create the store record). Product → Archive, then Distribute App → App Store Connect.

In App Store Connect, answer the privacy questions as data not collected: location is used only on the phone or the watch, and the magnetometer reading stays on the iPhone until you choose to save the file yourself. Recording may keep using location while the screen is locked; that position still stays on the iPhone. The app downloads the ISS position and compares it with the phone’s location on the device. An ISS pass log also stays on the iPhone until you save it. Category is Utilities. The app does not use encryption beyond the system libraries, so export compliance is already set to no.

The model tests for that app run with Swift:

```bash
cd ios/MagneticStrength/Geomagnetism
swift test
```

## Sources

The coefficient files in `data/` are not downloaded at runtime. See [data/NOTICE.md](data/NOTICE.md).

This product includes U.S. Government material from the World Magnetic Model. As required by 17 U.S.C. 403, that material is not subject to copyright protection.

Cite the current model as: NOAA NCEI Geomagnetic Modeling Team; British Geological Survey. 2024: World Magnetic Model 2025. NOAA National Centers for Environmental Information. https://doi.org/10.25921/aqfd-sd83

IGRF-14: International Association of Geomagnetism and Aeronomy. (2024). IGRF-14. Zenodo. https://doi.org/10.5281/zenodo.14218973 (CC BY 4.0). Also cite Beggan et al., International geomagnetic reference field: the fourteenth generation, Earth Planets Space 78, 127 (2026). https://doi.org/10.1186/s40623-025-02360-0

The program is free software under the GNU General Public License, version 3. The spherical-harmonic sum follows NOAA’s public-domain Geomagnetism Library.
