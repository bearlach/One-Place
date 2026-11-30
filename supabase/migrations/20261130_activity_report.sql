-- Migration: Activity Report + kategori & completed_at pada todos

alter table public.todos
  add column if not exists kategori text not null default 'rumah';

alter table public.todos
  drop constraint if exists todos_kategori_check;

alter table public.todos
  add constraint todos_kategori_check
  check (kategori in ('sekolah', 'rumah'));

alter table public.todos
  add column if not exists completed_at timestamptz;

create index if not exists todos_room_child_created_idx
  on public.todos (id_room, id_child, created_at desc);

create index if not exists todos_room_child_completed_idx
  on public.todos (id_room, id_child, completed_at desc);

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
     and new.kategori is not distinct from old.kategori
     and new.completed_at is not distinct from old.completed_at
     and new.status = 'menunggu_verifikasi' then
    return new;
  end if;

  raise exception 'Hanya orang tua yang dapat mengubah atau menghapus tugas';
end;
$$;

create or replace function public.oneplace_todos_set_completed_at()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if new.status in ('menunggu_verifikasi', 'selesai') and new.completed_at is null then
      new.completed_at := now();
    end if;
    return new;
  end if;

  if (
    new.status = 'menunggu_verifikasi'
    and old.status is distinct from 'menunggu_verifikasi'
    and new.completed_at is null
  ) or (
    new.status = 'selesai'
    and new.completed_at is null
  ) then
    new.completed_at := now();
  end if;

  return new;
end;
$$;

drop trigger if exists oneplace_todos_set_completed_at on public.todos;
create trigger oneplace_todos_set_completed_at
before insert or update on public.todos
for each row execute function public.oneplace_todos_set_completed_at();

create or replace view public.oneplace_activity_todo_view
with (security_invoker = true) as
select
  t.id_tugas,
  t.id_room,
  t.id_child,
  t.id_parent,
  t.judul,
  t.deskripsi_tugas,
  t.kategori,
  t.status,
  t.bukti_foto,
  t.created_at,
  t.completed_at,
  case
    when t.completed_at is null then null
    else round((extract(epoch from (t.completed_at - t.created_at)) / 60.0)::numeric, 1)
  end as duration_minutes,
  case
    when t.completed_at is not null and (t.completed_at - t.created_at) <= interval '1 day' then 'same_day'
    when t.completed_at is not null then 'over_one_day'
    when t.status = 'selesai' then 'unknown'
    else 'not_done'
  end as duration_bucket
from public.todos t
where public.oneplace_is_room_parent(t.id_room::text, auth.uid()::text);

grant select on public.oneplace_activity_todo_view to authenticated;

