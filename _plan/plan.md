# TerraPin — plan

Two people work at the same time. Person A owns saving a place. Person B owns finding it, organizing it, and handing off to Google Maps.

One joint sitting produces two artifacts: the data model and the external interfaces. After that, each track builds against fixtures that match those artifacts. Neither track waits on the other.

Sizes are relative (S / M / L). The web stack is still open. The model and the interfaces stay the same for any app that serves a PWA and talks to Postgres with PostGIS.

## User stories

**a. Share in.** On iPhone or Android, from Google Maps, the system share sheet sends a place into TerraPin. The place is stored in TerraPin's backend.

**b. Navigate out.** On a place, a Navigate button opens Google Maps already aimed at that pin.

**c. Organize.** Inside the app, places are managed with lists, sublists, and tags.

**d. See them.** The map shows each place as a pin. The pin carries the emoji of its list, or of its sublist.

Rules:

- A list has a name and an emoji. A sublist has the same, plus a parent list. Nesting stops at one level.
- A place sits on one list, one sublist, or none. The pin emoji is the sublist's, otherwise the list's. No list means a plain pin.
- Tags are separate. A place can have several.
- Android share is the installed PWA. iPhone share is a share extension, because a PWA cannot join the iOS share sheet. Paste works on every device.
- Sharing opens the save screen. The backend write is `POST /api/places`.

Notes, a personal rating from 1 to 5 or empty, distance, and text search are in this plan. Takeout is a later import.

## Same days

```text
Together, once
  O1  data model          both, A writes the migration
  O2  external interfaces both, B writes the contract module
  O3  app shell, fixtures both

Then, at the same time

Person A                         Person B
WP-1   parse                     WP-9   lists, sublists, tags
WP-11  resolve Google place id   WP-2   search
WP-3   save screen, own pin map
WP-6   /share                    WP-4   collection map, emoji pins
WP-10  iPhone share extension    WP-5   Navigate
WP-7   geocode                   WP-6   manifest

Then, together, three swaps
  save screen lists  →  GET /api/lists
  collection map     →  GET /api/places
  phones             →  share a place and find it on the map

WP-8  Takeout, later, either person
```

Inside a column, that person picks the order. Across columns, nothing waits.

| | Person A — Capture | Person B — Find and go |
| --- | --- | --- |
| Files | `parse/`, save screen, place writes, `/share`, `ios/` | `lists/`, search, collection map, manifest |
| Builds against | Fixture lists and places | Fixture places and lists |
| Demo on any day | Paste a link, drop a pin, save a place | Lists with emoji, map of pins, Navigate |

## O1 — Data model

**Together. S. A writes the migration. B reviews it the same day.**

The model to migrate is [data-model.md](data-model.md). It keeps the fields from the sketch below and replaces the single-user table with shared `places` and tenant-scoped `pins`. Where this section and that document disagree, the data model document wins.

One Postgres database. PostGIS is enabled. `needsLocation` is not a column: it is true when latitude or longitude is null.

### `lists`

| Column | Type | Rule |
| --- | --- | --- |
| id | uuid | Primary key |
| name | text | Required. Unique among lists with the same parent |
| emoji | text | Required. One emoji. Default is a pin emoji |
| parent_id | uuid | Null for a list. For a sublist, references a list whose own `parent_id` is null |
| created_at | timestamptz | Required |

Deleting a list sets `places.list_id` to null for its places, and deletes its sublists. Deleting a sublist sets its places to null as well.

### `places`

| Column | Type | Rule |
| --- | --- | --- |
| id | uuid | Primary key |
| name | text | Required |
| latitude | double precision | Null only together with longitude |
| longitude | double precision | Null only together with latitude |
| maps_url | text | Required. The link the user shared or pasted |
| list_id | uuid | Null, or a reference to `lists.id` |
| tags | text[] | Required, default empty. Stored trimmed, with empties and duplicates removed |
| note | text | Required, default empty |
| rating | smallint | Null, or an integer from 1 to 5 |
| saved_at | timestamptz | Required |
| location | geography(Point, 4326) | Generated from latitude and longitude when both are set |
| search | tsvector | Generated from name and note |

