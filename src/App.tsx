import { useEffect, useMemo, useState } from 'react';
import { Activity, ArrowRight, Building2, CalendarCheck, Clock3, MapPin, RefreshCw, ShieldAlert } from 'lucide-react';
import { toast } from 'sonner';
import { useAuth } from './auth/AuthProvider';
import Login from './components/Login';
import AppShell from './components/AppShell';
import ModulePage from './components/ModulePage';
import MapPanel from './components/MapPanel';
import Dashboard from './pages/Dashboard';
import DatabaseManagerPage from './pages/DatabaseManagerPage';
import {
  AccountsPage, AuthorizationPage, BillingPage, CreditNotesPage, DebitNotesPage, DeliveryPage, ImportsPage,
  InventoryPage, InvoiceSeriesPage, OrdersPage, PaymentsPage, ReportsPage, SalesmanMappingPage, UsersPage,
} from './pages/Workflows';
import { supabase } from './lib/supabase';
import { rowsForDemo } from './lib/demo';
import type { Organization } from './lib/types';

function SetupPage({ organization }: { organization: Organization | null }) {
  const { user, configured, refreshAccess } = useAuth();
  const [busy, setBusy] = useState(false);
  const [name, setName] = useState('Frozen Planet');
  const [gstin, setGstin] = useState('19GPNPS1850C1ZK');
  const [state, setState] = useState('West Bengal');
  const [stateCode, setStateCode] = useState('19');

  const createCompany = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!supabase || !user) return toast.error('Connect Supabase and sign in first.');
    setBusy(true);
    try {
      const { data, error } = await supabase.from('organizations').insert({
        name, display_name: name, gstin: gstin || null, state: state || null, state_code: stateCode || null,
        status: 'Active', financial_year_start_month: 4, currency_code: 'INR', timezone: 'Asia/Kolkata',
      }).select('id').single();
      if (error) throw error;
      // The database AFTER INSERT trigger bootstrap_organization_defaults() initializes role/user-type/group templates atomically.
      toast.success('Company created. Default user types, roles and groups have been initialized by the database.');
      await refreshAccess();
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Company creation failed'); }
    finally { setBusy(false); }
  };

  return <div className="setup-page">
    <div className="setup-hero"><div className="eyebrow">PLATFORM SETUP</div><h1>{organization ? 'Your company workspace is ready' : 'Create your first company'}</h1><p>{organization ? 'Select the company from the workspace switcher to open its modules.' : 'The first tenant will be the initial operating company. You can add more businesses later without changing the system.'}</p></div>
    {organization ? <div className="content-card setup-card"><Building2 size={28}/><h2>{organization.display_name}</h2><p>Company setup is complete. Configure users, product masters, customer accounts and opening balances before production transactions.</p></div> : user?.isGlobalAdmin ? <form className="content-card setup-form" onSubmit={createCompany}>
      <div className="card-heading"><div><h3>Register first business</h3><p>Frozen Planet is prefilled as a starting point. Verify the legal address and registration details separately.</p></div></div>
      <div className="form-grid">
        <label className="form-field"><span>Legal company name *</span><input value={name} onChange={e=>setName(e.target.value)} required /></label>
        <label className="form-field"><span>GSTIN</span><input value={gstin} onChange={e=>setGstin(e.target.value.toUpperCase())} /></label>
        <label className="form-field"><span>State</span><input value={state} onChange={e=>setState(e.target.value)} /></label>
        <label className="form-field"><span>GST State Code</span><input value={stateCode} onChange={e=>setStateCode(e.target.value)} /></label>
      </div>
      <div className="callout warning"><ShieldAlert size={17}/><span>The workbook contains conflicting address values between invoice and POS layouts. This form deliberately does not import a registered address without confirmation.</span></div>
      <button className="button primary" disabled={busy || !configured}>{busy ? 'Creating company…' : 'Create company and initialize masters'} <ArrowRight size={16}/></button>
    </form> : <div className="content-card setup-card"><ShieldAlert size={28}/><h2>No company access assigned</h2><p>Ask a Global Super Admin to invite you and assign a company membership and data scope.</p></div>}
  </div>;
}

