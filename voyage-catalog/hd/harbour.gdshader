shader_type canvas_item;
render_mode unshaded;
#include "res://hd/registration.gdshaderinc"
// Art plate painted for this layout only. All measurements below are in
// source texels. The street's game grid stays at 32 x 32, 16 MD px per cell.
uniform float light_period = 1.0; // dawn, day, dusk, night
uniform bool foreground = false;
uniform int style = 0;
uniform float actor_focus = 0.5;
uniform float still_time = -1.0;
uniform float breeze = 1.0;

float slab(float x,float a,float b) {
    return smoothstep(a-0.55,a+0.55,x)*(1.0-smoothstep(b-0.55,b+0.55,x));
}
float box(vec2 p, vec2 center, vec2 half_size) {
    vec2 q=abs(p-center)-half_size;
    return 1.0-smoothstep(-0.6,0.6,max(q.x,q.y));
}
// Project only the upper tile sliver in front of characters walking
// along the far side of a building. These are not collision rectangles.
float ridge(vec2 p,vec2 pos,float half_width) {
    vec2 q=p-pos;
    // The tiled cap is a narrow ridge but it spans the full width of
    // the two roof hips just beneath it. Cut back the upper lip along
    // the painted edge of each hip, including the small projecting tiles.
    float shoulder=(half_width>70. ? 33. : 35.);
    float side=abs(q.x);
    float edge=half_width+shoulder;
    float start=14.33+2.*smoothstep(half_width+6.,edge-6.,side);
    if(pos.x==216. && half_width<70.)start+=.66;
    float side_hip=slab(q.y,start,47.)*slab(side,-1.,edge+.027*max(0.,q.y-16.));
    float top=slab(q.y,0.,28.)*slab(side,-1.,half_width);
    return max(top,side_hip);
}
float roofs(vec2 p){
    return min(1.0,
      ridge(p,vec2(138.,161.),65.)+ridge(p,vec2(569.,161.),65.)+
      ridge(p,vec2(334.,319.),105.)+ridge(p,vec2(804.,319.),65.)+
      ridge(p,vec2(216.,593.),65.)+ridge(p,vec2(922.,593.),65.)+
      ridge(p,vec2(492.,750.),65.));
}
vec2 art_point(vec2 uv){return atlas_point(uv*1254.);}
float lantern(vec2 p,vec2 center){
    vec2 q=(p-center)*vec2(1.,.86);
    float r=dot(q,q);
    return .75*exp(-r/390.)+1.2*exp(-r/35.)+.30*exp(-r/2090.);
}
float pane(vec2 p,vec2 center,float span){
    vec2 q=p-center;
    return box(vec2(abs(q.x),q.y),vec2(span,0.),vec2(16.,14.));
}
vec3 light_town(vec3 base,vec2 p, float t, float water) {
    // Low-contrast, slowly moving patches of shade. No full-screen filter on UI.
    float sweep=sin(.0105*p.x+.006*p.y+t*.13)+.68*cos(.009*p.y-t*.095)
        +.2*sin(.024*p.x-.021*p.y+t*.17);
    float mist=smoothstep(.18,1.65,sweep);
    vec3 daylight=(base-vec3(.39))*1.025+vec3(.39);
    daylight*=mix(vec3(1.027,1.02,1.0),vec3(.89,.921,.963),mist*breeze);
    float dawn=1.0-smoothstep(0.,1.,light_period);
    float night=smoothstep(2.,3.,light_period);
    float dusk=max(0.,1.-abs(light_period-2.));
    vec3 outcol=daylight;
    if(dawn+dusk+night>.001){
        float sky=clamp(1.-p.y/1254.,0.,1.);
        float luma=dot(base,vec3(.299,.587,.114));
        vec3 sun=vec3(1.,.85,.72)*(.74+.35*sky);
        vec3 cool=base*vec3(.666,.761,.863)+vec3(.029,.061,.105);
        vec3 morning=mix(cool,daylight*sun+.068,smoothstep(.19,.95,luma)*.56);
        outcol=mix(outcol,morning,dawn);
        vec3 dark=base*vec3(.50,.444,.563)+vec3(.034,.025,.060);
        vec3 lit=base*vec3(1.30,.768,.422)+vec3(.122,.035,.035);
        float light=smoothstep(.19,.68,luma+.047*(1.-p.x/1254.));
        vec3 sunset=mix(dark,lit,light);
        sunset+=water*vec3(.058,.016,.005);
        outcol=mix(outcol,sunset,dusk);
        vec3 blue=base*vec3(.264,.342,.5)+vec3(.016,.024,.056)+luma*vec3(-.02,.015,.066);
        blue+=water*vec3(-.01,.015,.022);
        outcol=mix(outcol,blue,night);
        float glass=pane(p,vec2(138.,280.),57.)+pane(p,vec2(567.,281.),57.)+
            pane(p,vec2(333.,455.),57.)+pane(p,vec2(805.,453.),56.)+
            pane(p,vec2(215.,719.),57.)+pane(p,vec2(491.,879.),57.);
        float glow=lantern(p,vec2(766.,419.))+lantern(p,vec2(841.,419.))+lantern(p,vec2(296.,694.));
        float wick=1.0+.016*sin(4.2*t)+.007*sin(7.8*t);
        outcol+=vec3(1.,.482,.112)*((.15*dawn+.46*dusk+.96*night)*
            (glow*.83*wick+glass*smoothstep(.093,.59,luma)*.88));
    }
    return outcol;
}
// Solar key and architectural occlusion in the port's fixed 1254-unit local space.
// +x is east, +y south. Per-fragment lighting never moves art, actors or UI.
uniform bool revised = true;
uniform sampler2D sun_surface : source_color, filter_linear, repeat_disable;
float spread(vec2 d, vec2 radii){
    vec2 v=d/radii;
    return exp2(-1.44*dot(v,v));
}
float soft_rectangle(vec2 d,vec2 v,float edge){
    vec2 outside=abs(d)-v;
    return 1.-smoothstep(-edge,edge,max(outside.x,outside.y));
}
// A pitched roof projects a taper on its lee. The fourth component finds areas
// occupied by the old east-facing painted shade, so dawn can return light there.
vec4 roof_sun(vec2 p, vec2 origin, float halfw, float dir){
    vec2 q=p-origin;
    if(abs(q.x)>halfw+168. || abs(q.y)>120.) return vec4(0.);
    float run=clamp((q.y+81.)/69.,0.,1.);
    float body=soft_rectangle(q,vec2(halfw-6.+4.*run,83.),2.);
    float tiles=soft_rectangle(q+vec2(0.,44.),vec2(halfw-8.+8.*run,38.),3.);
    float side=clamp(q.x*dir/halfw,-1.,1.);
    float slope=(.46+.49*side)*tiles;
    float along=-dir*q.x-halfw;
    float length_u=clamp(along/132.,0.,1.);
    float h=72.-28.*length_u-17.*length_u*length_u;
    float trace=2.4*sin(.38*q.x+.22*q.y)+1.3*cos(.41*q.y-.22*q.x);
    float shade=smoothstep(-9.,3.,along)*(1.-smoothstep(110.,143.,along+.17*q.y+trace))*
        (1.-smoothstep(h-4.,h+7.,abs(q.y-9.-35.*length_u)+.68*trace));
    float old=soft_rectangle(q-vec2(halfw+29.,10.),vec2(42.,76.),15.);
    return vec4(body,slope,shade,old);
}
vec4 bamboo_sun(vec2 p,vec2 trunk,vec2 radii,float dir){
    vec2 v=p-trunk;
    if(abs(v.x)>radii.x+230.||abs(v.y)>radii.y+100.) return vec4(0.);
    vec2 d=(v+vec2(0.,radii.y*.72))/radii;
    float grove=1.-smoothstep(.69,1.1,dot(d,d));
    vec2 pr=(v+vec2(107.*dir,-5.))/vec2(radii.x*1.36,radii.y*.65);
    // The bamboo casts its broken silhouette across the path. Derive
    // transmittance from the hand-painted leaf shadow in this very plate.
    vec2 lobe=vec2(pr.x*-dir,pr.y);
    vec2 shadow_uv=vec2(716.,577.)+lobe*vec2(69.,47.);
    vec3 pigment=texture(sun_surface,shadow_uv/1254.).rgb;
    float shadeleaf=1.-smoothstep(.254,.558,dot(pigment,vec3(.299,.587,.114)));
    float shade=(1.-smoothstep(.42,1.32,dot(pr,pr)-.24*shadeleaf))*(.265+.636*shadeleaf);
    float old=spread(v-vec2(89.,-13.),vec2(102.,61.));
    return vec4(grove,grove*clamp(.53+.66*dir*d.x,0.,1.),shade,old);
}
vec4 town_sun(vec2 p,float dir){
    vec4 s=roof_sun(p,vec2(138.,243.),99.,dir);
    s=max(s,roof_sun(p,vec2(568.,244.),105.,dir));
    s=max(s,roof_sun(p,vec2(335.,406.),148.,dir));
    s=max(s,roof_sun(p,vec2(807.,407.),102.,dir));
    s=max(s,roof_sun(p,vec2(216.,678.),101.,dir));
    s=max(s,roof_sun(p,vec2(923.,679.),101.,dir));
    s=max(s,roof_sun(p,vec2(491.,835.),100.,dir));
    s=max(s,bamboo_sun(p,vec2(619.,606.),vec2(81.,76.),dir));
    s=max(s,bamboo_sun(p,vec2(933.,592.),vec2(100.,64.),dir));
    s=max(s,bamboo_sun(p,vec2(964.,461.),vec2(92.,103.),dir));
    s=max(s,bamboo_sun(p,vec2(924.,228.),vec2(106.,91.),dir));
    s=max(s,bamboo_sun(p,vec2(323.,321.),vec2(75.,65.),dir));
    return s;
}
// The daylight pass for the hand-painted variant. Separate the green of grass,
// warmth of timbers and cool light on slate instead of globally boosting contrast.
vec3 clear_day(vec3 c,float water){
    float y=dot(c,vec3(.299,.587,.114));
    float green=smoothstep(.038,.19,c.g-c.b)*smoothstep(-.081,.017,c.g-c.r);
    float slate=(1.-smoothstep(.04,.145,abs(c.r-c.b)))*(1.-smoothstep(.43,.68,y));
    float exposed=smoothstep(.05,.52,y)*(1.-smoothstep(.76,.99,y));
    vec3 hue=vec3(y)+(c-vec3(y))*1.16;
    hue+=exposed*(vec3(.058,.048,.025)+green*vec3(.017,.104,.003)+slate*vec3(-.044,.006,.085));
    hue+=vec3(.006,.014,.032)*(1.-smoothstep(.12,.5,y));
    return mix(hue,c*vec3(.99,1.20,1.26)+vec3(.006,.021,.035),water);
}
vec3 sun_low(vec3 base,vec2 p,float t,float water,float dir){
    float east=.5+.5*dir;
    vec4 map=town_sun(p,dir);
    float ground=(1.-map.x)*(1.-water);
    float light=clamp(.52+dir*(p.x-627.)/1350.,0.,1.);
    float y=dot(base,vec3(.299,.587,.114));
    // Relax, without erasing, shadow detail already present in the plate.
    // Lift the shaded side with a monotone ramp. A band-pass lift makes
    // bright artificial lines on the hand-painted penumbra.
    float old=ground*clamp(1.62*map.w,0.,1.)*east;
    float brick=soft_rectangle(p-vec2(333.,690.),vec2(19.,77.),4.);
    brick=max(brick,soft_rectangle(p-vec2(506.,498.),vec2(32.,8.),6.));
    float cloth_edge=434.+clamp(p.x-478.,0.,42.)*.49;
    float wharf=smoothstep(cloth_edge-2.,cloth_edge+2.,p.y)*(1.-smoothstep(458.,472.,p.y));
    float props=wharf*soft_rectangle(p-vec2(461.,450.),vec2(55.,28.),6.);
    props=max(props,soft_rectangle(p-vec2(469.,479.),vec2(22.,21.),4.));
    props=max(props,soft_rectangle(p-vec2(1021.,731.),vec2(27.,33.),7.));
    float skyline=1.-smoothstep(670.,735.,p.y+max(0.,60.-p.x));
    vec3 grass=mix(vec3(.41,.493,.213),vec3(.50,.629,.248),step(3.5,float(style)));
    vec3 stone=mix(vec3(.715,.62,.512),vec3(.826,.705,.558),step(3.5,float(style)));
    // Keep stone joints, the grain of the grass and local contrast when
    // recovering the eastern verge from the midday illustration.
    vec2 stone_uv=clamp(p+vec2(235.,-287.),vec2(550.,333.),vec2(585.,481.));
    vec3 paving=texture(sun_surface,stone_uv/1254.).rgb;
    vec2 patch=abs(mod(p+vec2(33.,48.),vec2(280.,210.))-vec2(140.,105.));
    vec3 turf=texture(sun_surface,(patch+vec2(623.,779.))/1254.).rgb;
    vec3 ground_albedo=mix(mix(grass,turf,.57),mix(stone,paving,.90),brick);
    vec3 recovery=max(ground_albedo-base,vec3(.0));
    float weight=old*(1.-props)*mix(.68,.88,brick)*mix(.91,1.,skyline);
    vec3 src=base+weight*recovery;
    src.b-=weight*.025*(1.-brick);
    y=dot(src,vec3(.299,.587,.114));
    float cast=ground*map.z*(1.-props);
    float leaves=.54+.24*sin(.024*p.x+.012*p.y+.11*t)+.15*cos(.031*p.y-.017*p.x)+.07*cos(p.y*.077+p.x*.059);
    float sunlit=clamp(.233+.45*light+.21*leaves+.155*smoothstep(.22,.77,y),0.,1.);
    sunlit=mix(sunlit,.242+.185*light+.563*map.y+.155*smoothstep(.44,.81,y),map.x);
    sunlit*=1.-.87*cast;
    vec3 shade=src*mix(vec3(.498,.508,.665),vec3(.435,.561,.697),east)
        +mix(vec3(.057,.040,.092),vec3(.032,.065,.116),east);
    vec3 key=src*mix(vec3(.979,.818,.779),vec3(.977,.922,.879),east)
        +mix(vec3(.137,.068,.045),vec3(.091,.089,.049),east)*smoothstep(.035,.59,y);
    vec3 result=mix(shade,key,sunlit);
    // Colour and depth of the cast are independent of local pigment.
    result*=vec3(1.)-vec3(.238,.172,.083)*cast*mix(.81,1.,east);
    float shaft=clamp(.37+.22*sin(p.x*.014-dir*p.y*.031)+.19*cos(p.x*.031-dir*p.y*.063),0.,1.);
    float grazing=(1.-cast)*(.38*light+.62*light*light)*(.29+.71*shaft);
    result+=grazing*mix(vec3(.096,.046,.012),vec3(.090,.094,.068),east)*smoothstep(.072,.584,y);
    result*=vec3(1.)-vec3(.092,.077,.017)*(1.-light)*(1.-sunlit);
    // Glancing sunlight catches the east or west hip of each roof.
    result+=vec3(1.,.84,.61)*(.134+.064*(1.-east))*pow(map.y,3.)*smoothstep(.10,.58,y);
    float waterlit=smoothstep(.25,.95,light)*smoothstep(.24,.77,y);
    vec3 ocean=base*mix(vec3(.77,.71,.818),vec3(.79,.894,.96),east)
       +mix(vec3(.078,.036,.092),vec3(.049,.075,.086),east);
    ocean+=waterlit*mix(vec3(.205,.083,.038),vec3(.154,.126,.058),east);
    return mix(result,ocean,water);
}

