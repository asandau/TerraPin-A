-- Tie public.users to Supabase Auth and create the personal workspace on signup.
-- Passwords stay in auth.users. This schema still has no credential columns.
--
-- The trigger runs as the function owner and bypasses row level security,
-- so a new account can insert its own profile before any session exists.
-- Authenticated clients can read their profile, their memberships, and
-- those workspaces, and can change only display_name.
-- Places, pins, lists, tags, and shares stay locked.

alter table public.users alter column id drop default;

alter table public.users
  add constraint users_id_fkey
  foreign key (id) references auth.users (id) on delete cascade;

comment on column public.users.id is
  'Same id as auth.users.id. Signup does not generate a second id.';

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  normalized_email text;
  new_tenant_id uuid;
begin
  if new.email is null or length(trim(new.email)) = 0 then
    raise exception 'email is required';
  end if;

  normalized_email := lower(trim(new.email));

  insert into public.users (id, email)
  values (new.id, normalized_email);

  insert into public.tenants (name, type)
  values (normalized_email, 'personal')
  returning id into new_tenant_id;

  insert into public.tenant_memberships (tenant_id, user_id, role)
  values (new_tenant_id, new.id, 'owner');

  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.sync_user_email()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email is distinct from old.email and new.email is not null then
    update public.users
    set email = lower(trim(new.email))
    where id = new.id;
  end if;
  return new;
end;
$$;

create trigger on_auth_user_email_updated
  after update of email on auth.users
  for each row execute function public.sync_user_email();

-- Removing an account removes the personal workspace it owned.
-- Team workspaces are left for the remaining members.
create or replace function public.delete_personal_tenant()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.tenants
  where type = 'personal'
    and id in (
      select tenant_id
      from public.tenant_memberships
      where user_id = old.id
        and role = 'owner'
    );
  return old;
end;
$$;

create trigger users_delete_personal_tenant
  before delete on public.users
  for each row execute function public.delete_personal_tenant();

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.sync_user_email() from public, anon, authenticated;
revoke all on function public.delete_personal_tenant() from public, anon, authenticated;

grant execute on function public.handle_new_user() to supabase_auth_admin;
grant execute on function public.sync_user_email() to supabase_auth_admin;
grant execute on function public.delete_personal_tenant() to supabase_auth_admin;

revoke all on table public.users from anon, authenticated;
revoke all on table public.tenants from anon, authenticated;
revoke all on table public.tenant_memberships from anon, authenticated;

grant select on table public.users to authenticated;
grant select on table public.tenants to authenticated;
grant select on table public.tenant_memberships to authenticated;
grant update (display_name) on table public.users to authenticated;

create policy users_select_own
  on public.users
  for select
  to authenticated
  using (id = (select auth.uid()));

create policy users_update_own
  on public.users
  for update
  to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy memberships_select_own
  on public.tenant_memberships
  for select
  to authenticated
  using (user_id = (select auth.uid()));

create policy tenants_select_member
  on public.tenants
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.tenant_memberships
      where tenant_memberships.tenant_id = tenants.id
        and tenant_memberships.user_id = (select auth.uid())
    )
  );
