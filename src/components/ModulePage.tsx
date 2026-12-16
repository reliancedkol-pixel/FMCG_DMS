import { useEffect, useMemo, useState } from 'react';
import { Download, Edit3, FilePlus2, MoreHorizontal, Search, ShieldAlert, SlidersHorizontal, Trash2, X } from 'lucide-react';
import { toast } from 'sonner';
import { useAuth } from '../auth/AuthProvider';
import { supabase } from '../lib/supabase';
import { rowsForDemo } from '../lib/demo';
import { moduleConfigs } from '../lib/modules';
import type { FieldConfig, ModuleConfig } from '../lib/types';

type Row = Record<string, any> & { id: string };

export default function ModulePage({ moduleId }: { moduleId: string }) {
  const { activeOrganization, user, can } = useAuth();
  const config = moduleConfigs[moduleId];
  const [rows, setRows] = useState<Row[]>([]);
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState('');
  const [modalOpen, setModalOpen] = useState(false);
  const [editing, setEditing] = useState<Row | null>(null);
  const [saving, setSaving] = useState(false);

  const readOnly = Boolean(config?.readOnly);
  const canCreate = can(permissionFor(config, 'create')) || user?.isGlobalAdmin;
  const canEdit = can(permissionFor(config, 'edit')) || user?.isGlobalAdmin;
  const canDeactivate = can(permissionFor(config, 'deactivate')) || user?.isGlobalAdmin;

  const load = async () => {
    if (!config) return;
    setLoading(true);
    try {
      if (user?.isDemo) {
        setRows(rowsForDemo(config.table));
      } else if (supabase) {
        let query = supabase.from(config.table).select('*').order(config.sort || 'created_at', { ascending: false }).limit(300);
        if (config.table !== 'organizations') {
          if (!activeOrganization?.id) { setRows([]); setLoading(false); return; }
          query = query.eq('organization_id', activeOrganization.id);
        }
        const { data, error } = await query;
        if (error) throw error;
        setRows((data ?? []) as Row[]);
      } else setRows([]);
    } catch (error) {
      toast.error(error instanceof Error ? error.message : `Unable to load ${config.title}`);
    } finally { setLoading(false); }
  };

  useEffect(() => { void load(); }, [moduleId, activeOrganization?.id, user?.isDemo]);

  const filtered = useMemo(() => {
    const needle = search.trim().toLowerCase();
    if (!needle) return rows;
    return rows.filter((row) => config.columns.some((column) => String(row[column.key] ?? '').toLowerCase().includes(needle)));
  }, [rows, search, config]);

  if (!config) return <div className="empty-state"><h2>Module not found</h2><p>This module has not been configured.</p></div>;
  if (config.table !== 'organizations' && !activeOrganization && !user?.isGlobalAdmin) return <div className="empty-state"><ShieldAlert size={26} /><h2>No company assigned</h2><p>Ask the Global Super Admin to assign your account to a company.</p></div>;

  const openCreate = () => { setEditing(null); setModalOpen(true); };
  const openEdit = (row: Row) => { setEditing(row); setModalOpen(true); };

  const save = async (formData: Record<string, any>) => {
    setSaving(true);
    try {
      if (user?.isDemo) {
        const next = editing ? rows.map((r) => r.id === editing.id ? { ...r, ...formData } : r) : [{ id: `demo-${Date.now()}`, ...formData }, ...rows];
        setRows(next); toast.success(editing ? 'Record updated in demo workspace' : 'Record added to demo workspace');
      } else if (supabase) {
        const payload = { ...formData };
        if (config.table !== 'organizations') payload.organization_id = activeOrganization?.id;
        if (editing) {
          const { error } = await supabase.from(config.table).update(payload).eq('id', editing.id).eq(config.table === 'organizations' ? 'id' : 'organization_id', config.table === 'organizations' ? editing.id : activeOrganization?.id);
          if (error) throw error;
          toast.success('Record updated');
        } else {
          const { error } = await supabase.from(config.table).insert(payload);
          if (error) throw error;
          toast.success('Record created');
        }
      }
      setModalOpen(false); setEditing(null); await load();
    } catch (error) {
      toast.error(error instanceof Error ? error.message : 'Save failed');
    } finally { setSaving(false); }
  };

  const deactivate = async (row: Row) => {
    if (!confirm(`Deactivate ${row.name ?? row.display_name ?? row.code ?? row.sku ?? 'this record'}?`)) return;
    try {
      if (user?.isDemo) setRows(rows.map((r) => r.id === row.id ? { ...r, status: 'Inactive' } : r));
      else if (supabase) {
        if ('status' in row) {
          const { error } = await supabase.from(config.table).update({ status: 'Inactive' }).eq('id', row.id).eq('organization_id', config.table === 'organizations' ? row.id : activeOrganization?.id);
          if (error) throw error;
        } else throw new Error('This table has no status column. Keep the historical record and use an effective-to date instead.');
      }
      toast.success('Record deactivated'); await load();
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to deactivate record'); }
  };

  return (
    <div className="module-page">
      <div className="page-heading-row">
        <div><div className="eyebrow">MASTER DATA / OPERATIONS</div><h1>{config.title}</h1><p>{config.description}</p></div>
        <div className="heading-actions">
          <button className="button secondary" onClick={() => downloadCsv(config, filtered)}><Download size={16} /> Export CSV</button>
          {!readOnly && canCreate && <button className="button primary" onClick={openCreate}><FilePlus2 size={16} /> Add New</button>}
        </div>
      </div>
      <div className="content-card">
        <div className="table-toolbar">
          <div className="search-box"><Search size={16} /><input value={search} onChange={(e) => setSearch(e.target.value)} placeholder={`Search ${config.title.toLowerCase()}…`} /></div>
          <div className="table-toolbar-right"><span className="record-count">{filtered.length} records</span><button className="icon-button" onClick={() => void load()} title="Refresh"><SlidersHorizontal size={16} /></button></div>
        </div>
        {loading ? <div className="table-loading"><span className="spinner" />Loading records…</div> : filtered.length === 0 ? <div className="table-empty"><div className="empty-illustration"><FilePlus2 size={24} /></div><strong>No records found</strong><span>{search ? 'Try another search term.' : 'Create your first record to get started.'}</span>{!readOnly && canCreate && !search && <button className="button primary small" onClick={openCreate}>Add first record</button>}</div> : (
          <div className="table-scroll"><table className="data-table"><thead><tr>{config.columns.map((c) => <th key={c.key}>{c.label}</th>)}{!readOnly && <th className="action-col">Actions</th>}</tr></thead><tbody>{filtered.map((row) => <tr key={row.id}>{config.columns.map((column) => <td key={column.key}>{renderCell(row[column.key], column.format)}</td>)}{!readOnly && <td className="row-actions">{canEdit && <button className="icon-button" onClick={() => openEdit(row)} title="Edit"><Edit3 size={15} /></button>}{canDeactivate && <button className="icon-button danger-icon" onClick={() => void deactivate(row)} title="Deactivate"><Trash2 size={15} /></button>}<button className="icon-button" title="More"><MoreHorizontal size={16} /></button></td>}</tr>)}</tbody></table></div>
        )}
      </div>
      {modalOpen && <RecordModal config={config} initial={editing} saving={saving} onClose={() => setModalOpen(false)} onSave={save} />}
    </div>
  );
}

function RecordModal({ config, initial, saving, onClose, onSave }: { config: ModuleConfig; initial: Row | null; saving: boolean; onClose: () => void; onSave: (data: Record<string, any>) => void }) {
  const [values, setValues] = useState<Record<string, any>>(() => Object.fromEntries(config.fields.map((field) => [field.name, initial?.[field.name] ?? defaultValue(field)])));
  const update = (field: FieldConfig, value: any) => setValues((old) => ({ ...old, [field.name]: value }));
  const submit = (event: React.FormEvent) => {
    event.preventDefault();
    const payload: Record<string, any> = {};
    config.fields.forEach((field) => {
      const value = values[field.name];
      if (field.type === 'number') payload[field.name] = value === '' ? null : Number(value);
      else if (field.type === 'checkbox') payload[field.name] = Boolean(value);
      else payload[field.name] = value === '' ? null : value;
    });
    onSave(payload);
  };
  return <div className="modal-backdrop" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }}><div className="modal-card"><div className="modal-header"><div><div className="eyebrow">{initial ? 'UPDATE RECORD' : 'NEW RECORD'}</div><h2>{initial ? 'Edit' : 'Add'} {config.title.replace(/s$/, '')}</h2></div><button className="icon-button" onClick={onClose}><X size={19} /></button></div><form onSubmit={submit}><div className="modal-body"><div className="form-grid">{config.fields.map((field) => <label className={`form-field ${field.wide ? 'wide' : ''}`} key={field.name}><span>{field.label}{field.required && <i>*</i>}</span>{field.type === 'select' ? <select value={values[field.name] ?? ''} onChange={(e) => update(field, e.target.value)} required={field.required}><option value="">Select {field.label}</option>{(field.options ?? []).map((o) => <option value={o} key={o}>{o}</option>)}</select> : field.type === 'textarea' ? <textarea rows={3} value={values[field.name] ?? ''} onChange={(e) => update(field, e.target.value)} required={field.required} placeholder={field.placeholder} /> : field.type === 'checkbox' ? <div className="checkbox-field"><input type="checkbox" checked={Boolean(values[field.name])} onChange={(e) => update(field, e.target.checked)} /> Enabled</div> : <input type={field.type ?? 'text'} value={values[field.name] ?? ''} onChange={(e) => update(field, e.target.value)} required={field.required} placeholder={field.placeholder} readOnly={field.readOnly} step={field.type === 'number' ? '0.001' : undefined} />}</label>)}</div><div className="form-note">Fields marked * are required. Financial and historical transactions should be corrected through the designated workflow, not by editing posted records.</div></div><div className="modal-footer"><button className="button secondary" type="button" onClick={onClose}>Cancel</button><button className="button primary" type="submit" disabled={saving}>{saving ? 'Saving…' : initial ? 'Save Changes' : 'Create Record'}</button></div></form></div></div>;
}

