"""site/kartlar/index.html sayfasını kart kataloğundan üretir (550 kart).

Katalog değişince yeniden çalıştırılır. Yalnız YEREL veritabanından dışa aktarılır:

  psql -At -F'|' -c "select c.slug,c.full_name,c.tier,c.position,c.power,c.nationality,c.league,c.club,
    c.pace,c.shooting,c.dribbling,c.defending,c.physical,c.acceleration,coalesce(a.set_no,0)
    from cards c left join album_catalog() a on a.slug=c.slug where c.is_active
    order by c.power desc,c.full_name" > kartlar.psv
  python tool/site/kartlar_sayfasi.py kartlar.psv

Slug sayfaya yazılmaz; kartın adresi resim numarasıdır (/kartlar/#kart-19).
Resim eşlemesi uygulamayla aynı dosyalardan okunur (v21_card_art.dart, v21_character.dart).
"""
import html
import pathlib
import re
import shutil
import sys

KOK = pathlib.Path(__file__).resolve().parents[2]
SINIF = {'legend': 'Efsane', 'diamond': 'Elmas', 'gold': 'Altın', 'silver': 'Gümüş', 'bronze': 'Bronz'}
MEVKI = {'GK': 'Kaleci', 'DEF': 'Defans', 'MID': 'Orta saha', 'FWD': 'Forvet'}
ULKE = {'TUR': 'Türkiye', 'GER': 'Almanya', 'FRA': 'Fransa', 'ENG': 'İngiltere', 'POR': 'Portekiz', 'JPN': 'Japonya',
        'BRA': 'Brezilya', 'NED': 'Hollanda', 'ESP': 'İspanya', 'ITA': 'İtalya', 'ARG': 'Arjantin', 'SEN': 'Senegal',
        'HUN': 'Macaristan', 'RUS': 'Rusya'}
ALBUM = {'0': '', '1': 'Kaleciler', '2': 'Orta sahalar', '3': 'Forvetler'}


def resimler():
    art, mevki = {}, None
    for satir in (KOK / 'lib/ui_v21/components/v21_card_art.dart').read_text(encoding='utf8').splitlines():
        if m := re.match(r"\s*'(GK|DEF|MID|FWD)': \{", satir):
            mevki = m[1]
        elif m := re.match(r"\s*'(.+)': (\d+),", satir):
            art[mevki, m[1]] = int(m[2])
    ad = {}
    kaynak = (KOK / 'lib/ui_v21/components/v21_character.dart').read_text(encoding='utf8')
    govde = kaynak[kaynak.index('static String canonicalKey'):kaynak.index('static String keyFor')]
    for sol, sag in re.findall(r"^\s*((?:'[^']+'(?: \|\| )?)+) => '([^']+)',", govde, re.M):
        for k in re.findall(r"'([^']+)'", sol):
            ad[k] = sag
    return art, ad


def main():
    art, ad = resimler()
    kareler, gorulen = [], set()
    hedef = KOK / 'site/kartlar/img'
    hedef.mkdir(parents=True, exist_ok=True)
    for satir in pathlib.Path(sys.argv[1]).read_text(encoding='utf8').splitlines():
        slug, isim, sinif, mevki, guc, ulke, lig, kulup, hiz, sut, drb, dfs, fzk, hzl, album = satir.split('|')
        m = re.match(r'^[a-z]+-(?:kaleci|defans|orta|forvet)-(.+)$', slug)
        anahtar = m[1].replace('-', ' ') if m else slug
        no = art[mevki, ad.get(anahtar, anahtar)]
        assert no not in gorulen, f'aynı resim iki kartta: {no}'
        gorulen.add(no)
        dosya = f'c{no:03}.webp'
        shutil.copyfile(KOK / 'assets/v21/characters' / dosya, hedef / dosya)
        e = html.escape
        kareler.append(
            f'<li><button type="button" class="k {sinif}" id="kart-{no}" data-s="{sinif}" data-m="{mevki}" '
            f'data-u="{ULKE[ulke]}" data-l="{e(lig)}" data-c="{e(kulup)}" data-o="{sut},{hiz},{drb},{hzl},{dfs},{fzk}"'
            + (f' data-a="{ALBUM[album]}"' if ALBUM[album] else '') +
            f'><b>{guc}</b><i>{MEVKI[mevki]}</i><img src="/kartlar/img/{dosya}" alt="" width="378" height="480" loading="lazy">'
            f'<strong>{e(isim)}</strong><small>{SINIF[sinif]}</small></button></li>')
    sablon = (KOK / 'tool/site/kartlar_sablon.html').read_text(encoding='utf8')
    assert sablon.count('{{KARTLAR}}') == 1 and '{{SAYI}}' in sablon
    cikti = sablon.replace('{{KARTLAR}}', '\n'.join(kareler)).replace('{{SAYI}}', str(len(kareler)))
    (KOK / 'site/kartlar/index.html').write_text(cikti, encoding='utf8', newline='\n')
    print(len(kareler), 'kart yazıldı')


if __name__ == '__main__':
    main()
