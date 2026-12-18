// ─────────────────────────────────────────────────────────────
// Odlua Admin dashboard (odlua-admin.web.app)
// Plain ES modules + Firebase web SDK. Access is enforced by
// Firestore/Storage rules (admins/{uid}) and callable functions;
// the UI checks are only for convenience.
// ─────────────────────────────────────────────────────────────
import { initializeApp } from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-app.js';
import {
  getAuth, onAuthStateChanged, signInWithEmailAndPassword, signOut,
} from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-auth.js';
import {
  getFirestore, collection, doc, getDoc, getDocs, updateDoc, setDoc, deleteDoc, addDoc,
  query, where, orderBy, limit, startAfter, serverTimestamp, onSnapshot, getCountFromServer, Timestamp,
} from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js';
import { getStorage, ref, getDownloadURL } from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-storage.js';

const app = initializeApp({
  apiKey: 'AIzaSyBh9lb4AUieEVj06j7Grpjimr1T8OUMLMk',
  appId: '1:226120819485:web:c93e7f67a6312efbb237f4',
  messagingSenderId: '226120819485',
  projectId: 'odlua-139c3',
  authDomain: 'odlua-139c3.firebaseapp.com',
  storageBucket: 'odlua-139c3.firebasestorage.app',
});
const auth = getAuth(app);
const db = getFirestore(app);
const storage = getStorage(app);

const PAGE = 25;
const $ = (id) => document.getElementById(id);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const toDate = (v) => (v?.toDate ? v.toDate() : v?.seconds ? new Date(v.seconds * 1000) : typeof v === 'string' ? new Date(v) : null);
const fmtDate = (v) => { const d = toDate(v); return d && !isNaN(d) ? d.toLocaleString('de-DE', { dateStyle: 'short', timeStyle: 'short' }) : '—'; };
const eur = (v) => (Number(v) || 0).toLocaleString('de-DE', { style: 'currency', currency: 'EUR' });
const pill = (s, label) => `<span class="pill ${esc(s)}">${esc(label ?? String(s ?? '—').replace(/_/g, ' '))}</span>`;
const initial = (n) => esc((String(n || '?').trim()[0] || '?').toUpperCase());
const avatar = (url, name) => (url ? `<img class="avatar" src="${esc(url)}" alt="" />` : `<span class="avatar">${initial(name)}</span>`);

function toast(msg, err = false) {
  const t = $('toast');
  t.textContent = msg;
  t.className = 'show' + (err ? ' err' : '');
  clearTimeout(toast._t);
  toast._t = setTimeout(() => (t.className = ''), 3200);
}

async function logAction(action, target, details = {}) {
  try {
    await addDoc(collection(db, 'admin_log'), {
      adminUid: auth.currentUser.uid,
      adminEmail: auth.currentUser.email || '',
      action, target, details, at: serverTimestamp(),
    });
  } catch (e) { console.warn('log failed', e); }
}

/** Runs an action with button-disable + toast + error handling. */
async function run(btn, fn, okMsg) {
  if (btn) btn.disabled = true;
  try {
    await fn();
    if (okMsg) toast(okMsg);
    return true;
  } catch (e) {
    console.error(e);
    toast(e?.message || 'Something went wrong', true);
    return false;
  } finally {
    if (btn) btn.disabled = false;
  }
}

// ── Drawer ───────────────────────────────────────────────────
function openDrawer(html) {
  $('drawerBody').innerHTML = html;
  $('drawer').classList.remove('hidden');
  $('drawerBg').classList.remove('hidden');
}
function closeDrawer() {
  $('drawer').classList.add('hidden');
  $('drawerBg').classList.add('hidden');
}
$('drawerClose').onclick = closeDrawer;
$('drawerBg').onclick = closeDrawer;
document.addEventListener('keydown', (e) => e.key === 'Escape' && closeDrawer());

// ── Auth ─────────────────────────────────────────────────────
let pendingUnsub = null;
$('loginForm').onsubmit = async (e) => {
  e.preventDefault();
  $('loginError').textContent = '';
  try {
    await signInWithEmailAndPassword(auth, $('email').value.trim(), $('password').value);
  } catch (err) {
    $('loginError').textContent = err.code === 'auth/invalid-credential' ? 'Wrong email or password.' : err.message;
  }
};
$('signOut').onclick = () => signOut(auth);
$('deniedOut').onclick = () => signOut(auth);

onAuthStateChanged(auth, async (user) => {
  ['login', 'denied', 'app'].forEach((id) => $(id).classList.add('hidden'));
  if (pendingUnsub) { pendingUnsub(); pendingUnsub = null; }
  if (!user) return $('login').classList.remove('hidden');
  let ok = false;
  try { ok = (await getDoc(doc(db, 'admins', user.uid))).exists(); } catch { ok = false; }
  if (!ok) {
    $('deniedEmail').textContent = user.email || user.uid;
    return $('denied').classList.remove('hidden');
  }
  $('meEmail').textContent = user.email || '';
  $('app').classList.remove('hidden');
  pendingUnsub = onSnapshot(
    query(collection(db, 'business_applications'), where('status', '==', 'under_review')),
    (s) => { const b = $('pendingBadge'); b.textContent = s.size; b.classList.toggle('hidden', !s.size); },
    () => {},
  );
  route();
});

