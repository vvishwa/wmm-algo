export type Place = {
  latitude: number;
  longitude: number;
  formattedAddress: string;
  sample: boolean;
};

export const SAMPLE_PLACE: Place = {
  latitude: 47.6205,
  longitude: -122.3493,
  formattedAddress: "Space Needle, Seattle, Washington",
  sample: true,
};

const ADDRESS_LIMIT = 200;
const GEOCODE_URL = "https://maps.googleapis.com/maps/api/geocode/json";

export class GeocodeError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "GeocodeError";
  }
}

type GeocodeOptions = {
  fetchImpl?: typeof fetch;
  /** Pass "" to force the sample point. Defaults to GOOGLE_MAPS_API_KEY. */
  apiKey?: string;
};

/**
 * Turn an address into a latitude and longitude.
 * With no API key, returns the labeled sample point and does not call Google.
 */
export async function resolveAddress(address: string, options: GeocodeOptions = {}): Promise<Place> {
  const trimmed = address.trim();
  if (!trimmed) throw new GeocodeError("Enter an address.");
  if (trimmed.length > ADDRESS_LIMIT) {
    throw new GeocodeError("Enter an address of 200 characters or fewer.");
  }

  const key = (options.apiKey ?? process.env.GOOGLE_MAPS_API_KEY)?.trim() ?? "";
  if (!key) return { ...SAMPLE_PLACE };

  const url = new URL(GEOCODE_URL);
  url.searchParams.set("address", trimmed);
  url.searchParams.set("key", key);

  const fetchImpl = options.fetchImpl ?? fetch;
  let response: Response;
  try {
    response = await fetchImpl(url);
  } catch {
    throw new GeocodeError("Geocoding is unavailable right now.");
  }
  if (!response.ok) throw new GeocodeError("Geocoding is unavailable right now.");

  let body: {
    status?: string;
    results?: Array<{
      formatted_address?: string;
      geometry?: { location?: { lat?: number; lng?: number } };
    }>;
  };
  try {
    body = (await response.json()) as typeof body;
  } catch {
    throw new GeocodeError("Geocoding is unavailable right now.");
  }

  if (body.status === "ZERO_RESULTS") {
    throw new GeocodeError("Google could not find that address.");
  }
  const result = body.status === "OK" ? body.results?.[0] : undefined;
  const latitude = result?.geometry?.location?.lat;
  const longitude = result?.geometry?.location?.lng;
  if (typeof latitude !== "number" || typeof longitude !== "number") {
    throw new GeocodeError("Google could not resolve that address.");
  }

  return {
    latitude,
    longitude,
    formattedAddress:
      typeof result?.formatted_address === "string" && result.formatted_address.trim()
        ? result.formatted_address
        : trimmed,
    sample: false,
  };
}
