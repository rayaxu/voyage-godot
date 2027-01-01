shader_type canvas_item;
render_mode unshaded;
uniform float sill=0.;
uniform float sphere = 0.0;
uniform vec2 table=vec2(0.,0.);
uniform vec2 vessel=vec2(0.,0.);
varying vec2 at;
void vertex(){
	// Restore a little space for the shoulders at higher counters.
	// Only the drawing moves. The world contact and the sill stay fixed.
	VERTEX.y -= clamp(-sill-3.85,0.,4.5);
	at=VERTEX;
}
void fragment(){
	float edge=sill;
	if(sphere>0.) {
		float x=clamp(at.x/sphere,-1.,1.);
		edge+=sphere*(1.-sqrt(max(0.,1.-x*x)));
	}
	if(table.y>0.){
		float d=abs(at.x-table.x)/table.y;
		edge+=6.7*(1.-sqrt(max(0.,1.-d*d)));
		if(vessel.y>0.){
			// Preserve the narrow mouth of the jug. On the brass pot
			// the lid is higher and the handle is off to the right.
			float x=abs(at.x-vessel.x);
			if(vessel.y<2.)edge=min(edge,sill-vessel.y+smoothstep(.92,1.75,x)*4.);
			else edge=min(edge,sill-vessel.y+min(x*1.84,2.62)+smoothstep(1.72,2.2,x)*6.);
		}
	}
	COLOR.a*=1.-smoothstep(edge-.13,edge+.13,at.y);
}
