"""Live, read-only JP event barriers against the ordinary Godot viewport drivers.
An observed page span is not a claim that every substring was rendered or that
a campaign finished. Never infer an ending from exhausting the input trace.
"""
from pathlib import Path
import re, argparse, json, os, subprocess, time, zlib
from contextlib import closing
from jp_campaign_runs import prepare, ROOT, HERE
from jp_passages import manifest
from jp_six_inputs import Pad, RomPlayer, DEFAULT_ROM, HEROES, rw, rb

def read(path):
    return json.loads(path.read_text("utf-8-sig"))

def drivers(folder):
    prepare(folder)
    gate=(HERE/'jp_gate.gd.inc').read_text("utf8")
    for hero in HEROES:
        if hero=="otto": continue  # Inherits João's observer
        path=folder/(hero+"_full_campaign_bot_qa.gd")
        text=path.read_text("utf8")
        # Free-running campaign bots enable 2x. Timed comparisons require 60 Hz.
        at=text.index("func _speed_up()")
        after=text.index("\nfunc ",at+1)
        text=text[:at]+"func _speed_up() -> bool:\n\tawait process_frame\n\treturn _expect(is_equal_approx(Engine.time_scale,1.0),\"JP clock requires 1x\")\n"+text[after:]
        for expr in ["next","_first_text[line]"]:
            line='\t\t\tprint("JP_EVENT ",JSON.stringify('+expr+'))'
            if text.count(line)!=1: raise ValueError("observer changed")
            text=text.replace(line,line+'\n\t\t\t_pair('+expr+')')
        text=text.replace('if role=="joao" and not campaign_model._departed:', 'if _recorded_page(role):return false\n\tif role=="joao" and not campaign_model._departed:')
        if hero=='joao':
            marker='\t_visit_port(LISBON)\n\n\t_begin("Rocco'
            if text.count(marker)!=1: raise ValueError("Lisbon driver changed")
            text=text.replace(marker,'\t_enable_entry_replay()\n'+marker)
            text=text.replace('return await _sleep(8) and await _save_reload("early Lisbon")',
                              'return await _sleep(8) and await _enter(9) and await _press_action("get_rapier") and await _leave() and await _enter(3) and await _drain_story()')
            text=text.replace('and await _enter(3) and await _drain_story()', 'and await _enter(3) and await _drain_story() and await _observe_stowaway()',1)
            prompt='if view.game.finale.scene == "prize_pick":'
            decline='if FileAccess.file_exists(OS.get_environment("APPDATA").path_join("decline.txt")) and _find_button(choices,"暂不任命")!=null:button=_find_button(choices,"暂不任命")'
            text=text.replace(prompt,decline+'\n\t\t\t'+prompt)
        if hero in ('ali','ernst'):
            port='ISTANBUL' if hero=='ali' else 'AMSTERDAM'
            first='\t_visit_port('+port+')'
            text=text.replace(first,'\t_enable_entry_replay()\n'+first,1)
        if hero=='ali':
            # JP visits the pier directly from the tavern. No bank loan.
            text=text.replace('if not sea_rations_checked and not await _set_rations(85):',
                              'if days!=-1 and not sea_rations_checked and not await _set_rations(85):')
            text=text.replace('return await _hire_crew(14) and await _bank_transfer("borrow", 1000) and await _save_reload("Istanbul before first sail")',
                              'return await _hire_crew(14) and await _depart(-1) and await _sail_to_port(ISTANBUL) and await _enter(3) and await _drain_story() and await _leave() and await _enter(1) and await _drain_story() and await _leave() and await _sleep(8) and await _enter(8) and await _drain_story() and await _leave() and await _enter(2) and await _drain_story()')
        if hero=='ernst':
            text=text.replace('if game.ernst.is_complete() or Game._room_slot(', 'if slot==3 or game.ernst.is_complete() or Game._room_slot(')
            # Turn straight back to Amsterdam to report, without buying stores.
            start=text.index('func _depart(')
            preset=text.index('var preset: Button = counter._presets[days]',start)
            sail=text.index('if not await _press_action("sail"):',preset)
            text=text[:preset]+text[sail:]
            text=text.replace('return await _save_reload("First pier and Mercator contract")',
                              'return await _depart() and await _sail_to_port(AMSTERDAM) and await _enter(7) and await _drain_story()')
        # In the recorded JP openings neither skipper buys stores and
        # Catalina leaves with the cargo. Keep ordinary UI sail checks.
        if hero in ('catalina','joao'):  # Otto inherits the latter's port controls
            begin=text.index('func _depart(')
            i=text.index('if _usable(preset):',begin)
            text=text[:i]+text[i:].replace('if _usable(preset):','if view.game.captain_id not in ["otto","catalina"] and _usable(preset):',1)
        if hero=='pietro':
            marker='\t_visit_port(GENOA)'
            if text.count(marker)!=1:raise ValueError("opening port driver changed")
            text=text.replace(marker,'\t_enable_entry_replay()\n'+marker)
            # He already has provisions. Leave straight from the patron's pier scene.
            text=text.replace('return await _chapter(LISBON, 3, "first_departure", Pietro.MEDAL_OFFER) and await _save_reload("Lisbon sponsorship")',
                              'return await _depart() and await _landing_check()')
            start=text.index('func _depart(')
            i=text.index('var preset: Button = counter._presets[days]',start)
            sail=text.index('if not await _press_action("sail"):',i)
            text=text[:i]+text[sail:]
            text=text.replace('or not await _set_rations(85) or not await _sail_to_port(LISBON)', 'or not await _sail_to_port(LISBON)',1)
        if hero=='catalina':
            # The cartridge goes from seizure to sailing without leaving the room.
            mount='view = OpeningScene.instantiate() as OpeningView'
            text=text.replace(mount, mount+'\n\t_enable_entry_replay()')
            start=text.index('if not await _equip(Game.Outfitter.item(15).name):')
            end=text.index('func _warrant()',start)
            text=text[:start]+'return true\n\n\n'+text[end:]
            i=text.index('func _room(')
            text=text[:i]+text[i:].replace('return await _street()', 'return slot==3 or await _street()',1)
            i=text.index('func _depart(')
            text=text[:i]+text[i:].replace('if not await _street():','if not game.at_supply_pier() and not await _street():',1)
            text=text.replace('if not await _set_rations(85):','if view.game.campaign.stage!=C.WARRANT and not await _set_rations(85):')
            text=text.replace('if not await _hunt(2000) or not await _sail_to_port(SEVILLE):',
                              'if not await _landing_check() or not await _hunt(2000) or not await _sail_to_port(SEVILLE):')
            text=text.replace('if not await _sell_cargo() or not await _depart()', 'if not await _depart()')
        if hero in ('catalina','pietro'):
            text+="""
func _landing_check() -> bool:
	if not await _sail_to_port(LISBON):return false
	if view.game.captain_id=="catalina" and not await _sleep(8):return false
	if not await _enter(1):return false
	if not _expect(view.game.facility_open(1),"Tavern closed at landing"):return false
	_pair([view.game.captain_id,"arrival",-1,"_landing",0,view.game.current_port_id(),view.game.seville_slot])
	# Yield after the final ACK so the enclosing campaign cannot start
	# a new hunt or recruitment in the shutdown frame.
	await process_frame
	return true
"""
        # Like Joao, audit both the actual grid footprint and the sprite
        # that gets drawn. A subcell remainder is not a third collision tile.
        if hero in ("catalina","ernst"):
            text=text.replace("if not sea._is_water(position):","if not sea.terrain_is_water(Vector2i(position.floor())) or not sea._is_water(sea._terrain.fit_water_position(position,position.floor())):")
        if hero in ("pietro","catalina"):
            token="func _sail_to_port(port_id: int) -> bool:"
            text=text.replace(token,token+"\n\tif not await _weather_passage(port_id):return false\n\tif not view.game.is_at_sea():return view.game.current_port_id()==port_id")
            text+="\n"+(HERE/"jp_chart_input.gd.inc").read_text("utf8")
        if hero in ("ali","ernst","pietro"):
            line="func _sail_to_port(port_id: int) -> bool:"
            if text.count(line)!=1: raise ValueError("missing harbor controller")
            text=text.replace(line,line+"\n\tif not await _try_return(port_id):return false\n\tif not view.game.is_at_sea():return view.game.current_port_id()==port_id")
            text+="\n"+(HERE/"jp_return.gd.inc").read_text("utf8")
        path.write_text(text+'\n'+gate,encoding="utf8")
    path=folder/'otto_full_campaign_bot_qa.gd'
    text=path.read_text("utf8").replace('if not await _room(5, Otto.YARD,', 'if not await _room(1, Otto.AUDIENCE):return false\n\tif not await _room(5, Otto.YARD,')
    text=text.replace('or not _stage(Otto.SEVILLE) or not await _set_rations(85):','or not _stage(Otto.SEVILLE):')
    text=text.replace('if game.sea_ration_percent.food != 85 and game.otto.stage > Otto.SEVILLE:', 'if game.sea_ration_percent.food != 100 and game.otto.stage > Otto.SEVILLE:')
    text=text.replace('return await _set_rations(85)','return await _set_rations(100)')
    text=text.replace('_room(2, Otto.FIRST_BATTLE, "pursuer")','_room(4, Otto.FIRST_BATTLE, "pursuer")')
    text=text.replace('\t_visit_port(LONDON)','\t_enable_entry_replay()\n\t_visit_port(LONDON)',1)
    text=text.replace('return await _save_reload("London after Matthew joins")','return true')
    text=text.replace('if view.game.otto.is_complete() or Game._room_slot(', 'if scene=="bacchus" or view.game.otto.is_complete() or Game._room_slot(')
    text+="\n"+(HERE/"jp_chart_input.gd.inc").read_text("utf8").replace("await _sea_dialogues()","await _resolve_story()")
    text=text.replace("or not await _await_first_watch() or not await _resolve_story():",
        "or not await _weather_passage(SEVILLE) or not await _await_first_watch() or not await _resolve_story():")
    text=text.replace("if not await _sail_to_port(SEVILLE) or not await _room(1, Otto.STEAL", "if (view.game.is_at_sea() and not await _sail_to_port(SEVILLE)) or not await _room(1, Otto.STEAL")
    text=text.replace("if not await _sail_to_port(SEVILLE) or not await _room(4, Otto.FIRST_BATTLE", "if not await _weather_passage(SEVILLE,true) or (view.game.is_at_sea() and not await _sail_to_port(SEVILLE)) or not await _room(4, Otto.FIRST_BATTLE")
    text=text.replace("func _mission_contact() -> bool:", """func _mission_contact() -> bool:
	if view.game.otto.stage==Otto.FIRST_BATTLE:
		# The first JP pursuit starts before any key is pressed at sea.
		for _n in 900:
			if view.game.otto.scene=="pursuit_contact":return await _resolve_story()
			await process_frame
		return _expect(false,"Pursuer did not initiate contact")""")
    # Stop on the actual tactical screen, after the last pursuit line.
    start='func _play_naval() -> bool:'
    if text.count(start)!=1:raise ValueError("naval driver changed")
    text=text.replace(start,start+"""
	if view.game.otto.stage==Otto.FIRST_BATTLE and not _stopping:
		_pair(["otto","otto",Otto.FIRST_BATTLE,"_board",0,view.game.otto.battle.save_state()])
		await process_frame
""")
    line='\tif not await _room(1, Otto.SCOUT, "matthew_joins")'
    if text.count(line)!=1:raise ValueError("Matthew driver changed")
    text=text.replace(line,'''\tvar wind_path:=OS.get_environment("APPDATA").path_join("wind.txt")
\tvar setup_path:=OS.get_environment("APPDATA").path_join("setup.txt")
\tif FileAccess.file_exists(setup_path):view.game.otto.pursuit_setup_seed=int(FileAccess.get_file_as_string(setup_path))
\tif FileAccess.file_exists(wind_path):view.game.otto.pursuit_wind_seed=int(FileAccess.get_file_as_string(wind_path))
\tvar deal_path:=OS.get_environment("APPDATA").path_join("deal.txt")
\tif FileAccess.file_exists(deal_path):view.game.otto.matthew_deal_seed=int(FileAccess.get_file_as_string(deal_path))
'''+line)
    path.write_text(text,encoding='utf8')

