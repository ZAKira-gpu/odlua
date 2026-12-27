/**
 * Comprehensive localized push notifications (en / de / fr / ar) for:
 *  - New reviews & thank-you hearts (to seller)
 *  - Business application submitted (confirmation to applicant + alert to admins)
 *  - Direct seller approval / revocation on users/{uid} (fallback when not via business_applications)
 *  - Seller QR code ready (to seller)
 *  - Custom dish requests (to seller)
 *  - End-of-Day Box & new dish published (to followers)
 *  - Reports submitted (to admins)
 */
"use strict";

const admin = require("firebase-admin");
const { logger } = require("firebase-functions");
const { onDocumentCreated, onDocumentUpdated, onDocumentWritten } = require("firebase-functions/v2/firestore");

const db = () => admin.firestore();

function pickLang(u) {
  const l = String((u && (u.language || u.languageCode)) || "en").slice(0, 2).toLowerCase();
  return ["en", "de", "fr", "ar"].includes(l) ? l : "en";
}

function tokensFor(u) {
  if (!u) return [];
  return [...new Set([
    u.fcmToken,
    ...(Array.isArray(u.fcmTokens) ? u.fcmTokens : []),
  ].filter((t) => typeof t === "string" && t.length > 0))];
}

function fill(tpl, vars) {
  return String(tpl || "").replace(/\{(\w+)\}/g, (_, k) => (vars[k] != null ? String(vars[k]) : ""));
}

async function sendPushToUser(uid, {
  title,
  body,
  data = {},
  tag = "odlua_general",
  channelId = "odlua_channel",
  androidSound = "default",
  iosSound = "default",
  settingKey = null,
}) {
  if (!uid) return 0;
  const userRef = db().doc(`users/${uid}`);
  const snap = await userRef.get();
  if (!snap.exists) return 0;
  const u = snap.data() || {};
  if (settingKey && u.notificationSettings && u.notificationSettings[settingKey] === false) {
    return 0;
  }
  const tokens = tokensFor(u);
  if (!tokens.length) return 0;

  const stringData = { click_action: "FLUTTER_NOTIFICATION_CLICK" };
  for (const [k, v] of Object.entries(data)) {
    stringData[k] = v == null ? "" : String(v);
  }
  stringData.title = title;
  stringData.body = body;

  try {
    const res = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: stringData,
      android: {
        priority: "high",
        notification: {
          channelId,
          sound: androidSound,
          clickAction: "FLUTTER_NOTIFICATION_CLICK",
          icon: "ic_notification",
          color: "#173B2F",
          tag,
        },
      },
      apns: {
        headers: { "apns-priority": "10", "apns-push-type": "alert" },
        payload: {
          aps: {
            "alert": { title, body },
            "sound": iosSound,
            "badge": 1,
            "mutable-content": 1,
            "thread-id": tag,
          },
        },
      },
    });
    const dead = [];
    res.responses.forEach((r, i) => {
      const code = r.error && r.error.code;
      if (code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token") {
        dead.push(tokens[i]);
      }
    });
    if (dead.length) {
      const cleanup = { fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) };
      if (dead.includes(u.fcmToken)) cleanup.fcmToken = admin.firestore.FieldValue.delete();
      await userRef.update(cleanup);
    }
    logger.info(`Push "${data.type || tag}" to ${uid}: ${res.successCount}/${tokens.length}`);
    return res.successCount;
  } catch (e) {
    logger.warn(`Push "${data.type || tag}" to ${uid} failed: ${e.message}`);
    return 0;
  }
}

async function sendPushToAdmins({ title, body, data = {}, tag = "admin_alert" }) {
  try {
    const snap = await db().collection("admins").limit(25).get();
    if (snap.empty) return;
    await Promise.all(
        snap.docs.map((d) => sendPushToUser(d.id, { title, body, data, tag })),
    );
  } catch (e) {
    logger.warn(`Admin push failed: ${e.message}`);
  }
}

async function notifyFollowers(sellerId, buildText, data, tagPrefix) {
  const sellerSnap = await db().doc(`users/${sellerId}`).get();
  if (!sellerSnap.exists) return;
  const seller = sellerSnap.data() || {};
  const name = seller.businessName || seller.chefName || seller.name || "Odlua";
  const follows = await db().collection("follows").where("sellerId", "==", sellerId).limit(500).get();
  if (follows.empty) return;
  let sent = 0;
  for (const f of follows.docs) {
    const followerId = f.data().followerId;
    if (!followerId || followerId === sellerId) continue;
    const fSnap = await db().doc(`users/${followerId}`).get();
    if (!fSnap.exists) continue;
    const lang = pickLang(fSnap.data());
    const [title, body] = buildText(lang, name);
    sent += await sendPushToUser(followerId, {
      title,
      body,
      data: { ...data, sellerId },
      tag: `${tagPrefix}_${sellerId}`,
    });
  }
  logger.info(`Follower push (${tagPrefix}) for ${sellerId}: ${sent} sent`);
}

