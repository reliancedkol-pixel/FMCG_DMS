-- FMCG Distribution Management System: combined Bolt/Supabase bootstrap
-- Generated from the ordered migrations. Run once on a NEW, EMPTY Supabase project.
-- Do not run this on an existing or partially migrated production database.
-- For ongoing deployment, use: npx supabase db push --remote


-- ======================================================================
-- BEGIN 20261215000100_initial_schema.sql
-- ======================================================================

-- FMCG Distribution Management System
-- Supabase PostgreSQL migration 0001
-- Apply in Supabase SQL Editor after creating a new project.

create extension if not exists pgcrypto;

-- ---------- Identity, organizations and authorization ----------
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  email text,
  phone text,
  is_global_super_admin boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  display_name text not null,
  gstin text,
  pan text,
  email text,
  phone text,
  registered_address text,
  state text,
  state_code text,
  financial_year_start_month integer not null default 4 check (financial_year_start_month between 1 and 12),
  currency_code text not null default 'INR',
  timezone text not null default 'Asia/Kolkata',
  status text not null default 'Active' check (status in ('Active','Inactive','Suspended')),
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.user_types (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  code text not null,
  name text not null,
  description text,
  is_system boolean not null default false,
  status text not null default 'Active' check (status in ('Active','Inactive')),
  created_at timestamptz not null default now(),
  unique (organization_id, code)
);

create table if not exists public.roles (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_type_id uuid references public.user_types(id),
  name text not null,
  code text not null,
  description text,
  is_system boolean not null default false,
  status text not null default 'Active' check (status in ('Active','Inactive')),
  created_at timestamptz not null default now(),
  unique (organization_id, code)
);

create table if not exists public.organization_memberships (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role_id uuid not null references public.roles(id),
  user_type_id uuid references public.user_types(id),
  employee_code text,
  manager_user_id uuid references auth.users(id),
  is_active boolean not null default true,
  effective_from date not null default current_date,
  effective_to date,
  created_at timestamptz not null default now(),
  unique (organization_id, user_id)
);

create table if not exists public.user_groups (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  code text not null,
  name text not null,
  description text,
  manager_user_id uuid references auth.users(id),
  status text not null default 'Active' check (status in ('Active','Inactive')),
  created_at timestamptz not null default now(),
  unique (organization_id, code)
);

create table if not exists public.user_group_members (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  group_id uuid not null references public.user_groups(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  effective_from date not null default current_date,
  effective_to date,
  created_at timestamptz not null default now(),
  unique (group_id, user_id)
);

create table if not exists public.features (
  id uuid primary key default gen_random_uuid(),
  module_code text not null,
  action_code text not null,
  permission_code text not null unique,
  label text not null,
  description text,
  is_sensitive boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.role_permissions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  role_id uuid not null references public.roles(id) on delete cascade,
  feature_id uuid not null references public.features(id) on delete cascade,
  granted boolean not null default false,
  created_by uuid references auth.users(id),
  updated_at timestamptz not null default now(),
  unique (role_id, feature_id)
);

create table if not exists public.group_permissions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  group_id uuid not null references public.user_groups(id) on delete cascade,
  feature_id uuid not null references public.features(id) on delete cascade,
  granted boolean not null default false,
  created_by uuid references auth.users(id),
  updated_at timestamptz not null default now(),
  unique (group_id, feature_id)
);

create table if not exists public.user_permissions (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  feature_id uuid not null references public.features(id) on delete cascade,
  decision text not null check (decision in ('grant','deny')),
  reason text,
  granted_by uuid references auth.users(id),
  effective_from timestamptz not null default now(),
  effective_to timestamptz,
  created_at timestamptz not null default now(),
  unique (organization_id, user_id, feature_id)
);

create table if not exists public.user_data_scopes (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  scope_type text not null check (scope_type in ('branch','territory','route','beat','outlet','all')),
  scope_id uuid,
  can_view boolean not null default true,
  can_transact boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.authorization_audit (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid references public.organizations(id) on delete cascade,
  actor_user_id uuid references auth.users(id),
  target_user_id uuid references auth.users(id),
  target_role_id uuid references public.roles(id),
  feature_code text,
  decision text,
  before_value jsonb,
  after_value jsonb,
  reason text,
  created_at timestamptz not null default now()
);

-- ---------- Company structure and route-to-market ----------
create table if not exists public.branches (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  code text not null, name text not null, address text, state text, district text, status text not null default 'Active',
  created_at timestamptz not null default now(), unique (organization_id, code)
);
create table if not exists public.territories (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  code text not null, name text not null, state text, district text, town text, parent_territory_id uuid references public.territories(id), status text not null default 'Active',
  created_at timestamptz not null default now(), unique (organization_id, code)
);
create table if not exists public.routes (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  territory_id uuid references public.territories(id), route_code text not null, name text not null, route_type text default 'Weekly',
  assigned_manager uuid references auth.users(id), effective_from date, effective_to date, status text not null default 'Active',
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, route_code)
);
create table if not exists public.beats (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  route_id uuid not null references public.routes(id), beat_code text not null, name text not null, visit_frequency text default 'Weekly',
  default_visit_day text, status text not null default 'Active', created_at timestamptz not null default now(),
  unique (organization_id, beat_code)
);

create table if not exists public.customers (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  customer_code text not null, name text not null, trade_name text, customer_type text default 'General Trade',
  gstin text, pan text, phone text, email text, billing_address text, shipping_address text, state text, state_code text,
  district text, pincode text, credit_limit numeric(14,2) not null default 0, credit_days integer not null default 0,
  opening_balance numeric(14,2) not null default 0, status text not null default 'Active' check (status in ('Active','Inactive','On Hold')),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, customer_code)
);
create table if not exists public.outlets (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  outlet_code text not null, name text not null, customer_id uuid references public.customers(id), outlet_type text default 'General Trade',
  phone text, address text, state text, district text, town text, pincode text, latitude numeric(10,7), longitude numeric(10,7),
  status text not null default 'Active', created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (organization_id, outlet_code), check (latitude is null or latitude between -90 and 90), check (longitude is null or longitude between -180 and 180)
);
create table if not exists public.beat_outlets (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  beat_id uuid not null references public.beats(id), outlet_id uuid not null references public.outlets(id),
  visit_day text, visit_sequence integer not null default 1, planned_arrival time, effective_from date not null default current_date,
  effective_to date, created_at timestamptz not null default now(), check (visit_sequence > 0)
);
create unique index if not exists uq_beat_outlet_active on public.beat_outlets(organization_id, beat_id, outlet_id, effective_from);
create table if not exists public.salesman_assignments (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  user_id uuid not null references auth.users(id), route_id uuid references public.routes(id), beat_id uuid references public.beats(id),
  territory_id uuid references public.territories(id), effective_from date not null default current_date, effective_to date,
  is_primary boolean not null default true, created_at timestamptz not null default now()
);
create table if not exists public.visit_plans (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null, salesman_id uuid not null references auth.users(id), route_id uuid references public.routes(id), beat_id uuid references public.beats(id),
  visit_day text not null, effective_from date not null, effective_to date, status text not null default 'Draft',
  created_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists public.visit_plan_outlets (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  visit_plan_id uuid not null references public.visit_plans(id) on delete cascade, outlet_id uuid not null references public.outlets(id),
  visit_sequence integer not null default 1, planned_arrival time, planned_minutes integer, created_at timestamptz not null default now()
);
create table if not exists public.visit_logs (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  visit_plan_id uuid references public.visit_plans(id), outlet_id uuid not null references public.outlets(id), salesman_id uuid not null references auth.users(id),
  visit_date date not null default current_date, planned_arrival timestamptz, check_in_at timestamptz, check_out_at timestamptz,
  check_in_lat numeric(10,7), check_in_lng numeric(10,7), check_out_lat numeric(10,7), check_out_lng numeric(10,7),
  outcome text, order_id uuid, payment_receipt_id uuid, remarks text, status text not null default 'Planned', created_at timestamptz not null default now()
);
create table if not exists public.outlet_geo_history (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  outlet_id uuid not null references public.outlets(id), old_latitude numeric(10,7), old_longitude numeric(10,7),
  new_latitude numeric(10,7), new_longitude numeric(10,7), changed_by uuid references auth.users(id), reason text, created_at timestamptz not null default now()
);

-- ---------- Product, price, discount ----------
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  mat_id text, sku text not null, name text not null, description text, brand text, department text, category text, flavour text,
  pack_size text, unit text not null default 'PCS', barcode text, hsn_code text, gst_rate numeric(5,2) not null default 0,
  mrp numeric(14,4) not null default 0, base_rate numeric(14,4) not null default 0, purchase_basic numeric(14,4),
  status text not null default 'Active', created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  unique (organization_id, sku), check (gst_rate >= 0 and gst_rate <= 100), check (mrp >= 0 and base_rate >= 0)
);
create table if not exists public.price_lists (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  price_list_name text not null, customer_id uuid references public.customers(id), product_id uuid references public.products(id),
  rate numeric(14,4), mrp numeric(14,4), channel text, territory_id uuid references public.territories(id),
  currency_code text not null default 'INR', effective_from date not null, effective_to date, status text not null default 'Draft',
  created_by uuid references auth.users(id), created_at timestamptz not null default now()
);
create table if not exists public.price_list_items (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  price_list_id uuid not null references public.price_lists(id) on delete cascade, product_id uuid not null references public.products(id),
  rate numeric(14,4) not null, mrp numeric(14,4), effective_from date not null, effective_to date, created_at timestamptz not null default now(),
  unique(price_list_id, product_id, effective_from), check (rate >= 0)
);
create table if not exists public.customer_product_rates (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  customer_id uuid not null references public.customers(id), product_id uuid not null references public.products(id), rate numeric(14,4) not null,
  mrp numeric(14,4), effective_from date not null, effective_to date, approval_status text not null default 'Pending',
  approved_by uuid references auth.users(id), created_by uuid references auth.users(id), created_at timestamptz not null default now(), check(rate>=0)
);
create table if not exists public.discount_schemes (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null, scheme_code text not null, scope text not null, discount_type text not null,
  customer_id uuid references public.customers(id), product_id uuid references public.products(id),
  discount_value numeric(14,4) not null default 0, min_qty numeric(14,3) not null default 0,
  effective_from date not null, effective_to date, approval_required boolean not null default true, status text not null default 'Draft',
  created_by uuid references auth.users(id), approved_by uuid references auth.users(id), created_at timestamptz not null default now(),
  unique (organization_id, scheme_code)
);
create table if not exists public.discount_rules (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  scheme_id uuid not null references public.discount_schemes(id) on delete cascade, customer_id uuid references public.customers(id),
  product_id uuid references public.products(id), category text, min_qty numeric(14,3) not null default 0,
  discount_value numeric(14,4) not null default 0, free_qty numeric(14,3) not null default 0,
  priority integer not null default 100, created_at timestamptz not null default now()
);

-- ---------- Orders, invoices, inventory, delivery ----------
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  order_no text not null, customer_id uuid not null references public.customers(id), outlet_id uuid references public.outlets(id),
  salesman_id uuid references auth.users(id), order_date date not null default current_date, requested_delivery_date date,
  status text not null default 'Draft' check (status in ('Draft','Submitted','Under Review','Approved','Rejected','Partially Billed','Billed','Cancelled')),
  remarks text, subtotal numeric(14,2) not null default 0, discount_total numeric(14,2) not null default 0, estimated_tax numeric(14,2) not null default 0,
  grand_total numeric(14,2) not null default 0, approved_by uuid references auth.users(id), approved_at timestamptz,
  created_by uuid references auth.users(id), created_at timestamptz not null default now(), updated_at timestamptz not null default now(), unique (organization_id, order_no)
);
create table if not exists public.order_lines (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade, product_id uuid not null references public.products(id),
  sku_snapshot text not null, product_name_snapshot text not null, hsn_snapshot text, gst_rate numeric(5,2) not null default 0,
  quantity numeric(14,3) not null, free_quantity numeric(14,3) not null default 0, unit_rate numeric(14,4) not null,
  discount_percent numeric(7,4) not null default 0, tax_mode text not null default 'Exclusive', line_total numeric(14,2) not null default 0,
  created_at timestamptz not null default now(), check(quantity>0 and free_quantity>=0 and unit_rate>=0)
);
create table if not exists public.order_approvals (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade, action text not null, actor_user_id uuid references auth.users(id),
  remarks text, before_data jsonb, after_data jsonb, created_at timestamptz not null default now()
);
create table if not exists public.invoice_series (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  branch_id uuid references public.branches(id), gstin text, financial_year text not null, prefix text not null,
  next_number bigint not null default 1, padding integer not null default 4, is_active boolean not null default true,
  created_at timestamptz not null default now(), unique (organization_id, gstin, financial_year, prefix)
);
create table if not exists public.invoices (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  invoice_no text not null, financial_year text not null default '', series_id uuid references public.invoice_series(id), order_id uuid references public.orders(id),
  customer_id uuid not null references public.customers(id), invoice_date date not null, due_date date, place_of_supply text,
  supplier_gstin text, customer_gstin text, supplier_state_code text, place_of_supply_state_code text,
  tax_mode text not null default 'Exclusive' check (tax_mode in ('Exclusive','Inclusive')),
  taxable_value numeric(14,2) not null default 0, cgst_amount numeric(14,2) not null default 0,
  sgst_amount numeric(14,2) not null default 0, igst_amount numeric(14,2) not null default 0,
  cess_amount numeric(14,2) not null default 0, discount_total numeric(14,2) not null default 0,
  round_off numeric(14,2) not null default 0, grand_total numeric(14,2) not null default 0,
  status text not null default 'Draft' check (status in ('Draft','Posted','Cancelled')),
  posted_at timestamptz, posted_by uuid references auth.users(id), created_by uuid references auth.users(id),
  created_at timestamptz not null default now(), unique (organization_id, invoice_no)
);
create table if not exists public.invoice_lines (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  invoice_id uuid not null references public.invoices(id) on delete cascade, product_id uuid references public.products(id),
  sku_snapshot text not null, product_name_snapshot text not null, hsn_snapshot text, quantity numeric(14,3) not null,
  free_quantity numeric(14,3) not null default 0, mrp_snapshot numeric(14,4) not null default 0, base_rate numeric(14,4) not null default 0,
  applied_rate numeric(14,4) not null default 0, discount_percent numeric(7,4) not null default 0, discount_amount numeric(14,2) not null default 0,
  taxable_value numeric(14,2) not null default 0, gst_rate numeric(5,2) not null default 0, cgst_amount numeric(14,2) not null default 0,
  sgst_amount numeric(14,2) not null default 0, igst_amount numeric(14,2) not null default 0, cess_amount numeric(14,2) not null default 0,
  free_goods_value numeric(14,2) not null default 0, line_total numeric(14,2) not null default 0,
  created_at timestamptz not null default now(), check(quantity>0 and free_quantity>=0)
);
create table if not exists public.inventory_balances (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  warehouse_id uuid references public.branches(id), product_id uuid not null references public.products(id), opening_qty numeric(14,3) not null default 0,
  available_qty numeric(14,3) not null default 0, reserved_qty numeric(14,3) not null default 0, reorder_level numeric(14,3) not null default 0,
  updated_at timestamptz not null default now(), unique (organization_id, warehouse_id, product_id),
  check(available_qty>=0 and reserved_qty>=0)
);
create table if not exists public.inventory_movements (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  product_id uuid not null references public.products(id), warehouse_id uuid references public.branches(id), movement_type text not null,
  quantity numeric(14,3) not null, reference_type text, reference_id uuid, remarks text, performed_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);
create table if not exists public.deliveries (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  delivery_no text not null, invoice_id uuid not null references public.invoices(id), salesman_id uuid references auth.users(id),
  delivery_date date not null, status text not null default 'Assigned', delivered_at timestamptz,
  delivered_lat numeric(10,7), delivered_lng numeric(10,7), recipient_name text, proof_url text, remarks text,
  created_by uuid references auth.users(id), created_at timestamptz not null default now(), unique (organization_id, delivery_no)
);
create table if not exists public.delivery_lines (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  delivery_id uuid not null references public.deliveries(id) on delete cascade, invoice_line_id uuid not null references public.invoice_lines(id),
  ordered_qty numeric(14,3) not null, delivered_qty numeric(14,3) not null default 0, returned_qty numeric(14,3) not null default 0,
  shortage_reason text, created_at timestamptz not null default now(), check(delivered_qty>=0 and returned_qty>=0)
);

