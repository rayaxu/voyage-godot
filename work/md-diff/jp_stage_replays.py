"""UI-only continuations of the storm-blocked campaigns. Never edits save content."""
from pathlib import Path
import argparse
import hashlib
import json
from jp_campaign_runs import prepare, play

def catalina_resume(s,stage):
    i=s.index("func _play_campaign()")
    j=s.index("func _chapters()",i)
    s=s[:i]+"""func _play_campaign() -> bool:
	if not await _press_text(view,"继续自动存档") or view.game==null or view.game.captain_id!="catalina":
		return false
	if not await _speed_up() or not _stage(C.SOUTH_SEARCH):return false
	if not await _sleep(22):return false
	return await _finale()

"""+s[j:]
    s=s.replace("stages.size() == C.COMPLETE + 1 and checks.size() >= 2 and water_samples > 0","view.game.campaign.is_complete() and water_samples > 0")
    s=s.replace('["south_search","rudolf","council","allies","martinez"]','["rudolf","council","allies","martinez"]')
    if stage==34:
        s=s.replace('if not await _press_text(view,"继续自动存档")','if not await _press(_find_button(view,"读取即时存档"),"resume Sinan",0)',1)
        s=s.replace("if not await _speed_up() or not _stage(C.SOUTH_SEARCH):return false","if not _stage(C.OTTOMANS):return false")
        s=s.replace("if not await _sleep(22):return false","if not await _massawa():return false",1)
        i=s.index("func _massawa()")
        s=s[:i]+"func _massawa() -> bool:\n\tif not await _mission():return false\n"+s[s.index("\tif not _stage(C.AKSUM)",i):]
        s=s.replace("if not _stage(C.LISBON_MANOR) or not await _voyage_to(LISBON)", "if not _stage(C.LISBON_MANOR) or not await _sleep(22) or not await _voyage_to(LISBON)")
    elif stage==39:
        # After the Atlantic storm, sail via Arguin to change the weather sequence.
        s=s.replace("if not await _sleep(22):return false", "if not await _travel(62, 30) or not await _travel(SOUTH, -1):return false",1)
    elif stage==30:
        s=s.replace("if not await _speed_up() or not _stage(C.SOUTH_SEARCH):return false", "if not await _speed_up() or not _stage(C.CAPTIVE):return false")
        s=s.replace("if not await _sleep(22):return false", "if not await _massawa():return false")
        i=s.index("func _massawa()")
        s=s[:i]+"func _massawa() -> bool:\n"+s[s.index("\tif not _stage(C.CAPTIVE):",i):]
    return different_departure(s)

def different_departure(s):
    start=s.index("func _travel(")
    end=s.index("func _world_distance",start)
    old=s[start:end]
    travel=old.replace("for attempt in 4:","for attempt in 10:").replace("after four departures","after ten departures")
    travel=travel.replace("if not await _depart(days):", "var origin:=view.game.current_port_id()\n\t\t\tif not await _depart(days):")
    travel=travel.replace("if await _sail_to_port(destination):", """	if attempt>0 and attempt%2==1:
				if await _sail_to_port(origin):continue
				if not view.game.voyage_lost or not await _recover_departure():return false
				if not await _leave() or not await _sleep(22):return false
				continue
		if await _sail_to_port(destination):""")
    travel=travel.replace("if not view.game.voyage_lost or not await _recover_departure():\n", """if view.game.voyage_lost:print('LOST ',view.game.weather_notice)
		if not view.game.voyage_lost or not await _recover_departure():\n""")
    return s.replace(old,travel)

def pietro_request(source):
    """Resume after the two audiences, keeping the same fleet and wallet."""
    s=joao(source)
    s=s.replace("Game.Massawa.MASSAWA_ARRIVAL","Game.Massawa.PIETRO_REQUEST",1)
    s=s.replace("if not await _sleep(22) or not await _earn_debt_fame(Game.Finale.FAME_REQUIRED):return false",
                "if not await _sleep(22):return false",1)
    i=s.index("func _massawa_chapter")
    a=s.index("\tif not await _voyage_to(MASSAWA)",i)
    b=s.index("\tif not await _story_room(LISBON, 7)",a)
    s=s[:a]+s[b:]
    return different_departure(s)


