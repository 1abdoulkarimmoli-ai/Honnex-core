-- Suite 1 — confidentialité des tables, sessions, isolation entre entreprises, escalade, propriétaire, invitations classiques, audit (288 vérifications le 2026-11)
select pg_temp.mk('F','f@h1.test','Fondateur A'); select pg_temp.mk('AD','ad@h1.test','Admin A'); select pg_temp.mk('M','m@h1.test','Membre M');
select pg_temp.mk('C','c@h1.test','Membre C'); select pg_temp.mk('X','x@h1.test','Fondateur B'); select pg_temp.mk('W','w@h1.test','Sans organisation');
select pg_temp.mk('NC','nc@h1.test','Non confirmé',false); select pg_temp.mk('BN','bn@h1.test','Banni',true,true); select pg_temp.mk('DL','dl@h1.test','Supprimé',true,false,true);
select pg_temp.mk('LM','lm@h1.test','Limite'); select pg_temp.mk('I1','i1@h1.test','Invité 1'); select pg_temp.mk('I2','i2@h1.test','Invité 2');
select pg_temp.mk('I3','i3@h1.test','Invité 3'); select pg_temp.mk('I4','i4@h1.test','Invité 4');
select pg_temp.x('SETUP-A','F','select id from public.create_organization(''Entreprise A'')','OK:%','A');
select pg_temp.x('SETUP-B','X','select id from public.create_organization(''Entreprise B'')','OK:%','B');
select pg_temp.join('A','F','AD','ADMIN'); select pg_temp.join('A','F','M','MEMBER'); select pg_temp.join('A','F','C','MEMBER');

