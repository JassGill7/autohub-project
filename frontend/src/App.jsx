import React, { createContext, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { api } from './api.js';

const NotificationContext = createContext({
  notify: () => {},
  confirm: async () => false,
  prompt: async () => null
});

function useNotifications() {
  return useContext(NotificationContext);
}

function canAccessPage(page, user) {
  if (page === 'browse' || page === 'about') return true;
  if (page === 'sell' || page === 'wishlist') return !user || user.role === 'CUSTOMER';
  if (page === 'customer') return user?.role === 'CUSTOMER';
  if (page === 'dealer') return user?.role === 'DEALER';
  if (page === 'admin') return user?.role === 'ADMIN';
  return false;
}

export function NotificationProvider({ children }) {
  const [toasts, setToasts] = useState([]);
  const [dialog, setDialog] = useState(null);
  const [values, setValues] = useState({});
  const dialogResolver = useRef(null);
  const nextId = useRef(0);

  const dismissToast = id => setToasts(current => current.filter(toast => toast.id !== id));
  const notify = (message, type = 'success') => {
    const id = ++nextId.current;
    setToasts(current => [...current, { id, message, type }]);
    window.setTimeout(() => dismissToast(id), 5000);
  };
  const ask = options => new Promise(resolve => {
    if (dialogResolver.current) dialogResolver.current(null);
    dialogResolver.current = resolve;
    setValues(Object.fromEntries((options.fields || []).map(field => [field.name, field.value ?? ''])));
    setDialog(options);
  });
  const closeDialog = result => {
    dialogResolver.current?.(result);
    dialogResolver.current = null;
    setDialog(null);
  };
  const confirm = (message, title = 'Please confirm') => ask({
    title, message, confirmLabel: 'Continue', fields: []
  });
  const prompt = options => ask(options);

  useEffect(() => {
    if (!dialog) return undefined;
    const onKeyDown = event => {
      if (event.key === 'Escape') closeDialog(null);
    };
    window.addEventListener('keydown', onKeyDown);
    return () => window.removeEventListener('keydown', onKeyDown);
  }, [dialog]);

  return <NotificationContext.Provider value={{ notify, confirm, prompt }}>
    {children}
    <div className="toast-region" aria-live="polite" aria-atomic="false">
      {toasts.map(toast => <div className={`toast toast-${toast.type}`} key={toast.id} role={toast.type === 'error' ? 'alert' : 'status'}>
        <span className="toast-icon" aria-hidden="true">{toast.type === 'error' ? '!' : '✓'}</span>
        <span>{toast.message}</span>
        <button type="button" aria-label="Dismiss notification" onClick={() => dismissToast(toast.id)}>×</button>
      </div>)}
    </div>
    {dialog&&<div className="dialog-backdrop" onMouseDown={event => {
      if (event.target === event.currentTarget) closeDialog(null);
    }}>
      <form className="action-dialog" role="dialog" aria-modal="true" aria-labelledby="action-dialog-title" onSubmit={event => {
        event.preventDefault();
        closeDialog(dialog.fields?.length ? values : true);
      }}>
        <span className="dialog-icon" aria-hidden="true">{dialog.fields?.length ? '✎' : '?'}</span>
        <h2 id="action-dialog-title">{dialog.title}</h2>
        {dialog.message&&<p>{dialog.message}</p>}
        {dialog.fields?.map(field => <label key={field.name}>
          <span>{field.label}</span>
          <input
            autoFocus={field === dialog.fields[0]}
            type={field.type || 'text'}
            value={values[field.name] ?? ''}
            placeholder={field.placeholder || ''}
            required={field.required !== false}
            min={field.min}
            step={field.step}
            onChange={event => setValues(current => ({ ...current, [field.name]: event.target.value }))}
          />
        </label>)}
        <div className="dialog-actions">
          <button type="button" className="dialog-cancel" onClick={() => closeDialog(null)}>Cancel</button>
          <button type="submit" className={dialog.danger ? 'dialog-confirm danger-confirm' : 'dialog-confirm'}>{dialog.confirmLabel || 'Confirm'}</button>
        </div>
      </form>
    </div>}
  </NotificationContext.Provider>;
}

const money = value => new Intl.NumberFormat('en-IN', {
  style: 'currency', currency: 'INR', maximumFractionDigits: 0
}).format(value || 0);

function Auth({ onClose, onAuth }) {
  const [mode, setMode] = useState('login');
  const [form, setForm] = useState({});
  const [error, setError] = useState('');
  const submit = async e => {
    e.preventDefault(); setError('');
    try {
      if (mode === 'login') {
        const data = await api('/auth/login', { method: 'POST', body: JSON.stringify(form) });
        onAuth(data);
      } else {
        await api('/auth/register', { method: 'POST', body: JSON.stringify(form) });
        setMode('login');
      }
    } catch (e) { setError(e.message); }
  };
  const set = (k,v) => setForm(f => ({...f,[k]:v}));
  return <div className="modal-backdrop" onMouseDown={onClose}>
    <form className="modal auth-modal" onSubmit={submit} onMouseDown={e=>e.stopPropagation()}>
      <button type="button" className="close" onClick={onClose}>×</button>
      <span className="eyebrow">{mode === 'login' ? 'Welcome to AutoHub' : 'Join AutoHub'}</span>
      <h2>{mode === 'login' ? 'Welcome back' : 'Create customer account'}</h2>
      <p className="modal-copy">{mode === 'login' ? 'Sign in to manage enquiries, reservations and saved cars.' : 'Create an account to start your next car journey.'}</p>
      {mode === 'register' && <>
        <input placeholder="Full name" value={form.fullName||''} onChange={e=>set('fullName',e.target.value)} required/>
        <input placeholder="Phone" value={form.phone||''} onChange={e=>set('phone',e.target.value)} required/>
      </>}
      <input type="email" placeholder="Email" value={form.email||''} onChange={e=>set('email',e.target.value)} required/>
      <input type="password" placeholder="Password" value={form.password||''} onChange={e=>set('password',e.target.value)} required/>
      {error && <p className="error">{error}</p>}
      <button className="primary" type="submit">{mode === 'login' ? 'Login' : 'Register'}</button>
      <button type="button" className="link" onClick={()=>setMode(mode==='login'?'register':'login')}>
        {mode === 'login' ? 'New customer? Register' : 'Already have an account? Login'}
      </button>
    </form>
  </div>;
}

function Filters({ catalog, value, onChange }) {
  const update = (k,v) => onChange({...value,[k]:v});
  const options = (items,key='id',label='name') => items.map(x =>
    <option key={x[key]} value={x[key]}>{x[label]}</option>);
  return <aside className="filters">
    <div className="filter-head"><div><span className="eyebrow">Refine search</span><h3>Filters</h3></div><button type="button" className="link" onClick={()=>onChange({sort:'price_asc'})}>Reset</button></div>
    <select value={value.makeId||''} onChange={e=>update('makeId',e.target.value)}><option value="">All makes</option>{options(catalog.makes||[])}</select>
    <select value={value.modelId||''} onChange={e=>update('modelId',e.target.value)}><option value="">All models</option>{options(catalog.models||[])}</select>
    <select value={value.bodyType||''} onChange={e=>update('bodyType',e.target.value)}><option value="">Body type</option>{(catalog.bodyTypes||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={value.fuel||''} onChange={e=>update('fuel',e.target.value)}><option value="">Fuel</option>{(catalog.fuels||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={value.transmission||''} onChange={e=>update('transmission',e.target.value)}><option value="">Transmission</option>{(catalog.transmissions||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={value.color||''} onChange={e=>update('color',e.target.value)}><option value="">Color</option>{(catalog.colors||[]).map(x=><option key={x.color}>{x.color}</option>)}</select>
    <select value={value.city||''} onChange={e=>update('city',e.target.value)}><option value="">City</option>{(catalog.cities||[]).map(x=><option key={x.city}>{x.city}</option>)}</select>
    <input type="number" placeholder="Max mileage" value={value.maxMileage||''} onChange={e=>update('maxMileage',e.target.value)}/>
    <input type="number" placeholder="Min price" value={value.minPrice||''} onChange={e=>update('minPrice',e.target.value)}/>
    <input type="number" placeholder="Max price" value={value.maxPrice||''} onChange={e=>update('maxPrice',e.target.value)}/>
    <input type="number" placeholder="Min year" value={value.minYear||''} onChange={e=>update('minYear',e.target.value)}/>
    <input type="number" placeholder="Max year" value={value.maxYear||''} onChange={e=>update('maxYear',e.target.value)}/>
    <input placeholder="Keyword" value={value.keyword||''} onChange={e=>update('keyword',e.target.value)}/>
    <select value={value.sort||'price_asc'} onChange={e=>update('sort',e.target.value)}>
      <option value="price_asc">Price low to high</option><option value="price_desc">Price high to low</option>
      <option value="year_desc">Newest</option><option value="year_asc">Oldest</option><option value="count_desc">Most cars</option>
    </select>
  </aside>;
}

function CarCard({ card, filters, user }) {
  const [open,setOpen]=useState(false), [cars,setCars]=useState([]), [busy,setBusy]=useState(false);
  const { notify } = useNotifications();
  const loadCars=async()=>{ const q=new URLSearchParams(); ['minPrice','maxPrice','maxMileage','city','keyword'].forEach(k=>filters[k]&&q.set(k,filters[k]));
    setCars(await api(`/configurations/${card.configuration_id}/cars?${q}`)); };
  useEffect(()=>{ if(open) loadCars().catch(e=>notify(e.message,'error')); },[user]);
  const expand=async()=>{ if(!open){ try { await loadCars(); setOpen(true); } catch(e) { notify(e.message,'error'); } } else setOpen(false); };
  const enquire=async car=>{
    if(!user){ notify('Please log in to send an enquiry.','error'); return; }
    setBusy(true);
    try { await api('/enquiries',{method:'POST',body:JSON.stringify({carId:car.id,message:'I am interested in this car.'})});
      setCars(current=>current.map(item=>item.id===car.id?{...item,has_active_enquiry:true}:item));
      notify('Your enquiry has been submitted.'); }
    catch(e){notify(e.message,'error');} finally{setBusy(false);}
  };
  const wish=async car=>{
    if(!user){notify('Please log in to use your wishlist.','error');return;}
    try {
      const result=await api(`/wishlist/${car.id}`,{method:'POST'});
      setCars(current=>current.map(item=>item.id===car.id?{...item,in_wishlist:result.inWishlist}:item));
      notify(result.inWishlist?'Car added to your wishlist.':'Car removed from your wishlist.');
    } catch(e){notify(e.message,'error');}
  };
  return <article className="card">
    <div className="card-image">{card.image_url?<img src={card.image_url} alt={`${card.make_name} ${card.model_name}`} onError={e=>e.currentTarget.style.display='none'}/>:<span className="car-placeholder">AH</span>}<span className="availability">{card.car_count} available</span></div>
    <div className="card-body">
      <span className="card-kicker">{card.year} · {card.fuel}</span>
      <h3>{card.make_name} <span>{card.model_name}</span></h3><p className="card-specs">{card.transmission} · {card.color}</p>
      <div className="stats"><span>{card.dealership_count} dealerships</span><strong>From {money(card.min_price)}</strong></div>
      <button className="primary" onClick={expand}>{open?'Hide cars':'View cars'}</button>
    </div>
    {open&&<div className="car-list">{cars.sort((a,b)=>a.price-b.price).map(car=>
      <div className="car-row" key={car.id}>
        <div><b>{money(car.price)}</b><p>{car.mileage} km · {car.city} · {car.dealership_name}</p>
          {car.status==='RESERVED'&&<span className="badge reserved">Reserved</span>} <span>{car.interested_count||0} interested</span></div>
        <div><button className={car.in_wishlist?'is-wishlisted':''} aria-pressed={Boolean(car.in_wishlist)} onClick={()=>wish(car)}>{car.in_wishlist?'♥ Wishlisted':'♡ Wishlist'}</button>
          {car.has_active_enquiry?<span className="badge enquiry-active">Active enquiry</span>:<button disabled={busy} onClick={()=>enquire(car)}>Enquire</button>}</div>
      </div>)}</div>}
  </article>;
}

function Browse({ user }) {
  const [catalog,setCatalog]=useState({}),[filters,setFilters]=useState({sort:'price_asc'}),[data,setData]=useState({items:[],total:0});
  useEffect(()=>{api('/catalog').then(setCatalog)},[]);
  useEffect(()=>{const q=new URLSearchParams({...filters,page:'1',pageSize:'12'}); api('/cars?'+q).then(setData)},[filters]);
  return <main className="browse">
    <section className="hero">
      <div className="hero-content"><span className="eyebrow">Curated. Verified. Ready.</span><h1>Find a car that<br/><em>fits your life.</em></h1><p>Explore trusted inventory from verified dealerships, all in one effortless place.</p><div className="hero-trust"><span>✓ Verified listings</span><span>✓ Transparent pricing</span><span>✓ Secure enquiries</span></div></div>
      <div className="hero-art" aria-hidden="true"><div className="orbit orbit-one"></div><div className="orbit orbit-two"></div><div className="hero-badge"><span>Trusted network</span><strong>Verified<br/>dealerships</strong></div><div className="car-silhouette">AH</div></div>
    </section>
    <div className="browse-layout"><Filters catalog={catalog} value={filters} onChange={setFilters}/>
      <section><div className="result-head"><h2>Available cars</h2><span>{data.total} configurations</span></div>
      <div className="grid">{data.items.map(c=><CarCard key={c.configuration_id} card={c} filters={filters} user={user}/>)}</div></section>
    </div>
  </main>;
}

function SellForm({ onAdded }) {
  const [catalog,setCatalog]=useState({}),[form,setForm]=useState({});
  const { notify } = useNotifications();
  useEffect(()=>{api('/catalog').then(setCatalog)},[]);
  const set=(k,v)=>setForm(f=>({...f,[k]:v}));
  const submit=async e=>{e.preventDefault();try{await api('/sell-requests',{method:'POST',body:JSON.stringify({...form,modelId:+form.modelId,year:+form.year,mileage:+form.mileage,askingPrice:+form.askingPrice})});setForm({});onAdded();notify('Your sell request has been posted.')}catch(e){notify(e.message,'error')}};
  return <form className="modal dashboard-form" onSubmit={submit}>
    <h3>Post a sell request</h3>
    <select value={form.modelId||''} onChange={e=>set('modelId',e.target.value)} required><option value="">Model</option>{(catalog.models||[]).map(m=><option key={m.id} value={m.id}>{m.name}</option>)}</select>
    <input placeholder="Registration" value={form.regNumber||''} onChange={e=>set('regNumber',e.target.value)} required/>
    <input type="number" placeholder="Year" value={form.year||''} onChange={e=>set('year',e.target.value)} required/>
    <input type="number" placeholder="Mileage" value={form.mileage||''} onChange={e=>set('mileage',e.target.value)} required/>
    <input type="number" placeholder="Asking price" value={form.askingPrice||''} onChange={e=>set('askingPrice',e.target.value)} required/>
    <select value={form.fuel||''} onChange={e=>set('fuel',e.target.value)} required><option value="">Fuel</option>{(catalog.fuels||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={form.transmission||''} onChange={e=>set('transmission',e.target.value)} required><option value="">Transmission</option>{(catalog.transmissions||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={form.color||''} onChange={e=>set('color',e.target.value)} required><option value="">Color</option>{(catalog.colors||[]).map(x=><option key={x.color}>{x.color}</option>)}</select>
    <button className="primary">Post request</button>
  </form>;
}

function SellPage({ user, onAuth }) {
  const [submitted,setSubmitted]=useState(false);
  return <main className="content-page sell-page">
    <section className="page-intro">
      <span className="eyebrow">Sell with confidence</span>
      <h1>Turn your car into<br/><em>your next opportunity.</em></h1>
      <p>Share your car details and receive offers from verified dealerships. Simple, transparent and entirely on your terms.</p>
      <div className="process-list">
        <div><b>01</b><span><strong>Tell us about your car</strong>Share the essentials and your asking price.</span></div>
        <div><b>02</b><span><strong>Receive verified offers</strong>Compare offers from trusted dealerships.</span></div>
        <div><b>03</b><span><strong>Choose what works</strong>Accept the offer that feels right for you.</span></div>
      </div>
    </section>
    <section className="page-form-panel">
      {submitted?<div className="success-panel"><span>✓</span><h2>Request posted</h2><p>Your sell request is now live. You can review dealership offers from My activity.</p><button className="primary" onClick={()=>setSubmitted(false)}>Post another car</button></div>
        :user?<><div className="form-heading"><span className="eyebrow">Your vehicle</span><h2>Post a sell request</h2><p>Fields marked as required help dealerships give you a better offer.</p></div><SellForm onAdded={()=>setSubmitted(true)}/></>
        :<div className="login-prompt"><span className="prompt-icon">A</span><h2>Sign in to sell your car</h2><p>Create or sign in to your customer account to post a request and compare offers.</p><button className="primary" onClick={onAuth}>Login / Register</button></div>}
    </section>
  </main>;
}

function WishlistPage({ user, onAuth, onBrowse }) {
  const [items,setItems]=useState([]),[loading,setLoading]=useState(false),[error,setError]=useState('');
  useEffect(()=>{
    if(!user){setItems([]);return;}
    setLoading(true);setError('');
    api('/wishlist').then(setItems).catch(e=>setError(e.message)).finally(()=>setLoading(false));
  },[user]);
  const remove=async car=>{
    try{await api(`/wishlist/${car.id}`,{method:'POST'});setItems(xs=>xs.filter(x=>x.id!==car.id));}
    catch(e){setError(e.message);}
  };
  return <main className="content-page wishlist-page">
    <div className="page-header centered"><span className="eyebrow">Saved for later</span><h1>Your wishlist</h1><p>Keep the cars you love in one place, ready when you are.</p></div>
    {!user?<div className="empty-state"><span className="empty-icon">♡</span><h2>Build your shortlist</h2><p>Sign in to save cars, compare options and come back whenever you are ready.</p><button className="primary" onClick={onAuth}>Login / Register</button></div>
      :loading?<p className="loading-state">Loading your saved cars...</p>
      :error?<p className="error">{error}</p>
      :items.length===0?<div className="empty-state"><span className="empty-icon">♡</span><h2>Your wishlist is empty</h2><p>Explore the available inventory and tap Wishlist on any car that catches your eye.</p><button className="primary" onClick={onBrowse}>Browse cars</button></div>
      :<div className="wishlist-grid">{items.map(car=><article className="wishlist-card" key={car.id}>
        <div className="wishlist-image">{car.image_url?<img src={car.image_url} alt={`${car.make_name} ${car.model_name}`} onError={e=>e.currentTarget.style.display='none'}/>:<span>AH</span>}<button aria-label={`Remove ${car.make_name} ${car.model_name} from wishlist`} onClick={()=>remove(car)}>♡</button></div>
        <div><span className="card-kicker">{car.year} · {car.fuel}</span><h3>{car.make_name} {car.model_name}</h3><p>{car.transmission} · {car.color} · {car.city}</p><strong>{money(car.price)}</strong><button className="secondary" onClick={onBrowse}>View inventory</button></div>
      </article>)}</div>}
  </main>;
}

function AboutPage() {
  return <main className="content-page about-page">
    <section className="about-hero"><div><span className="eyebrow">About AutoHub</span><h1>Making every car journey<br/><em>feel simpler.</em></h1><p>AutoHub brings verified dealerships and motivated buyers together in one clear, trusted marketplace.</p></div><div className="about-mark">AH</div></section>
    <section className="value-grid">
      <article><span>01</span><h2>Verified by design</h2><p>Every dealership and listing is part of a structured marketplace built around transparency.</p></article>
      <article><span>02</span><h2>Clear from day one</h2><p>See the details, compare pricing and take the next step without unnecessary guesswork.</p></article>
      <article><span>03</span><h2>Built around people</h2><p>Whether you are buying or selling, the journey stays focused on your needs and choices.</p></article>
    </section>
    <section className="about-story"><div><span className="eyebrow">Our story</span><h2>A better way to move forward</h2></div><p>We created AutoHub to remove the friction from finding and selling cars. From a clear inventory experience to a simple sell-request flow, every part of the platform is designed to help you move forward with confidence.</p></section>
  </main>;
}

function AccountSettings({ user, onClose }) {
  const [tab,setTab]=useState('overview'),[profile,setProfile]=useState(user||{}),[loading,setLoading]=useState(true),[profileError,setProfileError]=useState('');
  const [form,setForm]=useState({}),[error,setError]=useState(''),[saved,setSaved]=useState(false);
  useEffect(()=>{
    setLoading(true);setProfileError('');
    api('/account/profile').then(setProfile).catch(e=>setProfileError(e.message)).finally(()=>setLoading(false));
  },[]);
  const set=(k,v)=>setForm(f=>({...f,[k]:v}));
  const submit=async e=>{
    e.preventDefault();setError('');setSaved(false);
    if(form.newPassword!==form.confirmPassword){setError('New passwords do not match');return;}
    try{await api('/auth/change-password',{method:'POST',body:JSON.stringify({oldPassword:form.oldPassword,newPassword:form.newPassword})});setSaved(true);setForm({});}
    catch(e){setError(e.message);}
  };
  const roleLabel=profile.role==='DEALER'?'Dealer account':profile.role==='ADMIN'?'Administrator account':'Customer account';
  return <div className="modal-backdrop account-backdrop" onMouseDown={onClose}>
    <section className="account-modal" onMouseDown={e=>e.stopPropagation()}>
      <button type="button" className="close" onClick={onClose}>×</button>
      <header className="account-modal-header">
        <div className="account-avatar">{profile.fullName?.[0]||'U'}</div>
        <div><span className="eyebrow">Account profile</span><h2>{profile.fullName||'AutoHub member'}</h2><p>{roleLabel} · {profile.email||user?.email||''}</p></div>
      </header>
      <div className="account-tabs" role="tablist">
        <button className={tab==='overview'?'active':''} onClick={()=>setTab('overview')}>Profile overview</button>
        <button className={tab==='password'?'active':''} onClick={()=>setTab('password')}>Change password</button>
      </div>
      {tab==='overview' ? <div className="account-overview">
        {loading&&<p className="loading-state">Loading your profile...</p>}
        {!loading&&profileError&&<p className="error">{profileError}</p>}
        {!loading&&<><div className="profile-section-heading"><span className="eyebrow">{profile.role==='DEALER'?'Dealer details':'Account details'}</span><h3>{profile.role==='DEALER'?'Your dealership profile':roleLabel}</h3><p>{profile.role==='DEALER'?'The dealer and dealership information attached to your account.':'Your verified AutoHub account information.'}</p></div>
          <div className="profile-card-grid">
            <article className="profile-detail-card"><span>Full name</span><strong>{profile.fullName||'—'}</strong><small>{roleLabel}</small></article>
            <article className="profile-detail-card"><span>Email address</span><strong>{profile.email||'—'}</strong><small>Login email</small></article>
            <article className="profile-detail-card"><span>Phone number</span><strong>{profile.phone||'—'}</strong><small>Account contact</small></article>
            <article className="profile-detail-card"><span>Account role</span><strong>{profile.role||'—'}</strong><small>Access type</small></article>
          </div>
          {profile.role==='DEALER'&&profile.dealership&&<div className="dealership-profile">
            <div className="dealership-profile-head"><div><span className="eyebrow">Linked dealership</span><h3>{profile.dealership.name}</h3><p>{profile.dealership.city}, {profile.dealership.state}</p></div><StatusBadge status={profile.dealership.status}/></div>
            <div className="profile-card-grid">
              <article className="profile-detail-card"><span>Dealership phone</span><strong>{profile.dealership.phone}</strong><small>Public contact</small></article>
              <article className="profile-detail-card"><span>Dealership email</span><strong>{profile.dealership.email}</strong><small>Public contact</small></article>
              <article className="profile-detail-card"><span>Location</span><strong>{profile.dealership.city}</strong><small>{profile.dealership.state}</small></article>
              <article className="profile-detail-card"><span>Dealership ID</span><strong>#{profile.dealership.id}</strong><small>AutoHub network</small></article>
            </div>
          </div>}
        </>}
      </div> : <form className="account-password-form" onSubmit={submit}>
        <div className="profile-section-heading"><span className="eyebrow">Security</span><h3>Change password</h3><p>Use a strong password that you do not use elsewhere.</p></div>
        <label>Current password<input type="password" value={form.oldPassword||''} onChange={e=>set('oldPassword',e.target.value)} required/></label>
        <label>New password<input type="password" minLength="8" value={form.newPassword||''} onChange={e=>set('newPassword',e.target.value)} required/></label>
        <label>Confirm new password<input type="password" minLength="8" value={form.confirmPassword||''} onChange={e=>set('confirmPassword',e.target.value)} required/></label>
        {error&&<p className="error">{error}</p>} {saved&&<p className="success-message">Password changed successfully.</p>}
        <button className="primary">Update password</button>
      </form>}
    </section>
  </div>;
}

function StatusBadge({ status }) {
  const label = status ? status.toString().replaceAll('_',' ') : 'Unknown';
  return <span className={`status-badge status-${label.toLowerCase().replaceAll(' ','-')}`}>{label}</span>;
}

function DashboardHeader({ eyebrow, title, copy, user }) {
  return <header className="dashboard-header">
    <div><span className="eyebrow">{eyebrow}</span><h1>{title}</h1><p>{copy}</p></div>
    <div className="dashboard-person"><span>{user?.fullName?.[0]||'U'}</span><div><small>Signed in as</small><strong>{user?.fullName||'AutoHub member'}</strong></div></div>
  </header>;
}

function MetricCard({ label, value, detail, tone='green' }) {
  return <article className={`metric-card metric-${tone}`}><span>{label}</span><strong>{value}</strong><small>{detail}</small></article>;
}

function TableEmpty({ title='No activity yet', copy='New entries will appear here.' }) {
  return <div className="table-empty"><span>—</span><h3>{title}</h3><p>{copy}</p></div>;
}

export function CustomerPage({ user }) {
  const [tab,setTab]=useState('enquiries'),[items,setItems]=useState([]),[offers,setOffers]=useState([]),[error,setError]=useState('');
  const { notify, confirm } = useNotifications();
  const load=()=>api(tab==='enquiries'?'/my/enquiries':tab==='reservations'?'/my/reservations':'/sell-requests').then(setItems).catch(e=>setError(e.message));
  useEffect(()=>{load()},[tab]);
  const action=async(path,confirmText)=>{
    if(confirmText&&!await confirm(confirmText))return;
    try{await api(path,{method:'POST'});load();notify('Your change has been saved.')}catch(e){notify(e.message,'error')}
  };
  const viewOffers=async id=>{try{setOffers(await api(`/sell-requests/${id}/offers`))}catch(e){notify(e.message,'error')}};
  const activeCount=items.filter(x=>['PENDING','ACCEPTED','ACTIVE','OPEN'].includes(x.status)).length;
  const completedCount=items.filter(x=>['WITHDRAWN','CLOSED','CANCELLED','EXPIRED','SOLD','ACCEPTED'].includes(x.status)).length;
  return <main className="dashboard">
    <DashboardHeader eyebrow="Customer centre" title="My activity" copy="A clear view of your enquiries, reservations and selling journey." user={user}/>
    <section className="metric-grid">
      <MetricCard label="Active records" value={activeCount} detail={`In ${tab==='sell'?'sell requests':tab}`} tone="green"/>
      <MetricCard label="Completed" value={completedCount} detail="Closed or accepted items" tone="blue"/>
      <MetricCard label="Offers" value={offers.length} detail="For the selected request" tone="amber"/>
    </section>
    <div className="dashboard-tabs" role="tablist">
      <button className={tab==='enquiries'?'active':''} onClick={()=>setTab('enquiries')}>Enquiries</button>
      <button className={tab==='reservations'?'active':''} onClick={()=>setTab('reservations')}>Reservations</button>
      <button className={tab==='sell'?'active':''} onClick={()=>setTab('sell')}>Sell your car</button>
    </div>
    {error&&<p className="error">{error}</p>}
    {tab==='sell'&&<section className="dashboard-panel sell-dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">New request</span><h2>Post a car for sale</h2></div><p>Share the essentials to start receiving offers.</p></div><SellForm onAdded={load}/></section>}
    {tab==='sell'&&<section className="dashboard-panel">
      <div className="panel-heading"><div><span className="eyebrow">Selling overview</span><h2>Your sell requests</h2></div><span className="count-pill">{items.length} requests</span></div>
      {items.length===0?<TableEmpty title="No sell requests" copy="Post your first request above to begin."/>:<div className="table-scroll"><table><thead><tr><th>Vehicle</th><th>Registration</th><th>Asking price</th><th>Status</th><th>Actions</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.make_name} {x.model_name}</strong></td><td>{x.reg_number}</td><td>{money(x.asking_price)}</td><td><StatusBadge status={x.status}/></td><td>{x.status==='OPEN'&&<div className="table-actions"><button onClick={()=>viewOffers(x.id)}>View offers</button><button className="danger" onClick={()=>action(`/sell-requests/${x.id}/cancel`,'Cancel this sell request?')}>Cancel</button></div>}</td></tr>)}</tbody></table></div>}
      {offers.length>0&&<div className="offers-block"><h3>Offers received</h3>{offers.map(x=><div className="offer-row" key={x.id}><div><strong>{x.dealership_name}</strong><span>Listing {money(x.listing_price)}</span></div><b>{money(x.amount)}</b><StatusBadge status={x.status}/>{x.status==='PENDING'&&<button className="primary" onClick={()=>action(`/offers/${x.id}/accept`,'Accept this offer?')}>Accept offer</button>}</div>)}</div>}
    </section>}
    {tab!=='sell'&&<section className="dashboard-panel">
      <div className="panel-heading"><div><span className="eyebrow">Latest activity</span><h2>{tab==='enquiries'?'Your enquiries':'Your reservations'}</h2></div><span className="count-pill">{items.length} records</span></div>
      {items.length===0?<TableEmpty title={`No ${tab}`} copy={`Your ${tab} will appear here.`}/>:<div className="table-scroll"><table><thead><tr><th>Vehicle</th><th>Year</th><th>Status</th><th>Dealership / details</th><th>Actions</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.make_name} {x.model_name}</strong></td><td>{x.year}</td><td><StatusBadge status={x.status}/></td><td>{x.status==='ACCEPTED'?<span>{x.dealership_name}<small>{x.dealership_phone} · {x.dealership_email}</small></span>:<span>{x.close_reason||'Awaiting an update'} </span>}</td><td><div className="table-actions">{x.eligibility_status==='ACTIVE'&&<button onClick={()=>action(`/enquiries/${x.id}/reserve`,'Reserve this car for 72 hours?')}>Reserve</button>}{tab==='enquiries'&&['PENDING','ACCEPTED'].includes(x.status)&&<button className="danger" onClick={()=>action(`/enquiries/${x.id}/withdraw`)}>Withdraw</button>}{tab==='reservations'&&x.status==='ACTIVE'&&<button className="danger" onClick={()=>action(`/reservations/${x.id}/cancel`,'Cancel this reservation?')}>Cancel</button>}</div></td></tr>)}</tbody></table></div>}
    </section>}
  </main>;
}

function CarForm({ catalog, onAdded }) {
  const [form,setForm]=useState({});
  const { notify } = useNotifications();
  const set=(k,v)=>setForm(f=>({...f,[k]:v}));
  const submit=async e=>{e.preventDefault();try{await api('/dealer/cars',{method:'POST',body:JSON.stringify({...form,modelId:+form.modelId,year:+form.year,mileage:+form.mileage,price:+form.price})});setForm({});onAdded();notify('The car has been added to your inventory.')}catch(e){notify(e.message,'error')}};
  return <form className="modal dashboard-form" onSubmit={submit}>
    <input placeholder="Registration" value={form.regNumber||''} onChange={e=>set('regNumber',e.target.value)} required/>
    <select value={form.modelId||''} onChange={e=>set('modelId',e.target.value)} required><option value="">Model</option>{(catalog.models||[]).map(m=><option key={m.id} value={m.id}>{m.name}</option>)}</select>
    <input type="number" placeholder="Year" value={form.year||''} onChange={e=>set('year',e.target.value)} required/>
    <input type="number" placeholder="Mileage" value={form.mileage||''} onChange={e=>set('mileage',e.target.value)} required/>
    <input type="number" placeholder="Price" value={form.price||''} onChange={e=>set('price',e.target.value)} required/>
    <select value={form.fuel||''} onChange={e=>set('fuel',e.target.value)} required><option value="">Fuel</option>{(catalog.fuels||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={form.transmission||''} onChange={e=>set('transmission',e.target.value)} required><option value="">Transmission</option>{(catalog.transmissions||[]).map(x=><option key={x}>{x}</option>)}</select>
    <select value={form.color||''} onChange={e=>set('color',e.target.value)} required><option value="">Color</option>{(catalog.colors||[]).map(x=><option key={x.color}>{x.color}</option>)}</select>
    <input placeholder="Description" value={form.description||''} onChange={e=>set('description',e.target.value)}/>
    <input type="url" placeholder="Image URL" value={form.imageUrl||''} onChange={e=>set('imageUrl',e.target.value)}/>
    <button className="primary">Add car</button>
  </form>;
}

export function DealerPage({ user }) {
  const [tab,setTab]=useState('pipeline'),[items,setItems]=useState([]),[report,setReport]=useState(null),[catalog,setCatalog]=useState({}),[error,setError]=useState('');
  const { notify, confirm, prompt } = useNotifications();
  const load=()=>{
    setError('');
    if(tab==='report'){api('/dealer/report').then(setReport).catch(e=>setError(e.message));return;}
    const path=tab==='pipeline'?'/dealer/enquiries':tab==='inventory'?'/dealer/cars':tab==='reservations'?'/dealer/reservations':tab==='offers'?'/dealer/offers':'/sell-requests';
    api(path).then(setItems).catch(e=>setError(e.message));
  };
  useEffect(()=>{load()},[tab]);
  useEffect(()=>{api('/catalog').then(setCatalog)},[]);
  const act=async(path)=>{try{await api(path,{method:'POST'});load();notify('Your change has been saved.')}catch(e){notify(e.message,'error')}};
  const updateCar=async car=>{
    const result=await prompt({
      title:'Update vehicle details',
      message:`Update the price and mileage for ${car.make_name} ${car.model_name}.`,
      confirmLabel:'Save changes',
      fields:[
        {name:'price',label:'New price (₹)',type:'number',value:car.price,min:'1',step:'1'},
        {name:'mileage',label:'New mileage (km)',type:'number',value:car.mileage,min:'0',step:'1'}
      ]
    });
    if(!result)return;
    try{
      await api(`/dealer/cars/${car.id}`,{method:'PUT',body:JSON.stringify({modelId:car.model_id,year:car.year,mileage:+result.mileage,price:+result.price,fuel:car.fuel,transmission:car.transmission,color:car.color,description:car.description,imageUrl:car.image_url})});
      load();notify('Vehicle details updated.');
    }catch(e){notify(e.message,'error')}
  };
  const removeCar=async car=>{
    if(!await confirm(`Remove ${car.make_name} ${car.model_name} from your inventory?`,'Remove vehicle'))return;
    try{await api(`/dealer/cars/${car.id}`,{method:'DELETE'});load();notify('Vehicle removed from inventory.')}catch(e){notify(e.message,'error')}
  };
  const markSold=async car=>{
    const result=await prompt({
      title:'Record vehicle sale',
      message:`Enter the sale details for ${car.make_name} ${car.model_name}.`,
      confirmLabel:'Mark as sold',
      fields:[
        {name:'soldPrice',label:'Sold price (₹)',type:'number',min:'1',step:'1'},
        {name:'buyerCustomerId',label:'Buyer customer ID (optional)',type:'number',required:false,min:'1',step:'1',placeholder:'Leave blank for the reserved customer'}
      ]
    });
    if(!result)return;
    try{
      await api(`/dealer/cars/${car.id}/sell`,{method:'POST',body:JSON.stringify({soldPrice:+result.soldPrice,buyerCustomerId:result.buyerCustomerId?+result.buyerCustomerId:null})});
      load();notify('The vehicle has been marked as sold.');
    }catch(e){notify(e.message,'error')}
  };
  const markReservationSold=async reservation=>{
    const result=await prompt({
      title:'Record reserved vehicle sale',
      message:`Record the sale of ${reservation.make_name} ${reservation.model_name} to ${reservation.full_name}.`,
      confirmLabel:'Mark as sold',
      fields:[
        {name:'soldPrice',label:'Sold price (₹)',type:'number',min:'1',step:'1'}
      ]
    });
    if(!result)return;
    try{
      await api(`/dealer/cars/${reservation.car_id}/sell`,{method:'POST',body:JSON.stringify({soldPrice:+result.soldPrice,buyerCustomerId:reservation.customer_id})});
      load();notify('The vehicle has been marked as sold to the reservation holder.');
    }catch(e){notify(e.message,'error')}
  };
  const makeOffer=async request=>{
    const result=await prompt({
      title:'Make an offer',
      message:`Submit an offer for ${request.make_name} ${request.model_name}.`,
      confirmLabel:'Submit offer',
      fields:[
        {name:'amount',label:'Offer amount (₹)',type:'number',min:'1',step:'1'},
        {name:'listingPrice',label:'Proposed listing price (₹)',type:'number',min:'1',step:'1'}
      ]
    });
    if(!result)return;
    try{
      await api(`/sell-requests/${request.id}/offers`,{method:'POST',body:JSON.stringify({amount:+result.amount,listingPrice:+result.listingPrice,message:''})});
      load();notify('Your offer has been submitted.');
    }catch(e){notify(e.message,'error')}
  };
  const pendingCount=items.filter(x=>x.status==='PENDING').length;
  const availableCount=items.filter(x=>x.status==='AVAILABLE').length;
  return <main className="dashboard">
    <DashboardHeader eyebrow="Dealer workspace" title="Dealer dashboard" copy="Manage buyer conversations, inventory and incoming selling opportunities." user={user}/>
    <section className="metric-grid">
      <MetricCard label="Current view" value={items.length} detail={tab==='pipeline'?'Buying enquiries':tab==='inventory'?'Inventory cars':'Open requests'} tone="green"/>
      <MetricCard label="Needs attention" value={pendingCount} detail="Pending pipeline records" tone="amber"/>
      <MetricCard label="Available stock" value={availableCount} detail="Ready for buyers" tone="blue"/>
    </section>
    <div className="dashboard-tabs">
      <button className={tab==='pipeline'?'active':''} onClick={()=>setTab('pipeline')}>Buying pipeline</button>
      <button className={tab==='inventory'?'active':''} onClick={()=>setTab('inventory')}>Inventory</button>
      <button className={tab==='requests'?'active':''} onClick={()=>setTab('requests')}>Open sell requests</button>
      <button className={tab==='reservations'?'active':''} onClick={()=>setTab('reservations')}>Reservations</button>
      <button className={tab==='offers'?'active':''} onClick={()=>setTab('offers')}>My offers</button>
      <button className={tab==='report'?'active':''} onClick={()=>setTab('report')}>Inventory report</button>
    </div>
    {error&&<p className="error">{error}</p>}
    {tab==='pipeline'&&<section className="dashboard-panel">
      <div className="panel-heading"><div><span className="eyebrow">Buyer conversations</span><h2>Buying pipeline</h2></div><span className="count-pill">{items.length} enquiries</span></div>
      {items.length===0?<TableEmpty title="No buying enquiries" copy="New customer enquiries will appear here."/>:<div className="table-scroll"><table><thead><tr><th>Customer</th><th>Vehicle</th><th>Contact</th><th>Status</th><th>Actions</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.full_name}</strong></td><td>Car {x.reg_number}</td><td><span>{x.email}<small>{x.phone}</small></span></td><td><StatusBadge status={x.status}/></td><td><div className="table-actions">{x.status==='PENDING'&&<><button onClick={()=>act(`/enquiries/${x.id}/accept`)}>Accept</button><button className="danger" onClick={()=>act(`/enquiries/${x.id}/decline`)}>Decline</button></>}{x.status==='ACCEPTED'&&<>{x.eligibility_status==='ACTIVE'?<button onClick={()=>act(`/enquiries/${x.id}/revoke-eligibility`)}>Revoke</button>:<button onClick={()=>act(`/enquiries/${x.id}/grant-eligibility`)}>Approve eligibility</button>}<button className="danger" onClick={()=>act(`/enquiries/${x.id}/close`)}>Close</button></>}</div></td></tr>)}</tbody></table></div>}
    </section>}
    {tab==='inventory'&&<><section className="dashboard-panel form-panel"><div className="panel-heading"><div><span className="eyebrow">Stock management</span><h2>Add inventory car</h2></div><p>Publish a verified car to your dealership inventory.</p></div><CarForm catalog={catalog} onAdded={load}/></section>
      <section className="dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">Current stock</span><h2>Inventory</h2></div><span className="count-pill">{items.length} cars</span></div>{items.length===0?<TableEmpty title="No inventory" copy="Add your first car using the form above."/>:<div className="table-scroll"><table><thead><tr><th>Vehicle</th><th>Registration</th><th>Price</th><th>Status</th><th>Actions</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.make_name} {x.model_name}</strong><small>{x.year} · {x.fuel}</small></td><td>{x.reg_number}</td><td>{money(x.price)}</td><td><StatusBadge status={x.status}/></td><td><div className="table-actions">{x.status!=='SOLD'&&<><button onClick={()=>updateCar(x)}>Edit</button><button className="danger" onClick={()=>removeCar(x)}>Remove</button></>}{x.status!=='SOLD'&&<button onClick={()=>markSold(x)}>Mark sold</button>}</div></td></tr>)}</tbody></table></div>}</section></>}
    {tab==='requests'&&<section className="dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">Selling opportunities</span><h2>Open sell requests</h2></div><span className="count-pill">{items.length} requests</span></div>{items.length===0?<TableEmpty title="No open requests" copy="Customer sell requests will appear here."/>:<div className="table-scroll"><table><thead><tr><th>Vehicle</th><th>Registration</th><th>Asking price</th><th>Action</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.make_name} {x.model_name}</strong></td><td>{x.reg_number}</td><td>{money(x.asking_price)}</td><td><button className="primary" onClick={()=>makeOffer(x)}>Make offer</button></td></tr>)}</tbody></table></div>}</section>}
    {tab==='reservations'&&<section className="dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">Reserved stock</span><h2>Active reservations</h2></div><span className="count-pill">{items.length} reservations</span></div>{items.length===0?<TableEmpty title="No reservations" copy="Reservations on your cars will appear here."/>:<div className="table-scroll"><table><thead><tr><th>Customer</th><th>Vehicle</th><th>Contact</th><th>Status</th><th>Action</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.full_name}</strong></td><td><strong>{x.make_name} {x.model_name}</strong><small>{x.year} · {x.color}</small></td><td><span>{x.email}<small>{x.phone}</small></span></td><td><StatusBadge status={x.status}/></td><td>{x.status==='ACTIVE'&&<div className="table-actions"><button onClick={()=>markReservationSold(x)}>Mark sold</button><button className="danger" onClick={()=>act(`/dealer/reservations/${x.id}/cancel`)}>Cancel</button></div>}</td></tr>)}</tbody></table></div>}</section>}
    {tab==='offers'&&<section className="dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">Selling proposals</span><h2>My offers</h2></div><span className="count-pill">{items.length} offers</span></div>{items.length===0?<TableEmpty title="No offers submitted" copy="Submit an offer from Open sell requests."/>:<div className="table-scroll"><table><thead><tr><th>Vehicle</th><th>Registration</th><th>Offer</th><th>Listing price</th><th>Status</th><th>Action</th></tr></thead><tbody>{items.map(x=><tr key={x.id}><td><strong>{x.make_name} {x.model_name}</strong></td><td>{x.reg_number}</td><td>{money(x.amount)}</td><td>{money(x.listing_price)}</td><td><StatusBadge status={x.status}/></td><td>{x.status==='PENDING'&&<button className="danger" onClick={()=>act(`/offers/${x.id}/withdraw`)}>Withdraw</button>}</td></tr>)}</tbody></table></div>}</section>}
    {tab==='report'&&<section className="dashboard-panel report-panel"><div className="panel-heading"><div><span className="eyebrow">Dealer intelligence</span><h2>Inventory report</h2></div><p>Unsold stock value, age mix and completed sales.</p></div>{report?<><section className="metric-grid report-metrics"><MetricCard label="Unsold cars" value={report.totalCars} detail="Available or reserved" tone="green"/><MetricCard label="Stock value" value={money(report.totalValue)} detail="Current unsold inventory" tone="blue"/><MetricCard label="Average age" value={`${report.avgAge} yrs`} detail="Across unsold stock" tone="amber"/><MetricCard label="Sold cars" value={report.soldCount} detail={money(report.soldRevenue)} tone="purple"/></section><div className="table-scroll"><table><thead><tr><th>Age bucket</th><th>Cars</th><th>Stock value</th></tr></thead><tbody>{(report.buckets||[]).map((x,i)=><tr key={i}><td><strong>{x.age_bucket}</strong></td><td>{x.cars}</td><td>{money(x.stock_value)}</td></tr>)}</tbody></table></div></>:<TableEmpty title="Report unavailable" copy="The inventory report could not be loaded."/>}</section>}
  </main>;
}