// ── Router ───────────────────────────────────────────────────
const views = {
  overview: ['Overview', viewOverview],
  applications: ['Business applications', viewApplications],
  sellers: ['Sellers', viewSellers],
  users: ['Users', viewUsers],
  orders: ['Orders', viewOrders],
  dishes: ['Dishes', viewDishes],
  reports: ['Reports', viewReports],
  settings: ['App settings', viewSettings],
  log: ['Activity log', viewLog],
};
document.querySelectorAll('#nav a').forEach((a) => (a.onclick = () => { location.hash = a.dataset.view; }));
window.addEventListener('hashchange', route);
function route() {
  if ($('app').classList.contains('hidden')) return;
  const key = location.hash.slice(1) || 'overview';
  const [title, fn] = views[key] || views.overview;
  document.querySelectorAll('#nav a').forEach((a) => a.classList.toggle('active', a.dataset.view === key));
  $('title').textContent = title;
  $('toolbar').innerHTML = '';
  $('view').innerHTML = '<div class="empty">Loading…</div>';
  closeDrawer();
  fn().catch((e) => {
    console.error(e);
    $('view').innerHTML = `<div class="empty">Couldn't load: ${esc(e.message)}</div>`;
  });
}

/**
 * Generic paged table. `build(lastDoc)` returns a query; `row(d)` returns <tr>.
 * `filter(d)` (optional) filters client-side (for search).
 */
async function pagedTable({ head, build, row, onOpen, filter, emptyText = 'Nothing here yet.' }) {
  let last = null;
  let done = false;
  const docs = new Map();
  $('view').innerHTML = `<table><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody id="tb"></tbody></table>
    <div class="more"><button class="btn hidden" id="moreBtn">Load more</button></div>`;
  const tb = $('tb');
  async function load() {
    const snap = await getDocs(build(last));
    if (snap.docs.length < PAGE) done = true;
    last = snap.docs[snap.docs.length - 1] || last;
    const rows = snap.docs.filter((d) => !filter || filter(d));
    rows.forEach((d) => docs.set(d.id, d));
    tb.insertAdjacentHTML('beforeend', rows.map(row).join(''));
    if (!tb.children.length && done) tb.innerHTML = `<tr><td colspan="${head.length}" class="empty">${emptyText}</td></tr>`;
    $('moreBtn').classList.toggle('hidden', done);
  }
  $('moreBtn').onclick = (e) => run(e.target, load);
  tb.onclick = (e) => {
    if (e.target.closest('button, a, input, select')) return;
    const tr = e.target.closest('tr[data-id]');
    if (tr && onOpen) onOpen(docs.get(tr.dataset.id));
  };
  await load();
  return { tb, docs };
}

function toolbarSelect(id, options, value) {
  return `<select id="${id}">${options.map(([v, l]) => `<option value="${v}" ${v === value ? 'selected' : ''}>${l}</option>`).join('')}</select>`;
}

// ══ Overview ═════════════════════════════════════════════════
async function viewOverview() {
  $('toolbar').innerHTML = '<button class="btn sm" id="refresh">Refresh</button>';
  $('refresh').onclick = () => route();
  const count = (q) => getCountFromServer(q).then((r) => r.data().count).catch(() => '—');
  const start = new Date();
  start.setHours(0, 0, 0, 0);
  const today = query(collection(db, 'orders'), where('createdAt', '>=', Timestamp.fromDate(start)));
  const [users, sellers, pending, dishes, ordersToday, openReports, todays] = await Promise.all([
    count(collection(db, 'users')),
    count(query(collection(db, 'users'), where('businessApproved', '==', true))),
    count(query(collection(db, 'business_applications'), where('status', '==', 'under_review'))),
    count(collection(db, 'dishes')),
    count(today),
    count(query(collection(db, 'user_reports'), where('status', '==', 'pending'))),
    getDocs(today).catch(() => null),
  ]);
  let revenueToday = 0;
  todays?.forEach((d) => {
    const o = d.data();
    if (o.status !== 'cancelled' && o.status !== 'rejected') revenueToday += Number(o.total ?? o.totalPrice ?? 0) || 0;
  });
  const s = { users, sellers, pending, dishes, ordersToday, openReports, revenueToday };
  const card = (n, l, view) => `<div class="card stat ${view ? 'click' : ''}" ${view ? `data-go="${view}"` : ''}><div class="n">${n}</div><div class="l">${l}</div></div>`;
  $('view').innerHTML = `<div class="stats">
    ${card(s.pending, 'Applications waiting', 'applications')}
    ${card(s.users, 'Users', 'users')}
    ${card(s.sellers, 'Approved sellers', 'sellers')}
    ${card(s.dishes, 'Dishes', 'dishes')}
    ${card(s.ordersToday, 'Orders today', 'orders')}
    ${card(eur(s.revenueToday), 'Order value today')}
    ${card(s.openReports, 'Open user reports', 'reports')}
  </div>
  <p class="muted" style="margin-top:18px">Order value is the total of today's orders (not cancelled). Payment happens at the shop, so this isn't Odlua revenue.</p>`;
  $('view').querySelectorAll('[data-go]').forEach((c) => (c.onclick = () => (location.hash = c.dataset.go)));
}

