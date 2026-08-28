extends Node

## Wallet, pity state, inventory, history, settings.
## The only place gacha/relic results are written into persistent state.

signal wallet_changed()
signal inventory_changed()
signal history_changed()
signal settings_changed()

const PRIMOS_PER_FATE := 160
const HISTORY_LIMIT := 500
const PITY_TYPES := ["character", "weapon", "standard"]
const STARTING_PRIMOGEMS := 16000

# --- wallet
var primogems: int = STARTING_PRIMOGEMS
var intertwined_fate: int = 0
var acquaint_fate: int = 0
var starglitter: int = 0

# --- pity state, per banner TYPE (not per banner)
var banner_state: Dictionary = {}     ## type -> Gacha state dict

# --- inventory
var constellations: Dictionary = {}   ## character_id -> C0..C6
var refinements: Dictionary = {}      ## weapon_id -> R1..R5
var relics: Dictionary = {}           ## uid -> RelicInstance
var equipped: Dictionary = {}         ## character_id -> { slot: relic_uid }

# --- history: newest last, capped per banner type
var history: Dictionary = {}          ## type -> Array[Dictionary]

# --- settings
var settings: Dictionary = {
	"skip_animation": false,
	"capturing_radiance": false,
	"debug_buttons": false,
}

var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	reset_to_defaults()
	# Deferred so every other autoload is in the tree before the save is applied.
	SaveManager.load_game.call_deferred()


func reset_to_defaults() -> void:
	primogems = STARTING_PRIMOGEMS
	intertwined_fate = 0
	acquaint_fate = 0
	starglitter = 0
	constellations = {}
	refinements = {}
	relics = {}
	equipped = {}
	banner_state = {}
	history = {}
	for t in PITY_TYPES:
		banner_state[t] = GachaEngine.new_state()
		history[t] = []
	_sync_engine_state()


## Refresh the parts of banner_state the engine reads but PlayerData owns.
func _sync_engine_state() -> void:
	for t in PITY_TYPES:
		var s: Dictionary = banner_state[t]
		s["owned_constellations"] = constellations
		s["owned_refinements"] = refinements
		s["pools"] = Database.pools
		s["capturing_radiance"] = bool(settings.get("capturing_radiance", false))


func state_for(banner: BannerDef) -> Dictionary:
	if not banner_state.has(banner.type):
		banner_state[banner.type] = GachaEngine.new_state()
	_sync_engine_state()
	return banner_state[banner.type]


# ---------------------------------------------------------------- wallet

func fate_count(banner: BannerDef) -> int:
	return acquaint_fate if banner.currency() == "acquaint_fate" else intertwined_fate


func _add_fate(banner: BannerDef, n: int) -> void:
	if banner.currency() == "acquaint_fate":
		acquaint_fate += n
	else:
		intertwined_fate += n


## Buys just enough fates for `count`, at 160 primogems each. Returns how many were bought.
func convert_primos_to_fate(banner: BannerDef, count: int) -> int:
	var need: int = count - fate_count(banner)
	if need <= 0:
		return 0
	var affordable: int = mini(need, primogems / PRIMOS_PER_FATE)
	if affordable <= 0:
		return 0
	primogems -= affordable * PRIMOS_PER_FATE
	_add_fate(banner, affordable)
	wallet_changed.emit()
	return affordable


func can_pull(banner: BannerDef, count: int) -> bool:
	return fate_count(banner) + primogems / PRIMOS_PER_FATE >= count


func debug_add_primogems(amount: int = 10000) -> void:
	primogems += amount
	wallet_changed.emit()
	SaveManager.save_game()


# ---------------------------------------------------------------- pulling

## Spends currency, runs the pure engine, applies the result. Returns [] if unaffordable.
func do_pull(banner: BannerDef, count: int) -> Array[PullResult]:
	if not can_pull(banner, count):
		return []
	convert_primos_to_fate(banner, count)
	if fate_count(banner) < count:
		return []
	_add_fate(banner, -count)

	var results: Array[PullResult] = Gacha.pull(banner, state_for(banner), count, rng)
	_apply_results(banner, results)

	wallet_changed.emit()
	inventory_changed.emit()
	history_changed.emit()
	SaveManager.save_game()
	return results


