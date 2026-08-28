class_name PullResult
extends RefCounted

var item_id: String = ""
var item_kind: String = "character"   ## character | weapon
var rarity: int = 3
var is_new: bool = false
var constellation_after: int = -1     ## C0..C6 for characters, R1..R5 for weapons
var overflow_starglitter: int = 0     ## awarded past C6 / R5
var won_5050: int = -1                ## -1 = not a coin flip, 0 = lost, 1 = won
var pity_at_pull: int = 0             ## 5-star pity counter at the moment of this pull
var pity4_at_pull: int = 0
var banner_id: String = ""
var banner_type: String = "character"
var was_featured: bool = false
var fate_points_after: int = 0
## Full engine state snapshot. The caller applies the LAST result's snapshot.
var state_after: Dictionary = {}

func to_dict() -> Dictionary:
	return {
		"item_id": item_id, "item_kind": item_kind, "rarity": rarity, "is_new": is_new,
		"constellation_after": constellation_after, "overflow_starglitter": overflow_starglitter,
		"won_5050": won_5050, "pity_at_pull": pity_at_pull, "pity4_at_pull": pity4_at_pull,
		"banner_id": banner_id, "banner_type": banner_type, "was_featured": was_featured,
		"fate_points_after": fate_points_after,
	}

static func from_dict(d: Dictionary) -> PullResult:
	var p := PullResult.new()
	p.item_id = String(d.get("item_id", ""))
	p.item_kind = String(d.get("item_kind", "character"))
	p.rarity = int(d.get("rarity", 3))
	p.is_new = bool(d.get("is_new", false))
	p.constellation_after = int(d.get("constellation_after", -1))
	p.overflow_starglitter = int(d.get("overflow_starglitter", 0))
	p.won_5050 = int(d.get("won_5050", -1))
	p.pity_at_pull = int(d.get("pity_at_pull", 0))
	p.pity4_at_pull = int(d.get("pity4_at_pull", 0))
	p.banner_id = String(d.get("banner_id", ""))
	p.banner_type = String(d.get("banner_type", "character"))
	p.was_featured = bool(d.get("was_featured", false))
	p.fate_points_after = int(d.get("fate_points_after", 0))
	return p
