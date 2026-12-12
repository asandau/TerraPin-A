-- Capture path: save a shared place, manage lists, import Takeout,
-- and cache geocoding. The client still cannot insert pins or places
-- directly. save_shared_place and import_takeout run as the owner.

create table public.geocode_cache (
  query text primary key,
  suggestions jsonb not null,
  fetched_at timestamptz not null default now()
);

create table public.geocode_rate (
  id integer primary key,
  last_request_at timestamptz,
  constraint geocode_rate_singleton check (id = 1)
);

insert into public.geocode_rate (id) values (1);

alter table public.geocode_cache enable row level security;
alter table public.geocode_rate enable row level security;
revoke all on public.geocode_cache from anon, authenticated;
revoke all on public.geocode_rate from anon, authenticated;

create or replace function public.save_shared_place(
  p_name text,
  p_maps_url text,
  p_latitude double precision,
  p_longitude double precision,
  p_google_place_id text,
  p_google_cid text,
  p_is_private boolean,
  p_note text,
  p_rating smallint,
  p_list_ids uuid[],
  p_tag_ids uuid[],
  p_source text default 'share_link'
) returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tenant uuid;
  v_name text := trim(coalesce(p_name, ''));
  v_url text := trim(coalesce(p_maps_url, ''));
  v_place_id text := nullif(trim(coalesce(p_google_place_id, '')), '');
  v_cid text := nullif(trim(coalesce(p_google_cid, '')), '');
  v_note text := coalesce(p_note, '');
  v_place uuid;
  v_pin uuid;
  v_existing uuid;
begin
  if v_uid is null then
    raise exception 'Log in again.';
  end if;

  select tenant_id into v_tenant
  from public.tenant_memberships
  where user_id = v_uid
    and role in ('owner', 'editor')
  order by role
  limit 1;

  if v_tenant is null then
    raise exception 'Your workspace is missing.';
  end if;

  if v_name = '' then
    raise exception 'A place needs a name.';
  end if;
  if v_url = '' then
    raise exception 'A shared place needs its Google Maps link.';
  end if;
  if p_source not in ('share_link', 'google_takeout', 'manual') then
    raise exception 'That source is not supported.';
  end if;
  if (p_latitude is null) <> (p_longitude is null) then
    raise exception 'Latitude and longitude are set together.';
  end if;
  if p_latitude is not null and (
    p_latitude < -90 or p_latitude > 90
    or p_longitude < -180 or p_longitude > 180
    or (p_latitude = 0 and p_longitude = 0)
  ) then
    raise exception 'Those coordinates are not a place.';
  end if;
  if p_rating is not null and (p_rating < 1 or p_rating > 5) then
    raise exception 'Rating is from 1 to 5.';
  end if;

  if coalesce(p_is_private, false) then
    v_place_id := null;
    v_cid := null;
  end if;

  select id into v_existing
  from public.pins
  where tenant_id = v_tenant
    and user_id = v_uid
    and archived_at is null
    and source_url = v_url
  limit 1;

  if v_existing is not null then
    return jsonb_build_object('pinId', v_existing, 'created', false);
  end if;

  if v_place_id is not null then
    select id into v_place
    from public.places
    where google_place_id = v_place_id;
  end if;

  if v_place is null and v_cid is not null then
    select id into v_place
    from public.places
    where google_cid = v_cid;
  end if;

  if v_place is null then
    begin
      insert into public.places (
        google_place_id,
        google_cid,
        owner_tenant_id,
        name,
        latitude,
        longitude
      ) values (
        v_place_id,
        v_cid,
        case when coalesce(p_is_private, false) then v_tenant else null end,
        v_name,
        p_latitude,
        p_longitude
      )
      returning id into v_place;
    exception
      when unique_violation then
        select id into v_place
        from public.places
        where (v_place_id is not null and google_place_id = v_place_id)
          or (v_cid is not null and google_cid = v_cid)
        limit 1;
        if v_place is null then
          raise;
        end if;
    end;
  end if;

  select id into v_existing
  from public.pins
  where tenant_id = v_tenant
    and user_id = v_uid
    and archived_at is null
    and place_id = v_place
  limit 1;

  if v_existing is not null then
    return jsonb_build_object('pinId', v_existing, 'created', false);
  end if;

  if p_list_ids is not null and exists (
    select 1
    from unnest(p_list_ids) as wanted (id)
    where not exists (
      select 1
      from public.lists
      where lists.id = wanted.id
        and lists.tenant_id = v_tenant
        and lists.archived_at is null
    )
  ) then
    raise exception 'That list is not in this workspace.';
  end if;

  if p_tag_ids is not null and exists (
    select 1
    from unnest(p_tag_ids) as wanted (id)
    where not exists (
      select 1
      from public.tags
      where tags.id = wanted.id
        and tags.tenant_id = v_tenant
    )
  ) then
    raise exception 'That tag is not in this workspace.';
  end if;

  insert into public.pins (
    tenant_id,
    user_id,
    place_id,
    notes,
    personal_rating,
    source,
    source_url,
    import_status
  ) values (
    v_tenant,
    v_uid,
    v_place,
    v_note,
    p_rating,
    p_source,
    v_url,
    'enriched'
  )
  returning id into v_pin;

  if p_list_ids is not null then
    insert into public.list_pins (list_id, pin_id, added_by_user_id)
    select distinct wanted.id, v_pin, v_uid
    from unnest(p_list_ids) as wanted (id);
  end if;

  if p_tag_ids is not null then
    insert into public.pin_tags (pin_id, tag_id)
    select v_pin, wanted.id
    from unnest(p_tag_ids) as wanted (id);
  end if;

  return jsonb_build_object('pinId', v_pin, 'created', true);
