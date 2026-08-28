class_name CharacterDef
extends RefCounted

var id: String = ""
var name: String = ""
var title: String = ""          ## optional flavour line shown under the name
var rarity: int = 4
var element: String = ""
var weapon_type: String = ""
var base_hp: float = 0.0
var base_atk: float = 0.0
var base_def: float = 0.0
var standard_pool: bool = true

static func from_dict(d: Dictionary) -> CharacterDef:
	var c := CharacterDef.new()
	c.id = String(d.get("id", ""))
	c.name = String(d.get("name", c.id))
	c.title = String(d.get("title", ""))
	c.rarity = int(d.get("rarity", 4))
	c.element = String(d.get("element", ""))
	c.weapon_type = String(d.get("weapon_type", ""))
	c.base_hp = float(d.get("base_hp", 0.0))
	c.base_atk = float(d.get("base_atk", 0.0))
	c.base_def = float(d.get("base_def", 0.0))
	c.standard_pool = bool(d.get("standard_pool", true))
	return c
