import { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Activity, AlertTriangle, ArrowDownToLine, ArrowLeftRight, Check, CheckCircle2, CircleHelp,
  Cloud, Database, HardDrive, KeyRound, LoaderCircle, Plus, RefreshCw, RotateCcw, ShieldCheck,
  Trash2, Unplug, X,
} from 'lucide-react';
import { toast } from 'sonner';
import { useAuth } from '../auth/AuthProvider';
import { supabase } from '../lib/supabase';

type Provider = 'supabase' | 'neon' | 'postgresql' | 'mysql' | 'mariadb' | 'mongodb' | 'sqlserver' | 'oracle' | 'redis';
type Connection = {
  id: string; label: string; provider: Provider; host: string; port: number; database_name: string;
  schema_name: string; username: string; ssl_mode: string; connection_role: string; is_active: boolean;
  last_test_at: string | null; last_test_status: string | null; last_test_message: string | null;
  created_at: string; secret_configured: boolean;
};
type Job = {
  id: string; job_type: string; status: string; source_connection_id: string | null;
  target_connection_id: string | null; progress_percent: number; tables_processed: number;
  rows_processed: number; result: Record<string, any> | null; error_message: string | null;
  created_at: string; started_at: string | null; completed_at: string | null;
};
type Draft = {
  label: string; provider: Provider; host: string; port: string; database_name: string;
  schema_name: string; username: string; password: string; ssl_mode: 'require' | 'verify-full' | 'disable';
  connection_role: 'source' | 'target' | 'both';
};

const emptyDraft: Draft = {
  label: '', provider: 'supabase', host: '', port: '5432', database_name: 'postgres', schema_name: 'public',
  username: 'postgres', password: '', ssl_mode: 'require', connection_role: 'both',
};

const providerNames: Record<Provider, string> = {
  supabase: 'Supabase', neon: 'Neon', postgresql: 'PostgreSQL', mysql: 'MySQL', mariadb: 'MariaDB', mongodb: 'MongoDB', sqlserver: 'Microsoft SQL Server', oracle: 'Oracle Database', redis: 'Redis',
};

const jobLabels: Record<string, string> = {
  backup: 'Database backup', migration: 'Database migration', restore: 'Database restore',
};

