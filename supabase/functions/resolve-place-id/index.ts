// Resolves a Google place id for a public place. The API key stays here.
// A private pin and a draft that already has an id never call Google.

const placesSearch = "https://places.googleapis.com/v1/places:searchText";

Deno.serve(async (request) => {
  if (request.method !== "POST") {
    return json({ error: "POST a place draft." }, 405);
  }
  const body = await request.json().catch(() => ({}));
  const name = String(body.name ?? "").trim();
  const isPrivate = body.isPrivate === true;
  const known = String(body.googlePlaceId ?? "").trim();
  if (isPrivate || known.startsWith("ChIJ") || name === "" || name === "Dropped pin") {
    return json({ placeId: known.startsWith("ChIJ") && !isPrivate ? known : null });
  }

  const key = Deno.env.get("GOOGLE_PLACES_API_KEY");
  if (!key) {
    return json({ error: "Google Places is not configured." }, 500);
  }

  const latitude = numberOrNull(body.latitude);
  const longitude = numberOrNull(body.longitude);
  const bias = latitude != null && longitude != null;
  const first = await textSearch(key, name, latitude, longitude, "places.id");
  if (first.error) return json({ error: first.error }, 502);
  const ids = first.places.map((place) => place.id).filter(Boolean);
  if (ids.length === 0) return json({ placeId: null });
  if (ids.length === 1 && bias) return json({ placeId: ids[0] });
  if (ids.length === 1 && !bias) return json({ placeId: ids[0] });

  const second = await textSearch(
    key,
    name,
    latitude,
    longitude,
    "places.id,places.displayName,places.location",
  );
  if (second.error) return json({ error: second.error }, 502);
  const candidates = second.places.map((place) => ({
    id: place.id,
    name: place.displayName?.text ?? name,
    latitude: place.location?.latitude ?? null,
    longitude: place.location?.longitude ?? null,
  })).filter((place) => place.id);
  if (candidates.length <= 1) {
    return json({ placeId: candidates[0]?.id ?? null });
  }
  return json({ candidates });
});

function numberOrNull(value) {
  const number = Number(value);
  return Number.isFinite(number) ? number : null;
}

async function textSearch(key, textQuery, latitude, longitude, fieldMask) {
  const payload = { textQuery };
  if (latitude != null && longitude != null) {
    payload.locationBias = {
      circle: {
        center: { latitude, longitude },
        radius: 200,
      },
    };
  }
  const response = await fetch(placesSearch, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Goog-Api-Key": key,
      "X-Goog-FieldMask": fieldMask,
    },
    body: JSON.stringify(payload),
  });
  const body = await response.json().catch(() => ({}));
  if (!response.ok) {
    return { places: [], error: body.error?.message ?? "Places lookup failed." };
  }
  return { places: body.places ?? [], error: null };
}

function json(body, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
