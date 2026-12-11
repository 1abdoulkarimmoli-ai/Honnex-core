
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  avatar_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.companies (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  business_type text,
  phone text,
  email text,
  address text,
  country text not null default 'CI',
  currency text not null default 'XOF',
  owner_id uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now()
);

create table if not exists public.company_members (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'OWNER' check (role in ('OWNER','ADMIN','MANAGER','ACCOUNTANT','SELLER','STOCK','DELIVERY','READ_ONLY')),
  created_at timestamptz not null default now(),
  unique (company_id, user_id)
);

create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null,
  sku text,
  barcode text,
  category text,
  purchase_price numeric(14,2) not null default 0 check (purchase_price >= 0),
  selling_price numeric(14,2) not null default 0 check (selling_price >= 0),
  stock_quantity numeric(14,3) not null default 0 check (stock_quantity >= 0),
  minimum_stock numeric(14,3) not null default 0 check (minimum_stock >= 0),
  created_at timestamptz not null default now()
);

create unique index if not exists products_company_sku_unique
  on public.products(company_id, sku) where sku is not null;

create unique index if not exists products_company_barcode_unique
  on public.products(company_id, barcode) where barcode is not null;

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  name text not null,
  phone text,
  email text,
  created_at timestamptz not null default now()
);

create table if not exists public.sales (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  customer_id uuid references public.customers(id) on delete set null,
  total numeric(14,2) not null default 0 check (total >= 0),
  payment_method text not null default 'CASH' check (payment_method in ('CASH','WAVE','ORANGE_MONEY','MTN_MONEY','MOOV_MONEY','CARD','OTHER')),
  payment_status text not null default 'PAID' check (payment_status in ('PENDING','PAID','PARTIAL','CANCELLED')),
  sold_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.sale_items (
  id uuid primary key default gen_random_uuid(),
  sale_id uuid not null references public.sales(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete restrict,
  quantity numeric(14,3) not null check (quantity > 0),
  unit_price numeric(14,2) not null check (unit_price >= 0),
  total numeric(14,2) generated always as (quantity * unit_price) stored
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  category text not null,
  description text,
  amount numeric(14,2) not null check (amount >= 0),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.companies(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete restrict,
  type text not null check (type in ('IN','OUT','ADJUSTMENT')),
  quantity numeric(14,3) not null check (quantity > 0),
  reason text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create index if not exists company_members_user_idx on public.company_members(user_id);
create index if not exists company_members_company_idx on public.company_members(company_id);
create index if not exists products_company_idx on public.products(company_id);
create index if not exists customers_company_idx on public.customers(company_id);
create index if not exists sales_company_idx on public.sales(company_id);
create index if not exists sale_items_sale_idx on public.sale_items(sale_id);
create index if not exists expenses_company_idx on public.expenses(company_id);
create index if not exists stock_movements_company_idx on public.stock_movements(company_id);

alter table public.profiles enable row level security;
alter table public.companies enable row level security;
alter table public.company_members enable row level security;
alter table public.products enable row level security;
alter table public.customers enable row level security;
alter table public.sales enable row level security;
alter table public.sale_items enable row level security;
alter table public.expenses enable row level security;
alter table public.stock_movements enable row level security;

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated
  with check (id = (select auth.uid()));

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists "companies_select_member" on public.companies;
create policy "companies_select_member" on public.companies
  for select to authenticated
  using (
    owner_id = (select auth.uid())
    or exists (
      select 1 from public.company_members cm
      where cm.company_id = companies.id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "companies_insert_owner" on public.companies;
create policy "companies_insert_owner" on public.companies
  for insert to authenticated
  with check (owner_id = (select auth.uid()));

drop policy if exists "companies_update_owner" on public.companies;
create policy "companies_update_owner" on public.companies
  for update to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists "company_members_select_member" on public.company_members;
create policy "company_members_select_member" on public.company_members
  for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.companies c
      where c.id = company_members.company_id and c.owner_id = (select auth.uid())
    )
  );

drop policy if exists "company_members_insert_owner" on public.company_members;
create policy "company_members_insert_owner" on public.company_members
  for insert to authenticated
  with check (
    exists (
      select 1 from public.companies c
      where c.id = company_members.company_id and c.owner_id = (select auth.uid())
    )
  );

drop policy if exists "company_members_update_owner" on public.company_members;
create policy "company_members_update_owner" on public.company_members
  for update to authenticated
  using (
    exists (
      select 1 from public.companies c
      where c.id = company_members.company_id and c.owner_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.companies c
      where c.id = company_members.company_id and c.owner_id = (select auth.uid())
    )
  );

drop policy if exists "company_members_delete_owner" on public.company_members;
create policy "company_members_delete_owner" on public.company_members
  for delete to authenticated
  using (
    exists (
      select 1 from public.companies c
      where c.id = company_members.company_id and c.owner_id = (select auth.uid())
    )
  );

drop policy if exists "products_member_all" on public.products;
create policy "products_member_all" on public.products
  for all to authenticated
  using (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = products.company_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = products.company_id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "customers_member_all" on public.customers;
create policy "customers_member_all" on public.customers
  for all to authenticated
  using (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = customers.company_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = customers.company_id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "sales_member_all" on public.sales;
create policy "sales_member_all" on public.sales
  for all to authenticated
  using (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = sales.company_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = sales.company_id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "sale_items_member_all" on public.sale_items;
create policy "sale_items_member_all" on public.sale_items
  for all to authenticated
  using (
    exists (
      select 1
      from public.sales s
      join public.company_members cm on cm.company_id = s.company_id
      where s.id = sale_items.sale_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1
      from public.sales s
      join public.company_members cm on cm.company_id = s.company_id
      where s.id = sale_items.sale_id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "expenses_member_all" on public.expenses;
create policy "expenses_member_all" on public.expenses
  for all to authenticated
  using (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = expenses.company_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = expenses.company_id and cm.user_id = (select auth.uid())
    )
  );

drop policy if exists "stock_movements_member_all" on public.stock_movements;
create policy "stock_movements_member_all" on public.stock_movements
  for all to authenticated
  using (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = stock_movements.company_id and cm.user_id = (select auth.uid())
    )
  )
  with check (
    exists (
      select 1 from public.company_members cm
      where cm.company_id = stock_movements.company_id and cm.user_id = (select auth.uid())
    )
  );