export default function DatabaseManagerPage() {
  const { user, isDemo } = useAuth();
  const gatewayUrl = (import.meta.env.VITE_DATABASE_GATEWAY_URL as string | undefined)?.replace(/\/$/, '');
  const [connections, setConnections] = useState<Connection[]>([]);
  const [jobs, setJobs] = useState<Job[]>([]);
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);
  const [testingId, setTestingId] = useState('');
  const [busyJob, setBusyJob] = useState(false);
  const [modalOpen, setModalOpen] = useState(false);
  const [editingConnectionId, setEditingConnectionId] = useState('');
  const [draft, setDraft] = useState<Draft>(emptyDraft);
  const [initialCopy, setInitialCopy] = useState(false);
  const [copyFromConnectionId, setCopyFromConnectionId] = useState('');
  const [autoCopyConfirm, setAutoCopyConfirm] = useState('');
  const [sourceId, setSourceId] = useState('');
  const [targetId, setTargetId] = useState('');
  const [confirmDatabase, setConfirmDatabase] = useState('');
  const [activeTab, setActiveTab] = useState<'connections' | 'jobs' | 'migration'>('connections');

  const getToken = useCallback(async () => {
    if (!supabase) throw new Error('The platform Supabase session is not configured.');
    const { data, error } = await supabase.auth.getSession();
    if (error) throw error;
    const token = data.session?.access_token;
    if (!token) throw new Error('Your session has expired. Sign in again.');
    return token;
  }, []);

  const request = useCallback(async (path: string, options: RequestInit = {}) => {
    if (!gatewayUrl) throw new Error('Database Gateway URL is not configured. Set VITE_DATABASE_GATEWAY_URL and deploy the database-gateway service.');
    const token = await getToken();
    const response = await fetch(`${gatewayUrl}${path}`, {
      ...options,
      headers: {
        Authorization: `Bearer ${token}`,
        ...(options.body ? { 'Content-Type': 'application/json' } : {}),
        ...options.headers,
      },
    });
    const payload = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(payload.error || payload.message || `Database Gateway returned ${response.status}.`);
    return payload;
  }, [gatewayUrl, getToken]);

  const load = useCallback(async (showLoading = true) => {
    if (isDemo) {
      setConnections([]); setJobs([]); setLoading(false); return;
    }
    if (!gatewayUrl || !supabase) { setLoading(false); return; }
    if (showLoading) setLoading(true);
    try {
      const payload = await request('/api/db-manager/overview');
      setConnections(payload.connections ?? []);
      setJobs(payload.jobs ?? []);
    } catch (error) {
      if (showLoading) toast.error(error instanceof Error ? error.message : 'Unable to load database settings.');
    } finally { setLoading(false); }
  }, [gatewayUrl, isDemo, request]);

  useEffect(() => { void load(); }, [load]);
  useEffect(() => {
    if (!gatewayUrl || isDemo) return;
    const timer = window.setInterval(() => { void load(false); }, 6000);
    return () => window.clearInterval(timer);
  }, [gatewayUrl, isDemo, load]);

  const compatibleMigration = useMemo(() => {
    const source = connections.find(c => c.id === sourceId);
    const target = connections.find(c => c.id === targetId);
    return Boolean(source && target && ((['supabase','neon','postgresql'].includes(source.provider) && ['supabase','neon','postgresql'].includes(target.provider)) || (source.provider === 'mysql' && target.provider === 'mysql')));
  }, [connections, sourceId, targetId]);
  const selectedTarget = connections.find(c => c.id === targetId);
  const initialCopySources = connections.filter(c => ((['supabase','neon','postgresql'].includes(draft.provider) && ['supabase','neon','postgresql'].includes(c.provider)) || (draft.provider === 'mysql' && c.provider === 'mysql')) && ['source','both'].includes(c.connection_role));
  const completedJobs = jobs.filter(j => j.status === 'completed').length;
  const activeJobs = jobs.filter(j => ['queued', 'running'].includes(j.status)).length;

  const changeProvider = (provider: Provider) => {
    setDraft(current => ({
      ...current, provider,
      port: ({ mysql: '3306', mariadb: '3306', mongodb: '27017', sqlserver: '1433', oracle: '1521', redis: '6379' } as Record<string,string>)[provider] || '5432',
      database_name: provider === 'redis' ? '0' : (['mysql','mariadb','mongodb','sqlserver','oracle'].includes(provider) ? '' : 'postgres'),
      username: ['mysql','mariadb','mongodb','sqlserver','oracle','redis'].includes(provider) ? '' : 'postgres',
    }));
    setInitialCopy(false); setCopyFromConnectionId(''); setAutoCopyConfirm('');
  };

  const testDraft = async () => {
    if (isDemo) return toast.info('Live connection tests are disabled in demo mode.');
    setSaving(true);
    try {
      const result = await request(editingConnectionId ? `/api/db-manager/connections/${editingConnectionId}/test-draft` : '/api/db-manager/connections/test', {
        method: 'POST', body: JSON.stringify({ ...draft, port: Number(draft.port) }),
      });
      toast.success(result.message || 'Connection test successful.');
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Connection test failed.'); }
    finally { setSaving(false); }
  };

  const saveConnection = async (event: React.FormEvent) => {
    event.preventDefault();
    if (isDemo) return toast.info('Connect a live Supabase project to save database connections.');
    setSaving(true);
    try {
      const result = await request(editingConnectionId ? `/api/db-manager/connections/${editingConnectionId}` : '/api/db-manager/connections', {
        method: editingConnectionId ? 'PUT' : 'POST', body: JSON.stringify({ ...draft, port: Number(draft.port) }),
      });
      if (initialCopy && !editingConnectionId) {
        if (!copyFromConnectionId) throw new Error('Select the source database for the initial copy. The new connection was saved.');
        const migration = await request('/api/db-manager/jobs/migrate', {
          method: 'POST', body: JSON.stringify({ sourceConnectionId: copyFromConnectionId, targetConnectionId: result.connection.id, confirmTargetDatabase: draft.database_name }),
        });
        toast.success(`Connection saved. Initial schema and data copy queued (job ${migration.jobId}).`);
        setActiveTab('jobs');
      } else {
        toast.success(result.message || (editingConnectionId ? 'Database connection updated.' : 'Database connection saved securely.'));
      }
      setDraft(emptyDraft); setEditingConnectionId(''); setInitialCopy(false); setCopyFromConnectionId(''); setAutoCopyConfirm(''); setModalOpen(false); await load(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to save connection.'); }
    finally { setSaving(false); }
  };

  const testSaved = async (connection: Connection) => {
    setTestingId(connection.id);
    try {
      const result = await request(`/api/db-manager/connections/${connection.id}/test`, { method: 'POST' });
      toast.success(result.message || `${connection.label} is reachable.`);
      await load(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Connection test failed.'); await load(false); }
    finally { setTestingId(''); }
  };

  const editConnection = (connection: Connection) => {
    setEditingConnectionId(connection.id);
    setDraft({
      label: connection.label, provider: connection.provider, host: connection.host,
      port: String(connection.port), database_name: connection.database_name, schema_name: connection.schema_name,
      username: connection.username, password: '', ssl_mode: connection.ssl_mode as Draft['ssl_mode'],
      connection_role: connection.connection_role as Draft['connection_role'],
    });
    setInitialCopy(false); setCopyFromConnectionId(''); setAutoCopyConfirm(''); setModalOpen(true);
  };

  const deleteConnection = async (connection: Connection) => {
    if (!window.confirm(`Remove the saved connection “${connection.label}”? Existing backup files and job history will not be deleted.`)) return;
    try {
      await request(`/api/db-manager/connections/${connection.id}`, { method: 'DELETE' });
      toast.success('Connection removed.'); await load(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to remove connection.'); }
  };

  const startBackup = async (connection: Connection) => {
    if (isDemo) return toast.info('Backups are not executed in demo mode.');
    setBusyJob(true);
    try {
      const result = await request('/api/db-manager/jobs/backup', {
        method: 'POST', body: JSON.stringify({ connectionId: connection.id }),
      });
      toast.success(`Backup queued. Job ID: ${result.jobId}`); setActiveTab('jobs'); await load(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to start backup.'); }
    finally { setBusyJob(false); }
  };

  const startMigration = async (event: React.FormEvent) => {
    event.preventDefault();
    if (isDemo) return toast.info('Migrations are disabled in demo mode.');
    if (!sourceId || !targetId || sourceId === targetId) return toast.error('Select two different database connections.');
    if (!selectedTarget || confirmDatabase.trim() !== selectedTarget.database_name) return toast.error('Type the exact target database name to confirm the migration.');
    if (!compatibleMigration) return toast.error('This migration pair is not supported by the current database adapter.');
    if (!window.confirm(`This will replace objects in schema “public” on ${selectedTarget.host}/${selectedTarget.database_name}. Confirm that you have a recent backup.`)) return;
    setBusyJob(true);
    try {
      const result = await request('/api/db-manager/jobs/migrate', {
        method: 'POST', body: JSON.stringify({ sourceConnectionId: sourceId, targetConnectionId: targetId, confirmTargetDatabase: confirmDatabase }),
      });
      toast.success(`Migration queued. Job ID: ${result.jobId}`); setActiveTab('jobs'); setConfirmDatabase(''); await load(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to start migration.'); }
    finally { setBusyJob(false); }
  };

  const downloadBackup = async (jobId: string) => {
    try {
      if (!gatewayUrl) throw new Error('Database Gateway URL is not configured.');
      const token = await getToken();
      const response = await fetch(`${gatewayUrl}/api/db-manager/jobs/${jobId}/download`, { headers: { Authorization: `Bearer ${token}` } });
      if (!response.ok) {
        const payload = await response.json().catch(() => ({}));
        throw new Error(payload.error || `Download failed (${response.status}).`);
      }
      const blob = await response.blob();
      const objectUrl = URL.createObjectURL(blob);
      const anchor = document.createElement('a');
      anchor.href = objectUrl;
      anchor.download = jobs.find(job => job.id === jobId)?.result?.fileName || 'database-backup.dump';
      document.body.appendChild(anchor); anchor.click(); anchor.remove(); window.setTimeout(() => URL.revokeObjectURL(objectUrl), 30000);
      toast.success('Backup archive decrypted and downloaded.');
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to download backup.'); }
  };

  if (!user?.isGlobalAdmin) return <div className="module-page"><div className="callout warning"><ShieldCheck size={18}/> Only the Global Super Admin can access platform database connections.</div></div>;

  return <div className="module-page database-manager-page">
    <div className="page-heading-row">
      <div><div className="eyebrow">GLOBAL PLATFORM CONTROL</div><h1>Database Manager</h1><p>Connect, verify, back up and migrate your platform databases from one control panel.</p></div>
      <div className="heading-actions"><button className="button secondary" onClick={() => void load()} disabled={loading}><RefreshCw size={15}/> Refresh</button><button className="button primary" onClick={() => {setEditingConnectionId('');setDraft(emptyDraft);setInitialCopy(false);setCopyFromConnectionId('');setAutoCopyConfirm('');setModalOpen(true);}}><Plus size={16}/> Add connection</button></div>
    </div>

    {!gatewayUrl && <div className="callout warning db-gateway-warning"><AlertTriangle size={18}/><div><strong>Database Gateway is not configured.</strong><span> The management screen is ready, but external database operations require the separate server-side gateway. Deploy <code>services/database-gateway</code> and add <code>VITE_DATABASE_GATEWAY_URL</code> to the Bolt environment.</span></div></div>}
    {isDemo && <div className="callout warning"><AlertTriangle size={17}/> Demo mode is read-only here. Add and migrate real database connections only after signing in to the configured platform.</div>}

    <div className="db-manager-stats">
      <div className="db-manager-stat"><span><Database size={16}/> Saved connections</span><strong>{connections.length}</strong><small>Across database providers</small></div>
      <div className="db-manager-stat"><span><Activity size={16}/> Active jobs</span><strong>{activeJobs}</strong><small>Backup or migration tasks</small></div>
      <div className="db-manager-stat"><span><ShieldCheck size={16}/> Completed jobs</span><strong>{completedJobs}</strong><small>Completed successfully</small></div>
      <div className="db-manager-stat"><span><HardDrive size={16}/> Archive mode</span><strong>Encrypted</strong><small>Private object storage</small></div>
    </div>

    <div className="db-manager-tabs" role="tablist" aria-label="Database manager sections">
      <button className={activeTab === 'connections' ? 'active' : ''} onClick={() => setActiveTab('connections')}><Database size={15}/> Connections <span>{connections.length}</span></button>
      <button className={activeTab === 'migration' ? 'active' : ''} onClick={() => setActiveTab('migration')}><ArrowLeftRight size={15}/> Migration centre</button>
      <button className={activeTab === 'jobs' ? 'active' : ''} onClick={() => setActiveTab('jobs')}><Activity size={15}/> Job history <span>{jobs.length}</span></button>
    </div>

    {activeTab === 'connections' && <>
      <div className="content-card">
        <div className="card-heading"><div><h3>Registered database connections</h3><p>Credentials are encrypted by the server and are never sent back to the browser.</p></div><span className="record-count">{connections.length} configured</span></div>
        {loading ? <div className="table-loading"><span className="spinner"/>Loading registered connections…</div> : connections.length ? <div className="db-connection-list">
          {connections.map(connection => <div className="db-connection-card" key={connection.id}>
            <div className={`db-provider-icon ${connection.provider}`}><Database size={20}/></div>
            <div className="db-connection-main"><div className="db-connection-title"><strong>{connection.label}</strong><span className={`db-provider-pill ${connection.provider}`}>{providerNames[connection.provider]}</span><span className={`status-chip ${connection.is_active ? 'active' : 'inactive'}`}>{connection.is_active ? 'Active' : 'Inactive'}</span></div><div className="db-connection-meta">{connection.host}:{connection.port} · {connection.database_name} · {connection.schema_name} · {connection.connection_role}</div><div className="db-connection-meta">{connection.last_test_at ? `Last tested ${new Date(connection.last_test_at).toLocaleString('en-IN')} · ${connection.last_test_status ?? 'Unknown'}` : 'Not tested yet'} {connection.secret_configured ? '· Credentials encrypted' : '· Credentials missing'}</div></div>
            <div className="db-connection-actions"><button className="button secondary small" onClick={() => editConnection(connection)}><KeyRound size={14}/> Edit</button><button className="button secondary small" onClick={() => void testSaved(connection)} disabled={testingId === connection.id}>{testingId === connection.id ? <LoaderCircle size={14} className="spin"/> : <Unplug size={14}/>} Test</button><button className="button secondary small" onClick={() => void startBackup(connection)} disabled={busyJob}><HardDrive size={14}/> Backup</button><button className="icon-button danger-icon" onClick={() => void deleteConnection(connection)} title="Remove connection"><Trash2 size={15}/></button></div>
          </div>)}
        </div> : <div className="db-empty"><div><Database size={25}/></div><strong>No database connections configured</strong><p>Add your primary Supabase database and any secondary backup or migration destinations.</p><button className="button primary" onClick={() => setModalOpen(true)}><Plus size={15}/> Add first connection</button></div>}
      </div>
      <div className="db-provider-grid">
        <div className="db-provider-note"><div className="db-provider-pill supabase">Supabase</div><strong>Primary application platform</strong><p>Current runtime uses Supabase Auth, PostgREST, RLS and Storage. Keep a Supabase destination for a like-for-like application cutover.</p></div>
        <div className="db-provider-note"><div className="db-provider-pill neon">Neon</div><strong>PostgreSQL-compatible target</strong><p>Schema and data copies are PostgreSQL-to-PostgreSQL. A separate API and authentication adapter is required before switching the live app to Neon.</p></div>
        <div className="db-provider-note"><div className="db-provider-pill postgresql">PostgreSQL</div><strong>Native database target</strong><p>Native PostgreSQL tools preserve database structures more faithfully than generic CSV exports, subject to managed-service restrictions.</p></div>
        <div className="db-provider-note"><div className="db-provider-pill mysql">MySQL</div><strong>Separate engine adapter</strong><p>MySQL connections support testing, native backups and MySQL-to-MySQL copies. Cross-engine DMS cutover needs explicit schema, data-type, routine and permission conversion.</p></div>
      </div>
    </>}

    {activeTab === 'migration' && <div className="db-migration-layout">
      <div className="content-card">
        <div className="card-heading"><div><h3>Schema and data migration</h3><p>Clone within the same database engine family: PostgreSQL to PostgreSQL or MySQL to MySQL.</p></div><span className="status-chip pending">Destructive on target</span></div>
        <form className="db-migration-form" onSubmit={startMigration}>
          <label className="form-field"><span>Source connection *</span><select value={sourceId} onChange={e => setSourceId(e.target.value)} required><option value="">Select source</option>{connections.filter(c=>['source','both'].includes(c.connection_role)).map(c=><option key={c.id} value={c.id}>{c.label} · {c.provider.toUpperCase()} · {c.database_name}</option>)}</select></label>
          <div className="db-migration-arrow"><ArrowDownToLine size={20}/><span>Schema + data copy</span></div>
          <label className="form-field"><span>Destination connection *</span><select value={targetId} onChange={e => {setTargetId(e.target.value);setConfirmDatabase('');}} required><option value="">Select destination</option>{connections.filter(c=>c.id!==sourceId&&['target','both'].includes(c.connection_role)).map(c=><option key={c.id} value={c.id}>{c.label} · {c.provider.toUpperCase()} · {c.database_name}</option>)}</select></label>
          <div className="callout warning"><AlertTriangle size={17}/><span>The native migration replaces matching target objects. PostgreSQL-to-PostgreSQL copies the selected schema; MySQL-to-MySQL copies the configured database. Take a separate target backup first. For PostgreSQL, target Auth user IDs already referenced by the app must exist before migration; Auth passwords/users, Storage objects, Edge Functions, API keys, project settings and external integrations are not copied by this job.</span></div>
          <label className="form-field"><span>Type the destination database name to confirm *</span><input value={confirmDatabase} onChange={e=>setConfirmDatabase(e.target.value)} placeholder={selectedTarget?.database_name ?? 'Destination database name'} required disabled={!selectedTarget}/></label>
          <button className="button primary" type="submit" disabled={busyJob || !sourceId || !targetId || !compatibleMigration || !selectedTarget || confirmDatabase !== selectedTarget.database_name}><ArrowLeftRight size={15}/> {busyJob ? 'Queueing migration…' : 'Start schema + data migration'}</button>
          {!compatibleMigration && (sourceId || targetId) && <p className="form-note">Select PostgreSQL-family to PostgreSQL-family or MySQL to MySQL. Other providers are connection-test only.</p>}
        </form>
      </div>
      <div className="content-card db-migration-checklist"><h3>Cutover checklist</h3><p>Do not point the live app at a new database until every required service has been migrated and tested.</p>
        {['Database schema, indexes, constraints and table data','Sequences, functions and triggers compatibility','Auth users, provider settings and session behavior','Storage buckets and actual file objects','Edge Functions, secrets and scheduled jobs','RLS policies, roles, grants and API exposure','Invoice numbering, financial totals and opening balances','User acceptance test and rollback backup'].map((item,i)=><div key={item}><span>{i+1}</span><p>{item}</p><em>{i<2?'Database copy':'Separate validation'}</em></div>)}
      </div>
    </div>}

    {activeTab === 'jobs' && <div className="content-card">
      <div className="card-heading"><div><h3>Backup and migration jobs</h3><p>Job status refreshes automatically while this page is open.</p></div><span className="record-count">{jobs.length} jobs</span></div>
      {loading ? <div className="table-loading"><span className="spinner"/>Loading job history…</div> : <div className="table-scroll"><table className="data-table"><thead><tr><th>Job</th><th>Status</th><th>Progress</th><th>Tables</th><th>Rows</th><th>Started</th><th>Result</th></tr></thead><tbody>
        {jobs.map(job=><tr key={job.id}><td><strong>{jobLabels[job.job_type] ?? job.job_type}</strong><small className="db-job-id">{job.id.slice(0,8)}</small></td><td><span className={`status-chip ${job.status}`}>{job.status}</span></td><td><div className="db-progress"><i style={{width:`${Math.max(0,Math.min(100,job.progress_percent ?? 0))}%`}}/></div><small>{job.progress_percent ?? 0}%</small></td><td>{job.tables_processed ? job.tables_processed : '—'}</td><td>{job.rows_processed ? Number(job.rows_processed).toLocaleString('en-IN') : '—'}</td><td>{job.started_at ? new Date(job.started_at).toLocaleString('en-IN') : new Date(job.created_at).toLocaleString('en-IN')}</td><td>{job.status === 'completed' && job.job_type === 'backup' ? <button className="button secondary small" onClick={()=>void downloadBackup(job.id)}><ArrowDownToLine size={13}/> Download</button> : job.error_message ? <span className="db-error-text" title={job.error_message}>{job.error_message}</span> : job.result?.message ?? '—'}</td></tr>)}
        {!jobs.length&&<tr><td colSpan={7} className="muted-cell">No database jobs have been run yet.</td></tr>}
      </tbody></table></div>}
    </div>}

    {modalOpen && <div className="modal-backdrop" onMouseDown={e=>{if(e.target===e.currentTarget)setModalOpen(false);}}><div className="modal-card db-connection-modal">
      <div className="modal-header"><div><h3>{editingConnectionId ? 'Edit database connection' : 'Add database connection'}</h3><p>Connection secrets are sent directly to the gateway over HTTPS and encrypted at rest.</p></div><button className="icon-button" onClick={()=>{setModalOpen(false);setEditingConnectionId('');setInitialCopy(false);setCopyFromConnectionId('');setAutoCopyConfirm('');}}><X size={18}/></button></div>
      <form onSubmit={saveConnection}>
        <div className="modal-body"><div className="form-grid">
          <label className="form-field"><span>Connection name *</span><input value={draft.label} onChange={e=>setDraft({...draft,label:e.target.value})} placeholder="Primary production database" required/></label>
          <label className="form-field"><span>Database provider *</span><select value={draft.provider} onChange={e=>changeProvider(e.target.value as Provider)}><option value="supabase">Supabase</option><option value="neon">Neon</option><option value="postgresql">PostgreSQL</option><option value="mysql">MySQL</option><option value="mariadb">MariaDB</option><option value="mongodb">MongoDB</option><option value="sqlserver">Microsoft SQL Server</option><option value="oracle">Oracle Database</option><option value="redis">Redis</option></select></label>
          <label className="form-field"><span>Host *</span><input value={draft.host} onChange={e=>setDraft({...draft,host:e.target.value})} placeholder="db.example.com" required/></label>
          <label className="form-field"><span>Port *</span><input value={draft.port} onChange={e=>setDraft({...draft,port:e.target.value})} type="number" min="1" max="65535" required/></label>
          <label className="form-field"><span>Database name *</span><input value={draft.database_name} onChange={e=>setDraft({...draft,database_name:e.target.value})} required/></label>
          <label className="form-field"><span>Schema name *</span><input value={draft.schema_name} onChange={e=>setDraft({...draft,schema_name:e.target.value})} required/></label>
          <label className="form-field"><span>Database username *</span><input value={draft.username} onChange={e=>setDraft({...draft,username:e.target.value})} autoComplete="off" required/></label>
          <label className="form-field"><span>{editingConnectionId ? 'New password (optional)' : 'Password *'}</span><input type="password" value={draft.password} onChange={e=>setDraft({...draft,password:e.target.value})} autoComplete="new-password" placeholder={editingConnectionId ? 'Leave blank to keep the existing password' : 'Database password'} required={!editingConnectionId && draft.provider !== 'redis'}/></label>
          <label className="form-field"><span>SSL mode</span><select value={draft.ssl_mode} onChange={e=>setDraft({...draft,ssl_mode:e.target.value as Draft['ssl_mode']})}><option value="require">Require SSL</option><option value="verify-full">Verify certificate</option><option value="disable">Disable SSL (not recommended)</option></select></label>
          <label className="form-field"><span>Connection purpose</span><select value={draft.connection_role} onChange={e=>{setDraft({...draft,connection_role:e.target.value as Draft['connection_role']});if(e.target.value==='source')setInitialCopy(false);}}><option value="both">Source and destination</option><option value="source">Backup / source only</option><option value="target">Migration destination only</option></select></label>
        </div>
        {!editingConnectionId && ['target','both'].includes(draft.connection_role) && initialCopySources.length > 0 && <div className="db-auto-copy-panel">
          <label className="checkbox-field"><input type="checkbox" checked={initialCopy} onChange={e=>{setInitialCopy(e.target.checked);if(!e.target.checked){setCopyFromConnectionId('');setAutoCopyConfirm('');}}}/><span><strong>Automatically queue the initial schema + data copy after this connection is saved</strong><small>This runs only after the connection test succeeds. Existing matching objects on the destination may be replaced.</small></span></label>
          {initialCopy && <><label className="form-field"><span>Copy data from existing connection *</span><select value={copyFromConnectionId} onChange={e=>setCopyFromConnectionId(e.target.value)} required><option value="">Select source database</option>{initialCopySources.map(c=><option key={c.id} value={c.id}>{c.label} · {providerNames[c.provider]} · {c.database_name}</option>)}</select></label><label className="form-field"><span>Type the destination database name to confirm initial copy *</span><input value={autoCopyConfirm} onChange={e=>setAutoCopyConfirm(e.target.value)} placeholder={draft.database_name} required/></label></>}
        </div>}
        <div className="db-secret-note"><KeyRound size={16}/><span>Password is encrypted with AES-256-GCM in the gateway before it is stored. The app never displays or reads back the saved password.</span></div>
        {draft.provider !== 'supabase' && <div className="callout warning"><CircleHelp size={17}/><span>{['supabase','neon','postgresql'].includes(draft.provider) ? 'PostgreSQL-family native backups and same-family migrations are available. Live DMS cutover still requires the Supabase-compatible authentication and API layer.' : ['mysql','mariadb'].includes(draft.provider) ? 'MySQL has native backup and same-family migration. MariaDB is currently connection-test only.' : 'This provider is currently supported for secure connection storage and live connection testing only. Native backup, restore and migration will be enabled after provider-specific runners are implemented and tested.'}</span></div>}
        </div>
        <div className="modal-footer"><button type="button" className="button secondary" onClick={()=>void testDraft()} disabled={saving}><Unplug size={15}/> Test connection</button><button type="button" className="button ghost" onClick={()=>{setModalOpen(false);setEditingConnectionId('');setInitialCopy(false);setCopyFromConnectionId('');setAutoCopyConfirm('');}}>Cancel</button><button type="submit" className="button primary" disabled={saving || (initialCopy && (!copyFromConnectionId || autoCopyConfirm !== draft.database_name))}>{saving?<LoaderCircle size={15} className="spin"/>:<Check size={15}/>} {editingConnectionId ? 'Update connection' : 'Save connection'}</button></div>
      </form>
    </div></div>}
  </div>;
}
