-- Staging data for the App Store screenshots: four throwaway families, a
-- Russian and an English pair, each with one parent and with two. Every
-- parent gets two months of tidy history counted back from today, so the
-- shots never look dated.
--
-- Owners are placeholder accounts tagged in their metadata, which is how
-- unstage.sql finds everything again. Parents sit in the demo state: the
-- real schedule and Telegram never touch them.
--
--   supabase db query --linked -f appstore/unstage.sql
--   supabase db query --linked -f appstore/stage.sql
do $$
declare
  cfg     record;
  v_owner uuid;
  v_fam   uuid;
  v_mom   uuid;
  v_dad   uuid;
  v_med   uuid;
  v_msg   uuid;
  v_at    timestamptz;
  v_today date;
  v_day   date;
  v_n     int;
  v_tg    bigint := 1000000000100;
  v_gaps  int[] := array[1, 3, 6, 10];
begin
  for cfg in
    select * from (values
      ('ru-one', 'ru', false, 'Артём', 'Мама', 'Самара', 'Папа', 'Казань',
       'давление поднялось, лежу',
       array['Таблетка от давления', 'Витамин D'],
       array['Испекла твою любимую шарлотку. Жаль, что ты далеко.',
             'Гуляла у Волги, погода чудесная.',
             'Была у врача, давление в норме.',
             'Соседка заходила на чай. У меня всё хорошо.'],
       array['Мам, в субботу приеду. Оставь кусочек!',
             'Здорово! В следующий раз пришли фото.']),
      ('ru-two', 'ru', true, 'Артём', 'Мама', 'Самара', 'Папа', 'Казань',
       'давление поднялось, лежу',
       array['Таблетка от давления', 'Витамин D'],
       array['Испекла твою любимую шарлотку. Жаль, что ты далеко.',
             'Гуляла у Волги, погода чудесная.',
             'Была у врача, давление в норме.',
             'Соседка заходила на чай. У меня всё хорошо.'],
       array['Мам, в субботу приеду. Оставь кусочек!',
             'Здорово! В следующий раз пришли фото.']),
      ('en-one', 'en', false, 'Artem', 'Mom', 'Samara', 'Dad', 'Kazan',
       'blood pressure is up, resting today',
       array['Blood pressure pill', 'Vitamin D'],
       array['Baked your favourite apple pie. Wish you were closer.',
             'Walked by the river, the weather is lovely.',
             'Saw the doctor, blood pressure is normal.',
             'The neighbour dropped by for tea. All good here.'],
       array['Mom, I''m coming on Saturday. Save me a slice!',
             'Lovely! Send a photo next time.']),
      ('en-two', 'en', true, 'Artem', 'Mom', 'Samara', 'Dad', 'Kazan',
       'blood pressure is up, resting today',
       array['Blood pressure pill', 'Vitamin D'],
       array['Baked your favourite apple pie. Wish you were closer.',
             'Walked by the river, the weather is lovely.',
             'Saw the doctor, blood pressure is normal.',
             'The neighbour dropped by for tea. All good here.'],
       array['Mom, I''m coming on Saturday. Save me a slice!',
             'Lovely! Send a photo next time.'])
    ) as t(slug, lang, two, child, mom, mom_city, dad, dad_city,
           not_ok_words, meds, messages, replies)
  loop
    v_owner := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, is_anonymous, raw_user_meta_data)
    values (v_owner, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
            true, jsonb_build_object('store_shots', cfg.slug));

    insert into families (owner_id) values (v_owner) returning id into v_fam;
    insert into family_members (family_id, user_id, role, child_gender, display_name, timezone)
    values (v_fam, v_owner, 'owner', 'son', cfg.child, 'Europe/Moscow');

    -- Past months sit behind the subscription, and the history shot needs one.
    perform admin_set_entitlement(v_fam, 'premium');

    v_tg := v_tg + 1;
    insert into parents (family_id, kind, gender, display_name, address_form, city, timezone,
                         checkin_time, window_min, telegram_user_id, bot_state, lang, created_at)
    values (v_fam, 'mom', 'f', cfg.mom, cfg.mom, cfg.mom_city, 'Europe/Samara',
            time '09:00', 180, v_tg, 'demo', cfg.lang, now() - interval '75 days')
    returning id into v_mom;

    -- One quiet day and one day in her own words, both inside last month.
    v_today := (now() at time zone 'Europe/Samara')::date;
    for v_n in 0..59 loop
      v_day := v_today - v_n;
      insert into daily_runs (parent_id, local_date, morning_sent_at, delivery_ok)
      values (v_mom, v_day, (v_day + time '09:00') at time zone 'Europe/Samara', true);
      continue when v_n = 31;
      if v_n = 27 then
        insert into checkins (parent_id, local_date, status, source, not_ok_kind, free_text, created_at)
        values (v_mom, v_day, 'not_ok', 'text', 'health', cfg.not_ok_words,
                (v_day + time '09:14') at time zone 'Europe/Samara');
      else
        insert into checkins (parent_id, local_date, status, source, created_at)
        values (v_mom, v_day, 'ok', 'button',
                ((v_day + time '09:02') + make_interval(mins => (v_n * 7) % 19))
                  at time zone 'Europe/Samara');
      end if;
    end loop;

    -- Two medicines, the second still ahead today: the card reads "1 of 2".
    for v_n in 1..2 loop
      insert into meds (parent_id, title, human_text, times)
      values (v_mom, cfg.meds[v_n], cfg.meds[v_n],
              array[case when v_n = 1 then time '09:30' else time '10:00' end])
      returning id into v_med;
      insert into med_events (med_id, local_date, slot, status, created_at)
      select v_med, v_today - d,
             case when v_n = 1 then time '09:30' else time '10:00' end, 'taken',
             ((v_today - d) + case when v_n = 1 then time '09:31' else time '10:04' end)
               at time zone 'Europe/Samara'
      from generate_series(case when v_n = 1 then 0 else 1 end, 30) as d;
    end loop;

    -- Four notes from her; the two latest already answered.
    for v_n in 1..4 loop
      v_at := ((v_today - v_gaps[v_n] + time '18:20') - make_interval(mins => v_n * 47))
                at time zone 'Europe/Samara';
      insert into parent_messages (family_id, parent_id, kind, body, created_at)
      values (v_fam, v_mom, 'text', cfg.messages[v_n], v_at)
      returning id into v_msg;
      if v_n <= 2 then
        insert into postcards (family_id, parent_id, author_name, body, created_at, sent_at, reply_to)
        values (v_fam, v_mom, cfg.child, cfg.replies[v_n],
                v_at + interval '12 minutes', v_at + interval '13 minutes', v_msg);
      end if;
    end loop;

    if cfg.two then
      v_tg := v_tg + 1;
      insert into parents (family_id, kind, gender, display_name, address_form, city, timezone,
                           checkin_time, window_min, telegram_user_id, bot_state, lang, created_at)
      values (v_fam, 'dad', 'm', cfg.dad, cfg.dad, cfg.dad_city, 'Europe/Moscow',
              time '08:00', 180, v_tg, 'demo', cfg.lang, now() - interval '45 days')
      returning id into v_dad;

      v_today := (now() at time zone 'Europe/Moscow')::date;
      for v_n in 0..39 loop
        v_day := v_today - v_n;
        insert into daily_runs (parent_id, local_date, morning_sent_at, delivery_ok)
        values (v_dad, v_day, (v_day + time '08:00') at time zone 'Europe/Moscow', true);
        continue when v_n = 9;
        insert into checkins (parent_id, local_date, status, source, created_at)
        values (v_dad, v_day, 'ok', 'button',
                ((v_day + time '08:12') + make_interval(mins => (v_n * 5) % 11))
                  at time zone 'Europe/Moscow');
      end loop;
    end if;
  end loop;
end $$;
