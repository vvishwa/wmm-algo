import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { describe, it } from "node:test";

import { fieldAt } from "../lib/models";

describe("published test points", () => {
  it("matches every WMM2025 test value within the printed precision", () => {
    const text = readFileSync("test/fixtures/WMM2025_TEST_VALUES.txt", "utf8");
    let rows = 0;
    for (const line of text.split("\n")) {
      if (!line.trim() || line.startsWith("#")) continue;
      const [year, altKm, lat, lon, declination, inclination, , north] = line
        .trim()
        .split(/\s+/)
        .map(Number);
      const field = fieldAt("wmm2025", lat, lon, altKm * 1000, year);
      assert.ok(Math.abs(field.declination - declination) < 0.01, `declination ${lat},${lon}`);
      assert.ok(Math.abs(field.inclination - inclination) < 0.01, `inclination ${lat},${lon}`);
      assert.ok(Math.abs(field.north - north) < 0.01, `north ${lat},${lon}`);
      rows++;
    }
    assert.equal(rows, 100);
  });

  it("matches the WMM2010 test point at 80°N, 0°E", () => {
    const field = fieldAt("wmm2010", 80, 0, 0, 2010);
    assert.ok(Math.abs(field.declination - -6.13) < 0.02);
    assert.ok(Math.abs(field.inclination - 82.98) < 0.02);
    assert.ok(Math.abs(field.horizontal - 6687.8) < 0.2);
  });

  it("matches ppigrf at Seattle on 1 January 1950", () => {
    const field = fieldAt("igrf14", 47.62, -122.35, 0, 1950);
    assert.ok(Math.abs(field.north - 17604.80874) < 0.01);
    assert.ok(Math.abs(field.east - 7352.748961) < 0.01);
    assert.ok(Math.abs(field.down - 53672.66215) < 0.01);
    assert.equal(field.zone, "none");
  });
});
