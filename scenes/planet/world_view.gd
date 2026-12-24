class_name WorldView
extends Node3D
## The 3D world (GDD §7.1, §7.3): from a lone atom through a dust cloud and
## accretion to a planet with crust, atmosphere, oceans, life, territories
## painted in biome colours, animals, the lights of settlements and cities,
## orbital satellites, launches, a station, the Moon, colony worlds, a star
## wrapped in a Dyson swarm and the spiral of the galaxy. Each
## authored planet has its own colours (GDD §7.4). Visual state is derived
## from world flags, the planet's visual record, the opened territories and
## the colonies only; this node holds no game logic. Input arrives from the gameplay screen via [method rotate_by],
## [method zoom_by] and [method hit_test].

const PLANET_SEED: int = 20_261_224
const PLANET_SUBDIVISIONS: int = 4
const ZOOM_MIN: float = 2.4
const ZOOM_MAX: float = 9.0
const PITCH_LIMIT: float = 1.35
const IDLE_SPIN: float = 0.06 ## rad/s when the player is not touching the world.
const TAP_SQUASH: float = 0.86
const TAP_SQUASH_SEC: float = 0.06
const TAP_SPRING_SEC: float = 0.5
const RIPPLE_SEC: float = 0.7
const RIPPLE_POOL: int = 4
const TRANSITION_SEC: float = 1.6

var _flags: Dictionary = {}
var _effects: bool = true
## Camera spin, bounces and cinematic camera moves (off with "reduce motion").
var _motion: bool = true
var _yaw: float = 0.0
var _pitch: float = 0.15
var _distance: float = 4.2
var _target_distance: float = 4.2
var _idle_time: float = 10.0
var _time: float = 0.0
var _cinematic: Tween
var _shot_return_distance: float = 4.2

var _camera: Camera3D
var _pivot: Node3D
var _atom: Node3D
var _electrons: Array[Node3D] = []
var _satellites: Node3D
var _bonds: Node3D
var _dust: MultiMeshInstance3D
var _rocks: MultiMeshInstance3D
var _planet: MeshInstance3D
var _planet_material: ShaderMaterial
var _ocean: MeshInstance3D
var _atmosphere: MeshInstance3D
var _atmosphere_material: ShaderMaterial
var _life: MultiMeshInstance3D
var _life_material: ShaderMaterial
var _shape: PlanetMesh.Shape
var _planet_key: String = ""
var _territory_colors: Array[Color] = []
var _ocean_material: StandardMaterial3D
var _birds: Node3D
var _lights: MultiMeshInstance3D
var _orbit: Node3D
var _flash: float = 0.0
var _next_flash: float = 3.0
var _ocean_color: Color = Color(0.1, 0.35, 0.65)
var _land_color: Color = Color(0, 0, 0, 0)
var _sky_color: Color = Color(0.3, 0.62, 1.0)
var _sea_scale: float = 1.0
var _rocket: MeshInstance3D
var _rocket_dir: Vector3 = Vector3.UP
var _rocket_t: float = 1.0
var _next_launch: float = 2.0
var _station: Node3D
var _moon: Node3D
var _colonies: Node3D
var _sun: Node3D
var _ring_world: MeshInstance3D
var _stellar_jet: MeshInstance3D
var _swarm: MultiMeshInstance3D
var _galaxy: MultiMeshInstance3D
var _cluster: MultiMeshInstance3D
var _universes: Node3D
var _colony_colors: Array[Color] = []
var _bounce: Tween
var _ripples: Array[MeshInstance3D] = []
var _next_ripple: int = 0
var _environment: Environment
var _stars: MultiMeshInstance3D
var _detail: float = 1.0


func _ready() -> void:
	_build_environment()
	_pivot = Node3D.new()
	add_child(_pivot)
	_build_atom()
	_build_dust()
	_build_rocks()
	_build_planet()
	_build_life_layers()
	_build_ripples()
	_update_camera()
	apply_flags({}, false)
	QualityManager.profile_changed.connect(_on_profile_changed)
	_on_profile_changed(QualityManager.level)


## Glow and the number of small details follow the quality profile; anything
## that tells the player about progress (life, lights, colonies) is kept.
func _on_profile_changed(level: String) -> void:
	var p := QualityProfile.params(level)
	_environment.glow_enabled = bool(p["glow"])
	_detail = float(p["detail"])
	for layer: MultiMeshInstance3D in [_stars, _dust, _rocks, _swarm, _galaxy, _cluster]:
		var mm := layer.multimesh
		mm.visible_instance_count = ceili(mm.instance_count * _detail)


# --- Public API ------------------------------------------------------------------

func set_motion_enabled(enabled: bool) -> void:
	_motion = enabled
	if not enabled and _bounce and _bounce.is_valid():
		_bounce.kill()
		_pivot.scale = Vector3.ONE


