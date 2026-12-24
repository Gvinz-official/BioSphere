class_name PlanetMesh
extends RefCounted
## Procedural low-poly planet geometry (GDD §7.1, §13.1).
##
## An icosphere displaced by seeded noise, built with flat (per-face) shading.
## Face colour depends on the planet's development stage; the alpha channel
## carries a lava mask that the planet shader turns into emission.
##
## Living worlds add [Decor]: a green tint for vegetation and territories,
## regions of land painted in their biome colour (GDD §7.2–7.3).

enum Stage { MOLTEN, CRUST, OCEANS }

const HEIGHT_SCALE: float = 0.09
const SEA_LEVEL: float = 0.0 ## In noise units [-1, 1].


## Number of land regions territories are drawn into.
const REGION_COUNT: int = 18


class Shape:
	var vertices: PackedVector3Array = PackedVector3Array() ## Unit directions.
	var heights: PackedFloat32Array = PackedFloat32Array() ## Noise value per vertex.
	var faces: PackedInt32Array = PackedInt32Array() ## Triangle vertex indices.
	var face_regions: PackedInt32Array = PackedInt32Array() ## Region per face (-1 = sea), lazily built.
	var region_centers: PackedVector3Array = PackedVector3Array()


## Optional life on the planet surface.
class Decor:
	var vegetation: bool = false
	## Colour of each opened territory, in opening order (territory i = region i).
	var territory_colors: Array[Color] = []


## Deterministic for a given seed and subdivision count.
static func build_shape(seed_value: int, subdivisions: int) -> Shape:
	var shape := Shape.new()
	_icosphere(subdivisions, shape)
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.9
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	shape.heights.resize(shape.vertices.size())
	for i in shape.vertices.size():
		var v := shape.vertices[i] * 1.6
		shape.heights[i] = clampf(noise.get_noise_3d(v.x, v.y, v.z) * 1.6, -1.0, 1.0)
	return shape


static func radius_at(height: float) -> float:
	return 1.0 + height * HEIGHT_SCALE


static func sea_radius() -> float:
	return radius_at(SEA_LEVEL)


## [param land_color] tints bare land and crust toward a planet's own colour
## (GDD §7.4); a transparent colour keeps the default look.
static func build_mesh(shape: Shape, stage: Stage, decor: Decor = null,
		land_color: Color = Color(0, 0, 0, 0)) -> ArrayMesh:
	if decor != null and shape.face_regions.is_empty():
		_build_regions(shape)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in range(0, shape.faces.size(), 3):
		var ia := shape.faces[f]
		var ib := shape.faces[f + 1]
		var ic := shape.faces[f + 2]
		var a := shape.vertices[ia] * radius_at(shape.heights[ia])
		var b := shape.vertices[ib] * radius_at(shape.heights[ib])
		var c := shape.vertices[ic] * radius_at(shape.heights[ic])
		var h := (shape.heights[ia] + shape.heights[ib] + shape.heights[ic]) / 3.0
		# Godot treats clockwise triangles (seen from outside) as front faces.
		if (b - a).cross(c - a).dot(a) > 0.0:
			var tmp := b
			b = c
			c = tmp
		var normal := -(b - a).cross(c - a).normalized()
		var color := face_color(h, stage, (a + b + c).normalized())
		if land_color.a > 0.0 and stage != Stage.MOLTEN and h >= SEA_LEVEL and color.a == 0.0:
			color = Color(color.lerp(land_color, 0.55 * land_color.a), 0.0)
		if decor != null and stage == Stage.OCEANS and h >= SEA_LEVEL:
			color = _decorate(color, h, shape.face_regions[f / 3], decor)
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	return st.commit()


