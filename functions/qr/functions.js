/**
 * Seller QR codes (DEV-NOTES-QR.md).
 *
 * Data:
 *   qr_slugs/{slug}        {uid, createdAt}            public read, server write
 *   users/{uid}.qrSlug     fixed slug, never changes
 *   users/{uid}.qrLang     seller choice de|en|fr|ar   (owner writes)
 *   users/{uid}.qrDistrict optional district           (owner writes)
 *   users/{uid}.qr         {status, name, district, lang, category, v, files, updatedAt}
 *   qr_jobs/{uid}          render request (server only)
 *   qr_stats/{uid}         {visits: {p,s,t,w,total}, orders: {p,s,t,w,total}}
 *   qr_stats/{uid}/days/{yyyy-mm-dd} same counters per day
 */
"use strict";

const crypto = require("crypto");
const admin = require("firebase-admin");
const functions = require("firebase-functions");
const { logger } = require("firebase-functions");
const { onRequest, onCall } = require("firebase-functions/v2/https");
const { onDocumentWritten, onDocumentCreated } = require("firebase-functions/v2/firestore");
const { slugBase, RESERVED_SLUGS, LANGS, FORMATS } = require("./generate");

// Bump to regenerate every seller's files after a template change.
const QR_VERSION = 1;
const CODES = ["p", "s", "t", "w"];
const PACKAGE = "com.app.odlua";
const PLAY_URL = process.env.PLAY_URL || `https://play.google.com/store/apps/details?id=${PACKAGE}`;
const APPSTORE_URL = process.env.APPSTORE_URL || "https://apps.apple.com/app/id6758343247";

const db = () => admin.firestore();
const inc = (n = 1) => admin.firestore.FieldValue.increment(n);
const now = () => admin.firestore.FieldValue.serverTimestamp();

function isApprovedSeller(u) {
  return !!u && u.businessApproved === true && u.isBlocked !== true;
}

// The values printed on the QR files.
function qrInputs(u) {
  const name = String(u.businessName || u.chefName || u.name || "").trim().slice(0, 60);
  const addr = u.pickupAddress && typeof u.pickupAddress === "object" ? u.pickupAddress : {};
  const district = String(u.qrDistrict != null ? u.qrDistrict : (addr.city || "")).trim().slice(0, 40);
  const own = String(u.language || u.languageCode || "").slice(0, 2);
  const lang = LANGS.includes(u.qrLang) ? u.qrLang : (LANGS.includes(own) ? own : "de");
  const category = u.businessPillar === "discover" ? "discover" : "taste";
  return { name, district, lang, category };
}

function sameInputs(qr, inp) {
  return !!qr && qr.v === QR_VERSION && qr.name === inp.name && qr.district === inp.district &&
    qr.lang === inp.lang && qr.category === inp.category;
}

// Creates the seller's fixed slug once (transaction, unique).
async function ensureSlug(uid, name) {
  const userRef = db().doc(`users/${uid}`);
  return db().runTransaction(async (tx) => {
    const u = (await tx.get(userRef)).data() || {};
    if (u.qrSlug) return u.qrSlug;
    const base = slugBase(name) || "seller";
    const candidates = [];
    if (!RESERVED_SLUGS.has(base) && base !== "seller") candidates.push(base);
    for (let i = 2; i <= 9; i++) candidates.push(`${base}-${i}`);
    candidates.push(`${base}-${crypto.randomBytes(3).toString("hex")}`);
    for (const c of candidates) {
      const ref = db().doc(`qr_slugs/${c}`);
      const snap = await tx.get(ref);
      if (snap.exists && snap.data().uid !== uid) continue;
      tx.set(ref, { uid, createdAt: now() });
      tx.set(userRef, { qrSlug: c }, { merge: true });
      return c;
    }
    throw new Error("No free slug");
  });
}

// Ensures the slug and asks the renderer to (re)build the files.
async function requestRender(uid, u, force) {
  const inp = qrInputs(u);
  if (!inp.name) return null;
  const slug = await ensureSlug(uid, inp.name);
  await db().doc(`users/${uid}`).set({
    qr: { ...(u.qr || {}), ...inp, v: QR_VERSION, status: "pending", files: (u.qr && u.qr.files) || {} },
  }, { merge: true });
  await db().doc(`qr_jobs/${uid}`).set({ ...inp, slug, force: !!force, requestedAt: now() });
  return slug;
}

