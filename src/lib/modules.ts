import type { ModuleConfig } from './types';

export type NavGroup = { label: string; items: { id: string; label: string; icon: string; permission?: string; globalOnly?: boolean }[] };

export const navGroups: NavGroup[] = [
  { label: 'OVERVIEW', items: [
    { id: 'dashboard', label: 'Dashboard', icon: 'LayoutDashboard', permission: 'dashboard.view' },
    { id: 'reports', label: 'Reports & Analytics', icon: 'ChartNoAxesCombined', permission: 'reports.view' },
  ] },
  { label: 'PLATFORM CONTROL', items: [
    { id: 'companies', label: 'Companies', icon: 'Building2', permission: 'organizations.manage', globalOnly: true },
    { id: 'databaseManager', label: 'Database Manager', icon: 'Database', globalOnly: true },
    { id: 'users', label: 'Users & Invitations', icon: 'Users', permission: 'users.view' },
    { id: 'userTypes', label: 'User Types & Roles', icon: 'ContactRound', permission: 'users.manage' },
    { id: 'groups', label: 'User Groups', icon: 'UsersRound', permission: 'groups.view' },
    { id: 'roleTemplates', label: 'Role Templates', icon: 'ContactRound', permission: 'users.manage' },
    { id: 'authorization', label: 'Privileges & Access', icon: 'ShieldCheck', permission: 'permissions.manage' },
  ] },
  { label: 'MASTER DATA', items: [
    { id: 'products', label: 'Products & SKU', icon: 'Package', permission: 'products.view' },
    { id: 'customers', label: 'Customers', icon: 'Store', permission: 'customers.view' },
    { id: 'outlets', label: 'Outlets', icon: 'MapPin', permission: 'outlets.view' },
    { id: 'outletMap', label: 'Outlet Geographic Map', icon: 'MapPinned', permission: 'outlets.view' },
    { id: 'priceLists', label: 'Price Lists', icon: 'Tags', permission: 'pricing.view' },
    { id: 'pricing', label: 'Customer Product Rates', icon: 'Tags', permission: 'pricing.view' },
    { id: 'discounts', label: 'Discount Schemes', icon: 'Percent', permission: 'discounts.view' },
    { id: 'discountRules', label: 'Discount Rules & Slabs', icon: 'Percent', permission: 'discounts.view' },
  ] },
  { label: 'ROUTE TO MARKET', items: [
    { id: 'territories', label: 'Territories', icon: 'Map', permission: 'territories.view' },
    { id: 'routes', label: 'Routes', icon: 'Route', permission: 'routes.view' },
    { id: 'beats', label: 'Beats', icon: 'GitBranch', permission: 'beats.view' },
    { id: 'beatMapping', label: 'Beat–Outlet Mapping', icon: 'Network', permission: 'outlets.view' },
    { id: 'salesmanMapping', label: 'Salesman Mapping', icon: 'UserRoundCog', permission: 'users.view' },
    { id: 'pjp', label: 'PJP & Visit Plans', icon: 'CalendarDays', permission: 'visits.view' },
    { id: 'visits', label: 'Actual Visits', icon: 'MapPinned', permission: 'visits.view' },
  ] },
  { label: 'SALES & OPERATIONS', items: [
    { id: 'orders', label: 'Sales Orders', icon: 'ShoppingCart', permission: 'orders.view' },
    { id: 'billing', label: 'GST Billing', icon: 'ReceiptText', permission: 'billing.view' },
    { id: 'creditNotes', label: 'Credit Notes', icon: 'FileMinus2', permission: 'billing.view' },
    { id: 'debitNotes', label: 'Debit Notes', icon: 'FilePlus2', permission: 'billing.view' },
    { id: 'inventory', label: 'Inventory', icon: 'Boxes', permission: 'inventory.view' },
    { id: 'delivery', label: 'Delivery Management', icon: 'Truck', permission: 'delivery.view' },
  ] },
  { label: 'FINANCE', items: [
    { id: 'payments', label: 'Collections & Receipts', icon: 'WalletCards', permission: 'payments.view' },
    { id: 'accounts', label: 'Customer Ledger & Credit', icon: 'BookOpenCheck', permission: 'accounts.view' },
  ] },
  { label: 'DATA & SETTINGS', items: [
    { id: 'imports', label: 'Data Import Centre', icon: 'FileUp', permission: 'imports.view' },
    { id: 'settings', label: 'Branch & Company Settings', icon: 'Settings2', permission: 'settings.view' },
    { id: 'invoiceSeries', label: 'Invoice Series', icon: 'ReceiptText', permission: 'settings.manage' },
  ] },
];

