"""Read-only committed dependency audit before deploying the board release."""
import json
import subprocess
from pathlib import Path
from board_runtime_audit import ROOT, PROJECT, script_closure

tracked=set(subprocess.check_output(['git','ls-files','-z'],cwd=ROOT).decode().split('\0'))
starts=[PROJECT/'scenes/launcher.gd',PROJECT/'scenes/ui/game_scene.gd',PROJECT/'scenes/ui/game_screen.gd']
closure=set()
for path in starts:closure.update(script_closure(path))
# Autoloads and class_name scripts can be used without literal preload.
for path in PROJECT.rglob('*.gd'):
    if '.godot' in path.parts:continue
    text=path.read_text(encoding='utf-8-sig')
    if any(line.startswith('class_name ') for line in text.splitlines()):closure.update(script_closure(path))
missing=sorted(str(p.relative_to(ROOT)).replace('\\','/') for p in closure if str(p.relative_to(ROOT)).replace('\\','/') not in tracked)
print('Untracked referenced scripts:',len(missing))
print('\n'.join(missing))
(ROOT/'engine/build').mkdir(exist_ok=True)
(ROOT/'engine/build/release_source_paths.json').write_text(json.dumps([p for p in missing if p!='engine/godot/build_info.gd']),encoding='utf-8')
print('Dirty source (excluding graphics):')
print(subprocess.check_output(['git','diff','--name-only','--','engine/godot/core','engine/godot/net','engine/godot/scenes','engine/godot/data'],cwd=ROOT).decode())
