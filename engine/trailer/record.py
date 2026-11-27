from pathlib import Path
import subprocess, os, sys, json
sys.stdout.reconfigure(encoding='utf-8')
ROOT = Path(__file__).resolve().parents[2]
OUT = Path(__file__).resolve().parent
for d in ['raw', 'work', 'logs', 'stills']: (OUT/d).mkdir(exist_ok=True)
GODOT = Path('C:/godot/Godot_v4.7.2-stable_win64_console.exe')
env=os.environ.copy()
env['APPDATA']=str(OUT/'work')
shots = {
 'dragon': ['--scenario=hs_dragon', '--duration=11'],
 'board': ['--scenario=control', '--players=4'],
 'kill': ['--scenario=kill'],
 'newera': ['--kind=newera'],
 'bots': ['--kind=bots'],
 'ban': ['--scenario=ban_lobby'],
 'collection': ['--kind=collection'],
 'loot': ['--kind=loot'],
 'shop': ['--scenario=shop'],
 'profile': ['--scenario=profile'],
 'stats': ['--scenario=profile_stats'],
 'chat': ['--scenario=chat_wheel'],
 'online': ['--kind=online'],
 'modes': ['--kind=modes'],
 'tutorial': ['--kind=tutorial'],
 'finish': ['--scenario=game_over_rated', '--players=4'],
 'rath': ['--scenario=hs_play', '--card=48425'],
 'cthulhu': ['--scenario=hs_play', '--card=50004'],
 'cards': ['--kind=cards'],
 'replay': ['--kind=replay'],
 'graphs': ['--kind=graphs'],
}
force='--force' in sys.argv
names = [x for x in sys.argv[1:] if x != '--force'] or list(shots)
check = subprocess.run([str(GODOT), '--headless', '--path', str(ROOT/'engine/godot'), '--script', 'res://tools/trailer_capture.gd', '--check-only'], cwd=ROOT, env=env, capture_output=True, timeout=60)
(OUT/'logs'/'compile.log').write_bytes(check.stdout+check.stderr)
if check.returncode or b'SCRIPT ERROR' in check.stdout+check.stderr:
 print((check.stdout+check.stderr).decode('utf-8', errors='replace'))
 raise SystemExit('Capture script validation failed')
for name in names:
 target=OUT/'raw'/f'{name}.avi'
 if not force and target.exists() and target.stat().st_size>100000 and 'TRAILER_CAPTURE_OK' in (OUT/'logs'/f'{name}.log').read_text(encoding='utf-8', errors='replace'):
  print('EXISTS', name, flush=True); continue
 args=[str(GODOT),'--path',str(ROOT/'engine/godot'),'--rendering-method','gl_compatibility','--resolution','960x540','--windowed','--fixed-fps','30','--write-movie',str(target),'--script','res://tools/trailer_capture.gd','--']+shots[name]
 print('RECORD', name, flush=True)
 with (OUT/'logs'/f'{name}.log').open('w',encoding='utf-8') as f:
  p=subprocess.run(args, cwd=ROOT, env=env, stdout=f, stderr=subprocess.STDOUT, timeout=240)
 log=(OUT/'logs'/f'{name}.log').read_text(encoding='utf-8', errors='replace')
 print('RESULT',name,p.returncode,log[-1000:],flush=True)
 if p.returncode or 'TRAILER_CAPTURE_OK' not in log or 'SCRIPT ERROR:' in log: raise SystemExit('Capture failed: '+name)
