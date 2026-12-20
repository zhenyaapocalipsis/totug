"""Sequential native optimizer probe; four CPUs, reusable previews, archived proof."""
import argparse
import ctypes
import subprocess
from uuid import uuid4
from board_connector_requirements import OUT, ROOT, read, digest
from board_connector_tensor_validation import write
from board_connector_compact_store import archive_artifacts


def run(seed, mode, pictures, budget_ms):
    folder = OUT / 'sector_inputs/frontier_sessions' / uuid4().hex
    folder.mkdir()
    packet, reply = folder / 'source_0.json', folder / 'reply_0.json'
    payload = dict(seed=seed, mode=mode, pictures=pictures, budget_ms=budget_ms,
                   seeds=[2026122007,2026122008,2026122009,2026122010,2026122011])
    if mode == 'corpus':
        fixtures = []
        for directory in ('tensor_runtime','independent_tensor_holdout'):
            for path in sorted((OUT/directory).glob('4_*.json')):
                suffix = path.stem.removeprefix('4_')
                if suffix.isdigit():
                    fixtures.append(dict(path=path.relative_to(OUT).as_posix(),seed=int(suffix),sha256=digest(path)))
        assert len(fixtures) >= 158
        payload['fixtures'] = fixtures
    write(packet, payload)
    try:
        script = {'contract':'board_prepared_optimizer_contract.gd', 'corpus':'board_prepared_optimizer_corpus.gd'}.get(mode,'board_prepared_optimizer_test.gd')
        code = subprocess.run([
            'C:/godot/Godot_v4.7.2-stable_win64_console.exe', '--headless',
            '--quit-after', '1', '--path', str(ROOT / 'engine/godot'),
            '--log-file', str(folder / 'engine.log'), '--script',
            'res://../../hs_unity/render/' + script, '--',
            packet.relative_to(OUT).as_posix(), reply.relative_to(OUT).as_posix()
        ], cwd=ROOT, creationflags=0x08000000).returncode
        log = (folder / 'engine.log').read_text(encoding='utf-8', errors='replace')
        assert code == 0 and 'SCRIPT ERROR' not in log and reply.is_file(), log[-5000:]
        proof = read(reply)
        print(log[-12000:], flush=True)
        assert proof['packet_sha256'] == digest(packet) and proof['complete'], proof
        checkpoint = OUT / 'sector_inputs/c8_rebound/current_checkpoint.json'
        data = read(checkpoint)
        target = data.setdefault('optimizer_checks' if mode in ('contract','corpus') else 'optimizer_trials', {})
        target[mode if mode in ('contract','corpus') else str(seed)] = {
            **proof, 'report': reply.relative_to(OUT).as_posix(), 'report_sha256': digest(reply)
        }
        write(checkpoint, data)
    finally:
        archive_artifacts([packet] + ([reply] if reply.is_file() else []))
        for name in ('engine.log',):
            path = folder / name
            if path.is_file(): path.unlink()
        if not list(folder.iterdir()): folder.rmdir()


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--seed', type=int, default=2026122007)
    parser.add_argument('--mode', choices=['inspect', 'tensor', 'fan', 'cities', 'full', 'contract', 'corpus'], default='inspect')
    parser.add_argument('--budget-ms', type=int, default=600000)
    parser.add_argument('--pictures', action='store_true')
    args = parser.parse_args()
    kernel = ctypes.WinDLL('kernel32')
    kernel.GetCurrentProcess.restype = ctypes.c_void_p
    kernel.SetPriorityClass.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(), 16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(), 0xf000)
    run(args.seed, args.mode, args.pictures, args.budget_ms)
