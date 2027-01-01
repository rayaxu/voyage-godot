shader_type canvas_item;
render_mode unshaded;
uniform sampler2D mask_map : filter_nearest, repeat_enable;
uniform sampler2D relief : filter_linear_mipmap, repeat_enable;
uniform sampler2D linen : filter_linear_mipmap,repeat_enable;
uniform vec4 projection=vec4(0.,0.,1.,1.);
uniform vec2 extent=vec2(512.,256.);
const vec2 DIM=vec2(2160.,1080.);
const vec3 UMBER=vec3(.285,.126,.047);
const vec3 CREAM=vec3(1.,.887,.607);

float land(vec2 coord,float level){
	return textureLod(relief,coord,level).r;
}
float etch(float d,float w){
	return 1.-smoothstep(w*.45,w,abs(d));
}
float linework(vec2 q){
	vec2 a=q-vec2(.137,.802);
	vec2 b=q-vec2(.843,.225);
	float t=atan(a.y,a.x),s=atan(b.y,b.x);
	float f=etch(sin(t*8.)*length(a),.008)+etch(sin(s*8.)*length(b),.007);
	return min(1.,f);
}
float rose(vec2 u) {
	// Thin copper wind rose on the blank part of the chart.
	float r=length(u);
	float d=etch(r-.77,.016)+etch(r-1.,.013)+etch(r-.915,.011);
	float t=atan(u.y,u.x);
	float tick=etch(sin(t*32.)*r,.085)*step(.79,r)*step(r,.90);
	vec2 tip=abs(u);
	float pillar=max(tip.x,tip.y);
	float width=min(tip.x,tip.y);
	float needle=step(width,.16*(1.-pillar/1.21))*step(pillar,1.21);
	vec2 diag=vec2(u.x+u.y,u.x-u.y)*.707107;
	float compass=step(min(abs(diag.x),abs(diag.y)),.105*(1.-r/.72))*step(r,.72);
	float shade=step(0.,sin(t*4.))*.5+.4;
	return min(1.,d+.73*tick+max(needle,compass)*shade+etch(r-.18,.028)+.7*step(r,.135));
}
void fragment(){
	vec2 uv=UV;
	vec2 c=projection.xy+projection.zw*uv;
	vec2 ij=uv*extent;
	vec2 margin=min(uv,1.-uv)*extent;
	float rim=min(margin.x,margin.y);
	float grains=texture(linen,ij/400.).x-.5;
	float glow=texture(linen,ij/2390.).z-.5;
	float weave=texture(linen,ij*vec2(1./314.,1./148.)).w-.5;
	float mottle=grains*.056+glow*.049+weave*.036;
	float ochre=1.-smoothstep(.0,14.,rim+glow*3.);
	vec3 paper=mix(vec3(.96,.811,.552),vec3(.728,.489,.247),.48*ochre+.145);
	vec2 a=uv*vec2(2.,1.);
	float ray=linework(a);
	vec3 blank=paper*(.98-ray*.075);
	blank=mix(blank,UMBER,.315*rose((a-vec2(1.727,.249))/.145));
	// Only the surveyed 4x4 blocks in the captain's own chart are inked.
	vec3 original=texture(mask_map,c).rgb;
	float known=step(.367,original.b);
	float ocean_seed=step(original.r,.5);
	float lod=clamp(log2(DIM.x*projection.z/extent.x),.22,2.7);
	vec4 f=textureLod(relief,c,lod);
	float dry=f.x;
	vec2 dx=vec2(1./extent.x*projection.z,0.);
	vec2 dy=vec2(0.,1./extent.y*projection.w);
	float broad=land(c,lod+1.52);
	float edging=max(abs(land(c-dx,lod)-land(c+dx,lod)),abs(land(c-dy,lod)-land(c+dy,lod)));
	float beach=clamp(broad*1.37,0.,1.);
	vec3 sea=mix(vec3(.118,.317,.359),vec3(.37,.65,.61),sqrt(beach)*.87+glow*.085);
	float crest=etch(fract((beach+.12)*4.)-.5,.101)*step(.036,beach);
	sea+=CREAM*(.049*crest);
	float hills=smoothstep(.17,.69,f.g);
	float desert=smoothstep(.18,.71,f.b);
	vec3 soil=mix(CREAM,vec3(.574,.565,.296),hills*.75);
	soil=mix(soil,vec3(.823,.494,.182),desert*.56);
	float hatch=step(fract((ij.x+ij.y*.56+glow*1.6)*.29),.15);
	soil-=UMBER*hills*hatch*.31;
	soil-=vec3(.12,.13,.069)*step(.48,f.a);
	vec3 ink=mix(sea,soil,smoothstep(.405,.60,dry));
	ink=mix(ink,UMBER,smoothstep(.345,.85,edging)*.77);
	ink+=vec3(.116,.096,.03)*etch(dry-.789,.161);
	// Keep canal cuts visible at full-world scale.
	ink=mix(ink,sea,step(.80,dry)*ocean_seed*.55);
	ink=ink*(1.-.054*ray);
	vec3 plate=mix(blank,ink,known)+vec3(mottle);
	float trim=etch(rim-1.15,.68)*.86+etch(rim-3.15,.42)*.49;
	COLOR=vec4(mix(plate,vec3(.237,.122,.058),trim),1.);
}
