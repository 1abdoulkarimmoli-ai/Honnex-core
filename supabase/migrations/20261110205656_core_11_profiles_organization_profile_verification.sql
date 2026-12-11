-- HOMNEX CORE 1.2 — 11 : profils utilisateur, profil d'entreprise, vérification manuelle (additif)
alter table public.audit_events drop constraint if exists audit_events_event_type_check;
alter table public.audit_events add constraint audit_events_event_type_check check (event_type in (
  'organization.created','organization.updated',
  'invitation.created','invitation.accepted','invitation.declined','invitation.revoked',
  'member.added','member.role_changed','member.removed','member.left',
  'member.position_changed','member.permission_changed',
  'location.created','location.updated','location.deactivated',
  'organization.profile_updated','organization.verification_submitted','organization.verification_changed'
));

-- Profil personnel : prénom, nom, nom d'utilisateur
alter table public.profiles
  add column first_name text check (first_name is null or char_length(first_name) between 1 and 60),
  add column last_name text check (last_name is null or char_length(last_name) between 1 and 60),
  add column username text check (username is null or username ~ '^[a-z0-9_.]{3,30}$');
create unique index profiles_username_uq on public.profiles (lower(username)) where username is not null;
grant update (first_name, last_name, username) on public.profiles to authenticated;

-- Préférences personnelles
create table public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  locale text not null default 'fr' check (locale in ('fr','en')),
  timezone text not null default 'Africa/Abidjan' check (char_length(timezone) between 3 and 64),
  updated_at timestamptz not null default now()
);
create trigger user_settings_touch_updated_at before update on public.user_settings
  for each row execute function core_private.touch_updated_at();
alter table public.user_settings enable row level security;
create policy user_settings_select_own on public.user_settings for select to authenticated using (user_id = core_private.current_uid());
create policy user_settings_insert_own on public.user_settings for insert to authenticated with check (user_id = core_private.current_uid());
create policy user_settings_update_own on public.user_settings for update to authenticated
  using (user_id = core_private.current_uid()) with check (user_id = core_private.current_uid());
revoke all on public.user_settings from anon, authenticated;
grant select on public.user_settings to authenticated;
grant insert (user_id, locale, timezone) on public.user_settings to authenticated;
grant update (locale, timezone) on public.user_settings to authenticated;