// ══ Applications ═════════════════════════════════════════════
let appStatus = 'under_review';
async function viewApplications() {
  $('toolbar').innerHTML = toolbarSelect('appStatus', [
    ['under_review', 'Waiting for review'], ['approved', 'Approved'], ['rejected', 'Rejected'], ['draft', 'Drafts'], ['all', 'All'],
  ], appStatus);
  $('appStatus').onchange = (e) => { appStatus = e.target.value; route(); };
  await pagedTable({
    head: ['Business', 'Type', 'Owner', 'Phone', 'Sent', 'Status'],
    build: (last) => {
      const c = [collection(db, 'business_applications')];
      if (appStatus !== 'all') c.push(where('status', '==', appStatus));
      else c.push(orderBy('updatedAt', 'desc'));
      if (last) c.push(startAfter(last));
      c.push(limit(PAGE));
      return query(...c);
    },
    row: (d) => {
      const a = d.data();
      return `<tr class="row" data-id="${d.id}">
        <td><b>${esc(a.businessName || '—')}</b><div class="sub">${esc(a.addressText || '')}</div></td>
        <td>${esc(a.pillar || '')} · ${esc((a.businessType || '').replace(/_/g, ' '))}</td>
        <td>${esc(a.ownerName)}<div class="sub">${esc(a.email || '')}</div></td>
        <td>${esc(a.phone)}</td>
        <td>${fmtDate(a.submittedAt || a.updatedAt)}</td>
        <td>${pill(a.status)}</td></tr>`;
    },
    onOpen: openApplication,
    emptyText: 'No applications with this status.',
  });
}

async function openApplication(d) {
  const a = d.data();
  const docs = Object.entries(a.documents || {});
  const kv = (k, v) => `<dt>${k}</dt><dd>${v}</dd>`;
  openDrawer(`<h2>${esc(a.businessName || 'Application')}</h2>${pill(a.status)}
    <dl class="kv section">
      ${kv('Type', esc(`${a.pillar || ''} · ${(a.businessType || '').replace(/_/g, ' ')}`))}
      ${kv('Owner', esc(a.ownerName))}
      ${kv('Phone', esc(a.phone))}
      ${kv('Email', esc(a.email))}
      ${kv('Address', esc(a.addressText || a.address?.formattedAddress || ''))}
      ${kv('Cuisines', esc((a.cuisines || []).map((c) => c.replace('region_', '').replace(/_/g, ' ')).join(', ')))}
      ${kv('Pickup / delivery', `${a.pickup ? 'Pickup ✓' : 'No pickup'} · ${a.delivery ? `Delivery up to ${esc(a.deliveryRadiusKm)} km, fee ${eur(a.deliveryFee)}, min ${eur(a.minOrder)}` : 'No delivery'}`)}
      ${kv('Hours', esc(`${(a.openDays || []).join(', ')} ${a.openFrom || ''}–${a.openTo || ''}`))}
      ${kv('Payments', esc((a.payments || []).join(', ')))}
      ${kv('Agreed', `${a.acceptedTerms ? '✓ Terms' : '✗ Terms'} · ${a.acceptedFoodSafety ? '✓ Food safety' : '✗ Food safety'} · ${a.acceptedFees ? '✓ Fees' : '✗ Fees'}`)}
      ${kv('Sent', fmtDate(a.submittedAt))}
      ${kv('User ID', `<code>${esc(d.id)}</code>`)}
      ${a.rejectionReason ? kv('Rejection reason', esc(a.rejectionReason)) : ''}
    </dl>
    <div class="section"><h4>Documents</h4><div class="docs">
      ${docs.length ? docs.map(([k, m]) => `<div class="card doc"><div><b>${esc(k.replace(/_/g, ' '))}</b><div class="sub muted">${esc(m?.name || '')} · ${fmtDate(m?.uploadedAt)}</div></div>
        <button class="btn sm" data-path="${esc(m?.path || '')}" data-url="${esc(m?.url || '')}">Open</button></div>`).join('') : '<p class="muted">No documents uploaded.</p>'}
    </div></div>
    <div class="section"><h4>Decision</h4>
      <textarea id="reason" rows="3" style="width:100%" placeholder="Reason (shown to the business if you reject)">${esc(a.rejectionReason || '')}</textarea>
      <div class="row-gap">
        <button class="btn primary" id="approveBtn" ${a.status === 'approved' ? 'disabled' : ''}>✓ Approve</button>
        <button class="btn danger" id="rejectBtn" ${a.status === 'rejected' ? 'disabled' : ''}>${a.status === 'approved' ? 'Decline (remove seller)' : 'Reject'}</button>
      </div>
      <p class="muted" style="font-size:13px">The business gets a push notification. Approving publishes their page (store starts paused). Declining an approved business removes its seller dashboard; you can approve again any time.</p>
    </div>`);
  $('drawerBody').querySelectorAll('[data-path]').forEach((b) => (b.onclick = () => run(b, async () => {
    const url = b.dataset.path ? await getDownloadURL(ref(storage, b.dataset.path)) : b.dataset.url;
    window.open(url, '_blank', 'noopener');
  })));
  const decide = (status) => async (e) => {
    const reason = $('reason').value.trim();
    if (status === 'rejected' && a.status === 'approved' && !confirm(`Decline ${a.businessName}? Their seller dashboard is removed until you approve again.`)) return;
    if (status === 'rejected' && a.status !== 'approved' && !reason && !confirm('Reject without a reason? The business will see a generic message.')) return;
    if (status === 'approved' && !confirm(`Approve ${a.businessName}?`)) return;
    const ok = await run(e.target, async () => {
      await updateDoc(doc(db, 'business_applications', d.id), {
        status,
        rejectionReason: status === 'rejected' ? reason : '',
        reviewedAt: serverTimestamp(),
        reviewedBy: auth.currentUser.uid,
        updatedAt: serverTimestamp(),
      });
      await logAction(status === 'approved' ? 'approve_application' : 'reject_application', d.id, { business: a.businessName, reason });
    }, status === 'approved' ? 'Approved ✓' : 'Rejected');
    if (ok) route();
  };
  $('approveBtn').onclick = decide('approved');
  $('rejectBtn').onclick = decide('rejected');
}