-- ---------- Collections, customer ledger and audit ----------
create table if not exists public.payment_receipts (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  receipt_no text not null, customer_id uuid not null references public.customers(id), invoice_id uuid references public.invoices(id),
  received_date date not null default current_date, amount numeric(14,2) not null, payment_method text not null,
  reference_no text, proof_url text, status text not null default 'Submitted' check (status in ('Submitted','Pending Verification','Verified','Rejected','Reversed')),
  submitted_by uuid references auth.users(id), verified_by uuid references auth.users(id), verified_at timestamptz,
  remarks text, created_at timestamptz not null default now(), unique (organization_id, receipt_no), check(amount>0)
);
create table if not exists public.payment_allocations (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  payment_receipt_id uuid not null references public.payment_receipts(id), invoice_id uuid not null references public.invoices(id),
  allocated_amount numeric(14,2) not null, allocated_by uuid references auth.users(id), created_at timestamptz not null default now(), check(allocated_amount>0)
);
create table if not exists public.customer_ledger_entries (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  customer_id uuid not null references public.customers(id), entry_date date not null default current_date, entry_type text not null,
  reference_type text, reference_id uuid, debit numeric(14,2) not null default 0, credit numeric(14,2) not null default 0,
  narration text, created_by uuid references auth.users(id), created_at timestamptz not null default now(), check(debit>=0 and credit>=0 and not (debit>0 and credit>0))
);
create table if not exists public.audit_log (
  id uuid primary key default gen_random_uuid(), organization_id uuid references public.organizations(id) on delete cascade,
  actor_user_id uuid references auth.users(id), action text not null, entity text, entity_id text, before_data jsonb,
  after_data jsonb, ip_address inet, user_agent text, created_at timestamptz not null default now()
);
create table if not exists public.user_invites (
  id uuid primary key default gen_random_uuid(), organization_id uuid not null references public.organizations(id) on delete cascade,
  email text not null, full_name text not null, role_id uuid not null references public.roles(id), status text not null default 'Pending',
  invited_by uuid references auth.users(id), expires_at timestamptz not null default now()+interval '7 days', created_at timestamptz not null default now()
);

-- ---------- Helper functions: tenant membership and permission checks ----------
create or replace function public.is_global_super_admin()
returns boolean language sql stable security definer set search_path=public,auth as $$
  select coalesce((select p.is_global_super_admin and p.is_active from public.profiles p where p.user_id=auth.uid()),false);
$$;

create or replace function public.has_org_access(p_organization_id uuid)
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or exists(
    select 1 from public.organization_memberships m
    join public.profiles p on p.user_id=m.user_id and p.is_active=true
    join public.organizations o on o.id=m.organization_id and o.status='Active'
    where m.organization_id=p_organization_id and m.user_id=auth.uid() and m.is_active=true
      and (m.effective_to is null or m.effective_to>=current_date)
  );
$$;

create or replace function public.has_org_permission(p_organization_id uuid,p_permission_code text)
returns boolean language plpgsql stable security definer set search_path=public,auth as $$
declare v_allowed boolean;
begin
  if public.is_global_super_admin() then return true; end if;
  if not public.has_org_access(p_organization_id) then return false; end if;
  -- Explicit individual denial overrides every inherited grant.
  if exists(
    select 1 from public.user_permissions up join public.features f on f.id=up.feature_id
    where up.organization_id=p_organization_id and up.user_id=auth.uid() and f.permission_code=p_permission_code
      and up.decision='deny' and up.effective_from<=now() and (up.effective_to is null or up.effective_to>now())
  ) then return false; end if;
  select (
    exists(
      select 1 from public.organization_memberships m
      join public.role_permissions rp on rp.role_id=m.role_id and rp.organization_id=m.organization_id and rp.granted=true
      join public.features f on f.id=rp.feature_id
      where m.organization_id=p_organization_id and m.user_id=auth.uid() and m.is_active=true and f.permission_code=p_permission_code
    )
    or exists(
      select 1 from public.user_group_members gm
      join public.group_permissions gp on gp.group_id=gm.group_id and gp.organization_id=gm.organization_id and gp.granted=true
      join public.features f on f.id=gp.feature_id
      where gm.organization_id=p_organization_id and gm.user_id=auth.uid() and f.permission_code=p_permission_code
    )
    or exists(
      select 1 from public.user_permissions up join public.features f on f.id=up.feature_id
      where up.organization_id=p_organization_id and up.user_id=auth.uid() and f.permission_code=p_permission_code
        and up.decision='grant' and up.effective_from<=now() and (up.effective_to is null or up.effective_to>now())
    )
  ) into v_allowed;
  return coalesce(v_allowed,false);
end; $$;

create or replace function public.get_my_permissions(p_organization_id uuid)
returns text[] language sql stable security definer set search_path=public,auth as $$
  select case when public.is_global_super_admin() then array['*']::text[] else coalesce(array_agg(distinct f.permission_code),array[]::text[]) end
  from public.features f
  where public.has_org_permission(p_organization_id,f.permission_code);
$$;

-- A new auth user gets a profile, but is NOT automatically granted any organization access.
create or replace function public.handle_new_auth_user()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.profiles(user_id,full_name,email) values(new.id,coalesce(new.raw_user_meta_data->>'full_name',''),new.email)
  on conflict(user_id) do update set email=excluded.email;
  return new;
end; $$;
drop trigger if exists on_auth_user_created_profile on auth.users;
create trigger on_auth_user_created_profile after insert on auth.users for each row execute procedure public.handle_new_auth_user();

-- ---------- Permission catalogue ----------
insert into public.features(module_code,action_code,permission_code,label,is_sensitive) values
('organizations','view','organizations.view','View companies',false),('organizations','manage','organizations.manage','Manage companies',true),('dashboard','view','dashboard.view','View dashboard',false),
('users','view','users.view','View users',false),('users','manage','users.manage','Invite and manage users',true),
('groups','view','groups.view','View user groups',false),('groups','manage','groups.manage','Manage groups and memberships',true),('permissions','manage','permissions.manage','Manage role, group and user privileges',true),
('products','view','products.view','View products',false),('products','create','products.create','Create products',false),('products','edit','products.edit','Edit products',false),('products','deactivate','products.deactivate','Deactivate products',true),('products','export','products.export','Export products',false),
('customers','view','customers.view','View customers',false),('customers','create','customers.create','Create customers',false),('customers','edit','customers.edit','Edit customers',false),('customers','deactivate','customers.deactivate','Deactivate customers',true),('customers','export','customers.export','Export customers',false),
('pricing','view','pricing.view','View prices',false),('pricing','create','pricing.create','Create prices',false),('pricing','edit','pricing.edit','Edit prices',false),('pricing','approve','pricing.approve','Approve price changes',true),('pricing','override','pricing.override','Override price',true),
('discounts','view','discounts.view','View discounts',false),('discounts','create','discounts.create','Create discounts',false),('discounts','edit','discounts.edit','Edit discounts',false),('discounts','approve','discounts.approve','Approve discount schemes',true),('discounts','override','discounts.override','Override discount',true),
('orders','view','orders.view','View orders',false),('orders','create','orders.create','Create orders',false),('orders','edit','orders.edit','Edit orders',false),('orders','approve','orders.approve','Approve orders',true),('orders','cancel','orders.cancel','Cancel orders',true),('orders','export','orders.export','Export orders',false),
('billing','view','billing.view','View billing',false),('billing','create','billing.create','Prepare invoices',false),('billing','post','billing.post','Post GST invoices',true),('billing','cancel','billing.cancel','Cancel invoices',true),('billing','credit_note','billing.credit_note','Issue credit notes',true),('billing','debit_note','billing.debit_note','Issue debit notes',true),('billing','export','billing.export','Export billing data',false),
('inventory','view','inventory.view','View inventory',false),('inventory','adjust','inventory.adjust','Adjust inventory',true),('inventory','transfer','inventory.transfer','Transfer stock',true),('inventory','export','inventory.export','Export inventory',false),
('territories','view','territories.view','View territories',false),('territories','manage','territories.manage','Manage territories',true),('routes','view','routes.view','View routes',false),('routes','manage','routes.manage','Manage routes',true),('beats','view','beats.view','View beats',false),('beats','manage','beats.manage','Manage beats',true),('outlets','view','outlets.view','View outlets',false),('outlets','manage','outlets.manage','Manage outlets and mapping',true),
('visits','view','visits.view','View PJP and visits',false),('visits','plan','visits.plan','Create journey plans',true),('visits','checkin','visits.checkin','Check in to outlets',false),('visits','checkout','visits.checkout','Check out from outlets',false),('delivery','view','delivery.view','View deliveries',false),('delivery','confirm','delivery.confirm','Confirm delivery',false),
('payments','view','payments.view','View payments',false),('payments','submit','payments.submit','Submit field collection',false),('payments','verify','payments.verify','Verify collection',true),('payments','allocate','payments.allocate','Allocate payment to invoice',true),('accounts','view','accounts.view','View customer ledger',false),('accounts','credit_override','accounts.credit_override','Override credit block',true),
('reports','view','reports.view','View reports',false),('reports','export','reports.export','Export reports',false),('settings','view','settings.view','View settings',false),('settings','manage','settings.manage','Manage settings',true)
on conflict(permission_code) do nothing;

-- ---------- RLS ----------
alter table public.profiles enable row level security;
create policy profiles_read_self_or_admin on public.profiles for select to authenticated using (user_id=auth.uid() or public.is_global_super_admin() or exists (select 1 from public.organization_memberships m where m.user_id=profiles.user_id and public.has_org_permission(m.organization_id,'users.view')));
create policy profiles_update_global_admin_only on public.profiles for update to authenticated using (public.is_global_super_admin()) with check (public.is_global_super_admin());

-- Generic tenant policy pattern: SELECT requires module view permission; write policies require relevant action.
-- organizations is deliberately restricted to global administrators and active members.
alter table public.organizations enable row level security;
create policy org_read on public.organizations for select to authenticated using (public.is_global_super_admin() or public.has_org_access(id));
create policy org_insert on public.organizations for insert to authenticated with check (public.is_global_super_admin());
create policy org_update on public.organizations for update to authenticated using (public.is_global_super_admin()) with check (public.is_global_super_admin());

