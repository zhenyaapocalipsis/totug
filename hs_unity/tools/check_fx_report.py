from pathlib import Path
from html.parser import HTMLParser
from PIL import Image
import json
ROOT=Path(__file__).resolve().parents[2]
OUT=ROOT/'Codex outputs/fx_audit_2026-11-26'
class Report(HTMLParser):
    def __init__(self):super().__init__();self.images=[]
    def handle_starttag(self,tag,attrs):
        if tag=='img':self.images.append(dict(attrs))
doc=(OUT/'report.html').read_text(encoding='utf-8')
parser=Report();parser.feed(doc)
assert len(parser.images)==106
assert 'data-src=' not in doc and "addEventListener('toggle'" not in doc
total=0
for image in parser.images:
    path=OUT/image['src'];assert path.suffix=='.gif' and path.is_file()
    with Image.open(path) as gif:assert gif.is_animated and gif.n_frames>2
    total+=path.stat().st_size
print('Verified 106 direct animated GIF sources; no JavaScript required. GIF size MiB:',round(total/1024/1024,1))
print('Detail GIF MiB:',round(sum(p.stat().st_size for p in (OUT/'gifs').glob('*_detail.gif'))/1024/1024,1))