function AdminPage({ user }) {
  const [stats,setStats]=useState(null),[log,setLog]=useState([]),[dealerships,setDealerships]=useState([]),[form,setForm]=useState({});
  const { notify, confirm, prompt } = useNotifications();
  const load=()=>{api('/admin/stats').then(setStats);api('/admin/activity-log').then(setLog);api('/admin/dealerships').then(setDealerships)};
  useEffect(load,[]);
  const sweep=async()=>{try{const r=await api('/admin/expire-buying',{method:'POST',body:'{}'});notify(`${r.eligibilitiesExpired} eligibilities, ${r.reservationsExpired} reservations and ${r.enquiriesInactive} inactive enquiries processed.`);load()}catch(e){notify(e.message,'error')}};
  const expireRequests=async()=>{
    const result=await prompt({
      title:'Expire old sell requests',
      message:'Choose how many days a request must be open before it expires.',
      confirmLabel:'Expire requests',
      fields:[{name:'days',label:'Request age (days)',type:'number',value:'30',min:'1',step:'1'}]
    });
    if(!result)return;
    try{const r=await api('/admin/expire-requests',{method:'POST',body:JSON.stringify({days:+result.days})});notify(`${r.expired} sell requests expired.`);load()}catch(e){notify(e.message,'error')}
  };
  const removeAnyCar=async()=>{
    const result=await prompt({
      title:'Remove a vehicle',
      message:'Enter the car ID and a reason. This action cannot be undone.',
      confirmLabel:'Remove vehicle',
      danger:true,
      fields:[
        {name:'id',label:'Car ID',type:'number',min:'1',step:'1'},
        {name:'reason',label:'Removal reason'}
      ]
    });
    if(!result)return;
    try{await api(`/admin/cars/${result.id}`,{method:'DELETE',body:JSON.stringify({reason:result.reason})});notify('The vehicle has been removed.');load()}catch(e){notify(e.message,'error')}
  };
  const create=async e=>{e.preventDefault();try{await api('/admin/dealerships',{method:'POST',body:JSON.stringify(form)});setForm({});notify('Dealership created successfully.');load()}catch(e){notify(e.message,'error')}};
  const set=(k,v)=>setForm(f=>({...f,[k]:v}));
  const activeDealerships=dealerships.filter(d=>d.status==='ACTIVE').length;
  return <main className="dashboard">
    <DashboardHeader eyebrow="Control centre" title="Admin dashboard" copy="Monitor marketplace health, dealership access and every important platform action." user={user}/>
    <section className="metric-grid admin-metrics">
      <MetricCard label="Dealerships" value={stats?.dealerships||0} detail={`${stats?.activeDealerships||activeDealerships} active`} tone="green"/>
      <MetricCard label="Customers" value={stats?.customers||0} detail="Registered accounts" tone="blue"/>
      <MetricCard label="Available cars" value={stats?.availableCars||0} detail="Live inventory" tone="amber"/>
      <MetricCard label="Sold revenue" value={money(stats?.soldRevenue||0)} detail="Marketplace total" tone="purple"/>
      <MetricCard label="Reserved cars" value={stats?.reservedCars||0} detail="Active holds" tone="blue"/>
      <MetricCard label="Sold cars" value={stats?.soldCars||0} detail="Completed sales" tone="green"/>
      <MetricCard label="Open requests" value={stats?.openRequests||0} detail="Awaiting offers" tone="amber"/>
      <MetricCard label="Pending enquiries" value={stats?.pendingEnquiries||0} detail="Buyer conversations" tone="purple"/>
      <MetricCard label="Active reservations" value={stats?.activeReservations||0} detail="72-hour holds" tone="blue"/>
    </section>
    <section className="admin-action-strip"><div><span className="eyebrow">Marketplace tools</span><h2>System operations</h2><p>Run scheduled checks or remove a listing with a recorded reason.</p></div><div><button className="secondary" onClick={sweep}>Run buying expiry sweep</button><button className="secondary" onClick={expireRequests}>Expire old sell requests</button><button className="danger-button" onClick={removeAnyCar}>Remove any car</button></div></section>
    <section className="dashboard-grid">
      <article className="dashboard-panel create-dealer-panel"><div className="panel-heading"><div><span className="eyebrow">Network growth</span><h2>Create dealership</h2></div><p>Add a dealership and its first dealer account.</p></div><form className="admin-create-form" onSubmit={create}>
        <label>Dealership name<input value={form.name||''} onChange={e=>set('name',e.target.value)} required/></label>
        <div className="field-row"><label>City<input value={form.city||''} onChange={e=>set('city',e.target.value)} required/></label><label>State<input value={form.state||''} onChange={e=>set('state',e.target.value)} required/></label></div>
        <label>Phone<input value={form.phone||''} onChange={e=>set('phone',e.target.value)} required/></label>
        <label>Dealership email<input type="email" value={form.email||''} onChange={e=>set('email',e.target.value)} required/></label>
        <div className="field-row"><label>Dealer login email<input type="email" value={form.dealerEmail||''} onChange={e=>set('dealerEmail',e.target.value)} required/></label><label>Dealer name<input value={form.dealerName||''} onChange={e=>set('dealerName',e.target.value)} required/></label></div>
        <label>Temporary password<input value={form.tempPassword||''} onChange={e=>set('tempPassword',e.target.value)} required/></label>
        <button className="primary">Create dealership</button>
      </form></article>
      <article className="dashboard-panel dealership-panel"><div className="panel-heading"><div><span className="eyebrow">Partner network</span><h2>Dealerships</h2></div><span className="count-pill">{dealerships.length} partners</span></div>
        {dealerships.length===0?<TableEmpty title="No dealerships" copy="Create your first partner above."/>:<div className="table-scroll"><table><thead><tr><th>Dealership</th><th>Location</th><th>Status</th><th>Action</th></tr></thead><tbody>{dealerships.map(d=><tr key={d.id}><td><strong>{d.name}</strong></td><td>{d.city}, {d.state}</td><td><StatusBadge status={d.status}/></td><td><button className={d.status==='ACTIVE'?'danger':'primary'} onClick={async()=>{
          if(d.status==='ACTIVE'&&!await confirm(`Suspend ${d.name}? Dealers will no longer be able to access the platform.`,'Suspend dealership'))return;
          try{await api(`/admin/dealerships/${d.id}/${d.status==='ACTIVE'?'suspend':'reinstate'}`,{method:'POST'});load();notify(`Dealership ${d.status==='ACTIVE'?'suspended':'reinstated'} successfully.`)}catch(e){notify(e.message,'error')}
        }}>{d.status==='ACTIVE'?'Suspend':'Reinstate'}</button></td></tr>)}</tbody></table></div>}
      </article>
    </section>
    <section className="dashboard-panel"><div className="panel-heading"><div><span className="eyebrow">Sales leaders</span><h2>Top dealerships</h2></div><span className="count-pill">{(stats?.topDealerships||[]).length} ranked</span></div>{(stats?.topDealerships||[]).length===0?<TableEmpty title="No sales data" copy="Completed dealership sales will be ranked here."/>:<div className="table-scroll"><table><thead><tr><th>Dealership</th><th>City</th><th>Cars sold</th><th>Revenue</th><th>Average sale</th></tr></thead><tbody>{(stats?.topDealerships||[]).map(d=><tr key={d.id}><td><strong>{d.name}</strong></td><td>{d.city}</td><td>{d.cars_sold}</td><td>{money(d.revenue)}</td><td>{money(d.avg_sale_price)}</td></tr>)}</tbody></table></div>}</section>
    <section className="dashboard-panel activity-panel"><div className="panel-heading"><div><span className="eyebrow">Audit trail</span><h2>Activity log</h2></div><span className="count-pill">{log.length} events</span></div>
      {log.length===0?<TableEmpty title="No activity yet" copy="Platform events will appear here."/>:<div className="table-scroll"><table><thead><tr><th>Time</th><th>Action</th><th>Details</th></tr></thead><tbody>{log.slice(0,30).map(x=><tr key={x.id}><td><time>{x.logged_at}</time></td><td><span className="action-chip">{x.action}</span></td><td>{x.details||'—'}</td></tr>)}</tbody></table></div>}
    </section>
  </main>;
}