func set_effects_enabled(enabled: bool) -> void:
	_effects = enabled
	_planet_material.set_shader_parameter("animate", enabled)
	_life_material.set_shader_parameter("animate", enabled)


## Shows the world state for [param flags] (flag -> true). With [param animate],
## newly added stages fade/grow in.
func apply_flags(flags: Dictionary, animate: bool) -> void:
	var added: Array[String] = []
	for f: String in flags:
		if not _flags.has(f):
			added.append(f)
	_flags = flags.duplicate()

	var has_planet := _has("planet_formed")
	var stage_matter := not _has("dust_cloud")
	_show(_atom, stage_matter, animate)
	_satellites.visible = _has("atoms")
	_bonds.visible = _has("molecules")
	_show(_dust, _has("dust_cloud") and not has_planet, animate)
	# Debris is swept up once the crust has formed.
	_show(_rocks, _has("accretion") and not _has("crust"), animate)

	if has_planet or _has("accretion"):
		_rebuild_planet_mesh()
		_planet.visible = true
		var target_scale := 1.0 if has_planet else 0.35
		_tween_scale(_planet, target_scale, animate and added.size() > 0)
	else:
		_planet.visible = false
	if _has("accretion") and has_planet:
		# Most debris has been swept up once the planet exists.
		_tween_scale(_rocks, 0.6, animate)

	_show(_atmosphere, _has("atmosphere"), animate)
	_show(_ocean, _has("oceans"), animate)
	_show(_life, _has("life_signs"), animate)
	_apply_planet_colors()
	_atmosphere_material.set_shader_parameter("intensity", 1.1 if _has("oxygen_sky") else 0.8)
	_show(_birds, _has("fauna"), animate)
	_lights.visible = _has("settlements")
	_lights.multimesh.visible_instance_count = _lights.multimesh.instance_count if _has("cities") else 50
	_show(_orbit, _has("orbital"), animate)
	_rocket.visible = false
	_show(_station, _has("space_station"), animate)
	_show(_moon, _has("moon_base"), animate)
	_show(_sun, _has("dyson_swarm"), animate)
	_show(_galaxy, _has("galaxy"), animate)
	_show(_ring_world, _has("ring_world"), animate)
	_show(_stellar_jet, _has("stellar_engine"), animate)
	_show(_cluster, _has("galaxy_cluster"), animate)
	_show(_universes, _has("pocket_universes"), animate)

	if animate and not added.is_empty():
		play_discovery_shot()


## Applies a planet's visual record (planets.json → visual): ocean, land and
## sky colours and the sea level.
func set_planet(visual: Dictionary) -> void:
	_ocean_color = _color_of(visual.get("ocean_color"), Color(0.1, 0.35, 0.65))
	_land_color = _color_of(visual.get("land_color"), Color(0, 0, 0, 0))
	_sky_color = _color_of(visual.get("atmosphere_color"), Color(0.3, 0.62, 1.0))
	_sea_scale = 1.0 + clampf(float(visual.get("sea_level", 0.0)), -1.0, 1.0) * 0.035
	_ocean.scale = Vector3.ONE * _sea_scale
	_planet_key = ""
	if _planet.visible:
		_rebuild_planet_mesh()
	_apply_planet_colors()


## Shows one small world per colony, coloured by its specialization.
func set_colonies(colors: Array[Color], animate: bool) -> void:
	if colors == _colony_colors:
		return
	var grew := colors.size() > _colony_colors.size()
	_colony_colors = colors.duplicate()
	for c in _colonies.get_children():
		c.queue_free()
	for i in colors.size():
		var ring := Node3D.new()
		ring.basis = Basis(Vector3.FORWARD, deg_to_rad(-25.0 + i * 17.0)) * Basis(Vector3.UP, i * 1.9)
		ring.set_meta("speed", 0.05 + (i % 3) * 0.02)
		_colonies.add_child(ring)
		var world := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09 + (i % 2) * 0.025
		sphere.height = sphere.radius * 2.0
		sphere.radial_segments = 12
		sphere.rings = 6
		world.mesh = sphere
		world.material_override = _emissive(colors[i], 0.35)
		world.position = Vector3(2.15 + (i % 3) * 0.22, 0, 0)
		ring.add_child(world)
	if animate and grew and _effects:
		play_discovery_shot()


func _apply_planet_colors() -> void:
	var ocean := _ocean_color.lerp(Color(0.1, 0.5, 0.4), 0.35) if _has("microbial_mats") else _ocean_color
	_ocean_material.albedo_color = Color(ocean, 0.82)
	_atmosphere_material.set_shader_parameter("tint", _sky_color if _has("oxygen_sky") else Color(0.55, 0.5, 0.75))


