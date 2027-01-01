shader_type canvas_item;
render_mode unshaded;
uniform sampler2D coordinates : filter_linear, repeat_disable;
uniform sampler2D scenery : filter_linear, repeat_disable;
#include "res://hd/tejo_manor.gdshaderinc"
uniform vec2 origin;
uniform vec2 feet;
uniform bool shade=false;
uniform vec2 cast_dir;
varying vec2 pos;
void vertex(){pos=origin+VERTEX;}
float crown(vec2 p,float x,float y,float w,float h){
 return 1.-smoothstep(.76,1.05,length((p-vec2(x,y))/vec2(w,h)));
}
float rect_hit(vec2 p,float x0,float y0,float x1,float y1){
 vec2 d=min(p-vec2(x0,y0),vec2(x1,y1)-p);
 return smoothstep(-.8,.8,min(d.x,d.y));
}
float behind(float depth,float edge){
 return 1.-smoothstep(edge-1.,edge+2.,depth);
}
// The strip along the ridge overhangs the blocked cells by one tile.
// Its depth is the foot of the facade. A visitor standing at the door
// must always be in front, including while turning into a doorway.
float structures(vec2 q,float foot_y){
 float a=0.;
 if(q.y<386.){
  if(q.y>204.&&foot_y<322.){
   a=max(rect_hit(q,112.,223.,306.,322.),rect_hit(q,132.,209.,155.,265.));
   a=max(a,rect_hit(q,346.,223.,544.,322.));
   a=max(a,rect_hit(q,117.,318.,302.,381.));
   a=max(a,rect_hit(q,352.,318.,539.,381.));
   a*=behind(foot_y,319.);
  }
 }
 if(q.y>427.&&q.y<611.&&q.x<552.){
  a=max(a,behind(foot_y,511.)*max(max(rect_hit(q,346.,453.,543.,547.),rect_hit(q,497.,434.,523.,481.)),rect_hit(q,352.,543.,537.,609.)));
 }
 if(q.y>=545.&&q.y<720.&&q.x>758.){
  a=max(a,behind(foot_y,607.)*max(max(rect_hit(q,767.,563.,963.,655.),rect_hit(q,774.,654.,956.,715.)),max(max(rect_hit(q,994.,563.,1175.,654.),rect_hit(q,1129.,547.,1157.,596.)),rect_hit(q,1000.,651.,1170.,714.))));
 }
 if(q.y>576.&&q.y<842.&&q.x<289.){
  float nave=rect_hit(q,85.,635.,214.,756.);
  float cross=max(rect_hit(q,148.,579.,153.,597.),rect_hit(q,140.,586.,160.,591.));
  a=max(a,behind(foot_y,639.)*max(max(rect_hit(q,31.,592.,280.,681.),cross),rect_hit(q,37.,667.,274.,748.)));
  a=max(a,behind(foot_y,703.)*max(nave,rect_hit(q,94.,742.,205.,839.)));
 }
 if(q.y>672.&&q.y<849.&&q.x>=339.&&q.x<=559.){
  a=max(a,behind(foot_y,703.)*max(rect_hit(q,346.,675.,549.,771.),rect_hit(q,353.,763.,542.,840.)));
 }
 if(q.y>=780.&&q.y<951.){
  float pier=max(rect_hit(q,697.,783.,820.,879.),rect_hit(q,702.,871.,814.,946.));
  float yard=max(rect_hit(q,962.,782.,1182.,872.),rect_hit(q,968.,867.,1176.,947.));
  a=max(a,behind(foot_y,799.)*max(pier,yard));
 }
 if(q.y>969.){
  a=max(a,behind(foot_y,856.)*max(rect_hit(q,371.,979.,400.,1024.),rect_hit(q,400.,993.,441.,1025.)));
  a=max(a,behind(foot_y,858.)*crown(q,884.,1003.,20.,26.));
 }
 return a;
}
// Coordinates are in the hand-painted sheet. A crown has a root line;
// the same character can walk under the top and in front of the trunk.
float plants(vec2 q,float fy){
 float a=0.;
 if(q.x<440.){
  a=crown(q,383.,181.,48.,41.)*behind(fy,192.);
  a=max(a,behind(fy,564.)*crown(q,125.,493.,21.,75.));
  a=max(a,behind(fy,545.)*crown(q,157.,498.,18.,54.));
  a=max(a,behind(fy,842.)*crown(q,29.,794.,58.,63.));
  a=max(a,behind(fy,913.)*crown(q,55.,865.,52.,51.));
 }else if(q.x>688.){
  if(q.y<542.){
   a=max(a,behind(fy,391.)*max(crown(q,748.,331.,44.,84.),crown(q,744.,382.,42.,50.)));
   a=max(a,behind(fy,282.)*crown(q,902.,252.,171.,47.));
   a=max(a,behind(fy,247.)*crown(q,1015.,188.,65.,61.));
   a=max(a,behind(fy,305.)*crown(q,1154.,267.,90.,62.));
   a=max(a,behind(fy,300.)*crown(q,1229.,226.,19.,73.));
   a=max(a,behind(fy,482.)*crown(q,1221.,382.,62.,107.));
   a=max(a,behind(fy,509.)*crown(q,1165.,462.,70.,58.));
   a=max(a,behind(fy,509.)*crown(q,771.,454.,62.,55.));
   a=max(a,behind(fy,485.)*crown(q,865.,449.,49.,37.));
   a=max(a,behind(fy,527.)*crown(q,857.,503.,77.,33.));
   a=max(a,behind(fy,529.)*crown(q,1081.,499.,60.,38.));
  }else{
   a=max(a,behind(fy,703.)*crown(q,731.,660.,43.,50.));
   a=max(a,behind(fy,898.)*crown(q,902.,853.,59.,53.));
   a=max(a,behind(fy,947.)*crown(q,889.,923.,58.,34.));
   a=max(a,behind(fy,801.)*crown(q,1216.,749.,60.,56.));
  }
 }
 if(a>.001){
  vec3 c=texture(scenery,q/vec2(textureSize(scenery,0))).rgb;
  float green=smoothstep(-.05,.07,c.g-c.r+.035);
  float leafy=max(green,1.-smoothstep(.18,.56,c.r));
  float leaf_edge=clamp(leafy*.8+smoothstep(.68,.94,a),0.,1.);
  return clamp(smoothstep(.06,.95,a)*leaf_edge,0.,1.);
 }
 return 0.;
}
void fragment(){
 vec2 q=texture(coordinates,(pos*.125+.5)/129.).rg;
 float foot_y=feet.y;
 float fy=texture(coordinates,(feet*.125+.5)/129.).g;
 float cover=max(structures(q,foot_y),plants(q,fy));
 if(pos.x>640.&&pos.y<425.)cover=max(cover,house_occlusion(pos,foot_y));
 if(shade){
  vec2 v=(pos-feet+vec2(0.,1.1))*vec2(1.,2.85);
  vec2 b=cast_dir*vec2(1.,2.85);
  float t=clamp(dot(v,b)/max(.001,dot(b,b)),0.,1.);
  float contact=1.-smoothstep(3.1,10.,length(v));
  float penumbra=1.-smoothstep(3.,11.-t,length(v-t*b));
  float density=.29*contact+.295*penumbra*(1.-.42*t)*min(1.,length(b)*.21);
  COLOR=vec4(.048,.045,.111,density*(1.-cover));
 }else{
  COLOR.a*=1.-cover;
 }
}
