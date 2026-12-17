"""Exercise the report validator without editing any evidence or a running game."""
from pathlib import Path
from unittest.mock import patch
import sys
import opening_audit as audit

def check(base):
    audit.validate(base)
    original_open=audit.Image.open
    original_read=audit.read
    def substitute(path,*args,**kw):
        if path==base/'tap6/md_street_j.png':
            path=base/'tap6/md_rocco.png'
        return original_open(path,*args,**kw)
    def drop(path):
        data=original_read(path)
        if path==base/'strict/actions.json':
            next(r for r in data if r['id']=='right')['gd']='-'
        return data
    def drift(path):
        data=original_read(path)
        if path==base/'native/gd_street_j.json':
            data['labels']=['different dialogue']
        return data
    for change,expected in [(patch.object(audit.Image,'open',substitute),'JP reference changed at street_j'),
                            (patch.object(audit,'read',drop),'strict route right'),
                            (patch.object(audit,'read',drift),'native changed visible state street_j')]:
        with change:
            try: audit.validate(base)
            except ValueError as err:
                if expected not in str(err): raise
                print('REJECTED',err)
            else: raise RuntimeError('False positive: '+expected)

if __name__=='__main__': check(Path(sys.argv[1]))
