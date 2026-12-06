-- HOMNEX CORE 1.2 — 10 : invitations avec poste, établissement et permissions ; historique ; aperçu ; limitation des essais
alter table public.organization_invitations
  add column role_id uuid references public.roles(id) on delete restrict,
  add column location_id uuid,
  add column granted_permissions text[] not null default '{}' check (cardinality(granted_permissions) <= 20);
alter table public.organization_invitations add constraint organization_invitations_location_fk
  foreign key (organization_id, location_id) references public.organization_locations(organization_id, id) on delete restrict;

create table public.invitation_events (
  id uuid primary key default gen_random_uuid(),
  invitation_id uuid not null references public.organization_invitations(id) on delete cascade,
  organization_id uuid not null references public.organizations(id) on delete cascade,
  event_type text not null check (event_type in ('SENT','ACCEPTED','DECLINED','REVOKED')),
  actor_id uuid,
  created_at timestamptz not null default now()
);
create index invitation_events_org_idx on public.invitation_events (organization_id, created_at desc);
create index invitation_events_inv_idx on public.invitation_events (invitation_id);

insert into public.invitation_events (invitation_id, organization_id, event_type, actor_id, created_at)
  select i.id, i.organization_id, 'SENT', i.invited_by, i.created_at from public.organization_invitations i;
insert into public.invitation_events (invitation_id, organization_id, event_type, actor_id, created_at)
  select i.id, i.organization_id, i.status, i.responded_by, coalesce(i.responded_at, i.created_at)
  from public.organization_invitations i where i.status in ('ACCEPTED','DECLINED','REVOKED');

create or replace function core_private.invitation_events_immutable()
returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'invitation_events is append-only' using errcode = '42501'; end $$;
create trigger invitation_events_no_change before update or delete on public.invitation_events
  for each row execute function core_private.invitation_events_immutable();

create or replace function core_private.log_invitation_event()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    insert into public.invitation_events (invitation_id, organization_id, event_type, actor_id)
    values (new.id, new.organization_id, 'SENT', core_private.current_uid());
  elsif new.status is distinct from old.status and new.status in ('ACCEPTED','DECLINED','REVOKED') then
    insert into public.invitation_events (invitation_id, organization_id, event_type, actor_id)
    values (new.id, new.organization_id, new.status, core_private.current_uid());
  end if;
  return new;
end $$;
revoke all on function core_private.log_invitation_event() from public, anon, authenticated;
create trigger organization_invitations_log_event after insert or update of status on public.organization_invitations
  for each row execute function core_private.log_invitation_event();

alter table public.invitation_events enable row level security;
create policy invitation_events_select on public.invitation_events
  for select to authenticated
  using (core_private.has_role(organization_id, array['OWNER','ADMIN']) or core_private.has_permission(organization_id, 'employees.invite'));
revoke all on public.invitation_events from anon, authenticated;
grant select on public.invitation_events to authenticated;

create table public.invitation_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  attempted_at timestamptz not null default now()
);
create index invitation_attempts_user_idx on public.invitation_attempts (user_id, attempted_at desc);
alter table public.invitation_attempts enable row level security;
revoke all on public.invitation_attempts from anon, authenticated;

