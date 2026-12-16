import { createClient } from "npm:@supabase/supabase-js@2.100.0";
import { GoogleAuth } from "npm:google-auth-library@10.5.0";

type Delivery = {
  notification_id: string;
  installation_id: string;
  attempt_id: string;
  token: string;
  language: string;
};

// Lock-screen payloads carry no chat, seller, account or announcement content.
const previews: Record<string, string> = {
  en: "You have a new update",
  fr: "Vous avez une nouvelle mise à jour",
  ln: "Ozali na sango ya sika",
  sw: "Una taarifa mpya",
};

function required(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Missing ${name}`);
  return value;
}

async function matches(left: string, right: string): Promise<boolean> {
  const hash = async (text: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
  const [a, b] = await Promise.all([hash(left), hash(right)]);
  return a.reduce((diff, byte, index) => diff | (byte ^ b[index]), 0) === 0;
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  try {
    const secret = required("PUSH_WORKER_SECRET");
    if (secret.length < 32 || !(await matches(request.headers.get("x-push-worker") ?? "", secret))) {
      return new Response(null, { status: 401 });
    }
    const project = required("FIREBASE_PROJECT_ID");
    const credentials = JSON.parse(required("FCM_SERVICE_ACCOUNT_JSON"));
    const auth = new GoogleAuth({
      credentials,
      scopes: ["https://www.googleapis.com/auth/firebase.messaging"],
    });
    const token = await auth.getAccessToken();
    if (!token) throw new Error("FCM authorization unavailable");
    const db = createClient(required("SUPABASE_URL"), required("PUSH_DATABASE_KEY"), {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data, error } = await db.rpc("claim_push_notifications", { p_limit: 40 });
    if (error) throw new Error("Delivery claim failed");
    const deliveries = (data ?? []) as Delivery[];
    const totals = { accepted: 0, failed: 0, unknown: 0, unrecorded: 0 };
    for (let i = 0; i < deliveries.length; i += 8) {
      await Promise.all(deliveries.slice(i, i + 8).map(async (delivery) => {
        let status: "accepted" | "failed" | "unknown" = "unknown";
        let invalid: string | null = null;
        try {
          const language = previews[delivery.language] ?? previews.en;
          const response = await fetch(
            `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(project)}/messages:send`,
            {
              method: "POST",
              headers: { authorization: `Bearer ${token}`, "content-type": "application/json" },
              signal: AbortSignal.timeout(7000),
              body: JSON.stringify({
                message: {
                  token: delivery.token,
                  notification: { title: "Atlantiko", body: language },
                  data: { notification_id: delivery.notification_id },
                  android: { ttl: "300s", notification: { tag: delivery.notification_id } },
                  apns: { headers: { "apns-collapse-id": delivery.notification_id,
                    "apns-expiration": String(Math.floor(Date.now() / 1000) + 300) } },
                },
              }),
            },
          );
          status = response.ok ? "accepted" : response.status >= 500 ? "unknown" : "failed";
          if (!response.ok) {
            const body = await response.json().catch(() => null);
            if (body?.error?.details?.some((item: { errorCode?: string }) =>
                item.errorCode === "UNREGISTERED")) invalid = delivery.token;
          } else {
            await response.body?.cancel();
          }
        } catch {
          // A timeout may follow acceptance. Automatic resends would duplicate alerts.
        }
        totals[status]++;
        const { error: finishError } = await db.rpc("finish_push_notification", {
          p_notification: delivery.notification_id,
          p_installation: delivery.installation_id,
          p_attempt: delivery.attempt_id,
          p_status: status,
          p_invalid_token: invalid,
        });
        if (finishError) totals.unrecorded++;
      }));
    }
    return Response.json(totals);
  } catch {
    return Response.json({ error: "Push dispatch unavailable" }, { status: 503 });
  }
});