// Window apertures are recessed. The dark openings carry light, the timber
// lattice occludes it. Round lattice windows and shutters have distinct masks.
vec3 window_field(vec2 p,vec2 center,vec2 extent,float power,float radial,float y){
    vec2 q=p-center;
    if(abs(q.x)>116. || abs(q.y)>156.) return vec3(0.);
    float paper=soft_rectangle(q,extent,1.15);
    if(radial>.5){paper=1.-smoothstep(.85,1.03,length(q/extent));}
    float reveal=1.-smoothstep(.124,.40,y);
    float core=paper*reveal*(.82+.26*spread(q-vec2(.0,4.),extent*.72));
    float wall=spread(q,extent*1.68)*.44+spread(q-vec2(0.,11.),extent*3.14)*.27;
    float spill=spread(q-vec2(0.,47.),vec2(32.,24.))+.33*spread(q-vec2(0.,64.),vec2(48.,42.));
    return vec3(core,wall,spill)*power;
}
vec3 paper_lights(vec2 p,vec3 base,float y){
    vec3 w=vec3(0.);
    // Light only the occupied rooms and respect signs, curtains, pots and goods.
    if(p.y<420.){
        w+=window_field(p,vec2(193.,282.),vec2(15.,14.),.46,0.,y);
        w+=window_field(p,vec2(88.,277.),vec2(12.,8.),.36,0.,y);
        w+=window_field(p,vec2(626.,285.),vec2(16.,13.),.87,0.,y);
        w+=window_field(p,vec2(519.,285.),vec2(10.,13.),.57,0.,y);
    }
    if(p.y>300. && p.y<630.){
        w+=window_field(p,vec2(276.,457.),vec2(14.),.68,1.,y);
        w+=window_field(p,vec2(391.,457.),vec2(14.),.81,1.,y);
        w+=window_field(p,vec2(333.,455.),vec2(21.,16.),.24,0.,y);
        w+=window_field(p,vec2(751.,433.),vec2(15.,7.),.76,0.,y);
        w+=window_field(p,vec2(755.,447.),vec2(9.,8.),.76,0.,y);
        w+=window_field(p,vec2(807.,456.),vec2(21.,14.),.53,0.,y);
        w+=window_field(p,vec2(867.,442.),vec2(17.,14.),.41,0.,y);
    }
    if(p.y>580.){
        w+=window_field(p,vec2(164.,714.),vec2(15.,14.),.9,0.,y);
        w+=window_field(p,vec2(271.,709.),vec2(14.,9.),.78,0.,y);
        w+=window_field(p,vec2(924.,713.),vec2(21.,19.),.31,0.,y);
        w+=window_field(p,vec2(443.,872.),vec2(11.,13.),.72,0.,y);
        w+=window_field(p,vec2(547.,870.),vec2(15.,12.),.55,0.,y);
        w+=window_field(p,vec2(490.,875.),vec2(21.,18.),.28,0.,y);
    }
    // Timber receives warm bounce, the openings remain the brightest element.
    return vec3(1.,.695,.30)*w.x + (base*vec3(.83,.47,.17)+vec3(.12,.045,.008))*w.y+
        (base*vec3(.314,.179,.053)+vec3(.025,.008,.0))*w.z;
}
vec3 lamp(vec2 p, vec2 pos,vec2 scale,vec3 base,float t, float phase){
    vec2 q=p-pos;
    if(abs(q.x)>184.||abs(q.y)>203.) return vec3(0.);
    float flicker=1.+.016*sin(t*2.12+phase)*sin(t*.85)+.008*sin(t*3.75+phase*2.);
    float core=spread(q,scale);
    float red=smoothstep(.04,.38,base.r-base.g);
    float frame=1.-smoothstep(.72,1.23,length(q/scale));
    vec3 wick=vec3(.92,.604,.241)*core*mix(.69,1.07,red)+frame*vec3(.21,.076,.009);
    vec3 paper=base*vec3(.50,.36,.19)*frame;
    float glow=spread(q,21.*vec2(1.,1.14))*.372+spread(q,vec2(54.,50.))*.212;
    // Light spreads over the plaster, sill, and down the facade onto the street.
    float wall=spread(q-vec2(0.,22.),vec2(42.,46.))*.69+spread(q-vec2(0.,38.),vec2(68.,57.))*.32;
    float road=spread(q-vec2(0.,85.),vec2(51.,28.))+.47*spread(q-vec2(0.,94.),vec2(102.,63.));
    float ground=smoothstep(51.,80.,q.y);
    float bounced=wall*mix(.689,.23,ground)+road*ground*.438;
    return (wick+paper+glow*vec3(.678,.292,.082)+bounced*(base*vec3(.632,.343,.118)+vec3(.063,.018,.004)))*flicker;
}
vec3 lamps(vec2 p,vec3 base,float t){
    float y=dot(base,vec3(.299,.587,.114));
    vec3 lit=paper_lights(p,base,y);
    lit+=lamp(p,vec2(766.,420.),vec2(10.4,11.4),base,t,1.);
    lit+=lamp(p,vec2(842.,420.),vec2(10.4,11.4),base,t,.3);
    lit+=lamp(p,vec2(297.,695.),vec2(7.8,12.7),base,t,2.6);
    return lit;
}
vec3 grade_port(vec3 base, vec2 p, float t, float water){
    if(!revised){return light_town(base,p,t,water);}
    float a=1.-smoothstep(0.,1.,light_period);
    float b=max(0.,1.-abs(light_period-1.));
    float c=max(0.,1.-abs(light_period-2.));
    float n=smoothstep(2.,3.,light_period);
    if(b>.999){
        vec3 day=light_town(base,p,t,water);
        return style==0 ? clear_day(day,water):day;
    }
    vec3 result=vec3(0.);
    if(a>.001){result+=a*sun_low(base,p,t,water,1.);}
    if(c>.001){result+=c*sun_low(base,p,t,water,-1.);}
    if(n>.001){
        vec3 sky=vec3(.018,.035,.088)+vec3(.263,.360,.566)*base;
        sky+=vec3(-.017,.006,.051)*dot(base,vec3(.299,.587,.114));
        sky+=water*vec3(.0,.003,.020);
        result+=n*sky;
    }
    vec3 light=lamps(p,base,t);
    result+=light*(.085*a+.205*c+.995*n);
    // Soft shoulder keeps highlights warm while preserving the lamp's volume.
    vec3 peak=max(result-.875,vec3(0.));
    return min(result,vec3(.875))+.125*(1.-exp(-8.*peak));
}

