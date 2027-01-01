shader_type canvas_item;
render_mode unshaded;
// Grid textures describe the existing game world only. The shader never
// supplies collision coordinates. All patterns lock to the ground, not view.
uniform sampler2D map_cells: filter_nearest,repeat_disable;
uniform sampler2D flecks: filter_linear_mipmap,repeat_enable;
uniform sampler2D blended: filter_linear,repeat_disable;
uniform sampler2D terrain: source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D yards: filter_linear,repeat_disable;
uniform float earth_mix=0.;
uniform float date_ochre=0.;
uniform sampler2D original_soil:filter_linear,repeat_disable;
uniform sampler2D trail:filter_linear, repeat_disable;
uniform vec4 season=vec4(1.,1.,1.,.18);
uniform vec2 materials=vec2(0.,8.);
uniform float light_period=1.;
uniform vec2 hearth=vec2(-128.);
uniform float coast_seed=0.;
uniform float still_time=-1.;
float noisev(vec2 p){
 vec2 j=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 vec4 v=vec4(j.x+73.*j.y)+vec4(0.,1.,73.,74.);
 v=fract(44.27*fract(.016437*v)*fract(1.13*v));
 return mix(mix(v.x,v.y,f.x),mix(v.z,v.w,f.x),f.y);
}
// The new terrain swatches are painted from the approved Ningbo E surface.
// Stay inside each quadrant at all mip levels and crossfade opposite edges.
// A reflected swatch makes two wave trains meet at right angles, so never
// flip the sea or grass; adjacent samples share their stroke direction.
uniform sampler2D coast : source_color, filter_linear_mipmap, repeat_disable;
vec3 swatch(vec2 id,vec2 p){
   return textureLod(coast,.5*id+vec2(.0038)+.4924*p,1.0).rgb;
}
vec3 coastpaint(vec2 id,vec2 p){
   vec2 q=fract(p)*.877;
   vec2 blend=1.-smoothstep(vec2(.002),vec2(.112),q);
   vec3 base=swatch(id,q);
   if(blend.x>.0)base=mix(base,swatch(id,q+vec2(.877,.0)),blend.x);
   if(blend.y>.0){
      vec3 v=swatch(id,q+vec2(.0,.877));
      if(blend.x>.0)v=mix(v,swatch(id,q+vec2(.877)),blend.x);
      base=mix(base,v,blend.y);
   }
   return base;
}
// One row of the painted limestone per course. End every repeat at a
// real joint. Reflecting partial flags gave double rows across broad quays.
const vec4 COURSES[18]=vec4[18](
    vec4(17.,608.,659.,691.),vec4(49.,571.,691.,723.),
    vec4(11.,606.,723.,755.),vec4(61.,565.,755.,787.),
    vec4(12.,606.,787.,819.),vec4(46.,577.,819.,851.),
    vec4(12.,610.,851.,883.),vec4(54.,583.,883.,916.),
    vec4(28.,610.,916.,948.),vec4(66.,576.,948.,979.),
    vec4(16.,605.,979.,1011.),vec4(52.,578.,1011.,1043.),
    vec4(11.,596.,1043.,1075.),vec4(50.,557.,1075.,1107.),
    vec4(12.,596.,1107.,1139.),vec4(64.,568.,1139.,1171.),
    vec4(12.,608.,1171.,1204.),vec4(64.,569.,1204.,1236.));
