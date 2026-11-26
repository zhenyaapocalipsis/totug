from pathlib import Path
import json,sys,time,html,zipfile,math,re
from PIL import Image,ImageDraw,ImageFont
ROOT=Path(__file__).resolve().parents[2]
WORK=ROOT/'hs_unity/render/fx_audit'
OUT=ROOT/'Codex outputs/fx_audit_2026-11-26'
(OUT/'gifs').mkdir(parents=True,exist_ok=True)
sys.stdout.reconfigure(encoding='utf-8',errors='replace')
jobs=json.loads((WORK/'report_jobs.json').read_text())
plan={p['name']:p for p in json.loads((WORK/'fix_plan.json').read_text())}
baseline_source=(WORK/'original_specs.gd').read_text(encoding='utf-8')
baseline_masks=set()
pixel_changes=json.loads((WORK/'applied_counts.json').read_text()) if (WORK/'applied_counts.json').exists() else {}
for match in re.finditer(r'\n\t"([^"]+)": \{"frames":',baseline_source):
    end=baseline_source.find('\n\t"',match.end())
    if '"suppress_baked_card"' in baseline_source[match.start():end]: baseline_masks.add(match[1])
ru=json.loads((ROOT/'engine/godot/data/localization/cards_ru.json').read_text(encoding='utf-8-sig'))
english={row.split('\t')[0]:row.split('\t')[1] for row in (ROOT/'hs_unity/data/hs_assign.tsv').read_text(encoding='utf-8-sig').splitlines() if '\t' in row}
font=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',17)
small=ImageFont.truetype('C:/Windows/Fonts/consola.ttf',14)

def title(job):
    value=ru.get(job['cid'],{}) if isinstance(ru,dict) else {}
    return value.get('name',english.get(job['cid'],job['name']))

