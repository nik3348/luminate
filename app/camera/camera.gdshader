shader_type canvas_item;

// Godot's Android feed delivers separate, unrotated Y and CbCr planes.
uniform sampler2D y_tex : filter_linear, repeat_disable;
uniform sampler2D cbcr_tex : filter_linear, repeat_disable;
uniform float angle = 0.0; // Clockwise rotation that makes the image upright.
uniform bool mirror = true;
uniform bool shrink = false; // Averages the image, for a copy much smaller than it.

void fragment() {
	vec2 p = UV - 0.5;
	if (mirror) {
		p.x = -p.x;
	}
	float c = cos(angle);
	float s = sin(angle);
	vec2 uv = vec2(c * p.x + s * p.y, -s * p.x + c * p.y) + 0.5;
	// Full-range BT.601 (JFIF).
	float y = 0.0;
	vec2 cbcr = texture(cbcr_tex, uv).rg - 0.5;
	if (shrink) {
		// Four places in the pixel, each already a blend of up to four of the image's.
		vec2 across = dFdx(uv) * 0.25;
		vec2 down = dFdy(uv) * 0.25;
		y = (texture(y_tex, uv + across + down).r + texture(y_tex, uv + across - down).r
				+ texture(y_tex, uv - across + down).r + texture(y_tex, uv - across - down).r) / 4.0;
	} else {
		y = texture(y_tex, uv).r;
	}
	COLOR = vec4(
			y + 1.402 * cbcr.y,
			y - 0.344136 * cbcr.x - 0.714136 * cbcr.y,
			y + 1.772 * cbcr.x,
			1.0);
}