vec3 pavers(vec2 p){
   float row=p.y*2.284+.13;
   int n=int(mod(floor(row),18.));
   vec4 joint=COURSES[n];
   float start=joint.x+.075*joint.z;
   float x=fract((p.x*76.7-start)/(joint.y-joint.x));
   vec2 texel=vec2(mix(joint.x,joint.y,x),mix(joint.z,joint.w,fract(row)));
   return textureLod(coast,(texel+.5)/1254.,.29).rgb;
}
// The cut limestone under the landing is independent of street courses.
vec3 quay_pavers(vec2 p){
 vec2 j=p/vec2(8.27,8.89);
 vec2 u=1.-abs(fract(j*.5)*2.-1.);
 return textureLod(coast,(vec2(11.,659.)+u*vec2(605.,572.))/1254.,.23).rgb;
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
// Each port family chooses a different combination of turf, paving,
// working surface and depth colour. These coordinates are in map tiles.
uniform sampler2D sun_grass : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D plants_ground : source_color,filter_linear_mipmap,repeat_disable;
uniform sampler2D stone_wood : source_color,filter_linear_mipmap,repeat_disable;
uniform vec4 quay=vec4(.0,.4,2.,.4);
vec3 pigment(vec2 id,vec2 u,float lev){
	return textureLod(plants_ground,.5*id+vec2(.008)+.484*u,lev).rgb;
}
vec3 meadow(float id,vec2 uv,float lev){
	vec2 rect=vec2(mod(id,2.),floor(id*.5));
	vec2 pt=fract(uv)*.847;
	vec2 w=1.-smoothstep(vec2(.0),vec2(.148),pt);
	vec3 c=pigment(rect,pt,lev);
	if(w.x>.0)c=mix(c,pigment(rect,pt+vec2(.847,.0),lev),w.x);
	if(w.y>.0){
		vec3 op=pigment(rect,pt+vec2(.0,.847),lev);
		if(w.x>.0)op=mix(op,pigment(rect,pt+vec2(.847),lev),w.x);
		c=mix(c,op,w.y);
	}
	return c;
}
vec3 blocks(float id,vec2 p,float lev){
	// End the return at a complete mortar course. No exposed half-stones
	// at the opposite edge of the atlas and no mirrored asterisks.
	vec2 u=1.-abs(fract(.5*p)*2.-1.);
	vec2 a=vec2(9.,6.);
	vec2 b=vec2(618.,572.);
	if(id>.5 && id<1.5){a=vec2(635.,42.);b=vec2(1245.,567.);}
	if(id>1.5 && id<2.5){a=vec2(8.,667.);b=vec2(618.,1214.);}
	if(id>2.5){a=vec2(637.,666.);b=vec2(1245.,1223.);}
	return textureLod(stone_wood,mix(a,b,u)/vec2(1254.),lev).rgb;
}
float tide_pen(float a, float b){return 1.-smoothstep(.0,b,abs(a));}
// Sea pigments are fixed to world space. Light and crest positions
// come from the simulated surface instead of panning a sky reflection.
uniform sampler2D sea_paper : source_color,filter_linear_mipmap,repeat_disable;
vec3 half_tone(vec2 p, float lev){
	vec2 v=fract(p)*.872;
	vec2 a=1.-smoothstep(vec2(.0),vec2(.127),v);
	vec3 c=textureLod(sea_paper,v,lev).rgb;
	if(a.x>0.)c=mix(c,textureLod(sea_paper,v+vec2(.872,.0),lev).rgb,a.x);
	if(a.y>0.){
		vec3 d=textureLod(sea_paper,v+vec2(.0,.872),lev).rgb;
		if(a.x>.0)d=mix(d,textureLod(sea_paper,v+vec2(.872),lev).rgb,a.x);
		c=mix(c,d,a.y);
	}
	return c;
}
vec3 foreshore(vec3 bed,vec2 p,vec2 q,float t,float sea,float rim,float cloud,float spray){
	// A lee harbour is lower and greener than offshore water. Never scroll a
	// painted ocean over the quay, and never outline the continental grid.
	vec4 pool=ripples(q*vec2(.42,.57)+vec2(.015,-.039)*t);
	vec2 warp=vec2(.14,.22)*(pool.zw-.5);
	vec2 u=q+warp+vec2(.0,.11*(pool.g-.5)+.053*sin(q.x*1.24+q.y*.786+.15*t));
	u.y+=.054*sin(q.x*1.751-.268*t+pool.b*2.)+.059*sin(q.x*.813+q.y*.717);
	vec4 ripple=ripples(u*vec2(1.217,3.74)+vec2(-.081,-.416)*t);
	vec4 salt=ripples((u+.05*(ripple.rg-.5))*vec2(3.88,8.74)+vec2(.107,-.613)*t);
	vec4 tiny=ripples(u*vec2(8.8,18.3)+vec2(.12,-.641)*t);
	float rise=sin(8.66*u.y-.779*q.x+2.44*ripple.r+.85*salt.g-1.36*t);
	float curled=cos(17.62*u.y+1.34*q.x+2.87*ripple.g+.48*tiny.b-1.59*t);
	float light=rise*.314+curled*.174+(ripple.b-.5)*.649+(salt.b-.5)*.516+.32*(tiny.a-.5);
	float grey=.25*(deep(p+vec2(.0,1.41))+deep(p-vec2(.0,1.41))+deep(p+vec2(1.41,.0))+deep(p-vec2(1.41,.0)));
	float depth=smoothstep(.442,1.021,.177*sea+.822*grey+.105*(pool.r-.5));
	vec3 shade=mix(vec3(.033,.378,.542),vec3(.047,.311,.482),quay.w);
	vec3 inlet=mix(vec3(.144,.604,.613),vec3(.112,.483,.532),quay.w);
	vec3 water=mix(inlet,shade,.25+.75*depth);
	water+=vec3(.023,.074,.065)*light+vec3(.04,.126,.121)*(pool.r-.5);
	float ridge=tide_pen(rise-.189,.254)*smoothstep(.17,.79,ripple.r*.59+salt.b*.41);
	float facets=smoothstep(.31,.638,light)*smoothstep(.36,.68,pool.g*.54+ripple.g*.46);
	float highlights=smoothstep(.56,.86,salt.r*.61+tiny.b*.49)*facets;
	water=mix(water,vec3(.383,.792,.897),.103*ridge+.147*facets);
	water=mix(water,vec3(.826,.961,.938),.49*highlights);
	vec3 pigment_chart=half_tone(q/vec2(18.7,13.2),.973);
	vec3 sea_light=clamp(pigment_chart-vec3(.048,.327,.543),vec3(-.16),vec3(.514));
	float chop=mix(.539,.91,depth);
	water+=sea_light*chop*(.769+.267*light+.12*pool.r);
	// Localised bright facet; never lay the atlas whites along a whole crest.
	water=mix(water,vec3(.769,.955,.964),.235*ridge*smoothstep(.32,.61,pigment_chart.g));
  // Foam breaks towards real shore only. Pilings, ramp and deck cast
	// short, naturally disrupted reflections into the first water tiles.
	float structural=texture(blended,(p+vec2(.17*(salt.g-.5),-.34-.092*rise))/32.).b;
	float under=texture(blended,(p+vec2(-.16,-.732-.061*curled))/32.).b;
	float shadow=clamp(.674*structural+.619*under,0.,1.);
	float brush=.47*spray+.32*tiny.b+.21*ripple.b;
	water*=1.-vec3(.48,.475,.41)*shadow*(.89+.27*light);
	water+=vec3(.157,.129,.063)*shadow*ridge;
	float phase=.264*t+.19*pool.b+.097*sin(q.x*1.286-q.y*.784+.548*t);
	float edge=rim+.092*(salt.a-.5)+.022*rise;
	vec3 wet=bed*vec3(.808,.833,.851);
	vec3 shallow=mix(wet,inlet,.188+.812*smoothstep(.367,.671,edge));
	vec3 film=mix(shallow,water,smoothstep(.525,.918,edge));
	float a=fract(phase);
	float b=fract(phase+.542+.099*pool.a);
	float front=tide_pen(edge-.414-.535*(1.-a)*(1.-a),.088+.061*brush)*tide_pen(a-.5,.596);
	float next=tide_pen(edge-.461-.317*(1.-b)*(1.-b),.107)*tide_pen(b-.5,.603);
	float suds=(front+.641*next)*(.37+.87*smoothstep(.291,.818,brush));
	float spray_line=tide_pen(edge-.438,.113)*smoothstep(.252,.784,brush)*.518;
	film=mix(film,vec3(.902,.976,.935),clamp((suds+spray_line)*(1.-.83*shadow),0.,.924));
	return mix(mix(bed,wet,smoothstep(.128,.422,edge)),film,smoothstep(.328,.472,edge));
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
 float weather=(dotty-.5)*.075+(patchiness-.5)*.169;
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
    ground=mix(ground,vec3(dot(ground,vec3(.26,.61,.13))),.117)*vec3(.961,1.02,.893);
    ground+=vec3(.031,.042,.024)*clamp(1.2*patchiness,0.,1.);
    float ear=smoothstep(.30,.79,patchiness)*(.37+.71*buds);
    ground+=vec3(.036,.03,.016)*ear;
    ground=mix(ground,petal,.6434*flowers);
 }
 vec2 moss=q+(.139+.046*cloud)*vec2(noisev(q*.65),noisev(q*.793));
 vec3 ribbon=coastpaint(vec2(0.),moss*vec2(.096,.101));
 vec3 raw=coastpaint(vec2(1.),moss*vec2(.076,.086));
 vec3 mottle=coastpaint(vec2(0.),moss*vec2(.164,.177)+vec2(.23,.15));
 float crags=smoothstep(.472,.661,.56*patchiness+.14*scatter+.22*buds+.108*rough);
 vec3 field=mix(ribbon,mottle,crags);
 float wear=smoothstep(.63,.79,.53*scatter+.34*patchiness+.16*rough+.12*weather);
 field=mix(field,mix(field,raw,.745),wear);
 if(materials.x<3.5){
   float grainTone=clamp(.15*season.w+.19*cloud+.12,0.,.39);
   ground=mix(field,ground,grainTone)*vec3(1.004,.998,.984);
   ground+=.046*(.873-cloud)*vec3(.966,.876,.26);
 }else{
   float shrubs=smoothstep(.634,.842,.41*cloud+.6*patchiness+.13*scatter);
   ground=mix(ground,raw,.556);
   ground=mix(ground,field,shrubs*.506);
 }
 sand=mix(sand,raw,.825);
 // Individual paint strokes supply the last, small highlights. Keep
 // broad colour masses of the old regional soil underneath them.
 vec2 field_uv=(q+.291*vec2(patchiness,.627*scatter))*.089;
 vec3 leaf1=meadow(quay.x,field_uv,.673);
 vec3 leaf2=meadow(quay.x,q*vec2(.142,-.144)+.027*vec2(rough,weather),1.15);
 vec3 leaves=mix(leaf1,leaf2,.52*smoothstep(.36,.697,scatter*.33+patchiness*.67));
 vec3 dust=meadow(1.,field_uv*1.145+vec2(1.74,.437),.76);
 float garden=materials.x>3.5?.043:1.;
 if(earth_mix>.001){
    float earth=texture(original_soil,(p+vec2(rough-.5,scatter-.5)*.292)/32.).r;
    garden=smoothstep(.077,.81,earth+.266*(buds-.5)+.136*(rough-.5));
    if(materials.x==4.)garden*=.18;
 }
 // A single intact gouache brush is sharper than several equal
 // layers of micro grain. Preserve the large strokes in the sunlit field.
 vec2 dry_uv=q*vec2(.048,.053)+vec2(.014,.021)*patchiness;
 vec3 daubs=coastpaint(vec2(.0,.0),dry_uv);
 vec3 mead=meadow(quay.x,q*vec2(.057,.063),.373);
 float sungrass=smoothstep(.30,.67,.47*cloud+.41*patchiness+.17*rough);
 float east=1.-step(.01,quay.x);
 vec3 under=mix(mead,daubs,.19+east*(.18+.47*sungrass));
 // Retain the actual painted blade edges at camera scale.
 vec2 turfpos=q*vec2(.06651,.0706)+.008*vec2(scatter,patchiness);
 vec3 swale=texture(sun_grass,turfpos,-.465).rgb;
 vec3 local_colour=mix(vec3(1.06,.989,1.038),vec3(.904,.964,1.176),step(1.53,quay.x));
 float brushed=mix(.823,.436,step(.5,quay.x));
 under=mix(under,swale*local_colour,brushed+.1*(.44-patchiness));
 vec3 grounds=mix(dust,under,garden);
 grounds=grounds*(.92+.147*cloud+.103*(dotty-.48));
 float blade_shadow=(dot(grounds,vec3(.303,.606,.091))-.52);
 ground=mix(ground,grounds*season.rgb,.881+.096*blade_shadow);
 ground+=vec3(.026,.014,.018)*garden;
 // Sunlit patches of compact soil peek through the grass on long
 // unoccupied lots. Never link two otherwise disjoint streets.
 float trailink=smoothstep(.759,.886,.46*cloud+.28*patchiness+.165*buds+.24*scatter-.13*court.r);
 ground=mix(ground,dust*vec3(1.036,1.011,.947),trailink*.67*garden);
 sand=mix(sand,dust*vec3(1.079,1.071,1.071),.53);
 ground*=season.xyz;
 // Dark mosses stay against the back of the row houses. The front
 // porches get warm worn earth. Keep the broad, clear lines between doors.
 float blade=sky_noise((q+2.*dotty)*vec2(7.63,17.22));
 float fringe=clamp(.67*estate+.87*litter+.46*court.g,0.,1.);
 float family=smoothstep(.116,.944,fringe*(.655+.346*buds+.3*rough));
 float stubble=family*smoothstep(.291,.783,blade);
 vec3 soil=patch(6.,q*.293+.037*vec2(dotty,rough))*vec3(.936,.872,.778);
 float earthwork=clamp(smoothstep(.273,.938,estate*.827+.639*court.g+.102*patchiness+.228*rough+.084*buds),0.,1.);
 if(earth_mix>.001){
   // Use the game's sand / grass boundary. Brush marks only break up the
   // transition and may not replace open sand with a continuous lawn.
   vec2 terrain_at=(p+vec2(rough-.5,scatter-.5)*.292)/32.;
   float v=texture(original_soil,terrain_at).r;
   float sward_share=smoothstep(.16,.78,v+.26*(buds-.5)+.123*(rough-.5));
   vec3 sward=mix(field,ground,.823)*season.rgb;
   vec3 sandflat=mix(mix(raw,soil,.23),sand,.16+.22*scatter)*vec3(.989,.969,.931);
   vec3 cracked=meadow(1.,q*vec2(.065,.058),.448);
   sandflat=mix(sandflat,cracked,clamp(.22+.26*cloud+.16*patchiness,.21,.67));
   sandflat*=.923+.106*cloud+.052*(buds-.57);
   float tufts=smoothstep(.66,.943,scatter*.68+buds*.29+.15*rough);
   sandflat=mix(sandflat,field,tufts*.156);
   sandflat=mix(sandflat,mix(sandflat*vec3(1.05,1.011,.963),sand*vec3(1.04,.983,.924),.264+.103*cloud),date_ochre);
   ground=mix(ground,mix(sandflat,sward,sward_share),earth_mix);
 }
 ground=mix(ground,soil,.719*earthwork);
 ground=mix(ground,ground*vec3(.692,.84,.843),max(.726*litter,.763*fringe));
 ground+=stubble*vec3(.117,.071,.016);
 base=mix(ground,mix(sand,pebbles*vec3(1.03,1.,.94),boulders),beach);
 vec2 wearq=p+.32*(vec2(rough,scatter)-.5)+.061*vec2(dotty,cloud);
 float boot=texture(trail,wearq/32.).r;
 float groundwear=smoothstep(.015,.839,boot+.119*(buds-.5)+.135*(blade-.5));
 vec3 drypath=mix(raw,soil,.328)*vec3(.994,1.017,1.037);
 if(materials.x<3.5)base=mix(base,drypath,groundwear*.61*(1.-shore));
 else base=mix(base,(.76+.08*buds)*drypath,groundwear*.706*(1.-shore));
 float crumble=.058*weather+.052*(scatter-.5)+.064*(rough-.5)+.027*(buds-.5);
 float walked=clamp(mush.g+crumble,0.,1.);
 float drift=1.-smoothstep(.015,.456,abs(walked-.444));
 float alley=smoothstep(.442,.517,walked);
 float stones=max(alley,code.g*smoothstep(.385,.494,walked));
 vec2 pave=p+vec2(.027,.016)*vec2(patchiness,rough);
 vec3 road=patch(materials.y,pave/vec2(3.27,3.02));
 float edge_growth=smoothstep(.31,.815,.415*blade+.34*rough+.245*scatter);
 float border=smoothstep(.068,.347,walked);
 float soil_weight=(.783-.435*edge_growth)*smoothstep(.184,.285,walked+.127*(rough-.5)+.097*(blade-.58));
 vec3 loam=mix(soil,soil*vec3(.92,.849,.744),rough);
 float hollow=.74+.347*smoothstep(.1,.78,scatter*.75+buds*.25);
 base=mix(base,mix(loam,road,.35)*hollow,soil_weight);
 float shade_side=1.-smoothstep(.0,.097,abs(walked-.431));
 base*=1.-shade_side*.096;
 // A single paving course runs from one end of town to the other.
 // Use the painted joints to keep warm/cold changes within each flag.
 float variation=.052*(patchiness-.5)+.026*(dotty-.5);
 vec3 flagstone=pavers(pave+vec2(.009,.012)*(patchiness-.46));
 float cool=materials.y==11.?1.:(materials.y==9.?.42:.195);
 vec3 glaze=mix(vec3(1.056,1.021,.991),vec3(.857,.94,1.107),cool);
 flagstone*=glaze*(.993+variation);
 if(materials.y>7.5){
   // Use one family of stones per street. Mixing two courses obscures
   // the contours of both and used to create tiny double mortar marks.
   road=flagstone;
   if(materials.y==11.)road=blocks(1.,(pave+coast_seed*.031)*vec2(.271,.232),.482)*glaze*(1.021+variation);
 }else road=mix(road,dust*.826,.39);
 // Let a few small tufts grow over the joints at the side, but
 // preserve the well-worn centre of every lane even when one tile wide.
 float grass_blades=smoothstep(.348,.652,blade*.43+buds*.34+rough*.23);
 float curb=walked+.093*(dotty-.5)+.098*(rough-.5)-.112*(grass_blades-.45);
 float flags=smoothstep(.377,.415,curb);
 stones=mix(stones,flags,.951);
 float verge=tide_pen(curb-.408,.227);
 vec3 rim_soil=mix(dust,soil,.316)*vec3(1.017,.972,.925);
 base=mix(base,rim_soil,min(.92,.79*verge*(.571+.546*scatter)));
 base*=1.-.113*tide_pen(curb-.409,.051);
 base=mix(base,road,stones);
 // Irregular clumps of actual leaves cross the mortar, including in
 // shaded corners. The middle of each real approach stays open.
 float tiny=clamp((under.g-under.r)*2.17+.68*blade,0.,1.);
 float leaf_edge=smoothstep(.57,.688,tiny+.109*buds+.046*rough);
 float chip=smoothstep(.425,.591,rough*.55+buds*.35+dust.r*.211);
 float intrusion=verge*(.96-.62*court.g);
 float shoots=smoothstep(.325,.684,intrusion*leaf_edge)*garden;
 float grit=smoothstep(.38,.782,intrusion*chip)*(1.-garden);
 base=mix(base,under*vec3(1.013,1.02,.97),shoots);
 base=mix(base,dust*vec3(1.08,1.06,.991),grit);
 if(hearth.x>0.){
   vec2 circle=(p-hearth)*vec2(.291,.382);
   float ground_ring=length(circle)+.149*(rough-.5)+.194*(buds-.5);
   float square=1.-smoothstep(.72,1.219,ground_ring);
   vec3 camp=mix(dust,raw,.388)*vec3(.981,.919,.848);
   camp*=.811+.206*smoothstep(.11,.526,ground_ring);
   base=mix(base,camp,square*(1.-.38*flags)*.794);
   base*=1.-.197*tide_pen(ground_ring-.236,.186);
 }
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
 if(pier>.5){
    // Material follows the area, the original footprint stays untouched.
    vec2 block=floor(p);
    vec4 west=tile_at(block+vec2(-.5,.5));
    vec4 east=tile_at(block+vec2(1.5,.5));
    vec4 north=tile_at(block+vec2(.5,-.5));
    vec4 south=tile_at(block+vec2(.5,1.5));
    vec4 cap=vec4(1.)-vec4(west.b,east.b,north.b,south.b);
    vec4 side=vec4(edge.x,1.-edge.x,edge.y,1.-edge.y);
    vec4 at_sea=vec4(west.r,east.r,north.r,south.r);
    vec4 ramp=vec4(west.g,east.g,north.g,south.g);
    vec4 sandy=cap*(1.-at_sea);
    float approach=max(max(sandy.x*ramp.x,sandy.y*ramp.y),max(sandy.z*ramp.z,sandy.w*ramp.w));
    float softness=.386+.239*patchiness+.087*(rough-.5);
    float upper=clamp(dot(sandy,1.-smoothstep(vec4(-.04),vec4(softness),side)),0.,1.);
    float lip=clamp(dot(cap,1.-smoothstep(vec4(.019),vec4(.087),side)),.0,1.);
    float boundary=clamp(dot(cap,1.-smoothstep(vec4(.152),vec4(.18),side)),0.,1.);
    vec3 slabs=blocks(.0,p*vec2(.317,.316),.473);
    vec3 shale=blocks(1.,p*vec2(.282,.238),.573);
    vec3 stone=mix(slabs,shale,smoothstep(.47,.6,quay.y)*.13);
    stone=mix(stone,quay_pavers(p+.02),.07);
    vec2 deck_uv=p*vec2(.177,.329)+vec2(.11,.077)*coast_seed;
    vec3 boards=blocks(quay.z,deck_uv,.616);
    if(quay.z<1.5){
       boards=mix(stone,slabs,.127+.228*cloud);
    }else{
       boards=mix(boards,vec3(dot(boards,vec3(.23,.56,.21))),.121);
       boards*=vec3(.958,.964,.992);
    }
    // A quay has a stone apron behind the timber berths. Keep the passages
    // as broad as the game grid right up to both cargo lifts.
    float open_water=max(max(at_sea.x,at_sea.y),max(at_sea.z,at_sea.w));
    float to_ocean=texture(blended,(p+vec2(.0,1.386))/32.).r;
    to_ocean=max(to_ocean,texture(blended,(p-vec2(.0,1.245))/32.).r);
    to_ocean=max(to_ocean,max(texture(blended,(p-vec2(1.182,.0))/32.).r,texture(blended,(p+vec2(1.182,.0))/32.).r));
    if(quay.z>1.5){
       vec3 paveback=(quay.y>.49?shale:stone)*mix(vec3(1.012,.979,.953),vec3(1.154,1.093,1.01),quay.y);
       // Landward landings follow the cargo streets. Keep a continuous
       // dressed-stone coping where there is no street behind the quay.
       float lipwater=texture(blended,(p+vec2(.0,2.365))/32.).r;
       vec2 lot=vec2(p.x, floor(p.y+.39-lipwater)-1.5);
       vec4 alley0=texture(blended,lot/32.);
       vec4 alley1=texture(blended,(lot+vec2(-.50,.0))/32.);
       vec4 alley2=texture(blended,(lot+vec2(.50,.0))/32.);
       float access=max(alley0.g*(1.-alley0.b),max(alley1.g*(1.-alley1.b),alley2.g*(1.-alley2.b)));
       float lane=min(lipwater,access);
       float foreshore=smoothstep(.448,.515,to_ocean);
       float extent=smoothstep(.363,.428,lane);
       float stringer=max(tide_pen(to_ocean-.482,.079)*(1.-extent),tide_pen(lane-.394,.086)*(1.-foreshore));
       float sill=max(tide_pen(to_ocean-.575,.048)*(1.-extent),tide_pen(lane-.485,.054)*(1.-foreshore));
       boards=mix(paveback,boards,max(foreshore,extent));
       boards*=1.-.427*stringer+.114*sill;
    }else{
       // Capstones are warmer on the inland edge.
       boards=mix(boards,shale,.31*smoothstep(.46,.714,to_ocean));
    }
    float patina=.919+.103*cloud+.051*rough+.065*(scatter-.433);
    patina-=.057*smoothstep(.63,.924,.54*patchiness+.27*rough+.27*buds);
    boards*=patina;
    float spar=clamp(dot(cap*at_sea,1.-smoothstep(vec4(.204),vec4(.224),side)),.0,1.);
    vec3 trim=quay.z>1.5?blocks(3.,deck_uv+vec2(.373,.238),.681)*vec3(.674,.642,.629):stone*.84;
    boards=mix(boards,trim,spar);
    // A shallow ramp of broken shore stones between earth and planking.
    float margin=smoothstep(.033,.8,upper+.185*(dotty-.5)+.224*(buds-.5));
    vec3 ballast=mix(stone,pebbles,.32*(1.-approach)*(.16+.84*scatter));
    boards=mix(boards,ballast,margin);
    boards=mix(boards,mix(ground,dust,.54),smoothstep(.674,.987,upper)*(.33+.14*buds)*(1.-.487*approach));
    boards*=1.-.173*lip*(1.-upper);
    boards+=.066*(boundary-lip)*vec3(1.,.936,.724);
    float waves=texture(blended,(p+vec2(.0,1.424))/32.).r;
    float landward=clamp(upper+.184*(buds-.5)+.233*(rough-.5),0.,1.);
    vec3 shingle=mix(ground,dust,.641+.186*rough);
    boards=mix(boards,shingle,(1.-approach)*smoothstep(.447,.998,landward)*.683);
    base=boards;
 }else if(code.r<.5){
    float quay_edge=texture(blended,UV).b;
    if(quay_edge>.001){
       float toe=smoothstep(.025,.54,quay_edge+.117*(rough-.5)+.156*(buds-.5));
       vec3 ballast=mix(ground,dust,.704);
       ballast=mix(ballast,pebbles,.41*smoothstep(.374,.832,scatter+.13*buds));
       base=mix(base,ballast,toe*(1.-.77*stones));
    }
 }
 float tile=floor(code.a*255.+.5);
 // A narrow timber landing must sit on dry ground at the high tide line.
 // Carry two boards onto the sand, one at a paved landing. Leave stone
 // wharves, inland crossings and the original navigation map alone.
 float ramp_slot=0.;
 if(tile==16. || tile==28.){
    float reach=tile==16.?.5:.25;
    float side_y=edge.y>1.-reach?1.:(edge.y<reach?-1.:0.);
    if(side_y!=0.){
       float linked=floor(tile_at(floor(p)+vec2(.5,.5+side_y)).a*255.+.5);
       if(linked==64. || linked==65.)ramp_slot=side_y;
    }
 }
 if(tile==64. || tile==65. || tile==31. || ramp_slot!=0.){
    // One-cell footbridges are distinct from the five-plank deep quay.
    float west=floor(tile_at(floor(p)+vec2(-.5,.5+ramp_slot)).a*255.+.5);
    float east=floor(tile_at(floor(p)+vec2(1.5,.5+ramp_slot)).a*255.+.5);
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
    if(tile!=31.){
       vec2 fibre=p*vec2(.27,.41)+vec2(row*.223,.081);
       vec3 wear=blocks(2.,fibre,.49);
       float growth=.911+.25*noisev(vec2(.712*row,33.934+row));
       boards=mix(boards,wear*vec3(1.18,1.08,1.03)*(.64+.36*gap),0.34)*growth;
    }
    boards*=.81+.23*smoothstep(.04,.12,plank.y)+.19*(1.-smoothstep(.11,.25,plank.y))-.60*spike;
    boards=mix(boards,vec3(.37,.216,.13)*(.7+1.2*smoothstep(.359,.407,dir.x)),guard*end);
    if(ramp_slot!=0.){
       float shore=ramp_slot>0.?1.-edge.y:edge.y;
       float run=tile==16.?.5:.25;
       float bevel=smoothstep(run-.112,run,shore);
       float grit=smoothstep(.408,.815,.53*rough+.30*dotty+.17*buds);
       boards=mix(boards,mix(dust,base,.29),bevel*(.171+.63*grit));
       boards*=1.-.29*smoothstep(run-.036,run,shore);
    }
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
 // Stone and turf share a blue ambient under the moon. Preserve the
 // luminance of the moving channel without the daytime green cast.
 float lunar=dot(base,vec3(.29,.505,.205));
 vec3 shade_ground=mix(base,vec3(lunar),mix(.668,.289,sea));
 shade_ground=shade_ground*vec3(.252,.343,.618)+vec3(.006,.015,.053);
 shade_ground=mix(shade_ground,base*vec3(.357,.472,.703)+vec3(.0,.0,.043),sea*.63);
 base=mix(base,shade_ground,night);
 tint=mix(tint,vec3(1.),night);
 float cloudcast=smoothstep(.293,.701,noisev(q*.169+vec2(.014*t,-.017*t)));
 float shade=1.081-.151*cloudcast;
 float wash=clamp(1.077-.218*cloud-.234*court.g,0.,1.);
 float crown=smoothstep(.56,.79,noisev(q*.094+vec2(17.,4.))*.53+.32*patchiness+.23*rough+.145*buds);
 base*=mix(vec3(1.),vec3(.676,.809,.927),wash*crown*(1.-sea)*(.9-.44*night));
 // The upper outskirts are shaded by foliage beyond the field of view.
 float screen_leaf=(1.-smoothstep(.23,5.04,p.y))*(1.-max(court.r,court.g));
 float scud=sky_noise(vec2(q.x*.89+q.y*.74,q.y*1.82-q.x*.72)+.028*vec2(t,0.));
 float crownshade=smoothstep(.253,.622,.42*scud+.30*scatter+.205*rough+.207*cloud);
 base=mix(base,base*vec3(.648,.767,.931),screen_leaf*crownshade*(1.-sea)*(1.-.551*date_ochre));
 COLOR=vec4(base*tint*shade*(.967+.071*cloud),1.);
}
