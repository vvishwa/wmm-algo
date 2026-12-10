import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { GeocodeError, resolveAddress } from "../lib/geocode";
import { runFieldQuery } from "../lib/query";

describe("geocoding", () => {
  it("uses the sample point and does not call Google when the key is unset", async () => {
    let called = false;
    const place = await resolveAddress("10 Downing Street, London", {
      apiKey: "",
      fetchImpl: async () => {
        called = true;
        throw new Error("should not be called");
      },
    });
    assert.equal(called, false);
    assert.equal(place.sample, true);
    assert.equal(place.formattedAddress, "Space Needle, Seattle, Washington");
  });

  it("sends the address to maps.googleapis.com and reads the first result", async () => {
    let requested = "";
    const place = await resolveAddress("Pike Place Market", {
      apiKey: "test-key",
      fetchImpl: async (input) => {
        requested = String(input);
        return new Response(
          JSON.stringify({
            status: "OK",
            results: [
              {
                formatted_address: "Pike Place, Seattle, WA 98101, USA",
                geometry: { location: { lat: 47.6097, lng: -122.3422 } },
              },
            ],
          }),
        );
      },
    });
    const url = new URL(requested);
    assert.equal(url.origin, "https://maps.googleapis.com");
    assert.equal(url.pathname, "/maps/api/geocode/json");
    assert.equal(url.searchParams.get("address"), "Pike Place Market");
    assert.equal(url.searchParams.get("key"), "test-key");
    assert.equal(place.sample, false);
    assert.equal(place.latitude, 47.6097);
    assert.equal(place.longitude, -122.3422);
  });

  it("does not pass Google's error text through", async () => {
    await assert.rejects(
      () =>
        resolveAddress("nowhere", {
          apiKey: "test-key",
          fetchImpl: async () =>
            new Response(
              JSON.stringify({
                status: "ZERO_RESULTS",
                error_message: "key=test-key rejected",
              }),
            ),
        }),
      (error: unknown) => {
        assert.ok(error instanceof GeocodeError);
        assert.equal(error.message, "Google could not find that address.");
        assert.equal(error.message.includes("test-key"), false);
        return true;
      },
    );
  });

  it("rejects an address longer than 200 characters before any request", async () => {
    let called = false;
    await assert.rejects(
      () =>
        resolveAddress("a".repeat(201), {
          apiKey: "test-key",
          fetchImpl: async () => {
            called = true;
            throw new Error("should not be called");
          },
        }),
      GeocodeError,
    );
    assert.equal(called, false);
  });
});

describe("field query", () => {
  it("reruns a stored point without calling Google", async () => {
    let called = false;
    const result = await runFieldQuery(
      {
        rerun: true,
        latitude: 47.6205,
        longitude: -122.3493,
        address: "Space Needle, Seattle, Washington",
        date: "2013-04-01",
        altitudeM: 0,
        model: "wmm2010",
      },
      {
        apiKey: "test-key",
        fetchImpl: async () => {
          called = true;
          throw new Error("should not be called");
        },
      },
    );
    assert.equal(called, false);
    assert.equal(result.model.id, "wmm2010");
    assert.equal(result.place.sample, false);
    assert.ok(Math.abs(result.field.declination - 16.4) < 0.5);
  });

  it("falls back to the sample point when the key is unset", async () => {
    const result = await runFieldQuery(
      { address: "10 Downing Street", date: "2026-06-01", model: "auto" },
      { apiKey: "" },
    );
    assert.equal(result.place.sample, true);
    assert.equal(result.model.id, "wmm2025");
    assert.equal(result.model.automatic, true);
  });

  it("reports the WMM life when the chosen file does not cover the date", async () => {
    await assert.rejects(
      () =>
        runFieldQuery(
          {
            rerun: true,
            latitude: 40,
            longitude: -100,
            date: "2017-06-01",
            model: "wmm2010",
          },
          { apiKey: "" },
        ),
      (error: unknown) => {
        assert.equal(
          error instanceof Error ? error.message : "",
          "WMM-2010 covers 2010.0 through 2015.0.",
        );
        return true;
      },
    );
  });
});