-- Structure et privilèges
select pg_temp.x('STR-01 toutes les tables publiques sous RLS','pg','select count(*) from pg_tables t where schemaname=''public'' and not exists (select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname=''public'' and c.relname=t.tablename and c.relrowsecurity)','OK:0');
select pg_temp.x('STR-02 toute fonction SECURITY DEFINER a un search_path fixé','pg','select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname in (''public'',''core_private'') and p.prosecdef and coalesce(p.proconfig::text,'''') not like ''%search_path=%''','OK:0');
select pg_temp.x('STR-03 aucune fonction publique SECURITY DEFINER exécutable par anon','pg','select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname=''public'' and p.prosecdef and p.proname<>''rls_auto_enable'' and has_function_privilege(''anon'',p.oid,''EXECUTE'')','OK:0');
select pg_temp.x('STR-04 aucune fonction core_private exécutable par anon','pg','select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname=''core_private'' and has_function_privilege(''anon'',p.oid,''EXECUTE'') and p.prorettype <> ''trigger''::regtype','OK:0');
select pg_temp.x('STR-05 fonctions internes sensibles non exécutables par authenticated','pg','select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname=''core_private'' and p.proname in (''log_event'',''log_event_ex'',''record_failed_attempt'',''attempts_exceeded'',''load_invitation'',''apply_invitation'',''is_platform_admin'',''recent_login'',''clean_text'') and has_function_privilege(''authenticated'',p.oid,''EXECUTE'')','OK:0');
select pg_temp.x('PRIV-anon-'||t,'anon','select count(*) from public.'||t,'ERR[42501] permission denied%') from unnest(array['organizations','organization_members','organization_invitations','audit_events','profiles','permissions','roles','role_permissions','member_roles','member_permissions','organization_locations','invitation_events','organization_profiles','organization_verifications','ownership_transfers','user_settings','security_events','invitation_attempts','platform_admins','companies','company_members','customers','expenses','products','sale_items','sales','stock_movements']) t;
select pg_temp.x('PRIV-auth-'||t,'F','select count(*) from public.'||t,'ERR[42501] permission denied%') from unnest(array['organization_invitations','invitation_attempts','security_events','platform_admins','ownership_transfers']) t;
select pg_temp.x('PRIV-del-'||t,'F','cmd:delete from public.'||t,'ERR[42501] permission denied%') from unnest(array['organizations','organization_members','audit_events','roles','role_permissions','member_roles','member_permissions','organization_locations','organization_profiles','organization_verifications','invitation_events','permissions','profiles']) t;
select pg_temp.x('PRIV-ins-'||t,'F','cmd:insert into public.'||t||' default values','ERR[42501] permission denied%') from unnest(array['organizations','organization_members','audit_events','roles','member_roles','member_permissions','organization_locations','organization_verifications','ownership_transfers']) t;
-- Sessions
select pg_temp.x('SES-01 aucune identité','auth0','select id from public.create_organization(''Hack'')','ERR[28000] not_authenticated');
select pg_temp.x('SES-02 utilisateur banni','BN','select id from public.create_organization(''Hack'')','ERR[28000] not_authenticated');
select pg_temp.x('SES-03 utilisateur supprimé','DL','select count(*) from public.list_my_organizations()','ERR[28000] not_authenticated');
select pg_temp.x('SES-04 e-mail non confirmé (création)','NC','select id from public.create_organization(''Hack'')','ERR[28000] not_authenticated');
select pg_temp.x('SES-05 e-mail non confirmé (lecture RLS vide)','NC','select count(*) from public.organizations','OK:0');
select pg_temp.x('SES-06 authenticated ne lit pas auth.users','C','select count(*) from auth.users','ERR[42501]%');
-- Organisations
select pg_temp.x('ORG-01 le fondateur voit 1 organisation','F','select count(*) from public.list_my_organizations()','OK:1');
select pg_temp.x('ORG-02 X voit 1 organisation','X','select count(*) from public.list_my_organizations()','OK:1');
select pg_temp.x('ORG-03 sans organisation : liste vide','W','select count(*) from public.list_my_organizations()','OK:0');
select pg_temp.x('ORG-04 RLS : F ne voit pas B','F','select count(*) from public.organizations where id=@B','OK:0');
select pg_temp.x('ORG-05 slug invalide','F','select id from public.create_organization(''Test'',''A'')','ERR[22023] invalid_slug');
select pg_temp.x('ORG-06 nom trop court','F','select id from public.create_organization(''x'')','ERR[22023] invalid_name');
select pg_temp.x('ORG-07 nom en forme de lien (création)','F','select id from public.create_organization(''https://x.test/a'')','ERR[22023] invalid_name_link');
select pg_temp.x('ORG-08 nom en forme de lien (renommage)','F','select id from public.update_organization(@A,''www.exemple.com'')','ERR[22023] invalid_name_link');
select pg_temp.x('ORG-09 contrainte de base contre les noms-liens','pg','cmd:insert into public.organizations(name,slug) values (''http://x.test'',''lien-direct'')','ERR[23514]%');
select pg_temp.x('LIM-'||g,'LM',format('select id from public.create_organization(%L)','Org '||g),'OK:%') from generate_series(1,20) g;
select pg_temp.x('LIM-21 la 21e organisation est refusée','LM','select id from public.create_organization(''Org 21'')','ERR[54000] organization_limit_reached');
-- Isolation : même série d'appels pour un non-membre (X), un utilisateur sans organisation (W) et le fondateur de A sur B
create temp table tpl(i serial, t text);
insert into tpl(t) values
 ('select count(*) from public.list_organization_members(@A)'),('select count(*) from public.list_invitations(@A)'),
 ('select count(*) from public.list_invitation_events(@A)'),('select count(*) from public.list_roles(@A)'),
 ('select count(*) from public.list_member_positions(@A)'),('select public.get_my_access(@A)'),
 ('select count(*) from public.list_locations(@A)'),('select public.get_ownership_transfer(@A)'),
 ('select public.get_organization_profile(@A)'),('select public.get_verification_status(@A)'),
 ('select count(*) from public.list_audit_events(@A)'),('select id from public.update_organization(@A,''Piraté'')'),
 ('select public.update_organization_profile(@A,''{"city":"x"}''::jsonb)'),('select public.submit_verification(@A)'),
 ('select id from public.create_location(@A,''Dépôt'')'),
 ('select invitation_token from public.create_invitation(@A,''z@h1.test'',''MEMBER'')'),
 ('select invitation_id from public.create_position_invitation(@A,''z@h1.test'',(select id from public.roles where code=''EMPLOYEE''))'),
 ('select public.assign_member_role(@A,@C,(select id from public.roles where code=''EMPLOYEE''))'),
 ('select public.set_member_permission(@A,@C,''sales.view'',''allow'')'),('select public.remove_member(@A,@C)'),
 ('select public.change_member_role(@A,@C,''ADMIN'')'),('select public.leave_organization(@A)'),
 ('select public.propose_ownership_transfer(@A,@C,''Entreprise A'')'),('select public.archive_organization(@A,''Entreprise A'')');