-- Profil d'entreprise
create table public.organization_profiles (
  organization_id uuid primary key references public.organizations(id) on delete cascade,
  legal_name text check (legal_name is null or (char_length(legal_name) between 2 and 120 and legal_name !~* '(https?://|www\.|://)')),
  trade_name text check (trade_name is null or (char_length(trade_name) between 2 and 120 and trade_name !~* '(https?://|www\.|://)')),
  logo_url text check (logo_url is null or (logo_url ~* '^https://' and char_length(logo_url) <= 500)),
  sector text check (sector is null or char_length(sector) <= 80),
  business_type text check (business_type is null or char_length(business_type) <= 80),
  country text not null default 'CI' check (country ~ '^[A-Z]{2}$'),
  city text check (city is null or char_length(city) <= 80),
  address text check (address is null or char_length(address) <= 200),
  phone text check (phone is null or phone ~ '^[0-9+() .-]{6,30}$'),
  email text check (email is null or (char_length(email) <= 254 and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  website text check (website is null or (website ~* '^https://' and char_length(website) <= 200)),
  description text check (description is null or char_length(description) <= 1000),
  currency text not null default 'XOF' check (currency ~ '^[A-Z]{3}$'),
  registration_type text check (registration_type is null or registration_type in ('RCCM','IDU','NIF','OTHER')),
  registration_number text check (registration_number is null or registration_number ~ '^[A-Za-z0-9./ -]{3,50}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger organization_profiles_touch_updated_at before update on public.organization_profiles
  for each row execute function core_private.touch_updated_at();

insert into public.organization_profiles (organization_id) select o.id from public.organizations o on conflict do nothing;

create or replace function core_private.create_org_profile()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.organization_profiles (organization_id) values (new.id) on conflict do nothing;
  return new;
end $$;
revoke all on function core_private.create_org_profile() from public, anon, authenticated;
create trigger organizations_create_profile after insert on public.organizations
  for each row execute function core_private.create_org_profile();

alter table public.organization_profiles enable row level security;
create policy organization_profiles_select on public.organization_profiles
  for select to authenticated using (core_private.can_view_all(organization_id));
revoke all on public.organization_profiles from anon, authenticated;
grant select on public.organization_profiles to authenticated;

-- Vérification manuelle (aucune API officielle supposée)
create table public.platform_admins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.platform_admins enable row level security;
revoke all on public.platform_admins from anon, authenticated;

create or replace function core_private.is_platform_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.platform_admins a where a.user_id = core_private.current_uid())
$$;
revoke all on function core_private.is_platform_admin() from public, anon, authenticated;

create table public.organization_verifications (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  status text not null default 'PENDING' check (status in ('PENDING','IN_REVIEW','VERIFIED','INFO_REQUESTED','REJECTED')),
  registration_type text,
  registration_number text,
  document_path text check (document_path is null or document_path ~ '^[0-9a-f-]{36}/[A-Za-z0-9._-]{1,100}$'),
  submitted_by uuid references auth.users(id) on delete set null,
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  reviewer_note text check (reviewer_note is null or char_length(reviewer_note) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index organization_verifications_open_uq on public.organization_verifications (organization_id)
  where status in ('PENDING','IN_REVIEW','INFO_REQUESTED');
create index organization_verifications_org_idx on public.organization_verifications (organization_id, created_at desc);
create trigger organization_verifications_touch_updated_at before update on public.organization_verifications
  for each row execute function core_private.touch_updated_at();

alter table public.organization_verifications enable row level security;
create policy organization_verifications_select on public.organization_verifications
  for select to authenticated
  using (core_private.can_view_all(organization_id) or core_private.has_permission(organization_id, 'organization.settings.update'));
revoke all on public.organization_verifications from anon, authenticated;
grant select on public.organization_verifications to authenticated;

-- Modifier l'identité officielle invalide une vérification acquise
create or replace function core_private.invalidate_verification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if (new.legal_name, new.registration_type, new.registration_number)
     is distinct from (old.legal_name, old.registration_type, old.registration_number) then
    update public.organization_verifications v
       set status = 'INFO_REQUESTED', reviewed_by = null, reviewed_at = now(),
           reviewer_note = 'Informations d''identification modifiées : une nouvelle vérification est nécessaire.'
     where v.organization_id = new.organization_id and v.status = 'VERIFIED';
  end if;
  return new;
end $$;
revoke all on function core_private.invalidate_verification() from public, anon, authenticated;
create trigger organization_profiles_invalidate_verification after update on public.organization_profiles
  for each row execute function core_private.invalidate_verification();

-- Utilitaire de validation de texte
create or replace function core_private.clean_text(p text, p_min integer, p_max integer, p_field text)
returns text language plpgsql immutable set search_path = '' as $$
declare v text := nullif(btrim(coalesce(p, '')), '');
begin
  if v is null then return null; end if;
  if char_length(v) < p_min or char_length(v) > p_max then
    raise exception 'invalid_%', p_field using errcode = '22023';
  end if;
  return v;
end $$;
revoke all on function core_private.clean_text(text, integer, integer, text) from public, anon, authenticated;

-- RPC : profil de l'entreprise
create or replace function public.update_organization_profile(p_org uuid, p_data jsonb)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_cur public.organization_profiles; k text; v_changed text[] := '{}';
  v_legal text; v_trade text; v_logo text; v_sector text; v_btype text; v_country text; v_city text; v_addr text;
  v_phone text; v_email text; v_web text; v_desc text; v_cy text; v_rtype text; v_rnum text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'organization.settings.update') then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_data is null or jsonb_typeof(p_data) <> 'object' then raise exception 'invalid_data' using errcode = '22023'; end if;
  if (select count(*) from jsonb_object_keys(p_data)) > 20 then raise exception 'invalid_data' using errcode = '22023'; end if;
  for k in select jsonb_object_keys(p_data) loop
    if k not in ('legal_name','trade_name','logo_url','sector','business_type','country','city','address','phone','email','website','description','currency','registration_type','registration_number') then
      raise exception 'unknown_field' using errcode = '22023';
    end if;
    v_changed := v_changed || k;
  end loop;

  select * into v_cur from public.organization_profiles p where p.organization_id = p_org for update;
  if v_cur.organization_id is null then
    insert into public.organization_profiles (organization_id) values (p_org);
    select * into v_cur from public.organization_profiles p where p.organization_id = p_org for update;
  end if;

  v_legal  := case when p_data ? 'legal_name' then core_private.clean_text(p_data ->> 'legal_name', 2, 120, 'legal_name') else v_cur.legal_name end;
  v_trade  := case when p_data ? 'trade_name' then core_private.clean_text(p_data ->> 'trade_name', 2, 120, 'trade_name') else v_cur.trade_name end;
  v_logo   := case when p_data ? 'logo_url' then core_private.clean_text(p_data ->> 'logo_url', 10, 500, 'logo_url') else v_cur.logo_url end;
  v_sector := case when p_data ? 'sector' then core_private.clean_text(p_data ->> 'sector', 2, 80, 'sector') else v_cur.sector end;
  v_btype  := case when p_data ? 'business_type' then core_private.clean_text(p_data ->> 'business_type', 2, 80, 'business_type') else v_cur.business_type end;
  v_country:= case when p_data ? 'country' then upper(core_private.clean_text(p_data ->> 'country', 2, 2, 'country')) else v_cur.country end;
  v_city   := case when p_data ? 'city' then core_private.clean_text(p_data ->> 'city', 2, 80, 'city') else v_cur.city end;
  v_addr   := case when p_data ? 'address' then core_private.clean_text(p_data ->> 'address', 3, 200, 'address') else v_cur.address end;
  v_phone  := case when p_data ? 'phone' then core_private.clean_text(p_data ->> 'phone', 6, 30, 'phone') else v_cur.phone end;
  v_email  := case when p_data ? 'email' then lower(core_private.clean_text(p_data ->> 'email', 5, 254, 'email')) else v_cur.email end;
  v_web    := case when p_data ? 'website' then core_private.clean_text(p_data ->> 'website', 10, 200, 'website') else v_cur.website end;
  v_desc   := case when p_data ? 'description' then core_private.clean_text(p_data ->> 'description', 2, 1000, 'description') else v_cur.description end;
  v_cy     := case when p_data ? 'currency' then upper(core_private.clean_text(p_data ->> 'currency', 3, 3, 'currency')) else v_cur.currency end;
  v_rtype  := case when p_data ? 'registration_type' then upper(core_private.clean_text(p_data ->> 'registration_type', 3, 10, 'registration_type')) else v_cur.registration_type end;
  v_rnum   := case when p_data ? 'registration_number' then core_private.clean_text(p_data ->> 'registration_number', 3, 50, 'registration_number') else v_cur.registration_number end;

  if v_country is null then v_country := v_cur.country; end if;
  if v_cy is null then v_cy := v_cur.currency; end if;
  if v_legal ~* '(https?://|www\.|://)' or v_trade ~* '(https?://|www\.|://)' then raise exception 'invalid_name_link' using errcode = '22023'; end if;
  if v_logo is not null and v_logo !~* '^https://' then raise exception 'invalid_logo_url' using errcode = '22023'; end if;
  if v_web is not null and v_web !~* '^https://' then raise exception 'invalid_website' using errcode = '22023'; end if;
  if v_phone is not null and v_phone !~ '^[0-9+() .-]{6,30}$' then raise exception 'invalid_phone' using errcode = '22023'; end if;
  if v_email is not null and v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'invalid_email' using errcode = '22023'; end if;
  if v_country !~ '^[A-Z]{2}$' then raise exception 'invalid_country' using errcode = '22023'; end if;
  if v_cy !~ '^[A-Z]{3}$' then raise exception 'invalid_currency' using errcode = '22023'; end if;
  if v_rtype is not null and v_rtype not in ('RCCM','IDU','NIF','OTHER') then raise exception 'invalid_registration_type' using errcode = '22023'; end if;
  if v_rnum is not null and v_rnum !~ '^[A-Za-z0-9./ -]{3,50}$' then raise exception 'invalid_registration_number' using errcode = '22023'; end if;

  update public.organization_profiles p set
    legal_name = v_legal, trade_name = v_trade, logo_url = v_logo, sector = v_sector, business_type = v_btype,
    country = v_country, city = v_city, address = v_addr, phone = v_phone, email = v_email, website = v_web,
    description = v_desc, currency = v_cy, registration_type = v_rtype, registration_number = v_rnum
  where p.organization_id = p_org;
  perform core_private.log_event(p_org, 'organization.profile_updated', null, jsonb_build_object('changed', to_jsonb(v_changed)));
end $$;

create or replace function public.get_organization_profile(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_p public.organization_profiles; v_full boolean; v_ver text;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.is_member(p_org) then raise exception 'access_denied' using errcode = '42501'; end if;
  select * into v_p from public.organization_profiles p where p.organization_id = p_org;
  v_full := core_private.can_view_all(p_org) or core_private.has_permission(p_org, 'organization.settings.update');
  select v.status into v_ver from public.organization_verifications v where v.organization_id = p_org order by v.created_at desc limit 1;
  if v_full then
    return jsonb_build_object('legal_name', v_p.legal_name, 'trade_name', v_p.trade_name, 'logo_url', v_p.logo_url,
      'sector', v_p.sector, 'business_type', v_p.business_type, 'country', v_p.country, 'city', v_p.city,
      'address', v_p.address, 'phone', v_p.phone, 'email', v_p.email, 'website', v_p.website,
      'description', v_p.description, 'currency', v_p.currency, 'registration_type', v_p.registration_type,
      'registration_number', v_p.registration_number,
      'verification_status', coalesce(v_ver, 'NOT_SUBMITTED'), 'is_verified', coalesce(v_ver = 'VERIFIED', false));
  end if;
  return jsonb_build_object('legal_name', v_p.legal_name, 'trade_name', v_p.trade_name, 'logo_url', v_p.logo_url,
    'sector', v_p.sector, 'city', v_p.city, 'country', v_p.country, 'currency', v_p.currency,
    'is_verified', coalesce(v_ver = 'VERIFIED', false));
end $$;

create or replace function public.submit_verification(p_org uuid, p_document_path text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_p public.organization_profiles; v_last public.organization_verifications; v_id uuid; v_doc text := nullif(btrim(coalesce(p_document_path, '')), '');
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.has_permission(p_org, 'organization.settings.update') then raise exception 'access_denied' using errcode = '42501'; end if;
  if v_doc is not null and v_doc !~ ('^' || p_org::text || '/[A-Za-z0-9._-]{1,100}$') then raise exception 'invalid_document_path' using errcode = '22023'; end if;
  perform 1 from public.organizations o where o.id = p_org for update;
  select * into v_p from public.organization_profiles p where p.organization_id = p_org;
  if v_p.legal_name is null or v_p.registration_type is null or v_p.registration_number is null then
    raise exception 'profile_incomplete' using errcode = '22023';
  end if;
  select * into v_last from public.organization_verifications v where v.organization_id = p_org order by v.created_at desc limit 1;
  if v_last.id is not null and v_last.status = 'VERIFIED' then raise exception 'already_verified' using errcode = '22023'; end if;
  if v_last.id is not null and v_last.status in ('PENDING','IN_REVIEW') then raise exception 'verification_already_open' using errcode = '23505'; end if;
  if v_last.id is not null and v_last.status = 'INFO_REQUESTED' then
    update public.organization_verifications v
       set status = 'PENDING', registration_type = v_p.registration_type, registration_number = v_p.registration_number,
           document_path = coalesce(v_doc, v.document_path), submitted_by = core_private.current_uid(), submitted_at = now(),
           reviewed_by = null, reviewed_at = null
     where v.id = v_last.id returning v.id into v_id;
  else
    insert into public.organization_verifications (organization_id, registration_type, registration_number, document_path, submitted_by)
    values (p_org, v_p.registration_type, v_p.registration_number, v_doc, core_private.current_uid()) returning id into v_id;
  end if;
  perform core_private.log_event(p_org, 'organization.verification_submitted', null, jsonb_build_object('verification_id', v_id));
  return v_id;
end $$;

create or replace function public.get_verification_status(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v public.organization_verifications;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not (core_private.can_view_all(p_org) or core_private.has_permission(p_org, 'organization.settings.update')) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  select * into v from public.organization_verifications x where x.organization_id = p_org order by x.created_at desc limit 1;
  if v.id is null then return jsonb_build_object('status', 'NOT_SUBMITTED'); end if;
  return jsonb_build_object('status', v.status, 'case_id', v.id, 'submitted_at', v.submitted_at, 'reviewed_at', v.reviewed_at,
    'note', case when v.status in ('INFO_REQUESTED','REJECTED') then v.reviewer_note else null end);
end $$;

-- Côté plateforme : seul un administrateur de la plateforme peut instruire une vérification
create or replace function public.review_organization_verification(p_case uuid, p_status text, p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v public.organization_verifications; v_note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if not core_private.is_platform_admin() then raise exception 'access_denied' using errcode = '42501'; end if;
  if p_status is null or p_status not in ('IN_REVIEW','VERIFIED','INFO_REQUESTED','REJECTED') then raise exception 'invalid_status' using errcode = '22023'; end if;
  if p_status in ('INFO_REQUESTED','REJECTED') and v_note is null then raise exception 'note_required' using errcode = '22023'; end if;
  select * into v from public.organization_verifications x where x.id = p_case for update;
  if v.id is null then raise exception 'case_not_found' using errcode = '22023'; end if;
  if v.status not in ('PENDING','IN_REVIEW') then raise exception 'case_not_reviewable' using errcode = '22023'; end if;
  update public.organization_verifications x
     set status = p_status, reviewed_by = core_private.current_uid(), reviewed_at = now(), reviewer_note = v_note
   where x.id = p_case;
  perform core_private.log_event(v.organization_id, 'organization.verification_changed', null,
    jsonb_build_object('verification_id', v.id, 'status', p_status));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.update_organization_profile(uuid,jsonb)','public.get_organization_profile(uuid)',
    'public.submit_verification(uuid,text)','public.get_verification_status(uuid)',
    'public.review_organization_verification(uuid,text,text)'
  ] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
