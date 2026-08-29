class_name UITheme
extends RefCounted

## Shared colours and small widget factories. Everything uses Control nodes with
## anchors and containers - no absolute pixel positions anywhere.

const BG := Color("#16181d")
const PANEL := Color("#1e2129")
const PANEL_HI := Color("#262a34")
const LINE := Color("#333846")
const TEXT := Color("#d9dde5")
const MUTED := Color("#8a91a0")
const ACCENT := Color("#6fa8dc")
const GOOD := Color("#7fc98a")
const BAD := Color("#d97f7f")

const PAD := 12


static func panel_style(bg: Color = PANEL, border: Color = LINE, border_width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_border_width_all(border_width)
	sb.border_color = border
	sb.set_corner_radius_all(6)
	sb.content_margin_left = PAD
	sb.content_margin_right = PAD
	sb.content_margin_top = PAD
	sb.content_margin_bottom = PAD
	return sb


static func make_panel(bg: Color = PANEL, border: Color = LINE, border_width: int = 1) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_style(bg, border, border_width))
	return p


## A panel whose border colour encodes rarity.
static func rarity_panel(rarity: int) -> PanelContainer:
	return make_panel(PANEL, Database.rarity_color(rarity), 2)


static func label(text: String, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func heading(text: String, size: int = 22) -> Label:
	return label(text, size, TEXT)


static func muted(text: String, size: int = 12) -> Label:
	return label(text, size, MUTED)


static func button(text: String, min_width: int = 0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.x = min_width
	b.focus_mode = Control.FOCUS_NONE
	return b


static func hsep() -> HSeparator:
	return HSeparator.new()


static func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


static func vbox(separation: int = 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", separation)
	return v


static func hbox(separation: int = 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", separation)
	return h


static func scroll(child: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s


## Portrait for an item, falling back to a generated gradient with the name on top.
static func item_portrait(item_id: String, px: int, subdir: String = "characters") -> Control:
	var rarity: int = Database.item_rarity(item_id)
	var frame := rarity_panel(rarity)
	frame.custom_minimum_size = Vector2(px, px)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.add_child(stack)

	# The gradient is always the ground, so transparent icons sit on something.
	var ground := TextureRect.new()
	ground.texture = Database.placeholder_texture(item_id)
	ground.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ground.stretch_mode = TextureRect.STRETCH_SCALE
	ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.add_child(ground)

	# Real art is fitted inside rather than stretched, so an icon that is not
	# perfectly square is never distorted.
	var real: Texture2D = Database.real_item_texture(item_id, subdir)
	if real != null:
		var art := TextureRect.new()
		art.texture = real
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(art)

	# Below ~64px there is no room for a legible caption, so the tile is just the
	# gradient and its rarity border.
	if px >= 64:
		var name_label := Label.new()
		name_label.text = Database.item_name(item_id)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.add_theme_font_size_override("font_size", clampi(px / 10, 10, 16))
		name_label.add_theme_color_override("font_color", TEXT)
		name_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		name_label.add_theme_constant_override("shadow_outline_size", 3)
		name_label.set_anchors_preset(Control.PRESET_FULL_RECT)
		stack.add_child(name_label)

	return frame


static func stars(rarity: int) -> Label:
	return label("*".repeat(rarity), 13, Database.rarity_color(rarity))


## A row of star glyphs sized for the reveal screen.
static func star_row(rarity: int, size: int = 26) -> Label:
	var l := label(" ".join(_star_glyphs(rarity)), size, Database.rarity_color(rarity))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_outline_size", 4)
	return l


static func _star_glyphs(rarity: int) -> Array:
	var out: Array = []
	for i in rarity:
		out.append("*")
	return out


## Element / weapon-type chip. Uses assets/ui/{icon_name}.png when present,
## otherwise draws a generated coloured dot so the layout is never empty.
##
## `prominent` chips are the item's defining trait - the element for a character,
## the weapon type for a weapon. Everything else is drawn as a quiet secondary.
static func badge(text: String, color: Color, icon_name: String = "", prominent: bool = true) -> Control:
	var font_size: int = 15 if prominent else 12
	var icon_px: int = 20 if prominent else 14
	var pad: int = 12 if prominent else 8

	var chip := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.55 if prominent else 0.35)
	sb.set_border_width_all(2 if prominent else 1)
	sb.border_color = color if prominent else Color(color.r, color.g, color.b, 0.5)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = pad
	sb.content_margin_right = pad + 2
	sb.content_margin_top = 4 if prominent else 2
	sb.content_margin_bottom = 4 if prominent else 2
	chip.add_theme_stylebox_override("panel", sb)
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var row := hbox(6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	chip.add_child(row)

	var icon: Texture2D = Database.ui_icon(icon_name) if icon_name != "" else null
	if icon != null:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.custom_minimum_size = Vector2(icon_px, icon_px)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(tr)
	else:
		row.add_child(_dot(color, icon_px - 4))

	row.add_child(label(text, font_size, color))
	return chip


static func _dot(color: Color, px: int) -> Control:
	var c := ColorRect.new()
	c.color = color
	c.custom_minimum_size = Vector2(px, px)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


## Category chips for one item.
##
## A CHARACTER leads with its element (coloured, prominent) and carries its
## weapon type as a quiet secondary chip.
## A WEAPON has no element at all - its weapon type IS its identity, so that
## chip is the prominent one, tinted by rarity.
static func item_badges(item_id: String) -> Control:
	var row := hbox(8)
	var element: String = Database.item_element(item_id)
	var wtype: String = Database.item_weapon_type(item_id)

	if element != "":
		row.add_child(badge(element.capitalize(), Database.element_color(element),
			"element_" + element, true))
		if wtype != "":
			row.add_child(badge(wtype.capitalize(), MUTED, "weapon_" + wtype, false))
	elif wtype != "":
		row.add_child(badge(wtype.capitalize(),
			Database.rarity_color(Database.item_rarity(item_id)),
			"weapon_" + wtype, true))
	return row


## The reveal backdrop for one item.
##
## The element-tinted gradient is always the ground. Real art is then drawn on
## top scaled to FIT INSIDE the frame, so a square or portrait character is shown
## whole rather than cropped through the middle - the reveal frame is landscape
## (about 1.96:1) and character art almost never is. Any aspect ratio is safe.
##
## ART DROP-IN: assets/splash/{item_id}.png. Until that exists the item name is
## drawn as a large translucent wordmark instead, so the screen still reads as
## finished.
static func splash(item_id: String) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)

	# Ground: a plain gradient, so it stretches without any aspect to preserve.
	var backdrop := TextureRect.new()
	backdrop.texture = Database.placeholder_splash(item_id)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(backdrop)

	var art: Texture2D = Database.real_splash(item_id)
	if art != null:
		var tr := TextureRect.new()
		tr.texture = art
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(tr)
	else:
		root.add_child(_wordmark(item_id))
	return root


## Big translucent name, centred - the stand-in for missing splash art.
static func _wordmark(item_id: String) -> Control:
	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)

	var col := vbox(2)
	col.alignment = BoxContainer.ALIGNMENT_CENTER

	var rare: Color = Database.rarity_color(Database.item_rarity(item_id))
	var mark := label(Database.item_name(item_id).to_upper(), 84,
		Color(rare.r, rare.g, rare.b, 0.30))
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(mark)

	var sub := label(Database.item_category(item_id).to_upper(), 16,
		Color(1, 1, 1, 0.24))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(sub)

	centre.add_child(col)
	return centre


## A strong gradient band occupying the bottom `coverage` fraction of the parent,
## fading from transparent to near-opaque black. This is what guarantees caption
## legibility over arbitrary art - do not rely on the art being dark.
static func bottom_scrim(coverage: float = 0.5, to_alpha: float = 0.92) -> TextureRect:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	grad.colors = PackedColorArray([
		Color(0, 0, 0, 0.0),
		Color(0, 0, 0, to_alpha * 0.55),
		Color(0, 0, 0, to_alpha),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)

	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.anchor_left = 0.0
	tr.anchor_right = 1.0
	tr.anchor_top = clampf(1.0 - coverage, 0.0, 1.0)
	tr.anchor_bottom = 1.0
	tr.offset_left = 0.0
	tr.offset_right = 0.0
	tr.offset_top = 0.0
	tr.offset_bottom = 0.0
	return tr


## Cached radial glow, shared by the meteor cutscene and the element sigil.
static var _glow_cache: Dictionary = {}

static func glow_texture(tint: Color, px: int = 128, radius_scale: float = 1.0, intensity: float = 1.0) -> Texture2D:
	var key := "%s|%d|%.3f|%.3f" % [tint.to_html(false), px, radius_scale, intensity]
	if _glow_cache.has(key):
		return _glow_cache[key]

	var img := Image.create_empty(px, px, false, Image.FORMAT_RGBA8)
	var centre := float(px) * 0.5
	var radius: float = centre * radius_scale
	for y in px:
		for x in px:
			var d: float = Vector2(float(x) - centre, float(y) - centre).length()
			if d >= radius:
				continue
			# Quadratic falloff with a hot core.
			var falloff: float = pow(1.0 - d / radius, 2.2) * intensity
			var core: float = pow(clampf(1.0 - d / (radius * 0.34), 0.0, 1.0), 1.6)
			var c: Color = tint.lerp(Color.WHITE, core)
			img.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(falloff, 0.0, 1.0)))

	var tex := ImageTexture.create_from_image(img)
	_glow_cache[key] = tex
	return tex


## The element (or weapon-type) sigil shown before the character is revealed.
##
## ART DROP-IN: assets/ui/element_{element}.png, assets/ui/weapon_{type}.png.
## Without those this draws a glow with the category initial over it.
static func element_sigil(item_id: String, px: int = 190) -> Control:
	var element: String = Database.item_element(item_id)
	var is_element: bool = element != ""
	var category: String = element if is_element else Database.item_weapon_type(item_id)
	var tint: Color = Database.element_color(element) if is_element else Database.rarity_color(Database.item_rarity(item_id))
	var icon_name: String = ("element_" + element) if is_element else ("weapon_" + category)

	var col := vbox(14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER

	var badge_holder := Control.new()
	badge_holder.custom_minimum_size = Vector2(px, px)
	badge_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(badge_holder)

	var glow := TextureRect.new()
	glow.texture = glow_texture(tint, 128)
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_preset(Control.PRESET_FULL_RECT)
	badge_holder.add_child(glow)

	var icon: Texture2D = Database.ui_icon(icon_name)
	if icon != null:
		var tr := TextureRect.new()
		tr.texture = icon
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		badge_holder.add_child(tr)
	else:
		var initial := label(category.substr(0, 1).to_upper(), int(px * 0.44), Color.WHITE)
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initial.mouse_filter = Control.MOUSE_FILTER_IGNORE
		initial.set_anchors_preset(Control.PRESET_FULL_RECT)
		badge_holder.add_child(initial)

	var name_label := over_art(category.to_upper(), 30, tint)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(name_label)

	if is_element:
		var wtype: String = Database.item_weapon_type(item_id)
		if wtype != "":
			var sub := over_art(wtype.to_upper(), 15, MUTED)
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			col.add_child(sub)

	var centre := CenterContainer.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	centre.add_child(col)
	return centre


## Banner key art for the wish screen centre.
##
## ART DROP-IN: assets/banners/{banner_id}.png. Without it this falls back to
## the featured 5-star's splash (itself a placeholder until art is dropped in).
static func banner_art(banner: BannerDef) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_preset(Control.PRESET_FULL_RECT)

	var custom: Texture2D = Database.real_banner_art(banner.id)
	if custom != null:
		var tr := TextureRect.new()
		tr.texture = custom
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(tr)
	elif not banner.featured_5star.is_empty():
		root.add_child(splash(banner.featured_5star[0]))
	return root


## Dark scrim so text stays readable over any splash art.
static func scrim(from_alpha: float = 0.0, to_alpha: float = 0.85) -> TextureRect:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0, 0, 0, from_alpha), Color(0, 0, 0, to_alpha)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	return tr


## Big title text with a shadow, for use over art.
static func over_art(text: String, size: int, color: Color = TEXT) -> Label:
	var l := label(text, size, color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.add_theme_constant_override("shadow_outline_size", 5)
	return l
