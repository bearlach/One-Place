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

grant execute on function public.oneplace_room_member(text, text) to authenticated;
grant execute on function public.oneplace_is_room_parent(text, text) to authenticated;
grant execute on function public.oneplace_room_premium(text) to authenticated;

alter table public.todos enable row level security;

drop policy if exists "role todos select" on public.todos;
create policy "role todos select" on public.todos
for select to authenticated
using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
);

drop policy if exists "role todos insert" on public.todos;
create policy "role todos insert" on public.todos
for insert to authenticated
with check (
  oneplace_is_room_parent(id_room::text, auth.uid()::text)
  and id_parent::text = auth.uid()::text
  and exists (
    select 1 from public.child c
    where c.id_room::text = id_room::text
      and c.id_user::text = id_child::text
  )
);

drop policy if exists "role todos update" on public.todos;
create policy "role todos update" on public.todos
for update to authenticated
using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
)
with check (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
);

drop policy if exists "role todos delete" on public.todos;
create policy "role todos delete" on public.todos
for delete to authenticated
using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role todos enforce select" on public.todos;
create policy "role todos enforce select" on public.todos as restrictive
for select using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
);

drop policy if exists "role todos enforce insert" on public.todos;
create policy "role todos enforce insert" on public.todos as restrictive
for insert with check (
  oneplace_is_room_parent(id_room::text, auth.uid()::text)
  and id_parent::text = auth.uid()::text
);

drop policy if exists "role todos enforce update" on public.todos;
create policy "role todos enforce update" on public.todos as restrictive
for update using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
)
with check (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    oneplace_is_room_parent(id_room::text, auth.uid()::text)
    or id_child::text = auth.uid()::text
  )
);

drop policy if exists "role todos enforce delete" on public.todos;
create policy "role todos enforce delete" on public.todos as restrictive
for delete using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

create or replace function public.oneplace_todos_role_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if oneplace_is_room_parent(new.id_room::text, auth.uid()::text) then
    return new;
  end if;

  if new.id_child::text = auth.uid()::text
     and new.id_child is not distinct from old.id_child
     and new.id_parent is not distinct from old.id_parent
     and new.judul is not distinct from old.judul
     and new.deskripsi_tugas is not distinct from old.deskripsi_tugas
     and new.status = 'menunggu_verifikasi' then
    return new;
  end if;

  raise exception 'Hanya orang tua yang dapat mengubah atau menghapus tugas';
end;
$$;

drop trigger if exists oneplace_todos_role_guard on public.todos;
create trigger oneplace_todos_role_guard
before update on public.todos
for each row execute function public.oneplace_todos_role_guard();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chore-proof', 'chore-proof', true, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "role chore-proof insert own" on storage.objects;
create policy "role chore-proof insert own" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'chore-proof'
  and split_part(name, '/', 1) = 'chores'
  and oneplace_room_member(split_part(name, '/', 2), auth.uid()::text)
  and split_part(name, '/', 3) = auth.uid()::text
);

drop policy if exists "role chore-proof select members" on storage.objects;
create policy "role chore-proof select members" on storage.objects
for select to authenticated
using (
  bucket_id = 'chore-proof'
  and split_part(name, '/', 1) = 'chores'
  and oneplace_room_member(split_part(name, '/', 2), auth.uid()::text)
);

drop policy if exists "role chore-proof delete own" on storage.objects;
create policy "role chore-proof delete own" on storage.objects
for delete to authenticated
using (
  bucket_id = 'chore-proof'
  and split_part(name, '/', 1) = 'chores'
  and split_part(name, '/', 3) = auth.uid()::text
);

