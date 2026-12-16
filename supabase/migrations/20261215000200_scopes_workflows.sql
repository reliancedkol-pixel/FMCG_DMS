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
