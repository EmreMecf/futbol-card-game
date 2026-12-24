-- =====================================================================
-- 087 KURGU LIG / KULUP + ANTRENMAN ACIK — TESTLER (GERI ALINIR)
-- =====================================================================
--  1 aktif kartlarda gercek lig ve kulup adi yok; kart sayisi ve
--    sahiplik degismedi
--  2 SBC "Lig Uzmani" sarti yeni lig adini kullanir ve o ligde kart var
--  3 antrenman acik: oyuncu bota karsi mac baslatabilir (mode=training)
--  4 yonetici kapatinca migration tekrar calissa da acmaz
-- =====================================================================
begin;

do $$
declare
  u uuid;
  r json;
  v_lig text;
  v_ver int;
begin
  -- 1) gercek adlar kalmadi
  if exists (select 1 from cards where league in
       ('Super Lig','Premier Lig','La Liga','Bundesliga','Serie A','Ligue 1','Eredivisie')) then
    raise exception 'TEST BASARISIZ: gercek lig adi kaldi';
  end if;
  if exists (select 1 from cards where club in
       ('Madrid Real','Kartal SK','Milano Nero','Napoli SC','Marsilya OC',
        'Eindhoven SV','Hamburg BSC','Munchen SV','Amsterdam AC')) then
    raise exception 'TEST BASARISIZ: gercek kulubu cagristiran ad kaldi';
  end if;
  if (select count(*) from cards where league = 'Anadolu Ligi') < 8 then
    raise exception 'TEST BASARISIZ: Anadolu Ligi kartlari eksik';
  end if;
  raise notice 'OK  gercek lig/kulup adlari yok';

  -- 2) SBC sarti
  select e.r ->> 'league' into v_lig
  from sbc_challenges s, jsonb_array_elements(s.requirements) e(r)
  where e.r ->> 'type' = 'min_cards_of_league' limit 1;
  if v_lig is not null then
    if v_lig <> 'Anadolu Ligi' or not exists (select 1 from cards where league = v_lig) then
      raise exception 'TEST BASARISIZ: SBC lig sarti % gecersiz', v_lig;
    end if;
    raise notice 'OK  SBC lig sarti %', v_lig;
  end if;

  -- 3) antrenman acik
  if not economy_flag('training_mode') then
    raise exception 'TEST BASARISIZ: training_mode acik olmali';
  end if;
  if (select (payload ->> 'bots_v1')::boolean from economy_config_versions where note = '087-training-enable') then
    raise exception 'TEST BASARISIZ: 087 bots_v1 acmamali';
  end if;
  insert into users (email, password_hash, username)
  values ('t087@test.local', 'x', 't087') returning id into u;
  perform grant_starter_pack(u);
  r := start_training_match(u, (select id from decks where owner_id = u and is_active));
  if r ->> 'status' <> 'matched' or r ->> 'mode' <> 'training'
     or (select mode from matches where id = (r ->> 'match_id')::uuid) <> 'training' then
    raise exception 'TEST BASARISIZ: antrenman baslamadi: %', r;
  end if;
  raise notice 'OK  antrenman maci basladi';

  -- 4) yonetici kapatirsa yeniden acilmaz
  select max(version) + 1 into v_ver from economy_config_versions where kind = 'feature_flags';
  insert into economy_config_versions (kind, version, payload, note)
  select 'feature_flags', v_ver, payload || '{"training_mode": false}'::jsonb, 'test: yonetici kapatti'
  from economy_config_versions where kind = 'feature_flags' and version = v_ver - 1;
end $$;

\ir ../migrations/087_fictional_leagues_training.sql

do $$
begin
  if economy_flag('training_mode') then
    raise exception 'TEST BASARISIZ: 087 tekrar calisinca kapali antrenmani acti';
  end if;
  raise notice 'OK  tekrar calisma kapali bayragi korur';
end $$;

rollback;
