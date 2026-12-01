shader_type spatial;
render_mode unshaded, cull_disabled;

// The film, blended into the paper colour at its edges so it melts into the wall.
// The small captions printed in the film (top line, name, Dreamt Air) are hidden.
uniform sampler2D film : source_color, filter_linear;
uniform vec3 paper : source_color = vec3(0.93);
uniform float feather_x = 0.12;
uniform float feather_y = 0.04;
uniform float name_w = 0.3;   // width of this film's name caption

float box(vec2 uv, vec2 lo, vec2 hi) {
	vec2 a = smoothstep(lo - 0.01, lo, uv) * (1.0 - smoothstep(hi, hi + 0.01, uv));
	return a.x * a.y;
}

void fragment() {
	vec3 c = texture(film, UV).rgb;
	float ex = smoothstep(0.0, feather_x, UV.x) * smoothstep(0.0, feather_x, 1.0 - UV.x);
	float ey = smoothstep(0.0, feather_y, UV.y) * smoothstep(0.0, feather_y, 1.0 - UV.y);
	float hide = max(box(UV, vec2(0.0, 0.0), vec2(0.62, 0.055)),
		max(box(UV, vec2(0.0, 0.922), vec2(name_w, 1.0)), box(UV, vec2(0.72, 0.94), vec2(1.0, 1.0))));
	ALBEDO = mix(paper, c, ex * ey * (1.0 - hide));
}
