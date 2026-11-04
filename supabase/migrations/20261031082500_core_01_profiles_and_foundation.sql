-- HOMNEX CORE Phase 1 — 01 : fondation + profils (additive)
create schema if not exists core_private;
revoke all on schema core_private from public, anon;
grant usage on schema core_private to authenticated;

create or replace function core_private.touch_updated_at() returns trigger language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

alter table public.profiles add column if not exists email text;
alter table public.profiles add column if not exists updated_at timestamptz not null default now();
alter table public.profiles add constraint profiles_full_name_len check (full_name is null or char_length(full_name) between 1 and 120);
alter table public.profiles add constraint profiles_avatar_url_https check (avatar_url is null or (avatar_url ~* '^https://' and char_length(avatar_url) <= 500));
alter table public.profiles add constraint profiles_phone_len check (phone is null or char_length(phone) <= 30);
create trigger profiles_touch_updated_at before update on public.profiles for each row execute function core_private.touch_updated_at();

create or replace function core_private.handle_new_user() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name, email)
  values (new.id, nullif(left(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), 120), ''), new.email)
  on conflict (id) do nothing;
  return new;
end $$;
revoke all on function core_private.handle_new_user() from public, anon, authenticated;

create or replace function core_private.handle_user_email_change() returns trigger language plpgsql security definer set search_path = '' as $$
begin update public.profiles set email = new.email where id = new.id; return new; end $$;
revoke all on function core_private.handle_user_email_change() from public, anon, authenticated;

create trigger on_auth_user_created after insert on auth.users for each row execute function core_private.handle_new_user();
create trigger on_auth_user_email_changed after update of email on auth.users for each row
  when (old.email is distinct from new.email) execute function core_private.handle_user_email_change();

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (full_name, phone, avatar_url) on public.profiles to authenticated;
drop policy if exists profiles_insert_own on public.profiles;
