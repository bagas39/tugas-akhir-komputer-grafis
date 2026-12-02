extends Node
## Local control preferences, applied from the real pause menu; not combat balancing or a save game.

const FIELDS := {
	&"move_speed": {"title": "Kecepatan gerak", "default": 6.0, "min": 3.0, "max": 10.0, "step": 0.25, "format": "%.2f m/s"},
	&"sprint_speed": {"title": "Kecepatan sprint", "default": 9.0, "min": 3.0, "max": 16.0, "step": 0.25, "format": "%.2f m/s"},
	&"swing_duration": {"title": "Durasi swing", "default": 0.2, "min": 0.1, "max": 0.6, "step": 0.01, "format": "%.2f s"},
	&"mouse_sensitivity": {"title": "Sensitivitas mouse", "default": 0.003, "min": 0.0005, "max": 0.008, "step": 0.0001, "format": "%.4f rad/px"},
	&"camera_distance": {"title": "Jarak kamera awal", "default": 11.4, "min": 4.0, "max": 14.0, "step": 0.1, "format": "%.2f m"},
}

const UI_THEME := preload("res://scripts/ui/ui_theme.gd")
const Vfx := preload("res://scripts/vfx/combat_vfx.gd")
const FEEL_SECTION := "feel"
const FIELD_LABEL_WIDTH := 175.0
const READOUT_WIDTH := 128.0
const DEFAULT_CONFIG_PATH := "user://control_preferences.cfg"
const STATUS_IDLE := "Terapkan untuk menyimpan; durasi baru berlaku pada ayunan berikutnya."
const PANEL_WIDTH := 700.0

static var _feel_loaded := false

@export var player_path: NodePath
@export var camera_path: NodePath
@export var config_path := "user://control_preferences.cfg"

var _player: Node
var _camera: Camera3D
var _menu: VBoxContainer
var _menu_frame: Control
var _settings: PanelContainer
var _sliders: Dictionary[StringName, HSlider] = {}
var _readouts: Dictionary[StringName, Label] = {}
var _status: Label
var _values: Dictionary[StringName, float] = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = get_node(player_path)
	_camera = get_node(camera_path) as Camera3D
	load_feel(config_path)
	_load_preferences()
	_build_menu()
	_apply_values()

func _load_preferences() -> void:
	var config := ConfigFile.new()
	var error := config.load(config_path)
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Pengaturan tidak dapat dibaca; memakai default (%s)." % error_string(error))
	for field: StringName in FIELDS:
		var spec: Dictionary = FIELDS[field]
		var raw: Variant = config.get_value("controls",field,spec["default"]) if error == OK else spec["default"]
		var value: float = float(raw) if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT else spec["default"]
		_values[field] = clampf(value,spec["min"],spec["max"]) if is_finite(value) else spec["default"]
	_values[&"sprint_speed"] = maxf(_values[&"move_speed"],_values[&"sprint_speed"])

