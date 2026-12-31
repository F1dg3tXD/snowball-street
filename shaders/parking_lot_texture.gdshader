shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Procedural snowy parking lot for the Snowball Mall forecourt (48 x 48 m
// room cell). Lot coordinates come from the mesh's room-local vertex
// positions (`lot_uv = VERTEX.xz / lot_size + 0.5`), not the BoxMesh atlas
// UVs: a central paved promenade from the gate to the mall doors, two driving
// aisles with dashed yellow centre lines, four rows of parking bays with white
// dividers, blue accessible bays, zebra crossings at both ends and a snowy
// sidewalk rim. WebGL-safe: no screen or depth textures.

uniform vec3 asphalt_dark : source_color = vec3(0.19, 0.23, 0.30);
uniform vec3 asphalt_light : source_color = vec3(0.29, 0.33, 0.40);
uniform vec3 sidewalk_color : source_color = vec3(0.80, 0.86, 0.92);
uniform vec3 snow_color : source_color = vec3(0.97, 0.985, 1.0);
uniform vec3 stall_line_color : source_color = vec3(0.94, 0.96, 0.98);
uniform vec3 lane_line_color : source_color = vec3(0.96, 0.80, 0.30);
uniform vec3 accessible_color : source_color = vec3(0.24, 0.48, 0.80);
uniform float lot_size = 48.0;
uniform float roughness = 0.88;

varying vec3 world_pos;
varying vec3 world_normal;
varying vec2 lot_uv;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43857.5453123);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Parking bay dividers (lines along U every 3.4 m of V) and the bay end line
// at the outer edge u0, only inside the bay band [u0, u1] and the bay span.
float bay_lines(vec2 p, float u0, float u1) {
	float in_u = step(u0, p.x) * step(p.x, u1);
	float vv = (p.y - 0.08) / 0.84;
	float in_v = step(0.0, vv) * step(vv, 1.0);
	float stalls = 12.0;
	float f = fract(vv * stalls);
	float divider = 1.0 - step(0.020, min(f, 1.0 - f));
	float end_line = 1.0 - step(0.0022, abs(p.x - u0));
	return max(divider, end_line) * in_u * in_v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lot_uv = VERTEX.xz / lot_size + 0.5;
}

void fragment() {
	vec2 p = lot_uv;
	float n_big = value_noise(world_pos.xz * 0.18);
	float n_small = value_noise(world_pos.xz * 1.5);
	float speck = hash21(floor(world_pos.xz * 6.0));
	vec3 col;
	if (world_normal.y < 0.5) {
		col = asphalt_dark;
	} else {
		// Asphalt base with oil stains, grit and wet patches.
		col = mix(asphalt_dark, asphalt_light, n_big * 0.60 + n_small * 0.20);
		col += (speck - 0.5) * 0.03;
		float stain = smoothstep(0.62, 0.90, value_noise(world_pos.xz * 0.7 + vec2(13.0, 7.0)));
		col *= 1.0 - 0.22 * stain;
		// Snowy perimeter rim (2 m sidewalk / plowed snow).
		float border = min(min(p.x, 1.0 - p.x), min(p.y, 1.0 - p.y));
		float rim = 1.0 - smoothstep(0.040, 0.046, border);
		vec3 rim_col = mix(sidewalk_color, snow_color, 0.45 + 0.40 * n_small);
		col = mix(col, rim_col, rim);
		// Two driving aisles between the bay rows.
		float aisle_l = step(0.146, p.x) * step(p.x, 0.266);
		float aisle_r = step(0.734, p.x) * step(p.x, 0.854);
		float aisle = max(aisle_l, aisle_r);
		float aisle_d = min(abs(p.x - 0.206), abs(p.x - 0.794));
		float tracks = (1.0 - smoothstep(0.0, 0.026, abs(aisle_d - 0.028))) + (1.0 - smoothstep(0.0, 0.026, abs(aisle_d - 0.062)));
		col *= 1.0 - 0.12 * min(tracks, 1.0) * aisle;
		// Yellow dashed centre line in each aisle.
		float dash = step(0.42, fract(p.y * 20.0));
		float centre = ((abs(p.x - 0.206) < 0.0022) || (abs(p.x - 0.794) < 0.0022)) ? dash : 0.0;
		col = mix(col, lane_line_color, centre * (0.72 + 0.28 * n_small) * 0.90);
		// Four parking bay rows: outer and inner rows on both sides.
		float bays = max(
			max(bay_lines(p, 0.042, 0.146), bay_lines(p, 0.266, 0.370)),
			max(bay_lines(p, 0.630, 0.734), bay_lines(p, 0.854, 0.958)));
		// Blue accessible bays: first bay of the outer-left row, last bay of
		// the outer-right row.
		float vv = (p.y - 0.08) / 0.84;
		float bay_index = floor(vv * 12.0);
		float accessible = 0.0;
		if (vv >= 0.0 && vv <= 1.0) {
			if (p.x >= 0.042 && p.x <= 0.146 && bay_index < 0.5) {
				accessible = 1.0;
			}
			if (p.x >= 0.854 && p.x <= 0.958 && bay_index > 10.5) {
				accessible = 1.0;
			}
		}
		col = mix(col, accessible_color, accessible * 0.55);
		col = mix(col, stall_line_color, bays * (0.74 + 0.26 * n_small) * 0.90);
		// Central snow-covered promenade from the gate to the mall doors.
		float promenade = step(0.370, p.x) * step(p.x, 0.630);
		if (promenade > 0.5) {
			vec3 walk = mix(sidewalk_color, snow_color, 0.40 + 0.45 * n_small);
			float seams = 1.0 - step(0.035, min(fract(p.x * 32.0), fract(p.y * 32.0)));
			walk *= 1.0 - 0.12 * seams;
			float drift = smoothstep(0.25, 0.85, n_big) * 0.55;
			walk = mix(walk, snow_color, drift);
			// Cleared strip down the middle where the snow is packed away.
			float cleared = 1.0 - smoothstep(0.045, 0.070, abs(p.x - 0.5));
			walk = mix(walk, sidewalk_color * 0.94, cleared * (0.55 + 0.25 * n_small));
			col = mix(col, walk, 1.0 - rim);
		}
		// Zebra crossings across both aisles at the gate end and the mall end.
		float zebra = 0.0;
		if (aisle > 0.5 && ((p.y > 0.045 && p.y < 0.085) || (p.y > 0.915 && p.y < 0.955))) {
			zebra = step(0.5, fract(p.x / 0.018 + 0.25));
		}
		col = mix(col, stall_line_color, zebra * (0.72 + 0.28 * n_small) * 0.88);
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.25;
}
