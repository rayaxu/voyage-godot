"""Compare JP month-end table changes with the game calendar, without forcing a season in Godot."""
from jp_rule_oracle import runner, initial, call, put, closing
from jp_weather_chain import chain
from pathlib import Path
import sys,json

def calendar_cases():
    # All six unmodified May starts at first departure have $FFA460 = $C5320.
    with closing(runner()) as p:
        p.run(2)
        m=initial()
        put(m,0xa460,0xc5320)
        for i in range(4,24):
            month=i%12+1
            year=1522+i//12
            current=int.from_bytes(m[0xa460:0xa464],"big")
            if current not in (0xc515e,0xc5320):raise ValueError(current)
            for sector in (121,151,152):
                # chain uses 4 and 10 as selectors for the two native tables.
                args,obs=chain(p,sector,4 if current==0xc515e else 10,123456+i*7+sector,45,0,False,False)
                args[2]=month
                args.append(year)
                yield [args,obs]
            m[0xaa25]=month-1
            m=call(p,m,[(0x2ea50,[])])

if __name__=="__main__":
    Path(sys.argv[1]).write_text(json.dumps(list(calendar_cases())),encoding="utf8")
