"""Summarise outcome labels emitted by Flutter, never self-assess model answers."""
from pathlib import Path
from collections import Counter
import json, os

root=Path('build/playtest')
paired=root/'paired.jsonl'
if paired.exists():
    pairs=[json.loads(line) for line in paired.read_text().splitlines()]
    assert len(pairs)==20 and len({(p['profile'],p['i']) for p in pairs})==20
    for p in pairs:
        a,b=p['original']['input'],p['variant']['input']
        assert all(a[k]==b[k] for k in ('profile','seed','moves')) and a['screen']!=b['screen']
    summary=['## İlk ders metin karşılaştırması','',
             'Aynı profil, seçenek sırası ve tohumla iki ayrı model kararı alındı. Yalnızca modele sunulan ilk yönerge değişti. Oyun dosyaları değişmedi. İnsanlar üzerinde deney yapılmadı.',
             '', '| Yönerge | Geçti | Kazandı, tekrar | Diğer tekrar | Mevki uyarısı |','|---|---:|---:|---:|---:|']
    for k,label in [('original','Mevcut'),('variant','Açık yönerge')]:
        n=Counter(p[k]['result'] for p in pairs)
        summary.append('| '+label+' | '+' | '.join(str(n[x]) for x in ('pass','win_retry','retry','position'))+' |')
    t='\n'.join(summary)+'\n'
    print(t)
    (root/'karsilastirma.md').write_text(t)
    if 'GITHUB_STEP_SUMMARY' in os.environ:
        with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as stream: stream.write(t)
    if not (root/'trace.jsonl').exists(): raise SystemExit(0)
rows=[json.loads(s) for s in (root/'trace.jsonl').read_text().splitlines() if s]
labels=['Aceleci','Futbol odaklı','Koleksiyoncu','Deneyci','Tasarrufçu','Savunmacı','Hücumcu','Yönergeyi okuyan','Rekabetçi','Düşük güçle deneyen']
core=[r for r in rows if r['i']<=9]
counts=Counter(r['result'] for r in core)
out=['# Arena • Kaptan Akademisi','', 'Sürüm '+os.getenv('GITHUB_SHA','yerel')[:8],
     f'{len(rows)} bağımsız model kararı. İlk dokuz ders için {len(core)} deneme. Son 10 karar ilk dersin karıştırılmış tekrarıdır.',
     'Flutter test motoru, Qwen2.5 1.5B Instruct ve Türkçe ekran metni. Her derse ayrı girilir. İnsan davranışı, oturum süresi ve geri dönüş oranı ölçülmez.',
     '', '| Profil | Geçti | Kazandı, tekrar | Diğer tekrar | Mevki uyarısı |','|---|---:|---:|---:|---:|']
for idx,name in enumerate(labels):
    cnt=Counter(r['result'] for r in core if r['profile']==idx)
    out.append('| '+name+' | '+' | '.join(str(cnt[k]) for k in ('pass','win_retry','retry','position'))+' |')
out.extend(['','| Alıştırma | Geçti | Kazandı, tekrar | Diğer tekrar | Mevki uyarısı |','|---|---:|---:|---:|---:|'])
for i in range(1,10):
    cnt=Counter(r['result'] for r in core if r['lesson']==i)
    out.append('| '+str(i)+' | '+' | '.join(str(cnt[k]) for k in ('pass','win_retry','retry','position'))+' |')
again=[r for r in rows if r['i']==10]
out+=['','İlk dersin ikinci sunumu, seçeneklerin sırası ve model tohumu değiştirildi.','']
for key,title in [('pass','Geçti'),('win_retry','Turu kazandı, tekrar istendi'),('retry','Diğer tekrar'),('position','Mevki uyarısı')]:
    out.append(f'- {title} • {sum(r["result"]==key for r in again)}')
out.extend(['','Her satır ayrı bir alıştırma. Ajan hamle seçer, test aracı kaydırır, oynatır ve sonucu ekrandan okur.',
            'Ayrıntılar trace.jsonl dosyasında. Model kararları yön gösterir. Eğitimi terk eden kişilerin oranını hesaplamak için kullanılmaz.'])
if len(rows)!=100:
    out.insert(1,'**Eksik koşu. Sonuçları tamamlanmış saymayın.**')
report='\n'.join(out)+'\n'
print(report)
(root/'rapor.md').write_text(report)
if 'GITHUB_STEP_SUMMARY' in os.environ:
    with open(os.environ['GITHUB_STEP_SUMMARY'],'a') as stream: stream.write(report)
assert len({(r['profile'],r['i']) for r in rows})==len(rows)==100
assert set(counts)<=set(['pass','win_retry','retry','position'])