float wave_zone(vec3 sample_rgb,vec2 p){
    // Exclude architecture, furniture and shop signs; only the surface glints.
    float hue=sample_rgb.b-sample_rgb.r;
    float shore=677.0 + max(0.0,min(p.x,1254.-p.x))*.49;
    float in_sea=smoothstep(shore-25.,shore+5.,p.y);
    in_sea*=1.-box(p,vec2(684.,1094.),vec2(178.,115.));
    return smoothstep(.059,.139,hue)*in_sea;
}
// Use only the relief of the glazed tiles on the existing A roofs. Warm
// sun patches, the bamboo shadow, the eaves and walls keep the E painting.
uniform sampler2D tile_relief : source_color, filter_linear, repeat_disable;
uniform float detail_gain = 0.0;
float tile_fan(vec2 p,vec2 pos,float ridge_width,float eave_width,float rise){
    vec2 d=p-pos;
    float span=mix(ridge_width,eave_width,clamp(d.y/rise,0.,1.));
    return smoothstep(0.,3.,min(d.y,rise-d.y))*
           (1.-smoothstep(span-2.4,span,abs(d.x)));
}
float ceramics(vec2 p){
    if(p.y<171.||p.y>835.)return 0.;
    if(p.y<250.)return tile_fan(p,vec2(138.,171.),51.,92.,67.)+
                       tile_fan(p,vec2(569.,171.),51.,92.,66.);
    if(p.y<440.)return tile_fan(p,vec2(335.,331.),88.,124.,60.)+
                       tile_fan(p,vec2(335.,411.),114.,145.,21.)+
                       tile_fan(p,vec2(805.,331.),51.,95.,66.);
    if(p.y<690.)return tile_fan(p,vec2(217.,605.),50.,94.,66.)+
                       tile_fan(p,vec2(923.,605.),50.,94.,66.);
    return tile_fan(p,vec2(492.,762.),50.,95.,65.);
}
float local_value(sampler2D tex,vec2 at){
    vec2 a=vec2(3.85,1.43)/1254.;
    vec2 b=vec2(2.78,-3.87)/1254.;
    vec2 c=vec2(-.37,4.4)/1254.;
    vec3 near_rgb=texture(tex,at+a).rgb+texture(tex,at-a).rgb+
                  texture(tex,at+b).rgb+texture(tex,at-b).rgb+
                  texture(tex,at+c).rgb+texture(tex,at-c).rgb;
    return dot(near_rgb,vec3(.299,.587,.114))/6.;
}
vec3 tile_finish(vec3 sun,vec2 p){
    float k=ceramics(p)*detail_gain;
    if(k<.001)return sun;
    vec2 at=p/1254.;
    vec3 v=vec3(.299,.587,.114);
    float relief=dot(texture(tile_relief,at).rgb,v)-local_value(tile_relief,at);
    float original=dot(sun,v)-local_value(sun_surface,at);
    float shade=clamp(1.18*relief-.77*original,-.23,.24);
    return clamp(sun+vec3(shade*k),vec3(.025),vec3(1.));
}

