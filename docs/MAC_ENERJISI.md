# Maç enerjisi (092)

Oyuncu sınırsız dereceli maç oynayamaz; kaybettikçe enerjisi azalır.

| Kural | Değer |
|---|---|
| En çok enerji | 10 |
| Kendiliğinden dolum | 30 dakikada 1 |
| Dereceli maçı kaybetmek (teslim ve AFK dahil) | −1 |
| Kazanmak, berabere kalmak | 0 |
| Enerji 0 iken | Dereceli maç aranamaz |
| Antrenman, arkadaş maçı, öğretici | Enerji istemez, harcamaz |
| Enerji içeceği | +3, günde en fazla 2 kullanım, 20 elmas |

Karıştırılmaması gereken üç ayrı şey:

- **Maç enerjisi** (`match_energy`): bu belge.
- **Sandık hakkı** (`reward_energy`, 029): her dereceli maçta 1 harcanır, değişmedi. Enerji içeceği artık bunu doldurmaz.
- **Taktik enerjisi** (`match_players.energy`, 021): maçın içinde taktik için kullanılır.

## Sayıları değiştirmek

Uygulama sürümü gerekmez. Yeni bir ayar sürümü eklenir (`version` bir artar):

```sql
insert into economy_config_versions (kind, version, payload, note)
select 'match_energy', max(version) + 1,
       economy_config('match_energy') || '{"refill_minutes": 20}', 'dolum hızlandı'
from economy_config_versions where kind = 'match_energy';
```

Alanlar: `max`, `refill_minutes`, `loss_cost`, `drink_gems`. İçeceğin verdiği enerji ve günlük sınır `item_definitions.params` içindedir.

## Tamamen kapatmak

```sql
insert into economy_config_versions (kind, version, payload, note)
select 'feature_flags', max(version) + 1,
       economy_config('feature_flags') || '{"match_energy": false}', 'maç enerjisi kapatıldı'
from economy_config_versions where kind = 'feature_flags';
```

Kapalıyken enerji harcanmaz, maç araması engellenmez, uygulamada enerji görünmez.

## Kod

- Sunucu: `database/migrations/092_match_energy.sql`, `GET /api/match-energy`, `POST /api/match-energy/drink`
- Uygulama: `lib/features/energy/match_energy.dart`, `lib/ui_v21/screens/match/v21_match_energy.dart`
- Testler: `database/tests/092_match_energy_test.sql`, `test/match_energy_test.dart`
