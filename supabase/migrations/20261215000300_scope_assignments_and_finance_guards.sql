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
