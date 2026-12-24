class_name PlanetMesh
extends RefCounted
## Procedural low-poly planet geometry (GDD §7.1, §13.1).
##
## An icosphere displaced by seeded noise, built with flat (per-face) shading.
## Face colour depends on the planet's development stage; the alpha channel
## carries a lava mask that the planet shader turns into emission.

enum Stage { MOLTEN, CRUST, OCEANS }

const HEIGHT_SCALE: float = 0.09
const SEA_LEVEL: float = 0.0 ## In noise units [-1, 1].


class Shape:
	var vertices: PackedVector3Array = PackedVector3Array() ## Unit directions.
	var heights: PackedFloat32Array = PackedFloat32Array() ## Noise value per vertex.
	var faces: PackedInt32Array = PackedInt32Array() ## Triangle vertex indices.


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


static func build_mesh(shape: Shape, stage: Stage) -> ArrayMesh:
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
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(a)
		st.add_vertex(b)
		st.add_vertex(c)
	return st.commit()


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
