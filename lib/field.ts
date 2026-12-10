/**
 * World Magnetic Model and IGRF point evaluation.
 *
 * The spherical-harmonic sum follows NOAA's Geomagnetism Library (public
 * domain): Schmidt semi-normalised coefficients, WGS 84, reference radius
 * 6371.2 km. Secular variation is the same sum with the time derivatives of
 * the Gauss coefficients, then rotated into north, east and down.
 */

export type Zone = "none" | "caution" | "blackout";

export type FieldElements = {
  declination: number;
  inclination: number;
  horizontal: number;
  north: number;
  east: number;
  down: number;
  total: number;
  declinationRate: number;
  inclinationRate: number;
  horizontalRate: number;
  northRate: number;
  eastRate: number;
  downRate: number;
  totalRate: number;
  zone: Zone;
};

export type SphericalModel = {
  /** Highest degree present in the coefficient file. */
  maxDegree: number;
  /** Epochs in decimal years, strictly increasing. */
  epochs: number[];
  /** Schmidt g[n][m] at each epoch. g[epoch][n][m]. */
  g: number[][][];
  /** Schmidt h[n][m] at each epoch. h is 0 when m is 0. */
  h: number[][][];
  /**
   * Secular variation for a single-epoch model (WMM), nT/year.
   * Omitted for IGRF, where the rate is the slope between epochs.
   */
  dg?: number[][];
  dh?: number[][];
};

const A_KM = 6378.137;
const B_KM = 6356.7523142;
const RE_KM = 6371.2;
const A2 = A_KM * A_KM;
const B2 = B_KM * B_KM;
const C2 = A2 - B2;
const A4 = A2 * A2;
const B4 = B2 * B2;
const C4 = A4 - B4;
const RAD_TO_DEG = 180 / Math.PI;
const DEG_TO_RAD = Math.PI / 180;

type Prepared = {
  maxDegree: number;
  /** Unnormalized g at c[m][n], unnormalized h at c[n][m-1], NOAA's layout. */
  c: number[][];
  cd: number[][];
  k: number[][];
};

function zeros(size: number): number[][] {
  return Array.from({ length: size }, () => Array<number>(size).fill(0));
}

/** Schmidt coefficients for one epoch, plus their time derivatives. */
function prepare(
  maxDegree: number,
  g: number[][],
  h: number[][],
  dg: number[][],
  dh: number[][],
): Prepared {
  const size = maxDegree + 1;
  const c = zeros(size);
  const cd = zeros(size);
  const snorm = zeros(size);
  const k = zeros(size);

  for (let n = 1; n <= maxDegree; n++) {
    for (let m = 0; m <= n; m++) {
      c[m][n] = g[n]?.[m] ?? 0;
      cd[m][n] = dg[n]?.[m] ?? 0;
      if (m !== 0) {
        c[n][m - 1] = h[n]?.[m] ?? 0;
        cd[n][m - 1] = dh[n]?.[m] ?? 0;
      }
    }
  }

  snorm[0][0] = 1;
  for (let n = 1; n <= maxDegree; n++) {
    snorm[0][n] = (snorm[0][n - 1] * (2 * n - 1)) / n;
    let j = 2;
    for (let m = 0; m <= n; m++) {
      k[m][n] = ((n - 1) * (n - 1) - m * m) / ((2 * n - 1) * (2 * n - 3));
      if (m > 0) {
        const flnmj = ((n - m + 1) * j) / (n + m);
        snorm[m][n] = snorm[m - 1][n] * Math.sqrt(flnmj);
        j = 1;
        c[n][m - 1] = snorm[m][n] * c[n][m - 1];
        cd[n][m - 1] = snorm[m][n] * cd[n][m - 1];
      }
      c[m][n] = snorm[m][n] * c[m][n];
      cd[m][n] = snorm[m][n] * cd[m][n];
    }
  }
  k[1][1] = 0;

  return { maxDegree, c, cd, k };
}

function blank(size: number): number[][] {
  return Array.from({ length: size }, () => Array<number>(size).fill(0));
}