function OutletMapPage() {
  const { activeOrganization, user } = useAuth();
  const [rows, setRows] = useState<any[]>([]); const [loading, setLoading] = useState(true);
  const load = async () => {
    setLoading(true);
    if (user?.isDemo) setRows(rowsForDemo('outlets'));
    else if (supabase && activeOrganization?.id) {
      const { data, error } = await supabase.from('outlets').select('id,outlet_code,name,latitude,longitude,town,district,status').eq('organization_id', activeOrganization.id).order('name');
      if (error) toast.error(error.message); else setRows(data ?? []);
    } else setRows([]);
    setLoading(false);
  };
  useEffect(() => { void load(); }, [activeOrganization?.id, user?.isDemo]);
  const points = useMemo(() => rows.filter(r => r.latitude && r.longitude).map(r => ({ id: r.id, name: r.name, latitude: Number(r.latitude), longitude: Number(r.longitude), subtitle: `${r.outlet_code} · ${r.town ?? r.district ?? ''}` })), [rows]);
  return <div className="module-page"><div className="page-heading-row"><div><div className="eyebrow">ROUTE TO MARKET</div><h1>Outlet Geographic Mapping</h1><p>Explore mapped retail outlets, GPS coverage and territory gaps.</p></div><button className="button secondary" onClick={() => void load()}><RefreshCw size={16}/> Refresh</button></div><div className="map-summary-grid"><div className="summary-tile"><span>Total outlets</span><strong>{rows.length}</strong></div><div className="summary-tile green"><span>GPS mapped</span><strong>{points.length}</strong></div><div className="summary-tile amber"><span>Unmapped</span><strong>{rows.length-points.length}</strong></div></div><div className="content-card"><div className="card-heading"><div><h3>Outlet map</h3><p>OpenStreetMap tiles · outlet coordinates entered in the outlet master</p></div><span className="record-count">{points.length} mapped locations</span></div>{loading ? <div className="table-loading"><span className="spinner"/>Loading outlet coordinates…</div> : <MapPanel points={points} height={450}/>}</div></div>;
}

