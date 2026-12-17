"""Run from this directory with python 验证年鉴.py <Godot console executable>. Requires Pillow and Node."""
from pathlib import Path
import json,sys,tempfile,subprocess,shutil
from collections import deque
from PIL import Image
HERE=Path(__file__).resolve().parent
SRC=HERE.parents[1]/'voyage-catalog'
def read(p):
    return json.loads(p.read_text(encoding='utf-8-sig'))
def verify():
    pack=read(HERE/'八国商会.json')
    registry=read(HERE/'商会海区.json')
    original=read(SRC/'data/adventure_ports.json')
    portrows={p['id']:p for a in registry for p in a['ports']}
    assert all(portrows[p['id']]['name']==p['name'] for p in original if not p['supply'])
    assert sum(p['supply'] for p in original)==30
    taken=[tuple(p['berth']) for p in read(SRC/'data/md_harbors.json')]+[(p['x'],p['y']) for p in original]
    w,h=2160,1080
    with Image.open(SRC/'data/world_sea_tiles.png') as terrain:
        assert terrain.size==(w,h)
        water=bytearray(x<128 for x in terrain.convert('RGB').tobytes()[::3])
    fit=bytearray(water[i]&water[i+1]&water[i+w]&water[i+w+1] for i in range(len(water)-w-1))+bytearray(w+1)
    for i in range(w-1,w*(h-1),w):
        fit[i]=water[i]&water[i+1-w]&water[i+w]&water[i+1]
    root=358*w+118
    assert fit[root]
    queue=deque([root]);fit[root]=2
    while queue:
        i=queue.popleft()
        for j in (i-1 if i%w else i+w-1,i+1 if i%w<w-1 else i-w+1,i+w,i-w):
            if 0<=j<len(fit) and fit[j]==1:
                fit[j]=2
                queue.append(j)
    for p in pack['ports']:
        x,y=p['berth'];dx,dy=p['exit_delta']
        assert min(max(abs(x-a),abs(y-b)) for a,b in taken)>=7,p['name']
        assert all(fit[(y+t*dy)*w+x+t*dx]==2 for t in range(5)),p['name']
        taken.append((x,y))
    print('Berths OK:',len(pack['ports']))
    coords={p['id']:p['berth'] for p in read(SRC/'data/md_harbors.json')+pack['ports']}
    routes=read(HERE/'商会航路.json')
    assert len(routes)==14 and sum(len(r['lanes']) for r in routes)==53
    for idx,r in enumerate(routes):
        assert r['zone']==idx
        for lane in r['lanes']:
            pts=lane['path']
            assert pts[0]==coords[r['hub_id']] and pts[-1]==coords[lane['id']]
            assert len(pts)==lane['distance']+1 and all(fit[y*w+x]==2 for x,y in pts)
            assert all(abs(x-a)+abs(y-b)==1 for (x,y),(a,b) in zip(pts,pts[1:]))
    print('LANES_OK 14 regions / 53 lanes')
    for check in ['商会年鉴自检.cjs','海区商报自检.cjs','船期自检.cjs']:
        subprocess.run(['node',str(HERE/check)],check=True)
    with tempfile.TemporaryDirectory(prefix='voyage_catalog_check_') as tmp:
        base=Path(tmp)
        (base/'project.godot').write_text('config_version=5\n[application]\nconfig/name="Guild check"\n',encoding='utf8')
        (base/'data').mkdir()
        for n in ['regional_ships.gd','data/regional_hulls.json','tavern_roster.gd','shipyard.gd','port_market.gd','data/expansion.json','data/native_shipyard.json','data/native_weather.json']:
            shutil.copyfile(SRC/n,base/n)
        for n in ['regional_check.gd','fleet_check.gd','guild_portraits.gd','商会头像.png','guild_check.gd','guild_rules.gd','八国商会.json','商会海区.json','season_check.gd','guild_season.gd','商会航路.json']:
            shutil.copyfile(HERE/n,base/n)
        source=(SRC/'uw2_core/sea/sea_voyage.gd').read_text(encoding='utf-8-sig')
        fn=source[source.index('static func _ship_speed('):].split('\n\n')[0]
        (base/'reference9.gd').write_text('extends RefCounted\nstatic var weather: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/native_weather.json"))\n'+fn.replace('Catalog.WEATHER.data.', 'weather.')+'\n',encoding='utf8')
        shutil.copyfile(SRC/'jp_battle_damage.gd',base/'jp_battle_damage.gd')
        runtime=read(SRC/'data/regional_hulls.json')
        assert all(pack[k]==runtime[k] for k in ['hulls','variants'])
        for script,ok in [('regional_check.gd','REGIONAL_OK'),('fleet_check.gd','PORTRAITS_OK'),('guild_check.gd','GUILD_OK'),('season_check.gd','SEASON_OK')]:
            result=subprocess.run([sys.argv[1] if len(sys.argv)>1 else 'godot','--headless','--path',tmp,'--log-file',str(base/'run.log'),'--quit-after','2','--script','res://'+script],capture_output=True,timeout=45)
            log=(result.stdout+result.stderr).decode('utf8',errors='replace')
            print(log)
            if result.returncode or ok not in log or 'SCRIPT ERROR' in log:
                raise SystemExit(1)
        subprocess.run(['node',str(HERE/'八国船期自检.cjs'),str(base/'season_report.json')],check=True)
if __name__=='__main__':
    verify()
