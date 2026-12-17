"""Validate captures against reviewed JP pixels and independent controller-only observations.
Exits 1 on a reproduced discrepancy, 2 on an invalid/incomplete run. Never upgrades a change to a pass.
"""
import json, hashlib, html, sys
from pathlib import Path
from PIL import Image
HERE=Path(__file__).resolve().parent
def read(p):
    return json.loads(p.read_text(encoding="utf8"))

def rect(name):
    if name in ('title','start'): return (25,160,226,189)
    if name in ('select','right','down','left','up','cancel'): return (0,0,256,224)
    if name in ('profile','reselect','rename','keep'): return (80,22,238,78)
    if name=='accept': return (70,150,230,172)
    return (69,21,234,73)
def signature(image, name):
    im=image.crop(rect(name))
    if name in ('title','start','profile','reselect','rename','keep','accept','rocco','street_j','street_return','appear','monologue','whale','walk','tavern','lucia','scold','news','duke'):
        im=im.convert("L").point(lambda x: 255 if x>65 else 0)
    return hashlib.sha256(im.tobytes()).hexdigest()

def require(test,why):
    if not test: raise ValueError(why)

def visible(state):
    return {k:v for k,v in state.items() if k not in ('focus','frame','devices')}
def text(state):
    return ' '.join(state['labels'])

def findings(g,strict):
    rows=[]
    if g['start']['page']=='select':
        rows.append(('start','流程差异','日版按 Start 后显示新游戏和继续，Godot 已进入六人选择。'))
    if g['rename']['page']=='play':
        rows.append(('rename','流程差异','日版单独询问是否改名。Godot 在人物介绍页提供姓名栏，随后直接进城。'))
    if '跑到哪' in text(strict['rocco']) and visible(strict['rocco'])==visible(strict['street_j']):
        rows.append(('street_j','确认失效','洛克第一句按 J 后，日版进入抱怨，Godot 的“继续”有焦点但未翻页。'))
    if '跑到哪' in text(strict['duke']):
        rows.append(('duke','操作阻断','仅手柄路线结束时，MD 已转达召见，Godot 仍停在第一句。'))
    if '公爵还在等' in text(g['street_return']):
        rows.append(('street_return','已核错译','日版此页是洛克抱怨少爷总这样。现有中文提前说公爵在等。对应 opening_view.gd 的 0x08067C。'))
    if '红鲸亭' in text(g['monologue']) and '念叨' in text(g['monologue']):
        rows.append(('monologue','分页差异','约翰的两页自言自语合为一页，日版下一页才提红鲸亭。'))
    if '公爵' in text(g['news']) and '约翰' in g['duke']['labels']:
        rows.append(('news','分页差异','Godot 将洛克找人和公爵召见放在同一页，下一次确认已轮到约翰。'))
    return rows

