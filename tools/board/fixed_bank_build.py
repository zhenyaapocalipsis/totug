"""Offline publisher: five independent queues share eight logical CPUs."""
import ctypes
import json
import subprocess
import time
from threading import Lock
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
WORK=ROOT/'tools/board/work/fixed_bank'
BANK=ROOT/'engine/godot/data/board/fixed_bank'
ENGINE='C:/godot/Godot_v4.7.2-stable_win64_console.exe'
QUOTA=1
TARGET=8*QUOTA
RUNNING={}
RUN_LOCK=Lock()
STOP_REQUESTS={}
JOBS={**{f'4_{center}':(4,center) for center in ('A1','A2','A3','A9')},'2':(2,'')}

def accepted_groups(data,players,center):
    return {key:value for key,value in data['groups'].items()
            if (key==f'{players}/{center}' if center else key.startswith(f'{players}/'))}

def health(active,heartbeat_age,now,worker_started=0):
    """CPU usage alone is not progress. Enforce the announced attempt deadline."""
    if worker_started and active.get('started_unix',0)<worker_started:return 'initializing'
    if active.get('blocked'):return 'blocked'
    if active.get('started_unix') and now>active['started_unix']+active.get('budget_ms',0)/1000+120:
        return 'deadline_exceeded'
    if heartbeat_age is not None and heartbeat_age>120:return 'heartbeat_delayed'
    return 'running'

def worker(job):
    players,center=JOBS[job] if job else (0,'')
    folder=WORK/str(job) if job else WORK
    folder.mkdir(parents=True,exist_ok=True)
    for path in ([] if center else WORK.glob(f'draft_{players}_*.bin')):
        target=folder/path.name
        assert path.resolve().parent==WORK.resolve() and target.resolve().parent==folder.resolve()
        if not target.exists():path.rename(target)
    command=[ENGINE,'--headless','--path',str(ROOT/'engine/godot'),
             '--log-file',str(folder/'engine.log'),'--script',
             str(ROOT/'tools/board/fixed_bank_build.gd'),'--quit-after','1',
             '--',str(folder),str(BANK),str(players),center]
    with (folder/'worker.log').open('w',encoding='utf-8') as log:
        process=subprocess.Popen(command,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                 text=True,encoding='utf-8',errors='replace',cwd=ROOT,
                                 creationflags=0x08000000)
        process.bank_started=time.time()
        with RUN_LOCK:RUNNING[job]=process
        try:
            for line in process.stdout:
                if log.tell()>1024*1024:log.seek(0);log.truncate()
                log.write(line);log.flush()
            return process.wait()
        except BaseException:
            (WORK/'STOP').touch()
            process.wait()
            raise
        finally:
            with RUN_LOCK:RUNNING.pop(job,None)

def progress():
    groups={};active={};ready=0;workers={};now=time.time()
    with RUN_LOCK:processes=RUNNING.copy()
    for job,(players,center) in JOBS.items():
        path=WORK/job/'progress.json'
        try:data=json.loads(path.read_text(encoding='utf-8'))
        except (OSError,ValueError):continue
        ready+=data['ready']
        groups.update(accepted_groups(data,players,center))
        active[job]=data.get('active',{})
        heartbeat=path.parent/'heartbeat.json'
        age=now-heartbeat.stat().st_mtime if heartbeat.exists() else None
        process=processes.get(job)
        if process is not None and heartbeat.exists() and heartbeat.stat().st_mtime<process.bank_started:age=None
        state=health(active[job],age,now,process.bank_started if process else 0)
        if process is None:state='finished' if data.get('complete') else 'not_running'
        if process is not None and process.poll() is not None:state='exited'
        workers[job]=dict(state=state,heartbeat_age_seconds=round(age,1) if age is not None else None,
                                   pid=process.pid if process else None)
        if state=='deadline_exceeded' and process is not None and process.poll() is None:
            (path.parent/'STOP').touch()
            requested=STOP_REQUESTS.setdefault(job,now)
            if now-requested>120:
                # Only this publisher's still-owned process and descendants.
                # The last completed checkpoint and every ready board survive.
                subprocess.run(['taskkill','/PID',str(process.pid),'/T','/F'],
                               stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,
                               creationflags=0x08000000)
                workers[job]['state']='terminated_after_deadline'
    pending=WORK/'progress.json.pending'
    pending.write_text(json.dumps(dict(ready=ready,target=TARGET,groups=groups,active=active,
                                    workers=workers,saved_files=len(list(BANK.glob('[24]_*.json'))),
                                    complete=ready==TARGET)),encoding='utf-8')
    pending.replace(WORK/'progress.json')

def main():
    kernel=ctypes.WinDLL('kernel32')
    kernel.GetCurrentProcess.restype=ctypes.c_void_p
    kernel.SetPriorityClass.argtypes=[ctypes.c_void_p,ctypes.c_ulong]
    kernel.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    assert kernel.SetPriorityClass(kernel.GetCurrentProcess(),16384)
    assert kernel.SetProcessAffinityMask(kernel.GetCurrentProcess(),0xff00)
    WORK.mkdir(parents=True,exist_ok=True)
    import msvcrt
    with (WORK/'publisher.lock').open('a+b') as lock:
        lock.seek(0);lock.write(b'0');lock.flush();lock.seek(0)
        msvcrt.locking(lock.fileno(),msvcrt.LK_NBLCK,1)
        with ThreadPoolExecutor(max_workers=5) as pool:
            futures=[pool.submit(worker,job) for job in JOBS]
            try:
                while not all(job.done() for job in futures):
                    progress();time.sleep(5)
                codes=[job.result() for job in futures]
            except BaseException:
                (WORK/'STOP').touch()
                raise
        progress()
        if any(codes):raise SystemExit(max(codes))
        if (WORK/'STOP').exists():return
        if json.loads((WORK/'progress.json').read_text(encoding='utf-8'))['ready']!=TARGET:
            raise SystemExit('Workers stopped before the bank was complete; inspect progress.json')
        if worker(0):raise SystemExit(1)
        # Keep future expansion candidates outside the exported game bank.
        manifest=json.loads((BANK/'manifest.json').read_text(encoding='utf-8'))
        selected={row['file'] for row in manifest['entries']}
        reserve=(WORK/'reserve').resolve();reserve.mkdir(exist_ok=True)
        assert reserve.parent==WORK.resolve() and BANK.resolve().is_relative_to(ROOT.resolve())
        for path in BANK.glob('[24]_*.json'):
            target=reserve/path.name
            assert path.resolve().parent==BANK.resolve() and target.resolve().parent==reserve
            assert not path.stat(follow_symlinks=False).st_file_attributes & 1024
            if path.name not in selected:
                if target.exists():raise RuntimeError('Reserve destination already exists: '+str(target))
                path.rename(target)
        with (WORK/'audit.log').open('w',encoding='utf-8') as log:
            code=subprocess.call([ENGINE,'--headless','--path',str(ROOT/'engine/godot'),
                 '--log-file',str(WORK/'audit-engine.log'),'--script',
                 str(ROOT/'tools/board/fixed_bank_audit.gd')],cwd=ROOT,
                 stdout=log,stderr=subprocess.STDOUT,creationflags=0x08000000)
        text=(WORK/'audit.log').read_text(encoding='utf-8',errors='replace')
        valid=code==0 and f'FIXED BANK FULL AUDIT boards={TARGET} failures=0' in text and 'SCRIPT ERROR' not in text
        (WORK/'validation.json').write_text(json.dumps(dict(passed=valid,boards=TARGET)),encoding='utf-8')
        if not valid:raise SystemExit(1)

if __name__=='__main__':main()
