-- HOMNEX CORE Phase 1 — suite de sécurité (125 vérifications)
-- Usage : psql "$DATABASE_URL" -f supabase/tests/security_suite.sql
-- Le script ouvre sa propre transaction (begin;). La dernière instruction lève volontairement une erreur
-- "RESULT total=N fail=M" (détail PASS/FAIL en dessous) ; la transaction est alors annulée par `rollback;`
-- final : aucun utilisateur, organisation ni événement d'audit de test ne subsiste (audit_events est append-only).
-- À exécuter sur une base locale/jetable ou de développement.
begin;
create temp table res(seq serial, n text, ok boolean, detail text);
create temp table ctx(k text primary key, v text);
create function pg_temp.o(p text) returns text language sql as $$ select v from ctx where k = p $$;
create function pg_temp.u(p text) returns uuid language sql as $$ select v::uuid from ctx where k = p $$;
create function pg_temp.run_as(p_uid uuid, p_role text, p_sql text) returns text language plpgsql as $$
declare v text;
begin
  perform set_config('request.jwt.claims', case when p_uid is null then '' else json_build_object('sub', p_uid, 'role', p_role)::text end, true);
  execute format('set local role %I', p_role);
  begin
    if p_sql like 'cmd:%' then execute substr(p_sql, 5); v := 'done';
    else execute p_sql into v; end if;
  exception when others then
    reset role;
    return 'ERR[' || sqlstate || '] ' || sqlerrm;
  end;
  reset role;
  return 'OK:' || coalesce(v, 'null');
end $$;
create function pg_temp.x(p_name text, p_who text, p_sql text, p_expect text, p_key text default null) returns void language plpgsql as $$
declare r text;
begin
  r := pg_temp.run_as(case when p_who in ('anon','pg','auth0') then null else pg_temp.u(p_who) end,
    case p_who when 'anon' then 'anon' when 'pg' then 'postgres' else 'authenticated' end, p_sql);
  if p_key is not null and r like 'OK:%' then insert into ctx values (p_key, substr(r, 4)) on conflict (k) do update set v = excluded.v; end if;
  insert into res(n, ok, detail) values (p_name, r like p_expect,
    case when r like p_expect then null else 'attendu ' || p_expect || ' / obtenu ' || left(r, 160) end);
end $$;

insert into auth.users (id,email,aud,role,email_confirmed_at,banned_until,deleted_at,raw_user_meta_data,created_at,updated_at) values
 ('a0000000-0000-0000-0000-000000000001','owner.a@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Owner A"}',now(),now()),
 ('a0000000-0000-0000-0000-000000000002','admin.a@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Admin A"}',now(),now()),
 ('a0000000-0000-0000-0000-000000000003','member.a@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Member A"}',now(),now()),
 ('a0000000-0000-0000-0000-000000000004','member.c@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Member C"}',now(),now()),
 ('b0000000-0000-0000-0000-000000000001','owner.b@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Owner B"}',now(),now()),
 ('b0000000-0000-0000-0000-000000000002','member.b@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Member B"}',now(),now()),
 ('c0000000-0000-0000-0000-000000000001','outsider@homnex.test','authenticated','authenticated',now(),null,null,'{"full_name":"Outsider"}',now(),now()),
 ('e0000000-0000-0000-0000-000000000001','banned@homnex.test','authenticated','authenticated',now(),now()+interval '1 day',null,'{}',now(),now()),
 ('e0000000-0000-0000-0000-000000000002','deleted@homnex.test','authenticated','authenticated',now(),null,now(),'{}',now(),now());
insert into ctx values
 ('oa','a0000000-0000-0000-0000-000000000001'),('aa','a0000000-0000-0000-0000-000000000002'),
 ('ma','a0000000-0000-0000-0000-000000000003'),('mc','a0000000-0000-0000-0000-000000000004'),
 ('ob','b0000000-0000-0000-0000-000000000001'),('mb','b0000000-0000-0000-0000-000000000002'),
 ('xx','c0000000-0000-0000-0000-000000000001'),('bn','e0000000-0000-0000-0000-000000000001'),
 ('dl','e0000000-0000-0000-0000-000000000002');

