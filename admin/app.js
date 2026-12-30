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
  query, where, orderBy, limit, startAfter, serverTimestamp, onSnapshot, getCountFromServer, Timestamp, deleteField, writeBatch,
} from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-firestore.js';
import { getStorage, ref, getDownloadURL, uploadBytesResumable } from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-storage.js';
import { getFunctions, httpsCallable } from 'https://www.gstatic.com/firebasejs/10.12.2/firebase-functions.js';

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
const functions = getFunctions(app);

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
  _adminClaimReady = false;
  if (!user) return $('login').classList.remove('hidden');
  let ok = false;
  try { ok = (await getDoc(doc(db, 'admins', user.uid))).exists(); } catch { ok = false; }
  if (!ok) {
    $('deniedEmail').textContent = user.email || user.uid;
    return $('denied').classList.remove('hidden');
  }
  await ensureAdminClaim(user);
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
  content: ['Home content', viewContent],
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
    // Open the tab synchronously so the popup blocker allows it.
    const win = window.open('', '_blank');
    try {
      let url = b.dataset.url;
      if (b.dataset.path) {
        const res = await httpsCallable(functions, 'adminGetBusinessDocument')({ path: b.dataset.path });
        const bytes = Uint8Array.from(atob(res.data.data), (c) => c.charCodeAt(0));
        url = URL.createObjectURL(new Blob([bytes], { type: res.data.contentType }));
      }
      if (win) win.location.href = url; else window.open(url, '_blank', 'noopener');
    } catch (err) {
      if (win) win.close();
      throw err;
    }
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
let sellerSearch = '';
let _usersCache = null;
let _usersCacheAt = 0;

async function fetchAllDocs(colName, filterQuery = []) {
  const all = [];
  let last = null;
  for (;;) {
    const snap = await getDocs(query(collection(db, colName), ...filterQuery, ...(last ? [startAfter(last)] : []), limit(400)));
    if (snap.empty) break;
    snap.forEach((d) => all.push(d));
    last = snap.docs[snap.docs.length - 1];
    if (snap.size < 400) break;
  }
  return all;
}

async function fetchAllUsers(force = false) {
  if (!force && _usersCache && Date.now() - _usersCacheAt < 60000) return _usersCache;
  const all = await fetchAllDocs('users');
  _usersCache = all;
  _usersCacheAt = Date.now();
  return all;
}

function matchesUserQuery(docSnap, rawQ) {
  const q = rawQ.trim().toLowerCase();
  if (!q) return true;
  const qDigits = q.replace(/[\s\-()]/g, '');
  const u = docSnap.data() || {};
  const haystack = [
    docSnap.id,
    u.name, u.displayName, u.firstName, u.lastName, u.username,
    u.businessName, u.ownerName, u.chefName,
    u.email, u.phone, u.publicPhone, u.qrSlug,
    u.pickupAddress && u.pickupAddress.city,
  ].filter(Boolean).map((x) => String(x).toLowerCase());
  if (haystack.some((h) => h.includes(q))) return true;
  if (qDigits.length >= 3) {
    const phoneDigits = [u.phone, u.publicPhone].filter(Boolean).map((x) => String(x).replace(/[\s\-()]/g, '').toLowerCase());
    if (phoneDigits.some((p) => p.includes(qDigits))) return true;
  }
  return false;
}

async function viewSellers() {
  $('toolbar').innerHTML = `<input id="sq" placeholder="Search business, owner, email or phone" value="${esc(sellerSearch)}" style="width:260px" />
    <button class="btn sm" id="sgo">Search</button>
    ${sellerSearch ? `<button class="btn sm" id="sclr">✕</button>` : ''}
    <button class="btn sm" id="sExp">Export contacts</button>`;
  const go = () => { sellerSearch = $('sq').value.trim(); route(); };
  $('sgo').onclick = go;
  $('sq').onkeydown = (e) => { if (e.key === 'Enter') go(); };
  if ($('sclr')) $('sclr').onclick = () => { sellerSearch = ''; route(); };
  $('sExp').onclick = () => openExportContacts('sellers');
  const head = ['Business', 'Type', 'Store', 'Verified', 'Since', ''];
  const row = (d) => {
    const u = d.data();
    return `<tr class="row" data-id="${d.id}">
      <td>${avatar(u.image || u.profileImage, u.businessName)} <b>${esc(u.businessName || u.name)}</b><div class="sub">${esc(u.email || u.phone || '')}</div></td>
      <td>${esc(u.businessPillar || '')} · ${esc((u.businessType || '').replace(/_/g, ' '))}</td>
      <td>${u.isBlocked ? pill('blocked') : pill(u.storeStatus || 'open')}</td>
      <td>${u.isVerified ? '✓' : '—'}</td>
      <td>${fmtDate(u.businessApprovedAt)}</td>
      <td><div class="actions">${sellerButtons(d.id, u)}</div></td></tr>`;
  };
  if (sellerSearch) {
    $('view').innerHTML = `<table><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody id="tb"><tr><td colspan="6" class="empty">Searching…</td></tr></tbody></table>`;
    const all = await fetchAllUsers();
    const matches = all.filter((d) => d.data()?.businessApproved === true && matchesUserQuery(d, sellerSearch));
    const tb = $('tb');
    tb.innerHTML = matches.length ? matches.map(row).join('') : `<tr><td colspan="6" class="empty">No sellers matching "${esc(sellerSearch)}".</td></tr>`;
    tb.onclick = (e) => { if (e.target.closest('button, a, input, select')) return; const tr = e.target.closest('tr[data-id]'); if (tr) openUser(tr.dataset.id); };
    wireSellerButtons(tb);
    return;
  }
  await pagedTable({
    head,
    build: (last) => query(collection(db, 'users'), where('businessApproved', '==', true), ...(last ? [startAfter(last)] : []), limit(PAGE)),
    row,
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
        _usersCache = null;
        await logAction(v ? 'verify_seller' : 'unverify_seller', id);
      }, v ? 'Verified' : 'Verification removed')) route();
    }
    if (b.dataset.act === 'pause') {
      const v = b.dataset.v;
      if (await run(b, async () => {
        await updateDoc(doc(db, 'users', id), { storeStatus: v, acceptingOrders: v === 'open', updatedAt: serverTimestamp() });
        _usersCache = null;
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
        _usersCache = null;
      }, 'Declined')) route();
    }
  });
}

