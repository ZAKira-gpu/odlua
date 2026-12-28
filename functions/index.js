// const { onRequest } = require("firebase-functions/v2/https");
// const { onDocumentCreated, onDocumentUpdated } = require("firebase-functions/v2/firestore");
// const { logger } = require("firebase-functions");
// const admin = require("firebase-admin");

// admin.initializeApp();

// // --------------------
// // 🔔 HTTP Notification
// // --------------------
// exports.sendNotification = onRequest(async (req, res) => {
//   res.set("Access-Control-Allow-Origin", "*");
//   res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
//   res.set("Access-Control-Allow-Headers", "Content-Type, Authorization");

//   if (req.method === "OPTIONS") {
//     return res.status(204).send("");
//   }

//   if (req.method !== "POST") {
//     return res.status(405).json({ error: "Method Not Allowed" });
//   }

//   try {
//     const { token, title, body, data, notificationType } = req.body;

//     if (!token || !title || !body) {
//       return res.status(400).json({ error: "Missing required fields" });
//     }

//     const message = {
//       token,
//       notification: {
//         title: title,
//         body: body,
//       },
//       data: {
//         ...data,
//         click_action: "FLUTTER_NOTIFICATION_CLICK",
//         notificationType: notificationType || "general",
//       },
//       android: {
//         priority: "high",
//         notification: {
//           channelId: "odlua_channel",
//           sound: "default",
//           clickAction: "FLUTTER_NOTIFICATION_CLICK",
//           icon: "ic_notification",
//           color: "#FF6B35",
//           tag: notificationType || "general",
//         },
//       },
//       apns: {
//         payload: {
//           aps: {
//             alert: {
//               title: title,
//               body: body,
//             },
//             sound: "default",
//             badge: 1,
//           },
//         },
//       },
//       webpush: {
//         notification: {
//           icon: "https://odlua.com/icon.png",
//           badge: "https://odlua.com/badge.png",
//           title: title,
//           body: body,
//         },
//       },
//     };

//     const response = await admin.messaging().send(message);
//     logger.info("✅ Notification sent:", response);
//     res.status(200).json({ success: true, messageId: response });
//   } catch (error) {
//     logger.error("❌ Notification error:", error);

//     let errorMessage = error.message;
//     let statusCode = 500;

//     if (error.code === "messaging/invalid-registration-token" ||
//         error.code === "messaging/registration-token-not-registered") {
//       statusCode = 400;
//       errorMessage = "Invalid or unregistered FCM token";
//     }

//     res.status(statusCode).json({
//       success: false,
//       error: errorMessage,
//       code: error.code,
//     });
//   }
// });

// // --------------------------
// // 💬 Chat Message Trigger - IMPROVED NOTIFICATION
// // --------------------------
// exports.sendChatNotification = onDocumentCreated(
//     "chats/{chatId}/messages/{messageId}",
//     async (event) => {
//       try {
//         const snapshot = event.data;
//         const { chatId } = event.params;

//         if (!snapshot.exists) {
//           logger.log("❌ No snapshot data exists");
//           return null;
//         }

//         const messageData = snapshot.data();

//         if (!messageData.text || messageData.senderId === "system") {
//           logger.log("⏭️ Skipping: No text or system message");
//           return null;
//         }

//         if (messageData.isDeleted) {
//           logger.log("⏭️ Skipping: Message is deleted");
//           return null;
//         }

//         const chatDoc = await admin.firestore().collection("chats").doc(chatId).get();
//         if (!chatDoc.exists) {
//           logger.log("❌ Chat document doesn't exist");
//           return null;
//         }

//         const chatData = chatDoc.data();
//         const participants = chatData.participants || [];

//         // Find recipient (the one who didn't send the message)
//         const recipientId = participants.find((p) => p !== messageData.senderId);
//         if (!recipientId) {
//           logger.log("❌ No recipient found");
//           return null;
//         }

//         // Check if user is blocked
//         const blockedUsers = chatData.blockedUsers || {};
//         if (blockedUsers[recipientId] || blockedUsers[messageData.senderId]) {
//           logger.log("⏭️ Skipping: User is blocked");
//           return null;
//         }

//         // Get sender data
//         const senderDoc = await admin
//             .firestore()
//             .collection("users")
//             .doc(messageData.senderId)
//             .get();

//         if (!senderDoc.exists) {
//           logger.log("❌ Sender document doesn't exist");
//           return null;
//         }

//         const senderData = senderDoc.data() || {};
//         const senderName = senderData.name || senderData.displayName || "Someone";

//         // Get recipient data and FCM token
//         const recipientDoc = await admin
//             .firestore()
//             .collection("users")
//             .doc(recipientId)
//             .get();

//         if (!recipientDoc.exists) {
//           logger.log("❌ Recipient document doesn't exist");
//           return null;
//         }

//         const recipientData = recipientDoc.data() || {};
//         const fcmToken = recipientData.fcmToken;

//         if (!fcmToken) {
//           logger.log("❌ No FCM token for recipient");
//           return null;
//         }

//         // Check if recipient has notifications disabled
//         if (recipientData.notificationSettings?.chat === false) {
//           logger.log("⏭️ Skipping: Recipient has chat notifications disabled");
//           return null;
//         }

//         const messageText = messageData.text || "";
//         const truncatedBody = messageText.length > 100 ?
//             `${messageText.substring(0, 100)}...` : messageText;

//         // IMPROVED: Better notification title and body
//         const message = {
//           token: fcmToken,
//           notification: {
//             title: `💬 ${senderName}`, // Added emoji and sender name
//             body: truncatedBody,
//           },
//           data: {
//             type: "chat_message",
//             chatId: chatId,
//             senderId: messageData.senderId,
//             senderName: senderName,
//             message: messageText,
//             timestamp: new Date().toISOString(),
//             click_action: "FLUTTER_NOTIFICATION_CLICK",
//             // ADDED: Navigation data to open chat list
//             navigationRoute: "/chatList", // This will help Flutter navigate to chat list
//             screen: "chat_list",
//           },
//           android: {
//             priority: "high",
//             notification: {
//               channelId: "odlua_channel",
//               sound: "default",
//               clickAction: "FLUTTER_NOTIFICATION_CLICK",
//               icon: "ic_notification",
//               color: "#FF6B35", // Odlua brand color
//               tag: `chat_${chatId}`, // Group notifications by chat
//             },
//           },
//           apns: {
//             payload: {
//               aps: {
//                 alert: {
//                   title: `💬 ${senderName}`,
//                   body: truncatedBody,
//                 },
//                 sound: "default",
//                 badge: 1,
//                 threadId: `chat_${chatId}`, // Group iOS notifications
//               },
//             },
//           },
//           webpush: {
//             notification: {
//               icon: "https://odlua.com/icon.png",
//               badge: "https://odlua.com/badge.png",
//               title: `💬 ${senderName}`,
//               body: truncatedBody,
//               tag: `chat_${chatId}`,
//             },
//           },
//         };

//         const response = await admin.messaging().send(message);
//         logger.info("✅ Chat notification sent successfully:", response);
//         return null;
//       } catch (error) {
//         logger.error("❌ sendChatNotification error:", error);
//         return null;
//       }
//     },
// );

// // ------------------------------
// // 🍽 Reservation Update Trigger - IMPROVED NOTIFICATION
// // ------------------------------
// exports.sendReservationNotification = onDocumentUpdated(
//     "reservations/{reservationId}",
//     async (event) => {
//       try {
//         const beforeData = event.data.before.data();
//         const afterData = event.data.after.data();

//         if (beforeData.status === afterData.status) {
//           return null;
//         }

//         let recipientId;
//         let title;
//         let body;
//         let notificationType = "reservation_update";
//         let emoji = "🍽️"; // Default food emoji

//         const status = afterData.status;
//         const dishName = afterData.dishName || "a dish";
//         const customerId = afterData.customerId;
//         const chefId = afterData.chefId;

//         switch (status) {
//           case "reserved": {
//             recipientId = chefId;
//             title = "📋 New Reservation Request";
//             body = `Someone wants to reserve "${dishName}"`;
//             notificationType = "reservation_request";
//             emoji = "📋";
//             break;
//           }
//           case "confirmed": {
//             recipientId = customerId;
//             title = "✅ Reservation Confirmed!";
//             body = `Your reservation for "${dishName}" has been confirmed`;
//             notificationType = "reservation_confirmed";
//             emoji = "✅";
//             break;
//           }
//           case "declined": {
//             recipientId = customerId;
//             title = "❌ Reservation Declined";
//             body = `Your reservation for "${dishName}" was declined`;
//             notificationType = "reservation_declined";
//             emoji = "❌";
//             break;
//           }
//           case "expired": {
//             recipientId = customerId;
//             title = "⏰ Reservation Expired";
//             body = `Your reservation for "${dishName}" has expired`;
//             notificationType = "reservation_expired";
//             emoji = "⏰";
//             break;
//           }
//           case "completed": {
//             recipientId = chefId;
//             title = "🎉 Reservation Completed";
//             body = `Reservation for "${dishName}" has been completed`;
//             notificationType = "reservation_completed";
//             emoji = "🎉";
//             break;
//           }
//           case "cancelled": {
//             const cancelledBy = afterData.cancelledBy;
//             if (cancelledBy === "customer") {
//               recipientId = chefId;
//               title = "🚫 Reservation Cancelled";
//               body = `Customer cancelled reservation for "${dishName}"`;
//             } else {
//               recipientId = customerId;
//               title = "🚫 Reservation Cancelled";
//               body = `Chef cancelled reservation for "${dishName}"`;
//             }
//             notificationType = "reservation_cancelled";
//             emoji = "🚫";
//             break;
//           }
//           default:
//             return null;
//         }

//         if (!recipientId) {
//           logger.log("❌ No recipient ID for reservation notification");
//           return null;
//         }

//         // Get recipient data
//         const recipientDoc = await admin
//             .firestore()
//             .collection("users")
//             .doc(recipientId)
//             .get();

//         if (!recipientDoc.exists) {
//           logger.log("❌ Recipient document doesn't exist");
//           return null;
//         }

//         const recipientData = recipientDoc.data() || {};
//         const fcmToken = recipientData.fcmToken;

//         if (!fcmToken) {
//           logger.log("❌ No FCM token for recipient");
//           return null;
//         }

//         // Check if recipient has reservation notifications disabled
//         if (recipientData.notificationSettings?.reservations === false) {
//           logger.log("⏭️ Skipping: Recipient has reservation notifications disabled");
//           return null;
//         }

//         const message = {
//           token: fcmToken,
//           notification: {
//             title: `${emoji} ${title}`,
//             body: body,
//           },
//           data: {
//             type: notificationType,
//             reservationId: event.params.reservationId,
//             status: status,
//             dishName: dishName,
//             timestamp: new Date().toISOString(),
//             click_action: "FLUTTER_NOTIFICATION_CLICK",
//             // ADDED: Navigation data
//             navigationRoute: "/reservations", // Navigate to reservations screen
//             screen: "reservations",
//           },
//           android: {
//             priority: "high",
//             notification: {
//               channelId: "odlua_reservations",
//               sound: "default",
//               clickAction: "FLUTTER_NOTIFICATION_CLICK",
//               icon: "ic_notification",
//               color: "#FF6B35",
//               tag: `reservation_${event.params.reservationId}`,
//             },
//           },
//           apns: {
//             payload: {
//               aps: {
//                 alert: {
//                   title: `${emoji} ${title}`,
//                   body: body,
//                 },
//                 sound: "default",
//                 badge: 1,
//               },
//             },
//           },
//         };

//         const response = await admin.messaging().send(message);
//         logger.info(`✅ Reservation notification sent (${status}):`, response);
//         return null;
//       } catch (error) {
//         logger.error("❌ sendReservationNotification error:", error);
//         return null;
//       }
//     },
// );

const { onRequest } = require("firebase-functions/v2/https");
const {
  onDocumentCreated,
  onDocumentUpdated,
  onDocumentWritten,
} = require("firebase-functions/v2/firestore");
const { onCall } = require("firebase-functions/v2/https");
const { onSchedule } = require("firebase-functions/v2/scheduler"); // Added for scheduled tasks
const { logger } = require("firebase-functions");
const functions = require("firebase-functions");
const admin = require("firebase-admin");

admin.initializeApp();

// --------------------
// 🔔 HTTP Notification - PRODUCTION READY
// --------------------
exports.sendNotification = onRequest(async (req, res) => {
  // Enhanced CORS handling
  res.set("Access-Control-Allow-Origin", "*");
  res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  res.set(
      "Access-Control-Allow-Headers",
      "Content-Type, Authorization, X-Requested-With",
  );

  if (req.method === "OPTIONS") {
    return res.status(204).send("");
  }

  if (req.method !== "POST") {
    return res.status(405).json({ error: "Method Not Allowed" });
  }

  try {
    const { token, title, body, data, imageUrl } = req.body;

    // Input validation
    if (!token || !title || !body) {
      return res.status(400).json({
        success: false,
        error: "Missing required fields: token, title, body",
      });
    }

    if (typeof token !== "string" || token.length === 0) {
      return res.status(400).json({
        success: false,
        error: "Invalid FCM token",
      });
    }

    // Enhanced message payload
    const message = {
      token: token.trim(),
      notification: {
        title: title,
        body: body,
      },
      data: {
        ...data,
        click_action: "FLUTTER_NOTIFICATION_CLICK",
        timestamp: new Date().toISOString(),
      },
      android: {
        priority: "high",
        notification: {
          channelId: "odlua_channel",
          sound: "default",
          clickAction: "FLUTTER_NOTIFICATION_CLICK",
          icon: "ic_notification",
          color: "#173B2F",
          tag: data?.type || "general",
          ...(imageUrl && { image: imageUrl }),
        },
      },
      apns: {
        headers: {
          "apns-priority": "10",
          "apns-push-type": "alert",
        },
        payload: {
          aps: {
            "alert": {
              title: title,
              body: body,
            },
            "sound": "default",
            "badge": 1,
            "content-available": 1,
            "mutable-content": 1,
          },
        },
      },
      webpush: {
        notification: {
          icon: "https://your-domain.com/icon.png",
          badge: "https://your-domain.com/badge.png",
          title: title,
          body: body,
          ...(imageUrl && { image: imageUrl }),
        },
        fcmOptions: {
          link: "https://your-domain.com",
        },
      },
    };

    // Send notification
    const response = await admin.messaging().send(message);

    logger.info("✅ Notification sent successfully", {
      messageId: response,
      type: data?.type,
      token: token.substring(0, 10) + "...", // Log partial token for security
    });

    res.status(200).json({
      success: true,
      messageId: response,
      timestamp: new Date().toISOString(),
    });
  } catch (error) {
    logger.error("❌ Notification error:", error);

    // Enhanced error handling
    let errorMessage = error.message;
    let statusCode = 500;

    if (
      error.code === "messaging/invalid-registration-token" ||
      error.code === "messaging/registration-token-not-registered"
    ) {
      statusCode = 400;
      errorMessage = "Invalid or unregistered FCM token";

      // Optional: Clean up invalid token from user documents
      try {
        const usersSnapshot = await admin
            .firestore()
            .collection("users")
            .where("fcmToken", "==", req.body.token)
            .get();

        for (const doc of usersSnapshot.docs) {
          await doc.ref.update({
            fcmToken: admin.firestore.FieldValue.delete(),
            fcmTokens: admin.firestore.FieldValue.arrayRemove(req.body.token),
          });
        }
      } catch (cleanupError) {
        logger.warn("Failed to cleanup invalid token:", cleanupError);
      }
    }

    res.status(statusCode).json({
      success: false,
      error: errorMessage,
      code: error.code,
      timestamp: new Date().toISOString(),
    });
  }
});

