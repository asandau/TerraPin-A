-- Dummy places from five shared Google Maps links.
-- Coordinates are the !3d / !4d pair from each link. The 0x…:0x… value is the
-- Google CID, not a place id, so google_place_id stays empty.
--
-- Attaches pins, lists, and tags to the earliest owner membership.
-- If the project has no owner yet, this creates a demo account first.
-- Signup trigger handle_new_user() then creates the public user, the personal
-- tenant, and the owner membership.
--
-- Demo login, once the app uses Supabase Auth:
--   email    seed@terrapin.app
--   password seed-password-123
--
-- Safe to run again. Places match on google_cid, pins match on the original
-- short link, lists match on name, tags match on slug.
--
-- Run in the Supabase SQL editor, or with the service role:
--   supabase db query --linked -f supabase/seed.sql

begin;

create temporary table seed_who (
  user_id uuid not null,
  tenant_id uuid not null
) on commit drop;

insert into auth.users (
  instance_id,
  id,
  aud,
  role,
  email,
  encrypted_password,
  email_confirmed_at,
  raw_app_meta_data,
  raw_user_meta_data,
  created_at,
  updated_at,
  confirmation_token,
  recovery_token,
  email_change_token_new,
  email_change
)
select
  '00000000-0000-0000-0000-000000000000',
  '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77',
  'authenticated',
  'authenticated',
  'seed@terrapin.app',
  extensions.crypt('seed-password-123', extensions.gen_salt('bf')),
  now(),
  '{"provider":"email","providers":["email"]}'::jsonb,
  '{"display_name":"Seed"}'::jsonb,
  now(),
  now(),
  '',
  '',
  '',
  ''
where not exists (
  select 1 from public.tenant_memberships where role = 'owner'
)
and not exists (
  select 1 from auth.users where email = 'seed@terrapin.app'
);

insert into auth.identities (
  provider_id,
  user_id,
  identity_data,
  provider,
  last_sign_in_at,
  created_at,
  updated_at
)
select
  '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77',
  '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77',
  '{"sub":"8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77","email":"seed@terrapin.app"}'::jsonb,
  'email',
  now(),
  now(),
  now()
where exists (
  select 1 from auth.users where id = '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77'
)
and not exists (
  select 1
  from auth.identities
  where provider = 'email'
    and provider_id = '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77'
);

insert into seed_who (user_id, tenant_id)
select m.user_id, m.tenant_id
from public.tenant_memberships m
join public.tenants t on t.id = m.tenant_id
where m.role = 'owner'
order by t.created_at
limit 1;

do $$
begin
  if not exists (select 1 from seed_who) then
    raise exception 'Seed could not find or create an owner membership.';
  end if;
end $$;

insert into public.places (
  google_cid,
  name,
  latitude,
  longitude,
  city,
  state_region,
  country_code,
  formatted_address,
  primary_category
)
values
  (
    '0x30da3a61c9365a0b:0x248e54e7878f327e',
    'MAYA Lifestyle Shopping Center',
    18.8019077,
    98.9675833,
    'Chiang Mai',
    'Chiang Mai',
    'TH',
    'Chiang Mai, Thailand',
    'shopping_mall'
  ),
  (
    '0x30da3ac0cb5efccd:0x9fbfb1d2cc918b06',
    'Jing Jai Market Chiang Mai',
    18.806253,
    98.9953026,
    'Chiang Mai',
    'Chiang Mai',
    'TH',
    'Chiang Mai, Thailand',
    'market'
  ),
  (
    '0x30da3a8c1eaccca9:0x45f0468a756c49e8',
    'Khao Soi Maesai',
    18.7995989,
    98.9752135,
    'Chiang Mai',
    'Chiang Mai',
    'TH',
    'Chiang Mai, Thailand',
    'restaurant'
  ),
  (
    '0x30da3a628a7efc09:0xf5ab324f73da2d39',
    'Tong Tem Toh',
    18.7966507,
    98.9677373,
    'Chiang Mai',
    'Chiang Mai',
    'TH',
    'Chiang Mai, Thailand',
    'restaurant'
  ),
  (
    '0x30da3ba4b73f9d15:0x8a08c503725b8c4d',
    'Kati Breakfast and Brunch',
    18.7880021,
    98.988719,
    'Chiang Mai',
    'Chiang Mai',
    'TH',
    'Chiang Mai, Thailand',
    'cafe'
  )