static func _color_of(v: Variant, fallback: Color) -> Color:
	if typeof(v) == TYPE_ARRAY and (v as Array).size() == 3:
		return Color(float(v[0]), float(v[1]), float(v[2]))
	return fallback


## Paints opened territories (GDD §7.2): one colour per territory, in order.
func set_territories(colors: Array[Color], animate: bool) -> void:
	if colors == _territory_colors:
		return
	_territory_colors = colors.duplicate()
	if _planet.visible:
		_rebuild_planet_mesh()
		if animate and _effects:
			play_discovery_shot()


func _rebuild_planet_mesh() -> void:
	var stage := PlanetMesh.Stage.MOLTEN
	if _has("oceans"):
		stage = PlanetMesh.Stage.OCEANS
	elif _has("crust"):
		stage = PlanetMesh.Stage.CRUST
	var decor: PlanetMesh.Decor = null
	if stage == PlanetMesh.Stage.OCEANS and (_has("vegetation") or not _territory_colors.is_empty()):
		decor = PlanetMesh.Decor.new()
		decor.vegetation = _has("vegetation")
		decor.territory_colors = _territory_colors
	var key := "%d|%s|%s|%s" % [stage, decor != null and decor.vegetation, str(_territory_colors), _land_color]
	if key != _planet_key:
		_planet_key = key
		_planet.mesh = PlanetMesh.build_mesh(_shape, stage, decor, _land_color)


func rotate_by(screen_delta: Vector2) -> void:
	_yaw -= screen_delta.x * 0.008
	_pitch = clampf(_pitch - screen_delta.y * 0.008, -PITCH_LIMIT, PITCH_LIMIT)
	_idle_time = 0.0
	_update_camera()


func zoom_by(factor: float) -> void:
	_target_distance = clampf(_target_distance * factor, ZOOM_MIN, ZOOM_MAX)
	_idle_time = 0.0


## True if the screen point lies over the central body (atom, dust or planet).
func hit_test(screen_pos: Vector2) -> bool:
	if _camera == null:
		return false
	var origin := _camera.project_ray_origin(screen_pos)
	var dir := _camera.project_ray_normal(screen_pos)
	var radius := _body_radius()
	# Ray–sphere intersection at the origin.
	var b := origin.dot(dir)
	var c := origin.length_squared() - radius * radius
	return b * b - c >= 0.0 and -b > 0.0


## Radius of the tappable central body at the current stage.
func _body_radius() -> float:
	if not _has("dust_cloud"):
		return 1.4
	if not _has("planet_formed"):
		return 1.6
	return 1.15


## A tap on the central body: the world gives a quick springy bounce and a
## ring of light spreads from it. No bounce with reduced motion, nothing at
## all with effects off.
func play_tap_bounce() -> void:
	if not _effects:
		return
	if _motion:
		if _bounce and _bounce.is_valid():
			_bounce.kill()
		_bounce = create_tween()
		_bounce.tween_property(_pivot, "scale", Vector3.ONE * TAP_SQUASH, TAP_SQUASH_SEC) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_bounce.tween_property(_pivot, "scale", Vector3.ONE, TAP_SPRING_SEC) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	var ripple := _ripples[_next_ripple]
	_next_ripple = (_next_ripple + 1) % _ripples.size()
	var r := _body_radius()
	ripple.visible = true
	ripple.scale = Vector3.ONE * r * 1.6
	var mat: StandardMaterial3D = ripple.material_override
	mat.albedo_color.a = 1.0
	var tw := ripple.create_tween().set_parallel(true)
	tw.tween_property(ripple, "scale", Vector3.ONE * r * 4.6, RIPPLE_SEC).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# The ring stays bright while it spreads, then fades out.
	tw.tween_property(mat, "albedo_color:a", 0.0, RIPPLE_SEC).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ripple.hide)


## True while the tap bounce is playing.
func is_bouncing() -> bool:
	return _bounce != null and _bounce.is_running()


## Showcase framing for menus: the world shifted sideways on screen (camera
## h_offset), at [param distance], spinning slowly from the start.
func set_showcase(offset_x: float, distance: float) -> void:
	_camera.h_offset = offset_x
	_distance = distance
	_target_distance = distance
	_idle_time = 10.0
	_update_camera()


## Briefly takes the camera closer, then returns control (GDD §13.2).
func play_discovery_shot() -> void:
	if not _effects or not _motion:
		return
	# Shots in quick succession return to the distance the player chose.
	var start := _target_distance
	if _cinematic and _cinematic.is_valid():
		_cinematic.kill()
		start = _shot_return_distance
	_shot_return_distance = start
	_cinematic = create_tween()
	_cinematic.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cinematic.tween_property(self, "_target_distance", clampf(start * 0.75, ZOOM_MIN, ZOOM_MAX), TRANSITION_SEC * 0.5)
	_cinematic.parallel().tween_property(self, "_yaw", _yaw + 0.9, TRANSITION_SEC * 1.5)
	_cinematic.tween_property(self, "_target_distance", start, TRANSITION_SEC)


