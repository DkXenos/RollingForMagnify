extends Control

## The wish "meteor" cutscene, played once per wish batch before the reveals.
##
## Three variants, chosen by the best rarity in the batch: 3-star, 4-star,
## 5-star. Each gets its own colour, speed, trail length and flare.
##
## ART DROP-IN: put numbered frames in
##     assets/animations/meteor_3star/   (also _4star / _5star)
## named anything that sorts in playback order, e.g. frame_00.png, frame_01.png.
## When a folder has frames they are used verbatim; when it is empty a
## procedural placeholder is generated so the sequence always plays.

signal finished()

const FRAME_SIZE := 128
const PLACEHOLDER_FRAMES := 12

## Per-rarity staging. Tune freely - this is presentation only.
const VARIANTS := {
	3: {"fps": 14.0, "travel": 0.85, "hold": 0.15, "trail": 4,  "flare": 0.30, "scale": 0.85},
	4: {"fps": 16.0, "travel": 1.05, "hold": 0.30, "trail": 7,  "flare": 0.55, "scale": 1.10},
	5: {"fps": 18.0, "travel": 1.45, "hold": 0.60, "trail": 11, "flare": 0.95, "scale": 1.45},
}

static var _frames_cache: Dictionary = {}

var rarity: int = 3

var _sky: ColorRect
var _flash: ColorRect
var _meteor: AnimatedSprite2D
var _trail: Array[Sprite2D] = []
var _tween: Tween
var _done: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	_play()


func _build() -> void:
	var tint: Color = Database.rarity_color(rarity)

	_sky = ColorRect.new()
	_sky.color = Color(0.02, 0.02, 0.04, 1.0)
	_sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sky)

	var v: Dictionary = VARIANTS.get(rarity, VARIANTS[3])

	# Trail: a row of fading afterimages that lag behind the meteor.
	for i in int(v["trail"]):
		var s := Sprite2D.new()
		s.texture = _glow_texture(tint)
		s.modulate = Color(tint.r, tint.g, tint.b, 0.42 * (1.0 - float(i) / float(v["trail"])))
		s.scale = Vector2.ONE * float(v["scale"]) * (1.0 - 0.05 * float(i))
		add_child(s)
		_trail.append(s)

	_meteor = AnimatedSprite2D.new()
	_meteor.sprite_frames = _sprite_frames_for(rarity, tint)
	_meteor.animation = "meteor"
	_meteor.scale = Vector2.ONE * float(v["scale"])
	add_child(_meteor)

	_flash = ColorRect.new()
	_flash.color = Color(tint.r, tint.g, tint.b, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)

	# Full-rect label with bottom-centre alignment: anchors alone are unreliable
	# here because the cutscene has no size yet when this runs.
	var hint := UITheme.muted("click to skip", 12)
	hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)


func _play() -> void:
	var v: Dictionary = VARIANTS.get(rarity, VARIANTS[3])
	_meteor.play("meteor")

	# Diagonal descent from just off the top-right corner into the centre. Ease
	# OUT, not IN: the meteor must be on screen for most of the flight, and it
	# decelerates into the impact rather than crawling before it.
	var vp: Vector2 = get_viewport_rect().size
	var start := Vector2(vp.x * 1.05, -vp.y * 0.08)
	var mid := Vector2(vp.x * 0.5, vp.y * 0.48)
	_set_positions(start)

	_tween = create_tween()
	_tween.tween_method(_set_positions, start, mid, float(v["travel"]))\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_flash, "color:a", float(v["flare"]), 0.12)
	_tween.tween_property(_meteor, "modulate:a", 0.0, 0.18)
	_tween.tween_property(_flash, "color:a", 0.0, float(v["hold"]))
	_tween.tween_callback(_finish)


## Trail segments follow the head with a fixed lag, so one call moves everything.
func _set_positions(head: Vector2) -> void:
	_meteor.position = head
	var vp: Vector2 = get_viewport_rect().size
	var back := Vector2(vp.x * 0.055, -vp.y * 0.045)
	for i in _trail.size():
		_trail[i].position = head + back * float(i + 1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_tween):
		_tween.kill()
	finished.emit()


# ---------------------------------------------------------------- frames

func _sprite_frames_for(r: int, tint: Color) -> SpriteFrames:
	if _frames_cache.has(r):
		return _frames_cache[r]

	var sf := SpriteFrames.new()
	sf.add_animation("meteor")
	sf.set_animation_loop("meteor", true)
	sf.set_animation_speed("meteor", float(VARIANTS.get(r, VARIANTS[3])["fps"]))

	var textures: Array[Texture2D] = _load_frame_folder("meteor_%dstar" % r)
	if textures.is_empty():
		textures = _placeholder_frames(tint)
	for t in textures:
		sf.add_frame("meteor", t)

	_frames_cache[r] = sf
	return sf


## Any PNG in the folder, played in filename order.
func _load_frame_folder(folder: String) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	var path := "res://assets/animations/%s" % folder
	var dir := DirAccess.open(path)
	if dir == null:
		return out
	var names: Array[String] = []
	for f in dir.get_files():
		var clean: String = f.trim_suffix(".import")
		if clean.get_extension().to_lower() in ["png", "webp", "jpg", "jpeg"]:
			if not names.has(clean):
				names.append(clean)
	names.sort()
	for n in names:
		var tex: Variant = ResourceLoader.load("%s/%s" % [path, n])
		if tex is Texture2D:
			out.append(tex)
	return out


## Procedural stand-in: a radial glow that pulses and flickers, tinted by rarity.
func _placeholder_frames(tint: Color) -> Array[Texture2D]:
	var out: Array[Texture2D] = []
	for i in PLACEHOLDER_FRAMES:
		var t: float = float(i) / float(PLACEHOLDER_FRAMES)
		out.append(_glow_texture(tint, 0.80 + 0.20 * sin(t * TAU), 0.85 + 0.15 * cos(t * TAU * 2.0)))
	return out


func _glow_texture(tint: Color, radius_scale: float = 1.0, intensity: float = 1.0) -> Texture2D:
	var key := "%s|%.3f|%.3f" % [tint.to_html(false), radius_scale, intensity]
	if _frames_cache.has(key):
		return _frames_cache[key]

	var img := Image.create_empty(FRAME_SIZE, FRAME_SIZE, false, Image.FORMAT_RGBA8)
	var centre := float(FRAME_SIZE) * 0.5
	var radius: float = centre * radius_scale
	for y in FRAME_SIZE:
		for x in FRAME_SIZE:
			var d: float = Vector2(float(x) - centre, float(y) - centre).length()
			if d >= radius:
				continue
			# Quadratic falloff with a hot white core.
			var falloff: float = pow(1.0 - d / radius, 2.2) * intensity
			var core: float = pow(clampf(1.0 - d / (radius * 0.34), 0.0, 1.0), 1.6)
			var c: Color = tint.lerp(Color.WHITE, core)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(falloff, 0.0, 1.0)))

	var tex := ImageTexture.create_from_image(img)
	_frames_cache[key] = tex
	return tex
