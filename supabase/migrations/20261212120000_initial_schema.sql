-- TerraPin initial schema.
-- One database. PostGIS is enabled. needs_location is not a column:
-- it is true when a place has no geom, or a pin has no place_id.
--
-- Row level security is on and there are no client policies yet.
-- The publishable key cannot read or write these tables until auth
-- policies are added. The service role and the SQL editor still can.

create extension if not exists postgis with schema extensions;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create or replace function public.normalize_email()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.email = lower(trim(new.email));
  return new;
end;
$$;

create or replace function public.normalize_invited_email()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.invited_email = lower(trim(new.invited_email));
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- Accounts and workspaces
-- ---------------------------------------------------------------------------

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  type text not null,
  created_at timestamptz not null default now(),
  constraint tenants_type_check check (type in ('personal', 'team'))
);

create table public.users (
  id uuid primary key default gen_random_uuid(),
  email text not null,
  display_name text,
  created_at timestamptz not null default now(),
  constraint users_email_unique unique (email),
  constraint users_email_not_blank check (length(email) > 0)
);

create trigger users_normalize_email
  before insert or update of email on public.users
  for each row execute function public.normalize_email();

create table public.tenant_memberships (
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  role text not null,
  primary key (tenant_id, user_id),
  constraint tenant_memberships_role_check check (role in ('owner', 'editor', 'viewer'))
);

create index tenant_memberships_user_id_idx on public.tenant_memberships (user_id);

-- ---------------------------------------------------------------------------
-- Places
-- ---------------------------------------------------------------------------

create table public.places (
  id uuid primary key default gen_random_uuid(),
  google_place_id text,
  google_cid text,
  owner_tenant_id uuid references public.tenants (id) on delete cascade,
  name text not null,
  latitude double precision,
  longitude double precision,
  geom extensions.geography(Point, 4326) generated always as (
    case
      when latitude is null or longitude is null then null
      else extensions.st_setsrid(
        extensions.st_makepoint(longitude, latitude),
        4326
      )::extensions.geography
    end
  ) stored,
  street text,
  house_number text,
  address_line_2 text,
  postal_code text,
  city text,
  state_region text,
  country_code char(2),
  formatted_address text,
  primary_category text,
  categories text[] not null default '{}',
  website text,
  phone text,
  price_level smallint,
  provider_metadata jsonb not null default '{}'::jsonb,
  enriched_at timestamptz,
  search tsvector generated always as (
    to_tsvector(
      'simple',
      coalesce(name, '') || ' ' || coalesce(formatted_address, '')
    )
  ) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint places_google_place_id_unique unique (google_place_id),
  constraint places_google_cid_unique unique (google_cid),
  constraint places_coordinates_together check (
    (latitude is null and longitude is null)
    or (latitude is not null and longitude is not null)
  ),
  constraint places_coordinates_range check (
    latitude is null
    or (
      latitude between -90 and 90
      and longitude between -180 and 180
    )
  ),
  constraint places_not_null_island check (
    latitude is null or not (latitude = 0 and longitude = 0)
  ),
  constraint places_country_code_check check (
    country_code is null or country_code ~ '^[A-Z]{2}$'
  )
);

create index places_owner_tenant_id_idx on public.places (owner_tenant_id);
create index places_geom_idx on public.places using gist (geom);
create index places_search_idx on public.places using gin (search);

create trigger places_touch_updated_at
  before update on public.places
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Pins
-- ---------------------------------------------------------------------------

create table public.pins (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  user_id uuid not null references public.users (id) on delete cascade,
  place_id uuid references public.places (id) on delete restrict,
  custom_name text,
  notes text not null default '',
  visit_status text not null default 'want_to_go',
  personal_rating smallint,
  visited_at timestamptz,
  source text not null,
  source_url text,
  import_status text not null,
  search tsvector generated always as (
    to_tsvector(
      'simple',
      coalesce(custom_name, '') || ' ' || coalesce(notes, '')
    )
  ) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  constraint pins_visit_status_check check (
    visit_status in ('want_to_go', 'visited', 'favorite')
  ),
  constraint pins_personal_rating_check check (
    personal_rating is null or personal_rating between 1 and 5
  ),
  constraint pins_source_check check (
    source in ('google_takeout', 'manual', 'share_link')
  ),
  constraint pins_import_status_check check (
    import_status in ('pending_enrichment', 'enriched', 'failed')
  ),
  constraint pins_enriched_has_place check (
    import_status <> 'enriched' or place_id is not null
  ),
  constraint pins_share_link_has_url check (
    source <> 'share_link' or source_url is not null
  )
);

create index pins_tenant_id_idx on public.pins (tenant_id);
create index pins_user_id_idx on public.pins (user_id);
create index pins_place_id_idx on public.pins (place_id);
create index pins_search_idx on public.pins using gin (search);

create unique index pins_active_place_idx
  on public.pins (tenant_id, user_id, place_id)
  where archived_at is null and place_id is not null;

create unique index pins_active_source_url_idx
  on public.pins (tenant_id, user_id, source_url)
  where archived_at is null and source_url is not null;

create trigger pins_touch_updated_at
  before update on public.pins
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Lists
-- ---------------------------------------------------------------------------

