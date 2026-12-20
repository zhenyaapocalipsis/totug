"""Sequential probes of the actual game code; bounded reports, no bulk archive."""
import argparse
import ctypes
import subprocess
import re
from uuid import uuid4
import os
import shutil
from board_runtime_audit import OUT, ROOT, read, digest, write, script_closure


def run(seed, mode, pictures, budget_ms, group='', baseline=False, seeds=None):
    folder = OUT / 'sector_inputs/frontier_sessions' / uuid4().hex
    folder.parent.mkdir(parents=True,exist_ok=True)
    folder.mkdir()
    if pictures:(ROOT/'Codex outputs/boards').mkdir(exist_ok=True)
    packet, reply = folder / 'source_0.json', folder / 'reply_0.json'
    payload = dict(seed=seed, mode=mode, pictures=pictures, budget_ms=budget_ms, group=group, baseline=baseline,
                   seeds=[2026122007,2026122008,2026122009,2026122010,2026122011])
    if mode=='runtime':payload['seeds']=[2026122007,2026122012,2026122013,2026122014,2026122015,2026122016]
    if seeds:payload['seeds']=seeds
    if mode in ('corpus','pair_corpus','zones','embedding','clearance_corpus'):
        fixtures = []
        for directory in ('tensor_runtime','independent_tensor_holdout'):
            for path in sorted((ROOT/'tools/board/fixtures'/directory).glob('4_*.json')):
                suffix = path.stem.removeprefix('4_')
                if suffix.isdigit():
                    fixtures.append(dict(path=os.path.relpath(path,OUT).replace('\\','/'),seed=int(suffix),sha256=digest(path)))
        assert len(fixtures) >= 158
        payload['fixtures'] = fixtures
    try:
        script = {'contract':'board_prepared_optimizer_contract.gd', 'corpus':'board_prepared_optimizer_corpus.gd','pair_corpus':'board_prepared_optimizer_corpus.gd','zones':'board_prepared_zone_probe.gd','embedding':'board_prepared_embedding_probe.gd','runtime':'board_prepared_runtime_probe.gd','stock':'board_prepared_stock_contract.gd','persistent_stock':'board_persistent_stock_contract.gd','seed_regression':'board_persistent_seed_regression.gd','persistent_net':'board_persistent_net_contract.gd','persistent_modes':'board_persistent_modes_contract.gd','persistent_two':'board_persistent_two_contract.gd','persistent_local':'board_persistent_local_contract.gd','bootstrap':'board_persistent_bootstrap_contract.gd','diagnostics':'board_persistent_diagnostics.gd','corner':'board_optimizer_corner_contract.gd','clearance_corpus':'board_optimizer_clearance_corpus.gd','capacity':'board_stock_capacity_contract.gd'}.get(mode,'board_prepared_optimizer_test.gd')
        sources = script_closure(ROOT/'tools/board'/script)
        if mode.startswith('persistent_') or mode in ('bootstrap','diagnostics','corner','clearance_corpus','capacity'):
            sources.update((ROOT/'engine/godot/net').glob('board_stock*.gd'))
            sources.update(ROOT/'engine/godot'/name for name in ('net/net_session.gd','scenes/ui/game_scene.gd','scenes/ui/game_screen.gd','data/board/prepared_manifest4.json'))
            if mode!='bootstrap':sources.add(ROOT/'engine/godot/data/board/prepared_stock_bootstrap.json')
        sources.add(ROOT/'tools/board/board_prepared_optimizer_test.py')
        payload['source_sha256']={path.relative_to(ROOT).as_posix():digest(path) for path in sorted(sources)}
        write(packet, payload)
        code = subprocess.run([
            'C:/godot/Godot_v4.7.2-stable_win64_console.exe', '--headless',
            *([] if mode in ('persistent_net','persistent_local') else ['--quit-after','1']), '--path', str(ROOT / 'engine/godot'),
            '--log-file', str(folder / 'engine.log'), '--script',
            'res://../../tools/board/' + script, '--',
            packet.relative_to(OUT).as_posix(), reply.relative_to(OUT).as_posix()
        ], cwd=ROOT, creationflags=0x08000000).returncode
        log = (folder / 'engine.log').read_text(encoding='utf-8', errors='replace')
        assert code == 0 and 'SCRIPT ERROR' not in log and reply.is_file(), log[-5000:]
        proof = read(reply)
        print(log[-12000:], flush=True)
        assert proof['packet_sha256'] == digest(packet) and proof['complete'], proof
        assert all(digest(ROOT/path)==expected for path,expected in payload['source_sha256'].items()), 'Probe source changed while running'
        proof['source_sha256']=payload['source_sha256']
        checkpoint = OUT / 'current_checkpoint.json'
        data = read(checkpoint) if checkpoint.is_file() else {}
        checks=mode in ('contract','corpus','pair_corpus','zones','runtime','stock','embedding','persistent_stock','seed_regression','persistent_net','persistent_modes','persistent_two','persistent_local','bootstrap','diagnostics','corner','clearance_corpus','capacity')
        record = {
            **proof, 'report_sha256': digest(reply)
        }
        if checks:
            data.setdefault('optimizer_checks',{})[mode]=record
            if mode in ('persistent_net','persistent_local'):data['optimizer_checks'][mode+'_'+(group or 'four')]=record
        else:
            probes=data.setdefault('optimizer_probes',{})
            probes[f'{seed}/{mode}/{"baseline" if baseline else "best"}']=record
            while len(probes)>64:probes.pop(next(iter(probes)))
            if mode=='full':
                trials=data.setdefault('optimizer_trials',{});old=trials.get(str(seed),{})
                if not old or tuple(proof['after'])<=tuple(old.get('after',())):trials[str(seed)]=record
                while len(trials)>32:trials.pop(next(iter(trials)))
        write(checkpoint, data)
    finally:
        # This invocation exclusively created the UUID directory. Never archive
        # transient packets or retain test profiles after their processes exit.
        target=folder.resolve();parent=(OUT/'sector_inputs/frontier_sessions').resolve()
        assert target.parent==parent and target.is_relative_to(ROOT.resolve())
        assert re.fullmatch(r'[0-9a-f]{32}',target.name)
        assert not any(path.stat(follow_symlinks=False).st_file_attributes & 1024 for path in target.rglob('*'))
        shutil.rmtree(target)


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--seed', type=int, default=2026122007)
    parser.add_argument('--mode', choices=['inspect', 'tensor', 'fan', 'pairs', 'cities', 'quick', 'full', 'contract', 'corpus','pair_corpus','zones','runtime','stock','embedding','persistent_stock','seed_regression','persistent_net','persistent_modes','persistent_two','persistent_local','bootstrap','diagnostics','corner','clearance_corpus','capacity'], default='inspect')
    parser.add_argument('--budget-ms', type=int, default=600000)
    parser.add_argument('--pictures', action='store_true')
    parser.add_argument('--group',default='')
    parser.add_argument('--baseline',action='store_true')
    parser.add_argument('--seeds',help='Comma-separated fresh four-player runtime seeds')
    args = parser.parse_args()
    kernel = ctypes.WinDLL('kernel32')
    kernel.GetCurrentProcess.restype = ctypes.c_void_p
    kernel.SetPriorityClass.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(), 16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(), 0xf000)
    seeds=[int(value) for value in args.seeds.split(',')] if args.seeds else None
    assert seeds is None or 1<=len(seeds)<=32
    run(args.seed, args.mode, args.pictures, args.budget_ms, args.group, args.baseline, seeds)
