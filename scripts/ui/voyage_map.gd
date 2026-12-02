extends Control
## Peta Pelayaran: full-screen sea chart for choosing the next island. Pure presentation: the owner passes statuses
## through configure() before the node is ready and reacts to the signals; nothing here touches saves or scenes.
## Public nodes (by unique name): IslandButton1, IslandButton2, ActionButton, MenuButton, DetailPanel, ErrorLabel.

signal island_requested(island: int)
signal menu_requested
signal quit_requested

const UiTheme := preload("res://scripts/ui/ui_theme.gd")

const STATUS_LOCKED := "locked"
const STATUS_READY := "ready"
const STATUS_CONTINUE := "continue"
const STATUS_CLEARED := "cleared"

const SEA_DEEP := Color("0A1E2C")
const SEA_MID := Color("12394A")
const SEA_LIGHT := Color("1D5565")
const PARCHMENT := Color("D8C79A")
const SAND := Color("D9C58E")
const SAND_DARK := Color("8D7A4E")
const FOREST := Color("3F7A4A")
const FOREST_DARK := Color("2A5535")
const ROCK := Color("7C8794")
const RUIN := Color("A89B7E")
const FOG := Color("AFC0C9")

const ISLAND_COUNT := 3
const ISLAND_NAMES := ["Pulau 1 · Hutan Puncak", "Pulau 2 · Reruntuhan Pasang", "Pulau 3 · Tanjung Mercusuar"]
const ISLAND_BLURBS := [
	"Hutan lebat, gua energi, dan puncak berbatu. Temukan tiga artefak untuk membuka gerbang menuju dermaga.",
	"Kanal kuno yang terendam pasang. Atur air, selesaikan teka-teki reruntuhan, dan hadapi penjaganya.",
	"Tanjung berkabut dengan mercusuar yang padam. Kumpulkan tiga artefak, bangunkan cahayanya, lalu hadapi penjaga di dasar tebing.",
]
## Map-label split of ISLAND_NAMES (name in Cinzel caps, subtitle below it).
const ISLAND_TITLES := ["PULAU 1", "PULAU 2", "PULAU 3"]
const ISLAND_SUBS := ["Hutan Puncak", "Reruntuhan Pasang", "Tanjung Mercusuar"]
const TOWER := Color("E9E4D6")
const TOWER_BAND := Color("B8473F")
const CLIFF := Color("5E6B6F")
const ROUTE_STEPS := 48
const ROUTE_TRIM := 7

var _statuses := PackedStringArray([STATUS_READY, STATUS_LOCKED, STATUS_LOCKED])
var _selected := 1
var _reveal_island := 0
var _reveal_t := 1.0
var _time := 0.0
var _hover := 0
var _centers: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
var _radius := 80.0
var _wave_seeds: Array[Vector2] = []
var _shapes: Array[PackedVector2Array] = []
var _reveal_tween: Tween
## Static geometry cached by _layout() so _draw() allocates no polygons per frame.
var _rings: Array[Dictionary] = []
var _sea_parallels: Array[PackedVector2Array] = []
var _sea_meridians: Array[PackedVector2Array] = []
## One polyline per leg of the route: Pulau 1 -> 2 and Pulau 2 -> 3.
var _routes: Array[PackedVector2Array] = []

var _island_buttons: Array[Button] = []
var _panel: PanelContainer
var _row: BoxContainer
var _name_label: Label
var _status_label: Label
var _blurb_label: Label
var _error_label: Label
var _action: Button
var _menu: Button
var _title: Label
var _subtitle: Label


## Call before the node enters the tree (or later to refresh). One status per island, index 0 = Pulau 1 ... index 2 = Pulau 3;
## missing entries count as locked. focus_island 1..3 selects an island; revealed_island 1..3 plays that island's unlock.
func configure(statuses: PackedStringArray, focus_island: int, revealed_island: int = 0) -> void:
	_statuses = _normalize(statuses)
	_reveal_island = revealed_island if (revealed_island >= 1 and revealed_island <= ISLAND_COUNT) and _statuses[revealed_island - 1] != STATUS_LOCKED else 0
	_selected = focus_island if (focus_island >= 1 and focus_island <= ISLAND_COUNT) else _recommended()
	if is_node_ready():
		_refresh()
		_start_reveal()


