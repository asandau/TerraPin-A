-- Dummy places: five shared Google Maps links, plus fifty OpenStreetMap
-- places around Chiang Mai's old city and Nimman.
-- Coordinates are the !3d / !4d pair from each link. The 0x…:0x… value is the
-- Google CID, not a place id, so google_place_id stays empty.
--
-- Attaches pins, lists, and tags to the demo account below.
-- Signup trigger handle_new_user() creates the public user, the personal
-- tenant, and the owner membership when that account is inserted.
--
-- Demo login:
--   email    seed@terrapin.app
--   password seed-password-123
--
-- Safe to run again. The demo password is reset on every run. Places match
-- on google_cid, pins match on the original short link, lists match on name,
-- tags match on slug.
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
  select 1 from auth.users where id = '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77'
)
and not exists (
  select 1 from auth.users where email = 'seed@terrapin.app'
);

update auth.users
set
  encrypted_password = extensions.crypt('seed-password-123', extensions.gen_salt('bf')),
  email_confirmed_at = coalesce(email_confirmed_at, now()),
  raw_app_meta_data = '{"provider":"email","providers":["email"]}'::jsonb,
  updated_at = now()
where email = 'seed@terrapin.app';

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
where m.user_id = '8f0a1c2e-7b34-4d5e-9a10-6c2b8e4f1a77'
  and m.role = 'owner'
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

-- Fifty more Chiang Mai places from OpenStreetMap (ODbL), around the old
-- city and Nimman. These are not Google listings: google_cid stays empty,
-- and the pin source is manual. Safe to run again. A place matches its
-- OSM id, and a pin matches the OSM link.

insert into public.lists (tenant_id, created_by_user_id, parent_id, name, icon, description, visibility)
select w.tenant_id, w.user_id, parent.id, 'Cafes', '☕', 'Coffee and co-working.', 'tenant'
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
    and l.name = 'Cafes'
    and l.archived_at is null
);

insert into public.tags (tenant_id, name, slug, color)
select w.tenant_id, tag.name, tag.slug, tag.color
from seed_who w
cross join (
  values
    ('Cafe', 'cafe', '#6F4E37'),
    ('Coffee', 'coffee', '#8B5A2B'),
    ('Coworking', 'coworking', '#3D6B99'),
    ('Thai', 'thai', '#B5522A'),
    ('Vegetarian', 'vegetarian', '#2F6F4E')
) as tag(name, slug, color)
on conflict (tenant_id, slug) do nothing;

insert into public.places (
  name, latitude, longitude, city, state_region, country_code,
  formatted_address, primary_category, provider_metadata
)
select
  v.name, v.latitude, v.longitude, 'Chiang Mai', 'Chiang Mai', 'TH',
  v.formatted_address, v.primary_category,
  jsonb_build_object('source', 'openstreetmap', 'osm_type', v.osm_type, 'osm_id', v.osm_id)