// --------------------------
// 🧪 Test Notification - Simple iOS/Android Test
// --------------------------
exports.testNotification = onRequest(async (req, res) => {
  res.set("Access-Control-Allow-Origin", "*");
  res.set("Access-Control-Allow-Methods", "GET, POST, OPTIONS");
  res.set("Access-Control-Allow-Headers", "Content-Type");

  if (req.method === "OPTIONS") {
    return res.status(204).send("");
  }

  try {
    const { userId } = req.body;

    if (!userId) {
      return res.status(400).json({ error: "Missing userId" });
    }

    // Get user's FCM token
    const userDoc = await admin.firestore().collection("users").doc(userId).get();
    if (!userDoc.exists) {
      return res.status(404).json({ error: "User not found" });
    }

    const userData = userDoc.data();
    const fcmToken = userData.fcmToken;
    const platform = userData.fcmPlatform || "unknown";

    if (!fcmToken) {
      return res.status(400).json({ error: "No FCM token for user", platform: platform });
    }

    logger.info(`🧪 Sending test notification to ${platform} device`);

    // Very simple notification payload - should work on both platforms
    const message = {
      token: fcmToken,
      notification: {
        title: "🧪 Test Notification",
        body: `This is a test! Platform: ${platform}`,
      },
      apns: {
        headers: {
          "apns-priority": "10",
          "apns-push-type": "alert",
        },
        payload: {
          aps: {
            alert: {
              title: "🧪 Test Notification",
              body: `This is a test! Platform: ${platform}`,
            },
            sound: "default",
          },
        },
      },
      android: {
        priority: "high",
        notification: {
          channelId: "odlua_channel",
          sound: "default",
        },
      },
    };

    const response = await admin.messaging().send(message);

    logger.info(`✅ Test notification sent to ${platform}:`, response);

    res.status(200).json({
      success: true,
      messageId: response,
      platform: platform,
      tokenPrefix: fcmToken.substring(0, 20) + "...",
    });
  } catch (error) {
    logger.error("❌ Test notification error:", error);
    res.status(500).json({
      success: false,
      error: error.message,
      code: error.code,
    });
  }
});

// --------------------------
// 💬 Chat Message Trigger - PRODUCTION READY
// --------------------------
/**
 * Returns the 2-letter app language saved on a user doc (default en).
 * @param {object} u user document data
 * @return {string} language code
 */
function userLang(u) {
  const l = String((u && (u.language || u.languageCode)) || "en").slice(0, 2);
  return ["en", "de", "fr", "ar"].includes(l) ? l : "en";
}

const CHAT_EVENT_TEXT = {
  request_accepted_msg: {
    en: "Request accepted! Let's arrange pickup.",
    de: "Anfrage angenommen! Lass uns die Abholung vereinbaren.",
    fr: "Demande acceptée ! Organisons le retrait.",
    ar: "تم قبول طلبك! لنرتب موعد الاستلام.",
  },
  request_declined_msg: {
    en: "Request was declined.",
    de: "Anfrage wurde abgelehnt.",
    fr: "La demande a été refusée.",
    ar: "تم الاعتذار عن الطلب.",
  },
  not_picked_up_msg: {
    en: "The portion was not picked up.",
    de: "Die Portion wurde nicht abgeholt.",
    fr: "La portion n'a pas été récupérée.",
    ar: "لم يتم استلام الحصة.",
  },
  portion_picked_up_thanks: {
    en: "Portion picked up! Thank you ❤️",
    de: "Portion abgeholt! Vielen Dank ❤️",
    fr: "Portion récupérée ! Merci beaucoup ❤️",
    ar: "تم استلام الوجبة بنجاح! شكراً لك ❤️",
  },
  portion_request_sent: {
    en: "Portion request sent to cook!",
    de: "Portionsanfrage gesendet!",
    fr: "Demande de portion envoyée !",
    ar: "تم إرسال طلب الحصة للطاهي!",
  },
};

const RESERVATION_TEXT = {
  en: {
    newTitle: "New Reservation Request", newBody: (d) => `Someone wants to reserve "${d}"`,
    confTitle: "Reservation Confirmed!", confBody: (d) => `Your reservation for "${d}" has been confirmed`,
    declTitle: "Reservation Declined", declBody: (d) => `Your reservation for "${d}" was declined`,
    expTitle: "Reservation Expired", expBody: (d) => `Your reservation for "${d}" has expired`,
    compTitle: "Reservation Completed", compBody: (d) => `Reservation for "${d}" has been completed`,
    cancTitle: "Reservation Cancelled",
    cancByCustomer: (d) => `Customer cancelled reservation for "${d}"`,
    cancByChef: (d) => `The cook cancelled your reservation for "${d}"`,
    aDish: "a dish",
  },
  de: {
    newTitle: "Neue Reservierungsanfrage", newBody: (d) => `Jemand möchte „${d}“ reservieren`,
    confTitle: "Reservierung bestätigt!", confBody: (d) => `Deine Reservierung für „${d}“ wurde bestätigt`,
    declTitle: "Reservierung abgelehnt", declBody: (d) => `Deine Reservierung für „${d}“ wurde abgelehnt`,
    expTitle: "Reservierung abgelaufen", expBody: (d) => `Deine Reservierung für „${d}“ ist abgelaufen`,
    compTitle: "Reservierung abgeschlossen", compBody: (d) => `Die Reservierung für „${d}“ wurde abgeschlossen`,
    cancTitle: "Reservierung storniert",
    cancByCustomer: (d) => `Der Kunde hat die Reservierung für „${d}“ storniert`,
    cancByChef: (d) => `Der Koch hat deine Reservierung für „${d}“ storniert`,
    aDish: "ein Gericht",
  },
  fr: {
    newTitle: "Nouvelle demande de réservation", newBody: (d) => `Quelqu'un souhaite réserver « ${d} »`,
    confTitle: "Réservation confirmée !", confBody: (d) => `Votre réservation pour « ${d} » a été confirmée`,
    declTitle: "Réservation refusée", declBody: (d) => `Votre réservation pour « ${d} » a été refusée`,
    expTitle: "Réservation expirée", expBody: (d) => `Votre réservation pour « ${d} » a expiré`,
    compTitle: "Réservation terminée", compBody: (d) => `La réservation pour « ${d} » est terminée`,
    cancTitle: "Réservation annulée",
    cancByCustomer: (d) => `Le client a annulé la réservation pour « ${d} »`,
    cancByChef: (d) => `Le cuisinier a annulé votre réservation pour « ${d} »`,
    aDish: "un plat",
  },
  ar: {
    newTitle: "طلب حجز جديد", newBody: (d) => `شخص ما يريد حجز "${d}"`,
    confTitle: "تم تأكيد الحجز!", confBody: (d) => `تم تأكيد حجزك لـ "${d}"`,
    declTitle: "تم رفض الحجز", declBody: (d) => `تم رفض حجزك لـ "${d}"`,
    expTitle: "انتهت صلاحية الحجز", expBody: (d) => `انتهت صلاحية حجزك لـ "${d}"`,
    compTitle: "اكتمل الحجز", compBody: (d) => `اكتمل الحجز لـ "${d}"`,
    cancTitle: "تم إلغاء الحجز",
    cancByCustomer: (d) => `ألغى الزبون الحجز لـ "${d}"`,
    cancByChef: (d) => `ألغى الطاهي حجزك لـ "${d}"`,
    aDish: "طبق",
  },
};

const ORDER_CANCEL_TEXT = {
  en: {
    title: "Order cancelled",
    chef: (d, r) => `The cook cancelled your order for "${d}"${r ? ` – ${r}` : ""}`,
    consumer: (d, r) => `The customer cancelled the order for "${d}"${r ? ` – ${r}` : ""}`,
  },
  de: {
    title: "Bestellung storniert",
    chef: (d, r) => `Der Koch hat deine Bestellung für „${d}“ storniert${r ? ` – ${r}` : ""}`,
    consumer: (d, r) => `Der Kunde hat die Bestellung für „${d}“ storniert${r ? ` – ${r}` : ""}`,
  },
  fr: {
    title: "Commande annulée",
    chef: (d, r) => `Le cuisinier a annulé votre commande pour « ${d} »${r ? ` – ${r}` : ""}`,
    consumer: (d, r) => `Le client a annulé la commande pour « ${d} »${r ? ` – ${r}` : ""}`,
  },
  ar: {
    title: "تم إلغاء الطلب",
    chef: (d, r) => `ألغى الطاهي طلبك لـ "${d}"${r ? ` – ${r}` : ""}`,
    consumer: (d, r) => `ألغى الزبون الطلب لـ "${d}"${r ? ` – ${r}` : ""}`,
  },
};

exports.sendChatNotification = onDocumentCreated(
    "chats/{chatId}/messages/{messageId}",
    async (event) => {
      try {
        const snapshot = event.data;
        const { chatId } = event.params;

        if (!snapshot.exists) {
          logger.log("❌ No snapshot data exists");
          return null;
        }

        const messageData = snapshot.data();

        // Skip conditions
        if (!messageData.text || messageData.senderId === "system") {
          logger.log("⏭️ Skipping: No text or system message");
          return null;
        }

        if (messageData.isDeleted) {
          logger.log("⏭️ Skipping: Message is deleted");
          return null;
        }

        // Get chat document
        const chatDoc = await admin
            .firestore()
            .collection("chats")
            .doc(chatId)
            .get();
        if (!chatDoc.exists) {
          logger.log("❌ Chat document doesn't exist");
          return null;
        }

        const chatData = chatDoc.data();
        const participants = chatData.participants || [];

        // Find recipient
        const recipientId = participants.find((p) => p !== messageData.senderId);
        if (!recipientId) {
          logger.log("❌ No recipient found");
          return null;
        }

        // Check if user is blocked
        const blockedUsers = chatData.blockedUsers || {};
        if (blockedUsers[recipientId] || blockedUsers[messageData.senderId]) {
          logger.log("⏭️ Skipping: User is blocked");
          return null;
        }

        // Get sender data
        const senderDoc = await admin
            .firestore()
            .collection("users")
            .doc(messageData.senderId)
            .get();

        if (!senderDoc.exists) {
          logger.log("❌ Sender document doesn't exist");
          return null;
        }

        const senderData = senderDoc.data() || {};
        const senderName = senderData.name || senderData.displayName || "Someone";

        // Get recipient data
        const recipientDoc = await admin
            .firestore()
            .collection("users")
            .doc(recipientId)
            .get();

        if (!recipientDoc.exists) {
          logger.log("❌ Recipient document doesn't exist");
          return null;
        }

        const recipientData = recipientDoc.data() || {};

        // Check notification settings
        if (recipientData.notificationSettings?.chat === false) {
          logger.log("⏭️ Skipping: Recipient has chat notifications disabled");
          return null;
        }

        const fcmToken = recipientData.fcmToken;
        if (!fcmToken) {
          logger.log("❌ No FCM token for recipient");
          return null;
        }

        let messageText = messageData.text || "";
        const eventText = messageData.messageKey &&
          CHAT_EVENT_TEXT[messageData.messageKey];
        if (eventText) {
          messageText = eventText[userLang(recipientData)] || messageText;
        }
        const truncatedBody =
        messageText.length > 100 ?
          `${messageText.substring(0, 100)}...` :
          messageText;

        // Enhanced notification message
        const message = {
          token: fcmToken,
          notification: {
            title: `💬 ${senderName}`,
            body: truncatedBody,
          },
          data: {
            type: "chat_message",
            chatId: chatId,
            senderId: messageData.senderId,
            senderName: senderName,
            message: messageText,
            timestamp: new Date().toISOString(),
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            navigationRoute: "/chat",
            screen: "chat_conversation",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "odlua_channel",
              sound: "default",
              clickAction: "FLUTTER_NOTIFICATION_CLICK",
              icon: "ic_notification",
              color: "#173B2F",
              tag: `chat_${chatId}`,
            },
          },
          apns: {
            headers: {
              "apns-priority": "10",
              "apns-push-type": "alert",
            },
            payload: {
              aps: {
                "alert": {
                  title: `💬 ${senderName}`,
                  body: truncatedBody,
                },
                "sound": "default",
                "badge": 1,
                "content-available": 1,
                "mutable-content": 1,
              },
            },
          },
        };

        const response = await admin.messaging().send(message);
        logger.info("✅ Chat notification sent successfully", {
          messageId: response,
          chatId: chatId,
          sender: messageData.senderId,
          recipient: recipientId,
        });

        return null;
      } catch (error) {
        logger.error("❌ sendChatNotification error:", error);
        return null;
      }
    },
);

