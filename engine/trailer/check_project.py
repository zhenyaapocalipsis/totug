from pathlib import Path
import os, subprocess,sys
sys.stdout.reconfigure(encoding='utf-8')
HERE=Path(__file__).resolve().parent
ROOT=HERE.parents[1]
env=os.environ.copy()
env['APPDATA']=str(HERE/'work')
log=HERE/'logs/run_tests_isolated.log'
with log.open('w',encoding='utf-8') as f:
 result=subprocess.run(['C:/godot/Godot_v4.7.2-stable_win64_console.exe','--headless','--path',str(ROOT/'engine/godot'),'--script','res://tests/run_tests.gd'],env=env,cwd=ROOT,stdout=f,stderr=subprocess.STDOUT,timeout=900)
text=log.read_text(encoding='utf-8',errors='replace')
print(text[-4000:])
print('EXIT',result.returncode,'LOG',log)
raise SystemExit(result.returncode)
