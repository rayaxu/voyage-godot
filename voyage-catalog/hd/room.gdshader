shader_type canvas_item;
render_mode unshaded;
uniform sampler2D painted : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 window=vec4(0.,0.,1.,1.);
uniform int light_period=1;
uniform bool open_shutters=false;
uniform vec3 morning_shadow=vec3(0.89,0.90,0.97);
uniform vec3 late_shadow=vec3(0.85,0.794,0.79);
// Most backdrops are rectangular. L-shaped rooms and nave/chancel
// transitions use the same shoulders as the source sprite. Constrain
// the offset to the back wall so the counter and lower floor stay put.
uniform vec3 arch=vec3(0.);
uniform vec3 art=vec3(0.);
vec2 register_room(vec2 p) {
    if (arch.z<.01) return p;
    float x;
    if (p.x<arch.x) x=p.x/arch.x*art.x;
    else if (p.x<arch.y||arch.y>=.999) x=mix(art.x,art.y,(p.x-arch.x)/(arch.y-arch.x));
    else x=1.-(1.-p.x)*(1.-art.y)/(1.-arch.y);
    float y=p.y+(art.z-arch.z)*min(1.,p.y/arch.z);
    return mix(p,vec2(x,y),1.-smoothstep(arch.z+.013,arch.z+.129,p.y));
}
void fragment(){
    vec2 uv=window.xy+register_room(UV)*window.zw;
    vec4 brush=texture(painted,uv);
    // The narrow opening between Cayenne's blue shutters looks outdoors.
    // Composite the sky only behind the opening, before the lighting pass.
    // Exterior cutouts and the original room outline remain transparent.
    if(open_shutters && uv.x>.16 && uv.x<.20 && uv.y>.04 && uv.y<.10){
        vec3 sky=mix(vec3(.25,.51,.69),vec3(.63,.81,.88),smoothstep(.045,.096,uv.y));
        if(light_period==0)sky=mix(sky,vec3(.94,.77,.63),.35);
        if(light_period==2)sky=mix(sky,vec3(.97,.54,.37),.53);
        if(light_period==3)sky=vec3(.12,.20,.31);
        brush=vec4(mix(sky,brush.rgb,brush.a),1.);
    }
    // Fixed room footprint. Never resize Stage or alter its input scale.
    float edge=smoothstep(.26,.86,brush.a)*step(.04,texture(TEXTURE,UV).a);
    vec3 base=brush.rgb;
    float lum=dot(base,vec3(.299,.587,.114));
    float shadow=smoothstep(.62,.96,distance(UV,vec2(.5,.5)));
    base*=1.-.14*shadow;
    vec2 q=UV;
    if(light_period==0||light_period==2){
        float east=float(light_period==0);
        float sun=mix(q.x,1.-q.x,east);
        float light=1.-smoothstep(.10,1.,sun+.32*q.y);
        base*=mix(mix(late_shadow,morning_shadow,east),vec3(1.073,1.015,.974),light*.87+.11);
    }
    if(light_period==3){
        float lamps=1.-smoothstep(.18,.67,distance(q,vec2(.50,.41)));
        base*=mix(vec3(.589,.614,.778),vec3(.987,.852,.805),lamps);
        base+=mix(vec3(.006,.009,.027),vec3(.031,.016,.002),lamps);
        float amber=smoothstep(.58,.89,lum)*smoothstep(.01,.17,brush.r-brush.b);
        base+=.055*amber*vec3(1.,.77,.48);
    }
    COLOR.rgb=base;
    COLOR.a*=edge;
}
