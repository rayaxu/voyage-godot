shader_type canvas_item;
render_mode unshaded;
uniform sampler2D chart_field : filter_linear_mipmap,repeat_enable;
uniform sampler2D flecks : filter_linear_mipmap,repeat_enable;
uniform vec2 corner=vec2(.0);
uniform vec2 span=vec2(44.,24.);
uniform float sea_clock=0.;
uniform int palette=4;
uniform int weather=0;
uniform bool combat=false;
uniform bool coast=true;
uniform vec2 wind=vec2(.66,.75);
uniform float strength=1.;
// Open-water palettes share their paint on the chart and the tactical sea.
uniform bool tactical_reef=false;
uniform float easesea=-1.0;
uniform vec4 time_bands=vec4(0.,1.,0.,0.);
const vec2 EAST1=vec2(1.,0.);
const vec2 S=vec2(0.,1.);
const vec2 WORLD=vec2(2160.,1080.);
const vec3 BONE=vec3(.871,.993,.966);


vec2 turn(vec2 p,float a){return mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*p;}
vec4 grain(vec2 x){
	return texture(flecks,(x+.5)/256.);
}
float n(vec2 p){return grain(p).x;}
float mixnoise(vec2 p){
	return .566*n(p)+.283*grain(turn(p*2.037,.682)).y+.151*grain(turn(p*5.07,1.59)).z;
}
vec4 field(vec2 c,float lev){
	return textureLod(chart_field,vec2(c.x,clamp(c.y,.55,1079.45))/WORLD,lev);
}
float coverage(vec2 c){return field(c,0.).r;}
float band(float x,float r){
	float q=clamp(1.-abs(x)*r,0.,1.);
	return q*q*(3.-2.*q);
}
float slope(float s){return s+.4*sin(s)+.09*sin(2.*s);}
float spume(float s, float stretch){
	return pow(max(.0,cos(s)),stretch);
}
vec3 marine(vec2 p, float shelf,float time,float gale,vec2 wind_dir){
	vec2 d=vec2(.218,.97595);
	vec2 across=vec2(d.y,-d.x);
	bool a=palette==0;
	bool b=palette==1;
	bool c=palette==2;
	bool e=palette==4;
	bool lite=e && easesea>=0.0 && !combat && gale<.5;
	if(palette==0)d=normalize(vec2(-.114,.95));
	if(palette==1)d=normalize(vec2(.57,.84));
	if(palette==2)d=normalize(vec2(.014,.999));
	if(palette==3)d=normalize(vec2(-.284,.91));
	float size=a?.88:b?.781:c?1.28:e?1.06:.80;
	vec2 q=vec2(dot(p,across),dot(p,d))*size;
	q=mix(q,p,.26)+wind_dir*.17;
	float t=time*(a?.665:b?.847:e?.851:.743);
	vec2 map=p*vec2(.076,.110);
	float beam=mixnoise(map+vec2(.011,-.013)*time+vec2(71.,6.));
	float veil=mixnoise(map*vec2(.53,.59)-vec2(.015,.019)*time+vec2(56.,4.));
	float mid=mixnoise(vec2(.31,.51)*q-vec2(.041,.096)*t);
	vec4 local=grain(q*vec2(.80,1.11)-vec2(.027,.14)*t);
	float cross_fold=local.z*.36+local.x*.27+mid*.37-.5;
	// Long, wind-driven trains. World-anchored and continuous as the chart pans.
	float heading=q.y*2.69+q.x*.32-t*1.93+3.89*mid+1.019*sin(q.x*.73-t*.29)+1.34*local.r;
	float deep=q.y*1.517-q.x*.372-t*1.61+sin(.727*q.x+mid*3.+t*.28)*1.296+4.61*beam;
	float roll=cos(slope(heading))*.60+sin(deep)*.38;
	vec2 brush=vec2(p.x+.090*roll,p.y+.118*roll);
	vec4 fleck=grain(brush*vec2(2.2,6.92)+vec2(.051,-.122)*t);
	vec4 threads=grain(brush*vec2(5.82,17.1)+vec2(-.19,-.407)*t);
	float swell=sin(q.x*1.46+q.y*5.41+mid*5.36+1.55*cross_fold-2.116*t);
	float ripple_phase=(q.y*.73+p.y*.27)*11.36+q.x*.74+1.10*swell+4.40*mid+local.y*1.43+fleck.x*.86-t*3.11;
	float rip=sin(ripple_phase);
	float drybrush=(fleck.y-.5)*.137+(threads.z-.5)*.065;
	float broken_swell=sin(deep*.82-1.58*q.x+sin(.724*q.y)+1.67*local.x+1.055*mid+t*.27);
	float relief=roll*.20+swell*.113+rip*.075+cross_fold*.463+drybrush+.142*broken_swell;
    if(lite){
        float common=roll*.202+cross_fold*.37+.151*broken_swell;
        float detail=swell*.078+rip*.032+drybrush*.56;
        relief=mix(common+detail,relief,easesea);
    }
	float terrace=floor(relief*6.+.6)/6.;
	if(e||c)relief=mix(relief,terrace,c?.48:.245);
	float sun=clamp(.53+(beam-.53)*.977+(veil-.46)*.392,0.,1.);
	float body=clamp(.44+relief*.63+sun*.42,.0,1.);
	vec3 deeps=vec3(.029,.170,.365);
	vec3 blue=vec3(.045,.383,.617);
	vec3 shelf_blue=vec3(.126,.653,.678);
	vec3 sea_glow=vec3(.319,.735,.897);
	if(a){
		deeps=vec3(.026,.188,.311);blue=vec3(.049,.348,.458);
		shelf_blue=vec3(.144,.581,.548);sea_glow=vec3(.356,.659,.718);
	}else if(b){
		deeps=vec3(.048,.11,.27);blue=vec3(.056,.281,.548);
		shelf_blue=vec3(.136,.576,.647);sea_glow=vec3(.498,.747,.904);
	}else if(c){
		deeps=vec3(.073,.236,.287);blue=vec3(.132,.445,.500);
		shelf_blue=vec3(.315,.639,.567);sea_glow=vec3(.609,.804,.737);
	}else if(!e){
		deeps=vec3(.033,.132,.213);blue=vec3(.079,.307,.382);
		shelf_blue=vec3(.217,.552,.560);sea_glow=vec3(.474,.742,.771);
	}
	if(gale>.0){
		deeps=vec3(.041,.103,.164);blue=vec3(.104,.241,.301);
		shelf_blue=vec3(.248,.436,.425);sea_glow=vec3(.606,.735,.777);
	}
	float shallows=clamp(shelf*(.976+.22*mid),0.,1.);
	vec3 ocean=mix(deeps,blue,body);
	ocean=mix(ocean,shelf_blue,shallows*mix(.82,1.,body));
	ocean+=vec3(.059,.083,.101)*relief*(a?.79:1.);
	float caustic=smoothstep(.393,.93,mid)*shelf*pow(sin(deep+heading)*.51+.51,4.);
	ocean+=vec3(.058,.086,.056)*caustic;
	float channel=clamp(.51+3.11*(.57*beam+.43*veil-.5),0.,1.);
	float sliver=spume(ripple_phase+.56,7.16)*smoothstep(.324,.957,local.y);
	float broken=spume(heading-1.147+cross_fold*1.261,22.)*smoothstep(.24,.79,local.z+.327*swell);
	float head=spume(deep-.75+cross_fold*1.681,17.)*smoothstep(.153,.879,local.y+.241*roll);
	float ridges=(.102*sliver+.166*broken+.09*head)*(.276+sun);
	float streak=(fleck.y*fleck.z*.82+.21*threads.y)*max(.0,rip*.41+.59);
	float sparkle=smoothstep(.397,.75,streak)*(.169+.831*channel);
	float breaker=clamp((broken+.69*head)*(.272+.629*fleck.x+.291*threads.z)*(.754+.225*strength),0.,1.);
	float curl=smoothstep(.42,.91,breaker+gale*.114)*(.52+.48*fleck.y);
	float line=(.334*broken+.53*sliver+.21*head)*(.13+.59*channel);
	float paint=ridges+line*.396+streak*.106;
	if(a){paint*=.70;sparkle*=.55;curl*=.38;}
	if(b){paint=.124*ridges+floor(paint*7.)/9.+.11*head;curl*=1.45;}
	if(c){
		// Short cross-hatched strokes along the local swell.
		float stroke=spume(q.y*21.3+1.9*roll+2.3*mid-t*1.11,9.)*smoothstep(.447,.784,fleck.g);
		float dash=spume(p.y*28.61+roll+4.3*mid-.842*t,7.9)*smoothstep(.42,.70,local.g);
		paint=paint*.44+stroke*.20+dash*.163;
		sparkle*=.267;
		curl*=.46;
	}
	if(!a&&!b&&!c&&!e){
		paint=paint*.81+.126*head-.032;
		ocean+=vec3(.093,.113,.121)*(smoothstep(.23,.811,veil)-.5);
		curl*=1.42;
	}
	if(e){
        curl*=.821;
        if(lite){
            float leeside=smoothstep(.27,.74,sun*.49+beam*.25+.26*local.z);
            paint=mix(.127*head+.133*broken+.074*sliver+.048*streak+.024,paint,easesea*.89+.11);
            sparkle*=mix(.19+.109*leeside,1.,easesea);
            curl*=mix(.45,1.,easesea);
        }
    }
	if(combat){paint*=.63;sparkle*=.51;curl*=.50;}
	ocean=mix(ocean,sea_glow,clamp(paint*(1.0+.421*gale),0.,.71));
	ocean=mix(ocean,BONE,clamp(curl*(.616+.283*gale)+sparkle*.46,.0,.835));
	// Harder isolated white brush strokes offset from the longer crests.
	float whitecaps=spume(heading-1.266+cross_fold*1.21+.571*fleck.b,67.);
	whitecaps*=smoothstep(.53,.843,mid*.46+local.z*.54+swell*.154+gale*.169);
	if(lite)whitecaps*=mix(.57,1.,easesea);
	whitecaps*=smoothstep(.305,.713,.65*fleck.z+.35*threads.x);
	ocean=mix(ocean,BONE,(combat?.242:.714)*whitecaps*(a?.533:1.));
	vec4 film=grain(p*vec2(4.97,22.3)+vec2(.064,-.31)*t+vec2(0.,.44*roll));
	vec4 whorl=grain(p*vec2(.87,3.899)+vec2(.018,-.16)*t+vec2(0.,.572*roll));
	float spec=smoothstep(.496,.803,.24*whorl.b+.51*film.g+.25*threads.r)*smoothstep(.47,.86,whorl.g+.299*rip);
	float slant=sin(q.y*18.987+q.x*4.32+heading*1.21+swell*.423+local.g*2.13+film.b*1.26-t*1.22);
	float flake=pow(abs(slant),13.)*smoothstep(.36,.83,film.g*.479+fleck.b*.52)*smoothstep(.41,.813,whorl.b);
	float amount=clamp(.163+channel*.63+.29*roll+.20*broken_swell,.074,.94);
	float choppy=spec*.34+flake*.44;
	if(b)choppy+=.219*step(.939,slant)*smoothstep(.58,.83,whorl.b);
	if(c)choppy=.017+.071*step(.867,slant)*smoothstep(.47,.72,fleck.r);
	if(a)choppy*=.68;
	ocean=mix(ocean,BONE,(combat?.311:.9)*amount*choppy);
	ocean+=vec3(.076,.123,.14)*(whorl.r-.5)*(.68+.179*strength);
	float shadow=smoothstep(.47,.83,veil);
	ocean*=1.-shadow*(e?.103:a?.069:.135);
	return ocean;
}


