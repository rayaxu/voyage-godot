"""Controlled JP surrender settlement. Arguments: private probes directory, output JSON.
Only move the enemy flagship to the adjacent hex and reduce its crew to one
after contact. The two Armada setups use the co-location experiment.
No edits to the treasury, fleet purse, settlement code, or battle outcome.
"""
from jp_armada_contact import p,q,word,go,base,root,addr
from pathlib import Path
import json,sys

def press(button,wait=110):
    q.press(button)
    p.run(wait)

def cash():
    return word(0x678)*65536+word(0x67a)

def probe(otto,slot,save):
    if save:
        folder=root if otto else base/'catalina-opening-qa'
        p.restore(folder/(save+'.state'))
    else:
        contact=go(2,[],0) if slot==15 else go(4,[15],0)
        assert contact[4]==[slot,30]
        p.run(800)
        for _ in range(12):
            if word(0xa9c6)==0xd570:break
            press('md_c',130)
        p.run(100)
    lead,player=word(0x745a),word(0x7468)
    if not otto and slot!=16:lead,player=player,lead
    assert word(0xa9c6)==player
    ship=word(lead+6)
    assert addr(slot)+44<=ship<addr(slot)+144 and (ship-addr(slot)-44)%10==0
    before=cash()
    original=[word(lead+8),word(ship)]
    target=word(player+8)-32
    q.word(lead+8).value=target
    q.word(ship).value=1
    if otto and slot==60:
        for key in ['md_b','up','up']:press(key)
    elif otto and slot==16:
        press('md_b')
        press('md_b')
    for key in ['right','md_c','up','md_c','right','md_c','md_c']:press(key)
    for _ in range(12):
        if cash()!=before:break
        press('md_c',185 if otto else 225)
    print(otto,slot,before,cash(),flush=True)
    assert cash()>before
    return dict(otto=otto,slot=slot,before=before,after=cash(),ship=ship,
                original=original,controlled=[target,1],source=save or 'guild contact')

try:
    rows=[probe(*case) for case in [
        (False,15,'chase-one-step-5'),(False,16,'second-pursuit-2'),
        (False,25,'ottoman-native-stage-9'),(True,60,'final-duel-ready'),
        (True,15,None),(True,16,None)]]
    Path(sys.argv[2]).write_text(json.dumps(rows,indent=2),encoding='utf8')
finally:
    p.close()