// ------------------------------
// 🍽 Reservation Update Trigger - PRODUCTION READY
// ------------------------------
exports.sendReservationNotification = onDocumentUpdated(
    "reservations/{reservationId}",
    async (event) => {
      try {
        const beforeData = event.data.before.data();
        const afterData = event.data.after.data();

        // Only send notification if status changed
        if (beforeData.status === afterData.status) {
          return null;
        }

        let recipientId;
        let title;
        let body;
        let notificationType = "reservation_update";
        let emoji = "🍽️";

        const status = afterData.status;
        const rawDishName = afterData.dishName || "";
        const customerId = afterData.customerId;
        const chefId = afterData.chefId || afterData.chefID;

        const buildTexts = (T, dishName) => {
          switch (status) {
            case "reserved":
            case "pending":
              recipientId = chefId;
              title = T.newTitle;
              body = T.newBody(dishName);
              notificationType = "reservation_request";
              emoji = "📋";
              break;

            case "confirmed":
            case "accepted":
              recipientId = customerId;
              title = T.confTitle;
              body = T.confBody(dishName);
              notificationType = "reservation_confirmed";
              emoji = "✅";
              break;

            case "declined":
              recipientId = customerId;
              title = T.declTitle;
              body = T.declBody(dishName);
              if (afterData.declineReason) {
                body += ` - ${afterData.declineReason}`;
              }
              notificationType = "reservation_declined";
              emoji = "❌";
              break;

            case "expired":
              recipientId = customerId;
              title = T.expTitle;
              body = T.expBody(dishName);
              notificationType = "reservation_expired";
              emoji = "⏰";
              break;

            case "completed":
              recipientId = chefId;
              title = T.compTitle;
              body = T.compBody(dishName);
              notificationType = "reservation_completed";
              emoji = "🎉";
              break;

            case "cancelled": {
            // ✅ wrapped in braces to allow const declaration safely
              const cancelledBy = afterData.cancelledBy;
              if (cancelledBy === "customer") {
                recipientId = chefId;
                title = T.cancTitle;
                body = T.cancByCustomer(dishName);
              } else {
                recipientId = customerId;
                title = T.cancTitle;
                body = T.cancByChef(dishName);
              }
              notificationType = "reservation_cancelled";
              emoji = "🚫";
              break;
            }

            default:
              return false;
          }
          return true;
        };
        if (!buildTexts(RESERVATION_TEXT.en, rawDishName || "a dish")) {
          return null;
        }
        if (!recipientId) {
          logger.log("❌ No recipient ID for reservation notification");
          return null;
        }

        // Get recipient data
        const recipientDoc = await admin
            .firestore()
            .collection("users")
            .doc(recipientId)
            .get();

        if (!recipientDoc.exists) {
          logger.log("❌ Recipient document doesn't exist");
          return null;
        }

        const recipientData = recipientDoc.data() || {};
        const resT = RESERVATION_TEXT[userLang(recipientData)];
        buildTexts(resT, rawDishName || resT.aDish);

        // Check notification settings
        if (recipientData.notificationSettings?.reservations === false) {
          logger.log(
              "⏭️ Skipping: Recipient has reservation notifications disabled",
          );
          return null;
        }

        const fcmToken = recipientData.fcmToken;
        if (!fcmToken) {
          logger.log("❌ No FCM token for recipient");
          return null;
        }

        // Enhanced notification message
        const message = {
          token: fcmToken,
          notification: {
            title: `${emoji} ${title}`,
            body: body,
          },
          data: {
            type: notificationType,
            reservationId: event.params.reservationId,
            status: status,
            dishName: rawDishName,
            timestamp: new Date().toISOString(),
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            navigationRoute: "/reservations",
            screen: "reservation_status",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "odlua_channel",
              sound: "default",
              clickAction: "FLUTTER_NOTIFICATION_CLICK",
              icon: "ic_notification",
              color: "#173B2F",
              tag: `reservation_${event.params.reservationId}`,
            },
          },
          apns: {
            headers: {
              "apns-priority": "10",
              "apns-push-type": "alert",
            },
            payload: {
              aps: {
                "alert": {
                  title: `${emoji} ${title}`,
                  body: body,
                },
                "sound": "default",
                "badge": 1,
                "content-available": 1,
                "mutable-content": 1,
              },
            },
          },
        };

        const response = await admin.messaging().send(message);
        logger.info(`✅ Reservation notification sent`, {
          messageId: response,
          reservationId: event.params.reservationId,
          status: status,
          recipient: recipientId,
        });

        return null;
      } catch (error) {
        logger.error("❌ sendReservationNotification error:", error);
        return null;
      }
    },
);

// --------------------------
// 📦 NEW ORDER CREATION - CHEF NOTIFICATION (FIXED #8)
// --------------------------
exports.sendNewOrderNotification = onDocumentCreated(
    "orders/{orderId}",
    async (event) => {
      try {
        const orderData = event.data.data();
        const orderId = event.params.orderId;

        if (!orderData) {
          logger.log("❌ No order data exists");
          return null;
        }

        const dishName = orderData.dishName || "a dish";
        const customerName = orderData.customerName || "A customer";
        const quantity = orderData.quantity || 1;
        const chefId = orderData.chefId || orderData.chefID;

        if (!chefId) {
          logger.log("❌ No chefId in order data");
          return null;
        }

        logger.info(
            `📦 New order created: ${orderId}, notifying chef: ${chefId}`,
        );

        // Get chef data and FCM token
        const chefDoc = await admin
            .firestore()
            .collection("users")
            .doc(chefId)
            .get();

        if (!chefDoc.exists) {
          logger.log("❌ Chef document doesn't exist");
          return null;
        }

        const chefData = chefDoc.data() || {};

        // Check notification settings
        if (chefData.notificationSettings?.orders === false) {
          logger.log("⏭️ Skipping: Chef has order notifications disabled");
          return null;
        }

        // Every device the seller is signed in on (not only the last one).
        const tokens = [...new Set([
          chefData.fcmToken,
          ...(Array.isArray(chefData.fcmTokens) ? chefData.fcmTokens : []),
        ].filter((t) => typeof t === "string" && t.length > 0))];
        if (!tokens.length) {
          logger.log("❌ No FCM token for chef");
          return null;
        }

        const lang = String(chefData.language || chefData.languageCode || "en").slice(0, 2);
        const NEW_ORDER_TEXT = {
          en: ["🎉 New order!", `${customerName} ordered ${quantity}x "${dishName}"`],
          de: ["🎉 Neue Bestellung!", `${customerName} hat ${quantity}x "${dishName}" bestellt`],
          fr: ["🎉 Nouvelle commande !", `${customerName} a commandé ${quantity}x « ${dishName} »`],
          ar: ["🎉 طلب جديد!", `${customerName} طلب ${quantity}x "${dishName}"`],
        };
        const [title, body] = NEW_ORDER_TEXT[lang] || NEW_ORDER_TEXT.en;

        const message = {
          tokens,
          notification: {
            title: title,
            body: body,
          },
          data: {
            type: "order_created",
            orderId: orderId,
            dishName: dishName,
            customerName: customerName,
            quantity: quantity.toString(),
            timestamp: new Date().toISOString(),
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            navigationRoute: "/chef_orders",
            screen: "chef_order_management",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "odlua_orders_channel", // Dedicated seller order channel with custom chime
              sound: "order_alert",
              clickAction: "FLUTTER_NOTIFICATION_CLICK",
              icon: "ic_notification",
              color: "#173B2F",
              tag: `order_${orderId}`,
              priority: "max",
              visibility: "public",
            },
          },
          apns: {
            headers: {
              "apns-priority": "10",
              "apns-push-type": "alert",
            },
            payload: {
              aps: {
                "alert": {
                  title: title,
                  body: body,
                },
                "sound": "order_alert.wav",
                "badge": 1,
                "content-available": 1,
                "mutable-content": 1,
                "thread-id": `order_${orderId}`,
              },
            },
          },
        };

        const res = await admin.messaging().sendEachForMulticast(message);
        const response = `${res.successCount}/${tokens.length} delivered`;
        const dead = [];
        const errors = [];
        res.responses.forEach((r, i) => {
          if (!r.success) {
            const code = r.error && r.error.code;
            errors.push(code || r.error?.message || "unknown");
            if (code === "messaging/registration-token-not-registered" ||
                code === "messaging/invalid-registration-token") dead.push(tokens[i]);
          }
        });
        if (errors.length) {
          logger.warn(`New order push partial/failed for ${chefId}`, { orderId, errors });
        }
        if (dead.length) {
          const cleanup = { fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) };
          if (dead.includes(chefData.fcmToken)) {
            cleanup.fcmToken = admin.firestore.FieldValue.delete();
          }
          await chefDoc.ref.update(cleanup);
        }
        logger.info(`✅ New order notification sent to chef`, {
          messageId: response,
          orderId: orderId,
          chefId: chefId,
          dishName: dishName,
        });

        // Update order with notification status
        await admin.firestore().collection("orders").doc(orderId).update({
          chefNotified: res.successCount > 0,
          chefNotifyResult: response,
          chefNotifiedAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        return null;
      } catch (error) {
        logger.error("❌ sendNewOrderNotification error:", error);
        return null;
      }
    },
);