select pg_temp.x('ISO-X-'||i,'X',t,'ERR[42501] access_denied') from tpl;
select pg_temp.x('ISO-W-'||i,'W',t,'ERR[42501] access_denied') from tpl;
select pg_temp.x('ISO-FB-'||i,'F',replace(t,'@A','@B'),'ERR[42501] access_denied') from tpl;
select pg_temp.x('ISO-sel-'||t,'X','select count(*) from public.'||t||' where organization_id=@A','OK:0') from unnest(array['organization_members','audit_events','member_roles','member_permissions','organization_locations','organization_profiles','organization_verifications','invitation_events','roles']) t;
select pg_temp.x('ISO-sel-B-'||t,'F','select count(*) from public.'||t||' where organization_id=@B','OK:0') from unnest(array['organization_members','audit_events','member_roles','member_permissions','organization_locations','organization_profiles','organization_verifications','invitation_events']) t;
-- Escalade : membres sans pouvoir (M, C) ne peuvent aucune action de gestion
create temp table priv(i serial, t text);
insert into priv(t) values
 ('select id from public.update_organization(@A,''Piraté'')'),('select public.update_organization_profile(@A,''{"city":"x"}''::jsonb)'),
 ('select public.submit_verification(@A)'),('select id from public.create_location(@A,''Dépôt'')'),
 ('select invitation_token from public.create_invitation(@A,''z@h1.test'',''MEMBER'')'),
 ('select invitation_id from public.create_position_invitation(@A,''z@h1.test'',(select id from public.roles where code=''EMPLOYEE''))'),
 ('select public.assign_member_role(@A,@M,(select id from public.roles where code=''DIRECTOR''))'),
 ('select public.set_member_permission(@A,@M,''sales.view'',''allow'')'),('select public.remove_member(@A,@F)'),
 ('select public.change_member_role(@A,@M,''ADMIN'')'),('select public.propose_ownership_transfer(@A,@M,''Entreprise A'')'),
 ('select public.archive_organization(@A,''Entreprise A'')'),('select count(*) from public.list_invitations(@A)'),
 ('select count(*) from public.list_invitation_events(@A)'),('select count(*) from public.list_audit_events(@A)'),
 ('select count(*) from public.list_member_positions(@A)'),('select public.get_verification_status(@A)');
