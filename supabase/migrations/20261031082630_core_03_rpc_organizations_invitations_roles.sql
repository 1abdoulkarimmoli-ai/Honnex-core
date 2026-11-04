-- HOMNEX CORE Phase 1 — 03 : RPC sécurisées (toutes les écritures du noyau)
-- SECURITY DEFINER, search_path vide, objets qualifiés, EXECUTE réservé à authenticated.

create or replace function public.create_organization(p_name text, p_slug text default null)
returns public.organizations language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_name text := btrim(coalesce(p_name, ''));
  v_slug text;
  v_org public.organizations;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if char_length(v_name) not between 2 and 100 then raise exception 'invalid_name' using errcode = '22023'; end if;
  if (select count(*) from public.organizations o where o.created_by = v_uid) >= 20 then
    raise exception 'organization_limit_reached' using errcode = '54000';
  end if;
  if p_slug is null or btrim(p_slug) = '' then
    v_slug := trim(both '-' from regexp_replace(lower(v_name), '[^a-z0-9]+', '-', 'g'));
    v_slug := trim(both '-' from left(v_slug, 30));
    if char_length(v_slug) < 2 then v_slug := 'org'; end if;
    v_slug := v_slug || '-' || substr(encode(extensions.gen_random_bytes(3), 'hex'), 1, 6);
  else
    v_slug := lower(btrim(p_slug));
  end if;
  if v_slug !~ '^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$' then raise exception 'invalid_slug' using errcode = '22023'; end if;
  begin
    insert into public.organizations (name, slug, created_by) values (v_name, v_slug, v_uid) returning * into v_org;
  exception when unique_violation then
    raise exception 'slug_taken' using errcode = '23505';
  end;
  insert into public.organization_members (organization_id, user_id, role) values (v_org.id, v_uid, 'OWNER');
  perform core_private.log_event(v_org.id, 'organization.created', v_uid, jsonb_build_object('slug', v_org.slug));
  return v_org;
end $$;

create or replace function public.update_organization(p_org uuid, p_name text)
returns public.organizations language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(coalesce(p_name, ''));
  v_org public.organizations;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_role(p_org, array['OWNER','ADMIN']) then raise exception 'access_denied' using errcode = '42501'; end if;
  if char_length(v_name) not between 2 and 100 then raise exception 'invalid_name' using errcode = '22023'; end if;
  update public.organizations o set name = v_name where o.id = p_org returning * into v_org;
  perform core_private.log_event(p_org, 'organization.updated', null, jsonb_build_object('changed', jsonb_build_array('name')));
  return v_org;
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
    from public.organization_members m join public.organizations o on o.id = m.organization_id
    where m.user_id = v_uid order by o.created_at;
end $$;

