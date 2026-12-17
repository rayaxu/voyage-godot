from pathlib import Path
import json
v=Path(__file__).resolve().parents[2]/'voyage-catalog'
js=lambda p:json.loads(p.read_text(encoding='utf-8-sig'))
from PIL import Image
from collections import deque
w=2160
b=Image.open(v/'data/world_sea_tiles.png').convert('RGB').tobytes()[::3]
def water(k):
 return max(b[k],b[k+1],b[k+w],b[k+w+1])<128
har={p['id']:p['berth'] for p in js(v/'data/md_harbors.json')}
def loc(p):return p[1]*w+p[0]
def around(k):return [k+1,k-1,k+w,k-w]
def coast(x,y):
 return water(y*w+x) and any(not water(k) for k in around(y*w+x))
har[146]=[1717,549]
assert coast(*har[146])
def bfs(src):
 start=loc(har[src]);D={start:0};queue=deque([start])
 while queue:
  k=queue.popleft()
  for n in around(k):
   if n not in D and 1520<=n%w<=1980 and 370<=n//w<=845 and water(n):
    D[n]=D[k]+1;queue.append(n)
 return D

for src,dst,expected in [(51,122,270),(51,146,68),(146,122,202),(46,124,160),(46,47,None)]:
 steps=bfs(src).get(loc(har[dst]))
 print(src,dst,steps)
 assert steps==expected
