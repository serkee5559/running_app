const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

const GARMIN_CLIENT_ID = defineSecret("GARMIN_CLIENT_ID");
const GARMIN_CLIENT_SECRET = defineSecret("GARMIN_CLIENT_SECRET");

/**
 * 1. Flutter 앱에서 받은 OAuth Authorization Code를 Garmin Access Token으로 교환하고
 *    garminUserId <-> appUserId 매핑을 Firestore에 저장합니다.
 */
exports.garminExchangeToken = onRequest(
  {
    region: "asia-northeast3",
    secrets: [GARMIN_CLIENT_ID, GARMIN_CLIENT_SECRET],
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Method Not Allowed" });
      return;
    }

    const { code, codeVerifier, redirectUri, appUserId } = req.body || {};
    if (!code || !codeVerifier || !redirectUri) {
      res.status(400).json({ error: "Missing required OAuth parameters" });
      return;
    }

    try {
      const tokenParams = new URLSearchParams({
        grant_type: "authorization_code",
        client_id: GARMIN_CLIENT_ID.value(),
        client_secret: GARMIN_CLIENT_SECRET.value(),
        code,
        code_verifier: codeVerifier,
        redirect_uri: redirectUri,
      });

      const tokenResp = await fetch(
        "https://diauth.garmin.com/di-oauth2-service/oauth/token",
        {
          method: "POST",
          headers: { "Content-Type": "application/x-www-form-urlencoded" },
          body: tokenParams.toString(),
        }
      );

      if (!tokenResp.ok) {
        const errText = await tokenResp.text();
        res.status(502).json({ error: "Garmin token exchange failed", detail: errText });
        return;
      }

      const tokenData = await tokenResp.json();
      const accessToken = tokenData.access_token;

      // Garmin User ID 조회
      const userResp = await fetch(
        "https://apis.garmin.com/wellness-api/rest/user/id",
        {
          headers: { Authorization: `Bearer ${accessToken}` },
        }
      );
      const userData = userResp.ok ? await userResp.json() : {};
      const garminUserId = userData.userId || "";

      if (garminUserId) {
        await db.collection("garmin_connections").doc(garminUserId).set(
          {
            garminUserId,
            appUserId: appUserId || "",
            accessToken,
            refreshToken: tokenData.refresh_token || "",
            expiresIn: tokenData.expires_in || 0,
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      }

      res.status(200).json({ ok: true, garminUserId });
    } catch (err) {
      res.status(500).json({ error: String(err) });
    }
  }
);

/**
 * 2. Garmin Health API Activity Webhook 수신 엔드포인트
 *    Garmin Developer Portal의 Activity Summary Push URL로 이 함수 URL을 등록하세요.
 */
exports.garminActivitiesWebhook = onRequest(
  { region: "asia-northeast3" },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).send("Method Not Allowed");
      return;
    }

    const activities = Array.isArray(req.body?.activities)
      ? req.body.activities
      : [];

    try {
      for (const act of activities) {
        const activityType = String(act.activityType || "").toUpperCase();
        if (!activityType.includes("RUN")) continue;

        const garminUserId = act.userId;
        if (!garminUserId) continue;

        const connSnap = await db
          .collection("garmin_connections")
          .doc(garminUserId)
          .get();
        if (!connSnap.exists) continue;

        const appUserId = connSnap.data()?.appUserId;
        if (!appUserId) continue;

        const distKm = Number(((act.distanceInMeters || 0) / 1000).toFixed(2));
        const durationSec = Math.round(act.durationInSeconds || 0);
        if (distKm <= 0 || durationSec <= 0) continue;

        const startMs = (act.startTimeInSeconds || 0) * 1000;
        const startDate = startMs > 0 ? new Date(startMs) : new Date();
        const kst = new Date(startDate.getTime() + 9 * 60 * 60 * 1000);
        const dateLabel = `${kst.getUTCMonth() + 1}월 ${kst.getUTCDate()}일`;
        const runId = `garmin_${act.activityId || startMs}`;

        await db
          .collection("users")
          .doc(appUserId)
          .collection("runs")
          .doc(runId)
          .set(
            {
              id: runId,
              dateLabel,
              title: act.activityName || "가민 러닝",
              distanceKm: distKm,
              durationSeconds: durationSec,
              source: "Garmin",
              updatedAt: new Date().toISOString(),
            },
            { merge: true }
          );
      }

      res.status(200).send("OK");
    } catch (err) {
      console.error("Webhook error:", err);
      res.status(500).send("Error");
    }
  }
);

/**
 * 3. Garmin 연동 해제 엔드포인트
 */
exports.garminDisconnect = onRequest(
  { region: "asia-northeast3" },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "Method Not Allowed" });
      return;
    }
    const { garminUserId } = req.body || {};
    if (garminUserId) {
      await db.collection("garmin_connections").doc(garminUserId).delete();
    }
    res.status(200).json({ ok: true });
  }
);