func _apply_results(banner: BannerDef, results: Array[PullResult]) -> void:
	if results.is_empty():
		return
	var final: Dictionary = results[results.size() - 1].state_after
	var s: Dictionary = banner_state[banner.type]
	for k in ["pity5", "pity4", "guaranteed_5star", "guaranteed_4star",
			"consecutive_5050_losses", "fate_points", "epitomized_choice"]:
		if final.has(k):
			s[k] = final[k]
	constellations = final.get("owned_constellations", constellations)
	refinements = final.get("owned_refinements", refinements)
	_sync_engine_state()

	var log: Array = history[banner.type]
	for r in results:
		starglitter += r.overflow_starglitter
		log.append(r.to_dict())
	while log.size() > HISTORY_LIMIT:
		log.pop_front()


## Epitomized Path: switching the chosen weapon resets accumulated Fate Points.
func set_epitomized_choice(banner: BannerDef, weapon_id: String) -> void:
	var s: Dictionary = state_for(banner)
	if String(s.get("epitomized_choice", "")) == weapon_id:
		return
	s["epitomized_choice"] = weapon_id
	s["fate_points"] = 0
	inventory_changed.emit()
	SaveManager.save_game()


func pity_info(banner: BannerDef) -> Dictionary:
	var s: Dictionary = state_for(banner)
	return {
		"pity5": int(s.get("pity5", 0)),
		"pity4": int(s.get("pity4", 0)),
		"hard5": int(banner.r("rate5_hard_pity", 90)),
		"hard4": int(banner.r("rate4_hard_pity", 10)),
		"guaranteed_5star": bool(s.get("guaranteed_5star", false)),
		"guaranteed_4star": bool(s.get("guaranteed_4star", false)),
		"fate_points": int(s.get("fate_points", 0)),
		"epitomized_choice": String(s.get("epitomized_choice", "")),
		"next_5star_chance": GachaEngine.rate_5star(int(s.get("pity5", 0)) + 1, banner),
	}


# ---------------------------------------------------------------- relics

## Free Domain Run: 1-3 relics, entirely separate from the wish banners.
func run_domain() -> Array[RelicInstance]:
	var cfg: Dictionary = Database.relic_stats
	var slots: Array = cfg.get("slots", [])
	var set_ids: Array = Database.relic_sets.keys()
	if slots.is_empty() or set_ids.is_empty():
		return []
	var out: Array[RelicInstance] = []
	for i in rng.randi_range(1, 3):
		var set_id: String = String(set_ids[rng.randi_range(0, set_ids.size() - 1)])
		var slot: String = String(slots[rng.randi_range(0, slots.size() - 1)])
		var rarity: int = 5 if rng.randf() < 0.35 else 4
		var r: RelicInstance = RelicFactory.roll_relic(cfg, set_id, slot, rarity, rng)
		relics[r.uid] = r
		out.append(r)
	inventory_changed.emit()
	SaveManager.save_game()
	return out


func upgrade_relic(uid: String, levels: int = 4) -> void:
	if not relics.has(uid):
		return
	var r: RelicInstance = relics[uid]
	for i in levels:
		RelicFactory.level_up(Database.relic_stats, r, rng)
	inventory_changed.emit()
	SaveManager.save_game()


func toggle_lock(uid: String) -> void:
	if not relics.has(uid):
		return
	var r: RelicInstance = relics[uid]
	r.locked = not r.locked
	inventory_changed.emit()
	SaveManager.save_game()


## Returns the character id the relic was taken from, or "" if it was unequipped.
func equip_relic(character_id: String, uid: String) -> String:
	if not relics.has(uid) or not Database.characters.has(character_id):
		return ""
	var r: RelicInstance = relics[uid]
	var previous_owner: String = r.equipped_by

	if previous_owner != "" and equipped.has(previous_owner):
		(equipped[previous_owner] as Dictionary).erase(r.slot)

	if not equipped.has(character_id):
		equipped[character_id] = {}
	var slots: Dictionary = equipped[character_id]
	if slots.has(r.slot):
		var old_uid: String = String(slots[r.slot])
		if relics.has(old_uid):
			(relics[old_uid] as RelicInstance).equipped_by = ""
	slots[r.slot] = uid
	r.equipped_by = character_id

	inventory_changed.emit()
	SaveManager.save_game()
	return previous_owner