// ══ Users ════════════════════════════════════════════════════
let userSearch = '';
async function viewUsers() {
  $('toolbar').innerHTML = `<button class="btn primary sm" id="uNew">+ Create user</button>
    <button class="btn sm" id="uExp">Export contacts</button>
    <input id="uq" placeholder="Search name, business, email, phone or ID" value="${esc(userSearch)}" style="width:270px" />
    <button class="btn sm" id="ugo">Search</button>
    ${userSearch ? `<button class="btn sm" id="uclr">✕</button>` : ''}
    <button class="btn sm" id="uroles" title="Set userType to customer / seller and remove old chef fields">Clean up roles</button>`;
  const go = () => { userSearch = $('uq').value.trim(); route(); };
  $('uNew').onclick = openCreateUser;
  $('uExp').onclick = () => openExportContacts('all');
  $('uroles').onclick = () => normalizeRoles($('uroles'));
  $('ugo').onclick = go;
  $('uq').onkeydown = (e) => { if (e.key === 'Enter') go(); };
  if ($('uclr')) $('uclr').onclick = () => { userSearch = ''; route(); };

  const head = ['User', 'Phone', 'Role', 'Status', ''];
  const row = (d) => {
    const u = d.data();
    const role = u.businessApproved ? `seller · ${u.businessPillar || 'taste'}` : 'customer';
    const label = u.businessName && u.businessApproved ? u.businessName : (u.name || '—');
    return `<tr class="row" data-id="${d.id}">
      <td>${avatar(u.image || u.profileImage, label)} <b>${esc(label)}</b><div class="sub">${esc(u.email || '')}</div></td>
      <td>${esc(u.phone || u.publicPhone || '')}</td><td>${pill(role === 'customer' ? 'draft' : 'approved', role)}</td>
      <td>${u.isBlocked ? pill('blocked') : pill('active')}</td>
      <td><button class="btn sm ${u.isBlocked ? '' : 'danger'}" data-block="${d.id}" data-v="${u.isBlocked ? 0 : 1}">${u.isBlocked ? 'Unblock' : 'Block'}</button></td></tr>`;
  };
  let tb;
  if (userSearch) {
    $('view').innerHTML = `<table><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody id="tb"><tr><td colspan="5" class="empty">Searching…</td></tr></tbody></table>`;
    const all = await fetchAllUsers();
    const matches = all.filter((d) => matchesUserQuery(d, userSearch));
    tb = $('tb');
    tb.innerHTML = matches.length ? matches.map(row).join('') : `<tr><td colspan="5" class="empty">No users matching "${esc(userSearch)}".</td></tr>`;
    tb.onclick = (e) => { const tr = e.target.closest('tr[data-id]'); if (tr && !e.target.closest('button')) openUser(tr.dataset.id); };
  } else {
    ({ tb } = await pagedTable({ head, build: (last) => query(collection(db, 'users'), ...(last ? [startAfter(last)] : []), limit(PAGE)), row, onOpen: (d) => openUser(d.id) }));
  }
  wireBlockButtons(tb);
}
// One-time cleanup: only two roles exist, customer and seller (an approved
// Taste / Discover business). Removes the old chef fields.
const OLD_ROLE_FIELDS = ['isChef', 'isSeller', 'chefStatus', 'chefVerified', 'role'];
async function normalizeRoles(btn) {
  if (!confirm('Set every user to "customer" or "seller" and delete the old chef fields (isChef, isSeller, chefStatus, chefVerified, role)?')) return;
  await run(btn, async () => {
    let last = null, seen = 0, changed = 0, sellers = 0;
    for (;;) {
      const snap = await getDocs(query(collection(db, 'users'), ...(last ? [startAfter(last)] : []), limit(400)));
      if (snap.empty) break;
      const batch = writeBatch(db);
      let n = 0;
      snap.forEach((d) => {
        const u = d.data();
        const type = u.businessApproved === true ? 'seller' : 'customer';
        if (type === 'seller') sellers++;
        const upd = {};
        if (u.userType !== type) upd.userType = type;
        // Sellers have one identity: the business name and logo.
        const biz = String(u.businessName || '').trim();
        if (type === 'seller' && biz && u.name !== biz) {
          if (!u.ownerName) upd.ownerName = u.name || '';
          upd.name = biz;
          upd.displayName = biz;
        }
        const logo = u.image || u.profileImage;
        if (type === 'seller' && logo && u.photoURL !== logo) upd.photoURL = logo;
        for (const f of OLD_ROLE_FIELDS) if (f in u) upd[f] = deleteField();
        if (Object.keys(upd).length) { batch.update(d.ref, upd); n++; }
      });
      if (n) await batch.commit();
      seen += snap.size; changed += n;
      btn.textContent = `Cleaning… ${seen}`;
      last = snap.docs[snap.docs.length - 1];
      if (snap.size < 400) break;
    }
    await logAction('normalize_roles', 'users', { seen, changed, sellers });
    _usersCache = null;
    btn.textContent = 'Clean up roles';
    toast(`${seen} users checked, ${changed} updated (${sellers} sellers, ${seen - sellers} customers)`);
  }, null);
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
      _usersCache = null;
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

function openCreateUser() {
  const tasteOpts = `<option value="cultural_restaurant">Cultural Restaurant</option><option value="bakery">Bakery</option>`;
  const discoverOpts = `<option value="farm">Farm</option><option value="beekeeper">Beekeeper</option><option value="producer">Producer</option><option value="shop">Shop</option>`;
  openDrawer(`<h2>Create User Account</h2>
    <p class="muted" style="margin:6px 0 14px">Creates a verified Firebase login and Firestore profile right away.</p>
    <form id="cuForm" class="form">
      <label class="full">Account role
        <select id="cuRole">
          <option value="customer">Customer</option>
          <option value="seller">Approved Seller (Taste / Discover)</option>
        </select>
      </label>
      <label>Full name *<input id="cuName" required placeholder="e.g. Sara Benali" /></label>
      <label>Email *<input id="cuEmail" type="email" required placeholder="user@example.com" /></label>
      <label>Phone (optional)<input id="cuPhone" placeholder="+491701234567" /></label>
      <label>Language
        <select id="cuLang">
          <option value="de">Deutsch (de)</option>
          <option value="en" selected>English (en)</option>
          <option value="fr">Français (fr)</option>
          <option value="ar">العربية (ar)</option>
        </select>
      </label>
      <label class="full">Password (leave blank to auto-generate)
        <input id="cuPass" type="text" minlength="6" placeholder="Min. 6 characters or leave empty" autocomplete="off" />
      </label>
      <div id="cuSeller" class="full hidden" style="display:contents">
        <label class="full">Business name *<input id="cuBiz" placeholder="e.g. Restaurant Zaytoun" /></label>
        <label>Category
          <select id="cuPillar">
            <option value="taste">Taste</option>
            <option value="discover">Discover</option>
          </select>
        </label>
        <label>Business type
          <select id="cuType">${tasteOpts}</select>
        </label>
        <label class="full">City / District (optional)<input id="cuCity" placeholder="e.g. Frankfurt" /></label>
      </div>
      <p id="cuErr" class="error full"></p>
      <div class="row-gap full" style="margin-top:4px">
        <button type="submit" class="btn primary" id="cuSubmit">Create account</button>
      </div>
    </form>
    <div id="cuDone" class="card section hidden"></div>`);

  const toggleSeller = () => {
    const isSeller = $('cuRole').value === 'seller';
    $('cuSeller').classList.toggle('hidden', !isSeller);
    $('cuSeller').style.display = isSeller ? 'contents' : 'none';
  };
  toggleSeller();
  $('cuRole').onchange = toggleSeller;
  $('cuPillar').onchange = () => {
    $('cuType').innerHTML = $('cuPillar').value === 'discover' ? discoverOpts : tasteOpts;
  };

  $('cuForm').onsubmit = async (e) => {
    e.preventDefault();
    $('cuErr').textContent = '';
    const role = $('cuRole').value;
    const payload = {
      role,
      name: $('cuName').value.trim(),
      email: $('cuEmail').value.trim(),
      phone: $('cuPhone').value.trim(),
      language: $('cuLang').value,
      password: $('cuPass').value,
      ...(role === 'seller' ? {
        businessName: $('cuBiz').value.trim() || $('cuName').value.trim(),
        businessPillar: $('cuPillar').value,
        businessType: $('cuType').value,
        city: $('cuCity').value.trim(),
      } : {}),
    };
    const btn = $('cuSubmit');
    btn.disabled = true;
    btn.textContent = 'Creating…';
    try {
      const res = await httpsCallable(functions, 'adminCreateUser')(payload);
      const data = res.data || {};
      const pwLine = data.tempPassword
        ? `<p style="margin:8px 0"><b>Temporary password:</b> <code id="cuTemp">${esc(data.tempPassword)}</code> <button class="btn sm" type="button" id="cuCopy">Copy</button></p>
           <p class="muted" style="font-size:12px;margin:0">Save this password now — it won't be shown again.</p>`
        : `<p class="muted" style="margin:8px 0 0">The user can sign in with the password you set.</p>`;
      $('cuForm').classList.add('hidden');
      $('cuDone').classList.remove('hidden');
      $('cuDone').innerHTML = `<h4 style="margin:0 0 6px">Account created ✓</h4>
        <p style="margin:0"><b>${esc(data.email)}</b> (${esc(data.role)})</p>
        <p class="muted" style="font-size:12px;margin:4px 0 0">UID: ${esc(data.uid)}</p>
        ${pwLine}
        <div class="row-gap"><button class="btn primary sm" type="button" id="cuOpen">Open user</button></div>`;
      if ($('cuCopy')) {
        $('cuCopy').onclick = () => {
          navigator.clipboard?.writeText(data.tempPassword);
          toast('Password copied');
        };
      }
      $('cuOpen').onclick = () => openUser(data.uid);
      toast('User account created');
      _usersCache = null;
      route();
    } catch (err) {
      $('cuErr').textContent = err.message || 'Could not create user.';
      btn.disabled = false;
      btn.textContent = 'Create account';
    }
  };
}

function csvCell(v) {
  let s = String(v ?? '').replace(/\r?\n/g, ' ').trim();
  if (/^[=@\t\r]/.test(s)) s = `'${s}`;
  return `"${s.replace(/"/g, '""')}"`;
}

function openExportContacts(defaultGroup = 'all') {
  openDrawer(`<h2>Export Contacts</h2>
    <p class="muted" style="margin:6px 0 14px">Export emails and phone numbers from your Firestore users.</p>
    <div class="form">
      <label class="full">Who to export
        <select id="exGroup">
          <option value="all"${defaultGroup === 'all' ? ' selected' : ''}>All users (customers & sellers)</option>
          <option value="customers"${defaultGroup === 'customers' ? ' selected' : ''}>Customers only</option>
          <option value="sellers"${defaultGroup === 'sellers' ? ' selected' : ''}>Sellers only (approved businesses)</option>
        </select>
      </label>
      <label class="full">What to export
        <select id="exFmt">
          <option value="csv">CSV spreadsheet (Name, Role, Email, Phone, Language, Status)</option>
          <option value="emails_txt">Emails only (.txt, one per line)</option>
          <option value="emails_comma">Emails only (comma-separated for BCC)</option>
          <option value="phones_txt">Phone numbers only (.txt, one per line)</option>
          <option value="phones_csv">Emails & phone numbers only (.csv)</option>
        </select>
      </label>
      <label class="full switch">
        <input type="checkbox" id="exSkipBlocked" />
        <span>Exclude blocked users</span>
      </label>
      <label class="full switch">
        <input type="checkbox" id="exOnlyContact" checked />
        <span>Skip users with no email and no phone</span>
      </label>
    </div>
    <p id="exStatus" class="muted" style="margin:12px 0 0;min-height:1.2em"></p>
    <div class="row-gap">
      <button type="button" class="btn primary" id="exDownload">Download file</button>
      <button type="button" class="btn" id="exCopy">Copy to clipboard</button>
    </div>
    <div id="exPreviewWrap" class="section hidden">
      <h4>Preview</h4>
      <textarea id="exPreview" readonly rows="8" style="width:100%;font-family:ui-monospace,Consolas,monospace;font-size:12px"></textarea>
    </div>`);

  const buildExport = async (btn) => {
    const group = $('exGroup').value;
    const fmt = $('exFmt').value;
    const skipBlocked = $('exSkipBlocked').checked;
    const onlyContact = $('exOnlyContact').checked;
    const prevLabel = btn.textContent;
    btn.disabled = true;
    btn.textContent = 'Loading…';
    $('exStatus').textContent = 'Fetching users…';

    try {
      const rows = [];
      let last = null;
      for (;;) {
        const snap = await getDocs(query(collection(db, 'users'), ...(last ? [startAfter(last)] : []), limit(400)));
        if (snap.empty) break;
        snap.forEach((d) => {
          const u = d.data() || {};
          const isSeller = u.businessApproved === true;
          if (group === 'sellers' && !isSeller) return;
          if (group === 'customers' && isSeller) return;
          if (skipBlocked && u.isBlocked === true) return;
          const email = String(u.email || '').trim().toLowerCase();
          const phone = String(u.phone || u.publicPhone || '').trim();
          if (onlyContact && !email && !phone) return;
          rows.push({
            uid: d.id,
            name: String(isSeller ? (u.businessName || u.name || '') : (u.name || '')).trim(),
            role: isSeller ? `seller (${u.businessPillar || 'taste'})` : 'customer',
            email,
            phone,
            lang: String(u.language || u.languageCode || '').slice(0, 2),
            status: u.isBlocked ? 'blocked' : 'active',
          });
        });
        last = snap.docs[snap.docs.length - 1];
        if (snap.size < 400) break;
      }

      const uniqueEmails = [...new Set(rows.map((r) => r.email).filter(Boolean))];
      const uniquePhones = [...new Set(rows.map((r) => r.phone).filter(Boolean))];
      const today = new Date().toISOString().slice(0, 10);
      let content = '';
      let filename = `odlua-${group}-${today}`;
      let mime = 'text/plain;charset=utf-8';
      let bom = false;

      if (fmt === 'csv') {
        content = [
          ['Name', 'Role', 'Email', 'Phone', 'Language', 'Status'].map(csvCell).join(','),
          ...rows.map((r) => [r.name, r.role, r.email, r.phone, r.lang, r.status].map(csvCell).join(',')),
        ].join('\r\n');
        filename += '-contacts.csv';
        mime = 'text/csv;charset=utf-8';
        bom = true;
      } else if (fmt === 'phones_csv') {
        content = [
          ['Email', 'Phone'].map(csvCell).join(','),
          ...rows.map((r) => [r.email, r.phone].map(csvCell).join(',')),
        ].join('\r\n');
        filename += '-emails-phones.csv';
        mime = 'text/csv;charset=utf-8';
        bom = true;
      } else if (fmt === 'emails_txt') {
        content = uniqueEmails.join('\n');
        filename += '-emails.txt';
      } else if (fmt === 'emails_comma') {
        content = uniqueEmails.join(', ');
        filename += '-emails.txt';
      } else if (fmt === 'phones_txt') {
        content = uniquePhones.join('\n');
        filename += '-phones.txt';
      }

      $('exStatus').textContent = `${rows.length} users · ${uniqueEmails.length} unique emails · ${uniquePhones.length} unique phone numbers`;
      $('exPreviewWrap').classList.remove('hidden');
      $('exPreview').value = content.slice(0, 15000);
      return { content, filename, mime, bom, count: rows.length, emails: uniqueEmails.length, phones: uniquePhones.length, group, fmt };
    } finally {
      btn.disabled = false;
      btn.textContent = prevLabel;
    }
  };

  $('exDownload').onclick = async () => {
    try {
      const res = await buildExport($('exDownload'));
      if (!res) return;
      const blob = new Blob([res.bom ? '\uFEFF' + res.content : res.content], { type: res.mime });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = res.filename;
      document.body.appendChild(a);
      a.click();
      a.remove();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
      await logAction('export_contacts', res.group, { format: res.fmt, users: res.count, emails: res.emails, phones: res.phones });
      toast(`Downloaded ${res.filename}`);
    } catch (err) {
      toast(err.message || 'Export failed', true);
    }
  };

  $('exCopy').onclick = async () => {
    try {
      const res = await buildExport($('exCopy'));
      if (!res) return;
      if (!navigator.clipboard) throw new Error('Clipboard not available — use Download instead.');
      await navigator.clipboard.writeText(res.content);
      await logAction('export_contacts', res.group, { format: `${res.fmt}_copy`, users: res.count, emails: res.emails, phones: res.phones });
      toast('Copied to clipboard');
    } catch (err) {
      toast(err.message || 'Copy failed', true);
    }
  };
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
  $('toolbar').innerHTML = `<input id="dq" placeholder="Search dish, seller, category or ID" value="${esc(dishSeller)}" style="width:270px" />
    <button class="btn sm" id="dgo">Search</button>
    ${dishSeller ? `<button class="btn sm" id="dclr">✕</button>` : ''}`;
  const go = () => { dishSeller = $('dq').value.trim(); route(); };
  $('dgo').onclick = go;
  $('dq').onkeydown = (e) => { if (e.key === 'Enter') go(); };
  if ($('dclr')) $('dclr').onclick = () => { dishSeller = ''; route(); };
  const head = ['', 'Dish', 'Seller', 'Price', 'Visible', ''];
  const row = (d) => {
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
  };
  let tb;
  if (dishSeller) {
    const q = dishSeller.toLowerCase();
    $('view').innerHTML = `<table><thead><tr>${head.map((h) => `<th>${h}</th>`).join('')}</tr></thead><tbody id="tb"><tr><td colspan="6" class="empty">Searching…</td></tr></tbody></table>`;
    const all = await fetchAllDocs('dishes');
    const docsMap = new Map();
    const matches = all.filter((d) => {
      const x = d.data() || {};
      const hay = [d.id, x.name, x.title, x.chefName, x.chefID, x.chefId, x.category, x.businessType].filter(Boolean).map((v) => String(v).toLowerCase());
      return hay.some((h) => h.includes(q));
    });
    matches.forEach((d) => docsMap.set(d.id, d));
    tb = $('tb');
    tb.innerHTML = matches.length ? matches.map(row).join('') : `<tr><td colspan="6" class="empty">No dishes matching "${esc(dishSeller)}".</td></tr>`;
    tb.onclick = (e) => { if (e.target.closest('button, a, input, select')) return; const tr = e.target.closest('tr[data-id]'); if (tr) openDish(docsMap.get(tr.dataset.id)); };
  } else {
    ({ tb } = await pagedTable({
      head,
      build: (last) => query(collection(db, 'dishes'), ...(last ? [startAfter(last)] : []), limit(PAGE)),
      row,
      onOpen: openDish,
    }));
  }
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
    <p class="muted" style="margin-top:18px">Home panels and tutorial videos are managed under <a class="link" href="#content">Home content</a>.</p>`;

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
}

// ══ Home content (panels / banners + tutorial videos, per language) ═══
const LANGS = [['en', 'English'], ['de', 'Deutsch'], ['fr', 'Français'], ['ar', 'العربية']];
const CATS = [['', 'No link'], ['share', 'Share'], ['taste', 'Taste'], ['discover', 'Discover']];
const catSelect = (attrs, v) => `<select ${attrs}>${CATS.map(([k, l]) => `<option value="${k}" ${k === (v || '') ? 'selected' : ''}>${l}</option>`).join('')}</select>`;

let _adminClaimReady = false;
async function ensureAdminClaim(user = auth.currentUser) {
  if (!user) return false;
  try {
    const tokenRes = await user.getIdTokenResult();
    if (tokenRes.claims.admin === true) {
      _adminClaimReady = true;
      return true;
    }
    await httpsCallable(functions, 'adminSyncMyClaim')();
    await user.getIdToken(true);
    _adminClaimReady = true;
    return true;
  } catch (err) {
    console.warn('Could not sync admin claim:', err);
    return false;
  }
}

/** Uploads a File/Blob to Storage with progress shown on `btn`; returns the download URL. */
async function uploadFile(path, file, btn) {
  if (!_adminClaimReady) await ensureAdminClaim();
  const doUpload = () => new Promise((resolve, reject) => {
    const task = uploadBytesResumable(ref(storage, path), file, { contentType: file.type || undefined, cacheControl: 'public,max-age=31536000' });
    const label = btn?.textContent;
    task.on('state_changed',
      (s) => { if (btn) btn.textContent = `${Math.round((s.bytesTransferred / s.totalBytes) * 100)}%`; },
      (e) => { if (btn) btn.textContent = label; reject(e); },
      async () => { if (btn) btn.textContent = label; resolve(await getDownloadURL(task.snapshot.ref)); });
  });
  try {
    return await doUpload();
  } catch (err) {
    if (err?.code === 'storage/unauthorized' && await ensureAdminClaim()) {
      return await doUpload();
    }
    throw err;
  }
}
const extOf = (f) => ((f.name || '').split('.').pop() || 'bin').toLowerCase();

/** Opens a file picker; resolves with the File (or null). */
function pickFile(accept) {
  return new Promise((resolve) => {
    const i = document.createElement('input');
    i.type = 'file'; i.accept = accept;
    i.onchange = () => resolve(i.files?.[0] || null);
    i.click();
  });
}

async function viewContent() {
  $('toolbar').innerHTML = '<button class="btn sm" id="seedBtn">Import built-in content</button>';
  const [bs, ts] = await Promise.all([getDocs(collection(db, 'app_banners')), getDocs(collection(db, 'app_tutorials'))]);
  const byOrder = (a, b) => (a.data().order ?? 999) - (b.data().order ?? 999);
  const banners = [...bs.docs].sort(byOrder);
  const tutorials = [...ts.docs].sort(byOrder);

  const langCell = (kind, id, l, url) => {
    const isVid = kind === 'tutorials';
    const media = url
      ? (isVid ? `<video class="cvid" src="${esc(url)}" preload="metadata" muted controls></video>` : `<img class="cimg" src="${esc(url)}" alt="" />`)
      : `<div class="${isVid ? 'cvid' : 'cimg'} none">No ${isVid ? 'video' : 'image'}</div>`;
    return `<div class="lang"><b>${l.toUpperCase()}</b>${media}
      <div class="actions"><button class="btn sm" data-up="${kind}" data-id="${id}" data-lang="${l}">${url ? 'Replace' : 'Upload'}</button>
      ${url ? `<button class="btn sm" data-rm="${kind}" data-id="${id}" data-lang="${l}">Remove</button>` : ''}</div></div>`;
  };
  const head = (kind, d, x, title) => `<div class="chead">
      <h4>${esc(title)}</h4>
      ${x.isActive ? pill('active', 'live') : pill('closed', 'off')}
      <label class="inline">Order <input type="number" value="${esc(x.order ?? '')}" data-field="order" data-kind="${kind}" data-id="${d.id}" style="width:70px" /></label>
      <label class="inline">Opens ${catSelect(`data-field="category" data-kind="${kind}" data-id="${d.id}"`, x.category)}</label>
      <div class="actions" style="margin-left:auto"><button class="btn sm ${x.isActive ? '' : 'primary'}" data-toggle="${kind}" data-id="${d.id}" data-v="${x.isActive ? 0 : 1}">${x.isActive ? 'Turn off' : 'Turn on'}</button>
      <button class="btn sm danger" data-del="${kind}" data-id="${d.id}">Delete</button></div></div>`;

  const bannerCard = (d, i) => {
    const x = d.data();
    const imgs = { ...(x.images || {}) };
    const legacy = !x.images;
    return `<div class="card citem">${head('banners', d, x, legacy ? `Old banner: ${(x.title && x.title.en) || d.id}` : `Panel ${i + 1}`)}
      ${legacy ? `<p class="muted">Old single-image banner, not shown in the new app. Upload images per language below to use it, or delete it.</p>` : ''}
      <div class="langs">${LANGS.map(([l]) => langCell('banners', d.id, l, imgs[l])).join('')}</div></div>`;
  };
  const tutorialCard = (d, i) => {
    const x = d.data();
    const name = typeof x.name === 'object' ? x.name || {} : { en: x.name || '' };
    const cap = typeof x.caption === 'object' ? x.caption || {} : { en: x.caption || '' };
    return `<div class="card citem">${head('tutorials', d, x, name.en || `Tutorial ${i + 1}`)}
      <div class="tav">${x.avatarUrl ? `<img class="avatar lg" src="${esc(x.avatarUrl)}" alt="" />` : '<span class="avatar lg">?</span>'}
        <button class="btn sm" data-avatar="${d.id}">${x.avatarUrl ? 'Change' : 'Upload'} cover photo</button></div>
      <div class="langs">${LANGS.map(([l, ln]) => `<div class="lang">
        ${langCell('tutorials', d.id, l, (x.videos || {})[l]).replace(/^<div class="lang">|<\/div>$/g, '')}
        <label>Name (${ln})<input data-text="name" data-lang="${l}" data-id="${d.id}" value="${esc(name[l] || '')}" ${l === 'ar' ? 'dir="rtl"' : ''} /></label>
        <label>Caption (${ln})<textarea rows="2" data-text="caption" data-lang="${l}" data-id="${d.id}" ${l === 'ar' ? 'dir="rtl"' : ''}>${esc(cap[l] || '')}</textarea></label>
      </div>`).join('')}</div></div>`;
  };

  $('view').innerHTML = `
    <p class="muted">Changes go live in the app right away. A panel or tutorial shows only when it is <b>on</b>. If a language is missing, the app shows English. If nothing is on, the app shows its built-in panels and videos.</p>
    <div class="csec"><h3>Home panels (banners)</h3><p class="muted">Wide images, 1992×772 (2.58:1), WebP or JPG, under 300 KB.</p>
      ${banners.map(bannerCard).join('') || '<div class="card empty">No panels yet.</div>'}
      <button class="btn" id="addBanner">+ Add panel</button></div>
    <div class="csec"><h3>Tutorial videos (Mimo · Tara · Fenn …)</h3><p class="muted">Vertical MP4 (9:16, 720p), max 30 MB. Names and captions are saved when you leave the field.</p>
      ${tutorials.map(tutorialCard).join('') || '<div class="card empty">No tutorials yet.</div>'}
      <button class="btn" id="addTutorial">+ Add tutorial</button></div>`;

  const col = (kind) => (kind === 'banners' ? 'app_banners' : 'app_tutorials');
  const v = $('view');

  v.addEventListener('click', async (e) => {
    const b = e.target.closest('button');
    if (!b) return;
    const { id, lang } = b.dataset;
    if (b.dataset.up) {
      const kind = b.dataset.up;
      const isVid = kind === 'tutorials';
      const file = await pickFile(isVid ? 'video/mp4,video/quicktime,video/webm' : 'image/webp,image/jpeg,image/png');
      if (!file) return;
      if (isVid && file.size > 30 * 1024 * 1024) return toast('Video is over 30 MB. Please compress it first.', true);
      if (!isVid && file.size > 2 * 1024 * 1024) return toast('Image is over 2 MB. Please compress it first.', true);
      if (await run(b, async () => {
        const url = await uploadFile(`app_content/${kind}/${id}/${lang}_${Date.now()}.${extOf(file)}`, file, b);
        await updateDoc(doc(db, col(kind), id), { [`${isVid ? 'videos' : 'images'}.${lang}`]: url, updatedAt: serverTimestamp() });
        await logAction(`upload_${kind}_${isVid ? 'video' : 'image'}`, id, { lang });
      }, 'Uploaded')) route();
    } else if (b.dataset.rm) {
      const kind = b.dataset.rm;
      if (!confirm(`Remove the ${lang.toUpperCase()} file? The app will show English for this language.`)) return;
      if (await run(b, async () => {
        await updateDoc(doc(db, col(kind), id), { [`${kind === 'tutorials' ? 'videos' : 'images'}.${lang}`]: deleteField(), updatedAt: serverTimestamp() });
        await logAction(`remove_${kind}_file`, id, { lang });
      }, 'Removed')) route();
    } else if (b.dataset.toggle) {
      const on = b.dataset.v === '1';
      if (await run(b, async () => {
        await updateDoc(doc(db, col(b.dataset.toggle), id), { isActive: on, updatedAt: serverTimestamp() });
        await logAction(`toggle_${b.dataset.toggle}`, id, { active: on });
      }, on ? 'Live in the app' : 'Turned off')) route();
    } else if (b.dataset.del) {
      if (!confirm('Delete this item? This cannot be undone.')) return;
      if (await run(b, async () => {
        await deleteDoc(doc(db, col(b.dataset.del), id));
        await logAction(`delete_${b.dataset.del}`, id);
      }, 'Deleted')) route();
    } else if (b.dataset.avatar) {
      const file = await pickFile('image/webp,image/jpeg,image/png');
      if (!file) return;
      if (await run(b, async () => {
        const url = await uploadFile(`app_content/tutorials/${b.dataset.avatar}/cover_${Date.now()}.${extOf(file)}`, file, b);
        await updateDoc(doc(db, 'app_tutorials', b.dataset.avatar), { avatarUrl: url, updatedAt: serverTimestamp() });
      }, 'Cover updated')) route();
    }
  });

  v.addEventListener('change', (e) => {
    const t = e.target;
    if (t.dataset.field) {
      const val = t.dataset.field === 'order' ? Number(t.value) || 0 : t.value;
      run(null, () => updateDoc(doc(db, col(t.dataset.kind), t.dataset.id), { [t.dataset.field]: val, updatedAt: serverTimestamp() }), 'Saved');
    } else if (t.dataset.text) {
      run(null, () => updateDoc(doc(db, 'app_tutorials', t.dataset.id), { [`${t.dataset.text}.${t.dataset.lang}`]: t.value.trim(), updatedAt: serverTimestamp() }), 'Saved');
    }
  });

  $('addBanner').onclick = (e) => run(e.target, async () => {
    const r = await addDoc(collection(db, 'app_banners'), { images: {}, category: '', isActive: false, order: banners.length + 1, createdAt: serverTimestamp() });
    await logAction('add_banner', r.id);
  }, 'Panel added (off). Upload images, then turn it on.').then((ok) => ok && route());
  $('addTutorial').onclick = (e) => run(e.target, async () => {
    const r = await addDoc(collection(db, 'app_tutorials'), { name: {}, caption: {}, videos: {}, avatarUrl: '', category: 'share', isActive: false, order: tutorials.length + 1, createdAt: serverTimestamp() });
    await logAction('add_tutorial', r.id);
  }, 'Tutorial added (off). Upload videos, then turn it on.').then((ok) => ok && route());

  $('seedBtn').onclick = (e) => {
    if (!confirm('Upload the panels and Mimo / Tara / Fenn videos that are built into the app (4 panels and 3 tutorials, all 4 languages) so you can edit them here? They are added as ON, so the app keeps looking the same.')) return;
    run(e.target, () => seedContent(e.target, banners.length, tutorials.length), 'Built-in content imported').then((ok) => ok && route());
  };
}

/** One-time import of the bundled app assets (served from /seed on this site). */
async function seedContent(btn, bOffset, tOffset) {
  const already = (await getDocs(query(collection(db, 'app_tutorials'), where('seeded', '==', true), limit(1)))).size;
  if (already && !confirm('Built-in content was already imported once. Import it again (creates duplicates)?')) throw new Error('Not imported');
  // Old single-image placeholder banners (no per-language images) are turned off.
  for (const d of (await getDocs(collection(db, 'app_banners'))).docs) {
    if (!d.data().images && d.data().isActive) await updateDoc(d.ref, { isActive: false, updatedAt: serverTimestamp() });
  }
  const fetchFile = async (name, type) => {
    const r = await fetch(`seed/${name}`);
    if (!r.ok) throw new Error(`Missing seed file ${name}`);
    return new File([await r.blob()], name, { type });
  };
  const panels = [['01-share', 'share'], ['02-taste', 'taste'], ['03-discover', 'discover'], ['05-sellers', '']];
  for (const [i, [key, category]] of panels.entries()) {
    btn.textContent = `Panel ${i + 1}/4…`;
    const r = doc(collection(db, 'app_banners'));
    const images = {};
    for (const [l] of LANGS) {
      images[l] = await uploadFile(`app_content/banners/${r.id}/${l}.webp`, await fetchFile(`odlua-panel-${key}-${l}.webp`, 'image/webp'));
    }
    await setDoc(r, { images, category, isActive: true, seeded: true, order: bOffset + i + 1, createdAt: serverTimestamp() });
  }
  const tuts = [
    ['Share', 'Mimo', 'share', {"en":"Share freshly cooked & surplus food with your neighbourhood for free.","de":"Teile frisch Gekochtes & übriges Essen kostenlos mit deiner Nachbarschaft.","fr":"Partage gratuitement tes plats faits maison et tes surplus avec tes voisins.","ar":"شارك الطعام الطازج أو الفائض مع جيرانك مجاناً."}],
    ['Taste', 'Tara', 'taste', {"en":"Cultural restaurants, home chefs & bakeries – coming soon near you.","de":"Kulturelle Restaurants, Home Chefs & Bäckereien – bald in deiner Nähe.","fr":"Restaurants culturels, chefs maison et boulangeries – bientôt près de chez toi.","ar":"مطاعم ثقافية وطهاة منزليون ومخابز – قريباً في منطقتك."}],
    ['Discover', 'Fenn', 'discover', {"en":"Local farms, makers & specialty shops – coming soon near you.","de":"Höfe, Erzeuger & Spezialitätenläden – bald in deiner Umgebung.","fr":"Fermes locales, producteurs et boutiques – bientôt près de chez toi.","ar":"مزارع ومنتجون ومتاجر محلية – قريباً في منطقتك."}],
  ];
  const pillar = { share: {"en":"Share","de":"Share","fr":"Share","ar":"مشاركة"}, taste: {"en":"Taste","de":"Taste","fr":"Taste","ar":"تذوّق"}, discover: {"en":"Discover","de":"Discover","fr":"Discover","ar":"اكتشف"} };
  for (const [i, [key, who, category, caption]] of tuts.entries()) {
    btn.textContent = `Tutorial ${i + 1}/3…`;
    const r = doc(collection(db, 'app_tutorials'));
    const videos = {};
    for (const [l] of LANGS) {
      videos[l] = await uploadFile(`app_content/tutorials/${r.id}/${l}.mp4`, await fetchFile(`odlua-Story-${key}-${who}-${l.toUpperCase()}.mp4`, 'video/mp4'));
    }
    const avatarUrl = await uploadFile(`app_content/tutorials/${r.id}/cover.jpg`, await fetchFile(`hub_${category}_photo.jpg`, 'image/jpeg'));
    const name = Object.fromEntries(LANGS.map(([l]) => [l, `${who} · ${pillar[category][l]}`]));
    await setDoc(r, { name, caption, videos, avatarUrl, category, isActive: true, seeded: true, order: tOffset + i + 1, createdAt: serverTimestamp() });
  }
  btn.textContent = 'Import built-in content';
  await logAction('seed_home_content', 'app_banners+app_tutorials');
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
