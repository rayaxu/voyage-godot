shader_type canvas_item;
render_mode unshaded;

void fragment() {
	float scan = 0.5 + 0.5 * cos(FRAGCOORD.y * 2.094395);
	COLOR = vec4(0.01, 0.03, 0.04, 0.22 * scan);
}
