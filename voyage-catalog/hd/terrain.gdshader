shader_type canvas_item;
render_mode unshaded;
// Grid textures describe the existing game world only. The shader never
// supplies collision coordinates. All patterns lock to the ground, not view.
uniform sampler2D map_cells: filter_nearest,repeat_disable;
uniform sampler2D flecks: filter_linear_mipmap,repeat_enable;
uniform sampler2D blended: filter_linear,repeat_disable;
uniform sampler2D terrain: source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D yards: filter_linear,repeat_disable;
uniform vec4 season=vec4(1.,1.,1.,.18);
uniform vec2 materials=vec2(0.,8.);
uniform float light_period=1.;
uniform float coast_seed=0.;
uniform float still_time=-1.;
float noisev(vec2 p){
 vec2 j=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 vec4 v=vec4(j.x+73.*j.y)+vec4(0.,1.,73.,74.);
 v=fract(44.27*fract(.016437*v)*fract(1.13*v));
 return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}
vec3 patch(float t,vec2 u){
 vec2 block=vec2(mod(t,4.),floor(t*.25));
 vec2 k=1.-abs(fract(.5*u)*2.-1.);
 return texture(terrain,(block+mix(vec2(.022),vec2(.978),k))*.25).rgb;
}
vec4 tile_at(vec2 p){return texelFetch(map_cells,clamp(ivec2(floor(p)),ivec2(0),ivec2(31)),0);}
// Small, brisk ripples in a roadstead. Water here meets the bank;
// the blue of the open-ocean renderer is kept beyond the shallows.
float sky_noise(vec2 p){
  return texture(flecks,(p+.5)/256.).r;
}
vec4 ripples(vec2 p){return texture(flecks,(p+.5)/256.);}
float deep(vec2 p){
   vec4 u=texture(blended,clamp(p/32.,vec2(0.),vec2(1.)));
   return u.r;
}
vec3 foreshore(vec3 bed, vec2 p,vec2 q,float t,float sea,float rim,float cloud,float spray){
  vec2 direction=vec2(q.x-.23*q.y,.235*q.x+q.y);
  vec4 warp=ripples(q*vec2(.569,.764)+vec2(.033,-.082)*t);
  vec2 drift=direction+vec2(.162,.299)*(warp.xz-.5);
  drift.y+=.144*(sky_noise(q*1.48)-.5);
  vec4 wave=ripples(drift*vec2(.71,1.33)+vec2(.013,-.135)*t);
  vec4 lace=ripples(drift*vec2(1.09,4.1)+vec2(.055,-.36)*t+vec2(0.,.75*wave.x));
  vec4 wash=ripples(drift*vec2(4.6,10.2)+vec2(-.16,-.187)*t);
  vec4 glitter=ripples(drift*vec2(6.2,20.5)+vec2(.04,-.29)*t);
  float h=wave.g*.52+lace.g*.37+glitter.r*.11;
  float broad=sky_noise(q*.342+vec2(-.042,-.007)*t);
  float long_wave=sin(drift.y*8.72+h*6.2+1.74*wave.b-1.034*t);
  float fine=sin(direction.y*28.83+wave.g*6.01+lace.x*3.84+warp.z*6.88+1.14*wash.x-t*1.59);
  float level=.49*h+.093*long_wave+.026*fine+.23*wash.r+.148*wave.w+.18*glitter.g;
  float along=.25*(deep(p+vec2(.0,1.43))+deep(p-vec2(.0,1.43))+deep(p+vec2(1.43,.0))+deep(p-vec2(1.43,.0)));
  float inlet=.14*sea+.64*along+.22*broad+.12*(wave.r-.5);
  vec3 hue=mix(vec3(.026,.64,.673),vec3(.016,.309,.522),smoothstep(.32,.975,inlet));
  float ridge=smoothstep(.56,.94,level);
  vec3 sapphire=hue*vec3(.62,.76,.86)*(1.0+.49*level);
  vec3 blue=mix(sapphire,vec3(.084,.584,.792),.41*ridge);
  blue+=vec3(.006,.024,.012)*(long_wave+fine*.50);
  vec3 color=patch(14.,vec2(.186,-.161)*q+vec2(.023,.025)*t+vec2(.055,.112)*vec2(wave.r,h));
  float folded=smoothstep(.39,.71,color.g)*smoothstep(.40,.74,broad*.26+h*.74);
  blue=mix(blue,color*vec3(.87,.93,1.)+.022,.205*folded);
  float glint=pow(max(fine,.0),8.)*smoothstep(.53,.79,.32*wave.r+.36*lace.b+.32*wash.b);
  float shard=smoothstep(.56,.87,.41*glitter.r+.2*wash.g+.39*lace.r);
  float glimmer=glint*.59+shard*.62+smoothstep(.71,.973,level+.165*lace.b-.078)*.38;
  blue=mix(blue,vec3(.902,1.,1.),glimmer*(.68+.41*cloud));
  // Broken white foam follows the real edge. Let wet shingle show
  // through the swash for a few pixels instead of outlining the map.
  float pulse=.5+.5*sin(1.38*t+1.97*wave.r-2.29*spray);
  float edge=rim+.064*(wash.g-.5)+.098*(pulse-.5);
  float foam=1.-smoothstep(.009,.116+.064*pulse,abs(edge-.563));
  float line=1.-smoothstep(.011,.058,abs(edge-.511));
  float wavelet=1.-smoothstep(.027,.138,abs(edge-.799-.14*(wave.b-.5)));
  float dots=smoothstep(.24,.74,spray*.34+.35*wash.b+.31*glitter.z);
  foam=clamp((.39+.68*dots)*foam+.39*line+wavelet*(.1+.62*shard)*dots,0.,1.);
  vec3 shallow=mix(bed*vec3(.89,.859,.867),blue,.38+.62*smoothstep(.52,.83,edge));
  vec3 foam_tint=vec3(.923,1.,.988);
  float wet=smoothstep(.118,.48,rim);
  bed*=1.0-wet*vec3(.187,.195,.147);
  return mix(bed,mix(shallow,foam_tint,foam),smoothstep(.403,.494,edge));
}

