shader_type canvas_item;
render_mode unshaded;
#include "res://hd/lantern_glass.gdshaderinc"
varying vec2 point;
varying vec3 pigment;
void vertex(){ point=VERTEX; pigment=COLOR.rgb; }
void fragment(){
   vec4 c=texture(TEXTURE,UV,-.335);
   COLOR=vec4(ember_glass(c.rgb,pigment,point),smoothstep(.084,.843,c.a));
}