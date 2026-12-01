import { createClient } from "npm:@supabase/supabase-js@2";

Deno.serve(async (req) => {
  const n = await req.json();
  const orderId = String(n.order_id ?? "");
  if (!orderId) {
    return new Response("Bad request", { status: 400 });
  }

  // Tanya status asli ke Midtrans, jangan percaya isi notifikasi.
  const key = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
  const isProd = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
  const base = isProd
    ? "https://api.midtrans.com/v2"
    : "https://api.sandbox.midtrans.com/v2";
  const res = await fetch(`${base}/${encodeURIComponent(orderId)}/status`, {
    headers: {
      Accept: "application/json",
      Authorization: "Basic " + btoa(key + ":"),
    },
  });
  const s = await res.json();
  if (String(s.status_code) !== "200" || s.order_id !== orderId) {
    console.error("Status check gagal", s);
    return new Response("Status check failed", { status: 502 });
  }

  const admin = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  // Pastikan order ada dan nominalnya sama dengan yang kita simpan.
  const { data: row } = await admin
    .from("transactions")
    .select("gross_amount, room_id, plan_code, months")
    .eq("order_id", orderId)
    .maybeSingle();
  if (!row || Number(s.gross_amount) !== Number(row.gross_amount)) {
    console.error("Order tidak ditemukan atau nominal beda", {
      orderId,
      row,
      s,
    });
    return new Response("Mismatch", { status: 403 });
  }

  let status = "pending";
  if (s.transaction_status === "settlement" ||
    (s.transaction_status === "capture" && s.fraud_status === "accept")) {
    status = "paid";
  } else if (
    ["deny", "cancel", "expire", "failure"].includes(s.transaction_status)
  ) {
    status = "failed";
  }

  // Jangan pernah menurunkan status yang sudah "paid".
  const { data: updated, error } = await admin
    .from("transactions")
    .update({ status })
    .eq("order_id", orderId)
    .neq("status", "paid")
    .select("room_id");

  if (error) {
    console.error("Update transactions gagal:", error);
    return new Response("DB error", { status: 500 });
  }

  // Aktifkan premium hanya sekali: saat status BARU berubah menjadi paid.
  if (
    status === "paid" && updated && updated.length > 0 && row.room_id &&
    row.plan_code
  ) {
    const { error: e2 } = await admin.rpc("extend_room_premium", {
      p_room: row.room_id,
      p_plan: row.plan_code,
      p_months: row.months ?? 1,
    });
    if (e2) {
      console.error("Gagal aktifkan premium:", e2);
      // kembalikan ke pending supaya notifikasi berikutnya dari Midtrans
      // mencoba lagi
      await admin
        .from("transactions")
        .update({ status: "pending" })
        .eq("order_id", orderId);
      return new Response("Premium error", { status: 500 });
    }

    // Tambahkan fitur paket (plus/family) ke room supaya fitur premium
    // langsung muncul di Beranda & Room tanpa harus ditambahkan manual.
    // Kegagalan di sini tidak boleh membatalkan pembayaran yang sudah lunas.
    try {
      const { data: planRow } = await admin
        .from("premium_plans")
        .select("feature_keys")
        .eq("code", row.plan_code)
        .maybeSingle();
      const planKeys: string[] = Array.isArray(planRow?.feature_keys)
        ? planRow!.feature_keys.map((item: unknown) => String(item))
        : [];

      const { data: roomRow } = await admin
        .from("family_room")
        .select("features")
        .eq("id_room", row.room_id)
        .maybeSingle();

      const current: string[] = Array.isArray(roomRow?.features)
        ? roomRow!.features.map((item: unknown) => String(item))
        : [];

      const merged = [...current];
      for (const featureKey of planKeys) {
        if (featureKey && !merged.includes(featureKey)) {
          merged.push(featureKey);
        }
      }

      if (merged.length !== current.length) {
        const { error: e3 } = await admin
          .from("family_room")
          .update({ features: merged })
          .eq("id_room", row.room_id);
        if (e3) console.error("Gagal menambahkan fitur paket:", e3);
      }
    } catch (featureError) {
      console.error("Gagal sinkron fitur paket:", featureError);
    }
  }

  return new Response("ok");
});