func show_error(message: String) -> void:
	if _error_label == null:
		return
	_error_label.text = message
	_error_label.visible = message != ""
	if _action != null:
		_action.disabled = _statuses[_selected - 1] == STATUS_LOCKED
		if _action.is_visible_in_tree() and not _action.disabled:
			_action.grab_focus()


func _ready() -> void:
	theme = UiTheme.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	clip_contents = true
	_build_shapes()
	_build_ui()
	resized.connect(_layout)
	_panel.resized.connect(_layout)
	_refresh()
	_layout()
	_start_reveal()
	set_process(UiTheme.animated())
	(_action if not _action.disabled else _island_buttons[_selected - 1]).grab_focus.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and is_visible_in_tree():
		get_viewport().set_input_as_handled()
		menu_requested.emit()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


# ---- State -----------------------------------------------------------------------------------------------------

static func _normalize(statuses: PackedStringArray) -> PackedStringArray:
	var out := PackedStringArray([STATUS_READY, STATUS_LOCKED, STATUS_LOCKED])
	for i in ISLAND_COUNT:
		out[i] = statuses[i] if i < statuses.size() and statuses[i] in [STATUS_LOCKED, STATUS_READY, STATUS_CONTINUE, STATUS_CLEARED] else STATUS_LOCKED
	if statuses.is_empty():
		out[0] = STATUS_READY
	return out


func _recommended() -> int:
	for i in ISLAND_COUNT:
		if _statuses[i] == STATUS_CONTINUE:
			return i + 1
	for i in ISLAND_COUNT:
		if _statuses[i] == STATUS_READY:
			return i + 1
	for i in range(ISLAND_COUNT - 1, -1, -1):
		if _statuses[i] != STATUS_LOCKED:
			return i + 1
	return 1


func _all_cleared() -> bool:
	for status in _statuses:
		if status != STATUS_CLEARED:
			return false
	return true


func _select(island: int) -> void:
	if island == _selected:
		return
	_selected = island
	_error_label.text = ""
	_error_label.visible = false
	_refresh()


func _refresh() -> void:
	var idx := _selected - 1
	var status := _statuses[idx]
	_name_label.text = ISLAND_NAMES[idx]
	_blurb_label.text = ISLAND_BLURBS[idx]
	match status:
		STATUS_LOCKED:
			_status_label.text = "Terkunci — selesaikan Pulau %d untuk membuka jalur pelayaran." % idx if idx > 0 else "Terkunci"
			_action.text = "Terkunci"
		STATUS_READY:
			_status_label.text = "Siap dijelajahi"
			_action.text = "Berlayar"
		STATUS_CONTINUE:
			_status_label.text = "Perjalanan tersimpan menunggumu"
			_action.text = "Lanjutkan"
		_:
			_status_label.text = "Selesai — kamu boleh bermain ulang dari awal pulau ini"
			_action.text = "Main Ulang"
	_status_label.add_theme_color_override(&"font_color", UiTheme.MUTED if status == STATUS_LOCKED else (UiTheme.GOOD if status == STATUS_CLEARED else UiTheme.GOLD))
	_action.disabled = status == STATUS_LOCKED
	var done := _all_cleared()
	_title.text = "TAMAT" if done else "PETA PELAYARAN"
	_subtitle.text = "Tiga pulau telah kamu taklukkan. Petualanganmu di kepulauan ini selesai." if done else "Pilih pulau tujuanmu"
	for i in ISLAND_COUNT:
		var summary := "%s — %s" % [ISLAND_NAMES[i], _status_word(_statuses[i])]
		_island_buttons[i].tooltip_text = summary
		_island_buttons[i].accessibility_name = summary
	_link_focus()
	queue_redraw()


static func _status_word(status: String) -> String:
	match status:
		STATUS_LOCKED:
			return "terkunci"
		STATUS_READY:
			return "siap"
		STATUS_CONTINUE:
			return "lanjutkan"
	return "selesai"


func _start_reveal() -> void:
	if _reveal_tween != null:
		_reveal_tween.kill()
	if _reveal_island == 0 or not UiTheme.animated():
		_reveal_t = 1.0
		queue_redraw()
		return
	_reveal_t = 0.0
	_reveal_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_reveal_tween.tween_interval(0.35)
	_reveal_tween.tween_method(_set_reveal, 0.0, 1.0, 2.0)


func _set_reveal(v: float) -> void:
	_reveal_t = v
	queue_redraw()


# ---- UI --------------------------------------------------------------------------------------------------------

