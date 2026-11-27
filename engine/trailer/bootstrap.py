from pathlib import Path
import urllib.request, json, zipfile, io, sys
sys.stdout.reconfigure(encoding='utf-8')
out = Path(__file__).resolve().parent / 'vendor'
out.mkdir(exist_ok=True)
data = json.load(urllib.request.urlopen('https://pypi.org/pypi/imageio-ffmpeg/json', timeout=25))
item = next(x for x in data['urls'] if 'win_amd64.whl' in x['filename'])
raw = urllib.request.urlopen(item['url'], timeout=45).read()
import hashlib
assert hashlib.sha256(raw).hexdigest() == item['digests']['sha256']
with zipfile.ZipFile(io.BytesIO(raw)) as z: z.extractall(out)
print('FFmpeg installed in workspace:', item['filename'])
