import {
  MODEL_SPECS,
  isModelId,
  parseWhen,
  resolveModelId,
  type ConcreteModelId,
  type ModelId,
} from "./catalog";
import { fieldAt } from "./models";
import type { FieldElements, Zone } from "./field";

export class QueryError extends Error {
  readonly status: number;

  constructor(message: string, status = 400) {
    super(message);
    this.name = "QueryError";
    this.status = status;
  }
}

export type FieldQueryInput = {
  latitude?: unknown;
  longitude?: unknown;
  date?: unknown;
  altitudeM?: unknown;
  model?: unknown;
};

export type FieldQueryResult = {
  place: {
    latitude: number;
    longitude: number;
  };
  decimalYear: number;
  altitudeM: number;
  model: {
    id: ConcreteModelId;
    name: string;
    start: number;
    end: number;
    automatic: boolean;
  };
  field: FieldElements;
  zoneNote: string | null;
};

const ALTITUDE_MIN_M = -1000;
const ALTITUDE_MAX_M = 850_000;

function zoneNote(zone: Zone): string | null {
  if (zone === "blackout") {
    return "Horizontal intensity is under 2,000 nT. A compass is not reliable here.";
  }
  if (zone === "caution") {
    return "Horizontal intensity is under 6,000 nT. Compass direction is uncertain here.";
  }
  return null;
}

function finite(value: unknown): number | undefined {
  return typeof value === "number" && Number.isFinite(value) ? value : undefined;
}

/** Field at a latitude and longitude that came from the device. */
export function runFieldQuery(input: FieldQueryInput): FieldQueryResult {
  if (typeof input.date !== "string" || !input.date.trim()) {
    throw new QueryError("Choose a date.");
  }
  let decimalYear: number;
  try {
    decimalYear = parseWhen(input.date);
  } catch (error) {
    throw new QueryError(error instanceof Error ? error.message : "Use a calendar date.");
  }

  const requested: ModelId =
    input.model === undefined || input.model === ""
      ? "auto"
      : typeof input.model === "string" && isModelId(input.model)
        ? input.model
        : (() => {
            throw new QueryError("Choose a model from the list.");
          })();

  let modelId: ConcreteModelId;
  try {
    modelId = resolveModelId(requested, decimalYear);
  } catch (error) {
    throw new QueryError(error instanceof Error ? error.message : "That date is outside every model.");
  }

  const latitude = finite(input.latitude);
  const longitude = finite(input.longitude);
  if (latitude === undefined || longitude === undefined) {
    throw new QueryError("A location from this device is required.");
  }
  if (latitude < -90 || latitude > 90 || longitude < -180 || longitude > 180) {
    throw new QueryError("The location is outside the Earth.");
  }

  let altitudeM = 0;
  if (input.altitudeM !== undefined && input.altitudeM !== "") {
    const altitude = finite(input.altitudeM);
    if (altitude === undefined) throw new QueryError("Altitude must be a number of metres.");
    if (altitude < ALTITUDE_MIN_M || altitude > ALTITUDE_MAX_M) {
      throw new QueryError("Altitude must be between −1,000 m and 850,000 m.");
    }
    altitudeM = altitude;
  }

  const spec = MODEL_SPECS[modelId];
  const field = fieldAt(modelId, latitude, longitude, altitudeM, decimalYear);

  return {
    place: { latitude, longitude },
    decimalYear,
    altitudeM,
    model: {
      id: modelId,
      name: spec.name,
      start: spec.start,
      end: spec.end,
      automatic: requested === "auto",
    },
    field,
    zoneNote: zoneNote(field.zone),
  };
}
