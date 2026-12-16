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
