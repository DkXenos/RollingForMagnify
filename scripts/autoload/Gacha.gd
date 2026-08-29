class_name GachaEngine
extends Node

## PURE pull engine.
##
## No get_node, no signals, no PlayerData access, no global randi()/randf().
## Everything it needs arrives in `state`; everything it produces leaves in the
## returned PullResult array. The caller applies `results.back().state_after`.
##
## Expected `state` shape (see new_state()):
##   pity5, pity4            : int         pity counters for this banner TYPE
##   guaranteed_5star        : bool        lost-50/50 flag (character banner)
##   guaranteed_4star        : bool        lost-50/50 flag for 4-stars
##   consecutive_5050_losses : int         drives Capturing Radiance
##   capturing_radiance      : bool        settings toggle
##   fate_points             : int         Epitomized Path (weapon banner)
##   epitomized_choice       : String      weapon id the player committed to
##   owned_constellations    : Dictionary  character_id -> C0..C6
##   owned_refinements       : Dictionary  weapon_id    -> R1..R5
##   pools                   : Dictionary  injected id pools, see below
##
## `pools` shape:
##   std5_char, std4_char, std5_weapon, std4_weapon, r3 : Array[String]
##   item_kind : Dictionary  item_id -> "character" | "weapon"

const CONSTELLATION_MAX := 6
const REFINEMENT_MAX := 5
const DUPE_STARGLITTER := 25


static func new_state() -> Dictionary:
	return {
		"pity5": 0,
		"pity4": 0,
		"guaranteed_5star": false,
		"guaranteed_4star": false,
		"consecutive_5050_losses": 0,
		"capturing_radiance": false,
		"fate_points": 0,
		"epitomized_choice": "",
		"owned_constellations": {},
		"owned_refinements": {},
		"pools": {},
	}


## Probability of a 5-star on the pull that brings the counter to `n`.
static func rate_5star(n: int, banner: BannerDef) -> float:
	var base: float = float(banner.r("rate5_base", 0.006))
	var soft_start: int = int(banner.r("rate5_soft_start", 0))
	var step: float = float(banner.r("rate5_soft_step", 0.0))
	if soft_start > 0 and n >= soft_start:
		return clampf(base + step * float(n - soft_start + 1), 0.0, 1.0)
	return base


static func rate_4star(n: int, banner: BannerDef) -> float:
	var base: float = float(banner.r("rate4_base", 0.051))
	var soft_start: int = int(banner.r("rate4_soft_start", 0))
	var step: float = float(banner.r("rate4_soft_step", 0.0))
	if soft_start > 0 and n >= soft_start:
		return clampf(base + step * float(n - soft_start + 1), 0.0, 1.0)
	return base


## Main entry point. Returns one PullResult per pull, in order.
## Does NOT mutate the `state` passed in.
##
## `snapshot_state` may be turned off by the headless simulator, which runs
## millions of pulls and never reads the intermediate snapshots. When false, only
## the LAST result carries `state_after` - which is all a caller needs to apply.
func pull(banner: BannerDef, state: Dictionary, count: int, rng: RandomNumberGenerator, snapshot_state: bool = true) -> Array[PullResult]:
	var s: Dictionary = _copy_state(state)
	var out: Array[PullResult] = []
	for i in count:
		out.append(_pull_one(banner, s, rng, snapshot_state or i == count - 1))
	return out


## Convenience for callers that only want the state resulting from a batch.
func final_state(results: Array[PullResult], fallback: Dictionary) -> Dictionary:
	if results.is_empty():
		return fallback
	return results[results.size() - 1].state_after


func _copy_state(state: Dictionary) -> Dictionary:
	var s: Dictionary = state.duplicate(true)
	# pools are read-only; share the reference instead of deep-copying them
	s["pools"] = state.get("pools", {})
	return s


