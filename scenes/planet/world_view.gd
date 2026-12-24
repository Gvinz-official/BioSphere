class_name WorldView
extends Node3D
## The 3D world (GDD §7.1, §7.3): from a lone atom through a dust cloud and
## accretion to a planet with crust, atmosphere, oceans, life, territories
## painted in biome colours, animals, the lights of settlements and cities and
## orbital satellites. Visual state is derived from world flags and the list
## of opened territories only; this node holds no game logic. Input arrives from the gameplay screen via [method rotate_by],
## [method zoom_by] and [method hit_test].

const PLANET_SEED: int = 20_261_224
const PLANET_SUBDIVISIONS: int = 4
const ZOOM_MIN: float = 2.4
const ZOOM_MAX: float = 9.0
const PITCH_LIMIT: float = 1.35
const IDLE_SPIN: float = 0.06 ## rad/s when the player is not touching the world.
const TRANSITION_SEC: float = 1.6

var _flags: Dictionary = {}
var _effects: bool = true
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


func _ready() -> void:
	_build_environment()
	_pivot = Node3D.new()
	add_child(_pivot)
	_build_atom()
	_build_dust()
	_build_rocks()
	_build_planet()
	_build_life_layers()
	_update_camera()
	apply_flags({}, false)


# --- Public API ------------------------------------------------------------------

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
	_ocean_material.albedo_color = Color(0.1, 0.42, 0.5, 0.82) if _has("microbial_mats") else Color(0.1, 0.35, 0.65, 0.82)
	_atmosphere_material.set_shader_parameter("tint", Color(0.3, 0.62, 1.0) if _has("oxygen_sky") else Color(0.55, 0.5, 0.75))
	_atmosphere_material.set_shader_parameter("intensity", 1.1 if _has("oxygen_sky") else 0.8)
	_show(_birds, _has("fauna"), animate)
	_lights.visible = _has("settlements")
	_lights.multimesh.visible_instance_count = _lights.multimesh.instance_count if _has("cities") else 50
	_show(_orbit, _has("orbital"), animate)

	if animate and not added.is_empty():
		play_discovery_shot()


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
	var key := "%d|%s|%s" % [stage, decor != null and decor.vegetation, str(_territory_colors)]
	if key != _planet_key:
		_planet_key = key
		_planet.mesh = PlanetMesh.build_mesh(_shape, stage, decor)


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
	var radius := 1.15
	if not _has("dust_cloud"):
		radius = 1.4
	elif not _has("planet_formed"):
		radius = 1.6
	# Ray–sphere intersection at the origin.
	var b := origin.dot(dir)
	var c := origin.length_squared() - radius * radius
	return b * b - c >= 0.0 and -b > 0.0


## Briefly takes the camera closer, then returns control (GDD §13.2).
func play_discovery_shot() -> void:
	if not _effects:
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
	if _effects and _idle_time > 3.0:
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
	_atmosphere.mesh = PlanetMesh.build_sphere(3, 1.16)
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
	if _has("lightning") and _atmosphere.visible:
		_next_flash -= delta
		if _next_flash <= 0.0:
			_flash = 1.0
			_next_flash = randf_range(1.5, 5.0)
		_flash = maxf(_flash - delta * 4.0, 0.0)
		_atmosphere_material.set_shader_parameter("flash", _flash)
