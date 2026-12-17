"""Audit cold controller runs against manually read MD JP screens. Never drives either client."""
import json,html,hashlib,sys,re,os
from pathlib import Path
from PIL import Image
from opening_audit import signature,read,require
HERE=Path(__file__).resolve().parent
GAME=HERE.parents[1]/'voyage-catalog'
def jp_page(im):
    # JP puts the parchment above or below the speaker. Use the three rows
    # of text only, excluding the moving arrow and the surrounding room.
    gray=im.convert('L')
    def brightness(y):
        return sum(gray.crop((56,y,221,y+44)).histogram()[181:])
    y=max([24,152],key=brightness)
    band=gray.crop((18,y,228,y+47)).point(lambda x:255 if x>65 else 0)
    return str(y)+'-'+hashlib.sha256(band.tobytes()).hexdigest()[:24]

def plain(s):
    return ''.join(s.replace(' / ','').split()).replace('{玩家名}','约翰').replace('{称呼}','法雷尔')

ROOMS=read(GAME/'data/md_rooms.json')['rooms']
def at_actor(g,m,room):
    # Controller coordinates in the cropped room are relative to its tile origin.
    r=ROOMS[room]
    origin=r['grid_origin_px']
    left,top,*_=r['source']['viewport_crop_px']
    _,_,x,y=m['camera_and_player']
    return g.get('room_cell')==f'({x-(left+origin[0])//16}.0, {y-(top+origin[1])//16}.0)'

def check_hold(m):
    raw=m['hold_raw']
    return {str(raw[12+i]):raw[2+i*2]*256+raw[3+i*2] for i in range(5) if raw[12+i]!=255}

