shader_type canvas_item;
render_mode unshaded;
uniform sampler2D coordinates : filter_linear, repeat_disable;
uniform int period=1;
uniform int nlights=0;
uniform bool apron=false;
uniform float water_y=960.;
uniform vec4 panes[40];

vec3 interior(vec2 p,vec3 c,float lum,float t){
 vec3 sum=vec3(0.);
 for(int i=0;i<nlights;i++){
  vec4 box=panes[i];
  vec2 pt=(p-box.xy)/max(abs(box.zw),vec2(2.));
  if (abs(pt.x)+abs(pt.y)>2.83)continue;
  float halo=dot(pt*vec2(.92,1.),pt*vec2(.92,1.));
  float flicker=.988+.022*sin(3.13*t+.14*box.x)+.012*sin(t*6.388+float(i)*1.92);
  float amount=(.82+.143*sin(box.y*3.61+box.x*.228))*flicker;
  if(box.z<0.) {
   vec3 red=mix(vec3(1.05,.835,.435),vec3(1.,.322,.105),smoothstep(.01,.3,halo));
   sum+=red*amount*(.70*exp(-halo*5.2)+.21*exp(-halo*.96));
   continue;
  }
  float glass=clamp((c.b-c.r)*1.9+.23,.0,1.);
  float hue=smoothstep(.065,.20,lum)*(1.-smoothstep(.312,.553,lum));
  float transparent=clamp(hue+.61*glass*(1.-smoothstep(.215,.571,lum)),0.,1.);
  vec2 d=abs(pt)*2.;
  float aperture=1.-smoothstep(.66,1.11,max(d.x,d.y));
  float iron=max(.39*(1.-smoothstep(.05,.144,d.x)),.267*(1.-smoothstep(.05,.151,d.y)));
  float core=aperture*(1.-smoothstep(.06,.65,halo));
  float broad=.068*exp(-2.53*halo)*(.72+.35*lum);
  float light=transparent*core*(1.-iron)*(.92-.29*pt.y)*.866;
  sum+=amount*(vec3(1.08,.672,.269)*light+vec3(1.,.533,.175)*broad);
 }
 return sum;
}
void fragment(){
 vec2 p=texture(coordinates,(UV*64.+.5)/65.).rg;
 vec2 size=vec2(textureSize(TEXTURE,0));
 vec3 c=texture(TEXTURE,p/size).rgb;
 // The raised church entrance and the street are two separate planes.
 // Align to the jamb on the top edge and the uninterrupted cobbles on the bottom.
 if(apron){
  vec2 tile=UV*1024.;
  float dist=abs(tile.x-336.);
  if(tile.y>346. && tile.y<390. && dist>45. && dist<115.){
   vec3 verge=texture(TEXTURE,vec2(p.x,390.+(tile.y-320.)*1.253)/size).rgb;
   float turf=smoothstep(45.,49.,dist)*(1.-smoothstep(94.,115.,dist));
   c=mix(c,verge,turf*smoothstep(346.,367.,tile.y)*(1.-smoothstep(386.,390.,tile.y)));
  }
  if(tile.y>384. && tile.y<434. && dist<99.){
   vec2 lane=vec2(525.+(tile.x-336.)*1.2,470.7+(tile.y-384.)*1.29);
   if(lane.x>578.)lane.x=1156.-lane.x;
   if(lane.x<466.)lane.x=932.-lane.x;
   vec3 stone=texture(TEXTURE,lane/size).rgb;
   float toe=smoothstep(384.8,387.2,tile.y)*(1.-smoothstep(413.,432.,tile.y));
   float wet=1.-smoothstep(56.5,92.,dist);
   float shadow=exp(-max(0.,tile.y-385.)*.37)*(1.-smoothstep(34.,54.,dist));
   c=mix(c,stone*(1.-.4*shadow),toe*wet);
  }
 }
 float lum=dot(c,vec3(.276,.582,.142));
 float side=UV.x*.81+UV.y*.19;
 if(p.y>water_y){
  float water=smoothstep(.017,.243,c.b-c.r)*smoothstep(.0,.081,c.g-c.r);
  float wave=sin(dot(p,vec2(.031,.123))-1.28*TIME+.37*sin(p.x*.069+TIME*.851));
  float wind=cos(dot(p,vec2(.073,.246))+1.09*TIME+.61*sin(p.x*.035+wave*2.49));
  float glint=smoothstep(.47,.896,lum+.166*wind)*smoothstep(.34,.99,wave*.68+wind*.53);
  c+=water*(vec3(.029,.061,.064)*(.63*wave+.39*wind)+vec3(.567,.536,.452)*glint);
 }
 if(period==0){
  vec3 east=mix(vec3(.669,.776,.937),vec3(1.11,1.057,.977),side);
  c=c*east+vec3(.018,.022,.049)*(1.-lum)+vec3(.07,.036,.008)*lum*side;
 }else if(period==2){
  vec3 west=mix(vec3(1.043,.914,.849),vec3(.69,.724,.895),side);
  c=c*west+vec3(.048,.004,.047)*(1.-lum)+vec3(.074,.021,.007)*lum*(1.-side)+interior(p,c,lum,TIME)*.315;
 }else if(period==3){
  vec3 night=mix(c,vec3(lum),.361)*vec3(.274,.39,.619)+vec3(.024,.043,.098);
  c=night+interior(p,c,lum,TIME);
 }
 COLOR=vec4(c,1.);
}
