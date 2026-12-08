shader_type canvas_item;
render_mode unshaded;

// Apply Scale2x twice. The second pass samples the virtual first-pass grid.
varying vec4 tint;
void vertex() {
	tint = COLOR;
}

vec2 sample_uv(vec2 p, vec2 step_uv) {
	vec2 uv = clamp((p + vec2(0.5)) * step_uv, step_uv * 0.5, vec2(1.0) - step_uv * 0.5);
	return uv;
}

vec4 scale2_pixel(sampler2D image, vec2 p, vec2 step_uv) {
	vec2 base = floor(p * 0.5);
	vec2 sign_xy = mod(p, vec2(2.0)) * 2.0 - vec2(1.0);
	vec2 dx = vec2(sign_xy.x, 0.0);
	vec2 dy = vec2(0.0, sign_xy.y);
	vec4 x = texture(image, sample_uv(base + dx, step_uv));
	vec4 y = texture(image, sample_uv(base + dy, step_uv));
	if (all(equal(x,y)) && any(notEqual(x,texture(image,sample_uv(base-dx,step_uv)))) && any(notEqual(y,texture(image,sample_uv(base-dy,step_uv))))) {
		return x;
	}
	return texture(image,sample_uv(base,step_uv));
}

void fragment() {
	vec2 quarter = floor(fract(UV) / TEXTURE_PIXEL_SIZE * 4.0);
	vec2 half_pixel = floor(quarter * 0.5);
	vec2 sign_xy = mod(quarter, vec2(2.0)) * 2.0 - vec2(1.0);
	vec2 dx = vec2(sign_xy.x, 0.0);
	vec2 dy = vec2(0.0, sign_xy.y);
	vec4 x = scale2_pixel(TEXTURE, half_pixel + dx, TEXTURE_PIXEL_SIZE);
	vec4 y = scale2_pixel(TEXTURE, half_pixel + dy, TEXTURE_PIXEL_SIZE);
	vec4 value = scale2_pixel(TEXTURE, half_pixel, TEXTURE_PIXEL_SIZE);
	if (all(equal(x,y)) && any(notEqual(x,scale2_pixel(TEXTURE,half_pixel-dx,TEXTURE_PIXEL_SIZE))) && any(notEqual(y,scale2_pixel(TEXTURE,half_pixel-dy,TEXTURE_PIXEL_SIZE)))) {
		value=x;
	}
	COLOR=value*tint;
}