create or replace function core_private.attempts_exceeded(p_uid uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select (select count(*) from public.invitation_attempts a where a.user_id = p_uid and a.attempted_at > now() - interval '15 minutes') >= 10
$$;
create or replace function core_private.record_failed_attempt(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.invitation_attempts a where a.user_id = p_uid and a.attempted_at < now() - interval '1 day';
  insert into public.invitation_attempts (user_id) values (p_uid);
end $$;
revoke all on function core_private.attempts_exceeded(uuid), core_private.record_failed_attempt(uuid) from public, anon, authenticated;

create or replace function core_private.load_invitation(p_token text, p_uid uuid)
returns public.organization_invitations language plpgsql stable security definer set search_path = '' as $$
declare v_inv public.organization_invitations; v_email text;
begin
  select * into v_inv from public.organization_invitations i
   where i.token_hash = encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex');
  select lower(u.email) into v_email from auth.users u where u.id = p_uid and u.email_confirmed_at is not null;
  if v_inv.id is null or v_inv.status <> 'PENDING' or v_inv.expires_at <= now() or v_email is null or v_email <> v_inv.email then
    return null;
  end if;
  return v_inv;
end $$;

create or replace function core_private.apply_invitation(p_id uuid, p_uid uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_inv public.organization_invitations; v_perm text; v_code text; v_name text;
begin
  select * into v_inv from public.organization_invitations i where i.id = p_id for update;
  if v_inv.id is null or v_inv.status <> 'PENDING' or v_inv.expires_at <= now() then
    return jsonb_build_object('ok', false, 'error', 'invitation_invalid');
  end if;
  if exists (select 1 from public.organization_members m where m.organization_id = v_inv.organization_id and m.user_id = p_uid) then
    return jsonb_build_object('ok', false, 'error', 'already_member');
  end if;
  if v_inv.location_id is not null and not exists (
       select 1 from public.organization_locations l where l.id = v_inv.location_id and l.organization_id = v_inv.organization_id and l.is_active) then
    return jsonb_build_object('ok', false, 'error', 'invitation_invalid');
  end if;

  insert into public.organization_members (organization_id, user_id, role) values (v_inv.organization_id, p_uid, v_inv.role);
  if v_inv.role_id is not null then
    insert into public.member_roles (organization_id, user_id, role_id, location_id, assigned_by)
    values (v_inv.organization_id, p_uid, v_inv.role_id, v_inv.location_id, v_inv.invited_by)
    on conflict (organization_id, user_id) do update
      set role_id = excluded.role_id, location_id = excluded.location_id, assigned_by = excluded.assigned_by;
  end if;
  foreach v_perm in array v_inv.granted_permissions loop
    insert into public.member_permissions (organization_id, user_id, permission, effect, granted_by)
    values (v_inv.organization_id, p_uid, v_perm, 'allow', v_inv.invited_by)
    on conflict (organization_id, user_id, permission) do nothing;
  end loop;

  update public.organization_invitations i set status = 'ACCEPTED', responded_at = now(), responded_by = p_uid where i.id = v_inv.id;
  perform core_private.log_event(v_inv.organization_id, 'invitation.accepted', p_uid, jsonb_build_object('invitation_id', v_inv.id));
  perform core_private.log_event(v_inv.organization_id, 'member.added', p_uid,
    jsonb_build_object('role', v_inv.role, 'via', 'invitation', 'position_id', v_inv.role_id, 'location_id', v_inv.location_id));

  select r.code, r.name into v_code, v_name
    from public.member_roles mr join public.roles r on r.id = mr.role_id
   where mr.organization_id = v_inv.organization_id and mr.user_id = p_uid;
  return jsonb_build_object('ok', true, 'organization_id', v_inv.organization_id, 'role', v_inv.role,
                            'position_code', v_code, 'position_name', v_name);
end $$;
revoke all on function core_private.load_invitation(text, uuid), core_private.apply_invitation(uuid, uuid) from public, anon, authenticated;

create or replace function public.accept_invitation(p_token text)
returns table (organization_id uuid, role text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare v_uid uuid := core_private.current_uid(); v_inv public.organization_invitations; v_res jsonb;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.attempts_exceeded(v_uid) then raise exception 'too_many_attempts' using errcode = '54000'; end if;
  v_inv := core_private.load_invitation(p_token, v_uid);
  if v_inv.id is null then raise exception 'invitation_invalid' using errcode = '22023'; end if;
  v_res := core_private.apply_invitation(v_inv.id, v_uid);
  if not (v_res ->> 'ok')::boolean then
    raise exception '%', v_res ->> 'error' using errcode = case when v_res ->> 'error' = 'already_member' then '23505' else '22023' end;
  end if;
  return query select (v_res ->> 'organization_id')::uuid, v_res ->> 'role';
end $$;

create or replace function public.accept_invitation_v2(p_token text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_inv public.organization_invitations;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.attempts_exceeded(v_uid) then return jsonb_build_object('ok', false, 'error', 'too_many_attempts'); end if;
  v_inv := core_private.load_invitation(p_token, v_uid);
  if v_inv.id is null then
    perform core_private.record_failed_attempt(v_uid);
    return jsonb_build_object('ok', false, 'error', 'invitation_invalid');
  end if;
  return core_private.apply_invitation(v_inv.id, v_uid);
end $$;

create or replace function public.preview_invitation(p_token text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := core_private.current_uid(); v_inv public.organization_invitations;
        v_org text; v_inviter text; v_pos text; v_loc text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.attempts_exceeded(v_uid) then return jsonb_build_object('ok', false, 'error', 'too_many_attempts'); end if;
  v_inv := core_private.load_invitation(p_token, v_uid);
  if v_inv.id is null then
    perform core_private.record_failed_attempt(v_uid);
    return jsonb_build_object('ok', false, 'error', 'invitation_invalid');
  end if;
  select o.name into v_org from public.organizations o where o.id = v_inv.organization_id;
  select p.full_name into v_inviter from public.profiles p where p.id = v_inv.invited_by;
  select coalesce((select r.name from public.roles r where r.id = v_inv.role_id),
                  case v_inv.role when 'ADMIN' then 'Administrateur' else 'Employé / Membre' end) into v_pos;
  select l.name into v_loc from public.organization_locations l where l.id = v_inv.location_id;
  return jsonb_build_object('ok', true, 'organization_name', v_org, 'inviter_name', v_inviter,
    'position_name', v_pos, 'location_name', v_loc, 'base_role', v_inv.role,
    'permissions', to_jsonb(v_inv.granted_permissions), 'expires_at', v_inv.expires_at);
end $$;

create or replace function public.create_position_invitation(
  p_org uuid, p_email text, p_position uuid, p_location uuid default null,
  p_permissions text[] default '{}', p_days integer default 7)
returns table (invitation_id uuid, invitation_token text, invitation_expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := core_private.current_uid();
  v_mgr boolean; v_email text := lower(btrim(coalesce(p_email, '')));
  v_role public.roles; v_perms text[]; v_base text;
  v_token text; v_id uuid; v_exp timestamptz;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.member_role(p_org) is null then raise exception 'access_denied' using errcode = '42501'; end if;
  v_mgr := core_private.has_permission(p_org, 'permissions.manage');
  if not (v_mgr or core_private.has_permission(p_org, 'employees.invite') or core_private.has_role(p_org, array['OWNER','ADMIN'])) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if char_length(v_email) not between 5 and 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'invalid_email' using errcode = '22023'; end if;
  if p_days is null or p_days not between 1 and 30 then raise exception 'invalid_duration' using errcode = '22023'; end if;
  v_exp := now() + make_interval(days => p_days);

  select * into v_role from public.roles r where r.id = p_position and (r.is_system or r.organization_id = p_org);
  if v_role.id is null then raise exception 'role_not_found' using errcode = '22023'; end if;
  if v_role.code = 'FOUNDER' then raise exception 'founder_role_reserved' using errcode = '42501'; end if;
  v_perms := coalesce((select array_agg(distinct x order by x) from unnest(coalesce(p_permissions, '{}')) x), '{}');
  if cardinality(v_perms) > 20 then raise exception 'too_many_permissions' using errcode = '22023'; end if;
  if exists (select 1 from unnest(v_perms) x where x not in (select code from public.permissions)) then raise exception 'unknown_permission' using errcode = '22023'; end if;
  if exists (select 1 from unnest(v_perms) x where x in ('permissions.manage','organization.owner.transfer','organization.delete')) then
    raise exception 'founder_only_permission' using errcode = '42501';
  end if;
  if not v_mgr and (v_role.code is distinct from 'EMPLOYEE' or p_location is not null or cardinality(v_perms) > 0) then
    raise exception 'owner_required' using errcode = '42501';
  end if;
  if p_location is not null then
    if v_role.code = 'DIRECTOR' then raise exception 'global_role_cannot_be_scoped' using errcode = '22023'; end if;
    if not exists (select 1 from public.organization_locations l where l.id = p_location and l.organization_id = p_org and l.is_active) then
      raise exception 'location_not_found' using errcode = '22023';
    end if;
  end if;
  v_base := case when v_role.code = 'ADMIN' then 'ADMIN' else 'MEMBER' end;

  if exists (select 1 from public.organization_members m join auth.users u on u.id = m.user_id
             where m.organization_id = p_org and lower(u.email) = v_email) then
    raise exception 'already_member' using errcode = '23505';
  end if;
  update public.organization_invitations i set status = 'REVOKED', responded_at = now()
   where i.organization_id = p_org and i.email = v_email and i.status = 'PENDING' and i.expires_at <= now();
  if (select count(*) from public.organization_invitations i where i.organization_id = p_org and i.status = 'PENDING' and i.expires_at > now()) >= 100 then
    raise exception 'invitation_limit_reached' using errcode = '54000';
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  begin
    insert into public.organization_invitations
      (organization_id, email, role, role_id, location_id, granted_permissions, token_hash, invited_by, expires_at)
    values (p_org, v_email, v_base, v_role.id, p_location, v_perms,
            encode(extensions.digest(v_token, 'sha256'), 'hex'), v_uid, v_exp)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'invitation_pending' using errcode = '23505';
  end;
  perform core_private.log_event(p_org, 'invitation.created', null,
    jsonb_build_object('invitation_id', v_id, 'role', v_base, 'position_id', v_role.id, 'location_id', p_location, 'permissions_count', cardinality(v_perms)));
  return query select v_id, v_token, v_exp;
end $$;

drop function if exists public.list_invitations(uuid);
create or replace function public.list_invitations(p_org uuid)
returns table (id uuid, email text, role text, status text, expires_at timestamptz, created_at timestamptz, responded_at timestamptz,
               position_code text, position_name text, location_id uuid, location_name text, permissions_count integer)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not (core_private.has_role(p_org, array['OWNER','ADMIN']) or core_private.has_permission(p_org, 'employees.invite')) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  return query
    select i.id, i.email, i.role,
           case when i.status = 'PENDING' and i.expires_at <= now() then 'EXPIRED' else i.status end,
           i.expires_at, i.created_at, i.responded_at,
           r.code, r.name, i.location_id, l.name, cardinality(i.granted_permissions)
    from public.organization_invitations i
    left join public.roles r on r.id = i.role_id
    left join public.organization_locations l on l.id = i.location_id
    where i.organization_id = p_org
    order by i.created_at desc limit 200;
end $$;

create or replace function public.list_invitation_events(p_org uuid, p_invitation uuid default null)
returns table (id uuid, invitation_id uuid, event_type text, actor_id uuid, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not (core_private.has_role(p_org, array['OWNER','ADMIN']) or core_private.has_permission(p_org, 'employees.invite')) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  return query
    select e.id, e.invitation_id, e.event_type, e.actor_id, e.created_at
    from public.invitation_events e
    where e.organization_id = p_org and (p_invitation is null or e.invitation_id = p_invitation)
    order by e.created_at desc limit 200;
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.accept_invitation(text)','public.accept_invitation_v2(text)','public.preview_invitation(text)',
    'public.create_position_invitation(uuid,text,uuid,uuid,text[],integer)',
    'public.list_invitations(uuid)','public.list_invitation_events(uuid,uuid)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
