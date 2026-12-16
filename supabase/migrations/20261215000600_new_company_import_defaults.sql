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
