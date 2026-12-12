# TerraPin — technical approach

Own web app, installed as a PWA. Your database holds the pins. An open map draws them. Google Maps is used only as the share source and as the navigation target.

## Capture

Google Maps Share does not send a place record. It sends a short link, usually `https://maps.app.goo.gl/…`, sometimes with the place name in the title. The link may arrive in the url field or only in the text field. Accept both.

The server follows the redirect and reads the full Maps URL. Only follow redirects to Google hosts. In the EU the first hop can be `consent.google.com`; read the `continue` parameter and follow that.

A place link looks like:

```text
/maps/place/Cafe+Name/@52.520,13.405,17z/data=…!3d52.520!4d13.405
```

Keep the name, the latitude and longitude, and the original link. Prefer the `!3d` / `!4d` pair over the `@` view center. A dropped pin, a business, and a pasted desktop link go through the same parser. If a link has a name but no coordinates, save it as "needs a location" and let the user drop the pin. Do not scrape the Maps page for ratings, hours, or reviews.

When the URL already contains a place id (`query_place_id`, `place_id`, or a `ChIJ…` value in `data=`), keep it. A CID in the URL is not a place id. If the URL has no place id and the place is public, the server calls Places API Text Search (New) with field mask `places.id` only, biased to the parsed coordinates when they exist. The id is stored once on the shared place. The API key stays on the server. The steps, the request, and the refresh after 12 months are WP-11 in [plan.md](plan.md). Hours, ratings, and reviews stay out of that call.

## Share targets

Android: an installed PWA can register as a share target and show up in the Google Maps share sheet. A browser tab will not. Manifest:

```json
"share_target": {
  "action": "/share",
  "method": "GET",
  "params": { "title": "title", "text": "text", "url": "url" }
}
```

The app must be added to the home screen first. Chrome on Android is the reliable client.

iPhone: Safari does not let a PWA receive shares (WebKit bug 194593). Every iOS browser uses WebKit, so Chrome on iPhone does not change this. A native share extension is what appears in the iPhone share sheet. The extension receives the Maps link and opens TerraPin's save screen. The pin is stored by the same backend as Android.

Ship from the start:

- Android: share straight into the installed PWA.
- iPhone: share into a share extension that opens the same save screen.
- Everywhere: a Paste link field on the save screen. Same parser.

## What to store

One row per pin, owned by the user:

- name
- latitude, longitude
- original Maps URL
- one list or sublist
- tags
- note
- personal rating
- saved at

A list has a name, an emoji, and an optional parent. The parent is a top-level list, so nesting stops at sublists. The map, search, and filters read the pin table. The pin's marker is the emoji of its sublist, or of its list when it sits directly on one.

## Search

Postgres with PostGIS. Distance is `ST_DWithin` from the user's location. Tags and personal rating are ordinary filters. Full text covers name and note. No Elasticsearch at this size.

## Map

MapLibre GL JS for the map of your own pins. Each pin draws the emoji of its sublist, or of its list. A place with no list uses a plain pin. Tiles from OpenFreeMap, a Protomaps file, or MapTiler. Do not draw Google Places content on this map. Google's terms allow that content on a Google map or with no map, and forbid it on a non-Google map. Accounts billed in the EEA use a different text. The map does not call the Places API. The only Places call in the first version is the place-id lookup in WP-11.

Geocoding, when a link has no coordinates, uses Photon or Nominatim. The public Nominatim server is for light use only (about one request per second, a real User-Agent, and cached results).

## Navigation

Open in Google Maps uses the saved URL.

Navigate builds a fresh link, no API key:

```text
https://www.google.com/maps/dir/?api=1&destination=LAT,LNG&travelmode=walking&dir_action=navigate
```

`travelmode` can be `driving`, `walking`, `bicycling`, `transit`, or `two-wheeler`. Leave origin off and Maps starts from the user's location. The same idea works for Apple Maps.

## Existing places (later, not the daily loop)

There is no API to read a Google account's saved lists. The user exports with Google Takeout and uploads the zip.

| Takeout item | What you get |
| --- | --- |
| Saved | One CSV per list: title, note, Maps URL. No coordinates. The file name becomes a TerraPin list. |
| Maps (your places) | `Saved Places.json`, GeoJSON, mostly starred places, usually with coordinates. Drop points at `[0, 0]` into the "needs a location" queue. |
| My Maps | KML/KMZ with real coordinates. Separate from Saved lists. |

Geocode CSV rows that have no coordinates and show uncertain matches, especially chain names. Match a later import on the Maps URL so notes, ratings, tags, and the chosen list stay as they are in TerraPin. This is a one-time import, not a live sync.

## Out of scope for the first version

- Live Google ratings, hours, photos, and reviews.
- In-app turn-by-turn routing.
- Reading Maps while the user is logged in, or calling private list endpoints. Those break without notice, and the terms forbid scraping Maps to build a dataset.
