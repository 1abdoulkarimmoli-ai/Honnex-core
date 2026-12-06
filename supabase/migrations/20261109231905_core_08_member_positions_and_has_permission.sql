-- HOMNEX CORE 1.2 — 08 : postes des membres, droits individuels, has_permission, reprise des membres existants (additif)
-- Le rôle de base (OWNER/ADMIN/MEMBER) reste la source de vérité des droits historiques ; les nouvelles
-- permissions s'y superposent. Le fondateur est le membre de rôle de base OWNER.

alter table public.audit_events drop constraint if exists audit_events_event_type_check;
alter table public.audit_events add constraint audit_events_event_type_check check (event_type in (
  'organization.created','organization.updated',
  'invitation.created','invitation.accepted','invitation.declined','invitation.revoked',
  'member.added','member.role_changed','member.removed','member.left',
  'member.position_changed','member.permission_changed'
));

create table public.member_roles (
  organization_id uuid not null,
  user_id uuid not null,
  role_id uuid not null references public.roles(id) on delete restrict,
  assigned_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (organization_id, user_id),
  foreign key (organization_id, user_id) references public.organization_members(organization_id, user_id) on delete cascade
);
create index member_roles_role_idx on public.member_roles (role_id);

create table public.member_permissions (
  organization_id uuid not null,
  user_id uuid not null,
  permission text not null references public.permissions(code) on delete cascade,
  effect text not null check (effect in ('allow','deny')),
  granted_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (organization_id, user_id, permission),
  foreign key (organization_id, user_id) references public.organization_members(organization_id, user_id) on delete cascade,
  check (effect <> 'allow' or permission not in ('permissions.manage','organization.owner.transfer','organization.delete'))
);

create trigger member_roles_touch_updated_at before update on public.member_roles
  for each row execute function core_private.touch_updated_at();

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
  return new;
end $$;
revoke all on function core_private.guard_member_roles() from public, anon, authenticated;
create trigger member_roles_guard before insert or update on public.member_roles
  for each row execute function core_private.guard_member_roles();

create or replace function core_private.guard_system_role_permissions()
returns trigger language plpgsql set search_path = '' as $$
declare v_role uuid := case when tg_op = 'DELETE' then old.role_id else new.role_id end;
begin
  if exists (select 1 from public.roles r where r.id = v_role and r.is_system) then
    raise exception 'system_role_immutable' using errcode = '42501';
  end if;
  if tg_op <> 'DELETE' and new.permission in ('permissions.manage','organization.owner.transfer','organization.delete') then
    raise exception 'founder_only_permission' using errcode = '23514';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;

create or replace function core_private.sync_default_position()
returns trigger language plpgsql security definer set search_path = '' as $$
declare v_code text := case new.role when 'OWNER' then 'FOUNDER' when 'ADMIN' then 'ADMIN' else 'EMPLOYEE' end;
begin
  if tg_op = 'UPDATE' and new.role = old.role then return new; end if;
  insert into public.member_roles (organization_id, user_id, role_id)
  select new.organization_id, new.user_id, r.id from public.roles r where r.code = v_code and r.is_system
  on conflict (organization_id, user_id) do update set role_id = excluded.role_id, assigned_by = null, updated_at = now();
  return new;
end $$;
revoke all on function core_private.sync_default_position() from public, anon, authenticated;
create trigger organization_members_sync_position after insert or update of role on public.organization_members
  for each row execute function core_private.sync_default_position();

insert into public.member_roles (organization_id, user_id, role_id)
select m.organization_id, m.user_id, r.id
from public.organization_members m
join public.roles r on r.is_system and r.code = case m.role when 'OWNER' then 'FOUNDER' when 'ADMIN' then 'ADMIN' else 'EMPLOYEE' end
on conflict (organization_id, user_id) do nothing;

create or replace function core_private.is_founder(p_org uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select core_private.member_role(p_org) = 'OWNER'
$$;

create or replace function core_private.has_permission(p_org uuid, p_perm text)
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
    where mr.organization_id = p_org and mr.user_id = v_uid and rp.permission = p_perm);
end $$;

