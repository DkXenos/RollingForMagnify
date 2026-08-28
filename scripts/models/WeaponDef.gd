class_name WeaponDef
extends RefCounted

var id: String = ""
var name: String = ""
var rarity: int = 3
var weapon_type: String = ""
var base_atk: float = 0.0
var sub_stat: String = ""
var sub_value: float = 0.0
var standard_pool: bool = true

static func from_dict(d: Dictionary) -> WeaponDef:
	var w := WeaponDef.new()
	w.id = String(d.get("id", ""))
	w.name = String(d.get("name", w.id))
	w.rarity = int(d.get("rarity", 3))
	w.weapon_type = String(d.get("weapon_type", ""))
	w.base_atk = float(d.get("base_atk", 0.0))
	w.sub_stat = String(d.get("sub_stat", ""))
	w.sub_value = float(d.get("sub_value", 0.0))
	w.standard_pool = bool(d.get("standard_pool", true))
	return w

## Refinement R1..R5 scales the weapon's secondary stat.
func sub_value_at_refinement(refinement: int) -> float:
	var r: int = clampi(refinement, 1, 5)
	return sub_value * (1.0 + 0.25 * float(r - 1))
