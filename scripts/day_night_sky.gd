class_name DayNightSky
extends Node3D
## Day / night sky for Snowball Street, copied from the GunSword custom sky
## shader (shaders/dynamic_pixel_sky.gdshader) and driven by a sun and moon
## DirectionalLight3D pair. The shader reads the first two directional lights
## as LIGHT0 (sun) and LIGHT1 (moon), so the two nodes are named "Sun" and
## "Moon" and the sun always comes first in tree order. One full day takes
## DAY_LENGTH_SECONDS; the sun rises at phase 0.0, peaks at 0.25, sets at 0.5
## and the night peaks at 0.75. The moon has its own orbit (lunar month of
## LUNAR_MONTH_DAYS days): lunar_phase 0 is new moon (the moon lines up with
## the sun, so the shader can draw a solar eclipse), 0.5 is full moon (the
## moon is opposite the sun and lights the night).
##
## DirectionalLight3D shines along its local -Z, while the sky shader's
## LIGHT0_DIRECTION / LIGHT1_DIRECTION point from the ground toward the light
## (local +Z). The lights are oriented with Basis.looking_at(-dir, UP) so the
## shader's sun is up at noon and down at midnight.
##
## `night_changed` fires whenever the world crosses between day and night so
## the neighborhood can switch the street lamps on (`night_factor() >= 0.5`).
## The environment, sun, moon and sky material are built in code, so the sky
## works on every map without an extra scene file.

signal night_changed(is_night: bool)

const SKY_SHADER_PATH := "res://shaders/dynamic_pixel_sky.gdshader"
const DAY_LENGTH_SECONDS := 240.0
const DEFAULT_START_PHASE := 0.16
const NIGHT_PHASE := 0.80
const DAY_PHASE := 0.20
const LUNAR_MONTH_DAYS := 2.0
const DEFAULT_LUNAR_PHASE := 0.5
const SUN_NODE_NAME := "Sun"
const MOON_NODE_NAME := "Moon"
const MOON_SIZE := 0.22

var day_length_seconds := DAY_LENGTH_SECONDS
var cycle_phase := DEFAULT_START_PHASE
## 0.0 = new moon (moon lines up with the sun: eclipse possible),
## 0.5 = full moon (moon opposite the sun, up at night).
var lunar_phase := DEFAULT_LUNAR_PHASE
var time_scale := 1.0
var auto_advance := true

var world_environment: WorldEnvironment
var environment: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_material: ShaderMaterial
var stars_texture: NoiseTexture2D
var sky_time := 0.0

var _cfg: Dictionary = {}
var _built := false
var _night := false
var _base_sun_energy := 1.25
var _base_ambient := 0.72
var _base_fog_density := 0.006
var _day_ambient := Color(0.78, 0.87, 1.0)
var _day_fog := Color(0.84, 0.93, 1.0)
var _night_ambient := Color(0.20, 0.25, 0.44)
var _night_fog := Color(0.10, 0.13, 0.26)
var _sun_dir := Vector3(0.0, 1.0, 0.0)
var _moon_dir := Vector3(0.0, -1.0, 0.0)


func _init() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## Build the environment, sky, sun and moon from a map config dictionary.
## Safe to call before or after adding the node to the tree.
func setup(cfg: Dictionary = {}) -> void:
	_cfg = cfg
	if not _built:
		_build()


func _ready() -> void:
	if not _built:
		_build()
	_apply()