func _build_ui() -> void:
	var top := HBoxContainer.new()
	top.name = "TopBar"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24.0
	top.offset_right = -24.0
	top.offset_top = 16.0
	top.offset_bottom = 84.0
	top.add_theme_constant_override(&"separation", 16)
	add_child(top)
	_menu = Button.new()
	_menu.name = "MenuButton"
	_menu.text = "Menu Utama"
	_menu.focus_mode = Control.FOCUS_ALL
	_menu.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_menu.pressed.connect(func() -> void: menu_requested.emit())
	UiTheme.hover_button(_menu)
	top.add_child(_menu)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	titles.add_theme_constant_override(&"separation", 0)
	top.add_child(titles)
	_title = Label.new()
	_title.name = "TitleLabel"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_override(&"font", UiTheme.title_font())
	_title.add_theme_font_size_override(&"font_size", UiTheme.SIZE_TITLE)
	_title.add_theme_color_override(&"font_color", UiTheme.GOLD)
	_title.add_theme_color_override(&"font_outline_color", Color(0.02, 0.05, 0.08))
	_title.add_theme_constant_override(&"outline_size", 6)
	titles.add_child(_title)
	_subtitle = Label.new()
	_subtitle.name = "SubtitleLabel"
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_font_size_override(&"font_size", UiTheme.SIZE_SMALL)
	_subtitle.add_theme_color_override(&"font_color", UiTheme.TEXT)
	_subtitle.add_theme_color_override(&"font_outline_color", Color(0.02, 0.05, 0.08))
	_subtitle.add_theme_constant_override(&"outline_size", 4)
	titles.add_child(_subtitle)
	var balance := Control.new()
	balance.custom_minimum_size = Vector2(_menu.get_minimum_size().x, 0.0)
	balance.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(balance)

	for i in ISLAND_COUNT:
		var b := Button.new()
		b.name = "IslandButton%d" % (i + 1)
		b.flat = true
		b.focus_mode = Control.FOCUS_ALL
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var island := i + 1
		b.focus_entered.connect(func() -> void:
			_select(island)
			queue_redraw())
		b.focus_exited.connect(queue_redraw)
		b.mouse_entered.connect(func() -> void:
			_hover = island
			queue_redraw())
		b.mouse_exited.connect(func() -> void:
			_hover = 0
			queue_redraw())
		b.pressed.connect(func() -> void:
			_select(island)
			if not _action.disabled:
				_action.grab_focus())
		add_child(b)
		_island_buttons.append(b)

	_panel = PanelContainer.new()
	_panel.name = "DetailPanel"
	_panel.theme_type_variation = &"HudPanel"
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_panel.offset_left = 24.0
	_panel.offset_right = -24.0
	_panel.offset_bottom = -20.0
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_panel)
	_row = BoxContainer.new()
	_row.add_theme_constant_override(&"separation", 12)
	_panel.add_child(_row)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override(&"separation", 4)
	_row.add_child(info)
	_name_label = Label.new()
	_name_label.name = "IslandNameLabel"
	_name_label.add_theme_font_override(&"font", UiTheme.title_font())
	_name_label.add_theme_font_size_override(&"font_size", UiTheme.SIZE_HEADING)
	_name_label.add_theme_color_override(&"font_color", UiTheme.GOLD)
	_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_name_label)
	_status_label = Label.new()
	_status_label.name = "IslandStatusLabel"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(_status_label)
	_blurb_label = Label.new()
	_blurb_label.name = "IslandBlurbLabel"
	_blurb_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb_label.add_theme_color_override(&"font_color", UiTheme.TEXT)
	_blurb_label.add_theme_font_size_override(&"font_size", UiTheme.SIZE_SMALL)
	info.add_child(_blurb_label)
	_error_label = Label.new()
	_error_label.name = "ErrorLabel"
	_error_label.visible = false
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_color_override(&"font_color", UiTheme.DANGER)
	info.add_child(_error_label)
	_action = Button.new()
	_action.name = "ActionButton"
	_action.theme_type_variation = &"PrimaryButton"
	_action.custom_minimum_size = Vector2(200.0, 52.0)
	_action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_action.focus_mode = Control.FOCUS_ALL
	_action.pressed.connect(func() -> void:
		if not _action.disabled:
			island_requested.emit(_selected))
	UiTheme.hover_button(_action)
	_row.add_child(_action)


