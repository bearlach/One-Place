create table if not exists public.room_gallery (
  id uuid primary key default gen_random_uuid(),
  id_room uuid not null references public.family_room(id_room) on delete cascade,
  id_uploader uuid not null,
  storage_path text not null,
  keterangan text,
  created_at timestamptz not null default now()
);

create index if not exists room_gallery_room_created_at_idx
  on public.room_gallery (id_room, created_at desc);

alter table public.room_gallery enable row level security;

drop policy if exists "room gallery select members" on public.room_gallery;
create policy "room gallery select members" on public.room_gallery
for select to authenticated
using (public.oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "room gallery insert own" on public.room_gallery;
create policy "room gallery insert own" on public.room_gallery
for insert to authenticated
with check (
  id_uploader = auth.uid()
  and public.oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "room gallery delete own or parent" on public.room_gallery;
create policy "room gallery delete own or parent" on public.room_gallery
for delete to authenticated
using (
  public.oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    id_uploader = auth.uid()
    or public.oneplace_is_room_parent(id_room::text, auth.uid()::text)
  )
);

grant select, insert, delete on public.room_gallery to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'room-gallery',
  'room-gallery',
  false,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "room gallery storage select members" on storage.objects;
create policy "room gallery storage select members" on storage.objects
for select to authenticated
using (
  bucket_id = 'room-gallery'
  and public.oneplace_room_member((storage.foldername(name))[1], auth.uid()::text)
);

drop policy if exists "room gallery storage insert own" on storage.objects;
create policy "room gallery storage insert own" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'room-gallery'
  and public.oneplace_room_member((storage.foldername(name))[1], auth.uid()::text)
  and (storage.foldername(name))[2] = auth.uid()::text
);

drop policy if exists "room gallery storage delete own or parent" on storage.objects;
create policy "room gallery storage delete own or parent" on storage.objects
for delete to authenticated
using (
  bucket_id = 'room-gallery'
  and public.oneplace_room_member((storage.foldername(name))[1], auth.uid()::text)
  and (
    (storage.foldername(name))[2] = auth.uid()::text
    or public.oneplace_is_room_parent((storage.foldername(name))[1], auth.uid()::text)
  )
);