function permissionFor(config: ModuleConfig, action: 'create' | 'edit' | 'deactivate') {
  const module = config.permission.split('.')[0];
  if (config.table === 'organizations') return 'organizations.manage';
  // These master tables deliberately expose one audited manage permission rather than
  // separate create/edit/deactivate grants in the feature catalogue.
  const manageOnly = new Set(['user_groups', 'user_types', 'roles', 'branches', 'territories', 'routes', 'beats', 'outlets', 'beat_outlets']);
  if (manageOnly.has(config.table)) {
    if (config.table === 'user_groups') return 'groups.manage';
    if (config.table === 'branches') return 'settings.manage';
    if (['user_types', 'roles'].includes(config.table)) return 'users.manage';
    if (['territories'].includes(config.table)) return 'territories.manage';
    if (['routes'].includes(config.table)) return 'routes.manage';
    if (['beats'].includes(config.table)) return 'beats.manage';
    return 'outlets.manage';
  }
  if (action === 'create') return `${module}.create`;
  if (action === 'edit') return `${module}.edit`;
  return `${module}.deactivate`;
}

function defaultValue(field: FieldConfig) {
  if (field.type === 'checkbox') return false;
  if (field.name === 'status') return 'Active';
  if (field.name === 'unit') return 'PCS';
  if (field.name === 'financial_year_start_month') return 4;
  if (field.name === 'effective_from') return new Date().toISOString().slice(0, 10);
  return '';
}