// Light trigger: runs on every profile update and only queues a render
// when a QR input changed (name, district, language, category).
exports.onSellerQrInputsChanged = onDocumentWritten("users/{uid}", async (event) => {
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!isApprovedSeller(after)) return;
  const inp = qrInputs(after);
  if (!inp.name) return;
  if (after.qrSlug && sameInputs(after.qr, inp)) return;
  await requestRender(event.params.uid, after, false);
  logger.info(`QR render queued for ${event.params.uid}`);
});

async function upload(bucket, path, buf, contentType) {
  const token = crypto.randomUUID();
  await bucket.file(path).save(buf, {
    resumable: false,
    metadata: {
      contentType,
      cacheControl: "public, max-age=300",
      metadata: { firebaseStorageDownloadTokens: token },
    },
  });
  return `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodeURIComponent(path)}?alt=media&token=${token}`;
}

// Heavy renderer: headless Chrome draws the template, every QR is decoded
// before the files are saved.
exports.renderSellerQrJob = onDocumentWritten({
  document: "qr_jobs/{uid}",
  memory: "2GiB",
  timeoutSeconds: 300,
  concurrency: 1,
  maxInstances: 5,
}, async (event) => {
  if (!event.data.after.exists) return;
  const uid = event.params.uid;
  const userRef = db().doc(`users/${uid}`);
  const u = (await userRef.get()).data();
  if (!isApprovedSeller(u) || !u.qrSlug) return;
  const inp = qrInputs(u);
  if (u.qr && u.qr.status === "ready" && sameInputs(u.qr, inp) && !(event.data.after.data() || {}).force) return;

  try {
    const chromium = require("@sparticuz/chromium");
    const puppeteer = require("puppeteer-core");
    const { renderSellerQr } = require("./generate");
    const files = await renderSellerQr({ ...inp, slug: u.qrSlug }, {
      executablePath: await chromium.executablePath(),
      args: await puppeteer.defaultArgs({ args: chromium.args, headless: "shell" }),
      headless: "shell",
    });
    const bucket = admin.storage().bucket();
    const urls = {};
    for (const [key, buf] of Object.entries(files)) {
      const pdf = !!FORMATS[key] && FORMATS[key].kind === "pdf";
      const path = `seller_qr/${uid}/${inp.lang}/${key}.${pdf ? "pdf" : "png"}`;
      urls[key] = await upload(bucket, path, buf, pdf ? "application/pdf" : "image/png");
    }
    await userRef.set({
      qr: { ...inp, v: QR_VERSION, status: "ready", files: urls, slug: u.qrSlug, updatedAt: now() },
    }, { merge: true });
    logger.info(`QR files ready for ${uid} (${u.qrSlug}, ${inp.lang})`);
  } catch (e) {
    logger.error(`QR render failed for ${uid}: ${e.message}`);
    await userRef.set({
      qr: { ...inp, v: QR_VERSION, status: "error", error: String(e.message).slice(0, 200), updatedAt: now() },
    }, { merge: true });
  }
});

// Seller opens "My QR code": creates the slug/files for sellers approved
// before this feature, or retries after an error.
exports.requestMyQr = onCall({ invoker: "public" }, async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  const u = (await db().doc(`users/${uid}`).get()).data();
  if (!isApprovedSeller(u)) throw new functions.https.HttpsError("permission-denied", "Approved sellers only.");
  const status = u.qr && u.qr.status;
  if (u.qrSlug && sameInputs(u.qr, qrInputs(u)) && (status === "ready" || status === "pending") &&
      !(request.data && request.data.retry)) {
    return { slug: u.qrSlug, status };
  }
  const slug = await requestRender(uid, u, true);
  return { slug, status: "pending" };
});

// Admin: create slugs + files for all approved sellers that have none.
exports.adminBackfillSellerQr = onCall({ timeoutSeconds: 300, invoker: "public" }, async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid || !(await db().doc(`admins/${uid}`).get()).exists) {
    throw new functions.https.HttpsError("permission-denied", "Admins only.");
  }
  const snap = await db().collection("users").where("businessApproved", "==", true).get();
  let queued = 0;
  for (const d of snap.docs) {
    const u = d.data();
    if (!isApprovedSeller(u) || (u.qrSlug && u.qr && u.qr.status === "ready")) continue;
    if (await requestRender(d.id, u, true)) queued++;
  }
  return { queued, sellers: snap.size };
});

