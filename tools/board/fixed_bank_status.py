"""Read-only bank progress, proof revisions, timing and host headroom."""
import collections
import ctypes
import json
import time
from fixed_bank_build import WORK,BANK,JOBS

def main():
    print('PROGRESS', (WORK/'progress.json').read_text(encoding='utf-8'))
    revisions=collections.Counter();counts=collections.Counter();stages=collections.Counter()
    durations=[]
    by_players=collections.defaultdict(collections.Counter)
    sizes=collections.defaultdict(list)
    for path in BANK.glob('[24]_*.json'):
        entry=json.loads(path.read_text(encoding='utf-8'))
        proof=entry['schematic'].get('prepared_optimization',{})
        revision=int(proof.get('moves_revision',0));revisions[revision]+=1
        if revision==4 and proof.get('settled'):
            counts[int(entry['players'])]+=1;durations.append(proof.get('ms',0))
            for stage in proof.get('stage_reports',[]):
                stages[stage['stage']]+=stage.get('ms',0)
                by_players[int(entry['players'])][stage['stage']]+=stage.get('ms',0)
            drawing=entry['schematic']
            sizes[int(entry['players'])].append((len(drawing['sites']),len(drawing['rings']),len(drawing['traces'])))
    print('PROOF_REVISIONS',dict(revisions),'REV4_SETTLED',dict(counts))
    print('STAGE_MS',dict(stages),'VALIDATED_PASS_MS',sorted(durations))
    for players,times in sorted(by_players.items()):
        total=sum(times.values())
        print('PLAYER_PROFILE',players,'STAGE_MS',dict(times),'CITY_PERCENT',round(100*times['cities']/total,1) if total else 0,'SAMPLE_NODE_EDGE_COUNTS',sizes[players][:3])
    for job in JOBS:
        path=WORK/job/'worker.log'
        if not path.exists():continue
        print('WORKER',job,'LOG_AGE',round(time.time()-path.stat().st_mtime,1))
        print(path.read_text(encoding='utf-8',errors='replace')[-1600:])
    class Memory(ctypes.Structure):
        _fields_=[('length',ctypes.c_ulong),('load',ctypes.c_ulong)]+[(name,ctypes.c_ulonglong) for name in ('total','available','page_total','page_available','virtual_total','virtual_available','extended')]
    memory=Memory();memory.length=ctypes.sizeof(memory)
    if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(memory)):
        print('RAM_GIB',dict(total=round(memory.total/2**30,1),available=round(memory.available/2**30,1)))
    print('LOGICAL_CPUS',ctypes.windll.kernel32.GetActiveProcessorCount(0xffff))

if __name__=='__main__':main()
