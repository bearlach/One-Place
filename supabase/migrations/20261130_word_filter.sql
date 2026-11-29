create table if not exists public.blocked_words (
  word text primary key,
  aktif boolean not null default true
);

alter table public.blocked_words enable row level security;

revoke all on public.blocked_words from public, anon, authenticated;
grant all on public.blocked_words to service_role;

create or replace function public.oneplace_sensor_text(t text)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  normalized_text text;
  normalized_words text[];
  normalized_word text;
  output_text text := '';
  text_length integer;
  word_length integer;
  match_end integer;
  i integer := 1;
  matched boolean;
begin
  if t is null then
    return null;
  end if;

  normalized_text := translate(lower(t), '431705@$', 'aeitosas');

  select array_agg(normalized_candidate order by char_length(normalized_candidate) desc)
  into normalized_words
  from (
    select translate(btrim(lower(bw.word)), '431705@$', 'aeitosas') as normalized_candidate
    from public.blocked_words bw
    where bw.aktif
      and bw.word is not null
      and btrim(bw.word) <> ''
  ) as candidates;

  if normalized_words is null or cardinality(normalized_words) = 0 then
    return t;
  end if;

  text_length := char_length(normalized_text);

  while i <= text_length loop
    matched := false;

    foreach normalized_word in array normalized_words loop
      word_length := char_length(normalized_word);
      match_end := i + word_length - 1;

      if match_end <= text_length
        and substr(normalized_text, i, word_length) = normalized_word
        and (i = 1 or substr(normalized_text, i - 1, 1) !~ '[[:alnum:]_]')
        and (match_end = text_length or substr(normalized_text, match_end + 1, 1) !~ '[[:alnum:]_]')
      then
        output_text := output_text || repeat('*', char_length(substr(t, i, word_length)));
        i := match_end + 1;
        matched := true;
        exit;
      end if;
    end loop;

    if not matched then
      output_text := output_text || substr(t, i, 1);
      i := i + 1;
    end if;
  end loop;

  return output_text;
end;
$$;

create or replace function public.oneplace_apply_word_filter()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.text is null then
    return new;
  end if;

  if new.text like 'op_media_v1:%' then
    return new;
  end if;

  if new.text like '🚨%' then
    return new;
  end if;

  if new.sender_id is null then
    return new;
  end if;

  new.text := public.oneplace_sensor_text(new.text);
  return new;
end;
$$;

drop trigger if exists oneplace_word_filter_messages on public.messages;
create trigger oneplace_word_filter_messages
before insert or update of text on public.messages
for each row execute function public.oneplace_apply_word_filter();
