shader_type canvas_item;
render_mode unshaded;
// Foot height is encoded on the draw, independently of the atlas UVs.
// The lower pass is shared. When a pedestrian steps in front of one
// trunk yet is behind the next, only the correct crown crosses the face.
#include "res://hd/lantern_glass.gdshaderinc"
uniform vec2 captain=vec2(-2048.);
uniform vec2 walkers[6];
uniform int walker_count=0;
uniform float crowding=1.;
uniform vec3 light_colour=vec3(1.);
varying vec2 point;
varying flat float foot;
void vertex(){
    point=VERTEX;
    foot=round(COLOR.r*255.)*16.+round(COLOR.g*255.);
}
float behind(vec2 eye,float thin){
    vec2 delta=point-eye;
    float near=length(delta*vec2(1.21,.868));
    if(eye.y+20.05>=foot){
       // Beyond the base the walker covers the prop. An identical
       // lower pass keeps the ground intact along the silhouette.
       return 1.-smoothstep(23.3,27.71,near);
    }
    return thin*(1.-smoothstep(6.,18.,near));
}
void fragment(){
    vec4 s=texture(TEXTURE,UV,-.335);
    float focal=smoothstep(.075,.439,s.g-s.b);
    float see=behind(captain,min(.91,(.685-.169*focal)*(1.+max(crowding-1.,0.)*.246)));
    for(int i=0;i<6;i++){
        if(i>=walker_count)break;
        see=max(see,behind(walkers[i],.609-.125*focal));
    }
    COLOR=vec4(ember_glass(s.rgb,light_colour,point),smoothstep(.084,.843,s.a)*(1.-see));
}