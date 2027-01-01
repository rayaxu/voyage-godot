shader_type canvas_item;
render_mode unshaded;
// The stencil carries coverage in alpha, vegetation in red. Green and
// blue encode the local canopy coordinates, not the atlas location.
varying vec4 weight;
void vertex(){
    weight=COLOR;
}
void fragment(){
    float alpha=texture(TEXTURE,UV).a;
    float ink=smoothstep(.036,.76,alpha);
    if(weight.r>.95 && weight.g+weight.b>.0){
        vec2 p=weight.gb*2.-1.;
        float edge=dot(p,p);
        ink*=1.-smoothstep(.7,1.36,edge);
        ink*=1.-smoothstep(.715,1.,weight.b);
    }
    COLOR=vec4(weight.r,0.,0.,ink*weight.a);
}
