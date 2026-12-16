import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.57.0';

const appOrigin = Deno.env.get('APP_ORIGIN') ?? '';
const corsHeaders = {
  'Access-Control-Allow-Origin': appOrigin || 'null',
  'Vary': 'Origin',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-bootstrap-secret',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

Deno.serve(async (req) => {
  const origin = req.headers.get('Origin');
  if (!appOrigin) return json({ error: 'APP_ORIGIN must be configured' }, 500);
  if (origin && origin !== appOrigin) return json({ error: 'Origin not allowed' }, 403);
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);

  const expectedSecret = Deno.env.get('BOOTSTRAP_ADMIN_SECRET') ?? '';
  const suppliedSecret = req.headers.get('x-bootstrap-secret') ?? '';
  if (!expectedSecret || suppliedSecret.length < 24 || suppliedSecret !== expectedSecret) {
    return json({ error: 'Invalid bootstrap secret' }, 403);
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const authorization = req.headers.get('Authorization') ?? '';
  if (!supabaseUrl || !anonKey || !serviceKey || !authorization.startsWith('Bearer ')) {
    return json({ error: 'Server configuration or authenticated session is missing' }, 401);
  }

  const caller = createClient(supabaseUrl, anonKey, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false },
  });
  const { data: authData, error: authError } = await caller.auth.getUser();
  if (authError || !authData.user) return json({ error: 'Invalid user session' }, 401);

  const admin = createClient(supabaseUrl, serviceKey, { auth: { persistSession: false } });
  const { count, error: countError } = await admin.from('profiles')
    .select('user_id', { count: 'exact', head: true }).eq('is_global_super_admin', true);
  if (countError) return json({ error: 'Unable to check bootstrap state' }, 500);
  if ((count ?? 0) > 0) return json({ error: 'A Global Super Admin already exists. Bootstrap is permanently closed.' }, 409);

  const { error: updateError } = await admin.from('profiles').update({ is_global_super_admin: true, is_active: true })
    .eq('user_id', authData.user.id);
  if (updateError) return json({ error: 'Unable to promote the initial administrator' }, 500);

  await admin.from('audit_log').insert({
    actor_user_id: authData.user.id,
    action: 'BOOTSTRAP_GLOBAL_SUPER_ADMIN',
    entity: 'profiles',
    entity_id: authData.user.id,
    after_data: { email: authData.user.email },
  });

  return json({ success: true, message: 'Initial Global Super Admin activated. Delete BOOTSTRAP_ADMIN_SECRET after verifying access.' });

  function json(payload: Record<string, unknown>, status = 200) {
    return new Response(JSON.stringify(payload), {
      status,
      headers: { ...corsHeaders, 'Content-Type': 'application/json' },
    });
  }
});
