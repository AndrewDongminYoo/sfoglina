shader_type spatial;
// The laid sheet overlaps itself in one mesh, so the translucent pass still
// writes depth and the layers hide each other. Writing ALPHA alone stops the
// sheet from casting shadows; the alpha depth prepass keeps them.
render_mode depth_draw_always, depth_prepass_alpha;

// Fresh pasta dough. The state texture comes from SheetVisual.build_state_image:
// R is moisture (1 fresh, 0 dry), G is 1 where a fold did not bond, B is 1 where
// brittle dough broke, A is kneading (0 as hand kneading left it, 1 fully kneaded).
// No source_color hint on the state: its values are data, not colors.
// COLOR.a is the opacity from SheetVisual: below 1 where a thin sheet is in the
// air, so the bench or the machine behind it shows through. COLOR.rgb is white, or the
// shade of dough that a finger pressed (FilledVisual).
uniform sampler2D state : filter_linear, repeat_disable;
uniform float white_pattern_moisture = 0.8;
// Egg dough yellow.
uniform vec3 dough_color : source_color = vec3(0.95, 0.85, 0.45);
uniform vec3 flour_color : source_color = vec3(0.97, 0.96, 0.9);
// Noise cells per meter. The flour film is a translucent haze in streaks along
// the rolling direction (Z), so it is finer across the sheet than along it.
uniform float grain_scale = 1400.0;
uniform float streak_across = 260.0;
uniform float streak_along = 45.0;
uniform float powder_scale = 2200.0;
// Flour film opacity at the threshold and when fully dry. It never hides the dough.
uniform float film_min = 0.25;
uniform float film_max = 0.65;
// Edge cracking. Below crack_moisture the outline frays and splits inward.
uniform float crack_moisture = 0.75;
// Sheet size in meters (X across, Z along), set by SheetMesh on each rebuild.
uniform vec2 sheet_size = vec2(0.08, 0.12);
// Moisture drop below crack_moisture at which cracking reaches full depth.
uniform float crack_range = 0.25;
// How far the deepest split reaches into the sheet, in meters.
uniform float crack_depth = 0.006;
// Notches per meter along the edge: a fine ragged fray with a few narrow splits.
uniform float split_frequency = 250.0;
uniform float fray_frequency = 1500.0;
// Noise cells per meter on the edge of a break.
uniform float break_frequency = 700.0;
// Dough that hand kneading did not finish: blotches of white flour and deeper egg
// yellow, specks of flour that did not mix in, and a lumpy surface. All fade out
// as kneading reaches 1.
uniform vec3 egg_color : source_color = vec3(0.95, 0.77, 0.36);
uniform float mottle_scale = 160.0;
uniform float speck_scale = 2600.0;
uniform float lump_scale = 380.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float total = 0.0;
	float amplitude = 0.5;
	for (int octave = 0; octave < 4; octave++) {
		total += amplitude * value_noise(p);
		p *= 2.03;
		amplitude *= 0.5;
	}
	return total;
}

void fragment() {
	vec4 cell_state = texture(state, UV);
	float moisture = cell_state.r;
	float laminated = cell_state.g;
	float broken = cell_state.b;
	// 1 as hand kneading left the dough, 0 once fully kneaded. The ladder without
	// folds ends near 0.05 on average, so the pattern is still faintly there.
	float unkneaded = clamp((1.0 - cell_state.a) * 1.4, 0.0, 1.0);

	// Distance to the nearest edge, and the position along that edge, in meters.
	vec2 from_edge = min(UV, 1.0 - UV) * sheet_size;
	float edge_distance = min(from_edge.x, from_edge.y);
	float along_edge = from_edge.x < from_edge.y ? UV.y * sheet_size.y : UV.x * sheet_size.x;
	// 0 above crack_moisture, 1 when fully dry. Edge cells dry first, so the cut
	// starts there and reaches further in as the sheet keeps drying.
	float cracking = clamp((crack_moisture - moisture) / crack_range, 0.0, 1.0);
	float split = pow(value_noise(vec2(along_edge * split_frequency, 0.5)), 6.0);
	float fray = value_noise(vec2(along_edge * fray_frequency, 3.5));
	float torn = cracking * crack_depth * (0.25 * fray + split);
	// A cracked edge has no clean wall left, and a wall piece under a torn top
	// would stand alone, so walls drop out wherever cracking has started.
	bool wall = UV2.x > 0.5;
	if (cracking > 0.0 && (wall || torn > edge_distance)) {
		discard;
	}
	// Noise follows the material, not the bent position, so grain and streaks stay
	// on the dough when the sheet is lifted. Rest-pose meters: X across, Y along.
	// A wall uses the position along its edge and its height.
	vec2 surface = wall
		? vec2(along_edge, UV2.y * 0.003)
		: (UV - 0.5) * sheet_size;

	// A break shows as a ragged crack through the broken cells. The filtered state
	// fades across a cell boundary; noise on the cut turns that fade into a torn line.
	if (broken > 0.0) {
		float tear = fbm(surface * break_frequency);
		if (broken > 0.55 + 0.5 * (tear - 0.5)) {
			discard;
		}
	}

	// 0 above the white-pattern threshold, 1 when fully dry.
	float dryness = clamp((white_pattern_moisture - moisture) / white_pattern_moisture, 0.0, 1.0);
	// Streaks start at the highest noise values and spread as the dough dries.
	// The wide smoothstep keeps their edges soft, like a dusting rather than a stain.
	float streak = fbm(vec2(surface.x * streak_across, surface.y * streak_along));
	// fbm stays roughly in 0.2..0.8, so starting at 0.65 shows the first streaks just
	// below the threshold, before folds stop bonding.
	float edge = 0.65 - dryness * 0.9;
	float coverage = smoothstep(edge - 0.1, edge + 0.3, streak) * step(0.001, dryness);
	float powder = fbm(surface * powder_scale);
	float film = coverage * mix(film_min, film_max, dryness) * (0.6 + 0.8 * powder);

	float grain = fbm(surface * grain_scale);
	vec3 dough = dough_color * (0.94 + 0.12 * grain);
	// Unfinished kneading: white and deep yellow blotches, then lumps that shade
	// the surface, then loose flour specks on top.
	float blotch = fbm(surface * mottle_scale);
	vec3 mottled = mix(egg_color, flour_color, smoothstep(0.38, 0.62, blotch));
	dough = mix(dough, mottled, unkneaded * 0.55);
	float lump = fbm(surface * lump_scale + vec2(17.0, 5.0));
	dough *= 1.0 - unkneaded * 0.22 * (lump - 0.5);
	float speck = step(1.0 - 0.06 * unkneaded, hash(floor(surface * speck_scale)));
	dough = mix(dough, flour_color, speck * unkneaded);
	vec3 color = mix(dough, flour_color, clamp(film, 0.0, 1.0));
	float roughness = mix(0.5 + 0.1 * grain, 0.95, max(film, dryness * 0.6));
	roughness = mix(roughness, 0.9, unkneaded * 0.6);

	// A laminated wall shows the seam between the two layers that did not bond.
	if (wall && laminated > 0.5) {
		float seam = 1.0 - smoothstep(0.0, 0.1, abs(UV2.y - 0.5));
		color *= 1.0 - 0.55 * seam;
	}

	ALBEDO = color * COLOR.rgb;
	ROUGHNESS = roughness;
	SPECULAR = 0.35;
	ALPHA = COLOR.a;
}
