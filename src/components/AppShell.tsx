import { useMemo, useState } from 'react';
import {
  Activity, Bell, ChevronDown, ChevronsUpDown, CircleHelp, Command, LogOut, Menu, Search, Database,
  X, type LucideIcon,
  LayoutDashboard, BarChart3, Building2, Users, UserCog, ShieldCheck, Package, Store, MapPin, Tags,
  Percent, Map, Route, GitBranch, Network, CalendarDays, MapPinned, ShoppingCart, Receipt, Boxes,
  Truck, Wallet, BookOpen, FileUp, FileMinus2, FilePlus2, Settings, ContactRound, UsersRound, UserRoundCog,
} from 'lucide-react';
import { useAuth } from '../auth/AuthProvider';
import { navGroups } from '../lib/modules';

const iconMap: Record<string, LucideIcon> = {
  LayoutDashboard, ChartNoAxesCombined: BarChart3, Building2, Database, Users, ContactRound, ShieldCheck, Package, Store, MapPin, Tags, Percent,
  Map, Route, GitBranch, Network, UserRoundCog, CalendarDays, MapPinned, ShoppingCart, ReceiptText: Receipt, Boxes, Truck, WalletCards: Wallet,
  BookOpenCheck: BookOpen, FileUp, FileMinus2, FilePlus2, Settings2: Settings, UsersRound,
};

export default function AppShell({ page, setPage, children }: { page: string; setPage: (id: string) => void; children: React.ReactNode }) {
  const { user, organizations, activeOrganization, selectOrganization, signOut, can } = useAuth();
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [orgOpen, setOrgOpen] = useState(false);
  const [query, setQuery] = useState('');
  const [helpOpen, setHelpOpen] = useState(false);

  const visibleGroups = useMemo(() => navGroups.map((group) => ({
    ...group,
    items: group.items.filter((item) => {
      if (item.globalOnly && !user?.isGlobalAdmin) return false;
      if (item.permission && !can(item.permission) && !user?.isGlobalAdmin) return false;
      return item.label.toLowerCase().includes(query.toLowerCase());
    }),
  })).filter((group) => group.items.length), [can, query, user?.isGlobalAdmin]);

  const currentLabel = navGroups.flatMap((g) => g.items).find((i) => i.id === page)?.label ?? 'Dashboard';

  return (
    <div className="app-shell">
      {sidebarOpen && <button className="mobile-scrim" onClick={() => setSidebarOpen(false)} aria-label="Close navigation" />}
      <aside className={`sidebar ${sidebarOpen ? 'open' : ''}`}>
        <div className="sidebar-brand">
          <div className="brand-mark"><Boxes size={21} /></div>
          <div><strong>FMCG DMS</strong><span>Distribution Suite</span></div>
          <button className="icon-button sidebar-close" onClick={() => setSidebarOpen(false)}><X size={18} /></button>
        </div>
        <div className="org-switch-wrap">
          <button className="org-switch" onClick={() => setOrgOpen(!orgOpen)}>
            <div className="org-monogram">{activeOrganization?.display_name?.slice(0, 1) ?? 'G'}</div>
            <div className="org-switch-text"><span>{user?.isGlobalAdmin ? 'GLOBAL WORKSPACE' : 'ACTIVE COMPANY'}</span><strong>{activeOrganization?.display_name ?? (user?.isGlobalAdmin ? 'All companies' : 'No company assigned')}</strong></div>
            <ChevronsUpDown size={15} />
          </button>
          {orgOpen && <div className="org-popover">{organizations.map((org) => <button key={org.id} onClick={() => { selectOrganization(org.id); setOrgOpen(false); }} className={org.id === activeOrganization?.id ? 'selected' : ''}><span className="org-dot" />{org.display_name}</button>)}{!organizations.length && <p>No companies available yet.</p>}</div>}
        </div>
        <div className="nav-search"><Search size={15} /><input value={query} onChange={(e) => setQuery(e.target.value)} placeholder="Find a module…" /><kbd>⌘ K</kbd></div>
        <nav className="sidebar-nav">
          {visibleGroups.map((group) => <div className="nav-group" key={group.label}>
            <div className="nav-group-label">{group.label}</div>
            {group.items.map((item) => {
              const Icon = iconMap[item.icon] ?? Activity;
              return <button key={item.id} className={`nav-item ${page === item.id ? 'active' : ''}`} onClick={() => { setPage(item.id); setSidebarOpen(false); }}><Icon size={17} strokeWidth={1.8} /><span>{item.label}</span>{page === item.id && <span className="nav-active-mark" />}</button>;
            })}
          </div>)}
        </nav>
        <div className="sidebar-bottom">
          <button className="nav-item" onClick={() => setHelpOpen(!helpOpen)}><CircleHelp size={17} /><span>Help & setup</span></button>
          {helpOpen && <div className="help-popover"><strong>Workspace help</strong><p>Use Settings to verify company GST details and invoice series. Assign route and beat scopes before activating Salesmen.</p><button onClick={() => setPage('settings')}>Open settings</button></div>}
          <div className="sidebar-user">
            <div className="avatar">{user?.initials ?? 'U'}</div>
            <div className="sidebar-user-meta"><strong>{user?.name}</strong><span>{user?.role}</span></div>
            <button className="icon-button logout-icon" onClick={() => void signOut()} title="Sign out"><LogOut size={16} /></button>
          </div>
        </div>
      </aside>
      <main className="main-panel">
        <header className="topbar">
          <button className="icon-button mobile-menu" onClick={() => setSidebarOpen(true)}><Menu size={20} /></button>
          <div className="breadcrumb"><span>Workspace</span><span className="crumb-slash">/</span><strong>{currentLabel}</strong></div>
          <div className="topbar-actions">
            {user?.isDemo && <span className="demo-pill">DEMO DATA</span>}
            {activeOrganization && <span className="topbar-company"><Building2 size={14} />{activeOrganization.display_name}</span>}
            <button className="icon-button notification-button" title="Notifications"><Bell size={17} /><i /></button>
            <div className="topbar-divider" />
            <div className="topbar-user"><div className="avatar small">{user?.initials}</div><div><strong>{user?.name}</strong><span>{user?.role}</span></div><ChevronDown size={14} /></div>
          </div>
        </header>
        <div className="page-content">{children}</div>
        <footer className="app-footer"><span>FMCG DMS · Distribution Management Platform</span><span><Command size={12} /> Secure workspace</span></footer>
      </main>
    </div>
  );
}
