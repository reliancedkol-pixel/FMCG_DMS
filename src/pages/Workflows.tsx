import { useEffect, useMemo, useState } from 'react';
import { Archive, BadgeCheck, Boxes, CalendarDays, ClipboardCheck, Download, FileSpreadsheet, FileText, MapPin, Plus, RefreshCw, Search, ShieldCheck, UploadCloud, XCircle } from 'lucide-react';
import { toast } from 'sonner';
import * as XLSX from 'xlsx';
import Papa from 'papaparse';
import { useAuth } from '../auth/AuthProvider';
import { supabase } from '../lib/supabase';
import { demoRows, rowsForDemo } from '../lib/demo';

const money = (v: number) => `₹${Number(v || 0).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`;
const dateToday = () => new Date().toISOString().slice(0, 10);
const makeNo = (prefix: string) => `${prefix}-${new Date().toISOString().slice(2, 10).replaceAll('-', '')}-${Math.floor(1000 + Math.random() * 9000)}`;

function useRows(table: string, sort = 'created_at') {
  const { activeOrganization, user } = useAuth();
  const [rows, setRows] = useState<any[]>([]); const [loading, setLoading] = useState(true);
  const load = async () => {
    setLoading(true);
    try {
      if (user?.isDemo) setRows(rowsForDemo(table));
      else if (supabase && activeOrganization?.id) {
        const { data, error } = await supabase.from(table).select('*').eq('organization_id', activeOrganization.id).order(sort, { ascending: false }).limit(500);
        if (error) throw error; setRows(data ?? []);
      } else setRows([]);
    } catch (e) { toast.error(e instanceof Error ? e.message : `Unable to load ${table}`); }
    finally { setLoading(false); }
  };
  useEffect(() => { void load(); }, [table, activeOrganization?.id, user?.isDemo]);
  return { rows, setRows, loading, reload: load };
}

function PageHeading({ eyebrow, title, description, action }: { eyebrow: string; title: string; description: string; action?: React.ReactNode }) {
  return <div className="page-heading-row"><div><div className="eyebrow">{eyebrow}</div><h1>{title}</h1><p>{description}</p></div>{action && <div className="heading-actions">{action}</div>}</div>;
}
function WorkflowTable({ columns, rows, loading, empty = 'No records found', actions }: { columns: { key: string; label: string; format?: string }[]; rows: any[]; loading: boolean; empty?: string; actions?: (row: any) => React.ReactNode }) {
  if (loading) return <div className="table-loading"><span className="spinner" />Loading records…</div>;
  if (!rows.length) return <div className="table-empty"><div className="empty-illustration"><FileText size={24} /></div><strong>{empty}</strong><span>Records will appear here as your team starts using the system.</span></div>;
  return <div className="table-scroll"><table className="data-table"><thead><tr>{columns.map((c) => <th key={c.key}>{c.label}</th>)}{actions && <th>Actions</th>}</tr></thead><tbody>{rows.map((row) => <tr key={row.id}>{columns.map((c) => <td key={c.key}>{formatCell(row[c.key], c.format)}</td>)}{actions && <td className="row-actions">{actions(row)}</td>}</tr>)}</tbody></table></div>;
}
function formatCell(value: any, format?: string) {
  if (value === null || value === undefined || value === '') return <span className="muted-cell">—</span>;
  if (format === 'money') return <strong className="numeric-cell">{money(value)}</strong>;
  if (format === 'date') return new Date(value).toLocaleDateString('en-IN');
  if (format === 'status') return <span className={`status-chip ${String(value).toLowerCase().replaceAll(' ', '-')}`}>{value}</span>;
  if (format === 'percent') return `${value}%`;
  if (format === 'profile') return <span><strong>{value?.full_name ?? '—'}</strong><small className="table-cell-sub">{value?.email ?? ''}</small></span>;
  if (format === 'role') return <span className="status-chip">{value?.name ?? '—'}</span>;
  return String(value).length > 42 ? <span title={String(value)}>{String(value).slice(0, 39)}…</span> : String(value);
}
function Modal({ title, onClose, children, onSubmit, submitText = 'Save', busy = false }: { title: string; onClose: () => void; children: React.ReactNode; onSubmit?: (e: React.FormEvent) => void; submitText?: string; busy?: boolean }) {
  return <div className="modal-backdrop" onMouseDown={(e) => { if (e.target === e.currentTarget) onClose(); }}><div className="modal-card"><div className="modal-header"><div><div className="eyebrow">WORKFLOW</div><h2>{title}</h2></div><button className="icon-button" onClick={onClose}><XCircle size={19} /></button></div>{onSubmit ? <form onSubmit={onSubmit}><div className="modal-body">{children}</div><div className="modal-footer"><button className="button secondary" type="button" onClick={onClose}>Cancel</button><button className="button primary" disabled={busy}>{busy ? 'Processing…' : submitText}</button></div></form> : <div className="modal-body">{children}</div>}</div></div>;
}
function Field({ label, value, onChange, type = 'text', required = false, options, placeholder }: any) {
  return <label className="form-field"><span>{label}{required && <i>*</i>}</span>{options ? <select value={value} onChange={(e) => onChange(e.target.value)} required={required}><option value="">Select {label}</option>{options.map((o: any) => <option value={o.value ?? o} key={o.value ?? o}>{o.label ?? o}</option>)}</select> : <input type={type} value={value} onChange={(e) => onChange(e.target.value)} required={required} placeholder={placeholder} step={type === 'number' ? '0.001' : undefined} />}</label>;
}

export function OrdersPage() {
  const { rows, loading, reload } = useRows('orders', 'created_at');
  const { activeOrganization, user, can } = useAuth();
  const [open, setOpen] = useState(false); const [busy, setBusy] = useState(false);
  const [customers, setCustomers] = useState<any[]>([]); const [outlets, setOutlets] = useState<any[]>([]); const [products, setProducts] = useState<any[]>([]);
  const [customerId, setCustomerId] = useState(''); const [outletId, setOutletId] = useState(''); const [remarks, setRemarks] = useState(''); const [deliveryDate, setDeliveryDate] = useState('');
  const [line, setLine] = useState({ product_id: '', quantity: '1', free_quantity: '0' }); const [cart, setCart] = useState<any[]>([]);
  const canApprove = can('orders.approve') || user?.isGlobalAdmin;
  const openOrder = async () => {
    if (user?.isDemo) { setCustomers(rowsForDemo('customers')); setOutlets(rowsForDemo('outlets')); setProducts(rowsForDemo('products')); }
    else if (supabase && activeOrganization?.id) {
      const [c, o, p] = await Promise.all([
        supabase.from('customers').select('id,name,customer_code').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
        supabase.from('outlets').select('id,name,customer_id').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
        supabase.from('products').select('id,sku,name,base_rate,mrp,gst_rate').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
      ]);
      if (c.error || o.error || p.error) { toast.error(c.error?.message || o.error?.message || p.error?.message || 'Unable to load order masters'); return; }
      setCustomers(c.data ?? []); setOutlets(o.data ?? []); setProducts(p.data ?? []);
    }
    setCart([]); setCustomerId(''); setOutletId(''); setRemarks(''); setOpen(true);
  };
  const addLine = () => {
    if (!line.product_id || Number(line.quantity) <= 0) return toast.error('Select a product and valid quantity');
    const product = products.find((p) => p.id === line.product_id); if (!product) return;
    setCart((old) => [...old, { product_id: product.id, sku: product.sku, name: product.name, rate: product.base_rate, mrp: product.mrp, quantity: Number(line.quantity), free_quantity: Number(line.free_quantity) }]);
    setLine({ product_id: '', quantity: '1', free_quantity: '0' });
  };
  const submit = async (e: React.FormEvent) => {
    e.preventDefault(); if (!customerId || !outletId || !cart.length) return toast.error('Select a customer, outlet and at least one product');
    setBusy(true);
    try {
      if (user?.isDemo) toast.success('Demo order submitted');
      else if (supabase && activeOrganization?.id) {
        const { error } = await supabase.rpc('submit_sales_order', {
          p_organization_id: activeOrganization.id, p_order_no: makeNo('SO'), p_customer_id: customerId, p_outlet_id: outletId,
          p_requested_delivery_date: deliveryDate || null, p_remarks: remarks,
          p_lines: cart.map((l) => ({ product_id: l.product_id, quantity: l.quantity, free_quantity: l.free_quantity, tax_mode: 'Exclusive' })),
        });
        if (error) throw error;
        toast.success('Order submitted for Sub-admin approval');
      }
      setOpen(false); await reload();
    } catch (err) { toast.error(err instanceof Error ? err.message : 'Unable to submit order'); }
    finally { setBusy(false); }
  };
  const approve = async (row: any, decision: 'approve' | 'reject') => {
    if (user?.isDemo) { toast.success(`Demo order ${decision}d`); return; }
    if (!supabase) return;
    const remarks = prompt(`${decision === 'approve' ? 'Approval' : 'Rejection'} remarks (optional):`) ?? '';
    const { error } = await supabase.rpc('approve_sales_order', { p_order_id: row.id, p_decision: decision, p_remarks: remarks });
    if (error) toast.error(error.message); else { toast.success(`Order ${decision}d`); await reload(); }
  };
  return <div className="module-page"><PageHeading eyebrow="SALES & ORDER PROCESSING" title="Sales Orders" description="Salesman order submissions, Sub-admin review and stock reservation on approval." action={<button className="button primary" onClick={() => void openOrder()}><Plus size={16} /> New Order</button>} />
    <div className="summary-strip"><Summary label="Total orders" value={rows.length} /><Summary label="Pending review" value={rows.filter((r) => r.status === 'Submitted' || r.status === 'Under Review').length} tone="amber" /><Summary label="Approved" value={rows.filter((r) => r.status === 'Approved').length} tone="green" /><Summary label="Billed" value={rows.filter((r) => r.status === 'Billed').length} tone="blue" /></div>
    <div className="content-card"><div className="table-toolbar"><div><strong>Order register</strong><span className="table-subtitle">Only approved orders can proceed to GST billing.</span></div><button className="icon-button" onClick={() => void reload()}><RefreshCw size={16} /></button></div>
      <WorkflowTable loading={loading} rows={rows} columns={[{ key: 'order_no', label: 'Order No.' }, { key: 'order_date', label: 'Order Date', format: 'date' }, { key: 'customer_id', label: 'Customer ID' }, { key: 'outlet_id', label: 'Outlet ID' }, { key: 'salesman_id', label: 'Salesman' }, { key: 'grand_total', label: 'Est. Value', format: 'money' }, { key: 'status', label: 'Status', format: 'status' }]} actions={(row) => canApprove && row.status === 'Submitted' ? <><button className="button success tiny" onClick={() => void approve(row, 'approve')}>Approve</button><button className="button danger tiny" onClick={() => void approve(row, 'reject')}>Reject</button></> : <span className="muted-cell">—</span>} />
    </div>
    {open && <Modal title="Book a new sales order" onClose={() => setOpen(false)} onSubmit={submit} submitText="Submit order" busy={busy}><div className="form-grid"><Field label="Retailer / Customer" value={customerId} onChange={(v: string) => { setCustomerId(v); setOutletId(''); }} required options={customers.map((c) => ({ value: c.id, label: `${c.customer_code ?? ''} ${c.name}` }))} /><Field label="Outlet" value={outletId} onChange={setOutletId} required options={outlets.filter((o) => o.customer_id === customerId).map((o) => ({ value: o.id, label: o.name }))} /><Field label="Requested Delivery Date" type="date" value={deliveryDate} onChange={setDeliveryDate} /><Field label="Order Remarks" value={remarks} onChange={setRemarks} placeholder="Optional notes" /></div><div className="section-divider"><strong>Order items</strong><span>Approved pricing is resolved by the database.</span></div><div className="form-grid three"><Field label="Product" value={line.product_id} onChange={(v: string) => setLine((x) => ({ ...x, product_id: v }))} required options={products.map((p) => ({ value: p.id, label: `${p.sku} · ${p.name}` }))} /><Field label="Quantity" type="number" value={line.quantity} onChange={(v: string) => setLine((x) => ({ ...x, quantity: v }))} required /><Field label="Free Qty" type="number" value={line.free_quantity} onChange={(v: string) => setLine((x) => ({ ...x, free_quantity: v }))} /></div><button type="button" className="button secondary small add-line-button" onClick={addLine}><Plus size={15} /> Add item</button><div className="cart-lines">{cart.map((l, i) => <div key={`${l.product_id}-${i}`} className="cart-line"><div><strong>{l.sku} · {l.name}</strong><span>{l.quantity} paid + {l.free_quantity} free</span></div><strong>{money(l.rate * l.quantity)}</strong><button type="button" className="icon-button danger-icon" onClick={() => setCart((old) => old.filter((_, ix) => ix !== i))}><XCircle size={16} /></button></div>)}{!cart.length && <span className="muted-cell">No products added yet.</span>}</div></Modal>}
  </div>;
}