async function countVisit(uid, s) {
  const code = CODES.includes(s) ? s : "x";
  const day = new Date().toISOString().slice(0, 10);
  const data = { visits: { [code]: inc(), total: inc() }, updatedAt: now() };
  await Promise.all([
    db().doc(`qr_stats/${uid}`).set(data, { merge: true }),
    db().doc(`qr_stats/${uid}/days/${day}`).set({ ...data, day }, { merge: true }),
  ]);
}

async function lookupSlug(slug) {
  if (!/^[a-z0-9-]{2,40}$/.test(slug)) return null;
  const snap = await db().doc(`qr_slugs/${slug}`).get();
  return snap.exists ? snap.data().uid : null;
}

// App opened by an App Link / Universal Link (the website is not hit then).
exports.recordQrVisit = onCall({ invoker: "public" }, async (request) => {
  const slug = String((request.data && request.data.slug) || "").toLowerCase();
  const s = String((request.data && request.data.s) || "");
  const uid = await lookupSlug(slug);
  if (!uid) throw new functions.https.HttpsError("not-found", "Unknown code.");
  if (request.data && request.data.count !== false) await countVisit(uid, s);
  return { sellerId: uid };
});

// Order placed after a QR visit (the app adds qrRef {sellerId, s}).
exports.onOrderQrAttribution = onDocumentCreated("orders/{id}", async (event) => {
  const o = (event.data && event.data.data()) || {};
  const ref = o.qrRef;
  if (!ref || !o.chefId || ref.sellerId !== o.chefId) return;
  const code = CODES.includes(ref.s) ? ref.s : "x";
  const day = new Date().toISOString().slice(0, 10);
  const data = { orders: { [code]: inc(), total: inc() }, updatedAt: now() };
  await Promise.all([
    db().doc(`qr_stats/${o.chefId}`).set(data, { merge: true }),
    db().doc(`qr_stats/${o.chefId}/days/${day}`).set({ ...data, day }, { merge: true }),
  ]);
});

// ── go.odlua.com/<slug>?s=p|s|t|w ─────────────────────────────────────
const esc = (s) => String(s || "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;" })[c]);
const BOT = /bot|crawl|spider|slurp|facebookexternalhit|whatsapp|telegram|preview|curl|wget|python|headless/i;

const PAGE_TEXT = {
  en: ["Open in the odlua app", "Get the app to see this page and order.", "This code is not active."],
  de: ["In der odlua App öffnen", "Lade die App, um diese Seite zu sehen und zu bestellen.", "Dieser Code ist nicht aktiv."],
  fr: ["Ouvrir dans l'app odlua", "Téléchargez l'app pour voir cette page et commander.", "Ce code n'est pas actif."],
  ar: ["افتح في تطبيق odlua", "حمّل التطبيق لرؤية هذه الصفحة والطلب.", "هذا الرمز غير مفعّل."],
};

function page(lang, title, sub, play, ios, ogImage = "") {
  const rtl = lang === "ar";
  const imgTag = ogImage ? `<meta property="og:image" content="${esc(ogImage)}">` : "";
  return `<!doctype html><html lang="${lang}" dir="${rtl ? "rtl" : "ltr"}"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="robots" content="noindex">
<meta property="og:title" content="${esc(title)} · odlua">
<meta property="og:description" content="${esc(sub)}">
${imgTag}
<title>${esc(title)} · odlua</title>
<style>body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#F7F2E2;
font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;color:#173B2F}
main{max-width:420px;padding:32px 24px;text-align:center}img{height:44px}img.hero{width:180px;height:180px;object-fit:cover;border-radius:24px;margin:0 auto 12px;display:block}h1{font-size:24px;margin:24px 0 8px}
p{opacity:.8;margin:0 0 28px}a{display:block;margin:12px 0;padding:14px 20px;border-radius:999px;background:#173B2F;
color:#F7F2E2;text-decoration:none;font-weight:600;min-height:20px}a.alt{background:transparent;color:#173B2F;border:2px solid #173B2F}</style>
</head><body><main><img src="/logo-wordmark.svg" alt="odlua">${ogImage ? `<img class="hero" src="${esc(ogImage)}" alt="${esc(title)}">` : ""}<h1>${esc(title)}</h1><p>${esc(sub)}</p>
<a href="${esc(play)}">Google Play</a><a class="alt" href="${esc(ios)}">App Store</a></main></body></html>`;
}

