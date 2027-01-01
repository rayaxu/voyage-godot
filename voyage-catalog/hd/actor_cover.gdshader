shader_type canvas_item;
render_mode unshaded;
#include "res://hd/registration.gdshaderinc"
// Decide depth for each actor independently. Vertex coordinates keep this
// independent of sprite atlas UVs, camera scrolling and the display scale.
uniform sampler2D scenery : source_color, filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 actor_size;
uniform int style=4;
varying vec2 point;
void vertex(){
    point=VERTEX;
}
float soft_box(vec2 p,vec2 at,vec2 halfsize){
    vec2 d=abs(p-at)-halfsize;
    return 1.-smoothstep(-.42,.52,max(d.x,d.y));
}
float grove(vec2 p,vec2 foot,vec2 center,vec2 size,float root,float tilt,vec3 c){
    vec2 q=p-center;
    if(abs(q.x)>size.x+9.||abs(q.y)>size.y+11.)return 0.;
    // Foliage is a foreground, regardless of the direction of entry.
    float edge_x=1.-(.19+.52*smoothstep(.01,.86,q.y/size.y))*smoothstep(.0,.86,q.x/size.x);

    // Stems are solid near the roots. The silhouette breaks up towards the
    // crown, where the original highlighted leaf strokes pass in front.
    vec2 v=vec2(q.x+clamp(q.y,-size.y,size.y)*.18,q.y)/size;
    float edge=dot(v,v);
    float is_green=1.-smoothstep(.048,.111,c.r-c.g);
    float blade=smoothstep(.697,.86,c.g)*smoothstep(.148,.30,c.g-c.b)*is_green;
    float stem=(1.-smoothstep(.22,.46,c.g))*smoothstep(.015,.105,c.g-c.r+.046);
    float leaf_colour=smoothstep(-.006,.093,c.g-c.b)*is_green;
    float foliage=(1.-smoothstep(.30,.93,edge))*(1.-.79*smoothstep(.45,.60,c.g));
    float tip=(1.-smoothstep(.94,1.21,edge))*max(blade,stem*.76);
    float bamboo_mask=smoothstep(.057,.20,c.g-c.b);
    float stem_gate=mix(1.,bamboo_mask,smoothstep(.32,.79,v.x+.34*v.y));
    float gap=smoothstep(.135,.71,max(tip,foliage*leaf_colour));
    float wall=(1.-smoothstep(.73,.9,v.x+.32*v.y));
    gap*=mix(wall*stem_gate,1.,blade);
    if(q.x>0. && q.y>0.)gap*=mix(edge_x,1.,blade);
    if(center.x==622. && p.x>663.) {
        float sil=1.-smoothstep(682.,690.,p.x+max(0.,p.y-539.)*.43);
        gap*=max(sil,blade);
    }
    // The lit blades and bright edges of bamboo trunks remain in the
    // foreground. The darker gaps between them are windows behind which
    // a walker remains readable. This follows both the head and the coat.
    float leaf=smoothstep(.51,.81,c.g)*smoothstep(.052,.198,c.g-c.b);
    float in_grove=1.-smoothstep(.48,1.39,dot((foot-center-vec2(0.,21.))/size,
                                                          (foot-center-vec2(0.,21.))/size));
    float shoulders=1.-smoothstep(10.,22.,length((p-foot+vec2(0.,24.))*vec2(1.16,.79)));
    float shade=(.25+.34*in_grove)*(.47+.53*shoulders);
    float part=mix(shade,.015,leaf);
    // A high contrast shirt should never show in front of a lit leaf.
    return gap*(1.-part);
}
float canopy(vec2 p,vec2 foot,vec3 c){
    if(p.x<398.||p.x>526.||p.y<424.||p.y>513.||foot.y>=502.)return 0.;
    float behind=1.-smoothstep(487.,502.,foot.y);
    float fall=style==4 ? 435.+max(0.,p.x-480.)*.47 : 436.+max(0.,p.x-480.)*.57;
    float edge=style==4 ? 464.6+1.95*cos(.26*p.x)-3.7*smoothstep(481.,488.,p.x)
                            -9.3*smoothstep(501.,505.,p.x) : 454.75+1.35*cos(.5*p.x);
    float left=408.+max(0.,p.y-435.)*(style==4? .90:.15);
    float right=style==4?516.:493.;
    float area=smoothstep(left-1.,left+.3,p.x)*(1.-smoothstep(right-.7,right+.45,p.x));
    float upper=smoothstep(fall-1.4,fall+.15,p.y)*(1.-smoothstep(edge-.25,edge+.92,p.y));
    float awning=area*upper;
    float post=soft_box(p,vec2(style==4 ? 489. : 491.,477.),vec2(1.45,20.));
    float stock=soft_box(p,vec2(451.,482.),vec2(34.,17.));
    return max(awning,max(post,stock))*behind;
}
float object(vec2 p,vec2 foot,vec2 center,vec2 size,float bottom){
    return soft_box(p,center,size)*(1.-smoothstep(bottom-3.,bottom+2.,foot.y));
}
// Below the ridge layer each actor still has its own depth. A person
// approaching a threshold must be in front of that house, whilst a
// person walking on a side road slips behind the nearest projecting eave.
float timber(vec2 p,vec2 foot,vec2 top,float roof_width,float bottom,float tip){
    vec2 q=p-top;
    if(foot.y>=bottom || q.y<42. || p.y>bottom+2. || abs(q.x)>roof_width+8.)return 0.;
    float flank=roof_width+1.6*smoothstep(55.,tip,q.y)-5.2*smoothstep(tip-2.,tip+1.,q.y);
    float cut=1.-smoothstep(flank-.62,flank+.4,abs(q.x));
    float latch=1.-smoothstep(bottom-4.,bottom,foot.y);
    return latch*cut*(1.-smoothstep(bottom-2.,bottom,p.y));
}
float cover(vec2 p,vec2 foot,vec3 c){
    float occ=canopy(p,foot,c);
    occ=max(occ,timber(p,foot,vec2(138.,161.),100.,328.,80.));
    occ=max(occ,timber(p,foot,vec2(569.,161.),103.,329.,81.));
    occ=max(occ,timber(p,foot,vec2(334.,319.),143.,496.,112.));
    occ=max(occ,timber(p,foot,vec2(804.,319.),102.,489.,81.));
    occ=max(occ,timber(p,foot,vec2(216.,593.),100.,763.,83.));
    occ=max(occ,timber(p,foot,vec2(922.,593.),101.,766.,82.));
    occ=max(occ,timber(p,foot,vec2(492.,750.),100.,916.,80.));
    occ=max(occ,grove(p,foot,vec2(622.,545.),vec2(84.,76.),609.,-26.,c));
    occ=max(occ,grove(p,foot,vec2(946.,541.),vec2(100.,66.),597.,-23.,c));
    occ=max(occ,grove(p,foot,vec2(975.,369.),vec2(83.,104.),461.,-23.,c));
    occ=max(occ,grove(p,foot,vec2(930.,146.),vec2(108.,89.),224.,-17.,c));
    occ=max(occ,grove(p,foot,vec2(326.,268.),vec2(87.,66.),325.,-4.,c));
    occ=max(occ,grove(p,foot,vec2(181.,384.),vec2(41.,66.),442.,-10.,c));
    // Willow crowns on the north margin, restricted to hanging leaves;
    // never hide a sailor in the pale turf or in the cast tree shadow.
    if(p.y<195.){
        float top=40.+69.*(1.-smoothstep(64.,266.,p.x))+137.*smoothstep(1015.,1202.,p.x);
        float blades=smoothstep(.16,.35,c.g-c.b)*(1.-smoothstep(.015,.077,c.r-c.g));
        float shade=1.-smoothstep(.19,.34,c.g);
        float branch=(1.-smoothstep(top-12.,top+8.,p.y))*max(.74*shade,.90*blades);
        occ=max(occ,branch);
    }
    // Trading signs, goods and the props flanking the quay.
    occ=max(occ,object(p,foot,vec2(56.,300.),vec2(19.,18.),337.));
    occ=max(occ,object(p,foot,vec2(488.,300.),vec2(19.,18.),337.));
    occ=max(occ,object(p,foot,vec2(211.,457.),vec2(18.,17.),501.));
    occ=max(occ,object(p,foot,vec2(721.,458.),vec2(17.,17.),496.));
    occ=max(occ,object(p,foot,vec2(134.,731.),vec2(17.,17.),771.));
    occ=max(occ,object(p,foot,vec2(838.,729.),vec2(17.,17.),770.));
    occ=max(occ,object(p,foot,vec2(410.,888.),vec2(16.,17.),925.));
    occ=max(occ,object(p,foot,vec2(823.,1088.),vec2(25.,24.),1111.));
    occ=max(occ,object(p,foot,vec2(543.,1077.),vec2(22.,30.),1105.));
    occ=max(occ,object(p,foot,vec2(564.,1072.),vec2(15.,19.),1092.));
    occ=max(occ,object(p,foot,vec2(799.,1095.),vec2(10.,13.),1111.));
    occ=max(occ,object(p,foot,vec2(844.,1103.),vec2(13.,14.),1118.));
    occ=max(occ,object(p,foot,vec2(544.,1142.),vec2(11.,15.),1159.));
    occ=max(occ,object(p,foot,vec2(826.,1142.),vec2(11.,15.),1159.));
    return occ;
}
void fragment(){
    vec2 p=atlas_point(origin+point*(1254./1024.));
    vec2 foot=atlas_point(origin+actor_size*vec2(.5,1.));
    vec3 c=texture(scenery,p/1254.).rgb;
    float occlusion=cover(p,foot,c);
    COLOR.a*=1.-occlusion;
}