func _pull_one(banner: BannerDef, s: Dictionary, rng: RandomNumberGenerator, snapshot_state: bool) -> PullResult:
	s["pity5"] = int(s["pity5"]) + 1
	s["pity4"] = int(s["pity4"]) + 1

	var pity5: int = int(s["pity5"])
	var pity4: int = int(s["pity4"])
	var hard5: int = int(banner.r("rate5_hard_pity", 90))
	var hard4: int = int(banner.r("rate4_hard_pity", 10))

	var res := PullResult.new()
	res.banner_id = banner.id
	res.banner_type = banner.type
	res.pity_at_pull = pity5
	res.pity4_at_pull = pity4

	if pity5 >= hard5 or rng.randf() < rate_5star(pity5, banner):
		res.rarity = 5
		_choose_5star(banner, s, rng, res)
		s["pity5"] = 0
		# The 4-star counter runs independently and carries across a 5-star, EXCEPT
		# when the guaranteed 4-star was due on this very pull - the 5-star ate it.
		# Carrying it is what reproduces the ~13% consolidated 4-star rate.
		if pity4 >= hard4:
			s["pity4"] = 0
	elif pity4 >= hard4 or rng.randf() < rate_4star(pity4, banner):
		res.rarity = 4
		_choose_4star(banner, s, rng, res)
		s["pity4"] = 0
	else:
		res.rarity = 3
		res.item_id = _pick(_pool(s, "r3"), rng)
		res.item_kind = _kind_of(s, res.item_id)

	_apply_dupe(s, res)
	res.fate_points_after = int(s["fate_points"])
	if snapshot_state:
		res.state_after = _snapshot(s)
	return res


# ---------------------------------------------------------------- 5-star

func _choose_5star(banner: BannerDef, s: Dictionary, rng: RandomNumberGenerator, res: PullResult) -> void:
	if banner.type == "weapon" and bool(banner.r("uses_epitomized", false)):
		_choose_5star_weapon_banner(banner, s, rng, res)
		return
	if banner.type == "character" and bool(banner.r("uses_5050", false)) and not banner.featured_5star.is_empty():
		_choose_5star_character_banner(banner, s, rng, res)
		return
	# Standard banner: no 50/50, no featured. Which kinds appear is data-driven.
	var pool: Array = _kind_pool(banner, s, "five_star_kinds", "std5_char", "std5_weapon")
	res.item_id = _pick(pool, rng)
	res.item_kind = _kind_of(s, res.item_id)
	res.won_5050 = -1


func _choose_5star_character_banner(banner: BannerDef, s: Dictionary, rng: RandomNumberGenerator, res: PullResult) -> void:
	if bool(s["guaranteed_5star"]):
		res.item_id = _pick(banner.featured_5star, rng)
		res.item_kind = "character"
		res.was_featured = true
		res.won_5050 = -1                     # a guarantee is not a coin flip
		s["guaranteed_5star"] = false
		# consecutive_5050_losses is deliberately NOT cleared here: it counts lost
		# coin flips, and the guaranteed pull after a loss is not one. Clearing it
		# would make Capturing Radiance unreachable.
		return

	if rng.randf() < float(banner.r("featured5_chance", 0.5)):
		res.item_id = _pick(banner.featured_5star, rng)
		res.item_kind = "character"
		res.was_featured = true
		res.won_5050 = 1
		s["guaranteed_5star"] = false
		s["consecutive_5050_losses"] = 0
		return

	# Lost the coin flip. Capturing Radiance can rescue the 3rd consecutive loss.
	var losses: int = int(s["consecutive_5050_losses"]) + 1
	if bool(s.get("capturing_radiance", false)) and losses >= 3:
		res.item_id = _pick(banner.featured_5star, rng)
		res.item_kind = "character"
		res.was_featured = true
		res.won_5050 = 1
		s["guaranteed_5star"] = false
		s["consecutive_5050_losses"] = 0
		return

	res.item_id = _pick(_pool(s, "std5_char"), rng)
	res.item_kind = "character"
	res.was_featured = false
	res.won_5050 = 0
	s["guaranteed_5star"] = true
	s["consecutive_5050_losses"] = losses


func _choose_5star_weapon_banner(banner: BannerDef, s: Dictionary, rng: RandomNumberGenerator, res: PullResult) -> void:
	res.item_kind = "weapon"
	var chosen: String = String(s.get("epitomized_choice", ""))
	var needed: int = int(banner.r("fate_points_needed", 1))

	if chosen != "" and int(s["fate_points"]) >= needed:
		res.item_id = chosen
		res.was_featured = true
		res.won_5050 = -1
		s["fate_points"] = 0
		return

	if rng.randf() < float(banner.r("featured5_chance", 0.75)):
		res.item_id = _pick(banner.featured_5star, rng)
		res.was_featured = true
		res.won_5050 = 1
	else:
		res.item_id = _pick(_pool(s, "std5_weapon"), rng)
		res.was_featured = false
		res.won_5050 = 0

	if chosen != "":
		if res.item_id == chosen:
			s["fate_points"] = 0
		else:
			s["fate_points"] = int(s["fate_points"]) + 1


# ---------------------------------------------------------------- 4-star