Indexes: primary keys, `places.list_id`, a GiST index on `location`, a GIN index on `search`, a GIN index on `tags`.

### Tasks

- [x] **O1.1** Migration that creates both tables, the checks, the foreign keys, and the indexes.
- [ ] **O1.2** Shared `List` and `Place` types imported by the API and the UI. Field names match the JSON in O2, not the column names.
- [ ] **O1.3** A short comment in the migration that this install has one user and no owner column.

**Done when:** both of you can migrate a local database and the types compile against it.

## O2 — External interfaces

**Together. S. B writes the contract module. A reviews it the same day.**

These are the only boundaries between the tracks, the phones, and the outside services. Both tracks code against this module. Fixtures are valid examples of the same types.

Errors from our API are `{ "error": "message" }` with an HTTP 4xx.

### Share in, from either phone

Android's manifest and the iOS extension both open:

```text
GET /share?title=…&text=…&url=…
```

`url` may be empty. The link may be only inside `text`. `title` may hold the place name.

```json
"share_target": {
  "action": "/share",
  "method": "GET",
  "params": { "title": "title", "text": "text", "url": "url" }
}
```

### Parse

```text
POST /api/places/parse
{ "url": "", "text": "", "title": "" }
```

Success is a draft, the place fields without `id` or `savedAt`:

```json
{
  "name": "Cafe Name",
  "latitude": 52.52,
  "longitude": 13.405,
  "mapsUrl": "https://maps.app.goo.gl/…",
  "needsLocation": false
}
```

`mapsUrl` is the link the user sent, not the expanded one. Coordinates prefer `!3d` / `!4d` over the `@` view center. A name and no coordinates returns `needsLocation: true` and null coordinates. A non-Maps link, or a redirect off a Google host, returns an error.

Google hosts the resolver may follow: `google.*` including country domains, `goo.gl`, `maps.app.goo.gl`. On `consent.google.com`, follow the `continue` parameter through the same allowlist. No cookies. A cap on hops.

### Places and lists

```text
POST   /api/places
GET    /api/places?q&tags&minRating&list&lat&lng&radius
GET    /api/places/:id
PATCH  /api/places/:id
DELETE /api/places/:id

GET    /api/lists
POST   /api/lists
PATCH  /api/lists/:id
DELETE /api/lists/:id
```

A place body:

```json
{
  "id": "…",
  "name": "Cafe Name",
  "latitude": 52.52,
  "longitude": 13.405,
  "mapsUrl": "https://maps.app.goo.gl/…",
  "listId": "…",
  "listEmoji": "☕",
  "tags": ["quiet"],
  "note": "",
  "rating": 4,
  "needsLocation": false,
  "savedAt": "2026-01-01T00:00:00Z"
}
```

`listEmoji` is the emoji of the place's sublist, or of its list, or null when `listId` is null. `GET /api/places` with no query returns every place, newest first. `list` on a parent includes that list and its sublists. A sublist returns only its own places. `tags` keeps a place only when it has every selected tag. `minRating` drops places with no rating. `lat`, `lng`, and `radius` (meters) use `ST_DWithin`, nearest first, and drop places with no coordinates. `q` searches name and note.

A list body, nested:

```json
{
  "id": "…",
  "name": "Cafes",
  "emoji": "☕",
  "parentId": null,
  "sublists": [{ "id": "…", "name": "With wifi", "emoji": "💻", "parentId": "…" }]
}
```

### Navigate out

Open uses the stored `mapsUrl`.

Navigate, no API key, origin left off:

```text
https://www.google.com/maps/dir/?api=1&destination=LAT,LNG&travelmode=walking&dir_action=navigate
```

`travelmode` is `driving`, `walking`, `bicycling`, `transit`, or `two-wheeler`. The contract module exports one function that builds this URL. The button stays hidden while `needsLocation` is true.

### Geocoder

The browser calls only our API:

```text
GET /api/geocode?q=Cafe+Name
{ "suggestions": [{ "name": "…", "latitude": 52.52, "longitude": 13.405 }] }
```

The server calls Photon or Nominatim. Public Nominatim: about one request a second, a real User-Agent, results cached by query string. The user confirms a suggestion before it is stored.

### Tiles