func _link_focus() -> void:
	for i in ISLAND_COUNT:
		var b := _island_buttons[i]
		b.focus_neighbor_left = _island_buttons[maxi(i - 1, 0)].get_path()
		b.focus_neighbor_right = _island_buttons[mini(i + 1, ISLAND_COUNT - 1)].get_path()
		b.focus_neighbor_bottom = _action.get_path()
		b.focus_neighbor_top = _menu.get_path()
	_action.focus_neighbor_top = _island_buttons[_selected - 1].get_path()
	_menu.focus_neighbor_bottom = _island_buttons[_selected - 1].get_path()


## Rows of text under an island label (title, optional subtitle, state word) in pixels below the island's beach ring.
func _label_height(fs: int) -> float:
	var rows := 2.0 if size.x >= 700.0 else 1.0
	return fs + 6.0 + (fs + 4.0) * rows + fs * 0.4 + 4.0


func _layout() -> void:
	if _panel == null:
		return
	var w := size.x
	var h := size.y
	var top := 92.0
	var bottom := maxf(top + 120.0, _panel.position.y - 12.0)
	var fs := UiTheme.SIZE_SMALL + (2 if w > 900.0 else 0)
	var label_h := _label_height(fs)
	# Islands 1 and 3 sit on the lower row, island 2 on the upper row; the radius leaves room for rings and labels.
	_radius = clampf(minf(w * 0.105, (bottom - top - label_h) / 3.0), 20.0, 112.0)
	var pad := _radius * 1.3 + 14.0
	var low_y := bottom - label_h - _radius * 1.05
	_centers[0] = Vector2(clampf(w * 0.17, pad, w - pad), low_y)
	_centers[1] = Vector2(clampf(w * 0.5, pad, w - pad), top + _radius * 1.35)
	_centers[2] = Vector2(clampf(w * 0.83, pad, w - pad), low_y)
	for i in ISLAND_COUNT:
		var b := _island_buttons[i]
		b.position = _centers[i] - Vector2(_radius, _radius)
		b.size = Vector2(_radius, _radius) * 2.0
	_wave_seeds.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4711
	for n in 70:
		_wave_seeds.append(Vector2(rng.randf(), rng.randf()))
	_cache_geometry(w, h)
	queue_redraw()


func _cache_geometry(w: float, h: float) -> void:
	_rings.clear()
	for i in ISLAND_COUNT:
		var shoal := _scaled(i, 1.22)
		var beach := _scaled(i, 1.0)
		var focus := _scaled(i, 1.3)
		_rings.append({
			"shoal": shoal, "shoal_closed": _closed(shoal),
			"beach": beach, "beach_closed": _closed(beach),
			"land": _scaled(i, 0.86), "focus_closed": _closed(focus),
		})
	_sea_parallels.clear()
	for k in 5:
		var y := h * (0.2 + 0.17 * k)
		var pts := PackedVector2Array()
		for s in 25:
			var x := w * s / 24.0
			pts.append(Vector2(x, y + sin(x * 0.004 + k) * 14.0))
		_sea_parallels.append(pts)
	_sea_meridians.clear()
	for k in 6:
		var x := w * (0.1 + 0.16 * k)
		_sea_meridians.append(PackedVector2Array([Vector2(x, 0.0), Vector2(x + 40.0 * sin(k + 1.0), h * 0.5), Vector2(x, h)]))
	_routes.clear()
	for leg in ISLAND_COUNT - 1:
		var pts := PackedVector2Array()
		pts.resize(ROUTE_STEPS + 1)
		for n in ROUTE_STEPS + 1:
			pts[n] = _route_point(leg, float(n) / ROUTE_STEPS)
		_routes.append(pts)


# ---- Drawing ---------------------------------------------------------------------------------------------------

func _build_shapes() -> void:
	_shapes.clear()
	var rng := RandomNumberGenerator.new()
	for i in ISLAND_COUNT:
		rng.seed = 101 + i * 37
		var pts := PackedVector2Array()
		var n := 28
		var phase1 := rng.randf() * TAU
		var phase2 := rng.randf() * TAU
		for k in n:
			var a := TAU * k / n
			var r := 0.78 + 0.14 * sin(a * 3.0 + phase1) + 0.08 * sin(a * 5.0 + phase2) + rng.randf_range(-0.04, 0.04)
			var stretch: Vector2 = [Vector2(1.15, 0.78), Vector2(1.0, 0.85), Vector2(1.1, 0.8)][i]
			pts.append(Vector2(cos(a), sin(a)) * r * stretch)
		_shapes.append(pts)