func _process(delta: float) -> void:
	_time += delta
	_idle_time += delta
	if _motion and _idle_time > 3.0:
		_yaw += IDLE_SPIN * delta
	_distance = lerpf(_distance, _target_distance, clampf(delta * 6.0, 0.0, 1.0))
	_update_camera()
	if _effects:
		_animate(delta)


# --- Construction ------------------------------------------------------------------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.012, 0.025)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.48)
	env.ambient_light_energy = 0.55
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.glow_bloom = 0.15
	_environment = env
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.25
	sun.rotation = Vector3(deg_to_rad(-25), deg_to_rad(-40), 0)
	add_child(sun)

	_camera = Camera3D.new()
	_camera.fov = 50.0
	_camera.current = true
	add_child(_camera)

	# Distant stars: one cheap multimesh of tiny unshaded quads.
	var stars := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	var star_mat := StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	star_mat.albedo_color = Color(0.85, 0.9, 1.0)
	quad.material = star_mat
	mm.mesh = quad
	mm.instance_count = 500
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in mm.instance_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var s := rng.randf_range(0.4, 1.3)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), dir * 60.0))
	stars.multimesh = mm
	add_child(stars)
	_stars = stars


func _build_atom() -> void:
	_atom = Node3D.new()
	_pivot.add_child(_atom)
	var nucleus := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	sphere.radial_segments = 12
	sphere.rings = 6
	nucleus.mesh = sphere
	nucleus.material_override = _emissive(Color(0.45, 1.0, 0.55), 0.5)
	_atom.add_child(nucleus)

	var orbit_mat := _emissive(Color(0.3, 0.7, 1.0), 0.5)
	for i in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = 1.08
		torus.outer_radius = 1.12
		torus.rings = 48
		torus.ring_segments = 4
		ring.mesh = torus
		ring.material_override = orbit_mat
		# Classic atom symbol: three tilted orbits spaced 60° apart around the view axis.
		ring.basis = Basis(Vector3.FORWARD, deg_to_rad(i * 60.0)) * Basis(Vector3.RIGHT, deg_to_rad(18.0))
		_atom.add_child(ring)
		var electron := MeshInstance3D.new()
		var e_mesh := SphereMesh.new()
		e_mesh.radius = 0.06
		e_mesh.height = 0.12
		e_mesh.radial_segments = 8
		e_mesh.rings = 4
		electron.mesh = e_mesh
		electron.material_override = _emissive(Color(0.7, 0.95, 1.0), 2.0)
		ring.add_child(electron)
		_electrons.append(electron)

	# "atoms": more nuclei join; "molecules": they bond in pairs.
	_satellites = Node3D.new()
	_bonds = Node3D.new()
	_atom.add_child(_satellites)
	_atom.add_child(_bonds)
	var sat_mat := _emissive(Color(0.95, 0.8, 0.4), 0.4)
	var bond_mat := _emissive(Color(0.8, 0.8, 0.9), 0.6)
	for i in 6:
		var angle := TAU * i / 6.0
		var pos := Vector3(cos(angle) * 1.7, sin(angle * 2.0) * 0.35, sin(angle) * 1.7)
		var sat := MeshInstance3D.new()
		var s_mesh := SphereMesh.new()
		s_mesh.radius = 0.11
		s_mesh.height = 0.22
		s_mesh.radial_segments = 8
		s_mesh.rings = 4
		sat.mesh = s_mesh
		sat.material_override = sat_mat
		sat.position = pos
		_satellites.add_child(sat)
		var partner := MeshInstance3D.new()
		partner.mesh = s_mesh
		partner.material_override = _emissive(Color(0.5, 0.7, 1.0), 0.4)
		var offset := Vector3(0.0, 0.32, 0.0)
		partner.position = pos + offset
		_bonds.add_child(partner)
		var bond := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.03
		cyl.bottom_radius = 0.03
		cyl.height = 0.3
		cyl.radial_segments = 6
		bond.mesh = cyl
		bond.material_override = bond_mat
		bond.position = pos + offset * 0.5
		_bonds.add_child(bond)


func _build_dust() -> void:
	_dust = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.03, 0.03)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	quad.material = mat
	mm.mesh = quad
	mm.instance_count = 900
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in mm.instance_count:
		var r := sqrt(rng.randf()) * 1.9 + 0.15
		var a := rng.randf() * TAU
		var y := rng.randfn(0.0, 0.1) * (2.1 - r)
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(cos(a) * r, y, sin(a) * r)))
		mm.set_instance_color(i, Color(0.75, 0.6, 0.45).lerp(Color(0.5, 0.7, 1.0), rng.randf() * 0.5))
	_dust.multimesh = mm
	_pivot.add_child(_dust)


