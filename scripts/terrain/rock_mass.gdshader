shader_type canvas_item;

uniform int formation = 0;
uniform bool masonry = false;
uniform bool distant = false;
varying vec2 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float rock_hash(vec2 point) {
	vec3 p = fract(vec3(point.xyx) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float bedding(float phase) {
	return 0.11 * sin(phase) + 0.055 * sin(phase * 2.0 + 0.7);
}

void fragment() {
	vec2 p = floor(world_position);
	vec3 luma_weights = vec3(0.2126, 0.7152, 0.0722);
	float base_luma = dot(COLOR.rgb, luma_weights);
	float relief;
	if (masonry) {
		float course = floor(p.y / 13.0);
		float height = mod(p.y, 13.0);
		float vertical = mod(p.x + mod(course, 2.0) * 14.0, 28.0);
		float joint = max(1.0 - step(1.0, height), 1.0 - step(1.0, vertical));
		float block = floor((p.x + mod(course, 2.0) * 14.0) / 28.0);
		relief = (rock_hash(vec2(block, course)) - 0.5) * 0.19 - 0.16 * joint;
		relief += 0.05 * (1.0 - joint) * (1.0 - height / 13.0);
	} else if (formation == 1) {
		// Bancs bas et irréguliers, ponctués de feuillets de schiste.
		float bend = sin(p.x / 58.0) * 4.0 + sin(p.x / 137.0) * 7.0;
		float bed = p.y + bend + p.x * 0.08;
		relief = bedding(bed * 0.18) - 0.07 * smoothstep(0.74, 0.99, sin(bed * 0.49));
	} else if (formation == 2) {
		// Faces verticales et fissures des orgues basaltiques.
		float column = p.x + p.y * 0.10 + 2.0 * sin(p.y / 33.0);
		relief = (rock_hash(vec2(floor(column / 17.0), 13.0)) - 0.5) * 0.23;
		relief += 0.10 * (1.0 - fract(column / 17.0));
		relief -= 0.11 * (1.0 - step(1.0, mod(column, 17.0)));
	} else {
		float slope = formation == 0 ? 0.43 : 0.22;
		float bed = p.y + p.x * slope + 6.0 * sin(p.x / 64.0);
		relief = bedding(bed * 0.16) + 0.045 * sin(bed * 0.065);
	}

	// Une inclusion éventuelle par bloc de 72 px. Les motifs s'éteignent avant ses bords.
	vec2 block = floor(p / 72.0);
	float sample_hash = rock_hash(block + vec2(11.0, 29.0));
	if (!distant && sample_hash < 0.42) {
		vec2 q = mod(p, 72.0) - 36.0;
		q -= floor(vec2(rock_hash(block + 9.0), rock_hash(block + 23.0)) * 24.0) - 12.0;
		float motif = 0.0;
		vec3 mineral = vec3(0.024, 0.022, 0.019);
		if (sample_hash < 0.11) {
			// Un filet minéral brisé, parallèle à la roche.
			motif = (1.0 - step(1.0, abs(q.y + q.x * 0.43 + floor(sin(q.x / 4.0) * 1.6))));
			motif *= 1.0 - smoothstep(6.0, 16.0, abs(q.x));
		} else if (sample_hash < 0.22) {
			// Conduite fossile, patinée, avec bagues courtes.
			float axis = abs(q.y - q.x * 0.28);
			motif = 0.55 * (1.0 - step(0.9, abs(axis - 2.0)));
			motif += 0.40 * (1.0 - step(3.7, axis)) * (1.0 - step(1.0, mod(q.x, 6.0)));
			motif *= 1.0 - smoothstep(5.0, 13.0, abs(q.x));
			mineral = vec3(0.019, 0.016, 0.012);
		} else if (sample_hash < 0.32) {
			// Racine ramifiée, brun grisé.
			float root = q.x - floor(2.5 * sin(q.y / 5.0));
			motif = 1.0 - step(1.0, abs(root));
			motif = max(motif, 0.65 * step(0.0, q.y) * (1.0 - step(0.9, abs(root - 0.55 * q.y))));
			motif *= 1.0 - smoothstep(3.0, 13.0, abs(q.y));
			mineral = vec3(-0.026, -0.032, -0.036);
		} else {
			// Trois petits éclats mauves, sans halo.
			float facet = abs(q.x + 0.4 * q.y) * 1.5 + abs(q.y);
			motif = (1.0 - step(5.0, facet)) * 0.8;
			motif = max(motif, 0.55 * (1.0 - step(3.0, abs(q.x - 4.0) * 1.6 + abs(q.y - 2.0))));
			motif = max(motif, 0.45 * (1.0 - step(3.0, abs(q.x + 4.0) * 1.6 + abs(q.y + 1.0))));
			mineral = vec3(0.029, 0.018, 0.033);
		}
		// Les inclusions perdent leur contraste dans les cases profondes déjà sombres.
		COLOR.rgb += motif * mineral * smoothstep(0.10, 0.30, base_luma);
	}
	vec3 shaded = max(vec3(0.0), COLOR.rgb * (1.0 + (distant ? 0.40 : 1.0) * clamp(relief, -0.23, 0.19)));
	// Les rehauts restent sous le liseré, sans écraser les valeurs claires déjà peintes.
	COLOR.rgb = shaded * min(1.0, max(base_luma, 0.39) / max(0.001, dot(shaded, luma_weights)));
}
