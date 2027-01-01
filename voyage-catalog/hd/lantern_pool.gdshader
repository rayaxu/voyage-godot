shader_type canvas_item;
render_mode unshaded, blend_add;
// The coordinates are local to the street, not the moving camera.
// An aperture, a pool on the ground and a reflection in water each have
// their own falloff. Keep fine lines in the painted lattice visible.
uniform float late=1.;
uniform vec2 hearth=vec2(-2048.);
uniform float fixed_time=-1.;
varying vec2 world;
void vertex(){world=VERTEX;}
void fragment(){
    vec2 q=(UV-.5)*2.;
    float t=fixed_time>=0.?fixed_time:TIME;
    vec2 anchor=world-UV/max(fwidth(UV),vec2(.001))*fwidth(world);
    float offset=.84*anchor.x+.24*anchor.y;
    float life=1.+.017*sin(2.19*t+offset)+.013*sin(4.746*t+offset*.31);
    vec2 hearth_vec=world-hearth;
    float burn=exp(-.000481*dot(hearth_vec,hearth_vec));
    life*=1.+burn*(.123*sin(t*4.03+.61*sin(t*8.69))+.057*sin(t*9.56));
    float radius=dot(q,q);
    float envelope=1.-smoothstep(.42,1.,radius);
    float v;
    if(COLOR.a>.8){
        // Fine reflections are sheared by travelling wavelets. Only the
        // vertical ripple train dances; the lantern itself is fixed.
        float a=world.y*1.14+sin(world.y*.34-t*1.98)*1.9-t*2.75;
        float ripple=sin(a+.91*sin(world.y*.28+world.x*.14+t*.75));
        float x=(q.x+sin(a*.357+t*.612)*.097+ripple*.082);
        v=(.39+.56*smoothstep(.07,.91,ripple)+.65*smoothstep(.92,.99,ripple))*exp(-9.8*x*x-2.85*q.y*q.y);
    }else if(COLOR.a>.45){
        // Inner flame and orange air over the actual paper shade.
        float air=.23*exp(-3.7*radius);
        float core=.37*exp(-12.*radius)+.73*exp(-63.*radius);
        // .50 over the street, .70 on the wall behind signs, .60 at sea.
        v=(COLOR.a<.65 ? air : 0.) + (COLOR.a>.55 ? core : 0.);
    }else{
        // Broader light on a stone lintel, landing or street.
        float streak=.096*sin(world.x*.459+world.y*.94)+.063*sin(world.y*1.53-world.x*.125);
        v=(.72*exp(-3.91*radius)+.31*exp(-9.53*radius))*(1.+.214*streak);
    }
    COLOR=vec4(COLOR.rgb*v*life*envelope*late,1.);
}
