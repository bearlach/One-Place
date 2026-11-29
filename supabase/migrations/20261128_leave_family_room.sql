create or replace function public.oneplace_leave_room(p_room_id text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_is_owner boolean := false;
  v_other_members integer := 0;
  v_parent_updated integer := 0;
  v_child_updated integer := 0;
begin
  if v_user_id is null then
    raise exception 'Sesi berakhir. Silakan login lagi.' using errcode = '42501';
  end if;

  if not public.oneplace_room_member(p_room_id, v_user_id::text) then
    return 'not_member';
  end if;

  select exists (
    select 1 from public.family_room fr
    where fr.id_room::text = p_room_id and fr.id_admin::text = v_user_id::text
  ) into v_is_owner;

  if v_is_owner then
    select count(*) into v_other_members from (
      select p.id_user from public.parents p
      where p.id_room::text = p_room_id and p.id_user <> v_user_id
      union
      select c.id_user from public.child c
      where c.id_room::text = p_room_id and c.id_user <> v_user_id
    ) as others;

    if v_other_members > 0 then
      raise exception 'Kepemilikan ruang keluarga harus dialihkan terlebih dahulu kepada orang tua lain.' using errcode = 'P0001';
    end if;
  end if;

  update public.parents
  set id_room = null
  where id_room::text = p_room_id and id_user = v_user_id;
  get diagnostics v_parent_updated = row_count;

  update public.child
  set id_room = null
  where id_room::text = p_room_id and id_user = v_user_id;
  get diagnostics v_child_updated = row_count;

  if v_parent_updated + v_child_updated = 0 then
    return 'not_member';
  end if;

  return 'left';
end;
$$;

create or replace function public.oneplace_transfer_room_owner(p_room_id text, p_new_owner_id text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Sesi berakhir. Silakan login lagi.' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.family_room fr
    where fr.id_room::text = p_room_id and fr.id_admin::text = v_user_id::text
  ) then
    raise exception 'Hanya pemilik ruang keluarga yang bisa mengalihkan kepemilikan.' using errcode = '42501';
  end if;

  if p_new_owner_id = v_user_id::text then
    raise exception 'Pemilik ruang keluarga tidak bisa dialihkan kepada diri sendiri.' using errcode = 'P0001';
  end if;

  if not exists (
    select 1 from public.parents p
    where p.id_room::text = p_room_id and p.id_user::text = p_new_owner_id
  ) then
    raise exception 'Penerima kepemilikan harus orang tua lain yang masih menjadi anggota ruang ini.' using errcode = 'P0001';
  end if;

  update public.family_room
  set id_admin = p_new_owner_id::uuid
  where id_room::text = p_room_id;

  return 'transferred';
end;
$$;

revoke all on function public.oneplace_leave_room(text) from public, anon;
grant execute on function public.oneplace_leave_room(text) to authenticated;

revoke all on function public.oneplace_transfer_room_owner(text, text) from public, anon;
grant execute on function public.oneplace_transfer_room_owner(text, text) to authenticated;