func _scaled(i: int, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in _shapes[i]:
		out.append(_centers[i] + p * _radius * k)
	return out


func _draw() -> void:
	if _centers[0] == Vector2.ZERO:
		return
	_draw_sea()
	_draw_route()
	for i in ISLAND_COUNT:
		_draw_island(i)
	var compass_s := clampf(size.x * 0.03, 20.0, 34.0)
	var compass_c := Vector2(32.0 + compass_s * 1.35, 92.0 + compass_s * 1.5 + 22.0)
	var compass_box := Rect2(compass_c - Vector2(compass_s, compass_s) * 1.8, Vector2(compass_s, compass_s) * 3.6)
	if not compass_box.intersects(Rect2(_centers[0] - Vector2.ONE * _radius * 1.4, Vector2.ONE * _radius * 2.8)):
		_draw_compass(compass_c, compass_s)
	_draw_frame()


func _draw_sea() -> void:
	var w := size.x
	var h := size.y
	var bands := 14
	for k in bands:
		var t := float(k) / (bands - 1)
		draw_rect(Rect2(0.0, h * k / bands, w, h / bands + 1.0), SEA_DEEP.lerp(SEA_MID, 1.0 - absf(t - 0.45) * 1.4).lerp(SEA_LIGHT, 0.12))
	# Faint latitude/longitude arcs, like an old chart, not a UI grid.
	var line := Color(PARCHMENT, 0.07)
	for pts in _sea_parallels:
		draw_polyline(pts, line, 1.0)
	for pts in _sea_meridians:
		draw_polyline(pts, line, 1.0)
	var wave := Color(FOG, 0.16)
	for s in _wave_seeds:
		var p := Vector2(s.x * w, s.y * size.y)
		var bob := sin(_time * 0.8 + s.x * 20.0) * 1.5
		draw_polyline(PackedVector2Array([p + Vector2(-9, bob), p + Vector2(-3, -3 + bob), p + Vector2(3, bob), p + Vector2(9, -3 + bob)]), wave, 1.5)


func _route_point(leg: int, t: float) -> Vector2:
	var a := _centers[leg]
	var b := _centers[leg + 1]
	# Leave the origin horizontally, arrive vertically: reads as a sea lane between the two rows.
	var c := Vector2((a.x + b.x) * 0.5, a.y)
	return a.lerp(c, t).lerp(c.lerp(b, t), t)


func _draw_route() -> void:
	for leg in ISLAND_COUNT - 1:
		_draw_leg(leg)


func _draw_leg(leg: int) -> void:
	var open := _statuses[leg + 1] != STATUS_LOCKED
	var reveal := _reveal_t if _reveal_island == leg + 2 else 1.0
	var pts := _routes[leg]
	var lit_to := int(ROUTE_STEPS * reveal) if open else 0
	var i := ROUTE_TRIM
	while i < ROUTE_STEPS - ROUTE_TRIM:
		if (i / 3) % 2 == 0:
			var c := Color(PARCHMENT, 0.35)
			var lit := open and i <= lit_to
			if lit:
				c = Color(UiTheme.GOLD, 0.9)
			elif open:
				c = Color(PARCHMENT, 0.2)
			draw_line(pts[i], pts[i + 2], c, 3.0 if lit else 2.0, true)
		i += 1
	var ship := UiTheme.icon(&"dock")
	if ship != null:
		var mid := pts[ROUTE_STEPS / 2]
		var s := clampf(_radius * 0.5, 22.0, 44.0)
		var bob := sin(_time * 1.6 + leg) * 2.0
		draw_texture_rect(ship, Rect2(mid - Vector2(s, s) * 0.5 + Vector2(0, bob), Vector2(s, s)), false, Color(UiTheme.GOLD if open else PARCHMENT, 0.95 if open else 0.45))


func _draw_island(i: int) -> void:
	var c := _centers[i]
	var status := _statuses[i]
	var locked := status == STATUS_LOCKED
	var reveal := _reveal_t if _reveal_island == i + 1 else 1.0
	var fog_amount := (1.0 - reveal) if not locked else 1.0
	var focused := _island_buttons[i].has_focus() or _hover == i + 1 or _selected == i + 1
	# Shoal rings
	var ring: Dictionary = _rings[i]
	draw_colored_polygon(ring["shoal"], Color(SEA_LIGHT, 0.5))
	draw_polyline(ring["shoal_closed"], Color(FOG, 0.25), 1.5)
	var beach_col := SAND_DARK.lerp(SEA_MID, 0.75) if locked else SAND
	var land_col: Color = Color("2A3E4A") if locked else [FOREST, Color("5C7A62"), CLIFF][i]
	draw_colored_polygon(ring["beach"], beach_col)
	draw_colored_polygon(ring["land"], land_col)
	draw_polyline(ring["beach_closed"], Color(PARCHMENT, 0.55 if not locked else 0.25), 2.0)
	if not locked:
		match i:
			0:
				_draw_forest_island(c)
			1:
				_draw_ruin_island(c)
			_:
				_draw_lighthouse_island(c, status == STATUS_CLEARED)
	# Cleared: green check ring; continue: campfire spark
	if status == STATUS_CLEARED:
		var p := c + Vector2(_radius * 0.8, -_radius * 0.7)
		draw_circle(p, 14.0, Color(UiTheme.GOOD, 0.95))
		draw_polyline(PackedVector2Array([p + Vector2(-6, 0), p + Vector2(-2, 5), p + Vector2(7, -5)]), Color(0.05, 0.15, 0.08), 3.0, true)
	elif status == STATUS_CONTINUE:
		var p := c + Vector2(_radius * 0.8, -_radius * 0.7)
		draw_circle(p, 14.0, Color(UiTheme.STAMINA, 0.95))
		draw_colored_polygon(PackedVector2Array([p + Vector2(-5, -7), p + Vector2(7, 0), p + Vector2(-5, 7)]), Color(0.2, 0.1, 0.0))
	# Fog + lock
	if fog_amount > 0.01:
		_draw_fog(c, fog_amount)
		if locked:
			_draw_lock(c + Vector2(0, -2), clampf(_radius * 0.3, 12.0, 30.0))
	# Gold reveal burst
	if _reveal_island == i + 1 and reveal < 1.0:
		var g := Color(UiTheme.GOLD, (1.0 - reveal) * 0.9)
		draw_arc(c, _radius * (1.1 + reveal * 1.2), 0.0, TAU, 64, g, 4.0, true)
		draw_arc(c, _radius * (1.0 + reveal * 0.7), 0.0, TAU, 64, Color(g, g.a * 0.6), 2.0, true)
		for k in 14:
			var a := TAU * k / 14.0 + reveal
			draw_circle(c + Vector2(cos(a), sin(a)) * _radius * (0.9 + reveal * 1.4), 3.0 * (1.0 - reveal) + 1.0, g)
	if _reveal_island == i + 1 and reveal >= 1.0 or (status != STATUS_LOCKED and _all_cleared()):
		var glow := 0.5 + 0.5 * sin(_time * 2.0 + i)
		draw_arc(c, _radius * 1.3, 0.0, TAU, 64, Color(UiTheme.GOLD, 0.25 + 0.25 * glow), 3.0, true)
	if focused:
		var pulse := 0.5 + 0.5 * sin(_time * 3.0)
		var focus_col := Color(UiTheme.GOLD, 0.75 + 0.25 * pulse) if _island_buttons[i].has_focus() or _selected == i + 1 else Color(UiTheme.TEXT, 0.6)
		draw_polyline(_rings[i]["focus_closed"], focus_col, 3.0, true)
	_draw_label(i)
	if _all_cleared():
		_draw_sparkles(c)


func _draw_label(i: int) -> void:
	var font := UiTheme.title_font()
	var fs := UiTheme.SIZE_SMALL + (2 if size.x > 900.0 else 0)
	var text: String = ISLAND_TITLES[i]
	var sub: String = ISLAND_SUBS[i]
	var c := _centers[i] + Vector2(0, _radius * 1.05 + fs + 6.0)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2).x
	var sw := font.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var locked := _statuses[i] == STATUS_LOCKED
	var half := maxf(tw, sw if size.x >= 700.0 else 0.0) * 0.5 + 14.0
	c.x = clampf(c.x, half, maxf(half, size.x - half))
	draw_string_outline(font, c - Vector2(tw * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, 5, Color(0.02, 0.05, 0.08, 0.9))
	draw_string(font, c - Vector2(tw * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs + 2, UiTheme.MUTED if locked else UiTheme.GOLD)
	var y := fs + 4.0
	if size.x >= 700.0:
		var p := c + Vector2(-sw * 0.5, y)
		draw_string_outline(font, p, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.05, 0.08, 0.9))
		draw_string(font, p, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiTheme.TEXT, 0.6 if locked else 1.0))
		y += fs + 4.0
	# Unlock state as words, so it never relies on the badge or lock icon alone.
	var body := UiTheme.body_font()
	var state := _status_word(_statuses[i]).to_upper()
	var state_color := UiTheme.MUTED
	match _statuses[i]:
		STATUS_READY:
			state_color = UiTheme.GOLD
		STATUS_CONTINUE:
			state_color = UiTheme.STAMINA
		STATUS_CLEARED:
			state_color = UiTheme.GOOD
	var stw := body.get_string_size(state, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var sp := c + Vector2(-stw * 0.5, y)
	draw_string_outline(body, sp, state, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.02, 0.05, 0.08, 0.9))
	draw_string(body, sp, state, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, state_color)


