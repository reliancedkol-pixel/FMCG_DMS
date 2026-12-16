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