create or replace function public.list_organization_members(p_org uuid)
returns table (user_id uuid, role text, full_name text, email text, joined_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare v_role text := core_private.member_role(p_org);
begin
  if v_role is null then raise exception 'access_denied' using errcode = '42501'; end if;
  return query
    select m.user_id, m.role, p.full_name,
           case when v_role in ('OWNER','ADMIN') then p.email else null end, m.created_at
    from public.organization_members m left join public.profiles p on p.id = m.user_id
    where m.organization_id = p_org order by m.created_at;
end $$;

create or replace function public.create_invitation(p_org uuid, p_email text, p_role text)
returns table (invitation_id uuid, invitation_token text, invitation_expires_at timestamptz)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := core_private.current_uid();
  v_caller text;
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_token text;
  v_id uuid;
  v_exp timestamptz := now() + interval '7 days';
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_caller := core_private.member_role(p_org);
  if v_caller is null or v_caller not in ('OWNER','ADMIN') then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_role is null or p_role not in ('ADMIN','MEMBER') then raise exception 'invalid_role' using errcode = '22023'; end if;
  if v_caller = 'ADMIN' and p_role <> 'MEMBER' then raise exception 'owner_required' using errcode = '42501'; end if;
  if char_length(v_email) not between 5 and 254 or v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'invalid_email' using errcode = '22023';
  end if;
  if exists (select 1 from public.organization_members m join auth.users u on u.id = m.user_id
             where m.organization_id = p_org and lower(u.email) = v_email) then
    raise exception 'already_member' using errcode = '23505';
  end if;
  update public.organization_invitations i set status = 'REVOKED', responded_at = now()
   where i.organization_id = p_org and i.email = v_email and i.status = 'PENDING' and i.expires_at <= now();
  if (select count(*) from public.organization_invitations i
       where i.organization_id = p_org and i.status = 'PENDING' and i.expires_at > now()) >= 100 then
    raise exception 'invitation_limit_reached' using errcode = '54000';
  end if;
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  begin
    insert into public.organization_invitations (organization_id, email, role, token_hash, invited_by, expires_at)
    values (p_org, v_email, p_role, encode(extensions.digest(v_token, 'sha256'), 'hex'), v_uid, v_exp)
    returning id into v_id;
  exception when unique_violation then
    raise exception 'invitation_pending' using errcode = '23505';
  end;
  perform core_private.log_event(p_org, 'invitation.created', null, jsonb_build_object('invitation_id', v_id, 'role', p_role));
  return query select v_id, v_token, v_exp;
end $$;

create or replace function public.list_invitations(p_org uuid)
returns table (id uuid, email text, role text, status text, expires_at timestamptz, created_at timestamptz, responded_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
begin
  if not core_private.has_role(p_org, array['OWNER','ADMIN']) then raise exception 'access_denied' using errcode = '42501'; end if;
  return query
    select i.id, i.email, i.role,
           case when i.status = 'PENDING' and i.expires_at <= now() then 'EXPIRED' else i.status end,
           i.expires_at, i.created_at, i.responded_at
    from public.organization_invitations i where i.organization_id = p_org order by i.created_at desc limit 200;
end $$;

create or replace function public.revoke_invitation(p_invitation uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_inv public.organization_invitations;
  v_caller text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_inv from public.organization_invitations i where i.id = p_invitation for update;
  if v_inv.id is null then raise exception 'access_denied' using errcode = '42501'; end if;
  v_caller := core_private.member_role(v_inv.organization_id);
  if v_caller is null or v_caller not in ('OWNER','ADMIN') then raise exception 'access_denied' using errcode = '42501'; end if;
  if v_caller = 'ADMIN' and v_inv.role <> 'MEMBER' then raise exception 'owner_required' using errcode = '42501'; end if;
  if v_inv.status <> 'PENDING' then raise exception 'invitation_not_pending' using errcode = '22023'; end if;
  update public.organization_invitations i
     set status = 'REVOKED', responded_at = now(), responded_by = core_private.current_uid() where i.id = v_inv.id;
  perform core_private.log_event(v_inv.organization_id, 'invitation.revoked', null, jsonb_build_object('invitation_id', v_inv.id));
end $$;

create or replace function public.accept_invitation(p_token text)
returns table (organization_id uuid, role text)
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_uid uuid := core_private.current_uid();
  v_inv public.organization_invitations;
  v_email text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_inv from public.organization_invitations i
   where i.token_hash = encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex') for update;
  select lower(u.email) into v_email from auth.users u where u.id = v_uid and u.email_confirmed_at is not null;
  -- message unique : n'indique pas si le jeton existe, est expiré ou destiné à un autre compte
  if v_inv.id is null or v_inv.status <> 'PENDING' or v_inv.expires_at <= now()
     or v_email is null or v_email <> v_inv.email then
    raise exception 'invitation_invalid' using errcode = '22023';
  end if;
  if exists (select 1 from public.organization_members m where m.organization_id = v_inv.organization_id and m.user_id = v_uid) then
    raise exception 'already_member' using errcode = '23505';
  end if;
  insert into public.organization_members (organization_id, user_id, role) values (v_inv.organization_id, v_uid, v_inv.role);
  update public.organization_invitations i set status = 'ACCEPTED', responded_at = now(), responded_by = v_uid where i.id = v_inv.id;
  perform core_private.log_event(v_inv.organization_id, 'invitation.accepted', v_uid, jsonb_build_object('invitation_id', v_inv.id));
  perform core_private.log_event(v_inv.organization_id, 'member.added', v_uid, jsonb_build_object('role', v_inv.role, 'via', 'invitation'));
  return query select v_inv.organization_id, v_inv.role;
end $$;

create or replace function public.decline_invitation(p_token text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_inv public.organization_invitations;
  v_email text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  select * into v_inv from public.organization_invitations i
   where i.token_hash = encode(extensions.digest(coalesce(p_token, ''), 'sha256'), 'hex') for update;
  select lower(u.email) into v_email from auth.users u where u.id = v_uid and u.email_confirmed_at is not null;
  if v_inv.id is null or v_inv.status <> 'PENDING' or v_inv.expires_at <= now()
     or v_email is null or v_email <> v_inv.email then
    raise exception 'invitation_invalid' using errcode = '22023';
  end if;
  update public.organization_invitations i set status = 'DECLINED', responded_at = now(), responded_by = v_uid where i.id = v_inv.id;
  perform core_private.log_event(v_inv.organization_id, 'invitation.declined', v_uid, jsonb_build_object('invitation_id', v_inv.id));
end $$;

create or replace function public.change_member_role(p_org uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = '' as $$
declare v_old text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.member_role(p_org) is distinct from 'OWNER' then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_role is null or p_role not in ('OWNER','ADMIN','MEMBER') then raise exception 'invalid_role' using errcode = '22023'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select m.role into v_old from public.organization_members m where m.organization_id = p_org and m.user_id = p_user for update;
  if v_old is null then raise exception 'member_not_found' using errcode = '22023'; end if;
  if v_old = p_role then return; end if;
  update public.organization_members m set role = p_role where m.organization_id = p_org and m.user_id = p_user;
  perform core_private.log_event(p_org, 'member.role_changed', p_user, jsonb_build_object('from', v_old, 'to', p_role));
end $$;

create or replace function public.remove_member(p_org uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_caller text;
  v_target text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_caller := core_private.member_role(p_org);
  if v_caller is null or v_caller not in ('OWNER','ADMIN') then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_user = v_uid then raise exception 'use_leave_organization' using errcode = '22023'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select m.role into v_target from public.organization_members m where m.organization_id = p_org and m.user_id = p_user for update;
  if v_target is null then raise exception 'member_not_found' using errcode = '22023'; end if;
  if v_caller = 'ADMIN' and v_target <> 'MEMBER' then raise exception 'owner_required' using errcode = '42501'; end if;
  delete from public.organization_members m where m.organization_id = p_org and m.user_id = p_user;
  perform core_private.log_event(p_org, 'member.removed', p_user, jsonb_build_object('role', v_target));
end $$;

create or replace function public.leave_organization(p_org uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := core_private.current_uid();
  v_role text;
begin
  if v_uid is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  v_role := core_private.member_role(p_org);
  if v_role is null then raise exception 'access_denied' using errcode = '42501'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  delete from public.organization_members m where m.organization_id = p_org and m.user_id = v_uid;
  perform core_private.log_event(p_org, 'member.left', v_uid, jsonb_build_object('role', v_role));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.create_organization(text,text)','public.update_organization(uuid,text)','public.list_my_organizations()',
    'public.list_organization_members(uuid)','public.create_invitation(uuid,text,text)','public.list_invitations(uuid)',
    'public.revoke_invitation(uuid)','public.accept_invitation(text)','public.decline_invitation(text)',
    'public.change_member_role(uuid,uuid,text)','public.remove_member(uuid,uuid)','public.leave_organization(uuid)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