func _draw_forest_island(c: Vector2) -> void:
	var r := _radius
	for p: Vector2 in [Vector2(-0.35, 0.05), Vector2(-0.1, -0.25), Vector2(0.2, 0.1), Vector2(-0.05, 0.28), Vector2(0.4, -0.15), Vector2(-0.5, -0.2)]:
		var q := c + p * r
		var s := r * 0.2
		draw_colored_polygon(PackedVector2Array([q + Vector2(0, -s * 1.4), q + Vector2(-s * 0.8, s * 0.5), q + Vector2(s * 0.8, s * 0.5)]), FOREST_DARK)
	# Summit
	var m := c + Vector2(0.25, -0.1) * r
	draw_colored_polygon(PackedVector2Array([m + Vector2(-r * 0.22, r * 0.2), m + Vector2(0, -r * 0.42), m + Vector2(r * 0.24, r * 0.2)]), ROCK)
	draw_colored_polygon(PackedVector2Array([m + Vector2(-r * 0.07, -r * 0.27), m + Vector2(0, -r * 0.42), m + Vector2(r * 0.08, -r * 0.26)]), Color("EEF2F4"))


func _draw_ruin_island(c: Vector2) -> void:
	var r := _radius
	for k in 4:
		var x := (-0.4 + 0.27 * k) * r
		var hgt := r * (0.3 + 0.12 * ((k * 5) % 3))
		draw_rect(Rect2(c + Vector2(x - r * 0.06, -hgt * 0.6), Vector2(r * 0.12, hgt)), RUIN)
		draw_rect(Rect2(c + Vector2(x - r * 0.09, -hgt * 0.6 - 4.0), Vector2(r * 0.18, 5.0)), RUIN.lightened(0.15))
	# Tide canal
	draw_polyline(PackedVector2Array([c + Vector2(-r * 0.55, r * 0.3), c + Vector2(-r * 0.2, r * 0.18), c + Vector2(r * 0.2, r * 0.34), c + Vector2(r * 0.55, r * 0.22)]), Color("5FB6C9"), 4.0, true)



