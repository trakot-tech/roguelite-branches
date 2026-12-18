shader_type canvas_item;

uniform sampler2D regions : filter_nearest, repeat_disable;
uniform vec4 skin : source_color;
uniform vec4 hair : source_color;
uniform vec4 cloth : source_color;
uniform vec4 accent : source_color;
// Liseré de contre-jour d'un pixel autour de la silhouette (alpha 0 : aucun). Sert à la Faucheuse, sombre la nuit.
uniform vec4 rim : source_color = vec4(0.0);
// Faux : planche sans masque de régions (Faucheuse de base), seul le liseré s'applique.
uniform bool has_regions = true;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec3 region = has_regions ? texture(regions, UV).rgb : vec3(0.0);
	vec3 tint = vec3(1.0);
	if (region.r > 0.5) {
		tint = region.g > 0.5 ? accent.rgb : skin.rgb;
	} else if (region.g > 0.5) {
		tint = hair.rgb;
	} else if (region.b > 0.5) {
		tint = cloth.rgb;
	}
	COLOR.rgb *= tint;
	if (rim.a > 0.0 && texture(TEXTURE, UV).a < 0.5) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		float n = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
				max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
		COLOR = vec4(rim.rgb, step(0.5, n) * rim.a * sprite_tint.a);
	}
}
