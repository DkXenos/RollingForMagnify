extends SceneTree

## Headless rate verification.
##   godot --headless --script tools/simulate.gd
## Exits non-zero if any asserted invariant fails.
##
## Deliberately does NOT touch the Database/PlayerData autoloads: the engines
## must be usable from a bare script with nothing but JSON and an RNG.

const GachaScript := preload("res://scripts/autoload/Gacha.gd")
const RelicScript := preload("res://scripts/autoload/RelicFactory.gd")
const BannerDefScript := preload("res://scripts/models/BannerDef.gd")

const PULLS := 1_000_000
const CHUNK := 25_000
const RADIANCE_PULLS := 200_000
const RELIC_ROLLS := 100_000
const SEED := 20260828

## Consolidated rates the engine must reproduce. Tolerances are in absolute
## percentage points.
const EXPECTED := {
	"character": {"r5": 0.016, "r4": 0.130},
	"weapon":    {"r5": 0.0185, "r4": 0.130},
	"standard":  {"r5": 0.016, "r4": 0.130},
}
const TOL_5 := 0.0012
const TOL_4 := 0.006

var failures: Array[String] = []


func _initialize() -> void:
	print("=".repeat(74))
	print("headless verification   seed=%d   pulls per banner type=%d" % [SEED, PULLS])
	print("=".repeat(74))

	var data := _load_data()
	if data.is_empty():
		printerr("could not load data/*.json")
		quit(2)
		return

	for banner in data["banners"]:
		_simulate_banner(banner, data["pools"])

	_check_capturing_radiance(data["banners"], data["pools"])
	_simulate_relics(data["relic_stats"], data["relic_set_ids"])

	print("")
	print("=".repeat(74))
	var code := 0
	if failures.is_empty():
		print("ALL ASSERTIONS PASSED")
	else:
		print("FAILURES (%d):" % failures.size())
		for f in failures:
			print("  x %s" % f)
		code = 1
	quit(code)


# ---------------------------------------------------------------- data loading

func _json(name: String) -> Dictionary:
	var path := "res://data/%s" % name
	if not FileAccess.file_exists(path):
		printerr("missing ", path)
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if typeof(v) == TYPE_DICTIONARY else {}


func _load_data() -> Dictionary:
	var chars := _json("characters.json")
	var weaps := _json("weapons.json")
	var bans := _json("banners.json")
	var rstats := _json("relic_stats.json")
	var rsets := _json("relic_sets.json")
	if chars.is_empty() or weaps.is_empty() or bans.is_empty() or rstats.is_empty():
		return {}

	var set_ids: Array[String] = []
	for s in rsets.get("sets", []):
		set_ids.append(String(s["id"]))

	var std5_char: Array[String] = []
	var std4_char: Array[String] = []
	var std5_weapon: Array[String] = []
	var std4_weapon: Array[String] = []
	var r3: Array[String] = []
	var item_kind: Dictionary = {}

	for c in chars["characters"]:
		item_kind[String(c["id"])] = "character"
		if not bool(c.get("standard_pool", true)):
			continue
		if int(c["rarity"]) == 5:
			std5_char.append(String(c["id"]))
		elif int(c["rarity"]) == 4:
			std4_char.append(String(c["id"]))
		elif int(c["rarity"]) == 3:
			r3.append(String(c["id"]))

	for w in weaps["weapons"]:
		item_kind[String(w["id"])] = "weapon"
		var r := int(w["rarity"])
		if r == 3:
			r3.append(String(w["id"]))
		elif bool(w.get("standard_pool", true)):
			if r == 5:
				std5_weapon.append(String(w["id"]))
			elif r == 4:
				std4_weapon.append(String(w["id"]))

	var types: Dictionary = bans["banner_types"]
	var banner_list: Array = []
	var seen: Dictionary = {}
	for b in bans["banners"]:
		var t := String(b["type"])
		if seen.has(t):
			continue                     # one representative banner per type
		seen[t] = true
		banner_list.append(BannerDefScript.from_dict(b, types[t]))

	return {
		"banners": banner_list,
		"relic_stats": rstats,
		"relic_set_ids": set_ids,
		"pools": {
			"std5_char": std5_char, "std4_char": std4_char,
			"std5_weapon": std5_weapon, "std4_weapon": std4_weapon,
			"r3": r3, "item_kind": item_kind,
		},
	}


# ---------------------------------------------------------------- banner sim