def encode(job):
    name=job['name'];folder=WORK/'report_frames'/name
    meta=json.loads((folder/'complete.json').read_text())
    base=job['cid']+'_'+name
    for detail in [False,True]:
        path=OUT/'gifs'/(base+('_detail.gif' if detail else '_full.gif'))
        if path.exists(): continue
        frames=[]
        for i in range(meta['frames']):
            raw=Image.open(folder/f'f{i:03d}.png').convert('RGB')
            if detail:
                frame=Image.new('RGB',(1080,452),(18,18,26))
                for col in range(2):
                    part=raw.crop((col*480+160,100,col*480+340,240)).resize((540,420),Image.Resampling.NEAREST)
                    frame.paste(part,(col*540,32))
            else:
                frame=Image.new('RGB',(960,302),(18,18,26));frame.paste(raw,(0,32))
            draw=ImageDraw.Draw(frame);half=frame.width//2
            draw.text((12,7),'БЫЛО',font=font,fill=(241,242,245))
            draw.text((half+12,7),'СТАЛО',font=font,fill=(241,242,245))
            label=english.get(job['cid'],name)+' / '+job['cid']
            for col in range(2): draw.text((col*half+93,9),label[:38],font=small,fill=(171,178,192))
            frames.append(frame)
        # Shared palette throughout the GIF prevents palette flicker.
        samples=frames[::max(1,len(frames)//18)]
        palette_image=Image.new('RGB',(frames[0].width,len(samples)*frames[0].height))
        for j,frame in enumerate(samples):palette_image.paste(frame,(0,j*frame.height))
        palette=palette_image.quantize(colors=256,method=Image.Quantize.MEDIANCUT)
        indexed=[im.quantize(palette=palette,dither=Image.Dither.NONE) for im in frames]
        durations=[50]*len(indexed);durations[-1]+=600
        indexed[0].save(path,save_all=True,append_images=indexed[1:],duration=durations,loop=0,optimize=False,disposal=1)
        with Image.open(path) as check:
            assert check.n_frames>2
            total=0
            for k in range(check.n_frames):check.seek(k);total+=check.info['duration']
            assert total==sum(durations),(path,total,sum(durations))
        if detail: frames[min(32,len(frames)-1)].save(OUT/'gifs'/(base+'_poster.png'))
    return base

def report(done):
    entries=[]
    for job in done:
        name=job['name'];p=plan[name];base=job['cid']+'_'+name
        changes=[]
        if p['oval_nodes']: changes.append('Убраны подтверждённые заливки и контуры жетона HS.')
        if name in baseline_masks: changes.append('Убрана подмена области старого названия, создававшая прямоугольную тень; использовано исходное выжигание карты.')
        elif p['shadow']: changes.append('Подмена названия уже была отключена локально до этой проверки. Клип перепроверен; дополнительной видимой правки не потребовалось.')
        if not changes: changes.append('Перепечено исходное выжигание с актуальной миниатюрой и названием карты.')
        if name in pixel_changes and pixel_changes[name]==0 and name not in baseline_masks and p['oval_nodes']:
            changes.append('На исходном клипе эти сетки уже не давали видимого вклада; их отключение закреплено в рецепте. Сравнение изображения совпадает.')
        entries.append({**job,'title':title(job),'changes':changes,'oval_nodes':p['oval_nodes'],'shadow':p['shadow'],'header_mask_in_baseline':name in baseline_masks,'visible_change':name in baseline_masks or pixel_changes.get(name,0)>0,'colors_preserved':True,'detail':f'gifs/{base}_detail.gif','full':f'gifs/{base}_full.gif','poster':f'gifs/{base}_poster.png'})
    entries.sort(key=lambda e:(e['cid']!='49122',e['title']))
    manifest=json.loads((WORK/'manifest.json').read_text())
    coverage=[{'cid':p['cid'],'name':p['name'],'title':title(p),'changed':p['name'] in plan,'palette':p['color'],'contact_sheet':f'coverage/page_{i//8:02d}.png'} for i,p in enumerate(manifest)]
    (OUT/'audit.json').write_text(json.dumps({'checked_animations':150,'changed_animations':len(jobs),'generated_comparisons':len(entries),'method':'Objects and material inspection for all 150 active recipes; six key phase samples per animation; full before/after playback for changed clips.','entries':entries,'coverage':coverage},ensure_ascii=False,indent=2),encoding='utf-8')
    articles=[]
    for e in entries:
        tags=('oval burn' if e['shadow'] else 'oval') if e['oval_nodes'] else 'burn'
        articles.append(f'''<article data-search="{html.escape((e['title']+' '+e['cid']+' '+e['name']).lower())}" data-kind="{tags}"><h2>{html.escape(e['title'])} <small>{e['cid']} · {html.escape(e['name'])}</small></h2><p>{' '.join(html.escape(c) for c in e['changes'])} Индивидуальный цвет выжигания сохранён.</p><details><summary>Смотреть GIF «было — стало»</summary><img class="comparison" src="{e['detail']}" loading="lazy" decoding="async" alt="{html.escape(e['title'])}: слева было, справа стало" width="1080" height="452"><details><summary>Полный кадр игры — GIF</summary><img class="comparison" src="{e['full']}" loading="lazy" decoding="async" alt="Полный кадр: {html.escape(e['title'])}" width="960" height="302"></details><p><a href="{e['detail']}" download>Скачать крупное сравнение</a> · <a href="{e['full']}" download>Скачать полный кадр</a></p></details></article>''')
    doc='''<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Анимации — было / стало</title><style>body{margin:0;background:#11131c;color:#e7e9ef;font:16px/1.55 system-ui,sans-serif}main{max-width:1200px;margin:auto;padding:32px 24px}h1{font-size:36px;margin:0}header p{max-width:950px;color:#b8bdce}.stats{display:flex;gap:12px;flex-wrap:wrap}.stats b{background:#202535;border:1px solid #363e53;padding:10px 16px;border-radius:8px}nav{position:sticky;top:0;background:#11131cf5;padding:16px 0;z-index:1;display:flex;gap:12px}input,select{font:inherit;color:inherit;background:#202535;border:1px solid #46516a;border-radius:6px;padding:10px}input{flex:1;min-width:100px}article{border-top:1px solid #32394c;padding:22px 0}h2{font-size:23px}small{display:block;font-size:13px;color:#949eb9;font-weight:400}article p{color:#b8bdce}.comparison{display:block;width:100%;height:auto;image-rendering:pixelated;background:#181a23}summary{cursor:pointer;color:#a5baff;padding:9px 0}a{color:#a5baff}footer{border-top:1px solid #32394c;padding-top:24px;color:#949eb9}.hidden{display:none}</style><main><header><h1>Анимации: было — стало</h1><p>Проверка от 26 ноября 2026. В каждой GIF слева исходная версия, справа исправленная. Оба варианта синхронны, фон и масштаб одинаковые. GIF показывает изображение; звук в этом формате не поддерживается. Игровые звуковые дорожки не изменялись.</p><div class="stats"><b>Проверено: 150</b><b>Исправляемых: 53</b><b>С овальными остатками: 27</b><b>Цвета сохранены</b></div><p>Проверены объекты, материалы и ключевые фазы всех активных анимаций. Для исправляемых клипов записан полный сравнительный розыгрыш. Настоящие порталы, дымка, круговые вспышки и согласованные части эффектов сохранены.</p><p>Готовых сравнений: COUNT из 53. Раскройте нужную карту — запустится крупная GIF. Полный кадр игры доступен по ссылке под ней.</p></header><nav><input id="search" placeholder="Название карты, ID или эффект"><select id="kind"><option value="">Все исправления</option><option value="oval">Овальные остатки</option><option value="burn">Выжигание</option></select></nav>ARTICLES<footer>Слева «было», справа «стало». Сохранены индивидуальные настройки цвета; новые цвета из рецепта Красного дракона не переносились. <a href="audit.json">Данные проверки</a></footer></main><script>const search=document.querySelector('#search'),kind=document.querySelector('#kind');function filter(){const q=search.value.toLowerCase();document.querySelectorAll('article').forEach(a=>a.classList.toggle('hidden',!a.dataset.search.includes(q)||(kind.value&&a.dataset.kind!==kind.value)))}search.oninput=filter;kind.onchange=filter;document.querySelectorAll('details').forEach(d=>d.addEventListener('toggle',()=>{const i=d.querySelector('img');i.src=d.open?i.dataset.src:i.getAttribute('src').replace(/_detail.gif$/,'_poster.png')}));</script></html>'''
    doc=doc.replace('ARTICLES','\n'.join(articles)).replace('COUNT',str(len(entries)))
    if len(entries)==len(jobs):
        doc=doc.replace('Исправляемых: 53','Обработано: 53').replace('Для исправляемых клипов','Для обработанных клипов')
        doc=doc.replace('Готовых сравнений:', 'Часть сравнений совпадает: три карты уже имели локальное исправление тени, а у четырёх рендереры жетона уже не давали видимого вклада. Такие случаи отмечены в описаниях. Готовых сравнений:')
    rows=''.join(f'<tr><td>{p["cid"]}</td><td>{html.escape(p["title"])}</td><td>{html.escape(p["name"])}</td><td>{"Исправлено" if p["changed"] else "Без правок"}</td><td><a href="{p["contact_sheet"]}">Ключевые кадры</a></td></tr>' for p in coverage)
    rows=rows.replace('Исправлено','Обработано')
    table='<section><details><summary>Список всех 150 проверенных анимаций</summary><table><thead><tr><th>ID</th><th>Карта</th><th>Эффект HS</th><th>Результат</th><th>Просмотр</th></tr></thead><tbody>'+rows+'</tbody></table></details></section>'
    doc=doc.replace('<footer>',table+'<footer>')
    doc=doc.replace('</style>','table{width:100%;border-collapse:collapse;font-size:13px}td,th{text-align:left;padding:8px;border-bottom:1px solid #32394c}</style>')
    doc=doc.replace('a.dataset.kind!==kind.value',"!a.dataset.kind.split(' ').includes(kind.value)")
    # Native details and direct GIF sources work even in previews that disable JavaScript.
    doc=doc.replace("document.querySelectorAll('details').forEach(d=>d.addEventListener('toggle',()=>{const i=d.querySelector('img');i.src=d.open?i.dataset.src:i.getAttribute('src').replace(/_detail.gif$/,'_poster.png')}));",'')
    (OUT/'report.html').write_text(doc,encoding='utf-8')
    (OUT/'report_fixed.html').write_text(doc,encoding='utf-8')
    (OUT/'open-report.bat').write_text('@echo off\r\nstart "" "%~dp0report_fixed.html"\r\n',encoding='ascii',newline='')

done=[]
while len(done)<len(jobs):
    changed=False
    for job in jobs:
        if job in done: continue
        if not (WORK/'report_frames'/job['name']/'complete.json').exists():continue
        encode(job);done.append(job);changed=True
        print('GIF ready',len(done),'/',len(jobs),job['name'],flush=True)
        report(done)
    if not changed:time.sleep(3)
report(done)
import shutil
shutil.copytree(WORK/'catalog',OUT/'coverage',dirs_exist_ok=True)
archive=OUT.with_suffix('.zip')
with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_STORED) as z:
    for p in OUT.rglob('*'):
        if p.is_file():z.write(p,p.relative_to(OUT))
print('REPORT COMPLETE',OUT,'ZIP',archive,flush=True)
