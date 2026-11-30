-- Perbaikan: room yang sudah dibuat tidak muncul di beranda orang tua.
-- Penyebab: id_room gagal/terlambat tersimpan di tabel parents/child,
-- dan Home hanya mencari room lewat kedua tabel tersebut.
--
-- Aman diulang (idempotent). Tidak menghapus policy lama.
-- Jalankan di Supabase SQL Editor atau: supabase db push

-- 1. Pastikan RLS aktif.
--    PERHATIAN: kalau tabel sebelumnya RLS-nya MATI, jalankan pengecekan
--    dulu (lihat README) karena INSERT policy mungkin belum ada.
alter table public.family_room enable row level security;
alter table public.parents     enable row level security;
alter table public.child       enable row level security;

-- 2. Fungsi bantu cek anggota/admin room.
--    SECURITY DEFINER mencegah rekursi antar policy RLS.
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

-- 3. Tautkan room lama yang id_room-nya masih kosong.
--    Hanya mengisi baris dengan id_room IS NULL.
update public.parents p
set id_room = r.id_room
from (
  -- Hanya autolink kalau admin punya tepat satu room, supaya tidak memilih
  -- room secara acak dari beberapa room yang sudah ada.
  select distinct on (id_admin) id_admin, id_room
  from public.family_room
  where id_admin in (
    select id_admin from public.family_room group by id_admin having count(*) = 1
  )
  order by id_admin, id_room
) r
where p.id_user::text = r.id_admin::text
  and p.id_room is null;

update public.child c
set id_room = r.id_room
from (
  -- Hanya autolink kalau admin punya tepat satu room, supaya tidak memilih
  -- room secara acak dari beberapa room yang sudah ada.
  select distinct on (id_admin) id_admin, id_room
  from public.family_room
  where id_admin in (
    select id_admin from public.family_room group by id_admin having count(*) = 1
  )
  order by id_admin, id_room
) r
where c.id_user::text = r.id_admin::text
  and c.id_room is null;

-- 4. Tambah policy SELECT/UPDATE. Policy lama tidak dihapus.
do $$
begin
  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'family_room' and policyname = 'oneplace_fix_room_select'
  ) then
    create policy oneplace_fix_room_select on public.family_room
      for select to authenticated
      using (public.oneplace_is_room_member(id_room::text, auth.uid()::text));
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'family_room' and policyname = 'oneplace_fix_room_update'
  ) then
    create policy oneplace_fix_room_update on public.family_room
      for update to authenticated
      using (id_admin::text = auth.uid()::text)
      with check (id_admin::text = auth.uid()::text);
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'parents' and policyname = 'oneplace_fix_parents_select'
  ) then
    create policy oneplace_fix_parents_select on public.parents
      for select to authenticated
      using (
        id_user::text = auth.uid()::text
        or public.oneplace_is_room_member(id_room::text, auth.uid()::text)
      );
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'parents' and policyname = 'oneplace_fix_parents_update'
  ) then
    create policy oneplace_fix_parents_update on public.parents
      for update to authenticated
      using (id_user::text = auth.uid()::text)
      with check (id_user::text = auth.uid()::text);
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'child' and policyname = 'oneplace_fix_child_select'
  ) then
    create policy oneplace_fix_child_select on public.child
      for select to authenticated
      using (
        id_user::text = auth.uid()::text
        or public.oneplace_is_room_member(id_room::text, auth.uid()::text)
      );
  end if;

  if not exists (
    select 1 from pg_policies where schemaname = 'public'
      and tablename = 'child' and policyname = 'oneplace_fix_child_update'
  ) then
    create policy oneplace_fix_child_update on public.child
      for update to authenticated
      using (id_user::text = auth.uid()::text)
      with check (id_user::text = auth.uid()::text);
  end if;
end $$;