// ══ Sellers ══════════════════════════════════════════════════
async function viewSellers() {
  await pagedTable({
    head: ['Business', 'Type', 'Store', 'Verified', 'Since', ''],
    build: (last) => query(collection(db, 'users'), where('businessApproved', '==', true), ...(last ? [startAfter(last)] : []), limit(PAGE)),
    row: (d) => {
      const u = d.data();
      return `<tr class="row" data-id="${d.id}">
        <td>${avatar(u.image || u.profileImage, u.businessName)} <b>${esc(u.businessName || u.name)}</b><div class="sub">${esc(u.email || u.phone || '')}</div></td>
        <td>${esc(u.businessPillar || '')} · ${esc((u.businessType || '').replace(/_/g, ' '))}</td>
        <td>${u.isBlocked ? pill('blocked') : pill(u.storeStatus || 'open')}</td>
        <td>${u.isVerified ? '✓' : '—'}</td>
        <td>${fmtDate(u.businessApprovedAt)}</td>
        <td><div class="actions">${sellerButtons(d.id, u)}</div></td></tr>`;
    },
    onOpen: (d) => openUser(d.id),
    emptyText: 'No approved sellers yet.',
  }).then(({ tb }) => wireSellerButtons(tb));
}
function sellerButtons(id, u) {
  return `<button class="btn sm" data-act="verify" data-id="${id}" data-v="${u.isVerified ? 0 : 1}">${u.isVerified ? 'Unverify' : 'Verify'}</button>
    <button class="btn sm ${u.storeStatus === 'paused' ? '' : 'warn'}" data-act="pause" data-id="${id}" data-v="${u.storeStatus === 'paused' ? 'open' : 'paused'}">${u.storeStatus === 'paused' ? 'Reopen store' : 'Pause store'}</button>
    <button class="btn sm danger" data-act="decline" data-id="${id}" data-name="${esc(u.businessName || u.name || '')}">Decline</button>`;
}
function wireSellerButtons(root) {
  root.addEventListener('click', async (e) => {
    const b = e.target.closest('button[data-act]');
    if (!b) return;
    const id = b.dataset.id;
    if (b.dataset.act === 'verify') {
      const v = b.dataset.v === '1';
      if (await run(b, async () => {
        await updateDoc(doc(db, 'users', id), { isVerified: v, updatedAt: serverTimestamp() });
        await logAction(v ? 'verify_seller' : 'unverify_seller', id);
      }, v ? 'Verified' : 'Verification removed')) route();
    }
    if (b.dataset.act === 'pause') {
      const v = b.dataset.v;
      if (await run(b, async () => {
        await updateDoc(doc(db, 'users', id), { storeStatus: v, acceptingOrders: v === 'open', updatedAt: serverTimestamp() });
        await logAction(v === 'paused' ? 'pause_store' : 'reopen_store', id);
      }, v === 'paused' ? 'Store paused' : 'Store reopened')) route();
    }
    if (b.dataset.act === 'decline') {
      const reason = prompt(`Decline ${b.dataset.name || 'this seller'}?\n\nTheir seller dashboard is removed and they get a notification. You can approve them again later from Applications.\n\nReason (shown to the business, optional):`, '');
      if (reason === null) return;
      if (await run(b, async () => {
        await updateDoc(doc(db, 'business_applications', id), {
          status: 'rejected',
          rejectionReason: reason.trim(),
          reviewedAt: serverTimestamp(),
          reviewedBy: auth.currentUser.uid,
          updatedAt: serverTimestamp(),
        });
        await logAction('reject_application', id, { business: b.dataset.name, reason: reason.trim(), from: 'sellers' });
      }, 'Declined')) route();
    }
  });
}