on conflict (google_cid) do update
set
  name = excluded.name,
  latitude = excluded.latitude,
  longitude = excluded.longitude,
  city = excluded.city,
  state_region = excluded.state_region,
  country_code = excluded.country_code,
  formatted_address = excluded.formatted_address,
  primary_category = excluded.primary_category,
  updated_at = now();

insert into public.lists (tenant_id, created_by_user_id, name, icon, description, visibility)
select w.tenant_id, w.user_id, 'Chiang Mai', '🏯', 'Seed list for the five sample places.', 'tenant'
from seed_who w
where not exists (
  select 1
  from public.lists l
  where l.tenant_id = w.tenant_id
    and l.parent_id is null
    and l.name = 'Chiang Mai'
    and l.archived_at is null
);

insert into public.lists (tenant_id, created_by_user_id, parent_id, name, icon, description, visibility)
select w.tenant_id, w.user_id, parent.id, 'Breakfast', '🍳', 'Morning places.', 'tenant'
from seed_who w
join public.lists parent
  on parent.tenant_id = w.tenant_id
 and parent.parent_id is null
 and parent.name = 'Chiang Mai'
 and parent.archived_at is null
where not exists (
  select 1
  from public.lists l
  where l.tenant_id = w.tenant_id
    and l.parent_id = parent.id
    and l.name = 'Breakfast'
    and l.archived_at is null
);

insert into public.lists (tenant_id, created_by_user_id, parent_id, name, icon, description, visibility)
select w.tenant_id, w.user_id, parent.id, 'Markets', '🛍️', 'Markets and shops.', 'tenant'
from seed_who w
join public.lists parent
  on parent.tenant_id = w.tenant_id
 and parent.parent_id is null
 and parent.name = 'Chiang Mai'
 and parent.archived_at is null
where not exists (
  select 1
  from public.lists l
  where l.tenant_id = w.tenant_id
    and l.parent_id = parent.id
    and l.name = 'Markets'
    and l.archived_at is null
);

insert into public.tags (tenant_id, name, slug, color)
select w.tenant_id, tag.name, tag.slug, tag.color
from seed_who w
cross join (
  values
    ('Breakfast', 'breakfast', '#E6A817'),
    ('Market', 'market', '#2F6F4E'),
    ('Shopping', 'shopping', '#3D6B99'),
    ('Noodles', 'noodles', '#B5522A')
) as tag(name, slug, color)
on conflict (tenant_id, slug) do nothing;

insert into public.pins (
  tenant_id,
  user_id,
  place_id,
  notes,
  visit_status,
  personal_rating,
  visited_at,
  source,
  source_url,
  import_status
)
select
  w.tenant_id,
  w.user_id,
  p.id,
  pin.notes,
  pin.visit_status,
  pin.personal_rating,
  pin.visited_at,
  'share_link',
  pin.source_url,
  'enriched'
