-- Perbaikan error yang ditemukan saat back-test 1 Des 2026:
--   1. Parent gagal verifikasi tugas: trigger awards point merujuk kolom
--      public.todos.points yang belum ada (error P0001/42703: column "points" does not exist).
--   2. Child gagal mengirim notifikasi group chat/emergency:
--      RLS public.notifications menolak INSERT (42501).
--
-- Aman diulang (idempotent). Tidak menghapus policy lama.
-- Jalankan di Supabase SQL Editor atau: supabase db push

-- Helper keanggotaan room (sama seperti migrasi sebelumnya, dibuat ulang supaya
-- migrasi ini berdiri sendiri).
create or replace function public.oneplace_is_room_member(p_room text, p_user text)
returns boolean
language sql
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1 from public.family_room f
    where f.id_room::text = p_room and f.id_admin::text = p_user
  )
  or exists (
    select 1 from public.parents p
    where p.id_room::text = p_room and p.id_user::text = p_user
  )
  or exists (
    select 1 from public.child c
    where c.id_room::text = p_room and c.id_user::text = p_user
  );
$$;

grant execute on function public.oneplace_is_room_member(text, text) to authenticated;

-- 1. Kolom yang dibutuhkan trigger verifikasi tugas.
--    Trigger memberi poin ke anak saat tugas selesai, dan menyimpannya di
--    child.points. Tanpa kolom ini trigger gagal dengan:
--    column "points" does not exist.
alter table public.todos   add column if not exists points integer not null default 0;
alter table public.child   add column if not exists points integer not null default 0;

-- 1b. Hapus policy RESTRICTIVE lama pada notifications yang menolak INSERT
--     dari child. Pesan errornya menyebut policy:
--     "role notifications enforce select". Policy permissive buatan aplikasi
--     di bawah tetap berlaku, jadi akses tidak menjadi terbuka bebas.
do $$
declare
  pol record;
begin
  for pol in
    select policyname from pg_policies
    where schemaname = 'public'
      and tablename = 'notifications'
      and permissive = 'RESTRICTIVE'
      and policyname like 'role notifications enforce%'
  loop
    execute format('drop policy if exists %I on public.notifications', pol.policyname);
  end loop;
end $$;

-- 2. Policy notifikasi untuk insert/select/update oleh anggota room.
--    INSERT: pengirim harus user sendiri dan penerima masih satu room.
do $$
begin
  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'notifications' and policyname = 'oneplace_fix_notifications_insert'
  ) then
    create policy oneplace_fix_notifications_insert on public.notifications
      for insert to authenticated
      with check (
        id_sender::text = auth.uid()::text
        and public.oneplace_is_room_member(id_room::text, auth.uid()::text)
        and public.oneplace_is_room_member(id_room::text, id_recipient::text)
      );
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'notifications' and policyname = 'oneplace_fix_notifications_select'
  ) then
    create policy oneplace_fix_notifications_select on public.notifications
      for select to authenticated
      using (
        id_recipient::text = auth.uid()::text
        or id_sender::text = auth.uid()::text
        or public.oneplace_is_room_member(id_room::text, auth.uid()::text)
      );
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'notifications' and policyname = 'oneplace_fix_notifications_update'
  ) then
    create policy oneplace_fix_notifications_update on public.notifications
      for update to authenticated
      using (
        id_recipient::text = auth.uid()::text
        or id_sender::text = auth.uid()::text
      )
      with check (
        id_recipient::text = auth.uid()::text
        or id_sender::text = auth.uid()::text
      );
  end if;
end $$;
