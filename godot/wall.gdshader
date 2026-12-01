shader_type spatial;
render_mode unshaded, cull_disabled;

// The print: 4 moments interlaced in 4 px strips (16 px period).
uniform sampler2D print_tex : source_color, filter_nearest, repeat_disable;
// How far the film has been pushed, in strips (1.0 = one moment).
uniform float pos = 0.0;
uniform float canvas_w = 1232.0;
uniform vec3 film_color : source_color = vec3(0.925, 0.922, 0.902);

void fragment() {
	float px = UV.x * canvas_w;
	// one slit of 4 px in every 16 px of film; pushing by 1 shifts the slit by 4 px
	float f = mod(px + pos * 4.0, 16.0);
	vec3 c = texture(print_tex, UV).rgb;
	ALBEDO = f < 4.0 ? c : film_color;
}
