"""Resume the real auto slot after the Baltic route and check remaining stages."""
from pathlib import Path
import hashlib,json,sys
from jp_campaign_runs import prepare,play

def resume(source,folder):
    root=source.resolve()/'ali'
    save=max(root.rglob('joao-auto-*.json'),key=lambda p:json.loads(p.read_bytes())['sequence'])
    data=save.read_bytes()
    record=json.loads(data)
    assert record['game']['ali']['stage']==3 and record['game']['location']=='sea'
    assert 285<record['sea']['x']<310 and 215<record['sea']['y']<245
    prepare(folder)
    dest=folder/'ali'/save.relative_to(root)
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes(data)
    assert dest.read_bytes()==data
    (folder/'input.json').write_text(json.dumps([save.name,record['sequence'],hashlib.sha256(data).hexdigest()]),encoding='utf8')
    f=folder/'ali_full_campaign_bot_qa.gd'
    s=f.read_text('utf8')
    s=s[:s.index('func _play_campaign()')]+'''func _play_campaign() -> bool:
	if not await _press(_find_button(view, "继续自动存档"), "resume Baltic auto slot", 0):return false
	await _frames()
	if not await _speed_up() or view.game.ali.stage!=Ali.REPAY or not view.game.is_at_sea():return false
	print("RESUMED ",view.game._bank_elapsed_days," ",view.sea.ship_position())
	if not await _sail_to_port(39):return false
	return await _build_empire() and await _decoy_and_safa() and await _collection() and await _homecoming()

'''+s[s.index('func _invest('):]
    s=s[:s.index('func _build_empire()')]+'''func _build_empire() -> bool:
	if not await _allies([39,38,35,32]) or not await _voyage_to(BRISTOL):return false
'''+s[s.index('	for day in 32:',s.index('func _build_empire()')):]
    s=s[:s.index('return _expect(visited_stages')]+'''return _expect(visited_stages==range(Ali.REPAY,Ali.COMPLETE+1) and water_samples>0 and land_overlaps==0 and view.game.ali.is_complete(),"Remaining stages and homecoming")

'''+s[s.index('func _voyage_to('):]
    f.write_text(s,encoding='utf8')

if __name__=='__main__':
    source,folder,godot=map(Path,sys.argv[1:])
    resume(source,folder.resolve())
    raise SystemExit(int(not play(folder.resolve(),godot.resolve(),'ali')))
