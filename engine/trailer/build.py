"""Reproducible 90-second trailer from actual Godot footage, with Russian titles."""
from pathlib import Path
import subprocess, sys, json, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

sys.stdout.reconfigure(encoding='utf-8')
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
sys.path.insert(0,str(HERE/'vendor'))
import imageio_ffmpeg
FF=imageio_ffmpeg.get_ffmpeg_exe()
for d in ['plates','segments','output','stills','logs']: (HERE/d).mkdir(exist_ok=True)
W,H,FPS=1920,1080,30
GOLD='#eac98b'; WHITE='#fcf6ed'; MUTED='#c1b6d1'
FONT=Path('C:/Windows/Fonts')
def font(size,serif=False):
 return ImageFont.truetype(str(FONT/('georgiab.ttf' if serif else 'segoeuib.ttf')),size)
def label(draw,xy,text,size,fill=WHITE,serif=False,anchor=None):
 draw.text(xy,text,font=font(size,serif),fill=fill,anchor=anchor,stroke_width=0)
def run(args,log):
 with (HERE/'logs'/log).open('w',encoding='utf-8') as f:
  p=subprocess.run([FF,'-hide_banner','-y',*map(str,args)],stdout=f,stderr=subprocess.STDOUT)
 if p.returncode: raise RuntimeError((HERE/'logs'/log).read_text(encoding='utf-8')[-4500:])

# Each item is one edited shot: source, source in-point, duration, headline,
# supporting line, section label. Team mode is intentionally excluded.
SCENES=[
 ('dragon',1.5,6,'TYRANTS','OF THE UNDERDARK','intro'),
 ('board',1.5,6,'ЗАХВАТЫВАЙ ГОРОДА','Контроль территорий. Войска. Борьба за влияние.','01 / ПОДЗЕМЬЕ'),
 ('rath',0.9,5,'СОБИРАЙ СВОЮ КОЛОДУ','Покупай карты. Строй комбинации. Усиливай каждый ход.','02 / КАРТЫ'),
 ('kill',0.7,5,'ЛОМАЙ ПЛАНЫ СОПЕРНИКОВ','Шпионы, убийства и вытеснение чужих войск.','03 / ИНТРИГИ'),
 ('newera',1.5,4,'НОВАЯ КАРТА — НОВАЯ ТАКТИКА','Генерация поля меняет борьбу за территории.','04 / ПОЛЕ'),
 ('online',1.5,5,'СОПЕРНИКИ ПО ТУ СТОРОНУ ЭКРАНА','2–4 игрока. Поиск игры, лобби и рейтинг.','05 / ОНЛАЙН'),
 ('bots',1.5,4,'ОТТАЧИВАЙ СВОЙ ПЛАН','Играй против ботов и пробуй новые стратегии.','06 / ПРАКТИКА'),
 ('ban',1.5,4,'СТРАТЕГИЯ ДО ПЕРВОГО ХОДА','Баны карт перед партией. Выбирай, с чем бороться.','07 / БАНЫ'),
 ('modes',1.5,6,'NEW ERA','12 новых полуколод. Новые механики и сочетания.','08 / НОВАЯ ЭРА'),
 ('cthulhu',0.7,7,'ПУСТЬ КАЖДАЯ КАРТА ЗАЯВИТ О СЕБЕ','150 карточных анимаций. Эффекты и звуки розыгрыша.','09 / ЗРЕЛИЩЕ'),
 ('collection',1.5,5,'ТВОЯ КОЛЛЕКЦИЯ. ТВОЙ СТИЛЬ.','Альтернативные арты, образы карт, рубашки и фоны.','10 / КОЛЛЕКЦИЯ'),
 ('loot',0.5,5,'ОТКРЫВАЙ НОВЫЕ НАГРАДЫ','Лутбоксы, редкие арты и пыль для коллекции.','11 / НАГРАДЫ'),
 ('profile',1.5,4,'ОСТАВЬ СВОЙ ЗНАК','Нарисуй герб, который увидят соперники.','12 / ПРОФИЛЬ'),
 ('chat',0.5,4,'ОБЩАЙСЯ ЗА ИГРОВЫМ СТОЛОМ','Быстрые фразы и пинги на поле и рынке.','13 / ОБЩЕНИЕ'),
 ('graphs',1.5,5,'ВИДЬ БОЛЬШЕ, ЧЕМ ИТОГОВЫЙ СЧЁТ','Статистика партии, графики и разбор игры.','14 / АНАЛИЗ'),
 ('replay',1.5,5,'ПЕРЕСМОТРИ РЕШАЮЩИЙ ХОД','Реплеи с перемоткой и выбором игрока.','15 / РЕПЛЕИ'),
 ('tutorial',1.5,3,'НАЧНИ С ПЕРВОГО ХОДА','Встроенное обучение. Русский и английский интерфейс.','16 / ОБУЧЕНИЕ'),
 ('cards',0.5,7,'СОБЕРИ КОЛОДУ.','ЗАХВАТИ ПОДЗЕМЬЕ.','outro'),
]
assert sum(s[2] for s in SCENES)==90

