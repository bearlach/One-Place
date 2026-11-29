alter table public.calendar_events
  add column if not exists jam time,
  add column if not exists ulang text not null default 'tidak';

update public.calendar_events
set ulang = 'tidak'
where ulang is null;

alter table public.calendar_events
  alter column ulang set default 'tidak',
  alter column ulang set not null;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'calendar_events_ulang_check'
      and conrelid = 'public.calendar_events'::regclass
  ) then
    alter table public.calendar_events
      add constraint calendar_events_ulang_check
      check (ulang in ('tidak', 'mingguan', 'bulanan', 'tahunan'));
  end if;
end $$;

drop policy if exists "role calendar_events update author" on public.calendar_events;
create policy "role calendar_events update author" on public.calendar_events
for update to authenticated
using (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
)
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role calendar_events delete author or parent" on public.calendar_events;
create policy "role calendar_events delete author or parent" on public.calendar_events
for delete to authenticated
using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    id_user::text = auth.uid()::text
    or oneplace_is_room_parent(id_room::text, auth.uid()::text)
  )
);

drop policy if exists "role calendar_events enforce update" on public.calendar_events;
create policy "role calendar_events enforce update" on public.calendar_events as restrictive
for update
using (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
)
with check (
  id_user::text = auth.uid()::text
  and oneplace_room_member(id_room::text, auth.uid()::text)
);

drop policy if exists "role calendar_events enforce delete" on public.calendar_events;
create policy "role calendar_events enforce delete" on public.calendar_events as restrictive
for delete
using (
  oneplace_room_member(id_room::text, auth.uid()::text)
  and (
    id_user::text = auth.uid()::text
    or oneplace_is_room_parent(id_room::text, auth.uid()::text)
  )
);

grant update, delete on public.calendar_events to authenticated;
