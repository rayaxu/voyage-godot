shader_type canvas_item;
render_mode unshaded;
uniform float fixed_time=-1.;
varying vec4 dye;
void vertex(){
    dye=COLOR;
    float t=fixed_time<0.?TIME:fixed_time;
    // The second (darker) draw stays on the water. Only the little boat
    // rises with the small swell; moorings stay attached to both ends.
    if (COLOR.a>.89){
        VERTEX.y+=1.05*sin(1.88*t+.009*VERTEX.x+.007*VERTEX.y)+.24*sin(2.85*t);
        VERTEX.x+=.543*sin(1.46*t+.007*VERTEX.x);
    }
}
void fragment(){
    vec4 c=texture(TEXTURE,UV,-.393);
    float alpha=smoothstep(.075,.886,c.a);
    COLOR=vec4(c.rgb*dye.rgb,alpha*dye.a);
}