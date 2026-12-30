/**
 * Admin callable to create user accounts (customer or approved seller)
 * directly in Firebase Auth + Firestore without the user signing up.
 */
"use strict";

const crypto = require("crypto");
const admin = require("firebase-admin");
const functions = require("firebase-functions");
const { logger } = require("firebase-functions");
const { onCall } = require("firebase-functions/v2/https");

const TASTE_TYPES = new Set(["cultural_restaurant", "bakery"]);
const DISCOVER_TYPES = new Set(["farm", "beekeeper", "producer", "shop"]);
const LANGS = new Set(["de", "en", "fr", "ar"]);

exports.adminCreateUser = onCall({ invoker: "public" }, async (request) => {
  const callerUid = request.auth && request.auth.uid;
  if (!callerUid) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  }
  const db = admin.firestore();
  const adminDoc = await db.collection("admins").doc(callerUid).get();
  if (!adminDoc.exists) {
    throw new functions.https.HttpsError("permission-denied", "Admins only.");
  }

  const d = request.data || {};
  const email = String(d.email || "").trim().toLowerCase();
  const name = String(d.name || "").trim();
  const rawPhone = String(d.phone || "").trim();
  const phone = /^\+[1-9]\d{6,14}$/.test(rawPhone) ? rawPhone : "";
  const rawPass = String(d.password || "");
  const autoPass = rawPass.length === 0;
  const password = autoPass ? crypto.randomBytes(9).toString("base64url") : rawPass;
  const role = d.role === "seller" ? "seller" : "customer";
  const lang = LANGS.has(String(d.language || "").slice(0, 2).toLowerCase()) ?
    String(d.language).slice(0, 2).toLowerCase() :
    "de";

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    throw new functions.https.HttpsError("invalid-argument", "Enter a valid email address.");
  }
  if (!name) {
    throw new functions.https.HttpsError("invalid-argument", "Name is required.");
  }
  if (password.length < 6) {
    throw new functions.https.HttpsError("invalid-argument", "Password must be at least 6 characters.");
  }
  if (rawPhone && !phone) {
    throw new functions.https.HttpsError("invalid-argument", "Phone must be in international format (e.g. +491701234567).");
  }

  let pillar = "taste";
  let businessType = "cultural_restaurant";
  let businessName = name;
  let city = "";
  if (role === "seller") {
    pillar = d.businessPillar === "discover" ? "discover" : "taste";
    const requestedType = String(d.businessType || "");
    if (pillar === "discover") {
      businessType = DISCOVER_TYPES.has(requestedType) ? requestedType : "shop";
    } else {
      businessType = TASTE_TYPES.has(requestedType) ? requestedType : "cultural_restaurant";
    }
    businessName = String(d.businessName || name).trim();
    city = String(d.city || "").trim();
  }

  const displayName = role === "seller" ? businessName : name;
  let authUser;
  try {
    authUser = await admin.auth().createUser({
      email,
      password,
      displayName,
      emailVerified: true,
      ...(phone ? { phoneNumber: phone } : {}),
    });
  } catch (e) {
    const code = e && e.code;
    if (code === "auth/email-already-exists") {
      throw new functions.https.HttpsError("already-exists", "An account with this email already exists.");
    }
    if (code === "auth/phone-number-already-exists") {
      throw new functions.https.HttpsError("already-exists", "An account with this phone number already exists.");
    }
    if (code === "auth/invalid-phone-number") {
      throw new functions.https.HttpsError("invalid-argument", "Invalid phone number.");
    }
    logger.error("adminCreateUser auth error:", e);
    throw new functions.https.HttpsError("internal", e.message || "Could not create user.");
  }

  const uid = authUser.uid;
  const now = admin.firestore.FieldValue.serverTimestamp();
  const profile = {
    uID: uid,
    name: displayName,
    displayName,
    email,
    phone: phone || rawPhone,
    image: "",
    profileImage: "",
    photoURL: "",
    bio: "",
    userType: role,
    language: lang,
    languageCode: lang,
    isEmailVerified: true,
    isVerified: role === "seller",
    createdByAdmin: true,
    createdByAdminUid: callerUid,
    createdAt: now,
    updatedAt: now,
  };

  if (role === "seller") {
    Object.assign(profile, {
      ownerName: name,
      businessName,
      chefName: businessName,
      businessPillar: pillar,
      businessType,
      businessApproved: true,
      businessApplicationSynced: true,
      businessApprovedAt: now,
      acceptingOrders: false,
      storeStatus: "paused",
      followHours: true,
      offersPickup: true,
      offersDelivery: false,
      acceptedPayments: ["cash"],
      openDays: [],
      openFrom: "10:00",
      openTo: "20:00",
      qrLang: lang,
      ...(city ? { qrDistrict: city, pickupAddress: { city } } : {}),
    });
  }

  try {
    await db.collection("users").doc(uid).set(profile);
    await db.collection("admin_log").add({
      action: "create_user",
      target: uid,
      by: callerUid,
      byEmail: (request.auth.token && request.auth.token.email) || "",
      details: { email, role, ...(role === "seller" ? { businessName, businessPillar: pillar, businessType } : {}) },
      at: now,
    });
  } catch (e) {
    logger.error("adminCreateUser Firestore error, rolling back Auth user:", e);
    await admin.auth().deleteUser(uid).catch(() => {});
    throw new functions.https.HttpsError("internal", "Could not save user profile.");
  }

  logger.info(`Admin ${callerUid} created ${role} account ${uid} (${email})`);
  return {
    uid,
    email,
    role,
    ...(autoPass ? { tempPassword: password } : {}),
  };
});

/**
 * Grants the `admin: true` Firebase Auth custom claim to any caller listed in
 * Firestore `admins/{uid}`. Storage rules read `request.auth.token.admin` so
 * admin uploads (e.g. tutorial videos & banners) work without relying on
 * Storage-to-Firestore cross-service IAM rules.
 */
exports.adminSyncMyClaim = onCall({ invoker: "public" }, async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  }
  const adminDoc = await admin.firestore().collection("admins").doc(uid).get();
  if (!adminDoc.exists) {
    throw new functions.https.HttpsError("permission-denied", "Admins only.");
  }
  const userRecord = await admin.auth().getUser(uid);
  const claims = userRecord.customClaims || {};
  if (claims.admin === true) {
    return { admin: true, updated: false };
  }
  await admin.auth().setCustomUserClaims(uid, { ...claims, admin: true });
  logger.info(`Granted admin custom claim to ${uid}`);
  return { admin: true, updated: true };
});
