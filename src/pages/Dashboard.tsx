import { useEffect, useState } from 'react';
import { ArrowDownRight, ArrowUpRight, Boxes, CalendarCheck, ClipboardList, IndianRupee, MapPinned, Package, ReceiptText, ShoppingCart, Store, Truck, Users } from 'lucide-react';
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis, BarChart, Bar } from 'recharts';
import { useAuth } from '../auth/AuthProvider';
import { supabase } from '../lib/supabase';
import { rowsForDemo } from '../lib/demo';

const trend = [
  { month: 'Jul', sales: 2.4, collections: 1.8 }, { month: 'Aug', sales: 2.9, collections: 2.1 },
  { month: 'Sep', sales: 3.2, collections: 2.8 }, { month: 'Oct', sales: 3.0, collections: 2.6 },
  { month: 'Nov', sales: 3.8, collections: 3.2 }, { month: 'Dec', sales: 4.4, collections: 3.7 },
];

export default function Dashboard() {
  const { user, activeOrganization, organizations } = useAuth();
  const [metrics, setMetrics] = useState({ sales: 0, orders: 0, customers: 0, products: 0, deliveries: 0, outstanding: 0, visits: 0, receipts: 0 });
  const [recentInvoices, setRecentInvoices] = useState<any[]>([]);
  const [recentOrders, setRecentOrders] = useState<any[]>([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    let cancelled = false;
    const load = async () => {
      setLoading(true);
      try {
        if (user?.isDemo) {
          const inv = rowsForDemo('invoices'); const ord = rowsForDemo('orders'); const led = rowsForDemo('customer_ledger_entries');
          if (!cancelled) {
            setMetrics({ sales: inv.reduce((s, r) => s + Number(r.grand_total || 0), 0), orders: ord.length, customers: rowsForDemo('customers').length, products: rowsForDemo('products').length, deliveries: rowsForDemo('deliveries').length, outstanding: led.reduce((s, r) => s + Number(r.debit || 0) - Number(r.credit || 0), 0), visits: rowsForDemo('visit_logs').length, receipts: rowsForDemo('payment_receipts').length });
            setRecentInvoices(inv); setRecentOrders(ord);
          }
        } else if (supabase) {
          const orgFilter = activeOrganization?.id;
          const queryCount = async (table: string) => {
            let q = supabase!.from(table).select('*', { count: 'exact', head: true });
            if (orgFilter) q = q.eq('organization_id', orgFilter);
            const { count, error } = await q; if (error) throw error; return count ?? 0;
          };
          const queryRows = async (table: string, order: string, limit = 6) => {
            let q = supabase!.from(table).select('*').order(order, { ascending: false }).limit(limit);
            if (orgFilter) q = q.eq('organization_id', orgFilter);
            const { data, error } = await q; if (error) throw error; return data ?? [];
          };
          const [orders, customers, products, deliveries, visits, receipts, invoices, ledger] = await Promise.all([
            queryCount('orders'), queryCount('customers'), queryCount('products'), queryCount('deliveries'), queryCount('visit_logs'), queryCount('payment_receipts'), queryRows('invoices', 'invoice_date'), queryRows('customer_ledger_entries', 'entry_date', 1000),
          ]);
          const outstanding = ledger.reduce((s: number, r: any) => s + Number(r.debit || 0) - Number(r.credit || 0), 0);
          if (!cancelled) {
            setMetrics({ sales: invoices.reduce((s: number, r: any) => s + Number(r.grand_total || 0), 0), orders, customers, products: await queryCount('products'), deliveries, outstanding, visits, receipts });
            setRecentInvoices(invoices.slice(0, 5)); setRecentOrders(await queryRows('orders', 'created_at', 5));
          }
        }
      } catch (error) { console.error('Dashboard load failed', error); }
      finally { if (!cancelled) setLoading(false); }
    };
    void load(); return () => { cancelled = true; };
  }, [activeOrganization?.id, user?.isDemo]);

  const isGlobal = user?.isGlobalAdmin;
  return <div className="dashboard-page">
    <div className="page-heading-row dashboard-heading">
      <div><div className="eyebrow">BUSINESS OVERVIEW</div><h1>Good morning, {user?.name.split(' ')[0] ?? 'there'}</h1><p>{isGlobal ? 'A consolidated view of your distribution businesses.' : `${activeOrganization?.display_name ?? 'Your company'} · Daily business overview`}</p></div>
      <div className="date-chip"><CalendarCheck size={15} />{new Date().toLocaleDateString('en-IN', { weekday: 'long', day: '2-digit', month: 'short', year: 'numeric' })}</div>
    </div>
    {user?.isDemo && <div className="demo-banner"><span className="demo-dot" /><div><strong>Interactive demo workspace</strong><span>Sample figures are illustrative. Connect Supabase to load live company data.</span></div></div>}
    {isGlobal && <div className="global-summary"><div className="global-summary-icon"><Users size={20} /></div><div><strong>{organizations.length} business workspace{organizations.length === 1 ? '' : 's'}</strong><span>Global Super Admin access · Cross-company administration enabled</span></div><span className="global-access-pill">GLOBAL ACCESS</span></div>}
    <div className="kpi-grid">
      <Kpi label="Invoiced Sales" value={currency(metrics.sales)} icon={IndianRupee} tone="blue" foot="Posted invoices" loading={loading} />
      <Kpi label="Sales Orders" value={metrics.orders.toLocaleString('en-IN')} icon={ShoppingCart} tone="violet" foot="All order statuses" loading={loading} />
      <Kpi label="Active Customers" value={metrics.customers.toLocaleString('en-IN')} icon={Store} tone="green" foot="Customer accounts" loading={loading} />
      <Kpi label="SKU Portfolio" value={metrics.products.toLocaleString('en-IN')} icon={Package} tone="amber" foot="Product master" loading={loading} />
    </div>
    <div className="dashboard-grid main-charts">
      <section className="content-card chart-card"><div className="card-heading"><div><h3>Sales & collection trend</h3><p>Illustrative monthly view · ₹ lakh</p></div><span className="chart-legend"><i className="legend-blue" /> Sales <i className="legend-green" /> Collections</span></div><div className="chart-wrap"><ResponsiveContainer width="100%" height="100%"><AreaChart data={trend} margin={{ top: 10, right: 12, left: -12, bottom: 0 }}><defs><linearGradient id="salesFill" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#387fe0" stopOpacity={0.22} /><stop offset="95%" stopColor="#387fe0" stopOpacity={0} /></linearGradient><linearGradient id="collectionFill" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stopColor="#22a879" stopOpacity={0.18} /><stop offset="95%" stopColor="#22a879" stopOpacity={0} /></linearGradient></defs><CartesianGrid strokeDasharray="3 3" vertical={false} stroke="#e8edf4" /><XAxis dataKey="month" axisLine={false} tickLine={false} tick={{ fill: '#8793a6', fontSize: 11 }} /><YAxis axisLine={false} tickLine={false} tick={{ fill: '#8793a6', fontSize: 11 }} /><Tooltip contentStyle={{ borderRadius: 12, border: '1px solid #e6ebf2', fontSize: 12 }} /><Area type="monotone" dataKey="sales" stroke="#387fe0" strokeWidth={2.4} fill="url(#salesFill)" /><Area type="monotone" dataKey="collections" stroke="#22a879" strokeWidth={2.2} fill="url(#collectionFill)" /></AreaChart></ResponsiveContainer></div></section>
      <section className="content-card performance-card"><div className="card-heading"><div><h3>Operations snapshot</h3><p>Current activity</p></div><span className="soft-icon blue"><Activity size={17} /></span></div><div className="ops-list"><Operation label="Deliveries" value={metrics.deliveries} icon={Truck} tone="orange" /><Operation label="Outlet visits" value={metrics.visits} icon={MapPinned} tone="blue" /><Operation label="Payment receipts" value={metrics.receipts} icon={ReceiptText} tone="green" /></div><div className="outstanding-card"><div><span>Customer net outstanding</span><strong>{currency(metrics.outstanding)}</strong></div><div className="outstanding-icon"><WalletIcon /></div></div></section>
    </div>
    <div className="dashboard-grid bottom-panels">
      <section className="content-card"><div className="card-heading"><div><h3>Recent invoices</h3><p>Latest posted billing activity</p></div><button className="text-button" onClick={() => window.dispatchEvent(new CustomEvent('dms:navigate', { detail: 'billing' }))}>View all</button></div><div className="simple-list">{recentInvoices.length ? recentInvoices.map((r) => <div className="simple-list-row" key={r.id}><div className="list-avatar invoice"><ReceiptText size={16} /></div><div className="simple-list-main"><strong>{r.invoice_no}</strong><span>{r.invoice_date} · {r.status}</span></div><strong className="list-amount">{currency(r.grand_total)}</strong></div>) : <EmptyRows label="No invoices available" />}</div></section>
      <section className="content-card"><div className="card-heading"><div><h3>Recent orders</h3><p>Latest field order submissions</p></div><button className="text-button" onClick={() => window.dispatchEvent(new CustomEvent('dms:navigate', { detail: 'orders' }))}>View all</button></div><div className="simple-list">{recentOrders.length ? recentOrders.map((r) => <div className="simple-list-row" key={r.id}><div className="list-avatar order"><ClipboardList size={16} /></div><div className="simple-list-main"><strong>{r.order_no}</strong><span>{r.order_date} · {r.status}</span></div><span className={`status-chip ${String(r.status).toLowerCase().replaceAll(' ', '-')}`}>{r.status}</span></div>) : <EmptyRows label="No orders available" />}</div></section>
    </div>
  </div>;
}

function Kpi({ label, value, icon: Icon, tone, foot, loading }: any) {
  return <div className="kpi-card"><div className={`kpi-icon ${tone}`}><Icon size={18} /></div><div className="kpi-label">{label}</div><div className="kpi-value">{loading ? <span className="skeleton-text" /> : value}</div><div className="kpi-foot"><span>{foot}</span><span className="kpi-neutral"><ArrowUpRight size={13} /> Live</span></div></div>;
}
function Operation({ label, value, icon: Icon, tone }: any) { return <div className="operation-row"><div className={`operation-icon ${tone}`}><Icon size={16} /></div><span>{label}</span><strong>{value.toLocaleString('en-IN')}</strong><span className="operation-trend"><ArrowDownRight size={13} /></span></div>; }
function EmptyRows({ label }: { label: string }) { return <div className="empty-small">{label}</div>; }
function WalletIcon() { return <Boxes size={20} />; }
function currency(value: number) { return `₹${Number(value || 0).toLocaleString('en-IN', { maximumFractionDigits: 0 })}`; }
