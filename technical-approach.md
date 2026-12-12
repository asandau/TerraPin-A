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

iPhone: Safari does not let a PWA receive shares (WebKit bug 194593). Every iOS browser uses WebKit, so Chrome on iPhone does not change this. Sharing out of the app works. Sharing into it does not.

Ship from the start:

- Android: Share straight into the installed PWA.
- Everywhere, including iPhone: a Paste link field on the save screen. Same parser.
- Optional: an iOS Shortcut that receives a Maps URL and opens `https://your.app/share?url=…`

A native iOS share extension is the only way to appear in the iPhone share sheet. Leave that until the save-and-search loop is worth a native shell.

## What to store

One row per pin, owned by the user:

- name
- latitude, longitude
- original Maps URL
- tags
- note
- personal rating
- saved at

List membership from a later Takeout import can be stored as tags. The map, search, and filters read this table only.

## Search

Postgres with PostGIS. Distance is `ST_DWithin` from the user's location. Tags and personal rating are ordinary filters. Full text covers name and note. No Elasticsearch at this size.

## Map

MapLibre GL JS for the map of your own pins. Tiles from OpenFreeMap, a Protomaps file, or MapTiler. Do not draw Google Places content on this map. Google's terms allow that content on a Google map or with no map, and forbid it on a non-Google map. Accounts billed in the EEA use a different text. The core loop does not need the Places API, so this stays simple.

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
| Saved | One CSV per list: title, note, Maps URL. No coordinates. The file name is the list, so it becomes a tag. |
| Maps (your places) | `Saved Places.json`, GeoJSON, mostly starred places, usually with coordinates. Drop points at `[0, 0]` into the "needs a location" queue. |
| My Maps | KML/KMZ with real coordinates. Separate from Saved lists. |

Geocode CSV rows that have no coordinates and show uncertain matches, especially chain names. Match a later import on the Maps URL so notes added in TerraPin are kept. This is a one-time import, not a live sync.

## Out of scope for the first version

- Live Google ratings, hours, photos, and reviews.
- In-app turn-by-turn routing.
- Reading Maps while the user is logged in, or calling private list endpoints. Those break without notice, and the terms forbid scraping Maps to build a dataset.