func _simulate_banner(banner, pools: Dictionary) -> void:
	var gacha = GachaScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + banner.type.hash()

	var state: Dictionary = GachaScript.new_state()
	state["pools"] = pools
	var chosen := ""
	if banner.type == "weapon":
		chosen = banner.featured_5star[0]
		state["epitomized_choice"] = chosen

	var count5 := 0
	var count4 := 0
	var count3 := 0
	var max_pity5 := 0
	var max_pity4 := 0
	var flips := 0
	var featured_hits := 0
	var pity_hist: Dictionary = {}
	var streak_non_chosen := 0
	var worst_streak := 0

	var done := 0
	while done < PULLS:
		var n: int = mini(CHUNK, PULLS - done)
		var results: Array = gacha.pull(banner, state, n, rng, false)
		for res in results:
			match res.rarity:
				5:
					count5 += 1
					max_pity5 = maxi(max_pity5, res.pity_at_pull)
					pity_hist[res.pity_at_pull] = int(pity_hist.get(res.pity_at_pull, 0)) + 1
					if res.won_5050 >= 0:
						flips += 1
						featured_hits += res.won_5050
					if chosen != "":
						if res.item_id == chosen:
							streak_non_chosen = 0
						else:
							streak_non_chosen += 1
							worst_streak = maxi(worst_streak, streak_non_chosen)
				4:
					count4 += 1
					max_pity4 = maxi(max_pity4, res.pity4_at_pull)
				_:
					count3 += 1
		state = results[results.size() - 1].state_after
		state["pools"] = pools
		done += n
	gacha.free()

	var rate5 := float(count5) / float(PULLS)
	var rate4 := float(count4) / float(PULLS)
	var exp5: float = EXPECTED[banner.type]["r5"]
	var exp4: float = EXPECTED[banner.type]["r4"]
	var hard5 := int(banner.r("rate5_hard_pity", 90))
	var hard4 := int(banner.r("rate4_hard_pity", 10))
	var saturates_at := _saturation_pity(banner)

	print("")
	print("-".repeat(74))
	print("BANNER TYPE: %s   (%s)" % [banner.type.to_upper(), banner.name])
	print("-".repeat(74))
	print("  pulls            : %d" % PULLS)
	print("  5-star           : %7d   %.4f%%   expected ~%.2f%%   %s"
		% [count5, rate5 * 100.0, exp5 * 100.0, _verdict(absf(rate5 - exp5) <= TOL_5)])
	print("  4-star           : %7d   %.4f%%   expected ~%.2f%%   %s"
		% [count4, rate4 * 100.0, exp4 * 100.0, _verdict(absf(rate4 - exp4) <= TOL_4)])
	print("  3-star           : %7d   %.4f%%" % [count3, float(count3) / float(PULLS) * 100.0])
	print("  max 5-star pity  : %d  (hard pity %d, soft-pity curve reaches p=1.0 at %d)   %s"
		% [max_pity5, hard5, saturates_at, _verdict(max_pity5 <= hard5 and max_pity5 > 0)])
	print("  max 4-star pity  : %d  (hard pity %d)   %s"
		% [max_pity4, hard4, _verdict(max_pity4 <= hard4 and max_pity4 > 0)])

	if flips > 0:
		var wr := float(featured_hits) / float(flips)
		var expected_wr := float(banner.r("featured5_chance", 0.5))
		print("  featured 5-star  : %d coin flips, %d featured -> %.2f%%   expected %.0f%%   %s"
			% [flips, featured_hits, wr * 100.0, expected_wr * 100.0,
				_verdict(absf(wr - expected_wr) <= 0.01)])
	else:
		print("  featured 5-star  : n/a for this banner type")

	if chosen != "":
		print("  epitomized path  : chosen = %s" % chosen)
		print("     longest run of non-chosen 5-stars : %d   (must be <= 1, i.e. the chosen weapon arrives within 2)   %s"
			% [worst_streak, _verdict(worst_streak <= 1)])
		if worst_streak > 1:
			failures.append("%s: Epitomized Path let %d non-chosen 5-stars pass in a row"
				% [banner.type, worst_streak])

	_print_histogram(pity_hist, count5, hard5)

	# --- asserted invariants
	if absf(rate5 - exp5) > TOL_5:
		failures.append("%s: 5-star rate %.4f%% outside %.2f%% +/- %.2fpp"
			% [banner.type, rate5 * 100.0, exp5 * 100.0, TOL_5 * 100.0])
	if absf(rate4 - exp4) > TOL_4:
		failures.append("%s: 4-star rate %.4f%% outside %.2f%% +/- %.2fpp"
			% [banner.type, rate4 * 100.0, exp4 * 100.0, TOL_4 * 100.0])
	if max_pity5 > hard5 or max_pity5 <= 0:
		failures.append("%s: max 5-star pity %d, hard pity is %d" % [banner.type, max_pity5, hard5])
	if max_pity4 > hard4 or max_pity4 <= 0:
		failures.append("%s: max 4-star pity %d, hard pity is %d" % [banner.type, max_pity4, hard4])


## Pity number at which the soft-pity curve first reaches probability 1.0.
func _saturation_pity(banner) -> int:
	var hard := int(banner.r("rate5_hard_pity", 90))
	for n in range(1, hard + 1):
		if GachaScript.rate_5star(n, banner) >= 1.0:
			return n
	return hard


