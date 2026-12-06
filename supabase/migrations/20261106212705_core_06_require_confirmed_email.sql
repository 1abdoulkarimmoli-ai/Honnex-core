-- HOMNEX CORE — 06 : un compte dont l'e-mail n'est pas confirmé n'a accès à aucune donnée d'organisation.
create or replace function core_private.current_uid()
returns uuid language plpgsql stable security definer set search_path = '' as $$
declare v uuid := auth.uid();
begin
  if v is null then return null; end if;
  if exists (
    select 1 from auth.users u
    where u.id = v
      and u.deleted_at is null
      and u.email_confirmed_at is not null
      and (u.banned_until is null or u.banned_until <= now())
  ) then
    return v;
  end if;
  return null;
end $$;
