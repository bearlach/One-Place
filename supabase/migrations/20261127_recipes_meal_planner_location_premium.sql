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

create or replace function public.oneplace_is_room_parent(p_room_id text, p_user_id text)
returns boolean
language sql
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.parents p
    where p.id_room::text = p_room_id and p.id_user::text = p_user_id
  );
$$;

create table if not exists public.recipes (
  id uuid primary key default gen_random_uuid(),
  id_room uuid not null references public.family_room(id_room) on delete cascade,
  id_user uuid not null,
  nama_makanan text not null,
  foto_path text,
  deskripsi text not null default '',
  bahan_bahan jsonb not null default '[]'::jsonb,
  langkah_langkah jsonb not null default '[]'::jsonb,
  waktu_memasak text,
  porsi integer,
  kategori text not null default 'Breakfast'
    check (kategori in ('Breakfast', 'Lunch', 'Dinner', 'Snack', 'Dessert')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists recipes_id_room_created_at_idx
  on public.recipes (id_room, created_at desc);

alter table public.recipes enable row level security;

drop policy if exists "recipes select room members" on public.recipes;
create policy "recipes select room members" on public.recipes
for select to authenticated
using (public.oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "recipes insert own" on public.recipes;
create policy "recipes insert own" on public.recipes
for insert to authenticated
with check (
  auth.uid() = id_user
  and public.oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "recipes update own" on public.recipes;
create policy "recipes update own" on public.recipes
for update to authenticated
using (auth.uid() = id_user)
with check (auth.uid() = id_user);

drop policy if exists "recipes delete own" on public.recipes;
create policy "recipes delete own" on public.recipes
for delete to authenticated
using (auth.uid() = id_user);

create table if not exists public.meal_plans (
  id uuid primary key default gen_random_uuid(),
  id_room uuid not null references public.family_room(id_room) on delete cascade,
  id_parent uuid not null,
  tanggal date not null,
  waktu_makan text not null
    check (waktu_makan in ('Breakfast', 'Lunch', 'Dinner', 'Snack')),
  recipe_id uuid references public.recipes(id) on delete set null,
  nama_makanan text,
  foto_path text,
  catatan text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint meal_plans_food_check check (
    recipe_id is not null or (nama_makanan is not null and length(trim(nama_makanan)) > 0)
  )
);

create index if not exists meal_plans_room_date_idx
  on public.meal_plans (id_room, tanggal);

alter table public.meal_plans enable row level security;

drop policy if exists "meal plans select room members" on public.meal_plans;
create policy "meal plans select room members" on public.meal_plans
for select to authenticated
using (public.oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "meal plans manage parents" on public.meal_plans;
create policy "meal plans manage parents" on public.meal_plans
for insert to authenticated
with check (public.oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "meal plans update parents" on public.meal_plans;
create policy "meal plans update parents" on public.meal_plans
for update to authenticated
using (public.oneplace_is_room_parent(id_room::text, auth.uid()::text))
with check (public.oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "meal plans delete parents" on public.meal_plans;
create policy "meal plans delete parents" on public.meal_plans
for delete to authenticated
using (public.oneplace_is_room_parent(id_room::text, auth.uid()::text));

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'recipe-photos',
  'recipe-photos',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "recipe photos insert" on storage.objects;
create policy "recipe photos insert" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'recipe-photos'
  and (storage.foldername(name))[1] in ('recipes', 'meal-plans')
  and public.oneplace_room_member((storage.foldername(name))[2], auth.uid()::text)
  and (storage.foldername(name))[3] = auth.uid()::text
);

drop policy if exists "recipe photos select" on storage.objects;
create policy "recipe photos select" on storage.objects
for select to authenticated
using (
  bucket_id = 'recipe-photos'
  and public.oneplace_room_member((storage.foldername(name))[2], auth.uid()::text)
);

drop policy if exists "recipe photos delete" on storage.objects;
create policy "recipe photos delete" on storage.objects
for delete to authenticated
using (
  bucket_id = 'recipe-photos'
  and (storage.foldername(name))[3] = auth.uid()::text
);

alter table public.location enable row level security;

drop policy if exists "location room member select" on public.location;
create policy "location room member select" on public.location
for select to authenticated
using (public.oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "location room member insert" on public.location;
create policy "location room member insert" on public.location
for insert to authenticated
with check (
  auth.uid() = id_user
  and public.oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "location premium select" on public.location;
create policy "location premium select" on public.location
as restrictive for select to authenticated
using (
  public.oneplace_room_member(id_room::text, auth.uid()::text)
  and public.oneplace_room_premium(id_room::text)
);

drop policy if exists "location premium insert" on public.location;
create policy "location premium insert" on public.location
as restrictive for insert to authenticated
with check (
  auth.uid() = id_user
  and public.oneplace_room_member(id_room::text, auth.uid()::text)
  and public.oneplace_room_premium(id_room::text)
);

drop policy if exists "location premium update" on public.location;
create policy "location premium update" on public.location
as restrictive for update to authenticated
using (public.oneplace_room_premium(id_room::text))
with check (public.oneplace_room_premium(id_room::text));

drop policy if exists "location keep history" on public.location;
create policy "location keep history" on public.location
as restrictive for delete to authenticated
using (false);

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

create or replace function public.oneplace_enforce_chat_media_storage()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.bucket_id = 'chat-media' then
    if (storage.foldername(new.name))[1] <> 'chat' then
      raise exception 'Invalid chat media path';
    end if;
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

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'chat-media',
  'chat-media',
  false,
  52428800,
  array['audio/mp4', 'audio/mpeg', 'audio/x-m4a', 'image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime']
)
on conflict (id) do update set
  public = false,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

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

drop policy if exists "chat media member restrictive" on storage.objects;
create policy "chat media member restrictive" on storage.objects
as restrictive for select to authenticated
using (
  bucket_id <> 'chat-media'
  or public.oneplace_room_member((storage.foldername(name))[2], auth.uid()::text)
);
