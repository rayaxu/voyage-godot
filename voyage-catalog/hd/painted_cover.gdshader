shader_type canvas_item;
render_mode unshaded;
uniform sampler2D coordinates : filter_linear, repeat_disable;
uniform sampler2D scenery : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 feet;
uniform vec2 cast_dir;
uniform bool shade=false;
uniform int nblocks=0;
uniform int ntrees=0;
uniform vec4 roofs[32];
uniform vec4 groves[48];
uniform float roots[48];
varying vec2 pos;
void vertex(){pos=origin+VERTEX;}
float cover_at(vec2 q,float foot){
 float masks=0.;
 for(int i=0;i<nblocks;i++){
  vec4 r=roofs[i];
  if (foot>=r.w || q.y<r.y-1. || q.y>r.w+1. || q.x<r.x-1. || q.x>r.z+1.)continue;
  vec2 edge=min(q-r.xy,r.zw-q);
  masks=max(masks,smoothstep(-.7,.59,min(edge.x,edge.y))*(1.-smoothstep(r.w-1.6,r.w,foot)));
 }
 vec3 c=texture(scenery,q/vec2(textureSize(scenery,0))).rgb;
 for(int j=0;j<ntrees;j++){
  vec4 g=groves[j];
  if(foot>roots[j]+2.) continue;
  vec2 p=(q-g.xy)/max(vec2(1.),g.zw);
  float d=dot(p,p);
  float trunk= (1.-smoothstep(.08,.173,abs(p.x)))*step(.2,p.y)*step(q.y,roots[j]);
  float edge=1.-smoothstep(.54,1.13,d);
  float leaf=.48+.48*smoothstep(-.012,.113,c.g-c.r+.026);
  float dark=1.-smoothstep(.18,.51,c.r);
  float opacity=min(1.,edge*(max(leaf,dark)+.34*edge));
  opacity=max(opacity,trunk*max(dark,smoothstep(.029,.140,c.r-c.g)));
  masks=max(masks,opacity*(1.-smoothstep(roots[j]-1.,roots[j]+2.,foot)));
 }
 return masks;
}
void fragment(){
 vec2 q=texture(coordinates,(pos*.0625+.5)/65.).rg;
 float fy=texture(coordinates,(feet*.0625+.5)/65.).g;
 float cover=cover_at(q,fy);
 if(shade){
  vec2 d=(pos-feet+vec2(0.,1.1))*vec2(1.,2.95);
  vec2 b=cast_dir*vec2(1.,2.95);
  float v=clamp(dot(d,b)/max(.001,dot(b,b)),0.,1.);
  float contact=1.-smoothstep(3.1,10.,length(d));
  float penumbra=1.-smoothstep(2.,11.-v,length(d-v*b));
  COLOR=vec4(.035,.087,.124,(.31*contact+.35*penumbra*(1.-.42*v)*min(1.,length(b)*.2))*(1.-cover));
 }else{
  COLOR.a*=1.-cover;
 }
}
