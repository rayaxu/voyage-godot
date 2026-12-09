shader_type canvas_item;

// Subtle 16th-century aged parchment grain & warm sepia edge vignette
// Lightweight mobile-friendly shader for Samsung S23 Ultra & PC (Godot 4.x)
uniform float paper_grain : hint_range(0.0, 0.12) = 0.035;
uniform float edge_aging : hint_range(0.0, 0.35) = 0.12;
uniform float warm_tint : hint_range(0.0, 0.25) = 0.05;
uniform vec4 sepia_edge : source_color = vec4(0.42, 0.28, 0.14, 1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 base = texture(TEXTURE, UV) * COLOR;
	if (base.a <= 0.01) {
		discard;
	}

	// Quantized pixel-art paper fiber grain (stays crisp at 960x540 / 1158x540)
	vec2 grid_uv = floor(UV * vec2(128.0, 128.0));
	float n = hash21(grid_uv) - 0.5;
	float laid_line = sin(UV.y * 180.0) * 0.012;

	// Gentle tea-stained edge darkening around the parchment perimeter
	vec2 d = abs(UV - vec2(0.5)) * 2.0;
	float edge = smoothstep(0.65, 1.0, max(d.x, d.y));

	vec3 col = base.rgb;
	col += vec3(n * paper_grain + laid_line);
	col = mix(col, col * sepia_edge.rgb * 1.45, edge * edge_aging);
	col += vec3(0.04, 0.02, -0.02) * warm_tint;

	COLOR = vec4(clamp(col, 0.0, 1.0), base.a);
}
