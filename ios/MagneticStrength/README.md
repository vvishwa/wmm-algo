# Magnetic Strength

Magnetic Strength is an iPhone app. It shows the modeled strength of Earth’s main magnetic field where the phone is, then sets that number next to the field the iPhone’s own magnetometer measures.

The large number is the World Magnetic Model. It is the field the model expects at that latitude, longitude, height, and date. It is not a compass heading, and nearby metal does not change it. The smaller **iPhone sees** number is what the phone measures. **Delta** compares the iPhone and the model one component at a time, north, east, and down. Each difference is squared, those squares are added, the sum is divided by 3, and the square root is the delta. The next line is the component difference with the largest magnitude. Nearby metal, the phone’s own hardware, and local geology show up there.

The position, the magnetometer sample, and any recording stay on the iPhone until you choose to save a file.

## Features

**Use my location.** The app asks for this phone’s location and evaluates the model on the device. The screen then shows:

- **Model** — total field strength in microteslas, with the same value in nanoteslas. One microtesla is 1,000 nanoteslas.
- **Place** — latitude, longitude, and the reported horizontal accuracy.
- **Model line** — which coefficient file was used, and the declination in degrees.
- **iPhone sees** — the total field from the phone’s magnetometer, in microteslas.
- **Delta** — root-mean-square of the north, east, and down differences, in microteslas.
- **Max component** — the component difference with the largest magnitude, with a sign.
- **ISS** — the station’s position is downloaded, and the flashlight blinks when the ISS is above the iPhone and within the chosen angle of vertical. The on-screen light blinks with it. The menu runs from 10° to 60° in steps of 10°, and it starts at 60°. That same angle starts and ends both the blinking flashlight and the pass log. Straight up is 0° from vertical, so a control of 10° flashes once the elevation is at least 80°, and a control of 60° flashes once the elevation is at least 30°. The status shows the elevation to one decimal place, even when the station is farther from vertical, and the flashlight stays off then. The app asks for camera access because iOS uses that permission for the flashlight. The camera itself is not used. The flashlight blinks only while the app is on screen, and it turns off when the pass ends or you leave the app. The iPhone checks the station every second so a short pass near vertical is not missed. Under the control, a globe shows a NASA Blue Marble image of Earth, this iPhone, the ISS above Earth, and a cone for the chosen angle from vertical. Swipe to turn the globe, and pinch to move closer. The cone changes when the control changes. A 2D control switches to a flat map with this iPhone and the ISS marked. On the 3D globe, a bright line shows the coming orbit and a faint line shows the path just flown. After the pass ends, the flashlight turns off and the completed pass remains in the log. The phone’s location stays on the device. When the station comes within the chosen angle of vertical, the iPhone writes the pass to `iss-pass-log.csv`. The row is completed with the end, duration, and highest elevation when the station moves farther from vertical than that angle.

If the horizontal part of the modeled field is under 6,000 nanoteslas, the screen says compass direction is uncertain. Under 2,000 nanoteslas, it says a compass is not reliable there.

**Record as I move.** This stays off until you turn it on. It stores a row when you move about 20 metres, or when the phone starts moving and the current position is fresh. Recording continues if you lock the screen or leave the app, and a blue location indicator stays on while that happens. The first row can also be the place already on screen. Each row records the time, whether motion or location triggered it, latitude, longitude, height, accuracy, the model strength, the iPhone strength, and the delta. The file is `magnetic-strength-log.csv` on the phone.

**Save to Google Drive or Files.** This opens the iPhone share sheet for the movement log, the ISS pass log, or both. Choose Google Drive and sign in if Drive asks, or save the files in Files. The app does not upload a log by itself. **Clear log** deletes those files from the phone.

ISS checks start when the screen opens, and the app asks for a location so it can compute the elevation. Pass logging does not need **Record as I move**. A pass is written when the station comes within the chosen angle of vertical and completed when it moves farther from vertical than that angle. If the app is closed during a pass, the open pass is kept and finished on the next check. While the app is in the background, ISS checks continue if recording is already using location.

**Apple Watch.** The same install includes a watch app. The watch uses its own location and shows the modeled field there. It does not read a magnetometer and it does not record a log.

## Which model is used

The app uses today’s date on the phone. The current window is WMM-2025. A shared endpoint belongs to the newer World Magnetic Model, so 2020.0 is WMM-2020 and 2025.0 is WMM-2025. Height is metres above the WGS 84 ellipsoid when the phone reports one, and zero otherwise.

| Decimal year | Model |
| --- | --- |
| 2025.0–2030.0 | WMM-2025 |
| 2020.0–2025.0 | WMM-2020 |
| 2015.0–2020.0 | WMM-2015v2 |
| 2010.0–2015.0 | WMM-2010 |
| 1900.0–2010.0 | IGRF-14 |

The coefficient files are copied into the app. They are not downloaded when the app runs.

## Citing the World Magnetic Model

This product includes U.S. Government material from the World Magnetic Model. As required by 17 U.S.C. 403, that material is not subject to copyright protection.

The coefficient files `WMM_2010.COF`, `WMM_2015.COF`, `WMM_2015v2.COF`, `WMM_2020.COF`, and `WMM_2025.COF` are the files published by NOAA National Centers for Environmental Information and the British Geological Survey for the US/UK World Magnetic Model.

Cite the current model as:

NOAA NCEI Geomagnetic Modeling Team; British Geological Survey. 2024: World Magnetic Model 2025. NOAA National Centers for Environmental Information. https://doi.org/10.25921/aqfd-sd83

The World Magnetic Model product page is https://www.ncei.noaa.gov/products/world-magnetic-model.

Dates before 2010 use IGRF-14, not a World Magnetic Model file. Cite that model as: International Association of Geomagnetism and Aeronomy. (2024). IGRF-14. Zenodo. https://doi.org/10.5281/zenodo.14218973 (CC BY 4.0). Also cite Beggan et al., International geomagnetic reference field: the fourteenth generation, Earth Planets Space 78, 127 (2026). https://doi.org/10.1186/s40623-025-02360-0

File-level notes for the coefficient copies are in [data/NOTICE.md](../../data/NOTICE.md).