// --------------------------
// 📦 Order Status Update Trigger - FOR STATUS CHANGES
// --------------------------
exports.sendOrderNotification = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      try {
        const beforeData = event.data.before.data() || {};
        const afterData = event.data.after.data() || {};
        if (beforeData.status === afterData.status) return null;

        const orderId = event.params.orderId;
        const status = String(afterData.status || "");
        const dishName = afterData.dishName || "";
        const customerId = afterData.customerId;
        const chefId = afterData.chefId || afterData.chefID;
        const kitchen = afterData.chefName || "";
        const isDelivery = afterData.fulfillment === "delivery";
        const code = afterData.pickupCode ? String(afterData.pickupCode) : "";

        // Restore stock when a (Share) order is cancelled.
        if ((status === "cancelled" || status === "declined") &&
            beforeData.status !== "cancelled" && beforeData.status !== "declined" &&
            afterData.type !== "taste") {
          const quantity = afterData.quantity || 1;
          const dishId = afterData.dishId;
          if (dishId && quantity > 0) {
            try {
              await admin.firestore().collection("dishes").doc(dishId).update({
                stock: admin.firestore.FieldValue.increment(quantity),
                availableStock: admin.firestore.FieldValue.increment(quantity),
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
              });
            } catch (stockError) {
              logger.error(`❌ Failed to restore stock for dish ${dishId}:`, stockError);
            }
          }
        }

        // Which step is this, and who hears about it?
        let step = null;
        let recipientId = customerId;
        switch (status) {
          case "accepted":
          case "confirmed":
            step = "accepted";
            break;
          case "preparing":
            step = "preparing";
            break;
          case "ready":
            step = isDelivery ? "on_the_way" : "ready";
            break;
          case "completed":
          case "delivered":
            if (afterData.completedBy === "customer" && afterData.type === "taste") {
              // The customer confirmed receipt: tell the seller.
              step = "confirmed_by_customer";
              recipientId = chefId;
            } else {
              step = isDelivery ? "delivered" : "picked_up";
            }
            break;
          case "not_picked_up":
            step = isDelivery ? "not_delivered" : "not_picked_up";
            break;
          case "cancelled":
          case "declined": {
            const by = afterData.cancelledBy || "system";
            if (by === "customer" || by === customerId) {
              step = "cancelled_by_customer";
              recipientId = chefId;
            } else {
              step = "cancelled";
            }
            break;
          }
          default:
            return null;
        }
        if (!recipientId) return null;

        const recipientDoc = await admin.firestore().collection("users").doc(recipientId).get();
        if (!recipientDoc.exists) return null;
        const r = recipientDoc.data() || {};
        if (r.notificationSettings?.orders === false) return null;

        const tokens = [...new Set([
          r.fcmToken,
          ...(Array.isArray(r.fcmTokens) ? r.fcmTokens : []),
        ].filter((t) => typeof t === "string" && t.length > 0))];
        if (!tokens.length) return null;

        const lang = String(r.language || r.languageCode || "en").slice(0, 2);
        const d = dishName ? `"${dishName}"` : "";
        const k = kitchen || "";
        const T = {
          accepted: {
            en: ["✅ Order accepted", `${k || "The seller"} accepted your order ${d}`],
            de: ["✅ Bestellung angenommen", `${k || "Der Verkäufer"} hat deine Bestellung ${d} angenommen`],
            fr: ["✅ Commande acceptée", `${k || "Le vendeur"} a accepté ta commande ${d}`],
            ar: ["✅ تم قبول الطلب", `${k || "البائع"} قبل طلبك ${d}`],
          },
          preparing: {
            en: ["👨‍🍳 Preparing your order", `${k || "The kitchen"} started preparing your order`],
            de: ["👨‍🍳 Wird zubereitet", `${k || "Die Küche"} hat mit der Zubereitung deiner Bestellung begonnen`],
            fr: ["👨‍🍳 En préparation", `${k || "La cuisine"} a commencé à préparer ta commande`],
            ar: ["👨‍🍳 قيد التحضير", `${k || "المطبخ"} بدأ تحضير طلبك`],
          },
          ready: {
            en: ["🛍️ Ready for pickup", code ? `Your order is ready. Show code ${code} at ${k || "the kitchen"}` : "Your order is ready for pickup"],
            de: ["🛍️ Abholbereit", code ? `Deine Bestellung ist fertig. Zeige den Code ${code} bei ${k || "der Küche"}` : "Deine Bestellung ist abholbereit"],
            fr: ["🛍️ Prête à retirer", code ? `Ta commande est prête. Montre le code ${code} chez ${k || "la cuisine"}` : "Ta commande est prête à être retirée"],
            ar: ["🛍️ جاهز للاستلام", code ? `طلبك جاهز. أظهر الرمز ${code} عند ${k || "المطبخ"}` : "طلبك جاهز للاستلام"],
          },
          on_the_way: {
            en: ["🛵 On its way", `Your order from ${k || "the kitchen"} is on its way`],
            de: ["🛵 Unterwegs", `Deine Bestellung von ${k || "der Küche"} ist unterwegs`],
            fr: ["🛵 En route", `Ta commande de ${k || "la cuisine"} est en route`],
            ar: ["🛵 في الطريق", `طلبك من ${k || "المطبخ"} في الطريق إليك`],
          },
          delivered: {
            en: ["🎉 Delivered", "Your order has been delivered. Enjoy your meal!"],
            de: ["🎉 Geliefert", "Deine Bestellung wurde geliefert. Guten Appetit!"],
            fr: ["🎉 Livrée", "Ta commande a été livrée. Bon appétit !"],
            ar: ["🎉 تم التوصيل", "تم توصيل طلبك. بالهناء والشفاء!"],
          },
          picked_up: {
            en: ["🎉 Picked up", "Enjoy your meal! Tap to leave a review."],
            de: ["🎉 Abgeholt", "Guten Appetit! Tippe, um eine Bewertung abzugeben."],
            fr: ["🎉 Retirée", "Bon appétit ! Touche pour laisser un avis."],
            ar: ["🎉 تم الاستلام", "بالهناء والشفاء! اضغط لترك تقييم."],
          },
          not_picked_up: {
            en: ["⚠️ Order not picked up", `${k || "The kitchen"} marked your order as not picked up`],
            de: ["⚠️ Nicht abgeholt", `${k || "Die Küche"} hat deine Bestellung als nicht abgeholt markiert`],
            fr: ["⚠️ Commande non retirée", `${k || "La cuisine"} a indiqué que ta commande n'a pas été retirée`],
            ar: ["⚠️ لم يتم الاستلام", `${k || "المطبخ"} أشار إلى أن طلبك لم يُستلم`],
          },
          not_delivered: {
            en: ["⚠️ Not delivered", `${k || "The kitchen"} could not deliver your order`],
            de: ["⚠️ Nicht geliefert", `${k || "Die Küche"} konnte deine Bestellung nicht liefern`],
            fr: ["⚠️ Non livrée", `${k || "La cuisine"} n'a pas pu livrer ta commande`],
            ar: ["⚠️ لم يتم التوصيل", `${k || "المطبخ"} لم يتمكن من توصيل طلبك`],
          },
          cancelled: {
            en: ["❌ Order declined", `${k || "The seller"} could not take your order ${d}`],
            de: ["❌ Bestellung abgelehnt", `${k || "Der Verkäufer"} konnte deine Bestellung ${d} nicht annehmen`],
            fr: ["❌ Commande refusée", `${k || "Le vendeur"} n'a pas pu accepter ta commande ${d}`],
            ar: ["❌ تم رفض الطلب", `${k || "البائع"} لم يتمكن من قبول طلبك ${d}`],
          },
          confirmed_by_customer: {
            en: ["✅ Order completed", `${afterData.customerName || "The customer"} confirmed they received order ${d}`],
            de: ["✅ Bestellung abgeschlossen", `${afterData.customerName || "Der Kunde"} hat den Erhalt der Bestellung ${d} bestätigt`],
            fr: ["✅ Commande terminée", `${afterData.customerName || "Le client"} a confirmé avoir reçu la commande ${d}`],
            ar: ["✅ اكتمل الطلب", `${afterData.customerName || "الزبون"} أكد استلام الطلب ${d}`],
          },
          cancelled_by_customer: {
            en: ["❌ Order cancelled", `${afterData.customerName || "The customer"} cancelled the order ${d}`],
            de: ["❌ Bestellung storniert", `${afterData.customerName || "Der Kunde"} hat die Bestellung ${d} storniert`],
            fr: ["❌ Commande annulée", `${afterData.customerName || "Le client"} a annulé la commande ${d}`],
            ar: ["❌ تم إلغاء الطلب", `${afterData.customerName || "الزبون"} ألغى الطلب ${d}`],
          },
        };
        const [title, body] = (T[step][lang] || T[step].de).map((x) => x.replace(/\s+/g, " ").trim());

        const typeByStep = {
          accepted: "order_confirmed", preparing: "order_preparing", ready: "order_ready",
          on_the_way: "order_ready", delivered: "order_completed", picked_up: "order_completed",
          not_picked_up: "order_update", not_delivered: "order_update",
          cancelled: "order_cancelled", cancelled_by_customer: "order_cancelled",
          confirmed_by_customer: "order_completed",
        };
        const toSeller = recipientId === chefId;

        const message = {
          tokens,
          notification: { title, body },
          data: {
            type: typeByStep[step],
            step,
            orderId,
            orderKind: (afterData.orderType === "share" || afterData.type === "share") ? "share" : "taste",
            status,
            dishName: String(dishName),
            timestamp: new Date().toISOString(),
            click_action: "FLUTTER_NOTIFICATION_CLICK",
            screen: toSeller ? "chef_order_management" : "order_status",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "odlua_channel",
              sound: "default",
              clickAction: "FLUTTER_NOTIFICATION_CLICK",
              icon: "ic_notification",
              color: "#173B2F",
              // Same tag: each step replaces the previous one in the tray.
              tag: `order_${orderId}`,
            },
          },
          apns: {
            headers: { "apns-priority": "10", "apns-push-type": "alert" },
            payload: {
              aps: {
                "alert": { title, body },
                "sound": "default",
                "badge": 1,
                "mutable-content": 1,
                "thread-id": `order_${orderId}`,
              },
            },
          },
        };

        const res = await admin.messaging().sendEachForMulticast(message);
        const dead = [];
        res.responses.forEach((x, i) => {
          const c = x.error && x.error.code;
          if (c === "messaging/registration-token-not-registered" ||
              c === "messaging/invalid-registration-token") dead.push(tokens[i]);
        });
        if (dead.length) {
          const cleanup = { fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) };
          if (dead.includes(r.fcmToken)) {
            cleanup.fcmToken = admin.firestore.FieldValue.delete();
          }
          await recipientDoc.ref.update(cleanup);
        }
        logger.info(`✅ Order step "${step}" sent ${res.successCount}/${tokens.length}`, { orderId, recipientId });
        return null;
      } catch (error) {
        logger.error("❌ sendOrderNotification error:", error);
        return null;
      }
    },
);

// --------------------------
// 🔄 Token Cleanup Function
// --------------------------
exports.cleanupInvalidTokens = onRequest(async (req, res) => {
  try {
    // This function can be called periodically to clean up invalid tokens
    const usersSnapshot = await admin
        .firestore()
        .collection("users")
        .where("fcmToken", "!=", null)
        .get();

    let cleanedCount = 0;

    for (const doc of usersSnapshot.docs) {
      const userData = doc.data();
      const fcmToken = userData.fcmToken;

      if (fcmToken) {
        try {
          // Test if token is valid by sending a silent notification
          await admin.messaging().send(
              {
                token: fcmToken,
                data: { type: "token_validation" },
              },
              true,
          ); // dryRun mode - doesn't actually send
        } catch (error) {
          if (
            error.code === "messaging/invalid-registration-token" ||
            error.code === "messaging/registration-token-not-registered"
          ) {
            // Remove invalid token
            await doc.ref.update({
              fcmToken: admin.firestore.FieldValue.delete(),
              fcmTokens: admin.firestore.FieldValue.arrayRemove(fcmToken),
            });
            cleanedCount++;
            logger.info(`🧹 Cleaned invalid token for user: ${doc.id}`);
          }
        }
      }
    }

    res.status(200).json({
      success: true,
      message: `Cleaned ${cleanedCount} invalid tokens`,
      cleanedCount: cleanedCount,
    });
  } catch (error) {
    logger.error("❌ Token cleanup error:", error);
    res.status(500).json({
      success: false,
      error: error.message,
    });
  }
});

