shader_type canvas_item;

// Godot's Android feed delivers separate, unrotated Y and CbCr planes.
uniform sampler2D y_tex : filter_linear, repeat_disable;
uniform sampler2D cbcr_tex : filter_linear, repeat_disable;
uniform float angle = 0.0; // Clockwise rotation that makes the image upright.
uniform bool mirror = true;

void fragment() {
	vec2 p = UV - 0.5;
	if (mirror) {
		p.x = -p.x;
	}
	float c = cos(angle);
	float s = sin(angle);
	vec2 uv = vec2(c * p.x + s * p.y, -s * p.x + c * p.y) + 0.5;
	// Full-range BT.601 (JFIF).
	float y = texture(y_tex, uv).r;
	vec2 cbcr = texture(cbcr_tex, uv).rg - 0.5;
	COLOR = vec4(
			y + 1.402 * cbcr.y,
			y - 0.344136 * cbcr.x - 0.714136 * cbcr.y,
			y + 1.772 * cbcr.x,
			1.0);
}