drop policy if exists "role recipes require member update" on public.recipes;
create policy "role recipes require member update" on public.recipes as restrictive
for update
using (oneplace_room_member(id_room::text, auth.uid()::text))
with check (oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "role recipes require member delete" on public.recipes;
create policy "role recipes require member delete" on public.recipes as restrictive
for delete
using (oneplace_room_member(id_room::text, auth.uid()::text));

alter table public.meal_plans enable row level security;

drop policy if exists "role meal_plans select parent" on public.meal_plans;
create policy "role meal_plans select parent" on public.meal_plans
for select to authenticated
using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role meal_plans insert parent" on public.meal_plans;
create policy "role meal_plans insert parent" on public.meal_plans
for insert to authenticated
with check (
  oneplace_is_room_parent(id_room::text, auth.uid()::text)
  and id_parent::text = auth.uid()::text
);

drop policy if exists "role meal_plans update parent" on public.meal_plans;
create policy "role meal_plans update parent" on public.meal_plans
for update to authenticated
using (oneplace_is_room_parent(id_room::text, auth.uid()::text))
with check (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role meal_plans delete parent" on public.meal_plans;
create policy "role meal_plans delete parent" on public.meal_plans
for delete to authenticated
using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role meal_plans enforce select" on public.meal_plans;
create policy "role meal_plans enforce select" on public.meal_plans as restrictive
for select using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role meal_plans enforce insert" on public.meal_plans;
create policy "role meal_plans enforce insert" on public.meal_plans as restrictive
for insert with check (
  oneplace_is_room_parent(id_room::text, auth.uid()::text)
  and id_parent::text = auth.uid()::text
);

drop policy if exists "role meal_plans enforce update" on public.meal_plans;
create policy "role meal_plans enforce update" on public.meal_plans as restrictive
for update using (oneplace_is_room_parent(id_room::text, auth.uid()::text))
with check (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role meal_plans enforce delete" on public.meal_plans;
create policy "role meal_plans enforce delete" on public.meal_plans as restrictive
for delete using (oneplace_is_room_parent(id_room::text, auth.uid()::text));

drop policy if exists "role recipe-photos meal-plans select parent" on storage.objects;
create policy "role recipe-photos meal-plans select parent" on storage.objects as restrictive
for select using (
  not (bucket_id = 'recipe-photos' and split_part(name, '/', 1) = 'meal-plans')
  or oneplace_is_room_parent(split_part(name, '/', 2), auth.uid()::text)
);

drop policy if exists "role recipe-photos meal-plans insert parent" on storage.objects;
create policy "role recipe-photos meal-plans insert parent" on storage.objects as restrictive
for insert with check (
  not (bucket_id = 'recipe-photos' and split_part(name, '/', 1) = 'meal-plans')
  or oneplace_is_room_parent(split_part(name, '/', 2), auth.uid()::text)
);

drop policy if exists "role recipe-photos meal-plans delete parent" on storage.objects;
create policy "role recipe-photos meal-plans delete parent" on storage.objects as restrictive
for delete using (
  not (bucket_id = 'recipe-photos' and split_part(name, '/', 1) = 'meal-plans')
  or oneplace_is_room_parent(split_part(name, '/', 2), auth.uid()::text)
);

alter table public.notifications enable row level security;

drop policy if exists "role notifications select recipient" on public.notifications;
create policy "role notifications select recipient" on public.notifications
for select to authenticated
using (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role notifications insert member" on public.notifications;
create policy "role notifications insert member" on public.notifications
for insert to authenticated
with check (
  id_sender::text = auth.uid()::text
  and id_recipient::text <> id_sender::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_member(id_room::text, id_recipient::text)
);

drop policy if exists "role notifications update recipient" on public.notifications;
create policy "role notifications update recipient" on public.notifications
for update to authenticated
using (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
)
with check (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role notifications enforce select" on public.notifications;
create policy "role notifications enforce select" on public.notifications as restrictive
for select using (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role notifications enforce insert" on public.notifications;
create policy "role notifications enforce insert" on public.notifications as restrictive
for insert with check (
  id_sender::text = auth.uid()::text
  and id_recipient::text <> id_sender::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_member(id_room::text, id_recipient::text)
);

drop policy if exists "role notifications enforce update" on public.notifications;
create policy "role notifications enforce update" on public.notifications as restrictive
for update using (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
)
with check (
  id_recipient::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

alter table public.messages enable row level security;

drop policy if exists "role messages select member" on public.messages;
create policy "role messages select member" on public.messages
for select to authenticated
using (
  oneplace_room_member(room_id::text, auth.uid()::text)
  and (
    receiver_id is null
    or receiver_id::text = auth.uid()::text
    or sender_id::text = auth.uid()::text
  )
);

drop policy if exists "role messages insert own member" on public.messages;
create policy "role messages insert own member" on public.messages
for insert to authenticated
with check (
  sender_id::text = auth.uid()::text
  and oneplace_room_member(room_id::text, auth.uid()::text)
);

drop policy if exists "role messages enforce select" on public.messages;
create policy "role messages enforce select" on public.messages as restrictive
for select using (
  oneplace_room_member(room_id::text, auth.uid()::text)
  and (
    receiver_id is null
    or receiver_id::text = auth.uid()::text
    or sender_id::text = auth.uid()::text
  )
);

drop policy if exists "role messages enforce insert" on public.messages;
create policy "role messages enforce insert" on public.messages as restrictive
for insert with check (
  sender_id::text = auth.uid()::text
  and oneplace_room_member(room_id::text, auth.uid()::text)
);

alter table public.tombol_darurat enable row level security;

drop policy if exists "role tombol_darurat select own" on public.tombol_darurat;
create policy "role tombol_darurat select own" on public.tombol_darurat
for select to authenticated
using (id_user::text = auth.uid()::text);

drop policy if exists "role tombol_darurat insert own" on public.tombol_darurat;
create policy "role tombol_darurat insert own" on public.tombol_darurat
for insert to authenticated
with check (id_user::text = auth.uid()::text);

drop policy if exists "role tombol_darurat update own" on public.tombol_darurat;
create policy "role tombol_darurat update own" on public.tombol_darurat
for update to authenticated
using (id_user::text = auth.uid()::text)
with check (id_user::text = auth.uid()::text);

drop policy if exists "role tombol_darurat enforce own" on public.tombol_darurat;
create policy "role tombol_darurat enforce own" on public.tombol_darurat as restrictive
for all
using (id_user::text = auth.uid()::text)
with check (id_user::text = auth.uid()::text);

alter table public.location enable row level security;

drop policy if exists "role location select member premium" on public.location;
create policy "role location select member premium" on public.location
for select to authenticated
using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
);

drop policy if exists "role location insert own member premium" on public.location;
create policy "role location insert own member premium" on public.location
for insert to authenticated
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
);

drop policy if exists "role location update own member premium" on public.location;
create policy "role location update own member premium" on public.location
for update to authenticated
using (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
)
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
);

drop policy if exists "role location enforce update" on public.location;
create policy "role location enforce update" on public.location as restrictive
for update
using (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
)
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
  and oneplace_room_premium(id_room::text)
);

create table if not exists public.karakter (
  id_user uuid not null,
  pakaian text
);

alter table public.karakter enable row level security;

drop policy if exists "role karakter select own" on public.karakter;
create policy "role karakter select own" on public.karakter
for select to authenticated
using (id_user::text = auth.uid()::text);

drop policy if exists "role karakter insert own" on public.karakter;
create policy "role karakter insert own" on public.karakter
for insert to authenticated
with check (id_user::text = auth.uid()::text);

drop policy if exists "role karakter update own" on public.karakter;
create policy "role karakter update own" on public.karakter
for update to authenticated
using (id_user::text = auth.uid()::text)
with check (id_user::text = auth.uid()::text);

drop policy if exists "role karakter enforce own" on public.karakter;
create policy "role karakter enforce own" on public.karakter as restrictive
for all
using (id_user::text = auth.uid()::text)
with check (id_user::text = auth.uid()::text);

grant select, insert, update on public.karakter to authenticated;

create table if not exists public.calendar_events (
  id uuid primary key default gen_random_uuid(),
  id_room uuid not null references public.family_room(id_room) on delete cascade,
  id_user uuid not null,
  tanggal date not null,
  judul text not null,
  deskripsi text,
  created_at timestamptz not null default now()
);

create index if not exists calendar_events_room_tanggal_idx
on public.calendar_events (id_room, tanggal);

alter table public.calendar_events enable row level security;

drop policy if exists "role calendar_events select members" on public.calendar_events;
create policy "role calendar_events select members" on public.calendar_events
for select to authenticated
using (oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "role calendar_events insert own member" on public.calendar_events;
create policy "role calendar_events insert own member" on public.calendar_events
for insert to authenticated
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role calendar_events enforce select" on public.calendar_events;
create policy "role calendar_events enforce select" on public.calendar_events as restrictive
for select using (oneplace_room_member(id_room::text, auth.uid()::text));

drop policy if exists "role calendar_events enforce insert" on public.calendar_events;
create policy "role calendar_events enforce insert" on public.calendar_events as restrictive
for insert with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

grant select, insert on public.calendar_events to authenticated;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('room-photos', 'room-photos', true, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "role room-photos insert own room" on storage.objects;
create policy "role room-photos insert own room" on storage.objects
for insert to authenticated
with check (
  bucket_id = 'room-photos'
  and split_part(name, '/', 1) = 'gallery'
  and oneplace_room_member(split_part(name, '/', 2), auth.uid()::text)
  and split_part(name, '/', 3) = auth.uid()::text
);

drop policy if exists "role room-photos select room" on storage.objects;
create policy "role room-photos select room" on storage.objects
for select to authenticated
using (
  bucket_id = 'room-photos'
  and (
    split_part(name, '/', 1) <> 'gallery'
    or oneplace_room_member(split_part(name, '/', 2), auth.uid()::text)
  )
);

drop policy if exists "role room-photos delete own" on storage.objects;
create policy "role room-photos delete own" on storage.objects
for delete to authenticated
using (
  bucket_id = 'room-photos'
  and split_part(name, '/', 1) = 'gallery'
  and split_part(name, '/', 3) = auth.uid()::text
);