exports.goLink = onRequest({ maxInstances: 10, invoker: "public" }, async (req, res) => {
  res.set("Cache-Control", "no-store");
  const rawPath = String(req.path || "/").replace(/^\/+|\/+$/g, "");
  const isDishLink = /^d\/[A-Za-z0-9_-]{6,64}$/.test(rawPath);
  const isUidFallback = /^u\/[A-Za-z0-9_-]{6,64}$/.test(rawPath);
  const slug = (isUidFallback || isDishLink) ? "" : rawPath.toLowerCase();
  const s = String(req.query.s || "");
  const ua = String(req.get("user-agent") || "");
  const al = String(req.get("accept-language") || "").slice(0, 2).toLowerCase();
  const lang = PAGE_TEXT[al] ? al : "en";
  const t = PAGE_TEXT[lang];

  if (isDishLink) {
    const dishId = rawPath.slice(2);
    const referrer = `utm_source=odlua_qr&utm_medium=share&utm_campaign=d&utm_content=d_${dishId}`;
    const play = `${PLAY_URL}${PLAY_URL.includes("?") ? "&" : "?"}referrer=${encodeURIComponent(referrer)}`;
    if (/android/i.test(ua)) return res.redirect(302, play);
    if (/iphone|ipad|ipod/i.test(ua)) return res.redirect(302, APPSTORE_URL);
    let dishTitle = "";
    let dishDesc = t[1];
    let dishImg = "";
    try {
      const ds = await db().doc(`dishes/${dishId}`).get();
      if (ds.exists) {
        const d = ds.data() || {};
        dishTitle = String(d.name || d.title || "").trim();
        const chef = String(d.chefName || "").trim();
        if (chef) dishDesc = `${chef} · odlua`;
        const urls = Array.isArray(d.imageURLs) ? d.imageURLs : (Array.isArray(d.images) ? d.images : []);
        const first = urls.find((u) => typeof u === "string" && u.startsWith("http")) || d.imageUrl || d.image || "";
        if (typeof first === "string" && first.startsWith("http")) dishImg = first;
      }
    } catch (_) {
      dishTitle = "";
    }
    res.status(200).send(page(lang, dishTitle || t[0], dishDesc, play, APPSTORE_URL, dishImg));
    return;
  }

  let uid = isUidFallback ? rawPath.slice(2) : null;
  if (!uid) {
    try {
      uid = await lookupSlug(slug);
    } catch (e) {
      logger.warn(`goLink lookup failed: ${e.message}`);
    }
  }
  const code = CODES.includes(s) ? s : "x";
  const content = isUidFallback ? `u_${uid}` : slug;
  const referrer = `utm_source=odlua_qr&utm_medium=qr&utm_campaign=${code}&utm_content=${content}`;
  const play = `${PLAY_URL}${PLAY_URL.includes("?") ? "&" : "?"}referrer=${encodeURIComponent(referrer)}`;

  if (!uid) {
    res.status(slug ? 404 : 200).send(page(lang, slug ? t[2] : t[0], t[1], PLAY_URL, APPSTORE_URL));
    return;
  }
  if (!isUidFallback && req.method === "GET" && !BOT.test(ua)) {
    try {
      await countVisit(uid, s);
    } catch (e) {
      logger.warn(`goLink count failed: ${e.message}`);
    }
  }
  if (/android/i.test(ua)) return res.redirect(302, play);
  if (/iphone|ipad|ipod/i.test(ua)) return res.redirect(302, APPSTORE_URL);
  let name = "";
  try {
    const u = (await db().doc(`users/${uid}`).get()).data() || {};
    name = u.businessName || u.chefName || u.name || "";
  } catch (_) {
    name = "";
  }
  res.status(200).send(page(lang, name || t[0], t[1], play, APPSTORE_URL));
});
