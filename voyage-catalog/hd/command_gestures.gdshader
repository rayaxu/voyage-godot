shader_type canvas_item;
render_mode unshaded;

// UVs arrive in deck_commands atlas space. All rig anchors below are local
// to the individual painted tile, independent of window size and atlas padding.
uniform vec4 region;
uniform vec2 timing;
uniform int command = -1;


const int ANCHOR = 3;
const int TALK = 4;
const int BOOK = 5;

const int CREW = 7;
const int OFFICER = 8;
const int CARGO = 9;

float band(float v,float low,float high,float feather) {
	return smoothstep(low-feather,low+feather,v)*(1.0-smoothstep(high-feather,high+feather,v));
}
float sq(float v) { return v*v; }
vec2 rotate_about(vec2 p,vec2 pivot,float angle) {
	float s=sin(angle), c=cos(angle);
	return pivot+mat2(vec2(c,s),vec2(-s,c))*(p-pivot);
}

// Two wave lengths travel outwards from a fastened end. Drop at the tip
// shortens the horizontal reach. The mast or the ring itself stays rigid.
vec2 cloth(float u,float phase,float scale) {
	float t=clamp(u,0.0,1.0);
	float a=phase-4.6*t;
	float wave=sin(a)+0.27*sin(2.0*a+1.1*t);
	return scale*t*vec2(0.28*sq(wave)+0.075*sin(a*2.0),wave);
}
vec2 ribbon(vec2 p,float t) {
	float u=clamp((p.x-0.625)/0.310,0.0,1.0);
	float a=TAU*t/1.6;
	// A common knot and a small phase offset between the two free ends.
	float lower=smoothstep(0.14+0.103*u,0.205+0.103*u,p.y);
	vec2 free=cloth(u,a+0.50*lower,0.030+0.002*lower);
	// Keep the bottom of the tails above the cloud bank and the stock.
	float edge=mix(0.195,0.353,u);
	free.y+=0.015*u;
	free.x+=0.012*u;
	return free*(1.0-smoothstep(edge,edge+0.016,p.y));
}

// A short action followed by a quiet hold. Always returns to the idle pose.
float gesture(float t) {
	return smoothstep(0.0,0.44,t)*(1.0-smoothstep(0.52,1.15,t));
}
vec2 hands(vec2 p,float t) {
	float a=(1.0-smoothstep(0.24,0.51,abs(p.x-0.50)))*band(p.y,0.401,0.862,0.096);
	float lift=0.021*gesture(t)+0.009*gesture(max(0.0,(t-0.51)*1.40));
	return rotate_about(p+vec2(0.0,a*lift),vec2(0.52,0.549),-a*lift*0.52);
}
vec2 page(vec2 p,float t) {
	float bend=gesture(t);
	float leaf=band(p.x,0.120,0.481,0.052)*(1.0-smoothstep(0.09,0.653,p.y));
	return mix(p,rotate_about(p,vec2(0.540,0.72),-0.055*bend),leaf);
}
vec2 call(vec2 p,float t) {
	// The near hand lifts the baton, separated from the face and collar.
	float arm=(1.0-smoothstep(0.291,0.443,p.x))*smoothstep(0.339,0.430,p.y);
	vec2 q=rotate_about(p,vec2(0.147,0.992),-0.042*arm*gesture(t));
	q.y+=0.029*arm*gesture(t);
	float scarf=band(p.y,0.304,0.61,0.065);
	q+=scarf*cloth((p.x-0.767)/0.183,TAU*t/1.6,0.012);
	return q;
}
vec3 curl(vec3 ink,vec2 p,float t) {
	// A curled paper corner with the underlying red binding and cast shadow.
	float amount=gesture(t);
	vec2 delta=vec2(0.957,0.891)-p;
	float h=delta.x+delta.y;
	float len=0.175*amount;
	float crease=h-len+0.011*sin(clamp(delta.x*17.0,0.0,PI));
	float page_mask=smoothstep(-0.005,0.006,min(delta.x,delta.y))*smoothstep(0.02,0.15,amount);
	float shade=1.0-smoothstep(0.0,0.041,abs(crease));
	vec3 paper=mix(vec3(0.78,0.51,0.235),vec3(1.0,0.924,0.707),smoothstep(-0.008,0.081,-crease));
	vec3 fold=mix(vec3(0.435,0.094,0.047),paper,smoothstep(-0.006,0.010,h-0.55*len));
	vec3 c=mix(ink*(1.0-0.25*shade),fold,1.0-smoothstep(-0.004,0.005,crease));
	return mix(ink,c,page_mask);
}
vec2 chest(vec2 p,float t) {
	// Settle the unfastened scroll against the handle. Straps remain intact.
	float scroll=band(p.x,0.585,0.948,0.041)*band(p.y,0.154,0.250,0.064);
	return mix(p,rotate_about(p,vec2(0.582,0.211),0.039*gesture(t)),scroll);
}
vec3 buckles(vec3 ink,vec2 p,float t) {
	float metal=band(p.x,0.418,0.523,0.019)*band(p.y,0.493,0.633,0.022)
		+band(p.x,0.653,0.764,0.013)*band(p.y,0.487,0.626,0.02);
	float light=exp(-sq((p.x+0.47*p.y-0.49-0.77*t)/0.058));
	return mix(ink,vec3(1.0,0.903,0.52),0.60*metal*light*smoothstep(0.19,0.61,ink.r));
}
void fragment(){
	vec2 p=(UV-region.xy)/region.zw;
	vec2 q=p;
	float t=timing.x;
	float fade=smoothstep(0.0,0.25,timing.y);
	float margin=min(min(p.x,p.y),min(1.0-p.x,1.0-p.y));
	float inner=smoothstep(0.028,0.052,margin);
	if (command==ANCHOR) q=p+ribbon(p,t);

	else if (command==TALK) q=hands(p,t);
	else if (command==BOOK) q=page(p,t);
	else if (command==CREW) q=call(p,t);
	else if (command==CARGO) q=chest(p,t);
	// Ease back to the original sampling position near the inner gold lip.
	float stop=min(min(q.x,q.y),min(1.0-q.x,1.0-q.y));
	vec2 at=mix(p,q,inner*fade*smoothstep(0.030,0.055,stop));
	// Beyond the fork of the pennant, sample bare sky inside the same tile.
	vec2 dx=dFdx(UV), dy=dFdy(UV);
	vec4 sample_ink=textureGrad(TEXTURE,region.xy+at*region.zw,dx,dy);
	if (command==ANCHOR && p.x>0.91 && p.y<0.36) {
		vec2 sky=vec2(0.20,0.06+p.y*0.475);
		float trim=smoothstep(0.934,0.958,p.x)*band(p.y,0.095,0.352,0.024);
		sample_ink=mix(sample_ink,textureGrad(TEXTURE,region.xy+sky*region.zw,dx,dy),trim*fade*inner);
	}
	vec3 c=sample_ink.rgb;
	if (command==OFFICER) c=curl(c,p,t);
	else if (command==CARGO) c=buckles(c,p,t);
	COLOR=vec4(mix(sample_ink.rgb,c,inner*fade),sample_ink.a);
}
