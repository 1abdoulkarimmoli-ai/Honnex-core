-- HOMNEX CORE Phase 1 — 04 : durcissement des privilèges (données/politiques historiques non modifiées)
revoke all on public.companies, public.company_members, public.customers, public.expenses,
  public.products, public.sale_items, public.sales, public.stock_movements from anon;
revoke truncate, references, trigger on public.companies, public.company_members, public.customers, public.expenses,
  public.products, public.sale_items, public.sales, public.stock_movements from authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