from (
  values
    ('node', '2505598103', 'Punspace Nimman', 18.793511, 98.972251, 'ถนนศิริมังคลาจารย์ ซอย 11, Chiang Mai', 'coworking'),
    ('node', '3164000393', 'Punspace Tha Phae Gate', 18.786627, 98.991338, 'ถนนราชดำเนิน ซอย 4, Chiang Mai', 'coworking'),
    ('way', '492846798', '18 Cottage', 18.792035, 98.991663, 'ถนนมูลเมือง ซอย 6, Chiang Mai', 'restaurant'),
    ('node', '11372700314', '200 แรงหมู Noodle Cafe', 18.803314, 98.970288, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '7883348785', '3 Baht Noodles', 18.801560, 99.009505, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '3117930572', 'AMM (Aung Myint Mo Kyay Oh)', 18.798672, 98.975240, 'Ratchaphruek Road, Chiang Mai', 'restaurant'),
    ('node', '14285745001', 'Begin Vegan Food', 18.792049, 98.993361, 'Chiang Mai, Thailand', 'restaurant'),
    ('way', '761867078', 'Fresh Time Vegetarian', 18.784930, 98.988601, 'ถนนพระปกเกล้า, Chiang Mai', 'restaurant'),
    ('way', '492846789', 'RAD RABBIT VEGAN PIZZERIA', 18.793860, 98.992134, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '10028765917', 'Vegan Meals', 18.789954, 98.991902, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '6003759985', '9 Gao Cafe', 18.798164, 98.967583, 'ถนนนิมมานเหมินทร์ ซอย 9, Chiang Mai', 'restaurant'),
    ('node', '11369869429', 'Air''s Kitchen and Cafe', 18.792381, 98.982185, 'ถนนสิงหราช, Chiang Mai', 'restaurant'),
    ('node', '13908740201', 'Aob-Sook', 18.789192, 98.995366, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '5258746823', 'Art Cafe', 18.787859, 98.993945, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '2527662833', 'Akha Ama', 18.803225, 98.980024, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '13202532002', 'Akha Ama (The New Original)', 18.793997, 98.992598, 'ถนนมูลเมือง ซอย 9, Chiang Mai', 'cafe'),
    ('node', '2404044286', 'Akha Ama Phrasingh', 18.788430, 98.983215, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '7051181026', 'Caliente Coffee Roasters', 18.775666, 98.977061, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '13411757456', 'Coffee Deve Roaster', 18.814919, 98.982239, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '12591619151', 'First Officer Coffee Roasters', 18.785741, 98.970399, 'Chiang Mai, Thailand', 'cafe'),
    ('way', '492846792', 'Graph Coffee', 18.791578, 98.991560, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '2466401386', 'NAP''S Coffee Roaster', 18.789574, 98.984984, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '4655307491', 'Ponganes Coffee Roasters', 18.790666, 98.984241, 'ถนนสิงหราช ซอย1, Chiang Mai', 'cafe'),
    ('node', '13245304702', 'Refine Coffee Roaster', 18.795258, 98.996167, 'ถนน เมืองสมุทร, Chiang Mai', 'cafe'),
    ('node', '11254991103', 'TJ Coffee Roaster', 18.776248, 98.986341, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '11786207667', 'The Baristro Coffee Roaster', 18.817119, 98.999205, 'ถนน ป่าตัน, Chiang Mai', 'cafe'),
    ('node', '13944613858', '2StreetCoffeeCrew', 18.813461, 98.968933, 'Chiang Mai, Thailand', 'cafe'),
    ('node', '14076093801', '8 Lot of Taste', 18.799281, 98.966947, 'Nimmanahaeminda Road, Chiang Mai', 'cafe'),
    ('node', '14061431101', '97% Nothing But Cocoa', 18.789524, 98.983675, 'Chiang Mai, Thailand', 'cafe'),
    ('way', '812718131', 'Agri Chapter : Art Farmer', 18.791344, 98.960325, 'Suthep Rd., Chiang Mai', 'restaurant'),
    ('node', '2631868033', 'Anchan Noodle', 18.794229, 98.972552, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '2648502951', 'Auf der Au Garden Restaurant & Bistro', 18.775883, 99.008052, 'Rat Uthit Road, Chiang Mai', 'restaurant'),
    ('way', '482772359', 'Bier Stube', 18.786394, 98.992926, '319 Mun Mueang Rd, Tambon Si Phum, Amphoe Mueang Chiang Mai, Chang Wat Chiang Mai 50100, Chiang Mai', 'restaurant'),
    ('way', '623146118', 'Bird''s Nest Cafe', 18.792802, 98.980169, 'Singharat Soi 3, Chiang Mai', 'restaurant'),
    ('way', '259707860', 'Blue Diamond The Breakfast Club', 18.793899, 98.991424, 'ถนนมูลเมือง ซอย 7ก, Chiang Mai', 'restaurant'),
    ('node', '4430796190', 'Cat House', 18.792584, 98.995086, 'Chiang Mai, Thailand', 'restaurant'),
    ('node', '13865720201', 'Thai style noodles and rice', 18.790102, 99.001682, 'Chiang Mai, Thailand', 'food_court'),
    ('way', '494956275', 'Anusarn Market', 18.782566, 99.001506, 'Chiang Mai, Thailand', 'marketplace'),
    ('node', '4596413943', 'Bibie', 18.796795, 98.965968, 'Chiang Mai, Thailand', 'coworking'),
    ('way', '421103334', 'Boreboom Market', 18.815128, 98.982431, 'Chiang Mai, Thailand', 'marketplace'),
    ('way', '103814235', 'Changpuak Market', 18.796239, 98.985828, 'Chiang Mai, Thailand', 'marketplace'),
    ('way', '330876354', 'Chiang Mai Gate Food Market', 18.781271, 98.988458, 'ถนนบำรุงบุรี, Chiang Mai', 'marketplace'),
    ('way', '107940199', 'Chiang Mai Gate Market', 18.781791, 98.988406, 'Chiang Mai, Thailand', 'marketplace'),
    ('node', '3394777456', 'Co-working cafe', 18.808641, 99.002891, 'Chiang Mai, Thailand', 'coworking'),
    ('node', '6077929085', 'Co-working space with garden', 18.793513, 98.986687, 'Chiang Mai, Thailand', 'coworking'),
    ('node', '12224171159', 'Farmers market', 18.791481, 98.959835, 'Chiang Mai, Thailand', 'marketplace'),
    ('node', '5606185823', 'Fruit market', 18.790938, 99.000739, 'Chiang Mai, Thailand', 'marketplace'),
    ('way', '314669369', 'Jet Yod Plaza', 18.807950, 98.964088, 'Chiang Mai, Thailand', 'marketplace'),
    ('way', '97923157', 'Lanna Square Market', 18.791090, 98.991120, 'Chiang Mai, Thailand', 'food_court'),
    ('node', '4875217626', 'The Plaza Food Court', 18.786107, 99.000415, 'Chiang Mai, Thailand', 'food_court')
) as v(osm_type, osm_id, name, latitude, longitude, formatted_address, primary_category)
where not exists (
  select 1
  from public.places p
  where p.provider_metadata->>'source' = 'openstreetmap'
    and p.provider_metadata->>'osm_type' = v.osm_type
    and p.provider_metadata->>'osm_id' = v.osm_id
);