func _build() -> void:
	if _built:
		return
	_built = true
	_base_sun_energy = GameMaps.float_of(_cfg, "sun_energy", 1.25)
	_base_ambient = GameMaps.float_of(_cfg, "ambient_energy", 0.72)
	_base_fog_density = GameMaps.float_of(_cfg, "fog_density", 0.006)
	_day_ambient = GameMaps.color_of(_cfg, "ambient", _day_ambient)
	_day_fog = GameMaps.color_of(_cfg, "fog", _day_fog)

	# --- Environment + shader sky -------------------------------------------
	world_environment = WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	sky_material = ShaderMaterial.new()
	sky_material.shader = load(SKY_SHADER_PATH) as Shader
	sky_material.set_shader_parameter("day_top_color", GameMaps.color_of(_cfg, "sky_top", Color("5aa9ff")))
	sky_material.set_shader_parameter("day_bottom_color", GameMaps.color_of(_cfg, "sky_horizon", Color("d7edff")))
	sky_material.set_shader_parameter("sunset_top_color", Color(1.0, 0.69, 0.37))
	sky_material.set_shader_parameter("sunset_bottom_color", Color(1.0, 0.56, 0.12))
	sky_material.set_shader_parameter("night_top_color", Color(0.02, 0.0, 0.04))
	sky_material.set_shader_parameter("night_bottom_color", Color(0.10, 0.0, 0.20))
	sky_material.set_shader_parameter("horizon_color", Color(0.75, 0.86, 0.97))
	sky_material.set_shader_parameter("horizon_blur", 0.05)
	sky_material.set_shader_parameter("sun_color", Color(1.55, 1.40, 1.05))
	sky_material.set_shader_parameter("sun_sunset_color", Color(1.6, 0.62, 0.12))
	sky_material.set_shader_parameter("sun_size", 0.30)
	sky_material.set_shader_parameter("sun_blur", 0.18)
	sky_material.set_shader_parameter("moon_color", Color(0.79, 0.91, 1.0))
	sky_material.set_shader_parameter("moon_size", MOON_SIZE)
	sky_material.set_shader_parameter("moon_blur", 0.04)
	sky_material.set_shader_parameter("clouds_edge_color", Color(0.8, 0.8, 0.98))
	sky_material.set_shader_parameter("clouds_top_color", Color(1.0, 1.0, 1.0))
	sky_material.set_shader_parameter("clouds_middle_color", Color(0.92, 0.92, 0.98))
	sky_material.set_shader_parameter("clouds_bottom_color", Color(0.83, 0.83, 0.94))
	sky_material.set_shader_parameter("clouds_speed", 2.0)
	sky_material.set_shader_parameter("clouds_direction", 0.2)
	sky_material.set_shader_parameter("clouds_scale", 1.0)
	sky_material.set_shader_parameter("clouds_cutoff", 0.32)
	sky_material.set_shader_parameter("clouds_fuzziness", 0.9)
	sky_material.set_shader_parameter("clouds_weight", 0.0)
	sky_material.set_shader_parameter("clouds_blur", 0.10)
	sky_material.set_shader_parameter("stars_speed", 1.0)
	sky_material.set_shader_parameter("overwritten_time", 0.0)

	# Star field noise, generated at runtime (same noise + ramp as GunSword).
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.955])
	ramp.colors = PackedColorArray([Color(0, 0, 0, 1), Color(1, 1, 1, 1)])
	var noise := FastNoiseLite.new()
	noise.frequency = 0.1038
	noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	stars_texture = NoiseTexture2D.new()
	stars_texture.width = 512
	stars_texture.height = 512
	stars_texture.noise = noise
	stars_texture.color_ramp = ramp
	stars_texture.seamless = true
	sky_material.set_shader_parameter("stars_texture", stars_texture)

	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = _day_ambient
	environment.ambient_light_energy = _base_ambient
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.fog_enabled = true
	environment.fog_light_color = _day_fog
	environment.fog_density = _base_fog_density
	environment.fog_sky_affect = 0.2
	environment.adjustment_enabled = true
	environment.adjustment_brightness = 1.03
	environment.adjustment_saturation = 1.1
	world_environment.environment = environment
	add_child(world_environment)

	# --- Sun (first DirectionalLight3D -> sky shader LIGHT0) ----------------
	# Named nodes: the sky shader reads LIGHT0 (sun) and LIGHT1 (moon) in tree
	# order, so the sun is created/placed before the moon.
	sun = _get_or_create_light(SUN_NODE_NAME)
	if sun.get_index() == 0:
		move_child(sun, 1)
	sun.light_color = GameMaps.color_of(_cfg, "sun_color", Color(1.0, 0.96, 0.88))
	sun.light_energy = _base_sun_energy
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 38.0 if OS.has_feature("mobile") else 55.0
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.3
	sun.light_angular_distance = 1.6

	# --- Moon (second DirectionalLight3D -> sky shader LIGHT1) --------------
	moon = _get_or_create_light(MOON_NODE_NAME)
	moon.light_color = Color(0.62, 0.74, 1.0)
	moon.light_energy = 0.0
	moon.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	moon.shadow_enabled = false
	# The sun must draw first (LIGHT0) and the moon second (LIGHT1).
	if moon.get_index() < sun.get_index():
		move_child(sun, moon.get_index())

	_apply()


## Find or create the named DirectionalLight3D child used for the sky shader.
func _get_or_create_light(node_name: String) -> DirectionalLight3D:
	var light := get_node_or_null(node_name) as DirectionalLight3D
	if light == null:
		light = DirectionalLight3D.new()
		light.name = node_name
		add_child(light)
	return light


func _process(delta: float) -> void:
	if not _built:
		return
	if auto_advance:
		cycle_phase = fposmod(cycle_phase + delta * time_scale / maxf(day_length_seconds, 1.0), 1.0)
		lunar_phase = fposmod(lunar_phase + delta * time_scale / lunar_month_seconds(), 1.0)
		sky_time += delta * 2.0 * time_scale
		sky_material.set_shader_parameter("overwritten_time", sky_time)
	_apply()


