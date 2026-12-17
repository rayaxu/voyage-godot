"""Continue Otto at the guild checkpoint in an isolated directory with unchanged manual save."""
from jp_campaign_runs import prepare, play
from pathlib import Path
import json,hashlib,sys

def prepare_armada(source,folder):
    root=source.resolve()/'otto'
    folder=folder.resolve()
    if root in folder.parents:raise ValueError("Pick a separate run directory")
    files=[p for p in root.rglob('joao-manual-*.json') if json.loads(p.read_bytes())['game']['otto']['stage']==18
           and json.loads(p.read_bytes())['game']['location']=='port_29']
    if len(files)!=1:raise ValueError('Expected one London guild save')
    prepare(folder)
    data=files[0].read_bytes()
    save=folder/'otto'/files[0].relative_to(root)
    save.parent.mkdir(parents=True,exist_ok=True)
    save.write_bytes(data)
    (folder/'input.json').write_text(json.dumps([save.name,json.loads(data)['sequence'],hashlib.sha256(data).hexdigest()]),encoding='utf8')
    path=folder/'otto_full_campaign_bot_qa.gd'
    s=path.read_text("utf8")
    s=s[:s.index('func _play_campaign()')]+'''func _play_campaign() -> bool:
	if not await _press(_find_button(view, "读取即时存档"), "load manual slot", 0):return false
	await _frames()
	if not await _speed_up() or not _stage(Otto.ARMADA_ONE):return false
	if not await _armada():return false
	return await _homecoming()

'''+s[s.index('func _opening()'):]
    s=s[:s.index('_expect(seen_stages == STAGES')]+'''return _expect(battles_won.size()==3 and land_overlaps==0 and water_samples>0 and view.game.otto.is_complete(), "Expected both Armada battles, the final duel and London ending.")

'''+s[s.index('func _drain_story'):]
    s=s.replace('for turn in 100:', 'for turn in 480:').replace('for attempt in 30:', 'for attempt in 60:')
    path.write_text(s,encoding='utf8')

if __name__=='__main__':
    source,folder,godot=map(Path,sys.argv[1:])
    prepare_armada(source,folder)
    raise SystemExit(int(not play(folder.resolve(),godot.resolve(),'otto')))
