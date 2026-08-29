extends Node

## Loads and validates every data/*.json at boot, then exposes lookups + pools.
## Also owns placeholder art so the game is coherent with zero image files present.

const DATA_DIR := "res://data/"

const RARITY_COLORS := {
	5: Color("#e0b06a"),
	4: Color("#a97fd0"),
	3: Color("#5f8fc4"),
}

## Presentation only - the element strings themselves come from characters.json.
const ELEMENT_COLORS := {
	"pyro": Color("#ff7a4d"),
	"hydro": Color("#4fc3f7"),
	"anemo": Color("#74d3ae"),
	"electro": Color("#b07fe0"),
	"dendro": Color("#9bd44a"),
	"cryo": Color("#9fe4f0"),
	"geo": Color("#e0b750"),
}
const ELEMENT_FALLBACK := Color("#9aa3b2")

var characters: Dictionary = {}      ## id -> CharacterDef
var weapons: Dictionary = {}         ## id -> WeaponDef
var relic_sets: Dictionary = {}      ## id -> RelicDef
var relic_stats: Dictionary = {}     ## raw relic_stats.json
var banners: Array[BannerDef] = []
var banner_types: Dictionary = {}    ## type -> rates dict

var pools: Dictionary = {}           ## injected into Gacha state
var load_errors: Array[String] = []

var _placeholder_cache: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	load_errors.clear()
	var chars_raw: Dictionary = _read_json("characters.json")
	var weapons_raw: Dictionary = _read_json("weapons.json")
	var sets_raw: Dictionary = _read_json("relic_sets.json")
	relic_stats = _read_json("relic_stats.json")
	var banners_raw: Dictionary = _read_json("banners.json")

	characters.clear()
	for d in chars_raw.get("characters", []):
		var c := CharacterDef.from_dict(d)
		if c.id == "":
			load_errors.append("character with empty id")
			continue
		if characters.has(c.id):
			load_errors.append("duplicate character id: %s" % c.id)
		characters[c.id] = c

	weapons.clear()
	for d in weapons_raw.get("weapons", []):
		var w := WeaponDef.from_dict(d)
		if w.id == "":
			load_errors.append("weapon with empty id")
			continue
		if weapons.has(w.id):
			load_errors.append("duplicate weapon id: %s" % w.id)
		weapons[w.id] = w

	relic_sets.clear()
	for d in sets_raw.get("sets", []):
		var s := RelicDef.from_dict(d)
		if s.id == "":
			load_errors.append("relic set with empty id")
			continue
		relic_sets[s.id] = s

	banner_types = banners_raw.get("banner_types", {})
	banners.clear()
	for d in banners_raw.get("banners", []):
		var t: String = String(d.get("type", ""))
		if not banner_types.has(t):
			load_errors.append("banner %s has unknown type '%s'" % [d.get("id", "?"), t])
			continue
		banners.append(BannerDef.from_dict(d, banner_types[t]))

	_validate_relic_stats()
	_validate_banner_references()
	_build_pools()

	for e in load_errors:
		push_error("[Database] %s" % e)