static func _decorate(color: Color, h: float, region: int, decor: Decor) -> Color:
	var c := color
	if decor.vegetation and h < 0.45:
		c = c.lerp(Color(0.32, 0.44, 0.24), 0.35 * (1.0 - h / 0.45))
	if region >= 0 and region < decor.territory_colors.size():
		# Keep a little of the height shading so regions are not flat blots.
		c = c.lerp(decor.territory_colors[region], 0.72 - clampf(h, 0.0, 0.8) * 0.3)
	c.a = 0.0
	return c


## Splits land into [constant REGION_COUNT] regions: centres are spread out
## by farthest-point sampling over land faces, starting at the coast.
static func _build_regions(shape: Shape) -> void:
	var land: Array[int] = []
	var centroids := PackedVector3Array()
	var face_count := shape.faces.size() / 3
	centroids.resize(face_count)
	for i in face_count:
		var ia := shape.faces[i * 3]
		var ib := shape.faces[i * 3 + 1]
		var ic := shape.faces[i * 3 + 2]
		centroids[i] = (shape.vertices[ia] + shape.vertices[ib] + shape.vertices[ic]).normalized()
		if (shape.heights[ia] + shape.heights[ib] + shape.heights[ic]) / 3.0 >= SEA_LEVEL:
			land.append(i)
	shape.face_regions.resize(face_count)
	shape.face_regions.fill(-1)
	if land.is_empty():
		return
	var lowest := land[0]
	for i in land:
		if _face_height(shape, i) < _face_height(shape, lowest):
			lowest = i
	var centers := PackedVector3Array([centroids[lowest]])
	var nearest := PackedFloat32Array()
	nearest.resize(land.size())
	nearest.fill(INF)
	while centers.size() < mini(REGION_COUNT, land.size()):
		var last := centers[centers.size() - 1]
		var best := 0
		for k in land.size():
			nearest[k] = minf(nearest[k], centroids[land[k]].distance_squared_to(last))
			if nearest[k] > nearest[best]:
				best = k
		centers.append(centroids[land[best]])
	shape.region_centers = centers
	for i in land:
		var best_region := 0
		var best_dist := INF
		for r in centers.size():
			var d := centroids[i].distance_squared_to(centers[r])
			if d < best_dist:
				best_dist = d
				best_region = r
		shape.face_regions[i] = best_region


static func _face_height(shape: Shape, face: int) -> float:
	return (shape.heights[shape.faces[face * 3]] + shape.heights[shape.faces[face * 3 + 1]]
		+ shape.heights[shape.faces[face * 3 + 2]]) / 3.0


## Land points (unit directions) above sea level, used to place lights.
static func land_points(shape: Shape, max_count: int, seed_value: int) -> PackedVector3Array:
	var candidates := PackedVector3Array()
	for i in shape.vertices.size():
		var h := shape.heights[i]
		if h > SEA_LEVEL + 0.05 and h < 0.6:
			candidates.append(shape.vertices[i] * radius_at(h))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedVector3Array()
	while out.size() < max_count and not candidates.is_empty():
		var idx := rng.randi_range(0, candidates.size() - 1)
		out.append(candidates[idx])
		candidates.remove_at(idx)
	return out