func _build_rocks() -> void:
	_rocks = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var rock := PlanetMesh.build_sphere(0, 0.06)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.38, 0.34)
	mat.roughness = 1.0
	rock.surface_set_material(0, mat)
	mm.mesh = rock
	mm.instance_count = 160
	var rng := RandomNumberGenerator.new()
	rng.seed = 23
	for i in mm.instance_count:
		var r := rng.randf_range(1.45, 2.3)
		var a := rng.randf() * TAU
		var basis := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU)
		basis = basis.scaled(Vector3(rng.randf_range(0.6, 1.8), rng.randf_range(0.5, 1.2), rng.randf_range(0.6, 1.6)))
		mm.set_instance_transform(i, Transform3D(basis, Vector3(cos(a) * r, rng.randfn(0.0, 0.05), sin(a) * r)))
	_rocks.multimesh = mm
	_pivot.add_child(_rocks)


func _build_planet() -> void:
	_shape = PlanetMesh.build_shape(PLANET_SEED, PLANET_SUBDIVISIONS)
	_planet = MeshInstance3D.new()
	_planet_material = ShaderMaterial.new()
	_planet_material.shader = load("res://assets/shaders/planet.gdshader")
	_planet.material_override = _planet_material
	_pivot.add_child(_planet)

	_ocean = MeshInstance3D.new()
	_ocean.mesh = PlanetMesh.build_sphere(3, PlanetMesh.sea_radius())
	var ocean_mat := StandardMaterial3D.new()
	_ocean_material = ocean_mat
	ocean_mat.albedo_color = Color(0.1, 0.35, 0.65, 0.82)
	ocean_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ocean_mat.roughness = 0.55
	ocean_mat.metallic_specular = 0.35
	_ocean.material_override = ocean_mat
	_pivot.add_child(_ocean)

	_atmosphere = MeshInstance3D.new()
	# Smooth, unlike the low-poly surface: a faceted halo shows its edges.
	var shell := SphereMesh.new()
	shell.radius = 1.16
	shell.height = 2.32
	shell.radial_segments = 64
	shell.rings = 32
	_atmosphere.mesh = shell
	_atmosphere_material = ShaderMaterial.new()
	_atmosphere_material.shader = load("res://assets/shaders/atmosphere.gdshader")
	_atmosphere.material_override = _atmosphere_material
	_pivot.add_child(_atmosphere)

	_life = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var dot := SphereMesh.new()
	dot.radius = 0.022
	dot.height = 0.044
	dot.radial_segments = 6
	dot.rings = 3
	_life_material = ShaderMaterial.new()
	_life_material.shader = load("res://assets/shaders/life_glow.gdshader")
	dot.material = _life_material
	mm.mesh = dot
	var points := PlanetMesh.shallow_points(_shape, 140)
	mm.instance_count = points.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in points.size():
		var pos := points[i] * (PlanetMesh.sea_radius() + 0.004)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 1.5)), pos))
		mm.set_instance_custom_data(i, Color(rng.randf(), 0, 0, 0))
	_life.multimesh = mm
	_pivot.add_child(_life)