// ── 1. New Review / Thank-you Heart ──────────────────────────────────
const REVIEW_TEXT = {
  star: {
    en: ["⭐ New {rating}-star review!", "{comment}"],
    de: ["⭐ Neue {rating}-Sterne-Bewertung!", "{comment}"],
    fr: ["⭐ Nouvel avis {rating} étoiles !", "{comment}"],
    ar: ["⭐ تقييم جديد ({rating} نجوم)!", "{comment}"],
  },
  starNoComment: {
    en: ["⭐ New {rating}-star review!", "A customer rated your business. Tap to view."],
    de: ["⭐ Neue {rating}-Sterne-Bewertung!", "Ein Kunde hat dich bewertet. Tippe zum Ansehen."],
    fr: ["⭐ Nouvel avis {rating} étoiles !", "Un client vous a noté. Touchez pour voir."],
    ar: ["⭐ تقييم جديد ({rating} نجوم)!", "قام زبون بتقييم نشاطك. اضغط للعرض."],
  },
  thanks: {
    en: ["❤️ You received a thank-you!", "{name} thanked you for your meal."],
    de: ["❤️ Du hast ein Danke erhalten!", "{name} hat sich für dein Essen bedankt."],
    fr: ["❤️ Vous avez reçu un merci !", "{name} vous a remercié pour votre plat."],
    ar: ["❤️ تلقّيت شكرًا!", "{name} شكرك على وجبتك."],
  },
};

exports.onReviewPush = onDocumentCreated("reviews/{reviewId}", async (event) => {
  const r = (event.data && event.data.data()) || {};
  const sellerId = String(r.chefId || r.chefID || r.cookId || "");
  const reviewerId = String(r.userID || r.customerId || r.senderId || "");
  if (!sellerId || sellerId === reviewerId) return;

  const sellerSnap = await db().doc(`users/${sellerId}`).get();
  if (!sellerSnap.exists) return;
  const lang = pickLang(sellerSnap.data());

  const rating = Number(r.rating || 0);
  const comment = String(r.comment || "").trim().slice(0, 140);
  const isThanks = rating <= 0 || r.type === "thanks" || r.type === "heart";

  let title;
  let body;
  let type;
  if (isThanks) {
    type = "review_thanks";
    const name = String(r.reviewerName || r.customerName || "Someone");
    const t = REVIEW_TEXT.thanks[lang];
    title = t[0];
    body = fill(t[1], { name });
  } else {
    type = "new_review";
    const t = comment ? REVIEW_TEXT.star[lang] : REVIEW_TEXT.starNoComment[lang];
    title = fill(t[0], { rating: Math.round(rating) });
    body = fill(t[1], { comment });
  }

  await sendPushToUser(sellerId, {
    title,
    body,
    data: { type, sellerId, reviewId: event.params.reviewId, rating },
    tag: `review_${event.params.reviewId}`,
  });
});

// ── 2. Business application submitted ────────────────────────────────
const APP_SUBMITTED_TEXT = {
  en: ["Application received 🎉", "We're reviewing {biz}. We'll reply within 48 hours."],
  de: ["Antrag erhalten 🎉", "Wir prüfen {biz}. Du hörst innerhalb von 48 Stunden von uns."],
  fr: ["Demande reçue 🎉", "Nous vérifions {biz}. Réponse sous 48 heures."],
  ar: ["تم استلام طلبك 🎉", "نراجع {biz} وسنرد عليك خلال 48 ساعة."],
};

exports.onBusinessApplicationCreated = onDocumentCreated(
    "business_applications/{uid}",
    async (event) => {
      const a = (event.data && event.data.data()) || {};
      const uid = event.params.uid;
      const biz = String(a.businessName || "your business").trim();

      // Only confirm when actually submitted (not empty drafts).
      if (a.status === "under_review" || a.status === "pending") {
        const uSnap = await db().doc(`users/${uid}`).get();
        const lang = pickLang(uSnap.data());
        const t = APP_SUBMITTED_TEXT[lang];
        await sendPushToUser(uid, {
          title: t[0],
          body: fill(t[1], { biz }),
          data: { type: "business_application", status: a.status },
          tag: `app_${uid}`,
        });
        await sendPushToAdmins({
          title: "New business application",
          body: `${biz} is waiting for review.`,
          data: { type: "admin_application", uid },
          tag: `admin_app_${uid}`,
        });
      }
    },
);