-- Membership and admin metadata are only visible to authorized administrators or the user themselves.
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['user_types','roles','organization_memberships','user_groups','user_group_members','role_permissions','group_permissions','user_permissions','user_data_scopes','authorization_audit','branches','territories','routes','beats','customers','outlets','beat_outlets','salesman_assignments','visit_plans','visit_plan_outlets','visit_logs','outlet_geo_history','products','price_lists','price_list_items','customer_product_rates','discount_schemes','discount_rules','orders','order_lines','order_approvals','invoice_series','invoices','invoice_lines','inventory_balances','inventory_movements','deliveries','delivery_lines','payment_receipts','payment_allocations','customer_ledger_entries','audit_log','user_invites'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('CREATE POLICY tenant_select ON public.%I AS RESTRICTIVE FOR SELECT TO authenticated USING (public.has_org_access(organization_id))',t);
    EXECUTE format('CREATE POLICY tenant_insert ON public.%I AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (public.has_org_access(organization_id))',t);
    EXECUTE format('CREATE POLICY tenant_update ON public.%I AS RESTRICTIVE FOR UPDATE TO authenticated USING (public.has_org_access(organization_id)) WITH CHECK (public.has_org_access(organization_id))',t);
    EXECUTE format('CREATE POLICY tenant_delete ON public.%I AS RESTRICTIVE FOR DELETE TO authenticated USING (public.has_org_access(organization_id))',t);
  END LOOP;
END $$;

-- Permission-aware write policies. These are stricter policies layered alongside tenant scope.
-- A permissive tenant policy alone is not sufficient for production authorization; these policies
-- use the permission matrix as the mandatory gate for each operation.
DO $$ DECLARE rec record; BEGIN
  FOR rec IN SELECT * FROM (VALUES
    ('products','products.view','products.create','products.edit','products.deactivate'),
    ('customers','customers.view','customers.create','customers.edit','customers.deactivate'),
    ('outlets','outlets.view','outlets.manage','outlets.manage','outlets.manage'),
    ('routes','routes.view','routes.manage','routes.manage','routes.manage'),
    ('beats','beats.view','beats.manage','beats.manage','beats.manage'),
    ('territories','territories.view','territories.manage','territories.manage','territories.manage'),
    ('visit_plans','visits.view','visits.plan','visits.plan','visits.plan'),
    ('visit_logs','visits.view','visits.checkin','visits.checkout','visits.checkout'),
    ('orders','orders.view','orders.create','orders.edit','orders.cancel'),
    ('invoices','billing.view','billing.create','billing.post','billing.cancel'),
    ('inventory_balances','inventory.view','inventory.adjust','inventory.adjust','inventory.adjust'),
    ('deliveries','delivery.view','delivery.confirm','delivery.confirm','delivery.confirm'),
    ('payment_receipts','payments.view','payments.submit','payments.verify','payments.verify'),
    ('customer_ledger_entries','accounts.view','accounts.view','accounts.view','accounts.view')
  ) AS x(tbl,sel,ins,upd,del) LOOP
    EXECUTE format('CREATE POLICY permission_select ON public.%I FOR SELECT TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.sel);
    EXECUTE format('CREATE POLICY permission_insert ON public.%I FOR INSERT TO authenticated WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.ins);
    EXECUTE format('CREATE POLICY permission_update ON public.%I FOR UPDATE TO authenticated USING (public.has_org_permission(organization_id,%L)) WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.upd,rec.upd);
    EXECUTE format('CREATE POLICY permission_delete ON public.%I FOR DELETE TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.del);
  END LOOP;
END $$;


-- Read the global feature catalogue; only project administrators may change it.
alter table public.features enable row level security;
create policy features_read on public.features for select to authenticated using (true);


-- Members may read their own membership and resolve their role/type labels.
create policy membership_self_read on public.organization_memberships for select to authenticated
  using (user_id=auth.uid() or public.is_global_super_admin() or public.has_org_permission(organization_id,'users.view'));
create policy roles_member_read on public.roles for select to authenticated
  using (public.is_global_super_admin() or public.has_org_access(organization_id));
create policy user_types_member_read on public.user_types for select to authenticated
  using (public.is_global_super_admin() or public.has_org_access(organization_id));

-- Explicit permission gates for administration tables. Restrictive tenant policies above
-- still apply, and these permissive policies provide the required positive authorization.
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['user_types','roles','organization_memberships','user_groups','user_group_members','user_data_scopes','authorization_audit','user_invites'] LOOP
    EXECUTE format('CREATE POLICY admin_select ON public.%I FOR SELECT TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''users.manage''))',t);
    EXECUTE format('CREATE POLICY admin_insert ON public.%I FOR INSERT TO authenticated WITH CHECK (public.is_global_super_admin() OR public.has_org_permission(organization_id,''users.manage''))',t);
    EXECUTE format('CREATE POLICY admin_update ON public.%I FOR UPDATE TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''users.manage'')) WITH CHECK (public.is_global_super_admin() OR public.has_org_permission(organization_id,''users.manage''))',t);
    EXECUTE format('CREATE POLICY admin_delete ON public.%I FOR DELETE TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''users.manage''))',t);
  END LOOP;
END $$;
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['role_permissions','group_permissions','user_permissions'] LOOP
    EXECUTE format('CREATE POLICY privilege_select ON public.%I FOR SELECT TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''permissions.manage''))',t);
    EXECUTE format('CREATE POLICY privilege_insert ON public.%I FOR INSERT TO authenticated WITH CHECK (public.is_global_super_admin() OR public.has_org_permission(organization_id,''permissions.manage''))',t);
    EXECUTE format('CREATE POLICY privilege_update ON public.%I FOR UPDATE TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''permissions.manage'')) WITH CHECK (public.is_global_super_admin() OR public.has_org_permission(organization_id,''permissions.manage''))',t);
    EXECUTE format('CREATE POLICY privilege_delete ON public.%I FOR DELETE TO authenticated USING (public.is_global_super_admin() OR public.has_org_permission(organization_id,''permissions.manage''))',t);
  END LOOP;
END $$;


-- Pricing and finance configuration policies.
DO $$ DECLARE rec record; BEGIN
  FOR rec IN SELECT * FROM (VALUES
    ('price_lists','pricing.view','pricing.create','pricing.edit','pricing.edit'),
    ('price_list_items','pricing.view','pricing.create','pricing.edit','pricing.edit'),
    ('customer_product_rates','pricing.view','pricing.create','pricing.edit','pricing.edit'),
    ('discount_schemes','discounts.view','discounts.create','discounts.edit','discounts.edit'),
    ('discount_rules','discounts.view','discounts.create','discounts.edit','discounts.edit'),
    ('invoice_series','billing.view','settings.manage','settings.manage','settings.manage'),
    ('branches','settings.view','settings.manage','settings.manage','settings.manage'),
    ('salesman_assignments','users.view','users.manage','users.manage','users.manage'),
    ('visit_plan_outlets','visits.view','visits.plan','visits.plan','visits.plan'),
    ('outlet_geo_history','outlets.view','outlets.manage','outlets.manage','outlets.manage'),
    ('audit_log','settings.view','settings.manage','settings.manage','settings.manage')
  ) AS x(tbl,sel,ins,upd,del) LOOP
    EXECUTE format('CREATE POLICY permission_select ON public.%I FOR SELECT TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.sel);
    EXECUTE format('CREATE POLICY permission_insert ON public.%I FOR INSERT TO authenticated WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.ins);
    EXECUTE format('CREATE POLICY permission_update ON public.%I FOR UPDATE TO authenticated USING (public.has_org_permission(organization_id,%L)) WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.upd,rec.upd);
    EXECUTE format('CREATE POLICY permission_delete ON public.%I FOR DELETE TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.del);
  END LOOP;
END $$;

-- Child rows inherit the permission of their parent transaction domain.
DO $$ DECLARE rec record; BEGIN
  FOR rec IN SELECT * FROM (VALUES
    ('order_lines','orders.view','orders.create','orders.edit','orders.cancel'),
    ('order_approvals','orders.view','orders.approve','orders.approve','orders.approve'),
    ('invoice_lines','billing.view','billing.create','billing.post','billing.cancel'),
    ('payment_allocations','payments.view','payments.allocate','payments.allocate','payments.allocate'),
    ('delivery_lines','delivery.view','delivery.confirm','delivery.confirm','delivery.confirm'),
    ('inventory_movements','inventory.view','inventory.adjust','inventory.adjust','inventory.adjust')
  ) AS x(tbl,sel,ins,upd,del) LOOP
    EXECUTE format('CREATE POLICY permission_select ON public.%I FOR SELECT TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.sel);
    EXECUTE format('CREATE POLICY permission_insert ON public.%I FOR INSERT TO authenticated WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.ins);
    EXECUTE format('CREATE POLICY permission_update ON public.%I FOR UPDATE TO authenticated USING (public.has_org_permission(organization_id,%L)) WITH CHECK (public.has_org_permission(organization_id,%L))',rec.tbl,rec.upd,rec.upd);
    EXECUTE format('CREATE POLICY permission_delete ON public.%I FOR DELETE TO authenticated USING (public.has_org_permission(organization_id,%L))',rec.tbl,rec.del);
  END LOOP;
END $$;

-- Indexes for tenant-scoped reads, route planning and financial reporting.
create index if not exists idx_membership_user on public.organization_memberships(user_id,organization_id,is_active);
create index if not exists idx_products_org_sku on public.products(organization_id,sku);
create index if not exists idx_customers_org_code on public.customers(organization_id,customer_code);
create index if not exists idx_outlets_org_customer on public.outlets(organization_id,customer_id);
create index if not exists idx_beat_outlets_schedule on public.beat_outlets(organization_id,beat_id,visit_day,visit_sequence);
create index if not exists idx_visit_logs_salesman_date on public.visit_logs(organization_id,salesman_id,visit_date desc);
create index if not exists idx_orders_org_date on public.orders(organization_id,order_date desc);
create index if not exists idx_invoices_org_date on public.invoices(organization_id,invoice_date desc);
create index if not exists idx_receipts_customer_date on public.payment_receipts(organization_id,customer_id,received_date desc);
create index if not exists idx_ledger_customer_date on public.customer_ledger_entries(organization_id,customer_id,entry_date desc);

-- Updated timestamp triggers.
create or replace function public.set_updated_at() returns trigger language plpgsql as $$ begin new.updated_at=now(); return new; end $$;
DO $$ DECLARE t text; BEGIN FOREACH t IN ARRAY ARRAY['profiles','organizations','routes','customers','outlets','products','orders'] LOOP
  EXECUTE format('DROP TRIGGER IF EXISTS trg_%I_updated_at ON public.%I',t,t);
  EXECUTE format('CREATE TRIGGER trg_%I_updated_at BEFORE UPDATE ON public.%I FOR EACH ROW EXECUTE FUNCTION public.set_updated_at()',t,t);
END LOOP; END $$;

-- NOTE: Bootstrap Global Super Admin and the first organization using the steps in docs/SETUP.md.
-- Do not insert a global admin flag from the public client. Use the Supabase SQL editor as project owner.


-- END 20261215000100_initial_schema.sql


-- ======================================================================
-- BEGIN 20261215000200_scopes_workflows.sql
-- ======================================================================

-- FMCG DMS migration 0002
-- Adds route/beat/outlet row-level scope enforcement and transaction-safe order,
-- invoice, delivery and collection workflows. Apply after 0001_initial_schema.sql.

-- ---------- Effective user data scopes ----------
alter table public.invoice_lines add column if not exists tax_mode text not null default 'Exclusive' check (tax_mode in ('Exclusive','Inclusive'));
alter table public.order_lines add column if not exists mrp_snapshot numeric(14,4) not null default 0;
create or replace function public.has_data_scope(
  p_organization_id uuid,
  p_scope_type text,
  p_scope_id uuid,
  p_access text default 'view'
) returns boolean
language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or exists (
    select 1
    from public.user_data_scopes s
    where s.organization_id=p_organization_id
      and s.user_id=auth.uid()
      and (s.scope_type='all' and s.scope_id is null
        or s.scope_type=p_scope_type and s.scope_id=p_scope_id)
      and case when p_access='transact' then s.can_transact else s.can_view end
  );
$$;

create or replace function public.has_territory_scope(p_org uuid,p_territory uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.has_data_scope(p_org,'territory',p_territory,p_access);
$$;

create or replace function public.has_route_scope(p_org uuid,p_route uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin()
    or public.has_data_scope(p_org,'route',p_route,p_access)
    or exists(select 1 from public.routes r where r.id=p_route and r.organization_id=p_org
      and public.has_territory_scope(p_org,r.territory_id,p_access));
$$;

create or replace function public.has_beat_scope(p_org uuid,p_beat uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin()
    or public.has_data_scope(p_org,'beat',p_beat,p_access)
    or exists(select 1 from public.beats b where b.id=p_beat and b.organization_id=p_org
      and public.has_route_scope(p_org,b.route_id,p_access));
$$;

create or replace function public.has_outlet_scope(p_org uuid,p_outlet uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin()
    or public.has_data_scope(p_org,'outlet',p_outlet,p_access)
    or exists(
      select 1 from public.beat_outlets bo
      where bo.organization_id=p_org and bo.outlet_id=p_outlet
        and bo.effective_from<=current_date and (bo.effective_to is null or bo.effective_to>=current_date)
        and public.has_beat_scope(p_org,bo.beat_id,p_access)
    );
$$;

create or replace function public.has_customer_scope(p_org uuid,p_customer uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or public.has_data_scope(p_org,'all',null,p_access)
    or exists(select 1 from public.outlets o where o.organization_id=p_org and o.customer_id=p_customer
      and public.has_outlet_scope(p_org,o.id,p_access));
$$;

create or replace function public.has_order_scope(p_org uuid,p_order uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or public.has_data_scope(p_org,'all',null,p_access) or exists(
    select 1 from public.orders o where o.organization_id=p_org and o.id=p_order
      and (o.salesman_id=auth.uid() or (o.outlet_id is not null and public.has_outlet_scope(p_org,o.outlet_id,p_access)))
  );
$$;

create or replace function public.has_invoice_scope(p_org uuid,p_invoice uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or public.has_data_scope(p_org,'all',null,p_access) or exists(
    select 1 from public.invoices i left join public.orders o on o.id=i.order_id
    where i.organization_id=p_org and i.id=p_invoice
      and (o.salesman_id=auth.uid() or (o.outlet_id is not null and public.has_outlet_scope(p_org,o.outlet_id,p_access))
        or public.has_customer_scope(p_org,i.customer_id,p_access))
  );
$$;

create or replace function public.has_delivery_scope(p_org uuid,p_delivery uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or public.has_data_scope(p_org,'all',null,p_access) or exists(
    select 1 from public.deliveries d where d.organization_id=p_org and d.id=p_delivery
      and (d.salesman_id=auth.uid() or public.has_invoice_scope(p_org,d.invoice_id,p_access))
  );
$$;

create or replace function public.has_payment_scope(p_org uuid,p_receipt uuid,p_access text default 'view')
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or public.has_data_scope(p_org,'all',null,p_access) or exists(
    select 1 from public.payment_receipts p where p.organization_id=p_org and p.id=p_receipt
      and (p.submitted_by=auth.uid() or public.has_customer_scope(p_org,p.customer_id,p_access))
  );
$$;

-- Every scope is an additional restrictive policy. A company membership alone
-- does not grant access to every route/outlet/customer/order in that company.
DO $$ DECLARE rec record; BEGIN
  FOR rec IN SELECT * FROM (VALUES
    ('territories','id','territory'),
    ('routes','id','route'),
    ('beats','id','beat'),
    ('outlets','id','outlet')
  ) AS x(tbl,pk,scope_type) LOOP
    EXECUTE format('CREATE POLICY scope_select ON public.%I AS RESTRICTIVE FOR SELECT TO authenticated USING (public.has_data_scope(organization_id,%L,%I,''view''))',rec.tbl,rec.scope_type,rec.pk);
    EXECUTE format('CREATE POLICY scope_insert ON public.%I AS RESTRICTIVE FOR INSERT TO authenticated WITH CHECK (public.has_data_scope(organization_id,%L,%I,''transact''))',rec.tbl,rec.scope_type,rec.pk);
    EXECUTE format('CREATE POLICY scope_update ON public.%I AS RESTRICTIVE FOR UPDATE TO authenticated USING (public.has_data_scope(organization_id,%L,%I,''transact'')) WITH CHECK (public.has_data_scope(organization_id,%L,%I,''transact''))',rec.tbl,rec.scope_type,rec.pk,rec.scope_type,rec.pk);
    EXECUTE format('CREATE POLICY scope_delete ON public.%I AS RESTRICTIVE FOR DELETE TO authenticated USING (public.has_data_scope(organization_id,%L,%I,''transact''))',rec.tbl,rec.scope_type,rec.pk);
  END LOOP;
END $$;

create policy customer_scope_select on public.customers as restrictive for select to authenticated
  using (public.has_customer_scope(organization_id,id,'view'));
create policy customer_scope_insert on public.customers as restrictive for insert to authenticated
  with check (public.has_data_scope(organization_id,'all',null,'transact'));
create policy customer_scope_update on public.customers as restrictive for update to authenticated
  using (public.has_customer_scope(organization_id,id,'transact'))
  with check (public.has_customer_scope(organization_id,id,'transact'));
create policy customer_scope_delete on public.customers as restrictive for delete to authenticated
  using (public.has_customer_scope(organization_id,id,'transact'));

create policy orders_scope_select on public.orders as restrictive for select to authenticated
  using (public.has_order_scope(organization_id,id,'view'));
create policy orders_scope_insert on public.orders as restrictive for insert to authenticated
  with check (salesman_id=auth.uid() and (outlet_id is null or public.has_outlet_scope(organization_id,outlet_id,'transact'))
    or public.has_data_scope(organization_id,'all',null,'transact'));
create policy orders_scope_update on public.orders as restrictive for update to authenticated
  using (public.has_order_scope(organization_id,id,'transact'))
  with check (public.has_order_scope(organization_id,id,'transact'));
create policy orders_scope_delete on public.orders as restrictive for delete to authenticated
  using (public.has_order_scope(organization_id,id,'transact'));

create policy visit_plans_scope_select on public.visit_plans as restrictive for select to authenticated
  using (public.has_data_scope(organization_id,'all',null,'view') or salesman_id=auth.uid() or (beat_id is not null and public.has_beat_scope(organization_id,beat_id,'view'))
    or (route_id is not null and public.has_route_scope(organization_id,route_id,'view'))
    or public.has_data_scope(organization_id,'all',null,'view'));
create policy visit_plans_scope_write on public.visit_plans as restrictive for all to authenticated
  using ((salesman_id=auth.uid() and (beat_id is null or public.has_beat_scope(organization_id,beat_id,'transact')))
    or (beat_id is not null and public.has_beat_scope(organization_id,beat_id,'transact'))
    or (route_id is not null and public.has_route_scope(organization_id,route_id,'transact'))
    or public.has_data_scope(organization_id,'all',null,'transact'))
  with check ((salesman_id=auth.uid() and (beat_id is null or public.has_beat_scope(organization_id,beat_id,'transact')))
    or (beat_id is not null and public.has_beat_scope(organization_id,beat_id,'transact'))
    or (route_id is not null and public.has_route_scope(organization_id,route_id,'transact'))
    or public.has_data_scope(organization_id,'all',null,'transact'));

create policy visit_logs_scope_select on public.visit_logs as restrictive for select to authenticated
  using (salesman_id=auth.uid() or public.has_data_scope(organization_id,'all',null,'view') or public.has_outlet_scope(organization_id,outlet_id,'view'));
create policy visit_logs_scope_write on public.visit_logs as restrictive for all to authenticated
  using ((salesman_id=auth.uid() and public.has_outlet_scope(organization_id,outlet_id,'transact')) or public.has_data_scope(organization_id,'all',null,'transact'))
  with check ((salesman_id=auth.uid() and public.has_outlet_scope(organization_id,outlet_id,'transact')) or public.has_data_scope(organization_id,'all',null,'transact'));

create policy invoice_scope_select on public.invoices as restrictive for select to authenticated
  using (public.has_invoice_scope(organization_id,id,'view'));
create policy invoice_scope_write on public.invoices as restrictive for all to authenticated
  using (public.has_invoice_scope(organization_id,id,'transact'))
  with check (public.has_invoice_scope(organization_id,id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));

create policy delivery_scope_select on public.deliveries as restrictive for select to authenticated
  using (public.has_delivery_scope(organization_id,id,'view'));
create policy delivery_scope_write on public.deliveries as restrictive for all to authenticated
  using (salesman_id=auth.uid() or public.has_invoice_scope(organization_id,invoice_id,'transact'))
  with check (salesman_id=auth.uid() or public.has_invoice_scope(organization_id,invoice_id,'transact'));

create policy payment_scope_select on public.payment_receipts as restrictive for select to authenticated
  using (public.has_payment_scope(organization_id,id,'view'));
create policy payment_scope_insert on public.payment_receipts as restrictive for insert to authenticated
  with check (submitted_by=auth.uid() and public.has_customer_scope(organization_id,customer_id,'transact'));
create policy payment_scope_update on public.payment_receipts as restrictive for update to authenticated
  using (public.has_payment_scope(organization_id,id,'transact'))
  with check (public.has_payment_scope(organization_id,id,'transact'));

create policy ledger_scope_select on public.customer_ledger_entries as restrictive for select to authenticated
  using (public.has_customer_scope(organization_id,customer_id,'view'));
create policy ledger_scope_write on public.customer_ledger_entries as restrictive for all to authenticated
  using (public.has_customer_scope(organization_id,customer_id,'transact'))
  with check (public.has_customer_scope(organization_id,customer_id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));

-- Child rows inherit parent scope. This policy is restrictive and therefore combines
-- with the existing organization, permission and parent-domain policies.
create policy order_lines_scope_select on public.order_lines as restrictive for select to authenticated
  using (public.has_order_scope(organization_id,order_id,'view'));
create policy order_lines_scope_write on public.order_lines as restrictive for all to authenticated
  using (public.has_order_scope(organization_id,order_id,'transact'))
  with check (public.has_order_scope(organization_id,order_id,'transact'));
create policy invoice_lines_scope_select on public.invoice_lines as restrictive for select to authenticated
  using (public.has_invoice_scope(organization_id,invoice_id,'view'));
create policy invoice_lines_scope_write on public.invoice_lines as restrictive for all to authenticated
  using (public.has_invoice_scope(organization_id,invoice_id,'transact'))
  with check (public.has_invoice_scope(organization_id,invoice_id,'transact'));

-- ---------- Default role, type and group templates for every new company ----------
create or replace function public.bootstrap_organization_defaults()
returns trigger language plpgsql security definer set search_path=public as $$
declare
  v_type uuid;
  v_role uuid;
  v_code text;
  v_name text;
  r record;
begin
  for r in select * from (values
    ('SUB_ADMIN','Sub-admin','Company-level business and operational administrator'),
    ('SALESMAN','Salesman','Field sales, PJP, delivery and collection'),
    ('BILLING_EXEC','Billing Executive','Order review and GST billing'),
    ('ACCOUNTANT','Accountant','Customer ledger, collections and reconciliation'),
    ('INVENTORY_EXEC','Inventory Executive','SKU-wise stock and adjustments'),
    ('ROUTE_SUPERVISOR','Route Supervisor','Territory, route, beat and visit planning'),
    ('MIS_EXEC','MIS Executive','Operational and financial reporting'),
    ('READ_ONLY','Read-only Viewer','View-only access to authorized company data')
  ) as x(code,name,description) loop
    insert into public.user_types(organization_id,code,name,description,is_system)
      values(new.id,r.code,r.name,r.description,true)
      on conflict(organization_id,code) do update set name=excluded.name,description=excluded.description
      returning id into v_type;
    insert into public.roles(organization_id,user_type_id,name,code,description,is_system)
      values(new.id,v_type,r.name,r.code,r.description,true)
      on conflict(organization_id,code) do update set user_type_id=excluded.user_type_id,name=excluded.name,description=excluded.description
      returning id into v_role;

    if r.code='SUB_ADMIN' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in (
        'dashboard.view','users.view','users.manage','groups.view','groups.manage','products.view','products.create','products.edit','products.deactivate','products.export',
        'customers.view','customers.create','customers.edit','customers.deactivate','customers.export',
        'pricing.view','pricing.create','pricing.edit','pricing.approve','discounts.view','discounts.create','discounts.edit','discounts.approve',
        'orders.view','orders.create','orders.edit','orders.approve','orders.cancel','orders.export',
        'billing.view','billing.create','billing.post','billing.cancel','billing.credit_note','billing.debit_note','billing.export',
        'inventory.view','inventory.adjust','inventory.transfer','inventory.export',
        'territories.view','territories.manage','routes.view','routes.manage','beats.view','beats.manage','outlets.view','outlets.manage',
        'visits.view','visits.plan','visits.checkin','visits.checkout','delivery.view','delivery.confirm',
        'payments.view','payments.submit','payments.verify','payments.allocate','accounts.view','accounts.credit_override',
        'reports.view','reports.export','settings.view','settings.manage'
      ) on conflict(role_id,feature_id) do nothing;
    elsif r.code='SALESMAN' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','products.view','customers.view','routes.view','beats.view','outlets.view','visits.view','visits.checkin','visits.checkout',
        'orders.view','orders.create','delivery.view','delivery.confirm','payments.view','payments.submit','accounts.view')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='BILLING_EXEC' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','products.view','customers.view','pricing.view','discounts.view','orders.view','orders.edit',
        'billing.view','billing.create','billing.post','inventory.view','accounts.view','reports.view')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='ACCOUNTANT' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','customers.view','billing.view','payments.view','payments.verify','payments.allocate','accounts.view','reports.view','reports.export')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='INVENTORY_EXEC' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','products.view','inventory.view','inventory.adjust','inventory.export','delivery.view','reports.view')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='ROUTE_SUPERVISOR' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','users.view','territories.view','territories.manage','routes.view','routes.manage','beats.view','beats.manage',
        'outlets.view','outlets.manage','visits.view','visits.plan','reports.view')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='MIS_EXEC' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.permission_code in ('dashboard.view','reports.view','reports.export','orders.view','billing.view','inventory.view','delivery.view','payments.view','accounts.view','routes.view','beats.view','outlets.view','visits.view')
      on conflict(role_id,feature_id) do nothing;
    elsif r.code='READ_ONLY' then
      insert into public.role_permissions(organization_id,role_id,feature_id,granted)
      select new.id,v_role,f.id,true from public.features f
      where f.action_code='view'
      on conflict(role_id,feature_id) do nothing;
    end if;
  end loop;

  insert into public.user_groups(organization_id,code,name,description) values
    (new.id,'ADMIN','Company Admin Team','Company administrators'),
    (new.id,'SALES','Sales Team','Field sales and route execution'),
    (new.id,'BILLING','Billing Team','Order processing and GST billing'),
    (new.id,'ACCOUNTS','Accounts Team','Payments, customer ledger and reconciliation'),
    (new.id,'ROUTE','Route Operations','Territory, route, beat and PJP management')
  on conflict(organization_id,code) do nothing;
  return new;
end; $$;

drop trigger if exists trg_bootstrap_organization_defaults on public.organizations;
create trigger trg_bootstrap_organization_defaults after insert on public.organizations
for each row execute function public.bootstrap_organization_defaults();

-- ---------- Atomic business workflows ----------
-- Orders do not deduct stock at submission. Stock is reserved on approval and
-- deducted only when an invoice is posted for dispatch.
create or replace function public.submit_sales_order(
  p_organization_id uuid,
  p_order_no text,
  p_customer_id uuid,
  p_outlet_id uuid,
  p_requested_delivery_date date,
  p_remarks text,
  p_lines jsonb
) returns uuid
language plpgsql security definer set search_path=public,auth as $$
declare
  v_order_id uuid;
  v_customer public.customers%rowtype;
  v_line jsonb;
  v_product public.products%rowtype;
  v_qty numeric(14,3);
  v_free numeric(14,3);
  v_rate numeric(14,4);
  v_discount numeric(7,4);
  v_line_value numeric(14,2);
  v_line_tax numeric(14,2);
  v_grand_total numeric(14,2):=0;
  v_outstanding numeric(14,2):=0;
  v_subtotal numeric(14,2):=0;
  v_discount_total numeric(14,2):=0;
  v_tax numeric(14,2):=0;
  v_actor uuid:=auth.uid();
begin
  if not public.has_org_permission(p_organization_id,'orders.create') then raise exception 'Not authorized to create orders'; end if;
  if p_order_no is null or length(trim(p_order_no))=0 then raise exception 'Order number is required'; end if;
  if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'At least one order line is required'; end if;
  select * into v_customer from public.customers where id=p_customer_id and organization_id=p_organization_id and status='Active';
  if not found then raise exception 'Customer is not active in this company'; end if;
  if p_outlet_id is null and not public.has_data_scope(p_organization_id,'all',null,'transact') then raise exception 'Select an assigned outlet for this order'; end if;
  if p_outlet_id is not null and not exists(select 1 from public.outlets where id=p_outlet_id and organization_id=p_organization_id and customer_id=p_customer_id and status='Active') then
    raise exception 'Outlet must be active and belong to the selected customer';
  end if;
  if p_outlet_id is not null and not public.has_outlet_scope(p_organization_id,p_outlet_id,'transact') then raise exception 'Outlet is outside your assigned sales scope'; end if;

  insert into public.orders(organization_id,order_no,customer_id,outlet_id,salesman_id,order_date,requested_delivery_date,status,remarks,created_by)
  values(p_organization_id,trim(p_order_no),p_customer_id,p_outlet_id,v_actor,current_date,p_requested_delivery_date,'Submitted',p_remarks,v_actor)
  returning id into v_order_id;

  for v_line in select value from jsonb_array_elements(p_lines) loop
    select * into v_product from public.products where id=(v_line->>'product_id')::uuid and organization_id=p_organization_id and status='Active';
    if not found then raise exception 'A selected product is not active in this company'; end if;
    v_qty:=coalesce((v_line->>'quantity')::numeric,0);
    v_free:=coalesce((v_line->>'free_quantity')::numeric,0);
    if v_qty<=0 or v_free<0 then raise exception 'Order quantities are invalid'; end if;
    select cpr.rate into v_rate from public.customer_product_rates cpr
      where cpr.organization_id=p_organization_id and cpr.customer_id=p_customer_id and cpr.product_id=v_product.id
        and cpr.approval_status='Approved' and cpr.effective_from<=current_date and (cpr.effective_to is null or cpr.effective_to>=current_date)
      order by cpr.effective_from desc limit 1;
    if v_rate is null then v_rate:=v_product.base_rate; end if;
    if nullif(v_line->>'unit_rate','') is not null and (v_line->>'unit_rate')::numeric<>v_rate then
      if not public.has_org_permission(p_organization_id,'pricing.override') then
        raise exception 'Manual rate override is not permitted for this user';
      end if;
      v_rate:=(v_line->>'unit_rate')::numeric;
    end if;
    v_discount:=coalesce((v_line->>'discount_percent')::numeric,0);
    if v_discount<0 or v_discount>100 then raise exception 'Discount percentage must be between 0 and 100'; end if;
    if v_discount>0 and not public.has_org_permission(p_organization_id,'discounts.override') then
      raise exception 'A salesman cannot enter a manual discount. Configure an approved discount scheme or request approval.';
    end if;
    v_line_value:=round(v_rate*v_qty*(1-v_discount/100),2);
    v_subtotal:=v_subtotal+round(v_rate*v_qty,2);
    v_discount_total:=v_discount_total+round(v_rate*v_qty*v_discount/100,2);
    insert into public.order_lines(organization_id,order_id,product_id,sku_snapshot,product_name_snapshot,hsn_snapshot,gst_rate,quantity,free_quantity,unit_rate,discount_percent,tax_mode,line_total,mrp_snapshot)
    values(p_organization_id,v_order_id,v_product.id,v_product.sku,v_product.name,v_product.hsn_code,v_product.gst_rate,v_qty,v_free,v_rate,v_discount,coalesce(nullif(v_line->>'tax_mode',''),'Exclusive'),v_line_value,v_product.mrp);
    if coalesce(nullif(v_line->>'tax_mode',''),'Exclusive')='Inclusive' then
      v_line_tax:=round(v_line_value-(v_line_value/(1+v_product.gst_rate/100)),2);
      v_grand_total:=v_grand_total+v_line_value;
    elsif coalesce(nullif(v_line->>'tax_mode',''),'Exclusive')='Exclusive' then
      v_line_tax:=round(v_line_value*v_product.gst_rate/100,2);
      v_grand_total:=v_grand_total+v_line_value+v_line_tax;
    else
      raise exception 'Invalid GST price mode';
    end if;
    v_tax:=v_tax+v_line_tax;
  end loop;

  select c.opening_balance + coalesce(sum(le.debit-le.credit),0) into v_outstanding
    from public.customers c left join public.customer_ledger_entries le
      on le.organization_id=c.organization_id and le.customer_id=c.id
    where c.id=p_customer_id and c.organization_id=p_organization_id
    group by c.id,c.opening_balance;
  if coalesce(v_customer.credit_limit,0)>0
     and coalesce(v_outstanding,0)+v_grand_total>v_customer.credit_limit
     and not public.has_org_permission(p_organization_id,'accounts.credit_override') then
    raise exception 'Customer credit limit exceeded. Available credit: %', greatest(v_customer.credit_limit-coalesce(v_outstanding,0),0);
  end if;

  update public.orders set subtotal=v_subtotal,discount_total=v_discount_total,estimated_tax=v_tax,grand_total=round(v_grand_total,2) where id=v_order_id;
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(p_organization_id,v_actor,'SUBMIT_ORDER','orders',v_order_id::text,jsonb_build_object('order_no',p_order_no,'lines',jsonb_array_length(p_lines)));
  return v_order_id;
end; $$;

create or replace function public.approve_sales_order(p_order_id uuid,p_decision text,p_remarks text default null)
returns void language plpgsql security definer set search_path=public,auth as $$
declare
  v_order public.orders%rowtype;
  v_line record;
  v_balance public.inventory_balances%rowtype;
begin
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if not public.has_org_permission(v_order.organization_id,'orders.approve') then raise exception 'Not authorized to approve orders'; end if;
  if v_order.status not in ('Submitted','Under Review') then raise exception 'Only submitted orders can be approved or rejected'; end if;
  if lower(p_decision) not in ('approve','reject') then raise exception 'Decision must be approve or reject'; end if;
  if lower(p_decision)='approve' then
    for v_line in select product_id,quantity+free_quantity as quantity from public.order_lines where order_id=p_order_id loop
      select * into v_balance from public.inventory_balances where organization_id=v_order.organization_id and product_id=v_line.product_id for update;
      if not found then raise exception 'Opening stock is not configured for product %',v_line.product_id; end if;
      if v_balance.available_qty-v_balance.reserved_qty < v_line.quantity then raise exception 'Insufficient available stock for product %',v_line.product_id; end if;
      update public.inventory_balances set reserved_qty=reserved_qty+v_line.quantity,updated_at=now() where id=v_balance.id;
    end loop;
    update public.orders set status='Approved',approved_by=auth.uid(),approved_at=now() where id=p_order_id;
  else
    update public.orders set status='Rejected',approved_by=auth.uid(),approved_at=now() where id=p_order_id;
  end if;
  insert into public.order_approvals(organization_id,order_id,action,actor_user_id,remarks)
  values(v_order.organization_id,p_order_id,upper(p_decision),auth.uid(),p_remarks);
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_order.organization_id,auth.uid(),upper(p_decision)||'_ORDER','orders',p_order_id::text,jsonb_build_object('remarks',p_remarks));
end; $$;

create or replace function public.post_gst_invoice_from_order(
  p_order_id uuid,
  p_invoice_no text,
  p_invoice_date date,
  p_due_date date,
  p_place_of_supply text,
  p_place_of_supply_state_code text,
  p_series_id uuid default null
) returns uuid
language plpgsql security definer set search_path=public,auth as $$
declare
  v_order public.orders%rowtype;
  v_org public.organizations%rowtype;
  v_customer public.customers%rowtype;
  v_invoice_id uuid;
  v_line record;
  v_balance public.inventory_balances%rowtype;
  v_gross numeric(14,2);
  v_taxable numeric(14,2);
  v_tax numeric(14,2);
  v_cgst numeric(14,2);
  v_sgst numeric(14,2);
  v_igst numeric(14,2);
  v_discount numeric(14,2);
  v_total_taxable numeric(14,2):=0;
  v_total_cgst numeric(14,2):=0;
  v_total_sgst numeric(14,2):=0;
  v_total_igst numeric(14,2):=0;
  v_total_discount numeric(14,2):=0;
  v_grand numeric(14,2):=0;
  v_supplier_state text;
  v_invoice_tax_mode text;
  v_fy_start integer;
  v_series public.invoice_series%rowtype;
  v_invoice_no text;
begin
  select * into v_order from public.orders where id=p_order_id for update;
  if not found then raise exception 'Order not found'; end if;
  if not public.has_org_permission(v_order.organization_id,'billing.post') then raise exception 'Not authorized to post GST invoices'; end if;
  if v_order.status<>'Approved' then raise exception 'Only approved orders can be billed'; end if;
  if p_series_id is not null then
    select * into v_series from public.invoice_series where id=p_series_id and organization_id=v_order.organization_id and is_active=true for update;
    if not found then raise exception 'Selected invoice series is unavailable in this company'; end if;
    v_invoice_no:=v_series.prefix||lpad(v_series.next_number::text,v_series.padding,'0');
    update public.invoice_series set next_number=next_number+1 where id=v_series.id;
  else
    v_invoice_no:=trim(coalesce(p_invoice_no,''));
  end if;
  if v_invoice_no is null or length(v_invoice_no)=0 then raise exception 'Invoice number or valid invoice series is required'; end if;
  if p_place_of_supply_state_code is null or length(trim(p_place_of_supply_state_code))<>2 then raise exception 'Select a valid place-of-supply state code'; end if;
  select * into v_org from public.organizations where id=v_order.organization_id;
  select * into v_customer from public.customers where id=v_order.customer_id and organization_id=v_order.organization_id;
  v_supplier_state:=coalesce(v_org.state_code,'');
  if length(v_supplier_state)<>2 then raise exception 'Supplier GST state code is missing. Complete company GST configuration first.'; end if;
  if exists(select 1 from public.invoices where organization_id=v_order.organization_id and invoice_no=v_invoice_no) then raise exception 'Invoice number already exists'; end if;

  v_fy_start:=case when extract(month from p_invoice_date)>=4 then extract(year from p_invoice_date)::integer else extract(year from p_invoice_date)::integer-1 end;
  select min(tax_mode) into v_invoice_tax_mode from public.order_lines where order_id=p_order_id;
  if exists(select 1 from public.order_lines where order_id=p_order_id and tax_mode<>v_invoice_tax_mode) then raise exception 'An invoice cannot mix inclusive and exclusive price modes'; end if;
  insert into public.invoices(organization_id,invoice_no,financial_year,series_id,order_id,customer_id,invoice_date,due_date,place_of_supply,supplier_gstin,customer_gstin,supplier_state_code,place_of_supply_state_code,tax_mode,status,posted_at,posted_by,created_by)
  values(v_order.organization_id,v_invoice_no,v_fy_start::text||'-'||right((v_fy_start+1)::text,2),p_series_id,v_order.id,v_order.customer_id,p_invoice_date,p_due_date,p_place_of_supply,v_org.gstin,v_customer.gstin,v_supplier_state,p_place_of_supply_state_code,v_invoice_tax_mode,'Posted',now(),auth.uid(),auth.uid())
  returning id into v_invoice_id;

  for v_line in select ol.*,ol.mrp_snapshot as mrp,p.gst_rate as product_gst_rate from public.order_lines ol join public.products p on p.id=ol.product_id
    where ol.order_id=p_order_id order by ol.created_at loop
    v_discount:=round(v_line.unit_rate*v_line.quantity*v_line.discount_percent/100,2);
    v_gross:=round(v_line.unit_rate*v_line.quantity-v_discount,2);
    if v_line.tax_mode='Inclusive' then
      v_taxable:=round(v_gross/(1+v_line.gst_rate/100),2);
      v_tax:=v_gross-v_taxable;
    else
      v_taxable:=v_gross;
      v_tax:=round(v_taxable*v_line.gst_rate/100,2);
    end if;
    if v_supplier_state=p_place_of_supply_state_code then
      v_cgst:=round(v_tax/2,2); v_sgst:=v_tax-v_cgst; v_igst:=0;
    else
      v_cgst:=0; v_sgst:=0; v_igst:=v_tax;
    end if;
    insert into public.invoice_lines(organization_id,invoice_id,product_id,sku_snapshot,product_name_snapshot,hsn_snapshot,quantity,free_quantity,mrp_snapshot,base_rate,applied_rate,discount_percent,discount_amount,taxable_value,gst_rate,cgst_amount,sgst_amount,igst_amount,line_total,tax_mode)
    values(v_order.organization_id,v_invoice_id,v_line.product_id,v_line.sku_snapshot,v_line.product_name_snapshot,v_line.hsn_snapshot,v_line.quantity,v_line.free_quantity,coalesce(v_line.mrp,0),v_line.unit_rate,v_line.unit_rate*(1-v_line.discount_percent/100),v_line.discount_percent,v_discount,v_taxable,v_line.gst_rate,v_cgst,v_sgst,v_igst,v_taxable+v_tax,v_line.tax_mode);
    v_total_taxable:=v_total_taxable+v_taxable; v_total_cgst:=v_total_cgst+v_cgst; v_total_sgst:=v_total_sgst+v_sgst; v_total_igst:=v_total_igst+v_igst; v_total_discount:=v_total_discount+v_discount; v_grand:=v_grand+v_taxable+v_tax;
    -- Posting the invoice represents dispatch from the warehouse in this initial workflow.
    select * into v_balance from public.inventory_balances where organization_id=v_order.organization_id and product_id=v_line.product_id for update;
    if not found then raise exception 'Inventory balance missing for product %',v_line.product_id; end if;
    if v_balance.reserved_qty<(v_line.quantity+v_line.free_quantity) or v_balance.available_qty<(v_line.quantity+v_line.free_quantity) then raise exception 'Reserved or available stock mismatch for product %',v_line.product_id; end if;
    update public.inventory_balances set available_qty=available_qty-(v_line.quantity+v_line.free_quantity),reserved_qty=reserved_qty-(v_line.quantity+v_line.free_quantity),updated_at=now() where id=v_balance.id;
    insert into public.inventory_movements(organization_id,product_id,warehouse_id,movement_type,quantity,reference_type,reference_id,remarks,performed_by)
    values(v_order.organization_id,v_line.product_id,v_balance.warehouse_id,'SALE_DISPATCH',-(v_line.quantity+v_line.free_quantity),'invoice',v_invoice_id,'Stock issued against posted invoice including free quantity',auth.uid());
  end loop;

  update public.invoices set taxable_value=v_total_taxable,cgst_amount=v_total_cgst,sgst_amount=v_total_sgst,igst_amount=v_total_igst,discount_total=v_total_discount,grand_total=round(v_grand,2) where id=v_invoice_id;
  insert into public.customer_ledger_entries(organization_id,customer_id,entry_date,entry_type,reference_type,reference_id,debit,narration,created_by)
  values(v_order.organization_id,v_order.customer_id,p_invoice_date,'INVOICE','invoice',v_invoice_id,round(v_grand,2),'GST invoice posted',auth.uid());
  update public.orders set status='Billed' where id=p_order_id;

  -- Create salesman delivery task and lines at posting time.
  insert into public.deliveries(organization_id,delivery_no,invoice_id,salesman_id,delivery_date,status,created_by)
  values(v_order.organization_id,'DLV-'||replace(v_invoice_id::text,'-',''),v_invoice_id,v_order.salesman_id,coalesce(v_order.requested_delivery_date,p_invoice_date),'Assigned',auth.uid());
  insert into public.delivery_lines(organization_id,delivery_id,invoice_line_id,ordered_qty)
  select v_order.organization_id,d.id,il.id,il.quantity+il.free_quantity from public.deliveries d join public.invoice_lines il on il.invoice_id=v_invoice_id
  where d.invoice_id=v_invoice_id;

  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_order.organization_id,auth.uid(),'POST_GST_INVOICE','invoices',v_invoice_id::text,jsonb_build_object('invoice_no',v_invoice_no,'grand_total',round(v_grand,2)));
  return v_invoice_id;
end; $$;

create or replace function public.verify_payment_receipt(p_receipt_id uuid,p_allocations jsonb default '[]'::jsonb)
returns void language plpgsql security definer set search_path=public,auth as $$
declare
  v_receipt public.payment_receipts%rowtype;
  v_alloc jsonb;
  v_amount numeric(14,2);
  v_due numeric(14,2);
  v_invoice public.invoices%rowtype;
begin
  select * into v_receipt from public.payment_receipts where id=p_receipt_id for update;
  if not found then raise exception 'Payment receipt not found'; end if;
  if not public.has_org_permission(v_receipt.organization_id,'payments.verify') then raise exception 'Not authorized to verify payments'; end if;
  if v_receipt.status not in ('Submitted','Pending Verification') then raise exception 'Only unverified receipts can be verified'; end if;
  update public.payment_receipts set status='Verified',verified_by=auth.uid(),verified_at=now() where id=p_receipt_id;

  insert into public.customer_ledger_entries(organization_id,customer_id,entry_date,entry_type,reference_type,reference_id,credit,narration,created_by)
  values(v_receipt.organization_id,v_receipt.customer_id,v_receipt.received_date,'PAYMENT','receipt',v_receipt.id,v_receipt.amount,'Verified customer payment receipt',auth.uid());

  if jsonb_typeof(p_allocations)<>'array' then raise exception 'Allocations must be an array'; end if;
  if jsonb_array_length(p_allocations)=0 and v_receipt.invoice_id is not null then
    p_allocations:=jsonb_build_array(jsonb_build_object('invoice_id',v_receipt.invoice_id,'amount',v_receipt.amount));
  end if;
  if jsonb_array_length(p_allocations)>0 and not public.has_org_permission(v_receipt.organization_id,'payments.allocate') then raise exception 'Not authorized to allocate receipts'; end if;
  for v_alloc in select value from jsonb_array_elements(p_allocations) loop
    v_amount:=coalesce((v_alloc->>'amount')::numeric,0);
    if v_amount<=0 then raise exception 'Allocated amount must be greater than zero'; end if;
    select * into v_invoice from public.invoices where id=(v_alloc->>'invoice_id')::uuid and organization_id=v_receipt.organization_id and customer_id=v_receipt.customer_id and status='Posted' for update;
    if not found then raise exception 'Allocated invoice must be posted and belong to the same customer'; end if;
    select greatest(i.grand_total-coalesce(sum(pa.allocated_amount),0),0) into v_due from public.invoices i left join public.payment_allocations pa on pa.invoice_id=i.id and pa.organization_id=i.organization_id
      where i.id=v_invoice.id group by i.id;
    if v_amount>v_due then raise exception 'Allocation exceeds the invoice outstanding'; end if;
    insert into public.payment_allocations(organization_id,payment_receipt_id,invoice_id,allocated_amount,allocated_by)
    values(v_receipt.organization_id,v_receipt.id,v_invoice.id,v_amount,auth.uid());
  end loop;
  if coalesce((select sum(allocated_amount) from public.payment_allocations where payment_receipt_id=p_receipt_id),0)>v_receipt.amount then
    raise exception 'Total allocated amount cannot exceed the receipt amount';
  end if;
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_receipt.organization_id,auth.uid(),'VERIFY_PAYMENT','payment_receipts',v_receipt.id::text,jsonb_build_object('amount',v_receipt.amount,'allocations',p_allocations));
end; $$;

-- SECURITY DEFINER RPCs are callable by authenticated users; the functions themselves
-- re-check the current user's permissions and organization membership.
revoke all on function public.submit_sales_order(uuid,text,uuid,uuid,date,text,jsonb) from public;
grant execute on function public.submit_sales_order(uuid,text,uuid,uuid,date,text,jsonb) to authenticated;
revoke all on function public.approve_sales_order(uuid,text,text) from public;
grant execute on function public.approve_sales_order(uuid,text,text) to authenticated;
revoke all on function public.post_gst_invoice_from_order(uuid,text,date,date,text,text,uuid) from public;
grant execute on function public.post_gst_invoice_from_order(uuid,text,date,date,text,text,uuid) to authenticated;
revoke all on function public.verify_payment_receipt(uuid,jsonb) from public;
grant execute on function public.verify_payment_receipt(uuid,jsonb) to authenticated;

-- Global feature catalogue can be read by authenticated users only. All other
-- operations continue through company-scoped RLS and permission checks.


-- Explicit policies for route-to-market relationship tables.
create policy beat_outlets_scope_select on public.beat_outlets for select to authenticated
  using (public.has_org_permission(organization_id,'outlets.view') and public.has_beat_scope(organization_id,beat_id,'view') and public.has_outlet_scope(organization_id,outlet_id,'view'));
create policy beat_outlets_scope_insert on public.beat_outlets for insert to authenticated
  with check (public.has_org_permission(organization_id,'outlets.manage') and public.has_beat_scope(organization_id,beat_id,'transact') and public.has_outlet_scope(organization_id,outlet_id,'transact'));
create policy beat_outlets_scope_update on public.beat_outlets for update to authenticated
  using (public.has_org_permission(organization_id,'outlets.manage') and public.has_beat_scope(organization_id,beat_id,'transact') and public.has_outlet_scope(organization_id,outlet_id,'transact'))
  with check (public.has_org_permission(organization_id,'outlets.manage') and public.has_beat_scope(organization_id,beat_id,'transact') and public.has_outlet_scope(organization_id,outlet_id,'transact'));
create policy beat_outlets_scope_delete on public.beat_outlets for delete to authenticated
  using (public.has_org_permission(organization_id,'outlets.manage') and public.has_beat_scope(organization_id,beat_id,'transact') and public.has_outlet_scope(organization_id,outlet_id,'transact'));

create policy user_groups_view_permission on public.user_groups for select to authenticated
  using (public.has_org_permission(organization_id,'groups.view') or public.has_org_permission(organization_id,'groups.manage'));
create policy user_group_members_view_permission on public.user_group_members for select to authenticated
  using (public.has_org_permission(organization_id,'groups.view') or public.has_org_permission(organization_id,'groups.manage'));
create policy user_group_members_manage_permission on public.user_group_members for all to authenticated
  using (public.has_org_permission(organization_id,'groups.manage'))
  with check (public.has_org_permission(organization_id,'groups.manage'));

-- Financial records are mutated only through security-definer workflow functions.
-- Direct browser writes would otherwise allow a user to mark a receipt verified or
-- alter a posted invoice without the matching ledger/stock transaction.
create policy no_direct_order_header_insert on public.orders as restrictive for insert to authenticated with check (false);
create policy no_direct_order_header_update on public.orders as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_order_header_delete on public.orders as restrictive for delete to authenticated using (false);
create policy no_direct_order_line_insert on public.order_lines as restrictive for insert to authenticated with check (false);
create policy no_direct_order_line_update on public.order_lines as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_order_line_delete on public.order_lines as restrictive for delete to authenticated using (false);
create policy no_direct_invoice_insert on public.invoices as restrictive for insert to authenticated with check (false);
create policy no_direct_invoice_update on public.invoices as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_invoice_delete on public.invoices as restrictive for delete to authenticated using (false);
create policy no_direct_invoice_line_insert on public.invoice_lines as restrictive for insert to authenticated with check (false);
create policy no_direct_invoice_line_update on public.invoice_lines as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_invoice_line_delete on public.invoice_lines as restrictive for delete to authenticated using (false);
create policy no_direct_receipt_updates on public.payment_receipts as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_payment_allocation_insert on public.payment_allocations as restrictive for insert to authenticated with check (false);
create policy no_direct_payment_allocation_update on public.payment_allocations as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_payment_allocation_delete on public.payment_allocations as restrictive for delete to authenticated using (false);
create policy no_direct_ledger_insert on public.customer_ledger_entries as restrictive for insert to authenticated with check (false);
create policy no_direct_ledger_update on public.customer_ledger_entries as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_ledger_delete on public.customer_ledger_entries as restrictive for delete to authenticated using (false);

-- ---------- Delivery confirmation and outlet visit events ----------
create or replace function public.confirm_delivery(
  p_delivery_id uuid,
  p_lines jsonb,
  p_delivered_lat numeric default null,
  p_delivered_lng numeric default null,
  p_recipient_name text default null,
  p_remarks text default null
) returns void language plpgsql security definer set search_path=public,auth as $$
declare
  v_delivery public.deliveries%rowtype;
  v_line jsonb;
  v_delivery_line public.delivery_lines%rowtype;
  v_invoice_line public.invoice_lines%rowtype;
  v_balance public.inventory_balances%rowtype;
  v_delivered numeric(14,3);
  v_returned numeric(14,3);
  v_delivered_total numeric(14,3):=0;
  v_returned_total numeric(14,3):=0;
  v_ordered_total numeric(14,3):=0;
  v_status text;
begin
  select * into v_delivery from public.deliveries where id=p_delivery_id for update;
  if not found then raise exception 'Delivery task not found'; end if;
  if not public.has_org_permission(v_delivery.organization_id,'delivery.confirm') then raise exception 'Not authorized to confirm delivery'; end if;
  if not public.has_delivery_scope(v_delivery.organization_id,p_delivery_id,'transact') then raise exception 'Delivery is outside your assigned scope'; end if;
  if v_delivery.status not in ('Assigned','Out for Delivery') then raise exception 'This delivery has already been closed'; end if;
  if jsonb_typeof(p_lines)<>'array' then raise exception 'Delivery line quantities are required'; end if;

  for v_line in select value from jsonb_array_elements(p_lines) loop
    select * into v_delivery_line from public.delivery_lines where id=(v_line->>'delivery_line_id')::uuid and delivery_id=p_delivery_id for update;
    if not found then raise exception 'Delivery line does not belong to this delivery'; end if;
    v_delivered:=coalesce((v_line->>'delivered_qty')::numeric,0);
    v_returned:=coalesce((v_line->>'returned_qty')::numeric,0);
    if v_delivered<0 or v_returned<0 or v_delivered+v_returned>v_delivery_line.ordered_qty then
      raise exception 'Delivered and returned quantities exceed the dispatched quantity';
    end if;
    update public.delivery_lines set delivered_qty=v_delivered,returned_qty=v_returned,shortage_reason=nullif(v_line->>'shortage_reason','') where id=v_delivery_line.id;
    v_delivered_total:=v_delivered_total+v_delivered;
    v_returned_total:=v_returned_total+v_returned;
    v_ordered_total:=v_ordered_total+v_delivery_line.ordered_qty;

    if v_returned>0 then
      select * into v_invoice_line from public.invoice_lines where id=v_delivery_line.invoice_line_id;
      select * into v_balance from public.inventory_balances where organization_id=v_delivery.organization_id and product_id=v_invoice_line.product_id for update;
      if not found then raise exception 'Inventory balance missing for returned item'; end if;
      update public.inventory_balances set available_qty=available_qty+v_returned,updated_at=now() where id=v_balance.id;
      insert into public.inventory_movements(organization_id,product_id,warehouse_id,movement_type,quantity,reference_type,reference_id,remarks,performed_by)
      values(v_delivery.organization_id,v_invoice_line.product_id,v_balance.warehouse_id,'DELIVERY_RETURN',v_returned,'delivery',v_delivery.id,'Returned/undelivered goods received back into stock',auth.uid());
    end if;
  end loop;

  if v_delivered_total=v_ordered_total and v_ordered_total>0 and v_returned_total=0 then v_status:='Delivered';
  elsif v_delivered_total=0 and v_returned_total=v_ordered_total then v_status:='Failed';
  else v_status:='Partially Delivered'; end if;

  update public.deliveries set status=v_status,delivered_at=now(),delivered_lat=p_delivered_lat,delivered_lng=p_delivered_lng,
    recipient_name=p_recipient_name,remarks=p_remarks where id=p_delivery_id;
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_delivery.organization_id,auth.uid(),'CONFIRM_DELIVERY','deliveries',p_delivery_id::text,
    jsonb_build_object('status',v_status,'delivered_qty',v_delivered_total,'returned_qty',v_returned_total,'remarks',p_remarks));
end; $$;

create or replace function public.checkin_outlet_visit(
  p_organization_id uuid,
  p_outlet_id uuid,
  p_visit_plan_id uuid default null,
  p_lat numeric default null,
  p_lng numeric default null
) returns uuid language plpgsql security definer set search_path=public,auth as $$
declare v_visit_id uuid;
begin
  if not public.has_org_permission(p_organization_id,'visits.checkin') then raise exception 'Not authorized to check in'; end if;
  if not public.has_outlet_scope(p_organization_id,p_outlet_id,'transact') then raise exception 'Outlet is outside your assigned route/beat scope'; end if;
  if exists(select 1 from public.visit_logs where organization_id=p_organization_id and outlet_id=p_outlet_id and salesman_id=auth.uid() and visit_date=current_date and check_in_at is not null and check_out_at is null) then
    raise exception 'You already have an open visit for this outlet';
  end if;
  insert into public.visit_logs(organization_id,visit_plan_id,outlet_id,salesman_id,visit_date,check_in_at,check_in_lat,check_in_lng,status)
  values(p_organization_id,p_visit_plan_id,p_outlet_id,auth.uid(),current_date,now(),p_lat,p_lng,'In Progress') returning id into v_visit_id;
  return v_visit_id;
end; $$;

create or replace function public.checkout_outlet_visit(
  p_visit_id uuid,
  p_outcome text,
  p_remarks text default null,
  p_lat numeric default null,
  p_lng numeric default null
) returns void language plpgsql security definer set search_path=public,auth as $$
declare v_visit public.visit_logs%rowtype;
begin
  select * into v_visit from public.visit_logs where id=p_visit_id for update;
  if not found then raise exception 'Visit record not found'; end if;
  if v_visit.salesman_id<>auth.uid() and not public.has_org_permission(v_visit.organization_id,'visits.checkout') then raise exception 'Not authorized to close this visit'; end if;
  if not public.has_org_permission(v_visit.organization_id,'visits.checkout') then raise exception 'Visit checkout permission is required'; end if;
  if v_visit.check_in_at is null or v_visit.check_out_at is not null then raise exception 'Visit is not currently open'; end if;
  update public.visit_logs set check_out_at=now(),check_out_lat=p_lat,check_out_lng=p_lng,outcome=p_outcome,remarks=p_remarks,status='Completed' where id=p_visit_id;
end; $$;

-- Direct delivery writes are disabled so the stock-return transaction cannot be bypassed.
create policy no_direct_delivery_insert on public.deliveries as restrictive for insert to authenticated with check (false);
create policy no_direct_delivery_update on public.deliveries as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_delivery_delete on public.deliveries as restrictive for delete to authenticated using (false);
create policy no_direct_delivery_line_insert on public.delivery_lines as restrictive for insert to authenticated with check (false);
create policy no_direct_delivery_line_update on public.delivery_lines as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_delivery_line_delete on public.delivery_lines as restrictive for delete to authenticated using (false);
create policy payment_receipt_submit_only on public.payment_receipts as restrictive for insert to authenticated
  with check (submitted_by=auth.uid() and status in ('Submitted','Pending Verification'));

revoke all on function public.confirm_delivery(uuid,jsonb,numeric,numeric,text,text) from public;
grant execute on function public.confirm_delivery(uuid,jsonb,numeric,numeric,text,text) to authenticated;
revoke all on function public.checkin_outlet_visit(uuid,uuid,uuid,numeric,numeric) from public;
grant execute on function public.checkin_outlet_visit(uuid,uuid,uuid,numeric,numeric) to authenticated;
revoke all on function public.checkout_outlet_visit(uuid,text,text,numeric,numeric) from public;
grant execute on function public.checkout_outlet_visit(uuid,text,text,numeric,numeric) to authenticated;


-- END 20261215000200_scopes_workflows.sql


-- ======================================================================
-- BEGIN 20261215000300_scope_assignments_and_finance_guards.sql
-- ======================================================================

-- FMCG DMS migration 0003
-- Effective-dated route/beat/outlet scopes, safer membership permissions and indexes.
-- Apply only after 0001_initial_schema.sql and 0002_scopes_workflows.sql.

alter table public.user_data_scopes
  add column if not exists effective_from date not null default current_date,
  add column if not exists effective_to date,
  add column if not exists assignment_id uuid references public.salesman_assignments(id) on delete cascade;

create index if not exists idx_user_data_scopes_active
  on public.user_data_scopes(organization_id,user_id,scope_type,scope_id,effective_from,effective_to);
create unique index if not exists uq_user_data_scope_assignment
  on public.user_data_scopes(assignment_id,scope_type,scope_id)
  where assignment_id is not null;
create index if not exists idx_salesman_assignment_scope
  on public.salesman_assignments(organization_id,user_id,effective_from,effective_to);
create index if not exists idx_beat_outlets_day_sequence
  on public.beat_outlets(organization_id,beat_id,visit_day,visit_sequence,effective_from,effective_to);
create index if not exists idx_visit_logs_salesman_date
  on public.visit_logs(organization_id,salesman_id,visit_date desc);
create index if not exists idx_customer_ledger_customer_date
  on public.customer_ledger_entries(organization_id,customer_id,entry_date desc);
create index if not exists idx_invoice_customer_date
  on public.invoices(organization_id,customer_id,invoice_date desc);
create index if not exists idx_delivery_salesman_status
  on public.deliveries(organization_id,salesman_id,status,delivery_date);

-- Evaluate currently effective membership and group memberships on every request.
create or replace function public.has_org_access(p_organization_id uuid)
returns boolean language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or exists(
    select 1 from public.organization_memberships m
    join public.profiles p on p.user_id=m.user_id and p.is_active=true
    join public.organizations o on o.id=m.organization_id and o.status='Active'
    where m.organization_id=p_organization_id and m.user_id=auth.uid() and m.is_active=true
      and m.effective_from<=current_date and (m.effective_to is null or m.effective_to>=current_date)
  );
$$;

create or replace function public.has_org_permission(p_organization_id uuid,p_permission_code text)
returns boolean language plpgsql stable security definer set search_path=public,auth as $$
declare v_allowed boolean;
begin
  if public.is_global_super_admin() then return true; end if;
  if not public.has_org_access(p_organization_id) then return false; end if;
  if exists(
    select 1 from public.user_permissions up join public.features f on f.id=up.feature_id
    where up.organization_id=p_organization_id and up.user_id=auth.uid() and f.permission_code=p_permission_code
      and up.decision='deny' and up.effective_from<=now() and (up.effective_to is null or up.effective_to>now())
  ) then return false; end if;
  select (
    exists(
      select 1 from public.organization_memberships m
      join public.roles r on r.id=m.role_id and r.status='Active'
      join public.role_permissions rp on rp.role_id=m.role_id and rp.organization_id=m.organization_id and rp.granted=true
      join public.features f on f.id=rp.feature_id
      where m.organization_id=p_organization_id and m.user_id=auth.uid() and m.is_active=true
        and m.effective_from<=current_date and (m.effective_to is null or m.effective_to>=current_date)
        and f.permission_code=p_permission_code
    )
    or exists(
      select 1 from public.user_group_members gm
      join public.user_groups ug on ug.id=gm.group_id and ug.status='Active'
      join public.group_permissions gp on gp.group_id=gm.group_id and gp.organization_id=gm.organization_id and gp.granted=true
      join public.features f on f.id=gp.feature_id
      where gm.organization_id=p_organization_id and gm.user_id=auth.uid()
        and gm.effective_from<=current_date and (gm.effective_to is null or gm.effective_to>=current_date)
        and f.permission_code=p_permission_code
    )
    or exists(
      select 1 from public.user_permissions up join public.features f on f.id=up.feature_id
      where up.organization_id=p_organization_id and up.user_id=auth.uid() and f.permission_code=p_permission_code
        and up.decision='grant' and up.effective_from<=now() and (up.effective_to is null or up.effective_to>now())
    )
  ) into v_allowed;
  return coalesce(v_allowed,false);
end; $$;

create or replace function public.has_data_scope(
  p_organization_id uuid,
  p_scope_type text,
  p_scope_id uuid,
  p_access text default 'view'
) returns boolean
language sql stable security definer set search_path=public,auth as $$
  select public.is_global_super_admin() or exists (
    select 1 from public.user_data_scopes s
    where s.organization_id=p_organization_id and s.user_id=auth.uid()
      and s.effective_from<=current_date and (s.effective_to is null or s.effective_to>=current_date)
      and (s.scope_type='all' and s.scope_id is null
        or s.scope_type=p_scope_type and s.scope_id=p_scope_id)
      and case when p_access='transact' then s.can_transact else s.can_view end
  );
$$;

-- Replace the first-pass exact-ID policies with hierarchy-aware route-to-market scopes.
drop policy if exists scope_select on public.territories;
drop policy if exists scope_insert on public.territories;
drop policy if exists scope_update on public.territories;
drop policy if exists scope_delete on public.territories;
drop policy if exists scope_select on public.routes;
drop policy if exists scope_insert on public.routes;
drop policy if exists scope_update on public.routes;
drop policy if exists scope_delete on public.routes;
drop policy if exists scope_select on public.beats;
drop policy if exists scope_insert on public.beats;
drop policy if exists scope_update on public.beats;
drop policy if exists scope_delete on public.beats;
drop policy if exists scope_select on public.outlets;
drop policy if exists scope_insert on public.outlets;
drop policy if exists scope_update on public.outlets;
drop policy if exists scope_delete on public.outlets;

create policy scope_select on public.territories as restrictive for select to authenticated
  using (public.has_data_scope(organization_id,'territory',id,'view'));
create policy scope_insert on public.territories as restrictive for insert to authenticated
  with check (public.has_data_scope(organization_id,'territory',id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));
create policy scope_update on public.territories as restrictive for update to authenticated
  using (public.has_data_scope(organization_id,'territory',id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'))
  with check (public.has_data_scope(organization_id,'territory',id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));
create policy scope_delete on public.territories as restrictive for delete to authenticated
  using (public.has_data_scope(organization_id,'territory',id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));

create policy scope_select on public.routes as restrictive for select to authenticated
  using (public.has_route_scope(organization_id,id,'view'));
create policy scope_insert on public.routes as restrictive for insert to authenticated
  with check (public.has_data_scope(organization_id,'all',null,'transact') or (territory_id is not null and public.has_territory_scope(organization_id,territory_id,'transact')));
create policy scope_update on public.routes as restrictive for update to authenticated
  using (public.has_route_scope(organization_id,id,'transact'))
  with check (public.has_route_scope(organization_id,id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));
create policy scope_delete on public.routes as restrictive for delete to authenticated
  using (public.has_route_scope(organization_id,id,'transact'));

create policy scope_select on public.beats as restrictive for select to authenticated
  using (public.has_beat_scope(organization_id,id,'view'));
create policy scope_insert on public.beats as restrictive for insert to authenticated
  with check (public.has_data_scope(organization_id,'all',null,'transact') or public.has_route_scope(organization_id,route_id,'transact'));
create policy scope_update on public.beats as restrictive for update to authenticated
  using (public.has_beat_scope(organization_id,id,'transact'))
  with check (public.has_beat_scope(organization_id,id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));
create policy scope_delete on public.beats as restrictive for delete to authenticated
  using (public.has_beat_scope(organization_id,id,'transact'));

create policy scope_select on public.outlets as restrictive for select to authenticated
  using (public.has_outlet_scope(organization_id,id,'view'));
create policy scope_insert on public.outlets as restrictive for insert to authenticated
  with check (public.has_data_scope(organization_id,'all',null,'transact') or (customer_id is not null and public.has_customer_scope(organization_id,customer_id,'transact')));
create policy scope_update on public.outlets as restrictive for update to authenticated
  using (public.has_outlet_scope(organization_id,id,'transact'))
  with check (public.has_outlet_scope(organization_id,id,'transact') or public.has_data_scope(organization_id,'all',null,'transact'));
create policy scope_delete on public.outlets as restrictive for delete to authenticated
  using (public.has_outlet_scope(organization_id,id,'transact'));

-- A Salesman assignment grants only the specified hierarchy scopes for the effective period.
-- The application writes one data-scope row per non-null territory, route and beat.
-- Salesmen have no automatic company-wide scope.

-- Full delivery must be classified as Delivered before the partial-return branch.
-- (The function definition in migration 0002 is already ordered correctly in this release.)

-- Invoice series are advanced atomically inside post_gst_invoice_from_order.
-- The returned invoice UUID can be read from the invoices table for the displayed invoice number.



-- Protect the outlet-level rows copied into a PJP. A company-wide visits.view
-- grant alone must not expose every salesman's outlet itinerary.
drop policy if exists visit_plan_outlet_scope_select on public.visit_plan_outlets;
drop policy if exists visit_plan_outlet_scope_write on public.visit_plan_outlets;
create policy visit_plan_outlet_scope_select on public.visit_plan_outlets as restrictive
  for select to authenticated using (
    public.has_outlet_scope(organization_id,outlet_id,'view')
    and exists (
      select 1 from public.visit_plans vp
      where vp.id=visit_plan_id and vp.organization_id=organization_id
        and (vp.salesman_id=auth.uid()
          or (vp.beat_id is not null and public.has_beat_scope(vp.organization_id,vp.beat_id,'view'))
          or (vp.route_id is not null and public.has_route_scope(vp.organization_id,vp.route_id,'view'))
          or public.has_data_scope(vp.organization_id,'all',null,'view'))
    )
  );
create policy visit_plan_outlet_scope_write on public.visit_plan_outlets as restrictive
  for all to authenticated using (
    public.has_org_permission(organization_id,'visits.plan')
    and public.has_outlet_scope(organization_id,outlet_id,'transact')
    and exists (
      select 1 from public.visit_plans vp
      where vp.id=visit_plan_id and vp.organization_id=organization_id
        and ((vp.beat_id is not null and public.has_beat_scope(vp.organization_id,vp.beat_id,'transact'))
          or (vp.route_id is not null and public.has_route_scope(vp.organization_id,vp.route_id,'transact'))
          or public.has_data_scope(vp.organization_id,'all',null,'transact'))
    )
  ) with check (
    public.has_org_permission(organization_id,'visits.plan')
    and public.has_outlet_scope(organization_id,outlet_id,'transact')
    and exists (
      select 1 from public.visit_plans vp
      where vp.id=visit_plan_id and vp.organization_id=organization_id
        and ((vp.beat_id is not null and public.has_beat_scope(vp.organization_id,vp.beat_id,'transact'))
          or (vp.route_id is not null and public.has_route_scope(vp.organization_id,vp.route_id,'transact'))
          or public.has_data_scope(vp.organization_id,'all',null,'transact'))
    )
  );

-- Create a salesman assignment and all associated effective-dated scope rows
-- atomically. This avoids a half-created assignment if one scope insert fails.
create or replace function public.assign_salesman_scope(
  p_organization_id uuid,
  p_user_id uuid,
  p_territory_id uuid default null,
  p_route_id uuid default null,
  p_beat_id uuid default null,
  p_effective_from date default current_date,
  p_effective_to date default null,
  p_is_primary boolean default true
) returns uuid language plpgsql security definer set search_path=public,auth as $$
declare
  v_assignment_id uuid;
  v_role_code text;
  v_route_territory uuid;
  v_beat_route uuid;
  v_type text;
begin
  if not public.has_org_permission(p_organization_id,'users.manage') then
    raise exception 'Not authorized to assign salesman data scopes';
  end if;
  if p_effective_to is not null and p_effective_to<p_effective_from then
    raise exception 'Effective-to date cannot be earlier than effective-from date';
  end if;
  select r.code into v_role_code
    from public.organization_memberships m join public.roles r on r.id=m.role_id
    join public.profiles p on p.user_id=m.user_id and p.is_active=true
    where m.organization_id=p_organization_id and m.user_id=p_user_id
      and m.is_active=true and m.effective_from<=coalesce(p_effective_from,current_date)
      and (m.effective_to is null or m.effective_to>=coalesce(p_effective_from,current_date));
  if v_role_code is null then raise exception 'User does not have an active membership in this company'; end if;
  if v_role_code not in ('SALESMAN','ROUTE_SUPERVISOR') then raise exception 'Only a Salesman or Route Supervisor can receive a field route assignment'; end if;
  if p_beat_id is not null then
    select route_id into v_beat_route from public.beats
      where id=p_beat_id and organization_id=p_organization_id and status='Active';
    if not found then raise exception 'Beat is not active in this company'; end if;
    if p_route_id is not null and v_beat_route<>p_route_id then raise exception 'Selected beat does not belong to the selected route'; end if;
    p_route_id:=v_beat_route;
  end if;
  if p_route_id is not null then
    select territory_id into v_route_territory from public.routes
      where id=p_route_id and organization_id=p_organization_id and status='Active';
    if not found then raise exception 'Route is not active in this company'; end if;
    if p_territory_id is not null and v_route_territory is not null and p_territory_id<>v_route_territory then
      raise exception 'Selected route does not belong to the selected territory';
    end if;
    p_territory_id:=coalesce(p_territory_id,v_route_territory);
  end if;
  if p_territory_id is not null and not exists(
    select 1 from public.territories where id=p_territory_id and organization_id=p_organization_id and status='Active'
  ) then raise exception 'Territory is not active in this company'; end if;

  insert into public.salesman_assignments(organization_id,user_id,territory_id,route_id,beat_id,effective_from,effective_to,is_primary)
  values(p_organization_id,p_user_id,p_territory_id,p_route_id,p_beat_id,coalesce(p_effective_from,current_date),p_effective_to,coalesce(p_is_primary,true))
  returning id into v_assignment_id;

  for v_type,v_route_territory in
    select x.scope_type,x.scope_id from (values
      ('territory'::text,p_territory_id),('route'::text,p_route_id),('beat'::text,p_beat_id)
    ) as x(scope_type,scope_id) where x.scope_id is not null
  loop
    insert into public.user_data_scopes(organization_id,user_id,scope_type,scope_id,can_view,can_transact,effective_from,effective_to,assignment_id)
    values(p_organization_id,p_user_id,v_type,v_route_territory,true,true,coalesce(p_effective_from,current_date),p_effective_to,v_assignment_id);
  end loop;
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(p_organization_id,auth.uid(),'ASSIGN_SALESMAN_SCOPE','salesman_assignments',v_assignment_id::text,
    jsonb_build_object('user_id',p_user_id,'territory_id',p_territory_id,'route_id',p_route_id,'beat_id',p_beat_id,
      'effective_from',p_effective_from,'effective_to',p_effective_to));
  return v_assignment_id;
end; $$;
revoke all on function public.assign_salesman_scope(uuid,uuid,uuid,uuid,uuid,date,date,boolean) from public;
grant execute on function public.assign_salesman_scope(uuid,uuid,uuid,uuid,uuid,date,date,boolean) to authenticated;


-- END 20261215000300_scope_assignments_and_finance_guards.sql


-- ======================================================================
-- BEGIN 20261215000400_import_notes_and_stock_ops.sql
-- ======================================================================

-- FMCG DMS migration 0004: import staging, financial adjustment notes and controlled stock adjustment.
-- Safe to run after migrations 0001-0003.

insert into public.features(module_code,action_code,permission_code,label,is_sensitive) values
  ('imports','view','imports.view','View data import centre',false),
  ('imports','manage','imports.manage','Upload and validate migration files',true)
on conflict(permission_code) do nothing;

-- Extend the default Sub-admin template for any organizations already created.
insert into public.role_permissions(organization_id,role_id,feature_id,granted)
select r.organization_id,r.id,f.id,true
from public.roles r
join public.features f on f.permission_code in ('imports.view','imports.manage')
where r.code='SUB_ADMIN'
on conflict(role_id,feature_id) do update set granted=true;

create table if not exists public.import_batches (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  source_file text not null,
  source_type text not null default 'CSV',
  status text not null default 'Staged' check (status in ('Staged','Validating','Validated','Partially Validated','Imported','Rejected')),
  total_rows integer not null default 0,
  valid_rows integer not null default 0,
  error_rows integer not null default 0,
  imported_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  completed_at timestamptz
);

create table if not exists public.migration_staging_records (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  batch_id uuid not null references public.import_batches(id) on delete cascade,
  source_sheet text,
  source_row integer,
  entity_type text not null check (entity_type in ('product','regional_rate','customer','historical_invoice_line','stock_opening','other')),
  payload jsonb not null,
  validation_status text not null default 'Pending' check (validation_status in ('Pending','Valid','Error','Imported','Skipped')),
  validation_errors jsonb not null default '[]'::jsonb,
  target_record_id uuid,
  created_at timestamptz not null default now()
);

create index if not exists idx_import_batches_org_created on public.import_batches(organization_id,created_at desc);
create index if not exists idx_import_staging_batch_status on public.migration_staging_records(batch_id,validation_status);

alter table public.import_batches enable row level security;
alter table public.migration_staging_records enable row level security;
create policy import_batches_select on public.import_batches for select to authenticated
  using (public.has_org_permission(organization_id,'imports.view') or public.has_org_permission(organization_id,'imports.manage'));
create policy import_batches_insert on public.import_batches for insert to authenticated
  with check (public.has_org_permission(organization_id,'imports.manage') and imported_by=auth.uid());
create policy import_batches_update on public.import_batches for update to authenticated
  using (public.has_org_permission(organization_id,'imports.manage')) with check (public.has_org_permission(organization_id,'imports.manage'));
create policy import_records_select on public.migration_staging_records for select to authenticated
  using (public.has_org_permission(organization_id,'imports.view') or public.has_org_permission(organization_id,'imports.manage'));
create policy import_records_insert on public.migration_staging_records for insert to authenticated
  with check (public.has_org_permission(organization_id,'imports.manage'));
create policy import_records_update on public.migration_staging_records for update to authenticated
  using (public.has_org_permission(organization_id,'imports.manage')) with check (public.has_org_permission(organization_id,'imports.manage'));

-- Credit/debit notes use separate document records. Posting them to the ledger is restricted to RPCs.
create table if not exists public.credit_notes (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  note_no text not null,
  customer_id uuid not null references public.customers(id),
  invoice_id uuid references public.invoices(id),
  note_date date not null default current_date,
  reason text not null,
  taxable_value numeric(14,2) not null default 0,
  cgst_amount numeric(14,2) not null default 0,
  sgst_amount numeric(14,2) not null default 0,
  igst_amount numeric(14,2) not null default 0,
  grand_total numeric(14,2) not null default 0,
  status text not null default 'Draft' check (status in ('Draft','Posted','Cancelled')),
  created_by uuid references auth.users(id),
  posted_by uuid references auth.users(id),
  posted_at timestamptz,
  created_at timestamptz not null default now(),
  unique(organization_id,note_no)
);
create table if not exists public.debit_notes (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  note_no text not null,
  customer_id uuid not null references public.customers(id),
  invoice_id uuid references public.invoices(id),
  note_date date not null default current_date,
  reason text not null,
  taxable_value numeric(14,2) not null default 0,
  cgst_amount numeric(14,2) not null default 0,
  sgst_amount numeric(14,2) not null default 0,
  igst_amount numeric(14,2) not null default 0,
  grand_total numeric(14,2) not null default 0,
  status text not null default 'Draft' check (status in ('Draft','Posted','Cancelled')),
  created_by uuid references auth.users(id),
  posted_by uuid references auth.users(id),
  posted_at timestamptz,
  created_at timestamptz not null default now(),
  unique(organization_id,note_no)
);

alter table public.credit_notes enable row level security;
alter table public.debit_notes enable row level security;
create policy credit_notes_select on public.credit_notes for select to authenticated
  using (public.has_org_permission(organization_id,'billing.view'));
create policy credit_notes_insert on public.credit_notes for insert to authenticated
  with check (public.has_org_permission(organization_id,'billing.credit_note'));
create policy debit_notes_select on public.debit_notes for select to authenticated
  using (public.has_org_permission(organization_id,'billing.view'));
create policy debit_notes_insert on public.debit_notes for insert to authenticated
  with check (public.has_org_permission(organization_id,'billing.debit_note'));
create policy no_direct_credit_note_update on public.credit_notes as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_credit_note_delete on public.credit_notes as restrictive for delete to authenticated using (false);
create policy no_direct_debit_note_update on public.debit_notes as restrictive for update to authenticated using (false) with check (false);
create policy no_direct_debit_note_delete on public.debit_notes as restrictive for delete to authenticated using (false);

-- Controlled stock adjustment is a transaction: update balance, append movement, and audit.
create or replace function public.adjust_inventory_stock(
  p_organization_id uuid,
  p_product_id uuid,
  p_quantity numeric,
  p_movement_type text,
  p_remarks text default null,
  p_warehouse_id uuid default null
) returns void language plpgsql security definer set search_path=public,auth as $$
declare v_balance public.inventory_balances%rowtype;
begin
  if not public.has_org_permission(p_organization_id,'inventory.adjust') then
    raise exception 'Not authorized to adjust inventory';
  end if;
  if p_quantity=0 then raise exception 'Quantity cannot be zero'; end if;
  if p_movement_type not in ('OPENING','PURCHASE_IN','ADJUSTMENT_IN','ADJUSTMENT_OUT','DAMAGE','EXPIRY','RETURN_IN') then
    raise exception 'Unsupported manual stock movement type';
  end if;
  select * into v_balance from public.inventory_balances
    where organization_id=p_organization_id and product_id=p_product_id
      and warehouse_id is not distinct from p_warehouse_id for update;
  if not found then
    if p_quantity<0 then raise exception 'Cannot issue stock before an opening balance exists'; end if;
    insert into public.inventory_balances(organization_id,warehouse_id,product_id,opening_qty,available_qty,reserved_qty,reorder_level)
    values(p_organization_id,p_warehouse_id,p_product_id,case when p_movement_type='OPENING' then p_quantity else 0 end,p_quantity,0,0);
  else
    if v_balance.available_qty+p_quantity<v_balance.reserved_qty then raise exception 'Adjustment would reduce available stock below reserved stock'; end if;
    update public.inventory_balances set available_qty=available_qty+p_quantity,
      opening_qty=case when p_movement_type='OPENING' then opening_qty+p_quantity else opening_qty end,
      updated_at=now() where id=v_balance.id;
  end if;
  insert into public.inventory_movements(organization_id,product_id,warehouse_id,movement_type,quantity,reference_type,remarks,performed_by)
  values(p_organization_id,p_product_id,p_warehouse_id,p_movement_type,p_quantity,'manual_adjustment',p_remarks,auth.uid());
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(p_organization_id,auth.uid(),'INVENTORY_ADJUSTMENT','inventory_balances',p_product_id::text,
    jsonb_build_object('quantity',p_quantity,'movement_type',p_movement_type,'remarks',p_remarks));
end; $$;
revoke all on function public.adjust_inventory_stock(uuid,uuid,numeric,text,text,uuid) from public;
grant execute on function public.adjust_inventory_stock(uuid,uuid,numeric,text,text,uuid) to authenticated;


-- END 20261215000400_import_notes_and_stock_ops.sql


-- ======================================================================
-- BEGIN 20261215000500_pricing_finance_hardening.sql
-- ======================================================================

-- FMCG DMS migration 0005: effective pricing, approved discounts, and posted credit/debit notes.
-- Run after migrations 0001-0004. Financial documents are posted only through RPCs.

alter table public.order_lines
  add column if not exists discount_scheme_id uuid references public.discount_schemes(id),
  add column if not exists discount_scheme_code_snapshot text;

insert into public.features(module_code, action_code, permission_code, label, is_sensitive) values
  ('pricing','approve','pricing.approve','Approve price rates',true),
  ('pricing','override','pricing.override','Override approved price',true),
  ('discounts','approve','discounts.approve','Approve discount schemes',true),
  ('discounts','override','discounts.override','Override discount scheme',true),
  ('billing','credit_note','billing.credit_note','Create and post credit notes',true),
  ('billing','debit_note','billing.debit_note','Create and post debit notes',true),
  ('settings','manage','settings.manage','Manage company settings and invoice series',true)
on conflict(permission_code) do nothing;

-- Expand company Sub-admin defaults for companies that existed before this migration.
insert into public.role_permissions(organization_id, role_id, feature_id, granted)
select r.organization_id, r.id, f.id, true
from public.roles r
join public.features f on f.permission_code in (
  'pricing.approve','discounts.approve','billing.credit_note','billing.debit_note','settings.manage'
)
where r.code='SUB_ADMIN'
on conflict(role_id, feature_id) do update set granted=true;

-- Price/discount resolution is server-side. Salesman requests cannot supply a trusted rate.
create or replace function public.submit_sales_order(
  p_organization_id uuid,
  p_order_no text,
  p_customer_id uuid,
  p_outlet_id uuid,
  p_requested_delivery_date date,
  p_remarks text,
  p_lines jsonb
) returns uuid
language plpgsql security definer set search_path=public,auth as $$
declare
  v_order_id uuid;
  v_customer public.customers%rowtype;
  v_line jsonb;
  v_product public.products%rowtype;
  v_qty numeric(14,3);
  v_free numeric(14,3);
  v_rate numeric(14,4);
  v_discount numeric(7,4);
  v_manual_discount numeric(7,4);
  v_line_value numeric(14,2);
  v_line_tax numeric(14,2);
  v_grand_total numeric(14,2):=0;
  v_outstanding numeric(14,2):=0;
  v_subtotal numeric(14,2):=0;
  v_discount_total numeric(14,2):=0;
  v_tax numeric(14,2):=0;
  v_actor uuid:=auth.uid();
  v_scheme_id uuid;
  v_scheme_code text;
  v_scheme_type text;
  v_scheme_value numeric(14,4);
  v_scheme_free_qty numeric(14,3);
begin
  if not public.has_org_permission(p_organization_id,'orders.create') then raise exception 'Not authorized to create orders'; end if;
  if p_order_no is null or length(trim(p_order_no))=0 then raise exception 'Order number is required'; end if;
  if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)=0 then raise exception 'At least one order line is required'; end if;
  select * into v_customer from public.customers where id=p_customer_id and organization_id=p_organization_id and status='Active';
  if not found then raise exception 'Customer is not active in this company'; end if;
  if p_outlet_id is null and not public.has_data_scope(p_organization_id,'all',null,'transact') then raise exception 'Select an assigned outlet for this order'; end if;
  if p_outlet_id is not null and not exists(select 1 from public.outlets where id=p_outlet_id and organization_id=p_organization_id and customer_id=p_customer_id and status='Active') then
    raise exception 'Outlet must be active and belong to the selected customer';
  end if;
  if p_outlet_id is not null and not public.has_outlet_scope(p_organization_id,p_outlet_id,'transact') then raise exception 'Outlet is outside your assigned sales scope'; end if;

  insert into public.orders(organization_id,order_no,customer_id,outlet_id,salesman_id,order_date,requested_delivery_date,status,remarks,created_by)
  values(p_organization_id,trim(p_order_no),p_customer_id,p_outlet_id,v_actor,current_date,p_requested_delivery_date,'Submitted',p_remarks,v_actor)
  returning id into v_order_id;

  for v_line in select value from jsonb_array_elements(p_lines) loop
    select * into v_product from public.products where id=(v_line->>'product_id')::uuid and organization_id=p_organization_id and status='Active';
    if not found then raise exception 'A selected product is not active in this company'; end if;
    v_qty:=coalesce((v_line->>'quantity')::numeric,0);
    v_free:=coalesce((v_line->>'free_quantity')::numeric,0);
    if v_qty<=0 or v_free<0 then raise exception 'Order quantities are invalid'; end if;

    -- 1. Exact customer-product approved rate.
    select cpr.rate into v_rate from public.customer_product_rates cpr
      where cpr.organization_id=p_organization_id and cpr.customer_id=p_customer_id and cpr.product_id=v_product.id
        and cpr.approval_status='Approved' and cpr.effective_from<=current_date and (cpr.effective_to is null or cpr.effective_to>=current_date)
      order by cpr.effective_from desc limit 1;

    -- 2. Effective approved price list, preferring customer-specific and exact SKU rows.
    if v_rate is null then
      select coalesce(pli.rate,pl.rate) into v_rate
      from public.price_lists pl
      left join public.price_list_items pli on pli.price_list_id=pl.id and pli.organization_id=pl.organization_id
        and pli.product_id=v_product.id and pli.effective_from<=current_date and (pli.effective_to is null or pli.effective_to>=current_date)
      where pl.organization_id=p_organization_id and pl.status='Approved'
        and pl.effective_from<=current_date and (pl.effective_to is null or pl.effective_to>=current_date)
        and (pl.customer_id is null or pl.customer_id=p_customer_id)
        and (pl.product_id is null or pl.product_id=v_product.id)
        and (pli.product_id=v_product.id or pl.product_id=v_product.id)
        and coalesce(pli.rate,pl.rate) is not null
      order by (pl.customer_id=p_customer_id) desc, (pl.product_id=v_product.id) desc, pl.effective_from desc, pl.created_at desc
      limit 1;
    end if;
    if v_rate is null then v_rate:=v_product.base_rate; end if;
    if nullif(v_line->>'unit_rate','') is not null and (v_line->>'unit_rate')::numeric<>v_rate then
      if not public.has_org_permission(p_organization_id,'pricing.override') then raise exception 'Manual rate override is not permitted for this user'; end if;
      v_rate:=(v_line->>'unit_rate')::numeric;
    end if;

    -- 3. Pick the most specific active approved scheme/rule. One scheme is applied per line.
    v_scheme_id:=null; v_scheme_code:=null; v_scheme_type:=null; v_scheme_value:=0; v_scheme_free_qty:=0;
    select ds.id,ds.scheme_code,ds.discount_type,coalesce(dr.discount_value,ds.discount_value),coalesce(dr.free_qty,0)
      into v_scheme_id,v_scheme_code,v_scheme_type,v_scheme_value,v_scheme_free_qty
    from public.discount_schemes ds
    left join public.discount_rules dr on dr.scheme_id=ds.id and dr.organization_id=ds.organization_id
      and (dr.customer_id is null or dr.customer_id=p_customer_id)
      and (dr.product_id is null or dr.product_id=v_product.id)
      and (dr.category is null or dr.category=v_product.category)
      and v_qty>=coalesce(dr.min_qty,0)
    where ds.organization_id=p_organization_id and ds.status in ('Approved','Active')
      and ds.effective_from<=current_date and (ds.effective_to is null or ds.effective_to>=current_date)
      and (ds.customer_id is null or ds.customer_id=p_customer_id)
      and (ds.product_id is null or ds.product_id=v_product.id)
      and v_qty>=ds.min_qty
      and (dr.id is not null or ds.product_id=v_product.id or ds.customer_id=p_customer_id)
    order by coalesce(dr.priority,100), (ds.customer_id=p_customer_id) desc, (ds.product_id=v_product.id) desc, ds.effective_from desc
    limit 1;

    v_discount:=0;
    if v_scheme_id is not null then
      if v_scheme_type in ('Percentage','Slab') then v_discount:=least(100,greatest(0,v_scheme_value));
      elsif v_scheme_type='Fixed Amount' then v_discount:=case when v_rate>0 then least(100,greatest(0,(v_scheme_value/v_rate)*100)) else 0 end;
      elsif v_scheme_type='Free Quantity' then v_free:=greatest(v_free,v_scheme_free_qty,v_scheme_value); end if;
    end if;

    v_manual_discount:=coalesce((v_line->>'discount_percent')::numeric,0);
    if v_manual_discount<0 or v_manual_discount>100 then raise exception 'Discount percentage must be between 0 and 100'; end if;
    if v_manual_discount>0 then
      if not public.has_org_permission(p_organization_id,'discounts.override') then raise exception 'Manual discount override is not permitted; use an approved discount scheme'; end if;
      v_discount:=greatest(v_discount,v_manual_discount);
    end if;

    v_line_value:=round(v_rate*v_qty*(1-v_discount/100),2);
    v_subtotal:=v_subtotal+round(v_rate*v_qty,2);
    v_discount_total:=v_discount_total+round(v_rate*v_qty*v_discount/100,2);
    insert into public.order_lines(organization_id,order_id,product_id,sku_snapshot,product_name_snapshot,hsn_snapshot,gst_rate,quantity,free_quantity,unit_rate,discount_percent,tax_mode,line_total,mrp_snapshot,discount_scheme_id,discount_scheme_code_snapshot)
    values(p_organization_id,v_order_id,v_product.id,v_product.sku,v_product.name,v_product.hsn_code,v_product.gst_rate,v_qty,v_free,v_rate,v_discount,coalesce(nullif(v_line->>'tax_mode',''),'Exclusive'),v_line_value,v_product.mrp,v_scheme_id,v_scheme_code);
    if coalesce(nullif(v_line->>'tax_mode',''),'Exclusive')='Inclusive' then
      v_line_tax:=round(v_line_value-(v_line_value/(1+v_product.gst_rate/100)),2);
      v_grand_total:=v_grand_total+v_line_value;
    elsif coalesce(nullif(v_line->>'tax_mode',''),'Exclusive')='Exclusive' then
      v_line_tax:=round(v_line_value*v_product.gst_rate/100,2);
      v_grand_total:=v_grand_total+v_line_value+v_line_tax;
    else raise exception 'Invalid GST price mode'; end if;
    v_tax:=v_tax+v_line_tax;
  end loop;

  select c.opening_balance + coalesce(sum(le.debit-le.credit),0) into v_outstanding
    from public.customers c left join public.customer_ledger_entries le
      on le.organization_id=c.organization_id and le.customer_id=c.id
    where c.id=p_customer_id and c.organization_id=p_organization_id
    group by c.id,c.opening_balance;
  if coalesce(v_customer.credit_limit,0)>0 and coalesce(v_outstanding,0)+v_grand_total>v_customer.credit_limit
     and not public.has_org_permission(p_organization_id,'accounts.credit_override') then
    raise exception 'Customer credit limit exceeded. Available credit: %', greatest(v_customer.credit_limit-coalesce(v_outstanding,0),0);
  end if;
  update public.orders set subtotal=v_subtotal,discount_total=v_discount_total,estimated_tax=v_tax,grand_total=round(v_grand_total,2) where id=v_order_id;
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(p_organization_id,v_actor,'SUBMIT_ORDER','orders',v_order_id::text,jsonb_build_object('order_no',p_order_no,'lines',jsonb_array_length(p_lines)));
  return v_order_id;
end; $$;

-- Financial adjustments affect the customer ledger only when formally posted.
create or replace function public.post_credit_note(p_note_id uuid) returns void
language plpgsql security definer set search_path=public,auth as $$
declare v_note public.credit_notes%rowtype;
begin
  select * into v_note from public.credit_notes where id=p_note_id for update;
  if not found then raise exception 'Credit note not found'; end if;
  if not public.has_org_permission(v_note.organization_id,'billing.credit_note') then raise exception 'Not authorized to post credit note'; end if;
  if v_note.status<>'Draft' then raise exception 'Only draft credit notes can be posted'; end if;
  if v_note.grand_total<=0 then raise exception 'Credit note total must be greater than zero'; end if;
  if v_note.invoice_id is not null and not exists(select 1 from public.invoices where id=v_note.invoice_id and organization_id=v_note.organization_id and customer_id=v_note.customer_id and status='Posted') then raise exception 'Credit note invoice must be posted for the same customer'; end if;
  update public.credit_notes set status='Posted',posted_by=auth.uid(),posted_at=now() where id=p_note_id;
  insert into public.customer_ledger_entries(organization_id,customer_id,entry_date,entry_type,reference_type,reference_id,credit,narration,created_by)
  values(v_note.organization_id,v_note.customer_id,v_note.note_date,'CREDIT_NOTE','credit_note',v_note.id,v_note.grand_total,'Posted credit note '||v_note.note_no,auth.uid());
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_note.organization_id,auth.uid(),'POST_CREDIT_NOTE','credit_notes',p_note_id::text,jsonb_build_object('note_no',v_note.note_no,'grand_total',v_note.grand_total));
end; $$;

create or replace function public.post_debit_note(p_note_id uuid) returns void
language plpgsql security definer set search_path=public,auth as $$
declare v_note public.debit_notes%rowtype;
begin
  select * into v_note from public.debit_notes where id=p_note_id for update;
  if not found then raise exception 'Debit note not found'; end if;
  if not public.has_org_permission(v_note.organization_id,'billing.debit_note') then raise exception 'Not authorized to post debit note'; end if;
  if v_note.status<>'Draft' then raise exception 'Only draft debit notes can be posted'; end if;
  if v_note.grand_total<=0 then raise exception 'Debit note total must be greater than zero'; end if;
  if v_note.invoice_id is not null and not exists(select 1 from public.invoices where id=v_note.invoice_id and organization_id=v_note.organization_id and customer_id=v_note.customer_id and status='Posted') then raise exception 'Debit note invoice must be posted for the same customer'; end if;
  update public.debit_notes set status='Posted',posted_by=auth.uid(),posted_at=now() where id=p_note_id;
  insert into public.customer_ledger_entries(organization_id,customer_id,entry_date,entry_type,reference_type,reference_id,debit,narration,created_by)
  values(v_note.organization_id,v_note.customer_id,v_note.note_date,'DEBIT_NOTE','debit_note',v_note.id,v_note.grand_total,'Posted debit note '||v_note.note_no,auth.uid());
  insert into public.audit_log(organization_id,actor_user_id,action,entity,entity_id,after_data)
  values(v_note.organization_id,auth.uid(),'POST_DEBIT_NOTE','debit_notes',p_note_id::text,jsonb_build_object('note_no',v_note.note_no,'grand_total',v_note.grand_total));
end; $$;

revoke all on function public.post_credit_note(uuid) from public;
grant execute on function public.post_credit_note(uuid) to authenticated;
revoke all on function public.post_debit_note(uuid) from public;
grant execute on function public.post_debit_note(uuid) to authenticated;

create index if not exists idx_discount_rules_lookup on public.discount_rules(organization_id,scheme_id,priority);
create index if not exists idx_price_list_lookup on public.price_lists(organization_id,status,effective_from,effective_to);


-- END 20261215000500_pricing_finance_hardening.sql


-- ======================================================================
-- BEGIN 20261215000600_new_company_import_defaults.sql
-- ======================================================================

-- Ensure companies created after import feature registration receive the import permissions.
-- Existing companies are also reconciled safely.
insert into public.role_permissions(organization_id,role_id,feature_id,granted)
select r.organization_id,r.id,f.id,true
from public.roles r
join public.features f on f.permission_code in ('imports.view','imports.manage')
where r.code='SUB_ADMIN'
on conflict(role_id,feature_id) do update set granted=true, updated_at=now();

create or replace function public.grant_late_company_import_permissions()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  insert into public.role_permissions(organization_id,role_id,feature_id,granted)
  select new.id,r.id,f.id,true
  from public.roles r
  cross join public.features f
  where r.organization_id=new.id and r.code='SUB_ADMIN'
    and f.permission_code in ('imports.view','imports.manage')
  on conflict(role_id,feature_id) do update set granted=true, updated_at=now();
  return new;
end; $$;

drop trigger if exists trg_z_company_import_permissions on public.organizations;
create trigger trg_z_company_import_permissions after insert on public.organizations
for each row execute function public.grant_late_company_import_permissions();


-- END 20261215000600_new_company_import_defaults.sql


-- ===== 20261215000700_platform_database_manager.sql =====
-- Global Super Admin database connection registry, backup/migration jobs and audit trail.
-- Database passwords are encrypted by the trusted database-gateway service (AES-256-GCM).
-- Browser roles are deliberately denied direct access to these tables.

create table if not exists public.platform_database_connections (
  id uuid primary key default gen_random_uuid(),
  label text not null,
  provider text not null check (provider in ('supabase','neon','postgresql','mysql')),
  host text not null,
  port integer not null check (port between 1 and 65535),
  database_name text not null,
  schema_name text not null default 'public',
  username text not null,
  ssl_mode text not null default 'require' check (ssl_mode in ('require','verify-full','disable')),
  connection_role text not null default 'both' check (connection_role in ('source','target','both')),
  secret_ciphertext text not null,
  secret_key_version integer not null default 1,
  is_active boolean not null default true,
  last_test_at timestamptz,
  last_test_status text,
  last_test_message text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists idx_platform_db_connections_provider
  on public.platform_database_connections(provider, is_active);

create table if not exists public.platform_database_jobs (
  id uuid primary key default gen_random_uuid(),
  job_type text not null check (job_type in ('backup','migration','restore')),
  status text not null default 'queued' check (status in ('queued','running','completed','failed','cancelled')),
  source_connection_id uuid references public.platform_database_connections(id) on delete set null,
  target_connection_id uuid references public.platform_database_connections(id) on delete set null,
  progress_percent integer not null default 0 check (progress_percent between 0 and 100),
  tables_processed integer not null default 0,
  rows_processed bigint not null default 0,
  archive_path text,
  archive_size_bytes bigint,
  result jsonb not null default '{}'::jsonb,
  error_message text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  updated_at timestamptz not null default now()
);

create index if not exists idx_platform_db_jobs_recent
  on public.platform_database_jobs(created_at desc);
create index if not exists idx_platform_db_jobs_status
  on public.platform_database_jobs(status, created_at);

create table if not exists public.platform_database_audit_events (
  id uuid primary key default gen_random_uuid(),
  actor_user_id uuid references auth.users(id) on delete set null,
  connection_id uuid references public.platform_database_connections(id) on delete set null,
  job_id uuid references public.platform_database_jobs(id) on delete set null,
  event_type text not null,
  outcome text not null default 'success' check (outcome in ('success','failure','warning')),
  detail jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists idx_platform_db_audit_recent
  on public.platform_database_audit_events(created_at desc);

alter table public.platform_database_connections enable row level security;
alter table public.platform_database_jobs enable row level security;
alter table public.platform_database_audit_events enable row level security;

-- No policies are created intentionally: anon/authenticated clients cannot read secrets,
-- mutate connections, or trigger backup jobs. The gateway uses the service-role key.
revoke all on public.platform_database_connections from anon, authenticated;
revoke all on public.platform_database_jobs from anon, authenticated;
revoke all on public.platform_database_audit_events from anon, authenticated;
grant all on public.platform_database_connections to service_role;
grant all on public.platform_database_jobs to service_role;
grant all on public.platform_database_audit_events to service_role;

-- Private bucket for encrypted logical database archives.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('platform-database-archives','platform-database-archives',false, null, array['application/octet-stream','application/gzip','application/x-pg-dump'])
on conflict (id) do update set public=false;

-- No storage.objects policy is granted to browser roles. The gateway uses service_role.