// ══ Users ════════════════════════════════════════════════════
let userSearch = '';
async function viewUsers() {
  $('toolbar').innerHTML = `<input id="uq" placeholder="Search email, phone or exact name" value="${esc(userSearch)}" style="width:280px" />
    <button class="btn sm" id="ugo">Search</button>`;
  const go = () => { userSearch = $('uq').value.trim(); route(); };
  $('ugo').onclick = go;
  $('uq').onkeydown = (e) => e.key === 'Enter' && go();

  const head = ['User', 'Phone', 'Role', 'Status', ''];
  const row = (d) => {
    const u = d.data();
    const role = u.businessApproved ? 'seller' : u.isChef ? 'chef' : 'customer';
    return `<tr class="row" data-id="${d.id}">
      <td>${avatar(u.image || u.profileImage, u.name)} <b>${esc(u.name || '—')}</b><div class="sub">${esc(u.email || '')}</div></td>
      <td>${esc(u.phone || '')}</td><td>${pill(role === 'customer' ? 'draft' : 'approved', role)}</td>
      <td>${u.isBlocked ? pill('blocked') : pill('active')}</td>
      <td><button class="btn sm ${u.isBlocked ? '' : 'danger'}" data-block="${d.id}" data-v="${u.isBlocked ? 0 : 1}">${u.isBlocked ? 'Unblock' : 'Block'}</button></td></tr>`;
  };
  if (userSearch) {
    // Firestore has no full-text search: try exact matches on the common fields.
    const q = userSearch;
    const tries = [['email', q.toLowerCase()], ['email', q], ['phone', q], ['name', q]];
    const found = new Map();
    for (const [f, v] of tries) {
      (await getDocs(query(collection(db, 'users'), where(f, '==', v), limit(20)))).forEach((d) => found.set(d.id, d));
    }
    const byId = await getDoc(doc(db, 'users', q)).catch(() => null);
    if (byId?.exists()) found.set(byId.id, byId);
    $('view').innerHTML = `<table><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody id="tb">
      ${found.size ? [...found.values()].map(row).join('') : `<tr><td colspan="5" class="empty">No user with that exact email, phone (+49…), name or ID.</td></tr>`}</tbody></table>`;
    $('tb').onclick = (e) => { const tr = e.target.closest('tr[data-id]'); if (tr && !e.target.closest('button')) openUser(tr.dataset.id); };
  } else {
    await pagedTable({ head, build: (last) => query(collection(db, 'users'), ...(last ? [startAfter(last)] : []), limit(PAGE)), row, onOpen: (d) => openUser(d.id) });
  }
  wireBlockButtons($('view'));
}
function wireBlockButtons(root) {
  root.addEventListener('click', async (e) => {
    const b = e.target.closest('button[data-block]');
    if (!b) return;
    const disabled = b.dataset.v === '1';
    if (disabled && !confirm('Block this user? They will be signed out and cannot sign in.')) return;
    if (await run(b, async () => {
      if (b.dataset.block === auth.currentUser.uid) throw new Error("You can't block yourself.");
      // A Cloud Function (onUserBlockedChange) disables / enables sign-in.
      await updateDoc(doc(db, 'users', b.dataset.block), {
        isBlocked: disabled, blockedBy: auth.currentUser.uid, blockedAt: disabled ? serverTimestamp() : null,
      });
      await logAction(disabled ? 'block_user' : 'unblock_user', b.dataset.block);
    }, disabled ? 'User blocked' : 'User unblocked')) route();
  });
}

async function openUser(uid) {
  const s = await getDoc(doc(db, 'users', uid));
  const u = s.data() || {};
  const skip = new Set(['fcmToken', 'fcmTokens']);
  const rows = Object.keys(u).sort().filter((k) => !skip.has(k)).map((k) => {
    let v = u[k];
    if (v?.toDate) v = fmtDate(v);
    else if (typeof v === 'object' && v !== null) v = JSON.stringify(v);
    return `<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`;
  }).join('');
  openDrawer(`<h2>${avatar(u.image || u.profileImage, u.name)} ${esc(u.businessName || u.name || uid)}</h2>
    ${u.isBlocked ? pill('blocked') : pill('active')}
    <div class="row-gap" id="uActs">
      <button class="btn sm ${u.isBlocked ? '' : 'danger'}" data-block="${uid}" data-v="${u.isBlocked ? 0 : 1}">${u.isBlocked ? 'Unblock' : 'Block'}</button>
      ${u.businessApproved ? sellerButtons(uid, u) : ''}
      <a class="btn sm" href="#orders" id="uOrders">Orders</a>
    </div>
    <dl class="kv section">${rows}</dl>`);
  wireBlockButtons($('uActs'));
  wireSellerButtons($('uActs'));
  $('uOrders').onclick = () => { orderFilter = { field: u.businessApproved ? 'chefId' : 'customerId', uid }; };
}