def validate(root):
    refs=read(HERE/'opening_md_reference.json')
    plans=read(root/'tap6/actions.json')
    from opening_compare import commands
    require(plans==commands(HERE/'opening_pad.txt',6),'action plan changed')
    names=[r['id'] for r in plans]
    require(len(refs)==25 and set(refs)<=set(names),'incomplete JP reference')
    runs={}
    expected=read(root/'tap6/run.json')
    require(expected['rom_crc32']=='E040F0DA','ROM')
    for folder in ('tap6','tap4','tap8','native','strict'):
        path=root/folder
        meta=read(path/'run.json')
        native=folder=='native'
        strict=folder=='strict'
        hold={'tap4':4,'tap8':8}.get(folder,6)
        require(meta['native']==native and meta['pad_only']==strict and meta['hold']==hold,folder+' wrong mode')
        require(meta['rom_crc32']==expected['rom_crc32'],folder+' wrong ROM')
        require(meta['source']==expected['source'],folder+' mixed versions')
        log=(path/'gd.log').read_text(encoding='utf8',errors='replace')
        require('ERROR:' not in log and 'SCRIPT ERROR' not in log and 'leaked at exit' not in log, folder+' engine error, see gd.log')
        plan=read(path/'actions.json')
        require(len(plans)==len(plan),folder+' length')
        states={}
        frame=0
        for base,cmd in zip(plans,plan):
            key=cmd['id']
            want=dict(base,hold=hold if base['hold'] else 0)
            if strict and want['gd']=='enter': want['gd']='-'
            require(cmd==want,folder+' route '+key)
            frame+=cmd['hold']+cmd['wait']
            s=read(path/('gd_'+key+'.json'))
            require(s['controller_ui'] and s['frame']==frame,folder+' controller/frame '+key)
            states[key]=s
            if native: continue
            m=read(path/('md_'+key+'.json'))
            require(m['frame']==frame,folder+' MD frame '+key)
            with Image.open(path/('md_'+key+'.png')) as shot:
                if key in refs:
                    require(signature(shot,key)==refs[key],folder+' JP reference changed at '+key+'; inspect before comparing')
            with Image.open(path/('gd_'+key+'.png')) as shot:
                require(shot.size==(960,540) and shot.convert('L').getextrema()[1]>60,folder+' blank '+key)
            if key in ('rocco','street_j','street_return','tavern'):
                require(m['tick']==s['tick']==16 and m['port']==s['port']==0,folder+' port/clock '+key)
        runs[folder]=states
    g=runs['tap6']
    for folder in ('tap4','tap8','native'):
        for key in names:
            require(visible(g[key])==visible(runs[folder][key]),folder+' changed visible state '+key)
    for key in names[:names.index('street_return')]:
        require(visible(g[key])==visible(runs['strict'][key]),'pad-only prefix '+key)
    for key in ('rocco','street_j','street_return','tavern','lucia','duke'):
        require(Image.open(root/'strict'/('md_'+key+'.png')).tobytes()==Image.open(root/'tap6'/('md_'+key+'.png')).tobytes(),
                'JP diverged without JP input change '+key)
    for key,person in zip(('select','right','down','left','up','cancel'),('约翰','卡特琳娜','皮耶特罗','恩斯特','约翰','约翰')):
        require(g[key]['focus_text']=='选择'+person,key+' unexpected selection')
    require(g['rocco']['focus_text']=='继续' and not g['rocco']['motion'],'street not ready')
    for key,phrase in [('rocco','跑到哪'),('tavern','稀客'),('lucia','鲁特琴'),('scold','口气'),('accept','推辞')]:
        require(phrase in text(g[key]),key+' review state or translation')
    issues=findings(g,runs['strict'])
    # If known problems disappear, this baseline must be explicitly reviewed.
    require(len(issues)==7,'behavior changed; verify fixes independently before recalibrating')
    return plans,runs,issues,len(refs)