function PjpPage() {
  const { activeOrganization, user } = useAuth();
  const [plans, setPlans] = useState<any[]>([]); const [salesmen, setSalesmen] = useState<any[]>([]); const [routes, setRoutes] = useState<any[]>([]); const [beats, setBeats] = useState<any[]>([]); const [outlets, setOutlets] = useState<any[]>([]);
  const [busy, setBusy] = useState(false); const [open, setOpen] = useState(false);
  const [form, setForm] = useState({ name: '', salesman_id: '', route_id: '', beat_id: '', visit_day: 'Monday', effective_from: new Date().toISOString().slice(0,10), effective_to: '', status: 'Active' });
  const [selectedOutlets, setSelectedOutlets] = useState<string[]>([]);
  const load = async () => {
    if (user?.isDemo) { setPlans(rowsForDemo('visit_plans')); setSalesmen([{id:'demo-salesman', full_name:'Demo Salesman'}]); setRoutes(rowsForDemo('routes')); setBeats(rowsForDemo('beats')); setOutlets(rowsForDemo('outlets')); return; }
    if (!supabase || !activeOrganization?.id) return;
    const [p,u,r,b,o] = await Promise.all([
      supabase.from('visit_plans').select('*').eq('organization_id',activeOrganization.id).order('effective_from',{ascending:false}),
      supabase.from('organization_memberships').select('user_id,profiles(full_name)').eq('organization_id',activeOrganization.id).eq('is_active',true),
      supabase.from('routes').select('id,name,route_code').eq('organization_id',activeOrganization.id).eq('status','Active'),
      supabase.from('beats').select('id,name,beat_code,route_id').eq('organization_id',activeOrganization.id).eq('status','Active'),
      supabase.from('outlets').select('id,name,outlet_code').eq('organization_id',activeOrganization.id).eq('status','Active'),
    ]);
    const err = p.error || u.error || r.error || b.error || o.error; if (err) toast.error(err.message);
    setPlans(p.data ?? []); setSalesmen((u.data ?? []).map((x:any)=>({id:x.user_id,full_name:x.profiles?.full_name ?? x.user_id}))); setRoutes(r.data ?? []); setBeats(b.data ?? []); setOutlets(o.data ?? []);
  };
  useEffect(() => { void load(); }, [activeOrganization?.id, user?.isDemo]);
  const create = async (e: React.FormEvent) => {
    e.preventDefault(); if (!activeOrganization || !supabase || user?.isDemo) return toast.error('Create PJP in a connected company workspace.');
    if (!form.salesman_id || !form.beat_id || !selectedOutlets.length) return toast.error('Select salesman, beat and at least one outlet.');
    setBusy(true);
    try {
      const { data, error } = await supabase.from('visit_plans').insert({ organization_id: activeOrganization.id, ...form, effective_to: form.effective_to || null, created_by: user?.id }).select('id').single();
      if (error) throw error;
      const beatOutlets = await supabase.from('beat_outlets').select('outlet_id,visit_sequence,planned_arrival').eq('organization_id',activeOrganization.id).eq('beat_id',form.beat_id).eq('visit_day',form.visit_day).is('effective_to',null).order('visit_sequence');
      if (beatOutlets.error) throw beatOutlets.error;
      const outletOrder = selectedOutlets.length ? selectedOutlets : (beatOutlets.data ?? []).map(x=>x.outlet_id);
      const inserts = outletOrder.map((outlet_id,index)=>({ organization_id:activeOrganization.id, visit_plan_id:data.id, outlet_id, visit_sequence:index+1, planned_arrival:(beatOutlets.data ?? []).find(x=>x.outlet_id===outlet_id)?.planned_arrival ?? null }));
      const { error: mapError } = await supabase.from('visit_plan_outlets').insert(inserts); if (mapError) throw mapError;
      toast.success('PJP created with outlet sequence'); setOpen(false); setSelectedOutlets([]); await load();
    } catch(error) { toast.error(error instanceof Error ? error.message : 'Could not create PJP'); }
    finally { setBusy(false); }
  };
  const toggleOutlet = (id:string) => setSelectedOutlets(old=>old.includes(id)?old.filter(x=>x!==id):[...old,id]);
  return <div className="module-page"><div className="page-heading-row"><div><div className="eyebrow">FIELD FORCE PLANNING</div><h1>Permanent Journey Plan</h1><p>Create salesman-wise daily route/beat plans with an ordered list of outlets.</p></div><button className="button primary" onClick={()=>setOpen(true)}><CalendarCheck size={16}/> Create PJP</button></div>
    <div className="content-card"><div className="table-toolbar"><div><strong>Active and historical plans</strong><span className="table-subtitle">Plan dates and assignment history</span></div><button className="icon-button" onClick={()=>void load()}><RefreshCw size={16}/></button></div><div className="table-scroll"><table className="data-table"><thead><tr><th>PJP Name</th><th>Salesman</th><th>Route</th><th>Beat</th><th>Visit Day</th><th>Effective From</th><th>Status</th></tr></thead><tbody>{plans.map(p=><tr key={p.id}><td><strong>{p.name}</strong></td><td>{salesmen.find(s=>s.id===p.salesman_id)?.full_name ?? p.salesman_id}</td><td>{routes.find(r=>r.id===p.route_id)?.name ?? '—'}</td><td>{beats.find(b=>b.id===p.beat_id)?.name ?? '—'}</td><td>{p.visit_day}</td><td>{p.effective_from}</td><td><span className={`status-chip ${String(p.status).toLowerCase()}`}>{p.status}</span></td></tr>)}{!plans.length&&<tr><td colSpan={7} className="muted-cell">No PJP plans found.</td></tr>}</tbody></table></div></div>
    {open && <div className="modal-backdrop"><form className="modal-card" onSubmit={create}><div className="modal-header"><div><div className="eyebrow">FIELD FORCE PLANNING</div><h2>Create PJP and outlet sequence</h2></div><button type="button" className="icon-button" onClick={()=>setOpen(false)}>×</button></div><div className="modal-body"><div className="form-grid"><label className="form-field"><span>Plan name *</span><input required value={form.name} onChange={e=>setForm({...form,name:e.target.value})}/></label><label className="form-field"><span>Salesman *</span><select required value={form.salesman_id} onChange={e=>setForm({...form,salesman_id:e.target.value})}><option value="">Select salesman</option>{salesmen.map(s=><option key={s.id} value={s.id}>{s.full_name}</option>)}</select></label><label className="form-field"><span>Route</span><select value={form.route_id} onChange={e=>setForm({...form,route_id:e.target.value,beat_id:''})}><option value="">Select route</option>{routes.map(r=><option key={r.id} value={r.id}>{r.route_code} · {r.name}</option>)}</select></label><label className="form-field"><span>Beat *</span><select required value={form.beat_id} onChange={e=>{setForm({...form,beat_id:e.target.value}); const mapped=beats.find(b=>b.id===e.target.value); if(mapped?.route_id) setForm(old=>({...old,beat_id:e.target.value,route_id:mapped.route_id}));}}><option value="">Select beat</option>{beats.filter(b=>!form.route_id||b.route_id===form.route_id).map(b=><option key={b.id} value={b.id}>{b.beat_code} · {b.name}</option>)}</select></label><label className="form-field"><span>Visit day *</span><select value={form.visit_day} onChange={e=>setForm({...form,visit_day:e.target.value})}>{['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'].map(d=><option key={d}>{d}</option>)}</select></label><label className="form-field"><span>Effective from *</span><input type="date" required value={form.effective_from} onChange={e=>setForm({...form,effective_from:e.target.value})}/></label><label className="form-field"><span>Effective to</span><input type="date" value={form.effective_to} onChange={e=>setForm({...form,effective_to:e.target.value})}/></label></div><label className="form-field outlet-picker-label"><span>Outlets to visit (select in desired order) *</span><div className="outlet-picker">{outlets.map(o=><label key={o.id} className={selectedOutlets.includes(o.id)?'chosen':''}><input type="checkbox" checked={selectedOutlets.includes(o.id)} onChange={()=>toggleOutlet(o.id)}/><span>{o.name}</span><small>{o.outlet_code}</small>{selectedOutlets.includes(o.id)&&<b>{selectedOutlets.indexOf(o.id)+1}</b>}</label>)}</div><small>Selection order becomes the planned visit sequence.</small></label></div><div className="modal-footer"><button type="button" className="button secondary" onClick={()=>setOpen(false)}>Cancel</button><button className="button primary" disabled={busy}>{busy?'Saving PJP…':'Create PJP'}</button></div></form></div>}
  </div>;
}

