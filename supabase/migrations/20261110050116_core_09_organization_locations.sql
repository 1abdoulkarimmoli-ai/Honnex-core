-- HOMNEX CORE 1.2 — 09 : établissements + droits limités à un établissement (additif)
alter table public.audit_events drop constraint if exists audit_events_event_type_check;
alter table public.audit_events add constraint audit_events_event_type_check check (event_type in (
  'organization.created','organization.updated',
  'invitation.created','invitation.accepted','invitation.declined','invitation.revoked',
  'member.added','member.role_changed','member.removed','member.left',
  'member.position_changed','member.permission_changed',
  'location.created','location.updated','location.deactivated'
));

create table public.organization_locations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 2 and 80 and name !~* '(https?://|www\.|://)'),
  kind text not null default 'STORE' check (kind in ('HQ','STORE','WAREHOUSE','AGENCY','OTHER')),
  city text check (city is null or char_length(city) <= 80),
  address text check (address is null or char_length(address) <= 200),
  is_active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (organization_id, id)
);
create unique index organization_locations_name_uq on public.organization_locations (organization_id, lower(name));
create trigger organization_locations_touch_updated_at before update on public.organization_locations
  for each row execute function core_private.touch_updated_at();

alter table public.member_roles add column location_id uuid;
alter table public.member_roles add constraint member_roles_location_fk
  foreign key (organization_id, location_id) references public.organization_locations(organization_id, id) on delete restrict;

create or replace function core_private.guard_member_roles()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_role public.roles; v_base text;
begin
  select * into v_role from public.roles r where r.id = new.role_id;
  if v_role.id is null or not (v_role.is_system or v_role.organization_id = new.organization_id) then
    raise exception 'role_not_in_organization' using errcode = '23514';
  end if;
  select m.role into v_base from public.organization_members m
   where m.organization_id = new.organization_id and m.user_id = new.user_id;
  if v_role.code = 'FOUNDER' and v_base is distinct from 'OWNER' then
    raise exception 'founder_role_reserved' using errcode = '23514';
  end if;
  if new.location_id is not null and v_role.code in ('FOUNDER','DIRECTOR') then
    raise exception 'global_role_cannot_be_scoped' using errcode = '23514';
  end if;
  return new;
end $$;

create or replace function core_private.has_permission(p_org uuid, p_perm text, p_loc uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_base text; v_effect text;
begin
  if v_uid is null or p_perm is null then return false; end if;
  select m.role into v_base from public.organization_members m where m.organization_id = p_org and m.user_id = v_uid;
  if v_base is null then return false; end if;
  if not exists (select 1 from public.permissions p where p.code = p_perm) then return false; end if;
  if v_base = 'OWNER' then return true; end if;
  select mp.effect into v_effect from public.member_permissions mp
   where mp.organization_id = p_org and mp.user_id = v_uid and mp.permission = p_perm;
  if v_effect = 'deny' then return false; end if;
  if v_effect = 'allow' then return true; end if;
  return exists (
    select 1 from public.member_roles mr join public.role_permissions rp on rp.role_id = mr.role_id
    where mr.organization_id = p_org and mr.user_id = v_uid and rp.permission = p_perm
      and (mr.location_id is null or mr.location_id = p_loc));
end $$;

create or replace function core_private.has_permission(p_org uuid, p_perm text)
returns boolean language sql stable security definer set search_path = '' as $$
  select core_private.has_permission(p_org, p_perm, null::uuid)
$$;

revoke all on function core_private.has_permission(uuid, text, uuid) from public, anon;
grant execute on function core_private.has_permission(uuid, text, uuid) to authenticated;

alter table public.organization_locations enable row level security;
create policy organization_locations_select on public.organization_locations
  for select to authenticated
  using (
    core_private.is_member(organization_id)
    and (core_private.has_permission(organization_id, 'locations.view')
         or exists (select 1 from public.member_roles mr
                    where mr.organization_id = organization_locations.organization_id
                      and mr.user_id = core_private.current_uid()
                      and mr.location_id = organization_locations.id))
  );
revoke all on public.organization_locations from anon, authenticated;
grant select on public.organization_locations to authenticated;

create or replace function public.create_location(p_org uuid, p_name text, p_kind text default 'STORE', p_city text default null, p_address text default null)
returns public.organization_locations language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_loc public.organization_locations;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'locations.manage') then raise exception 'access_denied' using errcode = '42501'; end if;
  if char_length(v_name) not between 2 and 80 then raise exception 'invalid_name' using errcode = '22023'; end if;
  if v_name ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
  if p_kind is null or p_kind not in ('HQ','STORE','WAREHOUSE','AGENCY','OTHER') then raise exception 'invalid_kind' using errcode = '22023'; end if;
  if (select count(*) from public.organization_locations l where l.organization_id = p_org) >= 50 then
    raise exception 'location_limit_reached' using errcode = '54000';
  end if;
  begin
    insert into public.organization_locations (organization_id, name, kind, city, address, created_by)
    values (p_org, v_name, p_kind, nullif(btrim(coalesce(p_city, '')), ''), nullif(btrim(coalesce(p_address, '')), ''), core_private.current_uid())
    returning * into v_loc;
  exception when unique_violation then
    raise exception 'location_name_taken' using errcode = '23505';
  end;
  perform core_private.log_event(p_org, 'location.created', null, jsonb_build_object('location_id', v_loc.id, 'kind', v_loc.kind));
  return v_loc;
