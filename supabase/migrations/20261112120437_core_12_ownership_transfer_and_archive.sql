-- HOMNEX CORE 1.2 — 12 : propriété unique, transfert en 3 temps, archivage protégé (additif)
alter table public.audit_events drop constraint if exists audit_events_event_type_check;
alter table public.audit_events add constraint audit_events_event_type_check check (event_type in (
  'organization.created','organization.updated',
  'invitation.created','invitation.accepted','invitation.declined','invitation.revoked',
  'member.added','member.role_changed','member.removed','member.left',
  'member.position_changed','member.permission_changed',
  'location.created','location.updated','location.deactivated',
  'organization.profile_updated','organization.verification_submitted','organization.verification_changed',
  'ownership.transfer_proposed','ownership.transfer_responded','ownership.transfer_cancelled','ownership.transferred',
  'organization.archived','organization.restored'
));

alter table public.organizations
  add column owner_user_id uuid references auth.users(id) on delete restrict,
  add column archived_at timestamptz,
  add column archived_by uuid references auth.users(id) on delete set null;
update public.organizations o set owner_user_id = m.user_id
  from public.organization_members m where m.organization_id = o.id and m.role = 'OWNER';
create unique index organization_members_single_owner_uq on public.organization_members (organization_id) where role = 'OWNER';
create index organizations_archived_idx on public.organizations (archived_at) where archived_at is not null;

create or replace function core_private.sync_owner_user()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.role = 'OWNER' then
    update public.organizations o set owner_user_id = new.user_id where o.id = new.organization_id;
  end if;
  return new;
end $$;
revoke all on function core_private.sync_owner_user() from public, anon, authenticated;
create trigger organization_members_sync_owner after insert or update of role on public.organization_members
  for each row execute function core_private.sync_owner_user();

create or replace function core_private.block_archived_membership()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.organizations o where o.id = new.organization_id and o.archived_at is not null) then
    raise exception 'organization_archived' using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function core_private.block_archived_membership() from public, anon, authenticated;
create trigger organization_members_block_archived before insert on public.organization_members
  for each row execute function core_private.block_archived_membership();

create or replace function core_private.member_role(p_org uuid)
returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.organization_members m
  join public.organizations o on o.id = m.organization_id
  where m.organization_id = p_org and m.user_id = core_private.current_uid() and o.archived_at is null
$$;

create or replace function core_private.has_permission(p_org uuid, p_perm text, p_loc uuid)
returns boolean language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_base text; v_effect text;
begin
  if v_uid is null or p_perm is null then return false; end if;
  select m.role into v_base from public.organization_members m
    join public.organizations o on o.id = m.organization_id
   where m.organization_id = p_org and m.user_id = v_uid and o.archived_at is null;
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

create or replace function core_private.guard_members()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (new.organization_id <> old.organization_id or new.user_id <> old.user_id) then
    raise exception 'member identity is immutable' using errcode = '42501';
  end if;
  if old.role = 'OWNER' and (tg_op = 'DELETE' or new.role <> 'OWNER')
     and coalesce(current_setting('homnex.ownership_transfer', true), '') is distinct from old.organization_id::text then
    perform 1 from public.organizations o where o.id = old.organization_id for update;
    if found and not exists (
      select 1 from public.organization_members m
      where m.organization_id = old.organization_id and m.role = 'OWNER' and m.user_id <> old.user_id
    ) then
      raise exception 'last_owner' using errcode = '23514', hint = 'transfer ownership first';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;

