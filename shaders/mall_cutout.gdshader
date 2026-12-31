shader_type spatial;
render_mode cull_back, depth_draw_opaque;

// Simple WebGL-safe cutout: drops fragments in a vertical cylinder above the
// player, so upper floors, ceilings, walls and the roof do not hide the kid
// from the top-down camera. No screen textures, stencil or depth reads.

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.88;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform vec3 player_world = vec3(0.0, 0.0, 0.0);
uniform float cut_radius = 10.0;
uniform float cut_height = 1.2;
uniform float cut_enabled = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (cut_enabled > 0.5) {
		vec2 delta = world_pos.xz - player_world.xz;
		if (dot(delta, delta) < cut_radius * cut_radius && world_pos.y > player_world.y + cut_height) {
			discard;
		}
	}
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	SPECULAR = 0.25;
	EMISSION = emission_color.rgb * emission_energy;
}
