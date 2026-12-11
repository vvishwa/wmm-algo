"use client";

import { useState, type FormEvent } from "react";

import { MODEL_CHOICES, type ModelId } from "../lib/catalog";
import type { FieldQueryResult } from "../lib/query";

type Resolved = {
  queryAddress: string;
  latitude: number;
  longitude: number;
  formattedAddress: string;
  sample: boolean;
};

function formatDegrees(value: number): string {
  const sign = value > 0 ? "+" : "";
  return `${sign}${value.toFixed(2)}°`;
}

function formatNt(value: number): string {
  return `${value.toFixed(1)} nT`;
}

function formatRate(value: number, unit: string): string {
  const sign = value > 0 ? "+" : "";
  return `${sign}${value.toFixed(2)} ${unit}/yr`;
}

export function Calculator({ initialDate }: { initialDate: string }) {
  const [address, setAddress] = useState("Space Needle, Seattle");
  const [date, setDate] = useState(initialDate);
  const [altitude, setAltitude] = useState("0");
  const [model, setModel] = useState<ModelId>("auto");
  const [resolved, setResolved] = useState<Resolved | null>(null);
  const [result, setResult] = useState<FieldQueryResult | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pending, setPending] = useState(false);

  const addressMatches =
    resolved !== null && address.trim() === resolved.queryAddress && !resolved.sample;
  const buttonLabel = pending ? "Working…" : addressMatches ? "Rerun" : "Calculate";

  async function onSubmit(event: FormEvent) {
    event.preventDefault();
    setError(null);
    const altitudeM = Number(altitude);
    if (!Number.isFinite(altitudeM)) {
      setError("Altitude must be a number of metres.");
      return;
    }

    const rerun = addressMatches && resolved !== null;
    const body = rerun
      ? {
          rerun: true,
          latitude: resolved.latitude,
          longitude: resolved.longitude,
          address: resolved.formattedAddress,
          date,
          altitudeM,
          model,
        }
      : { address, date, altitudeM, model };

    setPending(true);
    try {
      const response = await fetch("/api/field", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      });
      const payload = (await response.json()) as FieldQueryResult & { error?: string };
      if (!response.ok) {
        setError(payload.error ?? "The field could not be calculated.");
        return;
      }
      setResult(payload);
      setResolved({
        queryAddress: address.trim(),
        latitude: payload.place.latitude,
        longitude: payload.place.longitude,
        formattedAddress: payload.place.formattedAddress,
        sample: payload.place.sample,
      });
    } catch {
      setError("The server could not be reached.");
    } finally {
      setPending(false);
    }
  }

  return (
    <main className="page">
      <header className="mast">
        <p className="eyebrow">
          <a href="/">Magnetic strength</a>
          <span> · address lookup</span>
        </p>
        <h1>Geomagnetic point</h1>
        <p className="lede">
          Look up an address, then compute declination and the rest of the field. Change the year
          and rerun the same point on an older model.
        </p>
      </header>

      <form className="card" onSubmit={onSubmit}>
        <label>
          Address
          <input
            name="address"
            value={address}
            autoComplete="street-address"
            maxLength={200}
            required
            onChange={(event) => setAddress(event.target.value)}
          />
        </label>
        <p className="hint">
          The address is sent to Google Geocoding to get a latitude and longitude. A rerun keeps
          that point and does not call Google again.
        </p>

        <div className="row">
          <label>
            Date
            <input
              name="date"
              type="date"
              value={date}
              required
              min="1900-01-01"
              max="2030-01-01"
              onChange={(event) => setDate(event.target.value)}
            />
          </label>
          <label>
            Altitude
            <input
              name="altitude"
              inputMode="decimal"
              value={altitude}
              aria-describedby="altitude-note"
              onChange={(event) => setAltitude(event.target.value)}
            />
          </label>
        </div>
        <p id="altitude-note" className="hint">
          Metres above the WGS 84 ellipsoid. Sea level is about 0.
        </p>

        <label>
          Model
          <select
            name="model"
            value={model}
            onChange={(event) => setModel(event.target.value as ModelId)}
          >
            {MODEL_CHOICES.map((choice) => (
              <option key={choice.id} value={choice.id}>
                {choice.label}
              </option>
            ))}
          </select>
        </label>

        {error ? (
          <p className="error" role="alert">
            {error}
          </p>
        ) : null}

        <button type="submit" disabled={pending}>
          {buttonLabel}
        </button>
      </form>

      {result ? <Result result={result} /> : null}

      <footer className="colophon">
        <p>
          World Magnetic Model coefficients are U.S. Government work and are not subject to
          copyright. Cite WMM2025 as NOAA NCEI and the British Geological Survey,{" "}
          <a href="https://doi.org/10.25921/aqfd-sd83">doi:10.25921/aqfd-sd83</a>.
        </p>
        <p>
          IGRF-14 coefficients © International Association of Geomagnetism and Aeronomy,{" "}
          <a href="https://doi.org/10.5281/zenodo.14218973">doi:10.5281/zenodo.14218973</a>, used
          under CC BY 4.0.
        </p>
      </footer>
    </main>
  );
}

function Result({ result }: { result: FieldQueryResult }) {
  const { field, place, model } = result;
  const rotation = field.declination;

  return (
    <section className="card result" aria-live="polite">
      {place.sample ? (
        <p className="sample">
          Sample location. No Google geocoding key is set, so the address was not sent to Google.
          The field below is for the Space Needle.
        </p>
      ) : null}

      <div className="place">
        <h2>{place.formattedAddress}</h2>
        <p>
          {place.latitude.toFixed(4)}°, {place.longitude.toFixed(4)}° · {result.altitudeM.toFixed(0)}{" "}
          m · decimal year {result.decimalYear.toFixed(3)}
        </p>
        <p>
          {model.name}, {model.start.toFixed(1)}–{model.end.toFixed(1)}
          {model.automatic ? " · selected for this date" : " · loaded by name"}
        </p>
      </div>

      {result.zoneNote ? <p className={`zone zone-${field.zone}`}>{result.zoneNote}</p> : null}

      <div className="declination">
        <div className="rose" aria-hidden="true">
          <span className="true-mark">N</span>
          <span className="needle" style={{ transform: `rotate(${rotation}deg)` }} />
        </div>
        <div>
          <p className="kicker">Declination</p>
          <p className="figure">{formatDegrees(field.declination)}</p>
          <p className="rate">{formatRate(field.declinationRate, "°")}</p>
          <p className="hint">East of true north is positive.</p>
        </div>
      </div>

      <dl className="elements">
        <Element label="Inclination" value={formatDegrees(field.inclination)} rate={formatRate(field.inclinationRate, "°")} />
        <Element label="North X" value={formatNt(field.north)} rate={formatRate(field.northRate, "nT")} />
        <Element label="East Y" value={formatNt(field.east)} rate={formatRate(field.eastRate, "nT")} />
        <Element label="Down Z" value={formatNt(field.down)} rate={formatRate(field.downRate, "nT")} />
        <Element label="Horizontal H" value={formatNt(field.horizontal)} rate={formatRate(field.horizontalRate, "nT")} />
        <Element label="Total F" value={formatNt(field.total)} rate={formatRate(field.totalRate, "nT")} />
      </dl>
    </section>
  );
}

function Element({ label, value, rate }: { label: string; value: string; rate: string }) {
  return (
    <div>
      <dt>{label}</dt>
      <dd>
        {value}
        <span>{rate}</span>
      </dd>
    </div>
  );
}
