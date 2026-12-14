-- 082: web oyunu telefonla aynı kozmetik mağazayı kullanır.
--
-- Platform listesi (monetization_config.platforms) reklam ve gerçek parayla
-- satın almayı mobil platformlara sınırlar. Web'de AdMob ve mağaza
-- doğrulayıcısı yok; bu yüzden 'web' listeye eklenmez. Bunun yerine web,
-- yalnız elmasla yürüyen özelliklere (kozmetik mağaza ve genel açık/kapalı
-- anahtarı) mobil platformlardan biri açıksa katılır. Reklam ve IAP web'de
-- kapalı kalır; 'web' listeye açıkça eklenirse eski davranış geçerlidir.
create or replace function monetization_gate(p_user_id uuid, p_feature text, p_platform text, p_app_version text)
returns text
language plpgsql stable as $$
declare
  c jsonb := monetization_config();
  v_platformlar jsonb;
  v_platform text := lower(p_platform);
begin
  if c is null then return 'config_unavailable'; end if;
  if not coalesce((c ->> 'monetization_enabled')::boolean, false) then return 'monetization_disabled'; end if;
  if not coalesce((c ->> p_feature)::boolean, false) then return 'feature_disabled'; end if;
  v_platformlar := coalesce(c -> 'platforms', '[]'::jsonb);
  if v_platform is null or not (
       v_platformlar ? v_platform
       or (v_platform = 'web'
           and p_feature in ('cosmetic_shop_enabled', 'monetization_enabled')
           and (v_platformlar ? 'android' or v_platformlar ? 'ios'))
     ) then
    return 'platform_not_supported';
  end if;
  if not _version_ge(p_app_version, coalesce(c ->> 'min_app_version', '999')) then
    return 'app_version_too_old';
  end if;
  if coalesce(c -> 'whitelist', '[]'::jsonb) ? p_user_id::text then return null; end if;
  if monetization_bucket(p_user_id, p_feature) >= coalesce((c ->> 'rollout_percent')::int, 0) then
    return 'not_in_rollout';
  end if;
  return null;
end;
$$;
