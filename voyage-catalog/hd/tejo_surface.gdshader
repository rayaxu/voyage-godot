shader_type canvas_item;
render_mode unshaded;
uniform sampler2D coordinates : filter_linear, repeat_disable;
uniform int period=1;
#include "res://hd/tejo_manor.gdshaderinc"
// Radial light on nearby masonry and on the ground.
float glow(vec2 d, vec2 axes){
 vec2 q=d/axes;
 return exp(-dot(q,q)*1.55);
}

// Only the garden within the original olive hedge is replaced. All other
// streets, signs and foliage use the original Tejo painting unchanged.
uniform sampler2D garden : filter_linear,repeat_disable;
float estate_garden(vec2 q){
 vec2 d=min(q-vec2(768.,215.),vec2(1187.,531.)-q);
 return smoothstep(0.,23.,d.x)*smoothstep(0.,25.,d.y);
}
vec3 casa_surface(vec2 p,vec2 q,vec3 ground){
 float g=estate_garden(q);
 vec3 lawn=mix(ground,texture(garden,q/vec2(textureSize(garden,0))).rgb,g);
 vec2 loc=casa_local(p);
 vec2 dir=vec2(20.,3.);
 if(period==0)dir=vec2(-26.,6.);
 if(period==2)dir=vec2(28.,6.);
 if(period==3)dir=vec2(4.,2.);
 float ao=house_ink(loc-vec2(0.,9.),4.3);
 float cast=0.;
 for(int i=1;i<=4;i++){
  float k=float(i)*.25;
  cast=max(cast,house_ink(loc-dir*k/CASA_SCALE,3.4+k*.95)*(1.-k*.24));
 }
 float shadow=min(.84,ao*.45+cast*.75);
 lawn=mix(lawn,lawn*vec3(.17,.38,.54)+vec3(.0,.026,.081),shadow);
 vec2 coord=loc/CASA_SIZE;
 vec4 building=texture(ferreiro,coord,-.22);
 vec3 clay=building.rgb*vec3(.948,.954,.983)+vec3(.011,.018,.021);
 clay=mix(clay,vec3(dot(clay,vec3(.30,.56,.14))),.045);
 return mix(lawn,clay,smoothstep(.055,.956,building.a));
}
float casement(vec2 local){
 vec2 span=abs(local);
 float edge=1.-smoothstep(19.5,23.,span.x);
 float arch=1.-smoothstep(49.,53.,abs(local.y)+max(0.,span.x-7.)*.78);
 float bars=smoothstep(1.55,4.,span.x)*smoothstep(1.5,4.,abs(local.y+2.));
 return min(arch,edge)*bars;
}
vec3 salon_light(vec2 q,float x,float power){
 vec2 d=q-vec2(x,522.);
 vec2 pane=vec2(abs(d.x)-35.5,d.y);
 float light=casement(pane);
 float falloff=glow(d,vec2(136.,127.));
 float terrace=glow(d-vec2(0.,193.),vec2(152.,98.));
 return power*(vec3(.88,.568,.157)*light+vec3(.31,.123,.035)*falloff+vec3(.214,.102,.03)*terrace);
}
vec3 casa_light(vec2 p){
 vec2 q=casa_local(p);
 vec3 w=salon_light(q,217.5,.68)+salon_light(q,444.,.91);
 w+=salon_light(q,1094.5,.77)+salon_light(q,1319.,.42);
 w+=glow(q-vec2(768.,988.),vec2(164.,94.))*vec3(.29,.132,.03);
 w+=glow(q-vec2(768.,616.),vec2(132.,165.))*vec3(.14,.079,.029);
 return w;
}
float light_through(vec2 d,vec2 r,float kind){
 vec2 half_window=abs(d);
 float frame=1.-smoothstep(-1.2,.45,max(half_window.x-r.x,half_window.y-r.y));
 if(kind>1.5){
  frame*=1.-smoothstep(.91,1.03,length(d/r));
 }else if(kind>.5){
  frame*=1.-smoothstep(.9,1.04,length(vec2(d.x,min(d.y+r.y*.18,0.))/r));
 }
 vec2 grid=smoothstep(vec2(.65),vec2(1.85),half_window);
 return frame*(.10+.9*grid.x*grid.y)*(.85+.14*sin(d.y*.082));
}
vec3 window_light(vec2 d,vec2 r, float kind, float warmth){
 float mask=light_through(d,r,kind);
 float aura=glow(d,r*1.91+vec2(5.,4.));
 float room=glow(d+vec2(0.,-r.y*.58),r*1.45);
 return warmth*(vec3(.79,.495,.142)*mask+vec3(.28,.108,.024)*aura+vec3(.086,.084,.041)*mask*room);
}
vec3 lanterns(vec2 p, float t){
 vec3 add=vec3(0.);
 if(p.y<286.){
  vec2 delta=vec2(abs(p.x-638.)-33.,p.y-176.);
  add+=vec3(.38,.17,.046)*glow(delta,vec2(19.,24.));
  add+=vec3(.27,.159,.048)*glow(p-vec2(638.,200.),vec2(79.,45.));
  add+=vec3(.27,.113,.027)*glow(p-vec2(638.,162.),vec2(27.,34.));
  add+=window_light(p-vec2(479.5,147.),vec2(5.,11.),1.,.4);
  add+=window_light(p-vec2(788.,96.),vec2(5.,10.),1.,.35);
 }
 if(p.y>200. && p.y<492.){
  if(p.x<333.){
   add+=window_light(p-vec2(235.,353.),vec2(15.,9.),0.,.82);
   add+=vec3(.242,.107,.022)*glow(p-vec2(219.,382.),vec2(60.,23.));
  }else if(p.x<620.){
   add+=window_light(p-vec2(389.5,344.),vec2(10.1,10.),0.,.88);
   add+=window_light(p-vec2(500.,344.),vec2(10.1,10.),0.,.97);
   add+=window_light(p-vec2(490.,283.),vec2(7.,7.),0.,.67);
   add+=vec3(.205,.08,.01)*glow(vec2(abs(p.x-446.)-53.,p.y-383.),vec2(54.,26.));
  }
 }
 if(p.y>472.&&p.y<898.){
  if(p.x<297.){
   add+=window_light(p-vec2(65.,713.),vec2(8.,14.),1.,.78);
   add+=window_light(p-vec2(246.,713.),vec2(8.,14.),1.,.76);
   add+=vec3(.21,.089,.034)*glow(p-vec2(151.,835.),vec2(48.,28.));
  }else if(p.x<570.){
   add+=window_light(p-vec2(391.,573.),vec2(10.,9.),0.,.9);
   add+=window_light(p-vec2(498.5,573.),vec2(10.,9.),0.,.85);
   add+=vec3(.267,.113,.021)*glow(vec2(abs(p.x-446.)-46.,p.y-608.),vec2(51.,24.));
   add+=vec3(.127,.066,.015)*glow(p-vec2(441.,820.),vec2(64.,34.));
  }else if(p.x>740.){
   add+=window_light(p-vec2(810.,684.),vec2(12.,12.),0.,.35);
   add+=window_light(p-vec2(1032.,691.),vec2(12.,10.),0.,.77);
   add+=vec3(.355,.16,.047)*glow(p-vec2(1058.,717.),vec2(63.,26.));
  }
 }
 float lamp=.985+.009*sin(t*1.95+p.x*.014)+.006*sin(t*2.7+p.x*.016);
 return add*lamp;
}
// Everything below the actor uses the same calibrated art points.
void fragment(){
 vec2 xy=texture(coordinates,(UV*128.+.5)/129.).rg;
 // The shop's large awning shifts the door to the left. Keep the street
 // straight and independently aligned below that sill.
 if(UV.y>.257812 && UV.y<.265625 && UV.x<.25){
  vec2 axis=vec2((UV.x*128.+.5)/129.,33.5/129.);
  xy.x=mix(texture(coordinates,axis).x, texture(coordinates,axis+vec2(0.,1./129.)).x,
           smoothstep(319.5,321.5,xy.y));
 }
 if(UV.y>=.3125 && UV.y<.320313 && UV.x<.25)
  xy.x=texture(coordinates,vec2((UV.x*128.+.5)/129.,41.5/129.)).x;
 vec2 size=vec2(textureSize(TEXTURE,0));
 vec3 c=texture(TEXTURE,xy/size).rgb;
 vec2 city=UV*1024.;
 bool estate=city.x>600.&&city.x<1023.&&city.y>125.&&city.y<460.;
 if(estate)c=casa_surface(city,xy,c);
 if(xy.y>971.){
  float sea=smoothstep(.005,.21,c.b-c.r);
  float distance_to_wharf=max(max(346.-xy.x,xy.x-924.),xy.y-(xy.x<607.?1082.:1131.));
  sea*=smoothstep(-1.,8.,distance_to_wharf);
  vec2 offset=vec2(sin(TIME*.94+xy.y*.096)+sin(TIME*1.83+xy.x*.033+xy.y*.19)*.48,
      cos(TIME*1.42+xy.x*.04+xy.y*.104)*.61+sin(TIME*1.79+xy.y*.29)*.32);
  vec3 wave=texture(TEXTURE,(xy+offset*1.35)/size).rgb;
  c=mix(c,wave,sea);
 }
 float luma=dot(c,vec3(.299,.587,.114));
 float sky=smoothstep(.03,.92,luma);
 float side=UV.x*.82+UV.y*.18;
 if(period==0){
  vec3 east=mix(vec3(.673,.774,.925),vec3(1.075,1.042,.978),side);
  c=c*east+vec3(.027,.029,.067)*(1.-sky)+vec3(.069,.035,.012)*sky*side;
 }else if(period==2){
  vec3 west=mix(vec3(1.018,.895,.82),vec3(.72,.707,.88),side);
  c=c*west+vec3(.05,.008,.042)*(1.-sky)+vec3(.087,.034,.012)*sky*(1.-side);
  c+=lanterns(xy,TIME)*.34;
  if(estate)c+=casa_light(city)*.265;
 }else if(period==3){
  vec3 reflectance=mix(c,vec3(luma),.38);
  c=reflectance*vec3(.292,.408,.621)+vec3(.022,.048,.106);
  c+=lanterns(xy,TIME);
  if(estate)c+=casa_light(city);
  if(xy.y>978.)c+=vec3(.18,.226,.238)*glow(xy-vec2(841.,1185.),vec2(264.,225.))*smoothstep(.55,.9,luma);
 }
 COLOR=vec4(c,1.);
}
