class_name RelicFactoryEngine
extends Node

## PURE relic roller / upgrader.
##
## Every method takes the stat tables (`cfg`, i.e. the parsed relic_stats.json)
## and a RandomNumberGenerator explicitly. No node access, no PlayerData writes,
## no global RNG.

var _uid_counter: int = 0


func _rarity_key(rarity: int) -> String:
	return str(rarity)


func max_level(cfg: Dictionary, rarity: int) -> int:
	return int((cfg["max_level"] as Dictionary).get(_rarity_key(rarity), 20))


## Roll one brand-new level-0 relic.
func roll_relic(cfg: Dictionary, set_id: String, slot: String, rarity: int, rng: RandomNumberGenerator, uid: String = "") -> RelicInstance:
	var r := RelicInstance.new()
	r.uid = uid if uid != "" else _next_uid(rng)
	r.set_id = set_id
	r.slot = slot
	r.rarity = rarity
	r.level = 0
	r.main_stat = roll_main_stat(cfg, slot, rng)
	r.substats = _roll_initial_substats(cfg, r.main_stat, rarity, rng)
	r.main_value = main_stat_value(cfg, r.main_stat, rarity, 0)
	return r


func roll_main_stat(cfg: Dictionary, slot: String, rng: RandomNumberGenerator) -> String:
	var pools: Dictionary = cfg["main_stat_pools"]
	return _weighted_pick(pools.get(slot, {}), rng)


## Main stats scale linearly from a base fraction at level 0 to the full value at max level.
func main_stat_value(cfg: Dictionary, stat: String, rarity: int, level: int) -> float:
	var maxes: Dictionary = (cfg["main_stat_max"] as Dictionary).get(_rarity_key(rarity), {})
	var top: float = float(maxes.get(stat, 0.0))
	var lv_max: int = max_level(cfg, rarity)
	var base_frac: float = float((cfg["main_stat_base_fraction"] as Dictionary).get(_rarity_key(rarity), 0.216))
	var t: float = 0.0 if lv_max <= 0 else float(level) / float(lv_max)
	return top * (base_frac + (1.0 - base_frac) * t)


func _roll_initial_substats(cfg: Dictionary, main_stat: String, rarity: int, rng: RandomNumberGenerator) -> Array:
	var dist: Dictionary = (cfg["initial_substats"] as Dictionary).get(_rarity_key(rarity), {"3": 1.0})
	var n: int = int(_weighted_pick(dist, rng))
	var subs: Array = []
	var used: Array[String] = [main_stat]
	for i in n:
		var stat: String = _pick_substat(cfg, used, rng)
		if stat == "":
			break
		used.append(stat)
		subs.append(_new_substat(cfg, stat, rarity, rng))
	return subs


## Substats roll from the pool minus the main stat, no duplicates, weighted.
func _pick_substat(cfg: Dictionary, exclude: Array[String], rng: RandomNumberGenerator) -> String:
	var pool: Dictionary = cfg["substat_pool"]
	var filtered: Dictionary = {}
	for k in pool:
		if not exclude.has(k):
			filtered[k] = pool[k]
	return _weighted_pick(filtered, rng)


func _new_substat(cfg: Dictionary, stat: String, rarity: int, rng: RandomNumberGenerator) -> Dictionary:
	var v: float = roll_substat_value(cfg, stat, rarity, rng)
	return {"stat": stat, "value": v, "rolls": [v]}


## One tiered roll: 70% / 80% / 90% / 100% of the stat's max roll, uniform.
func roll_substat_value(cfg: Dictionary, stat: String, rarity: int, rng: RandomNumberGenerator) -> float:
	var maxes: Dictionary = (cfg["substat_max_roll"] as Dictionary).get(_rarity_key(rarity), {})
	var top: float = float(maxes.get(stat, 0.0))
	var tiers: Array = cfg["roll_tiers"]
	return top * float(tiers[rng.randi_range(0, tiers.size() - 1)])


## Advance the relic by one level. Every `level_step` levels it gains a 4th
## substat (if it only has 3) or upgrades a random existing one.
## Mutates and returns the relic passed in.
func level_up(cfg: Dictionary, relic: RelicInstance, rng: RandomNumberGenerator) -> RelicInstance:
	var lv_max: int = max_level(cfg, relic.rarity)
	if relic.level >= lv_max:
		return relic
	relic.level += 1
	if relic.level % int(cfg.get("level_step", 4)) == 0:
		_roll_upgrade(cfg, relic, rng)
	relic.main_value = main_stat_value(cfg, relic.main_stat, relic.rarity, relic.level)
	return relic


func level_to_max(cfg: Dictionary, relic: RelicInstance, rng: RandomNumberGenerator) -> RelicInstance:
	while relic.level < max_level(cfg, relic.rarity):
		level_up(cfg, relic, rng)
	return relic


func _roll_upgrade(cfg: Dictionary, relic: RelicInstance, rng: RandomNumberGenerator) -> void:
	if relic.substats.size() < 4:
		var used: Array[String] = [relic.main_stat]
		for s in relic.substats:
			used.append(String(s["stat"]))
		var stat: String = _pick_substat(cfg, used, rng)
		if stat != "":
			relic.substats.append(_new_substat(cfg, stat, relic.rarity, rng))
			return
	if relic.substats.is_empty():
		return
	var sub: Dictionary = relic.substats[rng.randi_range(0, relic.substats.size() - 1)]
	var add: float = roll_substat_value(cfg, String(sub["stat"]), relic.rarity, rng)
	sub["value"] = float(sub["value"]) + add
	(sub["rolls"] as Array).append(add)


## Total stat contribution of one relic: main stat + substats, as {stat: value}.
func relic_stat_totals(relic: RelicInstance) -> Dictionary:
	var out: Dictionary = {}
	out[relic.main_stat] = float(out.get(relic.main_stat, 0.0)) + relic.main_value
	for s in relic.substats:
		var k: String = String(s["stat"])
		out[k] = float(out.get(k, 0.0)) + float(s["value"])
	return out


func _weighted_pick(weights: Dictionary, rng: RandomNumberGenerator) -> String:
	var total: float = 0.0
	for k in weights:
		total += float(weights[k])
	if total <= 0.0:
		return ""
	var roll: float = rng.randf() * total
	var acc: float = 0.0
	for k in weights:
		acc += float(weights[k])
		if roll < acc:
			return String(k)
	return String(weights.keys()[weights.size() - 1])


func _next_uid(rng: RandomNumberGenerator) -> String:
	_uid_counter += 1
	return "r%d_%d" % [_uid_counter, rng.randi()]