// Also notify admins if a draft application transitions to under_review.
exports.onBusinessApplicationSubmitted = onDocumentUpdated(
    "business_applications/{uid}",
    async (event) => {
      const before = (event.data && event.data.before.data()) || {};
      const after = (event.data && event.data.after.data()) || {};
      if (before.status === after.status) return;
      if (after.status !== "under_review" && after.status !== "pending") return;

      const uid = event.params.uid;
      const biz = String(after.businessName || "A business").trim();
      const uSnap = await db().doc(`users/${uid}`).get();
      const lang = pickLang(uSnap.data());
      const t = APP_SUBMITTED_TEXT[lang];
      await sendPushToUser(uid, {
        title: t[0],
        body: fill(t[1], { biz }),
        data: { type: "business_application", status: after.status },
        tag: `app_${uid}`,
      });
      await sendPushToAdmins({
        title: "New business application",
        body: `${biz} is waiting for review.`,
        data: { type: "admin_application", uid },
        tag: `admin_app_${uid}`,
      });
    },
);

// ── 3. Direct approval / revocation on users/{uid} ───────────────────
const APPROVAL_TEXT = {
  approved: {
    en: ["You're approved 🎉", "Your business is live on Odlua. Open the app to get started."],
    de: ["Du bist freigeschaltet 🎉", "Dein Geschäft ist jetzt auf Odlua. Öffne die App, um loszulegen."],
    fr: ["Vous êtes approuvé 🎉", "Votre commerce est sur Odlua. Ouvrez l'app pour commencer."],
    ar: ["تمت الموافقة 🎉", "نشاطك متاح الآن على Odlua. افتح التطبيق للبدء."],
  },
  revoked: {
    en: ["Business status updated", "Your seller account was paused. Open the app for details."],
    de: ["Geschäftsstatus aktualisiert", "Dein Verkäuferkonto wurde pausiert. Öffne die App für Details."],
    fr: ["Statut mis à jour", "Votre compte vendeur a été suspendu. Ouvrez l'app pour les détails."],
    ar: ["تم تحديث حالة النشاط", "تم إيقاف حساب البائع مؤقتًا. افتح التطبيق للتفاصيل."],
  },
};

exports.onSellerApprovalDirectChange = onDocumentUpdated("users/{uid}", async (event) => {
  const before = (event.data && event.data.before.data()) || {};
  const after = (event.data && event.data.after.data()) || {};
  const was = before.businessApproved === true;
  const now = after.businessApproved === true;
  if (was === now) return;
  // When triggered via onBusinessApplicationDecision, businessApplicationSynced flips in the same write.
  if (now && before.businessApplicationSynced !== true && after.businessApplicationSynced === true) return;
  if (!now && before.businessApplicationSynced === true && after.businessApplicationSynced === false) return;

  const lang = pickLang(after);
  const t = APPROVAL_TEXT[now ? "approved" : "revoked"][lang];
  await sendPushToUser(event.params.uid, {
    title: t[0],
    body: t[1],
    data: { type: "business_application", status: now ? "approved" : "rejected" },
    tag: "business_application",
  });
});

// ── 4. Seller QR code ready ──────────────────────────────────────────
const QR_READY_TEXT = {
  en: ["Your QR code is ready! 📲", "Download your post, story, table card and poster in the app."],
  de: ["Dein QR-Code ist fertig! 📲", "Lade Post, Story, Tischkarte und Poster in der App herunter."],
  fr: ["Votre code QR est prêt ! 📲", "Téléchargez post, story, chevalet et affiche dans l'app."],
  ar: ["رمز QR الخاص بك جاهز! 📲", "حمّل المنشور والقصة وبطاقة الطاولة والملصق من التطبيق."],
};

exports.onSellerQrReady = onDocumentUpdated("users/{uid}", async (event) => {
  const before = (event.data && event.data.before.data()) || {};
  const after = (event.data && event.data.after.data()) || {};
  const prevStatus = before.qr && before.qr.status;
  const nextStatus = after.qr && after.qr.status;
  if (nextStatus !== "ready" || prevStatus === "ready") return;

  const lang = pickLang(after);
  const t = QR_READY_TEXT[lang];
  await sendPushToUser(event.params.uid, {
    title: t[0],
    body: t[1],
    data: { type: "qr_ready" },
    tag: "qr_ready",
  });
});

// ── 5. Custom dish request (to seller) ───────────────────────────────
const CUSTOM_REQ_TEXT = {
  en: ["🍽️ New custom dish request", "{name} requested: {dish}"],
  de: ["🍽️ Neue Wunschanfrage", "{name} wünscht sich: {dish}"],
  fr: ["🍽️ Nouvelle demande de plat", "{name} demande : {dish}"],
  ar: ["🍽️ طلب طبق خاص جديد", "{name} طلب: {dish}"],
};