select pg_temp.x('ESC-M-'||i,'M',t,'ERR[42501] access_denied') from priv;
select pg_temp.x('ESC-C-'||i,'C',t,'ERR[42501] access_denied') from priv;
select pg_temp.x('ESC-AD-'||i,'AD',t,'ERR[42501] %') from priv where i in (2,3,4,7,8,10,11,12,17);
select pg_temp.x('ESC-AD-ok-rename','AD','select name from public.update_organization(@A,''Entreprise A'')','OK:Entreprise A');
select pg_temp.x('ESC-AD-ok-invite','AD','select invitation_token from public.create_invitation(@A,''z1@h1.test'',''MEMBER'')','OK:%');
select pg_temp.x('ESC-AD-invite-admin','AD','select invitation_token from public.create_invitation(@A,''z2@h1.test'',''ADMIN'')','ERR[42501] owner_required');
select pg_temp.x('ESC-AD-remove-owner','AD','select public.remove_member(@A,@F)','ERR[42501] owner_required');
select pg_temp.x('ESC-self-promote','C','select public.change_member_role(@A,@C,''OWNER'')','ERR[42501] access_denied');
select pg_temp.x('ESC-direct-insert-member','C','cmd:insert into public.organization_members(organization_id,user_id,role) values (@A,@C,''OWNER'')','ERR[42501] permission denied%');
select pg_temp.x('ESC-direct-update-role','C','cmd:update public.organization_members set role=''OWNER'' where user_id=@C','ERR[42501] permission denied%');
select pg_temp.x('ESC-direct-update-org','C','cmd:update public.organizations set name=''x'' where id=@A','ERR[42501] permission denied%');
-- Propriétaire : unique et protégé
select pg_temp.x('OWN-01 le fondateur ne quitte pas','F','select public.leave_organization(@A)','ERR[23514] last_owner');
select pg_temp.x('OWN-02 le fondateur ne se rétrograde pas','F','select public.change_member_role(@A,@F,''ADMIN'')','ERR[23514] last_owner');
select pg_temp.x('OWN-03 pas de second OWNER par changement de rôle','F','select public.change_member_role(@A,@C,''OWNER'')','ERR[22023] use_ownership_transfer');
select pg_temp.x('OWN-04 pas de second OWNER en SQL direct','pg','cmd:update public.organization_members set role=''OWNER'' where organization_id=@A and user_id=@C','ERR[23505]%');
select pg_temp.x('OWN-05 suppression SQL du dernier OWNER refusée','pg','cmd:delete from public.organization_members where organization_id=@A and role=''OWNER''','ERR[23514] last_owner');
select pg_temp.x('OWN-06 suppression du compte du dernier OWNER bloquée','pg','cmd:delete from auth.users where id=@F','ERR[23514] last_owner');
select pg_temp.x('OWN-07 rôle invalide','F','select public.change_member_role(@A,@C,''ROOT'')','ERR[22023] invalid_role');
select pg_temp.x('OWN-08 non-membre introuvable','F','select public.change_member_role(@A,@W,''ADMIN'')','ERR[22023] member_not_found');
select pg_temp.x('OWN-09 un seul propriétaire par organisation','pg','select count(*) from (select organization_id from public.organization_members where role=''OWNER'' group by 1 having count(*)>1) t','OK:0');
select pg_temp.x('OWN-10 owner_user_id cohérent','pg','select count(*) from public.organizations o where o.owner_user_id is distinct from (select m.user_id from public.organization_members m where m.organization_id=o.id and m.role=''OWNER'')','OK:0');
-- Invitations (parcours classique)
select pg_temp.x('INV-01 invitation ADMIN (e-mail normalisé)','F','select invitation_token from public.create_invitation(@A,''I1@H1.TEST'',''ADMIN'')','OK:%','tI1');
select pg_temp.x('INV-02 doublon refusé','F','select invitation_token from public.create_invitation(@A,''i1@h1.test'',''ADMIN'')','ERR[23505] invitation_pending');
select pg_temp.x('INV-03 rôle OWNER refusé','F','select invitation_token from public.create_invitation(@A,''q@h1.test'',''OWNER'')','ERR[22023] invalid_role');
select pg_temp.x('INV-04 e-mail invalide refusé','F','select invitation_token from public.create_invitation(@A,''pas-un-email'',''MEMBER'')','ERR[22023] invalid_email');
select pg_temp.x('INV-05 un autre compte ne peut pas accepter','W','select organization_id from public.accept_invitation(@tI1)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-06 jeton inconnu','W','select organization_id from public.accept_invitation(''jeton-invalide'')','ERR[22023] invitation_invalid');
select pg_temp.x('INV-07 le destinataire accepte','I1','select role from public.accept_invitation(@tI1)','OK:ADMIN');
select pg_temp.x('INV-08 réutilisation refusée','I1','select role from public.accept_invitation(@tI1)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-09 déjà membre refusé','F','select invitation_token from public.create_invitation(@A,''i1@h1.test'',''MEMBER'')','ERR[23505] already_member');
select pg_temp.x('INV-10 invitation à faire expirer','F','select invitation_token from public.create_invitation(@A,''i2@h1.test'',''MEMBER'')','OK:%','tI2');
select pg_temp.x('INV-11 (setup) expiration forcée','pg','with x as (update public.organization_invitations set created_at=now()-interval ''3 days'', expires_at=now()-interval ''1 day'' where email=''i2@h1.test'' returning 1) select count(*) from x','OK:1');
select pg_temp.x('INV-12 invitation expirée refusée','I2','select organization_id from public.accept_invitation(@tI2)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-13 une expirée ne bloque pas une nouvelle','F','select invitation_token from public.create_invitation(@A,''i2@h1.test'',''MEMBER'')','OK:%','tI2b');
select pg_temp.x('INV-14 refus par le destinataire','I2','select public.decline_invitation(@tI2b)','OK:%');
select pg_temp.x('INV-15 refusée non réutilisable','I2','select organization_id from public.accept_invitation(@tI2b)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-16 invitation à révoquer','F','select invitation_token from public.create_invitation(@A,''i3@h1.test'',''MEMBER'')','OK:%','tI3');
select pg_temp.x('INV-17 id (liste)','F','select id from public.list_invitations(@A) where email=''i3@h1.test''','OK:%','idI3');
select pg_temp.x('INV-18 X ne révoque pas une invitation de A','X','select public.revoke_invitation(@idI3)','ERR[42501] access_denied');
select pg_temp.x('INV-19 M ne révoque pas','M','select public.revoke_invitation(@idI3)','ERR[42501] access_denied');
select pg_temp.x('INV-20 le fondateur révoque','F','select public.revoke_invitation(@idI3)','OK:%');
select pg_temp.x('INV-21 double révocation refusée','F','select public.revoke_invitation(@idI3)','ERR[22023] invitation_not_pending');
select pg_temp.x('INV-22 révoquée non acceptable','I3','select organization_id from public.accept_invitation(@tI3)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-23 invitation de A pour I4','F','select invitation_token from public.create_invitation(@A,''i4@h1.test'',''MEMBER'')','OK:%','tI4');
select pg_temp.x('INV-24 X ne peut pas utiliser un jeton de A','X','select organization_id from public.accept_invitation(@tI4)','ERR[22023] invitation_invalid');
select pg_temp.x('INV-25 table des invitations inaccessible','F','select count(*) from public.organization_invitations','ERR[42501] permission denied%');
select pg_temp.x('INV-26 aucun jeton en clair en base','pg','select count(*) from public.organization_invitations where token_hash=@tI1 or email=@tI1','OK:0');
select pg_temp.x('INV-27 l''empreinte SHA-256 correspond','pg','select count(*) from public.organization_invitations where token_hash=encode(extensions.digest(@tI1,''sha256''),''hex'')','OK:1');
select pg_temp.x('INV-28 aucun jeton dans l''audit','pg','select count(*) from public.audit_events where metadata::text like ''%''||@tI1||''%''','OK:0');
select pg_temp.x('INV-29 aucun e-mail dans l''audit','pg','select count(*) from public.audit_events where metadata::text ~* ''@h1''','OK:0');
-- Audit : ajout seul
select pg_temp.x('AUD-01 UPDATE refusé (utilisateur)','F','cmd:update public.audit_events set event_type=''member.removed''','ERR[42501] permission denied%');
select pg_temp.x('AUD-02 DELETE refusé même pour postgres','pg','cmd:delete from public.audit_events','ERR[42501] audit_events is append-only');
select pg_temp.x('AUD-03 TRUNCATE refusé','pg','cmd:truncate public.audit_events','ERR[42501] audit_events is append-only');
select pg_temp.x('AUD-04 le fondateur lit l''audit','F','select (count(*) > 5)::text from public.audit_events where organization_id=@A','OK:true');
select pg_temp.x('AUD-05 un membre simple ne lit pas l''audit','M','select count(*) from public.audit_events where organization_id=@A','OK:0');
select pg_temp.x('AUD-06 organisation et création journalisées','pg','select count(*) from public.audit_events where event_type=''organization.created'' and organization_id in (@A,@B)','OK:2');
