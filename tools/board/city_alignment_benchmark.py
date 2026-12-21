"""Sequential cold-process A/B benchmark; bounded report, temporary baseline."""
import ctypes
import argparse
import json
import shutil
import subprocess
from uuid import uuid4
from pathlib import Path
from fixed_bank_build import ROOT,ENGINE

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--baseline-ref',default='2fc333c9db')
    args=parser.parse_args()
    kernel=ctypes.WinDLL('kernel32');kernel.GetCurrentProcess.restype=ctypes.c_void_p
    kernel.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(),16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(),0xff00)
    work=ROOT/'tools/board/work'
    folder=(work/('city_benchmark_'+uuid4().hex)).resolve()
    folder.mkdir()
    rows=[]
    try:
        baseline=folder/'baseline.gd'
        baseline.write_bytes(subprocess.check_output(['git','show',args.baseline_ref+':engine/godot/core/map/prepared/city_alignment.gd'],cwd=ROOT))
        for seed,group in [(34,'c7'),(34,'c8'),(34,'c_s1')]:
            pair={}
            for mode in ('old','new'):
                result=folder/'result.json';log=folder/'engine.log'
                process=subprocess.run([ENGINE,'--headless','--path',str(ROOT/'engine/godot'),
                    '--script',str(ROOT/'tools/board/city_alignment_benchmark.gd'),'--quit-after','1',
                    '--log-file',str(log),'--',mode,str(seed),group,'60000',str(baseline),str(result)],
                    cwd=ROOT,stdout=subprocess.DEVNULL,stderr=subprocess.STDOUT,creationflags=0x08000000)
                text=log.read_text(encoding='utf-8',errors='replace')
                assert result.is_file() and 'SCRIPT ERROR' not in text,text[-3000:]
                pair[mode]=json.loads(result.read_text(encoding='utf-8'))
                assert pair[mode]['complete'],'Incomplete benchmark: '+str(pair[mode])
            old,new=pair['old'],pair['new']
            assert new['valid'],new
            if old['valid']:assert old['geometry']==new['geometry'],pair
            pair['speedup']=old['ms']/max(1,new['ms'])
            rows.append(pair)
            print('CITY A/B',seed,group,'old_ms=',old['ms'],'new_ms=',new['ms'],
                  'old_valid=',old['valid'],'new_valid=',new['valid'],
                  'same_geometry=',old['geometry']==new['geometry'],flush=True)
        (work/'city_benchmark_report.json').write_text(json.dumps({'passed':True,'baseline_ref':args.baseline_ref,'rows':rows}),encoding='utf-8')
    finally:
        assert folder.parent==work.resolve() and folder.name.startswith('city_benchmark_')
        assert not any(path.stat(follow_symlinks=False).st_file_attributes & 1024 for path in folder.rglob('*'))
        shutil.rmtree(folder)

if __name__=='__main__':main()