// Five different mark languages. All lengths, except the moving wind
// brush, are in sea cells, so their size never depends on the display.
vec3 shoals(vec2 p,float coast_mix,float t,float gale){
    vec2 s=vec2(.785,1.165)*p;
    vec4 drift=grain(p*.067+vec2(.033,.007)*t);
    vec4 depth=grain(p*.203+drift.xy*.676+vec2(-.054,.024)*t);
    vec4 gran=grain(s*vec2(1.47,3.74)-vec2(.057,.19)*t);
    vec2 q=s+vec2(.023,.188)*sin(s.x*2.82+.875*s.y+4.2*depth.x-.952*t);
    float a=q.y*3.78+q.x*.711+3.142*depth.a-t*.922;
    float b=q.y*6.92-q.x*.371+3.11*depth.r-t*1.744;
    float c=.52*cos(a)+.32*sin(b)+.19*sin(s.y*12.73+2.1*s.x+2.75*gran.y-2.22*t);
    float light=clamp(.61*drift.r+.14*depth.r+.18*drift.g+.24*c,.0,1.);
    vec3 water=mix(vec3(.046,.289,.403),vec3(.078,.607,.704),light);
    water=mix(water,vec3(.26,.757,.711)+.053*c,.83*coast_mix);
    float paint=spume(b-.358,8.)*smoothstep(.36,.84,gran.y+.14*depth.a)*.56+
        spume(a+.26,12.41)*smoothstep(.35,.66,depth.y)*.29;
    vec4 sun=grain(vec2(3.48,12.93)*q-vec2(.156,.368)*t);
    float lightpath=smoothstep(.456,.95,drift.a+.35*drift.b-.156*depth.b);
    float flares=smoothstep(.627,.862,.32*sun.r+.23*gran.b+.28*sun.b+.20*c);
    float trim=smoothstep(.04,.87,lightpath)*(paint+flares*.824);
    vec3 shine=mix(vec3(.574,.914,.904),vec3(.938,.993,.842),clamp(2.27*trim,0.,1.));
    return mix(water,shine,clamp(.094*paint+.608*trim,0.,.91));
}
// Cut white edges and shallow, scalloped arcs, as in a late 16-bit
// seascape. A second family of waves intersects the first at a slant.
vec3 white_sails(vec2 p,float shelf,float t){
    vec2 c=turn(p,-.184);
    vec2 q=c*vec2(.737,1.128);
    vec4 d=grain(q*.114+vec2(.048,-.022)*t);
    vec4 k=grain(q*vec2(.52,.733)+vec2(0.,-.181)*t);
    vec4 brush=grain(q*vec2(3.04,5.31)+vec2(.181,-.54)*t);
    float a=3.621*q.y+.646*q.x-1.867*t+2.75*k.r+.917*sin(q.x*2.644+.773*t+2.*k.a)+1.72*d.y;
    float b=5.752*q.y-.802*q.x+1.813*k.b+sin(q.x*3.68-.713*t)-2.449*t;
    float h=.481+.211*cos(a)+.09*sin(b)+.303*(d.a-.4)+.158*(k.g-.6)+.044*(brush.r-.5);
    float levels=floor(h*6.+.666)/6.;
    float light=mix(levels,h,.37);
    vec3 blue=mix(vec3(.036,.121,.371),vec3(.036,.455,.817),light);
    blue=mix(blue,vec3(.026,.666,.792)*(.828+.34*light),clamp(shelf+.133*(d.b-.566),0.,.94));
    float arc=spume(a-.525,11.);
    float tail=spume(b-.532,12.);
    float chop=smoothstep(.32,.72,k.b*.77+.19*brush.y+.133*cos(b));
    float split=smoothstep(.79,.977,arc+.163*tail+.052*brush.x);
    float tiny=spume(b*.692+a*.54,25.)*smoothstep(.57,.85,brush.b+.158*k.a);
    blue=mix(blue,vec3(.167,.606,.898),.36*arc+.14*tail);
    blue=mix(blue,vec3(.497,.869,.994),.367*chop*split+.157*tiny);
    float caps=split*smoothstep(.437,.724,k.b+.19*sin(1.321*q.x+1.172*t))*smoothstep(.272,.91,brush.b+.19*cos(b));
    return mix(blue,BONE,clamp(.532*caps+.312*tiny,0.,.778));
}
vec3 etching(vec2 p,float shelf,float t){
    vec2 q=p*vec2(1.04,1.13);
    vec4 water=grain(p*.121+vec2(-.022,-.022)*t);
    vec4 err=grain(q*vec2(.797,1.218)+vec2(.011,-.141)*t);
    vec4 bits=grain(q*vec2(4.21,8.357)+vec2(.038,-.331)*t);
    float a=q.y*3.73-q.x*.376+3.04*water.r+.771*sin(q.x*2.45+.692*t+1.1*err.r)-1.293*t;
    float b=sin(q.y*7.143+err.y*2.17+q.x*.675-2.109*t);
    float y=a+1.18*(err.x-.5)+.18*b;
    float pressure=.54*sin(y)+.28*b+.83*(water.b-.5)+.104*(bits.a-.5);
    float ink=floor(pressure*3.+.42)*.333;
    vec3 wash=mix(vec3(.078,.305,.371),vec3(.294,.592,.609),.611+.41*mix(pressure,ink,.54));
    wash=mix(wash,vec3(.526,.711,.583)+.082*pressure,shelf*.736);
    float line=spume(y+.56,11.)+.553*spume(y+.987,21.);
    float crest=smoothstep(.412,.704,err.g+.132*bits.x);
    float dash=spume(2.1*y+err.b*3.72,13.)*smoothstep(.373,.631,err.a+.122*bits.y);
    float wet_ink=spume(3.016*y+err.b*2.73,8.)*smoothstep(.42,.673,bits.b+.151*err.y);
    wash*=1.-.176*wet_ink-.046*(err.x-.4);
    vec3 chalk=vec3(.886,.921,.775);
    return mix(wash,chalk,clamp(.283*line*crest+.263*dash+.068*bits.b*bits.g,0.,.56));
}
vec3 atlantic(vec2 p,float shelf,float t){
    vec2 q=turn(p,.448);
    vec4 layer=grain(q*vec2(.078,.108)+vec2(-.057,.021)*t);
    vec4 shift=grain(q*vec2(.244,.482)+vec2(.07,-.096)*t);
    vec4 breakage=grain(q*vec2(1.316,1.683)+vec2(-.174,-.288)*t);
    float swell=1.978*q.y+.445*q.x+1.62*sin(q.x*.734+layer.r*2.122-.375*t)+2.54*shift.y+1.234*shift.a-1.831*t;
    float crosschop=sin(q.y*4.2-q.x*.831+shift.b*5.1+2.013*breakage.y-2.571*t);
    float second=sin(1.476*q.y+.837*q.x-t*1.361+4.832*layer.y);
    float h=cos(swell+.34*sin(swell))*.6+.173*crosschop+.28*second+.36*(breakage.g-.5);
    float light=clamp(.473+.41*h+.62*(layer.b-.49),0.,1.);
    vec3 sea=mix(vec3(.019,.126,.232),vec3(.101,.387,.497),light);
    sea+=vec3(.125,.135,.132)*(layer.y-.38);
    sea=mix(sea,vec3(.196,.547,.586)+.086*h,shelf*.799);
    float ridge=spume(swell+.659+.491*crosschop,6.26);
    float peak=spume(swell+.53+crosschop*.373+breakage.x*.644,34.);
    float white=smoothstep(.30,.71,.597*shift.a+.352*breakage.r+.208*second);
    vec4 sprays=grain(q*vec2(5.488,10.81)+vec2(-.65,-1.193)*t+vec2(.177,.29)*h);
    float fleck=smoothstep(.481,.834,sprays.r*.57+sprays.a*.51+crosschop*.14);
    float hatching=spume(q.y*11.123+2.64*breakage.b+shift.y+crosschop-3.783*t,11.)*smoothstep(.391,.782,breakage.a);
    float width=(ridge*.156+peak*.364+ridge*fleck*.609)*(.36+.64*white)*(.36+.64*breakage.g);
    sea=mix(sea,vec3(.369,.679,.762),.183*ridge+.26*hatching+.068*fleck);
    return mix(sea,BONE,clamp(width+.119*fleck,.0,.86));
}
vec3 watercolour(vec2 p,float shelf,float t,float gale,vec2 v){
    if(combat || gale>.1 || palette==4){
        vec3 paint=marine(p,shelf,t,gale,v);
        if(palette==4 && !combat && gale<.5){
            vec4 glaze=grain(p*vec2(.192,.287)+vec2(.01,-.04)*t);
            float depth=glaze.a*.5+glaze.b*.5;
            vec3 sun=mix(vec3(.036,.262,.611),vec3(.018,.566,.833),depth);
            paint=mix(paint,sun,(easesea>=0.0 ? mix(.227,.168,easesea) : .168)*(1.-shelf));
            vec4 reflection=grain(p*vec2(4.179,13.729)-vec2(.12,.522)*t);
            // Sun flecks collect in irregular rafts on breaking shoulders.
            vec4 shoal=grain(p*vec2(.53,1.27)+glaze.xy*.477-vec2(.047,.269)*t);
            float gloss=.22*glaze.y+.27*shoal.b+.31*shoal.r+.12*glaze.a+.08*glaze.b;
            float twinkle=.36*reflection.r+.27*reflection.g+.23*shoal.a+.14*reflection.a;
            float flare=smoothstep(.606,.879,twinkle)*smoothstep(.437,.808,gloss);
            paint=mix(paint,vec3(.843,.988,.983),(easesea>=0.0 ? mix(.122,.49,easesea) : .571)*flare);
        }
        return paint;
    }
    if(palette==0)return shoals(p,shelf,t,gale);
    if(palette==1)return white_sails(p,shelf,t);
    if(palette==2)return etching(p,shelf,t);
    return atlantic(p,shelf,t);
}
uniform vec2 axis_to=vec2(0.,-1.);
uniform float wind_force=0.;
uniform bool traces=true;
uniform float changed_at=0.;
// Narrow gusts: wind comes in pulses rather than a full-screen rotating
// normal map. Coordinates are world-relative, including in the western seam.
float breath(vec2 p,float t,vec2 v,float force){
    vec2 chart=vec2(dot(p,v),dot(p,vec2(-v.y,v.x)));
    vec2 lane=vec2(11.2,5.45);
    chart.x+=floor(chart.y/lane.y)*2.39;
    vec2 slot=floor(chart/lane);
    vec4 stroke=textureLod(flecks,(slot+.5)/256.,0.);
    float rate=.323+.0436*force;
    float phase=t*rate+stroke.a*.862;
    float pulse=fract(phase);
    vec4 gust=textureLod(flecks,(slot+.5+floor(phase)*vec2(7.,13.))/256.,0.);
    float life=smoothstep(.07,.229,pulse)*(1.-smoothstep(.66,.918,pulse));
    float long0=(2.35+.319*force)*(.75+.321*gust.a);
    float crest=lane.x*(pulse*1.275-.018);
    vec2 pt=mod(chart,lane);
    float dx=(pt.x-crest)/long0;
    float y=pt.y-(.29+.413*gust.b)*lane.y;
    float bend=sin(pt.x*.749+stroke.b*5.2-t*.314)+.244*sin(pt.x*1.844+stroke.r*5.743);
    y+=.123*bend;
    float blade=smoothstep(-1.,-.283,dx)*(1.-smoothstep(-.095,.021,dx));
    float hair=1.-smoothstep(.011,.044+.023*blade,abs(y+dx*.055));
    float quill=smoothstep(-.64,-.33,dx)*(1.-smoothstep(-.247,-.119,dx));
    float silk=1.-smoothstep(.002,.049,abs(y-.148+.108*dx));
    float feather=(blade*hair+.587*quill*silk);
    float glitter=grain(chart*vec2(4.2,10.5)+vec2(-t*.64,0.)).g;
    float drift=smoothstep(-1.283,-.312,dx)*(1.-smoothstep(-.268,.016,dx))*(1.-smoothstep(.0,.124,abs(y)))*(.121+.115*glitter);
    float density=.184+.276*gust.r+.2*force/7.;
    return (feather*.70+drift)*life*density*smoothstep(.249,.553,stroke.r)*(.64+.36*glitter);
}