export default function App(){
  const [user,setUser]=useState(()=>JSON.parse(localStorage.getItem('autohub_user')||'null'));
  const [auth,setAuth]=useState(false),[account,setAccount]=useState(false);
  const [page,setCurrentPage]=useState(()=>{
    const savedPage=sessionStorage.getItem('autohub_page');
    return canAccessPage(savedPage,user)?savedPage:'browse';
  });
  const setPage=nextPage=>{
    setCurrentPage(nextPage);
    sessionStorage.setItem('autohub_page',nextPage);
  };
  const login=data=>{localStorage.setItem('autohub_token',data.token);localStorage.setItem('autohub_user',JSON.stringify(data.user));setUser(data.user);setAuth(false);if(!canAccessPage(page,data.user))setPage('browse')};
  const logout=()=>{api('/auth/logout',{method:'POST'}).finally(()=>{localStorage.clear();setUser(null);setPage('browse')})};
  const publicNav=[['browse','Browse'],['sell','Sell your car'],['wishlist','Wishlist'],['about','About']];
  const roleNav=useMemo(()=>user?.role==='CUSTOMER'?[...publicNav,['customer','My activity']]:user?.role==='DEALER'?[['browse','Browse'],['about','About'],['dealer','Dealer dashboard']]:user?.role==='ADMIN'?[['browse','Browse'],['about','About'],['admin','Admin dashboard']]:publicNav,[user]);
  return <NotificationProvider><>
    <nav><button className="brand" onClick={()=>setPage('browse')}><span className="brand-mark">A</span><span>AutoHub</span></button><div className="nav-links">{roleNav.map(([p,l])=><button className={page===p?'active':''} key={p} onClick={()=>setPage(p)}>{l}</button>)}</div>
      {user?<div className="user-menu"><span className="avatar">{user.fullName?.[0]||'U'}</span><span className="user-name">{user.fullName}</span><button className="logout" onClick={()=>setAccount(true)}>Account</button><button className="logout" onClick={logout}>Logout</button></div>:<button className="primary nav-login" onClick={()=>setAuth(true)}>Login / Register</button>}
    </nav>
    {page==='browse'&&<Browse user={user}/>} {canAccessPage(page,user)&&page==='sell'&&<SellPage user={user} onAuth={()=>setAuth(true)}/>}
    {canAccessPage(page,user)&&page==='wishlist'&&<WishlistPage user={user} onAuth={()=>setAuth(true)} onBrowse={()=>setPage('browse')}/>}
    {page==='about'&&<AboutPage/>}
    {page==='customer'&&<CustomerPage user={user}/>}
    {page==='dealer'&&<DealerPage user={user}/>} {page==='admin'&&<AdminPage user={user}/>}
    {auth&&<Auth onClose={()=>setAuth(false)} onAuth={login}/>}
    {account&&<AccountSettings user={user} onClose={()=>setAccount(false)}/>}
  </></NotificationProvider>;
}