create or replace function core_private.can_view_all(p_org uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select core_private.is_founder(p_org) or exists (
    select 1 from public.member_roles mr join public.roles r on r.id = mr.role_id
    where mr.organization_id = p_org and mr.user_id = core_private.current_uid() and r.code = 'DIRECTOR')
$$;

revoke all on function core_private.is_founder(uuid), core_private.has_permission(uuid, text), core_private.can_view_all(uuid) from public, anon;
grant execute on function core_private.is_founder(uuid), core_private.has_permission(uuid, text), core_private.can_view_all(uuid) to authenticated;

alter table public.member_roles enable row level security;
alter table public.member_permissions enable row level security;
create policy member_roles_select on public.member_roles
  for select to authenticated using (core_private.is_member(organization_id));
create policy member_permissions_select on public.member_permissions
  for select to authenticated
  using (user_id = core_private.current_uid() or core_private.has_permission(organization_id, 'permissions.manage'));
revoke all on public.member_roles, public.member_permissions from anon, authenticated;
grant select on public.member_roles, public.member_permissions to authenticated;

create or replace function public.list_roles(p_org uuid)
returns table (id uuid, code text, name text, description text, is_system boolean, permission_count integer)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not core_private.is_member(p_org) then raise exception 'access_denied' using errcode = '42501'; end if;
  return query
    select r.id, r.code, r.name, r.description, r.is_system,
           (select count(*)::integer from public.role_permissions rp where rp.role_id = r.id)
    from public.roles r
    where r.is_system or r.organization_id = p_org
    order by r.is_system desc, r.name;
end $$;

create or replace function public.list_member_positions(p_org uuid)
returns table (user_id uuid, role_id uuid, role_code text, role_name text)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not core_private.has_permission(p_org, 'employees.view') then raise exception 'access_denied' using errcode = '42501'; end if;
  return query
    select mr.user_id, r.id, r.code, r.name
    from public.member_roles mr join public.roles r on r.id = mr.role_id
    where mr.organization_id = p_org
    order by mr.created_at;
end $$;

create or replace function public.get_my_access(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_base text; v_code text; v_name text; v_perms text[];
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_base := core_private.member_role(p_org);
  if v_base is null then raise exception 'access_denied' using errcode = '42501'; end if;
  select r.code, r.name into v_code, v_name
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
    'position_code', v_code, 'position_name', v_name, 'permissions', to_jsonb(v_perms));
end $$;

create or replace function public.assign_member_role(p_org uuid, p_user uuid, p_role_id uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_target_base text; v_role public.roles; v_old uuid;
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
  select mr.role_id into v_old from public.member_roles mr where mr.organization_id = p_org and mr.user_id = p_user;
  if v_old = p_role_id then return; end if;
  insert into public.member_roles (organization_id, user_id, role_id, assigned_by)
  values (p_org, p_user, p_role_id, core_private.current_uid())
  on conflict (organization_id, user_id) do update set role_id = excluded.role_id, assigned_by = excluded.assigned_by;
  perform core_private.log_event(p_org, 'member.position_changed', p_user,
    jsonb_build_object('from_role_id', v_old, 'to_role_id', p_role_id));
end $$;

create or replace function public.set_member_permission(p_org uuid, p_user uuid, p_permission text, p_effect text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_target_base text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'permissions.manage') then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_effect is null or p_effect not in ('allow','deny','clear') then raise exception 'invalid_effect' using errcode = '22023'; end if;
  if not exists (select 1 from public.permissions p where p.code = p_permission) then raise exception 'unknown_permission' using errcode = '22023'; end if;
  if p_permission in ('permissions.manage','organization.owner.transfer','organization.delete') then
    raise exception 'founder_only_permission' using errcode = '42501';
  end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select m.role into v_target_base from public.organization_members m where m.organization_id = p_org and m.user_id = p_user;
  if v_target_base is null then raise exception 'member_not_found' using errcode = '22023'; end if;
  if v_target_base = 'OWNER' then raise exception 'owner_position_fixed' using errcode = '42501'; end if;
  if p_effect = 'clear' then
    delete from public.member_permissions mp where mp.organization_id = p_org and mp.user_id = p_user and mp.permission = p_permission;
  else
    insert into public.member_permissions (organization_id, user_id, permission, effect, granted_by)
    values (p_org, p_user, p_permission, p_effect, core_private.current_uid())
    on conflict (organization_id, user_id, permission) do update set effect = excluded.effect, granted_by = excluded.granted_by;
  end if;
  perform core_private.log_event(p_org, 'member.permission_changed', p_user,
    jsonb_build_object('permission', p_permission, 'effect', p_effect));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.list_roles(uuid)','public.list_member_positions(uuid)','public.get_my_access(uuid)',
    'public.assign_member_role(uuid,uuid,uuid)','public.set_member_permission(uuid,uuid,text,text)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