end $$;

create or replace function public.update_location(p_org uuid, p_location uuid, p_name text, p_kind text, p_city text default null, p_address text default null)
returns public.organization_locations language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_loc public.organization_locations;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'locations.manage') then raise exception 'access_denied' using errcode = '42501'; end if;
  if char_length(v_name) not between 2 and 80 then raise exception 'invalid_name' using errcode = '22023'; end if;
  if v_name ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
  if p_kind is null or p_kind not in ('HQ','STORE','WAREHOUSE','AGENCY','OTHER') then raise exception 'invalid_kind' using errcode = '22023'; end if;
  begin
    update public.organization_locations l
       set name = v_name, kind = p_kind, city = nullif(btrim(coalesce(p_city, '')), ''), address = nullif(btrim(coalesce(p_address, '')), '')
     where l.id = p_location and l.organization_id = p_org returning * into v_loc;
  exception when unique_violation then
    raise exception 'location_name_taken' using errcode = '23505';
  end;
  if v_loc.id is null then raise exception 'location_not_found' using errcode = '22023'; end if;
  perform core_private.log_event(p_org, 'location.updated', null, jsonb_build_object('location_id', v_loc.id));
  return v_loc;
end $$;

create or replace function public.set_location_active(p_org uuid, p_location uuid, p_active boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'locations.manage') then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_active is null then raise exception 'invalid_effect' using errcode = '22023'; end if;
  update public.organization_locations l set is_active = p_active
   where l.id = p_location and l.organization_id = p_org returning l.id into v_id;
  if v_id is null then raise exception 'location_not_found' using errcode = '22023'; end if;
  perform core_private.log_event(p_org, case when p_active then 'location.updated' else 'location.deactivated' end, null,
    jsonb_build_object('location_id', v_id, 'active', p_active));
end $$;

create or replace function public.list_locations(p_org uuid)
returns table (id uuid, name text, kind text, city text, address text, is_active boolean)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_all boolean;
begin
  if not core_private.is_member(p_org) then raise exception 'access_denied' using errcode = '42501'; end if;
  v_all := core_private.has_permission(p_org, 'locations.view');
  return query
    select l.id, l.name, l.kind, l.city, l.address, l.is_active
    from public.organization_locations l
    where l.organization_id = p_org
      and (v_all or exists (select 1 from public.member_roles mr
                            where mr.organization_id = p_org and mr.user_id = core_private.current_uid() and mr.location_id = l.id))
    order by l.created_at;
end $$;