func _read_json(filename: String) -> Dictionary:
	var path: String = DATA_DIR + filename
	if not FileAccess.file_exists(path):
		load_errors.append("missing data file: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		load_errors.append("%s is not a JSON object" % filename)
		return {}
	return parsed


func _validate_relic_stats() -> void:
	for key in ["slots", "main_stat_pools", "main_stat_max", "substat_pool",
			"substat_max_roll", "roll_tiers", "initial_substats", "max_level"]:
		if not relic_stats.has(key):
			load_errors.append("relic_stats.json missing '%s'" % key)
	if relic_stats.has("main_stat_pools"):
		for slot in relic_stats.get("slots", []):
			if not (relic_stats["main_stat_pools"] as Dictionary).has(slot):
				load_errors.append("relic_stats.json: no main_stat_pool for slot '%s'" % slot)


func _validate_banner_references() -> void:
	for b in banners:
		for id in b.featured_5star:
			if not (characters.has(id) or weapons.has(id)):
				load_errors.append("banner %s: unknown featured 5-star '%s'" % [b.id, id])
		for id in b.featured_4star:
			if not (characters.has(id) or weapons.has(id)):
				load_errors.append("banner %s: unknown featured 4-star '%s'" % [b.id, id])
		if b.type == "character" and b.featured_5star.is_empty():
			load_errors.append("banner %s: character banner needs a featured 5-star" % b.id)
		if b.type == "weapon" and b.featured_5star.size() != 2:
			load_errors.append("banner %s: weapon banner needs exactly 2 featured 5-stars" % b.id)


func _build_pools() -> void:
	var std5_char: Array[String] = []
	var std4_char: Array[String] = []
	var std5_weapon: Array[String] = []
	var std4_weapon: Array[String] = []
	var r3: Array[String] = []
	var item_kind: Dictionary = {}

	for id in characters:
		var c: CharacterDef = characters[id]
		item_kind[id] = "character"
		if not c.standard_pool:
			continue
		if c.rarity == 5:
			std5_char.append(id)
		elif c.rarity == 4:
			std4_char.append(id)
		elif c.rarity == 3:
			r3.append(id)

	for id in weapons:
		var w: WeaponDef = weapons[id]
		item_kind[id] = "weapon"
		if w.rarity == 3:
			r3.append(id)
			continue
		if not w.standard_pool:
			continue
		if w.rarity == 5:
			std5_weapon.append(id)
		elif w.rarity == 4:
			std4_weapon.append(id)

	std5_char.sort()
	std4_char.sort()
	std5_weapon.sort()
	std4_weapon.sort()
	r3.sort()

	if std5_char.is_empty():
		load_errors.append("standard 5-star character pool is empty")
	if r3.is_empty():
		load_errors.append("3-star pool is empty")

	pools = {
		"std5_char": std5_char,
		"std4_char": std4_char,
		"std5_weapon": std5_weapon,
		"std4_weapon": std4_weapon,
		"r3": r3,
		"item_kind": item_kind,
	}


# ---------------------------------------------------------------- lookups

func get_banner(id: String) -> BannerDef:
	for b in banners:
		if b.id == id:
			return b
	return null


func banners_of_type(t: String) -> Array[BannerDef]:
	var out: Array[BannerDef] = []
	for b in banners:
		if b.type == t:
			out.append(b)
	return out


func item_kind(id: String) -> String:
	if characters.has(id):
		return "character"
	if weapons.has(id):
		return "weapon"
	return "unknown"


func item_name(id: String) -> String:
	if characters.has(id):
		return (characters[id] as CharacterDef).name
	if weapons.has(id):
		return (weapons[id] as WeaponDef).name
	return id


func item_rarity(id: String) -> int:
	if characters.has(id):
		return (characters[id] as CharacterDef).rarity
	if weapons.has(id):
		return (weapons[id] as WeaponDef).rarity
	return 3


## Optional flavour line under the name; add "title" to a character in characters.json.
func item_title(id: String) -> String:
	if characters.has(id):
		return (characters[id] as CharacterDef).title
	return ""


func item_subtitle(id: String) -> String:
	if characters.has(id):
		var c: CharacterDef = characters[id]
		return "%s / %s" % [c.element.capitalize(), c.weapon_type.capitalize()]
	if weapons.has(id):
		return (weapons[id] as WeaponDef).weapon_type.capitalize()
	return ""


func rarity_color(rarity: int) -> Color:
	return RARITY_COLORS.get(rarity, RARITY_COLORS[3])


func element_color(element: String) -> Color:
	return ELEMENT_COLORS.get(element, ELEMENT_FALLBACK)


func item_element(id: String) -> String:
	if characters.has(id):
		return (characters[id] as CharacterDef).element
	return ""


func item_weapon_type(id: String) -> String:
	if characters.has(id):
		return (characters[id] as CharacterDef).weapon_type
	if weapons.has(id):
		return (weapons[id] as WeaponDef).weapon_type
	return ""


## Category label shown under the splash art, Genshin-style.
func item_category(id: String) -> String:
	if characters.has(id):
		var c: CharacterDef = characters[id]
		return "%s  -  %s" % [c.element.capitalize(), c.weapon_type.capitalize()]
	if weapons.has(id):
		return (weapons[id] as WeaponDef).weapon_type.capitalize()
	return ""


func relic_set_name(set_id: String) -> String:
	if relic_sets.has(set_id):
		return (relic_sets[set_id] as RelicDef).name
	return set_id


func stat_display_name(stat: String) -> String:
	return String((relic_stats.get("stat_names", {}) as Dictionary).get(stat, stat))


func is_percent_stat(stat: String) -> bool:
	return (relic_stats.get("percent_stats", []) as Array).has(stat)


func format_stat(stat: String, value: float) -> String:
	if is_percent_stat(stat):
		return "%.1f%%" % (value * 100.0)
	return "%.0f" % value


func bonus_text(bonus: Dictionary) -> String:
	if bonus.is_empty():
		return "-"
	if String(bonus.get("type", "")) == "special":
		return String(bonus.get("text", ""))
	var stat: String = String(bonus.get("stat", ""))
	return "%s +%s" % [stat_display_name(stat), format_stat(stat, float(bonus.get("value", 0.0)))]


# ---------------------------------------------------------------- art

## Real texture if assets/<subdir>/<id>.png exists, else a deterministic
## placeholder gradient seeded by hashing the id.
func item_texture(id: String, subdir: String = "characters") -> Texture2D:
	var real: Texture2D = real_item_texture(id, subdir)
	return real if real != null else placeholder_texture(id)


## The artist-supplied icon, or null when that slot is still empty.
func real_item_texture(id: String, subdir: String = "characters") -> Texture2D:
	var path: String = "res://assets/%s/%s.png" % [subdir, id]
	if ResourceLoader.exists(path):
		var tex: Variant = ResourceLoader.load(path)
		if tex is Texture2D:
			return tex
	return null


## Full-bleed splash art for the reveal screen. Drop assets/splash/{id}.png to
## replace the generated placeholder.
func splash_texture(id: String) -> Texture2D:
	var real: Texture2D = real_splash(id)
	return real if real != null else placeholder_splash(id)


## The artist-supplied splash, or null when the slot is still empty.
func real_splash(id: String) -> Texture2D:
	var path: String = "res://assets/splash/%s.png" % id
	if ResourceLoader.exists(path):
		var tex: Variant = ResourceLoader.load(path)
		if tex is Texture2D:
			return tex
	return null


func has_splash_art(id: String) -> bool:
	return real_splash(id) != null


## Portrait-shaped gradient tinted by the character element (or the id hash for
## weapons), so every item reads as distinct with zero image files present.
func placeholder_splash(id: String) -> Texture2D:
	var key: String = "splash:" + id
	if _placeholder_cache.has(key):
		return _placeholder_cache[key]

	var h: int = absi(id.hash())
	var tint: Color = element_color(item_element(id))
	if item_element(id) == "":
		tint = Color.from_hsv(float(h % 1000) / 1000.0, 0.45, 0.6)
	var rare: Color = rarity_color(item_rarity(id))

	# Vertical ramp: rarity tint up top, element tint through the middle, near
	# black at the base so caption text always has something dark to sit on.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.62, 1.0])
	grad.colors = PackedColorArray([
		rare.lerp(Color.BLACK, 0.55),
		tint.lerp(Color.BLACK, 0.35),
		tint.lerp(Color.BLACK, 0.68),
		Color(0.02, 0.02, 0.035),
	])

	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 768
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0.30, 0.0)
	tex.fill_to = Vector2(0.70, 1.0)
	_placeholder_cache[key] = tex
	return tex


