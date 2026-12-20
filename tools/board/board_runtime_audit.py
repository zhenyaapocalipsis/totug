"""Validate the self-contained game source and the original packet provenance.

Runtime sources are maintained directly in engine/godot/core/map/prepared.
Historical source hashes describe the original bake, not external dependencies.
No generated search bank or Unity project is needed to run these checks.
"""
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT/'engine/godot'
OUT = ROOT/'tools/board/work'

def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8'))

def write(path, value):
    Path(path).write_text(json.dumps(value,ensure_ascii=False,separators=(',',':'))+'\n',encoding='utf-8')

def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream,'sha256').hexdigest()

def script_closure(start=None):
    pending=[start or PROJECT/'core/map/prepared/constructor.gd'];seen=set()
    while pending:
        path=Path(pending.pop()).resolve()
        if path in seen:continue
        assert path.is_relative_to(ROOT) and path.is_file(),path
        seen.add(path)
        text=path.read_text(encoding='utf-8')
        for ref in re.findall(r'(?:preload|load)\("(res://[^"\n]+\.gd)"',text):
            pending.append(PROJECT/ref.removeprefix('res://'))
        for ref in re.findall(r'^extends "(res://[^"\n]+\.gd)"',text,re.M):
            pending.append(PROJECT/ref.removeprefix('res://'))
    return seen

def audit():
    data=PROJECT/'data/board'
    manifest=read(data/'prepared_manifest4.json')
    for path,expected in manifest['files'].items():
        assert digest(ROOT/path)==expected,('Runtime file changed',path)
    for path,expected in manifest['runtime_geometry_source_sha256'].items():
        assert digest(PROJECT/path)==expected,path
    catalogue=read(data/'prepared_catalogue4.json')
    assert digest(data/'prepared_catalogue4.json')==manifest['catalogue_sha256']
    assert len(catalogue['families'])==672 and len(catalogue['packets'])==960
    provenance=read(ROOT/'tools/board/fixtures/original_audit_provenance.json')
    assert catalogue['inputs']==provenance['../inputs.json']
    assert catalogue['native']==provenance['native_fragments.json']
    for path,expected in catalogue['data_sources'].items():assert digest(PROJECT/path)==expected,path
    for family in catalogue['families']:
        for tag,key in family['assets'].items():
            raw=catalogue['packets'][key]
            assert hashlib.sha256(raw.encode()).hexdigest()==key
            proof=provenance[f'prefab_state_{tag}_verification.json']
            assert proof['assets'][family['key']]==key
            packet=json.loads(raw)
            assert packet['report']['complete'] and packet['report']['optimisation']['complete']
            assert packet['report']['optimisation']['stage']=='full'
    closure=script_closure()
    assert all(path.is_relative_to(PROJECT) for path in closure)
    for script in (ROOT/'tools/board').glob('*.gd'):script_closure(script)
    print('Runtime audit: 672 families, 960 byte-exact packets; all runtime hashes and tool dependencies valid.')

if __name__=='__main__':audit()