## Animals (flocks circling the planet), settlement and city lights, and
## orbital satellites (GDD §7.3).
func _build_life_layers() -> void:
	_birds = Node3D.new()
	_pivot.add_child(_birds)
	var bird_mat := _emissive(Color(0.95, 0.95, 0.85), 0.3)
	var bird_mesh := PrismMesh.new()
	bird_mesh.size = Vector3(0.05, 0.012, 0.03)
	for flock in 3:
		var ring := Node3D.new()
		ring.basis = Basis(Vector3(0.3 * flock - 0.3, 1.0, 0.2).normalized(), 0.0) \
			* Basis(Vector3.RIGHT, deg_to_rad(20.0 + flock * 35.0))
		ring.set_meta("speed", 0.18 + flock * 0.07)
		_birds.add_child(ring)
		for i in 7:
			var bird := MeshInstance3D.new()
			bird.mesh = bird_mesh
			bird.material_override = bird_mat
			var a := i * 0.09
			bird.position = Vector3(cos(a), (i % 2) * 0.012, sin(a)) * 1.13
			bird.basis = Basis.looking_at(Vector3(-sin(a), 0, cos(a)), bird.position.normalized())
			ring.add_child(bird)

	_lights = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var dot := SphereMesh.new()
	dot.radius = 0.012
	dot.height = 0.024
	dot.radial_segments = 6
	dot.rings = 3
	dot.material = _emissive(Color(1.0, 0.78, 0.4), 2.2)
	mm.mesh = dot
	var points := PlanetMesh.land_points(_shape, 220, 41)
	mm.instance_count = points.size()
	for i in points.size():
		mm.set_instance_transform(i, Transform3D(Basis(), points[i] * 1.003))
	_lights.multimesh = mm
	_lights.visible = false
	_pivot.add_child(_lights)

	_orbit = Node3D.new()
	_pivot.add_child(_orbit)
	var sat_mesh := BoxMesh.new()
	sat_mesh.size = Vector3(0.035, 0.02, 0.06)
	var sat_mat := _emissive(Color(0.85, 0.9, 1.0), 0.8)
	for i in 10:
		var ring := Node3D.new()
		ring.basis = Basis(Vector3.FORWARD, deg_to_rad(-50.0 + i * 11.0)) * Basis(Vector3.UP, i * 0.7)
		ring.set_meta("speed", 0.35 + (i % 3) * 0.12)
		_orbit.add_child(ring)
		var sat := MeshInstance3D.new()
		sat.mesh = sat_mesh
		sat.material_override = sat_mat
		sat.position = Vector3(1.45 + (i % 4) * 0.08, 0, 0)
		ring.add_child(sat)

	_rocket = MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.012
	capsule.height = 0.07
	_rocket.mesh = capsule
	var rocket_mat := _emissive(Color(1.0, 0.85, 0.6), 2.5)
	rocket_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rocket.material_override = rocket_mat
	_rocket.visible = false
	_pivot.add_child(_rocket)

	_station = Node3D.new()
	_station.set_meta("speed", 0.22)
	_station.basis = Basis(Vector3.FORWARD, deg_to_rad(28.0))
	_pivot.add_child(_station)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.045
	torus.outer_radius = 0.07
	torus.rings = 16
	torus.ring_segments = 6
	var station := MeshInstance3D.new()
	station.mesh = torus
	station.material_override = _emissive(Color(0.85, 0.9, 1.0), 0.9)
	station.position = Vector3(1.32, 0, 0)
	station.basis = Basis(Vector3.RIGHT, deg_to_rad(70.0))
	_station.add_child(station)
	_station.visible = false

	_moon = Node3D.new()
	_moon.set_meta("speed", 0.07)
	_moon.basis = Basis(Vector3.FORWARD, deg_to_rad(-12.0))
	_pivot.add_child(_moon)
	var moon := MeshInstance3D.new()
	var moon_mesh := SphereMesh.new()
	moon_mesh.radius = 0.16
	moon_mesh.height = 0.32
	moon_mesh.radial_segments = 16
	moon_mesh.rings = 8
	moon.mesh = moon_mesh
	var moon_mat := StandardMaterial3D.new()
	moon_mat.albedo_color = Color(0.62, 0.6, 0.58)
	moon_mat.roughness = 1.0
	moon.material_override = moon_mat
	moon.position = Vector3(1.9, 0.0, 0.0)
	_moon.add_child(moon)
	var base_light := MeshInstance3D.new()
	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.02
	dot_mesh.height = 0.04
	base_light.mesh = dot_mesh
	base_light.material_override = _emissive(Color(1.0, 0.8, 0.45), 3.0)
	base_light.position = Vector3(-0.16, 0.0, 0.0)
	moon.add_child(base_light)
	_moon.visible = false

	_colonies = Node3D.new()
	_pivot.add_child(_colonies)
	_build_galactic_layers()


# --- Helpers -----------------------------------------------------------------------

func _has(flag: String) -> bool:
	return _flags.has(flag)


func _show(node: Node3D, visible_now: bool, animate: bool) -> void:
	if visible_now == node.visible:
		return
	if not visible_now:
		node.visible = false
		return
	node.visible = true
	if animate and _effects:
		var target := node.scale
		node.scale = target * 0.6
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT) \
			.tween_property(node, "scale", target, TRANSITION_SEC)


func _tween_scale(node: Node3D, target: float, animate: bool) -> void:
	if animate and _effects:
		create_tween().set_trans(Tween.TRANS_SINE).tween_property(node, "scale", Vector3.ONE * target, TRANSITION_SEC)
	else:
		node.scale = Vector3.ONE * target


func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


func _update_camera() -> void:
	if _camera == null:
		return
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.position = dir * _distance
	_camera.look_at(Vector3.ZERO, Vector3.UP)