function renderCell(value: any, format?: string) {
  if (value === null || value === undefined || value === '') return <span className="muted-cell">—</span>;
  if (format === 'currency') return <strong className="numeric-cell">₹{Number(value).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}</strong>;
  if (format === 'percent') return `${Number(value).toLocaleString('en-IN')}%`;
  if (format === 'date') return new Date(value).toLocaleDateString('en-IN');
  if (format === 'status') return <span className={`status-chip ${String(value).toLowerCase().replaceAll(' ', '-')}`}>{value}</span>;
  if (String(value).length > 38) return <span title={String(value)}>{String(value).slice(0, 35)}…</span>;
  return String(value);
}

function downloadCsv(config: ModuleConfig, rows: Row[]) {
  const headers = config.columns.map((c) => c.label);
  const lines = [headers, ...rows.map((row) => config.columns.map((c) => row[c.key] ?? ''))];
  const csv = lines.map((line) => line.map((v) => `"${String(v).replaceAll('"', '""')}"`).join(',')).join('\r\n');
  const url = URL.createObjectURL(new Blob([`\uFEFF${csv}`], { type: 'text/csv;charset=utf-8;' }));
  const link = document.createElement('a'); link.href = url; link.download = `${config.id}.csv`; link.click(); URL.revokeObjectURL(url);
}
