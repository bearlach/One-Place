import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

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

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const serverKey = Deno.env.get("MIDTRANS_SERVER_KEY");
    if (!serverKey) {
      return new Response(
        JSON.stringify({ error: "MIDTRANS_SERVER_KEY belum diset di Secrets" }),
        { status: 500, headers: { ...corsHeaders, "Content-Type": "application/json" } },
      );
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    const supabase = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_ANON_KEY") ?? "",
      { global: { headers: { Authorization: authHeader } } },
    );

    const { data: { user } } = await supabase.auth.getUser();
    if (!user) {
      return new Response(JSON.stringify({ error: "Unauthorized" }), {
        status: 401,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const { room_id, plan_code } = await req.json();
    const roomId = String(room_id ?? "").trim();
    const planCode = String(plan_code ?? "").toLowerCase().trim();
    if (!roomId || !planCode) {
      return json({ error: "room_id dan plan_code wajib diisi" }, 400);
    }

    const admin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    );

    // Paket diambil dari database supaya harga/masa aktif selalu sinkron
    // dengan yang tampil di aplikasi.
    const { data: planRow, error: planErr } = await admin
      .from("premium_plans")
      .select("code, nama, price, duration_months, max_members, aktif")
      .eq("code", planCode)
      .maybeSingle();
    if (planErr) {
      console.error("Gagal membaca paket premium:", planErr);
      return json({ error: "Gagal membaca paket premium" }, 500);
    }
    if (!planRow || planRow.aktif === false) {
      return json({ error: "Paket premium tidak tersedia" }, 400);
    }

    const { data: room, error: roomErr } = await admin
      .from("family_room")
      .select("id_admin, is_premium, plan_code, premium_expires_at, max_members")
      .eq("id_room", roomId)
      .maybeSingle();
    if (roomErr) {
      console.error("Gagal membaca room:", roomErr);
      return json({ error: "Gagal membaca room" }, 500);
    }
    if (!room) {
      return json({ error: "Room tidak ditemukan" }, 404);
    }
    if (room.id_admin?.toString() !== user.id) {
      return json({ error: "Hanya admin room yang bisa membeli premium" }, 403);
    }

    const expiresAt = room.premium_expires_at
      ? new Date(room.premium_expires_at).getTime()
      : 0;
    const premiumActive = room.is_premium === true && expiresAt > Date.now();
    const currentPlan = String(room.plan_code ?? "").toLowerCase().trim();
    if (premiumActive && currentPlan === planCode) {
      return json({ error: "Paket ini sudah aktif di room ini" }, 409);
    }
    if (premiumActive && currentPlan === "family" && planCode === "plus") {
      return json(
        { error: "Paket Family tidak bisa diturunkan ke Plus" },
        409,
      );
    }

    const plan = {
      name: String(planRow.nama ?? planCode),
      price: Number(planRow.price ?? 0),
      months: Number(planRow.duration_months ?? 1),
    };
    if (!(plan.price > 0) || !(plan.months > 0)) {
      return json({ error: "Data paket premium tidak valid" }, 500);
    }

    const orderId = `ONEPLACE-${roomId.slice(0, 8)}-${Date.now()}`;

    // Simpan transaksi pending lebih dulu supaya webhook bisa memverifikasi
    // nominal + room + paket, dan tombol batal/status di aplikasi berfungsi.
    const { error: insertErr } = await admin.from("transactions").insert({
      order_id: orderId,
      user_id: user.id,
      room_id: roomId,
      plan_code: planCode,
      gross_amount: plan.price,
      months: plan.months,
      status: "pending",
    });
    if (insertErr) {
      console.error("Gagal simpan transaksi:", insertErr);
      return new Response(JSON.stringify({ error: "Gagal menyimpan transaksi" }), {
        status: 500,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const isProd = Deno.env.get("MIDTRANS_IS_PRODUCTION") === "true";
    const snapUrl = isProd
      ? "https://app.midtrans.com/snap/v1/transactions"
      : "https://app.sandbox.midtrans.com/snap/v1/transactions";

    const midtransRes = await fetch(snapUrl, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Accept: "application/json",
        Authorization: `Basic ${btoa(`${serverKey}:`)}`,
      },
      body: JSON.stringify({
        transaction_details: {
          order_id: orderId,
          gross_amount: plan.price,
        },
        item_details: [
          {
            id: planCode,
            price: plan.price,
            quantity: 1,
            name: plan.name,
          },
        ],
        customer_details: {
          email: user.email,
        },
      }),
    });

    const midtransData = await midtransRes.json();
    if (!midtransRes.ok) {
      // Tandai gagal supaya tidak menggantung sebagai pending.
      await admin
        .from("transactions")
        .update({ status: "failed" })
        .eq("order_id", orderId);
      return new Response(JSON.stringify(midtransData), {
        status: midtransRes.status,
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(
      JSON.stringify({
        order_id: orderId,
        snap_token: midtransData.token,
        redirect_url: midtransData.redirect_url,
      }),
      { status: 200, headers: { ...corsHeaders, "Content-Type": "application/json" } },
    );
  } catch (err) {
    return new Response(JSON.stringify({ error: String(err) }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});