class Replay:
    def __init__(self, pad, trace):
        self.pad=pad
        self.events=[json.loads(x) for x in (trace/'jp.jsonl').read_text().splitlines()]
        self.checks=read(trace/'checks.json')
        self.inputs=iter(read(trace/'input.json'))
        self.doors=read(trace/'entries.json') if (trace/'entries.json').exists() else []
        self.door_checks={}
        for event in self.doors:
            for frame,seed in [(event['draw_frame']-1,event['seed']),(event['draw_frame'],event['after']),(event['frame'],event['after'])]:
                self.door_checks[frame]=(seed,event if frame==event['frame'] else None)
        self.initial_tactics=None
        self.wind=read(trace/'wind.json') if (trace/'wind.json').exists() else None
        if self.wind:
            if "setup" in self.wind:self.door_checks[self.wind["setup_frame"]]=(self.wind["setup"],None)
            frame=self.wind["frame"]
            self.door_checks[frame-1]=(self.wind["seed"],None)
            self.door_checks[frame]=(self.wind["after"],None)
        self.deal=read(trace/'deal.json') if (trace/'deal.json').exists() else None
        if self.deal:
            frame=self.deal['frame']
            word=self.deal['seed']
            self.door_checks[frame-1]=(word,None)
            # Six cards each, type and value use separate draws.
            for _ in range(24):word=(word*0x41c64e6d+0x3039)&0xffffffff
            if word!=self.deal['after']:raise ValueError('deal input')
            self.door_checks[frame]=(word,None)
        self.limit=0
        self.checked=0
        self.buttons=[]
        self.end=self.checks[-1]["frame"]
        cursor=0
        for e in self.events:
            if e[0]!=pad.hero or e[5]!=HEROES.index(pad.hero) or not cursor<e[2]<=self.end:
                raise ValueError(('invalid recording',e))
            cursor=e[2]

    def advance(self, target):
        p=self.pad
        if target<p.frame or target>self.end:raise ValueError(target)
        while p.frame<target:
            if p.frame==self.limit:
                start,count,*self.buttons=next(self.inputs)
                if start!=p.frame or count<=0: raise ValueError('input gap')
                self.limit=start+count
            check=self.checks[self.checked]
            before=len(p.events)
            until=min(target,self.limit,check['frame'])
            if self.door_checks:until=min(until,min(self.door_checks))
            p.run(until-p.frame,*self.buttons)
            if p.frame in self.door_checks:
                seed,entry=self.door_checks.pop(p.frame)
                if self.wind and p.frame==self.wind["frame"]:
                    from jp_battle_trace import read_ship
                    self.initial_tactics=[read_ship(p.p,k+i*32,i)["tactics"] for k in (0xd570,0xd430)
                                          for i in range(10) if rw(p.p,k+6+32*i)]
                if seed!=(rw(p.p,0xa950)<<16)+rw(p.p,0xa952):
                    raise ValueError(('JP random word',p.frame))
                if entry and [rw(p.p,0x8d7a),rw(p.p,0x8d7c),rb(p.p,0xa95b),rw(p.p,0x8fba)]!=[1,entry['slot'],entry['tick'],entry['cost']]:
                    raise ValueError(('JP door state',entry))
            if p.events[before:]!=self.events[before:len(p.events)]:
                raise ValueError(('unexpected JP VM event',p.frame,p.events[before:],self.events[before:before+2]))
            if p.frame==check['frame']:
                for key,value in json.loads(json.dumps(p.facts())).items():
                    if check[key]!=value:raise ValueError(('state drift',p.frame,key,value,check[key]))
                if len(p.events)!=check['messages']:raise ValueError('checkpoint message count')
                self.checked+=1
        if len(p.events)<len(self.events) and self.events[len(p.events)][2]<=target:
            raise ValueError(('missing JP VM event', p.frame))

