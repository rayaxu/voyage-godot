"""Run locally on Windows. The output directory must not exist yet."""
import os
from pathlib import Path
import subprocess
import sys

def main():
    root=Path(sys.argv[1]).resolve()
    root.mkdir(parents=True,exist_ok=False)
    here=Path(__file__).resolve().parent
    env=dict(os.environ,PAD_VERBOSE="1",PYTHONDONTWRITEBYTECODE="1")
    for name,args in [('native',['--only','gd','--native']),('strict',['--pad-only']),
                      ('tap6',[]),('tap4',['--hold','4']),('tap8',['--hold','8'])]:
        with (root/(name+'.log')).open('w',encoding='utf8') as log:
            run=subprocess.run([sys.executable,here/'opening_compare.py',root/name,*args],
                               env=env,stdout=log,stderr=subprocess.STDOUT)
        if run.returncode:
            print('Capture failed. Inspect', root/(name+'.log'))
            return 2
    result=subprocess.run([sys.executable,here/'opening_audit.py',root],env=env)
    if result.returncode!=1 or not (root/'findings.json').exists(): return 2
    if subprocess.run([sys.executable,here/'opening_controls.py',root],env=env).returncode: return 2
    print('Results:',root/'index.html')
    return 1

if __name__=='__main__': sys.exit(main())