def report(root,plans,runs,issues,count):
    esc=html.escape
    names={'boot':'开机','intro':'帆船片头','title':'等待开始','start':'按 Start','select':'进入选人','right':'向右','down':'向下',
        'left':'向左','up':'向上','profile':'人物介绍','cancel':'退回选人','reselect':'再次确认','rename':'改名提示','keep':'保留姓名',
        'arrival':'进城','rocco':'洛克呼喊','street_j':'街头首次确认','street_return':'洛克抱怨','appear':'约翰出现',
        'monologue':'约翰自言自语','whale':'提到红鲸亭','walk':'走进酒馆','tavern':'老板娘问候','lucia':'歌姬邀约',
        'scold':'老板娘责备','accept':'约翰答应','music':'移动到歌姬前','news':'洛克在找人','duke':'转达公爵召见'}
    cards=[]
    index=[]
    for i,r in enumerate(plans):
        key=r['id']
        code='等待' if not r['hold'] else ('Godot 单独补按回车' if r['gd']=='enter' else '仅 MD 按 Start' if r['gd']=='-' else '两边按 '+r['gd'].upper())
        def img(run,side,caption):
            url=f'{run}/{side}_{key}.png'
            return f'<figure><figcaption>{caption}</figcaption><a href="{url}"><img alt="{caption}" loading="lazy" src="{url}"></a></figure>'
        images=img('tap6','md','日版 MD')+img('strict','gd','Godot · 仅手柄')+img('tap6','gd','Godot · 允许补按')
        below=''.join(f'<p><strong>{status}</strong>　{note}</p>' for k,status,note in issues if k==key)
        if below:index.append(f'<a href="#{key}">{names[key]}</a>')
        labels=' · '.join(runs['tap6'][key]['labels'])
        cards.append(f'<section id="{key}"><h2>{i+1:02d}　{names[key]}</h2><span>{code}　/　{r["hold"]} 帧输入，等待 {r["wait"]} 帧</span>{below}<div class="cols">{images}</div><p>补按路线可见文字　{esc(labels) or "无"}</p><a href="tap6/gd_{key}.json">Godot 状态</a>　<a href="tap6/md_{key}.json">MD 原始采样</a>　<a href="#top">回到目录 ↑</a></section>')
    doc="""<!doctype html><html lang="zh-Hans"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>约翰开篇｜后台验证</title>
<style>body{font:16px/1.65 "Microsoft YaHei",sans-serif;margin:auto;background:#121e25;color:#f9f2d9;max-width:1450px;padding:32px}h1,h2{font-family:serif;letter-spacing:.03em}h2{margin:0}a,span,figcaption{color:#e9c680}strong{color:#ffab82}small{color:#b2d5ce}p{max-width:78em}section{margin:2em 0;padding:2em 0;border-top:1px solid #456067}figure{margin:0}img{width:100%;height:auto;image-rendering:pixelated}.cols{display:grid;grid-template-columns:0.75fr 1fr 1fr;gap:1em;margin:16px 0}nav a{display:inline-block;margin-right:1em} @media(max-width:880px){.cols{display:block}figure{margin-bottom:20px}body{padding:12px}}</style>
<small id="top">2026.12.12　/　里斯本　/　日版 MD × Godot 4.5.2</small>
<h1>约翰开篇 · 手柄测试未通过</h1>
<p>最早的操作阻断出现在洛克第一句。只按手柄时，日版进入酒馆并转达公爵召见，Godot 一直停在街头。右栏补按了三次回车，仅用于继续检查后面的内容。</p>
<p>MD 从用户的日版 ROM 开机，Godot 从标题开始。按同一清单分开运行，按键节点对照，非实时同步或逐帧锁定。J 为确认，K 为取消。左侧按 MD 剧情起名，出现分歧后请按三张画面各自的进度判断。</p>
<p>校准检查了四、六、八帧短按下的可见文字、焦点文字和游戏状态，并用正常主场景复核六帧输入。日版核对了 COUNT 处已人工审阅的图像区域。未核对所有像素、真实手柄驱动、音频或延迟。错译判断源于人工对照，只能自动识别已登记的具体问题。</p>
<p>当前只用已核实的港口编号和时钟核对 RAM，角色尚无可用船队时不比较其他原始字段。点击图片可看原尺寸。</p>
<nav>""".replace('COUNT',str(count))+' '.join(index)+'</nav>'+''.join(cards)+'</html>'
    (root/'index.html').write_text(doc,encoding='utf8')
    (root/'findings.json').write_text(json.dumps(dict(calibration='matched',gameplay='blocked',checkpoints=len(plans),
        reference_regions=count,findings=issues),ensure_ascii=False,indent=2),encoding='utf8')

if __name__=='__main__':
    root=Path(sys.argv[1])
    try:
        report(root,*validate(root))
    except (OSError,ValueError,KeyError,TypeError) as e:
        print('INVALID OR CHANGED:',e)
        sys.exit(2)
    print('Calibration reproduced the observed discrepancies. Gameplay BLOCKED.')
    sys.exit(1)
