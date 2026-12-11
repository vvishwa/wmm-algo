"use client";

import { useState } from "react";

import type { FieldQueryResult } from "../lib/query";

function microtesla(nanotesla: number): string {
  return (nanotesla / 1000).toFixed(1);
}

function locationError(error: GeolocationPositionError): string {
  if (error.code === error.PERMISSION_DENIED) {
    return "Allow location for this site, then try again.";
  }
  if (error.code === error.TIMEOUT) {
    return "The location request timed out. Try again.";
  }
  return "Your location is unavailable. Turn on Location Services and try again.";
}

export function Strength({ today }: { today: string }) {
  const [result, setResult] = useState<FieldQueryResult | null>(null);
  const [accuracyM, setAccuracyM] = useState<number | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pending, setPending] = useState(false);

  async function load(position: GeolocationPosition) {
    const altitude = position.coords.altitude;
    const altitudeM = typeof altitude === "number" && Number.isFinite(altitude) ? altitude : 0;
    const accuracy = position.coords.accuracy;
    setAccuracyM(typeof accuracy === "number" && Number.isFinite(accuracy) ? accuracy : null);
    try {
      const response = await fetch("/api/field", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          rerun: true,
          latitude: position.coords.latitude,
          longitude: position.coords.longitude,
          altitudeM,
          date: today,
          model: "auto",
          address: "Current location",
        }),
      });
      const payload = (await response.json()) as FieldQueryResult & { error?: string };
      if (!response.ok) {
        setResult(null);
        setError(payload.error ?? "The field could not be calculated.");
        return;
      }
      setResult(payload);
      setError(null);
    } catch {
      setError("The server could not be reached.");
    } finally {
      setPending(false);
    }
  }

  function onLocate() {
    setError(null);
    if (!window.isSecureContext) {
      setError("Location works on a secure page. Open this over HTTPS.");
      return;
    }
    if (!navigator.geolocation) {
      setError("This phone cannot share its location with the page.");
      return;
    }
    setPending(true);
    navigator.geolocation.getCurrentPosition(
      (position) => {
        void load(position);
      },
      (positionError) => {
        setPending(false);
        setError(locationError(positionError));
      },
      { enableHighAccuracy: true, timeout: 20_000, maximumAge: 0 },
    );
  }

  const field = result?.field;

  return (
    <main className="phone">
      <header>
        <p className="eyebrow">World Magnetic Model</p>
        <h1>Magnetic strength</h1>
      </header>

      <section className="phone-readout" aria-live="polite">
        {field && result ? (
          <>
            <p className="phone-figure">
              {microtesla(field.total)}
              <span>µT</span>
            </p>
            <p className="phone-nt">{Math.round(field.total).toLocaleString("en-US")} nT</p>
            <p className="phone-place">
              {result.place.latitude.toFixed(4)}°, {result.place.longitude.toFixed(4)}°
              {accuracyM !== null ? ` · within ${Math.round(accuracyM)} m` : ""}
            </p>
            <p className="phone-model">
              {result.model.name} · declination {field.declination > 0 ? "+" : ""}
              {field.declination.toFixed(1)}°
            </p>
            {result.zoneNote ? <p className={`zone zone-${field.zone}`}>{result.zoneNote}</p> : null}
          </>
        ) : (
          <p className="phone-empty">Use your location to read the modeled field here.</p>
        )}
        {error ? (
          <p className="error" role="alert">
            {error}
          </p>
        ) : null}
      </section>

      <div className="phone-actions">
        <button type="button" onClick={onLocate} disabled={pending}>
          {pending ? "Finding you…" : result ? "Update location" : "Use my location"}
        </button>
        <p className="hint">
          This is the modeled main field at your position. It leaves out local metal and the
          phone’s magnetometer.
        </p>
        <p className="hint">
          <a href="/address">Look up an address instead</a>
        </p>
      </div>
    </main>
  );
}
