# TerraPin — data model

Postgres with PostGIS. This is the model O1 in [plan.md](plan.md) implements. It merges that plan's single-user sketch with a multi-tenant catalog: shared `places`, and a `pin` for each time a person saves one.

Column names are `snake_case`. The HTTP API in the plan stays `camelCase` (`mapsUrl`, `listId`, `needsLocation`). `needsLocation` is still not a column. It is true when the place has no coordinates, or when the pin has no place yet.

## Overview and design decisions

### Multi-tenant from day one

Every account gets a personal workspace at signup. A later team workspace uses the same tables. There is no second schema for "just me".

Signup goes through Supabase Auth (`lib/auth/supabase_auth.dart`). Email confirmation is off for the prototype, so signup returns a session and no confirmation email is sent. The password stays in `auth.users`. `public.users` has no credential columns, and `public.users.id` is the same id as `auth.users.id`. The email is trimmed and stored in lower case. A trigger on `auth.users` creates:

1. A `users` row.
2. A `tenants` row with `type = personal`. The name is the email until the person sets a display name.
3. A `tenant_memberships` row with `role = owner`.

A team tenant is the same shape with `type = team` and extra memberships. Roles are `owner`, `editor`, and `viewer`.

### Places and pins

`places` holds facts that are true of a spot in the world: name, coordinates, address, and optional Google enrichment. `pins` holds what one person in one tenant saved: their name override, notes, rating, visit status, and which lists it is on.

