class_name RelicDef
extends RefCounted

## A relic *set* definition. Individual rolled pieces are RelicInstance.

var id: String = ""
var name: String = ""
var rarities: Array[int] = []
var bonus_2pc: Dictionary = {}
var bonus_4pc: Dictionary = {}

static func from_dict(d: Dictionary) -> RelicDef:
	var s := RelicDef.new()
	s.id = String(d.get("id", ""))
	s.name = String(d.get("name", s.id))
	var rs: Array[int] = []
	for r in d.get("rarities", [4, 5]):
		rs.append(int(r))
	s.rarities = rs
	s.bonus_2pc = d.get("bonus_2pc", {})
	s.bonus_4pc = d.get("bonus_4pc", {})
	return s
