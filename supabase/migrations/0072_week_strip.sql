create or replace function parent_day_marks(p_parent_id uuid, p_from date, p_to date)
returns table (day date, mark text, answered_at text, quote text)
language sql stable security definer set search_path = public as $$
  select g.day,
         case
           when g.day > t.today or g.day < t.started then 'upcoming'
           when c.status in ('ok', 'accidental_ok') then 'ok'
           when c.status = 'not_ok' then 'not_ok'
           when t.archived is not null and g.day >= t.archived then 'off'
           when exists (select 1 from parent_pauses x
                        where x.parent_id = p.id
                          and g.day between x.starts_on and x.ends_on) then 'paused'
           when g.day = t.today then 'today'
           when r.morning_sent_at is not null and r.delivery_ok then 'missed'
           else 'off'
         end,
         case when c.status in ('ok', 'accidental_ok')
              then to_char(c.created_at at time zone p.timezone, 'HH24:MI') end,
         case when c.status = 'not_ok' then c.free_text end
  from parents p
  cross join lateral (
    select (now() at time zone p.timezone)::date               as today,
           parent_start_date(p.id)                             as started,
           (p.archived_at at time zone p.timezone)::date       as archived
  ) t
  cross join lateral (
    select d::date as day from generate_series(p_from, p_to, '1 day') as d
  ) g
  left join checkins c on c.parent_id = p.id and c.local_date = g.day
  left join daily_runs r on r.parent_id = p.id and r.local_date = g.day
  where p.id = p_parent_id;
$$;

revoke all on function parent_day_marks(uuid, date, date) from public, anon, authenticated;

create or replace function app_month(
  p_app_token uuid,
  p_year int,
  p_month int,
  p_parent_id uuid default null
)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_parent parents%rowtype;
  v_today  date;
  v_first  date;
  v_days   jsonb;
begin
  if p_month not between 1 and 12 or p_year not between 2020 and 2100 then
    return jsonb_build_object('today', null, 'days', '[]'::jsonb);
  end if;

  v_parent := app_parent_for(p_app_token, p_parent_id);
  if v_parent.id is null then return null; end if;

  v_today := (now() at time zone v_parent.timezone)::date;
  if make_date(p_year, p_month, 1) < date_trunc('month', v_today)::date
     and family_entitlement(p_app_token) is null then
    return jsonb_build_object('today', null, 'days', '[]'::jsonb);
  end if;
  v_first := make_date(p_year, p_month, 1);

  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
    'day',   extract(day from m.day)::int,
    'mark',  m.mark,
    'time',  m.answered_at,
    'quote', m.quote
  )) order by m.day), '[]'::jsonb)
  into v_days
  from parent_day_marks(v_parent.id, v_first,
                        (v_first + interval '1 month' - interval '1 day')::date) m;

  return jsonb_build_object(
    'today', case when date_trunc('month', v_today::timestamp)::date = v_first
                  then extract(day from v_today)::int end,
    'days',  v_days
  );
end;
$$;

create or replace function app_week(p_app_token uuid, p_parent_id uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_parent parents%rowtype;
  v_today  date;
begin
  v_parent := app_parent_for(p_app_token, p_parent_id);
  if v_parent.id is null then return null; end if;

  v_today := (now() at time zone v_parent.timezone)::date;
  return (
    select coalesce(jsonb_agg(m.mark order by m.day), '[]'::jsonb)
    from parent_day_marks(v_parent.id, v_today - 6, v_today) m
  );
end;
$$;

revoke all on function app_week(uuid, uuid) from public, anon, authenticated;
grant execute on function app_week(uuid, uuid) to anon, authenticated;
