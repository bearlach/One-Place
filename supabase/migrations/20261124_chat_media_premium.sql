insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat-media',
  'chat-media',
  false,
  52428800,
  array['audio/mp4', 'audio/mpeg', 'audio/x-m4a', 'image/jpeg', 'image/png', 'video/mp4', 'video/quicktime']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create or replace function public.oneplace_room_premium(p_room_id text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select coalesce((
    select fr.is_premium = true
       and (fr.premium_expires_at is null or fr.premium_expires_at > now())
    from public.family_room fr
    where fr.id_room::text = p_room_id
  ), false);
$$;

create or replace function public.oneplace_room_member(p_room_id text, p_user_id text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.parents p
    where p.id_room::text = p_room_id and p.id_user::text = p_user_id
  ) or exists (
    select 1 from public.child c
    where c.id_room::text = p_room_id and c.id_user::text = p_user_id
  );
$$;

create or replace function public.oneplace_enforce_chat_media_premium()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.text like 'op_media_v1:%' then
    if not public.oneplace_room_premium(new.room_id::text) then
      raise exception 'Chat media requires an active Premium Family Room';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists oneplace_chat_media_premium on public.messages;
create trigger oneplace_chat_media_premium
before insert or update of text on public.messages
for each row execute function public.oneplace_enforce_chat_media_premium();

drop policy if exists "chat media insert" on storage.objects;
create policy "chat media insert" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[1] = 'chat'
  and public.oneplace_room_member((storage.foldername(name))[2], auth.uid()::text)
  and public.oneplace_room_premium((storage.foldername(name))[2])
  and (storage.foldername(name))[3] = auth.uid()::text
);

drop policy if exists "chat media select" on storage.objects;
create policy "chat media select" on storage.objects
for select to authenticated
using (
  bucket_id = 'chat-media'
  and public.oneplace_room_member((storage.foldername(name))[2], auth.uid()::text)
);

drop policy if exists "chat media delete" on storage.objects;
create policy "chat media delete" on storage.objects
for delete to authenticated
using (
  bucket_id = 'chat-media'
  and (storage.foldername(name))[3] = auth.uid()::text
);

create or replace function public.oneplace_enforce_chat_media_storage()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.bucket_id = 'chat-media' then
    if not public.oneplace_room_member((storage.foldername(new.name))[2], auth.uid()::text) then
      raise exception 'Not a member of this Family Room';
    end if;
    if not public.oneplace_room_premium((storage.foldername(new.name))[2]) then
      raise exception 'Chat media requires an active Premium Family Room';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists oneplace_chat_media_storage on storage.objects;
create trigger oneplace_chat_media_storage
before insert on storage.objects
for each row execute function public.oneplace_enforce_chat_media_storage();