func unequip_slot(character_id: String, slot: String) -> void:
	var slots: Dictionary = equipped.get(character_id, {})
	if not slots.has(slot):
		return
	var uid: String = String(slots[slot])
	if relics.has(uid):
		(relics[uid] as RelicInstance).equipped_by = ""
	slots.erase(slot)
	inventory_changed.emit()
	SaveManager.save_game()


func equipped_relic(character_id: String, slot: String) -> RelicInstance:
	var uid: String = String((equipped.get(character_id, {}) as Dictionary).get(slot, ""))
	return relics.get(uid, null)


func equipped_relics(character_id: String) -> Array[RelicInstance]:
	var out: Array[RelicInstance] = []
	for uid in (equipped.get(character_id, {}) as Dictionary).values():
		if relics.has(uid):
			out.append(relics[uid])
	return out


func owned_character_ids() -> Array[String]:
	var out: Array[String] = []
	for id in constellations:
		if Database.characters.has(id):
			out.append(String(id))
	out.sort_custom(func(a, b): return Database.item_rarity(a) > Database.item_rarity(b))
	return out


## Full stat breakdown. `preview` swaps in a candidate relic so the UI can show a delta.
func character_stats(character_id: String, preview: RelicInstance = null) -> Dictionary:
	var c: CharacterDef = Database.characters.get(character_id, null)
	if c == null:
		return {}

	var pieces: Array[RelicInstance] = []
	var replaced_slot: String = preview.slot if preview != null else ""
	for r in equipped_relics(character_id):
		if r.slot != replaced_slot:
			pieces.append(r)
	if preview != null:
		pieces.append(preview)

	var flat: Dictionary = {}
	var set_counts: Dictionary = {}
	for r in pieces:
		set_counts[r.set_id] = int(set_counts.get(r.set_id, 0)) + 1
		var contrib: Dictionary = RelicFactory.relic_stat_totals(r)
		for k in contrib:
			flat[k] = float(flat.get(k, 0.0)) + float(contrib[k])

	var set_bonuses: Array = []
	for set_id in set_counts:
		var sd: RelicDef = Database.relic_sets.get(set_id, null)
		if sd == null:
			continue
		var n: int = int(set_counts[set_id])
		if n >= 2:
			set_bonuses.append({"set": sd.name, "pieces": 2, "bonus": sd.bonus_2pc})
			_apply_bonus(flat, sd.bonus_2pc)
		if n >= 4:
			set_bonuses.append({"set": sd.name, "pieces": 4, "bonus": sd.bonus_4pc})
			_apply_bonus(flat, sd.bonus_4pc)

	return {
		"base": {"hp": c.base_hp, "atk": c.base_atk, "def": c.base_def},
		"relic_flat": flat,
		"set_bonuses": set_bonuses,
		"totals": {
			"hp": c.base_hp * (1.0 + float(flat.get("hp_pct", 0.0))) + float(flat.get("hp_flat", 0.0)),
			"atk": c.base_atk * (1.0 + float(flat.get("atk_pct", 0.0))) + float(flat.get("atk_flat", 0.0)),
			"def": c.base_def * (1.0 + float(flat.get("def_pct", 0.0))) + float(flat.get("def_flat", 0.0)),
			"crit_rate": 0.05 + float(flat.get("crit_rate", 0.0)),
			"crit_dmg": 0.50 + float(flat.get("crit_dmg", 0.0)),
			"energy_recharge": 1.0 + float(flat.get("energy_recharge", 0.0)),
			"elemental_mastery": float(flat.get("elemental_mastery", 0.0)),
		},
	}