func _animate(delta: float) -> void:
	for i in _electrons.size():
		var t := _time * (1.4 + i * 0.4) + i * 2.1
		_electrons[i].position = Vector3(cos(t) * 1.1, 0.0, sin(t) * 1.1)
	_satellites.rotation.y += delta * 0.25
	_bonds.rotation.y += delta * 0.25
	_dust.rotation.y += delta * 0.12
	_rocks.rotation.y += delta * 0.08
	if _birds.visible:
		for ring: Node3D in _birds.get_children():
			ring.rotate_object_local(Vector3.UP, -delta * float(ring.get_meta("speed")))
	if _orbit.visible:
		for ring: Node3D in _orbit.get_children():
			ring.rotate_object_local(Vector3.UP, delta * float(ring.get_meta("speed")))
	if _station.visible:
		_station.rotate_object_local(Vector3.UP, delta * float(_station.get_meta("speed")))
	if _moon.visible:
		_moon.rotate_object_local(Vector3.UP, delta * float(_moon.get_meta("speed")))
	for ring: Node3D in _colonies.get_children():
		ring.rotate_object_local(Vector3.UP, delta * float(ring.get_meta("speed")))
	_animate_launch(delta)
	if _sun.visible:
		_swarm.rotate_object_local(Vector3.UP, delta * 0.15)
	if _galaxy.visible:
		_galaxy.rotate_object_local(Vector3.UP, delta * 0.004)
	if _universes.visible:
		for bubble: Node3D in _universes.get_children():
			var phase: float = bubble.get_meta("phase")
			var home: Vector3 = bubble.get_meta("home")
			bubble.position = home + Vector3(0.0, sin(_time * 0.35 + phase) * 0.35, 0.0)
	if _has("lightning") and _atmosphere.visible:
		_next_flash -= delta
		if _next_flash <= 0.0:
			_flash = 1.0
			_next_flash = randf_range(1.5, 5.0)
		_flash = maxf(_flash - delta * 4.0, 0.0)
		_atmosphere_material.set_shader_parameter("flash", _flash)


## A rocket leaves the surface every few seconds once launches have begun.
func _animate_launch(delta: float) -> void:
	if not _has("launches"):
		_rocket.visible = false
		return
	if _rocket_t >= 1.0:
		_next_launch -= delta
		_rocket.visible = false
		if _next_launch > 0.0:
			return
		_next_launch = randf_range(3.0, 7.0)
		_rocket_t = 0.0
		var points := PlanetMesh.land_points(_shape, 12, randi() % 1000)
		_rocket_dir = points[randi() % points.size()].normalized() if not points.is_empty() else Vector3.UP
	_rocket_t = minf(_rocket_t + delta * 0.45, 1.0)
	_rocket.visible = true
	var r := 1.0 + _rocket_t * _rocket_t * 0.9
	_rocket.position = _rocket_dir * r
	_rocket.basis = Basis(Quaternion(Vector3.UP, _rocket_dir))
	var mat := _rocket.material_override as StandardMaterial3D
	mat.albedo_color.a = 1.0 - _rocket_t


## A distant star inside a Dyson swarm, and the galaxy's spiral far behind.
func _build_galactic_layers() -> void:
	_sun = Node3D.new()
	_sun.position = Vector3(-5.5, 1.2, -6.0)
	add_child(_sun)
	var star := MeshInstance3D.new()
	var star_mesh := SphereMesh.new()
	star_mesh.radius = 0.5
	star_mesh.height = 1.0
	star.mesh = star_mesh
	star.material_override = _emissive(Color(1.0, 0.85, 0.55), 4.0)
	_sun.add_child(star)
	_swarm = MultiMeshInstance3D.new()
	var swarm_mm := MultiMesh.new()
	swarm_mm.transform_format = MultiMesh.TRANSFORM_3D
	var panel := BoxMesh.new()
	panel.size = Vector3(0.09, 0.005, 0.06)
	panel.material = _emissive(Color(0.9, 0.75, 0.45), 1.2)
	swarm_mm.mesh = panel
	swarm_mm.instance_count = 160
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in swarm_mm.instance_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
		var pos := dir * rng.randf_range(0.8, 1.05)
		swarm_mm.set_instance_transform(i, Transform3D(Basis(Quaternion(Vector3.UP, dir)), pos))
	_swarm.multimesh = swarm_mm
	_sun.add_child(_swarm)
	# Superstructures: a ring world around the star and a stellar engine's jet.
	_ring_world = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.45
	ring.outer_radius = 1.6
	ring.rings = 48
	ring.ring_segments = 6
	_ring_world.mesh = ring
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.55, 0.6, 0.5)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.4, 0.7, 0.45)
	ring_mat.emission_energy_multiplier = 0.6
	_ring_world.material_override = ring_mat
	_ring_world.rotation = Vector3(0.35, 0.0, 0.2)
	_ring_world.visible = false
	_sun.add_child(_ring_world)
	_stellar_jet = MeshInstance3D.new()
	var jet := CylinderMesh.new()
	jet.top_radius = 0.02
	jet.bottom_radius = 0.22
	jet.height = 3.2
	jet.radial_segments = 10
	_stellar_jet.mesh = jet
	_stellar_jet.material_override = _emissive(Color(0.55, 0.85, 1.0), 3.0)
	_stellar_jet.position = Vector3(0.0, 2.1, 0.0)
	_stellar_jet.visible = false
	_sun.add_child(_stellar_jet)
	_sun.visible = false

	_galaxy = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var dot := SphereMesh.new()
	dot.radius = 0.12
	dot.height = 0.24
	dot.radial_segments = 4
	dot.rings = 2
	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.vertex_color_use_as_albedo = true
	dot.material = dot_mat
	mm.mesh = dot
	mm.instance_count = 900
	for i in mm.instance_count:
		var arm := i % 2
		var t := rng.randf()
		var angle := t * 9.0 + arm * PI + rng.randf_range(-0.25, 0.25)
		var r := 2.0 + t * 24.0
		var p := Vector3(cos(angle) * r, rng.randf_range(-0.8, 0.8) * (1.0 - t), sin(angle) * r)
		mm.set_instance_transform(i, Transform3D(Basis(), p))
		mm.set_instance_color(i, Color(0.75, 0.65, 1.0).lerp(Color(1.0, 0.9, 0.75), 1.0 - t) * rng.randf_range(0.5, 1.0))
	_galaxy.multimesh = mm
	_galaxy.position = Vector3(10.0, -14.0, -46.0)
	_galaxy.rotation = Vector3(0.9, 0.0, 0.35)
	add_child(_galaxy)
	_galaxy.visible = false
	_build_cluster(rng, dot)
	_build_universes()


