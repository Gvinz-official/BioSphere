class_name Achievements
extends RefCounted
## Achievement conditions (GDD §11.2): ordinary, hidden and multi-tier
## achievements, all as data. A condition yields a progress value; an
## achievement's tier is the number of its "tiers" thresholds that value has
## reached. Achievements give no bonuses: GDD allows bonuses only after a
## separate balance decision.

## Condition type -> required parameters and their reference kinds (see
## ContentValidator._check_ref).
const CONDITION_SCHEMAS: Dictionary = {
	"milestone": {"id": "id"},
	"milestone_within": {"id": "id", "seconds": "number"},
	"milestone_on_planet": {"id": "id", "planet": "planet"},
	"discovered_count": {},
	"species_count": {},
	"rare_species_count": {},
	"form_count": {},
	"clicks": {},
	"prestige_count": {"prestige": "prestige"},
	"planets_visited": {},
	"world_depth": {},
	"territories": {},
	"colony_level": {},
	"research_level": {"node": "node"},
}


## Current progress value of [param cond] for [param m].
static func value(m: GameModel, cond: Dictionary) -> float:
	match str(cond.get("type", "")):
		"milestone":
			return 1.0 if m.milestone_times.has(str(cond.get("id", ""))) else 0.0
		"milestone_within":
			var id := str(cond.get("id", ""))
			return 1.0 if m.milestone_times.has(id) and float(m.milestone_times[id]) <= float(cond.get("seconds", 0)) else 0.0
		"milestone_on_planet":
			return 1.0 if m.planet_id == str(cond.get("planet", "")) and m.modifiers.milestones.has(str(cond.get("id", ""))) else 0.0
		"discovered_count":
			return float(m.discovered.size())
		"species_count":
			return float(m.species_found())
		"rare_species_count":
			return float(m.species_found(true))
		"form_count":
			return float(m.forms_found())
		"clicks":
			return float(m.total_clicks)
		"prestige_count":
			return float(int(m.prestige_counts.get(str(cond.get("prestige", "")), 0)))
		"planets_visited":
			return float(m.visited_planets.size())
		"world_depth":
			return float(m.world_depth)
		"territories":
			return float(m.territories.size())
		"colony_level":
			var best := 0
			for i in m.colony_count():
				best = maxi(best, m.colony_level(i))
			return float(best)
		"research_level":
			return float(m.level(str(cond.get("node", ""))))
	return 0.0


static func thresholds(def: Dictionary) -> Array[float]:
	var out: Array[float] = []
	for t: Variant in def.get("tiers", [1]):
		out.append(float(t))
	return out


## Number of thresholds reached by [param progress].
static func tier_for(def: Dictionary, progress: float) -> int:
	var tier := 0
	for t in thresholds(def):
		if progress >= t:
			tier += 1
	return tier