def joao(s, bank=False, after_basra=False):
    s=s[:s.index("func _play_campaign")] + """func _play_campaign() -> bool:
	if not await _press_text(view,"继续自动存档") or view.game==null or view.game.captain_id!="joao": return false
	if not await _speed_up() or view.game.massawa.stage!=Game.Massawa.MASSAWA_ARRIVAL: return false
	if not await _sleep(22) or not await _earn_debt_fame(Game.Finale.FAME_REQUIRED):return false
	if not await _massawa_chapter() or not await _nagasaki_chapter():return false
	return await _finale_chapter()

""" +s[s.index("func _opening"):]
    s=s[:s.index('\t_begin(',s.index('func _massawa_chapter'))]+s[s.index('\tif not await _voyage_to(MASSAWA)',s.index('func _massawa_chapter')):]
    s=s[:s.index('\t_expect(not tavern_officer')]+'''\treturn _expect(land_overlaps==0 and water_samples>0,"Navigation failed in resumed segment.")


'''+s[s.index('func _prepare_finale_flagship'):]
    if after_basra:
        s=s.replace("view.game.massawa.stage!=Game.Massawa.MASSAWA_ARRIVAL","view.game.massawa.stage!=Game.Massawa.ISTANBUL_TAVERN")
        s=s.replace("if not await _sleep(22) or not await _earn_debt_fame(Game.Finale.FAME_REQUIRED):return false","if not await _sleep(22):return false")
        s=s.replace("if not await _voyage_to(MASSAWA):", """if view.game._fleet_class!="md_ship_10" and not await _prepare_finale_flagship():return false
	if not await _story_room(ISTANBUL,1) or not await _story_room(ISTANBUL,4):return false
	if not await _voyage_to(MASSAWA):""",1)
        return different_departure(s)
    if bank:
        s=s.replace("if not await _sleep(22) or not await _earn_debt_fame(Game.Finale.FAME_REQUIRED):return false", """if not await _leave() or not await _collect_debt(int(view.game.guild_jobs.job.borrower)):return false
	if not await _voyage_to(VENICE) or not await _enter(8):return false
	if not await _press_action("guild_job_claim") or not await _leave():return false
	if not await _earn_debt_fame(Game.Finale.FAME_REQUIRED):return false""")
        s=s.replace("if port == VENICE or (distance > 0 and distance <= (180 if visit < 12 else 260)):","if port in [VENICE,14] or (visit>=14 and distance>0 and distance<=220):")
    s=s.replace("while view.game.adventure_fame < target:", "while view.game.adventure_fame < target or view.game.balance<320000:")
    if bank: s=s.replace("balance<320000","balance<160000")
    return s.replace('if not await _leave() or not await _sleep(8):\n\t\t\treturn false\n\treturn _expect(false, "The fleet could not', 'if not await _leave() or not await _sleep([22, 18, 0, 4, 14, 8][attempt%6]):\n\t\t\treturn false\n\treturn _expect(false, "The fleet could not')

def delivery(source):
    # In this save the chart is spent and the relic is already aboard.
    s=pietro(source)
    i=s.index("if not _expect(view.game.pietro.stage==Pietro.JAPAN")
    j=s.index('if not await _chapter(99, 3, "first_japan"',i)
    block=source[source.index('if not await _chapter(MASSAWA, 1, "delivery"'):source.index('if not await _chapter(99, 3, "first_japan"')]
    s=s[:i]+"""if not _expect(view.game.pietro.stage==Pietro.FIND_STAFF and Pietro.STAFF in view.game.inventory,"Missing recovered staff"):return false
	if view.game.location.ends_with("_room") and not await _leave():return false
	if not await _sleep(22):return false
	"""+block+s[j:]
    i=s.index('func _travel(')
    j=s.index('func _world_distance',i)
    return s[:i]+s[i:j].replace('_sleep(8)','_sleep([22,18,0,4,14,8][attempt%6])')+s[j:]