def md_date(md):
    # $FF0013..$FF0015 can still hold the previous save. Use the
    # running counters, which are zero-based from 1501-01-01.
    return [1501+rb(md,0xa53c),1+rb(md,0xaa25),1+rb(md,0x8e75)]

def live(hero,trace,folder,godot):
    table=read(ROOT/'voyage-catalog'/'data'/(hero+('_opening_map.json' if hero=='otto' else '_story_map.json')))
    raw=DEFAULT_ROM.read_bytes()
    if zlib.crc32(raw)!=0xe040f0da:raise ValueError('wrong cartridge')
    app=folder/hero
    log=folder/(hero+'.txt')
    cmd=[godot,'--headless','--fixed-fps','60','--path',ROOT/'voyage-catalog',
         '--log-file',folder/(hero+'.log'),'--script',folder/(hero+'_full_campaign_bot_qa.gd')]
    with closing(RomPlayer(DEFAULT_ROM,raw)) as md,log.open('wb') as handle:
        q=Pad(md,raw,hero,app)
        replay=Replay(q,trace)
        if hero=="joao" and (trace/'decline.txt').exists():
            (app/'decline.txt').touch()
        if replay.doors:
            # Send only entropy to the driver, never the resulting visit durations.
            (app/'entry-seeds.json').write_text(json.dumps([r['seed'] for r in replay.doors]),encoding="utf8")
        weather=trace/"weather_input.json"
        if weather.exists() and hero in ("pietro","catalina","otto"):
            (app/"weather_input.json").write_bytes(weather.read_bytes())
        if hero in ("ali","ernst","pietro"):
            tape=read(trace/"input.json")
            for leg in read(HERE/"jp_passage_cases"/(hero+".json"))["legs"]:
                if leg.get("arrived",{}).get("port")!=leg["before"]["port"]: continue
                at=leg["sea"]["frame"]
                end=leg["arrived"]["frame"]
                if replay.end<end: continue
                held=[(f,n,k[0]) for f,n,*k in tape if at<=f<end and k and k[0] in ("left","right","up","down")]
                if len(held)!=1:raise ValueError(("unexpected return controls",held))
                f,n,key=held[0]
                ok=next(s for s,_,*k in tape if s>=f+n and k==["md_c"])
                (app/"return_pad.json").write_text(json.dumps(dict(neutral=f-at,release=f+n-at,direction=key,confirm=ok-at)),encoding="utf8")
        if replay.wind:
            if "setup" in replay.wind:
                (app/'setup.txt').write_text(str(replay.wind["setup"]),encoding='ascii')
            (app/'wind.txt').write_text(str(replay.wind['seed']),encoding='ascii')
        if replay.deal:
            (app/'deal.txt').write_text(str(replay.deal['seed']),encoding='ascii')
        native=replay.events
        pages=[]
        landing=None
        board=None
        check_board=hero=="otto" and native[-1][7]==188
        check_landing=hero in ("catalina","pietro","joao") and bool(replay.checks[-1]["inside"]) and replay.checks[-1]["port"]==0
        if hero=="joao" and check_landing:(app/"lisbon-return.txt").write_text("1")
        used=set()
        index=0
        proc=subprocess.Popen(cmd,env=dict(os.environ,APPDATA=str(app)),stdout=handle,
                              stderr=subprocess.STDOUT,cwd=ROOT,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
        try:
            while True:
                base=app/('gate%05d'%len(pages))
                timeout=time.monotonic()+150
                while not base.with_suffix('.ready').exists():
                    if proc.poll()!=None or time.monotonic()>timeout:raise RuntimeError(('driver stopped',hero,base))
                    time.sleep(.004)
                event,frame,balance,location,tick,day,stores,date=read(base.with_suffix('.json'))
                actor,branch,stage,scene,page,*extra=event
                if actor!=hero:raise ValueError(event)
                if scene=="_board":
                    if not check_board or index!=len(native):raise ValueError(("early battle",event[:5]))
                    from jp_battle_trace import read_ship
                    replay.advance(replay.end)
                    if q.facts()["cash"]!=balance:raise ValueError("cash drift before first turn")
                    board=dict(date=date,md_date=md_date(md),md_frame=q.frame,godot_frame=frame,game=extra[0],
                               md_d430=[read_ship(md,0xd430+32*i,i) for i in range(10) if rw(md,0xd436+32*i)],
                               md_d570=[read_ship(md,0xd570+32*i,i) for i in range(10) if rw(md,0xd576+32*i)])
                    if replay.wind:
                        game=board['game']
                        paired=[(board['md_d430'],[game['enemy']]+game['enemy_escorts']),
                                (board['md_d570'],[game['player']]+game['player_escorts'])]
                        fields=('cell','crew','crew_max','hull','hull_max','guns','gun_kind','ammo')
                        board['differences']=[[s,i,k,x[k],y[k]] for s,(a,b) in enumerate(paired)
                            for i,(x,y) in enumerate(zip(a,b,strict=True)) for k in fields if x[k]!=y[k]]
                        # Compare headings before the first NPC can turn toward the player.
                        board['initial_tactics']=replay.initial_tactics
                        for i,(ref,ship) in enumerate(zip(replay.initial_tactics,game['formation']['ships'],strict=True)):
                            for key,val in ref.items():
                                if val!=ship[key]: board['differences'].append(['tactics',i,key,val,ship[key]])
                        for key,want in [('rng',replay.wind['after']),('force',rb(md,0xa875)),
                                         ('wind',[rb(md,0xa928+i) for i in range(6)].index(1))]:
                            if game['formation'][key]!=want:board['differences'].append([key,want,game['formation'][key]])
                    (app/"first_board.json").write_text(json.dumps(board,ensure_ascii=False,indent=1),encoding="utf8")
                    base.with_suffix(".stop").touch()
                    break
                if scene=="_landing":
                    if not check_landing or index!=len(native):raise ValueError(("early landing",event))
                    replay.advance(replay.end)
                    state=q.facts()
                    actual=[*extra,balance]
                    expected=[state["port"],rw(md,0x8d7c),state["cash"]]
                    if not (location.endswith("_room") or (hero=="joao" and location=="inn")) or actual!=expected or not state["inside"]:
                        raise ValueError(("landing",location,actual,expected))
                    landing=dict(date=date,md_date=md_date(md),md_frame=q.frame,godot_frame=frame,port=extra[0],slot=extra[1],gold=balance,
                                 md_tick=rb(md,0xa95b),godot_tick=tick,stores=stores,
                                 md_stores=[rw(md,rw(md,0x8ffe)+44),rw(md,0x3f32),rw(md,0x3f34),sum(a[1] for a in manifest(md))])
                    base.with_suffix(".stop").touch()
                    break
                data=table['modules'][branch] if hero=='joao' else table
                spans=data['scenes'].get(scene,[])
                span=extra[0] if extra else (spans[page] if page<len(spans) else [])
                row=dict(date=date,event=event,frame=frame,gold=balance,location=location,tick=tick,day=day,span=span,stores=stores,paired=[])
                if span:
                    lo,hi=map(int,span[:2])
                    # First monotone intersection. Record every skipped native
                    # message separately, never use a later repeat twice.
                    j=next((j for j in range(index,len(native)) if lo<=native[j][7]<=hi),None)
                    if j!=None:
                        while j<len(native) and lo<=native[j][7]<=hi:
                            replay.advance(native[j][2])
                            if len(q.events)!=j+1:raise ValueError('JP cursor')
                            ship_base=rw(md,0x8ffe)
                            stores_md=[rw(md,ship_base+44) if 0<ship_base<65490 else -1,
                                       rw(md,0x3f32),rw(md,0x3f34),sum(a[1] for a in manifest(md))]
                            row['paired'].append(dict(md_date=md_date(md),stores=stores_md,id=j,msg=q.events[j][7],pc=q.events[j][6],md_tick=rb(md,0xa95b),**q.facts()))
                            used.add(j)
                            j+=1
                        index=j
                pages.append(row)
                # Stop only at the end of this recording, including any landing check.
                if index>=len(native) and (check_landing or check_board) and not row["paired"]:
                    raise ValueError(("unexpected extra page before landing",event))
                done=not (check_landing or check_board) and index==len(native)
                base.with_suffix('.stop' if done else '.go').touch()
                if done:break
            if proc.wait(timeout=25)!=0:raise RuntimeError(log)
            replay.advance(replay.end)
            if q.events!=native or replay.checked!=len(replay.checks):raise ValueError('incomplete replay')
            if replay.limit!=replay.end or next(replay.inputs,None)!=None:raise ValueError('extra inputs')
        finally:
            if proc.poll() is None:
                proc.terminate()
                proc.wait()
    # An intentional mid-coroutine quit can leave driver references at exit.
    # Keep the diagnostic in the report. Any gameplay or script error fails.
    errors=[s for s in log.read_text('utf8',errors='replace').splitlines()
            if 'ERROR:' in s or s.startswith('FAIL ')]
    if any(not re.fullmatch(r'ERROR: \d+ resources still in use at exit .*',s) for s in errors):
        raise RuntimeError(log)
    entries=[json.loads(s[9:]) for s in log.read_text('utf8').splitlines() if s.startswith('JP_ENTRY ')]
    timings=[]
    room_aliases=[]
    if replay.door_checks or len(entries)!=len(replay.doors):raise ValueError(("door count",entries,replay.doors))
    for (slot,tick,cost),d in zip(entries,replay.doors):
        # The command-room revisit in Seville and Mercator in Amsterdam
        # use MD slot 12. Record these aliases explicitly in the report.
        alias=(hero,d.get("port")) in (("catalina",1),("ernst",33)) and d["slot"]==12 and slot==7
        if alias:room_aliases.append(dict(frame=d["frame"],md_slot=d["slot"],godot_slot=slot))
        if cost!=d["cost"] or (slot!=d["slot"] and not alias):raise ValueError(("door mismatch",entries,replay.doors))
        if tick!=d["tick"]:
            # Sea routes are not phase-locked. Keep absolute clock drift
            # separate from the cost of visiting the same building.
            timings.append(dict(slot=slot,frame=d["frame"],md_tick=d["tick"],godot_tick=tick))
            if hero=="joao" or not any(c["port"]==255 and c["frame"]<d["frame"] for c in replay.checks):
                raise ValueError(("pre-departure clock drift",timings))
    summary=dict(role=hero,controlled_entries=len(entries),controlled_deal=bool(replay.deal),frames=q.frame,checks=replay.checked,jp=len(native),matched=len(used),
                 pages=len(pages),paired_pages=sum(bool(page['paired']) for page in pages),stop=pages[-1]['event'][3],
                 scope="prefix",shutdown=errors)
    if board and board.get('differences'):raise ValueError(("initial deployment",board['differences']))
    if check_board and not board:raise ValueError("missing first turn")
    if check_landing and not landing:raise ValueError("missing landing")
    from jp_chart_check import verify
    report=dict(passage=verify(hero,app,log),summary=summary,trace=str(trace),room_aliases=room_aliases,entry_time_differences=timings,landing=landing,events=pages,unpaired=[e for i,e in enumerate(native) if i not in used])
    (app/'result.json').write_text(json.dumps(report,indent=1,ensure_ascii=False),encoding='utf8')
    print(json.dumps(summary),flush=True)
    return not report["unpaired"]

if __name__=='__main__':
    arg=argparse.ArgumentParser()
    arg.add_argument('dest',type=Path)
    arg.add_argument('godot',type=Path)
    arg.add_argument('sources',nargs='+',type=Path,help='One input recording directory per hero')
    args=arg.parse_args()
    directory=args.dest.resolve()
    drivers(directory)
    complete=True
    for source in args.sources:
        if not live(source.name,source.resolve(),directory,args.godot.resolve()):complete=False
    if not complete:raise SystemExit("Unmatched JP messages. See individual result.json files.")
