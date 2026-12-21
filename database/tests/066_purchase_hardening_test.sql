-- 066: adet, onay kuyrugu, kismi iade, iadenin geri alinmasi, bekleyen iptali, mutabakat, ucretli elmas guc denetimi
BEGIN;
DO $test$
DECLARE
  a uuid := (select id from users where username = 'dbtest_1');
  r jsonb;
  j jsonb;
  v_id uuid;
  v_job uuid;
  v_hata text;
  v_kotu text;
BEGIN
  -- ---------- ADET + KUYRUK (odulle ayni islemde) ----------
  r := purchase_grant_verified(a, 'android', 'gems_starter_100', 'GPA.66', 'h66', 'sandbox', 'purchased',
                               null, null, 3, 'jeton-66');
  v_id := (r ->> 'purchase_id')::uuid;
  IF (select paid_gems from users where id = a) <> 300 THEN RAISE EXCEPTION '066: adet 3 -> 300 elmas: %', r; END IF;
  IF (select count(*) from purchase_store_jobs where purchase_id = v_id and status = 'pending'
      and purchase_token = 'jeton-66') <> 1 THEN RAISE EXCEPTION '066: onay isi kuyrukta olmali'; END IF;
  -- Tekrar: ikinci is yok, ikinci odul yok
  perform purchase_grant_verified(a, 'android', 'gems_starter_100', 'GPA.66', 'h66', 'sandbox', 'purchased',
                                  null, null, 3, 'jeton-66');
  IF (select count(*) from purchase_store_jobs where purchase_id = v_id) <> 1
     OR (select paid_gems from users where id = a) <> 300 THEN RAISE EXCEPTION '066: tekrar etkisiz olmali'; END IF;

  -- Vadesi gelmeden kiralanmaz; gelince bir kez kiralanir
  IF jsonb_array_length(purchase_jobs_claim(10)) <> 0 THEN RAISE EXCEPTION '066: vadesiz is alinmamali'; END IF;
  update purchase_store_jobs set next_attempt_at = now() - interval '1 second' where purchase_id = v_id;
  j := purchase_jobs_claim(10);
  IF jsonb_array_length(j) <> 1 OR jsonb_array_length(purchase_jobs_claim(10)) <> 0 THEN
    RAISE EXCEPTION '066: kiralanan is ikinci kez alinmamali: %', j;
  END IF;
  v_job := (j -> 0 ->> 'job_id')::uuid;
  v_kotu := purchase_job_failed(v_job, 'store_unavailable');
  IF v_kotu <> 'pending'
     OR (select next_attempt_at from purchase_store_jobs where id = v_job) <= now() THEN
    RAISE EXCEPTION '066: basarisiz is artan beklemeyle yeniden denenmeli';
  END IF;
  perform purchase_mark_acknowledged(v_id);
  IF (select status from purchase_store_jobs where id = v_job) <> 'done'
     OR (select purchase_token from purchase_store_jobs where id = v_job) IS NOT NULL
     OR (select status from purchase_transactions where id = v_id) <> 'acknowledged' THEN
    RAISE EXCEPTION '066: onaylaninca is kapanmali ve jeton silinmeli';
  END IF;
  -- Penceresi dolan is olur, jeton silinir
  r := purchase_grant_verified(a, 'android', 'gems_starter_100', 'GPA.67', 'h67', 'sandbox', 'purchased',
                               null, null, 1, 'jeton-67');
  update purchase_store_jobs set created_at = now() - interval '4 days'
  where purchase_id = (r ->> 'purchase_id')::uuid returning id into v_job;
  v_kotu := purchase_job_failed(v_job, 'x');
  IF v_kotu <> 'dead'
     OR (select purchase_token from purchase_store_jobs where id = v_job) IS NOT NULL THEN
    RAISE EXCEPTION '066: 3 gunu gecen is dead olmali';
  END IF;

  -- ---------- KISMI IADE (adet) ----------
  -- 400 elmas var; GPA.66: 3 adet (300). 1 adet iade -> 100
  r := purchase_partial_refund('android', 'GPA.66', 1, null, 'rtdn');
  IF (r ->> 'removed')::int <> 100 OR (select paid_gems from users where id = a) <> 300 THEN
    RAISE EXCEPTION '066: 1 adet iade 100 elmas: %', r;
  END IF;
  r := purchase_partial_refund('android', 'GPA.66', 1, null, 'rtdn tekrar');
  IF (r ->> 'removed')::int <> 0 THEN RAISE EXCEPTION '066: ayni kismi iade tekrar dusmemeli'; END IF;
  r := purchase_partial_refund('android', 'GPA.66', 2, null, 'rtdn');
  IF (r ->> 'removed')::int <> 100 THEN RAISE EXCEPTION '066: yalniz fark alinmali: %', r; END IF;
  -- Sonra tam iade: yalniz kalan 100
  perform purchase_refund('android', 'GPA.66', 'refunded', 'tam');
  IF (select paid_gems from users where id = a) <> 100 THEN
    RAISE EXCEPTION '066: tam iade kalan kismi almali, gelen %', (select paid_gems from users where id = a);
  END IF;

  -- ---------- ORANSAL (Apple) + YETERSIZ BAKIYE -> BORC ----------
  r := purchase_grant_verified(a, 'ios', 'gems_popular_300', '660001', null, 'sandbox', 'purchased');
  update users set paid_gems = 50 where id = a;
  r := purchase_partial_refund('ios', '660001', null, 50000, 'prorated');
  IF (r ->> 'removed')::int <> 150 OR (r ->> 'paid_gems')::int <> 0 OR (r ->> 'paid_gems_debt')::int <> 100 THEN
    RAISE EXCEPTION '066: %%50 iade 150; eksik borc olmali: %', r;
  END IF;

  -- ---------- IADE GERI ALINDI ----------
  perform purchase_refund('ios', '660001', 'refunded', 'tam');
  IF (select paid_gems_debt from users where id = a) <> 250 THEN RAISE EXCEPTION '066: borc 250 olmali'; END IF;
  r := purchase_reinstate('ios', '660001', 'refund reversed');
  IF r ->> 'status' <> 'granted' OR (select paid_gems_debt from users where id = a) <> 0
     OR (select paid_gems from users where id = a) <> 50 THEN
    RAISE EXCEPTION '066: geri alma once borcu kapatmali (300 - 250 = 50): %', r;
  END IF;
  r := purchase_reinstate('ios', '660001', 'tekrar');
  IF NOT coalesce((r ->> 'replay')::boolean, false) OR (select paid_gems from users where id = a) <> 50 THEN
    RAISE EXCEPTION '066: geri alma tekrar etkisiz';
  END IF;
  -- Geri alindiktan sonra yeniden iade edilebilir (anahtar cakismaz)
  perform purchase_refund('ios', '660001', 'refunded', 'ikinci iade');
  IF (select paid_gems from users where id = a) <> 0 OR (select paid_gems_debt from users where id = a) <> 250 THEN
    RAISE EXCEPTION '066: ikinci iade de dusmeli: % / %', (select paid_gems from users where id = a),
      (select paid_gems_debt from users where id = a);
  END IF;

  -- ---------- BEKLEYEN IPTAL ----------
  perform purchase_grant_verified(a, 'android', 'gems_starter_100', 'pending:xyz', 'hx', 'sandbox', 'pending');
  IF purchase_cancel_pending('hx', 'rtdn canceled') <> 1 THEN RAISE EXCEPTION '066: bekleyen iptal'; END IF;
  IF purchase_cancel_pending('hx', 'x') <> 0 THEN
    RAISE EXCEPTION '066: bekleyen iptali bir kez';
  END IF;
  r := purchase_grant_verified(a, 'android', 'gems_starter_100', 'GPA.X', 'hx', 'sandbox', 'purchased');
  IF r ->> 'status' <> 'cancelled' THEN RAISE EXCEPTION '066: iptal edilen odeme verilmemeli: %', r; END IF;

  -- ---------- MUTABAKAT: ayni islem gunde bir ----------
  update purchase_transactions set status = 'granted' where store_transaction_id = 'GPA.67';
  j := purchase_reconcile_batch('android', 50, 90);
  IF NOT j ? 'GPA.67' OR purchase_reconcile_batch('android', 50, 90) ? 'GPA.67' THEN
    RAISE EXCEPTION '066: mutabakat sirasi: %', j;
  END IF;

  -- ---------- UCRETLI ELMAS GUC DENETIMI ----------
  -- paid_gems okuyan/yazan fonksiyonlar bu listede olmali; yeni biri eklenirse
  -- (ozellikle altin/sandik/kart ureten) bu test kirilir ve incelenir
  select string_agg(p.proname, ', ' order by p.proname) into v_kotu
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosrc ~* '\mpaid_gems\M'
    and p.proname not in ('_paid_gem_add', 'purchase_grant_verified', 'purchase_refund', 'purchase_partial_refund',
      'purchase_reinstate', 'cosmetic_shop', 'buy_cosmetic', 'buy_cosmetic_with_style', 'admin_monetization_metrics',
      '_season_grant', '_season_premium_power_free', 'admin_list',   -- admin_list yalniz okur (069)
      'account_deletion_info',  -- yalniz okur: silmeden once uyari (072)
      '_unified_gem_add', 'enable_unified_gem_wallet', 'gem_status', -- 079: explicit activation, audited merge, status read
      'season_paid_gems_to_free', -- 083: eski sezon elmasini elle, onayla cevirir
      'buy_energy_drink', -- 092: yalniz yeni bakiyeyi okur; harcama _gem_add uzerinden
      '_gem_add', -- 084: sandik/altin harcamasinda ucretsiz yetmezse ucretliden
      'admin_players_overview', 'admin_players_list', 'admin_player_detail'); -- 089: yalniz okuma (yonetim paneli)
  IF v_kotu IS NOT NULL THEN
    RAISE EXCEPTION '066: ucretli elmasa dokunan beklenmeyen fonksiyon(lar): %', v_kotu;
  END IF;
  -- Ucretli elmas harcayan tek yol kozmetik alimi (ve iade)
  select string_agg(p.proname, ', ' order by p.proname) into v_kotu
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.prosrc ~* '_paid_gem_add\s*\([^;]*,\s*-'
    and p.proname not in ('buy_cosmetic', 'purchase_refund', 'purchase_partial_refund',
      '_gem_add');  -- 084: urun karari, satin alinan elmas sandik ve altinda da harcanir
  IF v_kotu IS NOT NULL THEN RAISE EXCEPTION '066: beklenmeyen ucretli elmas harcamasi: %', v_kotu; END IF;
END
$test$;
ROLLBACK;
