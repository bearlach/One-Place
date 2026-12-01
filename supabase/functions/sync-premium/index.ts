import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Max-Age": "86400",
};

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

type PlanRow = {
  code: string;
  nama: string;
  price: number;
  duration_months: number;
  max_members: number;
  feature_keys: string[] | null;
};

async function periksaStatusMidtrans(orderId: string, serverKey: string, isProd: boolean) {
  const base = isProd
    ? "https://api.midtrans.com/v2"
    : "https://api.sandbox.midtrans.com/v2";
  const res = await fetch(`${base}/${encodeURIComponent(orderId)}/status`, {
    headers: {
      Accept: "application/json",
      Authorization: "Basic " + btoa(serverKey + ":"),
    },
  });
  if (!res.ok) return null;
  return await res.json().catch(() => null);
}

/** Tambahkan fitur paket ke room supaya langsung tampil di aplikasi. */
async function aktifkanFiturPaket(
  admin: ReturnType<typeof createClient>,
  roomId: string,
  plan: PlanRow,
) {
  try {
    const planKeys = Array.isArray(plan.feature_keys)
      ? plan.feature_keys.map((item) => String(item))
      : [];
    const { data: roomRow } = await admin
      .from("family_room")
      .select("features")
      .eq("id_room", roomId)
      .maybeSingle();
    const current: string[] = Array.isArray(roomRow?.features)
      ? roomRow!.features.map((item: unknown) => String(item))
      : [];
    const merged = [...current];
    for (const key of planKeys) {
      if (key && !merged.includes(key)) merged.push(key);
    }
    if (merged.length !== current.length) {
      await admin
        .from("family_room")
        .update({ features: merged })
        .eq("id_room", roomId);
    }
  } catch (e) {
    console.error("Gagal sinkron fitur paket:", e);
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });

  const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
  if (!serverKey) return json({ error: "MIDTRANS_SERVER_KEY belum diset" }, 500);
  const isProd = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";

  const authHeader = req.headers.get("Authorization") ?? "";
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_ANON_KEY")!,
    { global: { headers: { Authorization: authHeader } } },
  );
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return json({ error: "Unauthorized" }, 401);

  const body = await req.json().catch(() => ({}));
  const roomId = String(body.room_id ?? "").trim();

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // Hanya transaksi milik user ini yang masih pending (atau paid tapi room
  // belum aktif / fiturnya belum lengkap) yang diperiksa.
  let query = admin
    .from("transactions")
    .select("order_id, room_id, plan_code, months, status, created_at")
    .eq("user_id", user.id)
    .order("created_at", { ascending: false })
    .limit(10);
  if (roomId) query = query.eq("room_id", roomId);

  const { data: rows, error } = await query;
  if (error) {
    console.error("Gagal membaca transaksi:", error);
    return json({ error: "Gagal membaca transaksi" }, 500);
  }

  let activated = false;
  let checked = 0;

  for (const row of rows ?? []) {
    if (!row.room_id || !row.plan_code) continue;

    const target = String(row.plan_code).toLowerCase();
    const { data: roomRow } = await admin
      .from("family_room")
      .select("is_premium, plan_code, premium_expires_at")
      .eq("id_room", row.room_id)
      .maybeSingle();
    const expiresAt = roomRow?.premium_expires_at
      ? new Date(roomRow.premium_expires_at).getTime()
      : 0;
    const roomActive = roomRow?.is_premium === true && expiresAt > Date.now();
    const roomPlan = String(roomRow?.plan_code ?? "").toLowerCase();
    const alreadyActive = roomActive && roomPlan === target;

    // --- PENTING: Jika room sudah Family, jangan aktifkan transaksi pending
    // yang plan-nya Plus (khususnya saat upgrade Plus → Family). Ini mencegah
    // transaksi lama "menyangkal" paket yang sudah dibayar.
    if (roomActive && roomPlan === "family" && target === "plus") continue;

    // Transaksi yang sudah paid: pastikan paketnya benar-benar aktif dan
    // fitur paketnya lengkap. Kalau webhook sempat gagal, aktifkan ulang.
    if (row.status === "paid") {
      const { data: planRow } = await admin
        .from("premium_plans")
        .select("code, nama, price, duration_months, max_members, feature_keys")
        .eq("code", target)
        .maybeSingle();

      if (alreadyActive) {
        if (planRow) {
          await aktifkanFiturPaket(admin, row.room_id, planRow as PlanRow);
        }
        continue;
      }

      // Jangan aktifkan transaksi lama berulang kali.
      const createdAt = row.created_at ? new Date(row.created_at).getTime() : 0;
      const recent = createdAt > 0 &&
        Date.now() - createdAt < 7 * 24 * 60 * 60 * 1000;
      if (!recent) continue;
      // Jangan turunkan Family yang masih aktif ke Plus.
      if (roomActive && roomPlan === "family" && target === "plus") continue;

      const { error: premiumErr } = await admin.rpc("extend_room_premium", {
        p_room: row.room_id,
        p_plan: target,
        p_months: row.months ?? planRow?.duration_months ?? 1,
      });
      if (premiumErr) {
        console.error("Gagal aktifkan premium (paid):", premiumErr);
        continue;
      }
      if (planRow) {
        await aktifkanFiturPaket(admin, row.room_id, planRow as PlanRow);
      }
      activated = true;
      continue;
    }

    const status = await periksaStatusMidtrans(row.order_id, serverKey, isProd);
    if (!status || String(status.status_code) !== "200") continue;
    checked++;

    const lunas = status.transaction_status === "settlement" ||
      (status.transaction_status === "capture" &&
        status.fraud_status === "accept");
    if (!lunas) continue;

    const { data: updated } = await admin
      .from("transactions")
      .update({ status: "paid" })
      .eq("order_id", row.order_id)
      .neq("status", "paid")
      .select("order_id");
    if (!updated || updated.length === 0) continue;

    const { data: planRow } = await admin
      .from("premium_plans")
      .select("code, nama, price, duration_months, max_members, feature_keys")
      .eq("code", target)
      .maybeSingle();

    const { error: premiumErr } = await admin.rpc("extend_room_premium", {
      p_room: row.room_id,
      p_plan: target,
      p_months: row.months ?? planRow?.duration_months ?? 1,
    });
    if (premiumErr) {
      console.error("Gagal aktifkan premium:", premiumErr);
      await admin.from("transactions").update({ status: "pending" }).eq(
        "order_id",
        row.order_id,
      );
      continue;
    }

    if (planRow) {
      await aktifkanFiturPaket(admin, row.room_id, planRow as PlanRow);
    }
    activated = true;
  }

  return json({ ok: true, activated, checked });
});