insert into public.pins (
  tenant_id, user_id, place_id, notes, visit_status, personal_rating,
  visited_at, source, source_url, import_status
)
select
  w.tenant_id, w.user_id, p.id, pin.notes, pin.visit_status, pin.personal_rating,
  pin.visited_at, 'manual',
  'https://www.openstreetmap.org/' || pin.osm_type || '/' || pin.osm_id,
  'enriched'
from seed_who w
join (
  values
    ('node', '2505598103', 'Day pass. Good for co-working.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '3164000393', 'Quiet desks. Fast wifi.', 'visited', 4::smallint, timestamptz '2026-10-02 12:00:00+07'),
    ('way', '492846798', 'Khao soi and noodles. Worth a detour.', 'favorite', 5::smallint, timestamptz '2026-10-03 12:00:00+07'),
    ('node', '11372700314', 'Khao soi and noodles. Worth a detour.', 'visited', 3::smallint, timestamptz '2026-10-04 12:00:00+07'),
    ('node', '7883348785', 'Khao soi and noodles. Worth a detour.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '3117930572', 'Khao soi and noodles. Worth a detour.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '14285745001', 'Vegetarian menu. Mild spice.', 'visited', 3::smallint, timestamptz '2026-10-07 12:00:00+07'),
    ('way', '761867078', 'Khao soi and noodles. Worth a detour.', 'favorite', 4::smallint, timestamptz '2026-10-08 12:00:00+07'),
    ('way', '492846789', 'Vegetarian menu. Mild spice.', 'visited', 5::smallint, timestamptz '2026-10-09 12:00:00+07'),
    ('node', '10028765917', 'Breakfast spot. Outdoor seats.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '6003759985', 'Dinner. Book ahead on Friday.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '11369869429', 'Rich curry. Ask for medium spice.', 'visited', 5::smallint, timestamptz '2026-10-12 12:00:00+07'),
    ('node', '13908740201', 'Window seat. Quiet enough for a laptop.', 'favorite', 3::smallint, timestamptz '2026-10-13 12:00:00+07'),
    ('node', '5258746823', 'Casual lunch. Share a few dishes.', 'visited', 4::smallint, timestamptz '2026-10-14 12:00:00+07'),
    ('node', '2527662833', 'Strong coffee. No laptop space.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '13202532002', 'Breakfast spot. Outdoor seats.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '2404044286', 'Laptop friendly. Stay as long as you like.', 'visited', 4::smallint, timestamptz '2026-10-17 12:00:00+07'),
    ('node', '7051181026', 'Casual lunch. Share a few dishes.', 'favorite', 5::smallint, timestamptz '2026-10-18 12:00:00+07'),
    ('node', '13411757456', 'Window seat. Quiet enough for a laptop.', 'visited', 3::smallint, timestamptz '2026-10-19 12:00:00+07'),
    ('node', '12591619151', 'Good for co-working. Reliable wifi.', 'want_to_go', null::smallint, null::timestamptz),
    ('way', '492846792', 'Strong coffee. No laptop space.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '2466401386', 'Breakfast spot. Outdoor seats.', 'visited', 3::smallint, timestamptz '2026-10-22 12:00:00+07'),
    ('node', '4655307491', 'Laptop friendly. Stay as long as you like.', 'favorite', 4::smallint, timestamptz '2026-10-23 12:00:00+07'),
    ('node', '13245304702', 'Quiet corner. Good for reading.', 'visited', 5::smallint, timestamptz '2026-10-24 12:00:00+07'),
    ('node', '11254991103', 'Window seat. Quiet enough for a laptop.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '11786207667', 'Good for co-working. Reliable wifi.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '13944613858', 'Strong coffee. No laptop space.', 'visited', 5::smallint, timestamptz '2026-10-27 12:00:00+07'),
    ('node', '14076093801', 'Breakfast spot. Outdoor seats.', 'favorite', 3::smallint, timestamptz '2026-10-01 12:00:00+07'),
    ('node', '14061431101', 'Laptop friendly. Stay as long as you like.', 'visited', 4::smallint, timestamptz '2026-10-02 12:00:00+07'),
    ('way', '812718131', 'Casual lunch. Share a few dishes.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '2631868033', 'Khao soi and noodles. Worth a detour.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '2648502951', 'Rich curry. Ask for medium spice.', 'visited', 4::smallint, timestamptz '2026-10-05 12:00:00+07'),
    ('way', '482772359', 'Northern Thai. Best at lunch.', 'favorite', 5::smallint, timestamptz '2026-10-06 12:00:00+07'),
    ('way', '623146118', 'Casual lunch. Share a few dishes.', 'visited', 3::smallint, timestamptz '2026-10-07 12:00:00+07'),
    ('way', '259707860', 'Dinner. Book ahead on Friday.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '4430796190', 'Rich curry. Ask for medium spice.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '13865720201', 'Khao soi and noodles. Worth a detour.', 'visited', 3::smallint, timestamptz '2026-10-10 12:00:00+07'),
    ('way', '494956275', 'Local market. Good for a slow walk.', 'favorite', 4::smallint, timestamptz '2026-10-11 12:00:00+07'),
    ('node', '4596413943', 'Laptop tables by the window.', 'visited', 5::smallint, timestamptz '2026-10-12 12:00:00+07'),
    ('way', '421103334', 'Weekend market. Go early.', 'want_to_go', null::smallint, null::timestamptz),
    ('way', '103814235', 'Local market. Good for a slow walk.', 'want_to_go', null::smallint, null::timestamptz),
    ('way', '330876354', 'Evening stalls. Cash is easier.', 'visited', 5::smallint, timestamptz '2026-10-15 12:00:00+07'),
    ('way', '107940199', 'Weekend market. Go early.', 'favorite', 3::smallint, timestamptz '2026-10-16 12:00:00+07'),
    ('node', '3394777456', 'Quiet desks. Fast wifi.', 'visited', 4::smallint, timestamptz '2026-10-17 12:00:00+07'),
    ('node', '6077929085', 'Laptop tables by the window.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '12224171159', 'Weekend market. Go early.', 'want_to_go', null::smallint, null::timestamptz),
    ('node', '5606185823', 'Local market. Good for a slow walk.', 'visited', 4::smallint, timestamptz '2026-10-20 12:00:00+07'),
    ('way', '314669369', 'Evening stalls. Cash is easier.', 'favorite', 5::smallint, timestamptz '2026-10-21 12:00:00+07'),
    ('way', '97923157', 'Northern Thai. Best at lunch.', 'visited', 3::smallint, timestamptz '2026-10-22 12:00:00+07'),
    ('node', '4875217626', 'Casual lunch. Share a few dishes.', 'want_to_go', null::smallint, null::timestamptz)
) as pin(osm_type, osm_id, notes, visit_status, personal_rating, visited_at)
  on true
join public.places p
  on p.provider_metadata->>'source' = 'openstreetmap'
 and p.provider_metadata->>'osm_type' = pin.osm_type
 and p.provider_metadata->>'osm_id' = pin.osm_id
where not exists (
  select 1
  from public.pins existing
  where existing.tenant_id = w.tenant_id
    and existing.user_id = w.user_id
    and existing.source_url = 'https://www.openstreetmap.org/' || pin.osm_type || '/' || pin.osm_id
    and existing.archived_at is null
);

insert into public.list_pins (list_id, pin_id, sort_order, added_by_user_id)
select list_row.id, pin_row.id, membership.sort_order, w.user_id
from seed_who w
join (
  values
    ('Cafes', 'Chiang Mai', 'node', '2505598103', 1),
    ('Cafes', 'Chiang Mai', 'node', '3164000393', 2),
    ('Chiang Mai', null::text, 'way', '492846798', 3),
    ('Chiang Mai', null::text, 'node', '11372700314', 4),
    ('Chiang Mai', null::text, 'node', '7883348785', 5),
    ('Chiang Mai', null::text, 'node', '3117930572', 6),
    ('Chiang Mai', null::text, 'node', '14285745001', 7),
    ('Chiang Mai', null::text, 'way', '761867078', 8),
    ('Chiang Mai', null::text, 'way', '492846789', 9),
    ('Cafes', 'Chiang Mai', 'node', '10028765917', 10),
    ('Chiang Mai', null::text, 'node', '6003759985', 11),
    ('Chiang Mai', null::text, 'node', '11369869429', 12),
    ('Cafes', 'Chiang Mai', 'node', '13908740201', 13),
    ('Chiang Mai', null::text, 'node', '5258746823', 14),
    ('Cafes', 'Chiang Mai', 'node', '2527662833', 15),
    ('Cafes', 'Chiang Mai', 'node', '13202532002', 16),
    ('Cafes', 'Chiang Mai', 'node', '2404044286', 17),
    ('Chiang Mai', null::text, 'node', '7051181026', 18),
    ('Cafes', 'Chiang Mai', 'node', '13411757456', 19),
    ('Cafes', 'Chiang Mai', 'node', '12591619151', 20),
    ('Cafes', 'Chiang Mai', 'way', '492846792', 21),
    ('Cafes', 'Chiang Mai', 'node', '2466401386', 22),
    ('Cafes', 'Chiang Mai', 'node', '4655307491', 23),
    ('Cafes', 'Chiang Mai', 'node', '13245304702', 24),
    ('Cafes', 'Chiang Mai', 'node', '11254991103', 25),
    ('Cafes', 'Chiang Mai', 'node', '11786207667', 26),
    ('Cafes', 'Chiang Mai', 'node', '13944613858', 27),
    ('Cafes', 'Chiang Mai', 'node', '14076093801', 28),
    ('Cafes', 'Chiang Mai', 'node', '14061431101', 29),
    ('Chiang Mai', null::text, 'way', '812718131', 30),
    ('Chiang Mai', null::text, 'node', '2631868033', 31),
    ('Chiang Mai', null::text, 'node', '2648502951', 32),
    ('Chiang Mai', null::text, 'way', '482772359', 33),
    ('Chiang Mai', null::text, 'way', '623146118', 34),
    ('Chiang Mai', null::text, 'way', '259707860', 35),
    ('Chiang Mai', null::text, 'node', '4430796190', 36),
    ('Chiang Mai', null::text, 'node', '13865720201', 37),
    ('Markets', 'Chiang Mai', 'way', '494956275', 38),
    ('Cafes', 'Chiang Mai', 'node', '4596413943', 39),
    ('Markets', 'Chiang Mai', 'way', '421103334', 40),
    ('Markets', 'Chiang Mai', 'way', '103814235', 41),
    ('Markets', 'Chiang Mai', 'way', '330876354', 42),
    ('Markets', 'Chiang Mai', 'way', '107940199', 43),
    ('Cafes', 'Chiang Mai', 'node', '3394777456', 44),
    ('Cafes', 'Chiang Mai', 'node', '6077929085', 45),
    ('Markets', 'Chiang Mai', 'node', '12224171159', 46),
    ('Markets', 'Chiang Mai', 'node', '5606185823', 47),
    ('Markets', 'Chiang Mai', 'way', '314669369', 48),
    ('Chiang Mai', null::text, 'way', '97923157', 49),
    ('Chiang Mai', null::text, 'node', '4875217626', 50)
) as membership(list_name, parent_name, osm_type, osm_id, sort_order)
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
 and pin_row.source_url = 'https://www.openstreetmap.org/' || membership.osm_type || '/' || membership.osm_id
 and pin_row.archived_at is null
on conflict (list_id, pin_id) do nothing;

insert into public.pin_tags (pin_id, tag_id)
select pin_row.id, tag_row.id
from seed_who w
join (
  values
    ('node', '2505598103', 'coworking'),
    ('node', '2505598103', 'cafe'),
    ('node', '3164000393', 'coworking'),
    ('node', '3164000393', 'cafe'),
    ('way', '492846798', 'noodles'),
    ('way', '492846798', 'thai'),
    ('node', '11372700314', 'noodles'),
    ('node', '11372700314', 'thai'),
    ('node', '7883348785', 'noodles'),
    ('node', '7883348785', 'thai'),
    ('node', '3117930572', 'noodles'),
    ('node', '3117930572', 'thai'),
    ('node', '14285745001', 'vegetarian'),
    ('node', '14285745001', 'thai'),
    ('way', '761867078', 'noodles'),
    ('way', '761867078', 'vegetarian'),
    ('way', '761867078', 'thai'),
    ('way', '492846789', 'vegetarian'),
    ('way', '492846789', 'thai'),
    ('node', '10028765917', 'cafe'),
    ('node', '10028765917', 'coffee'),
    ('node', '10028765917', 'vegetarian'),
    ('node', '10028765917', 'thai'),
    ('node', '10028765917', 'breakfast'),
    ('node', '6003759985', 'thai'),
    ('node', '6003759985', 'breakfast'),
    ('node', '11369869429', 'thai'),
    ('node', '11369869429', 'breakfast'),
    ('node', '13908740201', 'cafe'),
    ('node', '13908740201', 'coffee'),
    ('node', '13908740201', 'breakfast'),
    ('node', '5258746823', 'thai'),
    ('node', '5258746823', 'breakfast'),
    ('node', '2527662833', 'cafe'),
    ('node', '2527662833', 'coffee'),
    ('node', '2527662833', 'breakfast'),
    ('node', '13202532002', 'cafe'),
    ('node', '13202532002', 'coffee'),
    ('node', '13202532002', 'breakfast'),
    ('node', '2404044286', 'cafe'),
    ('node', '2404044286', 'coffee'),
    ('node', '2404044286', 'breakfast'),
    ('node', '7051181026', 'thai'),
    ('node', '13411757456', 'cafe'),
    ('node', '13411757456', 'coffee'),
    ('node', '13411757456', 'breakfast'),
    ('node', '12591619151', 'cafe'),
    ('node', '12591619151', 'coffee'),
    ('node', '12591619151', 'breakfast'),
    ('way', '492846792', 'cafe'),
    ('way', '492846792', 'coffee'),
    ('way', '492846792', 'breakfast'),
    ('node', '2466401386', 'cafe'),
    ('node', '2466401386', 'coffee'),
    ('node', '2466401386', 'breakfast'),
    ('node', '4655307491', 'cafe'),
    ('node', '4655307491', 'coffee'),
    ('node', '4655307491', 'breakfast'),
    ('node', '13245304702', 'cafe'),
    ('node', '13245304702', 'coffee'),
    ('node', '13245304702', 'breakfast'),
    ('node', '11254991103', 'cafe'),
    ('node', '11254991103', 'coffee'),
    ('node', '11254991103', 'breakfast'),
    ('node', '11786207667', 'cafe'),
    ('node', '11786207667', 'coffee'),
    ('node', '11786207667', 'breakfast'),
    ('node', '13944613858', 'cafe'),
    ('node', '13944613858', 'coffee'),
    ('node', '13944613858', 'breakfast'),
    ('node', '14076093801', 'cafe'),
    ('node', '14076093801', 'coffee'),
    ('node', '14076093801', 'breakfast'),
    ('node', '14061431101', 'cafe'),
    ('node', '14061431101', 'coffee'),
    ('node', '14061431101', 'breakfast'),
    ('way', '812718131', 'thai'),
    ('node', '2631868033', 'noodles'),
    ('node', '2631868033', 'thai'),
    ('node', '2648502951', 'thai'),
    ('way', '482772359', 'thai'),
    ('way', '482772359', 'breakfast'),
    ('way', '623146118', 'thai'),
    ('way', '623146118', 'breakfast'),
    ('way', '259707860', 'thai'),
    ('way', '259707860', 'breakfast'),
    ('node', '4430796190', 'thai'),
    ('node', '4430796190', 'breakfast'),
    ('node', '13865720201', 'noodles'),
    ('node', '13865720201', 'thai'),
    ('way', '494956275', 'market'),
    ('way', '494956275', 'shopping'),
    ('node', '4596413943', 'coworking'),
    ('node', '4596413943', 'cafe'),
    ('way', '421103334', 'market'),
    ('way', '421103334', 'shopping'),
    ('way', '103814235', 'market'),
    ('way', '103814235', 'shopping'),
    ('way', '330876354', 'market'),
    ('way', '330876354', 'shopping'),
    ('way', '107940199', 'market'),
    ('way', '107940199', 'shopping'),
    ('node', '3394777456', 'coworking'),
    ('node', '3394777456', 'cafe'),
    ('node', '6077929085', 'coworking'),
    ('node', '6077929085', 'cafe'),
    ('node', '12224171159', 'market'),
    ('node', '12224171159', 'shopping'),
    ('node', '5606185823', 'market'),
    ('node', '5606185823', 'shopping'),
    ('way', '314669369', 'market'),
    ('way', '314669369', 'shopping'),
    ('way', '97923157', 'thai'),
    ('node', '4875217626', 'thai')
) as tagged(osm_type, osm_id, slug)
  on true
join public.pins pin_row
  on pin_row.tenant_id = w.tenant_id
 and pin_row.user_id = w.user_id
 and pin_row.source_url = 'https://www.openstreetmap.org/' || tagged.osm_type || '/' || tagged.osm_id
 and pin_row.archived_at is null
join public.tags tag_row
  on tag_row.tenant_id = w.tenant_id
 and tag_row.slug = tagged.slug
on conflict (pin_id, tag_id) do nothing;

commit;
