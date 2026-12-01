shader_type spatial;
render_mode unshaded, cull_disabled;

// The print: 4 moments interlaced in 4 px strips (16 px period).
// No film is drawn. Only the moment the film would reveal is shown,
// rebuilt across the whole wall with smooth sideways interpolation.
uniform sampler2D print_tex : source_color, filter_nearest, repeat_disable;
uniform float pos = 0.0;          // how far the film has been pushed (1.0 = one moment)
uniform float canvas_w = 1232.0;

vec3 col_at(float i, float k, float y) {
	// i = column index counted in "moment columns" (4 per 16 px period)
	float period = floor(i / 4.0);
	float c = i - period * 4.0;
	float src = period * 16.0 + k * 4.0 + c + 0.5;
	return texture(print_tex, vec2(clamp(src, 0.5, canvas_w - 0.5) / canvas_w, y)).rgb;
}

void fragment() {
	float px = UV.x * canvas_w;
	float k = mod(floor(-pos), 4.0);
	float u = px / 4.0 - 0.5;        // continuous moment-column coordinate
	float i0 = floor(u);
	float f = u - i0;
	ALBEDO = mix(col_at(i0, k, UV.y), col_at(i0 + 1.0, k, UV.y), f);
}