// --------------------------
// 🗑️ Deactivate Expired Dishes
// --------------------------
exports.deactivateExpiredDishes = onSchedule(
  'every 1 hours',
  async (event) => {
    try {
      const now = new Date();
      const expiredSnapshot = await admin
          .firestore()
          .collection('dishes')
          .where('isAvailable', '==', true)
          .where('expirationDate', '<', now)
          .get();

      if (expiredSnapshot.empty) {
        logger.info('No expired dishes found to deactivate');
        return;
      }

      const batch = admin.firestore().batch();
      expiredSnapshot.docs.forEach((doc) => {
        batch.update(doc.ref, {
          isAvailable: false,
          autoDeactivatedAt: now,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      });

      await batch.commit();
      logger.info(`✅ Deactivated ${expiredSnapshot.docs.length} expired dishes`);
    } catch (error) {
      logger.error('❌ Error deactivating expired dishes:', error);
    }
  },
);

// --------------------------
// 🗺️ Location Data Migration - Phase 2A
// --------------------------

// --------------------------
// 🔄 Daily Quantity Refresh for Dishes
// Resets availableStock to dailyQuantity for dishes with isDaily == true
// Runs once per day at midnight UTC
// --------------------------
exports.refreshDailyDishes = onSchedule(
  'every day 00:00',
  async (event) => {
    try {
      const now = admin.firestore.Timestamp.now();
      const today = new Date().toISOString().slice(0, 10); // yyyy-MM-dd

      const dailyDishesSnapshot = await admin
          .firestore()
          .collection('dishes')
          .where('isDaily', '==', true)
          .where('isAvailable', '==', true)
          .get();

      if (dailyDishesSnapshot.empty) {
        logger.info('🔄 No daily dishes found to refresh');
        return;
      }

      const batch = admin.firestore().batch();
      let refreshed = 0;

      dailyDishesSnapshot.docs.forEach((doc) => {
        const data = doc.data();
        const dailyQuantity = data.dailyQuantity || 0;
        const lastRefreshDate = data.lastRefreshDate || '';

        // Skip if already refreshed today
        if (lastRefreshDate === today || dailyQuantity <= 0) return;

        // Check if not expired
        if (data.expirationDate && data.expirationDate.toDate() < new Date()) {
          return;
        }

        batch.update(doc.ref, {
          availableStock: dailyQuantity,
          stock: dailyQuantity,
          reservedCount: 0,
          isAvailable: true,
          lastRefreshDate: today,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        refreshed++;
      });

      if (refreshed > 0) {
        await batch.commit();
        logger.info(`🔄 ✅ Refreshed stock for ${refreshed} daily dishes`);
      } else {
        logger.info('🔄 All daily dishes already refreshed today');
      }
    } catch (error) {
      logger.error('🔄 ❌ Error refreshing daily dishes:', error);
    }
  },
);

// --------------------------
// 🗺️ Location Data Migration - Phase 2A
// --------------------------
exports.migrateLocationData = onRequest(async (req, res) => {
  try {
    logger.info("🚀 Starting location data migration...");

    let usersMigrated = 0;
    let usersSkipped = 0;
    let usersFailed = 0;
    let dishesMigrated = 0;
    let dishesSkipped = 0;
    let dishesFailed = 0;

    // Migrate Users Collection
    logger.info("📍 Migrating users collection...");
    // Support optional limit query param for dry-runs: ?limit=10
    const limitParam =
      parseInt(req.query.limit || req.body?.limit || "0", 10) || 0;
    const usersQuery =
      limitParam > 0 ?
        admin.firestore().collection("users").limit(limitParam) :
        admin.firestore().collection("users");
    const usersSnapshot = await usersQuery.get();

    for (const doc of usersSnapshot.docs) {
      try {
        const userData = doc.data();

        // Check if already migrated
        if (userData.city && userData.latitude && userData.longitude) {
          usersSkipped++;
          continue;
        }

        // Check if has old location data
        if (
          userData.location &&
          userData.location._latitude &&
          userData.location._longitude
        ) {
          // Old format: location: GeoPoint
          const updateData = {
            latitude: userData.location._latitude,
            longitude: userData.location._longitude,
            // Try to get city/postal from other fields if they exist
            ...(userData.cityName && { city: userData.cityName }),
            ...(userData.postalCode && { postalCode: userData.postalCode }),
            ...(userData.country && { country: userData.country }),
            // Keep old location field for 30 days for backwards compatibility
            locationMigrated: true,
            locationMigratedAt: new Date().toISOString(),
          };

          await doc.ref.update(updateData);
          usersMigrated++;
          logger.info(`✅ Migrated user: ${doc.id}`);
        } else {
          usersSkipped++;
        }
      } catch (error) {
        usersFailed++;
        logger.error(`❌ Failed to migrate user ${doc.id}:`, error);
      }
    }

    // Migrate Dishes Collection
    logger.info("🍽️ Migrating dishes collection...");
    const dishesQuery =
      limitParam > 0 ?
        admin.firestore().collection("dishes").limit(limitParam) :
        admin.firestore().collection("dishes");
    const dishesSnapshot = await dishesQuery.get();

    for (const doc of dishesSnapshot.docs) {
      try {
        const dishData = doc.data();

        // Check if already migrated
        if (dishData.city && dishData.latitude && dishData.longitude) {
          dishesSkipped++;
          continue;
        }

        // Check if has old location data
        if (
          dishData.location &&
          dishData.location._latitude &&
          dishData.location._longitude
        ) {
          const updateData = {
            latitude: dishData.location._latitude,
            longitude: dishData.location._longitude,
            ...(dishData.cityName && { city: dishData.cityName }),
            ...(dishData.postalCode && { postalCode: dishData.postalCode }),
            ...(dishData.country && { country: dishData.country }),
            locationMigrated: true,
            locationMigratedAt: new Date().toISOString(),
          };

          await doc.ref.update(updateData);
          dishesMigrated++;
          logger.info(`✅ Migrated dish: ${doc.id}`);
        } else {
          dishesSkipped++;
        }
      } catch (error) {
        dishesFailed++;
        logger.error(`❌ Failed to migrate dish ${doc.id}:`, error);
      }
    }

    const summary = {
      success: true,
      timestamp: new Date().toISOString(),
      users: {
        total: usersSnapshot.size,
        migrated: usersMigrated,
        skipped: usersSkipped,
        failed: usersFailed,
      },
      dishes: {
        total: dishesSnapshot.size,
        migrated: dishesMigrated,
        skipped: dishesSkipped,
        failed: dishesFailed,
      },
    };

    logger.info("✅ Location migration completed", summary);
    res.status(200).json(summary);
  } catch (error) {
    logger.error("❌ Location migration error:", error);
    res.status(500).json({
      success: false,
      error: error.message,
      timestamp: new Date().toISOString(),
    });
  }
});

// --------------------------
// 🧹 Cleanup Old Location Fields - Run after 30 days
// --------------------------
exports.cleanupOldLocationFields = onRequest(async (req, res) => {
  try {
    logger.info("🧹 Starting old location field cleanup...");

    let usersCleanedCount = 0;
    let dishesCleanedCount = 0;

    // Only cleanup documents migrated more than 30 days ago
    const thirtyDaysAgo = new Date();
    thirtyDaysAgo.setDate(thirtyDaysAgo.getDate() - 30);

    // Cleanup Users
    const usersSnapshot = await admin
        .firestore()
        .collection("users")
        .where("locationMigrated", "==", true)
        .get();

    for (const doc of usersSnapshot.docs) {
      const userData = doc.data();
      if (userData.locationMigratedAt) {
        const migratedDate = new Date(userData.locationMigratedAt);
        if (migratedDate < thirtyDaysAgo) {
          await doc.ref.update({
            location: admin.firestore.FieldValue.delete(),
          });
          usersCleanedCount++;
        }
      }
    }

    // Cleanup Dishes
    const dishesSnapshot = await admin
        .firestore()
        .collection("dishes")
        .where("locationMigrated", "==", true)
        .get();

    for (const doc of dishesSnapshot.docs) {
      const dishData = doc.data();
      if (dishData.locationMigratedAt) {
        const migratedDate = new Date(dishData.locationMigratedAt);
        if (migratedDate < thirtyDaysAgo) {
          await doc.ref.update({
            location: admin.firestore.FieldValue.delete(),
          });
          dishesCleanedCount++;
        }
      }
    }

    const summary = {
      success: true,
      timestamp: new Date().toISOString(),
      usersCleanedCount,
      dishesCleanedCount,
    };

    logger.info("✅ Old location fields cleaned up", summary);
    res.status(200).json(summary);
  } catch (error) {
    logger.error("❌ Cleanup error:", error);
    res.status(500).json({
      success: false,
      error: error.message,
    });
  }
});

// --------------------------
// 📍 PHASE 2B: ORDER LOCATION CREATION
// --------------------------
// Automatically creates OrderLocation document when order is confirmed
// Calculates distance and travel time between buyer and chef
exports.createOrderLocation = onDocumentWritten(
    "orders/{orderId}",
    async (event) => {
      const orderData = event.data?.after?.data();
      const previousData = event.data?.before?.data();

      // Only trigger on order confirmation
      if (!orderData || orderData.status !== "confirmed") {
        return null;
      }

      // Prevent duplicate execution
      if (previousData && previousData.status === "confirmed") {
        logger.info("Order already confirmed, skipping");
        return null;
      }

      const orderId = event.params.orderId;
      logger.info(`📍 Creating OrderLocation for order: ${orderId}`);

      try {
      // Get buyer's address
        const buyerDoc = await admin
            .firestore()
            .collection("users")
            .doc(orderData.customerId)
            .get();

        if (!buyerDoc.exists) {
          logger.error(`❌ Buyer not found: ${orderData.customerId}`);
          return null;
        }

        const buyerData = buyerDoc.data();
        const buyerAddress =
        buyerData.exactLocation ||
        buyerData.defaultAddress ||
        buyerData.location;

        if (!buyerAddress) {
          logger.error(
              `❌ Buyer address not found for user: ${orderData.customerId}`,
          );
          return null;
        }

        // Get chef's address from dish
        const dishDoc = await admin
            .firestore()
            .collection("dishes")
            .doc(orderData.dishId)
            .get();

        if (!dishDoc.exists) {
          logger.error(`❌ Dish not found: ${orderData.dishId}`);
          return null;
        }

        const dishData = dishDoc.data();
        const chefAddress = dishData.exactLocation || dishData.location;

        if (!chefAddress) {
          logger.error(`❌ Chef address not found for dish: ${orderData.dishId}`);
          return null;
        }

        // Calculate distance using Haversine formula
        const distance = calculateDistance(
            buyerAddress.coordinates || buyerAddress,
            chefAddress.coordinates || chefAddress,
        );

        // Estimate travel time (assume 30 km/h urban speed)
        const travelTimeMinutes = (distance / 30) * 60;

        // Create OrderLocation document
        const orderLocation = {
          orderId: orderId,
          buyerId: orderData.customerId,
          chefId: orderData.chefId || dishData.chefId,
          buyerAddress: normalizeAddress(buyerAddress),
          buyerPhone: buyerData.phone || null,
          buyerDeliveryInstructions: buyerAddress.additionalInfo || null,
          chefAddress: normalizeAddress(chefAddress),
          chefPhone: buyerData.phone || null,
          chefLocationInstructions: chefAddress.additionalInfo || null,
          distanceKm: distance,
          estimatedTravelTimeMinutes: travelTimeMinutes,
          deliveryMethod: orderData.deliveryMethod || "delivery",
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          status: "pending",
          buyerLocationShared: true,
          chefLocationShared: true,
          locationSharedAt: admin.firestore.FieldValue.serverTimestamp(),
        };

        await admin
            .firestore()
            .collection("orderLocations")
            .doc(orderId)
            .set(orderLocation);

        logger.info(
            `✅ OrderLocation created for order: ${orderId}, distance: ${distance.toFixed(
                2,
            )}km`,
        );
        return orderLocation;
      } catch (error) {
        logger.error(`❌ Error creating OrderLocation: ${error.message}`);
        return null;
      }
    },
);

// --------------------------
// 📍 VALIDATE DELIVERY FEASIBILITY
// --------------------------
// Callable function to check if delivery is feasible before order placement
exports.validateDeliveryFeasibility = onCall(async (request) => {
  const { dishId, userId } = request.data;

  if (!dishId || !userId) {
    throw new functions.https.HttpsError(
        "invalid-argument",
        "dishId and userId are required",
    );
  }

  try {
    // Get buyer's location
    const userDoc = await admin
        .firestore()
        .collection("users")
        .doc(userId)
        .get();

    if (!userDoc.exists) {
      throw new functions.https.HttpsError("not-found", "User not found");
    }

    const userData = userDoc.data();
    const buyerLocation =
      userData.exactLocation || userData.defaultAddress || userData.location;

    if (!buyerLocation) {
      throw new functions.https.HttpsError(
          "failed-precondition",
          "User location not set",
      );
    }

    // Get dish location
    const dishDoc = await admin
        .firestore()
        .collection("dishes")
        .doc(dishId)
        .get();

    if (!dishDoc.exists) {
      throw new functions.https.HttpsError("not-found", "Dish not found");
    }

    const dishData = dishDoc.data();
    const dishLocation = dishData.exactLocation || dishData.location;

    if (!dishLocation) {
      throw new functions.https.HttpsError(
          "failed-precondition",
          "Dish location not set",
      );
    }

    // Calculate distance
    const distance = calculateDistance(
        buyerLocation.coordinates || buyerLocation,
        dishLocation.coordinates || dishLocation,
    );

    // Define feasibility thresholds
    const maxDeliveryDistance = 50; // km
    const optimalDistance = 10; // km

    let isFeasible = true;
    let message = "";
    let category = "";

    if (distance <= optimalDistance) {
      message = "Great! This dish is nearby";
      category = "optimal";
    } else if (distance <= maxDeliveryDistance) {
      message = "Delivery available (longer distance)";
      category = "acceptable";
    } else {
      isFeasible = false;
      message = `Too far for delivery (${distance.toFixed(1)} km)`;
      category = "too_far";
    }

    const travelTimeMinutes = (distance / 30) * 60;

    return {
      isFeasible,
      message,
      category,
      distanceKm: distance,
      estimatedTravelTimeMinutes: travelTimeMinutes,
      distanceFormatted:
        distance < 1 ?
          `${(distance * 1000).toFixed(0)} m` :
          `${distance.toFixed(1)} km`,
      travelTimeFormatted:
        travelTimeMinutes < 60 ?
          `${travelTimeMinutes.toFixed(0)} min` :
          `${(travelTimeMinutes / 60).toFixed(1)} h`,
    };
  } catch (error) {
    logger.error(`❌ Error validating delivery: ${error.message}`);
    throw new functions.https.HttpsError("internal", error.message);
  }
});

// --------------------------
// 🛠️ HELPER FUNCTIONS
// --------------------------

/**
 * Calculate distance between two points using Haversine formula
 * @param {Object} point1 - {latitude, longitude} or GeoPoint
 * @param {Object} point2 - {latitude, longitude} or GeoPoint
 * @return {number} Distance in kilometers
 */
function calculateDistance(point1, point2) {
  // Extract coordinates
  const lat1 = point1.latitude || point1._latitude || point1.lat || 0;
  const lng1 = point1.longitude || point1._longitude || point1.lng || 0;
  const lat2 = point2.latitude || point2._latitude || point2.lat || 0;
  const lng2 = point2.longitude || point2._longitude || point2.lng || 0;

  const earthRadiusKm = 6371;

  const dLat = degreesToRadians(lat2 - lat1);
  const dLng = degreesToRadians(lng2 - lng1);

  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(degreesToRadians(lat1)) *
      Math.cos(degreesToRadians(lat2)) *
      Math.sin(dLng / 2) *
      Math.sin(dLng / 2);

  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));

  return earthRadiusKm * c;
}

/**
 * Convert degrees to radians
 * @param {number} degrees
 * @return {number} radians
 */
function degreesToRadians(degrees) {
  return degrees * (Math.PI / 180);
}

/**
 * Normalize address object for storage
 * @param {Object} address - Address data
 * @return {Object} Normalized address
 */
function normalizeAddress(address) {
  if (!address) return null;

  // If it's already a structured address
  if (address.city && address.streetName) {
    return address;
  }

  // If it's a GeoPoint or coordinates object
  if (address.latitude || address._latitude) {
    return {
      coordinates: new admin.firestore.GeoPoint(
          address.latitude || address._latitude || 0,
          address.longitude || address._longitude || 0,
      ),
      city: address.city || "",
      streetName: address.street || address.streetName || "",
      buildingNumber: address.buildingNumber || "",
      formattedAddress:
        address.formattedAddress || address.formatted || "Address",
    };
  }

  // Fallback
  return address;
}

// ---------------------------------------------------
// 📊 Update Chef Order Statistics (Exclude Cancelled Orders)
/**
 * Update chef statistics when order status changes
 * Ensures cancelled orders don't count toward completion stats
 */
// ---------------------------------------------------
// 📊 Update Chef Order Statistics (Exclude Cancelled Orders)
// ---------------------------------------------------

/**
 * Recalculates statistics for a given chef
 * @param {string} chefId - The ID of the chef to update
 */
async function recalculateChefStats(chefId) {
  if (!chefId) {
    logger.warn("Order has no chefId, skipping stats update");
    return;
  }

  try {
    // Query all orders for this chef
    const ordersSnapshot = await admin
        .firestore()
        .collection("orders")
        .where("chefId", "==", chefId)
        .get();

    let totalOrders = 0;
    let completedOrders = 0;
    let pendingOrders = 0;
    let preparingOrders = 0;
    let readyOrders = 0;

    ordersSnapshot.forEach((doc) => {
      const orderData = doc.data();
      const status = orderData.status;

      // Don't count cancelled, declined, or expired orders in the total
      if (!["cancelled", "declined", "expired"].includes(status)) {
        totalOrders++;

        switch (status) {
          case "completed":
            completedOrders++;
            break;
          case "pending":
          case "paid": // Count paid as pending for stats
            pendingOrders++;
            break;
          case "preparing":
            preparingOrders++;
            break;
          case "ready":
            readyOrders++;
            break;
        }
      }
    });

    // Calculate completion rate (only from non-cancelled orders)
    const completionRate =
      totalOrders > 0 ? Math.round((completedOrders / totalOrders) * 100) : 0;

    // Update chef user document
    await admin.firestore().collection("users").doc(chefId).update({
      totalOrders: totalOrders,
      completedOrders: completedOrders,
      pendingOrders: pendingOrders,
      preparingOrders: preparingOrders,
      readyOrders: readyOrders,
      completionRate: completionRate,
      statsLastUpdated: admin.firestore.FieldValue.serverTimestamp(),
    });

    logger.info(
        `✅ Updated stats for chef ${chefId}: ` +
        `Total: ${totalOrders}, Completed: ${completedOrders}, ` +
        `Completion Rate: ${completionRate}%`,
    );
  } catch (error) {
    logger.error(`Error updating chef stats: ${error}`);
  }
}

/**
 * Recalculates total earnings for a given chef
 * @param {string} chefId - The ID of the chef to update
 */
async function recalculateChefEarnings(chefId) {
  if (!chefId) return;
  try {
    const completedOrdersSnapshot = await admin.firestore()
        .collection("orders")
        .where("chefId", "==", chefId)
        .where("status", "==", "completed")
        .get();

    let totalEarnings = 0;
    completedOrdersSnapshot.forEach((doc) => {
      totalEarnings += (doc.data().totalPrice || 0);
    });

    await admin.firestore().collection("users").doc(chefId).update({
      totalEarnings: totalEarnings,
      earningsLastUpdated: admin.firestore.FieldValue.serverTimestamp(),
    });

    logger.info(`✅ Updated earnings for chef ${chefId}: ${totalEarnings}`);
  } catch (error) {
    logger.error(`❌ Error recalculating chef earnings: ${error}`);
  }
}

/**
 * Trigger update on order update
 */
exports.updateChefOrderStatsOnUpdate = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      const beforeData = event.data.before.data();
      const afterData = event.data.after.data();

      // Only proceed if status changed
      if (!beforeData || !afterData || beforeData.status === afterData.status) {
        return null;
      }

      await recalculateChefStats(afterData.chefId);
      return null;
    },
);

/**
 * Trigger update on order creation
 */
