"""TUTMA SİMÜLASYONU — 1.000 YAPAY oyuncu, 30 gün.

SENTETİKTİR. Oyuncu davranışı (GRUPLAR) VARSAYIMDIR; oyuna dönme ve maç
bırakma oranları buradan ÖĞRENİLEMEZ, yalnız girdi olarak yazılır. Ölçülen
şey şudur: "böyle davranan biri hangi günde ne görür?" (altın, ilk albüm
kartı, ilk yükseltme, Elmas ve Efsane sayısı).

Oranlar ve ödüller elle yazılmaz; tutma_ayarlari.json yerel veritabanından
üretilir (tutma_ayarlari.sql). Tohum sabittir: aynı girdi aynı sonucu verir.

Basitleştirmeler: reklam, gerçek para, kulüp, sezon yolu, kupa yolu ve
haftalık etkinlik ödülleri YOKTUR; mevki kotası sayılmaz. Bu yüzden toplam
kazanç gerçekte burada görünenden biraz yüksektir.

Kullanım: python -I tool/ekonomi/tutma_simulasyonu.py [oyuncu=1000] [gün=30]
"""
import json
import pathlib
import random
import statistics
import sys

A = json.loads((pathlib.Path(__file__).resolve().parent / 'tutma_ayarlari.json').read_text(encoding='utf8'))
S = A['sandik']
DERECE = ['bronze', 'silver', 'gold', 'diamond', 'legend']
MAC_ODULU, GUNUN_MACI_ODULU = 100, 50

# VARSAYIM: pay, oturum/gün, maç/oturum, (dereceli) kazanma oranı, ertesi gün dönme
GRUPLAR = {
    'deneyip bırakan': dict(pay=.30, oturum=1, mac=2, kazanma=.55, donme=.15),
    'ara sıra gelen': dict(pay=.30, oturum=1, mac=3, kazanma=.52, donme=.45),
    'düzenli': dict(pay=.25, oturum=2, mac=4, kazanma=.53, donme=.80),
    'tutkun': dict(pay=.10, oturum=4, mac=5, kazanma=.58, donme=.95),
    'hep yenilen': dict(pay=.05, oturum=1, mac=3, kazanma=.25, donme=.30),
}
MAC_SURESI_SN = 150  # VARSAYIM; robotun maçı 71 sn


def sec(r, tablo):
    return r.choices(list(tablo), weights=list(tablo.values()))[0]


# Kart havuzu: (derece, no); albüm kartları listenin başındadır ve 6 kat gelir (122)
ALBUM = {}
for a in A['albumler']:
    ALBUM[(a['seviye'], sum(1 for k in ALBUM if k[0] == a['seviye']))] = a['no']
HAVUZ = {d: [(d, i) for i in range(n)] for d, n in A['kartlar'].items()}
AGIRLIK = {d: [6 if k in ALBUM else 1 for k in v] for d, v in HAVUZ.items()}