// ══ Orders ═══════════════════════════════════════════════════
let orderStatus = 'all';
let orderFilter = null;
async function viewOrders() {
  $('toolbar').innerHTML = toolbarSelect('oStatus', [
    ['all', 'All statuses'], ['pending', 'Pending'], ['preparing', 'Preparing'], ['ready', 'Ready'],
    ['completed', 'Completed'], ['cancelled', 'Cancelled'], ['not_picked_up', 'Not picked up'],
  ], orderStatus) + (orderFilter ? ` <button class="btn sm" id="clearF">✕ ${orderFilter.field === 'chefId' ? 'Seller' : 'Customer'} filter</button>` : '');
  $('oStatus').onchange = (e) => { orderStatus = e.target.value; route(); };
  if (orderFilter) $('clearF').onclick = () => { orderFilter = null; route(); };
  const filter = (d) => orderStatus === 'all' || d.data().status === orderStatus;
  await pagedTable({
    head: ['Order', 'Customer', 'Seller', 'Total', 'Created', 'Status'],
    build: (last) => {
      const c = [collection(db, 'orders')];
      if (orderFilter) c.push(where(orderFilter.field, '==', orderFilter.uid));
      else c.push(orderBy('createdAt', 'desc'));
      if (last) c.push(startAfter(last));
      c.push(limit(PAGE));
      return query(...c);
    },
    filter,
    row: (d) => {
      const o = d.data();
      return `<tr class="row" data-id="${d.id}">
        <td><b>${o.orderNumber ? '#' + esc(o.orderNumber) : esc(o.dishName || d.id.slice(0, 8))}</b><div class="sub">${esc(o.fulfillment || o.orderType || '')}</div></td>
        <td>${esc(o.customerName || '')}</td><td>${esc(o.chefName || '')}</td>
        <td>${eur(o.total ?? o.totalPrice)}</td><td>${fmtDate(o.createdAt)}</td><td>${pill(o.status)}</td></tr>`;
    },
    onOpen: openOrder,
    emptyText: 'No orders match (only loaded pages are filtered; use "Load more").',
  });
}
function openOrder(d) {
  const o = d.data();
  const items = (o.items || []).map((i) => `<tr><td>${esc(i.quantity || i.qty || 1)}×</td><td>${esc(i.name || i.dishName || '')}${i.option ? ` <span class="sub">(${esc(i.option)})</span>` : ''}</td><td>${eur(i.total ?? (i.price || 0) * (i.quantity || 1))}</td></tr>`).join('');
  const closed = ['completed', 'cancelled', 'not_picked_up', 'rejected'].includes(o.status);
  openDrawer(`<h2>Order ${o.orderNumber ? '#' + esc(o.orderNumber) : ''}</h2>${pill(o.status)}
    <dl class="kv section">
      <dt>Customer</dt><dd>${esc(o.customerName)} <a class="link" data-u="${esc(o.customerId || o.userID)}">open</a></dd>
      <dt>Seller</dt><dd>${esc(o.chefName)} <a class="link" data-u="${esc(o.chefId || o.chefID)}">open</a></dd>
      <dt>Type</dt><dd>${esc(o.fulfillment || o.orderType || '')}</dd>
      <dt>Payment</dt><dd>${esc(o.paymentMethod || '')}</dd>
      <dt>Created</dt><dd>${fmtDate(o.createdAt)}</dd>
      <dt>Note</dt><dd>${esc(o.note || o.notes || '—')}</dd>
      ${o.cancelReason ? `<dt>Cancel reason</dt><dd>${esc(o.cancelReason)}</dd>` : ''}
      <dt>Order ID</dt><dd><code>${esc(d.id)}</code></dd>
    </dl>
    ${items ? `<div class="section"><h4>Items</h4><table><tbody>${items}
      ${o.deliveryFee ? `<tr><td></td><td>Delivery</td><td>${eur(o.deliveryFee)}</td></tr>` : ''}
      <tr><td></td><td><b>Total</b></td><td><b>${eur(o.total ?? o.totalPrice)}</b></td></tr></tbody></table></div>` : ''}
    <div class="row-gap"><button class="btn danger" id="cancelOrder" ${closed ? 'disabled' : ''}>Cancel order</button></div>`);
  $('drawerBody').querySelectorAll('[data-u]').forEach((a) => (a.onclick = () => a.dataset.u && openUser(a.dataset.u)));
  $('cancelOrder').onclick = async (e) => {
    const reason = prompt('Reason for cancelling (shown in the order):', 'Cancelled by Odlua support');
    if (reason === null) return;
    if (await run(e.target, async () => {
      await updateDoc(doc(db, 'orders', d.id), { status: 'cancelled', cancelReason: reason, cancelledBy: 'admin', updatedAt: serverTimestamp() });
      await logAction('cancel_order', d.id, { reason });
    }, 'Order cancelled')) route();
  };
}

// ══ Dishes ═══════════════════════════════════════════════════
let dishSeller = '';
async function viewDishes() {
  $('toolbar').innerHTML = `<input id="dq" placeholder="Seller user ID (optional)" value="${esc(dishSeller)}" style="width:260px" />
    <button class="btn sm" id="dgo">Filter</button>`;
  const go = () => { dishSeller = $('dq').value.trim(); route(); };
  $('dgo').onclick = go;
  $('dq').onkeydown = (e) => e.key === 'Enter' && go();
  const { tb } = await pagedTable({
    head: ['', 'Dish', 'Seller', 'Price', 'Visible', ''],
    build: (last) => query(collection(db, 'dishes'), ...(dishSeller ? [where('chefID', '==', dishSeller)] : []), ...(last ? [startAfter(last)] : []), limit(PAGE)),
    row: (d) => {
      const x = d.data();
      const img = (x.imageURLs || [])[0] || x.imageURL || '';
      const visible = x.isAvailable !== false && x.hiddenByAdmin !== true;
      return `<tr class="row" data-id="${d.id}">
        <td>${img ? `<img class="thumb" src="${esc(img)}" alt="" loading="lazy" />` : '<span class="thumb"></span>'}</td>
        <td><b>${esc(x.name)}</b><div class="sub">${esc(x.category || '')}</div></td>
        <td>${esc(x.chefName || '')}</td><td>${eur(x.price)}</td>
        <td>${x.hiddenByAdmin ? pill('hidden', 'hidden by admin') : visible ? pill('active', 'visible') : pill('paused', 'off')}</td>
        <td><div class="actions">
          <button class="btn sm" data-hide="${d.id}" data-v="${x.hiddenByAdmin ? 0 : 1}">${x.hiddenByAdmin ? 'Show' : 'Hide'}</button>
          <button class="btn sm danger" data-del="${d.id}">Delete</button></div></td></tr>`;
    },
    onOpen: openDish,
  });
  tb.addEventListener('click', async (e) => {
    const h = e.target.closest('button[data-hide]');
    const del = e.target.closest('button[data-del]');
    if (h) {
      const hide = h.dataset.v === '1';
      if (await run(h, async () => {
        await updateDoc(doc(db, 'dishes', h.dataset.hide), { hiddenByAdmin: hide, isAvailable: !hide, updatedAt: serverTimestamp() });
        await logAction(hide ? 'hide_dish' : 'show_dish', h.dataset.hide);
      }, hide ? 'Dish hidden' : 'Dish visible')) route();
    }
    if (del && confirm('Delete this dish permanently?')) {
      if (await run(del, async () => {
        await deleteDoc(doc(db, 'dishes', del.dataset.del));
        await logAction('delete_dish', del.dataset.del);
      }, 'Dish deleted')) route();
    }
  });
}
function openDish(d) {
  const x = d.data();
  const allergens = Object.entries(x.allergies || {}).filter(([, v]) => v).map(([k]) => k).join(', ') || 'none';
  openDrawer(`<h2>${esc(x.name)}</h2>
    <div class="imgs section">${(x.imageURLs || []).map((u) => `<img src="${esc(u)}" alt="" />`).join('')}</div>
    <dl class="kv section">
      <dt>Seller</dt><dd>${esc(x.chefName)} <a class="link" id="dSeller">open</a></dd>
      <dt>Price</dt><dd>${eur(x.price)} / ${esc(x.soldAs || 'portion')}</dd>
      <dt>Section</dt><dd>${esc(x.category || '')}</dd>
      <dt>Allergens</dt><dd>${esc(allergens)}</dd>
      <dt>Description</dt><dd>${esc(x.description || '—')}</dd>
      <dt>Created</dt><dd>${fmtDate(x.createdAt)}</dd>
      <dt>Dish ID</dt><dd><code>${esc(d.id)}</code></dd>
    </dl>`);
  $('dSeller').onclick = () => openUser(x.chefID || x.chefId);
}