def pietro(s):
    s=s[:s.index("func _play_campaign")]+"""func _play_campaign() -> bool:
	if not await _press_text(view,"继续自动存档") or view.game==null or view.game.captain_id!="pietro":
		return false
	if not await _speed_up():return false
	if not _expect(view.game.pietro.stage==Pietro.JAPAN and view.game.current_port_id()==83,"Wrong save"):return false
	if not await _depart(15):return false
	if not await _sail_to_port(83):return false
	if view.game.location.ends_with('_room') and not await _leave():return false
"""+s[s.index('\tif not await _chapter(99, 3, "first_japan"'):]
    s=s[:s.index('\t_expect(stages == range(Pietro.COMPLETE')]+"""	return _expect(view.game.pietro.japan_flags==3 and view.game.pietro.is_complete() and land_overlaps==0 and water_samples>0,"Japan, rescue and home")


"""+s[s.index('func _workshop()'):]
    return s.replace("for attempt in 4:\n\t\tif not view.game.is_at_sea():","for attempt in 12:\n\t\tif not view.game.is_at_sea():").replace("after four departures","after twelve departures")


def venice_finale(source):
    # The long-run driver's initial reserve is not a requirement for
    # the letter. Load an untouched post-claim slot before sailing back.
    s=joao(source)
    i=s.index('func _play_campaign()')
    s=s[:i]+"""func _play_campaign() -> bool:
	if not await _press_text(view,"继续自动存档") or view.game==null or view.game.captain_id!="joao":return false
	var g:=view.game
	if not _expect(g.nagasaki.stage==Game.Nagasaki.COMPLETE and g.adventure_fame>=Game.Finale.FAME_REQUIRED and g.guild_jobs.job.is_empty(),"Wrong post-claim save"):return false
	if g.location.ends_with("_room") and not await _leave():return false
	if not await _speed_up():return false
	return await _finale_chapter()


"""+s[s.index("func _opening()"):]
    return s


def last_battle(s):
    s=s[:s.index('func _play_campaign')]+"""func _play_campaign() -> bool:
	if not await _press(_find_button(view,"继续自动存档"),"resume battle",0): return false
	await _frames()
	if view.game==null or not view.game.finale.is_battle():return false
	return await _finale_chapter()


"""+s[s.index("func _opening()"):]
    i=s.index("func _finale_chapter()")
    s=s[:i]+"""func _finale_chapter() -> bool:
	if not await _resolve_story():return false
	if not await _speed_up():return false
"""+s[s.index('\tif not _expect(view.game.finale.stage == Game.Finale.RETURN_LISBON',i):]
    s=s[:s.index('\t_expect(not tavern_officer')]+'''\treturn _expect(land_overlaps==0 and water_samples>0,"No water sampled")


'''+s[s.index('func _prepare_finale_flagship'):]
    i=s.index('\t\t\tif attack and action.id=="fire_0"',s.index("func _play_defense"))
    s=s[:i]+'''			if attack and action.id in ["challenge_flagship","accept_challenge"]:
				chosen=action.id
				break
			if attack and action.id=="board_0":
				continue
'''+s[s.index('\t\t\tif not attack and action.id=="retreat"',i):]
    # Prefer the smaller first coordinate when two moves are equally close.
    # This allows a challenge before the smaller crew is wiped out.
    s=s.replace("dist=screen._engine.hex_distance(pt,target)", "dist=screen._engine.hex_distance(pt,target)+float(pt.x)*0.001")
    # This saved naval encounter offers a defensive duel. Reapply the card
    # buttons found on a detached copy only for this exact opening hand.
    s=s.replace('var pattern:Array=[1,6,2] if known_deal else []', 'var pattern:Array=[1,6,2] if known_deal else ([1,1,1,2,4,2,4,1] if replay_hand else ([1,1,1,1,2,2,1,2,6,3,1,1] if second_deal else []))')
    s=s.replace("var known_deal:=false","var known_deal:=false\n\tvar replay_hand:=false\n\tvar second_deal:=false")
    s=s.replace('known_deal=state.duel.phase', 'second_deal=state.duel.phase=="defense" and state.duel.cards.map(func(c): return [c.type,c.value])==[[0,9],[1,6],[1,5],[1,3],[1,5],[0,6]]\n\t\t\t\treplay_hand=state.duel.phase=="defense" and state.duel.cards.map(func(c): return [c.type,c.value])==[[1,9],[0,7],[1,2],[2,2],[1,2],[1,9]]\n\t\t\t\tknown_deal=state.duel.phase')
    return s