create or replace function public.change_member_role(p_org uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.member_role(p_org) is distinct from 'OWNER' then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_role is null or p_role not in ('OWNER','ADMIN','MEMBER') then raise exception 'invalid_role' using errcode = '22023'; end if;
  if p_role = 'OWNER' then raise exception 'use_ownership_transfer' using errcode = '22023'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select m.role into v_old from public.organization_members m where m.organization_id = p_org and m.user_id = p_user for update;
  if v_old is null then raise exception 'member_not_found' using errcode = '22023'; end if;
  if v_old = p_role then return; end if;
  update public.organization_members m set role = p_role where m.organization_id = p_org and m.user_id = p_user;
  perform core_private.log_event(p_org, 'member.role_changed', p_user, jsonb_build_object('from', v_old, 'to', p_role));
end $$;

create or replace function public.list_my_organizations()
returns table (id uuid, name text, slug text, role text, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_uid uuid := core_private.current_uid();
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return query
    select o.id, o.name, o.slug, m.role, o.created_at
    from public.organization_members m
    join public.organizations o on o.id = m.organization_id
    where m.user_id = v_uid and o.archived_at is null
    order by o.created_at;
end $$;

create or replace function core_private.recent_login(p_minutes integer default 10)
returns boolean language plpgsql stable set search_path = '' as $$
declare v jsonb; e jsonb;
begin
  begin
    v := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  exception when others then
    return false;
  end;
  if v is null or jsonb_typeof(v -> 'amr') is distinct from 'array' then return false; end if;
  for e in select * from jsonb_array_elements(v -> 'amr') loop
    if (e ->> 'method') in ('password','otp','magiclink','totp','oauth','sso/saml','mfa/totp')
       and (e ->> 'timestamp') ~ '^[0-9]{9,11}$'
       and to_timestamp((e ->> 'timestamp')::bigint) > now() - make_interval(mins => p_minutes) then
      return true;
    end if;
  end loop;
  return false;
end $$;
revoke all on function core_private.recent_login(integer) from public, anon, authenticated;

create table public.ownership_transfers (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  from_user uuid not null references auth.users(id) on delete cascade,
  to_user uuid not null references auth.users(id) on delete cascade,
  status text not null default 'PENDING' check (status in ('PENDING','ACCEPTED','COMPLETED','DECLINED','CANCELLED','EXPIRED')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  accepted_at timestamptz,
  completed_at timestamptz,
  check (from_user <> to_user),
  check (expires_at > created_at)
);
create unique index ownership_transfers_open_uq on public.ownership_transfers (organization_id) where status in ('PENDING','ACCEPTED');
alter table public.ownership_transfers enable row level security;
revoke all on public.ownership_transfers from anon, authenticated;

create or replace function public.propose_ownership_transfer(p_org uuid, p_to uuid, p_confirm text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_name text; v_id uuid;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not (core_private.is_founder(p_org) and core_private.has_permission(p_org, 'organization.owner.transfer')) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if p_to is null or p_to = v_uid then raise exception 'invalid_target' using errcode = '22023'; end if;
  select o.name into v_name from public.organizations o where o.id = p_org for update;
  if btrim(coalesce(p_confirm, '')) <> v_name then raise exception 'confirmation_mismatch' using errcode = '22023'; end if;
  if not exists (select 1 from public.organization_members m where m.organization_id = p_org and m.user_id = p_to) then
    raise exception 'member_not_found' using errcode = '22023';
  end if;
  update public.ownership_transfers t set status = 'EXPIRED'
   where t.organization_id = p_org and t.status in ('PENDING','ACCEPTED') and t.expires_at <= now();
  begin
    insert into public.ownership_transfers (organization_id, from_user, to_user, expires_at)
    values (p_org, v_uid, p_to, now() + interval '7 days') returning id into v_id;
  exception when unique_violation then
    raise exception 'transfer_already_open' using errcode = '23505';
  end;
  perform core_private.log_event(p_org, 'ownership.transfer_proposed', p_to, jsonb_build_object('transfer_id', v_id));
  return v_id;
end $$;

create or replace function public.respond_ownership_transfer(p_transfer uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_t public.ownership_transfers;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if p_accept is null then raise exception 'invalid_effect' using errcode = '22023'; end if;
  select * into v_t from public.ownership_transfers t where t.id = p_transfer for update;
  if v_t.id is null or v_t.to_user <> v_uid then raise exception 'access_denied' using errcode = '42501'; end if;
  if core_private.member_role(v_t.organization_id) is null then raise exception 'access_denied' using errcode = '42501'; end if;
  if v_t.status <> 'PENDING' or v_t.expires_at <= now() then raise exception 'transfer_not_open' using errcode = '22023'; end if;
  update public.ownership_transfers t
     set status = case when p_accept then 'ACCEPTED' else 'DECLINED' end, accepted_at = case when p_accept then now() else null end
   where t.id = v_t.id;
  perform core_private.log_event(v_t.organization_id, 'ownership.transfer_responded', v_t.from_user,
    jsonb_build_object('transfer_id', v_t.id, 'accepted', p_accept));
end $$;

create or replace function public.cancel_ownership_transfer(p_transfer uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_t public.ownership_transfers;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_t from public.ownership_transfers t where t.id = p_transfer for update;
  if v_t.id is null or v_t.from_user <> v_uid or not core_private.is_founder(v_t.organization_id) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if v_t.status not in ('PENDING','ACCEPTED') then raise exception 'transfer_not_open' using errcode = '22023'; end if;
  update public.ownership_transfers t set status = 'CANCELLED' where t.id = v_t.id;
  perform core_private.log_event(v_t.organization_id, 'ownership.transfer_cancelled', v_t.to_user, jsonb_build_object('transfer_id', v_t.id));
end $$;

create or replace function public.complete_ownership_transfer(p_transfer uuid, p_confirm text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_t public.ownership_transfers; v_name text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_t from public.ownership_transfers t where t.id = p_transfer for update;
  if v_t.id is null or v_t.from_user <> v_uid or not core_private.is_founder(v_t.organization_id) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if v_t.status <> 'ACCEPTED' or v_t.expires_at <= now() then raise exception 'transfer_not_open' using errcode = '22023'; end if;
  if not core_private.recent_login(10) then raise exception 'recent_login_required' using errcode = '42501'; end if;
  select o.name into v_name from public.organizations o where o.id = v_t.organization_id for update;
  if btrim(coalesce(p_confirm, '')) <> v_name then raise exception 'confirmation_mismatch' using errcode = '22023'; end if;
  if not exists (select 1 from public.organization_members m where m.organization_id = v_t.organization_id and m.user_id = v_t.to_user) then
    raise exception 'member_not_found' using errcode = '22023';
  end if;

  perform set_config('homnex.ownership_transfer', v_t.organization_id::text, true);
  update public.member_roles mr set location_id = null where mr.organization_id = v_t.organization_id and mr.user_id = v_t.to_user;
  update public.organization_members m set role = 'ADMIN' where m.organization_id = v_t.organization_id and m.user_id = v_t.from_user;
  update public.organization_members m set role = 'OWNER' where m.organization_id = v_t.organization_id and m.user_id = v_t.to_user;
  perform set_config('homnex.ownership_transfer', '', true);

  update public.ownership_transfers t set status = 'COMPLETED', completed_at = now() where t.id = v_t.id;
  perform core_private.log_event(v_t.organization_id, 'ownership.transferred', v_t.to_user,
    jsonb_build_object('transfer_id', v_t.id, 'from_user', v_t.from_user));
end $$;

create or replace function public.get_ownership_transfer(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_t public.ownership_transfers;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.member_role(p_org) is null then raise exception 'access_denied' using errcode = '42501'; end if;
  select * into v_t from public.ownership_transfers t where t.organization_id = p_org and t.status in ('PENDING','ACCEPTED')
   order by t.created_at desc limit 1;
  if v_t.id is null then
    if not core_private.is_founder(p_org) then raise exception 'access_denied' using errcode = '42501'; end if;
    return jsonb_build_object('status', 'NONE');
  end if;
  if v_uid not in (v_t.from_user, v_t.to_user) then raise exception 'access_denied' using errcode = '42501'; end if;
  return jsonb_build_object('transfer_id', v_t.id, 'status', case when v_t.expires_at <= now() then 'EXPIRED' else v_t.status end,
    'expires_at', v_t.expires_at, 'is_target', v_uid = v_t.to_user);
end $$;

create or replace function public.archive_organization(p_org uuid, p_confirm text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_name text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not (core_private.is_founder(p_org) and core_private.has_permission(p_org, 'organization.delete')) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if not core_private.recent_login(10) then raise exception 'recent_login_required' using errcode = '42501'; end if;
  select o.name into v_name from public.organizations o where o.id = p_org for update;
  if btrim(coalesce(p_confirm, '')) <> v_name then raise exception 'confirmation_mismatch' using errcode = '22023'; end if;
  update public.ownership_transfers t set status = 'CANCELLED' where t.organization_id = p_org and t.status in ('PENDING','ACCEPTED');
  perform core_private.log_event(p_org, 'organization.archived', null, '{}'::jsonb);
  update public.organizations o set archived_at = now(), archived_by = v_uid where o.id = p_org;
end $$;

create or replace function public.restore_organization(p_org uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_arch timestamptz;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select o.archived_at into v_arch from public.organizations o
   join public.organization_members m on m.organization_id = o.id and m.user_id = v_uid and m.role = 'OWNER'
   where o.id = p_org for update of o;
  if v_arch is null then raise exception 'access_denied' using errcode = '42501'; end if;
  if v_arch <= now() - interval '30 days' then raise exception 'retention_expired' using errcode = '22023'; end if;
  if not core_private.recent_login(10) then raise exception 'recent_login_required' using errcode = '42501'; end if;
  update public.organizations o set archived_at = null, archived_by = null where o.id = p_org;
  perform core_private.log_event(p_org, 'organization.restored', null, '{}'::jsonb);
end $$;

create or replace function public.list_archived_organizations()
returns table (id uuid, name text, archived_at timestamptz, days_left integer)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_uid uuid := core_private.current_uid();
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return query
    select o.id, o.name, o.archived_at, greatest(0, 30 - floor(extract(epoch from (now() - o.archived_at)) / 86400)::integer)
    from public.organizations o
    join public.organization_members m on m.organization_id = o.id and m.user_id = v_uid and m.role = 'OWNER'
    where o.archived_at is not null and o.archived_at > now() - interval '30 days'
    order by o.archived_at desc;
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.propose_ownership_transfer(uuid,uuid,text)','public.respond_ownership_transfer(uuid,boolean)',
    'public.cancel_ownership_transfer(uuid)','public.complete_ownership_transfer(uuid,text)',
    'public.get_ownership_transfer(uuid)','public.archive_organization(uuid,text)',
    'public.restore_organization(uuid)','public.list_archived_organizations()',
    'public.change_member_role(uuid,uuid,text)','public.list_my_organizations()'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