create or replace function public.oneplace_activity_report(
  p_child_id text,
  p_from timestamptz,
  p_to timestamptz,
  p_tz_offset_minutes integer default 420
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_user_id uuid := auth.uid();
  v_room_id text;
  v_is_premium boolean := false;
  v_tz_offset integer := greatest(-720, least(840, coalesce(p_tz_offset_minutes, 420)));
  v_to timestamptz := coalesce(p_to, now());
  v_from timestamptz := coalesce(p_from, now() - interval '7 days');
  v_min_free_from timestamptz;
  v_start_local_date date;
  v_end_local_date date;
  v_summary jsonb;
  v_categories jsonb;
  v_daily_completed jsonb;
  v_tasks jsonb;
  v_emergencies jsonb;
begin
  if v_user_id is null then
    raise exception 'Sesi login berakhir' using errcode = '42501';
  end if;

  if p_child_id is null or btrim(p_child_id) = '' then
    raise exception 'ID anak wajib diisi' using errcode = '22023';
  end if;

  select c.id_room::text
  into v_room_id
  from public.child c
  join public.parents p
    on p.id_room::text = c.id_room::text
   and p.id_user::text = v_user_id::text
  where c.id_user::text = p_child_id
    and c.id_room is not null
  limit 1;

  if v_room_id is null then
    raise exception 'Hanya orang tua dalam ruang keluarga yang sama yang boleh membaca laporan aktivitas anak' using errcode = '42501';
  end if;

  v_is_premium := public.oneplace_room_premium(v_room_id);

  if not v_is_premium then
    v_min_free_from :=
      (date_trunc('day', now() + make_interval(mins => v_tz_offset)) - interval '6 days')
      - make_interval(mins => v_tz_offset);
    v_from := greatest(v_from, v_min_free_from);
  end if;

  if v_to < v_from then
    v_to := now();
  end if;

  v_start_local_date := (v_from + make_interval(mins => v_tz_offset))::date;
  v_end_local_date := (v_to + make_interval(mins => v_tz_offset))::date;

  with room_todos as (
    select
      t.id_tugas::text as id_tugas,
      t.judul,
      coalesce(t.deskripsi_tugas, '') as deskripsi_tugas,
      coalesce(t.kategori, 'rumah') as kategori,
      coalesce(t.status, 'pending') as status,
      t.bukti_foto,
      t.created_at,
      t.completed_at,
      case
        when t.completed_at is null then null
        else round(greatest(0, extract(epoch from (t.completed_at - t.created_at)) / 60.0)::numeric, 1)
      end as duration_minutes,
      case
        when t.completed_at is not null and (t.completed_at - t.created_at) <= interval '1 day' then 'same_day'
        when t.completed_at is not null then 'over_one_day'
        when coalesce(t.status, 'pending') = 'selesai' then 'unknown'
        else 'not_done'
      end as duration_bucket
    from public.todos t
    where t.id_room::text = v_room_id
      and t.id_child::text = p_child_id
      and t.created_at >= v_from
      and t.created_at <= v_to
  ),
  emergency_events as (
    select
      min(n.created_at) as created_at,
      max(n.meta->>'location') as location
    from public.notifications n
    where n.id_room::text = v_room_id
      and n.id_sender::text = p_child_id
      and n.type = 'emergency'
      and n.created_at >= v_from
      and n.created_at <= v_to
    group by n.id_sender::text, date_trunc('minute', n.created_at)
  ),
  chat_stats as (
    select count(*)::int as chat_count
    from public.messages m
    where m.room_id::text = v_room_id
      and m.sender_id::text = p_child_id
      and m.created_at >= v_from
      and m.created_at <= v_to
  ),
  gallery_stats as (
    select count(*)::int as gallery_count
    from public.room_gallery rg
    where rg.id_room::text = v_room_id
      and rg.id_uploader::text = p_child_id
      and rg.created_at >= v_from
      and rg.created_at <= v_to
  )
  select
    jsonb_build_object(
      'total_tasks', count(*)::int,
      'completed_tasks', count(*) filter (where status = 'selesai')::int,
      'waiting_verification_tasks', count(*) filter (where status = 'menunggu_verifikasi')::int,
      'not_done_tasks', count(*) filter (where status <> 'selesai')::int,
      'same_day_count', count(*) filter (where duration_bucket = 'same_day')::int,
      'over_one_day_count', count(*) filter (where duration_bucket = 'over_one_day')::int,
      'avg_duration_minutes', round(avg(duration_minutes) filter (where duration_minutes is not null)::numeric, 1),
      'same_day_rate_pct', case
        when count(*) filter (where duration_bucket in ('same_day', 'over_one_day')) = 0 then null
        else round(
          (
            count(*) filter (where duration_bucket = 'same_day')::numeric
            / count(*) filter (where duration_bucket in ('same_day', 'over_one_day'))::numeric
          ) * 100,
          1
        )
      end,
      'completion_rate_pct', case
        when count(*) = 0 then 0
        else round((count(*) filter (where status = 'selesai')::numeric / count(*)::numeric) * 100, 1)
      end,
      'emergency_count', (select count(*)::int from emergency_events),
      'chat_count', (select chat_count from chat_stats),
      'gallery_count', (select gallery_count from gallery_stats)
    )
  into v_summary
  from room_todos;

  with cats as (
    select unnest(array['sekolah', 'rumah']) as kategori
  ),
  room_todos as (
    select
      coalesce(t.kategori, 'rumah') as kategori,
      coalesce(t.status, 'pending') as status,
      t.created_at,
      t.completed_at,
      case
        when t.completed_at is null then null
        else round(greatest(0, extract(epoch from (t.completed_at - t.created_at)) / 60.0)::numeric, 1)
      end as duration_minutes,
      case
        when t.completed_at is not null and (t.completed_at - t.created_at) <= interval '1 day' then 'same_day'
        when t.completed_at is not null then 'over_one_day'
        when coalesce(t.status, 'pending') = 'selesai' then 'unknown'
        else 'not_done'
      end as duration_bucket
    from public.todos t
    where t.id_room::text = v_room_id
      and t.id_child::text = p_child_id
      and t.created_at >= v_from
      and t.created_at <= v_to
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'kategori', c.kategori,
        'total', count(rt.kategori)::int,
        'completed', count(*) filter (where rt.status = 'selesai')::int,
        'waiting_verification', count(*) filter (where rt.status = 'menunggu_verifikasi')::int,
        'not_done', count(*) filter (where rt.kategori is not null and rt.status <> 'selesai')::int,
        'same_day_count', count(*) filter (where rt.duration_bucket = 'same_day')::int,
        'over_one_day_count', count(*) filter (where rt.duration_bucket = 'over_one_day')::int,
        'avg_duration_minutes', round(avg(rt.duration_minutes) filter (where rt.duration_minutes is not null)::numeric, 1),
        'same_day_rate_pct', case
          when count(*) filter (where rt.duration_bucket in ('same_day', 'over_one_day')) = 0 then null
          else round(
            (
              count(*) filter (where rt.duration_bucket = 'same_day')::numeric
              / count(*) filter (where rt.duration_bucket in ('same_day', 'over_one_day'))::numeric
            ) * 100,
            1
          )
        end,
        'completion_rate_pct', case
          when count(rt.kategori) = 0 then 0
          else round((count(*) filter (where rt.status = 'selesai')::numeric / count(rt.kategori)::numeric) * 100, 1)
        end
      )
      order by case when c.kategori = 'sekolah' then 0 else 1 end
    ),
    '[]'::jsonb
  )
  into v_categories
  from cats c
  left join room_todos rt on rt.kategori = c.kategori
  group by c.kategori;

  with day_series as (
    select gs::date as local_day
    from generate_series(v_start_local_date, v_end_local_date, interval '1 day') as gs
  ),
  completed_by_day as (
    select
      (t.completed_at + make_interval(mins => v_tz_offset))::date as local_day,
      coalesce(t.kategori, 'rumah') as kategori
    from public.todos t
    where t.id_room::text = v_room_id
      and t.id_child::text = p_child_id
      and t.completed_at is not null
      and t.completed_at >= v_from
      and t.completed_at <= v_to
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'date', to_char(ds.local_day, 'YYYY-MM-DD'),
        'completed', count(cbd.local_day)::int,
        'sekolah', count(*) filter (where cbd.kategori = 'sekolah')::int,
        'rumah', count(*) filter (where cbd.kategori = 'rumah')::int
      )
      order by ds.local_day asc
    ),
    '[]'::jsonb
  )
  into v_daily_completed
  from day_series ds
  left join completed_by_day cbd on cbd.local_day = ds.local_day
  group by ds.local_day;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id_tugas', t.id_tugas::text,
        'judul', t.judul,
        'deskripsi_tugas', coalesce(t.deskripsi_tugas, ''),
        'kategori', coalesce(t.kategori, 'rumah'),
        'status', coalesce(t.status, 'pending'),
        'created_at', t.created_at,
        'completed_at', t.completed_at,
        'bukti_foto', t.bukti_foto,
        'duration_minutes', case
          when t.completed_at is null then null
          else round(greatest(0, extract(epoch from (t.completed_at - t.created_at)) / 60.0)::numeric, 1)
        end,
        'duration_bucket', case
          when t.completed_at is not null and (t.completed_at - t.created_at) <= interval '1 day' then 'same_day'
          when t.completed_at is not null then 'over_one_day'
          when coalesce(t.status, 'pending') = 'selesai' then 'unknown'
          else 'not_done'
        end
      )
      order by t.created_at desc
    ),
    '[]'::jsonb
  )
  into v_tasks
  from public.todos t
  where t.id_room::text = v_room_id
    and t.id_child::text = p_child_id
    and t.created_at >= v_from
    and t.created_at <= v_to;

  with emergency_events as (
    select
      min(n.created_at) as created_at,
      max(n.meta->>'location') as location
    from public.notifications n
    where n.id_room::text = v_room_id
      and n.id_sender::text = p_child_id
      and n.type = 'emergency'
      and n.created_at >= v_from
      and n.created_at <= v_to
    group by n.id_sender::text, date_trunc('minute', n.created_at)
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'created_at', ee.created_at,
        'location', ee.location
      )
      order by ee.created_at desc
    ),
    '[]'::jsonb
  )
  into v_emergencies
  from emergency_events ee;

  return jsonb_build_object(
    'room_id', v_room_id,
    'child_id', p_child_id,
    'from', v_from,
    'to', v_to,
    'is_premium', v_is_premium,
    'summary', v_summary,
    'categories', v_categories,
    'daily_completed', v_daily_completed,
    'tasks', v_tasks,
    'emergencies', v_emergencies
  );
end;
$$;

grant execute on function public.oneplace_activity_report(text, timestamptz, timestamptz, integer) to authenticated;
