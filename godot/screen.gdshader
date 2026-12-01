shader_type spatial;
render_mode unshaded, cull_disabled;

// The film, blended into the paper colour at its edges so it melts into the wall
// and the whole view reads as one wide picture.
uniform sampler2D film : source_color, filter_linear;
uniform vec3 paper : source_color = vec3(0.93);
uniform float feather_x = 0.12;
uniform float feather_y = 0.04;

void fragment() {
	vec3 c = texture(film, UV).rgb;
	float ex = smoothstep(0.0, feather_x, UV.x) * smoothstep(0.0, feather_x, 1.0 - UV.x);
	float ey = smoothstep(0.0, feather_y, UV.y) * smoothstep(0.0, feather_y, 1.0 - UV.y);
	ALBEDO = mix(paper, c, ex * ey);
}
