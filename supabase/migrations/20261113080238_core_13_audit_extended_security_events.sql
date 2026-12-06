-- HOMNEX CORE 1.2 — 13 : audit étendu + événements de sécurité (additif)
alter table public.audit_events
  add column resource_type text check (resource_type is null or resource_type ~ '^[a-z_]{2,40}$'),
  add column resource_id uuid,
  add column old_values jsonb check (old_values is null or (jsonb_typeof(old_values) = 'object' and pg_column_size(old_values) <= 2048)),
  add column new_values jsonb check (new_values is null or (jsonb_typeof(new_values) = 'object' and pg_column_size(new_values) <= 2048)),
  add column justification text check (justification is null or char_length(justification) <= 300),
  add column result text not null default 'SUCCESS' check (result in ('SUCCESS','DENIED','FAILED'));
create index audit_events_resource_idx on public.audit_events (organization_id, resource_type, resource_id);

create or replace function core_private.log_event_ex(
  p_org uuid, p_type text, p_target uuid, p_meta jsonb,
  p_rtype text, p_rid uuid, p_old jsonb, p_new jsonb, p_just text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_events (organization_id, actor_id, event_type, target_user_id, metadata,
                                   resource_type, resource_id, old_values, new_values, justification)
  values (p_org, core_private.current_uid(), p_type, p_target, coalesce(p_meta, '{}'::jsonb),
          p_rtype, p_rid, p_old, p_new, left(p_just, 300));
end $$;
revoke all on function core_private.log_event_ex(uuid, text, uuid, jsonb, text, uuid, jsonb, jsonb, text) from public, anon, authenticated;

drop policy if exists audit_events_select_admins on public.audit_events;
create policy audit_events_select_admins on public.audit_events
  for select to authenticated
  using (core_private.has_permission(organization_id, 'audit.view') or core_private.has_role(organization_id, array['OWNER','ADMIN']));

create table public.security_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id) on delete restrict,
  user_id uuid,
  event_type text not null check (event_type in ('invitation.invalid_attempt','invitation.rate_limited')),
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object' and pg_column_size(metadata) <= 1024),
  created_at timestamptz not null default now()
);
create index security_events_user_idx on public.security_events (user_id, created_at desc);
create index security_events_type_idx on public.security_events (event_type, created_at desc);
alter table public.security_events enable row level security;
revoke all on public.security_events from anon, authenticated;

create or replace function core_private.security_events_immutable()
returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'security_events is append-only' using errcode = '42501'; end $$;
create trigger security_events_no_change before update or delete on public.security_events
  for each row execute function core_private.security_events_immutable();
create trigger security_events_no_truncate before truncate on public.security_events
  for each statement execute function core_private.security_events_immutable();

create or replace function core_private.record_failed_attempt(p_uid uuid)
returns void language plpgsql security definer set search_path = '' as $$
begin
  delete from public.invitation_attempts a where a.user_id = p_uid and a.attempted_at < now() - interval '1 day';
  insert into public.invitation_attempts (user_id) values (p_uid);
  insert into public.security_events (user_id, event_type) values (p_uid, 'invitation.invalid_attempt');
end $$;