func _draw_lighthouse_island(c: Vector2, lit: bool) -> void:
	var r := _radius
	# Cliff shelf, tower on top; cleared = lantern burning with a beam sweeping over the sea.
	draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.6, r * 0.35), c + Vector2(-r * 0.3, r * 0.05), c + Vector2(r * 0.35, r * 0.0), c + Vector2(r * 0.6, r * 0.35)]), ROCK.darkened(0.25))
	var base := c + Vector2(0.0, r * 0.05)
	var tw := r * 0.13
	var th := r * 0.7
	draw_colored_polygon(PackedVector2Array([base + Vector2(-tw * 1.3, 0.0), base + Vector2(-tw * 0.8, -th), base + Vector2(tw * 0.8, -th), base + Vector2(tw * 1.3, 0.0)]), TOWER)
	draw_colored_polygon(PackedVector2Array([base + Vector2(-tw * 1.08, -th * 0.38), base + Vector2(-tw * 0.95, -th * 0.62), base + Vector2(tw * 0.95, -th * 0.62), base + Vector2(tw * 1.08, -th * 0.38)]), TOWER_BAND)
	var lamp := base + Vector2(0.0, -th - tw * 0.7)
	draw_rect(Rect2(lamp - Vector2(tw * 0.8, tw * 0.7), Vector2(tw * 1.6, tw * 1.4)), UiTheme.GOLD if lit else Color("3A4650"))
	draw_colored_polygon(PackedVector2Array([lamp + Vector2(-tw * 1.1, -tw * 0.7), lamp + Vector2(0.0, -tw * 1.9), lamp + Vector2(tw * 1.1, -tw * 0.7)]), TOWER_BAND)
	if lit:
		var sweep := 0.5 + 0.5 * sin(_time * 1.2)
		var reach := r * (0.9 + 0.2 * sweep)
		draw_colored_polygon(PackedVector2Array([lamp, lamp + Vector2(-reach, -reach * 0.22), lamp + Vector2(-reach, reach * 0.1)]), Color(UiTheme.GOLD, 0.22))
		draw_colored_polygon(PackedVector2Array([lamp, lamp + Vector2(reach, -reach * 0.22), lamp + Vector2(reach, reach * 0.1)]), Color(UiTheme.GOLD, 0.22))


