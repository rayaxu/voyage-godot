"""在解压目录运行 python 校验改稿.py [改稿文件.jsonl] 。只读校验，不改工程。"""
import sys,json,hashlib,re
from pathlib import Path
base=Path(__file__).resolve().parent
def read(p):return p.read_text(encoding="utf-8-sig")
def rows(p):return [json.loads(i) for i in read(p).splitlines() if i.strip()]
def require(ok,where):
    if not ok:raise ValueError(where)
def check(p):
    refs=rows(base/"索引"/"原始记录.jsonl")
    edits=rows(p)
    require(len(edits)==len(refs),"记录数变化")
    strings={}
    for path,digest in json.loads(read(base/"源码指纹.json")).items():
        source=base/"源码快照"/path
        require(hashlib.sha256(source.read_bytes()).hexdigest()==digest,"快照变更 "+path)
        strings[source.name]=read(source).splitlines()
    count=0
    for old,new in zip(refs,edits):
        key=old['键']
        require('改稿' in new and {**new,"改稿":""}==old,"元数据或原文变化 "+key)
        f,n,c=key.split(':')
        raw=json.JSONDecoder().raw_decode(strings[f][int(n)-1][int(c)-1:])[0]
        require(raw==old['原文'],"源位置不符 "+key)
        s=new['改稿']
        require(isinstance(s,str),key+" 改稿应为文本")
        if not s:continue
        require(old['范围']!='参照',key+" 参照项请留空")
        require(s.strip() and not any(x in s for x in '\r\n\t'),key+" 空白或换行")
        require(re.findall(r'%[sdif%]',s)==re.findall(r'%[sdif%]',raw),key+" 格式占位")
        require(re.findall(r'^#\d+',s)==re.findall(r'^#\d+',raw),key+" 分支编号")
        if raw.startswith('#'):
            require(s.count('/')==raw.count('/') and all(i.strip() for i in re.sub(r'^#\d+','',s).split('/')),key+" 分支文本")
        if raw.startswith('我叫恩斯特'):require(s.startswith('我叫恩斯特'),key+" 重逢识别开头")
        if len(s)>len(raw)*1.3+5:print("请实机复查字数",key)
        count+=1
    print("通过，共",len(refs),"条记录，已填",count,"条。未写入任何游戏文件。")
if __name__=='__main__':check(Path(sys.argv[1]) if len(sys.argv)>1 else base/"台词编辑.jsonl")
