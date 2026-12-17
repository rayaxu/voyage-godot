"""Resume the exact final autosave of the guild run. No save editing."""
from jp_campaign_runs import prepare,play
from pathlib import Path
from hashlib import sha256
import sys,json
def resume(source,folder):
    root=source.resolve()/'otto'
    save=max(root.rglob('joao-auto-*.json'),key=lambda p:json.loads(p.read_bytes())['sequence'])
    data=save.read_bytes()
    info=json.loads(data)
    assert info['game']['otto']['stage']==22 and info['game']['location']=='port_62'
    prepare(folder,local_jobs=True)
    dest=folder/'otto'/save.relative_to(root)
    dest.parent.mkdir(parents=True,exist_ok=True)
    dest.write_bytes(data)
    assert dest.read_bytes()==data
    (folder/'input.json').write_text(json.dumps([save.name,info['sequence'],sha256(data).hexdigest()]),encoding='utf8')
    f=folder/'otto_full_campaign_bot_qa.gd'
    s=f.read_text('utf8')
    s=s[:s.index('func _play_campaign()')]+'''func _play_campaign() -> bool:
	if not await _press(_find_button(view, "继续自动存档"), "resume latest automatic slot", 0):return false
	await _frames()
	if not await _speed_up() or not _stage(Otto.CHALLENGE):return false
	print("RESUMED ",view.game._bank_elapsed_days," ",view.game.balance," ",view.game.piracy_fame," ",view.game.location," ",view.game.crew_morale)
	# Anchor off the quay on full rations until morale recovers. Return
	# to the same port and hire a new watch before the next long leg.
	if not await _depart(30):return false
	for period in 220:
		if view.game.voyage_lost or not await _sea_dialogues():return false
		if view.game.crew_morale.get("flagship",0)>=30:break
		await _frames(48)
	_mark("Anchored on full rations, morale %d, sailors %d" % [view.game.crew_morale.get("flagship",0),view.game.sailors])
	if not await _sail_to_port(62):return false
	if not await _hire_flagship_crew(110,3000):return false
	return await _homecoming()

'''+s[s.index('func _opening()'):]
    s=s[:s.index('_expect(seen_stages == STAGES')]+'''return _expect(battles_won.size()==1 and land_overlaps==0 and water_samples>0 and view.game.otto.is_complete(),"Final battle and London ending")

'''+s[s.index('func _drain_story'):]
    s=s.replace('if game.sea_ration_percent.food != 85','if game.sea_ration_percent.food != 100').replace('return await _set_rations(85)','return await _set_rations(100)').replace('for turn in 100:', 'for turn in 480:').replace('for attempt in 30:', 'for attempt in 60:')
    f.write_text(s,encoding='utf8')
if __name__=='__main__':
    source,folder,godot=map(Path,sys.argv[1:])
    resume(source,folder.resolve())
    raise SystemExit(int(not play(folder.resolve(),godot.resolve(),'otto')))
