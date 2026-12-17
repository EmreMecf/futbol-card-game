-- =====================================================================
-- 087: KURGU LIG / KULUP ADLARI + ANTRENMAN MODU ACIK
-- =====================================================================
-- Onay: kullanici (17 Aralik 2026, App Store incelemesi oncesi).
--
-- 1) Kartlardaki GERCEK lig markalari (La Liga, Serie A, Bundesliga,
--    Ligue 1, Eredivisie, Premier Lig, Super Lig) ve gercek kulupleri
--    cagristiran adlar (ör. "Madrid Real") kurgusal adlarla degisir.
--    Gerekce: lisans yok; App Store / Google Play fikri mulkiyet
--    gerekcesiyle reddedebilir. 054 ile ayni yontem.
--    DEGISMEYENLER: cards.id, slug, guc, mevki, sinif, ulke, gorsel;
--    user_cards, deck_cards, maclar. Kimya 055'te kalkti, lig adi oyun
--    kurali degil. Eski adlar cards_identity_archive'da (025) duruyor.
--    SBC "Lig Uzmani" sarti yeni lig adiyla guncellenir (ayni kartlar).
--
-- 2) 'training_mode' (041, bota karsi ODULSUZ ve PUANSIZ antrenman)
--    BIR KEZ acilir: inceleme ekibi ve tek basina oynamak isteyen oyuncu
--    rakip beklemeden bota karsi maç yapabilir. Not
--    '087-training-enable' kalir; yonetici sonradan kapatirsa bu migration
--    tekrar calissa da yeniden acmaz. 'bots_v1' (eslestirmede odullu bot)
--    ACILMAZ.
--
-- Tekrar calistirilabilir: guncellemeler degere gore, bayrak notla korunur.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) LIG VE KULUP ADLARI
-- ---------------------------------------------------------------------
drop table if exists pg_temp._087_league;
create temporary table _087_league (old_name text primary key, new_name text not null) on commit drop;
insert into _087_league values
  ('Super Lig',   'Anadolu Ligi'),
  ('Premier Lig', 'Britanya Ligi'),
  ('La Liga',     'İberya Ligi'),
  ('Bundesliga',  'Ren Ligi'),
  ('Serie A',     'Toskana Ligi'),
  ('Ligue 1',     'Galya Ligi'),
  ('Eredivisie',  'Lale Ligi');

drop table if exists pg_temp._087_club;
create temporary table _087_club (old_name text primary key, new_name text not null) on commit drop;
insert into _087_club values
  ('Madrid Real',  'Madrid Norte'),
  ('Kartal SK',    'Toros SK'),
  ('Milano Nero',  'Lombardia FC'),
  ('Napoli SC',    'Vezüv SC'),
  ('Marsilya OC',  'Provence OC'),
  ('Eindhoven SV', 'Brabant SV'),
  ('Hamburg BSC',  'Elbe BSC'),
  ('Munchen SV',   'Isar SV'),
  ('Amsterdam AC', 'Kanal AC');

update cards c set league = l.new_name from _087_league l where c.league = l.old_name;
update cards c set club = k.new_name from _087_club k where c.club = k.old_name;

-- SBC sartlarindaki lig adi (jsonb icinde "league": "...")
update sbc_challenges s
set requirements = (
  select jsonb_agg(
           case when r ? 'league' and l.new_name is not null
                then jsonb_set(r, '{league}', to_jsonb(l.new_name))
                else r end
           order by ord)
  from jsonb_array_elements(s.requirements) with ordinality as e(r, ord)
  left join _087_league l on l.old_name = e.r ->> 'league'
)
where exists (
  select 1 from jsonb_array_elements(s.requirements) e(r)
  join _087_league l on l.old_name = e.r ->> 'league'
);

do $$
begin
  if exists (select 1 from cards c join _087_league l on c.league = l.old_name)
     or exists (select 1 from cards c join _087_club k on c.club = k.old_name) then
    raise exception '087 ABORT: gercek lig/kulup adi aktif kartlarda kaldi';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 2) ANTRENMAN MODU (bir kez)
-- ---------------------------------------------------------------------
do $$
declare
  latest record;
begin
  if exists (select 1 from economy_config_versions
             where kind = 'feature_flags' and note = '087-training-enable') then
    return;
  end if;
  select version, payload into latest
  from economy_config_versions
  where kind = 'feature_flags' and active_from <= now()
  order by version desc limit 1;
  if latest.version is null then
    return; -- bayrak tablosu hic kurulmamis (bos veritabani)
  end if;
  insert into economy_config_versions (kind, version, payload, note)
  values ('feature_flags',
          (select max(version) + 1 from economy_config_versions where kind = 'feature_flags'),
          latest.payload || '{"training_mode": true}'::jsonb,
          '087-training-enable');
end $$;
