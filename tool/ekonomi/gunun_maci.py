"""106 — Günün Maçı ödülünün ekonomiye etkisi (karsilastirma.py modeli, S4 kuralları).

Üst sınır ölçülür: oyuncu oynadığı HER gün günün maçını kazanır (bot, sınırsız deneme).
Kullanım: python -X utf8 -I tool/ekonomi/gunun_maci.py [tekrar]
"""
from __future__ import annotations

import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import karsilastirma as K  # noqa: E402

KURAL = K.SENARYOLAR['S4 Oneri + galibiyette gelisim']


class Gunluk(K.Oyuncu):
    odul = 0

    def paket_davranisi(self):
        # Gün sonunda bir kez çağrılır; o gün maç oynandıysa ödül eklenir
        if self.m['mac'] > getattr(self, '_onceki', 0):
            self.altin += self.odul
            self.m['altin_kazanc'] += self.odul
        self._onceki = self.m['mac']
        return super().paket_davranisi()


def main():
    tekrar = int(sys.argv[1]) if len(sys.argv) > 1 else 10
    K.Oyuncu = Gunluk
    print('| Profil | Gün | Altın/gün 0 → 50 | Artış | Farklı kart | Kadro seviyesi | Kadro gücü |')
    print('|---|---|---|---|---|---|---|')
    for p in K.PROFILLER[:4]:
        s = {}
        for odul in (0, 50):
            Gunluk.odul = odul
            k = [K.kosu(p, KURAL, 7919 * i + p['mac'], gunler=(30, 90)) for i in range(tekrar)]
            s[odul] = {g: K.ozetle(k, g) for g in (30, 90)}
        for g in (30, 90):
            a, b = s[0][g], s[50][g]
            print(f"| {p['ad']} | {g} | {a['altin_gelir_gun']:.0f} → {b['altin_gelir_gun']:.0f} | "
                  f"%{100 * (b['altin_gelir_gun'] / a['altin_gelir_gun'] - 1):.0f} | {a['farkli_kart']:.0f} → {b['farkli_kart']:.0f} | "
                  f"{a['kadro_ort_seviye']:.2f} → {b['kadro_ort_seviye']:.2f} | {a['kadro_gucu']:.1f} → {b['kadro_gucu']:.1f} |")


if __name__ == '__main__':
    main()
