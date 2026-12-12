// Refreshes Google place ids older than 12 months. Place Details asks
// for the id only. NOT_FOUND searches again. INVALID_REQUEST keeps the
// stored id. Invoke with the service role; it is not part of the save path.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";

const yearMs = 365 * 24 * 60 * 60 * 1000;

Deno.serve(async () => {
  const key = Deno.env.get("GOOGLE_PLACES_API_KEY");
  if (!key) return json({ error: "Google Places is not configured." }, 500);
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
  );
  const { data, error } = await supabase
    .from("places")
    .select("id, name, latitude, longitude, google_place_id, provider_metadata")
    .not("google_place_id", "is", null)
    .limit(200);
  if (error) return json({ error: error.message }, 500);

  const cutoff = Date.now() - yearMs;
  const stale = (data ?? []).filter((row) => {
    const checked = row.provider_metadata?.place_id_checked_at;
    if (!checked) return true;
    const time = Date.parse(checked);
    return !Number.isFinite(time) || time < cutoff;
  }).slice(0, 20);

  let refreshed = 0;
  let kept = 0;
  for (const row of stale) {
    const outcome = await refreshOne(key, row);
    const metadata = {
      ...(row.provider_metadata ?? {}),
      place_id_checked_at: new Date().toISOString(),
    };
    if (outcome.errorStatus === "INVALID_REQUEST") {
      metadata.place_id_check_error = "INVALID_REQUEST";
      kept += 1;
    } else if (outcome.placeId) {
      metadata.place_id_check_error = null;
      refreshed += 1;
    } else {
      kept += 1;
    }
    await supabase.from("places").update({
      google_place_id: outcome.placeId ?? row.google_place_id,
      provider_metadata: metadata,
    }).eq("id", row.id);
  }
  return json({ checked: stale.length, refreshed, kept });
});

async function refreshOne(key, row) {
  const response = await fetch(
    `https://places.googleapis.com/v1/places/${encodeURIComponent(row.google_place_id)}?fields=id`,
    { headers: { "X-Goog-Api-Key": key, "X-Goog-FieldMask": "id" } },
  );
  const body = await response.json().catch(() => ({}));
  if (response.ok && body.id) return { placeId: body.id };
  const status = body.error?.status ?? "";
  if (status === "INVALID_REQUEST") {
    return { placeId: row.google_place_id, errorStatus: status };
  }
  if (status === "NOT_FOUND" || response.status === 404) {
    const found = await searchAgain(key, row);
    return { placeId: found };
  }
  return { placeId: row.google_place_id, errorStatus: status };
}

async function searchAgain(key, row) {
  const payload = { textQuery: row.name };
  if (row.latitude != null && row.longitude != null) {
    payload.locationBias = {
      circle: {
        center: { latitude: row.latitude, longitude: row.longitude },
        radius: 200,
      },
    };
  }
  const response = await fetch(
    "https://places.googleapis.com/v1/places:searchText",
    {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "X-Goog-Api-Key": key,
        "X-Goog-FieldMask": "places.id",
      },
      body: JSON.stringify(payload),
    },
  );
  const body = await response.json().catch(() => ({}));
  const id = body.places?.[0]?.id;
  return id || null;
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
