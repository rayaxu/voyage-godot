shader_type canvas_item;
render_mode unshaded;
uniform vec3 ink;
uniform float strength;
uniform sampler2D grain : filter_linear, repeat_enable;

// A continuous penumbra instead of a hard cutout. Dapple is tied to the
// paving, with no screen-space noise when the camera moves past a tree.
void fragment(){
    vec2 p=UV;
    vec4 mid=texture(TEXTURE,p);
    vec2 u=TEXTURE_PIXEL_SIZE;
    vec4 wide=texture(TEXTURE,p+u*vec2(-1.35,-.83))+texture(TEXTURE,p+u*vec2(.83,-1.35))
             +texture(TEXTURE,p+u*vec2(-.83,1.35))+texture(TEXTURE,p+u*vec2(1.35,.83));
    vec4 soft=mid*.628+wide*.093;
    float leaf=smoothstep(.01,.47,soft.r);
    vec2 q=p/u;
    vec2 wind=texture(grain,(q*vec2(.281,.374)+.5)/256.).rg;
    float shade=soft.a;
    if(leaf>.002){
        vec2 k=u*(1.2+1.07*wind.y);
        vec4 moss=texture(TEXTURE,p+k*vec2(-.96,-.39))+texture(TEXTURE,p+k*vec2(.39,-.96))
                 +texture(TEXTURE,p+k*vec2(-.39,.96))+texture(TEXTURE,p+k*vec2(.96,.39));
        shade=mix(shade,moss.a*.25,.182*leaf);
        float spots=smoothstep(.47,.86,wind.x*.67+wind.y*.33);
        shade*=1.-leaf*(.022+.279*spots);
    }
    // Penumbra for eaves in the harbour plane. This is four extra
    // footprint samples on contours only, not a screen-space blur.
    float edge=abs(soft.a-mid.a);
    if(leaf < .01 && edge > .004){
        vec2 a=u*2.62;
        vec4 rim=texture(TEXTURE,p+a*vec2(-.96,-.39))+texture(TEXTURE,p+a*vec2(.39,-.96))
               +texture(TEXTURE,p+a*vec2(-.39,.96))+texture(TEXTURE,p+a*vec2(.96,.39));
        shade=mix(wide.a*.25,mid.a,.422)*.695+rim.a*.25*.305;
    }
    float amount=smoothstep(.0,1.,shade)*.59+.27*shade;
    COLOR=vec4(ink+vec3(.009,.024,.014)*leaf,amount*strength);
}