## Only "stat" bonuses apply mechanically; "special" ones are display-only.
func _apply_bonus(flat: Dictionary, bonus: Dictionary) -> void:
	if bonus.is_empty() or String(bonus.get("type", "")) != "stat":
		return
	var stat: String = String(bonus.get("stat", ""))
	flat[stat] = float(flat.get(stat, 0.0)) + float(bonus.get("value", 0.0))


# ---------------------------------------------------------------- settings

func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	_sync_engine_state()
	settings_changed.emit()
	SaveManager.save_game()


func get_setting(key: String, fallback: Variant = false) -> Variant:
	return settings.get(key, fallback)


# ---------------------------------------------------------------- history

func history_stats(banner_type: String) -> Dictionary:
	var log: Array = history.get(banner_type, [])
	var five := 0
	var four := 0
	var pity_sum := 0
	var flips := 0
	var wins := 0
	for e in log:
		match int(e.get("rarity", 3)):
			5:
				five += 1
				pity_sum += int(e.get("pity_at_pull", 0))
				var w: int = int(e.get("won_5050", -1))
				if w >= 0:
					flips += 1
					wins += w
			4:
				four += 1
	return {
		"total": log.size(),
		"five_star": five,
		"four_star": four,
		"avg_5star_pity": (float(pity_sum) / float(five)) if five > 0 else 0.0,
		"win_rate_5050": (float(wins) / float(flips)) if flips > 0 else 0.0,
		"flips": flips,
	}


# ---------------------------------------------------------------- serialization

func to_dict() -> Dictionary:
	var relic_data: Array = []
	for uid in relics:
		relic_data.append((relics[uid] as RelicInstance).to_dict())
	var states: Dictionary = {}
	for t in PITY_TYPES:
		var s: Dictionary = banner_state.get(t, GachaEngine.new_state())
		states[t] = {
			"pity5": int(s.get("pity5", 0)),
			"pity4": int(s.get("pity4", 0)),
			"guaranteed_5star": bool(s.get("guaranteed_5star", false)),
			"guaranteed_4star": bool(s.get("guaranteed_4star", false)),
			"consecutive_5050_losses": int(s.get("consecutive_5050_losses", 0)),
			"fate_points": int(s.get("fate_points", 0)),
			"epitomized_choice": String(s.get("epitomized_choice", "")),
		}
	return {
		"primogems": primogems,
		"intertwined_fate": intertwined_fate,
		"acquaint_fate": acquaint_fate,
		"starglitter": starglitter,
		"constellations": constellations,
		"refinements": refinements,
		"relics": relic_data,
		"equipped": equipped,
		"banner_state": states,
		"history": history,
		"settings": settings,
	}


func from_dict(d: Dictionary) -> void:
	reset_to_defaults()
	primogems = int(d.get("primogems", primogems))
	intertwined_fate = int(d.get("intertwined_fate", 0))
	acquaint_fate = int(d.get("acquaint_fate", 0))
	starglitter = int(d.get("starglitter", 0))
	constellations = (d.get("constellations", {}) as Dictionary).duplicate()
	refinements = (d.get("refinements", {}) as Dictionary).duplicate()
	equipped = (d.get("equipped", {}) as Dictionary).duplicate(true)

	relics = {}
	for rd in d.get("relics", []):
		var r := RelicInstance.from_dict(rd)
		relics[r.uid] = r

	for t in PITY_TYPES:
		var saved: Dictionary = (d.get("banner_state", {}) as Dictionary).get(t, {})
		for k in saved:
			(banner_state[t] as Dictionary)[k] = saved[k]

	var h: Dictionary = d.get("history", {})
	for t in PITY_TYPES:
		history[t] = (h.get(t, []) as Array).duplicate(true)

	for k in (d.get("settings", {}) as Dictionary):
		settings[k] = d["settings"][k]

	_prune_dangling_equips()
	_sync_engine_state()
	wallet_changed.emit()
	inventory_changed.emit()
	history_changed.emit()
	settings_changed.emit()


## A save could reference relics that no longer exist; drop those equip entries.
func _prune_dangling_equips() -> void:
	for cid in equipped.keys():
		var slots: Dictionary = equipped[cid]
		for slot in slots.keys():
			if not relics.has(String(slots[slot])):
				slots.erase(slot)
