import { createClient } from "npm:@supabase/supabase-js@2";
Deno.serve(async (req)=>{
  const supabase = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_ANON_KEY"), {
    global: {
      headers: {
        Authorization: req.headers.get("Authorization")
      }
    }
  });
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return new Response("Unauthorized", {
    status: 401
  });
  const body = await req.json().catch(()=>({}));
  const orderId = String(body.order_id ?? "");
  if (!orderId) return Response.json({
    error: "order_id wajib diisi"
  }, {
    status: 400
  });
  const admin = createClient(Deno.env.get("SUPABASE_URL"), Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"));
  // Hanya transaksi milik user ini yang masih pending
  const { data: row } = await admin.from("transactions").select("status, user_id").eq("order_id", orderId).maybeSingle();
  if (!row || row.user_id !== user.id) {
    return Response.json({
      error: "Transaksi tidak ditemukan"
    }, {
      status: 404
    });
  }
  if (row.status !== "pending") {
    return Response.json({
      error: "Transaksi ini tidak bisa dibatalkan"
    }, {
      status: 409
    });
  }
  const key = Deno.env.get("MIDTRANS_SERVER_KEY") ?? "";
  const res = await fetch(`https://api.sandbox.midtrans.com/v2/${encodeURIComponent(orderId)}/cancel`, {
    method: "POST",
    headers: {
      Accept: "application/json",
      Authorization: "Basic " + btoa(key + ":")
    }
  });
  const r = await res.json().catch(()=>({}));
  const code = String(r.status_code);
  // 200 = dibatalkan. 404 = Midtrans belum punya transaksinya (user belum memilih
  // metode bayar di halaman Snap), jadi aman ditandai batal di sisi kita.
  if (code !== "200" && code !== "404") {
    console.error("Cancel gagal", r);
    return Response.json({
      error: r.status_message ?? "Gagal membatalkan"
    }, {
      status: 502
    });
  }
  await admin.from("transactions").update({
    status: "failed"
  }).eq("order_id", orderId).eq("status", "pending");
  return Response.json({
    ok: true
  });
});
