#!/usr/bin/env python3
"""Back-test alur utama aplikasi terhadap Supabase.

Script ini memakai publishable key untuk simulasi request dari Flutter.
Service role key hanya dipakai untuk menyiapkan/membersihkan data test,
dan tidak pernah ditampilkan.

Jalankan: python3 scripts/backtest_app_flows.py
"""

import json
import os
import secrets
import time
import urllib.error
import urllib.parse
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def load_env():
    path = ROOT / ".env"
    if not path.exists():
        raise SystemExit(".env tidak ditemukan")
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        value = value.strip().strip('"').strip("'")
        os.environ.setdefault(key, value)


load_env()
URL = os.environ["SUPABASE_URL"].rstrip("/")
PUB = os.environ["SUPABASE_PUBLISHABLE_KEY"]
SERVICE = os.environ["SUPABASE_SERVICE_ROLE_KEY"]

PARENT_EMAIL = "parent.test.2026@example.com"
PARENT_PASSWORD = "Test123456!"
PARENT_ROOM = "c53844ad-60e2-41d2-9537-94046319ff23"

results = []
cleanup = {
    "room_id": None,
    "todo_id": None,
    "notification_id": None,
    "child_id": None,
    "child_room_id": None,
    "original_parent_room": None,
}


def request(path, method="GET", data=None, token=None, service=False, prefer=None):
    key = SERVICE if service else PUB
    headers = {"apikey": key, "Accept": "application/json"}
    if data is not None:
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    if service:
        headers["Authorization"] = "Bearer " + key
    if prefer:
        headers["Prefer"] = prefer
    body = json.dumps(data).encode() if data is not None else None
    req = urllib.request.Request(URL + path, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            raw = resp.read().decode()
            return resp.status, json.loads(raw) if raw else None
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode()
        try:
            return exc.code, json.loads(raw)
        except json.JSONDecodeError:
            return exc.code, raw


def check(name, ok, detail=""):
    results.append((name, bool(ok), detail))
    print(f"{'PASS' if ok else 'FAIL'}  {name}" + (f"  {detail}" if detail else ""))


def login(email, password):
    return request(
        "/auth/v1/token?grant_type=password",
        "POST",
        {"email": email, "password": password},
    )


def cleanup_test_data():
    # Kembalikan tautan orang tua ke room semula sebelum room test dihapus.
    if cleanup["original_parent_room"] is not None:
        request(
            "/rest/v1/parents?id_user=eq." + parent_uid,
            "PATCH",
            {"id_room": cleanup["original_parent_room"]},
            service=True,
        )
    if cleanup["todo_id"]:
        request(
            "/rest/v1/todos?id_tugas=eq." + cleanup["todo_id"],
            "DELETE",
            service=True,
        )
    if cleanup["notification_id"]:
        request(
            "/rest/v1/notifications?id_notification=eq." + cleanup["notification_id"],
            "DELETE",
            service=True,
        )
    if cleanup["child_id"]:
        request(
            "/rest/v1/child?id_user=eq." + cleanup["child_id"],
            "DELETE",
            service=True,
        )
        request(
            "/auth/v1/admin/users/" + cleanup["child_id"],
            "DELETE",
            service=True,
        )
    if cleanup["room_id"]:
        request(
            "/rest/v1/family_room?id_room=eq." + cleanup["room_id"],
            "DELETE",
            service=True,
        )


status, parent_session = login(PARENT_EMAIL, PARENT_PASSWORD)
check("login orang tua", status == 200, f"HTTP {status}")
if status != 200:
    raise SystemExit(1)

parent_token = parent_session["access_token"]
parent_uid = parent_session["user"]["id"]

try:
    # 1. Beranda: lookup room persis seperti HomeScreen.
    s, parents = request(
        f"/rest/v1/parents?id_user=eq.{parent_uid}&select=id_room,nama&limit=1",
        token=parent_token,
    )
    check("beranda: profil parents terbaca", s == 200 and bool(parents), f"HTTP {s}")
    cleanup["original_parent_room"] = parents[0]["id_room"] if parents else PARENT_ROOM
    check(
        "beranda: id_room tertaut",
        cleanup["original_parent_room"] == PARENT_ROOM,
        str(cleanup["original_parent_room"]),
    )

    s, admin_rooms = request(
        f"/rest/v1/family_room?id_admin=eq.{parent_uid}&select=id_room,nama_room&limit=3",
        token=parent_token,
    )
    check("beranda: fallback id_admin terbaca", s == 200, f"HTTP {s}")

    s, room = request(
        f"/rest/v1/family_room?id_room=eq.{PARENT_ROOM}&select=*",
        token=parent_token,
    )
    check("beranda: data room terbaca", s == 200 and len(room) == 1, f"HTTP {s}")

    # 2. RPC pendukung HomeScreen.
    for rpc, params in [
        ("oneplace_room_member_count", {"p_room_id": PARENT_ROOM}),
        ("oneplace_room_features", {"p_room_id": PARENT_ROOM}),
        ("oneplace_room_premium", {"p_room_id": PARENT_ROOM}),
    ]:
        s, body = request(
            "/rest/v1/rpc/" + rpc, "POST", params, token=parent_token
        )
        check(f"RPC {rpc}", s == 200, f"HTTP {s} -> {str(body)[:60]}")

    # 3. Buat room seperti CreateRoomScreen, lalu kembalikan tautan semula.
    code = "BT" + secrets.token_hex(3).upper()
    s, created = request(
        "/rest/v1/family_room",
        "POST",
        {
            "nama_room": "Backtest Room",
            "kode": code,
            "id_admin": parent_uid,
            "photo_url": None,
            "features": ["group_chat", "chores"],
        },
        token=parent_token,
        prefer="return=representation",
    )
    check("buat room", s in (200, 201) and bool(created), f"HTTP {s}")
    if s in (200, 201) and created:
        cleanup["room_id"] = created[0]["id_room"]
        temp_room = cleanup["room_id"]

        s, _ = request(
            f"/rest/v1/parents?id_user=eq.{parent_uid}",
            "PATCH",
            {"id_room": temp_room},
            token=parent_token,
            prefer="return=representation",
        )
        check("link room ke parents", s == 200, f"HTTP {s}")

        s, linked = request(
            f"/rest/v1/parents?id_user=eq.{parent_uid}&select=id_room",
            token=parent_token,
        )
        check(
            "room baru langsung muncul di lookup",
            s == 200 and linked[0]["id_room"] == temp_room,
            f"HTTP {s}",
        )

        # 4. Siapkan akun child untuk uji join room + catatan + notifikasi.
        child_email = f"child.backtest.{int(time.time())}@example.com"
        child_password = "Test123456!"
        s, child_user = request(
            "/auth/v1/admin/users",
            "POST",
            {
                "email": child_email,
                "password": child_password,
                "email_confirm": True,
                "user_metadata": {"name": "Child Backtest", "role": "child"},
            },
            service=True,
        )
        check("buat akun child test", s in (200, 201), f"HTTP {s}")
        if s in (200, 201):
            cleanup["child_id"] = child_user["id"]
            s, _ = request(
                "/rest/v1/child",
                "POST",
                {
                    "id_user": child_user["id"],
                    "nama": "Child Backtest",
                    "email": child_email,
                    "id_room": None,
                },
                service=True,
                prefer="return=representation",
            )
            check("baris profil child", s in (200, 201), f"HTTP {s}")

            s, child_session = login(child_email, child_password)
            check("login child", s == 200, f"HTTP {s}")
            if s == 200:
                child_token = child_session["access_token"]
                s, _ = request(
                    f"/rest/v1/child?id_user=eq.{child_user['id']}",
                    "PATCH",
                    {"id_room": temp_room},
                    token=child_token,
                    prefer="return=representation",
                )
                check("join room dari child", s == 200, f"HTTP {s}")

                s, count = request(
                    "/rest/v1/rpc/oneplace_room_member_count",
                    "POST",
                    {"p_room_id": temp_room},
                    token=parent_token,
                )
                check("jumlah anggota bertambah", s == 200 and count == 2, str(count))

                # 5. Catatan: orang tua buat tugas, child kirim bukti, parent verifikasi.
                s, todo = request(
                    "/rest/v1/todos",
                    "POST",
                    {
                        "id_room": temp_room,
                        "id_child": child_user["id"],
                        "id_parent": parent_uid,
                        "judul": "Backtest tugas",
                        "deskripsi_tugas": "Cek alur catatan",
                        "status": "belum",
                    },
                    token=parent_token,
                    prefer="return=representation",
                )
                check("orang tua buat tugas", s in (200, 201), f"HTTP {s}")
                if s in (200, 201) and todo:
                    cleanup["todo_id"] = todo[0]["id_tugas"]
                    s, notes = request(
                        f"/rest/v1/todos?id_room=eq.{temp_room}&select=id_tugas,judul,status&order=created_at.desc&limit=10",
                        token=child_token,
                    )
                    check(
                        "child melihat catatan terbaru",
                        s == 200 and any(n["id_tugas"] == cleanup["todo_id"] for n in notes),
                        f"HTTP {s}",
                    )

                    s, _ = request(
                        f"/rest/v1/todos?id_tugas=eq.{cleanup['todo_id']}",
                        "PATCH",
                        {
                            "status": "menunggu_verifikasi",
                            "bukti_foto": "https://example.invalid/bukti.jpg",
                        },
                        token=child_token,
                        prefer="return=representation",
                    )
                    check("child kirim bukti foto", s == 200, f"HTTP {s}")

                    s, verify_body = request(
                        f"/rest/v1/todos?id_tugas=eq.{cleanup['todo_id']}",
                        "PATCH",
                        {"status": "selesai"},
                        token=parent_token,
                        prefer="return=representation",
                    )
                    check(
                        "parent verifikasi tugas",
                        s == 200,
                        f"HTTP {s} {str(verify_body)[:180]}",
                    )

                # 6. Notifikasi: child kirim ke parent (alur group chat/emergency).
                notif_id = str(uuid.uuid4())
                s, notif_body = request(
                    "/rest/v1/notifications",
                    "POST",
                    {
                        "id_notification": notif_id,
                        "id_room": temp_room,
                        "id_recipient": parent_uid,
                        "id_sender": child_user["id"],
                        "type": "chat_group",
                        "title": "Backtest",
                        "body": "Pesan dari child",
                        "is_read": False,
                        "meta": {},
                    },
                    token=child_token,
                    prefer="return=representation",
                )
                check(
                    "child kirim notifikasi",
                    s in (200, 201),
                    f"HTTP {s} {str(notif_body)[:180]}",
                )
                if s in (200, 201):
                    cleanup["notification_id"] = notif_id
                    s, notifs = request(
                        f"/rest/v1/notifications?id_recipient=eq.{parent_uid}&select=id_notification,is_read&order=created_at.desc&limit=5",
                        token=parent_token,
                    )
                    check(
                        "parent melihat notifikasi",
                        s == 200 and any(n["id_notification"] == notif_id for n in notifs),
                        f"HTTP {s}",
                    )
                    s, _ = request(
                        f"/rest/v1/notifications?id_notification=eq.{notif_id}",
                        "PATCH",
                        {"is_read": True},
                        token=parent_token,
                        prefer="return=representation",
                    )
                    check("tandai notifikasi dibaca", s == 200, f"HTTP {s}")

                # 7. Keluar room: child melepas id_room.
                s, _ = request(
                    f"/rest/v1/child?id_user=eq.{child_user['id']}",
                    "PATCH",
                    {"id_room": None},
                    token=child_token,
                    prefer="return=representation",
                )
                check("keluar room", s == 200, f"HTTP {s}")

    # 8. Profil: update data diri dengan nilai yang sama (uji RLS).
    s, _ = request(
        f"/rest/v1/parents?id_user=eq.{parent_uid}",
        "PATCH",
        {"nama": "Parent Test"},
        token=parent_token,
        prefer="return=representation",
    )
    check("edit profil orang tua", s == 200, f"HTTP {s}")

    # 9. Premium: paket aktif dan status fitur terbaca.
    s, plans = request(
        "/rest/v1/premium_plans?select=code,nama,aktif,feature_keys&aktif=eq.true",
        token=parent_token,
    )
    check("paket premium aktif terbaca", s == 200 and bool(plans), f"HTTP {s}")
    check(
        "paket premium punya feature_keys",
        bool(plans) and any(p.get("feature_keys") for p in plans),
        f"{len(plans or [])} paket",
    )

finally:
    cleanup_test_data()

passed = sum(1 for _, ok, _ in results if ok)
print(f"\nRingkasan: {passed}/{len(results)} pemeriksaan lolos")
if passed != len(results):
    raise SystemExit(2)