func _print_histogram(hist: Dictionary, total: int, hard: int) -> void:
	print("")
	print("  5-star distribution by pity number:")
	var bucket := 2 if hard > 20 else 1
	var buckets: Dictionary = {}
	for k in hist:
		var b := (int(k) - 1) / bucket * bucket + 1
		buckets[b] = int(buckets.get(b, 0)) + int(hist[k])
	var keys: Array = buckets.keys()
	keys.sort()
	var peak := 1
	for k in keys:
		peak = maxi(peak, int(buckets[k]))
	for k in keys:
		var n := int(buckets[k])
		var bar := int(round(float(n) / float(peak) * 44.0))
		var label := ("%3d-%3d" % [int(k), int(k) + bucket - 1]) if bucket > 1 else ("%3d    " % int(k))
		print("    %s | %s %5.2f%%" % [label, "#".repeat(bar).rpad(44), float(n) / float(total) * 100.0])


# ---------------------------------------------------------------- capturing radiance

## With the toggle ON, a run of lost 50/50s must never reach 3.
func _check_capturing_radiance(banners: Array, pools: Dictionary) -> void:
	var banner = null
	for b in banners:
		if b.type == "character":
			banner = b
	if banner == null:
		return

	var gacha = GachaScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 99
	var state: Dictionary = GachaScript.new_state()
	state["pools"] = pools
	state["capturing_radiance"] = true

	var worst := 0
	var run := 0
	var done := 0
	while done < RADIANCE_PULLS:
		var n: int = mini(CHUNK, RADIANCE_PULLS - done)
		var results: Array = gacha.pull(banner, state, n, rng, false)
		for res in results:
			if res.rarity != 5:
				continue
			if res.won_5050 == 0:
				run += 1
				worst = maxi(worst, run)
			elif res.won_5050 == 1:
				run = 0
		state = results[results.size() - 1].state_after
		state["pools"] = pools
		state["capturing_radiance"] = true
		done += n
	gacha.free()

	print("")
	print("-".repeat(74))
	print("CAPTURING RADIANCE   (toggle ON, %d pulls)" % RADIANCE_PULLS)
	print("-".repeat(74))
	print("  longest run of lost 50/50s : %d   (must be <= 2)   %s" % [worst, _verdict(worst <= 2)])
	if worst > 2:
		failures.append("Capturing Radiance: %d consecutive lost 50/50s" % worst)


# ---------------------------------------------------------------- relic sim

func _simulate_relics(cfg: Dictionary, sets: Array) -> void:
	var factory = RelicScript.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED + 7

	var slots: Array = cfg["slots"]

	print("")
	print("-".repeat(74))
	print("RELIC FACTORY   (%d rolls per rarity)" % RELIC_ROLLS)
	print("-".repeat(74))

	for rarity in [5, 4]:
		var initial_counts: Dictionary = {}
		var final_counts: Dictionary = {}
		var total_rolls := 0
		for i in RELIC_ROLLS:
			var slot := String(slots[rng.randi_range(0, slots.size() - 1)])
			var set_id := String(sets[rng.randi_range(0, sets.size() - 1)])
			var relic = factory.roll_relic(cfg, set_id, slot, rarity, rng)
			initial_counts[relic.substats.size()] = int(initial_counts.get(relic.substats.size(), 0)) + 1
			factory.level_to_max(cfg, relic, rng)
			final_counts[relic.substats.size()] = int(final_counts.get(relic.substats.size(), 0)) + 1
			for s in relic.substats:
				total_rolls += (s["rolls"] as Array).size()

		print("")
		print("  %d-star  (max level %d)" % [rarity, factory.max_level(cfg, rarity)])
		print("    substat count on drop:")
		for k in _sorted_keys(initial_counts):
			print("      %d subs : %6d   %5.2f%%"
				% [int(k), int(initial_counts[k]), float(initial_counts[k]) / float(RELIC_ROLLS) * 100.0])
		print("    substat count at max level:")
		for k in _sorted_keys(final_counts):
			print("      %d subs : %6d   %5.2f%%"
				% [int(k), int(final_counts[k]), float(final_counts[k]) / float(RELIC_ROLLS) * 100.0])
		print("    average total substat rolls at max level : %.3f"
			% (float(total_rolls) / float(RELIC_ROLLS)))

		if int(final_counts.get(4, 0)) != RELIC_ROLLS:
			failures.append("relics %d-star: not every maxed relic ended with 4 substats" % rarity)
	factory.free()


func _sorted_keys(d: Dictionary) -> Array:
	var k: Array = d.keys()
	k.sort()
	return k


func _verdict(ok: bool) -> String:
	return "OK" if ok else "FAIL"