## Banner key art: assets/banners/{banner_id}.png, or null when not supplied yet.
func real_banner_art(banner_id: String) -> Texture2D:
	var path: String = "res://assets/banners/%s.png" % banner_id
	if ResourceLoader.exists(path):
		var tex: Variant = ResourceLoader.load(path)
		if tex is Texture2D:
			return tex
	return null


## Optional UI icons: assets/ui/element_{element}.png, assets/ui/weapon_{type}.png.
## Returns null when absent so callers can draw a generated badge instead.
func ui_icon(name: String) -> Texture2D:
	var path: String = "res://assets/ui/%s.png" % name
	if ResourceLoader.exists(path):
		var tex: Variant = ResourceLoader.load(path)
		if tex is Texture2D:
			return tex
	return null


func placeholder_texture(id: String) -> Texture2D:
	if _placeholder_cache.has(id):
		return _placeholder_cache[id]
	var h: int = absi(id.hash())
	var hue: float = float(h % 1000) / 1000.0
	var grad := Gradient.new()
	grad.set_color(0, Color.from_hsv(hue, 0.45, 0.34))
	grad.set_color(1, Color.from_hsv(fmod(hue + 0.18, 1.0), 0.55, 0.16))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 1)
	_placeholder_cache[id] = tex
	return tex
