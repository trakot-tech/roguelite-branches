shader_type canvas_item;

uniform sampler2D voie_mask : filter_nearest, repeat_disable;
uniform vec4 voie_color : source_color;
uniform int stage;
uniform float intensity;

varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	// R : liserés, V : lame et yeux, B : runes et éclats. Les zones se cumulent.
	vec3 levels = texture(voie_mask, UV).rgb;
	float ink = max(levels.r, stage >= 2 ? levels.g : 0.0);
	ink = max(ink, stage >= 3 ? levels.b : 0.0) * intensity;
	// Composition alpha droite, y compris pour les éclats hors de la silhouette.
	float alpha = ink + base.a * (1.0 - ink);
	vec3 rgb = (voie_color.rgb * ink + base.rgb * base.a * (1.0 - ink)) / max(alpha, 0.0001);
	COLOR = vec4(rgb, alpha) * sprite_tint;
}
