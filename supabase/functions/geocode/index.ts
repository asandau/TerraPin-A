// Suggests points for a name. Public Nominatim, one request a second,
// cached by the query. The phone never calls Nominatim itself.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const userAgent = "TerraPin/1.0 (personal place organizer)";

Deno.serve(async (request) => {
  const body = request.method === "POST"
    ? await request.json().catch(() => ({}))
    : {};
  const url = new URL(request.url);
  const query = String(body.q ?? url.searchParams.get("q") ?? "").trim();
  if (!query) return json({ error: "Enter a place name." }, 400);

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  );
  const key = query.toLowerCase();
  const cached = await supabase
    .from("geocode_cache")
    .select("suggestions")
    .eq("query", key)
    .maybeSingle();
  if (cached.data?.suggestions) {
    return json({ suggestions: cached.data.suggestions });
  }

  const rate = await supabase
    .from("geocode_rate")
    .select("last_request_at")
    .eq("id", 1)
    .maybeSingle();
  const last = rate.data?.last_request_at
    ? Date.parse(rate.data.last_request_at)
    : 0;
  const wait = 1000 - (Date.now() - last);
  if (wait > 0) await new Promise((resolve) => setTimeout(resolve, wait));
  await supabase
    .from("geocode_rate")
    .update({ last_request_at: new Date().toISOString() })
    .eq("id", 1);

  const endpoint = new URL("https://nominatim.openstreetmap.org/search");
  endpoint.searchParams.set("format", "jsonv2");
  endpoint.searchParams.set("limit", "5");
  endpoint.searchParams.set("q", query);
  const response = await fetch(endpoint, {
    headers: { "User-Agent": userAgent, Accept: "application/json" },
  });
  if (!response.ok) return json({ error: "Geocoding is unavailable." }, 502);
  const rows = await response.json();
  const suggestions = (Array.isArray(rows) ? rows : []).map((row) => ({
    name: row.display_name ?? query,
    latitude: Number(row.lat),
    longitude: Number(row.lon),
  })).filter((row) => Number.isFinite(row.latitude) && Number.isFinite(row.longitude));

  await supabase.from("geocode_cache").upsert({
    query: key,
    suggestions,
    fetched_at: new Date().toISOString(),
  });
  return json({ suggestions });
});

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