// ══ Reports ══════════════════════════════════════════════════
let reportKind = 'user_reports';
let reportStatus = 'pending';
async function viewReports() {
  $('toolbar').innerHTML = toolbarSelect('rKind', [['user_reports', 'Reported users'], ['reports', 'Reported messages']], reportKind)
    + toolbarSelect('rStatus', [['pending', 'Open'], ['resolved', 'Handled'], ['all', 'All']], reportStatus);
  $('rKind').onchange = (e) => { reportKind = e.target.value; route(); };
  $('rStatus').onchange = (e) => { reportStatus = e.target.value; route(); };
  const { tb } = await pagedTable({
    head: ['Reported user', 'Reason', 'Reporter', 'When', 'Status', ''],
    build: (last) => query(collection(db, reportKind), ...(reportStatus !== 'all' ? [where('status', '==', reportStatus)] : []), ...(last ? [startAfter(last)] : []), limit(PAGE)),
    row: (d) => {
      const r = d.data();
      return `<tr data-id="${d.id}">
        <td><a class="link" data-u="${esc(r.reportedUserId)}">${esc((r.reportedUserId || '').slice(0, 10))}…</a></td>
        <td>${esc(r.reason)}${r.messageId ? `<div class="sub">message ${esc(r.messageId.slice(0, 8))}</div>` : ''}</td>
        <td><a class="link" data-u="${esc(r.reporterId)}">${esc((r.reporterId || '').slice(0, 10))}…</a></td>
        <td>${fmtDate(r.timestamp || r.createdAt)}</td><td>${pill(r.status)}</td>
        <td>${r.status === 'pending' ? `<button class="btn sm" data-resolve="${d.id}">Mark handled</button>` : ''}</td></tr>`;
    },
    emptyText: 'No reports.',
  });
  tb.addEventListener('click', async (e) => {
    const u = e.target.closest('[data-u]');
    if (u?.dataset.u) return openUser(u.dataset.u);
    const b = e.target.closest('button[data-resolve]');
    if (b && await run(b, async () => {
      await updateDoc(doc(db, reportKind, b.dataset.resolve), { status: 'resolved', resolvedBy: auth.currentUser.uid, resolvedAt: serverTimestamp() });
      await logAction('resolve_report', b.dataset.resolve, { kind: reportKind });
    }, 'Marked as handled')) route();
  });
}

