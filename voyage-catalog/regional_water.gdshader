shader_type canvas_item;
render_mode unshaded;

// A regional plate contains painted ocean around the hull. Let the deck,
// rigging, sails, and foam sit directly on the repeating fleet sea.
void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	float blue = pixel.b - max(pixel.r, pixel.g);
	float water = smoothstep(0.035, 0.13,blue) * smoothstep(0.04,0.22,pixel.b-pixel.r);
	COLOR = vec4(floor(pixel.rgb*7.0+0.5)/7.0, pixel.a*(1.0-water));
}
