shader_type canvas_item;
render_mode unshaded;
uniform sampler2D ink : filter_linear_mipmap,repeat_enable;
uniform sampler2D broadside : source_color, filter_linear_mipmap, repeat_disable;
uniform float aspect=1.8;
uniform float skyline=.393;
uniform int palette=1;
uniform vec4 region=vec4(0.0,0.0,1.0,1.0);
uniform vec4 card=vec4(0.);
uniform vec3 sheer=vec3(0.,0.,.98);
uniform vec2 ends=vec2(0.15,0.88);
uniform float heel=0.;
float value(vec2 p){return texture(ink,(p+.5)/256.).r;}
float field(vec2 p){
	vec3 a=texture(ink,(p+.5)/256.).rgb;
	return a.r*.53+texture(ink,p*2.083/256.).g*.307+texture(ink,p*4.873/256.).b*.163;
}
float shine(float v,float pos,float hardness){
	float a=1.-clamp(abs(v-pos)*hardness,.0,1.);
	return a*a*(3.-2.*a);
}
// The side plate has a fine white line already painted into its silhouette.
// Sample inside its atlas rectangle only. Wood, ports and oars are drawn
// separately, untouched and above this layer.
vec3 at_keel(vec3 sea, vec2 uv, float t, float facet){
	vec2 s=(uv-card.xy)/card.zw;
	float u=s.x-.5;
	float seam=sheer.z+u*(sheer.y+sheer.x*u);
	float d=s.y-heel*u-seam;
	// Bands that widen toward the foreground. The keel stays tied to the
	// ship, while the vertical compression and ripples follow the surface.
	float k=max(0.,d);
	vec2 bank=vec2(s.x*19.47-t*.374, d*84.-t*.976);
	float warp=value(bank+vec2(.8,2.7))-.5;
	float fold=field(bank*vec2(.721,1.751)+vec2(-1.53,.68)*t);
	float broken=smoothstep(.19,.76,fold);
	float shadow_x=s.x-(.011+warp*.018)+k*.12;
	float across=smoothstep(ends.x-.058,ends.x+.03,shadow_x)*(1.-smoothstep(ends.y-.032,ends.y+.064,shadow_x));
	float shadow=across*(1.-smoothstep(.009,.103,d+warp*.032));
	sea=mix(sea,vec3(.012,.104,.194)+sea*.17,shadow*(.69-.22*fold));
	float twinkle=sin(151.*k+2.9*t+warp*5.2);
	float edge=s.x+(fold-.49)*(.011+.47*k)+twinkle*.46*k*warp;
	vec2 hull=vec2(edge,seam-max(.004,k*2.435+.22*k*twinkle+warp*.038));
	vec2 bound=clamp(hull,vec2(.004),vec2(.996));
	vec4 refl=texture(broadside,region.xy+region.zw*bound);
	float life=smoothstep(-.006,.013,d)*(1.-smoothstep(.016,.185,k))*(1.-smoothstep(.47,.52,abs(edge-.5)));
	float glimmer=(.21+.39*broken)*refl.a*life;
	vec3 reflected=refl.rgb*vec3(.62,.67,.67)+sea*.29;
	sea=mix(sea,reflected,glimmer);
	// Disturbed water in broken arcs under the bow and stern and a much
	// thinner seam along the central planks. Never draw a solid ellipse.
	float end_a=abs(s.x-ends.x+.011);
	float end_b=abs(s.x-ends.y-.009);
	float tip=1.-smoothstep(.006,.116,min(end_a,end_b));
	float curl=d+.001-(.003+warp*.013)*(.6+tip)-.09*max(0.,max(ends.x-s.x,s.x-ends.y));
	float line=1.-smoothstep(.001,.012+.008*tip,abs(curl));
	float flare=smoothstep(ends.x-.077,ends.x+.003,s.x)*(1.-smoothstep(ends.y-.014,ends.y+.058,s.x));
	sea=mix(sea,vec3(.67,.932,.978),line*flare*(.36+.43*tip)*(.17+.83*broken));
	float thread=shine(k+.008*warp,.022+end_a*.02,139.)*.78+shine(k+.019*warp,.043+end_b*.008,131.)*.435;
	sea+=vec3(.36,.647,.739)*thread*smoothstep(.51,.86,fold)*flare;
	sea+=vec3(.28,.43,.54)*shine(fold,.694,15.)*life*(.2+.37*facet);
	return sea;
}
vec3 ocean(vec2 u,float t,vec2 uv){
	float z=max(.013,u.y);
	float k=1./(z+.085);
	vec2 p=vec2(u.x*k*5.01,k*8.);
	vec2 drift=vec2(-t*.79,t*.58);
	float ch=field(p*.962+drift+1.5*value(p*.574-drift*.763));
	float light=field(p*vec2(3.61,7.74)+vec2(ch*1.74,t*1.46));
	float facet=smoothstep(.27,.74,ch*.82+.18*light);
	vec3 sea;
	if(palette==0){
		sea=mix(vec3(.09,.534,.71),vec3(.02,.194,.397),pow(clamp(z*1.42,0.,1.),.701));
		sea+=vec3(.031,.257,.275)*(facet-.334);
		sea+=vec3(.062,.131,.149)*(light-.4);
		float flecks=smoothstep(.631,.933,ch*.45+light*.55);
		sea+=vec3(.884,.982,.998)*flecks*flecks*1.38;
		sea+=vec3(.17,.317,.29)*shine(ch+.084*light,.741,24.)*smoothstep(.37,.68,light);
		sea=mix(vec3(.49,.795,.842),sea,smoothstep(-.02,.091,z));
	}else{
		float deep=pow(clamp(z*1.52,0.,1.),.674);
		float calm=palette==2? .58:1.;
		float mint=palette==3?1.:0.;
		vec3 shallow=vec3(.132,.601,.728)+vec3(-.081,.069,.019)*mint;
		vec3 far=vec3(.04,.212,.389)+vec3(-.016,.123,.042)*mint;
		vec3 body=mix(shallow,far,deep);
		vec2 g=vec2(p.x*1.41+.98*light,p.y*2.74+1.32*ch);
		float swell=field(g+vec2(-t*.84,t*.83));
		float crest=.412*ch+.436*swell+.152*light;
		float lit=smoothstep(.43,.612,crest);
		float low=smoothstep(.252,.462,crest);
		sea=body+vec3(.046,.133,.131)*(.55*ch+.73*lit+.39*low-.81)*calm;
		float trace=shine(crest,.621,27.)*smoothstep(.41,.697,light)+.671*shine(swell,.62,18.)*smoothstep(.58,.79,light);
		float pearls=smoothstep(.67,.85,swell*.7+light*.3);
		sea+=vec3(.41,.66,.724)*(.326*trace+.486*pearls)*calm;
		sea+=vec3(.068,.131,.143)*(smoothstep(.51,.735,light)-.244)*calm;
		sea+=vec3(.112,.244,.252)*smoothstep(.61,.85,facet)*.254;
		sea=mix(vec3(.48,.763,.816),sea,smoothstep(-.02,.092,z));
	}
	if(card.z>.01 && abs(uv.x-card.x-card.z*.5)<card.z*.6 && uv.y>card.y+card.w*.69 && uv.y<card.y+card.w*1.24){
		sea=at_keel(sea,uv,t,facet);
	}
	return sea;
}
void fragment(){
	float t=TIME;
	vec2 uv=UV;
	vec2 u=vec2((uv.x-.5)*aspect,uv.y-skyline);
	vec3 sky;
	if(u.y<=.004){
		vec2 cloud=vec2(u.x*5.58+t*.037,u.y*15.5);
		float m=field(cloud);
		float q=field(cloud*1.947);
		float tops=field(vec2(5.43*u.x+t*.027,2.014));
		float bank=smoothstep(.569,.786,m*.71+q*.29-.53*abs(u.y)+.93*(u.y+.1));
		sky=mix(vec3(.556,.746,.906),vec3(.923,.951,.882),pow(clamp(uv.y/skyline,.0,1.),2.2));
		sky+=vec3(.032,.026,.013)*m;
		sky=mix(sky,vec3(.988,.984,.92),bank*.927);
		if(palette>0){
			float edge=field(cloud*vec2(.846,.913)+q*.52+vec2(3.21,1.43));
			float haze=smoothstep(.482,.689,edge*.54+.154*m+.306*q+u.y*.543);
			sky=mix(sky,vec3(1.,.973,.866),haze*.63);
			sky=mix(sky,vec3(.591,.768,.896),.24*(1.-smoothstep(-.331,-.016,u.y)));
			tops=tops+.22*q+.07*m-.139;
		}
		float coast=-(.053*pow(max(.0,tops*1.58-.44),1.27)+.004*m);
		sky=mix(sky,vec3(.479,.672,.742),smoothstep(coast-.002,coast+.001,u.y)*.68);
		sky=mix(sky,vec3(.341,.552,.679),smoothstep(coast*.426-.001,coast*.426+.002,u.y)*.782);
	}else{sky=vec3(0.);}
	vec3 res=sky;
	if(u.y>-.001){res=mix(sky,ocean(u,t,uv),smoothstep(-.001,.004,u.y));}
	res+=vec3(1.,.986,.847)*.239*shine(u.y,.001,206.);
	res*=1.-.137*dot(uv-.5,uv-.5);
	COLOR=vec4(res,1.);
}
