# Geomagnetic point

The home screen is a one-page phone view. Tap **Use my location** and it reads the device position, then shows the modeled magnetic field strength there in microteslas and nanoteslas. On an iPhone, add the page to the Home Screen to open it full screen.

The strength is the World Magnetic Model (or IGRF-14 for dates before 2010) at that latitude and longitude. It is not the phone’s magnetometer, so nearby metal does not change the number.

The page at `/address` is the street-address lookup. An address is sent to the [Google Geocoding API](https://developers.google.com/maps/documentation/geocoding). The server keeps the latitude and longitude. **Rerun** changes the date, altitude, or model and does not call Google again. Changing the address looks the place up again.

An address is sent to the [Google Geocoding API](https://developers.google.com/maps/documentation/geocoding). The server keeps the latitude and longitude. **Rerun** changes the date, altitude, or model and does not call Google again. Changing the address looks the place up again.

## Which model is used

Auto selects a file from the date:

| Decimal year | Model |
| --- | --- |
| 2025.0–2030.0 | WMM-2025 |
| 2020.0–2025.0 | WMM-2020 |
| 2015.0–2020.0 | WMM-2015v2 |
| 2010.0–2015.0 | WMM-2010 |
| 1900.0–2010.0 | IGRF-14 |

A shared endpoint belongs to the newer World Magnetic Model, so 2020.0 is WMM-2020 and 2025.0 is WMM-2025. WMM-2015 (the original release) stays on the menu for 2015.0–2020.0. Choosing a file by name requires the date to sit inside that file’s life; the form names the years that file covers. IGRF-14 can be loaded by name for any date from 1900.0 through 2030.0.

Altitude is metres above the WGS 84 ellipsoid. The result is declination, inclination, the north, east and down components, horizontal and total intensity, and the annual change of each. Horizontal intensity under 6,000 nT is the caution zone. Under 2,000 nT is the blackout zone.

## Run

```bash
npm install
npm test
npm run dev
```

Open the home page and tap **Use my location**. The location screen does not call Google. `GOOGLE_MAPS_API_KEY` is read on the server only for `/address`. When it is unset, that page does not call Google. It calculates the field at a labeled sample point, the Space Needle in Seattle, and says so.

Create the key in Google Cloud Console, enable the Geocoding API, and restrict the key to that API. Do not put the key in the repository or in a `NEXT_PUBLIC_` variable.

## App Store

The native iPhone app is in `ios/MagneticStrength`. It asks for this phone’s location and evaluates the World Magnetic Model on the device. The position is not sent anywhere.

The same Xcode project builds an Apple Watch app and embeds it in the iPhone app. Installing Magnetic Strength on a paired iPhone also installs it on the watch. The watch app uses the watch’s own location and calculates the field on the watch. Its bundle id is `com.vvishwa.magneticstrength.watchkitapp`.

On a Mac, open `ios/MagneticStrength/MagneticStrength.xcodeproj` in Xcode and choose your Apple Developer team under Signing for both the MagneticStrength and MagneticStrengthWatch targets. Leave the iPhone bundle id as `com.vvishwa.magneticstrength` (or change both ids together before you create the store record). Product → Archive, then Distribute App → App Store Connect.

In App Store Connect, answer the privacy questions as data not collected: location is used only on the phone or the watch. Category is Utilities. The app does not use encryption beyond the system libraries, so export compliance is already set to no.

The model tests for that app run with Swift:

```bash
cd ios/Geomagnetism
swift test
```

## Sources

The coefficient files in `data/` are not downloaded at runtime. See [data/NOTICE.md](data/NOTICE.md).

This product includes U.S. Government material from the World Magnetic Model. As required by 17 U.S.C. 403, that material is not subject to copyright protection.

Cite the current model as: NOAA NCEI Geomagnetic Modeling Team; British Geological Survey. 2024: World Magnetic Model 2025. NOAA National Centers for Environmental Information. https://doi.org/10.25921/aqfd-sd83

IGRF-14: International Association of Geomagnetism and Aeronomy. (2024). IGRF-14. Zenodo. https://doi.org/10.5281/zenodo.14218973 (CC BY 4.0). Also cite Beggan et al., International geomagnetic reference field: the fourteenth generation, Earth Planets Space 78, 127 (2026). https://doi.org/10.1186/s40623-025-02360-0

The program is free software under the GNU General Public License, version 3. The spherical-harmonic sum follows NOAA’s public-domain Geomagnetism Library.
