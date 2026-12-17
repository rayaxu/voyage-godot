"""Offline first-trip experiment. No writes to the game, ROM, or benchmark."""
from itertools import combinations
from pathlib import Path
import sys, zlib

# (premium, regular, premium units); bids are available in Nagasaki only.
RETURN_BIDS = {
    "hakata_brocade": (124,116,6),
    "joseon_cotton": (69,61,8),
    "tidore_cloves": (164,147,8),
    "banda_nutmeg": (148,134,8),
    "banda_mace": (282,259,2),
}

def trial(t, rom, tax, proposal):
    originals, extra = t.read_ports(rom)
    ports = [p for p in originals if p.name != "班达"] + extra
    n = next(p for p in ports if p.name == "长崎")
    if proposal:
        for key, values in RETURN_BIDS.items():
            assert key not in n.bids
            n.bids[key] = t.Bid(*values,48)
    for p in extra:
        p.offers = {key:(cost + cost*tax//100, stock) for key,(cost, stock) in p.offers.items()}
    rows = t.ranked(rom, combinations(ports,2))
    assert len(rows)==171
    print("tax",tax,"proposal",proposal,"best",t.describe(rom,rows[0]))
    for p in extra:
        row = next(x for x in rows if {x[2],x[3]} == {p.name,n.name})
        print(t.describe(rom,row))
        if proposal:
            assert row[4] and row[5] and row[0]/row[1] < (525 if row[1]==4 else 283)
    return rows

if __name__ == "__main__":
    sys.path.insert(0,sys.argv[1])
    import benchmark_mixed_trade as t
    t.WORKSPACE = Path(__file__).resolve().parents[2]
    rom = t.read_archive(t.ORIGINAL_ZIP, 0xe040f0da)
    assert zlib.crc32(rom) == 0xe040f0da
    for tax, plan in [(0,False),(20,False),(20,True),(0,True)]:
        trial(t,rom,tax,plan)
