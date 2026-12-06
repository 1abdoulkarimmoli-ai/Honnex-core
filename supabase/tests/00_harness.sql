-- HOMNEX CORE — harnais de tests de sécurité (à placer AVANT chaque suite ; voir run_tests.sh)
-- Principe : chaque suite s'exécute dans UNE transaction qui est annulée à la fin (aucune donnée de test ne reste).
--   x(nom, qui, sql, attendu [, clé])  exécute `sql` avec le vrai rôle (anon / authenticated + jeton JWT simulé / postgres)
--   qui : 'anon' | 'pg' | 'auth0' (authenticated sans identité) | clé d'utilisateur, avec '~fresh' ou '~old' pour simuler une connexion récente / ancienne
--   ATTENTION : dans `sql`, tout « @CLE » correspondant à une clé de ctx est remplacé, même au milieu d'un e-mail (ex. « Contact@EntrepriseA.ci » avec une clé E)
--   dans `sql` : @CLE est remplacé par la valeur (quote_literal) enregistrée dans ctx ; 'cmd:...' exécute une commande sans résultat
--   attendu : motif LIKE sur 'OK:<valeur>' ou 'ERR[<sqlstate>] <message>'
begin;
create temp table res(seq serial, n text, ok boolean, detail text);
create temp table ctx(k text primary key, v text);
create function pg_temp.sub(p text) returns text language plpgsql as $$
declare r text := p; c record;
begin
  for c in select k, v from ctx order by length(k) desc loop r := replace(r, '@' || c.k, quote_literal(c.v)); end loop;
  return r;
end $$;
create function pg_temp.run_as(p_uid uuid, p_role text, p_sql text, p_amr text default null) returns text language plpgsql as $$
declare v text; v_claims jsonb;
begin
  v_claims := case when p_uid is null then null else jsonb_build_object('sub', p_uid, 'role', p_role,
    'amr', case p_amr when 'fresh' then jsonb_build_array(jsonb_build_object('method','password','timestamp', extract(epoch from now())::bigint))
                      when 'old' then jsonb_build_array(jsonb_build_object('method','password','timestamp', extract(epoch from now())::bigint - 3600))
                      else null end) end;
  perform set_config('request.jwt.claims', coalesce(v_claims::text, ''), true);
  execute format('set local role %I', p_role);
  begin
    if p_sql like 'cmd:%' then execute substr(p_sql, 5); v := 'done'; else execute p_sql into v; end if;
  exception when others then reset role; return 'ERR[' || sqlstate || '] ' || sqlerrm; end;
  reset role; return 'OK:' || coalesce(v, 'null');
end $$;
create function pg_temp.x(p_name text, p_who text, p_sql text, p_expect text, p_key text default null) returns void language plpgsql as $$
declare r text; w text := split_part(p_who, '~', 1); a text := nullif(split_part(p_who, '~', 2), '');
begin
  r := pg_temp.run_as(case when w in ('anon','pg','auth0') then null else (select v::uuid from ctx where k = w) end,
    case w when 'anon' then 'anon' when 'pg' then 'postgres' else 'authenticated' end, pg_temp.sub(p_sql), a);
  if p_key is not null and r like 'OK:%' then insert into ctx values (p_key, substr(r,4)) on conflict (k) do update set v = excluded.v; end if;
  insert into res(n, ok, detail) values (p_name, r like p_expect, case when r like p_expect then null else 'attendu '||p_expect||' / obtenu '||left(r,170) end);
end $$;
create function pg_temp.mk(p_key text, p_email text, p_name text, p_confirmed boolean default true, p_banned boolean default false, p_deleted boolean default false) returns void language plpgsql as $$
declare v uuid := gen_random_uuid();
begin
  insert into auth.users (id,email,aud,role,email_confirmed_at,banned_until,deleted_at,raw_user_meta_data,created_at,updated_at)
  values (v,p_email,'authenticated','authenticated', case when p_confirmed then now() end, case when p_banned then now()+interval '1 day' end,
          case when p_deleted then now() end, jsonb_build_object('full_name',p_name), now(), now());
  insert into ctx values (p_key, v::text), ('e_'||p_key, p_email);
end $$;
create function pg_temp.join(p_org text, p_inv text, p_key text, p_base text) returns void language plpgsql as $$
begin
  perform pg_temp.x('JOIN-inv-'||p_key, p_inv, format('select invitation_token from public.create_invitation(%L,%L,%L)', (select v from ctx where k=p_org), (select v from ctx where k='e_'||p_key), p_base), 'OK:%', 'tok_'||p_key);
  perform pg_temp.x('JOIN-acc-'||p_key, p_key, format('select role from public.accept_invitation(%L)', (select v from ctx where k='tok_'||p_key)), 'OK:'||p_base);
end $$;
create function pg_temp.report() returns void language plpgsql as $$
declare t int; f int; l text;
begin
  select count(*), count(*) filter (where not ok) into t, f from res;
  select string_agg('FAIL '||n||coalesce(' -> '||detail,''), E'\n' order by seq) into l from res where not ok;
  raise exception E'RESULT total=% fail=%\n%', t, f, coalesce(l,'(aucun échec)');
end $$;
