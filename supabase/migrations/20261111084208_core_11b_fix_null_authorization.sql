-- HOMNEX CORE 1.2 — 11b : correctif de sécurité (NULL dans les contrôles d'autorisation)
-- is_founder / can_view_all renvoyaient NULL pour un non-membre, ce qui désactivait les contrôles écrits
-- sous la forme `if not (can_view_all(...) or ...)`. Elles renvoient désormais toujours true/false.
create or replace function core_private.is_founder(p_org uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(core_private.member_role(p_org) = 'OWNER', false)
$$;

create or replace function core_private.can_view_all(p_org uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(
    core_private.is_founder(p_org) or exists (
      select 1 from public.member_roles mr join public.roles r on r.id = mr.role_id
      where mr.organization_id = p_org and mr.user_id = core_private.current_uid() and r.code = 'DIRECTOR'),
    false)
$$;

create or replace function public.get_verification_status(p_org uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v public.organization_verifications;
begin
  if core_private.current_uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  if core_private.member_role(p_org) is null then raise exception 'access_denied' using errcode = '42501'; end if;
  if not coalesce(core_private.can_view_all(p_org) or core_private.has_permission(p_org, 'organization.settings.update'), false) then
    raise exception 'access_denied' using errcode = '42501';
  end if;
  select * into v from public.organization_verifications x where x.organization_id = p_org order by x.created_at desc limit 1;
  if v.id is null then return jsonb_build_object('status', 'NOT_SUBMITTED'); end if;
  return jsonb_build_object('status', v.status, 'case_id', v.id, 'submitted_at', v.submitted_at, 'reviewed_at', v.reviewed_at,
    'note', case when v.status in ('INFO_REQUESTED','REJECTED') then v.reviewer_note else null end);
end $$;
revoke all on function public.get_verification_status(uuid) from public, anon;
grant execute on function public.get_verification_status(uuid) to authenticated;
