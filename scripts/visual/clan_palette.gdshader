shader_type canvas_item;

uniform sampler2D regions : filter_nearest, repeat_disable;
uniform vec4 skin : source_color;
uniform vec4 hair : source_color;
uniform vec4 cloth : source_color;
uniform vec4 accent : source_color;

void fragment() {
	vec3 region = texture(regions, UV).rgb;
	vec3 tint = vec3(1.0);
	if (region.r > 0.5) {
		tint = region.g > 0.5 ? accent.rgb : skin.rgb;
	} else if (region.g > 0.5) {
		tint = hair.rgb;
	} else if (region.b > 0.5) {
		tint = cloth.rgb;
	}
	COLOR.rgb *= tint;
}