export const moduleConfigs: Record<string, ModuleConfig> = {
  companies: {
    id: 'companies', title: 'Company Management', description: 'Create and manage independent FMCG businesses and their legal GST identities.', table: 'organizations', permission: 'organizations.manage', sort: 'created_at',
    columns: [{ key: 'display_name', label: 'Company' }, { key: 'gstin', label: 'GSTIN' }, { key: 'state', label: 'State' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [
      { name: 'name', label: 'Legal Company Name', required: true }, { name: 'display_name', label: 'Display Name', required: true },
      { name: 'gstin', label: 'GSTIN' }, { name: 'pan', label: 'PAN' }, { name: 'email', label: 'Email', type: 'email' }, { name: 'phone', label: 'Phone' },
      { name: 'registered_address', label: 'Registered Address', type: 'textarea', wide: true }, { name: 'state', label: 'State' }, { name: 'state_code', label: 'GST State Code' },
      { name: 'financial_year_start_month', label: 'Financial Year Start Month', type: 'number' }, { name: 'currency_code', label: 'Currency', placeholder: 'INR' }, { name: 'timezone', label: 'Timezone', placeholder: 'Asia/Kolkata' },
    ],
  },
  products: {
    id: 'products', title: 'Product & SKU Master', description: 'Maintain SKU identity, pack information, HSN, GST, MRP and base selling rates.', table: 'products', permission: 'products.view', sort: 'sku',
    columns: [{ key: 'sku', label: 'SKU' }, { key: 'name', label: 'Product' }, { key: 'brand', label: 'Brand' }, { key: 'mrp', label: 'MRP', format: 'currency' }, { key: 'base_rate', label: 'Base Rate', format: 'currency' }, { key: 'gst_rate', label: 'GST', format: 'percent' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [
      { name: 'mat_id', label: 'MAT ID' }, { name: 'sku', label: 'SKU ID', required: true }, { name: 'name', label: 'SKU Description', required: true },
      { name: 'brand', label: 'Brand' }, { name: 'department', label: 'Department' }, { name: 'category', label: 'Category' }, { name: 'flavour', label: 'Flavour' },
      { name: 'pack_size', label: 'Pack Size' }, { name: 'unit', label: 'Unit', placeholder: 'PCS' }, { name: 'barcode', label: 'EAN / Barcode' },
      { name: 'hsn_code', label: 'HSN Code' }, { name: 'gst_rate', label: 'GST Rate (%)', type: 'number' }, { name: 'mrp', label: 'MRP', type: 'number' },
      { name: 'base_rate', label: 'Base Selling Rate', type: 'number' }, { name: 'purchase_basic', label: 'Purchase Basic', type: 'number' },
      { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] },
    ],
  },
  customers: {
    id: 'customers', title: 'Customer Accounts', description: 'Retailer, distributor and institutional customer master with GST and credit settings.', table: 'customers', permission: 'customers.view', sort: 'name',
    columns: [{ key: 'customer_code', label: 'Customer ID' }, { key: 'name', label: 'Customer' }, { key: 'gstin', label: 'GSTIN' }, { key: 'phone', label: 'Mobile' }, { key: 'credit_limit', label: 'Credit Limit', format: 'currency' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [
      { name: 'customer_code', label: 'Customer Code', required: true }, { name: 'name', label: 'Legal / Customer Name', required: true }, { name: 'trade_name', label: 'Trade Name' },
      { name: 'customer_type', label: 'Customer Type', type: 'select', options: ['General Trade', 'Modern Trade', 'Supermarket', 'Hypermarket', 'Institutional', 'Distributor', 'E-Commerce'] },
      { name: 'gstin', label: 'GSTIN' }, { name: 'pan', label: 'PAN' }, { name: 'phone', label: 'Phone' }, { name: 'email', label: 'Email', type: 'email' },
      { name: 'billing_address', label: 'Billing Address', type: 'textarea', wide: true }, { name: 'shipping_address', label: 'Shipping Address', type: 'textarea', wide: true },
      { name: 'state', label: 'State' }, { name: 'state_code', label: 'State Code' }, { name: 'district', label: 'District' }, { name: 'pincode', label: 'PIN Code' },
      { name: 'credit_limit', label: 'Credit Limit', type: 'number' }, { name: 'credit_days', label: 'Credit Days', type: 'number' }, { name: 'opening_balance', label: 'Opening Balance', type: 'number' },
      { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive', 'On Hold'] },
    ],
  },
  outlets: {
    id: 'outlets', title: 'Retail Outlets', description: 'Physical outlet locations linked to commercial customer accounts.', table: 'outlets', permission: 'outlets.view', sort: 'name',
    columns: [{ key: 'outlet_code', label: 'Outlet ID' }, { key: 'name', label: 'Outlet' }, { key: 'customer_id', label: 'Customer ID' }, { key: 'district', label: 'District' }, { key: 'town', label: 'Town' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [
      { name: 'outlet_code', label: 'Outlet Code', required: true }, { name: 'name', label: 'Outlet Name', required: true }, { name: 'customer_id', label: 'Customer UUID' },
      { name: 'outlet_type', label: 'Outlet Type', type: 'select', options: ['General Trade', 'Supermarket', 'Kirana', 'Restaurant', 'Institutional', 'Modern Trade'] },
      { name: 'phone', label: 'Phone' }, { name: 'address', label: 'Address', type: 'textarea', wide: true }, { name: 'state', label: 'State' },
      { name: 'district', label: 'District' }, { name: 'town', label: 'Town / Area' }, { name: 'pincode', label: 'PIN Code' },
      { name: 'latitude', label: 'Latitude', type: 'number' }, { name: 'longitude', label: 'Longitude', type: 'number' }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] },
    ],
  },
  territories: {
    id: 'territories', title: 'Territories', description: 'Configure the geographic sales coverage hierarchy.', table: 'territories', permission: 'territories.view', sort: 'name',
    columns: [{ key: 'code', label: 'Code' }, { key: 'name', label: 'Territory' }, { key: 'state', label: 'State' }, { key: 'district', label: 'District' }, { key: 'town', label: 'Town' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'code', label: 'Territory Code', required: true }, { name: 'name', label: 'Territory Name', required: true }, { name: 'state', label: 'State' }, { name: 'district', label: 'District' }, { name: 'town', label: 'Town' }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
  routes: {
    id: 'routes', title: 'Route Management', description: 'Create operational sales routes within territories.', table: 'routes', permission: 'routes.view', sort: 'route_code',
    columns: [{ key: 'route_code', label: 'Route Code' }, { key: 'name', label: 'Route' }, { key: 'territory_id', label: 'Territory ID' }, { key: 'route_type', label: 'Frequency' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'route_code', label: 'Route Code', required: true }, { name: 'name', label: 'Route Name', required: true }, { name: 'territory_id', label: 'Territory UUID' }, { name: 'route_type', label: 'Route Type', type: 'select', options: ['Daily', 'Weekly', 'Fortnightly', 'Monthly', 'Special'] }, { name: 'effective_from', label: 'Effective From', type: 'date' }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
  beats: {
    id: 'beats', title: 'Beat Management', description: 'Create beats under routes and define default visit cadence.', table: 'beats', permission: 'beats.view', sort: 'beat_code',
    columns: [{ key: 'beat_code', label: 'Beat Code' }, { key: 'name', label: 'Beat' }, { key: 'route_id', label: 'Route ID' }, { key: 'visit_frequency', label: 'Frequency' }, { key: 'default_visit_day', label: 'Visit Day' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'beat_code', label: 'Beat Code', required: true }, { name: 'name', label: 'Beat Name', required: true }, { name: 'route_id', label: 'Route UUID', required: true }, { name: 'visit_frequency', label: 'Visit Frequency', type: 'select', options: ['Daily', 'Weekly', 'Fortnightly', 'Monthly', 'Custom'] }, { name: 'default_visit_day', label: 'Default Visit Day', type: 'select', options: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
  beatMapping: {
    id: 'beatMapping', title: 'Beat–Outlet Mapping', description: 'Assign outlets to beats with visit day, sequence and effective period.', table: 'beat_outlets', permission: 'outlets.view', sort: 'visit_sequence',
    columns: [{ key: 'beat_id', label: 'Beat UUID' }, { key: 'outlet_id', label: 'Outlet UUID' }, { key: 'visit_day', label: 'Visit Day' }, { key: 'visit_sequence', label: 'Sequence' }, { key: 'planned_arrival', label: 'Planned Arrival' }, { key: 'effective_from', label: 'Effective From', format: 'date' }],
    fields: [{ name: 'beat_id', label: 'Beat UUID', required: true }, { name: 'outlet_id', label: 'Outlet UUID', required: true }, { name: 'visit_day', label: 'Visit Day', type: 'select', options: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] }, { name: 'visit_sequence', label: 'Visit Sequence', type: 'number', required: true }, { name: 'planned_arrival', label: 'Planned Arrival (HH:MM)' }, { name: 'effective_from', label: 'Effective From', type: 'date' }, { name: 'effective_to', label: 'Effective To', type: 'date' }],
  },
  salesmanMapping: {
    id: 'salesmanMapping', title: 'Salesman Route / Beat Assignment', description: 'Assign salesmen to territory, route and beat with effective dates.', table: 'salesman_assignments', permission: 'users.view', sort: 'effective_from',
    columns: [{ key: 'user_id', label: 'User UUID' }, { key: 'territory_id', label: 'Territory UUID' }, { key: 'route_id', label: 'Route UUID' }, { key: 'beat_id', label: 'Beat UUID' }, { key: 'effective_from', label: 'From', format: 'date' }, { key: 'effective_to', label: 'To', format: 'date' }],
    fields: [{ name: 'user_id', label: 'Salesman User UUID', required: true }, { name: 'territory_id', label: 'Territory UUID' }, { name: 'route_id', label: 'Route UUID' }, { name: 'beat_id', label: 'Beat UUID' }, { name: 'effective_from', label: 'Effective From', type: 'date', required: true }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'is_primary', label: 'Primary Assignment', type: 'checkbox' }],
  },
  pjp: {
    id: 'pjp', title: 'Permanent Journey Plan', description: 'Create salesman journey plans with route/beat schedules and outlet visits.', table: 'visit_plans', permission: 'visits.view', sort: 'effective_from',
    columns: [{ key: 'name', label: 'PJP Name' }, { key: 'salesman_id', label: 'Salesman UUID' }, { key: 'route_id', label: 'Route UUID' }, { key: 'beat_id', label: 'Beat UUID' }, { key: 'visit_day', label: 'Visit Day' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'name', label: 'PJP Name', required: true }, { name: 'salesman_id', label: 'Salesman UUID', required: true }, { name: 'route_id', label: 'Route UUID' }, { name: 'beat_id', label: 'Beat UUID' }, { name: 'visit_day', label: 'Visit Day', type: 'select', options: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'] }, { name: 'effective_from', label: 'Effective From', type: 'date', required: true }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'status', label: 'Status', type: 'select', options: ['Draft', 'Active', 'Inactive'] }],
  },
  visits: {
    id: 'visits', title: 'Outlet Visits', description: 'Track actual visit check-in, check-out, GPS capture and visit outcomes.', table: 'visit_logs', permission: 'visits.view', sort: 'visit_date', readOnly: true,
    columns: [{ key: 'visit_date', label: 'Visit Date', format: 'date' }, { key: 'outlet_id', label: 'Outlet UUID' }, { key: 'salesman_id', label: 'Salesman UUID' }, { key: 'check_in_at', label: 'Check-in' }, { key: 'check_out_at', label: 'Check-out' }, { key: 'outcome', label: 'Outcome' }, { key: 'status', label: 'Status', format: 'status' }], fields: [],
  },
  pricing: {
    id: 'pricing', title: 'Customer Product Rates', description: 'Manage approved customer-specific rates with effective-date history.', table: 'customer_product_rates', permission: 'pricing.view', sort: 'effective_from',
    columns: [{ key: 'customer_id', label: 'Customer UUID' }, { key: 'product_id', label: 'Product UUID' }, { key: 'rate', label: 'Rate', format: 'currency' }, { key: 'mrp', label: 'MRP', format: 'currency' }, { key: 'effective_from', label: 'From', format: 'date' }, { key: 'approval_status', label: 'Approval', format: 'status' }],
    fields: [{ name: 'customer_id', label: 'Customer UUID', required: true }, { name: 'product_id', label: 'Product UUID', required: true }, { name: 'rate', label: 'Billing Rate', type: 'number', required: true }, { name: 'mrp', label: 'MRP', type: 'number' }, { name: 'effective_from', label: 'Effective From', type: 'date', required: true }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'approval_status', label: 'Approval Status', type: 'select', options: ['Pending', 'Approved', 'Rejected'] }],
  },
  discounts: {
    id: 'discounts', title: 'Discount Schemes', description: 'Create product, customer and customer-product schemes with approval controls.', table: 'discount_schemes', permission: 'discounts.view', sort: 'effective_from',
    columns: [{ key: 'scheme_code', label: 'Scheme Code' }, { key: 'name', label: 'Scheme' }, { key: 'scope', label: 'Scope' }, { key: 'discount_type', label: 'Type' }, { key: 'discount_value', label: 'Value' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'scheme_code', label: 'Scheme Code', required: true }, { name: 'name', label: 'Scheme Name', required: true }, { name: 'scope', label: 'Scope', type: 'select', options: ['Product', 'Customer', 'Customer Product', 'Category', 'Order'] }, { name: 'discount_type', label: 'Discount Type', type: 'select', options: ['Percentage', 'Fixed Amount', 'Free Quantity', 'Slab'] }, { name: 'customer_id', label: 'Customer UUID' }, { name: 'product_id', label: 'Product UUID' }, { name: 'discount_value', label: 'Discount Value', type: 'number' }, { name: 'effective_from', label: 'Effective From', type: 'date', required: true }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'approval_required', label: 'Approval Required', type: 'checkbox' }, { name: 'status', label: 'Status', type: 'select', options: ['Draft', 'Pending', 'Approved', 'Active', 'Inactive'] }],
  },
  groups: {
    id: 'groups', title: 'User Groups', description: 'Group users by operating team and apply additional permission bundles.', table: 'user_groups', permission: 'groups.view', sort: 'name',
    columns: [{ key: 'code', label: 'Group Code' }, { key: 'name', label: 'Group Name' }, { key: 'description', label: 'Description' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'code', label: 'Group Code', required: true }, { name: 'name', label: 'Group Name', required: true }, { name: 'description', label: 'Description', type: 'textarea', wide: true }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
  userTypes: {
    id: 'userTypes', title: 'User Types & Role Templates', description: 'Maintain business user classifications and company role templates.', table: 'user_types', permission: 'users.manage', sort: 'name',
    columns: [{ key: 'code', label: 'Type Code' }, { key: 'name', label: 'User Type' }, { key: 'description', label: 'Description' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'code', label: 'Type Code', required: true }, { name: 'name', label: 'User Type', required: true }, { name: 'description', label: 'Description', type: 'textarea', wide: true }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },

  priceLists: {
    id: 'priceLists', title: 'Price Lists', description: 'Maintain company, channel, territory and customer price lists with effective dates.', table: 'price_lists', permission: 'pricing.view', sort: 'effective_from',
    columns: [{ key: 'price_list_name', label: 'Price List' }, { key: 'customer_id', label: 'Customer UUID' }, { key: 'product_id', label: 'Product UUID' }, { key: 'channel', label: 'Channel' }, { key: 'rate', label: 'Rate', format: 'currency' }, { key: 'mrp', label: 'MRP', format: 'currency' }, { key: 'effective_from', label: 'From', format: 'date' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'price_list_name', label: 'Price List Name', required: true }, { name: 'customer_id', label: 'Customer UUID' }, { name: 'product_id', label: 'Product UUID' }, { name: 'channel', label: 'Channel' }, { name: 'territory_id', label: 'Territory UUID' }, { name: 'rate', label: 'Rate', type: 'number' }, { name: 'mrp', label: 'MRP', type: 'number' }, { name: 'effective_from', label: 'Effective From', type: 'date', required: true }, { name: 'effective_to', label: 'Effective To', type: 'date' }, { name: 'status', label: 'Status', type: 'select', options: ['Draft', 'Approved', 'Inactive'] }],
  },
  discountRules: {
    id: 'discountRules', title: 'Discount Rules & Slabs', description: 'Configure customer/product/category conditions, quantity slabs, priority, discount and free quantity.', table: 'discount_rules', permission: 'discounts.view', sort: 'priority',
    columns: [{ key: 'scheme_id', label: 'Scheme UUID' }, { key: 'customer_id', label: 'Customer UUID' }, { key: 'product_id', label: 'Product UUID' }, { key: 'category', label: 'Category' }, { key: 'min_qty', label: 'Minimum Qty' }, { key: 'discount_value', label: 'Discount Value' }, { key: 'free_qty', label: 'Free Qty' }, { key: 'priority', label: 'Priority' }],
    fields: [{ name: 'scheme_id', label: 'Discount Scheme UUID', required: true }, { name: 'customer_id', label: 'Customer UUID' }, { name: 'product_id', label: 'Product UUID' }, { name: 'category', label: 'Product Category' }, { name: 'min_qty', label: 'Minimum Quantity', type: 'number' }, { name: 'discount_value', label: 'Discount Value', type: 'number' }, { name: 'free_qty', label: 'Free Quantity', type: 'number' }, { name: 'priority', label: 'Priority (lower runs first)', type: 'number' }],
  },
  roleTemplates: {
    id: 'roleTemplates', title: 'Role Templates', description: 'Maintain company-level roles and link them to configurable user types.', table: 'roles', permission: 'users.manage', sort: 'name',
    columns: [{ key: 'code', label: 'Role Code' }, { key: 'name', label: 'Role Name' }, { key: 'user_type_id', label: 'User Type UUID' }, { key: 'description', label: 'Description' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'code', label: 'Role Code', required: true }, { name: 'name', label: 'Role Name', required: true }, { name: 'user_type_id', label: 'User Type UUID' }, { name: 'description', label: 'Description', type: 'textarea', wide: true }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
  settings: {
    id: 'settings', title: 'Company Settings', description: 'Maintain branch, GST registration and invoice numbering configuration.', table: 'branches', permission: 'settings.view', sort: 'name',
    columns: [{ key: 'code', label: 'Branch Code' }, { key: 'name', label: 'Branch' }, { key: 'state', label: 'State' }, { key: 'district', label: 'District' }, { key: 'status', label: 'Status', format: 'status' }],
    fields: [{ name: 'code', label: 'Branch Code', required: true }, { name: 'name', label: 'Branch Name', required: true }, { name: 'address', label: 'Address', type: 'textarea', wide: true }, { name: 'state', label: 'State' }, { name: 'district', label: 'District' }, { name: 'status', label: 'Status', type: 'select', options: ['Active', 'Inactive'] }],
  },
};
