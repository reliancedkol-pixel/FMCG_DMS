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