vec3 motion(vec2 p,float shelf,float t,float gale,vec2 v){
	vec3 surface=watercolour(p,shelf,t,gale,v);
	if(!combat && traces && wind_force>=1.){
		float weight=smoothstep(.03,.299,t-changed_at)*(.478+.086*wind_force);
		weight*=1.-smoothstep(.487,.953,shelf);
		float line=breath(p,t,axis_to,wind_force);
		surface=mix(surface,vec3(.862,.971,.986),clamp(weight*line,0.,.62));
	}
	return surface;
}
// Texture filtering uses derivatives of pairs of neighbouring fragments.
// Around the date line sample both sides with ONE continuous coordinate.
// Subtracting WORLD.x after mod() gives the same colour coordinate but
// leaves a full world jump in dFdx and blurs an entire column of waves.
float near_meridian(float x) {
	return x-WORLD.x*floor(x/WORLD.x+.5);
}
vec3 wrapped(vec2 p, float shelf,float t,float gale,vec2 v){
	vec2 local=vec2(mod(p.x,2160.),p.y);
	vec3 sea=motion(local,shelf,t,gale,v);
	float meridian=near_meridian(p.x);
	if (meridian > -32. && meridian < 1.) {
		vec3 neighbour=motion(vec2(meridian,p.y),shelf,t,gale,v);
		sea=mix(sea,neighbour,smoothstep(-32.,0.,meridian));
	}
	return sea;
}

