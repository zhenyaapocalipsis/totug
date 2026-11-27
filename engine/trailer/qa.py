from pathlib import Path
import sys, subprocess, json, re
import numpy as np
from PIL import Image, ImageDraw, ImageFont
sys.stdout.reconfigure(encoding='utf-8')
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE/'vendor'))
import imageio_ffmpeg
FF=imageio_ffmpeg.get_ffmpeg_exe()
video=HERE/'output/tyrants_presentation_ru_1080p.mp4'
if not video.exists(): raise SystemExit('Build the trailer first')
timeline=json.loads((HERE/'output/timeline.json').read_text(encoding='utf-8'))
result=subprocess.run([FF,'-hide_banner','-i',str(video),'-af','volumedetect','-f','null','-'],capture_output=True)
log=result.stderr.decode('utf-8',errors='replace')
(HERE/'logs/verify_decode.log').write_text(log,encoding='utf-8')
assert result.returncode==0,log[-3000:]
assert '1920x1080' in log and '30 fps' in log and '00:01:30.' in log
assert sum(s['duration'] for s in timeline)==90
assert not any(x in json.dumps(timeline,ensure_ascii=False).lower() for x in ['2×2','2v2','teams','два на два'])
sheet=Image.new('RGB',(1280,((len(timeline)+3)//4)*214),'#0d0b16')
draw=ImageDraw.Draw(sheet)
font=ImageFont.truetype('C:/Windows/Fonts/segoeui.ttf',15)
for i,s in enumerate(timeline):
 t=s['start']+min(2.5,s['duration']/2)
 p=HERE/'stills'/f'final_{i:02d}.png'
 subprocess.run([FF,'-v','error','-y','-ss',str(t),'-i',str(video),'-frames:v','1',str(p)],check=True)
 im=Image.open(p).convert('RGB')
 assert np.asarray(im).std()>10,('Blank frame',i)
 im=im.resize((320,180))
 x=(i%4)*320;y=(i//4)*214
 sheet.paste(im,(x,y))
 draw.text((x+6,y+184),f"{s['start']:02d}s / {s['source']}",font=font,fill='#eac98b')
sheet.save(HERE/'output/trailer_contact.jpg',quality=94)
subprocess.run([FF,'-v','error','-y','-ss','3','-i',str(video),'-frames:v','1',str(HERE/'output/poster.jpg')],check=True)
summary={'duration_seconds':90,'resolution':'1920x1080','fps':30,'video_codec':'H.264','audio_codec':'AAC','bytes':video.stat().st_size,'scenes':len(timeline),'decode':'passed','frame_checks':'passed','excluded_mode':'2v2','audio_analysis':re.findall(r'(?:mean_volume|max_volume): [^\r\n]+',log)}
(HERE/'output/verification.json').write_text(json.dumps(summary,indent=2),encoding='utf-8')
print(json.dumps(summary,ensure_ascii=False,indent=2))
print('CONTACT',HERE/'output/trailer_contact.jpg')