## Other galaxies of the cluster: small tilted spirals across the far sky.
## Instances are shuffled between them, so a lower detail thins them evenly.
func _build_cluster(rng: RandomNumberGenerator, dot: Mesh) -> void:
	const PLACES: Array[Vector3] = [
		Vector3(-34.0, 16.0, -50.0), Vector3(-14.0, 25.0, -56.0), Vector3(16.0, 22.0, -52.0),
		Vector3(38.0, 9.0, -50.0), Vector3(-40.0, -8.0, -52.0), Vector3(-20.0, -22.0, -50.0),
		Vector3(34.0, -20.0, -54.0), Vector3(2.0, 15.0, -60.0),
	]
	var bases: Array[Basis] = []
	var tints: Array[Color] = []
	for i in PLACES.size():
		bases.append(Basis.from_euler(Vector3(rng.randf_range(0.4, 1.3), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))))
		tints.append(Color.from_hsv(rng.randf_range(0.5, 0.95), 0.35, 1.0))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = dot
	mm.instance_count = 720
	for i in mm.instance_count:
		var g := i % PLACES.size()
		var t := rng.randf()
		var angle := t * 7.0 + (i / PLACES.size() % 2) * PI + rng.randf_range(-0.3, 0.3)
		var p := bases[g] * Vector3(cos(angle), rng.randf_range(-0.06, 0.06), sin(angle)) * (0.3 + t * 3.6)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.6, 1.1)), PLACES[g] + p))
		mm.set_instance_color(i, tints[g].lerp(Color(1.0, 0.95, 0.85), 1.0 - t) * rng.randf_range(0.5, 1.0))
	_cluster = MultiMeshInstance3D.new()
	_cluster.multimesh = mm
	_cluster.visible = false
	add_child(_cluster)


## Universes raised by the civilization: glowing bubbles drifting behind the
## planet.
func _build_universes() -> void:
	_universes = Node3D.new()
	_universes.visible = false
	add_child(_universes)
	var shader: Shader = load("res://assets/shaders/bubble.gdshader")
	var homes: Array[Vector3] = [
		Vector3(-9.5, 4.2, -14.0), Vector3(10.5, 5.0, -18.0), Vector3(-13.0, -4.5, -20.0),
		Vector3(8.0, -4.6, -13.0), Vector3(-2.5, 8.0, -22.0),
	]
	var radii: Array[float] = [1.5, 1.9, 2.1, 1.0, 1.3]
	for i in homes.size():
		var mat := ShaderMaterial.new()
		mat.shader = shader
		var hue := fposmod(0.88 + i * 0.17, 1.0)
		mat.set_shader_parameter("color", Color.from_hsv(hue, 0.55, 1.0))
		mat.set_shader_parameter("inner_color", Color.from_hsv(fposmod(hue + 0.45, 1.0), 0.5, 1.0))
		var ball := SphereMesh.new()
		ball.radius = radii[i]
		ball.height = radii[i] * 2.0
		var bubble := MeshInstance3D.new()
		bubble.mesh = ball
		bubble.material_override = mat
		bubble.position = homes[i]
		bubble.set_meta("home", homes[i])
		bubble.set_meta("phase", i * 1.7)
		_universes.add_child(bubble)


## A few billboard rings reused for tap ripples (drawn over the body).
func _build_ripples() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 0.72, 0.9, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0), Color(1, 1, 1, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	for i in RIPPLE_POOL:
		var ring := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		ring.mesh = quad
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = true
		mat.albedo_texture = tex
		mat.albedo_color = Color(0.75, 0.95, 1.0, 0.0)
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.visible = false
		add_child(ring)
		_ripples.append(ring)