def audit(md,gd,limit=None):
    pages=read(HERE/'joao_md_pages.json')
    known=read(HERE/'opening_md_reference.json')
    lines=read(GAME/'data/story_zh.json')['captains']['joao']['lines']
    a,b=read(md/'actions.json'),read(gd/'actions.json')
    if limit:
        n=next(i+1 for i,r in enumerate(a) if r['id']==limit)
        a,b=a[:n],b[:n]
    require(a==b and a and a[0]['id']=='boot','plans do not match')
    for folder in [md,gd]:
        meta=read(folder/'run.json')
        require(meta['rom_crc32']=='E040F0DA' and meta['pad_only'] and not meta['native'] and not meta.get('continuation'),'wrong mode')
    log=(gd/'gd.log').read_text(encoding='utf8',errors='replace')
    require('ERROR:' not in log and 'leaked at exit' not in log,'Godot errors')
    focus=dict(start='新游戏',select='选择约翰',right='选择卡特琳娜',down='选择皮耶特罗',left='选择恩斯特',up='选择约翰',
        profile='选择此人',cancel='选择约翰',reselect='选择此人',rename='更改姓名',keep='开始航程',quote='好',stay='住宿')
    ui=dict(rocco='跑到哪',street_j='嘀嘀咕咕',monologue='念叨',whale='红鲸亭',gift15='收到1000金币',
        wakecustom='【0】0',ten='【1】0',twenty='【2】0',ones='2【0】',one='2【1】',two='2【2】',
        sethour='22:00',agree='5月18日22:00',wake8='5月19日08:00',grant2='托司祭捐给穷人',
        grant4='2000金币',finishmenu='阿门',plan21='主计长',plan27='出航',plan29='出港')
    focus.update(tradeMenu="商品买入", seeGoods="乳制品　36", replyNo="乳制品　36", goodsRight="鱼肉　24",
        goodsUp="岩盐　45", noDeal="【0】0", qty="【0】0", forty4="【4】0", amount="【0】0", buyTen="【1】0",
        leaveList="商品买入", leaveCounter="", portMenu="出航", supplyChoice="补给", askSupply="全部补给",
        supplyNext="确定", supplyReceipt="出航")
    ui.update(tradeGreetings="欢迎光临",buyGoods="买入税20%",firstGood="价钱还算公道",cost="乳制品每箱36金币",
        goodsSalt="价钱还算公道",saltOffer="岩盐每箱45金币",offer40="44金币",merchant="每箱42金币",
        qtyanswer="按42金币成交",agreed="空舱78",amount="0–78",askSupply="空舱68",supplyNext="淡水34桶，粮食34桶，共需680金币",
        castOff="17天",nav2="自动航行",navPorts="塞维利亚",roads="停靠塞维利亚",sevConfirm="塞维利亚")
    expected_stock={"乳制品":36,"鱼肉":24,"橄榄油":33,"葡萄酒":43,"棉织品":79,"天鹅绒":91,"麻布":56,"染料":145,"武器":145,"岩盐":45}
    focus.update(sevMenu='好',helmLesson11='出航',helmLesson12='确认出港',ceutaPage='马赛',ceutaPage3='雅典',
        ceutaChoiceD='休达',ceutaWait='停靠',ceutaLevels='入港',ceutaReady='出航',ceutaDepart='确认出港')
    ui.update(sevSpeak='当船长还没多久',sevMenu='让船开起来',helmLesson1='最起码',helmLesson2='水手',helmLesson3='酒馆',
        helmLesson4='粮食和淡水',helmLesson5='出港所',helmLesson6='每艘船',helmLesson7='旗舰',helmLesson8='旅店',
        helmLesson9='水手',helmLesson10='尽管放心',helmLesson12='14天',sevCompass='自动航行',atStrait='发现了休达',
        ceutaPage3='休达',ceutaWait='停靠休达',ceutaConfirm='提督的航海等级',enterCeuta='恩里科',ceutaOfficer='多明戈',
        ceutaLevels='休达',ceutaQuote='淡水19桶，粮食19桶，共需361金币',ceutaDepart='17天')
    focus.update(westFlag="停靠",selectFlag="入港",madeiraMenu="出航",madeiraPrice="确定")
    ui.update(westMadeira="60金币",islandSouth="马德拉",selectFlag="西非地区",madeiraPrice="淡水10桶，粮食10桶，共需190金币")
    waypoints=read(gd/'run.json').get("waypoints",False)
    passage=read(gd/'run.json').get("passage",False)
    changes={}
    ports={'santa':(58,100),'arguin':(62,150),'bathurst':(63,200),'bissau':(60,250),'abidjan':(65,300),'jorge':(59,350)}
    arrivals={prefix+('Arrive' if prefix=='santa' else 'Entry'):entry for prefix,entry in ports.items()}
    cards={prefix+'Card':entry for prefix,entry in ports.items()}
    cards['abidjanLevel']=ports['abidjan']
    for prefix in ports:
        focus.update({prefix+'Menu':'出航',prefix+'Down':'补给',prefix+'Supply':'全部补给',prefix+'Price':'确定',prefix+'Depart':'确认出港'})
    waits={}; gd_frame=0
    mode="相同按键、按航标调整等待时间" if waypoints else "相同按键、相同帧数"
    if passage: mode="按航标和实际弹窗操作，分支输入单列"
    frame=0
    checks=[];errors=[];clocks=[];pairs=[]
    expected_cash=0
    voyage=False
    for key,ref in pages.items():
        if key in ('grant4','gift15','payout'):continue
        require(len(ref.get('jp',''))>=24,'invalid screen signature')
    for row in a:
        key=row['id']
        require(key.isidentifier() and row['gd']==row['md'] and row['gd']!='enter',key+' asymmetric or recovery input')
        frame+=row['hold']+row['wait']
        m=read(md/f'md_{key}.json');g=read(gd/f'gd_{key}.json')
        waited=g.get('actual_wait',row['wait'])
        omission=g.get("omitted","")
        extras=g.get("extras",[])
        if omission or extras:
            require(passage,key+" unexpected input changes")
            changes[key]={"omitted":omission,"extra":[]}
            for x in extras:
                require(x['cause'] in ('StormHit','MonthlyPay','Forecast','NavigationPromotion') and x['button']=='j' and x['hold']==5,key+' recovery action')
                require(gd_frame<=x['frame']<g['frame'],key+' recovery timing')
                with Image.open(gd/('gd_'+x['id']+'.png')) as im: im.verify()
                changes[key]["extra"].append((x['cause'],x['id']))
                gd_frame+=6
        if omission:
            require(waited==0 and 'cue_reached' not in g,key+' omitted timing')
        elif 'cue_reached' in g:
            require(waypoints and 1<=waited<=(4200 if key=='guineaNight' else 1500),key+' wait not allowed')
            waits[key]=dict(md=row['wait'],gd=waited,reached=g['cue_reached'])
        else:require(waited==row['wait'],key+' unexpected wait')
        if not omission: gd_frame+=row['hold']+waited
        require(g['frame']==gd_frame and m['frame']==frame and g['controller_ui'],key+' frame/UI')
        img=Image.open(md/f'md_{key}.png')
        with Image.open(gd/f'gd_{key}.png') as capture:
            require(capture.size==(960,540),key+' viewport')
            capture.verify()
        text=plain(''.join(g['labels']))
        tags=[];fail=[]
        def test(result,tag):
            (tags if result else fail).append(tag)
        if 'cue_reached' in g:test(g['cue_reached'],'航标')
        if key in known:test(signature(img,key)==known[key],'日版画面')
        if key in focus:test(g['focus_text']==focus[key],'焦点')
        if key in ui:test(ui[key] in text,'提示')
        if key in pages:
            ref=pages[key]
            test(jp_page(img) in (ref['jp'],ref.get('jp_cursor_off')),'日版对白')
            i,*span=map(int,ref['msg'].split(':'))
            s=lines[i]['text'].split(' / ')
            if span:s=s[span[0]:span[1]+1]
            expect=plain(''.join(s))
            test(bool(expect) and expect in text,'简中%04d'%i)
        if key in ('monologue','news'):test(('红鲸亭' if key=='monologue' else '公爵') not in text,'分页')
        if key=='gift15':expected_cash=1000
        if key=='grant4':expected_cash=2000
        if key=='cash':expected_cash=4500
        if key=='placeOrder':expected_cash=4080
        if key=='supplyPay':expected_cash=3400
        if key=='ceutaPaid':expected_cash=3039
        if key=='westMadeira':expected_cash=2979
        if key=='madeiraPaid':expected_cash=2789
        if key in ['arguinPaid','bathurstPaid','bissauPaid','abidjanPaid']:
            expected_cash={'arguinPaid':2489,'bathurstPaid':2369,'bissauPaid':2293,'abidjanPaid':1993}[key]
        if key=='yardRepairPay':expected_cash=1053
        if key=='jorgeAskPrice':expected_cash=1273
        if key=='jorgePaid':expected_cash=1093
        if key in arrivals or key=='gulfEntry':voyage=False
        if key in [prefix+'Cast' for prefix in ports]:voyage=True
        if key=='madeiraArrive':voyage=False
        if key=='madeiraLeave':voyage=True
        if key in ('plan30','sailCheck','sevCast','ceutaEmbark'):voyage=True
        if key=='ceutaEntry':voyage=False
        if key=='enterSeville':voyage=False
        if key=='enterLisbon':voyage=False
        if g.get('page')=='play':
            if not voyage:
                test(m['cash']==g['cash']==expected_cash,'金币')
                if g.get('location') in ('street','square') or ('cell' in g and g['location']!='summons'):
                    x,y,u,v=m['camera_and_player']
                    test(not m['inside'] and [x+u,y+v]==g.get('cell'),'街道位置')
                elif g.get('location')!='summons':
                    test(bool(m['inside']),'室内')
                if key in ('agree','wake8'):test(m['tick']==g['tick'],'起床时刻')
                if g.get('tick')!=m['tick']:clocks.append(key)
            else:
                if key=='gulfCard':test(g.get('arrival_port')==m['port']==59,'圣乔治返航')
                elif key in cards:
                    test(g.get('arrival_port')==m['port']==cards[key][0],'靠泊登记')
                elif key=='selectFlag':
                    test(g.get('arrival_port')==m['port']==57,'靠泊登记')
                elif key in ('ceutaConfirm','enterCeuta','ceutaOfficer','ceutaLevels'):
                    test(g.get('arrival_port')==m['port']==26,'靠泊登记')
                elif key=='sevConfirm':
                    test(g.get('arrival_port')==m['port']==1,'靠泊登记')
                elif key=='confirmLisbon':
                    test(g.get('arrival_port')==m['port']==0,'靠泊登记')
                else:
                    test(g['location']=='sea' and m['port']==255,'出海')
                test(g['cash']==m['cash']==expected_cash,'金币')
                if g.get('tick')!=m['tick']:clocks.append(key)
                if key=='plan30':
                    base=(m['tick'],g['tick'])
                if key in ('plan30','sea1','sea2','sea3','sea4','sea5'):
                    test((m['tick']-base[0])%48==(g['tick']-base[1])%48,'经过时间')
                    test(m['ship']==g['ship'],'船位')
                if key in ('sea1','sea2','sea3','sea4','sea5'):
                    date=['19','19','20','20','21'][int(key[-1])-1]
                    test(g['date']=='1522年5月'+date+'日','海上日期')
            if key in ['dock4','church','priest20','grant4','pier','plan29','plan30','sea1','sea2','sea3','sea4','sea5','southCoast','stow19']:
                test(all(g[c]==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in ('exit','home39','gift28','night18','dock4','exitPew','churchOut'):
                for label,record in [('日',m),('中',g)]:
                    test(1<=(record['tick']-previous[label])%48<=3,label+'设施耗时')
            previous={'日':m['tick'],'中':g['tick']}
            if key=='stow19':test(g.get('stowaway')==20,'偷渡客末页')
            if key=='stow20':test(g.get('stowaway')==-2 and len(g['members'])==4,'多明戈入队')
            if key in ['outfit','shopEmpty','toCounter','speak','wares','sellList','askPrice','sold','cash']:
                _,_,x,y=m['camera_and_player']
                test(g.get('room_cell')==f'({x}.0, {y}.0)','店内位置')
            if key=='listItems':test(all(s in text for s in ['望远镜','刺剑']),'货柜')
            if key=='askPrice':test('银发饰' in text and '浮雕' in text,'物品说明')
            if key=='sold':test('2500' in text and '银发饰' in g['items'],'报价')
            if key=='cash':test('银发饰' not in g['items'],'交割')
            if key in ('market','counterUp','talk','approach','tradeGreetings','placeOrder','pier2','toOfficer','officer'):
                test(at_actor(g,m,'pier' if key in ('pier2','toOfficer','officer') else 'market'),'室内位置')
            if key in ('seeGoods','placeOrder'):
                test(all(plain(name+str(price)) in text for name,price in expected_stock.items()),'十种报价')
            if key in ('seeGoods','replyNo','agreed','amount','buyTen'):test(g.get('manifest')=={},'尚未装船')
            if key in ('placeOrder','outMarket','askSupply','supplyPay','sailCheck','enterSeville'):
                test(g.get('manifest')==check_hold(m)=={'16':10},'岩盐10箱')
            if key in ('askSupply','supplyNext','supplyPay','supplyReceipt','castOff','sailCheck','atSea2','nav2','goSeville','sevilleWind','cape','bay','roads','enterSeville'):
                test(all(g[c]==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in ('atSea2','nav2','goSeville','sevilleWind','cape','bay','roads'):
                test(g.get('ship')==m['ship'],'海上坐标')
            if key=='enterSeville':
                test(g['port']==m['port']==1 and g['date']=='1522年5月24日','塞维利亚日期港口')
            if key in ('sevPier','sevWalk','sevSpeak','portCeuta','ceutaClerk','ceutaAsk'):
                test(at_actor(g,m,'seville_pier' if key.startswith('sev') else 'ceuta_pier'),'室内位置')
            if key in ('plan30','sailCheck') and 'flagship' in m and 'flagship' in g:
                test(m['flagship']==[27,27,90,75] and g['flagship']==[27,27,0,0],'初始耐久与操帆')
            if key in ('jorgeYard','jorgeWork','jorgeCounter','jorgeWelcome','yardFinish'):
                test(at_actor(g,m,'jorge_shipyard'),'造船厂站位')
            if key=='jorgeOptions':test('四十年' in text and g['focus_text']=='好','造船教程')
            if key=='shipLesson10':test('船体修理' in text and g['focus_text']=='新造船','造船厂菜单')
            if key=='yardThird':test(g['focus_text']=='船体修理','修理焦点')
            if key=='yardWhich':
                h,mx,r,p=m['flagship']
                test((mx-h+90-r+75-p)*20==940,'日版修理费')
                state=g.get('flagship',[])
                if len(state)==4:
                    health,limit,rudder,drive=state
                    due=(limit-health+rudder+drive)*20
                    test((str(due)+'金币' in text if due>0 else '没坏' in text),'修理报价')
                    test([h,mx,90-r,75-p]==state,'三项损伤')
                else: test(False,'船况缺失')
            if key=='yardRepairPay':
                before=read(gd/'gd_yardWhich.json')
                state=before.get('flagship',[])
                if len(state)==4:
                    h,limit,rudder,drive=state
                    test(before['cash']-g['cash']==20*(limit-h+rudder+drive) and g.get('flagship')==[limit,limit,0,0],'按损伤结算')
                else:test(False,'修理前船况缺失')
                test(m['flagship']==[24,24,90,75] and m['cash']==1053,'日版修复后船况')
            if key=='yardDone':test('没坏' in text and g.get('cash')==read(gd/'gd_yardRepairPay.json').get('cash'),'重复修理不扣款')
            if key in ('jorgeMarket','jorgeMerchant','jorgeTrade'):test(at_actor(g,m,'jorge_market'),'圣乔治交易所站位')
            if key=='saleLesson12':test(g['focus_text']=='商品买入','卖货前柜台')
            if key=='jorgeSalt':test('岩盐1022' in text,'岩盐回收行情')
            if key=='jorgeAskPrice':
                before=read(gd/'gd_jorgeTen.json')
                test(g.get('manifest')==check_hold(m)=={},'岩盐售罄')
                test(g.get('cash',0)-before.get('cash',0)==220,'卖出实收')
            if key in arrivals:
                port,fame=arrivals[key]
                test(g.get('port')==m['port']==port,'进港')
                test(g.get('adventure')==m.get('adventure',fame)==fame,'累计冒险声望')
            if key in [p+s for p in ports for s in ('Pier','Walk','Ask')]:
                test(at_actor(g,m,'madeira_pier'),'室内位置')
            if key in arrivals or key in [p+s for p in ports for s in ('Price','Paid','Cast','Ocean')]:
                test(g.get('manifest')==check_hold(m)==({} if key.startswith('jorge') and key!='jorgeEntry' else {'16':10}),'货舱')
                test(all(g.get(c)==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in [p+'Ocean' for p in ports]:
                test(g.get('ship')==m['ship'],'海上坐标')
            if key in ('guineaAccept','guineaMorning','guineaNight','guineaSail','guineaDown'):
                test(all(g.get(c)==m[c] for c in ['food','water','crew']),'上陆补给')
            if key=='guineaAccept': test(g.get('focus_text')=='出航' and '应急修理' in text,'上陆菜单')
            if key=='guineaWait': test(g.get('focus_text')=='待机','待机焦点')
            if key=='guineaLaunch': test('要出航吗' in text,'出航确认')
            if (key in arrivals or key in ('enterLisbon','enterSeville','ceutaEntry','madeiraArrive')) and 'sailors' in m:
                crew=g.get('training',{}).get('crew_training',{})
                for index in (0,69,70,71):
                    entry=crew.get('md_crew_%03d'%index if index else 'joao',{})
                    ref=m['sailors'][str(index)]
                    test(entry.get('level')==ref['level'] and entry.get('xp')==ref['xp'],'航海经验%d'%index)
            if key in ('sevCast','sevSea','sevCompass','southCeuta','holdSouth','westMouth','southStrait','westStrait','crossChannel','atStrait','ceutaNext','ceutaDock','ceutaWest','ceutaWait','ceutaOutbound'):
                test(g.get('ship')==m['ship'],'海上坐标')
                test(all(g[c]==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in ('ceutaEntry','ceutaQuote','ceutaPaid','ceutaEmbark'):
                test(g.get('manifest')==check_hold(m)=={'16':10},'岩盐10箱')
                test(g['port']==m['port'] or key=='ceutaEmbark','休达港口')
                test(all(g[c]==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in ('madeiraPier','madeiraWalk','madeiraAsk'):
                test(at_actor(g,m,'madeira_pier'),'室内位置')
            if key in ('islandSouth','westFlag','madeiraArrive','leavingMadeira'):
                test(g.get('adventure')==50,'马德拉发现声望')
            if key in ('westMadeira','payJune','islandSouth','madeiraArrive','madeiraPaid','leavingMadeira'):
                test(all(g[c]==m[c] for c in ['food','water','crew']),'粮水船员')
            if key in ('westAtlantic','westMadeira','islandSouth','westFlag','leavingMadeira'):
                test(g.get('ship')==m['ship'],'海上坐标')
            if key=='bookSea': test('航海日志' in text,'信息菜单')
            if key=='navSea': test('自动航行' in text,'航行菜单')
            if key=='destination': test('里斯本' in text and '塞维利亚' in text,'目的港')
            if key=='toLisbon':test('停靠里斯本' in text,'靠泊确认')
            if key=='confirmLisbon':test('里斯本' in text and '入港' in text,'入港提示')
            if key=='enterLisbon':test(g.get('location')=='square' and m['port']==g['port']==0 and g['food']==m['food'] and g['water']==m['water'],'里斯本回港')
            if key=='night18':test('银发饰' in g['items'],'银发饰')
            if key=='priest20':test(g['enrico'],'神父入队')
            if key=='plan26':test(g['accountant']=='md_crew_070' and g['vice']=='md_crew_069','任命')
        if fail:errors.append((key,fail))
        if tags:checks.append(key)
        pairs.append((key,str(frame) if not waypoints else str(frame)+"/"+str(gd_frame),row['gd'],tags,fail,m.get('tick'),g.get('tick')))
    summary=dict(last=a[-1]['id'],frames=frame,gd_frames=gd_frame,waypoint_waits=waits,changed_inputs=changes,paired=len(a),checked=len(checks),errors=errors,clock_differences=clocks)
    (gd/'audit.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2),encoding='utf8')
    h=['<!doctype html><meta charset=utf-8><title>约翰篇逐项复核</title><style>body{background:#201c17;color:#e9d5ac;font:16px system-ui;margin:3%}img{max-width:100%;image-rendering:pixelated;vertical-align:middle}article{border-top:1px solid #86714d;margin:22px 0}strong{color:#ff8971}a{color:#d8be84}</style><h1>约翰篇 · 日版 MD 与 Godot</h1>',
       f'<p>{mode}，左侧日版，右侧简中。共 {len(a)} 组，{len(changes)} 处有分支操作，{len(errors)} 组检查未通过。空白项只留图。未对画风、全文译意或未走分支作自动判定。时钟以半小时为单位，未相等的读数单独列出。</p>']
    for key,frame,button,tags,fail,t1,t2 in pairs:
        timing=f"　等待 {waits[key]['md']}/{waits[key]['gd']} 帧" if key in waits else ""
        if key in changes:
            change=changes[key]
            timing+="　"+html.escape(change['omitted'])+"".join(f' <a href="gd_{i}.png">额外确认 {cause}</a>' for cause,i in change['extra'])
            if change['omitted']:button+='（仅日版）'
        h.append(f'<article id="{key}"><p>{key} · {button} · {frame} 帧{timing}　{"、".join(tags) or "仅留图"} <strong>{"、".join(fail)}</strong>　时钟 {t1} / {t2}</p><img loading=lazy width="32%" src="{Path(os.path.relpath(md,gd)).as_posix()}/md_{key}.png"> <img loading=lazy width="64%" src="gd_{key}.png"></article>')
    (gd/'index.html').write_text(''.join(h),encoding='utf8')
    print(summary['last'],len(a),len(checks),len(errors),errors[:20],'clock mismatches',len(clocks))
    return bool(errors)

if __name__=='__main__':
    sys.exit(audit(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3] if len(sys.argv)>3 else None))
