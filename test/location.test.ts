import assert from "node:assert/strict";
import { describe, it } from "node:test";

import { QueryError, runFieldQuery } from "../lib/query";

describe("device location query", () => {
  it("computes the field from a latitude and longitude", () => {
    const result = runFieldQuery({
      latitude: 47.6205,
      longitude: -122.3493,
      date: "2013-04-01",
      altitudeM: 0,
      model: "wmm2010",
    });
    assert.equal(result.model.id, "wmm2010");
    assert.equal(result.place.latitude, 47.6205);
    assert.ok(Math.abs(result.field.declination - 16.4) < 0.5);
  });

  it("uses today's window when the model is left on auto", () => {
    const result = runFieldQuery({
      latitude: 47.62,
      longitude: -122.35,
      date: "2026-06-01",
      model: "auto",
    });
    assert.equal(result.model.id, "wmm2025");
    assert.equal(result.model.automatic, true);
  });

  it("refuses a point that is not a coordinate", () => {
    assert.throws(
      () => runFieldQuery({ date: "2026-06-01", model: "auto" }),
      (error: unknown) => {
        assert.ok(error instanceof QueryError);
        assert.equal(error.message, "A location from this device is required.");
        return true;
      },
    );
  });

  it("reports the WMM life when the chosen file does not cover the date", () => {
    assert.throws(
      () =>
        runFieldQuery({
          latitude: 40,
          longitude: -100,
          date: "2017-06-01",
          model: "wmm2010",
        }),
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
