shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Procedural snowy town street for the generated neighborhood corridor tiles.
// Each 16 m tile gets its road axis flags (use_v / use_h, from the real
// corridor neighbours) and its centre (`tile_center`), so generated street
// lines anywhere on the 13 x 13 grid show asphalt, lane markings, zebra
// crossings, curbs and snowy sidewalks. World-space coordinates keep noise,
// dashes, seams and crosswalks continuous across neighbouring tiles.
// WebGL-safe: no screen or depth textures.

uniform vec3 asphalt_dark : source_color = vec3(0.19, 0.23, 0.30);
uniform vec3 asphalt_light : source_color = vec3(0.29, 0.33, 0.40);
uniform vec3 sidewalk_color : source_color = vec3(0.80, 0.86, 0.92);
uniform vec3 curb_color : source_color = vec3(0.90, 0.93, 0.96);
uniform vec3 snow_color : source_color = vec3(0.97, 0.985, 1.0);
uniform vec3 lane_line_color : source_color = vec3(0.96, 0.80, 0.30);
uniform vec3 edge_line_color : source_color = vec3(0.88, 0.90, 0.92);
uniform vec3 crosswalk_color : source_color = vec3(0.93, 0.95, 0.97);
uniform float road_half_width = 5.6;
uniform vec2 tile_center = vec2(0.0);
uniform float use_v = 1.0;
uniform float use_h = 0.0;
uniform float roughness = 0.86;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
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

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 wp = world_pos.xz;
	vec2 rel = wp - tile_center;
	float ax = abs(rel.x);
	float az = abs(rel.y);
	bool has_v = use_v > 0.5;
	bool has_h = use_h > 0.5;
	bool on_v = has_v && ax < road_half_width;
	bool on_h = has_h && az < road_half_width;
	bool on_road = on_v || on_h;
	float n_big = value_noise(wp * 0.22);
	float n_small = value_noise(wp * 1.7);
	float speck = hash21(floor(wp * 7.0));
	vec3 col;
	if (world_normal.y < 0.5) {
		col = asphalt_dark;
	} else if (on_road) {
		// Asphalt base with wet patches and grit.
		col = mix(asphalt_dark, asphalt_light, n_big * 0.65 + n_small * 0.20);
		col += (speck - 0.5) * 0.03;
		// Road arms outside the central crossing square (straight tiles are
		// one full arm; crossing tiles have four short arms).
		float arm_v = (on_v && !on_h) ? 1.0 : 0.0;
		float arm_h = (on_h && !on_v) ? 1.0 : 0.0;
		// Darker wheel tracks along each arm.
		float tracks = 0.0;
		if (arm_v > 0.5) {
			tracks = (1.0 - smoothstep(0.0, 0.55, abs(ax - 1.9))) + (1.0 - smoothstep(0.0, 0.55, abs(ax - 2.9)));
		}
		if (arm_h > 0.5) {
			tracks += (1.0 - smoothstep(0.0, 0.55, abs(az - 1.9))) + (1.0 - smoothstep(0.0, 0.55, abs(az - 2.9)));
		}
		col *= 1.0 - 0.12 * min(tracks, 1.0);
		// Snow pushed up against the curb.
		float near_curb = 0.0;
		if (arm_v > 0.5) {
			near_curb = smoothstep(road_half_width - 1.4, road_half_width - 0.05, ax);
		}
		if (arm_h > 0.5) {
			near_curb = max(near_curb, smoothstep(road_half_width - 1.4, road_half_width - 0.05, az));
		}
		col = mix(col, snow_color, near_curb * smoothstep(0.30, 0.85, n_small));
		// Dashed yellow centre lines along each road arm.
		float dash_ns = step(0.42, fract(wp.y / 6.0));
		float dash_ew = step(0.42, fract(wp.x / 6.0));
		float center_ns = (arm_v > 0.5 && ax < 0.11) ? dash_ns : 0.0;
		float center_ew = (arm_h > 0.5 && az < 0.11) ? dash_ew : 0.0;
		float center = max(center_ns, center_ew);
		// White edge lines along the road sides, stopping at crossings.
		float edge = 0.0;
		if (arm_v > 0.5) {
			edge = max(edge, 1.0 - step(0.09, abs(ax - (road_half_width - 0.35))));
		}
		if (arm_h > 0.5) {
			edge = max(edge, 1.0 - step(0.09, abs(az - (road_half_width - 0.35))));
		}
		// Zebra crosswalks across every road arm of a crossing tile.
		float zebra = 0.0;
		if (has_v && has_h) {
			if (arm_v > 0.5 && az > 5.9 && az < 7.5 && ax < road_half_width) {
				zebra = step(0.5, fract(wp.x / 0.9 + 0.25));
			}
			if (arm_h > 0.5 && ax > 5.9 && ax < 7.5 && az < road_half_width) {
				zebra = max(zebra, step(0.5, fract(wp.y / 0.9 + 0.25)));
			}
		}
		float paint_wear = 0.72 + 0.28 * n_small;
		col = mix(col, lane_line_color, center * paint_wear * 0.92);
		col = mix(col, edge_line_color, edge * paint_wear * 0.80);
		col = mix(col, crosswalk_color, zebra * paint_wear * 0.88);
	} else {
		// Snow-covered sidewalk slabs with paving seams and a raised curb.
		// `lat` is the distance from the nearest road centreline (8 at a
		// corner of a crossing tile or on a tile with no road at all).
		float lat = 8.0;
		if (has_v && has_h) {
			lat = min(ax, az);
		} else if (has_v) {
			lat = ax;
		} else if (has_h) {
			lat = az;
		}
		vec3 walk = mix(sidewalk_color, snow_color, 0.35 + 0.45 * n_small);
		float seams = 1.0 - step(0.035, min(fract(wp.x / 2.5), fract(wp.y / 2.5)));
		walk *= 1.0 - 0.14 * seams;
		float curb = 1.0 - smoothstep(0.0, 0.24, abs(lat - road_half_width - 0.12));
		walk = mix(walk, curb_color, curb * 0.85);
		// Drifted snow along the outside of the tile.
		float drift = smoothstep(6.6, 8.0, lat) * smoothstep(0.25, 0.8, n_big);
		walk = mix(walk, snow_color, drift * 0.8);
		col = walk;
	}
	ALBEDO = col;
	ROUGHNESS = roughness;
	METALLIC = 0.0;
	SPECULAR = 0.25;
}
