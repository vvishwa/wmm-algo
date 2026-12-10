import { readFileSync } from "node:fs";
import path from "node:path";

import { MODEL_SPECS, type ConcreteModelId } from "./catalog";
import { parseIgrfShc, parseWmmCof } from "./coefficients";
import { evaluateModel, type FieldElements, type SphericalModel } from "./field";

const loaded = new Map<ConcreteModelId, SphericalModel>();

export function loadSphericalModel(id: ConcreteModelId): SphericalModel {
  const cached = loaded.get(id);
  if (cached) return cached;
  const spec = MODEL_SPECS[id];
  const text = readFileSync(path.join(process.cwd(), spec.file), "utf8");
  const model = spec.kind === "wmm" ? parseWmmCof(text) : parseIgrfShc(text);
  loaded.set(id, model);
  return model;
}

export function fieldAt(
  id: ConcreteModelId,
  latitude: number,
  longitude: number,
  altitudeM: number,
  decimalYear: number,
): FieldElements {
  return evaluateModel(loadSphericalModel(id), latitude, longitude, altitudeM, decimalYear);
}
