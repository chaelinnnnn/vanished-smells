shader_type spatial;
render_mode unshaded, cull_disabled;

// The print: 4 moments interlaced in 4 px strips (16 px period).
uniform sampler2D print_tex : source_color, filter_nearest, repeat_disable;
// How far the film has been pushed, in strips (1.0 = one moment).
uniform float pos = 0.0;
uniform float canvas_w = 1232.0;

void fragment() {
	// Instead of drawing the film, show only the moment the film's slit would reveal,
	// stretched across the whole 16 px period, so the picture reads clearly.
	float px = UV.x * canvas_w;
	float k = mod(floor(-pos), 4.0);                 // which moment is showing
	float base = floor(px / 16.0) * 16.0;            // start of this period
	float col = floor(mod(px, 16.0) / 4.0);          // 0..3 inside the 4 px strip
	float src = base + k * 4.0 + col + 0.5;
	vec3 c = texture(print_tex, vec2(src / canvas_w, UV.y)).rgb;
	ALBEDO = c;
}
