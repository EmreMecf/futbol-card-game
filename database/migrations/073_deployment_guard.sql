-- =====================================================================
-- 073 - TEST SAGLAYICI KORUMASI (veritabani damgasi)
-- =====================================================================
-- Test satin alma saglayicisi bugune kadar yalniz sunucunun ortam
-- degiskeniyle (DEPLOY_STAGE) kapaliydi: uretim veritabanina "staging"
-- yazilmis bir sunucu baglanirsa sahte satin alma kabul edilirdi.
--
-- Artik IKINCI anahtar veritabaninda: app_environment.stage. Varsayilan
-- 'unset'; test saglayici yalniz veritabani ACIKCA 'local' ya da 'staging'
-- ise calisir. Deger yalniz SQL ile degisir (API yok) ve 'production'
-- bir kez yazilinca geri alinamaz.
--
--   Yerel / staging veritabaninda bir kez:
--     update app_environment set stage = 'staging';
--   Uretim veritabaninda bir kez (onerilir):
--     update app_environment set stage = 'production';
--
-- KULLANICI VERISI: degismez.
-- =====================================================================

create table if not exists app_environment (
  id          boolean primary key default true check (id),
  stage       text not null default 'unset' check (stage in ('unset', 'local', 'staging', 'production')),
  updated_at  timestamptz not null default now()
);
insert into app_environment (id) values (true) on conflict do nothing;
comment on table app_environment is
  '073: bu veritabaninin asamasi. Test saglayici yalniz local/staging. production geri alinamaz.';

create or replace function _app_environment_guard() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'environment_locked: Ortam kaydi silinemez.';
  end if;
  if old.stage = 'production' and new.stage <> 'production' then
    raise exception 'environment_locked: Uretim veritabani test asamasina alinamaz.';
  end if;
  -- Gercek satin alma kaydi olan veritabani test asamasina alinamaz
  if new.stage in ('local', 'staging')
     and exists (select 1 from purchase_transactions where environment = 'production') then
    raise exception 'environment_locked: Gercek satin alma kaydi olan veritabani test asamasina alinamaz.';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists trg_app_environment_guard on app_environment;
create trigger trg_app_environment_guard before update or delete on app_environment
  for each row execute function _app_environment_guard();

create or replace function test_providers_permitted()
returns boolean
language sql stable as $$
  select coalesce((select stage in ('local', 'staging') from app_environment), false);
$$;

-- Savunma derinligi: sunucu yanilsa bile 'test' ortamli satin alma
-- yalniz test veritabaninda yazilabilir
create or replace function _purchase_test_guard() returns trigger
language plpgsql as $$
begin
  if new.environment = 'test' and not test_providers_permitted() then
    raise exception 'test_purchase_forbidden: Bu veritabaninda test satin alma kabul edilmez.';
  end if;
  return new;
end;
$$;
drop trigger if exists trg_purchase_test_guard on purchase_transactions;
create trigger trg_purchase_test_guard before insert or update of environment on purchase_transactions
  for each row execute function _purchase_test_guard();
