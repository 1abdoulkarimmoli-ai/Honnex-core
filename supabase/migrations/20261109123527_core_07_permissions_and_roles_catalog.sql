-- HOMNEX CORE 1.2 — 07 : catalogue de permissions + rôles modèles (additif)
create table public.permissions (
  code text primary key check (code ~ '^[a-z_]+(\.[a-z_]+)+$'),
  category text not null,
  description text not null
);
create table public.roles (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id) on delete cascade,
  code text,
  name text not null check (char_length(btrim(name)) between 2 and 60),
  description text,
  is_system boolean not null default false,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((is_system and organization_id is null and code is not null)
      or (not is_system and organization_id is not null and code is null))
);
create unique index roles_system_code_uq on public.roles (code) where is_system;
create unique index roles_org_name_uq on public.roles (organization_id, lower(name)) where organization_id is not null;
create index roles_org_idx on public.roles (organization_id);
create table public.role_permissions (
  role_id uuid not null references public.roles(id) on delete cascade,
  permission text not null references public.permissions(code) on delete restrict,
  primary key (role_id, permission)
);
create index role_permissions_permission_idx on public.role_permissions (permission);
create trigger roles_touch_updated_at before update on public.roles
  for each row execute function core_private.touch_updated_at();

insert into public.permissions (code, category, description) values
 ('products.view','products','Consulter les produits'),
 ('products.create','products','Créer des produits'),
 ('products.update','products','Modifier des produits'),
 ('products.delete','products','Supprimer des produits'),
 ('prices.view','products','Consulter les prix'),
 ('prices.update','products','Modifier les prix'),
 ('sales.view','sales','Consulter toutes les ventes'),
 ('sales.view_own','sales','Consulter ses propres ventes'),
 ('sales.create','sales','Créer une vente'),
 ('sales.update','sales','Modifier une vente'),
 ('sales.cancel','sales','Annuler une vente'),
 ('expenses.view','finance','Consulter les dépenses'),
 ('expenses.create','finance','Enregistrer une dépense'),
 ('expenses.update','finance','Modifier une dépense'),
 ('stock.view','stock','Consulter les stocks'),
 ('stock.receive','stock','Enregistrer des entrées de stock'),
 ('stock.adjust','stock','Corriger les quantités en stock'),
 ('purchases.view','purchases','Consulter les achats'),
 ('purchases.create','purchases','Enregistrer un achat'),
 ('clients.view','clients','Consulter les clients'),
 ('clients.create','clients','Créer des clients'),
 ('clients.update','clients','Modifier des clients'),
 ('deliveries.view_all','deliveries','Consulter toutes les livraisons'),
 ('deliveries.view_own','deliveries','Consulter ses propres livraisons'),
 ('deliveries.update_own','deliveries','Mettre à jour ses propres livraisons'),
 ('deliveries.assign','deliveries','Affecter des livraisons'),
 ('employees.view','team','Consulter les employés'),
 ('employees.invite','team','Inviter des employés'),
 ('employees.remove','team','Retirer des employés'),
 ('employees.suspend','team','Suspendre ou réactiver des employés'),
 ('permissions.manage','team','Gérer les rôles et les permissions'),
 ('locations.view','organization','Consulter les établissements'),
 ('locations.manage','organization','Créer et modifier les établissements'),
 ('documents.view','documents','Consulter les documents'),
 ('documents.manage','documents','Gérer les documents'),
 ('organization.settings.update','organization','Modifier les paramètres fondamentaux'),
 ('organization.owner.transfer','organization','Transférer la propriété'),
 ('organization.delete','organization','Supprimer l''organisation'),
 ('audit.view','security','Consulter le journal d''activité'),
 ('reports.view','finance','Consulter les rapports');

insert into public.roles (code, name, description, is_system) values
 ('FOUNDER','Fondateur','Propriétaire de l''organisation : tous les droits.',true),
 ('DIRECTOR','Directeur','Voit toutes les informations professionnelles ; ne gère ni les permissions, ni les employés, ni la propriété.',true),
 ('ADMIN','Administrateur','Responsabilités explicitement attribuées ; aucun pouvoir de fondateur.',true),
 ('SECRETARY','Secrétaire','Documents et informations administratives.',true),
 ('ACCOUNTANT','Comptable','Dépenses, revenus et rapports.',true),
 ('CASHIER','Caissier / Caissière','Ventes et encaissements.',true),
 ('STOREKEEPER','Magasinier','Entrées de stock et consultation des produits.',true),
 ('STOCK_MANAGER','Gestionnaire de stock','Entrées et corrections de stock.',true),
 ('SALES_MANAGER','Responsable commercial','Ventes, clients et prix en consultation.',true),
 ('PURCHASING_MANAGER','Responsable des achats','Achats et suivi des stocks.',true),
 ('DELIVERY_MANAGER','Responsable des livraisons','Supervision et affectation des livraisons.',true),
 ('DELIVERY_DRIVER','Livreur','Uniquement ses propres livraisons.',true),
 ('EMPLOYEE','Employé / Membre','Aucun droit par défaut ; les droits sont accordés explicitement.',true);

