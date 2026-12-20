shader_type canvas_item;
render_mode unshaded;

// The dialogue keeps its real Texture2D (including the expression selected
// in an atlas). This material only changes how it is drawn in MD modes.
uniform sampler2D md_face : source_color, filter_nearest, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);
varying vec4 face_tint;
varying vec2 control_scale;
varying vec2 face_position;

void vertex() {
	face_tint = COLOR;
	mat4 xf = CANVAS_MATRIX * MODEL_MATRIX;
	control_scale = max(vec2(0.0001), vec2(length(xf[0].xy), length(xf[1].xy)));
	face_position = (UV - region.xy) / region.zw - 0.5;
}

void fragment() {
	vec2 local = face_position;
	vec2 dims = vec2(textureSize(md_face, 0));
	// Use the actual projected width. Rounding a fractional viewport
	// before measuring offsets adds (or loses) one column inside a face.
	vec2 span = 1.0 / max(fwidth(local), vec2(0.00001));
	// TextureRect lays out the image in whole control units.
	span = max(vec2(1.0), round(span / control_scale)) * control_scale;
	vec2 pitch = max(vec2(1.0), floor(span / dims + 0.5));
	vec2 offset = local * span + (dims * pitch) * 0.5;
	// Snap infinitesimal derivative noise at an exact texel boundary.
	vec2 dot_id = floor((offset + vec2(0.00025)) / pitch);
	vec2 sample_uv = (dot_id + vec2(0.5)) / dims;
	COLOR = textureLod(md_face, sample_uv, 0.0) * face_tint;
}