from seed_who w
join (
  values
    (
      '0x30da3a61c9365a0b:0x248e54e7878f327e',
      'https://maps.app.goo.gl/z1jFmgLcmSDtkYPz6',
      'Big mall. Useful as the shopping pin.',
      'visited',
      4::smallint,
      timestamptz '2026-11-02 09:00:00+07'
    ),
    (
      '0x30da3ac0cb5efccd:0x9fbfb1d2cc918b06',
      'https://maps.app.goo.gl/PJyKa3cyB8iB1k7NA',
      'Weekend market. Still on the list to visit.',
      'want_to_go',
      null::smallint,
      null::timestamptz
    ),
    (
      '0x30da3a8c1eaccca9:0x45f0468a756c49e8',
      'https://maps.app.goo.gl/C5BFX1BhLjeLm2g6A',
      'Khao soi. The one to send people to.',
      'favorite',
      5::smallint,
      timestamptz '2026-10-18 12:30:00+07'
    ),
    (
      '0x30da3a628a7efc09:0xf5ab324f73da2d39',
      'https://maps.app.goo.gl/1SDL2aY3Ejec5v3y6',
      'Northern Thai. Good lunch after the mall.',
      'visited',
      4::smallint,
      timestamptz '2026-11-03 13:00:00+07'
    ),
    (
      '0x30da3ba4b73f9d15:0x8a08c503725b8c4d',
      'https://maps.app.goo.gl/GPgXQeeS6ECuMQ7X8',
      'Breakfast spot. Have not been yet.',
      'want_to_go',
      null::smallint,
      null::timestamptz
    )
) as pin(google_cid, source_url, notes, visit_status, personal_rating, visited_at)
  on true
join public.places p on p.google_cid = pin.google_cid
where not exists (
  select 1
  from public.pins existing
  where existing.tenant_id = w.tenant_id
    and existing.user_id = w.user_id
    and existing.source_url = pin.source_url
    and existing.archived_at is null
);

insert into public.list_pins (list_id, pin_id, sort_order, added_by_user_id)
select list_row.id, pin_row.id, membership.sort_order, w.user_id
from seed_who w
join (
  values
    ('Chiang Mai', null::text, 'https://maps.app.goo.gl/z1jFmgLcmSDtkYPz6', 1),
    ('Markets', 'Chiang Mai', 'https://maps.app.goo.gl/PJyKa3cyB8iB1k7NA', 1),
    ('Breakfast', 'Chiang Mai', 'https://maps.app.goo.gl/C5BFX1BhLjeLm2g6A', 1),
    ('Breakfast', 'Chiang Mai', 'https://maps.app.goo.gl/1SDL2aY3Ejec5v3y6', 2),
    ('Breakfast', 'Chiang Mai', 'https://maps.app.goo.gl/GPgXQeeS6ECuMQ7X8', 3)
) as membership(list_name, parent_name, source_url, sort_order)
  on true
join public.lists list_row
  on list_row.tenant_id = w.tenant_id
 and list_row.name = membership.list_name
 and list_row.archived_at is null
 and (
   (membership.parent_name is null and list_row.parent_id is null)
   or list_row.parent_id = (
     select parent.id
     from public.lists parent
     where parent.tenant_id = w.tenant_id
       and parent.parent_id is null
       and parent.name = membership.parent_name
       and parent.archived_at is null
   )
 )
join public.pins pin_row
  on pin_row.tenant_id = w.tenant_id
 and pin_row.user_id = w.user_id
 and pin_row.source_url = membership.source_url
 and pin_row.archived_at is null
on conflict (list_id, pin_id) do nothing;

insert into public.pin_tags (pin_id, tag_id)
select pin_row.id, tag_row.id
from seed_who w
join (
  values
    ('https://maps.app.goo.gl/z1jFmgLcmSDtkYPz6', 'shopping'),
    ('https://maps.app.goo.gl/PJyKa3cyB8iB1k7NA', 'market'),
    ('https://maps.app.goo.gl/C5BFX1BhLjeLm2g6A', 'noodles'),
    ('https://maps.app.goo.gl/C5BFX1BhLjeLm2g6A', 'breakfast'),
    ('https://maps.app.goo.gl/1SDL2aY3Ejec5v3y6', 'breakfast'),
    ('https://maps.app.goo.gl/GPgXQeeS6ECuMQ7X8', 'breakfast')
) as tagged(source_url, slug)
  on true
join public.pins pin_row
  on pin_row.tenant_id = w.tenant_id
 and pin_row.user_id = w.user_id
 and pin_row.source_url = tagged.source_url
 and pin_row.archived_at is null
join public.tags tag_row
  on tag_row.tenant_id = w.tenant_id
 and tag_row.slug = tagged.slug
on conflict (pin_id, tag_id) do nothing;

commit;