void fragment(){
 vec2 p=UV*32.;
 vec2 q=p+vec2(coast_seed,coast_seed*1.71);
 float t=still_time<0.?TIME:still_time;
 float cloud=noisev(q*.14);
 float dotty=noisev(q*5.2);
 float patchiness=noisev(q*.5)*.73+noisev(q*1.27)*.27;
 vec4 code=tile_at(p);
 vec4 mush=texture(blended,UV);
 float sea=mush.r;
 float weather=(dotty-.5)*.075+(patchiness-.5)*.194;
 float tidal=sea+weather;
 vec3 court=texture(yards,UV).rgb;
 vec3 nearcourt=texture(yards,(p+vec2(.758,-.622))*.03125).rgb;
 vec3 farcourt=texture(yards,(p+vec2(-.78,-.738))*.03125).rgb;
 float estate=max(court.r, .275*(nearcourt.r+farcourt.r));
 float litter=max(court.b,.397*(nearcourt.b+farcourt.b));
 vec3 base=patch(materials.x,q*.169+vec2(.076,.048)*sin(q.yx*.898)+.26*vec2(0.,patchiness));
 float altern=materials.x<3.5?mod(materials.x+1.,4.):6.;
 base=mix(base,patch(altern,q*.205),.185+.36*smoothstep(.39,.86,patchiness));
 base=mix(base,patch(materials.x,q*.221+vec2(2.57,.82)),.20);
 base=mix(base,patch(6.,q*.181),(.16+1.16*season.w)*smoothstep(.48,1.,patchiness+.22*cloud));
 base*=.98+.045*cloud;
 float shore=smoothstep(.01,.44,sea+weather*.61);
 float scatter=sky_noise(q*1.37)+.063*weather;
 // Narrow banks include a brighter band of pebbled sand.
 vec2 normal=vec2(deep(p+vec2(.79,0.))-deep(p-vec2(.79,0.)),deep(p+vec2(0.,.79))-deep(p-vec2(0.,.79)));
 float ebb=clamp(length(normal),0.,1.);
 float rough=sky_noise(q*3.81+vec2(.274,.33)*patchiness);
 float buds=sky_noise(q*10.8+vec2(.429,.244)*rough);
 float beach=max(shore,smoothstep(.035,.56,ebb*.67+.299*sea+.112*(scatter-.5)+.163*(rough-.5)+.088*(buds-.5)));
 vec3 pebbles=patch(15.,q*.27+vec2(.012,.024)*rough);
 float clumps=smoothstep(.458,.642,scatter*.563+rough*.267+buds*.082+pebbles.r*.11);
 clumps=mix(clumps,smoothstep(.207,.293,scatter*.247+rough*.069+pebbles.r*.168),.401);
 float boulders=clumps*smoothstep(.116,.61,beach)*(1.-smoothstep(.16,.52,sea));
 vec3 sand=mix(patch(4.,q*.204)*vec3(.998,.991,.954),patch(7.,q*.264),.24+.21*rough);
 sand*=.972+.063*buds;
 // Individual splashes of light and small, grouped wild flowers.
 float flowers=smoothstep(.56,.79,scatter)*smoothstep(.64,.777,buds*.72+rough*.28);
 vec3 ground=base;
 if(materials.x<3.5){
    vec3 petal=mix(vec3(.997,.867,.268),vec3(1.,1.,.942),smoothstep(.44,.72,patchiness));
    ground=mix(ground,vec3(dot(ground,vec3(.26,.61,.13))),.117)*vec3(.972,1.007,.934);
    ground+=vec3(.031,.042,.024)*clamp(1.2*patchiness,0.,1.);
    float ear=smoothstep(.30,.79,patchiness)*(.37+.71*buds);
    ground+=vec3(.036,.03,.016)*ear;
    ground=mix(ground,petal,.6434*flowers);
 }
 ground*=season.xyz;
 // Dark mosses stay against the back of the row houses. The front
 // porches get warm worn earth. Keep the broad, clear lines between doors.
 float blade=sky_noise((q+2.*dotty)*vec2(7.63,17.22));
 float fringe=clamp(.67*estate+.87*litter+.46*court.g,0.,1.);
 float family=smoothstep(.116,.944,fringe*(.655+.346*buds+.3*rough));
 float stubble=family*smoothstep(.291,.783,blade);
 vec3 soil=patch(6.,q*.293+.037*vec2(dotty,rough))*vec3(.936,.872,.778);
 float earthwork=clamp(smoothstep(.273,.938,estate*.827+.639*court.g+.102*patchiness+.228*rough+.084*buds),0.,1.);
 ground=mix(ground,soil,.719*earthwork);
 ground=mix(ground,ground*vec3(.692,.84,.843),max(.726*litter,.763*fringe));
 ground+=stubble*vec3(.117,.071,.016);
 base=mix(ground,mix(sand,pebbles*vec3(1.03,1.,.94),boulders),beach);
 float crumble=.058*weather+.052*(scatter-.5)+.064*(rough-.5)+.027*(buds-.5);
 float walked=clamp(mush.g+crumble,0.,1.);
 float drift=1.-smoothstep(.015,.456,abs(walked-.444));
 float alley=smoothstep(.474,.559,walked);
 float stones=max(alley,code.g*smoothstep(.385,.494,walked));
 vec2 pave=p+vec2(.027,.016)*vec2(patchiness,rough);
 vec3 road=patch(materials.y,pave/vec2(3.27,3.02));
 float edge_growth=smoothstep(.31,.815,.415*blade+.34*rough+.245*scatter);
 float border=smoothstep(.068,.347,walked);
 float soil_weight=(.92-.44*edge_growth)*border;
 vec3 loam=mix(soil,soil*vec3(.92,.849,.744),rough);
 float hollow=.74+.347*smoothstep(.1,.78,scatter*.75+buds*.25);
 base=mix(base,mix(loam,road,.35)*hollow,soil_weight);
 float shade_side=1.-smoothstep(.0,.097,abs(walked-.431));
 base*=1.-shade_side*.33;
 // The stone colours vary by block. Avoid dark outlines in the distance.
 vec2 joint=floor(p*vec2(2.77,3.48));
 float ash=fract(sin(dot(joint,vec2(176.89,92.61)))*5321.3);
 road*=vec3(1.029,1.024,1.007)*(.913+.124*patchiness+.05*(ash-.5));
 base=mix(base,road,stones);
 float toes=drift*drift*edge_growth*smoothstep(.35,.776,.58*buds+.42*rough);
 base=mix(base,ground*vec3(1.03,1.01,.923),toes*(.84-.64*court.g));
 float pier=step(.6,code.b);
 if(pier<.5 && code.r>.25){
   float onwall=tile_at(floor(p)+vec2(.5,-.5)).b;
   tidal=max(tidal,.81*onwall);
 }
 vec2 edge=fract(p);
 if(sea>.003 || tidal>.229){
    float salt=.22*(rough-.5)+.10*(buds-.5)+.11*(scatter-.5);
    base=foreshore(base,p,q,t,sea,tidal+salt,cloud,dotty);
 }
 if (pier>.5){
    vec3 boards=patch(13.,p*vec2(.236,.325))*.972;
    float row=floor(p.y*5.);
    vec2 plank=fract(vec2((p.x+sin(2.4*row)*1.026)/2.14,p.y*5.));
    float grain=noisev(p*vec2(1.,62.));
    float gap=smoothstep(.008,.049,min(plank.y,1.-plank.y));
    float ends=smoothstep(.0,.012,min(plank.x,1.-plank.x));
    float rims=1.-tile_at(floor(p)+vec2(.5,1.5)).b;
    float join=smoothstep(.002,.103,length(vec2((min(plank.x,1.-plank.x)-.024)*11.,plank.y-.48)));
    float seam=smoothstep(.0,.04,plank.y)*(1.-smoothstep(.04,.134,plank.y));
    boards=mix(boards,vec3(.47,.378,.28),.15+.19*noisev(q*1.4));
    boards*=.74+.23*gap+.076*seam;
    boards*=.66+.34*ends;
    boards*=.976+.096*(grain-.5)+.071*noisev(vec2(floor(p.x/1.67),row));
    boards*=.73+.27*join;
    vec3 piles=patch(13.,p.yx*vec2(.5,.166))*.585;
    float width=fract(p.x*3.);
    piles*=.59+.37*smoothstep(.02,.116,min(width,1.-width));
    piles*=1.-.38*smoothstep(.76,.99,edge.y);
    vec3 beam=patch(13.,p*vec2(.25,.23))*(.93-.50*smoothstep(.704,.78,edge.y));
    boards=mix(boards,mix(beam,piles,smoothstep(.762,.783,edge.y)),rims*smoothstep(.648,.675,edge.y));
    base=boards;
 }
 float tile=floor(code.a*255.+.5);
 if(tile==64. || tile==65. || tile==31.){
    // One-cell footbridges are distinct from the five-plank deep quay.
    float west=floor(tile_at(floor(p)+vec2(-.5,.5)).a*255.+.5);
    float east=floor(tile_at(floor(p)+vec2(1.5,.5)).a*255.+.5);
    float left=(west==64.||west==65.)?1.:0.;
    float right=(east==64.||east==65.)?1.:0.;
    float row=floor(p.y*4.);
    vec2 plank=vec2(edge.x,fract(p.y*4.));
    vec2 dir=vec2(abs(edge.x-.5),abs(plank.y-.5));
    float wood=patch(13.,vec2(.217,.24)*p+vec2(row*.16,0.)).r;
    float wave=noisev(vec2(q.x*1.9+.16*row,8.*row+plank.y*2.6));
    float gap=1.-smoothstep(.394,.5,dir.y);
    float guard=1.-smoothstep(.01,.049,abs(dir.x-.393));
    float end=edge.x<.5?1.-left:1.-right;
    vec3 boards=vec3(.67,.46,.259)*(.68+wood*.415+wave*.314)*(.58+.42*gap);
    float spike=1.-smoothstep(.018,.041,length(vec2(dir.x-.285,(plank.y-.38)*.30)));
    boards*=.81+.23*smoothstep(.04,.12,plank.y)+.19*(1.-smoothstep(.11,.25,plank.y))-.60*spike;
    boards=mix(boards,vec3(.37,.216,.13)*(.7+1.2*smoothstep(.359,.407,dir.x)),guard*end);
    base=mix(base*.565,boards,1.-smoothstep(.438,.487,dir.x)*end);
 }
 if(tile==74. || tile==71.){
    float stump=fract((p.x+.06)*3.);
    float arch=1.-smoothstep(.0,.19,stump);
    vec3 wood=mix(patch(13.,p.yx*vec2(.515,.617)),vec3(.455,.324,.240),.27);
    wood*=.514+.34*stump+arch*.16;
    wood*=.62+.38*smoothstep(.005,.107,min(stump,1.-stump));
    wood*=.98-.441*edge.y;
    float lap=smoothstep(.29,.459,edge.y+.08*sin(p.x*5.5+t*2.));
    base=mix(wood,base*(.56+.44*edge.y),lap);
 }
 float evening=clamp(light_period-1.,0.,1.);
 float night=clamp(light_period-2.,0.,1.);
 float morning=clamp(1.-light_period,0.,1.);
 vec3 tint=mix(vec3(.865,.944,1.04),vec3(1.03,1.,.966),1.-morning);
 tint=mix(tint,vec3(1.035,.859,.844),evening);
 tint=mix(tint,vec3(.368,.473,.677),night);
 float cloudcast=smoothstep(.31,.74,noisev(q*.207+vec2(.033*t,-.024*t)));
 float shade=1.048-.146*cloudcast;
 // The upper outskirts are shaded by foliage beyond the field of view.
 float screen_leaf=(1.-smoothstep(.23,5.04,p.y))*(1.-max(court.r,court.g));
 float scud=sky_noise(vec2(q.x*.89+q.y*.74,q.y*1.82-q.x*.72)+.028*vec2(t,0.));
 float crownshade=smoothstep(.253,.622,.42*scud+.30*scatter+.205*rough+.207*cloud);
 base=mix(base,base*vec3(.788,.829,.933),screen_leaf*crownshade*(1.-sea));
 COLOR=vec4(base*tint*shade*(.967+.071*cloud),1.);
}
