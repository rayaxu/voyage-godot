"""Read the deployed fleets before contact. Preserve native ship order, including ties."""
from pathlib import Path
import sys,json,struct
from jp_rule_oracle import swapped

def cases(base):
    for folder,save,slot,after in [
        ('otto-research','pursuit-real-setup-script',18,'pursuit-victory-closed'),
        ('otto-research','gate-4-1-1-p29-s6-f30000-r3',15,None),
        ('otto-research','armada-confirmed-aftermath-2',16,None),
        ('otto-research','appointment-sea-18',60,None),
        ('catalina-opening-qa','chase-one-step-12',15,None),
        ('catalina-opening-qa','second-pursuit-0',16,None),
        ('catalina-opening-qa','catalina-perot-contact-0',60,'after-perot-actual-port'),
        ('catalina-opening-qa','catalina-ottoman-contact-0',25,None),
        ('catalina-opening-qa','catalina-finale-battle-0',65,'catalina-finale-win-10')]:
        def ram(name):
            blob=(base/folder/(name+'.state')).read_bytes()
            assert blob[:16]==b'GENPLUS-GX 1.7.6'
            return swapped(blob[16:65552])
        m=ram(save)
        a=0x17d2+slot*144
        if folder.startswith("otto") and slot in (15,16):
            assert struct.unpack_from(">HH",m,a)==((163,296) if slot==15 else (1894,542))
        elif slot in (15,16):
            # Use both live tactical ship pointers before any crew losses.
            player=struct.unpack_from(">H",m,0x8ffe)[0]
            pointers=[struct.unpack_from(">H",m,addr+6)[0]-44 for addr in (0xd430,0xd570)]
            assert pointers==([player,a] if slot==15 else [a,player])
        ships=[]
        for i in range(a+44,a+144,10):
            if m[i+8]&48==16:
                ships.append([int.from_bytes(m[i:i+2],'big'),m[i+2],m[i+3],m[i+6],m[i+8]&7])
        lead=max(range(len(ships)),key=lambda i:ships[i][2])
        ships.insert(0,ships.pop(lead))
        cash=lambda mem:struct.unpack_from(">I",mem,0x678)[0]
        award=(struct.unpack_from(">H",m,a+36)[0]+1)*100
        if after:
            assert cash(ram(after))-cash(m)==award
        assert m[a+29]==255
        yield [folder.startswith("otto"),slot,ships,award,m[a+26],bool(after)]

if __name__=="__main__":
    Path(sys.argv[2]).write_text(json.dumps(list(cases(Path(sys.argv[1])))),encoding='utf8')
