-- =====================================================================
-- KUYRUK ÖLÇÜMÜ — SENTETİK (gerçek oyuncu verisi değildir)
-- =====================================================================
--   psql -d <silinebilir_yerel_db> -v ON_ERROR_STOP=1 -f tool/ekonomi/kuyruk_olcum.sql
--
-- Gerçek find_match_or_bot işlevini sanal saatle çalıştırır: her adım 1 sn,
-- her oyuncu 4 sn'de bir sorar (uygulamadaki yoklama). Ağ gecikmesi yoktur.
-- Eşleşen oyuncu hemen havuza döner. Sonunda her şey GERİ ALINIR.
-- =====================================================================
begin;
set local client_min_messages = warning;
select setseed(0.113);
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', 990, economy_config('feature_flags') || '{"economy_v2_enabled": true, "ranked_rewards_v2": true,
  "duel_v4": true, "card_level_power": true, "bots_v1": true, "match_energy": false}'::jsonb, 'olcum';
create temp table oyuncu (id uuid primary key, deste uuid, faz int, baslangic int);
do $$ declare u uuid; begin
  for i in 1..60 loop
    -- Puan: 1000 çevresinde, üst lige doğru seyrelen dağılım
    insert into users (email, password_hash, username, mmr)
    values ('kq' || i || '@test.local', 'x', 'kq_' || i, 850 + (900 * random() * random())::int) returning id into u;
    perform grant_starter_pack(u);
    insert into oyuncu select u, d.id from decks d where d.owner_id = u and d.is_active;
  end loop;
end $$;
create temp table sonuc (kip text, yogunluk text, bekleme int, bot boolean, puan_farki int);

create function pg_temp.kos(p_kip text, p_ad text, p_gelis numeric, p_sure int) returns void language plpgsql as $$
declare t int; o record; r json; m matches%rowtype; rakip uuid;
begin
  update matchmaking_settings set mode = p_kip where id = 1;
  delete from matchmaking_queue; update oyuncu set baslangic = null;
  for t in 1..p_sure loop
    update matchmaking_queue set created_at = created_at - interval '1 second', updated_at = updated_at - interval '1 second';
    if random() < p_gelis then
      update oyuncu set baslangic = t, faz = t % 4 where id = (select id from oyuncu where baslangic is null order by random() limit 1);
    end if;
    for o in select * from oyuncu where baslangic is not null and faz = t % 4 order by id loop
      continue when not exists (select 1 from oyuncu where id = o.id and baslangic is not null);
      r := find_match_or_bot(o.id, o.deste, '{}');
      continue when r ->> 'status' <> 'matched';
      select * into m from matches where id = (r ->> 'match_id')::uuid;
      rakip := case when m.player1_id = o.id then m.player2_id else m.player1_id end;
      insert into sonuc select p_kip, p_ad, t - y.baslangic, (select is_bot from users where id = rakip),
          abs((select mmr from users where id = o.id) - (select mmr from users where id = rakip))
        from oyuncu y where y.id in (o.id, rakip);
      update oyuncu set baslangic = null where id in (o.id, rakip);
      delete from matchmaking_queue where user_id in (o.id, rakip);
      update user_cards set locked_match_id = null where locked_match_id = m.id;
      delete from matches where id = m.id;
    end loop;
  end loop;
end $$;
-- Varış olasılığı / sn: seyrek 1/40, orta 1/8, yoğun 1/2
select pg_temp.kos(k, 'seyrek', 0.025, 6000), pg_temp.kos(k, 'orta', 0.125, 1600), pg_temp.kos(k, 'yogun', 0.5, 500)
from unnest(array['mmr', 'adaptive']) k;
select case kip when 'mmr' then 'combined' else kip end as kip, yogunluk, count(*) as oyuncu,
       round(100.0 * avg(bot::int)) as bot_yuzde,
       percentile_disc(0.5) within group (order by bekleme) as p50, percentile_disc(0.95) within group (order by bekleme) as p95, max(bekleme) as en_uzun,
       round(avg(puan_farki) filter (where not bot)) as insan_puan_farki, max(puan_farki) filter (where not bot) as en_buyuk_fark
from sonuc group by 1, 2 order by 1, array_position(array['seyrek','orta','yogun'], yogunluk);
rollback;