func _choose_4star(banner: BannerDef, s: Dictionary, rng: RandomNumberGenerator, res: PullResult) -> void:
	var featured_chance: float = float(banner.r("featured4_chance", 0.0))
	if banner.featured_4star.is_empty() or featured_chance <= 0.0:
		var pool: Array = _kind_pool(banner, s, "four_star_kinds", "std4_char", "std4_weapon")
		res.item_id = _pick(pool, rng)
		res.item_kind = _kind_of(s, res.item_id)
		return

	if bool(s["guaranteed_4star"]):
		res.item_id = _pick(banner.featured_4star, rng)
		res.item_kind = _kind_of(s, res.item_id)
		res.was_featured = true
		s["guaranteed_4star"] = false
		return

	if rng.randf() < featured_chance:
		res.item_id = _pick(banner.featured_4star, rng)
		res.item_kind = _kind_of(s, res.item_id)
		res.was_featured = true
		s["guaranteed_4star"] = false
	else:
		var std: Array = _kind_pool(banner, s, "four_star_kinds", "std4_char", "std4_weapon")
		res.item_id = _pick(std, rng)
		res.item_kind = _kind_of(s, res.item_id)
		res.was_featured = false
		s["guaranteed_4star"] = true


# ---------------------------------------------------------------- dupes

func _apply_dupe(s: Dictionary, res: PullResult) -> void:
	if res.item_id == "":
		return
	if res.item_kind == "character":
		var owned: Dictionary = s["owned_constellations"]
		if not owned.has(res.item_id):
			owned[res.item_id] = 0
			res.is_new = true
			res.constellation_after = 0
			return
		var c: int = int(owned[res.item_id])
		if c >= CONSTELLATION_MAX:
			res.overflow_starglitter = DUPE_STARGLITTER
			res.constellation_after = CONSTELLATION_MAX
		else:
			c += 1
			owned[res.item_id] = c
			res.constellation_after = c
	else:
		var owned_w: Dictionary = s["owned_refinements"]
		if not owned_w.has(res.item_id):
			owned_w[res.item_id] = 1
			res.is_new = true
			res.constellation_after = 1
			return
		var r: int = int(owned_w[res.item_id])
		if r >= REFINEMENT_MAX:
			res.overflow_starglitter = DUPE_STARGLITTER
			res.constellation_after = REFINEMENT_MAX
		else:
			r += 1
			owned_w[res.item_id] = r
			res.constellation_after = r


# ---------------------------------------------------------------- helpers

## The non-featured pool for a rarity, filtered by the banner type's configured
## kinds. Set "four_star_kinds": ["weapon"] to make a banner's filler 4-stars
## weapons only, for example. Falls back to both kinds if misconfigured.
func _kind_pool(banner: BannerDef, s: Dictionary, config_key: String, char_key: String, weapon_key: String) -> Array:
	var kinds: Array = banner.r(config_key, ["character", "weapon"])
	var out: Array = []
	if kinds.has("character"):
		out += _pool(s, char_key)
	if kinds.has("weapon"):
		out += _pool(s, weapon_key)
	if out.is_empty():
		out = _pool(s, char_key) + _pool(s, weapon_key)
	return out


func _pool(s: Dictionary, key: String) -> Array:
	var pools: Dictionary = s.get("pools", {})
	return pools.get(key, [])


func _kind_of(s: Dictionary, id: String) -> String:
	var pools: Dictionary = s.get("pools", {})
	var kinds: Dictionary = pools.get("item_kind", {})
	return String(kinds.get(id, "character"))


func _pick(arr: Array, rng: RandomNumberGenerator) -> String:
	if arr.is_empty():
		return ""
	return String(arr[rng.randi_range(0, arr.size() - 1)])


func _snapshot(s: Dictionary) -> Dictionary:
	return {
		"pity5": int(s["pity5"]),
		"pity4": int(s["pity4"]),
		"guaranteed_5star": bool(s["guaranteed_5star"]),
		"guaranteed_4star": bool(s["guaranteed_4star"]),
		"consecutive_5050_losses": int(s["consecutive_5050_losses"]),
		"capturing_radiance": bool(s.get("capturing_radiance", false)),
		"fate_points": int(s["fate_points"]),
		"epitomized_choice": String(s.get("epitomized_choice", "")),
		"owned_constellations": (s["owned_constellations"] as Dictionary).duplicate(),
		"owned_refinements": (s["owned_refinements"] as Dictionary).duplicate(),
	}
