import { useState } from 'react';
import { ArrowRight, Boxes, Building2, LockKeyhole, Mail, ShieldCheck, ShoppingCart, UserPlus } from 'lucide-react';
import { toast } from 'sonner';
import { useAuth } from '../auth/AuthProvider';

export default function Login() {
  const { signIn, signUp, startDemo, configured } = useAuth();
  const [mode, setMode] = useState<'login' | 'signup'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [fullName, setFullName] = useState('');
  const [bootstrapSecret, setBootstrapSecret] = useState('');
  const [busy, setBusy] = useState(false);

  const submit = async (event: React.FormEvent) => {
    event.preventDefault();
    setBusy(true);
    try {
      if (mode === 'login') {
        await signIn(email, password);
        toast.success('Welcome back');
      } else {
        await signUp(email, password, fullName, bootstrapSecret || undefined);
        toast.success('Account created. Check your email if confirmation is enabled.');
      }
    } catch (error) {
      toast.error(error instanceof Error ? error.message : 'Authentication failed');
    } finally { setBusy(false); }
  };

  return (
    <main className="login-screen">
      <section className="login-story">
        <div className="brand-lockup light">
          <div className="brand-mark"><Boxes size={22} /></div>
          <div><strong>FMCG DMS</strong><span>Distribution Management Platform</span></div>
        </div>
        <div className="story-copy">
          <div className="eyebrow">ONE PLATFORM · MULTIPLE BUSINESSES</div>
          <h1>Run your distribution business with <em>complete control.</em></h1>
          <p>From outlet mapping and beat plans to GST billing, delivery, collections and customer credit — in one connected operating system.</p>
          <div className="story-points">
            <div><RouteIcon /><span>Route-to-market and PJP execution</span></div>
            <div><ShoppingCart size={18} /><span>Order-to-cash operations</span></div>
            <div><ShieldCheck size={18} /><span>Company-level roles and privileges</span></div>
          </div>
        </div>
        <div className="story-footer">MULTI-COMPANY FMCG OPERATIONS <span>•</span> INDIA</div>
      </section>
      <section className="login-panel">
        <div className="login-card">
          <div className="mobile-brand brand-lockup">
            <div className="brand-mark"><Boxes size={20} /></div><div><strong>FMCG DMS</strong><span>Distribution Management</span></div>
          </div>
          <div className="login-heading">
            <div className="login-icon"><LockKeyhole size={20} /></div>
            <div className="eyebrow">SECURE WORKSPACE</div>
            <h2>{mode === 'login' ? 'Sign in to your account' : 'Create administrator account'}</h2>
            <p>{mode === 'login' ? 'Use your registered business account to continue.' : 'Create the first account, then bootstrap it as Global Super Admin.'}</p>
          </div>
          {!configured && <div className="setup-alert"><Building2 size={17} /><span>Supabase is not connected yet. Configure the environment variables to enable live authentication.</span></div>}
          <form onSubmit={submit} className="auth-form">
            {mode === 'signup' && <label>Full name<input value={fullName} onChange={(e) => setFullName(e.target.value)} placeholder="Your full name" required autoComplete="name" /></label>}
            <label>Email address<div className="input-icon"><Mail size={16} /><input type="email" value={email} onChange={(e) => setEmail(e.target.value)} placeholder="admin@company.com" required autoComplete="email" /></div></label>
            <label>Password<div className="input-icon"><LockKeyhole size={16} /><input type="password" value={password} onChange={(e) => setPassword(e.target.value)} placeholder="Enter password" required minLength={8} autoComplete={mode === 'login' ? 'current-password' : 'new-password'} /></div></label>
            {mode === 'signup' && <label>Initial Global Admin Secret <span className="optional-label">optional</span><input type="password" value={bootstrapSecret} onChange={(e) => setBootstrapSecret(e.target.value)} placeholder="Provided in Supabase Edge Function secrets" /><small>Only works when the database has no Global Super Admin.</small></label>}
            <button className="button primary wide" disabled={busy || !configured}>{busy ? 'Please wait…' : mode === 'login' ? 'Sign in' : 'Create account'}<ArrowRight size={17} /></button>
          </form>
          <div className="auth-switch">{mode === 'login' ? 'New to this platform?' : 'Already have an account?'} <button onClick={() => setMode(mode === 'login' ? 'signup' : 'login')}>{mode === 'login' ? 'Create account' : 'Sign in'}</button></div>
          <div className="login-separator"><span>OR</span></div>
          <button className="button secondary wide demo-button" onClick={startDemo}><UserPlus size={17} /> Explore demo workspace</button>
          <p className="demo-disclaimer">Demo workspace uses sample records stored in this browser only. It is not connected to your company database.</p>
        </div>
        <div className="login-bottom">Protected company data <span>·</span> Role-based access <span>·</span> Audited transactions</div>
      </section>
    </main>
  );
}

function RouteIcon() { return <MapIcon />; }
function MapIcon() { return <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round"><path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3z"/><path d="M9 3v15m6-12v15"/><path d="M5.5 9.5h1m10 4h1"/></svg>; }