function VisitsPage() {
  const { activeOrganization, user } = useAuth(); const [rows,setRows]=useState<any[]>([]); const [outlets,setOutlets]=useState<any[]>([]); const [loading,setLoading]=useState(true); const [busy,setBusy]=useState(false); const [selected,setSelected]=useState(''); const [outcome,setOutcome]=useState('ORDER BOOKED'); const [remarks,setRemarks]=useState('');
  const load=async()=>{setLoading(true); if(user?.isDemo){setRows(rowsForDemo('visit_logs'));setOutlets(rowsForDemo('outlets'));} else if(supabase&&activeOrganization?.id){const [v,o]=await Promise.all([supabase.from('visit_logs').select('*').eq('organization_id',activeOrganization.id).order('created_at',{ascending:false}).limit(300),supabase.from('outlets').select('id,name,outlet_code').eq('organization_id',activeOrganization.id).eq('status','Active').order('name')]); if(v.error||o.error)toast.error(v.error?.message||o.error?.message||'Unable to load visits'); setRows(v.data??[]);setOutlets(o.data??[]);} setLoading(false);};
  useEffect(()=>{void load();},[activeOrganization?.id,user?.isDemo]);
  const checkin=async()=>{
    if(user?.isDemo)return toast.info('Visit check-in is simulated in demo mode.');
    if(!supabase||!activeOrganization||!selected)return toast.error('Select an outlet.');
    setBusy(true);
    try{
      let latitude:number|null=null; let longitude:number|null=null;
      if('geolocation' in navigator){
        try {
          const position=await new Promise<GeolocationPosition>((resolve,reject)=>navigator.geolocation.getCurrentPosition(resolve,reject,{enableHighAccuracy:true,timeout:8000,maximumAge:15000}));
          latitude=position.coords.latitude; longitude=position.coords.longitude;
        } catch { toast.info('GPS was unavailable or permission was denied. Visit will be recorded without coordinates.'); }
      }
      const {error}=await supabase.rpc('checkin_outlet_visit',{p_organization_id:activeOrganization.id,p_outlet_id:selected,p_visit_plan_id:null,p_lat:latitude,p_lng:longitude});
      if(error)throw error;toast.success(latitude===null?'Outlet visit checked in (no GPS)':'Outlet visit checked in with GPS');await load();
    }catch(e){toast.error(e instanceof Error?e.message:'Check-in failed');}finally{setBusy(false);}
  };
  const checkout=async(row:any)=>{if(user?.isDemo)return toast.info('Visit check-out is simulated in demo mode.');if(!supabase)return;setBusy(true);try{const {error}=await supabase.rpc('checkout_outlet_visit',{p_visit_id:row.id,p_outcome:outcome,p_remarks:remarks});if(error)throw error;toast.success('Visit checked out');setRemarks('');await load();}catch(e){toast.error(e instanceof Error?e.message:'Check-out failed');}finally{setBusy(false);}};
  return <div className="module-page"><div className="page-heading-row"><div><div className="eyebrow">FIELD EXECUTION</div><h1>Actual Outlet Visits</h1><p>Capture check-in, check-out and outlet visit outcomes through controlled RPC operations.</p></div><button className="button secondary" onClick={()=>void load()}><RefreshCw size={16}/> Refresh</button></div><div className="content-card visit-checkin"><div><div className="card-heading"><div><h3>Start outlet visit</h3><p>GPS capture is available in the mobile browser when permission is granted.</p></div></div><div className="visit-start-row"><select value={selected} onChange={e=>setSelected(e.target.value)}><option value="">Select assigned outlet</option>{outlets.map(o=><option key={o.id} value={o.id}>{o.outlet_code} · {o.name}</option>)}</select><button className="button primary" disabled={busy||!selected} onClick={()=>void checkin()}><MapPin size={16}/> Check in</button></div></div></div><div className="content-card"><div className="table-toolbar"><div><strong>Visit history</strong><span className="table-subtitle">Latest first</span></div></div>{loading?<div className="table-loading"><span className="spinner"/>Loading visits…</div>:<div className="table-scroll"><table className="data-table"><thead><tr><th>Date</th><th>Outlet</th><th>Check in</th><th>Check out</th><th>Outcome</th><th>Status</th><th>Action</th></tr></thead><tbody>{rows.map(r=><tr key={r.id}><td>{r.visit_date}</td><td>{outlets.find(o=>o.id===r.outlet_id)?.name??r.outlet_id}</td><td>{r.check_in_at?new Date(r.check_in_at).toLocaleString('en-IN'):'—'}</td><td>{r.check_out_at?new Date(r.check_out_at).toLocaleString('en-IN'):'—'}</td><td>{r.outcome??'—'}</td><td><span className="status-chip">{r.status}</span></td><td>{!r.check_out_at&&<div className="visit-checkout"><select value={outcome} onChange={e=>setOutcome(e.target.value)}><option>ORDER BOOKED</option><option>NO ORDER</option><option>PAYMENT COLLECTION</option><option>RETAILER CLOSED</option><option>RETAILER UNAVAILABLE</option><option>VISIT DEFERRED</option></select><input value={remarks} onChange={e=>setRemarks(e.target.value)} placeholder="Visit remarks"/><button className="button secondary small" disabled={busy} onClick={()=>void checkout(r)}>Check out</button></div>}</td></tr>)}{!rows.length&&<tr><td colSpan={7} className="muted-cell">No visit logs yet.</td></tr>}</tbody></table></div>}</div></div>;
}