Google enrichment is written once on the shared place, not copied onto every pin. A private spot that is not a public Google place (a friend's house, a hidden viewpoint) is still a `places` row, with `owner_tenant_id` set, and is not visible to other tenants.

### Takeout and enrichment

There is no API for a Google account's saved lists. The person uploads a Takeout zip once. That import creates pins, not a live sync.

| Takeout item | What lands |
| --- | --- |
| Saved CSV, one file per list | A list named from the file. Each row is a pin with `source = google_takeout`, the Maps URL in `source_url`, and `import_status = pending_enrichment` until a place is resolved. These files have no coordinates. |
| Saved Places.json | Pins linked to places when the GeoJSON has real coordinates. A point at `[0, 0]` is stored as null coordinates and still needs a location. |
| My Maps KML/KMZ | Places with coordinates. The map name becomes a list. |

The Maps URL is often a CID link rather than a `ChIJ…` place id. `places.google_cid` is the bridge. Resolving that CID to `google_place_id` is an enrichment step, not something the share parser scrapes from the Maps page.

A second import of the same URL or the same place must not duplicate an active pin and must not overwrite notes, rating, tags, custom name, or list membership already stored in TerraPin.

### Google Places terms

`google_place_id` may be stored indefinitely. Cached Places API content (hours, ratings, reviews, and the other fields that arrive from that API) has a refresh limit. `enriched_at` records the last successful refresh so a later job can tell what is stale. `provider_metadata` is the cached payload, not a second source of truth.

The capture path still does not scrape a Maps HTML page for ratings, hours, or reviews. Share and paste read the URL. A place id already in that URL is kept. When the URL has none, WP-11 in [plan.md](plan.md) looks it up and stores it on `google_place_id`. Hours, ratings, website, phone, and `provider_metadata` stay empty until a later Places API refresh. The time of the id check is `provider_metadata.place_id_checked_at`.

### What the product still requires

These come from the plan and the technical approach, and they fit this model:

- A list has an emoji, stored in `lists.icon`. A sublist is a list whose `parent_id` points at a top-level list. Nesting stops at one level.
- A pin can sit on several lists. The map draws `lists.icon` for the list the person is looking at. On the map of every pin, a pin that is on exactly one list uses that list's icon. Otherwise the marker is a plain pin.
- Full text covers the place name and the pin's notes. It is a `tsvector` column, not a separate search service.
- Distance is `ST_DWithin` on `places.geom`.
- Personal rating is an integer from 1 to 5, or empty.
- Navigation uses the saved Maps URL (`pins.source_url`) or a fresh Google Maps directions link built from the coordinates. That link is not stored.

## Entity-relationship diagram

```mermaid
erDiagram
  users ||--o{ tenant_memberships : joins
  tenants ||--o{ tenant_memberships : has
  tenants ||--o{ places : "owns private"
  places ||--o{ pins : "saved as"
  tenants ||--o{ pins : scopes
  users ||--o{ pins : saves
  tenants ||--o{ lists : owns
  users ||--o{ lists : creates
  lists ||--o{ lists : "parent of"
  lists ||--o{ list_pins : contains
  pins ||--o{ list_pins : "appears on"
  users ||--o{ list_pins : adds
  tenants ||--o{ tags : defines
  tags ||--o{ pin_tags : applied
  pins ||--o{ pin_tags : tagged
  lists ||--o{ list_shares : "shared by"
  users ||--o{ list_shares : "accepted by"
```

## Table definitions

Types below are Postgres. Enums are `text` plus a check constraint, so a new value is a migration of the check rather than a new enum type. Timestamps are `timestamptz`.

### `tenants`

A workspace. Personal and team tenants are the same table.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | Workspace id |
| name | text | no | | Shown as the workspace name |
| type | text | no | `personal` or `team` | Personal tenants are created at signup |
| created_at | timestamptz | no | | When the workspace was created |

### `users`

The account. Matches the email login already in the app.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key. Same value as `auth.users.id` | Account id |
| email | text | no | Unique. Stored trimmed and lowercased | Login id. The same address cannot register twice |
| display_name | text | yes | | Empty until the person sets one. The app does not ask for it yet |
| created_at | timestamptz | no | | When the account was created |

### `tenant_memberships`

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| tenant_id | uuid | no | FK → `tenants.id`. Part of the primary key | Workspace |
| user_id | uuid | no | FK → `users.id`. Part of the primary key `(tenant_id, user_id)` | Member |
| role | text | no | `owner`, `editor`, or `viewer` | What this member may do in the workspace |

Index: `(user_id)` so "my workspaces" is a lookup.

### `places`

Canonical spot. One row is shared by every tenant when `owner_tenant_id` is null. A private spot is scoped to one tenant.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | Place id |
| google_place_id | text | yes | Unique when not null | Google place id (`ChIJ…`). Safe to keep indefinitely |
| google_cid | text | yes | Unique when not null. Indexed | CID parsed from a Takeout or Maps URL, used to find `google_place_id` |
| owner_tenant_id | uuid | yes | FK → `tenants.id` | Null for a public catalog place. Set for a private spot that must not leak to other tenants |
| name | text | no | | Name from the Maps URL, the share title, or the user |
| latitude | double precision | yes | Both coordinates null, or both set. Never stored as `0, 0` | WGS84 latitude. The plan's coordinate pair |
| longitude | double precision | yes | See latitude | WGS84 longitude |
| geom | geography(Point, 4326) | yes | Generated from latitude and longitude when both are set. GiST index | Distance queries. The plan called this column `location` |
| street | text | yes | | Atomic address |
| house_number | text | yes | | Atomic address |
| address_line_2 | text | yes | | Apartment, floor, or similar |
| postal_code | text | yes | | Atomic address |
| city | text | yes | | Atomic address |
| state_region | text | yes | | State, region, or province |
| country_code | char(2) | yes | ISO 3166-1 alpha-2 | Country |
| formatted_address | text | yes | | Display line. Not a substitute for the atomic fields |
| primary_category | text | yes | | One category label for display |
| categories | text[] | no | Default `{}` | Category labels from enrichment |
| website | text | yes | | From enrichment |
| phone | text | yes | | From enrichment |
| price_level | smallint | yes | | From enrichment. Meaning and range stay with the provider |
| provider_metadata | jsonb | no | Default `{}` | Cached Places API payload. Subject to Google's refresh limits |
| enriched_at | timestamptz | yes | | Last successful enrichment. Null if this place has never been enriched |
| search | tsvector | no | Generated from `name` and `formatted_address`. GIN index | The plan's full text on the place name |
| created_at | timestamptz | no | | When this catalog row was created |
| updated_at | timestamptz | no | | Last change to the catalog row |

### `pins`

One person's saved instance of a place inside a tenant.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | Pin id |
| tenant_id | uuid | no | FK → `tenants.id`. Indexed | Workspace that owns the save |
| user_id | uuid | no | FK → `users.id`. Indexed | Person who saved it. Two members of a team each get their own pin |
| place_id | uuid | yes | FK → `places.id`. Required once `import_status = enriched` | Catalog place. Null while enrichment has not resolved one |
| custom_name | text | yes | | Override. Display uses this, otherwise `places.name` |
| notes | text | no | Default `''` | The plan's note |
| visit_status | text | no | `want_to_go`, `visited`, or `favorite`. Default `want_to_go` | Personal status |
| personal_rating | smallint | yes | Null, or an integer from 1 to 5 | The plan's rating |
| visited_at | timestamptz | yes | | When the person says they went |
| source | text | no | `google_takeout`, `manual`, or `share_link` | How the pin arrived. Share sheet and paste are `share_link` |
| source_url | text | yes | | The original Maps link. The plan's `maps_url`. Empty for a manual pin that never had a link |
| import_status | text | no | `pending_enrichment`, `enriched`, or `failed` | Takeout and unresolved links stay pending until a place is attached |
| search | tsvector | no | Generated from `custom_name` and `notes`. GIN index | The plan's full text on the note |
| created_at | timestamptz | no | | When the person saved it. The plan's `saved_at` |
| updated_at | timestamptz | no | | Last edit of the personal layer |
| archived_at | timestamptz | yes | | Soft delete. A Takeout re-import must not recreate an archived pin |

Partial unique index: `(tenant_id, user_id, place_id)` where `archived_at` is null and `place_id` is not null.

Partial unique index: `(tenant_id, user_id, source_url)` where `archived_at` is null and `source_url` is not null. This is the plan's rule that a second import matches on the Maps URL.

Check: `import_status = enriched` implies `place_id` is not null.

### `lists`

A list or a sublist. Membership of pins is `list_pins`, not a column on the pin.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | List id |
| tenant_id | uuid | no | FK → `tenants.id`. Indexed | Workspace |
| created_by_user_id | uuid | no | FK → `users.id` | Who created it |
| parent_id | uuid | yes | FK → `lists.id`. The parent must itself have a null `parent_id`, and the same `tenant_id` | Sublist. One level, from the plan. Null for a top-level list |
| name | text | no | Unique among non-archived siblings in the tenant. See indexes | List name. A Takeout CSV file name becomes a top-level list |
| description | text | yes | | Optional description |
| icon | text | no | Default a pin emoji | The plan's emoji. The map marker uses it |
| color | text | yes | | Optional extra color. The emoji in `icon` is what the map draws |
| is_system | boolean | no | Default false | True for a list the app created and the person should not delete as if it were empty of meaning |
| visibility | text | no | `private`, `tenant`, `unlisted_link`, or `public`. Default `private` | Who can see the list |
| share_slug | text | yes | Unique when not null | Public or unlisted path |
| created_at | timestamptz | no | | |
| updated_at | timestamptz | no | | |
| archived_at | timestamptz | yes | | Soft delete |

Unique indexes, non-archived rows only:

- `(tenant_id, name)` where `parent_id` is null
- `(tenant_id, parent_id, name)` where `parent_id` is not null

### `list_pins`

A pin on a list. One pin may be on many lists. The plan's single `list_id` is this table.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| list_id | uuid | no | FK → `lists.id`. Part of the primary key `(list_id, pin_id)` | List |
| pin_id | uuid | no | FK → `pins.id`. Part of the primary key | Pin |
| list_note | text | yes | | Note that belongs to this list only. The pin's own `notes` stay put |
| sort_order | integer | yes | | Manual order. Null means unordered |
| added_by_user_id | uuid | no | FK → `users.id` | Who added the pin |
| added_at | timestamptz | no | | When it was added |

The pin and the list must belong to the same tenant. Enforced in the write path. A database trigger may back that up later.

### `tags`

Tags are tenant-wide labels, not a `text[]` on the pin.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | Tag id |
| tenant_id | uuid | no | FK → `tenants.id` | Workspace |
| name | text | no | | Display name. Renaming updates this row, so every pin that points here follows |
| slug | text | no | Unique `(tenant_id, slug)` | Stable key |
| color | text | yes | | Optional color |

### `pin_tags`

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| pin_id | uuid | no | FK → `pins.id`. Part of the primary key `(pin_id, tag_id)` | Pin |
| tag_id | uuid | no | FK → `tags.id`. Part of the primary key | Tag |

The tag's tenant and the pin's tenant must match.

### `list_shares`

A list shared to someone outside the ordinary tenant membership. Tenant-wide visibility uses `lists.visibility` instead.

| Column | Type | Null | Constraints | Purpose |
| --- | --- | --- | --- | --- |
| id | uuid | no | Primary key | Share id |
| list_id | uuid | no | FK → `lists.id`. Indexed | List being shared |
| user_id | uuid | yes | FK → `users.id` | Set when the invited person accepts. Null until then |
| invited_email | text | no | Stored trimmed and lowercased | Who was invited |
| permission | text | no | `view` or `edit` | What the invite allows |
| created_at | timestamptz | no | | When the invite was created |

Unique `(list_id, invited_email)`.

## Key invariants and deduplication

**Personal tenant.** Signup always creates a personal tenant and an owner membership. Solo use and team use read the same tables.

**Private versus canonical places.** `owner_tenant_id` null means any tenant may attach a pin to that place. A non-null owner means only that tenant may. Enrichment of a private place stays on that row and is not copied into the public catalog.

**Coordinates.** Latitude and longitude are both null or both set. A Takeout point at `[0, 0]` is stored as null. `geom` exists only when both coordinates exist. `needsLocation` is true when `geom` is null, and also when a pin's `place_id` is null.

**One active pin per person per place.** The partial unique index on `(tenant_id, user_id, place_id)` stops a second active pin. The same person may save the same place again only after the first pin is archived, and a re-import still will not recreate it (see below).

**Match a re-import before inserting.**

1. If `source_url` matches an active pin for that tenant and user, keep that pin. Do not change `notes`, `personal_rating`, `custom_name`, tags, or `list_pins`.
2. If `google_place_id` or `google_cid` resolves to a place that already has an active pin for that tenant and user, same rule.
3. If the only match is an archived pin, do not insert a new one.
4. Lists from the Takeout file are created when missing, and the existing pin is added to a new list only when that membership is not already there. Existing memberships stay.

**Catalog identity.** One `google_place_id` is one `places` row. One `google_cid` is one `places` row. A share link that resolves to an existing id or CID attaches to that row instead of inserting another. A private place is never merged into a canonical row by accident: merging is allowed only when `owner_tenant_id` is null on the existing row.

**Enrichment status.** `enriched` requires a `place_id`. `pending_enrichment` is for a Takeout row or a link that has a name and no resolved place. `failed` keeps the pin so the person can drop a pin by hand. Failed and pending pins are the needs-a-location queue.

**Soft delete.** Archiving a pin sets `archived_at`. It leaves the `places` row alone, because other tenants may still reference it. Archiving a list sets `archived_at` and archives its sublists. `list_pins` rows on an archived list are left in place so a restore is possible. They are hidden while the list or the pin is archived.

**Lists.** A sublist's parent is a top-level list in the same tenant. Names are unique among living siblings. Deleting a list in the product is an archive, not a hard delete, so a later Takeout import can still see that the list existed.

**Tags.** Renaming a tag updates `tags.name` and `tags.slug`. Pins keep the same `pin_tags` row. The plan's "rename updates every place" falls out of that.

**Search and distance.** Text search is the place `search` vector plus the pin `search` vector. Distance filters join pins to places and use `ST_DWithin(places.geom, …)`. A pin whose place has no `geom`, or whose `place_id` is null, stays in text, tag, rating, and list results and drops out of a distance filter.

**Map emoji.** `lists.icon` is the emoji. While a list or sublist is open, every pin on it uses that list's icon. A sublist icon wins over the parent when the pin is on the sublist. The all-pins map uses the icon only when the pin has exactly one living list membership.

## Merged changes and open questions

### Brought forward from the planning docs

From [plan.md](plan.md), [basic-idea.md](basic-idea.md), and [technical-approach.md](technical-approach.md):

| Planning field or rule | Where it lives now |
| --- | --- |
| Place name | `places.name`, overridable by `pins.custom_name` |
| Latitude, longitude, both null or both set | `places.latitude`, `places.longitude` |
| Geography point and `ST_DWithin` | `places.geom` |
| Original Maps URL, kept for Open in Google Maps | `pins.source_url` |
| Note, default empty | `pins.notes` |
| Personal rating, 1–5 or empty | `pins.personal_rating` |
| Saved-at time | `pins.created_at` |
| Full text on name and note | `places.search` and `pins.search` |
| Tags, rename-in-place | `tags` and `pin_tags` |
| List emoji, default pin emoji | `lists.icon` |
| One-level sublists | `lists.parent_id` |
| Needs a location, not a stored flag | Derived from null `geom` or null `pins.place_id` |
| Takeout file name becomes a list | A top-level `lists` row |
| Second import keeps notes, rating, tags, and list choice | Deduplication rules above |
| `[0, 0]` needs a location | Stored as null coordinates |
| Email login | `users.email`, trimmed and lowercased. The password lives in Supabase Auth |
| Do not scrape Maps HTML | Enrichment columns stay null until a Places API refresh |

### Resolved conflicts

**Single user, no owner column.** The plan said v1 has no login and no owner column. That is superseded. The app already has email registration, and this model creates a personal tenant on signup so a later team workspace does not need a migration.

**One `places` row per save.** The plan stored the Maps URL, the note, the rating, the tags, and `list_id` on `places`. Those personal fields moved to `pins`, `pin_tags`, and `list_pins`. `places` is the shared spot. `list_id` on the place is gone because one pin can be on many lists.

**`tags text[]`.** Replaced by `tags` and `pin_tags`. The GIN index on a `text[]` column is replaced by the tag tables. Filtering "pin has every selected tag" is unchanged as a query rule.

**Hard delete.** The plan deleted rows. Pins and lists are archived so a Takeout re-import does not recreate something the person removed.

**`maps_url` required.** The plan required a Maps URL on every save, because every save came from a link. `source_url` stays required for `share_link` and for Takeout rows that had a URL. A `manual` pin with no link may leave it null.

**Geography column name.** The plan named it `location`. This model names it `geom`, which is the name the multi-tenant model uses. Same type: `geography(Point, 4326)`.

**Emoji column.** The plan's required `emoji` is `lists.icon`. `color` is additional and optional.

**Sublists versus many lists.** The stories ask for sublists. The multi-tenant list model is many-to-many and has no parent. Both stay: `parent_id` is one level deep, and `list_pins` allows a pin on several lists. A sublist is not a separate table.

**Password storage.** Passwords live in Supabase Auth (`auth.users`). `public.users` has no credential columns. Deleting the auth user deletes the profile, and that delete also removes the personal workspace the user owned.

### Open questions

- **Display name.** Signup in the app collects only an email. `display_name` is nullable until a profile screen exists. The personal tenant's name uses the email until then.
- **System lists.** `is_system` is in the schema. Whether signup creates a default list, and whether that list can be renamed, is not decided.
- **Share links with no place id and no CID.** WP-11 in [plan.md](plan.md) resolves these. The parser reads a place id or a CID from the URL when it is there. Otherwise Text Search (New), field mask `places.id`, fills `google_place_id` for a public place. A private spot stays without one. Matching on name plus coordinates, without that API call, is still not a rule.
- **Price level.** The column exists. The allowed range is whatever the provider sends. No check constraint yet.
- **Team pins.** Each member has their own pin, so notes and ratings do not collide. A team list can contain another member's pin only when both are in that tenant. Whether an editor may add someone else's pin is a product rule, not a further table.
- **Sublist visibility.** A sublist has its own `visibility`. The write path should copy the parent's visibility when the sublist is created. Changing the parent later does not automatically rewrite children.
