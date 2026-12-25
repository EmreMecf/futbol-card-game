-- Üretimde elle çalıştırılan V2 açma, kapatma ve geri yükleme betikleri.
-- Betikler kendi işlemini kapattığı için bu dosya BEGIN/ROLLBACK ile sarılmaz;
-- sonunda ayarlar başlangıçtaki hâline döner. YALNIZ deneme veritabanında çalışır.
create temp table v2_test_baslangic as
  select economy_config('feature_flags') as ayar, to_regclass('public.schema_migrations') is null as tablo_yok;

-- db-testleri.sh göç geçmişi tutmaz; açma betiği 108'in kurulu olduğuna bakar
create table if not exists schema_migrations (filename text primary key, sha256 text not null default '');
insert into schema_migrations (filename, sha256) values ('108_match_rivals.sql', '') on conflict do nothing;

create function pg_temp.yaz(p jsonb) returns void language sql as $$
  insert into economy_config_versions (kind, version, payload, note)
  select 'feature_flags', max(version) + 1, economy_config('feature_flags') || p, 'test'
  from economy_config_versions where kind = 'feature_flags';
$$;
create function pg_temp.surum() returns int language sql as $$
  select max(version) from economy_config_versions where kind = 'feature_flags';
$$;
create function pg_temp.bekle(p_kosul boolean, p_ad text) returns void language plpgsql as $$
begin
  if p_kosul is not true then raise exception 'BASARISIZ %', p_ad; end if;
end $$;

-- Karışık bir durum: kulüpler bilerek kapalı, hareketli kartlar bilerek açık
select pg_temp.yaz('{"academy_v2":true,"arena_hub_v1":true,"daily_match_v1":true,"daily_match_pvp_v1":true,"bots_v1":true,
  "match_series_v1":true,"clubs_v1":false,"animated_cards_v1":true,"match_energy":true}');
create temp table v2_test_once as select economy_config('feature_flags') as ayar;

-- 1) Yalnız gerçek rakip araması kapanır; Günün Maçı ve gerisi açık kalır
\ir ../../scripts/production-gercek-rakip-kapat.sql
select pg_temp.bekle(economy_config('feature_flags') = (select ayar from v2_test_once) || '{"daily_match_pvp_v1":false}',
  'gerçek rakip kapatma başka anahtara dokundu');
do $$
declare a uuid := (select id from users where username = 'dbtest_1'); s uuid := gen_random_uuid(); r json;
begin
  delete from matchmaking_queue; delete from daily_match_queue;
  insert into matches(player1_id, player2_id, current_turn_id, lead_player_id, turn_deadline, status, winner_id, loser_id, finished_at)
    values (a, (select id from users where username = 'dbtest_2'), a, a, now(), 'finished', a, (select id from users where username = 'dbtest_2'), now());
  r := daily_match_search(a, s, now());
  if r ->> 'status' <> 'matched' then raise exception 'BASARISIZ kapalıyken doğrudan bot gelmedi: %', r; end if;
  perform surrender_match(a, (r ->> 'match_id')::uuid);
end $$;
create temp table v2_test_surum as select pg_temp.surum() as n;
\ir ../../scripts/production-gercek-rakip-kapat.sql
select pg_temp.bekle(pg_temp.surum() = (select n from v2_test_surum), 'ikinci kapatma yeni sürüm yazdı');
\ir ../../scripts/production-gercek-rakip-ac.sql
\ir ../../scripts/production-gercek-rakip-ac.sql
select pg_temp.bekle(economy_config('feature_flags') = (select ayar from v2_test_once), 'gerçek rakip açma eski hâli vermedi');

-- 2) Toplu kapatma: V2'nin bütün anahtarları kapanır, öteki ayarlar kalır
\ir ../../scripts/production-v2-kapat.sql
select pg_temp.bekle(not exists (select 1 from jsonb_each(economy_config('feature_flags'))
  where key = any (array['academy_v2', 'turning_point_v1', 'captain_daily_v1', 'early_training_v1', 'weekend_cup_v1',
    'albums_v1', 'friend_rematch_v1', 'animated_cards_v1', 'clubs_v1', 'tactic_tournament_v1', 'arena_hub_v1',
    'daily_match_v1', 'match_series_v1', 'bots_v1', 'daily_match_pvp_v1']) and value = 'true'), 'kapanmayan V2 anahtarı var');
select pg_temp.bekle(economy_flag('match_energy'), 'V2 dışındaki ayar değişti');
update v2_test_surum set n = pg_temp.surum();
\ir ../../scripts/production-v2-kapat.sql
select pg_temp.bekle(pg_temp.surum() = (select n from v2_test_surum), 'ikinci toplu kapatma yeni sürüm yazdı');

-- 3) Geri yükleme: önceki açık/kapalı durumu aynen döner; arada değişen öteki ayar korunur
select pg_temp.yaz('{"match_energy":false}');
\ir ../../scripts/production-v2-geri-yukle.sql
select pg_temp.bekle((select bool_and(coalesce(economy_config('feature_flags') ->> key, 'false') = value #>> '{}')
  from jsonb_each((select ayar from v2_test_once) - 'match_energy')), 'önceki V2 değerleri dönmedi');
select pg_temp.bekle(not economy_flag('clubs_v1') and economy_flag('animated_cards_v1') and economy_flag('daily_match_pvp_v1'),
  'bilerek kapatılan açıldı ya da açık olan kapandı');
select pg_temp.bekle(not economy_flag('match_energy'), 'sonradan değişen ayar ezildi');
update v2_test_surum set n = pg_temp.surum();
\ir ../../scripts/production-v2-geri-yukle.sql
select pg_temp.bekle(pg_temp.surum() = (select n from v2_test_surum), 'ikinci geri yükleme yeni sürüm yazdı');

-- 4) Kapatmadan sonra elle açılan anahtar varsa geri yükleme yazmadan durur
\ir ../../scripts/production-v2-kapat.sql
select pg_temp.yaz('{"clubs_v1":true}');
update v2_test_surum set n = pg_temp.surum();
\set ON_ERROR_STOP off
\ir ../../scripts/production-v2-geri-yukle.sql
rollback;
\set ON_ERROR_STOP on
select pg_temp.bekle(pg_temp.surum() = (select n from v2_test_surum), 'belirsiz durumda geri yükleme yazdı');

-- 5) Açma betiği gerçek rakip aramasını da açar
\ir ../../scripts/production-v2-ac.sql
select pg_temp.bekle(economy_flag('daily_match_v1') and economy_flag('daily_match_pvp_v1') and economy_flag('clubs_v1'),
  'açma betiği eksik');
select pg_temp.bekle(not economy_flag('captain_daily_v1') and not economy_flag('tactic_tournament_v1'),
  'kapalı kalması gereken anahtar açıldı');

-- 6) Göçler yeniden çalışsa da kapatılan özellik geri açılmaz
\ir ../../scripts/production-gercek-rakip-kapat.sql
\ir ../migrations/110_enable_v2.sql
select pg_temp.bekle(not economy_flag('daily_match_pvp_v1'), 'göç kapatılan aramayı geri açtı');

-- Başlangıca dön
insert into economy_config_versions (kind, version, payload, note)
  select 'feature_flags', pg_temp.surum() + 1, ayar, 'test' from v2_test_baslangic;
delete from schema_migrations where filename = '108_match_rivals.sql' and sha256 = '';
do $$ begin
  if (select tablo_yok from v2_test_baslangic) then drop table schema_migrations; end if;
end $$;
select pg_temp.bekle(economy_config('feature_flags') = (select ayar from v2_test_baslangic), 'ayarlar başlangıca dönmedi');