exports.updateChefOrderStatsOnCreate = onDocumentCreated(
    "orders/{orderId}",
    async (event) => {
      const orderData = event.data.data();
      if (!orderData) return null;

      await recalculateChefStats(orderData.chefId);
      return null;
    },
);

// ---------------------------------------------------
// ⭐️ Ratings & Reviews Aggregation
// ---------------------------------------------------

/**
 * Recalculates the average rating for a dish.
 * @param {string} dishId - The ID of the dish to recalculate rating for
 */
async function recalculateDishRating(dishId) {
  if (!dishId) return;
  try {
    const reviewsSnapshot = await admin.firestore()
        .collection("reviews")
        .where("dishId", "==", dishId)
        .get();

    let totalRating = 0;
    const reviewCount = reviewsSnapshot.size;

    reviewsSnapshot.forEach((doc) => {
      totalRating += (doc.data().rating || 0);
    });

    const averageRating = reviewCount > 0 ? (totalRating / reviewCount) : 0;

    await admin.firestore().collection("dishes").doc(dishId).update({
      ratingsCount: reviewCount,
      ratingsAverage: averageRating,
    });

    logger.info(`✅ Aggregated rating for dish ${dishId}: ${averageRating} (${reviewCount} reviews)`);
  } catch (error) {
    logger.error(`❌ Error recalculating dish rating: ${error}`);
  }
}

/**
 * Recalculates the average rating for a chef.
 * @param {string} chefId - The ID of the chef to recalculate rating for
 */
async function recalculateChefRating(chefId) {
  if (!chefId) return;
  try {
    const reviewsSnapshot = await admin.firestore()
        .collection("reviews")
        .where("chefId", "==", chefId)
        .get();

    let totalRating = 0;
    const reviewCount = reviewsSnapshot.size;

    reviewsSnapshot.forEach((doc) => {
      totalRating += (doc.data().rating || 0);
    });

    const averageRating = reviewCount > 0 ? (totalRating / reviewCount) : 0;

    await admin.firestore().collection("users").doc(chefId).update({
      reviewCount: reviewCount,
      rating: averageRating,
    });

    logger.info(`✅ Aggregated rating for chef ${chefId}: ${averageRating} (${reviewCount} reviews)`);
  } catch (error) {
    logger.error(`❌ Error recalculating chef rating: ${error}`);
  }
}

/**
 * Trigger aggregation when a new review is created.
 */
exports.onReviewCreated = onDocumentCreated(
    "reviews/{reviewId}",
    async (event) => {
      const reviewData = event.data.data();
      if (!reviewData) return null;

      const { dishId, chefId } = reviewData;

      await Promise.all([
        recalculateDishRating(dishId),
        recalculateChefRating(chefId),
      ]);

      return null;
    },
);

// ========================================
// 🗑️ AUTO-DELETE EXPIRED DISHES
// ========================================

/**
 * Scheduled function to automatically delete expired dishes.
 * Runs every hour to clean up dishes that have passed their expiration date.
 * Schedule: every 1 hour
 */
exports.deleteExpiredDishes = onSchedule("every 60 minutes", async (event) => {
  try {
    logger.info("🗑️ Starting expired dishes cleanup...");

    const now = admin.firestore.Timestamp.now();

    // Query for dishes where expirationDate has passed
    const expiredDishesSnapshot = await admin.firestore()
        .collection("dishes")
        .where("expirationDate", "<=", now)
        .where("status", "==", "active") // Only delete active dishes
        .get();

    if (expiredDishesSnapshot.empty) {
      logger.info("✅ No expired dishes found");
      return null;
    }

    const batch = admin.firestore().batch();
    let deletedCount = 0;

    expiredDishesSnapshot.forEach((doc) => {
      const dishData = doc.data();
      logger.info(`🗑️ Deleting expired dish: ${doc.id} - ${dishData.title || "Unknown"}`);

      // Update status to 'expired' instead of hard deleting
      // This preserves dish data for order history
      batch.update(doc.ref, {
        status: "expired",
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      deletedCount++;
    });

    await batch.commit();
    logger.info(`✅ Successfully marked ${deletedCount} dishes as expired`);

    return null;
  } catch (error) {
    logger.error(`❌ Error deleting expired dishes: ${error.message}`);
    throw error;
  }
});

/**
 * Manual callable function to delete a specific expired dish
 */
// Admin dashboard: return a business document (ID, registrations) so
// reviewers can open it without relying on Storage cross-service rules.
exports.adminGetBusinessDocument = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) {
    throw new functions.https.HttpsError("unauthenticated", "Sign in first.");
  }
  const adminDoc = await admin.firestore().collection("admins").doc(uid).get();
  if (!adminDoc.exists) {
    throw new functions.https.HttpsError("permission-denied", "Admins only.");
  }
  const path = String((request.data && request.data.path) || "");
  if (!/^business_documents\/[^/]+\/[^/]+$/.test(path)) {
    throw new functions.https.HttpsError("invalid-argument", "Bad path.");
  }
  const file = admin.storage().bucket().file(path);
  const [exists] = await file.exists();
  if (!exists) {
    throw new functions.https.HttpsError("not-found", "File not found.");
  }
  const [meta] = await file.getMetadata();
  if (Number(meta.size || 0) > 8 * 1024 * 1024) {
    throw new functions.https.HttpsError("out-of-range", "File too large.");
  }
  const [buf] = await file.download();
  return {
    contentType: meta.contentType || "application/octet-stream",
    data: buf.toString("base64"),
  };
});