function evaluatePrepared(
  prepared: Prepared,
  latitudeDeg: number,
  longitudeDeg: number,
  altitudeKm: number,
  dtYears: number,
): FieldElements {
  const { maxDegree, c, cd, k } = prepared;
  const size = maxDegree + 1;
  const p = blank(size);
  const dp = blank(size);
  const sp = Array<number>(size).fill(0);
  const cp = Array<number>(size).fill(0);
  const pp = Array<number>(size).fill(0);
  p[0][0] = 1;
  sp[0] = 0;
  cp[0] = 1;
  pp[0] = 1;

  const rlat = latitudeDeg * DEG_TO_RAD;
  const rlon = longitudeDeg * DEG_TO_RAD;
  const srlon = Math.sin(rlon);
  const crlon = Math.cos(rlon);
  const srlat = Math.sin(rlat);
  const crlat = Math.cos(rlat);
  const srlat2 = srlat * srlat;
  const crlat2 = crlat * crlat;
  const alt = altitudeKm;

  const q = Math.sqrt(A2 - C2 * srlat2);
  const q1 = alt * q;
  const q2 = ((q1 + A2) / (q1 + B2)) ** 2;
  const ct = srlat / Math.sqrt(q2 * crlat2 + srlat2);
  const st = Math.sqrt(Math.max(0, 1 - ct * ct));
  const r2 = alt * alt + 2 * q1 + (A4 - C4 * srlat2) / (q * q);
  const r = Math.sqrt(r2);
  const d = Math.sqrt(A2 * crlat2 + B2 * srlat2);
  const ca = (alt + d) / r;
  const sa = (C2 * crlat * srlat) / (r * d);

  sp[1] = srlon;
  cp[1] = crlon;
  for (let m = 2; m <= maxDegree; m++) {
    sp[m] = sp[1] * cp[m - 1] + cp[1] * sp[m - 1];
    cp[m] = cp[1] * cp[m - 1] - sp[1] * sp[m - 1];
  }

  const aor = RE_KM / r;
  let ar = aor * aor;
  let br = 0;
  let bt = 0;
  let bp = 0;
  let bpp = 0;
  let brDot = 0;
  let btDot = 0;
  let bpDot = 0;
  let bppDot = 0;

  for (let n = 1; n <= maxDegree; n++) {
    ar *= aor;
    for (let m = 0; m <= n; m++) {
      if (n === m) {
        p[m][n] = st * p[m - 1][n - 1];
        dp[m][n] = st * dp[m - 1][n - 1] + ct * p[m - 1][n - 1];
      } else if (n === 1 && m === 0) {
        p[m][n] = ct * p[m][n - 1];
        dp[m][n] = ct * dp[m][n - 1] - st * p[m][n - 1];
      } else if (n > 1 && n !== m) {
        if (m > n - 2) {
          p[m][n - 2] = 0;
          dp[m][n - 2] = 0;
        }
        p[m][n] = ct * p[m][n - 1] - k[m][n] * p[m][n - 2];
        dp[m][n] =
          ct * dp[m][n - 1] - st * p[m][n - 1] - k[m][n] * dp[m][n - 2];
      }

      const gNow = c[m][n] + dtYears * cd[m][n];
      const hNow = m === 0 ? 0 : c[n][m - 1] + dtYears * cd[n][m - 1];
      const gRate = cd[m][n];
      const hRate = m === 0 ? 0 : cd[n][m - 1];

      const temp1 = m === 0 ? gNow * cp[m] : gNow * cp[m] + hNow * sp[m];
      const temp2 = m === 0 ? gNow * sp[m] : gNow * sp[m] - hNow * cp[m];
      const temp1Rate = m === 0 ? gRate * cp[m] : gRate * cp[m] + hRate * sp[m];
      const temp2Rate = m === 0 ? gRate * sp[m] : gRate * sp[m] - hRate * cp[m];

      const par = ar * p[m][n];
      bt -= ar * temp1 * dp[m][n];
      bp += m * temp2 * par;
      br += (n + 1) * temp1 * par;
      btDot -= ar * temp1Rate * dp[m][n];
      bpDot += m * temp2Rate * par;
      brDot += (n + 1) * temp1Rate * par;

      if (st === 0 && m === 1) {
        if (n === 1) pp[n] = pp[n - 1];
        else pp[n] = ct * pp[n - 1] - k[m][n] * pp[n - 2];
        const parp = ar * pp[n];
        bpp += m * temp2 * parp;
        bppDot += m * temp2Rate * parp;
      }
    }
  }

  if (st === 0) {
    bp = bpp;
    bpDot = bppDot;
  } else {
    bp /= st;
    bpDot /= st;
  }

  const north = -bt * ca - br * sa;
  const east = bp;
  const down = bt * sa - br * ca;
  const northRate = -btDot * ca - brDot * sa;
  const eastRate = bpDot;
  const downRate = btDot * sa - brDot * ca;

  const horizontalSquared = north * north + east * east;
  const horizontal = Math.sqrt(horizontalSquared);
  const total = Math.sqrt(horizontalSquared + down * down);
  const declination = Math.atan2(east, north) * RAD_TO_DEG;
  const inclination = Math.atan2(down, horizontal) * RAD_TO_DEG;

  let horizontalRate = 0;
  let totalRate = 0;
  let declinationRate = 0;
  let inclinationRate = 0;
  if (horizontal > 0 && total > 0) {
    const planarRate = north * northRate + east * eastRate;
    horizontalRate = planarRate / horizontal;
    totalRate = (planarRate + down * downRate) / total;
    declinationRate =
      ((north * eastRate - east * northRate) / horizontalSquared) * RAD_TO_DEG;
    inclinationRate =
      ((horizontal * downRate - down * horizontalRate) / (total * total)) *
      RAD_TO_DEG;
  }

  const zone: Zone =
    horizontal < 2000 ? "blackout" : horizontal < 6000 ? "caution" : "none";

  return {
    declination,
    inclination,
    horizontal,
    north,
    east,
    down,
    total,
    declinationRate,
    inclinationRate,
    horizontalRate,
    northRate,
    eastRate,
    downRate,
    totalRate,
    zone,
  };
}