insert into public.role_permissions (role_id, permission)
  select r.id, p.code from public.roles r cross join public.permissions p where r.code = 'FOUNDER';
insert into public.role_permissions (role_id, permission)
  select r.id, p.code from public.roles r cross join public.permissions p
  where r.code = 'DIRECTOR' and (p.code like '%.view' or p.code = 'deliveries.view_all');
insert into public.role_permissions (role_id, permission)
  select r.id, v.p
  from (values
    ('ADMIN','employees.view'),('ADMIN','employees.invite'),('ADMIN','locations.view'),('ADMIN','reports.view'),
    ('SECRETARY','documents.view'),('SECRETARY','documents.manage'),('SECRETARY','clients.view'),
    ('ACCOUNTANT','expenses.view'),('ACCOUNTANT','expenses.create'),('ACCOUNTANT','expenses.update'),
    ('ACCOUNTANT','sales.view'),('ACCOUNTANT','purchases.view'),('ACCOUNTANT','reports.view'),
    ('CASHIER','products.view'),('CASHIER','prices.view'),('CASHIER','sales.view_own'),('CASHIER','sales.create'),('CASHIER','clients.view'),
    ('STOREKEEPER','products.view'),('STOREKEEPER','stock.view'),('STOREKEEPER','stock.receive'),('STOREKEEPER','purchases.view'),
    ('STOCK_MANAGER','products.view'),('STOCK_MANAGER','stock.view'),('STOCK_MANAGER','stock.receive'),('STOCK_MANAGER','stock.adjust'),('STOCK_MANAGER','purchases.view'),
    ('SALES_MANAGER','products.view'),('SALES_MANAGER','prices.view'),('SALES_MANAGER','sales.view'),('SALES_MANAGER','sales.create'),('SALES_MANAGER','sales.update'),
    ('SALES_MANAGER','clients.view'),('SALES_MANAGER','clients.create'),('SALES_MANAGER','clients.update'),('SALES_MANAGER','reports.view'),
    ('PURCHASING_MANAGER','products.view'),('PURCHASING_MANAGER','stock.view'),('PURCHASING_MANAGER','purchases.view'),('PURCHASING_MANAGER','purchases.create'),('PURCHASING_MANAGER','expenses.view'),
    ('DELIVERY_MANAGER','deliveries.view_all'),('DELIVERY_MANAGER','deliveries.assign'),
    ('DELIVERY_DRIVER','deliveries.view_own'),('DELIVERY_DRIVER','deliveries.update_own')
  ) v(rc, p)
  join public.roles r on r.code = v.rc and r.is_system;

create or replace function core_private.guard_system_roles()
returns trigger language plpgsql set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    if old.is_system then raise exception 'system_role_immutable' using errcode = '42501'; end if;
    return old;
  end if;
  if old.is_system then raise exception 'system_role_immutable' using errcode = '42501'; end if;
  return new;
end $$;
create trigger roles_guard_system before update or delete on public.roles
  for each row execute function core_private.guard_system_roles();

create or replace function core_private.guard_system_role_permissions()
returns trigger language plpgsql set search_path = '' as $$
declare v_role uuid := case when tg_op = 'DELETE' then old.role_id else new.role_id end;
begin
  if exists (select 1 from public.roles r where r.id = v_role and r.is_system) then
    raise exception 'system_role_immutable' using errcode = '42501';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;
create trigger role_permissions_guard_system before insert or update or delete on public.role_permissions
  for each row execute function core_private.guard_system_role_permissions();

alter table public.permissions enable row level security;
alter table public.roles enable row level security;
alter table public.role_permissions enable row level security;
create policy permissions_select on public.permissions
  for select to authenticated using (core_private.current_uid() is not null);
create policy roles_select on public.roles
  for select to authenticated
  using (core_private.current_uid() is not null and (is_system or core_private.is_member(organization_id)));
create policy role_permissions_select on public.role_permissions
  for select to authenticated
  using (exists (select 1 from public.roles r where r.id = role_permissions.role_id));

revoke all on public.permissions, public.roles, public.role_permissions from anon, authenticated;
grant select on public.permissions, public.roles, public.role_permissions to authenticated;
