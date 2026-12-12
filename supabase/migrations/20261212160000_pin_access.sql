-- Let a signed-in person read and edit their own pins, and the lists,
-- tags, and catalog places those pins point at.
-- Places stay read-only here. A public catalog row (no owner) is visible
-- to every signed-in person. A private place is visible to its tenant.
-- Archive is an update of archived_at. The client does not insert or
-- delete pin rows.

create policy places_select_visible
  on public.places
  for select
  to authenticated
  using (
    owner_tenant_id is null
    or exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = places.owner_tenant_id
        and tenant_memberships.user_id = (select auth.uid())
    )
  );

create policy pins_select_own
  on public.pins
  for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy pins_update_own
  on public.pins
  for update
  to authenticated
  using (user_id = (select auth.uid()))
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = pins.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
    )
  );

create policy lists_select_member
  on public.lists
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = lists.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
    )
  );

create policy lists_insert_editor
  on public.lists
  for insert
  to authenticated
  with check (
    created_by_user_id = (select auth.uid())
    and exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = lists.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  );

create policy list_pins_select_own
  on public.list_pins
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.pins
      where pins.id = list_pins.pin_id
        and pins.user_id = (select auth.uid())
    )
  );

create policy list_pins_insert_own
  on public.list_pins
  for insert
  to authenticated
  with check (
    added_by_user_id = (select auth.uid())
    and exists (
      select 1
      from public.pins
      where pins.id = list_pins.pin_id
        and pins.user_id = (select auth.uid())
    )
  );

create policy list_pins_delete_own
  on public.list_pins
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.pins
      where pins.id = list_pins.pin_id
        and pins.user_id = (select auth.uid())
    )
  );

create policy tags_select_member
  on public.tags
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = tags.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
    )
  );

create policy tags_insert_editor
  on public.tags
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = tags.tenant_id
        and tenant_memberships.user_id = (select auth.uid())
        and tenant_memberships.role in ('owner', 'editor')
    )
  );

create policy pin_tags_select_own
  on public.pin_tags
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.pins
      where pins.id = pin_tags.pin_id
        and pins.user_id = (select auth.uid())
    )
  );

create policy pin_tags_insert_own
  on public.pin_tags
  for insert
  to authenticated
  with check (
    exists (
      select 1
      from public.pins
      where pins.id = pin_tags.pin_id
        and pins.user_id = (select auth.uid())
    )
  );

create policy pin_tags_delete_own
  on public.pin_tags
  for delete
  to authenticated
  using (
    exists (
      select 1
      from public.pins
      where pins.id = pin_tags.pin_id
        and pins.user_id = (select auth.uid())
    )
  );
