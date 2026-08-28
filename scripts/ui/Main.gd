extends Control

## Root scene: persistent top bar + nav, and it owns all scene swapping.

const WishScreenScene := preload("res://scenes/wish_screen.tscn")
const PullResultScene := preload("res://scenes/pull_result.tscn")
const InventoryScene := preload("res://scenes/inventory.tscn")
const CharacterDetailScene := preload("res://scenes/character_detail.tscn")
const HistoryScene := preload("res://scenes/history_screen.tscn")

var _content: MarginContainer
var _wallet_label: Label
var _warning_bar: PanelContainer
var _warning_label: Label
var _settings_window: Window


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	PlayerData.wallet_changed.connect(_refresh_wallet)
	SaveManager.save_failed.connect(_show_warning)
	_refresh_wallet()
	_report_data_errors()
	show_wish_default()


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = UITheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := UITheme.vbox(0)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	# --- top bar
	var bar := UITheme.make_panel(UITheme.PANEL_HI)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(bar)

	var bar_box := UITheme.hbox(14)
	bar.add_child(bar_box)

	var title := UITheme.label("Wish Simulator", 18)
	bar_box.add_child(title)

	bar_box.add_child(_nav_button("Wish", show_wish_default))
	bar_box.add_child(_nav_button("Inventory", show_inventory))
	bar_box.add_child(_nav_button("History", show_history))
	bar_box.add_child(UITheme.spacer())

	_wallet_label = UITheme.label("", 14, UITheme.MUTED)
	bar_box.add_child(_wallet_label)
	bar_box.add_child(_nav_button("Settings", _open_settings))

	# --- persistence / data warning strip (hidden until something warns)
	_warning_bar = UITheme.make_panel(Color("#3a2a2a"), UITheme.BAD, 1)
	_warning_bar.visible = false
	_warning_label = UITheme.label("", 12, UITheme.BAD)
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_bar.add_child(_warning_label)
	root.add_child(_warning_bar)

	# --- content
	_content = MarginContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		_content.add_theme_constant_override("margin_" + side, UITheme.PAD)
	root.add_child(_content)


func _nav_button(text: String, handler: Callable) -> Button:
	var b := UITheme.button(text)
	b.pressed.connect(handler)
	return b


# ---------------------------------------------------------------- navigation

func _swap(screen: Control) -> void:
	for c in _content.get_children():
		c.queue_free()
	screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(screen)


## The wish screen carries the banner wheel, so it is also the banner selector.
func show_wish_default() -> void:
	if Database.banners.is_empty():
		return
	show_wish(Database.banners[0])


func show_wish(banner: BannerDef) -> void:
	var s := WishScreenScene.instantiate()
	s.main = self
	s.banner = banner
	_swap(s)


func show_pull_results(banner: BannerDef, results: Array[PullResult]) -> void:
	var s := PullResultScene.instantiate()
	s.main = self
	s.banner = banner
	s.results = results
	_swap(s)


func show_inventory(tab: int = 0) -> void:
	var s := InventoryScene.instantiate()
	s.main = self
	s.start_tab = tab
	_swap(s)


func show_character(character_id: String) -> void:
	var s := CharacterDetailScene.instantiate()
	s.main = self
	s.character_id = character_id
	_swap(s)


func show_history() -> void:
	var s := HistoryScene.instantiate()
	s.main = self
	_swap(s)


# ---------------------------------------------------------------- top bar state

func _refresh_wallet() -> void:
	_wallet_label.text = "Primogems %d    Intertwined %d    Acquaint %d    Starglitter %d" % [
		PlayerData.primogems, PlayerData.intertwined_fate,
		PlayerData.acquaint_fate, PlayerData.starglitter,
	]


func _show_warning(message: String) -> void:
	_warning_label.text = message
	_warning_bar.visible = true


func _report_data_errors() -> void:
	if not Database.load_errors.is_empty():
		_show_warning("Data problems: " + ", ".join(Database.load_errors))


# ---------------------------------------------------------------- settings

func _open_settings() -> void:
	if is_instance_valid(_settings_window):
		_settings_window.grab_focus()
		return
	_settings_window = Window.new()
	_settings_window.title = "Settings"
	_settings_window.size = Vector2i(560, 460)
	_settings_window.close_requested.connect(func(): _settings_window.queue_free())
	var panel := preload("res://scripts/ui/SettingsPanel.gd").new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_settings_window.add_child(panel)
	add_child(_settings_window)
	_settings_window.popup_centered()
