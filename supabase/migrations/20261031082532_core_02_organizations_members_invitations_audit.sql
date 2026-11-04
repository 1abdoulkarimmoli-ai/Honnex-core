-- HOMNEX CORE Phase 1 — 02 : tables, garde-fous, helpers, RLS
create table public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(btrim(name)) between 2 and 100),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$'),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table public.organization_members (
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('OWNER','ADMIN','MEMBER')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (organization_id, user_id)
);
create index organization_members_user_idx on public.organization_members (user_id);
create table public.organization_invitations (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  email text not null check (email = lower(email) and char_length(email) between 5 and 254 and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  role text not null check (role in ('ADMIN','MEMBER')),
  token_hash text not null unique check (token_hash ~ '^[0-9a-f]{64}$'),
  status text not null default 'PENDING' check (status in ('PENDING','ACCEPTED','DECLINED','REVOKED')),
  invited_by uuid references auth.users(id) on delete set null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  responded_by uuid references auth.users(id) on delete set null,
  check (expires_at > created_at)
);
create unique index organization_invitations_pending_email_uq on public.organization_invitations (organization_id, email) where status = 'PENDING';
create index organization_invitations_org_status_idx on public.organization_invitations (organization_id, status);
create table public.audit_events (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete restrict,
  actor_id uuid,
  event_type text not null check (event_type in ('organization.created','organization.updated','invitation.created','invitation.accepted','invitation.declined','invitation.revoked','member.added','member.role_changed','member.removed','member.left')),
  target_user_id uuid,
  metadata jsonb not null default '{}'::jsonb check (jsonb_typeof(metadata) = 'object' and pg_column_size(metadata) <= 2048),
  created_at timestamptz not null default now()
);
create index audit_events_org_created_idx on public.audit_events (organization_id, created_at desc);

create trigger organizations_touch_updated_at before update on public.organizations for each row execute function core_private.touch_updated_at();
create trigger organization_members_touch_updated_at before update on public.organization_members for each row execute function core_private.touch_updated_at();

create or replace function core_private.audit_immutable() returns trigger language plpgsql set search_path = '' as $$
begin raise exception 'audit_events is append-only' using errcode = '42501'; end $$;
create trigger audit_events_no_update_delete before update or delete on public.audit_events for each row execute function core_private.audit_immutable();
create trigger audit_events_no_truncate before truncate on public.audit_events for each statement execute function core_private.audit_immutable();

create or replace function core_private.guard_members() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and (new.organization_id <> old.organization_id or new.user_id <> old.user_id) then
    raise exception 'member identity is immutable' using errcode = '42501';
  end if;
  if old.role = 'OWNER' and (tg_op = 'DELETE' or new.role <> 'OWNER') then
    perform 1 from public.organizations o where o.id = old.organization_id for update;
    if found and not exists (select 1 from public.organization_members m
        where m.organization_id = old.organization_id and m.role = 'OWNER' and m.user_id <> old.user_id) then
      raise exception 'last_owner' using errcode = '23514', hint = 'an organization must keep at least one owner';
    end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
revoke all on function core_private.guard_members() from public, anon, authenticated;
create trigger organization_members_guard before update or delete on public.organization_members for each row execute function core_private.guard_members();

create or replace function core_private.current_uid() returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then return null; end if;
  if exists (select 1 from auth.users u where u.id = v and u.deleted_at is null and (u.banned_until is null or u.banned_until <= now())) then return v; end if;
  return null;
end $$;
create or replace function core_private.member_role(p_org uuid) returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.organization_members m where m.organization_id = p_org and m.user_id = core_private.current_uid() $$;
create or replace function core_private.is_member(p_org uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select core_private.member_role(p_org) is not null $$;
create or replace function core_private.has_role(p_org uuid, p_roles text[]) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(core_private.member_role(p_org) = any (p_roles), false) $$;
create or replace function core_private.log_event(p_org uuid, p_type text, p_target uuid default null, p_meta jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.audit_events (organization_id, actor_id, event_type, target_user_id, metadata)
  values (p_org, core_private.current_uid(), p_type, p_target, coalesce(p_meta, '{}'::jsonb));
end $$;

revoke all on function core_private.current_uid() from public, anon;
revoke all on function core_private.member_role(uuid) from public, anon;
revoke all on function core_private.is_member(uuid) from public, anon;
revoke all on function core_private.has_role(uuid, text[]) from public, anon;
revoke all on function core_private.log_event(uuid, text, uuid, jsonb) from public, anon, authenticated;
grant execute on function core_private.current_uid() to authenticated;
grant execute on function core_private.member_role(uuid) to authenticated;
grant execute on function core_private.is_member(uuid) to authenticated;
grant execute on function core_private.has_role(uuid, text[]) to authenticated;

alter table public.organizations enable row level security;
alter table public.organization_members enable row level security;
alter table public.organization_invitations enable row level security;
alter table public.audit_events enable row level security;
create policy organizations_select_member on public.organizations for select to authenticated using (core_private.is_member(id));
create policy organization_members_select_same_org on public.organization_members for select to authenticated using (core_private.is_member(organization_id));
create policy audit_events_select_admins on public.audit_events for select to authenticated using (core_private.has_role(organization_id, array['OWNER','ADMIN']));
-- organization_invitations : aucune politique volontairement (accès via RPC uniquement)

revoke all on public.organizations, public.organization_members, public.organization_invitations, public.audit_events from anon, authenticated;
grant select on public.organizations, public.organization_members, public.audit_events to authenticated;
