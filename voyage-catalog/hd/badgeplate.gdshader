shader_type canvas_item;
render_mode unshaded,blend_disabled;
uniform vec4 portion;
uniform bool lantern=false;
float band(float v, float low, float high){
	return smoothstep(low-.8,low+.9,v)*(1.-smoothstep(high-.95,high+.72,v));
}
vec3 red_foot(vec3 c, vec2 p){
	float x=p.x, y=p.y;
	float a=clamp((x-235.)/161.,0.,1.);
	float loft=303.7-17.7*a-2.2*sin(a*3.1416);
	float deck=344.1-8.4*a+3.07*sin(a*3.1416);
	float main=band(x,239.4-.209*(y-302.),400.-.234*(y-290.))*band(y,loft+1.,deck-1.);
	float u=clamp((x-86.)/152.,0.,1.);
	float left=band(x,89.6-.248*(y-316.),237.-.137*(y-304.))*band(y,322.-18.*u+2.*sin(u*3.14),344.8-23.3*u+1.95*sin(u*3.14));
	float v=clamp((x-398.)/169.,0.,1.);
	float last=322.-18.*v-1.6*sin(3.1416*v);
	float right=band(x,401.5-.28*(y-321.),569.4+.119*(y-302.))*band(y,last+2.,last+14.+8.*(1.-v));
	// Only woven cloth takes dye. Leave the wood, shrouds and deckhouse intact.
	float spar=band(x,153.1,165.9)+band(x,303.65,319.4)+band(x,441.,454.);
	float ratline=band(x,276.-.218*(y-300.),279.2-.218*(y-300.))+
		band(x,118.2-.265*(y-340.),120.6-.265*(y-340.))+
		band(x,422.-.19*(y-316.),424.4-.19*(y-316.));
	float cloth=smoothstep(.264,.471,c.g)*smoothstep(.092,.204,c.b)*smoothstep(.039,.172,c.r-c.b);
	float dye=max(main,max(left,right))*cloth*(1.-clamp(spar+ratline,0.,1.));
	float value=dot(c,vec3(.25,.64,.11));
	vec3 vermilion=vec3(value*1.08+.034,value*.19,value*.103)+vec3(.047,.148,.071)*smoothstep(.68,1.,value);
	return mix(c,vermilion,dye*.95);
}
vec3 firefly(vec3 c,vec2 p){
	// Bowed canvas. The halyard and the diagonal rope throw across it.
	vec2 a=p-vec2(265.55,196.5);
	float q=length(vec2((a.x+a.y*.124)/26.68,a.y/30.6));
	float shade=smoothstep(.44,.824,c.g);
	float mask=1.-smoothstep(.973,1.012,q);
	float pole=1.-smoothstep(274.6,276.,p.x);
	float cable=smoothstep(.74,2.14,abs(a.y-a.x*1.17-17.21));
	vec3 gold=vec3(1.,.686,.124)*(.51+shade*.51);
	gold=mix(vec3(.508,.23,.049)*(.72+.4*shade),gold,1.-smoothstep(.826,.858,q));
	gold+=vec3(.18,.135,.04)*(1.-smoothstep(.686,.74,q))*clamp(-a.y*.038,.0,1.);
	return mix(c,gold,mask*pole*cable*smoothstep(.18,.53,c.g));
}
void fragment(){
	vec4 cloth=texture(TEXTURE,UV);
	vec2 local=UV/TEXTURE_PIXEL_SIZE-portion.xy;
	vec3 result=lantern?firefly(cloth.rgb,local):red_foot(cloth.rgb,local);
	COLOR=vec4(result,cloth.a);
}