def resume(hero,source,folder,bank=False,battle=False):
    folder=folder.resolve()
    root=source.resolve()/hero
    files=list(root.rglob('joao-auto-*.json'))
    if battle:
        files=[p for p in files if json.loads(p.read_bytes())['game'].get('finale',{}).get('battle_active')]
        if files: files=[max(files,key=lambda p:json.loads(p.read_bytes())['sequence'])]
    if not files or root in folder.parents:raise ValueError("Need a previous campaign directory and a separate new output")
    if battle and (hero!="joao" or bank or len(files)!=1 or not json.loads(files[0].read_bytes())['game']['finale']['battle_active']):
        raise ValueError("Expected Joao's pre-defeat battle autosave")
    if hero=="catalina":
        latest=max(files,key=lambda p:json.loads(p.read_bytes())['sequence'])
        game=json.loads(latest.read_bytes())['game']
        if game['campaign']['stage']==38 and game.get('voyage_lost'):
            files=[p for p in root.rglob('joao-manual-*.json') if json.loads(p.read_bytes())['game']['campaign']['stage']==34]
            if len(files)!=1:raise ValueError("Missing pre-Sinan manual save")
    prepare(folder)
    metalog=[]
    for p in files:
        if p.resolve().is_relative_to(root) is False:raise ValueError("File outside source")
        dest=folder/hero/p.relative_to(root)
        dest.parent.mkdir(parents=True,exist_ok=True)
        data=p.read_bytes()
        dest.write_bytes(data)
        metalog.append([p.name,json.loads(data)['sequence'],hashlib.sha256(data).hexdigest()])
    (folder/'input.json').write_text(json.dumps(metalog), encoding='utf8')
    script=folder/(hero+'_full_campaign_bot_qa.gd')
    text=script.read_text('utf8')
    latest=max(files,key=lambda p:json.loads(p.read_bytes())['sequence'])
    game=json.loads(latest.read_bytes())['game']
    if hero=='joao':
        if battle:changed=last_battle(text)
        elif game['nagasaki']['stage']==2 and game['location'] in ('port_13','port_13_room') and not game['guild_jobs']['job']:
            changed=venice_finale(text)
        elif game['massawa']['stage']==10:changed=pietro_request(text)
        else:changed=joao(text,bank,game['massawa']['stage']==3)
    elif hero=='catalina':
        changed=catalina_resume(text,game['campaign']['stage'])
    else:
        changed=delivery(text) if game['pietro']['stage']==11 else pietro(text)
    script.write_text(changed,encoding='utf8')


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('hero',choices=['catalina','joao','pietro'])
    parser.add_argument('source',type=Path)
    parser.add_argument('output',type=Path)
    parser.add_argument('--last-battle',action='store_true',help='Use Joao latest battle autosave and try the duel route')
    parser.add_argument('--venice',action='store_true',help='Resume the active Venetian commission instead of leaving Bissau')
    parser.add_argument('--godot',type=Path)
    args=parser.parse_args()
    resume(args.hero,args.source,args.output,args.venice,args.last_battle)
    if args.godot:
        raise SystemExit(int(not play(args.output.resolve(),args.godot.resolve(),args.hero)))
