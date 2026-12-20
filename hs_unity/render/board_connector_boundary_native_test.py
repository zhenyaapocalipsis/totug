"""Bounded independent Native replay; packets compacted, no PNG or previews."""
import copy
import ctypes
import subprocess
from uuid import uuid4
from board_connector_requirements import OUT,ROOT,read,digest
from board_connector_tensor_validation import write
from board_connector_compact_store import archive_artifacts
from board_connector_sector_context_batch import sources
from board_connector_boundary_state import describe
from board_connector_sector_joint_boundary import obligations
import board_connector_projected_workspace


def run():
    catalogue=read(OUT/'sector_inputs/c8_rebound/all_active_contexts/inventory.json')
    cases=[]
    for binding in catalogue['interfaces'][:30]:
        path=OUT/binding['proof'];assert digest(path)==binding['proof_sha256']
        shard=read(path)
        selected=list(shard['contexts'].values())
        if binding['ordinal']!=26:selected=selected[:1]
        for row in selected:
            path=OUT/row['file'];assert digest(path)==row['sha256']
            source=read(path)
            cases.append(dict(source=source,expected=[describe(source,mode) for mode in ('fixed_exterior','unresolved_exterior')]))
    # Verify an intentionally changed unknown path is ignored only in the
    # unresolved model; its full fixed geometry remains distinguishable.
    original=next(c['source'] for c in cases if obligations(c['source']['drawing'],c['source']['chain'])['pending_edges'])
    altered=copy.deepcopy(original);edge=obligations(altered['drawing'],altered['chain'])['pending_edges'][0]
    flat=altered['drawing']['traces'][edge];x,y=flat[:2]
    altered['drawing']['traces'][edge]=[x,y,x+3,y,x+3,y+3,x,y+3,x,y]+flat[2:]
    assert describe(original,'unresolved_exterior')['key']==describe(altered,'unresolved_exterior')['key']
    for source in (original,altered):
        cases.append(dict(source=source,expected=[describe(source,mode) for mode in ('fixed_exterior','unresolved_exterior')]))
    folder=OUT/'sector_inputs/frontier_sessions'/uuid4().hex;folder.mkdir()
    packet=folder/'source_0.json';report=folder/'reply_0.json'
    script=ROOT/'hs_unity/render/board_connector_boundary_state_test.gd'
    epoch=sources(True);checker_sha=digest(script)
    descriptor_sha=digest(ROOT/'hs_unity/render/board_connector_boundary_state.py')
    write(packet,dict(cases=cases))
    try:
        with (folder/'engine_stdout.log').open('w',encoding='utf-8') as log:
            result=subprocess.run(['C:/godot/Godot_v4.7.2-stable_win64_console.exe','--headless','--quit-after','1',
                '--path',str(ROOT/'engine/godot'),'--log-file',str(folder/'engine.log'),
                '--script','res://../../hs_unity/render/'+script.name,'--',
                packet.relative_to(OUT).as_posix(),report.relative_to(OUT).as_posix()],
                cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,creationflags=0x08000000)
        text=(folder/'engine_stdout.log').read_text(encoding='utf-8',errors='replace')
        assert result.returncode==0 and 'SCRIPT ERROR' not in text and report.is_file(),text[-5000:]
        checked=read(report)
        assert checked['complete'] and checked['packet_sha256']==digest(packet)
        assert checked['native_sources']==epoch and checked['checker_sha256']==checker_sha==digest(script)
        assert descriptor_sha==digest(ROOT/'hs_unity/render/board_connector_boundary_state.py')
        assert checked['checked_descriptors']==2*len(cases) and checked['repeated_keys_checked']>0
        checked.update(packet=packet.relative_to(OUT).as_posix(),report=report.relative_to(OUT).as_posix(),
                       report_sha256=digest(report),python_descriptor_sha256=descriptor_sha)
        target=OUT/'sector_inputs/c8_rebound/current_checkpoint.json';state=read(target)
        state['boundary_inventory_correction']['native_key_verification']=checked
        write(target,state)
        print(text.split('WARNING')[0].strip(),flush=True)
    finally:
        archive_artifacts([packet]+([report] if report.is_file() else []))
        for name in ('engine.log','engine_stdout.log'):
            path=folder/name
            if path.is_file():path.unlink()
        if not list(folder.iterdir()):folder.rmdir()


if __name__=='__main__':
    kernel=ctypes.WinDLL('kernel32');kernel.GetCurrentProcess.restype=ctypes.c_void_p
    kernel.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(),16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(),0x8000)
    run()