// Ningbo's seven boards are part of the background. Catch moonlight
// on the gold leaf only; the navy field and the exteriors stay dark.
float lettering(vec2 p,vec3 rgb){
    vec2 center;
    if(p.y<380.) center=p.x<260.?vec2(57.,300.):vec2(488.,300.);
    else if(p.y<605.) center=p.x<455.?vec2(209.,458.):vec2(722.,457.);
    else if(p.y<811.) center=p.x<440.?vec2(133.,732.):vec2(840.,732.);
    else center=vec2(409.,889.);
    vec2 delta=abs(p-center);
    float sign_ink=1.-smoothstep(15.1,19.8,max(delta.x,delta.y));
    float gold=smoothstep(.09,.37,rgb.r-rgb.b)*smoothstep(.29,.72,rgb.r)*smoothstep(.01,.22,rgb.g-rgb.b);
    return sign_ink*gold;
}

void fragment(){
    float t=still_time>=0.?still_time:TIME;
    vec2 p=art_point(UV);
    float alpha=foreground?roofs(p):1.;
    if(alpha<.0001){discard;}
    vec2 at=p/1254.;
    vec3 base=texture(TEXTURE,at).rgb;
    if(style==4 && detail_gain>0.) base=tile_finish(base,p);
    // Live rack focus follows the player in the HD-2D study. The center lane
    // stays fully legible. No UI or actor is processed by the lens.
    if(style==1) {
        float z=abs(UV.y-actor_focus);
        float coc=smoothstep(.109,.237,z);
        if(coc>.002){
            vec2 o=vec2(coc*1.48/1254.,0.);
            vec3 soft=(texture(TEXTURE,at+o).rgb+texture(TEXTURE,at-o).rgb+
                       texture(TEXTURE,at+o.yx).rgb+texture(TEXTURE,at-o.yx).rgb)*.12;
            vec2 d=vec2(o.x*.69);
            soft+=(texture(TEXTURE,at+d).rgb+texture(TEXTURE,at-d).rgb+
                   texture(TEXTURE,at+d*vec2(1.,-1.)).rgb+texture(TEXTURE,at+d*vec2(-1.,1.)).rgb)*.13;
            base=mix(base,soft,.94*coc);
        }
    }
    float water=wave_zone(base,p);
    if(water>0. && breeze>0.){
        // Light animates on water only. Never displace the quay or coast.
        float phase=sin(p.x*.011+p.y*.115+t*1.13)+.42*sin(p.x*.028-p.y*.053+t*.72);
        float ripple=sin(phase*.91+p.y*.292+1.97*t)+.58*cos(p.x*.048+p.y*.63-1.5*t);
        float glint=smoothstep(1.12,1.57,ripple)*smoothstep(.15,.49,base.g);
        float energy=(.047*phase+.041*ripple);
        base+=water*breeze*(base*energy+vec3(.41,.5,.52)*glint);
    }
    vec3 painted=grade_port(base,p,t,water);
    if(revised && style==4 && light_period>2.5) {
        vec3 gilding=base*vec3(.87,.79,.747);
        painted=mix(painted,max(painted,gilding),lettering(p,base));
    }
    if(style==1 && light_period < 2.5 && (!revised || light_period==1.)){
        // Moving dappled slivers from the northwest. Only the two layers of
        // the scenery use this, so glyphs do not bloom or shimmer.
        float run=p.x-p.y*.78;
        float r=.54*sin(run*.047+t*.115)+.24*cos(run*.178+t*.205)+.22*cos(run*.016-t*.072);
        float rays=smoothstep(.28,1.,r)*clamp(1.12-.00089*p.y,0.,1.);
        painted+=vec3(.090,.057,.023)*rays*(light_period==1.?1.:.67);
        float sparkle=pow(max(.0,sin(p.x*.35+p.y*.17+t*.93)*cos(p.y*.21-t*1.23)),8.);
        painted+=vec3(.83,.79,.46)*water*sparkle*smoothstep(.52,.91,base.g)*.6;
    }
    COLOR=vec4(painted,alpha);
}