create table public.lists (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  created_by_user_id uuid not null references public.users (id) on delete restrict,
  parent_id uuid references public.lists (id) on delete restrict,
  name text not null,
  description text,
  icon text not null default '📍',
  color text,
  is_system boolean not null default false,
  visibility text not null default 'private',
  share_slug text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  archived_at timestamptz,
  constraint lists_visibility_check check (
    visibility in ('private', 'tenant', 'unlisted_link', 'public')
  ),
  constraint lists_share_slug_unique unique (share_slug)
);

create index lists_tenant_id_idx on public.lists (tenant_id);
create index lists_created_by_user_id_idx on public.lists (created_by_user_id);
create index lists_parent_id_idx on public.lists (parent_id);

create unique index lists_active_top_level_name_idx
  on public.lists (tenant_id, name)
  where parent_id is null and archived_at is null;

create unique index lists_active_sublist_name_idx
  on public.lists (tenant_id, parent_id, name)
  where parent_id is not null and archived_at is null;

create or replace function public.lists_check_parent()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  parent_parent uuid;
  parent_tenant uuid;
begin
  if new.parent_id is null then
    return new;
  end if;

  if new.parent_id = new.id then
    raise exception 'a list cannot be its own parent';
  end if;

  select parent_id, tenant_id
    into parent_parent, parent_tenant
  from public.lists
  where id = new.parent_id;

  if not found then
    raise exception 'parent list does not exist';
  end if;

  if parent_parent is not null then
    raise exception 'sublists cannot be nested';
  end if;

  if parent_tenant is distinct from new.tenant_id then
    raise exception 'parent list is in another workspace';
  end if;

  return new;
end;
$$;

create trigger lists_check_parent
  before insert or update of parent_id, tenant_id on public.lists
  for each row execute function public.lists_check_parent();

create trigger lists_touch_updated_at
  before update on public.lists
  for each row execute function public.touch_updated_at();

create table public.list_pins (
  list_id uuid not null references public.lists (id) on delete cascade,
  pin_id uuid not null references public.pins (id) on delete cascade,
  list_note text,
  sort_order integer,
  added_by_user_id uuid not null references public.users (id) on delete restrict,
  added_at timestamptz not null default now(),
  primary key (list_id, pin_id)
);

create index list_pins_pin_id_idx on public.list_pins (pin_id);
create index list_pins_added_by_user_id_idx on public.list_pins (added_by_user_id);

create or replace function public.list_pins_same_tenant()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  list_tenant uuid;
  pin_tenant uuid;
begin
  select tenant_id into list_tenant from public.lists where id = new.list_id;
  select tenant_id into pin_tenant from public.pins where id = new.pin_id;

  if list_tenant is distinct from pin_tenant then
    raise exception 'a pin and a list must belong to the same workspace';
  end if;

  return new;
end;
$$;

create trigger list_pins_same_tenant
  before insert or update of list_id, pin_id on public.list_pins
  for each row execute function public.list_pins_same_tenant();

-- ---------------------------------------------------------------------------
-- Tags
-- ---------------------------------------------------------------------------

create table public.tags (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants (id) on delete cascade,
  name text not null,
  slug text not null,
  color text,
  constraint tags_tenant_slug_unique unique (tenant_id, slug)
);

create table public.pin_tags (
  pin_id uuid not null references public.pins (id) on delete cascade,
  tag_id uuid not null references public.tags (id) on delete cascade,
  primary key (pin_id, tag_id)
);

create index pin_tags_tag_id_idx on public.pin_tags (tag_id);

create or replace function public.pin_tags_same_tenant()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  pin_tenant uuid;
  tag_tenant uuid;
begin
  select tenant_id into pin_tenant from public.pins where id = new.pin_id;
  select tenant_id into tag_tenant from public.tags where id = new.tag_id;

  if pin_tenant is distinct from tag_tenant then
    raise exception 'a pin and a tag must belong to the same workspace';
  end if;

  return new;
end;
$$;

create trigger pin_tags_same_tenant
  before insert or update of pin_id, tag_id on public.pin_tags
  for each row execute function public.pin_tags_same_tenant();

-- ---------------------------------------------------------------------------
-- Shares
-- ---------------------------------------------------------------------------

create table public.list_shares (
  id uuid primary key default gen_random_uuid(),
  list_id uuid not null references public.lists (id) on delete cascade,
  user_id uuid references public.users (id) on delete set null,
  invited_email text not null,
  permission text not null,
  created_at timestamptz not null default now(),
  constraint list_shares_permission_check check (permission in ('view', 'edit')),
  constraint list_shares_list_email_unique unique (list_id, invited_email),
  constraint list_shares_email_not_blank check (length(invited_email) > 0)
);

create index list_shares_list_id_idx on public.list_shares (list_id);
create index list_shares_user_id_idx on public.list_shares (user_id);

create trigger list_shares_normalize_email
  before insert or update of invited_email on public.list_shares
  for each row execute function public.normalize_invited_email();

-- ---------------------------------------------------------------------------
-- Lock the publishable key out until auth policies exist
-- ---------------------------------------------------------------------------

alter table public.tenants enable row level security;
alter table public.users enable row level security;
alter table public.tenant_memberships enable row level security;
alter table public.places enable row level security;
alter table public.pins enable row level security;
alter table public.lists enable row level security;
alter table public.list_pins enable row level security;
alter table public.tags enable row level security;
alter table public.pin_tags enable row level security;
alter table public.list_shares enable row level security;