export function BillingPage() {
  const { rows: invoices, loading, reload } = useRows('invoices', 'invoice_date');
  const { rows: orders } = useRows('orders', 'created_at');
  const { activeOrganization, user, can } = useAuth();
  const canPostInvoice = can('billing.post') || user?.isGlobalAdmin;
  const [open, setOpen] = useState(false); const [busy, setBusy] = useState(false); const [orderId, setOrderId] = useState('');
  const [invoiceNo, setInvoiceNo] = useState(''); const [invoiceDate, setInvoiceDate] = useState(dateToday()); const [dueDate, setDueDate] = useState(''); const [place, setPlace] = useState(''); const [stateCode, setStateCode] = useState(''); const [series, setSeries] = useState<any[]>([]); const [seriesId, setSeriesId] = useState('');
  const readyOrders = orders.filter((o) => o.status === 'Approved');
  const newInvoice = async () => {
    if (user?.isDemo) { setOrderId('ord1'); setOpen(true); return; }
    if (!supabase || !activeOrganization) return;
    const { data, error } = await supabase.from('invoice_series').select('*').eq('organization_id', activeOrganization.id).eq('is_active', true).order('financial_year');
    if (error) toast.error(error.message); else { setSeries(data ?? []); setSeriesId(data?.[0]?.id ?? ''); }
    setOrderId(''); setInvoiceNo(''); setInvoiceDate(dateToday()); setDueDate(''); setPlace(''); setStateCode(''); setOpen(true);
  };
  const submit = async (e: React.FormEvent) => {
    e.preventDefault(); if (!orderId || !place || stateCode.length !== 2) return toast.error('Select approved order and valid place of supply state code');
    setBusy(true);
    try {
      if (user?.isDemo) toast.success('Demo invoice posted (sample GST record)');
      else if (supabase) {
        const { error } = await supabase.rpc('post_gst_invoice_from_order', { p_order_id: orderId, p_invoice_no: invoiceNo || null, p_invoice_date: invoiceDate, p_due_date: dueDate || null, p_place_of_supply: place, p_place_of_supply_state_code: stateCode, p_series_id: seriesId || null });
        if (error) throw error;
        toast.success('GST invoice posted. Stock dispatch and customer receivable were recorded.');
      }
      setOpen(false); await reload();
    } catch (err) { toast.error(err instanceof Error ? err.message : 'Invoice posting failed'); }
    finally { setBusy(false); }
  };
  const exportInvoices = () => exportCsv('invoices.csv', invoices);
  return <div className="module-page"><PageHeading eyebrow="COMMERCIAL / TAX" title="GST Billing & Invoices" description="Post GST invoices from approved orders. Invoice posting snapshots tax values, deducts dispatch stock and creates the customer receivable." action={<><button className="button secondary" onClick={exportInvoices}><Download size={16} /> Export</button>{canPostInvoice && <button className="button primary" onClick={() => void newInvoice()}><Plus size={16} /> Create Invoice</button>}</>} />
    <div className="summary-strip"><Summary label="Posted invoices" value={invoices.filter((i) => i.status === 'Posted').length} tone="green" /><Summary label="Total billed" value={money(invoices.reduce((s, i) => s + Number(i.grand_total || 0), 0))} tone="blue" /><Summary label="Orders ready to bill" value={readyOrders.length} tone="amber" /></div>
    <div className="content-card"><div className="table-toolbar"><div><strong>Invoice register</strong><span className="table-subtitle">Posted documents are immutable; use credit/debit notes or controlled cancellation for corrections.</span></div><button className="icon-button" onClick={() => void reload()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={invoices} columns={[{ key: 'invoice_no', label: 'Invoice No.' }, { key: 'invoice_date', label: 'Date', format: 'date' }, { key: 'customer_id', label: 'Customer ID' }, { key: 'taxable_value', label: 'Taxable', format: 'money' }, { key: 'cgst_amount', label: 'CGST', format: 'money' }, { key: 'sgst_amount', label: 'SGST', format: 'money' }, { key: 'igst_amount', label: 'IGST', format: 'money' }, { key: 'grand_total', label: 'Invoice Total', format: 'money' }, { key: 'status', label: 'Status', format: 'status' }]} /></div>
    {open && <Modal title="Post GST invoice" onClose={() => setOpen(false)} onSubmit={submit} submitText="Post invoice" busy={busy}><div className="callout info"><ShieldCheck size={18} /><span>Only approved orders can be invoiced. Posting will advance the selected invoice series and create inventory and ledger entries in one database transaction.</span></div><div className="form-grid"><Field label="Approved Order" value={orderId} onChange={setOrderId} required options={readyOrders.map((o) => ({ value: o.id, label: `${o.order_no} · ${o.customer_id}` }))} /><Field label="Invoice Series" value={seriesId} onChange={setSeriesId} options={series.map((s) => ({ value: s.id, label: `${s.prefix} · FY ${s.financial_year} · Next ${s.next_number}` }))} /><Field label="Manual Invoice Number (if no series)" value={invoiceNo} onChange={setInvoiceNo} placeholder="Only when no series is selected" /><Field label="Invoice Date" type="date" value={invoiceDate} onChange={setInvoiceDate} required /><Field label="Due Date" type="date" value={dueDate} onChange={setDueDate} /><Field label="Place of Supply" value={place} onChange={setPlace} required placeholder="e.g. Odisha" /><Field label="Place of Supply State Code" value={stateCode} onChange={setStateCode} required placeholder="e.g. 21" /></div><p className="form-note">GST classification uses the supplier state code and place-of-supply state code. Confirm these details before posting.</p></Modal>}
  </div>;
}

export function InventoryPage() {
  const { rows, loading, reload } = useRows('inventory_balances', 'updated_at'); const { activeOrganization, user } = useAuth();
  const [products, setProducts] = useState<any[]>([]); const [open, setOpen] = useState(false); const [productId, setProductId] = useState(''); const [qty, setQty] = useState(''); const [movement, setMovement] = useState('OPENING'); const [remarks, setRemarks] = useState(''); const [busy, setBusy] = useState(false);
  const loadProducts = async () => { if (user?.isDemo) setProducts(rowsForDemo('products')); else if (supabase && activeOrganization) { const { data } = await supabase.from('products').select('id,sku,name').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'); setProducts(data ?? []); } };
  const openAdjustment = async () => { await loadProducts(); setOpen(true); };
  const adjust = async (e: React.FormEvent) => { e.preventDefault(); if (!productId || Number(qty) === 0) return toast.error('Select product and non-zero quantity'); setBusy(true); try { if (user?.isDemo) toast.success('Demo stock movement recorded'); else if (supabase && activeOrganization) { const { error } = await supabase.rpc('adjust_inventory_stock', { p_organization_id: activeOrganization.id, p_product_id: productId, p_quantity: Number(qty), p_movement_type: movement, p_remarks: remarks, p_warehouse_id: null }); if (error) throw error; toast.success('Stock movement posted'); } setOpen(false); await reload(); } catch (err) { toast.error(err instanceof Error ? err.message : 'Stock adjustment failed'); } finally { setBusy(false); } };
  const [productNames, setProductNames] = useState<Record<string, string>>({});
  useEffect(() => { if (user?.isDemo) { const p = rowsForDemo('products'); setProductNames(Object.fromEntries(p.map((x) => [x.id, `${x.sku} · ${x.name}`]))); } else if (supabase && activeOrganization) { supabase.from('products').select('id,sku,name').eq('organization_id', activeOrganization.id).then(({ data }) => setProductNames(Object.fromEntries((data ?? []).map((x: any) => [x.id, `${x.sku} · ${x.name}`])))); } }, [activeOrganization?.id, user?.isDemo]);
  const totalAvailable = rows.reduce((s, r) => s + Number(r.available_qty || 0), 0); const totalReserved = rows.reduce((s, r) => s + Number(r.reserved_qty || 0), 0);
  return <div className="module-page"><PageHeading eyebrow="WAREHOUSE & STOCK CONTROL" title="Inventory Management" description="Simple SKU-wise stock balances, reservation, dispatch movements and controlled manual adjustments." action={<button className="button primary" onClick={() => void openAdjustment()}><Plus size={16} /> Stock Adjustment</button>} /><div className="summary-strip"><Summary label="SKU balances" value={rows.length} /><Summary label="Available units" value={totalAvailable.toLocaleString('en-IN')} tone="green" /><Summary label="Reserved units" value={totalReserved.toLocaleString('en-IN')} tone="amber" /></div><div className="content-card"><div className="table-toolbar"><div><strong>Stock by SKU</strong><span className="table-subtitle">Stock is reserved on order approval and deducted on invoice posting.</span></div><button className="icon-button" onClick={() => void reload()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={rows} columns={[{ key: 'product_id', label: 'Product / SKU' }, { key: 'opening_qty', label: 'Opening', format: 'money' }, { key: 'available_qty', label: 'Available' }, { key: 'reserved_qty', label: 'Reserved' }, { key: 'reorder_level', label: 'Reorder Level' }]} />{rows.length > 0 && <div className="table-footnote">Product names: {Object.keys(productNames).length} linked · Use the adjustment action for all stock movements.</div>}</div>{open && <Modal title="Stock movement / adjustment" onClose={() => setOpen(false)} onSubmit={adjust} submitText="Post movement" busy={busy}><div className="form-grid"><Field label="Product" value={productId} onChange={setProductId} options={products.map((p) => ({ value: p.id, label: `${p.sku} · ${p.name}` }))} required /><Field label="Quantity (+ in / − out)" type="number" value={qty} onChange={setQty} required /><Field label="Movement Type" value={movement} onChange={setMovement} options={['OPENING', 'PURCHASE_IN', 'ADJUSTMENT_IN', 'ADJUSTMENT_OUT', 'DAMAGE', 'EXPIRY', 'RETURN_IN']} required /><Field label="Remarks" value={remarks} onChange={setRemarks} /></div><p className="form-note">Negative adjustments cannot reduce available stock below reserved quantities. Every adjustment is written to the stock movement ledger.</p></Modal>}</div>;
}

export function DeliveryPage() {
  const { rows, loading, reload } = useRows('deliveries', 'delivery_date'); const { user } = useAuth();
  const [active, setActive] = useState<any | null>(null); const [lines, setLines] = useState<any[]>([]); const [busy, setBusy] = useState(false); const [recipient, setRecipient] = useState(''); const [remarks, setRemarks] = useState('');
  const open = async (delivery: any) => { setActive(delivery); if (user?.isDemo) { setLines([{ id: 'dl1', invoice_line_id: 'il1', ordered_qty: 12, delivered_qty: 0, returned_qty: 0, shortage_reason: '' }]); } else if (supabase) { const { data, error } = await supabase.from('delivery_lines').select('*').eq('delivery_id', delivery.id); if (error) return toast.error(error.message); setLines((data ?? []).map((x) => ({ ...x, delivered_qty: x.ordered_qty, returned_qty: 0 }))); } };
  const updateLine = (idx: number, key: string, value: any) => setLines((old) => old.map((x, i) => i === idx ? { ...x, [key]: value } : x));
  const confirm = async (e: React.FormEvent) => { e.preventDefault(); if (!active) return; setBusy(true); try { if (user?.isDemo) toast.success('Demo delivery confirmed'); else if (supabase) { const { error } = await supabase.rpc('confirm_delivery', { p_delivery_id: active.id, p_lines: lines.map((l) => ({ delivery_line_id: l.id, delivered_qty: Number(l.delivered_qty), returned_qty: Number(l.returned_qty), shortage_reason: l.shortage_reason || '' })), p_delivered_lat: null, p_delivered_lng: null, p_recipient_name: recipient, p_remarks: remarks }); if (error) throw error; toast.success('Delivery reconciled. Returned units were added back to stock.'); } setActive(null); await reload(); } catch (err) { toast.error(err instanceof Error ? err.message : 'Delivery confirmation failed'); } finally { setBusy(false); } };
  return <div className="module-page"><PageHeading eyebrow="LAST-MILE OPERATIONS" title="Delivery Management" description="Salesman-managed delivery, partial delivery, short supply and returned quantity reconciliation." /><div className="summary-strip"><Summary label="Assigned" value={rows.filter((r) => r.status === 'Assigned').length} tone="blue" /><Summary label="Out for delivery" value={rows.filter((r) => r.status === 'Out for Delivery').length} tone="amber" /><Summary label="Delivered" value={rows.filter((r) => r.status === 'Delivered').length} tone="green" /><Summary label="Partially delivered" value={rows.filter((r) => r.status === 'Partially Delivered').length} tone="amber" /></div><div className="content-card"><div className="table-toolbar"><div><strong>Delivery tasks</strong><span className="table-subtitle">Delivery tasks are created automatically when an invoice is posted.</span></div><button className="icon-button" onClick={() => void reload()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={rows} columns={[{ key: 'delivery_no', label: 'Delivery No.' }, { key: 'invoice_id', label: 'Invoice ID' }, { key: 'salesman_id', label: 'Salesman' }, { key: 'delivery_date', label: 'Delivery Date', format: 'date' }, { key: 'status', label: 'Status', format: 'status' }, { key: 'recipient_name', label: 'Received By' }]} actions={(row) => ['Assigned', 'Out for Delivery'].includes(row.status) ? <button className="button primary tiny" onClick={() => void open(row)}>Confirm delivery</button> : <span className="muted-cell">Closed</span>} /></div>{active && <Modal title={`Confirm delivery · ${active.delivery_no}`} onClose={() => setActive(null)} onSubmit={confirm} submitText="Save delivery result" busy={busy}><div className="form-grid"><Field label="Recipient Name" value={recipient} onChange={setRecipient} /><Field label="Delivery Remarks" value={remarks} onChange={setRemarks} /></div><div className="delivery-lines">{lines.map((l, i) => <div className="delivery-line" key={l.id}><div><strong>Invoice line {i + 1}</strong><span>Dispatched quantity: {l.ordered_qty}</span></div><Field label="Delivered" type="number" value={String(l.delivered_qty)} onChange={(v: string) => updateLine(i, 'delivered_qty', v)} /><Field label="Returned / Undelivered" type="number" value={String(l.returned_qty)} onChange={(v: string) => updateLine(i, 'returned_qty', v)} /></div>)}</div><p className="form-note">Delivered plus returned quantity cannot exceed the dispatched quantity. Any balance must be explicitly reconciled.</p></Modal>}</div>;
}

export function PaymentsPage() {
  const { rows, loading, reload } = useRows('payment_receipts', 'received_date'); const { activeOrganization, user } = useAuth();
  const [open, setOpen] = useState(false); const [busy, setBusy] = useState(false); const [customers, setCustomers] = useState<any[]>([]); const [invoices, setInvoices] = useState<any[]>([]);
  const [customerId, setCustomerId] = useState(''); const [invoiceId, setInvoiceId] = useState(''); const [amount, setAmount] = useState(''); const [method, setMethod] = useState('UPI'); const [reference, setReference] = useState(''); const [remarks, setRemarks] = useState('');
  const addReceipt = async () => { if (user?.isDemo) { setCustomers(rowsForDemo('customers')); setInvoices(rowsForDemo('invoices')); } else if (supabase && activeOrganization) { const [c, i] = await Promise.all([supabase.from('customers').select('id,name,customer_code').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'), supabase.from('invoices').select('id,invoice_no,customer_id,grand_total').eq('organization_id', activeOrganization.id).eq('status', 'Posted').order('invoice_date', { ascending: false })]); if (c.error || i.error) return toast.error(c.error?.message || i.error?.message || 'Unable to load customer invoices'); setCustomers(c.data ?? []); setInvoices(i.data ?? []); } setCustomerId(''); setInvoiceId(''); setAmount(''); setReference(''); setRemarks(''); setOpen(true); };
  const submit = async (e: React.FormEvent) => { e.preventDefault(); if (!customerId || Number(amount) <= 0) return toast.error('Select customer and valid payment amount'); setBusy(true); try { if (user?.isDemo) toast.success('Demo receipt submitted for verification'); else if (supabase && activeOrganization && user) { const { error } = await supabase.from('payment_receipts').insert({ organization_id: activeOrganization.id, receipt_no: makeNo('RCPT'), customer_id: customerId, invoice_id: invoiceId || null, received_date: dateToday(), amount: Number(amount), payment_method: method, reference_no: reference || null, remarks: remarks || null, status: 'Submitted', submitted_by: user.id }); if (error) throw error; toast.success('Payment receipt submitted. It will reduce outstanding only after verification and allocation.'); } setOpen(false); await reload(); } catch (err) { toast.error(err instanceof Error ? err.message : 'Receipt submission failed'); } finally { setBusy(false); } };
  const verify = async (row: any) => { if (user?.isDemo) return toast.success('Demo payment verified'); if (!supabase) return; const allocations = row.invoice_id ? [{ invoice_id: row.invoice_id, amount: Number(row.amount) }] : []; const { error } = await supabase.rpc('verify_payment_receipt', { p_receipt_id: row.id, p_allocations: allocations }); if (error) toast.error(error.message); else { toast.success('Payment verified'); await reload(); } };
  const pending = rows.filter((r) => ['Submitted', 'Pending Verification'].includes(r.status));
  return <div className="module-page"><PageHeading eyebrow="COLLECTIONS & RECEIPTS" title="Payment Collection" description="Salesman-submitted cash, UPI, bank and cheque receipts with verification and invoice allocation." action={<button className="button primary" onClick={() => void addReceipt()}><Plus size={16} /> Submit receipt</button>} /><div className="summary-strip"><Summary label="Receipts" value={rows.length} /><Summary label="Pending verification" value={pending.length} tone="amber" /><Summary label="Verified collection" value={money(rows.filter((r) => r.status === 'Verified').reduce((s, r) => s + Number(r.amount || 0), 0))} tone="green" /></div><div className="content-card"><div className="table-toolbar"><div><strong>Receipt register</strong><span className="table-subtitle">Unverified receipts do not reduce customer outstanding.</span></div><button className="icon-button" onClick={() => void reload()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={rows} columns={[{ key: 'receipt_no', label: 'Receipt No.' }, { key: 'received_date', label: 'Date', format: 'date' }, { key: 'customer_id', label: 'Customer ID' }, { key: 'invoice_id', label: 'Invoice ID' }, { key: 'amount', label: 'Amount', format: 'money' }, { key: 'payment_method', label: 'Mode' }, { key: 'reference_no', label: 'Reference' }, { key: 'status', label: 'Status', format: 'status' }]} actions={(row) => pending.some((p) => p.id === row.id) && (user?.isGlobalAdmin || Boolean(supabase)) ? <button className="button success tiny" onClick={() => void verify(row)}>Verify & allocate</button> : <span className="muted-cell">—</span>} /></div>{open && <Modal title="Submit customer payment" onClose={() => setOpen(false)} onSubmit={submit} submitText="Submit receipt" busy={busy}><div className="form-grid"><Field label="Customer" value={customerId} onChange={(v: string) => { setCustomerId(v); setInvoiceId(''); }} required options={customers.map((c) => ({ value: c.id, label: `${c.customer_code ?? ''} ${c.name}` }))} /><Field label="Invoice (optional)" value={invoiceId} onChange={setInvoiceId} options={invoices.filter((i) => i.customer_id === customerId).map((i) => ({ value: i.id, label: `${i.invoice_no} · ${money(i.grand_total)}` }))} /><Field label="Amount" type="number" value={amount} onChange={setAmount} required /><Field label="Payment Method" value={method} onChange={setMethod} options={['Cash', 'UPI', 'Bank Transfer', 'Cheque', 'NEFT', 'RTGS']} /><Field label="Transaction / Cheque Reference" value={reference} onChange={setReference} /><Field label="Remarks" value={remarks} onChange={setRemarks} /></div></Modal>}</div>;
}

export function AccountsPage() {
  const { rows: ledger, loading } = useRows('customer_ledger_entries', 'entry_date'); const { rows: customers } = useRows('customers', 'name');
  const customerMap = Object.fromEntries(customers.map((c) => [c.id, c]));
  const grouped = useMemo(() => { const m = new Map<string, any>(); customers.forEach((c) => m.set(c.id, { customer_id: c.id, opening_balance: Number(c.opening_balance || 0), debit: 0, credit: 0, entries: 0, credit_limit: Number(c.credit_limit || 0) })); ledger.forEach((entry) => { const k = entry.customer_id; const current = m.get(k) ?? { customer_id: k, opening_balance: Number(customerMap[k]?.opening_balance || 0), debit: 0, credit: 0, entries: 0, credit_limit: Number(customerMap[k]?.credit_limit || 0) }; current.debit += Number(entry.debit || 0); current.credit += Number(entry.credit || 0); current.entries++; m.set(k, current); }); return [...m.values()].map((x) => ({ ...x, outstanding: x.opening_balance + x.debit - x.credit, available_credit: x.credit_limit > 0 ? x.credit_limit - (x.opening_balance + x.debit - x.credit) : null, customer: customerMap[x.customer_id]?.name ?? x.customer_id })); }, [ledger, customers]);
  return <div className="module-page"><PageHeading eyebrow="ACCOUNTS RECEIVABLE" title="Customer Ledger & Credit Tracker" description="Invoice debits, verified payment credits, customer outstanding and credit exposure." /><div className="summary-strip"><Summary label="Customer accounts" value={grouped.length} /><Summary label="Net receivables" value={money(grouped.reduce((s, r) => s + r.outstanding, 0))} tone="blue" /><Summary label="Debit entries" value={ledger.filter((r) => Number(r.debit) > 0).length} /><Summary label="Credit entries" value={ledger.filter((r) => Number(r.credit) > 0).length} tone="green" /></div><div className="content-card"><div className="table-toolbar"><div><strong>Customer outstanding</strong><span className="table-subtitle">Opening balance + invoices + debit notes − verified payments − credit notes.</span></div></div><WorkflowTable loading={loading} rows={grouped} columns={[{ key: 'customer', label: 'Customer' }, { key: 'entries', label: 'Ledger Entries' }, { key: 'opening_balance', label: 'Opening Balance', format: 'money' }, { key: 'debit', label: 'Total Debit', format: 'money' }, { key: 'credit', label: 'Total Credit', format: 'money' }, { key: 'outstanding', label: 'Net Outstanding', format: 'money' }, { key: 'available_credit', label: 'Available Credit', format: 'money' }]} /></div><div className="content-card"><div className="table-toolbar"><div><strong>Ledger transactions</strong><span className="table-subtitle">Transaction-level audit trail.</span></div></div><WorkflowTable loading={loading} rows={ledger} columns={[{ key: 'entry_date', label: 'Date', format: 'date' }, { key: 'customer_id', label: 'Customer ID' }, { key: 'entry_type', label: 'Entry Type' }, { key: 'reference_type', label: 'Reference' }, { key: 'debit', label: 'Debit', format: 'money' }, { key: 'credit', label: 'Credit', format: 'money' }, { key: 'narration', label: 'Narration' }]} /></div></div>;
}

function Summary({ label, value, tone = 'default' }: { label: string; value: React.ReactNode; tone?: string }) { return <div className={`summary-tile ${tone}`}><span>{label}</span><strong>{value}</strong></div>; }
function exportCsv(filename: string, rows: any[]) { const headers = [...new Set(rows.flatMap((r) => Object.keys(r)))]; const csv = [headers, ...rows.map((r) => headers.map((h) => r[h] ?? ''))].map((line) => line.map((v) => `"${String(v).replaceAll('"', '""')}"`).join(',')).join('\r\n'); const url = URL.createObjectURL(new Blob([`\uFEFF${csv}`], { type: 'text/csv' })); const link = document.createElement('a'); link.href = url; link.download = filename; link.click(); URL.revokeObjectURL(url); }

export function UsersPage() {
  const { activeOrganization, user } = useAuth();
  const [users, setUsers] = useState<any[]>([]); const [roles, setRoles] = useState<any[]>([]); const [groups, setGroups] = useState<any[]>([]);
  const [loading, setLoading] = useState(true); const [open, setOpen] = useState(false); const [busy, setBusy] = useState(false);
  const [email, setEmail] = useState(''); const [name, setName] = useState(''); const [roleId, setRoleId] = useState('');
  const [groupId, setGroupId] = useState(''); const [assignUser, setAssignUser] = useState('');
  const load = async () => {
    setLoading(true);
    if (user?.isDemo) { setUsers([{ id: 'demo-sub', user_id: 'demo-subadmin', profiles: { full_name: 'Demo Sub-admin', email: 'subadmin@demo.local' }, roles: { name: 'Sub-admin', code: 'SUB_ADMIN' }, is_active: true }, { id: 'demo-sales', user_id: 'demo-salesman', profiles: { full_name: 'Demo Salesman', email: 'salesman@demo.local' }, roles: { name: 'Salesman', code: 'SALESMAN' }, is_active: true }]); setRoles([{ id: 'role-sub', name: 'Sub-admin', code: 'SUB_ADMIN' }, { id: 'role-sales', name: 'Salesman', code: 'SALESMAN' }]); setGroups(rowsForDemo('user_groups')); setLoading(false); return; }
    if (supabase && activeOrganization) {
      const [u, r, g] = await Promise.all([
        supabase.from('organization_memberships').select('id,user_id,role_id,user_type_id,is_active,effective_from,effective_to,profiles(full_name,email),roles(name,code)').eq('organization_id', activeOrganization.id).order('created_at', { ascending: false }),
        supabase.from('roles').select('id,name,code,user_type_id').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
        supabase.from('user_groups').select('id,name,code').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
      ]);
      if (u.error || r.error || g.error) toast.error(u.error?.message || r.error?.message || g.error?.message || 'Unable to load users');
      setUsers(u.data ?? []); setRoles(r.data ?? []); setGroups(g.data ?? []);
    }
    setLoading(false);
  };
  useEffect(() => { void load(); }, [activeOrganization?.id, user?.isDemo]);
  const invite = async (e: React.FormEvent) => {
    e.preventDefault(); if (!activeOrganization?.id || !roleId) return toast.error('Select a company role'); setBusy(true);
    try { if (user?.isDemo) toast.success('Demo invitation created'); else if (supabase) { const { data, error } = await supabase.functions.invoke('invite-user', { body: { organization_id: activeOrganization.id, email, full_name: name, role_id: roleId } }); if (error) throw error; if (data?.error) throw new Error(data.error); toast.success(data?.message ?? 'Invitation sent'); } setOpen(false); setEmail(''); setName(''); setRoleId(''); await load(); }
    catch (err) { toast.error(err instanceof Error ? err.message : 'Invitation failed'); } finally { setBusy(false); }
  };
  const addToGroup = async (e: React.FormEvent) => { e.preventDefault(); if (!assignUser || !groupId || !activeOrganization) return; if (user?.isDemo) { toast.success('Demo group assignment saved'); return; } if (!supabase) return; const { error } = await supabase.from('user_group_members').upsert({ organization_id: activeOrganization.id, group_id: groupId, user_id: assignUser, effective_from: dateToday() }, { onConflict: 'group_id,user_id' }); if (error) toast.error(error.message); else toast.success('User added to group'); };
  return <div className="module-page"><PageHeading eyebrow="ACCESS ADMINISTRATION" title="Users & Invitations" description="Invite Sub-admins, Salesmen and delegated business users into the active company." action={<button className="button primary" onClick={() => setOpen(true)}><Plus size={16} /> Invite user</button>} />
    <div className="content-card"><div className="table-toolbar"><div><strong>Company user directory</strong><span className="table-subtitle">Users inherit role permissions and can receive additional group or individual privileges.</span></div><button className="icon-button" onClick={() => void load()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={users} columns={[{ key: 'profiles', label: 'Name / Email' }, { key: 'roles', label: 'Role' }, { key: 'user_id', label: 'User ID' }, { key: 'effective_from', label: 'Effective From', format: 'date' }, { key: 'is_active', label: 'Active' }].map((c) => c.key === 'profiles' ? { ...c, format: 'profile' } : c.key === 'roles' ? { ...c, format: 'role' } : c)} /></div>
    <div className="content-card"><div className="card-heading"><div><h3>Group membership</h3><p>Add existing company users to operational teams.</p></div></div><form onSubmit={addToGroup} className="inline-form"><Field label="User UUID" value={assignUser} onChange={setAssignUser} required placeholder="Auth user UUID" /><Field label="User Group" value={groupId} onChange={setGroupId} required options={groups.map((g) => ({ value: g.id, label: `${g.code} · ${g.name}` }))} /><button className="button secondary" type="submit">Add to group</button></form></div>
    {open && <Modal title="Invite company user" onClose={() => setOpen(false)} onSubmit={invite} submitText="Send invitation" busy={busy}><div className="form-grid"><Field label="Full Name" value={name} onChange={setName} required /><Field label="Email Address" value={email} onChange={setEmail} type="email" required /><Field label="User Role / Type" value={roleId} onChange={setRoleId} required options={roles.map((r) => ({ value: r.id, label: `${r.name} (${r.code})` }))} /></div><div className="callout info"><ShieldCheck size={18} /><span>Salesmen receive no company-wide data scope by default. Assign the correct route, beat and outlet scope after invitation. Sub-admins receive company-level scope.</span></div></Modal>}
  </div>;
}

export function AuthorizationPage() {
  const { activeOrganization, user } = useAuth();
  const [mode, setMode] = useState<'role' | 'group' | 'user'>('role');
  const [roles, setRoles] = useState<any[]>([]); const [groups, setGroups] = useState<any[]>([]); const [members, setMembers] = useState<any[]>([]); const [features, setFeatures] = useState<any[]>([]);
  const [targetId, setTargetId] = useState(''); const [grants, setGrants] = useState<Record<string, boolean | 'grant' | 'deny'>>({}); const [loading, setLoading] = useState(true); const [saving, setSaving] = useState(false); const [dirty, setDirty] = useState(false);
  const load = async () => {
    if (user?.isDemo) { setRoles([{ id: 'role-sub', name: 'Sub-admin', code: 'SUB_ADMIN' }, { id: 'role-sales', name: 'Salesman', code: 'SALESMAN' }]); setGroups(rowsForDemo('user_groups')); setMembers([{ user_id: 'demo-salesman', profiles: { full_name: 'Demo Salesman', email: 'salesman@demo.local' } }]); setFeatures(demoPermissionCatalog); setTargetId('role-sub'); setGrants(Object.fromEntries(demoPermissionCatalog.map((f) => [f.permission_code, ['dashboard.view', 'products.view', 'products.create', 'orders.view', 'orders.approve', 'billing.view', 'routes.view', 'beats.view'].includes(f.permission_code)]))); setLoading(false); return; }
    if (!supabase || !activeOrganization) { setLoading(false); return; }
    setLoading(true);
    const [r, g, m, f] = await Promise.all([
      supabase.from('roles').select('id,name,code').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
      supabase.from('user_groups').select('id,name,code').eq('organization_id', activeOrganization.id).eq('status', 'Active').order('name'),
      supabase.from('organization_memberships').select('user_id,profiles(full_name,email)').eq('organization_id', activeOrganization.id).eq('is_active', true),
      supabase.from('features').select('id,module_code,action_code,permission_code,label,is_sensitive').order('module_code').order('action_code'),
    ]);
    if (r.error || g.error || m.error || f.error) toast.error(r.error?.message || g.error?.message || m.error?.message || f.error?.message || 'Unable to load access catalogue');
    setRoles(r.data ?? []); setGroups(g.data ?? []); setMembers(m.data ?? []); setFeatures(f.data ?? []);
    const first = r.data?.[0]?.id ?? ''; setTargetId((old) => old || first);
    setLoading(false);
  };
  useEffect(() => { void load(); }, [activeOrganization?.id, user?.isDemo]);
  useEffect(() => { const fetchPermissions = async () => {
    if (!targetId) return;
    if (user?.isDemo) return;
    if (!supabase || !activeOrganization) return;
    let query: any;
    if (mode === 'role') query = supabase.from('role_permissions').select('feature_id,granted,features(permission_code)').eq('organization_id', activeOrganization.id).eq('role_id', targetId);
    if (mode === 'group') query = supabase.from('group_permissions').select('feature_id,granted,features(permission_code)').eq('organization_id', activeOrganization.id).eq('group_id', targetId);
    if (mode === 'user') query = supabase.from('user_permissions').select('feature_id,decision,features(permission_code)').eq('organization_id', activeOrganization.id).eq('user_id', targetId);
    const { data, error } = await query; if (error) { toast.error(error.message); return; }
    const map: Record<string, any> = {};
    (data ?? []).forEach((entry: any) => { const code = entry.features?.permission_code; if (code) map[code] = mode === 'user' ? entry.decision : Boolean(entry.granted); });
    setGrants(map); setDirty(false);
  }; void fetchPermissions(); }, [targetId, mode, activeOrganization?.id, user?.isDemo]);
  const targets = mode === 'role' ? roles : mode === 'group' ? groups : members.map((m) => ({ id: m.user_id, name: m.profiles?.full_name || m.profiles?.email || m.user_id, code: m.user_id }));
  const grouped = features.reduce((acc: Record<string, any[]>, f) => { (acc[f.module_code] ??= []).push(f); return acc; }, {});
  const toggle = (code: string) => { setGrants((old) => ({ ...old, [code]: mode === 'user' ? (old[code] === 'grant' ? 'deny' : old[code] === 'deny' ? false : 'grant') : !old[code] })); setDirty(true); };
  const save = async () => {
    if (!activeOrganization) return; setSaving(true);
    try {
      if (user?.isDemo) toast.success('Demo privileges saved');
      else if (supabase) {
        const featureIds = Object.fromEntries(features.map((f) => [f.permission_code, f.id]));
        if (mode === 'role') {
          const payload = Object.entries(grants).map(([code, value]) => ({ organization_id: activeOrganization.id, role_id: targetId, feature_id: featureIds[code], granted: Boolean(value) })).filter((r) => r.feature_id);
          const { error } = await supabase.from('role_permissions').upsert(payload, { onConflict: 'role_id,feature_id' }); if (error) throw error;
        } else if (mode === 'group') {
          const payload = Object.entries(grants).map(([code, value]) => ({ organization_id: activeOrganization.id, group_id: targetId, feature_id: featureIds[code], granted: Boolean(value) })).filter((r) => r.feature_id);
          const { error } = await supabase.from('group_permissions').upsert(payload, { onConflict: 'group_id,feature_id' }); if (error) throw error;
        } else {
          const payload = Object.entries(grants).filter(([, value]) => value === 'grant' || value === 'deny').map(([code, value]) => ({ organization_id: activeOrganization.id, user_id: targetId, feature_id: featureIds[code], decision: value, reason: 'Configured by Global Super Admin / company permissions manager', granted_by: user?.id })).filter((r) => r.feature_id);
          const { error } = await supabase.from('user_permissions').upsert(payload, { onConflict: 'organization_id,user_id,feature_id' }); if (error) throw error;
        }
        toast.success('Authorization policy updated');
      }
      setDirty(false);
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Unable to save privileges'); }
    finally { setSaving(false); }
  };
  return <div className="module-page"><PageHeading eyebrow="GLOBAL SECURITY & GOVERNANCE" title="Privileges & Access Control" description="Control module, action and user-specific permissions. Explicit user denial overrides role and group grants." action={<button className="button primary" onClick={() => void save()} disabled={!dirty || saving}><ShieldCheck size={16} /> {saving ? 'Saving…' : 'Save privileges'}</button>} />
    <div className="callout warning"><ShieldCheck size={18} /><span>Changes are enforced by PostgreSQL authorization and Row Level Security. Hiding a menu item is not the security boundary.</span></div>
    <div className="content-card authorization-card"><div className="authorization-top"><div className="segmented-tabs"><button className={mode === 'role' ? 'active' : ''} onClick={() => { setMode('role'); setTargetId(roles[0]?.id ?? ''); }}>Role template</button><button className={mode === 'group' ? 'active' : ''} onClick={() => { setMode('group'); setTargetId(groups[0]?.id ?? ''); }}>User group</button><button className={mode === 'user' ? 'active' : ''} onClick={() => { setMode('user'); setTargetId(members[0]?.user_id ?? ''); }}>Individual user</button></div><div className="authorization-target"><label>{mode === 'role' ? 'Select role' : mode === 'group' ? 'Select group' : 'Select user'}</label><select value={targetId} onChange={(e) => setTargetId(e.target.value)}>{targets.map((t: any) => <option value={t.id} key={t.id}>{t.name}{t.code ? ` · ${t.code}` : ''}</option>)}</select></div></div>
      {loading ? <div className="table-loading"><span className="spinner" />Loading permissions…</div> : <div className="permissions-list">{Object.entries(grouped).map(([module, list]) => <div className="permission-module" key={module}><div className="permission-module-head"><strong>{module.replaceAll('_', ' ').toUpperCase()}</strong><span>{list.length} privileges</span></div><div className="permission-rows">{list.map((f: any) => <div className="permission-row" key={f.permission_code}><div><strong>{f.label}</strong><span>{f.permission_code}</span></div><button className={`permission-toggle ${mode === 'user' ? grants[f.permission_code] === 'grant' ? 'on' : grants[f.permission_code] === 'deny' ? 'denied' : '' : grants[f.permission_code] ? 'on' : ''}`} onClick={() => toggle(f.permission_code)} title={mode === 'user' ? 'Cycle: inherit → grant → deny' : 'Toggle permission'}>{mode === 'user' ? grants[f.permission_code] === 'grant' ? 'GRANT' : grants[f.permission_code] === 'deny' ? 'DENY' : 'INHERIT' : grants[f.permission_code] ? 'ALLOWED' : 'DENIED'}</button></div>)}</div></div>)}</div>}
      <div className="permission-footer"><span>{dirty ? 'Unsaved changes' : 'All changes saved'} · {mode === 'user' ? 'User overrides: inherit / grant / deny' : 'Default access is deny unless granted'}</span><button className="button primary" onClick={() => void save()} disabled={!dirty || saving}>Save changes</button></div>
    </div>
  </div>;
}

const demoPermissionCatalog = [
  ['dashboard','view','dashboard.view','View dashboard'],['products','view','products.view','View products'],['products','create','products.create','Create products'],['products','edit','products.edit','Edit products'],['customers','view','customers.view','View customers'],['customers','create','customers.create','Create customers'],['orders','view','orders.view','View orders'],['orders','create','orders.create','Create orders'],['orders','approve','orders.approve','Approve orders'],['billing','view','billing.view','View billing'],['billing','post','billing.post','Post invoices'],['inventory','view','inventory.view','View inventory'],['routes','view','routes.view','View routes'],['beats','view','beats.view','View beats'],['visits','view','visits.view','View visits'],['visits','plan','visits.plan','Plan visits'],['payments','view','payments.view','View payments'],['payments','verify','payments.verify','Verify payments'],['accounts','view','accounts.view','View customer ledger'],['users','manage','users.manage','Manage users'],['permissions','manage','permissions.manage','Manage privileges'],
].map(([module_code, action_code, permission_code, label]) => ({ id: permission_code, module_code, action_code, permission_code, label, is_sensitive: action_code === 'approve' || action_code === 'manage' }));

export function ImportsPage() {
  const { activeOrganization, user } = useAuth();
  const [busy, setBusy] = useState(false); const [progress, setProgress] = useState(''); const [batches, setBatches] = useState<any[]>([]); const [stagingCount, setStagingCount] = useState(0); const [loading, setLoading] = useState(true);
  const load = async () => { setLoading(true); if (user?.isDemo) { setBatches([]); setStagingCount(0); setLoading(false); return; } if (supabase && activeOrganization) { const [b, s] = await Promise.all([supabase.from('import_batches').select('*').eq('organization_id', activeOrganization.id).order('created_at', { ascending: false }).limit(20), supabase.from('migration_staging_records').select('id', { count: 'exact', head: true }).eq('organization_id', activeOrganization.id)]); if (b.error || s.error) toast.error(b.error?.message || s.error?.message || 'Unable to load import batches'); setBatches(b.data ?? []); setStagingCount(s.count ?? 0); } setLoading(false); };
  useEffect(() => { void load(); }, [activeOrganization?.id, user?.isDemo]);
  const stageWorkbook = async (file: File) => {
    if (!activeOrganization?.id || !supabase || user?.isDemo) { toast.error('Connect a live Supabase company workspace to stage business data.'); return; }
    setBusy(true); setProgress('Reading workbook…');
    try {
      const buffer = await file.arrayBuffer();
      const workbook = XLSX.read(buffer, { type: 'array', cellDates: true, raw: false });
      const getRows = (sheetName: string) => { const sheet = workbook.Sheets[sheetName]; if (!sheet) throw new Error(`Workbook sheet not found: ${sheetName}`); return XLSX.utils.sheet_to_json<any[]>(sheet, { header: 1, defval: null, raw: false }); };
      const staged: { entity_type: string; source_sheet: string; source_row: number; payload: any }[] = [];
      // Frozen Planet source workbook: SKU headers are on Excel row 3; Sheet1 row 2; Database row 4.
      // The first columns are intentionally blank, so retain positional indexes and original row numbers.
      const skuRows = getRows('SKU'); const skuHeaders = skuRows[2] ?? [];
      skuRows.slice(3).forEach((values: any[], idx) => {
        if (!values?.[3] && !values?.[4] && !values?.[1]) return;
        const payload: any = {}; skuHeaders.forEach((header: any, i: number) => { const key = String(header ?? '').trim(); if (key) payload[key] = values[i] ?? null; });
        staged.push({ entity_type: 'product', source_sheet: 'SKU', source_row: idx + 4, payload });
      });
      const regionalRows = getRows('Sheet1'); const regionalHeaders = regionalRows[1] ?? [];
      regionalRows.slice(2).forEach((values: any[], idx) => {
        if (!values?.[1]) return; const payload: any = {};
        regionalHeaders.forEach((header: any, i: number) => { const key = String(header ?? '').trim(); if (key) payload[key] = values[i] ?? null; });
        staged.push({ entity_type: 'regional_rate', source_sheet: 'Sheet1', source_row: idx + 3, payload });
      });
      const dbRows = getRows('Database'); const dbHeaders = dbRows[3] ?? [];
      const invoiceRecords = dbRows.slice(4).map((values: any[], idx) => ({ values, source_row: idx + 5 }))
        .filter((x) => x.values.some((v) => v !== null && v !== '') && String(x.values[2] ?? '').trim() !== '');
      invoiceRecords.forEach(({ values, source_row }) => {
        const payload: any = { source_headers: dbHeaders.map((h: any) => String(h ?? '').trim()), source_values: values };
        dbHeaders.forEach((header: any, i: number) => { const key = String(header ?? '').replace(/\s+/g, ' ').trim(); if (key) payload[key] = values[i] ?? null; });
        staged.push({ entity_type: 'historical_invoice_line', source_sheet: 'Database', source_row, payload });
      });
      const customerMap = new Map<string, any>();
      invoiceRecords.forEach(({ values, source_row }) => {
        const code = String(values[28] ?? '').trim(); const gstin = String(values[33] ?? values[25] ?? '').trim();
        const name = String(values[29] ?? '').trim(); if (!code && !gstin && !name) return;
        const key = `${code}|${gstin}`;
        if (!customerMap.has(key)) customerMap.set(key, { customer_code: code, customer_name: name, gstin, phone: String(values[31] ?? ''), email: String(values[32] ?? ''), billing_address: String(values[30] ?? ''), state_code_from_gstin: gstin.slice(0, 2), review_flag: name.toUpperCase() === 'SELECT' ? 'Review customer identity' : '', source_row });
      });
      [...customerMap.values()].forEach((payload) => staged.push({ entity_type: 'customer', source_sheet: 'Database', source_row: Number(payload.source_row), payload }));
      if (!staged.length) throw new Error('No importable records found in the selected workbook.');
      setProgress(`Creating import batch (${staged.length.toLocaleString('en-IN')} rows)…`);
      const { data: batch, error: batchError } = await supabase.from('import_batches').insert({ organization_id: activeOrganization.id, source_file: file.name, source_type: file.name.toLowerCase().endsWith('.xlsb') ? 'XLSB' : 'Excel', status: 'Staged', total_rows: staged.length, imported_by: user?.id }).select('id').single();
      if (batchError || !batch) throw batchError ?? new Error('Unable to create import batch');
      for (let i = 0; i < staged.length; i += 100) {
        const records = staged.slice(i, i + 100).map((r) => ({ organization_id: activeOrganization.id, batch_id: batch.id, source_sheet: r.source_sheet, source_row: r.source_row, entity_type: r.entity_type, payload: r.payload, validation_status: 'Pending' }));
        const { error } = await supabase.from('migration_staging_records').insert(records);
        if (error) throw error;
        setProgress(`Staging rows ${Math.min(i + 100, staged.length).toLocaleString('en-IN')} / ${staged.length.toLocaleString('en-IN')}…`);
      }
      const { error: updateError } = await supabase.from('import_batches').update({ status: 'Staged' }).eq('id', batch.id);
      if (updateError) throw updateError;
      toast.success(`Staged ${staged.length.toLocaleString('en-IN')} workbook rows for review. No master data was changed.`);
      await load();
    } catch (error) { toast.error(error instanceof Error ? error.message : 'Workbook import failed'); }
    finally { setBusy(false); setProgress(''); }
  };
  const uploadCsv = async (file: File, entityType: string) => {
    if (!activeOrganization || !supabase || user?.isDemo) return toast.error('Live Supabase connection required.');
    setBusy(true); setProgress('Parsing CSV…');
    try {
      const parsed = await new Promise<any[]>((resolve, reject) => Papa.parse(file, { header: true, skipEmptyLines: true, complete: (r) => resolve(r.data as any[]), error: reject }));
      if (!parsed.length) throw new Error('CSV file has no data rows');
      const { data: batch, error } = await supabase.from('import_batches').insert({ organization_id: activeOrganization.id, source_file: file.name, source_type: 'CSV', status: 'Staged', total_rows: parsed.length, imported_by: user?.id }).select('id').single();
      if (error || !batch) throw error ?? new Error('Batch creation failed');
      for (let i = 0; i < parsed.length; i += 100) {
        const payload = parsed.slice(i, i + 100).map((row: any, j: number) => ({ organization_id: activeOrganization.id, batch_id: batch.id, source_sheet: file.name, source_row: i + j + 2, entity_type: entityType, payload: row, validation_status: 'Pending' }));
        const { error: insertError } = await supabase.from('migration_staging_records').insert(payload); if (insertError) throw insertError;
      }
      toast.success(`${parsed.length} rows staged for review`); await load();
    } catch (error) { toast.error(error instanceof Error ? error.message : 'CSV import failed'); }
    finally { setBusy(false); setProgress(''); }
  };
  return <div className="module-page"><PageHeading eyebrow="DATA ONBOARDING" title="Data Import Centre" description="Stage Frozen Planet workbook or CSV data for validation. Imported rows are never posted into live masters automatically." />
    <div className="callout warning"><Archive size={18} /><span><strong>Staging only.</strong> Products, customers, regional rates and historical billing lines are stored in an isolated review queue. Reconcile customer identity, SKU mapping, tax treatment and opening balances before promoting records into operational tables.</span></div>
    <div className="import-layout"><label className="upload-card"><input type="file" accept=".xlsb,.xlsx,.xls" onChange={(e) => { const f = e.target.files?.[0]; if (f) void stageWorkbook(f); e.currentTarget.value = ''; }} disabled={busy} /><div className="upload-icon"><FileSpreadsheet size={24} /></div><strong>Import Frozen Planet workbook</strong><span>Upload .xlsb / .xlsx / .xls. Reads SKU, Sheet1 regional rates, Database transactions and customer profile fields.</span><b>{busy ? progress : 'Choose workbook'}</b></label>
      <div className="upload-card csv-card"><div className="upload-icon"><UploadCloud size={24} /></div><strong>Stage CSV export</strong><span>Use the migration CSVs when you have already extracted workbook data.</span><div className="csv-upload-row"><label className="button secondary small">Products CSV<input type="file" accept=".csv" hidden onChange={(e) => { const f = e.target.files?.[0]; if (f) void uploadCsv(f, 'product'); e.currentTarget.value = ''; }} /></label><label className="button secondary small">Customers CSV<input type="file" accept=".csv" hidden onChange={(e) => { const f = e.target.files?.[0]; if (f) void uploadCsv(f, 'customer'); e.currentTarget.value = ''; }} /></label><label className="button secondary small">Invoice Lines CSV<input type="file" accept=".csv" hidden onChange={(e) => { const f = e.target.files?.[0]; if (f) void uploadCsv(f, 'historical_invoice_line'); e.currentTarget.value = ''; }} /></label><label className="button secondary small">Regional Rates CSV<input type="file" accept=".csv" hidden onChange={(e) => { const f = e.target.files?.[0]; if (f) void uploadCsv(f, 'regional_rate'); e.currentTarget.value = ''; }} /></label></div></div>
    </div>
    {busy && <div className="progress-card"><span className="spinner" />{progress}</div>}
    <div className="summary-strip"><Summary label="Import batches" value={batches.length} /><Summary label="Staged rows" value={stagingCount.toLocaleString('en-IN')} tone="blue" /><Summary label="Workbook source" value="9 sheets" tone="amber" /></div>
    <div className="content-card"><div className="table-toolbar"><div><strong>Import history</strong><span className="table-subtitle">Review each batch and its staging status.</span></div><button className="icon-button" onClick={() => void load()}><RefreshCw size={16} /></button></div><WorkflowTable loading={loading} rows={batches} columns={[{ key: 'source_file', label: 'Source File' }, { key: 'source_type', label: 'Format' }, { key: 'total_rows', label: 'Rows' }, { key: 'valid_rows', label: 'Valid' }, { key: 'error_rows', label: 'Errors' }, { key: 'status', label: 'Status', format: 'status' }, { key: 'created_at', label: 'Uploaded', format: 'date' }]} /></div>
  </div>;
}

export function ReportsPage() {
  const { rows: invoices, loading: invoicesLoading } = useRows('invoices', 'invoice_date'); const { rows: orders } = useRows('orders', 'created_at'); const { rows: payments } = useRows('payment_receipts', 'received_date'); const { rows: products } = useRows('products', 'name'); const { rows: inventory } = useRows('inventory_balances', 'updated_at');
  const exportAll = () => exportCsv('fmcg-dms-invoices.csv', invoices);
  const invoiceTotal = invoices.reduce((s, r) => s + Number(r.grand_total || 0), 0); const collectionTotal = payments.filter((p) => p.status === 'Verified').reduce((s, r) => s + Number(r.amount || 0), 0);
  return <div className="module-page"><PageHeading eyebrow="MIS & BUSINESS INTELLIGENCE" title="Reports & Analytics" description="Commercial performance, sales pipeline, stock exposure and field execution indicators." action={<button className="button secondary" onClick={exportAll}><Download size={16} /> Export invoice data</button>} /><div className="report-card-grid"><Summary label="Invoiced value" value={money(invoiceTotal)} tone="blue" /><Summary label="Verified receipts" value={money(collectionTotal)} tone="green" /><Summary label="Orders in pipeline" value={orders.filter((o) => ['Submitted', 'Approved', 'Under Review'].includes(o.status)).length} tone="amber" /><Summary label="Active SKU count" value={products.length} /></div><div className="dashboard-grid"><div className="content-card"><div className="card-heading"><div><h3>Sales order status</h3><p>Order pipeline distribution</p></div></div><div className="report-bars">{['Submitted', 'Under Review', 'Approved', 'Billed', 'Rejected'].map((status) => { const count = orders.filter((o) => o.status === status).length; const pct = orders.length ? (count / orders.length) * 100 : 0; return <div className="report-bar-row" key={status}><span>{status}</span><div className="report-track"><i style={{ width: `${pct}%` }} /></div><strong>{count}</strong></div>; })}</div></div><div className="content-card"><div className="card-heading"><div><h3>Stock availability</h3><p>SKU level available and reserved quantities</p></div></div><div className="mini-stat-list"><div><span><Boxes size={15} /> SKU balances</span><strong>{inventory.length}</strong></div><div><span>Available stock units</span><strong>{inventory.reduce((s, r) => s + Number(r.available_qty || 0), 0).toLocaleString('en-IN')}</strong></div><div><span>Reserved stock units</span><strong>{inventory.reduce((s, r) => s + Number(r.reserved_qty || 0), 0).toLocaleString('en-IN')}</strong></div></div></div></div><div className="content-card"><div className="table-toolbar"><div><strong>Recent billing activity</strong><span className="table-subtitle">Posted invoice references</span></div></div><WorkflowTable loading={invoicesLoading} rows={invoices} columns={[{ key: 'invoice_no', label: 'Invoice No.' }, { key: 'invoice_date', label: 'Date', format: 'date' }, { key: 'customer_id', label: 'Customer' }, { key: 'taxable_value', label: 'Taxable Value', format: 'money' }, { key: 'grand_total', label: 'Grand Total', format: 'money' }, { key: 'status', label: 'Status', format: 'status' }]} /></div></div>;
}


export function SalesmanMappingPage() {
  const { activeOrganization, user } = useAuth();
  const { rows: assignments, loading, reload } = useRows('salesman_assignments', 'effective_from');
  const [members, setMembers] = useState<any[]>([]); const [territories, setTerritories] = useState<any[]>([]); const [routes, setRoutes] = useState<any[]>([]); const [beats, setBeats] = useState<any[]>([]);
  const [open,setOpen]=useState(false); const [busy,setBusy]=useState(false);
  const [form,setForm]=useState({user_id:'',territory_id:'',route_id:'',beat_id:'',effective_from:dateToday(),effective_to:'',is_primary:true});
  const loadMasters=async()=>{
    if(user?.isDemo){setMembers([{user_id:'demo-salesman',profiles:{full_name:'Demo Salesman'},roles:{code:'SALESMAN'}}]);setTerritories(rowsForDemo('territories'));setRoutes(rowsForDemo('routes'));setBeats(rowsForDemo('beats'));return;}
    if(!supabase||!activeOrganization)return;
    const [m,t,r,b]=await Promise.all([
      supabase.from('organization_memberships').select('user_id,profiles(full_name,email),roles(code,name)').eq('organization_id',activeOrganization.id).eq('is_active',true),
      supabase.from('territories').select('id,name,code').eq('organization_id',activeOrganization.id).eq('status','Active').order('name'),
      supabase.from('routes').select('id,name,route_code,territory_id').eq('organization_id',activeOrganization.id).eq('status','Active').order('name'),
      supabase.from('beats').select('id,name,beat_code,route_id').eq('organization_id',activeOrganization.id).eq('status','Active').order('name'),
    ]);
    const error=m.error||t.error||r.error||b.error;if(error)toast.error(error.message);
    setMembers((m.data??[]).filter((x:any)=>['SALESMAN','ROUTE_SUPERVISOR'].includes(x.roles?.code)));setTerritories(t.data??[]);setRoutes(r.data??[]);setBeats(b.data??[]);
  };
  useEffect(()=>{void loadMasters();},[activeOrganization?.id,user?.isDemo]);
  const save=async(e:React.FormEvent)=>{
    e.preventDefault();if(!form.user_id||(!form.territory_id&&!form.route_id&&!form.beat_id))return toast.error('Select a user and at least one route scope.');
    setBusy(true);
    try{
      if(user?.isDemo)toast.success('Demo salesman scope assigned.');
      else if(supabase&&activeOrganization){const {error}=await supabase.rpc('assign_salesman_scope',{p_organization_id:activeOrganization.id,p_user_id:form.user_id,p_territory_id:form.territory_id||null,p_route_id:form.route_id||null,p_beat_id:form.beat_id||null,p_effective_from:form.effective_from,p_effective_to:form.effective_to||null,p_is_primary:form.is_primary});if(error)throw error;toast.success('Salesman route/beat assignment saved with data scopes.');}
      setOpen(false);setForm({user_id:'',territory_id:'',route_id:'',beat_id:'',effective_from:dateToday(),effective_to:'',is_primary:true});await reload();
    }catch(err){toast.error(err instanceof Error?err.message:'Unable to assign salesman scope');}finally{setBusy(false);}
  };
  const assignmentName=(id:string,items:any[],code:string,name:string)=>{const r=items.find(x=>x.id===id);return r?`${r[code]??''} ${r[name]??''}`.trim():'—';};
  return <div className="module-page"><PageHeading eyebrow="ROUTE TO MARKET / FIELD FORCE" title="Salesman Route & Beat Mapping" description="Assign effective-dated territory, route and beat scopes through the database authorization RPC." action={<button className="button primary" onClick={()=>setOpen(true)}><Plus size={16}/> Assign salesman</button>}/><div className="summary-strip"><Summary label="Assignments" value={assignments.length}/><Summary label="Active salesman users" value={members.length} tone="blue"/><Summary label="Mapped routes" value={routes.length} tone="green"/><Summary label="Mapped beats" value={beats.length} tone="amber"/></div><div className="content-card"><div className="table-toolbar"><div><strong>Assignment history</strong><span className="table-subtitle">Historical assignments are preserved; new assignments create new effective scope rows.</span></div><button className="icon-button" onClick={()=>void reload()}><RefreshCw size={16}/></button></div>{loading?<div className="table-loading"><span className="spinner"/>Loading assignments…</div>:<div className="table-scroll"><table className="data-table"><thead><tr><th>User UUID</th><th>Territory</th><th>Route</th><th>Beat</th><th>Effective From</th><th>Effective To</th><th>Primary</th></tr></thead><tbody>{assignments.map(a=><tr key={a.id}><td>{members.find(m=>m.user_id===a.user_id)?.profiles?.full_name??a.user_id}</td><td>{assignmentName(a.territory_id,territories,'code','name')}</td><td>{assignmentName(a.route_id,routes,'route_code','name')}</td><td>{assignmentName(a.beat_id,beats,'beat_code','name')}</td><td>{a.effective_from}</td><td>{a.effective_to??'Current'}</td><td>{a.is_primary?'Yes':'No'}</td></tr>)}{!assignments.length&&<tr><td colSpan={7} className="muted-cell">No assignments found.</td></tr>}</tbody></table></div>}</div>
    {open&&<Modal title="Assign route and beat scope" onClose={()=>setOpen(false)} onSubmit={save} submitText="Save assignment" busy={busy}><div className="form-grid"><Field label="Salesman / Route Supervisor" value={form.user_id} onChange={(v:string)=>setForm({...form,user_id:v})} required options={members.map(m=>({value:m.user_id,label:`${m.profiles?.full_name??m.user_id} · ${m.roles?.code??''}`}))}/><Field label="Territory" value={form.territory_id} onChange={(v:string)=>setForm({...form,territory_id:v,route_id:'',beat_id:''})} options={territories.map(t=>({value:t.id,label:`${t.code} · ${t.name}`}))}/><Field label="Route" value={form.route_id} onChange={(v:string)=>setForm({...form,route_id:v,beat_id:''})} options={routes.filter(r=>!form.territory_id||r.territory_id===form.territory_id).map(r=>({value:r.id,label:`${r.route_code} · ${r.name}`}))}/><Field label="Beat" value={form.beat_id} onChange={(v:string)=>setForm({...form,beat_id:v})} options={beats.filter(b=>!form.route_id||b.route_id===form.route_id).map(b=>({value:b.id,label:`${b.beat_code} · ${b.name}`}))}/><Field label="Effective From" type="date" value={form.effective_from} onChange={(v:string)=>setForm({...form,effective_from:v})} required/><Field label="Effective To" type="date" value={form.effective_to} onChange={(v:string)=>setForm({...form,effective_to:v})}/><label className="form-field"><span>Primary assignment</span><div className="checkbox-field"><input type="checkbox" checked={form.is_primary} onChange={e=>setForm({...form,is_primary:e.target.checked})}/> Primary</div></label></div><div className="callout warning"><ShieldCheck size={17}/><span>The secure database function validates the user's company role, route/beat hierarchy and effective dates, then creates matching data-scope records.</span></div></Modal>}
  </div>;
}

export function InvoiceSeriesPage() {
  const {activeOrganization,user}=useAuth();const {rows,loading,reload}=useRows('invoice_series','financial_year');
  const [open,setOpen]=useState(false);const [busy,setBusy]=useState(false);const [form,setForm]=useState({financial_year:'2026-27',prefix:'FP/26-27/',gstin:'',padding:'4',next_number:'1'});
  const save=async(e:React.FormEvent)=>{e.preventDefault();if(!activeOrganization||!supabase||user?.isDemo)return toast.error('Connect a live company workspace to configure invoice series.');setBusy(true);try{const {error}=await supabase.from('invoice_series').insert({organization_id:activeOrganization.id,financial_year:form.financial_year,prefix:form.prefix,gstin:form.gstin||activeOrganization.gstin,padding:Number(form.padding),next_number:Number(form.next_number),is_active:true});if(error)throw error;toast.success('Invoice series created');setOpen(false);await reload();}catch(err){toast.error(err instanceof Error?err.message:'Unable to create invoice series');}finally{setBusy(false);}};
  const toggle=async(row:any)=>{if(!supabase)return;const {error}=await supabase.from('invoice_series').update({is_active:!row.is_active}).eq('id',row.id).eq('organization_id',activeOrganization?.id);if(error)toast.error(error.message);else{toast.success('Invoice series status updated');await reload();}};
  return <div className="module-page"><PageHeading eyebrow="COMPANY SETTINGS / TAX DOCUMENTS" title="Invoice Numbering Series" description="Configure legal registration and financial-year invoice prefixes. The sequence is advanced atomically when a GST invoice is posted." action={<button className="button primary" onClick={()=>setOpen(true)}><Plus size={16}/> New series</button>}/><div className="content-card"><div className="table-toolbar"><div><strong>Company invoice series</strong><span className="table-subtitle">The next number is not manually edited after transactions begin.</span></div><button className="icon-button" onClick={()=>void reload()}><RefreshCw size={16}/></button></div><WorkflowTable loading={loading} rows={rows} columns={[{key:'financial_year',label:'Financial Year'},{key:'gstin',label:'GSTIN'},{key:'prefix',label:'Prefix'},{key:'next_number',label:'Next Number'},{key:'padding',label:'Padding'},{key:'is_active',label:'Active'}]} actions={row=><button className="button secondary small" onClick={()=>void toggle(row)}>{row.is_active?'Deactivate':'Activate'}</button>}/></div>
    {open&&<Modal title="Create invoice series" onClose={()=>setOpen(false)} onSubmit={save} submitText="Create series" busy={busy}><div className="form-grid"><Field label="Financial Year" value={form.financial_year} onChange={(v:string)=>setForm({...form,financial_year:v})} required/><Field label="Invoice Prefix" value={form.prefix} onChange={(v:string)=>setForm({...form,prefix:v})} required/><Field label="GSTIN" value={form.gstin} onChange={(v:string)=>setForm({...form,gstin:v.toUpperCase()})} placeholder={activeOrganization?.gstin??'Supplier GSTIN'}/><Field label="Padding" type="number" value={form.padding} onChange={(v:string)=>setForm({...form,padding:v})} required/><Field label="Starting number" type="number" value={form.next_number} onChange={(v:string)=>setForm({...form,next_number:v})} required/></div><div className="callout warning"><ShieldCheck size={17}/><span>Confirm the complete historical invoice register before setting the starting number. Never reuse an issued invoice number.</span></div></Modal>}
  </div>;
}

function FinanceNotesPage({kind}:{kind:'credit'|'debit'}) {
  const table=kind==='credit'?'credit_notes':'debit_notes';const permission=kind==='credit'?'billing.credit_note':'billing.debit_note';
  const {activeOrganization,user,can}=useAuth();const {rows,loading,reload}=useRows(table,'created_at');const {rows:customers}=useRows('customers','name');
  const [open,setOpen]=useState(false);const [busy,setBusy]=useState(false);const [form,setForm]=useState({note_no:'',customer_id:'',invoice_id:'',note_date:dateToday(),reason:'',taxable_value:'0',cgst_amount:'0',sgst_amount:'0',igst_amount:'0'});
  const canCreate=can(permission) || user?.isGlobalAdmin;
  const total=Number(form.taxable_value||0)+Number(form.cgst_amount||0)+Number(form.sgst_amount||0)+Number(form.igst_amount||0);
  const save=async(e:React.FormEvent)=>{e.preventDefault();if(!activeOrganization||!supabase||user?.isDemo)return toast.error('Connect a live company workspace to create financial notes.');if(!form.customer_id||!form.reason||total<=0)return toast.error('Customer, reason and positive total are required.');setBusy(true);try{const {error}=await supabase.from(table).insert({organization_id:activeOrganization.id,note_no:form.note_no||makeNo(kind==='credit'?'CN':'DN'),customer_id:form.customer_id,invoice_id:form.invoice_id||null,note_date:form.note_date,reason:form.reason,taxable_value:Number(form.taxable_value),cgst_amount:Number(form.cgst_amount),sgst_amount:Number(form.sgst_amount),igst_amount:Number(form.igst_amount),grand_total:total,created_by:user?.id,status:'Draft'});if(error)throw error;toast.success(`${kind==='credit'?'Credit':'Debit'} note saved as draft`);setOpen(false);await reload();}catch(err){toast.error(err instanceof Error?err.message:'Unable to save note');}finally{setBusy(false);}};
  const post=async(row:any)=>{if(!supabase)return;const rpc=kind==='credit'?'post_credit_note':'post_debit_note';if(!confirm(`Post ${row.note_no}? This creates a permanent customer-ledger entry.`))return;const {error}=await supabase.rpc(rpc,kind==='credit'?{p_note_id:row.id}:{p_note_id:row.id});if(error)toast.error(error.message);else{toast.success(`${kind==='credit'?'Credit':'Debit'} note posted to customer ledger`);await reload();}};
  return <div className="module-page"><PageHeading eyebrow="GST BILLING / ADJUSTMENTS" title={kind==='credit'?'Credit Notes':'Debit Notes'} description={kind==='credit'?'Create approved customer credits for returns, rate differences and commercial adjustments.':'Create additional customer debits for under-billing and approved commercial adjustments.'} action={canCreate?<button className="button primary" onClick={()=>setOpen(true)}><Plus size={16}/> Create draft</button>:undefined}/><div className="callout warning"><ShieldCheck size={17}/><span>Posting creates a permanent customer-ledger credit/debit. Confirm tax components and reference invoice before posting. Statutory treatment must be reviewed by the company accountant.</span></div><div className="content-card"><div className="table-toolbar"><div><strong>{kind==='credit'?'Credit':'Debit'} note register</strong><span className="table-subtitle">Drafts can be reviewed; posted records are immutable.</span></div><button className="icon-button" onClick={()=>void reload()}><RefreshCw size={16}/></button></div><WorkflowTable loading={loading} rows={rows} columns={[{key:'note_no',label:'Note No.'},{key:'note_date',label:'Date',format:'date'},{key:'customer_id',label:'Customer'},{key:'invoice_id',label:'Invoice Reference'},{key:'reason',label:'Reason'},{key:'taxable_value',label:'Taxable',format:'money'},{key:'grand_total',label:'Total',format:'money'},{key:'status',label:'Status',format:'status'}]} actions={row=>row.status==='Draft'&&can(permission)?<button className="button primary small" onClick={()=>void post(row)}>Post to ledger</button>:<span className="muted-cell">—</span>}/></div>
    {open&&<Modal title={`Create ${kind==='credit'?'credit':'debit'} note draft`} onClose={()=>setOpen(false)} onSubmit={save} submitText="Save draft" busy={busy}><div className="form-grid"><Field label="Note Number (optional)" value={form.note_no} onChange={(v:string)=>setForm({...form,note_no:v})}/><Field label="Customer" value={form.customer_id} onChange={(v:string)=>setForm({...form,customer_id:v})} options={customers.map(c=>({value:c.id,label:`${c.customer_code} · ${c.name}`}))} required/><Field label="Date" type="date" value={form.note_date} onChange={(v:string)=>setForm({...form,note_date:v})} required/><Field label="Reference Invoice UUID (optional)" value={form.invoice_id} onChange={(v:string)=>setForm({...form,invoice_id:v})}/><Field label="Taxable Value" type="number" value={form.taxable_value} onChange={(v:string)=>setForm({...form,taxable_value:v})}/><Field label="CGST" type="number" value={form.cgst_amount} onChange={(v:string)=>setForm({...form,cgst_amount:v})}/><Field label="SGST" type="number" value={form.sgst_amount} onChange={(v:string)=>setForm({...form,sgst_amount:v})}/><Field label="IGST" type="number" value={form.igst_amount} onChange={(v:string)=>setForm({...form,igst_amount:v})}/><div className="form-field"><span>Calculated Note Total</span><strong className="numeric-cell">{money(total)}</strong></div><label className="form-field"><span>Reason *</span><textarea rows={3} value={form.reason} onChange={e=>setForm({...form,reason:e.target.value})} required/></label></div></Modal>}
  </div>;
}
export function CreditNotesPage(){return <FinanceNotesPage kind="credit"/>;}
export function DebitNotesPage(){return <FinanceNotesPage kind="debit"/>;}
