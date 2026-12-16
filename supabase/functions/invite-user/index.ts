import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.57.0';

const appOrigin = Deno.env.get('APP_ORIGIN') ?? '';
const corsHeaders = (origin: string | null) => ({
  'Access-Control-Allow-Origin': appOrigin && origin === appOrigin ? appOrigin : 'null',
  'Vary': 'Origin',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
});

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin');
  const headers = corsHeaders(origin);
  if (!appOrigin) return json({ error: 'APP_ORIGIN must be configured' }, 500, headers);
  if (origin && origin !== appOrigin) return json({ error: 'Origin not allowed' }, 403, headers);
  if (req.method === 'OPTIONS') return new Response('ok', { headers });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405, headers);

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const authHeader = req.headers.get('Authorization');
  if (!authHeader) return json({ error: 'Missing bearer token' }, 401, headers);

  const caller = createClient(supabaseUrl, anonKey, { global: { headers: { Authorization: authHeader } }, auth: { persistSession: false } });
  const { data: callerData, error: callerError } = await caller.auth.getUser();
  if (callerError || !callerData.user) return json({ error: 'Invalid session' }, 401, headers);
  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
  const body = await req.json().catch(() => null);
  const organizationId = String(body?.organization_id ?? '');
  const email = String(body?.email ?? '').trim().toLowerCase();
  const fullName = String(body?.full_name ?? '').trim();
  const roleId = String(body?.role_id ?? '');
  if (!organizationId || !email || !fullName || !roleId) return json({ error: 'organization_id, email, full_name and role_id are required' }, 400, headers);
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return json({ error: 'Invalid email address' }, 400, headers);

  const { data: callerProfile } = await admin.from('profiles').select('is_global_super_admin,is_active').eq('user_id', callerData.user.id).single();
  if (!callerProfile?.is_active) return json({ error: 'Caller account is inactive' }, 403, headers);
  let authorized = Boolean(callerProfile.is_global_super_admin);
  if (!authorized) {
    const { data } = await caller.rpc('has_org_permission', { p_organization_id: organizationId, p_permission_code: 'users.manage' });
    authorized = Boolean(data);
  }
  if (!authorized) return json({ error: 'Insufficient permission to invite users' }, 403, headers);

  const { data: role } = await admin.from('roles').select('id,name,code,user_type_id,organization_id,status')
    .eq('id', roleId).eq('organization_id', organizationId).eq('status', 'Active').single();
  if (!role) return json({ error: 'Selected role is not active in this company' }, 400, headers);

  const { data: inviteData, error: inviteError } = await admin.auth.admin.inviteUserByEmail(email, { data: { full_name: fullName } });
  if (inviteError || !inviteData.user) return json({ error: inviteError?.message ?? 'Invitation failed' }, 400, headers);
  const userId = inviteData.user.id;

  const { error: membershipError } = await admin.from('organization_memberships').upsert({
    organization_id: organizationId, user_id: userId, role_id: roleId, user_type_id: role.user_type_id,
    is_active: true, effective_from: new Date().toISOString().slice(0, 10),
  }, { onConflict: 'organization_id,user_id' });
  if (membershipError) return json({ error: `Invitation sent but membership failed: ${membershipError.message}` }, 500, headers);

  if (role.code === 'SUB_ADMIN') {
    const { error } = await admin.from('user_data_scopes').insert({ organization_id: organizationId, user_id: userId, scope_type: 'all', scope_id: null, can_view: true, can_transact: true });
    if (error) return json({ error: `Membership created but company scope failed: ${error.message}` }, 500, headers);
  }
  const defaultGroupCode = role.code === 'SALESMAN' ? 'SALES' : role.code === 'BILLING_EXEC' ? 'BILLING' : role.code === 'ACCOUNTANT' ? 'ACCOUNTS' : role.code === 'ROUTE_SUPERVISOR' ? 'ROUTE' : role.code === 'SUB_ADMIN' ? 'ADMIN' : null;
  if (defaultGroupCode) {
    const { data: group } = await admin.from('user_groups').select('id').eq('organization_id', organizationId).eq('code', defaultGroupCode).maybeSingle();
    if (group?.id) await admin.from('user_group_members').upsert({ organization_id: organizationId, group_id: group.id, user_id: userId }, { onConflict: 'group_id,user_id' });
  }
  await admin.from('user_invites').insert({ organization_id: organizationId, email, full_name: fullName, role_id: roleId, invited_by: callerData.user.id });
  await admin.from('audit_log').insert({ organization_id: organizationId, actor_user_id: callerData.user.id, action: 'INVITE_USER', entity: 'organization_memberships', entity_id: userId, after_data: { email, role: role.name } });
  return json({ success: true, user_id: userId, message: `Invitation sent to ${email}` }, 200, headers);
});

function json(payload: Record<string, unknown>, status = 200, headers?: Record<string, string>) {
  return new Response(JSON.stringify(payload), { status, headers: { ...headers, 'Content-Type': 'application/json' } });
}