function sliceAt(table: number[][][], epochIndex: number): number[][] {
  return table[epochIndex];
}

function rateTable(
  model: SphericalModel,
  epochIndex: number,
  span: number,
  which: "g" | "h",
): number[][] {
  const explicit = which === "g" ? model.dg : model.dh;
  if (explicit) return explicit;
  const from = which === "g" ? model.g : model.h;
  const size = model.maxDegree + 1;
  const out = zeros(size);
  for (let n = 1; n <= model.maxDegree; n++) {
    for (let m = 0; m <= n; m++) {
      const a = from[epochIndex]?.[n]?.[m] ?? 0;
      const b = from[epochIndex + 1]?.[n]?.[m] ?? 0;
      out[n][m] = (b - a) / span;
    }
  }
  return out;
}

/**
 * Main field and annual change at a WGS 84 point.
 * `altitudeM` is height above the ellipsoid, in metres.
 * `decimalYear` must fall inside the model's epochs (the caller checks the
 * published life span).
 */
export function evaluateModel(
  model: SphericalModel,
  latitudeDeg: number,
  longitudeDeg: number,
  altitudeM: number,
  decimalYear: number,
): FieldElements {
  const altitudeKm = altitudeM / 1000;
  const epochs = model.epochs;
  let epochIndex = 0;
  if (epochs.length === 1) {
    epochIndex = 0;
  } else if (decimalYear >= epochs[epochs.length - 1]) {
    epochIndex = epochs.length - 2;
  } else {
    while (
      epochIndex + 1 < epochs.length - 1 &&
      decimalYear >= epochs[epochIndex + 1]
    ) {
      epochIndex++;
    }
  }
  const epoch = epochs[epochIndex];
  const span =
    epochs.length === 1 ? 1 : epochs[epochIndex + 1] - epochs[epochIndex];
  const prepared = prepare(
    model.maxDegree,
    sliceAt(model.g, epochIndex),
    sliceAt(model.h, epochIndex),
    rateTable(model, epochIndex, span, "g"),
    rateTable(model, epochIndex, span, "h"),
  );
  return evaluatePrepared(
    prepared,
    latitudeDeg,
    longitudeDeg,
    altitudeKm,
    decimalYear - epoch,
  );
}