export default function App() {
  const { loading, user, organizations, activeOrganization, isDemo } = useAuth();
  const [page, setPage] = useState('dashboard');
  useEffect(() => { const handler=(e:Event)=>{ const id=(e as CustomEvent<string>).detail; if(id) setPage(id); }; window.addEventListener('dms:navigate',handler); return ()=>window.removeEventListener('dms:navigate',handler); }, []);
  if (loading) return <div className="app-loading"><div className="brand-mark"><Activity size={22}/></div><span className="spinner"/>Preparing your workspace…</div>;
  if (!user) return <Login/>;

  const renderPage = () => {
    if (page === 'dashboard') return <Dashboard/>;
    if (page === 'databaseManager') return <DatabaseManagerPage/>;
    if (page === 'companies' || page === 'products' || page === 'customers' || page === 'outlets' || page === 'territories' || page === 'routes' || page === 'beats' || page === 'beatMapping' || page === 'pricing' || page === 'priceLists' || page === 'discountRules' || page === 'discounts' || page === 'groups' || page === 'userTypes' || page === 'roleTemplates' || page === 'settings') return <ModulePage moduleId={page}/>;
    if (page === 'outletMap') return <OutletMapPage/>;
    if (page === 'salesmanMapping') return <SalesmanMappingPage/>;
    if (page === 'invoiceSeries') return <InvoiceSeriesPage/>;
    if (page === 'creditNotes') return <CreditNotesPage/>;
    if (page === 'debitNotes') return <DebitNotesPage/>;
    if (page === 'pjp') return <PjpPage/>;
    if (page === 'visits') return <VisitsPage/>;
    if (page === 'orders') return <OrdersPage/>;
    if (page === 'billing') return <BillingPage/>;
    if (page === 'inventory') return <InventoryPage/>;
    if (page === 'delivery') return <DeliveryPage/>;
    if (page === 'payments') return <PaymentsPage/>;
    if (page === 'accounts') return <AccountsPage/>;
    if (page === 'users') return <UsersPage/>;
    if (page === 'authorization') return <AuthorizationPage/>;
    if (page === 'imports') return <ImportsPage/>;
    if (page === 'reports') return <ReportsPage/>;
    return <SetupPage organization={activeOrganization}/>;
  };

  if (!activeOrganization && !isDemo && !user.isGlobalAdmin && page !== 'companies' && page !== 'databaseManager') return <AppShell page={page} setPage={setPage}><SetupPage organization={null}/></AppShell>;
  if (!organizations.length && !isDemo && user.isGlobalAdmin && page !== 'companies' && page !== 'databaseManager') return <AppShell page={page} setPage={setPage}><SetupPage organization={null}/></AppShell>;
  return <AppShell page={page} setPage={setPage}>{renderPage()}</AppShell>;
}
