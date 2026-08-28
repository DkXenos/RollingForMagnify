class_name RelicInstance
extends RefCounted

var uid: String = ""
var set_id: String = ""
var slot: String = "flower"
var rarity: int = 5
var level: int = 0
var main_stat: String = ""
var main_value: float = 0.0
## Each entry: { "stat": String, "value": float, "rolls": Array[float] }
var substats: Array = []
var locked: bool = false
var equipped_by: String = ""          ## character id, "" when unequipped

func max_level() -> int:
	return 20 if rarity == 5 else 16

## Simple quality score used for inventory sorting.
func crit_value() -> float:
	var cr := 0.0
	var cd := 0.0
	for s in substats:
		if s["stat"] == "crit_rate":
			cr += float(s["value"])
		elif s["stat"] == "crit_dmg":
			cd += float(s["value"])
	if main_stat == "crit_rate":
		cr += main_value
	elif main_stat == "crit_dmg":
		cd += main_value
	return cr * 2.0 + cd

func to_dict() -> Dictionary:
	return {
		"uid": uid, "set_id": set_id, "slot": slot, "rarity": rarity,
		"level": level, "main_stat": main_stat, "main_value": main_value,
		"substats": substats.duplicate(true),
		"locked": locked, "equipped_by": equipped_by,
	}

static func from_dict(d: Dictionary) -> RelicInstance:
	var r := RelicInstance.new()
	r.uid = String(d.get("uid", ""))
	r.set_id = String(d.get("set_id", ""))
	r.slot = String(d.get("slot", "flower"))
	r.rarity = int(d.get("rarity", 5))
	r.level = int(d.get("level", 0))
	r.main_stat = String(d.get("main_stat", ""))
	r.main_value = float(d.get("main_value", 0.0))
	r.substats = (d.get("substats", []) as Array).duplicate(true)
	r.locked = bool(d.get("locked", false))
	r.equipped_by = String(d.get("equipped_by", ""))
	return r

func duplicate_relic() -> RelicInstance:
	return RelicInstance.from_dict(to_dict())
