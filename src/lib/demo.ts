export const demoRows: Record<string, any[]> = {
  organizations: [{ id: 'demo-org', name: 'Frozen Planet', display_name: 'Frozen Planet', gstin: '19GPNPS1850C1ZK', pan: 'AAHFF5825H', state: 'West Bengal', state_code: '19', status: 'Active' }],
  products: [
    { id: 'p1', mat_id: '10106011', sku: '1001', name: 'IC - Vanila 80 ml Cup', brand: 'Metro Dairy', department: 'Ice Cream', category: 'Cup', flavour: 'Vanila', pack_size: '80 ml', unit: 'PCS', hsn_code: '21050000', gst_rate: 5, mrp: 136.8, base_rate: 120.6, status: 'Active' },
    { id: 'p2', mat_id: '10106031', sku: '1002', name: 'IC - Two in One 80 ml Cup', brand: 'Metro Dairy', department: 'Ice Cream', category: 'Cup', flavour: 'Two in One', pack_size: '80 ml', unit: 'PCS', hsn_code: '21050000', gst_rate: 5, mrp: 136.8, base_rate: 120.6, status: 'Active' },
    { id: 'p3', sku: 'F21037', name: 'Keventer Chicken Sausages Breakfast 250 GM', brand: 'Keventer', category: 'Frozen Food', pack_size: '250 GM', unit: 'PCS', hsn_code: '16010000', gst_rate: 5, mrp: 160, base_rate: 145, status: 'Active' },
  ],
  customers: [
    { id: 'c1', customer_code: 'GSTCUS-01', name: 'Dasingleshwar Pvt Ltd', customer_type: 'General Trade', gstin: '21AAGCD9378K1Z9', phone: '7008138664', state: 'Odisha', state_code: '21', district: 'Cuttack', credit_limit: 80000, credit_days: 21, opening_balance: 0, status: 'Active' },
    { id: 'c2', customer_code: 'GSTCUS-02', name: 'M/s Magnus Marine', customer_type: 'General Trade', gstin: '21ABHFM8547Q1ZM', phone: '9777642030', state: 'Odisha', state_code: '21', district: 'Balasore', credit_limit: 100000, credit_days: 30, opening_balance: 0, status: 'Active' },
    { id: 'c3', customer_code: 'GSTCUS-03', name: 'SELECT — VERIFY CUSTOMER', customer_type: 'General Trade', gstin: '19AEMFS2046C1Z1', phone: '9836618899', state: 'West Bengal', state_code: '19', district: 'Kolkata', credit_limit: 0, credit_days: 0, status: 'On Hold' },
  ],
  outlets: [
    { id: 'o1', outlet_code: 'OUT-001', name: 'Magnus Marine - Balasore', customer_id: 'c2', outlet_type: 'General Trade', state: 'Odisha', district: 'Balasore', town: 'Balasore', latitude: 21.4942, longitude: 86.9336, status: 'Active' },
    { id: 'o2', outlet_code: 'OUT-002', name: 'Dasingleshwar - Cuttack', customer_id: 'c1', outlet_type: 'General Trade', state: 'Odisha', district: 'Cuttack', town: 'Cuttack', latitude: 20.4625, longitude: 85.8830, status: 'Active' },
  ],
  territories: [{ id: 't1', code: 'ODI-01', name: 'Odisha Coastal', state: 'Odisha', district: 'Balasore / Cuttack', town: 'Coastal Odisha', status: 'Active' }],
  routes: [{ id: 'r1', route_code: 'RT-OD-01', name: 'Balasore Market Route', territory_id: 't1', route_type: 'Weekly', status: 'Active' }],
  beats: [{ id: 'b1', beat_code: 'BT-001', name: 'Balasore Town Beat', route_id: 'r1', visit_frequency: 'Weekly', default_visit_day: 'Wednesday', status: 'Active' }],
  beat_outlets: [{ id: 'bo1', beat_id: 'b1', outlet_id: 'o1', visit_day: 'Wednesday', visit_sequence: 1, planned_arrival: '10:00' }, { id: 'bo2', beat_id: 'b1', outlet_id: 'o2', visit_day: 'Wednesday', visit_sequence: 2, planned_arrival: '11:30' }],
  salesman_assignments: [{ id: 'sa1', user_id: 'demo-salesman', territory_id: 't1', route_id: 'r1', beat_id: 'b1', effective_from: new Date().toISOString().slice(0, 10), is_primary: true }],
  visit_plans: [{ id: 'vp1', name: 'Balasore Wednesday PJP', salesman_id: 'demo-salesman', route_id: 'r1', beat_id: 'b1', visit_day: 'Wednesday', effective_from: new Date().toISOString().slice(0, 10), status: 'Active' }],
  visit_logs: [{ id: 'vl1', visit_date: new Date().toISOString().slice(0, 10), outlet_id: 'o1', salesman_id: 'demo-salesman', check_in_at: '10:06', check_out_at: '10:24', outcome: 'ORDER BOOKED', status: 'Completed' }],
  customer_product_rates: [{ id: 'pr1', customer_id: 'c2', product_id: 'p1', rate: 120.6, mrp: 136.8, effective_from: '2026-12-01', approval_status: 'Approved' }],
  discount_schemes: [{ id: 'ds1', scheme_code: 'DEC-5', name: 'December 5% Product Scheme', scope: 'Product', discount_type: 'Percentage', product_id: 'p1', discount_value: 5, effective_from: '2026-12-01', approval_required: true, status: 'Approved' }],
  user_groups: [{ id: 'g1', code: 'ADMIN', name: 'Company Admin Team', description: 'Company administrators', status: 'Active' }, { id: 'g2', code: 'SALES', name: 'Sales Team', description: 'Field sales and route execution', status: 'Active' }],
  user_types: [{ id: 'ut1', code: 'SUB_ADMIN', name: 'Sub-admin', description: 'Company operational administration', status: 'Active' }, { id: 'ut2', code: 'SALESMAN', name: 'Salesman', description: 'Field sales and customer visits', status: 'Active' }],
  branches: [{ id: 'br1', code: 'FP-KOL', name: 'Kolkata Distribution Centre', state: 'West Bengal', district: 'Kolkata', status: 'Active' }],
  orders: [{ id: 'ord1', order_no: 'SO-2627-0001', order_date: new Date().toISOString().slice(0, 10), customer_id: 'c2', outlet_id: 'o1', salesman_id: 'demo-salesman', status: 'Submitted', grand_total: 11372.4, remarks: 'Demo order' }],
  invoices: [{ id: 'inv1', invoice_no: 'FP/26-27/0001', invoice_date: '2026-12-12', customer_id: 'c2', supplier_gstin: '19GPNPS1850C1ZK', customer_gstin: '21ABHFM8547Q1ZM', taxable_value: 10830.86, cgst_amount: 0, sgst_amount: 0, igst_amount: 541.54, grand_total: 11372.4, status: 'Posted' }],
  inventory_balances: [{ id: 'ib1', product_id: 'p1', opening_qty: 250, available_qty: 225, reserved_qty: 25, reorder_level: 40 }, { id: 'ib2', product_id: 'p2', opening_qty: 180, available_qty: 180, reserved_qty: 0, reorder_level: 30 }],
  deliveries: [{ id: 'd1', delivery_no: 'DLV-0001', invoice_id: 'inv1', salesman_id: 'demo-salesman', delivery_date: new Date().toISOString().slice(0, 10), status: 'Assigned' }],
  payment_receipts: [{ id: 'pay1', receipt_no: 'RCPT-0001', customer_id: 'c2', invoice_id: 'inv1', received_date: new Date().toISOString().slice(0, 10), amount: 5000, payment_method: 'UPI', reference_no: 'DEMO-UPI-001', status: 'Verified' }],
  customer_ledger_entries: [{ id: 'le1', customer_id: 'c2', entry_date: '2026-12-12', entry_type: 'INVOICE', debit: 11372.4, credit: 0, narration: 'GST invoice FP/26-27/0001' }, { id: 'le2', customer_id: 'c2', entry_date: new Date().toISOString().slice(0, 10), entry_type: 'PAYMENT', debit: 0, credit: 5000, narration: 'UPI receipt RCPT-0001' }],
  import_batches: [],
  migration_staging_records: [],
};

export function rowsForDemo(table: string) {
  return [...(demoRows[table] ?? [])];
}
