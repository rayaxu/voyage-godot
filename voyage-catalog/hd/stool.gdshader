shader_type canvas_item;
render_mode unshaded;
// Orthographic overlap: the top ellipse and front edge of a low rounded stool
// sit in front of the customer's shoes as they lean in over the counter.
// The sprite node and the game's integer interaction tile do not move.
uniform vec2 local_seat;
uniform vec2 seat_size = vec2(5.7,4.05);
uniform bool bench = false;
varying vec2 at;
void vertex(){
	// Ease towards the bar as we reach a backless seat. Transform the
	// illustration only. The walk grid origin and conversation never move.
	float straddle = (1.-smoothstep(4.,10.,abs(local_seat.x))) * (1.-smoothstep(6.,10.,-local_seat.y));
	VERTEX.y -= clamp(-local_seat.y-1.,0.,4.8)*straddle;
	at=VERTEX;
}
void fragment(){
	vec2 q=(at-local_seat)/seat_size;
	float lid=bench ? max(abs(q.x),-q.y) : length(vec2(q.x,min(0.,q.y)));
	float back=1.-smoothstep(7.,10.,-local_seat.y);
	float mask=1.-smoothstep(.92,1.048,lid);
	COLOR.a *= 1.-back*mask;
}