One style URL, chosen in O3, read by both maps from one config value. OpenFreeMap, a Protomaps file, or MapTiler.

### Tasks

- [ ] **O2.1** Check in the contract module: the JSON types, the route list, the navigate function's signature, and the geocode response.
- [ ] **O2.2** One fixture file of lists and places that validates against those types. Include a parent list, a sublist, a place on each, a place on no list, and a place with no coordinates.
- [x] **O2.3** One fixture file of share payloads and Maps URLs for the parser: short link, link only in `text`, consent hop, `!3d`/`!4d` disagreeing with `@`, dropped pin, `?q=lat,lng`, name only, and one URL that must be refused.

**Done when:** both tracks can import the types and the fixtures without talking to a live route.

## O3 — App shell

**Together. S. Same sitting as O1 and O2.**

- [ ] **O3.1** One process that serves the pages and the API. Local Postgres with PostGIS.
- [ ] **O3.2** Home screen that renders the fixture place names.
- [x] **O3.3** Record the tile style URL in the config from O2.
- [ ] **O3.4** Agree the three decisions and leave them: one app for the PWA and the API, single user for v1, one tile source.

**Done when:** a fresh checkout migrates, boots, and shows a fixture place.

## WP-1 — Parse a Maps link

**Person A. L.**

Implement O2's parse rules. The parser reads the URL only. It does not scrape the Maps page.

- [x] **1.1** Take the link from `url`, otherwise the first link in `text`. Keep `title`.
- [x] **1.2** Follow redirects on the Google host allowlist. Cap the hops. Send no cookies.
- [x] **1.3** Unwrap `consent.google.com` via `continue`.
- [x] **1.4** Read the name, the coordinates, and the original link.
- [x] **1.5** Prefer `!3d` / `!4d` when they disagree with `@`.
- [x] **1.6** Accept a place URL, a dropped pin, and a `?q=lat,lng` link through this same parser.
- [x] **1.7** Name and no coordinates → `needsLocation`. Share title is the name when the path has none.
- [x] **1.8** Refuse a non-Maps link and a redirect off the allowlist.
- [x] **1.9** From the same URL, read a Google place id when it is already there: a `query_place_id` or `place_id` parameter, or a `ChIJ…` value in the `data=` blob. A CID (`0x…:0x…`) is `googleCid`, not a place id. No Places API call in this task.

**Done when:** the O2 URL fixtures pass without a browser. Add fixtures for a URL that already contains a place id, and one that contains only a CID.

## WP-11 — Resolve a Google place id

**Person A. M. After WP-1. Before the save in WP-3 writes a `places` row.**