-- Authentification / profils
select pg_temp.x('AUTH-01 profil créé à l''inscription','pg','select count(*) from public.profiles where email like ''%@homnex.test''','OK:9');
select pg_temp.x('AUTH-02 anon ne lit pas organizations','anon','select count(*) from public.organizations','ERR[42501] permission denied%');
select pg_temp.x('AUTH-03 anon ne crée pas d''organisation','anon','select id from public.create_organization(''Hack'')','ERR[42501] permission denied%');
select pg_temp.x('AUTH-04 anon ne lit pas profiles','anon','select count(*) from public.profiles','ERR[42501] permission denied%');
select pg_temp.x('AUTH-05 session sans identité refusée','auth0','select id from public.create_organization(''Hack'')','ERR[28000] not_authenticated');
select pg_temp.x('AUTH-06 utilisateur banni refusé','bn','select id from public.create_organization(''Hack'')','ERR[28000] not_authenticated');
select pg_temp.x('AUTH-07 utilisateur supprimé refusé','dl','select count(*) from public.list_my_organizations()','ERR[28000] not_authenticated');
select pg_temp.x('AUTH-08 anon ne peut pas accepter une invitation','anon','select * from public.accept_invitation(''x'')','ERR[42501] permission denied%');
select pg_temp.x('AUTH-09 authenticated ne lit pas auth.users','ma','select count(*) from auth.users','ERR[42501]%');
select pg_temp.x('AUTH-10 authenticated ne peut pas appeler log_event','oa','select core_private.log_event(null,''organization.created'')','ERR[42501]%');
-- Organisations
select pg_temp.x('ORG-01 OWNER A crée A','oa','select id from public.create_organization(''Boutique A'')','OK:%','orgA');
select pg_temp.x('ORG-02 OWNER B crée B','ob','select id from public.create_organization(''Restaurant B'')','OK:%','orgB');
select pg_temp.x('ORG-03 slug invalide','oa','select id from public.create_organization(''Test'',''A'')','ERR[22023] invalid_slug');
select pg_temp.x('ORG-04 nom invalide','oa','select id from public.create_organization(''x'')','ERR[22023] invalid_name');
select pg_temp.x('ORG-05 A voit 1 organisation (RPC)','oa','select count(*) from public.list_my_organizations()','OK:1');
select pg_temp.x('ORG-06 A voit 1 organisation (RLS)','oa','select count(*) from public.organizations','OK:1');
select pg_temp.x('ORG-07 A ne voit pas B','oa',format('select count(*) from public.organizations where id=%L',pg_temp.o('orgB')),'OK:0');
select pg_temp.x('ORG-08 INSERT direct refusé','oa','cmd:insert into public.organizations(name,slug) values (''Direct'',''direct-org'')','ERR[42501] permission denied%');
select pg_temp.x('ORG-09 UPDATE direct refusé','oa',format('cmd:update public.organizations set name=''hack'' where id=%L',pg_temp.o('orgA')),'ERR[42501] permission denied%');
select pg_temp.x('ORG-10 DELETE direct refusé','oa',format('cmd:delete from public.organizations where id=%L',pg_temp.o('orgA')),'ERR[42501] permission denied%');
select pg_temp.x('ORG-11 sans organisation : liste vide','xx','select count(*) from public.list_my_organizations()','OK:0');
-- Invitations
select pg_temp.x('INV-01 OWNER invite un ADMIN','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'ADMIN.A@homnex.test','ADMIN'),'OK:%','tokAdmin');
select pg_temp.x('INV-02 doublon refusé','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'admin.a@homnex.test','ADMIN'),'ERR[23505] invitation_pending');
select pg_temp.x('INV-03 rôle OWNER refusé','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'x@homnex.test','OWNER'),'ERR[22023] invalid_role');
select pg_temp.x('INV-04 email invalide','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'pas-un-email','MEMBER'),'ERR[22023] invalid_email');
select pg_temp.x('INV-05 mauvais compte','xx',format('select organization_id from public.accept_invitation(%L)',pg_temp.o('tokAdmin')),'ERR[22023] invitation_invalid');
select pg_temp.x('INV-06 jeton inconnu','xx','select organization_id from public.accept_invitation(''jeton-invalide'')','ERR[22023] invitation_invalid');
select pg_temp.x('INV-07 destinataire accepte','aa',format('select role from public.accept_invitation(%L)',pg_temp.o('tokAdmin')),'OK:ADMIN');
select pg_temp.x('INV-08 réutilisation refusée','aa',format('select role from public.accept_invitation(%L)',pg_temp.o('tokAdmin')),'ERR[22023] invitation_invalid');
select pg_temp.x('INV-09 OWNER invite un MEMBER','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'member.a@homnex.test','MEMBER'),'OK:%','tokMa');
select pg_temp.x('INV-10 MEMBER accepte','ma',format('select role from public.accept_invitation(%L)',pg_temp.o('tokMa')),'OK:MEMBER');
select pg_temp.x('INV-11 invite C','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'member.c@homnex.test','MEMBER'),'OK:%','tokMc');
select pg_temp.x('INV-12 C accepte','mc',format('select role from public.accept_invitation(%L)',pg_temp.o('tokMc')),'OK:MEMBER');
select pg_temp.x('INV-13 invite l''outsider','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'outsider@homnex.test','MEMBER'),'OK:%','tokExp');
select pg_temp.x('INV-14 (setup) expiration forcée','pg','with x as (update public.organization_invitations set created_at=now()-interval ''3 days'', expires_at=now()-interval ''1 day'' where email=''outsider@homnex.test'' returning 1) select count(*) from x','OK:1');
select pg_temp.x('INV-15 invitation expirée refusée','xx',format('select organization_id from public.accept_invitation(%L)',pg_temp.o('tokExp')),'ERR[22023] invitation_invalid');
select pg_temp.x('INV-16 expirée ne bloque pas une nouvelle','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'outsider@homnex.test','MEMBER'),'OK:%','tokOut');
select pg_temp.x('INV-17 refus par le destinataire','xx',format('select public.decline_invitation(%L)',pg_temp.o('tokOut')),'OK:%');
select pg_temp.x('INV-18 refusée non réutilisable','xx',format('select organization_id from public.accept_invitation(%L)',pg_temp.o('tokOut')),'ERR[22023] invitation_invalid');
select pg_temp.x('INV-19 invitation à révoquer','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'revoked@homnex.test','MEMBER'),'OK:%','tokRev');
select pg_temp.x('INV-20 liste (OWNER)','oa',format('select id from public.list_invitations(%L) where email=''revoked@homnex.test''',pg_temp.o('orgA')),'OK:%','invRev');
select pg_temp.x('INV-21 OWNER révoque','oa',format('select public.revoke_invitation(%L)',pg_temp.o('invRev')),'OK:%');
select pg_temp.x('INV-22 double révocation refusée','oa',format('select public.revoke_invitation(%L)',pg_temp.o('invRev')),'ERR[22023] invitation_not_pending');
select pg_temp.x('INV-23 révoquée non acceptable','xx',format('select organization_id from public.accept_invitation(%L)',pg_temp.o('tokRev')),'ERR[22023] invitation_invalid');
-- Permissions
select pg_temp.x('PERM-01 ADMIN invite un MEMBER','aa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'m2@homnex.test','MEMBER'),'OK:%');
select pg_temp.x('PERM-02 ADMIN n''invite pas un ADMIN','aa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'a2@homnex.test','ADMIN'),'ERR[42501] owner_required');
select pg_temp.x('PERM-03 ADMIN liste les invitations','aa',format('select id from public.list_invitations(%L) where email=''m2@homnex.test''',pg_temp.o('orgA')),'OK:%','invM2');
select pg_temp.x('PERM-04 MEMBER ne révoque pas','ma',format('select public.revoke_invitation(%L)',pg_temp.o('invM2')),'ERR[42501] access_denied');
select pg_temp.x('PERM-05 MEMBER n''invite pas','ma',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'z@homnex.test','MEMBER'),'ERR[42501] access_denied');
select pg_temp.x('PERM-06 MEMBER ne liste pas les invitations','ma',format('select count(*) from public.list_invitations(%L)',pg_temp.o('orgA')),'ERR[42501] access_denied');
select pg_temp.x('PERM-07 MEMBER ne modifie pas l''organisation','ma',format('select id from public.update_organization(%L,%L)',pg_temp.o('orgA'),'Piraté'),'ERR[42501] access_denied');
select pg_temp.x('PERM-08 MEMBER ne s''attribue pas OWNER','ma',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'OWNER'),'ERR[42501] access_denied');
select pg_temp.x('PERM-09 MEMBER ne s''attribue pas ADMIN','ma',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'ADMIN'),'ERR[42501] access_denied');
select pg_temp.x('PERM-10 MEMBER ne retire personne','ma',format('select public.remove_member(%L,%L)',pg_temp.o('orgA'),pg_temp.u('aa')),'ERR[42501] access_denied');
select pg_temp.x('PERM-11 MEMBER ne voit aucun email','ma',format('select count(*) filter (where email is not null) from public.list_organization_members(%L)',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('PERM-12 OWNER voit les emails','oa',format('select count(*) filter (where email is not null) from public.list_organization_members(%L)',pg_temp.o('orgA')),'OK:4');
select pg_temp.x('PERM-13 INSERT direct members refusé','ma',format('cmd:insert into public.organization_members(organization_id,user_id,role) values (%L,%L,''OWNER'')',pg_temp.o('orgA'),pg_temp.u('xx')),'ERR[42501] permission denied%');
select pg_temp.x('PERM-14 UPDATE direct du rôle refusé','ma',format('cmd:update public.organization_members set role=''OWNER'' where user_id=%L',pg_temp.u('ma')),'ERR[42501] permission denied%');
select pg_temp.x('PERM-15 ADMIN ne change pas un rôle','aa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'ADMIN'),'ERR[42501] access_denied');
select pg_temp.x('PERM-16 ADMIN ne s''attribue pas OWNER','aa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('aa'),'OWNER'),'ERR[42501] access_denied');
select pg_temp.x('PERM-17 ADMIN ne retire pas un OWNER','aa',format('select public.remove_member(%L,%L)',pg_temp.o('orgA'),pg_temp.u('oa')),'ERR[42501] owner_required');
select pg_temp.x('PERM-18 ADMIN renomme','aa',format('select name from public.update_organization(%L,%L)',pg_temp.o('orgA'),'Boutique A Plus'),'OK:Boutique A Plus');
select pg_temp.x('PERM-19 ADMIN retire un MEMBER','aa',format('select public.remove_member(%L,%L)',pg_temp.o('orgA'),pg_temp.u('mc')),'OK:%');
select pg_temp.x('PERM-20 membre retiré sans accès','mc','select count(*) from public.list_my_organizations()','OK:0');
select pg_temp.x('PERM-21 OWNER promeut en ADMIN','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'ADMIN'),'OK:%');
select pg_temp.x('PERM-22 OWNER rétrograde en MEMBER','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'MEMBER'),'OK:%');
select pg_temp.x('PERM-23 rôle inexistant refusé','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma'),'SUPERUSER'),'ERR[22023] invalid_role');
select pg_temp.x('PERM-24 non-membre introuvable','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('xx'),'MEMBER'),'ERR[22023] member_not_found');
select pg_temp.x('PERM-25 mise à jour du profil propre','ma',format('with x as (update public.profiles set full_name=''Membre A'' where id=%L returning 1) select count(*) from x',pg_temp.u('ma')),'OK:1');
select pg_temp.x('PERM-26 profil d''autrui intouchable','ma',format('with x as (update public.profiles set full_name=''Piraté'' where id=%L returning 1) select count(*) from x',pg_temp.u('oa')),'OK:0');
select pg_temp.x('PERM-27 colonne email non modifiable','ma',format('cmd:update public.profiles set email=''x@y.zz'' where id=%L',pg_temp.u('ma')),'ERR[42501] permission denied%');
select pg_temp.x('PERM-28 MEMBER ne voit que son profil','ma','select count(*) from public.profiles','OK:1');
select pg_temp.x('PERM-29 avatar non-HTTPS refusé','ma',format('cmd:update public.profiles set avatar_url=''http://x.test/a.png'' where id=%L',pg_temp.u('ma')),'ERR[23514]%');
select pg_temp.x('PERM-30 table invitations inaccessible','oa','select count(*) from public.organization_invitations','ERR[42501] permission denied%');
-- Organisation B
select pg_temp.x('B-01 OWNER B invite le membre B','ob',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgB'),'member.b@homnex.test','MEMBER'),'OK:%','tokMb');
select pg_temp.x('B-02 membre B accepte','mb',format('select role from public.accept_invitation(%L)',pg_temp.o('tokMb')),'OK:MEMBER');
select pg_temp.x('B-03 invitation en attente B','ob',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgB'),'pend.b@homnex.test','MEMBER'),'OK:%','tokPendB');
select pg_temp.x('B-04 id invitation B','ob',format('select id from public.list_invitations(%L) where email=''pend.b@homnex.test''',pg_temp.o('orgB')),'OK:%','invB');
-- Isolation
select pg_temp.x('ISO-01 OWNER A n''invite pas dans B','oa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgB'),'e@homnex.test','MEMBER'),'ERR[42501] access_denied');
select pg_temp.x('ISO-02 OWNER A ne liste pas les invitations de B','oa',format('select count(*) from public.list_invitations(%L)',pg_temp.o('orgB')),'ERR[42501] access_denied');
select pg_temp.x('ISO-03 OWNER A ne liste pas les membres de B','oa',format('select count(*) from public.list_organization_members(%L)',pg_temp.o('orgB')),'ERR[42501] access_denied');
select pg_temp.x('ISO-04 OWNER A ne modifie pas B','oa',format('select id from public.update_organization(%L,%L)',pg_temp.o('orgB'),'Piraté'),'ERR[42501] access_denied');
select pg_temp.x('ISO-05 OWNER A ne change pas de rôle dans B','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgB'),pg_temp.u('mb'),'ADMIN'),'ERR[42501] access_denied');
select pg_temp.x('ISO-06 OWNER A ne retire pas un membre de B','oa',format('select public.remove_member(%L,%L)',pg_temp.o('orgB'),pg_temp.u('mb')),'ERR[42501] access_denied');
select pg_temp.x('ISO-07 OWNER A ne quitte pas B','oa',format('select public.leave_organization(%L)',pg_temp.o('orgB')),'ERR[42501] access_denied');
select pg_temp.x('ISO-08 OWNER A ne révoque pas dans B','oa',format('select public.revoke_invitation(%L)',pg_temp.o('invB')),'ERR[42501] access_denied');
select pg_temp.x('ISO-09 OWNER A n''accepte pas une invitation de B','oa',format('select organization_id from public.accept_invitation(%L)',pg_temp.o('tokPendB')),'ERR[22023] invitation_invalid');
select pg_temp.x('ISO-10 MEMBER A ne lit pas les membres de B','ma',format('select count(*) from public.organization_members where organization_id=%L',pg_temp.o('orgB')),'OK:0');
select pg_temp.x('ISO-11 MEMBER A ne lit pas B','ma',format('select count(*) from public.organizations where id=%L',pg_temp.o('orgB')),'OK:0');
select pg_temp.x('ISO-12 MEMBER A ne lit pas l''audit de B','ma',format('select count(*) from public.audit_events where organization_id=%L',pg_temp.o('orgB')),'OK:0');
select pg_temp.x('ISO-13 MEMBER A ne modifie pas B','ma',format('select id from public.update_organization(%L,%L)',pg_temp.o('orgB'),'Piraté'),'ERR[42501] access_denied');
select pg_temp.x('ISO-14 MEMBER A ne supprime pas dans B (DELETE direct)','ma',format('cmd:delete from public.organization_members where organization_id=%L',pg_temp.o('orgB')),'ERR[42501] permission denied%');
select pg_temp.x('ISO-15 MEMBER A ne retire pas un membre de B','ma',format('select public.remove_member(%L,%L)',pg_temp.o('orgB'),pg_temp.u('mb')),'ERR[42501] access_denied');
select pg_temp.x('ISO-16 MEMBER A n''invite pas dans B','ma',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgB'),'e@homnex.test','MEMBER'),'ERR[42501] access_denied');
select pg_temp.x('ISO-17 ADMIN A n''invite pas dans B','aa',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgB'),'e@homnex.test','MEMBER'),'ERR[42501] access_denied');
select pg_temp.x('ISO-18 ADMIN A ne lit pas l''audit de B','aa',format('select count(*) from public.audit_events where organization_id=%L',pg_temp.o('orgB')),'OK:0');
select pg_temp.x('ISO-19 OWNER B ne lit pas les membres de A','ob',format('select count(*) from public.organization_members where organization_id=%L',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('ISO-20 OWNER B ne lit pas l''audit de A','ob',format('select count(*) from public.audit_events where organization_id=%L',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('ISO-21 OWNER B ne liste pas les invitations de A','ob',format('select count(*) from public.list_invitations(%L)',pg_temp.o('orgA')),'ERR[42501] access_denied');
select pg_temp.x('ISO-22 OWNER B ne modifie pas A','ob',format('select id from public.update_organization(%L,%L)',pg_temp.o('orgA'),'Piraté'),'ERR[42501] access_denied');
select pg_temp.x('ISO-23 MEMBER B ne retire pas un membre de A','mb',format('select public.remove_member(%L,%L)',pg_temp.o('orgA'),pg_temp.u('ma')),'ERR[42501] access_denied');
select pg_temp.x('ISO-24 MEMBER B n''invite pas dans A','mb',format('select invitation_token from public.create_invitation(%L,%L,%L)',pg_temp.o('orgA'),'e@homnex.test','MEMBER'),'ERR[42501] access_denied');
select pg_temp.x('ISO-25 MEMBER B ne lit pas A','mb',format('select count(*) from public.organizations where id=%L',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('ISO-26 MEMBER B ne modifie pas A (UPDATE direct)','mb',format('with x as (update public.organizations set name=''x'' where id=%L returning 1) select count(*) from x',pg_temp.o('orgA')),'ERR[42501] permission denied%');
-- Audit et secrets
select pg_temp.x('AUD-01 MEMBER ne lit pas l''audit','ma',format('select count(*) from public.audit_events where organization_id=%L',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('AUD-02 ADMIN lit l''audit','aa',format('select (count(*) > 0)::text from public.audit_events where organization_id=%L',pg_temp.o('orgA')),'OK:true');
select pg_temp.x('AUD-03 types d''événements (org A)','pg',format('select string_agg(distinct event_type, '','' order by event_type) from public.audit_events where organization_id=%L',pg_temp.o('orgA')),'OK:invitation.accepted,invitation.created,invitation.declined,invitation.revoked,member.added,member.removed,member.role_changed,organization.created,organization.updated');
select pg_temp.x('AUD-04 UPDATE audit refusé (utilisateur)','oa','cmd:update public.audit_events set event_type=''member.removed''','ERR[42501] permission denied%');
select pg_temp.x('AUD-05 DELETE audit refusé (utilisateur)','oa','cmd:delete from public.audit_events','ERR[42501] permission denied%');
select pg_temp.x('AUD-06 INSERT direct audit refusé','oa',format('cmd:insert into public.audit_events(organization_id,event_type) values (%L,''member.added'')',pg_temp.o('orgA')),'ERR[42501] permission denied%');
select pg_temp.x('AUD-07 UPDATE audit refusé (trigger)','pg','cmd:update public.audit_events set metadata=''{}''','ERR[42501] audit_events is append-only');
select pg_temp.x('AUD-08 DELETE audit refusé (trigger)','pg','cmd:delete from public.audit_events','ERR[42501] audit_events is append-only');
select pg_temp.x('AUD-09 TRUNCATE audit refusé (trigger)','pg','cmd:truncate public.audit_events','ERR[42501] audit_events is append-only');
select pg_temp.x('AUD-10 aucun jeton en clair en base','pg',format('select count(*) from public.organization_invitations where token_hash=%L or email=%L',pg_temp.o('tokAdmin'),pg_temp.o('tokAdmin')),'OK:0');
select pg_temp.x('AUD-11 empreinte SHA-256 conforme','pg',format('select count(*) from public.organization_invitations where token_hash=encode(extensions.digest(%L,''sha256''),''hex'')',pg_temp.o('tokAdmin')),'OK:1');
select pg_temp.x('AUD-12 aucun jeton dans les métadonnées','pg',format('select count(*) from public.audit_events where metadata::text like %L','%'||pg_temp.o('tokAdmin')||'%'),'OK:0');
select pg_temp.x('AUD-13 aucun email dans les métadonnées','pg','select count(*) from public.audit_events where metadata::text like ''%@homnex.test%''','OK:0');
-- Dernier propriétaire
select pg_temp.x('OWN-01 dernier OWNER ne quitte pas','oa',format('select public.leave_organization(%L)',pg_temp.o('orgA')),'ERR[23514] last_owner');
select pg_temp.x('OWN-02 dernier OWNER ne se rétrograde pas','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('oa'),'MEMBER'),'ERR[23514] last_owner');
select pg_temp.x('OWN-03 suppression SQL du dernier OWNER refusée','pg',format('cmd:delete from public.organization_members where organization_id=%L and role=''OWNER''',pg_temp.o('orgA')),'ERR[23514] last_owner');
select pg_temp.x('OWN-04 OWNER promeut un ADMIN en OWNER','oa',format('select public.change_member_role(%L,%L,%L)',pg_temp.o('orgA'),pg_temp.u('aa'),'OWNER'),'OK:%');
select pg_temp.x('OWN-05 ancien OWNER peut quitter','oa',format('select public.leave_organization(%L)',pg_temp.o('orgA')),'OK:%');
select pg_temp.x('OWN-06 un OWNER subsiste','pg',format('select count(*) from public.organization_members where organization_id=%L and role=''OWNER''',pg_temp.o('orgA')),'OK:1');
select pg_temp.x('OWN-07 ancien membre sans accès','oa',format('select count(*) from public.organizations where id=%L',pg_temp.o('orgA')),'OK:0');
select pg_temp.x('OWN-08 suppression du dernier OWNER via auth.users bloquée','pg',format('cmd:delete from auth.users where id=%L',pg_temp.u('aa')),'ERR[23514] last_owner');

do $$
declare v_total int; v_fail int; v_lines text;
begin
  select count(*), count(*) filter (where not ok) into v_total, v_fail from res;
  select string_agg((case when ok then 'PASS ' else 'FAIL ' end) || n || coalesce(' -> ' || detail, ''), E'\n' order by seq) into v_lines from res;
  raise exception E'RESULT total=% fail=%\n%', v_total, v_fail, v_lines;
end $$;
rollback;