func _build_menu() -> void:
	var panel: Control = _camera.get_pause_panel()
	_menu = _camera.get_resume_button().get_parent() as VBoxContainer
	_menu_frame = panel.get_node("Frame") as Control
	var open := Button.new()
	open.name = "OpenPreferences"
	open.text = "Pengaturan"
	open.custom_minimum_size.y = 44
	open.pressed.connect(open_settings)
	UI_THEME.hover_button(open)
	_menu.add_child(open)
	panel.visibility_changed.connect(func() -> void:
		if not panel.visible and _settings.visible:
			_settings.hide()
			_menu_frame.show())

	_settings = PanelContainer.new()
	_settings.name = "ControlPreferences"
	_settings.theme = UI_THEME.theme()
	panel.add_child(_settings)
	_settings.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_settings.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_settings.grow_vertical = Control.GROW_DIRECTION_BOTH
	_settings.custom_minimum_size = Vector2(PANEL_WIDTH,0)
	var margin := MarginContainer.new()
	for side in ["left","right"]:
		margin.add_theme_constant_override("margin_"+side,24)
	for side in ["top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,22)
	_settings.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",10)
	margin.add_child(column)
	var title := Label.new()
	title.text = "Pengaturan"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.theme_type_variation = &"TitleLabel"
	column.add_child(title)
	var section := Label.new()
	section.text = "Kontrol dan kamera"
	section.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	section.add_theme_font_size_override("font_size",UI_THEME.SIZE_SMALL)
	section.add_theme_color_override("font_color",UI_THEME.MUTED)
	column.add_child(section)
	column.add_child(UI_THEME.divider(12.0, UI_THEME.FRAME))
	for field: StringName in FIELDS:
		var spec: Dictionary = FIELDS[field]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",12)
		column.add_child(row)
		var label := Label.new()
		label.text = spec["title"]
		label.custom_minimum_size.x = FIELD_LABEL_WIDTH
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(label)
		var slider := HSlider.new()
		slider.name = String(field)
		slider.min_value = spec["min"]
		slider.max_value = spec["max"]
		slider.step = spec["step"]
		slider.custom_minimum_size = Vector2(160,32)
		UI_THEME.focus_cue(slider)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		_sliders[field] = slider
		var readout := Label.new()
		readout.custom_minimum_size.x = READOUT_WIDTH
		readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		readout.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		readout.add_theme_color_override("font_color",UI_THEME.GOLD)
		row.add_child(readout)
		_readouts[field] = readout
		slider.value_changed.connect(_on_slider.bind(field))
	_status = Label.new()
	_status.text = STATUS_IDLE
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 44
	_status.add_theme_color_override("font_color",UI_THEME.MUTED)
	_status.add_theme_font_size_override("font_size",16)
	column.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation",12)
	column.add_child(buttons)
	_button(buttons,"Terapkan",apply_and_save,true)
	_button(buttons,"Reset Default",reset_defaults)
	_button(buttons,"Kembali",close_settings)
	var feel := _build_feel_rows(column)
	column.move_child(feel, _status.get_index())
	_settings.hide()

func _button(parent: Node, title: String, action: Callable, primary := false) -> void:
	var button := Button.new()
	button.text = title
	if primary:
		button.theme_type_variation = &"PrimaryButton"
	button.custom_minimum_size = Vector2(150,46)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	UI_THEME.hover_button(button)
	parent.add_child(button)

func _on_slider(value: float, field: StringName) -> void:
	_readouts[field].text = FIELDS[field]["format"] % value
	if field == &"move_speed" and _sliders[&"sprint_speed"].value < value:
		_sliders[&"sprint_speed"].value = value
	elif field == &"sprint_speed" and value < _sliders[&"move_speed"].value:
		_sliders[field].value = _sliders[&"move_speed"].value

func open_settings() -> void:
	_camera.pause_game()
	_settings.custom_minimum_size.x = minf(PANEL_WIDTH, _settings.get_viewport_rect().size.x - 32.0)
	_set_status(STATUS_IDLE, UI_THEME.MUTED)
	for field: StringName in FIELDS:
		_sliders[field].set_value_no_signal(_values[field])
		_readouts[field].text = FIELDS[field]["format"] % _values[field]
	_menu_frame.hide()
	_menu_frame.scale = Vector2.ONE
	_settings.show()
	UI_THEME.reveal(_settings)
	_sliders[&"move_speed"].grab_focus()

func close_settings() -> void:
	_settings.hide()
	_menu_frame.show()
	UI_THEME.reveal(_menu_frame)
	(_menu.get_node("OpenPreferences") as Button).grab_focus()

## Escape inside Pengaturan returns to the pause menu instead of resuming the game behind it.
func _input(event: InputEvent) -> void:
	if _settings != null and _settings.is_visible_in_tree() and event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_ESCAPE:
			close_settings()
			get_viewport().set_input_as_handled()

func reset_defaults() -> void:
	for field: StringName in FIELDS:
		_sliders[field].set_value_no_signal(FIELDS[field]["default"])
		_readouts[field].text = FIELDS[field]["format"] % FIELDS[field]["default"]
	_set_status("Default dipilih. Klik Terapkan untuk menyimpan.", UI_THEME.GOLD)

func _apply_values() -> void:
	_player.base_speed = _values[&"move_speed"]
	_player.sprint_speed = _values[&"sprint_speed"]
	_player.set_attack_duration(_values[&"swing_duration"])
	_camera.mouse_sensitivity = _values[&"mouse_sensitivity"]
	_camera.set_zoom_distance(_values[&"camera_distance"])

func apply_and_save() -> void:
	var config := ConfigFile.new()
	config.load(config_path)  # keep the other sections (feel) written by the live rows
	for field: StringName in FIELDS:
		_values[field] = _sliders[field].value
		config.set_value("controls",field,_values[field])
	_apply_values()
	var error := config.save(config_path)
	if error == OK:
		_set_status("Tersimpan di perangkat ini. Kembali lalu Lanjutkan untuk mencoba.", UI_THEME.GOOD)
	else:
		_set_status("Aktif, tetapi gagal menyimpan: %s" % error_string(error), UI_THEME.DANGER)

func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color",color)


# --- Combat feel (Guncangan kamera, Hit-stop): applied and saved immediately, read by camera/combat_vfx ------------------

## Reads the saved feel values into combat_vfx's static settings once per run (defaults: shake 100 %, hit-stop on).
static func load_feel(path := DEFAULT_CONFIG_PATH) -> void:
	if _feel_loaded:
		return
	_feel_loaded = true
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	var shake: Variant = config.get_value(FEEL_SECTION, "camera_shake", 1.0)
	if typeof(shake) == TYPE_FLOAT or typeof(shake) == TYPE_INT:
		Vfx.shake_scale = clampf(float(shake), 0.0, 1.0) if is_finite(float(shake)) else 1.0
	var stop: Variant = config.get_value(FEEL_SECTION, "hit_stop", true)
	if typeof(stop) == TYPE_BOOL:
		Vfx.hit_stop_enabled = stop


static func save_feel(path := DEFAULT_CONFIG_PATH) -> void:
	var config := ConfigFile.new()
	config.load(path)
	config.set_value(FEEL_SECTION, "camera_shake", Vfx.shake_scale)
	config.set_value(FEEL_SECTION, "hit_stop", Vfx.hit_stop_enabled)
	config.save(path)


func _build_feel_rows(parent: Control) -> VBoxContainer:
	load_feel()
	var box := VBoxContainer.new()
	box.name = "CombatFeel"
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	box.add_child(UI_THEME.divider(10.0, UI_THEME.FRAME))
	var heading := Label.new()
	heading.text = "Efek tempur · langsung aktif dan tersimpan otomatis"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.theme_type_variation = &"MutedLabel"
	box.add_child(heading)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var caption := Label.new()
	caption.text = "Guncangan kamera"
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	caption.custom_minimum_size.x = FIELD_LABEL_WIDTH
	row.add_child(caption)
	var slider := HSlider.new()
	slider.name = "CameraShake"
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 5.0
	slider.value = roundf(Vfx.shake_scale * 100.0)
	slider.custom_minimum_size = Vector2(160.0, 24.0)
	UI_THEME.focus_cue(slider)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var pct := Label.new()
	pct.custom_minimum_size.x = READOUT_WIDTH
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.add_theme_color_override("font_color", UI_THEME.GOLD)
	pct.text = "%d%%" % roundi(slider.value)
	row.add_child(pct)
	slider.value_changed.connect(func(value: float) -> void:
		Vfx.shake_scale = value / 100.0
		pct.text = "%d%%" % roundi(value)
		save_feel(config_path))
	var stop := CheckButton.new()
	stop.name = "HitStop"
	stop.text = "Hit-stop (jeda singkat saat serangan kena)"
	stop.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stop.button_pressed = Vfx.hit_stop_enabled
	stop.toggled.connect(func(on: bool) -> void:
		Vfx.hit_stop_enabled = on
		save_feel(config_path))
	box.add_child(stop)
	return box
