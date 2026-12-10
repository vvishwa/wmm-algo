import { readFileSync } from "node:fs";
import path from "node:path";

import { type SphericalModel } from "./field";

function tokens(line: string): string[] {
  const trimmed = line.trim();
  return trimmed === "" ? [] : trimmed.split(/\s+/);
}

function square(size: number): number[][] {
  return Array.from({ length: size }, () => Array<number>(size).fill(0));
}

/** Read a WMM .COF file. The life span is the epoch through epoch + 5 years. */
export function parseWmmCof(text: string): SphericalModel {
  const lines = text.split(/\r?\n/);
  let index = 0;
  while (index < lines.length && lines[index].trim() === "") index++;
  const header = tokens(lines[index] ?? "");
  if (header.length < 2) {
    throw new Error("WMM coefficient file is missing its header.");
  }
  const epoch = Number(header[0]);
  if (!Number.isFinite(epoch)) {
    throw new Error("WMM coefficient file has no epoch.");
  }

  let maxDegree = 0;
  const rows: Array<[number, number, number, number, number, number]> = [];
  for (index++; index < lines.length; index++) {
    const fields = tokens(lines[index]);
    if (fields.length === 0) continue;
    if (fields.length === 1 && /^9{10,}$/.test(fields[0])) break;
    if (fields.length !== 6) {
      throw new Error(`WMM coefficient line ${index + 1} is not n m g h ġ ḣ.`);
    }
    const degree = Number(fields[0]);
    const order = Number(fields[1]);
    maxDegree = Math.max(maxDegree, degree);
    rows.push([
      degree,
      order,
      Number(fields[2]),
      Number(fields[3]),
      Number(fields[4]),
      Number(fields[5]),
    ]);
  }

  const size = maxDegree + 1;
  const g = square(size);
  const h = square(size);
  const dg = square(size);
  const dh = square(size);
  for (const [degree, order, gv, hv, dgv, dhv] of rows) {
    g[degree][order] = gv;
    h[degree][order] = hv;
    dg[degree][order] = dgv;
    dh[degree][order] = dhv;
  }

  return {
    maxDegree,
    epochs: [epoch],
    g: [g],
    h: [h],
    dg,
    dh,
  };
}

/** Read an IGRF SHC file (piecewise linear, one column per epoch). */
export function parseIgrfShc(text: string): SphericalModel {
  const lines = text.split(/\r?\n/);
  const values: string[] = [];
  let header: string[] | undefined;
  for (const line of lines) {
    const content = line.trim();
    if (content === "" || content.startsWith("#")) continue;
    const fields = tokens(content);
    if (!header) {
      header = fields;
      continue;
    }
    values.push(...fields);
  }
  if (!header || header.length < 5) {
    throw new Error("IGRF SHC file is missing its header.");
  }
  const minDegree = Number(header[0]);
  const maxDegree = Number(header[1]);
  const epochCount = Number(header[2]);
  const splineOrder = Number(header[3]);
  if (minDegree !== 1 || !(maxDegree >= 1) || !(epochCount >= 2)) {
    throw new Error("IGRF SHC header degrees or epoch count are unusable.");
  }
  if (splineOrder !== 2) {
    throw new Error("Only piecewise-linear IGRF SHC files are supported.");
  }
  if (values.length < epochCount) {
    throw new Error("IGRF SHC file is missing its epoch line.");
  }
  const epochs = values.slice(0, epochCount).map(Number);
  const rest = values.slice(epochCount);
  const rowLength = 2 + epochCount;
  if (rest.length % rowLength !== 0) {
    throw new Error("IGRF SHC coefficients do not fill complete rows.");
  }

  const size = maxDegree + 1;
  const g = Array.from({ length: epochCount }, () => square(size));
  const h = Array.from({ length: epochCount }, () => square(size));
  for (let start = 0; start < rest.length; start += rowLength) {
    const degree = Number(rest[start]);
    const signedOrder = Number(rest[start + 1]);
    const order = Math.abs(signedOrder);
    const sine = signedOrder < 0;
    for (let epoch = 0; epoch < epochCount; epoch++) {
      const value = Number(rest[start + 2 + epoch]);
      if (sine) h[epoch][degree][order] = value;
      else g[epoch][degree][order] = value;
    }
  }

  return { maxDegree, epochs, g, h };
}

export function readText(relativePath: string): string {
  return readFileSync(path.join(process.cwd(), relativePath), "utf8");
}
