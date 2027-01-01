shader_type canvas_item;
render_mode unshaded;
uniform sampler2D drops : filter_linear_mipmap,repeat_enable;
uniform sampler2D sea_map : filter_linear_mipmap,repeat_enable;
uniform vec2 datum;
uniform vec2 step_units;
uniform vec2 wind_to;
uniform float seconds;
uniform float surf;
uniform bool lighter=false;
uniform float tone;
uniform vec3 tint;
varying vec2 pixel;
varying vec3 path;
void vertex(){
    pixel=VERTEX;
    path=COLOR.rgb;
}
float fin(float a,float k){
    float u=clamp(1.-abs(a)*k,0.,1.);
    return u*u*(3.-2.*u);
}
void fragment(){
    // UV.x is across the ribbon, UV.y arc length from launch, in chart cells.
    // path = age / lifetime, break strength, distance of this hull passage.
    vec2 pos=datum+pixel*step_units;
    float shore=textureLod(sea_map,pos/vec2(2160.,1080.),0.).r;
    float age=path.r;
    float fade=(1.-smoothstep(.08,.995,age))*path.g;
    float travelled=path.b*18.;
    vec2 dr=(pos-wind_to*(age*.333+seconds*.037));
    float wake=UV.x*2.-1.;
    vec4 dust=texture(drops,(dr*vec2(4.19,4.46)+.5)/256.);
    vec4 salt=texture(drops,(dr*vec2(14.391,16.877)+.5)/256.);
    vec4 broken=texture(drops,(dr*vec2(32.932,29.143)+.5)/256.);
    float plume=UV.y*.96+age*.57;
    float swell=.5+.5*sin(6.792*plume+1.8*wake-1.04*seconds+1.42*dust.a);
    float displacement=(.036+.106*age)*(dust.r+salt.b-1.)+.016*sin(plume*6.1+seconds*1.69);
    float span=abs(wake+displacement);
    float line=.705+.043*swell+.06*age*(salt.g-.5);
    float edge=fin((span-line),7.42);
    float outer=fin(span-line-.104-.043*swell,16.52);
    float inner=fin(span-line+.098*swell,4.06);
    float frost=.46*dust.b+.35*salt.r+.19*broken.g;
    float shell=smoothstep(.28,.807,frost+.18*swell);
    float wash=fin(span,2.14+age*1.17);
    float curl=sin(23.*age+UV.y*4.03+3.82*dust.g+span*3.26);
    float nuggets=smoothstep(.48,.84,salt.r*.47+broken.b*.53);
    float chop=wash*(.15+.55*shell+(.24+.13*curl)*nuggets);
    float blade=(.835*edge+.31*outer+.288*inner)*(.178+shell*.662+.32*nuggets);
    float fringe=.883*smoothstep(.67,.892,salt.g*.71+broken.r*.29)*fin(span-line,3.8);
    float trough=fin(span,.995);
    float foam=(blade+fringe+chop)*fade;
    vec3 aerated=mix(vec3(.052,.538,.684),vec3(.145,.63,.664),tone);
    vec3 white=mix(vec3(.856,.995,.988),vec3(1.,.991,.888),tone);
    float amount=.26*fade*trough*(.49+shell);
    vec3 paint=mix(aerated,white,clamp(.06+1.025*(foam+.143*nuggets+.221*shell),0.,1.));
    float foot=clamp((.15+smoothstep(.0,.33,travelled))*(1.-smoothstep(.35,.505,shore)),0.,1.);
    float visibility=clamp(amount+foam*.943,0.,.962)*foot;
    if(lighter){
        float fresh=(1.-smoothstep(.015,.47,age))*(1.-smoothstep(.53,4.18,travelled));
        float drift=.113*(dust.g-.5)+.089*swell*(.34+age);
        float pulse=fin(span-line+drift,5.3)+.29*outer+.31*wash;
        float ribbon=fin(mod(plume*1.85+.36*span*span-.78*seconds+salt.a*.14,1.)-.5,3.14);
        float feather=fin(span-.44-.087*curl,2.631)*ribbon;
        float glaze=(.27+.51*shell+.15*salt.b)*(.72+.28*swell);
        float edge_life=(1.-smoothstep(.20,.91,age))*(1.-smoothstep(4.6,10.2,travelled));
        float lace=(pulse*glaze*(.43+.62*shell)+.27*trough*(.46+.65*shell)+.38*feather)*edge_life;
        float froth=clamp((.57*chop+.63*blade+.43*fringe+.28*feather)*fresh,0.,1.);
        paint=mix(vec3(.194,.674,.784),vec3(.658,.896,.909),clamp(.42*glaze+fresh*.41,.0,1.));
        paint=mix(paint,white,clamp(fresh*.29+froth,0.,1.));
        visibility=clamp(fade*foot*(.655*lace+.757*froth),0.,.818);
    }
    COLOR=vec4(paint*tint,visibility*surf);
}
