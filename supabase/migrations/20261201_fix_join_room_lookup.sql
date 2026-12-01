-- Perbaikan: anak (atau anggota baru) tidak bisa gabung room karena RLS
-- family_room hanya mengizinkan SELECT untuk anggota yang sudah bergabung.
-- Fungsi SECURITY DEFINER ini mengizinkan user terautentikasi mencari room
-- berdasarkan kode yang tepat beserta jumlah anggotanya.

create or replace function public.oneplace_lookup_room_by_code(p_kode text)
returns table (
  id_room uuid,
  nama_room text,
  kode text,
  id_admin uuid,
  photo_url text,
  features jsonb,
  member_count bigint
)
language sql
security definer
set search_path = public, pg_temp
as $$
  select
    f.id_room,
    f.nama_room,
    f.kode,
    f.id_admin,
    f.photo_url,
    to_jsonb(f.features) as features,
    (
      (select count(*) from public.parents p where p.id_room = f.id_room) +
      (select count(*) from public.child c where c.id_room = f.id_room)
    ) as member_count
  from public.family_room f
  where upper(trim(f.kode)) = upper(trim(p_kode))
  limit 1;
$$;

grant execute on function public.oneplace_lookup_room_by_code(text) to authenticated;

