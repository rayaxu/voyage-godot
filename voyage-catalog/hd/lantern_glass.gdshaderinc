// Painted fire has its own luminance. Only its coals and flames
// receive emissive light; stone and wood remain legible.
uniform vec2 embers=vec2(-2048.);
vec3 ember_glass(vec3 ink,vec3 light,vec2 at){
    vec3 lit=ink*light;
    if(embers.x<0.)return lit;
    vec2 p=(at-embers)/vec2(23.,26.);
    float hot=smoothstep(.154,.49,ink.r-ink.b)*smoothstep(.56,.928,ink.r);
    hot*=1.-smoothstep(.33,1.,dot(p,p));
    return mix(lit,ink*vec3(1.116,.917,.724),hot);
}
