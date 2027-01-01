shader_type canvas_item;
render_mode unshaded;
uniform float phase=1.;
uniform vec4 frames[12];
// Twelve facades, six light sources each. Match portico.gd.
uniform vec4 panes[72];
uniform float latitude=0.;
uniform bool lights=false;
uniform bool wood_door=false;
uniform bool paper=false;
varying flat float panel;
uniform vec3 bias=vec3(1.);
void vertex(){
    // Keep UV independent of atlas grids (some wings are asymmetrical).
    panel=floor(COLOR.r*16.+.5);
}
uniform float freeze=-1.0;
// The source is the actual hand-painted window, not an untextured patch.
// A house always has the same geometry, day or night.
vec3 leaded(vec2 uv, vec3 original, vec3 ink, int index, float period, float west){
    vec4 box=frames[index];
    vec2 p=(uv-box.xy)/max(box.zw,vec2(.001));
    float l=dot(original,vec3(.275,.59,.135));
    float bluegrey=clamp((original.b-original.r)*1.81+.28,.0,1.);
    float direct=0.;
    float ambient=0.;
    float lamp=0.;
    float rice=0.;
    vec3 fire=vec3(0.);
    // Light comes through blue-grey glass and warm oiled paper. The highest
    // highlights and deepest lead strips retain their natural colour.
    float transparent=smoothstep(.066,.181,l)*(1.-smoothstep(.318,.503,l));
    transparent=clamp(transparent+.47*bluegrey*(1.-smoothstep(.29,.64,l)),.0,1.);
    for(int w=0;w<6;w++){
        vec4 ap=panes[index*6+w];
        if(ap.z==0.)break;
        vec2 v=2.*(p-ap.xy)/abs(ap.zw);
        float flicker=.991+.024*sin(period*2.73+float(w)*5.4+float(index)*.825+latitude);
        float d=dot(v*vec2(.922,.78),v*vec2(.922,.78));
        float edge=max(abs(v.x),abs(v.y));
        if(ap.z<0.){
            // Paper lanterns shine from their centres and become red at the rim.
            float red=smoothstep(.127,.354,original.r-original.g);
            float b=1.-smoothstep(.32,1.22,d);
            vec3 flame=mix(vec3(1.13,.923,.483),vec3(1.0,.276,.086),red*.63+min(1.,d)*.36);
            fire+=flame*(b*.79+.16*exp(-d*.43))*flicker;
        }
        else if(d<14.) {
            float glow=1./(1.+d*.78+d*d*.174);
            float core=clamp(1.-d*.29,0.,1.);
            float inside=(1.-smoothstep(.67,1.13,edge))*core;
            if(!paper && !wood_door){
                float divider=(.33+.11*step(ap.z,.07))*(1.-smoothstep(.044,.149,abs(v.x)));
                float rail=.258*(1.-smoothstep(.052,.15,abs(v.y+.127)));
                inside*=1.-max(divider,rail);
            }else if(paper){
                float parchment=smoothstep(.45,.742,l)*(1.-bluegrey);
                rice=max(rice,inside*parchment);
            }
            float sky=clamp(.99-v.y*.209+.127*v.x*west,0.,1.36);
            float jitter=.88+.12*sin(float(w)*12.167+float(index)*7.83+latitude);
            ambient=max(ambient,glow*jitter);
            if(wood_door){
                // Warmth reflected from an interior lamp, strongest at floor level.
                float threshold=(1.-smoothstep(.49,1.,edge))*(.13+.36*smoothstep(-1.,.94,v.y));
                direct=max(direct,jitter*threshold*flicker*(1.-smoothstep(.15,.38,l)));
            }else direct=max(direct,jitter*inside*transparent*sky);
            lamp=max(lamp,jitter*inside*flicker*sky*smoothstep(.168,.446,original.r)*max(.14,bluegrey));
        }
    }
    // Doorways borrow a little colour from the illuminated front wall.
    vec2 spill=(p-vec2(.501,.855))*vec2(6.591,5.975);
    float inner=.085*exp(-dot(spill,spill));
    float k=clamp(phase-1.,.0,1.);
    float dusk=clamp(phase-2.,.0,1.);
    vec3 amber=vec3(.989,.499,.164);
    vec3 wash=amber*(.092*ambient+inner)*(.68+.32*l);
    float shine=(.86*direct+.24*lamp);
    vec3 lamplight=vec3(1.02,.628,.233)*shine+wash+fire;
    if(paper)lamplight+=vec3(.407,.229,.045)*rice;
    return ink+lamplight*k*mix(.284,1.,dusk);
}
void fragment(){
    vec4 brush=texture(TEXTURE,UV,-.48);
    float morning=clamp(1.-phase,0.,1.);
    float evening=clamp(phase-1.,0.,1.);
    float night=clamp(phase-2.,0.,1.);
    vec3 tint=mix(vec3(1.01,1.,.98),vec3(.905,.943,1.),morning);
    tint=mix(tint,vec3(1.,.853,.851),evening);
    tint=mix(tint,vec3(.390,.507,.744),night);
    vec3 c=brush.rgb;
    float lum=dot(c,vec3(.30,.59,.11));
    c=mix(vec3(lum),c,.886);
    c=vec3(.026,.023,.01)+c*vec3(.974,.959,.974)+vec3(.008,.009,.037)*(1.-lum);
    c=c*tint*bias+vec3(.005,.008,.019)*(1.-lum);
    if(lights && phase>1.0 && brush.a>.05){
        int cell=clamp(int(panel),0,11);
        float period=freeze<0.?TIME:freeze;
        c=leaded(UV,brush.rgb,c,cell,period,evening-morning);
    }
    COLOR=vec4(c,smoothstep(.13,.915,brush.a));
}
