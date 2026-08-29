extends SceneTree

## Lists every art slot the game will look for and whether it is filled yet.
##   godot --headless --script tools/asset_report.gd
##
## Nothing here is required to run the game - every missing file falls back to a
## generated placeholder. This is just a checklist for filling in the template.

const ANIM_TIERS := [3, 4, 5]
const ELEMENTS := ["pyro", "hydro", "anemo", "electro", "dendro", "cryo", "geo"]
const WEAPON_TYPES := ["sword", "claymore", "polearm", "bow", "catalyst"]

var _have := 0
var _want := 0


func _initialize() -> void:
	print("=".repeat(70))
	print("ASSET REPORT - every path the game looks for")
	print("=".repeat(70))

	var chars: Array = _json("characters.json").get("characters", [])
	var weapons: Array = _json("weapons.json").get("weapons", [])
	var banners: Array = _json("banners.json").get("banners", [])

	_section("Character portraits      assets/characters/{id}.png")
	for c in chars:
		_check("assets/characters/%s.png" % c["id"], String(c["name"]))

	# Every pulled item gets a splash reveal, weapons included.
	_section("Splash art               assets/splash/{id}.png")
	for c in chars:
		_check("assets/splash/%s.png" % c["id"], String(c["name"]))
	for w in weapons:
		_check("assets/splash/%s.png" % w["id"], String(w["name"]))

	_section("Weapon icons             assets/relics/{id}.png")
	for w in weapons:
		_check("assets/relics/%s.png" % w["id"], String(w["name"]))

	_section("Banner key art           assets/banners/{banner_id}.png")
	for b in banners:
		_check("assets/banners/%s.png" % b["id"], String(b["name"]))

	_section("Element icons            assets/ui/element_{element}.png")
	for e in ELEMENTS:
		_check("assets/ui/element_%s.png" % e, String(e).capitalize())

	_section("Weapon type icons        assets/ui/weapon_{type}.png")
	for t in WEAPON_TYPES:
		_check("assets/ui/weapon_%s.png" % t, String(t).capitalize())

	_section("Meteor cutscene frames   assets/animations/meteor_{n}star/*.png")
	for tier in ANIM_TIERS:
		var dir := "assets/animations/meteor_%dstar" % tier
		var n := _count_frames(dir)
		_want += 1
		if n > 0:
			_have += 1
		print("  %s  %-44s %s" % ["[x]" if n > 0 else "[ ]", dir + "/",
			("%d frames" % n) if n > 0 else "empty - procedural placeholder used"])

	print("")
	print("=".repeat(70))
	print("%d / %d art slots filled. Every empty slot falls back to a placeholder." % [_have, _want])
	print("=".repeat(70))
	quit(0)


func _section(title: String) -> void:
	print("")
	print("-- %s" % title)


func _check(path: String, label: String) -> void:
	_want += 1
	var ok: bool = FileAccess.file_exists("res://" + path)
	if ok:
		_have += 1
	print("  %s  %-44s %s" % ["[x]" if ok else "[ ]", path, label])


func _count_frames(dir_path: String) -> int:
	var dir := DirAccess.open("res://" + dir_path)
	if dir == null:
		return 0
	var seen: Array[String] = []
	for f in dir.get_files():
		var clean: String = f.trim_suffix(".import")
		if clean.get_extension().to_lower() in ["png", "webp", "jpg", "jpeg"]:
			if not seen.has(clean):
				seen.append(clean)
	return seen.size()


func _json(name: String) -> Dictionary:
	var path := "res://data/%s" % name
	if not FileAccess.file_exists(path):
		return {}
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if typeof(v) == TYPE_DICTIONARY else {}
