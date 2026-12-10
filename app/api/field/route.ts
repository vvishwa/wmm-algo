import { QueryError, runFieldQuery, type FieldQueryInput } from "../../../lib/query";

export const dynamic = "force-dynamic";

const hits: number[] = [];
const WINDOW_MS = 60_000;
const LIMIT = 30;

function allowGeocode(): boolean {
  const now = Date.now();
  while (hits.length > 0 && now - hits[0] > WINDOW_MS) hits.shift();
  if (hits.length >= LIMIT) return false;
  hits.push(now);
  return true;
}

export async function POST(request: Request): Promise<Response> {
  let body: FieldQueryInput;
  try {
    body = (await request.json()) as FieldQueryInput;
  } catch {
    return Response.json({ error: "Send a JSON body." }, { status: 400 });
  }

  if (body?.rerun !== true && !allowGeocode()) {
    return Response.json(
      { error: "Too many lookups. Wait a minute and try again." },
      { status: 429 },
    );
  }

  try {
    const result = await runFieldQuery(body);
    return Response.json(result, { headers: { "Cache-Control": "no-store" } });
  } catch (error) {
    if (error instanceof QueryError) {
      return Response.json({ error: error.message }, { status: error.status });
    }
    console.error("Field query failed");
    return Response.json({ error: "The field could not be calculated." }, { status: 500 });
  }
}
