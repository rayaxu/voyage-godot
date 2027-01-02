shader_type canvas_item;
render_mode unshaded;
uniform sampler2D paint : filter_linear_mipmap, repeat_disable;
uniform vec4 stroke=vec4(0.,0.,1.,1.);
uniform vec4 source_bounds=vec4(0.,0.,1.,1.);
uniform vec2 inscribed=vec2(1.);
uniform int outfit=-1;
uniform bool last_log=false;
uniform bool level_emblem=false;
uniform vec2 extend_frame=vec2(0.);
uniform float story_grow=0.;
varying vec4 tint;
uniform vec3 dye;
uniform bool b_cobalt_coat=false;
// For cobalt watercolor shirts. Keep the assignment opt-in per illustration.
// Inspect the cool chroma, not the entire band: protect skin, white linen,
// brass buttons, and the blue turban far above the highest raised collar.
vec3 wash_shirt(vec3 c, float y) {
	float cobalt = min(c.b - c.r, 1.4 * (c.b - c.g));
	float coverage = smoothstep(0.012, 0.11, cobalt) * smoothstep(0.50, 0.55, y);
	float v = dot(c, vec3(0.12, 0.26, 0.62));
	float shadow = clamp((v - 0.07) / 0.51, 0.0, 1.0);
	float light = max(v - 0.46, 0.0) * 0.67;
	vec3 paint_color = dye * (0.08 + 0.89 * shadow) + vec3(0.015, 0.011, 0.026);
	return mix(c, mix(paint_color, vec3(1.0), light), coverage);
}
void vertex(){
	tint=COLOR;
	VERTEX.y += (VERTEX.y-extend_frame.x)*extend_frame.y;
	VERTEX += (VERTEX - vec2(28.,32.)) * story_grow;
}
void fragment(){
	// Region coordinates for the original atlas and the new painting are
	// independent. Hold logical extents, clipping and layout unchanged.
	vec2 q=(UV-source_bounds.xy)/source_bounds.zw;
	// A level counter is a 32x16 source: keep the original 16x7 LEVEL
	// lettering on the right, beside the newly painted 16x16 emblem.
	bool letters=level_emblem && q.x>=.5;
	if(level_emblem)q.x*=2.;
	q=(q-.5)*inscribed+.5;
	if(!letters && (q.x<0.||q.y<0.||q.x>1.||q.y>1.)){discard;}
	vec2 uv=stroke.xy+clamp(q,.0,1.)*stroke.zw;
	vec4 tex=texture(paint,uv);
	if(outfit>=0 && b_cobalt_coat){
		tex.rgb=wash_shirt(tex.rgb,q.y);
	}else if(outfit>=0){
		// Eight liveries as on the original changing shirt layer.
		vec3 c=tex.rgb;
		// Isolate the deep cobalt cloth, leaving the cool slate ground,
		// lapel braid, steel, eyes and the turban alone. Work in display RGB.
		float cobalt=min(c.b-c.r, (c.b-c.g)*1.65);
		float cloth=smoothstep(.08,.214,cobalt)*smoothstep(.00,.085,c.b-c.g-(c.g-c.r)*1.15);
		float lower=smoothstep(.693,.758,q.y);
		float ink=smoothstep(.142,.55,c.b);
		float shine=max(c.b-.637,0.);
		vec3 pigment=dye*mix(.145,.94,ink)+vec3(.024,.02,.043)+shine*.625;
		tex.rgb=mix(c,min(vec3(1.),pigment),cloth*lower);
	}
	if(last_log){
		// Keep the browns of the printed log. More tones keep the fine
		// strokes visible in the watercolour version of each captain.
		float grey=dot(tex.rgb,vec3(.299,.587,.114));
		float ink=floor(grey*27.+.5)/27.;
		// Tint the ink, leaving light paper visible beneath the wash.
		// Feather the edge of the shoulder line, not the subject's face.
		float rim=min(q.x,1.-q.x);
		float margin=smoothstep(0.,.078,rim)*smoothstep(0.,.026,q.y)*smoothstep(0.,.14,1.-q.y);
		float wash=1.-smoothstep(.71,.942,ink);
		tex.rgb=mix(vec3(.133,.055,.015),vec3(.925,.817,.57),ink);
		tex.a*=wash*margin;
	}
	if(letters){
		vec2 pos=UV+vec2(0.,3./16.);
		tex=(pos.y>=.5 && pos.y<15./16.)?texture(TEXTURE,pos):vec4(0.);
	}
	COLOR=tex*tint;
}
