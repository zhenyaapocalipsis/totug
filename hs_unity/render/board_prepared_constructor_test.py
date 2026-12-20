"""One fresh four-player board, one CPU, no image or per-seed output files."""
import ctypes
import subprocess
from uuid import uuid4
from board_connector_requirements import OUT,ROOT,read,digest
from board_connector_tensor_validation import write
from board_connector_compact_store import archive_artifacts

def run():
    seed=2026122007
    while (OUT/('general_quality/4_'+str(seed)+'_input.json')).exists():seed+=1
    folder=OUT/'sector_inputs/frontier_sessions'/uuid4().hex;folder.mkdir()
    packet=folder/'source_0.json';report=folder/'reply_0.json'
    write(packet,dict(seed=seed,budget_ms=30000))
    try:
        with (folder/'engine_stdout.log').open('w',encoding='utf-8') as log:
            code=subprocess.run(['C:/godot/Godot_v4.7.2-stable_win64_console.exe','--headless','--quit-after','1',
                '--path',str(ROOT/'engine/godot'),'--log-file',str(folder/'engine.log'),'--script',
                'res://../../hs_unity/render/board_prepared_constructor_test.gd','--',
                packet.relative_to(OUT).as_posix(),report.relative_to(OUT).as_posix()],
                cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,creationflags=0x08000000).returncode
        text=(folder/'engine_stdout.log').read_text(encoding='utf-8',errors='replace')
        assert 'SCRIPT ERROR' not in text and report.is_file(),text[-5000:]
        proof=read(report);assert proof['packet_sha256']==digest(packet)
        print(proof,flush=True)
        checkpoint=OUT/'sector_inputs/c8_rebound/current_checkpoint.json';data=read(checkpoint)
        data['constructor_with_cache']={**proof,'report':report.relative_to(OUT).as_posix(),'report_sha256':digest(report)}
        write(checkpoint,data)
        assert code==0 and proof['complete'] and proof['warm_cache_hit'],proof
    finally:
        archive_artifacts([packet]+([report] if report.is_file() else []))
        for name in ('engine.log','engine_stdout.log'):
            path=folder/name
            if path.is_file():path.unlink()
        if not list(folder.iterdir()):folder.rmdir()

if __name__=='__main__':
    k=ctypes.WinDLL('kernel32');k.GetCurrentProcess.restype=ctypes.c_void_p
    k.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong];k.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    assert k.SetPriorityClass(k.GetCurrentProcess(),16384) and k.SetProcessAffinityMask(k.GetCurrentProcess(),0x8000)
    run()
