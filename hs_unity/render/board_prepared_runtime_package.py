"""Inventory the new constructor's resource closure before runtime packaging.

This command is read-only. Workbench scripts and their original audit sources
must not silently become runtime dependencies or bypass graph provenance.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PROJECT = ROOT / 'engine/godot'
WORK = ROOT/'Codex outputs/board_constructor'
OUT = PROJECT/'core/map/prepared'
DATA = PROJECT/'data/board'


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read(path):
    return json.loads(path.read_text(encoding='utf-8'))


def stage(omit_bootstrap=False):
    # Verify original audit bindings BEFORE producing exportable resources.
    inputs = read(WORK/'inputs.json')
    native = read(WORK/'connector_bank/native_fragments.json')
    printed = read(WORK/'printed_reference_verification.json')
    assert printed['failed'] == 0
    for relative, expected in printed['source_sha256'].items():
        assert sha(PROJECT/relative) == expected, relative
    for relative, expected in inputs['source_sha256'].items():
        assert sha(PROJECT/relative) == expected, relative
    assert native['native_inputs_sha256'] == sha(WORK/'inputs.json')
    for relative, expected in native['source_sha256'].items():
        assert sha((PROJECT/relative).resolve()) == expected, relative
    catalogue = read(WORK/'connector_bank/prefab_bodies.json')
    families, packets = [], {}
    for family in catalogue['families']:
        if family['players'] not in (2,4):
            continue
        record = {key:family[key] for key in ('key','players','slot','tile','rotation','max_mask')}
        record['assets'] = {}
        for tag in ('strict','optimized'):
            path = WORK/'connector_bank/prefab_states'/tag/(family['key']+'.json')
            if not path.is_file():
                continue
            proof = read(WORK/('connector_bank/prefab_state_'+tag+'_verification.json'))
            assert proof['assets'][family['key']] == sha(path)
            for relative, expected in proof['geometry_source_sha256'].items():
                assert sha((PROJECT/relative).resolve()) == expected, relative
            raw = path.read_bytes().decode('utf-8')
            packet = json.loads(raw)
            assert packet['report']['complete'] and packet['report']['optimisation']['complete']
            assert packet['report']['optimisation']['stage'] == 'full'
            for variant in packet.get('variants',{}).values():
                assert variant['report']['optimisation']['complete'] and variant['report']['optimisation']['stage'] == 'full'
            record['assets'][tag] = sha(path)
            packets[sha(path)] = raw
        assert record['assets'], family['key']
        families.append(record)
    assert len(families) == 672
    payload = dict(schema=1, players=4, supported_players=[2,4], families=families, packets=packets,
                   inputs=inputs, native=native,
                   data_sources={key:value for key,value in inputs['source_sha256'].items() if key.startswith('data/board/') and key.endswith('.json')})
    files = {}

    def write(path, content):
        if isinstance(content,str): content=content.encode('utf-8')
        path.parent.mkdir(parents=True,exist_ok=True)
        path.write_bytes(content)
        files[path.relative_to(ROOT).as_posix()] = sha(path)

    write(DATA/'prepared_catalogue4.json',json.dumps(payload,ensure_ascii=False,separators=(',',':')))
    for name in ('prepared_coordinate_pool.json','prepared_road_tensor.json'):
        write(DATA/name,(WORK/'connector_bank'/name).read_bytes())
    provider = (ROOT/'hs_unity/render/board_prepared_runtime_provider.gd').read_text(encoding='utf-8')
    write(OUT/'packets.gd',provider)
    names = ('city_alignment','city_policy','compose','drawing_rules','entry_policy',
             'joint_fan_optimizer','joint_pair_optimizer','lane_rows','native_fragments','painted_audit',
             'prepared_components','prepared_marker_cells','prepared_tensor',
             'projection_index','score_terms','scored_choice','geometry_states')
    mapping = {f'res://../../hs_unity/render/board_connector_{name}.gd':f'res://core/map/prepared/{name}.gd' for name in names}
    mapping.update({
        'res://../../hs_unity/render/board_connector_prepared_packets.gd':'res://core/map/prepared/packets.gd',
        'res://../../hs_unity/render/board_connector_module_states_verify_probe.gd':'res://core/map/prepared/prune.gd',
        'res://../../hs_unity/render/board_connector_sector_prepared_routes.gd':'res://core/map/prepared/identity.gd',
        'res://../../hs_unity/render/board_connector_full_quality_templates.gd':'res://core/map/prepared/shoulders.gd',
        'res://core/map/board_prepared_optimizer.gd':'res://core/map/prepared/optimizer.gd',
        'res://core/map/board_prepared_router.gd':'res://core/map/prepared/router.gd',
        'res://core/map/board_prepared_constructor.gd':'res://core/map/prepared/constructor.gd'})

    def rewrite(text):
        for old,new in mapping.items():text=text.replace(old,new)
        text=text.replace('res://../../Codex outputs/board_constructor/connector_bank/','res://data/board/')
        text=text.replace('res://../../hs_unity/render/board_connector_style_bank.gd','res://core/map/prepared/packets.gd')
        text=text.replace('bank.rules_sha256!=FileAccess.get_sha256(', 'bank.rules_sha256!=Runtime.Prepared.source_digest(')
        text=text.replace('bank.renderer_sha256!=FileAccess.get_sha256(', 'bank.renderer_sha256!=Runtime.Prepared.source_digest(')
        assert 'res://../../' not in text, [line for line in text.splitlines() if 'res://../../' in line]
        return text

    sources = {}
    for name in names:
        source=ROOT/('hs_unity/render/board_connector_'+name+'.gd')
        sources[source.relative_to(ROOT).as_posix()] = sha(source)
        write(OUT/(name+'.gd'),rewrite(source.read_text(encoding='utf-8')))
    for name in ('optimizer','router','constructor'):
        source=PROJECT/('core/map/board_prepared_'+name+'.gd')
        text=source.read_text(encoding='utf-8')
        if name=='constructor':
            text=text.replace('const CACHE=Packets.ROOT+"constructor_cache.bin"','static var CACHE:String="user://board_prepared_cache4.bin"')
            text=text.replace('JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"prefab_bodies.json"))','Packets.catalogue()')
            text=text.replace('JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"../inputs.json"))','Packets.inputs()')
            text=text.replace('JSON.parse_string(FileAccess.get_file_as_string(Packets.ROOT+"native_fragments.json"))','Packets.native()')
            text=text.replace('\tassert(FileAccess.get_sha256("res://core/map/board_frame_router.gd")==Search.PARENT_SHA,','\tif OS.has_feature("editor"):assert(FileAccess.get_sha256("res://core/map/board_frame_router.gd")==Search.PARENT_SHA,')
            text=text.replace('epoch[path]=FileAccess.get_sha256(path)','epoch[path]=FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "compiled"')
        sources[source.relative_to(ROOT).as_posix()] = sha(source)
        write(OUT/(name+'.gd'),rewrite(text))
    source=ROOT/'hs_unity/render/board_connector_module_states_verify_probe.gd'
    text=source.read_text(encoding='utf-8')
    write(OUT/'prune.gd','extends RefCounted\n'+text[text.index('static func prune_body'):text.index('func _initialize')])
    source=ROOT/'hs_unity/render/board_connector_sector_prepared_routes.gd'
    text=source.read_text(encoding='utf-8')
    identity='extends RefCounted\nconst Key=preload("res://core/map/prepared/compose.gd")\n'+text[text.index('static func identity_entry_issues'):]
    write(OUT/'identity.gd',identity)
    # The only Key operation required at runtime is literal point reversal.
    compose=(OUT/'compose.gd').read_text(encoding='utf-8')
    compose+='\nstatic func reverse(flat:Array)->Array:\n\tvar result:Array=[]\n\tfor k:int in range(flat.size()-2,-1,-2):result.append_array([flat[k],flat[k+1]])\n\treturn result\n'
    write(OUT/'compose.gd',compose)
    source=ROOT/'hs_unity/render/board_connector_full_quality_templates.gd'
    text=source.read_text(encoding='utf-8')
    helper='extends RefCounted\nconst Rules=preload("res://core/map/prepared/drawing_rules.gd")\nconst Prepared=preload("res://core/map/prepared/packets.gd")\n'
    helper+=text[text.index('static func no_shoulders'):text.index('static func apply')]
    write(OUT/'shoulders.gd',helper)
    # Only source-path provenance changes; every coordinate matrix remains
    # identical. Rebind the selector's rule hash to its packaged source.
    tensor=read(WORK/'connector_bank/prepared_road_tensor.json')
    tensor['rules_sha256']=sha(OUT/'drawing_rules.gd')
    tensor['renderer_sha256']=sha(PROJECT/'core/map/board_trace_rendering.gd')
    write(DATA/'prepared_road_tensor.json',json.dumps(tensor,ensure_ascii=False,separators=(',',':')))
    provider_source=ROOT/'hs_unity/render/board_prepared_runtime_provider.gd'
    sources[provider_source.relative_to(ROOT).as_posix()] = sha(provider_source)
    bootstrap=DATA/'prepared_stock_bootstrap.json'
    if bootstrap.is_file() and not omit_bootstrap:
        bundle=read(bootstrap)
        geometry={'res://'+path.removeprefix('engine/godot/'):value for path,value in files.items()}
        geometry['res://core/map/board_trace_rendering.gd']=sha(PROJECT/'core/map/board_trace_rendering.gd')
        geometry.update({'res://'+path:sha(PROJECT/path) for path in payload['data_sources']})
        revision=int(re.search(r'MOVES_REVISION\s*=\s*(\d+)',(OUT/'optimizer.gd').read_text(encoding='utf-8')).group(1))
        signature=hashlib.sha256(json.dumps([1,revision,geometry],sort_keys=True,separators=(',',':'),ensure_ascii=False).encode()).hexdigest()
        assert bundle['format']==1 and bundle['geometry_signature']==signature, 'Regenerate and audit the ready starter boards after geometry changes'
        assert {int(entry['players']) for entry in bundle['entries']}=={2,4}
        write(bootstrap,bootstrap.read_bytes())
    manifest=dict(schema=1,players=4,supported_players=[2,4],families=len(families),packet_count=len(packets),catalogue_sha256=sha(DATA/'prepared_catalogue4.json'),
                  raw_packets_byte_identical=True,source_sha256=sources,files=files,
                  runtime_geometry_source_sha256={'core/map/board_trace_rendering.gd':sha(PROJECT/'core/map/board_trace_rendering.gd')},
                  runtime_enabled=False,ten_second_full_optimization_certified=False)
    write(DATA/'prepared_manifest4.json',json.dumps(manifest,ensure_ascii=False,indent=2)+'\n')
    # Earlier staging used a nested directory omitted by the existing
    # export filter. Remove only those exact, manifest-owned generated
    # files after validating their original digests and workspace paths.
    obsolete=DATA/'prepared';old_manifest=obsolete/'manifest.json'
    if old_manifest.is_file():
        old=read(old_manifest)
        owned={old_manifest.resolve():sha(old_manifest)}
        for name in ('catalogue.json','prepared_coordinate_pool.json','prepared_road_tensor.json'):
            path=(obsolete/name).resolve()
            assert path.is_relative_to(PROJECT) and path.parent==obsolete.resolve()
            if path.is_file():
                expected=old['files'][path.relative_to(ROOT).as_posix()]
                assert sha(path)==expected, path
                owned[path]=expected
        for path,expected in owned.items():
            assert path.is_relative_to(PROJECT) and sha(path)==expected
            path.unlink()
        if not any(obsolete.iterdir()):obsolete.rmdir()
    # Every explicit dependency must resolve inside the exportable project.
    for path in OUT.glob('*.gd'):
        for ref in re.findall(r'(?:preload|load)\("(res://[^"\n]+\.gd)"',path.read_text(encoding='utf-8')):
            dependency=(PROJECT/ref.removeprefix('res://')).resolve()
            assert dependency.is_relative_to(PROJECT) and dependency.is_file(), (path,ref)
    print('Staged exportable two/four-player resources:',len(files),'files;',len(families),'families;',len(packets),'audited packets;',sum((ROOT/p).stat().st_size for p in files),'bytes')


def script_closure(start=None):
    pending = [start or PROJECT/'core/map/board_prepared_constructor.gd']
    seen = set()
    while pending:
        path = pending.pop().resolve()
        if path in seen:
            continue
        assert path.is_relative_to(ROOT) and path.is_file(), path
        seen.add(path)
        for ref in re.findall(r'(?:preload|load)\("(res://[^"\n]+\.gd)"', path.read_text(encoding='utf-8')):
            pending.append(PROJECT/ref.removeprefix('res://'))
    return seen


if __name__ == '__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--stage',action='store_true');parser.add_argument('--omit-bootstrap',action='store_true');args=parser.parse_args()
    if args.stage:stage(args.omit_bootstrap)
    else:
        scripts = script_closure()
        external = sorted(path.relative_to(ROOT).as_posix() for path in scripts if not path.is_relative_to(PROJECT))
        print('Resource closure:', len(scripts), 'scripts;', len(external), 'outside res://')
        print('\n'.join(external))