## Length of one lunar orbit in seconds (LUNAR_MONTH_DAYS day cycles).
func lunar_month_seconds() -> float:
	return maxf(day_length_seconds, 1.0) * LUNAR_MONTH_DAYS


## 0 = full day, 1 = full night (smooth around sunrise and sunset).
func night_factor() -> float:
	var sun_height := sin(cycle_phase * TAU)
	return clampf(1.0 - smoothstep(-0.12, 0.18, sun_height), 0.0, 1.0)


func is_night() -> bool:
	return night_factor() >= 0.5


## Jump the clock to a 0..1 cycle phase (0.0 dawn, 0.25 noon, 0.5 dusk, 0.75 midnight).
func set_phase(phase: float, stop_time: bool = false) -> void:
	cycle_phase = fposmod(phase, 1.0)
	if stop_time:
		auto_advance = false
	_apply()


## Jump the lunar orbit to a 0..1 phase: 0.0 new moon (eclipse alignment),
## 0.5 full moon (opposite the sun).
func set_lunar_phase(phase: float, stop_time: bool = false) -> void:
	lunar_phase = fposmod(phase, 1.0)
	if stop_time:
		auto_advance = false
	_apply()


## Test / script helper: force day or night at once.
func force_night(night: bool) -> void:
	set_phase(NIGHT_PHASE if night else DAY_PHASE, true)


## Unit vector from the ground toward the sun (what the shader calls
## LIGHT0_DIRECTION). Positive y = sun above the horizon.
func sun_direction() -> Vector3:
	return _sun_dir


## Unit vector from the ground toward the moon (shader LIGHT1_DIRECTION).
func moon_direction() -> Vector3:
	return _moon_dir


## 0..1 eclipse amount, matching the sky shader's alignment test. 1.0 means
## the moon disc sits exactly over the sun disc (solar eclipse).
func eclipse_strength() -> float:
	if not _built:
		return 0.0
	var moon_size := MOON_SIZE
	var size := moon_size + cos(_moon_dir.y * PI) * moon_size * 0.25
	if size <= 0.001:
		return 0.0
	var alignment := clampf(1.0 - _sun_dir.distance_to(_moon_dir) / size, 0.0, 1.0)
	return smoothstep(0.8, 1.0, alignment)


## True while a visible solar eclipse is lined up in the daytime sky.
func is_eclipse() -> bool:
	return _sun_dir.y > 0.0 and _moon_dir.y > 0.0 and eclipse_strength() > 0.5


func _apply() -> void:
	if not _built:
		return
	var angle := cycle_phase * TAU
	var sun_height := sin(angle)
	var sun_dir := Vector3(cos(angle) * 0.55, sun_height, 0.35).normalized()
	# The moon travels its own orbit: lunar_phase shifts it from the sun's
	# direction (0.0 = new moon, aligned with the sun; 0.5 = full moon).
	var moon_angle := angle + lunar_phase * TAU
	var moon_height := sin(moon_angle)
	var moon_dir := Vector3(cos(moon_angle) * 0.55, moon_height, 0.35).normalized()
	_sun_dir = sun_dir
	_moon_dir = moon_dir
	# DirectionalLight3D emits along local -Z. The sky shader wants the light
	# direction toward the light source (local +Z), so look at -dir.
	if sun != null:
		sun.basis = Basis.looking_at(-sun_dir, Vector3.UP)
	if moon != null:
		moon.basis = Basis.looking_at(-moon_dir, Vector3.UP)

	var night := night_factor()
	var day_light := clampf((sun_height + 0.18) / 0.55, 0.0, 1.0)
	if sun != null:
		sun.light_energy = _base_sun_energy * day_light
		# Below the horizon the sun still drives the sky shader (night colour,
		# stars, sunset), but it must not light the ground from below.
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY if sun.light_energy > 0.001 else DirectionalLight3D.SKY_MODE_SKY_ONLY
		sun.visible = true
	if moon != null:
		var moon_up := clampf((moon_dir.y + 0.06) / 0.28, 0.0, 1.0)
		moon.light_energy = 0.42 * night * moon_up
		# In daytime the moon is still in the sky (visible as a pale disc or
		# during an eclipse) but shines no light on the scene.
		moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY if moon.light_energy > 0.001 else DirectionalLight3D.SKY_MODE_SKY_ONLY
		moon.visible = true
	if environment != null:
		environment.ambient_light_color = _day_ambient.lerp(_night_ambient, night)
		environment.ambient_light_energy = lerpf(_base_ambient, 0.48, night)
		environment.fog_light_color = _day_fog.lerp(_night_fog, night)
		environment.fog_density = lerpf(_base_fog_density, _base_fog_density * 1.8, night)
	if sky_material != null:
		sky_material.set_shader_parameter("overwritten_time", sky_time)

	var now_night := night >= 0.5
	if now_night != _night:
		_night = now_night
		night_changed.emit(_night)