exports.onCustomDishRequestCreated = onDocumentCreated(
    "customDishRequests/{id}",
    async (event) => {
      const d = (event.data && event.data.data()) || {};
      const sellerId = String(d.chefId || d.chefID || "");
      if (!sellerId) return;
      const sellerSnap = await db().doc(`users/${sellerId}`).get();
      if (!sellerSnap.exists) return;
      const lang = pickLang(sellerSnap.data());
      const t = CUSTOM_REQ_TEXT[lang];
      const name = String(d.customerName || d.userName || "A customer");
      const dish = String(d.dishName || d.title || d.description || "a custom dish").slice(0, 100);
      await sendPushToUser(sellerId, {
        title: t[0],
        body: fill(t[1], { name, dish }),
        data: { type: "custom_dish_request", requestId: event.params.id, sellerId },
        tag: `custom_${event.params.id}`,
        channelId: "odlua_orders_channel",
        androidSound: "order_alert",
        iosSound: "order_alert.wav",
      });
    },
);

// ── 6. End-of-Day Box or new dish published (to followers) ───────────
const EOD_TEXT = {
  en: ["🥡 End-of-Day Box at {name}", "{discount} — grab yours before it's gone!"],
  de: ["🥡 End-of-Day-Box bei {name}", "{discount} — schnell sichern!"],
  fr: ["🥡 Panier de fin de journée chez {name}", "{discount} — vite, avant qu'il n'y en ait plus !"],
  ar: ["🥡 صندوق نهاية اليوم لدى {name}", "{discount} — احصل عليه قبل نفاده!"],
};

const NEW_DISH_TEXT = {
  en: ["🍲 New from {name}", "{dish}"],
  de: ["🍲 Neu bei {name}", "{dish}"],
  fr: ["🍲 Nouveau chez {name}", "{dish}"],
  ar: ["🍲 جديد لدى {name}", "{dish}"],
};

exports.onDishPublished = onDocumentWritten("dishes/{dishId}", async (event) => {
  if (!event.data || !event.data.after.exists) return;
  const before = event.data.before.exists ? (event.data.before.data() || {}) : null;
  const after = event.data.after.data() || {};
  const sellerId = String(after.chefID || after.chefId || "");
  if (!sellerId) return;

  const isVisible = after.isAvailable !== false && after.isHidden !== true;
  if (!isVisible) return;

  // End-of-Day Box: notify when switched from hidden/off → live.
  if (after.isEndOfDayBox === true) {
    const wasVisible = before && before.isAvailable !== false && before.isHidden !== true;
    if (wasVisible) return;
    const price = Number(after.price || 0);
    const pct = Number(after.discountPercent || 0);
    await notifyFollowers(
        sellerId,
        (lang, name) => {
          const freeWord = { en: "Free!", de: "Gratis!", fr: "Gratuit !", ar: "مجاني!" }[lang];
          const discount = price <= 0 ? freeWord : `-${pct}%`;
          const t = EOD_TEXT[lang];
          return [fill(t[0], { name }), fill(t[1], { discount })];
        },
        { type: "end_of_day_box", dishId: event.params.dishId },
        "eod",
    );
    return;
  }

  // Regular new dish / share: notify only on creation.
  if (before) return;
  const dishName = String(after.name || after.title || "").trim();
  if (!dishName) return;
  await notifyFollowers(
      sellerId,
      (lang, name) => {
        const t = NEW_DISH_TEXT[lang];
        return [fill(t[0], { name }), fill(t[1], { dish: dishName })];
      },
      { type: "new_dish", dishId: event.params.dishId },
      "dish",
  );
});

// ── 7. Reports submitted (to admins) ─────────────────────────────────
exports.onReportCreated = onDocumentCreated("reports/{id}", async (event) => {
  const r = (event.data && event.data.data()) || {};
  await sendPushToAdmins({
    title: "🚩 New report",
    body: String(r.reason || r.type || "A report needs review.").slice(0, 140),
    data: { type: "admin_report", reportId: event.params.id },
    tag: `report_${event.params.id}`,
  });
});

exports.onUserReportCreated = onDocumentCreated("user_reports/{id}", async (event) => {
  const r = (event.data && event.data.data()) || {};
  await sendPushToAdmins({
    title: "🚩 New user report",
    body: String(r.reason || r.type || "A user report needs review.").slice(0, 140),
    data: { type: "admin_report", reportId: event.params.id },
    tag: `ureport_${event.params.id}`,
  });
});