exports.deleteExpiredDish = onCall(async (request) => {
  try {
    const { dishId } = request.data;

    if (!dishId) {
      throw new Error("Dish ID is required");
    }

    const dishDoc = await admin.firestore()
        .collection("dishes")
        .doc(dishId)
        .get();

    if (!dishDoc.exists) {
      throw new Error("Dish not found");
    }

    const dishData = dishDoc.data();
    const now = admin.firestore.Timestamp.now();

    // Check if dish is actually expired
    if (dishData.expirationDate && dishData.expirationDate <= now) {
      await dishDoc.ref.update({
        status: "expired",
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      logger.info(`✅ Marked dish ${dishId} as expired`);
      return { success: true, message: "Dish marked as expired" };
    } else {
      throw new Error("Dish has not expired yet");
    }
  } catch (error) {
    logger.error(`❌ Error in deleteExpiredDish: ${error.message}`);
    throw new Error(error.message);
  }
});

// --------------------------
// 🍽 RESERVATION STOCK VALIDATION - SERVER-SIDE SAFEGUARD
// --------------------------
/**
 * Triggered when a reservation is created.
 * Double-checks that dish stock is consistent and rolls back if stock would go negative.
 * This is a server-side safeguard to prevent race conditions and data corruption.
 */
exports.onReservationCreate = onDocumentCreated(
    "reservations/{reservationId}",
    async (event) => {
      try {
        const reservationData = event.data.data();
        const reservationId = event.params.reservationId;

        if (!reservationData) {
          logger.log("❌ No reservation data exists");
          return null;
        }

        const { dishId, quantity, status } = reservationData;

        // Only process pending reservations (ignore cancelled/declined ones)
        if (status !== "pending") {
          logger.log(`⏭️ Skipping non-pending reservation: ${status}`);
          return null;
        }

        if (!dishId || !quantity) {
          logger.log("❌ Missing dishId or quantity in reservation");
          return null;
        }

        logger.info(`🔍 Validating stock for reservation ${reservationId}, dish ${dishId}`);

        // Get dish document
        const dishDoc = await admin.firestore().collection("dishes").doc(dishId).get();
        if (!dishDoc.exists) {
          logger.error(`❌ Dish ${dishId} not found for reservation ${reservationId}`);
          // Could roll back reservation here if needed
          return null;
        }

        const dishData = dishDoc.data();
        
        // CRITICAL: Handle missing availableStock field by falling back to stock
        // This ensures compatibility with older dish documents
        let currentStock = 0;
        if (dishData.availableStock !== undefined && dishData.availableStock !== null) {
          currentStock = dishData.availableStock;
        } else if (dishData.stock !== undefined && dishData.stock !== null) {
          currentStock = dishData.stock;
        } else if (dishData.quantityAvailable !== undefined && dishData.quantityAvailable !== null) {
          currentStock = dishData.quantityAvailable;
        } else {
          logger.warn(`⚠️ Dish ${dishId} has no stock field, skipping validation`);
          return null;
        }

        // Check if stock went negative (shouldn't happen with transaction, but catch edge cases)
        if (currentStock < 0) {
          logger.error(`❌ Stock negative for dish ${dishId}: ${currentStock}`);
          
          // Roll back: Delete the reservation and restore stock
          try {
            await admin.firestore().collection("reservations").doc(reservationId).delete();
            logger.info(`🗑️ Deleted invalid reservation ${reservationId}`);
            
            // Restore stock to previous value (we need to calculate what it was before)
            // Since we don't have the old value, we'll increment by the reserved quantity
            await admin.firestore().collection("dishes").doc(dishId).update({
              availableStock: admin.firestore.FieldValue.increment(quantity),
              stock: admin.firestore.FieldValue.increment(quantity),
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            logger.info(`✅ Restored stock for dish ${dishId} (+${quantity})`);
          } catch (rollbackError) {
            logger.error(`❌ Failed to roll back invalid reservation ${reservationId}:`, rollbackError);
          }
          
          return null;
        }

        // Additional check: ensure stock is reasonable (not too low compared to quantity)
        // This helps detect partial updates or race conditions
        if (currentStock < quantity) {
          logger.warn(`⚠️ Stock ${currentStock} less than reserved quantity ${quantity} for dish ${dishId}`);
          
          // This could happen if multiple reservations were created simultaneously
          // We should cancel this reservation to prevent overselling
          try {
            await admin.firestore().collection("reservations").doc(reservationId).delete();
            logger.info(`🗑️ Deleted overbooked reservation ${reservationId} (stock: ${currentStock}, quantity: ${quantity})`);
            
            // Restore stock (in case it was already decremented)
            await admin.firestore().collection("dishes").doc(dishId).update({
              availableStock: admin.firestore.FieldValue.increment(quantity),
              stock: admin.firestore.FieldValue.increment(quantity),
              updatedAt: admin.firestore.FieldValue.serverTimestamp(),
            });
            logger.info(`✅ Restored stock for dish ${dishId} (+${quantity})`);
          } catch (rollbackError) {
            logger.error(`❌ Failed to roll back overbooked reservation ${reservationId}:`, rollbackError);
          }
          
          return null;
        }

        logger.info(`✅ Stock validation passed for reservation ${reservationId}`);
        return null;
      } catch (error) {
        logger.error(`❌ onReservationCreate error:`, error);
        // Don't throw - allow the reservation to exist even if validation fails
        // The error is logged for investigation
        return null;
      }
    },
);

/**
 * Triggered when a reservation status is updated to 'cancelled'.
 * Verifies stock consistency and sends notification to the other party.
 */
exports.onReservationCancelled = onDocumentUpdated(
    "reservations/{reservationId}",
    async (event) => {
      try {
        const reservationData = event.data.after.data();
        const reservationId = event.params.reservationId;
        
        if (!reservationData) {
          logger.log("❌ No reservation data after update");
          return null;
        }
        
        const { status, dishId, quantity, cancelledBy, cancellationReason, chefId, customerId, dishName, customerName, chefName } = reservationData;
        
        // Only process if status changed to 'cancelled'
        if (status !== "cancelled") {
          logger.log(`⏭️ Skipping non-cancelled status: ${status}`);
          return null;
        }
        
        if (!dishId || !quantity) {
          logger.log("❌ Missing dishId or quantity in cancelled reservation");
          return null;
        }
        
        logger.info(`🔍 Processing cancellation for reservation ${reservationId}, dish ${dishId}`);
        
        // Double-check stock consistency: verify dish.availableStock >= 0 after restoration
        try {
          const dishDoc = await admin.firestore().collection("dishes").doc(dishId).get();
          if (dishDoc.exists) {
            const dishData = dishDoc.data();
            let currentStock = 0;
            
            if (dishData.availableStock !== undefined && dishData.availableStock !== null) {
              currentStock = dishData.availableStock;
            } else if (dishData.stock !== undefined && dishData.stock !== null) {
              currentStock = dishData.stock;
            } else if (dishData.quantityAvailable !== undefined && dishData.quantityAvailable !== null) {
              currentStock = dishData.quantityAvailable;
            }
            
            if (currentStock < 0) {
              logger.error(`❌ Stock negative after cancellation for dish ${dishId}: ${currentStock}`);
              
              // Attempt to fix: restore the quantity again
              await admin.firestore().collection("dishes").doc(dishId).update({
                availableStock: admin.firestore.FieldValue.increment(quantity),
                stock: admin.firestore.FieldValue.increment(quantity),
                updatedAt: admin.firestore.FieldValue.serverTimestamp(),
              });
              logger.info(`✅ Fixed stock for dish ${dishId} (+${quantity})`);
            } else {
              logger.info(`✅ Stock consistency verified for dish ${dishId}: ${currentStock}`);
            }
          } else {
            logger.warn(`⚠️ Dish ${dishId} not found after cancellation`);
          }
        } catch (stockCheckError) {
          logger.error(`❌ Stock check failed for dish ${dishId}:`, stockCheckError);
        }
        
        // Send push notification to the other party
        let recipientId = null;
        let notificationType = null;
        let reasonText = cancellationReason || "";
        
        if (cancelledBy === "chef" && customerId) {
          // Chef cancelled, notify consumer
          recipientId = customerId;
          notificationType = "order_cancelled_by_chef";
        } else if (cancelledBy === "consumer" && chefId) {
          // Consumer cancelled, notify chef
          recipientId = chefId;
          notificationType = "order_cancelled_by_customer";
        }
        
        if (recipientId && notificationType) {
          try {
            // Get recipient's FCM token
            const userDoc = await admin.firestore().collection("users").doc(recipientId).get();
            if (userDoc.exists) {
              const userData = userDoc.data();
              const fcmToken = userData.fcmToken;
              
              if (fcmToken) {
                // Build notification message
                const cT = ORDER_CANCEL_TEXT[userLang(userData)];
                const title = cT.title;
                const body = cancelledBy === "chef" ?
                  cT.chef(dishName, reasonText) :
                  cT.consumer(dishName, reasonText);
                
                const message = {
                  token: fcmToken,
                  notification: {
                    title: title,
                    body: body,
                  },
                  data: {
                    notificationType: notificationType,
                    reservationId: reservationId,
                    dishId: dishId,
                    cancelledBy: cancelledBy,
                    click_action: "FLUTTER_NOTIFICATION_CLICK",
                  },
                  android: {
                    priority: "high",
                    notification: {
                      channelId: "odlua_channel",
                      sound: "default",
                      clickAction: "FLUTTER_NOTIFICATION_CLICK",
                      icon: "ic_notification",
                      color: "#FF6B35",
                    },
                  },
                  apns: {
                    payload: {
                      aps: {
                        alert: {
                          title: title,
                          body: body,
                        },
                        sound: "default",
                        badge: 1,
                      },
                    },
                  },
                };
                
                const response = await admin.messaging().send(message);
                logger.info(`✅ Cancellation notification sent to ${recipientId}: ${response}`);
              } else {
                logger.warn(`⚠️ No FCM token for user ${recipientId}`);
              }
            } else {
              logger.warn(`⚠️ User document not found for ${recipientId}`);
            }
          } catch (notificationError) {
            logger.error(`❌ Failed to send cancellation notification:`, notificationError);
          }
        } else {
          logger.warn(`⚠️ Could not determine notification recipient for cancellation`);
        }
        
        return null;
      } catch (error) {
        logger.error(`❌ onReservationCancelled error:`, error);
        return null;
      }
    },
);

/**
 * Atomically decrements dish stock and awards automatic thank-you heart
 * when a share/order is marked completed from either Chat or Dashboard.
 */
async function syncCompletedOrderServerSide({ orderId, chatId, orderData }) {
  if (!orderData || (orderData.status || "").toString().toLowerCase() !== "completed") {
    return;
  }

  const db = admin.firestore();
  const dishId = (orderData.dishId || orderData.dishID || "").toString();
  const portions = Math.max(1, Number(orderData.portions || orderData.quantity || 1) || 1);
  const cookId = (orderData.cookId || orderData.chefId || orderData.chefID || "").toString();
  const buyerId = (orderData.buyerId || orderData.customerId || orderData.userID || "").toString();
  const resolvedOrderId = orderId || (orderData.orderId || orderData.id || "").toString();
  const resolvedChatId = chatId || (orderData.chatId || "").toString();

  if (dishId && orderData.stockDecremented !== true) {
    try {
      const dishRef = db.collection("dishes").doc(dishId);
      await db.runTransaction(async (tx) => {
        const dishSnap = await tx.get(dishRef);
        if (!dishSnap.exists) return;
        const d = dishSnap.data() || {};
        const currentStock = Number(
            d.availableStock ?? d.stock ?? d.quantityAvailable ?? d.portions ?? 1,
        ) || 0;
        const newStock = Math.max(0, currentStock - portions);
        tx.update(dishRef, {
          availableStock: newStock,
          stock: newStock,
          quantityAvailable: newStock,
          portions: newStock,
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      });

      if (resolvedOrderId) {
        await db.collection("orders").doc(resolvedOrderId).set(
            { stockDecremented: true },
            { merge: true },
        );
      }
      if (resolvedChatId) {
        await db.collection("chats").doc(resolvedChatId).set(
            { activeOrder: { stockDecremented: true } },
            { merge: true },
        );
      }
    } catch (err) {
      logger.error("❌ syncCompletedOrderServerSide stock update error:", err);
    }
  }

  // Thank-you hearts are for Share (free / exchange) orders only.
  const isShareOrder = orderData.orderType === "share" || orderData.type === "share";
  if (cookId && isShareOrder && orderData.hasSentHeart !== true) {
    try {
      const keyId = resolvedOrderId || resolvedChatId;
      const senderId = (buyerId && buyerId !== cookId) ? buyerId : "order";
      const reviewDocId = `heart_order_${keyId}_${senderId}`;
      const reviewRef = db.collection("reviews").doc(reviewDocId);

      await db.runTransaction(async (tx) => {
        const reviewSnap = await tx.get(reviewRef);
        if (reviewSnap.exists) return;
        tx.set(reviewRef, {
          type: "heart_thanks",
          chefId: cookId,
          userID: senderId === "order" ? cookId : senderId,
          senderId: senderId,
          orderId: keyId,
          chatId: resolvedChatId,
          syncedToUser: true,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
        tx.set(db.collection("users").doc(cookId), {
          heartsCount: admin.firestore.FieldValue.increment(1),
          thanksCount: admin.firestore.FieldValue.increment(1),
          ...(senderId !== "order" ? { heartSenders: admin.firestore.FieldValue.arrayUnion(senderId) } : {}),
        }, { merge: true });
      });

      if (resolvedOrderId) {
        await db.collection("orders").doc(resolvedOrderId).set(
            { hasSentHeart: true },
            { merge: true },
        );
      }
      if (resolvedChatId) {
        await db.collection("chats").doc(resolvedChatId).set(
            { activeOrder: { hasSentHeart: true } },
            { merge: true },
        );
      }
    } catch (err) {
      logger.error("❌ syncCompletedOrderServerSide heart error:", err);
    }
  }
}

exports.onOrderCompletedSync = onDocumentUpdated(
    "orders/{orderId}",
    async (event) => {
      const beforeData = event.data.before.data();
      const afterData = event.data.after.data();
      if (!afterData || (afterData.status || "").toLowerCase() !== "completed") return null;
      if (beforeData && (beforeData.status || "").toLowerCase() === "completed" &&
          afterData.stockDecremented === true && afterData.hasSentHeart === true) {
        return null;
      }
      await syncCompletedOrderServerSide({
        orderId: event.params.orderId,
        chatId: afterData.chatId,
        orderData: afterData,
      });
      return null;
    },
);

exports.onChatOrderCompletedSync = onDocumentUpdated(
    "chats/{chatId}",
    async (event) => {
      const beforeOrder = event.data.before.data()?.activeOrder;
      const afterOrder = event.data.after.data()?.activeOrder;
      if (!afterOrder || (afterOrder.status || "").toLowerCase() !== "completed") return null;
      if (beforeOrder && (beforeOrder.status || "").toLowerCase() === "completed" &&
          afterOrder.stockDecremented === true && afterOrder.hasSentHeart === true) {
        return null;
      }
      await syncCompletedOrderServerSide({
        orderId: afterOrder.orderId || afterOrder.id,
        chatId: event.params.chatId,
        orderData: afterOrder,
      });
      return null;
    },
);

// ═══════════════════════════════════════════════════════════════
// 🛡️ Admin dashboard support (odlua-admin.web.app)
// ═══════════════════════════════════════════════════════════════

const APPLICATION_TEXT = {
  approved: {
    en: ["You're approved 🎉", "Your business is live on Odlua. Open the app to get started."],
    de: ["Du bist freigeschaltet 🎉", "Dein Geschäft ist jetzt auf Odlua. Öffne die App, um loszulegen."],
    fr: ["Vous êtes approuvé 🎉", "Votre commerce est sur Odlua. Ouvrez l'app pour commencer."],
    ar: ["تمت الموافقة 🎉", "نشاطك متاح الآن على Odlua. افتح التطبيق للبدء."],
  },
  rejected: {
    en: ["About your application", "We need a few changes. Open the app to see what to fix."],
    de: ["Zu deiner Anfrage", "Wir brauchen ein paar Änderungen. Öffne die App für Details."],
    fr: ["À propos de votre demande", "Quelques changements sont nécessaires. Ouvrez l'app pour les détails."],
    ar: ["بخصوص طلبك", "نحتاج بعض التعديلات. افتح التطبيق لمعرفة التفاصيل."],
  },
};

const EMAIL_TEXT = {
  approved: {
    en: {
      subject: "Your business is approved on Odlua 🎉",
      hi: "Hi {name},",
      lines: [
        "Great news: <b>{biz}</b> has been approved by the Odlua team.",
        "Open the Odlua app — your seller dashboard is ready. Add your dishes, " +
          "check your opening hours, then open your store when you're ready to take orders.",
      ],
      bye: "Welcome aboard,<br>The Odlua team",
    },
    de: {
      subject: "Dein Geschäft ist auf Odlua freigeschaltet 🎉",
      hi: "Hallo {name},",
      lines: [
        "Gute Nachrichten: <b>{biz}</b> wurde vom Odlua-Team freigeschaltet.",
        "Öffne die Odlua-App – dein Verkäufer-Dashboard ist bereit. Füge deine Gerichte hinzu, " +
          "prüfe deine Öffnungszeiten und öffne deinen Shop, wenn du Bestellungen annehmen möchtest.",
      ],
      bye: "Willkommen an Bord,<br>Dein Odlua-Team",
    },
    fr: {
      subject: "Votre commerce est approuvé sur Odlua 🎉",
      hi: "Bonjour {name},",
      lines: [
        "Bonne nouvelle : <b>{biz}</b> a été approuvé par l'équipe Odlua.",
        "Ouvrez l'app Odlua — votre tableau de bord vendeur est prêt. Ajoutez vos plats, " +
          "vérifiez vos horaires, puis ouvrez votre boutique quand vous êtes prêt à recevoir des commandes.",
      ],
      bye: "Bienvenue,<br>L'équipe Odlua",
    },
    ar: {
      subject: "تمت الموافقة على نشاطك في Odlua 🎉",
      hi: "مرحباً {name}،",
      lines: [
        "خبر سار: تمت موافقة فريق Odlua على <b>{biz}</b>.",
        "افتح تطبيق Odlua — لوحة البائع جاهزة. أضف أطباقك وتحقق من ساعات العمل، " +
          "ثم افتح متجرك عندما تكون مستعداً لاستقبال الطلبات.",
      ],
      bye: "أهلاً بك،<br>فريق Odlua",
    },
  },
  rejected: {
    en: {
      subject: "About your Odlua application",
      hi: "Hi {name},",
      lines: [
        "Thanks for applying with <b>{biz}</b>. Before we can approve it, we need a few changes.",
        "<b>What to fix:</b> {reason}",
        "Open the Odlua app, update your application and send it again — we'll review it quickly.",
      ],
      bye: "Thanks,<br>The Odlua team",
    },
    de: {
      subject: "Zu deiner Odlua-Anfrage",
      hi: "Hallo {name},",
      lines: [
        "Danke für deine Anfrage mit <b>{biz}</b>. Bevor wir sie freischalten, brauchen wir ein paar Änderungen.",
        "<b>Was zu ändern ist:</b> {reason}",
        "Öffne die Odlua-App, aktualisiere deine Anfrage und sende sie erneut – wir prüfen sie schnell.",
      ],
      bye: "Danke,<br>Dein Odlua-Team",
    },
    fr: {
      subject: "À propos de votre demande Odlua",
      hi: "Bonjour {name},",
      lines: [
        "Merci pour votre demande avec <b>{biz}</b>. Avant de l'approuver, quelques changements sont nécessaires.",
        "<b>À corriger :</b> {reason}",
        "Ouvrez l'app Odlua, mettez à jour votre demande et renvoyez-la — nous la vérifierons rapidement.",
      ],
      bye: "Merci,<br>L'équipe Odlua",
    },
    ar: {
      subject: "بخصوص طلبك في Odlua",
      hi: "مرحباً {name}،",
      lines: [
        "شكراً لتقديم طلب <b>{biz}</b>. قبل الموافقة نحتاج إلى بعض التعديلات.",
        "<b>المطلوب تعديله:</b> {reason}",
        "افتح تطبيق Odlua، حدّث طلبك وأرسله مجدداً — سنراجعه بسرعة.",
      ],
      bye: "شكراً،<br>فريق Odlua",
    },
  },
};

const escapeHtml = (s) => String(s || "").replace(/[&<>"']/g, (c) => ({
  "&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;",
}[c]));

let mailTransport = null;
/**
 * Gmail SMTP transport. Needs MAIL_USER and MAIL_PASS (a Gmail App Password)
 * in functions/.env (git-ignored). Returns null if not configured.
 * @return {object|null}
 */
function getMailTransport() {
  if (mailTransport) return mailTransport;
  const user = process.env.MAIL_USER;
  const pass = process.env.MAIL_PASS;
  if (!user || !pass) return null;
  const nodemailer = require("nodemailer");
  mailTransport = nodemailer.createTransport({
    service: "gmail",
    auth: { user, pass: pass.replace(/\s+/g, "") },
  });
  return mailTransport;
}

/**
 * Emails the applicant about the approve / reject decision.
 * @param {string} uid
 * @param {object} user users/{uid} data
 * @param {object} app business_applications/{uid} data
 * @param {string} status approved | rejected
 * @param {string} lang en | de | fr | ar
 */
async function sendDecisionEmail(uid, user, app, status, lang) {
  const transport = getMailTransport();
  if (!transport) {
    logger.warn("MAIL_USER / MAIL_PASS not set; skipping decision email.");
    return;
  }
  let to = String(user.email || app.email || "").trim();
  if (!to) {
    try {
      to = (await admin.auth().getUser(uid)).email || "";
    } catch (_) {
      to = "";
    }
  }
  if (!to) {
    logger.info(`No email for ${uid}; skipping decision email.`);
    return;
  }
  const t = EMAIL_TEXT[status][lang] || EMAIL_TEXT[status].en;
  const vars = {
    name: escapeHtml(user.name || user.firstName || user.username || app.businessName || ""),
    biz: escapeHtml(app.businessName || "Odlua"),
    reason: escapeHtml(app.rejectionReason || "—"),
  };
  const fill = (s) => s.replace(/\{(\w+)\}/g, (_, k) => vars[k] ?? "");
  const rtl = lang === "ar";
  const html = `<!doctype html><html dir="${rtl ? "rtl" : "ltr"}"><body style="margin:0;background:#F6F0E4;font-family:Arial,Helvetica,sans-serif;color:#1B3A2D">
<table width="100%" cellpadding="0" cellspacing="0" style="padding:24px 12px"><tr><td align="center">
<table width="100%" cellpadding="0" cellspacing="0" style="max-width:560px;background:#FFFDF8;border-radius:16px;overflow:hidden">
<tr><td style="background:#1B3A2D;color:#F6F0E4;padding:20px 28px;font-size:24px;font-weight:bold">Odlua</td></tr>
<tr><td style="padding:28px;font-size:15px;line-height:1.6;text-align:${rtl ? "right" : "left"}">
<p style="margin:0 0 14px">${fill(t.hi)}</p>
${t.lines.map((l) => `<p style="margin:0 0 14px">${fill(l)}</p>`).join("")}
<p style="margin:22px 0 0">${t.bye}</p>
</td></tr></table></td></tr></table></body></html>`;
  const text = [t.hi, ...t.lines, t.bye]
      .map((l) => fill(l).replace(/<br>/g, "\n").replace(/<[^>]+>/g, ""))
      .join("\n\n");
  try {
    await transport.sendMail({
      from: `"Odlua" <${process.env.MAIL_USER}>`,
      to,
      subject: fill(t.subject),
      text,
      html,
    });
    logger.info(`Decision email (${status}) sent to ${uid}`);
  } catch (e) {
    logger.warn(`Decision email failed for ${uid}: ${e.message}`);
  }
}

/**
 * When the Odlua team approves / rejects an application:
 *  - approved: publish the business on the user's profile (same fields the
 *    app writes as a fallback) so the seller dashboard appears right away.
 *  - both: push notification in the user's language.
 */
exports.onBusinessApplicationDecision = onDocumentUpdated(
    "business_applications/{uid}",
    async (event) => {
      const before = event.data.before.data() || { };
      const after = event.data.after.data() || { };
      const status = after.status;
      if (before.status === status) return;
      if (status !== "approved" && status !== "rejected") return;

      const uid = event.params.uid;
      const db = admin.firestore();
      const userRef = db.doc(`users/${uid}`);
      const userSnap = await userRef.get();
      const user = userSnap.data() || { };

      if (status === "approved" && user.businessApplicationSynced !== true) {
        const days = Array.isArray(after.openDays) ? after.openDays : [];
        const cuisines = Array.isArray(after.cuisines) ? after.cuisines : [];
        // One identity: the account now shows as the business everywhere
        // (name + logo). The person's own name is kept in ownerName.
        const bizName = String(after.businessName || "").trim();
        const logo = user.image || user.profileImage || "";
        await userRef.set({
          userType: "seller",
          ...(bizName ? {
            ownerName: user.ownerName || user.name || "",
            name: bizName,
            displayName: bizName,
          } : {}),
          ...(logo ? { photoURL: logo } : {}),
          isChef: admin.firestore.FieldValue.delete(),
          isSeller: admin.firestore.FieldValue.delete(),
          chefStatus: admin.firestore.FieldValue.delete(),
          businessPillar: after.pillar || "taste",
          businessType: after.businessType || "cultural_restaurant",
          businessName: after.businessName || "",
          chefName: after.businessName || "",
          cuisine: cuisines[0] || null,
          cuisines,
          pickupAddress: after.address || null,
          offersPickup: after.pickup !== false,
          offersDelivery: after.delivery === true,
          deliveryRadiusKm: after.deliveryRadiusKm || 5,
          deliveryFee: after.deliveryFee || 0,
          minOrder: after.minOrder || 0,
          openDays: days,
          openFrom: after.openFrom || "",
          openTo: after.openTo || "",
          operatingSchedule: days.join(", "),
          acceptedPayments: after.payments || [],
          isVerified: true,
          businessApproved: true,
          businessApplicationSynced: true,
          acceptingOrders: false,
          storeStatus: "paused",
          followHours: true,
          businessApprovedAt: admin.firestore.FieldValue.serverTimestamp(),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        logger.info(`Business approved and published for ${uid}`);
      }

      // Declined after being approved: take the seller dashboard away so a
      // later approval publishes the page again.
      if (status === "rejected" && (user.businessApproved === true || before.status === "approved")) {
        await userRef.set({
          userType: "customer",
          ...(user.ownerName ? { name: user.ownerName, displayName: user.ownerName } : {}),
          isChef: admin.firestore.FieldValue.delete(),
          isSeller: admin.firestore.FieldValue.delete(),
          chefStatus: admin.firestore.FieldValue.delete(),
          isVerified: false,
          businessApproved: false,
          businessApplicationSynced: false,
          acceptingOrders: false,
          storeStatus: "paused",
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        }, { merge: true });
        logger.info(`Business approval revoked for ${uid}`);
      }

      const lang = String(user.language || user.languageCode || "en").slice(0, 2);
      const texts = APPLICATION_TEXT[status];
      const [title, body] = texts[lang] || texts.en;

      await sendDecisionEmail(uid, user, after, status, lang);

      const tokens = [...new Set([
        user.fcmToken,
        ...(Array.isArray(user.fcmTokens) ? user.fcmTokens : []),
      ].filter((t) => typeof t === "string" && t.length > 0))];
      if (tokens.length === 0) {
        logger.info(`No FCM token for ${uid}; skipping decision push.`);
        return;
      }
      try {
        const res = await admin.messaging().sendEachForMulticast({
          tokens,
          notification: { title, body },
          data: {
            type: "business_application",
            status,
            title,
            body,
            click_action: "FLUTTER_NOTIFICATION_CLICK",
          },
          android: {
            priority: "high",
            notification: {
              channelId: "odlua_channel",
              sound: "default",
              clickAction: "FLUTTER_NOTIFICATION_CLICK",
              icon: "ic_notification",
              color: "#173B2F",
              tag: "business_application",
            },
          },
          apns: {
            headers: { "apns-priority": "10", "apns-push-type": "alert" },
            payload: { aps: { alert: { title, body }, sound: "default" } },
          },
        });
        const dead = [];
        res.responses.forEach((r, i) => {
          if (!r.success) {
            logger.warn(`Decision push to token ${i} failed: ${r.error && r.error.code}`);
            const code = r.error && r.error.code;
            if (code === "messaging/registration-token-not-registered" ||
                code === "messaging/invalid-registration-token") dead.push(tokens[i]);
          }
        });
        logger.info(`Decision push for ${uid}: ${res.successCount}/${tokens.length} delivered`);
        if (dead.length) {
          await userRef.update({ fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) });
        }
      } catch (e) {
        logger.warn(`Decision push failed for ${uid}: ${e.message}`);
      }
    },
);

/**
 * Block / unblock sign-in when an admin sets users/{uid}.isBlocked.
 * The dashboard writes isBlocked + blockedBy (admin uid); the change is
 * applied only if blockedBy is on the admins list.
 */
exports.onUserBlockedChange = onDocumentUpdated("users/{uid}", async (event) => {
  const before = event.data.before.data() || {};
  const after = event.data.after.data() || {};
  if (!!before.isBlocked === !!after.isBlocked) return;
  const uid = event.params.uid;
  const by = String(after.blockedBy || "");
  const isAdmin = by && (await admin.firestore().doc(`admins/${by}`).get()).exists;
  if (!isAdmin) {
    logger.warn(`isBlocked changed on ${uid} without a valid admin; ignored.`);
    return;
  }
  const disabled = !!after.isBlocked;
  try {
    await admin.auth().updateUser(uid, { disabled });
    if (disabled) await admin.auth().revokeRefreshTokens(uid);
    logger.info(`User ${uid} ${disabled ? "blocked" : "unblocked"} by ${by}`);
  } catch (e) {
    if (e.code !== "auth/user-not-found") throw e;
  }
});

// ── Follow: push followers about new stories / special cooking days ──
const FOLLOW_TEXT = {
  story: {
    en: ["{name} posted a new story", "See what's cooking this week."],
    de: ["{name} hat eine neue Story", "Schau, was diese Woche gekocht wird."],
    fr: ["{name} a publié une story", "Découvrez ce qui mijote cette semaine."],
    ar: ["{name} نشر قصة جديدة", "شاهد ما يُطبخ هذا الأسبوع."],
  },
  special: {
    en: ["Special cooking day at {name}", "{note}"],
    de: ["Besonderer Kochtag bei {name}", "{note}"],
    fr: ["Jour spécial chez {name}", "{note}"],
    ar: ["يوم طبخ خاص لدى {name}", "{note}"],
  },
};

async function pushFollowers(sellerId, kind, note) {
  const db = admin.firestore();
  const seller = (await db.doc(`users/${sellerId}`).get()).data() || {};
  const name = seller.businessName || seller.chefName || seller.name || "Odlua";
  const follows = await db.collection("follows").where("sellerId", "==", sellerId).limit(500).get();
  if (follows.empty) return;
  let sent = 0;
  for (const f of follows.docs) {
    const uid = f.data().followerId;
    if (!uid || uid === sellerId) continue;
    const userRef = db.doc(`users/${uid}`);
    const user = (await userRef.get()).data() || {};
    const tokens = [...new Set([
      user.fcmToken,
      ...(Array.isArray(user.fcmTokens) ? user.fcmTokens : []),
    ].filter((t) => typeof t === "string" && t.length > 0))];
    if (!tokens.length) continue;
    const lang = String(user.language || user.languageCode || "en").slice(0, 2);
    const t = FOLLOW_TEXT[kind][lang] || FOLLOW_TEXT[kind].en;
    const title = t[0].replace("{name}", name);
    const body = t[1].replace("{note}", note || "").replace("{name}", name) || title;
    try {
      const res = await admin.messaging().sendEachForMulticast({
        tokens,
        notification: { title, body },
        data: {
          type: "seller_story",
          sellerId,
          title,
          body,
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
        android: {
          priority: "high",
          notification: {
            channelId: "odlua_channel",
            sound: "default",
            clickAction: "FLUTTER_NOTIFICATION_CLICK",
            icon: "ic_notification",
            color: "#173B2F",
            tag: `seller_${sellerId}`,
          },
        },
        apns: {
          headers: { "apns-priority": "10", "apns-push-type": "alert" },
          payload: { aps: { alert: { title, body }, sound: "default" } },
        },
      });
      sent += res.successCount;
      const dead = [];
      res.responses.forEach((r, i) => {
        const code = r.error && r.error.code;
        if (code === "messaging/registration-token-not-registered" ||
            code === "messaging/invalid-registration-token") dead.push(tokens[i]);
      });
      if (dead.length) await userRef.update({ fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) });
    } catch (e) {
      logger.warn(`Follower push to ${uid} failed: ${e.message}`);
    }
  }
  logger.info(`Follower push (${kind}) for ${sellerId}: ${sent} delivered`);
}

exports.onChefStoryCreated = onDocumentCreated("chef_stories/{id}", async (event) => {
  const s = (event.data && event.data.data()) || {};
  const chefId = String(s.chefId || "");
  if (!chefId) return;
  await pushFollowers(chefId, "story", "");
});

exports.onSellerSpecialDayChanged = onDocumentUpdated("users/{uid}", async (event) => {
  const before = event.data.before.data() || {};
  const after = event.data.after.data() || {};
  if (after.businessApproved !== true) return;
  const day = String(after.specialDay || "");
  const note = String(after.specialNote || "").trim();
  if (!day && !note) return;
  if (day === String(before.specialDay || "") && note === String(before.specialNote || "").trim()) return;
  await pushFollowers(event.params.uid, "special", note);
});

// New follower → push to the seller in their language.
const NEW_FOLLOWER_TEXT = {
  en: ["New follower", "{name} started following you"],
  de: ["Neuer Follower", "{name} folgt dir jetzt"],
  fr: ["Nouvel abonné", "{name} vous suit désormais"],
  ar: ["متابع جديد", "{name} بدأ بمتابعتك"],
};

exports.onFollowCreated = onDocumentCreated("follows/{id}", async (event) => {
  const f = (event.data && event.data.data()) || {};
  const sellerId = String(f.sellerId || "");
  const followerId = String(f.followerId || "");
  if (!sellerId || !followerId || sellerId === followerId) return;
  const db = admin.firestore();
  const [followerSnap, sellerSnap] = await Promise.all([
    db.doc(`users/${followerId}`).get(),
    db.doc(`users/${sellerId}`).get(),
  ]);
  const follower = followerSnap.data() || {};
  const seller = sellerSnap.data() || {};
  const name = follower.name || follower.displayName || follower.firstName || "Someone";
  const tokens = [...new Set([
    seller.fcmToken,
    ...(Array.isArray(seller.fcmTokens) ? seller.fcmTokens : []),
  ].filter((t) => typeof t === "string" && t.length > 0))];
  if (!tokens.length) return;
  const lang = String(seller.language || seller.languageCode || "en").slice(0, 2);
  const t = NEW_FOLLOWER_TEXT[lang] || NEW_FOLLOWER_TEXT.en;
  const title = t[0];
  const body = t[1].replace("{name}", name);
  try {
    const res = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: {
        type: "new_follower",
        sellerId,
        followerId,
        title,
        body,
        click_action: "FLUTTER_NOTIFICATION_CLICK",
      },
      android: {
        priority: "high",
        notification: {
          channelId: "odlua_channel",
          sound: "default",
          clickAction: "FLUTTER_NOTIFICATION_CLICK",
          icon: "ic_notification",
          color: "#173B2F",
          tag: `follower_${sellerId}`,
        },
      },
      apns: {
        headers: { "apns-priority": "10", "apns-push-type": "alert" },
        payload: { aps: { alert: { title, body }, sound: "default" } },
      },
    });
    const dead = [];
    res.responses.forEach((r, i) => {
      const code = r.error && r.error.code;
      if (code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token") dead.push(tokens[i]);
    });
    if (dead.length) {
      await db.doc(`users/${sellerId}`).update({ fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) });
    }
    logger.info(`New-follower push for ${sellerId}: ${res.successCount} delivered`);
  } catch (e) {
    logger.warn(`New-follower push to ${sellerId} failed: ${e.message}`);
  }
});

// Seller QR codes, go.odlua.com links and tracking.
Object.assign(exports, require("./qr/functions"));

// Comprehensive push notifications (reviews, applications, approvals, QR ready, EOD box, dishes, reports).
Object.assign(exports, require("./notifications"));

// Admin dashboard: create user accounts directly.
Object.assign(exports, require("./admin_users"));
