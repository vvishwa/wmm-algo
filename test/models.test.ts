import assert from "node:assert/strict";
import { describe, it } from "node:test";

import {
  ModelCoverageError,
  ModelWindowError,
  decimalYearFromDate,
  modelForDate,
  resolveModelId,
} from "../lib/catalog";
import { fieldAt } from "../lib/models";

describe("model selection", () => {
  it("follows each window, with the newer WMM at a shared endpoint", () => {
    assert.equal(modelForDate(1900), "igrf14");
    assert.equal(modelForDate(2009.9), "igrf14");
    assert.equal(modelForDate(2010), "wmm2010");
    assert.equal(modelForDate(2014.9), "wmm2010");
    assert.equal(modelForDate(2015), "wmm2015v2");
    assert.equal(modelForDate(2017), "wmm2015v2");
    assert.equal(modelForDate(2020), "wmm2020");
    assert.equal(modelForDate(2022.5), "wmm2020");
    assert.equal(modelForDate(2025), "wmm2025");
    assert.equal(modelForDate(2026.4), "wmm2025");
    assert.equal(modelForDate(2030), "wmm2025");
  });

  it("rejects a date outside 1900.0 through 2030.0", () => {
    assert.throws(() => modelForDate(1899.9), ModelCoverageError);
    assert.throws(() => modelForDate(2030.1), ModelCoverageError);
  });

  it("names the life of a WMM file used outside that life", () => {
    assert.throws(
      () => resolveModelId("wmm2010", 2017),
      (error: unknown) => {
        assert.ok(error instanceof ModelWindowError);
        assert.equal(error.message, "WMM-2010 covers 2010.0 through 2015.0.");
        return true;
      },
    );
  });

  it("lets a 2017 date load WMM-2015 and the revised WMM-2015v2", () => {
    const original = fieldAt("wmm2015", 40, -100, 0, 2017.5);
    const revised = fieldAt("wmm2015v2", 40, -100, 0, 2017.5);
    assert.ok(Math.abs(revised.declination - original.declination) > 0.01);
  });

  it("turns a calendar date into the WMM decimal year", () => {
    assert.equal(decimalYearFromDate("2025-01-01"), 2025);
    assert.ok(Math.abs(decimalYearFromDate("2024-07-01") - (2024 + 182 / 366)) < 1e-12);
  });
});