A shared café must be one `places` row. The id that makes that true is `places.google_place_id`. The phone never calls Google. One server function does, and the API key stays in a server secret. Reference: [Find place IDs from code](https://developers.google.com/maps/documentation/places/web-service/place-id#find-id-programmatically).

The Maps Experience agent tools (`resolve_names`, `resolve_maps_urls`) are not this path. Those are for an assistant. A save uses Text Search.

### When to call

Run this only when task 1.9 did not find a place id, and the draft is a public place (a named business or address from a Maps link). Skip it when the person is saving a private spot, such as a dropped pin or a friend's house. Those rows keep `google_place_id` empty and `owner_tenant_id` set.

### The request

Text Search (New). The field mask on the first call is only the id, which is the Places API Text Search Essentials (IDs Only) SKU. Do not add name, address, hours, or rating to this mask.

```text
POST https://places.googleapis.com/v1/places:searchText
Content-Type: application/json
X-Goog-Api-Key: <server secret>
X-Goog-FieldMask: places.id
```

```json
{
  "textQuery": "Cafe Name",
  "locationBias": {
    "circle": {
      "center": { "latitude": 52.52, "longitude": 13.405 },
      "radius": 200.0
    }
  }
}
```

`textQuery` is the name from the parser. Include `locationBias` only when the parser has coordinates. The radius is 200 meters. Omit the bias when the link has a name and no point. The response id is `places[].id`, a value such as `ChIJ…`.

### What the save screen does with the response

- Exactly one id, and the request included the 200 meter bias: store it as `google_place_id`. The bias is the proximity check. An id-only response has no coordinates of its own.
- No id: save the place with `google_place_id` empty.
- More than one id: call Text Search again with `X-Goog-FieldMask: places.id,places.displayName,places.location`. That call is not the IDs Only SKU. The save screen lists those candidates and the person picks one. Store only the id they pick.
- An existing `places` row with that `google_place_id` is reused. The new pin points at it. Notes, rating, tags, and lists already on a pin are left alone.

### Refresh

Place ids can change. An id whose check is older than 12 months is refreshed with Place Details, id field only. That is the id-refresh SKU, not a details charge.

```text
GET https://places.googleapis.com/v1/places/PLACE_ID?fields=id
X-Goog-Api-Key: <server secret>
```

Write the check time to `provider_metadata.place_id_checked_at`. A new id replaces `google_place_id`. `NOT_FOUND` means the id is obsolete: run Text Search again from the stored name and coordinates. `INVALID_REQUEST` means the stored value is damaged: keep it and do not substitute a guess.

### Tasks

- [x] **11.1** A server function the save screen calls with the parser draft. The Google API key is a server secret.
- [x] **11.2** Use the place id from task 1.9 when it exists, and do not call Text Search.
- [x] **11.3** Otherwise send the Text Search request above. Persist one id, or return several candidates for the save screen.
- [x] **11.4** On save, insert or reuse the `places` row by `google_place_id`. Leave the column empty when there is no id or the place is private.
- [ ] **11.5** A refresh job for ids whose `place_id_checked_at` is older than 12 months, using the Place Details request above.

**Done when:** two different Maps links for the same café produce one `places` row, and a private pin stores no Google place id.

## WP-2 — Search

**Person B. M.**

`GET /api/places` as specified in O2, on the real tables.

- [x] **2.1** No filters: every place, newest first, with `listEmoji`.
- [x] **2.2** `tags`, `minRating`, `q`, `list`, and the distance triple, including the combination rules in O2.
- [ ] **2.3** Tests use the O2 place fixtures.

**Done when:** those filters pass from a test. The map can still be on fixtures.

## WP-3 — Save screen

**Person A. M. Fixture lists. Its own one-pin map, not the collection map.**

- [ ] **3.1** `POST`, `GET /api/places/:id`, `PATCH`, and `DELETE` enforcing the O1 checks.
- [x] **3.2** Paste field calls `POST /api/places/parse`.
- [x] **3.3** Show the parser error on that screen.
- [x] **3.4** Draft shows the name and a one-pin map on the tile URL from O3.
- [x] **3.5** Fields for list or sublist (fixture lists), tags, note, and rating.
- [x] **3.6** Save writes the row and opens it.
- [x] **3.7** When `needsLocation` is set, a tap on that map sets the point.
- [x] **3.8** Edit and delete use the same form. Moving lists is a PATCH.

**Done when:** pasting a link, choosing a fixture list, and saving writes a row. A name-only link can be saved after a pin drop.

## WP-9 — Lists, sublists, and tags

**Person B. L. Fixture places.**

- [ ] **9.1** List routes from O2. Reject a third level. Emoji defaults when omitted.
- [x] **9.2** Lists screen: emoji, name, sublists. Create, rename, change emoji.
- [x] **9.3** Delete confirms, then unlist those places and remove sublists.
- [x] **9.4** A list shows its places and its sublists' places. A sublist shows its own.
- [x] **9.5** Move a place between lists, or clear its list.
- [x] **9.6** Add and remove tags on a place.
- [x] **9.7** A tags screen lists each tag and its places.
- [x] **9.8** Renaming a tag updates every place that has it.

**Done when:** a list, a sublist, a place on that sublist, and a tag can be created and found again.

## WP-4 — Collection map

**Person B. L. Fixture places. Separate from the save screen's map.**

MapLibre GL JS. TerraPin pins only.

- [x] **4.1** Map of the fixture places. Tap a marker to select it.
- [x] **4.2** The read is the fixture file. Integration points it at `GET /api/places`.
- [x] **4.3** The selected place shows name, list, tags, rating, and note. The list beside the map stays on the same selection.
- [x] **4.4** Places with no coordinates still appear in the list.
- [x] **4.5** Filters for text, tags, rating, list, and distance (1 km, 5 km, 25 km, 100 km). Distance off when the browser location is unavailable.
- [x] **4.6** Marker emoji follows `listEmoji`. A null emoji is a plain pin.
- [x] **4.7** Empty states: no places, and no matches.

**Done when:** fixture places show with the right emoji, and each filter changes the map and the list.

## WP-5 — Navigate

**Person B. S. Uses the function signature from O2.**

- [x] **5.1** Implement the navigate URL function and open it from a Navigate button.
- [x] **5.2** Offer all five travel modes. Tests lock the query string.
- [x] **5.3** Open in Google Maps goes to `mapsUrl`.
- [x] **5.4** Hide Navigate while `needsLocation` is set.

**Done when:** each travel mode opens Google Maps aimed at that place.

## WP-6 — Android share

**Same days, split. B owns 6.1–6.3. A owns 6.4–6.5. 6.6 is a joint check.**

- [ ] **6.1** Manifest: name, icons, standalone display, start URL.
- [ ] **6.2** The share target from O2.
- [ ] **6.3** A service worker sufficient for Chrome to offer installation.
- [ ] **6.4** `GET /share` opens the save screen with `title`, `text`, and `url`.
- [x] **6.5** That screen parses and saves through the same routes as paste.
- [ ] **6.6** Joint check on an Android phone: share from Google Maps into the installed app, save, and see the row.

**Done when:** the manifest installs, `/share` opens a draft, and the phone check stores a place.

## WP-10 — iPhone share

**Person A. L. Opens the `/share` URL from O2. A stub page is enough while the save screen is in progress.**

- [x] **10.1** An iOS app that hosts a share extension and opens TerraPin's save URL.
- [x] **10.2** The extension passes `title`, `text`, and `url` through to `/share`.
- [ ] **10.3** Saving uses `POST /api/places`.
- [ ] **10.4** On an iPhone, share a place from Google Maps and confirm the row.

**Done when:** the iPhone share sheet can store a place through the same API as paste.

## WP-7 — Geocode

**Person A. S. Our route from O2. The save screen's map.**

- [x] **7.1** `GET /api/geocode` with cache, User-Agent, and the rate limit.
- [x] **7.2** Show suggestions when `needsLocation` is set, including several matches for a chain name.
- [x] **7.3** Confirming or dragging sets the coordinates that save will store.
- [x] **7.4** With this route turned off, a manual pin drop still saves.

**Done when:** a name-only link can be saved on a point the user confirmed.

## WP-8 — Takeout import

**Later. Either person. L.**

No API reads a Google account's saved lists. The user uploads a Takeout zip once. Match on `mapsUrl` so a second import keeps the note, rating, tags, and list already in TerraPin.

| Takeout item | Becomes |
| --- | --- |
| Saved CSV, one file per list | A top-level list named from the file. Rows have a title, a note, and a Maps URL, and no coordinates |
| Saved Places.json | Places, usually with coordinates. `[0, 0]` needs a location |
| My Maps KML/KMZ | Places with coordinates. The map name becomes a list |

- [x] **8.1** Accept the zip and detect those three file kinds.
- [x] **8.2** Import each kind into the O1 tables. Run Maps URLs through the parser.
- [x] **8.3** A second CSV that contains a known `mapsUrl` does not move the place off its current list.
- [ ] **8.4** Geocode rows with no coordinates through WP-7, and let the user confirm uncertain matches.
- [x] **8.5** Importing the same zip again does not duplicate places or wipe notes.

**Done when:** a Takeout zip becomes places on lists, and a second import keeps notes.

## Integration

Do this when both tracks have something to connect. It is not a phase one person finishes first.

- Point the save screen's list picker at `GET /api/lists`.
- Point the collection map and its filters at `GET /api/places`, so a place saved on A's screen shows up with its list emoji.
- Run 6.6 on Android and 10.4 on iPhone.

## v1 is done when

From Google Maps on either phone, you can share a place into TerraPin and find it stored in the backend. You can put it on a list or sublist, tag it, and see it on the map as a pin with that list's emoji. Navigate opens Google Maps on that pin.

Left out on purpose: live Google ratings, hours, photos, and reviews; turn-by-turn inside the app; reading Maps while logged in.
