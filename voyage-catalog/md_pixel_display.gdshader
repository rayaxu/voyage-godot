shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D screen_image : hint_screen_texture, filter_nearest, repeat_disable;
uniform bool scanlines = false;
uniform vec2 art_grid = vec2(0.0);

// Eight DAC steps from the supplied JP cartridge as rendered to RGB565.
// The original room tiles already lie on these levels. The 0..255 actor
// sheets are brought onto that same ramp without darkening the tiles twice.
vec3 md_rgb(vec3 raw) {
	// Sample the 8-bit framebuffer once. At a half-step (e.g. 17 or
	// 119), limited precision in the texture unit can otherwise round
	// down on some GPUs. Keep the midpoint rule identical to portraits.
	vec3 octet = floor(raw * 255.0 + 0.5);
	vec3 k = min(floor((octet + 17.0) / 34.0), vec3(7.0));
	vec3 level = k * 32.0 + step(vec3(4.0), k) * 8.0 + max(k - 1.0, vec3(0.0));
	level.g = k.g * 32.0 + floor(k.g * 0.5) * 4.0 + floor(k.g * 0.4);
	return level / 255.0;
}

// Parchment panels are laid out by the game, in screen coordinates.
// This includes portraits, lettering, menus and the curled page edge.
uniform int paper_count = 0;
uniform vec4 paper_bounds[12];

bool on_panel(vec2 uv) {
	for (int i = 0; i < paper_count; i++) {
		vec4 b = paper_bounds[i];
		if (all(greaterThanEqual(uv, b.xy)) && all(lessThan(uv, b.zw))) {
			return true;
		}
	}
	return false;
}

vec3 beam(vec3 color, float pitch, float y) {
	// A broad beam fills the spaces between bright lines. The cosine has
	// zero mean over an integral period. Modulate energy, not encoded RGB.
	float luma = dot(color * color, vec3(0.2126, 0.7152, 0.0722));
	float gap = 1.0 - smoothstep(0.09, 0.60, luma);
	// Even and odd blocks have the same centre of energy. At 2x the
	// centred cosine would sample just its two zero crossings.
	float center = pitch > 2.0 ? (pitch - 1.0) * 0.5 : 1.0;
	float phase = (mod(floor(y), pitch) - center) / pitch;
	float swing = (pitch >= 3.0 ? 0.088 : 0.032) * gap;
	return color * sqrt(1.0 + swing * cos(TAU * phase));
}

void fragment() {
	vec4 source = textureLod(screen_image, SCREEN_UV, 0.0);
	vec3 rgb = md_rgb(source.rgb);
	if (scanlines) {
		float h = round(1.0 / SCREEN_PIXEL_SIZE.y);
		float pitch = art_grid.x;
		if (pitch == 0.0) {
			pitch = max(h >= 512.0 ? 3.0 : 1.0, floor(h / 224.0 + 0.5));
		}
		if (pitch >= 2.0 && !on_panel(SCREEN_UV)) {
			rgb = beam(rgb, pitch, SCREEN_UV.y * h - art_grid.y);
		}
	}
	COLOR = vec4(rgb, source.a);
}
