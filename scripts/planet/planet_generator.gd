class_name PlanetGenerator
extends RefCounted
## Procedural worlds (GDD §12.2). A planet definition with a "generator"
## record is a template: [method generate] turns it into an ordinary planet
## definition (effects + visual) from a seed and the world depth.
##
## Deterministic for one (seed, depth, GENERATOR_VERSION): the same inputs
## always give the same world on every platform. Worlds are assembled only
## from the template's controlled pools, every factor stays positive and no
## resource is both favoured and penalised, so no generated world can block
## progression (production factors never stop a chain, see Modifiers).
##
## Deeper worlds (GDD §12.3, "глубина миров") get more and harsher
## penalties; the reward side lives in the prestige tables ("depth_bonus").

## Bump only together with a save migration note: saves keep the version a
## world was generated with (GDD §12.2).
const GENERATOR_VERSION: int = 1
const MAX_SEED: int = 999_999_999
const SEED_SALT: int = 0x5EED


static func is_template(def: Dictionary) -> bool:
	return typeof(def.get("generator", null)) == TYPE_DICTIONARY


static func clamp_seed(value: int) -> int:
	return clampi(value, 0, MAX_SEED)


## Number of penalties a world at [param depth] gets.
static func penalty_count(gen: Dictionary, depth: int, rolled: int) -> int:
	var every := maxi(int(gen.get("extra_penalty_every", 3)), 1)
	return mini(rolled + depth / every, int(gen.get("max_penalties", 5)))


## A penalty factor made harsher by depth, never below the floor.
static func deepen(factor: float, gen: Dictionary, depth: int) -> float:
	var harsh := pow(factor, 1.0 + float(gen.get("penalty_per_depth", 0.15)) * depth)
	return snappedf(maxf(harsh, float(gen.get("penalty_floor", 0.2))), 0.01)


static func generate(template: Dictionary, seed: int, depth: int) -> Dictionary:
	var out := template.duplicate(true)
	out.erase("generator")
	if not is_template(template):
		return out
	var gen: Dictionary = template["generator"]
	var rng := RandomNumberGenerator.new()
	rng.seed = clamp_seed(seed) * 1_000_003 + SEED_SALT + GENERATOR_VERSION
	depth = maxi(depth, 0)

	var effects: Array = []
	var used := {}
	var bonus_pool := _shuffled(gen.get("bonus_pool", []), rng)
	var bonus_n := _roll_count(gen.get("bonus_count", [2, 3]), rng)
	for entry: Dictionary in bonus_pool:
		if effects.size() >= bonus_n:
			break
		var res := str(entry.get("resource", ""))
		if used.has(res):
			continue
		used[res] = true
		effects.append({"type": "multiply_production", "resource": res,
			"factor": snappedf(rng.randf_range(float(entry.get("min", 1.5)), float(entry.get("max", 3.0))), 0.1)})

	var penalty_pool := _shuffled(gen.get("penalty_pool", []), rng)
	var penalty_n := penalty_count(gen, depth, _roll_count(gen.get("penalty_count", [2, 3]), rng))
	var penalties := 0
	for entry: Dictionary in penalty_pool:
		if penalties >= penalty_n:
			break
		var res := str(entry.get("resource", ""))
		if used.has(res):
			continue
		used[res] = true
		penalties += 1
		var base := rng.randf_range(float(entry.get("min", 0.5)), float(entry.get("max", 0.8)))
		effects.append({"type": "multiply_production", "resource": res, "factor": deepen(base, gen, depth)})
	out["effects"] = effects

	var palettes: Array = gen.get("palettes", [])
	var visual: Dictionary = (template.get("visual", {}) as Dictionary).duplicate(true)
	if not palettes.is_empty():
		var palette: Dictionary = palettes[rng.randi_range(0, palettes.size() - 1)]
		var jitter := float(gen.get("color_jitter", 0.05))
		for key: String in ["ocean_color", "land_color", "atmosphere_color"]:
			if palette.has(key):
				var c: Array = palette[key]
				visual[key] = [_jit(float(c[0]), jitter, rng), _jit(float(c[1]), jitter, rng), _jit(float(c[2]), jitter, rng)]
	var sea: Array = gen.get("sea_level", [0.0, 0.0])
	visual["sea_level"] = snappedf(rng.randf_range(float(sea[0]), float(sea[1])), 0.01)
	out["visual"] = visual
	out["seed"] = clamp_seed(seed)
	out["depth"] = depth
	out["generator_version"] = GENERATOR_VERSION
	return out


static func _roll_count(range_v: Variant, rng: RandomNumberGenerator) -> int:
	var r: Array = range_v if typeof(range_v) == TYPE_ARRAY and (range_v as Array).size() == 2 else [2, 2]
	return rng.randi_range(int(r[0]), int(r[1]))


## Fisher–Yates with the world's own generator (Array.shuffle uses the global one).
static func _shuffled(pool_v: Variant, rng: RandomNumberGenerator) -> Array:
	var pool: Array = (pool_v as Array).duplicate() if typeof(pool_v) == TYPE_ARRAY else []
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	return pool


static func _jit(v: float, amount: float, rng: RandomNumberGenerator) -> float:
	return snappedf(clampf(v + rng.randf_range(-amount, amount), 0.0, 1.0), 0.01)