def overlay(i,scene):
 src,start,duration,title,sub,chapter=scene
 out=Image.new('RGBA',(W,H),(0,0,0,0))
 arr=np.zeros((H,W,4),dtype=np.uint8)
 arr[:,:,:3]=[9,6,18]
 # Bottom scrim keeps Russian captions readable without obscuring the board.
 for y in range(H):
  arr[y,:,3]=int(235*max(0,(y-740)/340)**0.7) if y>=740 else int(80*max(0,1-y/140))
 out=Image.fromarray(arr)
 d=ImageDraw.Draw(out)
 label(d,(74,40),'TYRANTS  /  OF THE UNDERDARK',21,GOLD)
 label(d,(1844,40),'DEMONWEB · NEW ERA',21,MUTED,anchor='ra')
 if chapter in ['intro','outro']:
  # A dedicated title treatment, laid over moving in-game effects/cards.
  veil=Image.new('RGBA',(W,H),(8,5,17,125 if chapter=='intro' else 105))
  out=Image.alpha_composite(out,veil);d=ImageDraw.Draw(out)
  if chapter=='intro':
   label(d,(W//2,305),'TYRANTS',150,WHITE,True,'mt')
   label(d,(W//2,485),'OF THE UNDERDARK',62,GOLD,True,'mt')
   d.line((675,595,1245,595),fill=GOLD,width=2)
   label(d,(W//2,635),'КОЛОДА. ВЛАСТЬ. ПОДЗЕМЬЕ.',33,WHITE,anchor='mt')
   label(d,(W//2,700),'ПРЕЗЕНТАЦИОННЫЙ ТРЕЙЛЕР',22,MUTED,anchor='mt')
  else:
   label(d,(W//2,115),'TYRANTS OF THE UNDERDARK',45,GOLD,True,'mt')
   label(d,(W//2,748),title,68,WHITE,True,'mt')
   label(d,(W//2,835),sub,68,WHITE,True,'mt')
   d.line((765,953,1155,953),fill=GOLD,width=2)
   label(d,(W//2,983),'DEMONWEB  /  NEW ERA',25,GOLD,anchor='mt')
 else:
  d.rectangle((74,846,124,850),fill=GOLD)
  label(d,(142,832),chapter,23,GOLD)
  size=61
  while d.textbbox((0,0),title,font=font(size))[2] > W-148: size-=1
  label(d,(74,875),title,size)
  label(d,(77,965),sub,31,MUTED)
  # A small editorial feature index, independent of game controls.
  label(d,(1844,1001),f'{i:02d} / 16',20,GOLD,anchor='ra')
 p=HERE/'plates'/f'{i:02d}.png';out.save(p)
 return p

def build():
 playlist=[];t=0
 for i,s in enumerate(SCENES):
  src,start,duration,title,sub,chapter=s
  raw=HERE/'raw'/f'{src}.avi'
  if not raw.exists(): raise FileNotFoundError(raw)
  plate=overlay(i,s)
  target=HERE/'segments'/f'{i:02d}.mp4'
  # Smooth, restrained push-in; the game is rendered with nearest-neighbour
  # sampling first so its pixel art survives the 1080p delivery.
  zoom="1.0+0.025*on/%d" % (duration*FPS)
  vf=(f"[0:v]scale=1920:1080:flags=neighbor,zoompan=z='{zoom}':x='iw/2-iw/zoom/2':y='ih/2-ih/zoom/2':d=1:s=1920x1080:fps=30,setsar=1[v];"
      f"[1:v]format=rgba,fade=t=in:st=0.15:d=0.35:alpha=1[p];"
      f"[v][p]overlay=0:0,fade=t=in:st=0:d=0.15,fade=t=out:st={duration-0.15}:d=0.15,format=yuv420p[out]")
  args=['-ss',start,'-i',raw,'-loop','1','-framerate',30,'-i',plate,
        '-filter_complex',vf,'-map','[out]','-map','0:a:0','-t',duration,
        '-af',f'afade=t=in:d=0.08,afade=t=out:st={duration-0.12}:d=0.12,volume=0.7',
        '-c:v','libx264','-preset','fast','-crf','19','-pix_fmt','yuv420p',
        '-c:a','aac','-b:a','192k','-ar','48000','-ac','2',target]
  print('EDIT',i,src,duration,flush=True)
  run(args,f'edit_{i:02d}.log')
  playlist.append({'start':t,'duration':duration,'source':src,'title':title,'subtitle':sub,'chapter':chapter})
  t+=duration
 (HERE/'segments'/'concat.txt').write_text(''.join(f"file '{i:02d}.mp4'\n" for i in range(len(SCENES))),encoding='utf-8')
 joined=HERE/'segments'/'joined.mp4'
 run(['-f','concat','-safe','0','-i',HERE/'segments'/'concat.txt','-c','copy',joined],'concat.log')
 out=HERE/'output'/'tyrants_presentation_ru_1080p.mp4'
 music=ROOT/'engine/godot/assets/music/music5.ogg'
 # The game's own soundtrack supplies the continuous music bed. Original
 # gameplay SFX stay audible above it; no synthetic voice or stock footage.
 run(['-i',joined,'-i',music,'-filter_complex',
      '[0:a]volume=0.85[s];[1:a]atrim=0:90,asetpts=PTS-STARTPTS,volume=0.34,afade=t=in:d=1.2,afade=t=out:st=86:d=4[m];[s][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.95[a]',
      '-map','0:v:0','-map','[a]','-c:v','copy','-c:a','aac','-b:a','256k','-t','90','-movflags','+faststart',out],'final_mix.log')
 (HERE/'output'/'timeline.json').write_text(json.dumps(playlist,ensure_ascii=False,indent=2),encoding='utf-8')
 print('TRAILER',out,'BYTES',out.stat().st_size,flush=True)
if __name__=='__main__': build()
