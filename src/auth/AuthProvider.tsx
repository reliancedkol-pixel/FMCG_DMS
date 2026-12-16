import { createContext, useCallback, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import type { Session } from '@supabase/supabase-js';
import { isSupabaseConfigured, supabase } from '../lib/supabase';
import type { AppProfile, AppUser, Membership, Organization } from '../lib/types';

const demoOrg: Organization = {
  id: 'demo-org', name: 'Frozen Planet', display_name: 'Frozen Planet', gstin: '19GPNPS1850C1ZK', state: 'West Bengal', state_code: '19', status: 'Active',
};

const demoRecords = [
  { id: 'prod-1', sku: '1001', name: 'IC - Vanila 80 ml Cup', brand: 'Metro Dairy', mrp: 136.8, base_rate: 120.6, gst_rate: 5, status: 'Active' },
  { id: 'prod-2', sku: '1002', name: 'IC - Two in One 80 ml Cup', brand: 'Metro Dairy', mrp: 136.8, base_rate: 120.6, gst_rate: 5, status: 'Active' },
  { id: 'prod-3', sku: 'F21037', name: 'Keventer Chicken Sausages Breakfast 250 GM', brand: 'Keventer', mrp: 160, base_rate: 145, gst_rate: 5, status: 'Active' },
];

type AuthContextValue = {
  loading: boolean;
  session: Session | null;
  profile: AppProfile | null;
  user: AppUser | null;
  organizations: Organization[];
  activeOrganization: Organization | null;
  memberships: Membership[];
  permissions: string[];
  isDemo: boolean;
  configured: boolean;
  signIn: (email: string, password: string) => Promise<void>;
  signUp: (email: string, password: string, fullName: string, bootstrapSecret?: string) => Promise<void>;
  signOut: () => Promise<void>;
  startDemo: () => void;
  selectOrganization: (id: string) => void;
  refreshAccess: () => Promise<void>;
  can: (permission: string) => boolean;
};

const AuthContext = createContext<AuthContextValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [loading, setLoading] = useState(true);
  const [session, setSession] = useState<Session | null>(null);
  const [profile, setProfile] = useState<AppProfile | null>(null);
  const [organizations, setOrganizations] = useState<Organization[]>([]);
  const [memberships, setMemberships] = useState<Membership[]>([]);
  const [selectedOrgId, setSelectedOrgId] = useState<string>(() => localStorage.getItem('fmcg_dms_org') ?? '');
  const [permissions, setPermissions] = useState<string[]>([]);
  const [isDemo, setIsDemo] = useState(false);

  const loadAccess = useCallback(async (activeSession: Session | null) => {
    if (!supabase || !activeSession?.user) {
      setProfile(null); setOrganizations([]); setMemberships([]); setPermissions([]); return;
    }
    const { data: p, error: profileError } = await supabase.from('profiles').select('*').eq('user_id', activeSession.user.id).single();
    if (profileError) throw profileError;
    setProfile(p as AppProfile);
    if (!p?.is_active) throw new Error('This user account is inactive. Contact the Global Super Admin.');

    const { data: membershipsData, error: membershipError } = await supabase
      .from('organization_memberships')
      .select('id,organization_id,user_id,role_id,user_type_id,is_active,effective_from,effective_to,roles(name,code)')
      .eq('user_id', activeSession.user.id).eq('is_active', true);
    if (membershipError) throw membershipError;
    setMemberships((membershipsData ?? []) as unknown as Membership[]);

    let orgQuery = supabase.from('organizations').select('id,name,display_name,gstin,state,state_code,status').eq('status', 'Active').order('display_name');
    if (!p?.is_global_super_admin) {
      const ids = (membershipsData ?? []).map((m: any) => m.organization_id);
      if (!ids.length) { setOrganizations([]); setPermissions([]); return; }
      orgQuery = orgQuery.in('id', ids) as typeof orgQuery;
    }
    const { data: orgData, error: orgError } = await orgQuery;
    if (orgError) throw orgError;
    setOrganizations((orgData ?? []) as Organization[]);
    const currentId = selectedOrgId && (orgData ?? []).some((o: any) => o.id === selectedOrgId) ? selectedOrgId : (orgData?.[0]?.id ?? '');
    if (currentId) {
      setSelectedOrgId(currentId);
      localStorage.setItem('fmcg_dms_org', currentId);
      const { data: permissionData, error: permissionError } = await supabase.rpc('get_my_permissions', { p_organization_id: currentId });
      if (permissionError) throw permissionError;
      setPermissions(Array.isArray(permissionData) ? permissionData : []);
    } else {
      setSelectedOrgId(''); setPermissions([]);
    }
  }, [selectedOrgId]);

  useEffect(() => {
    if (!supabase) { setLoading(false); return; }
    supabase.auth.getSession().then(async ({ data }) => {
      setSession(data.session);
      try { await loadAccess(data.session); } catch (error) { console.error('Access loading failed', error); }
      setLoading(false);
    });
    const { data: listener } = supabase.auth.onAuthStateChange(async (_event, nextSession) => {
      setSession(nextSession);
      setIsDemo(false);
      try { await loadAccess(nextSession); } catch (error) { console.error('Access refresh failed', error); }
      setLoading(false);
    });
    return () => listener.subscription.unsubscribe();
  }, [loadAccess]);

  const signIn = async (email: string, password: string) => {
    if (!supabase) throw new Error('Supabase is not configured. Add VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY.');
    const { error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) throw error;
  };

  const signUp = async (email: string, password: string, fullName: string, bootstrapSecret?: string) => {
    if (!supabase) throw new Error('Supabase is not configured.');
    const { data, error } = await supabase.auth.signUp({ email, password, options: { data: { full_name: fullName } } });
    if (error) throw error;
    if (bootstrapSecret && data.session) {
      const { error: bootstrapError } = await supabase.functions.invoke('bootstrap-global-admin', {
        body: {}, headers: { 'x-bootstrap-secret': bootstrapSecret },
      });
      if (bootstrapError) throw bootstrapError;
      await loadAccess(data.session);
    }
  };

  const signOut = async () => {
    setIsDemo(false);
    if (supabase) await supabase.auth.signOut();
    setProfile(null); setOrganizations([]); setMemberships([]); setPermissions([]); setSession(null);
  };

  const startDemo = () => {
    setIsDemo(true);
    setProfile({ user_id: 'demo-global-admin', full_name: 'Global Super Admin', email: 'demo@fmcg-dms.local', phone: '', is_global_super_admin: true, is_active: true });
    setOrganizations([demoOrg]); setSelectedOrgId(demoOrg.id); setPermissions(['*']);
  };

  const selectOrganization = (id: string) => {
    setSelectedOrgId(id); localStorage.setItem('fmcg_dms_org', id);
    if (isDemo || !supabase) { setPermissions(['*']); return; }
    supabase.rpc('get_my_permissions', { p_organization_id: id }).then(({ data, error }) => {
      if (error) console.error(error); else setPermissions(Array.isArray(data) ? data : []);
    });
  };

  const refreshAccess = async () => { await loadAccess(session); };
  const activeOrganization = organizations.find((o) => o.id === selectedOrgId) ?? null;
  const user: AppUser | null = profile ? {
    id: profile.user_id, email: profile.email ?? '', name: profile.full_name || profile.email || 'User',
    role: profile.is_global_super_admin ? 'Global Super Admin' : (memberships.find((m) => m.organization_id === selectedOrgId)?.roles?.name ?? 'Company User'),
    initials: (profile.full_name || profile.email || 'U').split(/\s+/).slice(0, 2).map((s) => s[0]).join('').toUpperCase(),
    isGlobalAdmin: profile.is_global_super_admin, isDemo,
  } : isDemo ? { id: 'demo-global-admin', email: 'demo@fmcg-dms.local', name: 'Global Super Admin', role: 'Global Super Admin', initials: 'GA', isGlobalAdmin: true, isDemo: true } : null;

  const value = useMemo<AuthContextValue>(() => ({
    loading, session, profile, user, organizations, activeOrganization, memberships, permissions, isDemo,
    configured: isSupabaseConfigured,
    signIn, signUp, signOut, startDemo, selectOrganization, refreshAccess,
    can: (permission: string) => Boolean(profile?.is_global_super_admin || permissions.includes('*') || permissions.includes(permission)),
  }), [loading, session, profile, user, organizations, activeOrganization, memberships, permissions, isDemo]);

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth() {
  const context = useContext(AuthContext);
  if (!context) throw new Error('useAuth must be used within AuthProvider');
  return context;
}

export { demoRecords };
