export const MODEL_IDS = [
  "auto",
  "wmm2025",
  "wmm2020",
  "wmm2015v2",
  "wmm2015",
  "wmm2010",
  "igrf14",
] as const;

export type ModelId = (typeof MODEL_IDS)[number];
export type ConcreteModelId = Exclude<ModelId, "auto">;

export type ModelSpec = {
  id: ConcreteModelId;
  name: string;
  /** First decimal year the file is valid for, inclusive. */
  start: number;
  /** Last decimal year the file is valid for, inclusive. */
  end: number;
  file: string;
  kind: "wmm" | "igrf";
};

export const MODEL_SPECS: Record<ConcreteModelId, ModelSpec> = {
  wmm2025: {
    id: "wmm2025",
    name: "WMM-2025",
    start: 2025,
    end: 2030,
    file: "data/wmm/WMM_2025.COF",
    kind: "wmm",
  },
  wmm2020: {
    id: "wmm2020",
    name: "WMM-2020",
    start: 2020,
    end: 2025,
    file: "data/wmm/WMM_2020.COF",
    kind: "wmm",
  },
  wmm2015v2: {
    id: "wmm2015v2",
    name: "WMM-2015v2",
    start: 2015,
    end: 2020,
    file: "data/wmm/WMM_2015v2.COF",
    kind: "wmm",
  },
  wmm2015: {
    id: "wmm2015",
    name: "WMM-2015",
    start: 2015,
    end: 2020,
    file: "data/wmm/WMM_2015.COF",
    kind: "wmm",
  },
  wmm2010: {
    id: "wmm2010",
    name: "WMM-2010",
    start: 2010,
    end: 2015,
    file: "data/wmm/WMM_2010.COF",
    kind: "wmm",
  },
  igrf14: {
    id: "igrf14",
    name: "IGRF-14",
    start: 1900,
    end: 2030,
    file: "data/igrf/IGRF14.shc",
    kind: "igrf",
  },
};

export const MODEL_CHOICES: Array<{ id: ModelId; label: string }> = [
  { id: "auto", label: "Auto — WMM in its window, IGRF before 2010" },
  { id: "wmm2025", label: "WMM-2025 (2025.0–2030.0)" },
  { id: "wmm2020", label: "WMM-2020 (2020.0–2025.0)" },
  { id: "wmm2015v2", label: "WMM-2015v2 (2015.0–2020.0)" },
  { id: "wmm2015", label: "WMM-2015 (2015.0–2020.0)" },
  { id: "wmm2010", label: "WMM-2010 (2010.0–2015.0)" },
  { id: "igrf14", label: "IGRF-14 (1900.0–2030.0)" },
];

export class ModelWindowError extends Error {
  readonly start: number;
  readonly end: number;

  constructor(name: string, start: number, end: number) {
    super(`${name} covers ${start.toFixed(1)} through ${end.toFixed(1)}.`);
    this.name = "ModelWindowError";
    this.start = start;
    this.end = end;
  }
}

export class ModelCoverageError extends Error {
  constructor() {
    super("Dates run from 1900.0 through 2030.0.");
    this.name = "ModelCoverageError";
  }
}

export function isModelId(value: string): value is ModelId {
  return (MODEL_IDS as readonly string[]).includes(value);
}

/**
 * Pick the model for a date. A shared endpoint belongs to the newer WMM,
 * and 2030.0 still belongs to WMM-2025. Years before 2010 use IGRF-14.
 */
export function modelForDate(decimalYear: number): ConcreteModelId {
  if (decimalYear >= 2025 && decimalYear <= 2030) return "wmm2025";
  if (decimalYear >= 2020 && decimalYear < 2025) return "wmm2020";
  if (decimalYear >= 2015 && decimalYear < 2020) return "wmm2015v2";
  if (decimalYear >= 2010 && decimalYear < 2015) return "wmm2010";
  if (decimalYear >= 1900 && decimalYear < 2010) return "igrf14";
  throw new ModelCoverageError();
}

/** A named file may be evaluated only inside its own life span. */
export function assertModelCovers(id: ConcreteModelId, decimalYear: number): void {
  const spec = MODEL_SPECS[id];
  if (decimalYear < spec.start || decimalYear > spec.end) {
    throw new ModelWindowError(spec.name, spec.start, spec.end);
  }
}

export function resolveModelId(requested: ModelId, decimalYear: number): ConcreteModelId {
  if (requested === "auto") return modelForDate(decimalYear);
  assertModelCovers(requested, decimalYear);
  return requested;
}

function isLeap(year: number): boolean {
  return (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
}

/** WMM decimal year: year + (day of year − 1) / days in that year, UTC. */
export function decimalYearFromDate(isoDate: string): number {
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(isoDate);
  if (!match) throw new Error("Use a calendar date.");
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const utc = Date.UTC(year, month - 1, day);
  const check = new Date(utc);
  if (
    check.getUTCFullYear() !== year ||
    check.getUTCMonth() !== month - 1 ||
    check.getUTCDate() !== day
  ) {
    throw new Error("That date does not exist.");
  }
  const dayIndex = (utc - Date.UTC(year, 0, 1)) / 86_400_000;
  const days = isLeap(year) ? 366 : 365;
  return year + dayIndex / days;
}

export function parseWhen(value: string): number {
  const trimmed = value.trim();
  if (/^\d{4}-\d{2}-\d{2}$/.test(trimmed)) return decimalYearFromDate(trimmed);
  if (/^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(trimmed)) {
    const year = Number(trimmed);
    if (!Number.isFinite(year)) throw new Error("Use a calendar date.");
    return year;
  }
  throw new Error("Use a calendar date.");
}
