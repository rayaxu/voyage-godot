shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Capture the artwork with a BackBufferCopy before each overlay sharing a viewport.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float scanline_count : hint_range(180.0, 540.0, 1.0) = 270.0;
uniform float scanline_strength : hint_range(0.0, 0.35, 0.01) = 0.17;
uniform vec4 scanline_tint : source_color = vec4(0.13, 0.07, 0.035, 1.0);

uniform float phosphor_radius : hint_range(0.0, 2.0, 0.05) = 0.85;
uniform float phosphor_mix : hint_range(0.0, 0.6, 0.01) = 0.36;
uniform float glow_strength : hint_range(0.0, 0.25, 0.01) = 0.11;
uniform vec4 glow_tint : source_color = vec4(1.0, 0.74, 0.48, 1.0);

uniform float grille_count : hint_range(160.0, 640.0, 1.0) = 320.0;
uniform float grille_strength : hint_range(0.0, 0.12, 0.005) = 0.025;
uniform float vignette_strength : hint_range(0.0, 0.2, 0.01) = 0.05;

const vec2 LOGICAL_SIZE = vec2(960.0, 540.0);
varying vec2 frame_position;

void vertex() {
	frame_position = VERTEX;
}

void fragment() {
	// Convert the logical radius to screen texels and keep each tap inside the frame.
	float radius = phosphor_radius / max(abs(dFdx(frame_position.x)), 0.0001);
	float frame_width = 1.0 / max(abs(dFdx(UV.x)), 0.000001);
	vec2 reach = max(vec2(UV.x, 1.0 - UV.x) * frame_width - 0.5, vec2(0.0));
	vec2 offset = min(vec2(radius), reach) * SCREEN_PIXEL_SIZE.x;
	vec4 center = texture(screen_texture, SCREEN_UV);
	vec3 left = texture(screen_texture, SCREEN_UV - vec2(offset.x, 0.0)).rgb;
	vec3 right = texture(screen_texture, SCREEN_UV + vec2(offset.y, 0.0)).rgb;
	vec3 neighbors = (left + right) * 0.5;
	vec3 color = mix(center.rgb, neighbors, phosphor_mix);
	float emission = dot(neighbors, vec3(0.299, 0.587, 0.114));
	color += glow_tint.rgb * (glow_strength * emission) * (1.0 - color);

	// Local canvas coordinates keep phase stable across window stretches.
	vec2 cycles = frame_position * vec2(grille_count, scanline_count) / LOGICAL_SIZE;
	vec2 footprint = fwidth(cycles);
	// Approximate pixel area averaging and fade out before half a cycle per pixel.
	vec2 response = max(1.0 - 1.645 * footprint * footprint, vec2(0.0));
	response *= 1.0 - smoothstep(vec2(0.32), vec2(0.50), footprint);
	float groove = 0.5 + 0.5 * cos(TAU * cycles.y) * response.y;
	color = mix(color, scanline_tint.rgb, scanline_strength * groove);

	vec3 triad = cos(TAU * (vec3(cycles.x) - vec3(0.0, 1.0 / 3.0, 2.0 / 3.0)));
	color *= 1.0 - 0.5 * grille_strength * (1.0 - triad * response.x);
	vec2 edges = smoothstep(vec2(0.45), vec2(1.0), abs(2.0 * UV - 1.0));
	color *= 1.0 - 0.5 * vignette_strength * (edges.x + edges.y);
	COLOR = vec4(color, center.a);
}