create or replace function core_private.attempts_exceeded(p_uid uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare v_over boolean;
begin
  select (select count(*) from public.invitation_attempts a where a.user_id = p_uid and a.attempted_at > now() - interval '15 minutes') >= 10
    into v_over;
  if v_over and not exists (
       select 1 from public.security_events e
       where e.user_id = p_uid and e.event_type = 'invitation.rate_limited' and e.created_at > now() - interval '15 minutes') then
    insert into public.security_events (user_id, event_type) values (p_uid, 'invitation.rate_limited');
  end if;
  return v_over;
end $$;
revoke all on function core_private.record_failed_attempt(uuid), core_private.attempts_exceeded(uuid) from public, anon, authenticated;

create or replace function public.list_audit_events(p_org uuid, p_limit integer default 50, p_before timestamptz default null)
returns table (id uuid, event_type text, actor_id uuid, actor_name text, target_user_id uuid, resource_type text, resource_id uuid,
               old_values jsonb, new_values jsonb, justification text, result text, metadata jsonb, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not (core_private.has_permission(p_org, 'audit.view') or core_private.has_role(p_org, array['OWNER','ADMIN'])) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  if p_limit is null or p_limit not between 1 and 200 then raise exception 'invalid_limit' using errcode = '22023'; end if;
  return query
    select e.id, e.event_type, e.actor_id, p.full_name, e.target_user_id, e.resource_type, e.resource_id,
           e.old_values, e.new_values, e.justification, e.result, e.metadata, e.created_at
    from public.audit_events e
    left join public.profiles p on p.id = e.actor_id
    where e.organization_id = p_org and (p_before is null or e.created_at < p_before)
    order by e.created_at desc, e.id desc
    limit p_limit;
end $$;

create or replace function public.list_security_events(p_limit integer default 100)
returns table (id uuid, organization_id uuid, user_id uuid, event_type text, metadata jsonb, created_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.is_platform_admin() then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_limit is null or p_limit not between 1 and 500 then raise exception 'invalid_limit' using errcode = '22023'; end if;
  return query
    select s.id, s.organization_id, s.user_id, s.event_type, s.metadata, s.created_at
    from public.security_events s order by s.created_at desc, s.id desc limit p_limit;
end $$;

create or replace function public.update_organization(p_org uuid, p_name text)
returns public.organizations language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_old text;
  v_org public.organizations;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_role(p_org, array['OWNER','ADMIN']) then raise exception 'access_denied' using errcode = '42501'; end if;
  if char_length(v_name) not between 2 and 100 then raise exception 'invalid_name' using errcode = '22023'; end if;
  if v_name ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
  select o.name into v_old from public.organizations o where o.id = p_org for update;
  update public.organizations o set name = v_name where o.id = p_org returning * into v_org;
  perform core_private.log_event_ex(p_org, 'organization.updated', null, jsonb_build_object('changed', jsonb_build_array('name')),
    'organization', p_org, jsonb_build_object('name', v_old), jsonb_build_object('name', v_name));
  return v_org;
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
  perform core_private.log_event_ex(p_org, 'member.role_changed', p_user, jsonb_build_object('from', v_old, 'to', p_role),
    'member', p_user, jsonb_build_object('role', v_old), jsonb_build_object('role', p_role));
end $$;

create or replace function public.set_member_permission(p_org uuid, p_user uuid, p_permission text, p_effect text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_target_base text; v_old text;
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
  select mp.effect into v_old from public.member_permissions mp
   where mp.organization_id = p_org and mp.user_id = p_user and mp.permission = p_permission;
  if p_effect = 'clear' then
    delete from public.member_permissions mp where mp.organization_id = p_org and mp.user_id = p_user and mp.permission = p_permission;
  else
    insert into public.member_permissions (organization_id, user_id, permission, effect, granted_by)
    values (p_org, p_user, p_permission, p_effect, core_private.current_uid())
    on conflict (organization_id, user_id, permission) do update set effect = excluded.effect, granted_by = excluded.granted_by;
  end if;
  perform core_private.log_event_ex(p_org, 'member.permission_changed', p_user,
    jsonb_build_object('permission', p_permission, 'effect', p_effect),
    'member_permission', p_user,
    jsonb_build_object('permission', p_permission, 'effect', coalesce(v_old, 'none')),
    jsonb_build_object('permission', p_permission, 'effect', case when p_effect = 'clear' then 'none' else p_effect end));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.list_audit_events(uuid,integer,timestamptz)','public.list_security_events(integer)',
    'public.update_organization(uuid,text)','public.change_member_role(uuid,uuid,text)',
    'public.set_member_permission(uuid,uuid,text,text)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
