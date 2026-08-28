class_name BannerDef
extends RefCounted

var id: String = ""
var name: String = ""
var type: String = "character"        ## character | weapon | standard - also the pity key
var featured_5star: Array[String] = []
var featured_4star: Array[String] = []
var rates: Dictionary = {}            ## merged in from banners.json -> banner_types[type]

static func from_dict(d: Dictionary, type_rates: Dictionary) -> BannerDef:
	var b := BannerDef.new()
	b.id = String(d.get("id", ""))
	b.name = String(d.get("name", b.id))
	b.type = String(d.get("type", "character"))
	var f5: Array[String] = []
	for x in d.get("featured_5star", []):
		f5.append(String(x))
	b.featured_5star = f5
	var f4: Array[String] = []
	for x in d.get("featured_4star", []):
		f4.append(String(x))
	b.featured_4star = f4
	b.rates = type_rates.duplicate(true)
	return b

func r(key: String, fallback: Variant = 0.0) -> Variant:
	return rates.get(key, fallback)

func currency() -> String:
	return String(rates.get("currency", "intertwined_fate"))