drop function if exists public.assign_member_role(uuid, uuid, uuid);
create or replace function public.assign_member_role(p_org uuid, p_user uuid, p_role_id uuid, p_location uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_target_base text; v_role public.roles; v_old_role uuid; v_old_loc uuid;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'permissions.manage') then raise exception 'access_denied' using errcode = '42501'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select m.role into v_target_base from public.organization_members m where m.organization_id = p_org and m.user_id = p_user;
  if v_target_base is null then raise exception 'member_not_found' using errcode = '22023'; end if;
  if v_target_base = 'OWNER' then raise exception 'owner_position_fixed' using errcode = '42501'; end if;
  select * into v_role from public.roles r where r.id = p_role_id and (r.is_system or r.organization_id = p_org);
  if v_role.id is null then raise exception 'role_not_found' using errcode = '22023'; end if;
  if v_role.code = 'FOUNDER' then raise exception 'founder_role_reserved' using errcode = '42501'; end if;
  if p_location is not null then
    if v_role.code = 'DIRECTOR' then raise exception 'global_role_cannot_be_scoped' using errcode = '22023'; end if;
    if not exists (select 1 from public.organization_locations l where l.id = p_location and l.organization_id = p_org and l.is_active) then
      raise exception 'location_not_found' using errcode = '22023';
    end if;
  end if;
  select mr.role_id, mr.location_id into v_old_role, v_old_loc from public.member_roles mr where mr.organization_id = p_org and mr.user_id = p_user;
  if v_old_role = p_role_id and v_old_loc is not distinct from p_location then return; end if;
  insert into public.member_roles (organization_id, user_id, role_id, location_id, assigned_by)
  values (p_org, p_user, p_role_id, p_location, core_private.current_uid())
  on conflict (organization_id, user_id) do update
    set role_id = excluded.role_id, location_id = excluded.location_id, assigned_by = excluded.assigned_by;
  perform core_private.log_event(p_org, 'member.position_changed', p_user,
    jsonb_build_object('from_role_id', v_old_role, 'to_role_id', p_role_id, 'location_id', p_location));
end $$;

drop function if exists public.list_member_positions(uuid);
create or replace function public.list_member_positions(p_org uuid)
returns table (user_id uuid, role_id uuid, role_code text, role_name text, location_id uuid)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not core_private.has_permission(p_org, 'employees.view') then raise exception 'access_denied' using errcode = '42501'; end if;
  return query
    select mr.user_id, r.id, r.code, r.name, mr.location_id
    from public.member_roles mr join public.roles r on r.id = mr.role_id
    where mr.organization_id = p_org
    order by mr.created_at;
end $$;

create or replace function public.get_my_access(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_base text; v_code text; v_name text; v_loc uuid; v_perms text[];
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_base := core_private.member_role(p_org);
  if v_base is null then raise exception 'access_denied' using errcode = '42501'; end if;
  select r.code, r.name, mr.location_id into v_code, v_name, v_loc
    from public.member_roles mr join public.roles r on r.id = mr.role_id
   where mr.organization_id = p_org and mr.user_id = v_uid;
  if v_base = 'OWNER' then
    select coalesce(array_agg(p.code order by p.code), '{}') into v_perms from public.permissions p;
  else
    select coalesce(array_agg(s.p order by s.p), '{}') into v_perms from (
      select rp.permission as p from public.member_roles mr join public.role_permissions rp on rp.role_id = mr.role_id
       where mr.organization_id = p_org and mr.user_id = v_uid
      union
      select mp.permission from public.member_permissions mp
       where mp.organization_id = p_org and mp.user_id = v_uid and mp.effect = 'allow'
    ) s
    where s.p not in (select mp.permission from public.member_permissions mp
                       where mp.organization_id = p_org and mp.user_id = v_uid and mp.effect = 'deny');
  end if;
  return jsonb_build_object('base_role', v_base, 'is_founder', v_base = 'OWNER',
    'can_view_all', core_private.can_view_all(p_org),
    'position_code', v_code, 'position_name', v_name, 'location_id', v_loc,
    'permissions', to_jsonb(v_perms));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.create_location(uuid,text,text,text,text)','public.update_location(uuid,uuid,text,text,text,text)',
    'public.set_location_active(uuid,uuid,boolean)','public.list_locations(uuid)',
    'public.assign_member_role(uuid,uuid,uuid,uuid)','public.list_member_positions(uuid)','public.get_my_access(uuid)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