class Oyuncu:
    def __init__(self, r, g):
        self.r, self.g = r, g
        self.altin = A['baslangic_altini']
        self.kart, self.kopya, self.seviye = set(), {}, {}
        self.ilk = {}
        self.kuyruk, self.sandiksiz = [], {'gold': 0, 'legend': 0}
        self.enerji, self.odul_enerjisi = A['mac_enerjisi']['max'], A['odul_enerjisi']['max']
        self.paket = self.mac = self.galibiyet = self.enerjisiz = 0
        for _ in range(A['paketler']['starter']['kart']):
            self.ver(sec(r, A['paketler']['starter']['oran']))
        self.ilk.clear()  # başlangıç kartları "ilk an" sayılmaz
        self.baslangic = set(self.kart)

    def ver(self, derece):
        k = self.r.choices(HAVUZ[derece], weights=AGIRLIK[derece])[0]
        if k in self.kart:
            self.kopya[k] = self.kopya.get(k, 0) + 1
        self.kart.add(k)

    def an(self, ad, gun, dakika):
        self.ilk.setdefault(ad, (gun, dakika))

    def sandik_ac(self, tur):
        for yuva in S['slot_odds'][tur]:
            self.ver(sec(self.r, yuva))
        self.altin += self.r.randint(*S['types'][tur]['coins'])

    def bak(self, gun, dk):
        """Yükselt, kalan altınla paket al, albümü say."""
        for k in sorted(self.kopya, key=str):
            sv = self.seviye.get(k, 1)
            if sv < S_MAX and self.kopya[k] >= KOPYA[k[0]][sv - 1] and self.altin >= UCRET[k[0]][sv - 1]:
                self.kopya[k] -= KOPYA[k[0]][sv - 1]
                self.altin -= UCRET[k[0]][sv - 1]
                self.seviye[k] = sv + 1
                self.an('ilk yükseltme', gun, dk)
        while self.altin >= A['paketler']['standard']['fiyat']:
            self.altin -= A['paketler']['standard']['fiyat']
            self.paket += 1
            for _ in range(A['paketler']['standard']['kart']):
                self.ver(sec(self.r, A['paketler']['standard']['oran']))
            self.an('ilk paket', gun, dk)
        album = [ALBUM[k] for k in self.kart if k in ALBUM]
        if len(album) >= 3:
            self.an('3 farklı albüm kartı', gun, dk)
        en_cok = max(album.count(n) for n in (1, 2, 3))
        for kac, ad in ((3, 'aynı albümden 3 kart'), (6, 'ilk albüm bitti')):
            if en_cok >= kac:
                self.an(ad, gun, dk)

    def gun(self, gun):
        dk = 0.0
        self.enerji, self.odul_enerjisi = A['mac_enerjisi']['max'], A['odul_enerjisi']['max']
        gunun_maci = 1
        for oturum in range(self.g['oturum']):
            if oturum:  # iki oturum arası 4 saat
                self.enerji = min(10, self.enerji + 240 // A['mac_enerjisi']['refill_minutes'])
                self.odul_enerjisi = min(10, self.odul_enerjisi + 240 // A['odul_enerjisi']['refill_minutes'])
            if self.kuyruk:  # oturumda bir süreli sandık hazırdır
                self.sandik_ac(self.kuyruk.pop(0))
            for _ in range(self.g['mac']):
                dk += MAC_SURESI_SN / 60
                enerjisiz = self.enerji <= 0
                if enerjisiz:
                    self.enerjisiz += 1
                    if not gunun_maci:
                        break
                self.mac += 1
                self.an('ilk maç', gun, dk)
                if self.mac == 2:
                    self.an('ikinci maç', gun, dk)
                gunluk = enerjisiz
                kazandi = self.r.random() < self.g['kazanma']
                if gunluk:
                    gunun_maci = 0
                    self.altin += GUNUN_MACI_ODULU if kazandi else 0
                else:
                    self.altin += MAC_ODULU if kazandi else 0
                    self.enerji -= 0 if kazandi else 1
                    if self.odul_enerjisi > 0:
                        self.odul_enerjisi -= 1
                        self.sandik_kazan(kazandi)
                if kazandi:
                    self.galibiyet += 1
                    self.an('ilk galibiyet', gun, dk)
                self.bak(gun, dk)

    def sandik_kazan(self, kazandi):
        tur = sec(self.r, S['type_odds']['win' if kazandi else 'loss'])
        for t, sinir in (('gold', S['pity']['gold_after']), ('legend', S['pity']['legend_after'])):
            self.sandiksiz[t] += 1
            if self.sandiksiz[t] >= sinir and DERECE.index('gold') > ['bronze', 'silver', 'gold', 'legend'].index(tur):
                tur = t
        if tur in ('gold', 'legend'):
            self.sandiksiz['gold'] = 0
        if tur == 'legend':
            self.sandiksiz['legend'] = 0
        if S['types'][tur]['unlock_seconds'] == 0:
            self.sandik_ac(tur)
        elif len(self.kuyruk) < S['slots'] + S['mailbox_capacity']:
            self.kuyruk.append(tur)
        else:
            self.altin += S['types'][tur]['compensation']


S_MAX, KOPYA, UCRET = A['seviye']['max_level'], A['seviye']['copies'], A['seviye']['coins']


def calistir(n=1000, gunler=30, tohum=20261226):
    r = random.Random(tohum)
    sonuc = {}
    for ad, g in GRUPLAR.items():
        kisiler = []
        for _ in range(round(n * g['pay'])):
            o = Oyuncu(r, g)
            o.olay = {}
            for gun in range(1, gunler + 1):
                if gun == 1 or r.random() < g['donme']:
                    o.gun(gun)
                if gun in (1, 7, gunler):
                    yeni = o.kart - o.baslangic
                    o.olay[gun] = (o.mac, o.paket, len(yeni), sum(k[0] == 'diamond' for k in yeni), sum(k[0] == 'legend' for k in yeni))
            kisiler.append(o)
        sonuc[ad] = kisiler
    return sonuc


def yaz(sonuc, gunler):
    ort = lambda d: statistics.mean(d) if d else 0
    print(f"SENTETİK: {sum(map(len, sonuc.values()))} yapay oyuncu, {gunler} gün. Davranış varsayımdır.\n")
    print('| Grup | Kişi | Gün | Maç | Paket | Yeni kart | Elmas | Efsane |\n|---|---|---|---|---|---|---|---|')
    for ad, ks in sonuc.items():
        for gun in ks[0].olay:
            s = [ort([k.olay[gun][i] for k in ks]) for i in range(5)]
            print(f'| {ad} | {len(ks)} | {gun} | {s[0]:.1f} | {s[1]:.1f} | {s[2]:.1f} | {s[3]:.2f} | {s[4]:.2f} |')
    print('\n| İlk an | ' + ' | '.join(sonuc) + ' |\n|---|' + '---|' * len(sonuc))
    for olay in ['ilk galibiyet', 'ikinci maç', 'ilk paket', 'ilk yükseltme', '3 farklı albüm kartı', 'aynı albümden 3 kart', 'ilk albüm bitti']:
        h = []
        for ks in sonuc.values():
            olan = [k.ilk[olay] for k in ks if olay in k.ilk]
            ilk_gun = 100 * sum(g == 1 for g, _ in olan) / len(ks)
            h.append(f"%{ilk_gun:.0f} ilk gün, %{100 * len(olan) / len(ks):.0f} toplam" + (f', ortanca {statistics.median(g for g, _ in olan):.0f}. gün' if olan else ''))
        print(f'| {olay} | ' + ' | '.join(h) + ' |')
    print('\n| Grup | Enerjisiz kalınan maç isteği (kişi başı) |\n|---|---|')
    for ad, ks in sonuc.items():
        print(f'| {ad} | {ort([k.enerjisiz for k in ks]):.1f} |')


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf8')
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 1000
    gun = int(sys.argv[2]) if len(sys.argv) > 2 else 30
    yaz(calistir(n, gun), gun)