// ══ App settings ═════════════════════════════════════════════
async function viewSettings() {
  const vref = doc(db, 'app_config', 'version_control');
  const v = (await getDoc(vref)).data() || {};
  const m = v.updateMessage || {};
  const urls = v.storeUrls || {};
  const banners = await getDocs(collection(db, 'app_banners'));
  const list = [...banners.docs].sort((a, b) => (a.data().order ?? 999) - (b.data().order ?? 999));
  $('view').innerHTML = `
    <div class="card"><h3 style="margin-top:0">Force update</h3>
      <p class="muted">When on, anyone below the minimum version or build must update before using the app.</p>
      <form id="vForm" class="form">
        <label class="switch full"><input type="checkbox" id="forceUpdate" ${v.forceUpdate ? 'checked' : ''} /> Force update is ON</label>
        <label>Minimum Android version<input id="minimumAndroidVersion" value="${esc(v.minimumAndroidVersion || '')}" placeholder="2.1.5" /></label>
        <label>Minimum Android build<input id="minimumAndroidBuild" type="number" value="${esc(v.minimumAndroidBuild ?? '')}" /></label>
        <label>Minimum iOS version<input id="minimumIOSVersion" value="${esc(v.minimumIOSVersion || '')}" placeholder="2.1.5" /></label>
        <label>Minimum iOS build<input id="minimumIOSBuild" type="number" value="${esc(v.minimumIOSBuild ?? '')}" /></label>
        <label>Play Store link<input id="urlAndroid" value="${esc(urls.android || '')}" /></label>
        <label>App Store link<input id="urlIos" value="${esc(urls.ios || '')}" /></label>
        ${['en', 'de', 'fr', 'ar'].map((l) => `<label>Message (${l})<textarea id="msg_${l}" rows="2" ${l === 'ar' ? 'dir="rtl"' : ''}>${esc(m[l] || '')}</textarea></label>`).join('')}
        <div class="full"><button class="btn primary" type="submit">Save</button></div>
      </form></div>
    <div class="card" style="margin-top:18px"><h3 style="margin-top:0">Home banners</h3>
      <table><thead><tr><th></th><th>Title (en)</th><th>Order</th><th>Active</th><th></th></tr></thead><tbody id="bTb">
      ${list.map((b) => { const d = b.data(); const t = typeof d.title === 'object' ? d.title?.en : d.title; return `<tr>
        <td>${d.imageUrl ? `<img class="thumb" src="${esc(d.imageUrl)}" alt="" />` : ''}</td><td>${esc(t || b.id)}</td>
        <td><input type="number" value="${esc(d.order ?? '')}" data-order="${b.id}" style="width:70px" /></td>
        <td>${d.isActive ? pill('active') : pill('closed', 'off')}</td>
        <td><div class="actions"><button class="btn sm" data-toggle="${b.id}" data-v="${d.isActive ? 0 : 1}">${d.isActive ? 'Turn off' : 'Turn on'}</button>
          <button class="btn sm danger" data-bdel="${b.id}">Delete</button></div></td></tr>`; }).join('') || '<tr><td colspan="5" class="empty">No banners.</td></tr>'}
      </tbody></table>
      <form id="bForm" class="form section">
        <label>Image URL<input id="bImg" required placeholder="https://…" /></label>
        <label>Title (en)<input id="bTitle" required /></label>
        <div class="full"><button class="btn" type="submit">+ Add banner</button></div>
      </form></div>`;

  $('vForm').onsubmit = (e) => {
    e.preventDefault();
    const val = (id) => $(id).value.trim();
    const num = (id) => (val(id) === '' ? null : Number(val(id)));
    run(e.submitter, async () => {
      const data = {
        forceUpdate: $('forceUpdate').checked,
        minimumAndroidVersion: val('minimumAndroidVersion'),
        minimumIOSVersion: val('minimumIOSVersion'),
        minimumAndroidBuild: num('minimumAndroidBuild'),
        minimumIOSBuild: num('minimumIOSBuild'),
        storeUrls: { android: val('urlAndroid'), ios: val('urlIos') },
        updateMessage: Object.fromEntries(['en', 'de', 'fr', 'ar'].map((l) => [l, val('msg_' + l)])),
        updatedAt: serverTimestamp(),
      };
      if (data.forceUpdate && !confirm('Force update is ON. Users below the minimum version will be blocked until they update. Save?')) throw new Error('Not saved');
      await setDoc(vref, data, { merge: true });
      await logAction('update_version_control', 'app_config/version_control', { forceUpdate: data.forceUpdate });
    }, 'Saved');
  };
  const bTb = $('bTb');
  bTb.addEventListener('click', async (e) => {
    const t = e.target.closest('button[data-toggle]');
    const d = e.target.closest('button[data-bdel]');
    if (t && await run(t, async () => {
      await updateDoc(doc(db, 'app_banners', t.dataset.toggle), { isActive: t.dataset.v === '1' });
      await logAction('toggle_banner', t.dataset.toggle, { active: t.dataset.v === '1' });
    }, 'Banner updated')) route();
    if (d && confirm('Delete this banner?') && await run(d, async () => {
      await deleteDoc(doc(db, 'app_banners', d.dataset.bdel));
      await logAction('delete_banner', d.dataset.bdel);
    }, 'Banner deleted')) route();
  });
  bTb.addEventListener('change', (e) => {
    const o = e.target.closest('input[data-order]');
    if (o) run(null, () => updateDoc(doc(db, 'app_banners', o.dataset.order), { order: Number(o.value) || 0 }), 'Order saved');
  });
  $('bForm').onsubmit = (e) => {
    e.preventDefault();
    run(e.submitter, async () => {
      const title = $('bTitle').value.trim();
      const ref2 = await addDoc(collection(db, 'app_banners'), {
        imageUrl: $('bImg').value.trim(), title: { en: title }, isActive: false, order: list.length + 1, createdAt: serverTimestamp(),
      });
      await logAction('add_banner', ref2.id, { title });
    }, 'Banner added (off; turn it on when ready)').then((ok) => ok && route());
  };
}

// ══ Activity log ═════════════════════════════════════════════
async function viewLog() {
  await pagedTable({
    head: ['When', 'Admin', 'Action', 'Target'],
    build: (last) => query(collection(db, 'admin_log'), orderBy('at', 'desc'), ...(last ? [startAfter(last)] : []), limit(PAGE)),
    row: (d) => {
      const l = d.data();
      return `<tr><td>${fmtDate(l.at)}</td><td>${esc(l.adminEmail)}</td><td>${esc(l.action.replace(/_/g, ' '))}</td>
        <td><code>${esc(l.target)}</code>${l.details && Object.keys(l.details).length ? `<div class="sub">${esc(JSON.stringify(l.details))}</div>` : ''}</td></tr>`;
    },
    emptyText: 'No admin actions yet.',
  });
}
