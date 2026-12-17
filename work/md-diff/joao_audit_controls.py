"""Negative controls for the read-only audit, never connected to the games.
Change only in-memory observations, disabling report output for these trials."""
from contextlib import redirect_stdout
import io, sys, json
from pathlib import Path
from unittest.mock import patch
import joao_audit as evaluator

def controls(md,gd):
    original=evaluator.read
    def corrupted(path):
        data=original(path)
        if path.name=='gd_cash.json': data['cash']+=1
        if path.name=='gd_goodsUp.json': data['focus_text']='鱼肉　24'
        if path.name=='gd_merchant.json': data['labels']=['每箱43金币']
        if path.name=='gd_placeOrder.json': data['manifest']['16']=9
        if path.name=='md_sailCheck.json': data['hold_raw'][3]=0
        if path.name=='gd_officer.json': data['room_cell']='(6.0, 8.0)'
        if path.name=='gd_supplyPay.json': data['water']=355
        return data
    reports=[]
    def capture(p,s,*a,**kw):
        if p.name=='audit.json': reports.append(json.loads(s))
    with patch.object(Path,'write_text',capture),redirect_stdout(io.StringIO()):
        evaluator.audit(md,gd,'nav2')
        with patch.object(evaluator,'read',corrupted):
            evaluator.audit(md,gd,'nav2')
    expected={'cash','goodsUp','merchant','placeOrder','sailCheck','officer','supplyPay'}
    if reports[0]['errors'] or {key for key,reason in reports[1]['errors']}!=expected:
        raise ValueError([r['errors'][:12] for r in reports])
    print('Clean prefix OK. Detected all altered observations:',reports[1]['errors'])

if __name__=='__main__':
    controls(Path(sys.argv[1]),Path(sys.argv[2]))