## Shallow sea-floor points (unit directions), used to place signs of life.
static func shallow_points(shape: Shape, max_count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in shape.vertices.size():
		var h := shape.heights[i]
		if h < SEA_LEVEL and h > SEA_LEVEL - 0.25:
			out.append(shape.vertices[i])
			if out.size() >= max_count:
				break
	return out


static func face_color(h: float, stage: Stage, dir: Vector3) -> Color:
	match stage:
		Stage.MOLTEN:
			# Low areas glow (lava), ridges are cooling slag.
			var t := clampf((h + 1.0) * 0.5, 0.0, 1.0)
			var c := Color(1.0, 0.55, 0.12).lerp(Color(0.22, 0.07, 0.05), t)
			c.a = clampf(1.0 - t * 1.4, 0.0, 1.0)
			return c
		Stage.CRUST:
			var t := clampf((h + 1.0) * 0.5, 0.0, 1.0)
			var c := Color(0.16, 0.13, 0.13).lerp(Color(0.5, 0.42, 0.36), t)
			# A few remaining lava cracks in the deepest basins.
			c.a = 0.6 if h < -0.55 else 0.0
			if c.a > 0.0:
				c = Color(0.9, 0.35, 0.08, c.a)
			return c
		_:
			if h < SEA_LEVEL:
				var depth := clampf(-h, 0.0, 1.0)
				var sea := Color(0.2, 0.3, 0.32).lerp(Color(0.08, 0.1, 0.16), depth)
				sea.a = 0.0
				return sea
			var t := clampf(h / 0.8, 0.0, 1.0)
			var land := Color(0.55, 0.46, 0.34).lerp(Color(0.66, 0.62, 0.58), t)
			# Slight latitude tint so the bare continents are not uniform.
			land = land.lerp(Color(0.72, 0.7, 0.68), clampf(absf(dir.y) - 0.7, 0.0, 0.3))
			land.a = 0.0
			return land


static func _icosphere(subdivisions: int, shape: Shape) -> void:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var verts: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	for i in verts.size():
		verts[i] = verts[i].normalized()
	var faces: Array[PackedInt32Array] = [
		PackedInt32Array([0, 11, 5]), PackedInt32Array([0, 5, 1]), PackedInt32Array([0, 1, 7]),
		PackedInt32Array([0, 7, 10]), PackedInt32Array([0, 10, 11]), PackedInt32Array([1, 5, 9]),
		PackedInt32Array([5, 11, 4]), PackedInt32Array([11, 10, 2]), PackedInt32Array([10, 7, 6]),
		PackedInt32Array([7, 1, 8]), PackedInt32Array([3, 9, 4]), PackedInt32Array([3, 4, 2]),
		PackedInt32Array([3, 2, 6]), PackedInt32Array([3, 6, 8]), PackedInt32Array([3, 8, 9]),
		PackedInt32Array([4, 9, 5]), PackedInt32Array([2, 4, 11]), PackedInt32Array([6, 2, 10]),
		PackedInt32Array([8, 6, 7]), PackedInt32Array([9, 8, 1]),
	]
	for s in subdivisions:
		var cache := {}
		var next: Array[PackedInt32Array] = []
		for f in faces:
			var a := _midpoint(f[0], f[1], verts, cache)
			var b := _midpoint(f[1], f[2], verts, cache)
			var c := _midpoint(f[2], f[0], verts, cache)
			next.append(PackedInt32Array([f[0], a, c]))
			next.append(PackedInt32Array([f[1], b, a]))
			next.append(PackedInt32Array([f[2], c, b]))
			next.append(PackedInt32Array([a, b, c]))
		faces = next
	shape.vertices = PackedVector3Array(verts)
	for f in faces:
		shape.faces.append_array(f)


static func _midpoint(i: int, j: int, verts: Array[Vector3], cache: Dictionary) -> int:
	var key := Vector2i(mini(i, j), maxi(i, j))
	if cache.has(key):
		return int(cache[key])
	verts.append(((verts[i] + verts[j]) * 0.5).normalized())
	var idx := verts.size() - 1
	cache[key] = idx
	return idx


## A plain low-poly sphere (no noise) for oceans and atmosphere shells.
static func build_sphere(subdivisions: int, radius: float) -> ArrayMesh:
	var shape := Shape.new()
	_icosphere(subdivisions, shape)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in range(0, shape.faces.size(), 3):
		var a := shape.vertices[shape.faces[f]] * radius
		var b := shape.vertices[shape.faces[f + 1]] * radius
		var c := shape.vertices[shape.faces[f + 2]] * radius
		if (b - a).cross(c - a).dot(a) > 0.0:
			var tmp := b
			b = c
			c = tmp
		var n := -(b - a).cross(c - a).normalized()
		for v: Vector3 in [a, b, c]:
			st.set_normal(n)
			st.add_vertex(v)
	return st.commit()