vec3 country(vec2 p,vec4 cell,float shore,float wrack,float t,float overcast){
	// Relief and tree cover are tied to map cells, not to the screen.
	vec4 micro=grain(p*vec2(7.39,12.57));
	vec4 patches=grain(p*vec2(1.245,1.64));
	float ridge=(.563*patches.r+.27*patches.b+.136*micro.b);
	float h=.539*cell.g;
	float woodland=.81*cell.b;
	float polar=smoothstep(275.,451.,abs(p.y-535.));
	float tropics=1.-smoothstep(122.,249.,abs(p.y-540.));
	float desert=smoothstep(.33,.86,field(p,1.38).a);
	vec3 loam=mix(vec3(.356,.521,.205),vec3(.243,.509,.205),tropics);
	vec3 straw=mix(vec3(.771,.736,.305),vec3(.683,.741,.287),tropics);
	vec3 pasture=mix(loam,straw,clamp(.61*ridge+.3*mixnoise(p*.28)+.15*micro.g,.0,1.));
	float wood=clamp(.92*woodland+.046+.151*tropics-.206*desert,.0,1.);
	vec3 fir=mix(vec3(.033,.207,.114),vec3(.471,.664,.215),smoothstep(.18,.84,ridge*.47+.53*micro.x));
	vec3 land=mix(pasture,fir,smoothstep(.27,.84,wood+.244*patches.b));
	float groves=smoothstep(.54,.79,(.41*patches.b+.53*micro.y+.06*micro.z)+.26*wood);
	land+=groves*vec3(.066,.052,.016);
	vec3 gold=mix(vec3(.729,.468,.215),vec3(.912,.753,.420),ridge*.75+micro.y*.25);
	land=mix(land,gold,desert);
	land=mix(land,vec3(.849,.888,.844),polar*smoothstep(.17,.83,polar+.319*patches.b));
	vec2 slope2=vec2(field(p-.244*EAST1,.36).g-field(p+.244*EAST1,.36).g,field(p-.21*S,.32).g-field(p+.21*S,.32).g);
	float warm=clamp(.61-.629*slope2.x-.536*slope2.y,.02,.98);
	float ravine=abs(2.*n(p*.898+vec2(3.*h+.53*micro.g,1.78*h))-1.);
	float cliffs=clamp(.45*ridge+.62*warm+.164*micro.y-.34*ravine,.0,1.);
	vec3 granite=mix(vec3(.274,.244,.212),vec3(.862,.726,.504),cliffs);
	granite=mix(granite,vec3(.941,.959,.93),smoothstep(.71,1.00,h*.77+polar*.74+ridge*.143-.27*ravine));
	land=mix(land,granite,smoothstep(.19,.71,h+.20*ridge));
	land*=.91+.26*warm;
	vec3 sand=mix(vec3(.696,.508,.306),vec3(.998,.873,.586),.66*ridge+.34*micro.r);
	sand=mix(sand,vec3(.922,.935,.875),polar);
	float line=.59+.113*micro.z+.056*patches.b;
	float reef_rock=smoothstep(.59,.83,ridge+.27*h);
	vec3 rocks=mix(vec3(.286,.233,.204),vec3(.827,.787,.605),micro.r);
	sand=mix(sand,rocks,reef_rock*.91);
	land=mix(sand,land,smoothstep(line,line+.151,shore));
	float lip=smoothstep(.465,.517,shore)*(1.-smoothstep(.507,.55,shore));
	land=mix(land,vec3(.368,.248,.146),.374*lip);
	land+=(micro.z-.5)*.094;
	land*=1.-.148*overcast;
	return land;
}
// An unsigned world-space distance to the nearest dry cell (chart units).
// r = 0..128 covers the first four cells finely; the rest covers open sea.
// The first and last columns are neighbours. Never sample over the poles.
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
uniform sampler2D soundings : filter_linear,repeat_enable;
uniform bool has_range=false;
uniform vec2 ripple_offset=vec2(0.);
float sea_range(vec2 at){
	if(!has_range)return 30.*(1.-smoothstep(0.,.2,field(at,3.7).r));
	float r=textureLod(soundings,vec2(at.x,clamp(at.y,.5,1079.5))/WORLD,0.).r*255.;
	return min(r,128.)*.03125+max(0.,r-128.)*.25;
}
// One calligraphic wavelet. Each row slips by a non-periodic fraction.
// x: the single hairline, y: sunward facet, z: the trough, w: broken glints.
vec4 crest_ink(vec2 at, float t, float weight, float small, vec4 spray){
	float row=floor(at.y);
	at.x+=row*.618+sin(row*82.193)*5.;
	vec2 key=floor(at);
	vec4 pen=textureLod(flecks,(key+.5)/256.,0.);
	vec2 u=fract(at)-.5;
	u.x-=(pen.x-.5)*.21;
	u.y-=(pen.y-.5)*.37;
	float swell=sin(6.283*pen.z+t*(.79+.703*pen.w)+u.x*3.);
	float x=u.x/(.192+.172*pen.y+.026*swell);
	float nib=1.-smoothstep(.30,1.,abs(x));
	float depth=(.51+.419*pen.r+.24*swell)*nib;
	// The lifted middle is slightly biased to the stronger end of the stroke.
	float y=u.y+.103*(.62+.39*pen.a)*(1.-x*x)+(.19*pen.z-.105)*x;
	y+=.033*sin(7.6*x+5.71*pen.y+.95*t)+.054*(spray.r-.5);
	float lit=.57*pen.b+.43*spray.a+.19*swell;
	float cut=.40+.60*smoothstep(.16,.69,lit);
	float core=band(y,10.5-2.1*small)*depth*cut;
	float face=band(y+.061,4.6)*depth;
	float lee=band(y-.094,4.53)*depth;
	float shine=smoothstep(.62,.974,lit)*smoothstep(.28,.86,spray.g);
	float feather=1.-smoothstep(.418,.498,max(abs(fract(at).x-.5),abs(fract(at).y-.5)));
	return vec4(core,face,lee,(core+.18*face)*shine)*weight*feather;
}
float silken_wind(vec2 position,float t) {
	vec2 line=vec2(dot(position,axis_to),dot(position,vec2(-axis_to.y,axis_to.x)));
	vec2 route=line/vec2(18.,11.);
	float row=floor(route.y);
	route.x+=row*.331;
	vec4 air=textureLod(flecks,(floor(route)+.5)/256.,0.);
	float cycle=fract(t*(.103+.023*air.a)+air.x);
	float x=(fract(route.x)-mix(-.07,1.07,cycle))*3.64;
	float y=fract(route.y)-.27-.43*air.b;
	y+=.080*x*x-.032*sin(x*4.+6.28*air.y);
	float arc=(band(y,21.)+.36*band(y+.045-.028*x,36.))*band(x,1.02);
	return arc*band(cycle-.5,2.11)*smoothstep(.48,.93,air.g);
}
#include "res://hd/passage.gdshaderinc"
vec3 E2_paint(vec2 p,float t,float depth,float bay,float cliff,float veil){
	if(passage>0) return watch_water(p,t,depth,bay,cliff,veil);
	float force=easesea;
	vec2 shift=ripple_offset;
	vec4 banks=grain(p*vec2(.183,.293)+vec2(4.3,6.7));
	vec4 currents=grain(p*vec2(.737,1.181)+vec2(.037,-.068)*t);
	vec4 wisps=grain((p-.39*shift)*vec2(2.54,5.74)+vec2(.031,-.184)*t);
	vec4 salt=grain((p-.74*shift)*vec2(6.92,12.94)+vec2(.065,-.35)*t);
	// Shallow coherent rollers, distinct strokes kept in the light and lee.
	float a=p.y*2.84+p.x*.599+.736*sin(p.x*1.5+3.84*banks.g-.398*t)-1.4*t;
	float b=p.y*5.193-p.x*1.39+3.4*currents.a+.61*sin(p.x*1.79+t*.631)-1.874*t;
	float rise=sin(a+2.2*currents.g)*.59+sin(b)*.30+(wisps.z-.5)*.64;
	float edge=smoothstep(-.053,.135,rise)-.46;
	float pocket=banks.y*.40+.31*banks.a+.29*currents.y;
	float shelter=clamp(bay*1.73-.34*cliff,0.,1.);
	float limit=(1.32+1.092*shelter+.89*shelter*shelter)*(1.+.72*(pocket-.51)-.23*cliff);
	float reef=1.-smoothstep(-.18,limit,depth);
	float sand=1.-smoothstep(-.06,.538+.242*shelter,depth);
	float channel=smoothstep(.02,6.37,depth+.48-2.23*pocket-1.1*shelter);
	float offshore=smoothstep(6.4,26.,depth+3.14*(banks.a-.57));
	vec3 jade=mix(vec3(.112,.524,.554),vec3(.152,.568,.585),pocket);
	vec3 sea=mix(vec3(.036,.393,.623),vec3(.034,.317,.583),channel);
	sea=mix(sea,vec3(.041,.266,.525),offshore);
	sea=mix(sea,jade,reef*.88);
	sea=mix(sea,vec3(.512,.714,.579),sand*(.54+.26*pocket));
	vec3 paper=half_tone(p/vec2(24.827586,17.67442),.643);
	vec3 ink=clamp(paper-vec3(.053,.337,.546),vec3(-.137),vec3(.412));
	sea+=ink*(.193+.152*currents.b+.105*rise)*(1.-sand*.86);
	float distance_mix=(pocket-.5)*.36+.31*(banks.x-.5);
	float tone=(.079+.030*force)*rise+.038*edge+distance_mix*.64+.074*(wisps.b-.5)+.062*(salt.b-.5);
	sea+=vec3(.118,.548,.454)*tone;
	vec2 facet=vec2(.09*(wisps.r-.5)+.17*(currents.x-.5),.078*(wisps.b-.5)+.23*(currents.b-.5));
	// A continuous fold in the chart, not a grid of horizontal strokes.
	vec2 swell_chart=p+vec2(.227*sin(p.y*1.27-.26*t)+.181*sin(p.y*2.54+p.x*.54),.241*sin(.58*p.x+.38*p.y-.256*t)+.168*sin(.96*p.y-.77*p.x+.33*t));
	vec2 pen1=turn(swell_chart-.296*shift-vec2(.041,.248)*t,.197)*vec2(.378,1.077)+facet;
	vec2 pen2=turn(mix(p,swell_chart,.48)-shift-vec2(-.013,.103)*t,-.141)*vec2(.734,1.87)+.787*facet;
	vec4 stroke=crest_ink(pen1,t,.96,0.,wisps);
	stroke+=crest_ink(pen2+vec2(13.,0.),t*1.229,.626,1.,salt);
	float shade=mix(.526,1.,smoothstep(.0,1.19,depth));
	float crest=stroke.x*(.312+.15*force)+stroke.y*.109+stroke.a*(.292+.315*force);
	// Leave fine foam to the moving hull. A quiet, broken ridge reads
	// better behind small tactical pennants, cursors and damage numbers.
	if(combat)crest*=.78;
	sea*=1.-vec3(.238,.213,.147)*stroke.b*shade;
	sea+=.096*shade*smoothstep(.36,.67,paper.g)*max(.0,rise);
	sea=mix(sea,vec3(.349,.776,.903),clamp(crest*shade,0.,.79));
	sea=mix(sea,BONE,min(.86,stroke.w*(.364+.346*force)*shade*(combat?.51:1.)));
	// Compartmentalised glints on the lit plane only. A slow, broad cloud
	// shadow gives long crossings light variation without sparkling noise.
	float fleck=smoothstep(.795,.937,wisps.y*.52+salt.w*.45+.14*rise);
	sea+=vec3(.112,.163,.166)*fleck*shade*(combat?.30:1.);
	sea*=1.036-vec3(.15,.153,.101)*smoothstep(.444,.728,veil);
	if(traces && wind_force>=5. && depth>.53){
		float gust=silken_wind(p,t)*smoothstep(.17,.72,t-changed_at);
		sea=mix(sea,vec3(.59,.874,.976),.284*gust*force*smoothstep(.53,2.4,depth));
	}
	return sea;
}
// Two independent breakers run from clear water towards the beach. Each
// thins, fragments and vanishes at the high mark. No static coastline rim.
vec2 surf_lip(float d, float phase, float stroke, float speck, float reach){
	float life=fract(phase);
	float breath0=smoothstep(.01,.404,life)*(1.-smoothstep(.756,1.,life));
	float front=reach*pow(1.-life,1.61)-.038;
	float crosscut=stroke*.56+speck*.44;
	float crest=band(d-front,7.1+4.*life);
	float foam=band(d-front-.087,4.48)*smoothstep(.36,.8,crosscut);
	float salt=smoothstep(.293,.744,crosscut+.093*life);
	return vec2((crest*(.06+.933*salt)+foam*.39)*breath0,band(d-front+.089,8.1)*breath0);
}
vec3 E2_surface(vec2 p,vec2 cp,float t,float shore,float veil){
	float d0=sea_range(cp)-.5;
	float wet=1.-smoothstep(.0,.28,shore);
	float d=max(0.,mix(.5-shore,d0,wet));
	vec4 coast_cell=field(p,2.7);
	float cliffs=smoothstep(.003,.16,coast_cell.g);
	float bay=coast_cell.r;
	vec2 local=vec2(mod(p.x,2160.),p.y);
	vec3 sea=E2_paint(local,t,d,bay,cliffs,veil);
	float meridian=near_meridian(p.x);
	if (meridian > -32. && meridian < 1.) {
		vec3 neighbour=E2_paint(vec2(meridian,p.y),t,d,bay,cliffs,veil);
		sea=mix(sea,neighbour,smoothstep(-32.,0.,meridian));
	}
	if(d<1.95){
		vec4 beach=grain(p*vec2(.81,.937));
		vec4 drip=grain(cp*vec2(7.83,9.61)+vec2(.371,-.26)*t);
		vec4 pearl=grain(cp*vec2(14.6,22.8)+vec2(-t*.661,.482*t));
		float inlet=1.+.44*bay-.33*cliffs;
		float phase=.29*t+.25*beach.r+.187*sin(p.x*.77+p.y*1.28-.67*t);
		float breakwater=d+.082*(drip.b-.5)+.044*(pearl.r-.5);
		vec2 lace=surf_lip(breakwater,phase,beach.g,pearl.b,(.825+.482*beach.a)*inlet);
		lace+=.753*surf_lip(breakwater,phase+.506+.087*beach.b,beach.r,drip.g,(.719+.35*beach.r)*inlet);
		float bead=smoothstep(.37,.81,drip.g*.71+pearl.a*.29+.123*sin(phase*6.28));
		if(passage==1)lace*=vec2(.719,.71);
		if(passage==2)lace*=vec2(.95,.92);
		if(passage==3)lace*=vec2(1.03,1.17);
		float edge_dye=passage==0?.67:(passage==1?.385:.54);
		sea=mix(sea,vec3(.842,.921,.819),edge_dye*bead*band(d-.038,7.86));
		sea*=1.-.123*lace.y;
		sea=mix(sea,BONE,clamp((.471+.406*drip.r)*lace.x,.0,.89));
	}
	return sea;
}
void fragment(){
	vec2 p=corner+UV*span;
	float t=sea_clock;
	float gale=float(weather==2);
	vec2 v=normalize(wind);
	float veil=mixnoise(p*vec2(.069,.092)+vec2(-.028,-.007)*t);
	float haze=smoothstep(.41,.839,veil);
	vec3 frame;
	float far_land=0.;
	if(coast)far_land=field(p,2.45).r;
	bool painted_board=combat && easesea>=0.;
	if(painted_board){
		// Reuse the voyage pigments and moving pen strokes, without ever
		// sampling the world coastline or placing land in navigable cells.
		float clock=t*.55;
		float depth=(tactical_reef?3.2:12.4)+3.4*(veil-.5);
		frame=E2_paint(p,clock,depth,0.,0.,veil);
		vec3 base=tactical_reef?vec3(.043,.387,.558):vec3(.035,.314,.581);
		frame=mix(frame,base,.17);
		frame=mix(frame,vec3(.12,.275,.399),gale*.24);
	}else if(easesea>=0. && !combat && weather!=2 && coast){
		vec2 cp=p;
		float shore=0.;
		vec4 core=vec4(0.);
		if(far_land>.0002){
			cp=p+.176*(grain(p*4.716).xy-.5)+.081*(grain(p*13.12).yz-.5)+.103*(grain(p*1.46).xy-.5);
			core=field(cp,.0);
			shore=core.r;
		}
		if(shore>.534){
			frame=country(cp,core,shore,0.,t,haze);
		}else{
			frame=E2_surface(p,cp,t,shore,veil);
			if(shore>.452)frame=mix(frame,country(cp,core,shore,0.,t,haze),smoothstep(.452,.532,shore));
		}
	}else if(!coast||far_land<.0002){
		frame=wrapped(p,0.,t,gale,v);
	}else{
		vec2 ridges=grain(p*4.716).xy-.5;
		vec2 jags=grain(p*13.12).yz-.5;
		vec2 cp=p+.176*ridges+.081*jags+.103*(grain(p*1.46).xy-.5);
		vec4 core=field(cp,.0);
		float shelf=field(p,1.05).r;
		float shore=core.r;
		float foam_dry=grain(cp*vec2(6.61,15.44)-t*.36).x;
		if(shore>.534){
			frame=country(cp,core,shore,foam_dry,t,haze);
		}else{
			float shoal=sqrt(clamp(shelf*.912+far_land*.56+.389*shore,.0,1.));
			frame=wrapped(p,shoal,t,gale,v);
			float lift=.089*sin(dot(cp,vec2(.72,.57))*5.+2.761*t)+.132*foam_dry;
			float white=band(shore-.36-.618*lift,11.35);
			float waterline=.621*smoothstep(.37,.478,shore);
			float crest=band(.49*shelf+.51*shore-.165-lift*.53,25.);
			float froth=clamp(white*(.39+.61*foam_dry)+waterline+crest*.546*smoothstep(.23,.88,foam_dry),.0,1.);
			float ripple=smoothstep(.21,.407,shore);
			frame=mix(frame,vec3(.517,.823,.742),ripple*.36);
			frame=mix(frame,BONE,.906*froth);
			if(shore>.45){
				vec3 beach=country(cp,core,shore,foam_dry,t,haze);
				frame=mix(frame,beach,smoothstep(.457,.529,shore));
			}
		}
	}
	// Preserve the five legacy palettes, including their tactical wash.
	if(combat && !painted_board){
		vec3 base=vec3(.037,.275,.662);
		if(palette==0 || palette==2)base=vec3(.008,.398,.568);
		if(palette==3)base=vec3(.073,.254,.441);
		frame=mix(frame,base,.353);
		frame.g*=1.074;
		frame.b*=1.146;
	}
	if(weather==1){
		float fog=mixnoise(p*.137+vec2(.075,.061)*t);
		frame=mix(frame,vec3(.757,.821,.847),clamp(.195+.67*fog,.0,.80));
	}
	if(weather==2){
		vec2 drops=p*vec2(12.8,1.73);
		drops.x+=drops.y*2.036;
		drops.y-=t*13.2;
		float rain=grain(drops).g;
		frame*=vec3(.738,.783,.872);
		frame+=.139*smoothstep(.702,.98,rain);
	}
	// North is up. Dawn is on the right; sunsets are to the left.
	// On the short sailing clock colour weights fade into one another.
	if(time_bands.y<.99999){
		float glow=(1.-.76*float(weather!=0));
		float sunrise=smoothstep(.33,1.,UV.x);
		float dusk=smoothstep(.33,1.,1.-UV.x);
		vec3 early=frame*vec3(.814,.892,.973)+vec3(.110,.062,.052)*sunrise*glow;
		vec3 late=frame*vec3(.957,.837,.854)+vec3(.135,.049,.018)*dusk*glow;
		vec3 evening=frame*vec3(.388,.516,.712)+vec3(.012,.019,.047);
		float sky=1.-smoothstep(.20,.44,far_land);
		if(!combat && glow>.5 && sky>.0){
			float shimmer=dot(frame,vec3(.28,.54,.18));
			float ridgeline=.59+.05*sin(p.y*2.32+.42*t);
			float fleck=smoothstep(.41,ridgeline,shimmer);
			// Only existing wave crests can glitter. No independent flares.
			float ray=(.086+.18*fleck)*sky*fleck;
			early+=vec3(1.,.828,.567)*ray*band(UV.x-.78,4.1);
			late+=vec3(.998,.679,.376)*ray*band(UV.x-.22,4.1);
			evening+=vec3(.46,.636,.896)*ray*band(UV.x-.616,4.5);
		}
		frame=time_bands.x*early+time_bands.y*frame+time_bands.z*late+time_bands.w*evening;
	}
	COLOR=vec4(frame,1.);
}
