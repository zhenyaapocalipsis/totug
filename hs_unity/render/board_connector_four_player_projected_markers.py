"""Complete accepted-pose marker cohorts for four players, one child at a time."""
import ctypes
from pathlib import Path
import subprocess
import sys
import time
from board_connector_requirements import OUT,ROOT,read,digest
from board_connector_tensor_validation import write
from board_connector_process_lock import acquire
from board_connector_resource_snapshot import Memory
from board_connector_sector_context_batch import sources
import board_connector_projected_marker_cohort as cohort


def current(family,ordinal,epoch,stamps):
    folder=OUT/'sector_inputs/joint_marker_domains/projected';stem=family+'_'+str(ordinal)
    paths=[folder/(stem+suffix) for suffix in ('.json','_verification.json','_routes.json','_routes_verification.json')]
    if not all(p.is_file() for p in paths):return None
    domain,audit,packed,seal=map(read,paths)
    if not (domain.get('complete') and domain.get('native_sources')==epoch and domain.get('checker_sources')==stamps
            and domain.get('parent_sha256')==digest(OUT/domain['parent'])
            and audit.get('complete') and audit.get('marker_domain_sha256')==digest(paths[0])
            and audit.get('original_enumerator_complete_coverage_verified') and audit.get('all_native_decisions_matched')
            and packed.get('marker_domain_sha256')==digest(paths[0]) and packed.get('marker_audit_sha256')==digest(paths[1])
            and packed.get('expanded_projection_complete_marker_domain')
            and seal.get('complete') and seal.get('archive_sha256')==digest(paths[2])
            and seal.get('alternatives_decoded_and_scored')==packed.get('approved_marker_alternatives')
            and seal.get('checker_sha256')==digest(ROOT/'hs_unity/render/board_connector_sector_marker_routes_test.gd')
            and packed.get('decoder_sha256')==digest(ROOT/'hs_unity/render/board_connector_sector_marker_routes.gd')):return None
    return dict(family=family,ordinal=ordinal,poses=len(domain['cases']),raw_placements=domain['accepted_marker_alternatives'],
                canonical_placements=packed['approved_marker_alternatives'],route_sha256=digest(paths[2]),seal_sha256=digest(paths[3]))


def main():
    from board_connector_sector_manifest import require_boundary_inventory
    require_boundary_inventory()
    k=ctypes.WinDLL('kernel32');k.GetCurrentProcess.restype=ctypes.c_void_p
    k.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t];k.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
    assert k.SetProcessAffinityMask(k.GetCurrentProcess(),0xf000) and k.SetPriorityClass(k.GetCurrentProcess(),16384)
    prefix=OUT/'sector_inputs/c8_rebound';lock=acquire(prefix/'four_player_projected_markers.lock')
    catalogue=read(prefix/'all_active_inputs/inventory.json')
    bindings=sorted((r for r in catalogue['interfaces'] if int(r['players'])==4),key=lambda row:row['jobs'])
    assert len(bindings)==30 and {r['ordinal'] for r in bindings}==set(range(30))
    epoch=sources(True);stamps=cohort.stamps()
    target=prefix/'four_player_projected_markers_progress.json';log_path=prefix/'four_player_projected_markers.log'
    state=dict(players=4,required_interfaces=30,required_cohorts=30*len(cohort.FAMILIES),completed=[],
               cpu_mask='0xf000',priority='BELOW_NORMAL',no_images=True,one_heavy_child=True,
               whole_bank_complete=False,global_compatibility_certified=False,
               scope='Complete expanded marker domains of accepted prepared family poses. Full geometric pose/sector/global optimality remains separate.')
    def run(script,args):
        memory=Memory();memory.size=ctypes.sizeof(memory)
        while True:
            assert k.GlobalMemoryStatusEx(ctypes.byref(memory))
            if memory.available>=4*1024**3:break
            state['state']='waiting_for_4_gib_available_memory';write(target,state);time.sleep(5)
        state.update(state='running',script=script,arguments=args);write(target,state)
        with log_path.open('a',encoding='utf-8') as log:
            log.write('\n'+script+' '+str(args)+'\n');log.flush()
            result=subprocess.run([sys.executable,'-B','-X','utf8',str(ROOT/'hs_unity/render'/script),*args],
                                  cwd=ROOT,stdout=log,stderr=subprocess.STDOUT,creationflags=0x08000000)
        assert result.returncode==0,(script,args,log_path)
        assert sources(True)==epoch and cohort.stamps()==stamps
    try:
        for binding in bindings:
            ordinal=binding['ordinal']
            rebuilt=False
            for family in ('ring','three','four','paired','bent'):
                verified=current(family,ordinal,epoch,stamps)
                if verified is None:
                    rebuilt=True
                    run('board_connector_sector_'+family+'_fan_compile.py',['--namespace','c8_rebound','--ordinal',str(ordinal)])
                    run('board_connector_projected_marker_cohort.py',['--family',family,'--ordinal',str(ordinal)])
                    verified=current(family,ordinal,epoch,stamps);assert verified is not None
                state['completed'].append(verified);write(target,state)
                print('PROJECTED MARKER COHORTS',len(state['completed']),'/',state['required_cohorts'],family,ordinal,flush=True)
            if rebuilt:
                run('board_connector_publish_marker_snapshot.py',[])
        state.update(state='accepted_pose_marker_domains_complete_global_optimization_pending');write(target,state)
    except BaseException as error:
        state.update(state='failed',error=str(error));write(target,state);raise


if __name__=='__main__':main()