end;
$$;

create or replace function public.delete_list(p_list_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tenant uuid;
begin
  if v_uid is null then
    raise exception 'Log in again.';
  end if;

  select lists.tenant_id into v_tenant
  from public.lists
  join public.tenant_memberships
    on tenant_memberships.tenant_id = lists.tenant_id
  where lists.id = p_list_id
    and tenant_memberships.user_id = v_uid
    and tenant_memberships.role in ('owner', 'editor');

  if v_tenant is null then
    raise exception 'That list is not in this workspace.';
  end if;

  -- Sublists go first. parent_id does not cascade.
  delete from public.lists
  where parent_id = p_list_id
    and tenant_id = v_tenant;

  delete from public.lists
  where id = p_list_id
    and tenant_id = v_tenant;
end;
$$;

create or replace function public.import_takeout(p_rows jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_tenant uuid;
  v_row jsonb;
  v_name text;
  v_url text;
  v_note text;
  v_list_name text;
  v_list uuid;
  v_lat double precision;
  v_lng double precision;
  v_private boolean;
  v_result jsonb;
  v_imported integer := 0;
  v_kept integer := 0;
  v_lists uuid[];
begin
  if v_uid is null then
    raise exception 'Log in again.';
  end if;

  select tenant_id into v_tenant
  from public.tenant_memberships
  where user_id = v_uid
    and role in ('owner', 'editor')
  limit 1;

  if v_tenant is null then
    raise exception 'Your workspace is missing.';
  end if;

  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'Takeout import needs a list of places.';
  end if;

  for v_row in select value from jsonb_array_elements(p_rows)
  loop
    v_name := trim(coalesce(v_row->>'name', ''));
    v_url := trim(coalesce(v_row->>'mapsUrl', ''));
    v_note := coalesce(v_row->>'note', '');
    v_list_name := trim(coalesce(v_row->>'listName', ''));
    v_private := coalesce((v_row->>'isPrivate')::boolean, false);
    v_lat := nullif(v_row->>'latitude', '')::double precision;
    v_lng := nullif(v_row->>'longitude', '')::double precision;
    v_lists := '{}'::uuid[];

    if v_list_name <> '' then
      select id into v_list
      from public.lists
      where tenant_id = v_tenant
        and parent_id is null
        and archived_at is null
        and lower(name) = lower(v_list_name)
      limit 1;

      if v_list is null then
        insert into public.lists (
          tenant_id,
          created_by_user_id,
          name,
          icon
        ) values (
          v_tenant,
          v_uid,
          v_list_name,
          '📍'
        )
        returning id into v_list;
      end if;

      v_lists := array[v_list];
    end if;

    v_result := public.save_shared_place(
      v_name,
      v_url,
      v_lat,
      v_lng,
      nullif(trim(coalesce(v_row->>'googlePlaceId', '')), ''),
      nullif(trim(coalesce(v_row->>'googleCid', '')), ''),
      v_private,
      v_note,
      null,
      v_lists,
      '{}'::uuid[],
      'google_takeout'
    );

    if coalesce((v_result->>'created')::boolean, false) then
      v_imported := v_imported + 1;
    else
      v_kept := v_kept + 1;
    end if;
  end loop;

  return jsonb_build_object('imported', v_imported, 'kept', v_kept);
end;
$$;

revoke all on function public.save_shared_place(
  text, text, double precision, double precision, text, text,
  boolean, text, smallint, uuid[], uuid[], text
) from public, anon;
revoke all on function public.delete_list(uuid) from public, anon;
revoke all on function public.import_takeout(jsonb) from public, anon;

grant execute on function public.save_shared_place(
  text, text, double precision, double precision, text, text,
  boolean, text, smallint, uuid[], uuid[], text
) to authenticated;
grant execute on function public.delete_list(uuid) to authenticated;
grant execute on function public.import_takeout(jsonb) to authenticated;

grant update, delete on public.lists to authenticated;
grant update on public.tags to authenticated;

create policy lists_update_editor
  on public.lists
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = lists.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  )
  with check (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = lists.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  );

create policy lists_delete_editor
  on public.lists
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = lists.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  );

create policy tags_update_editor
  on public.tags
  for update
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = tags.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  )
  with check (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = tags.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  );
