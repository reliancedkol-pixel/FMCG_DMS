export type AppProfile = {
  user_id: string;
  full_name: string;
  email: string | null;
  phone: string | null;
  is_global_super_admin: boolean;
  is_active: boolean;
};

export type Organization = {
  id: string;
  name: string;
  display_name: string;
  gstin: string | null;
  state: string | null;
  state_code: string | null;
  status: string;
};

export type Membership = {
  id: string;
  organization_id: string;
  user_id: string;
  role_id: string;
  user_type_id: string | null;
  is_active: boolean;
  effective_from: string;
  effective_to: string | null;
  roles?: { name: string; code: string } | null;
};

export type AppUser = {
  id: string;
  email: string;
  name: string;
  role: string;
  initials: string;
  isGlobalAdmin?: boolean;
  isDemo?: boolean;
};

export type FieldType = 'text' | 'number' | 'date' | 'select' | 'textarea' | 'email' | 'checkbox';

export type FieldConfig = {
  name: string;
  label: string;
  type?: FieldType;
  required?: boolean;
  options?: string[];
  placeholder?: string;
  readOnly?: boolean;
  wide?: boolean;
};

export type ModuleConfig = {
  id: string;
  title: string;
  description: string;
  table: string;
  permission: string;
  columns: { key: string; label: string; format?: 'currency' | 'date' | 'status' | 'percent' }[];
  fields: FieldConfig[];
  readOnly?: boolean;
  sort?: string;
  filter?: string;
};