func _draw_fog(c: Vector2, amount: float) -> void:
	var drift := sin(_time * 0.5) * 6.0
	for k in 9:
		var a := TAU * k / 9.0 + 0.4
		var d := _radius * (0.45 + 0.35 * fmod(k * 0.37, 1.0))
		var p := c + Vector2(cos(a) * d + drift * (1 if k % 2 == 0 else -1), sin(a) * d * 0.7)
		draw_circle(p, _radius * (0.34 + 0.08 * (k % 3)), Color(FOG, 0.5 * amount))
	draw_circle(c, _radius * 0.55, Color(FOG, 0.42 * amount))


func _draw_lock(c: Vector2, s: float) -> void:
	draw_arc(c + Vector2(0, -s * 0.2), s * 0.55, PI, TAU, 16, Color("1A2733"), 4.0, true)
	draw_rect(Rect2(c - Vector2(s * 0.8, -s * 0.1), Vector2(s * 1.6, s * 1.2)), Color("1A2733"))
	draw_rect(Rect2(c - Vector2(s * 0.7, -s * 0.2), Vector2(s * 1.4, s * 1.0)), Color("C9B88A"))
	draw_circle(c + Vector2(0, s * 0.6), s * 0.16, Color("1A2733"))


func _draw_compass(c: Vector2, s: float) -> void:
	draw_arc(c, s, 0.0, TAU, 40, Color(PARCHMENT, 0.6), 1.5, true)
	draw_arc(c, s * 0.72, 0.0, TAU, 32, Color(PARCHMENT, 0.25), 1.0, true)
	for k in 4:
		var a := k * PI * 0.5 - PI * 0.5
		var tip := c + Vector2(cos(a), sin(a)) * s * 1.35
		var l := c + Vector2(cos(a + 0.5 * PI), sin(a + 0.5 * PI)) * s * 0.22
		var r2 := c + Vector2(cos(a - 0.5 * PI), sin(a - 0.5 * PI)) * s * 0.22
		draw_colored_polygon(PackedVector2Array([tip, l, r2]), UiTheme.GOLD if k == 0 else Color(PARCHMENT, 0.7))
	var font := UiTheme.title_font()
	draw_string_outline(font, c + Vector2(-5.0, -s * 1.5), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.SIZE_SMALL, 4, Color(0.02, 0.05, 0.08, 0.9))
	draw_string(font, c + Vector2(-5.0, -s * 1.5), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.SIZE_SMALL, UiTheme.GOLD)


func _draw_sparkles(c: Vector2) -> void:
	for k in 6:
		var a := TAU * k / 6.0 + _time * 0.4
		var p := c + Vector2(cos(a), sin(a)) * _radius * 1.45
		var s := 4.0 + 2.0 * sin(_time * 3.0 + k)
		draw_line(p - Vector2(s, 0), p + Vector2(s, 0), UiTheme.GOLD, 2.0)
		draw_line(p - Vector2(0, s), p + Vector2(0, s), UiTheme.GOLD, 2.0)


func _draw_frame() -> void:
	var r := Rect2(Vector2(8, 8), size - Vector2(16, 16))
	draw_rect(r, Color(PARCHMENT, 0.55), false, 2.0)
	draw_rect(r.grow(-6.0), Color(PARCHMENT, 0.2), false, 1.0)
	# Vignette
	for k in 5:
		draw_rect(Rect2(Vector2.ZERO, size).grow(-k * 14.0), Color(0, 0, 0, 0.1), false, 14.0)


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out
