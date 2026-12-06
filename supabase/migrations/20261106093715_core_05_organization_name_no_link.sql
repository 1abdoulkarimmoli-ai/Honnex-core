-- HOMNEX CORE — 05 : un nom d'organisation ne peut pas être un lien (ex. lien d'invitation collé par erreur)
alter table public.organizations
  add constraint organizations_name_no_link check (name !~* '(https?://|www\.|://)');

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
  if v_name ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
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
  if v_name ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
  update public.organizations o set name = v_name where o.id = p_org returning * into v_org;
  perform core_private.log_event(p_org, 'organization.updated', null, jsonb_build_object('changed', jsonb_build_array('name')));
  return v_org;
end $$;
