extends Node3D
## Rumah Pompa (symbol trial): nine linked pressure switches. Pressing one flips it AND its four neighbours (up, down,
## left, right). Match the lit pattern on the target board to open the floodgate (Pintu Air) in front of the artifact.
##
## Module-local layout (centre at origin, entry from +z, all collision within +/-10.5 m):
##   Switch grid centre (-5.2,0,3), spacing 2.2, row 0 = north. Target board (-5.2,2.7,-1.6) facing +z.
##   Reset valve (-5.2,0,7.4). Floodgate (0,1.5,-3.3). Artifact (0,0,-6.4) in a walled alcove.
##
## Interface: setup(player, session), is_solved(), get_artifact(), get_artifact_stand() (world),
## get_switch_count(), get_switch_interactable(i), get_switch_stand(i) (world), get_solution() (switch indices to press, any
## order), get_progress() (current lit states), get_target(), press_switch(i), reset_switches(), get_reset_interactable(),
## get_seal_body(). Session key puzzle_progress[&"symbol_pillars"], artifact id &"forest_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/tidal_style.gd")

signal solved
signal switch_pressed(index: int)

const SOLVED_KEY := &"symbol_pillars"
const ARTIFACT_ID := &"forest_artifact"
const GRID := 3
const SPACING := 2.2
const GRID_CENTER := Vector3(-5.2, 0.0, 3.0)
const BOARD_CENTER := Vector3(-5.2, 2.7, -1.6)
const RESET_POS := Vector3(-5.2, 0.0, 7.4)
const SEAL_POS := Vector3(0.0, 1.5, -3.3)
const ARTIFACT_POS := Vector3(0.0, 0.0, -6.4)
## Pattern shown on the board: corners and centre.
const TARGET: Array[bool] = [true, false, true, false, true, false, true, false, true]
## Pressing exactly these switches (any order) from the starting state reaches the target.
const SOLUTION: Array[int] = [1, 5, 6]

var _session: Node
var _built := false
var _solved := false
var _state: Array[bool] = []
var _start_state: Array[bool] = []
var _switches: Array[Dictionary] = []
var _board_dots: Array[StandardMaterial3D] = []
var _board_marks: Array[MeshInstance3D] = []
var _count_label: Label3D
var _status_label: Label3D
var _gate_label: Label3D
var _seal_body: StaticBody3D
var _seal_mat: StandardMaterial3D
var _artifact: Node3D
var _reset_item: Node3D
var _compass: Node3D


func _ready() -> void:
	_build()


func setup(_player: Node3D, session: Node = null) -> void:
	_build()
	_session = Kit.resolve_session(get_tree(), session)
	if _session != null and not _session.status_changed.is_connected(_refresh_compass):
		_session.status_changed.connect(_refresh_compass)
	if Kit.is_progress(_session, SOLVED_KEY) and not _solved:
		_solved = true
		_state.assign(TARGET)
		_refresh()
		_apply_solved(false)
	_refresh_compass()


func is_solved() -> bool:
	return _solved


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_POS + Vector3(0, 0, 1.3))


func get_seal_body() -> StaticBody3D:
	return _seal_body


func get_switch_count() -> int:
	return _switches.size()


func get_switch_interactable(index: int) -> Node3D:
	return _switches[index]["item"] as Node3D


## World position clear of every solid, 1.56 m from the switch (between four pedestals).
func get_switch_stand(index: int) -> Vector3:
	return to_global(_switch_pos(index) + Vector3(SPACING * 0.5, 0, SPACING * 0.5))


func get_reset_interactable() -> Node3D:
	return _reset_item


func get_solution() -> Array[int]:
	return SOLUTION.duplicate()


## Current lit state of the nine switches.
func get_progress() -> Array[bool]:
	return _state.duplicate()


func get_target() -> Array[bool]:
	return TARGET.duplicate()


func get_affected(index: int) -> Array[int]:
	var row := floori(index / float(GRID))
	var col := index % GRID
	var result: Array[int] = [index]
	if row > 0:
		result.append(index - GRID)
	if row < GRID - 1:
		result.append(index + GRID)
	if col > 0:
		result.append(index - 1)
	if col < GRID - 1:
		result.append(index + 1)
	return result


## Same effect as pressing E on the switch.
func press_switch(index: int) -> bool:
	if _solved or index < 0 or index >= _switches.size():
		return false
	for i in get_affected(index):
		_state[i] = not _state[i]
	Kit.play(self, Kit.SFX_STONE)
	switch_pressed.emit(index)
	_refresh()
	if _state == TARGET:
		_solve()
	else:
		var ok := _match_count()
		_say("Tekanan %d/9 cocok - baca papan target" % ok, Style.TEXT)
	return true


func reset_switches() -> bool:
	if _solved:
		return false
	_state.assign(_start_state)
	Kit.play(self, Kit.SFX_TICK)
	_refresh()
	_say("Tekanan dibuang - saklar kembali ke awal", Style.GOLD)
	return true

# ------------------------------------------------------------------ logic

func _match_count() -> int:
	var n := 0
	for i in _state.size():
		if _state[i] == TARGET[i]:
			n += 1
	return n


func _solve() -> void:
	_solved = true
	Kit.mark_progress(_session, SOLVED_KEY)
	_apply_solved(true)
	solved.emit()


func _apply_solved(animate: bool) -> void:
	for sw in _switches:
		(sw["light"] as OmniLight3D).light_color = Style.GOLD
	_gate_label.text = "PINTU AIR TERBUKA"
	_gate_label.modulate = Color(0.6, 1.0, 0.7)
	if _seal_body != null:
		_seal_body.set_deferred(&"collision_layer", 0)
	if animate:
		Kit.play(self, Kit.SFX_SPELL)
		Kit.play(self, Kit.SFX_LOCK)
		_say("Tekanan stabil! Pintu Air terbuka - ambil artefak.", Color(0.6, 1.0, 0.7))
		var tween := create_tween().set_parallel(true)
		tween.tween_property(_seal_body, "position:y", -1.6, 1.4).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(_seal_mat, "albedo_color:a", 0.0, 1.4)
	else:
		_seal_body.position.y = -1.6
		_say("Pintu Air terbuka", Color(0.6, 1.0, 0.7))


func _refresh() -> void:
	for i in _switches.size():
		var sw := _switches[i]
		var on: bool = _state[i]
		var top_mat: StandardMaterial3D = sw["top_mat"]
		var light: OmniLight3D = sw["light"]
		if on:
			Kit.set_glow(top_mat, Style.TEAL, 2.6)
			light.light_energy = 0.9
			light.visible = true
		else:
			Kit.set_glow(top_mat, Style.STONE_DARK, 0.0)
			light.light_energy = 0.0
			light.visible = false
		var dot: StandardMaterial3D = _board_dots[i]
		var mark := _board_marks[i]
		if on == TARGET[i]:
			Kit.set_glow(dot, Style.TEAL, 2.2)
			mark.scale = Vector3.ONE
		else:
			Kit.set_glow(dot, Style.CORAL, 1.2)
			mark.scale = Vector3(0.3, 1.0, 1.0)
	_count_label.text = "Cocok %d/9" % _match_count()


func _say(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.modulate = color


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected: bool = _session != null and _session.is_collected(ARTIFACT_ID)
	_compass.set_meta(&"done", collected)
	_compass.set_meta(&"hint", "Pintu Air terbuka - ambil artefak di ruang pompa" if _solved else "Samakan saklar dengan papan target")


func _switch_pos(index: int) -> Vector3:
	var row := floori(index / float(GRID))
	var col := index % GRID
	return GRID_CENTER + Vector3((col - 1) * SPACING, 0.0, (row - 1) * SPACING)

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	_state.assign(TARGET)
	for p in SOLUTION:
		for i in get_affected(p):
			_state[i] = not _state[i]
	_start_state.assign(_state)
	_build_ruins()
	_build_alcove()
	_build_switches()
	_build_board()
	_build_signs()
	_refresh()
	Style.trim_shadows(self)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Rumah Pompa", "Samakan saklar dengan papan target", ARTIFACT_ID)


func _build_ruins() -> void:
	Kit.tile_floor(self, -10.0, 10.0, -10.0, 10.0, 0.0, false)
	for pos in [Vector3(-10, 0, -9.5), Vector3(10, 0, -9.5), Vector3(10, 0, 9.5), Vector3(-10, 0, 9.5)]:
		Style.corner_pillar(self, pos)
	Kit.dungeon(self, "rubble_half", Vector3(-8.0, 0, -8.0), 30.0)
	Kit.dungeon(self, "rubble_large", Vector3(8.5, 0, 6.5), 120.0, 0.7)
	for pos in [Vector3(-9.2, 0, -5.5), Vector3(8.8, 0, -3.0)]:
		Kit.dungeon(self, "barrel_large", pos)
		Kit.cylinder_body(self, "BarrelCollision", pos + Vector3(0, 0.6, 0), 0.5, 1.2)
	# Pumps: teal tanks joined by pipes running over the alcove wall.
	var tank_mat := Kit.material(Style.TEAL_DEEP, 0.0, 1.0, 0.5)
	var band_mat := Kit.material(Style.TEAL, 2.2)
	var brass := Kit.material(Style.BRASS, 0.0, 1.0, 0.4)
	for z in [-5.5, -8.3]:
		Kit.cylinder_body(self, "PumpTank", Vector3(6.8, 1.4, z), 1.2, 2.8, tank_mat)
		Kit.cylinder_body(self, "TankBand", Vector3(6.8, 1.8, z), 1.23, 0.14, band_mat).collision_layer = 0
		Style.pipe(self, "PipeUp", Vector3(6.8, 2.8, z), Vector3(6.8, 3.7, z), 0.2, brass)
	Style.pipe(self, "PipeLink", Vector3(6.8, 3.7, -8.3), Vector3(6.8, 3.7, -5.5), 0.2, brass)
	Style.pipe(self, "PipeToGate", Vector3(6.8, 3.7, -5.5), Vector3(1.4, 3.7, -5.5), 0.2, brass)
	Style.pipe(self, "PipeDrop", Vector3(1.4, 3.7, -5.5), Vector3(1.4, 2.9, -5.5), 0.2, brass)
	Style.pipe(self, "CopperLine", Vector3(-9.6, 0.22, -2.0), Vector3(-9.6, 0.22, 6.6), 0.16, brass)


func _build_alcove() -> void:
	var wall := Style.stone(true)
	Kit.box_body(self, "AlcoveWest", Vector3(-2.2, 1.6, -6.2), Vector3(0.6, 3.2, 5.8), wall)
	Kit.box_body(self, "AlcoveEast", Vector3(2.2, 1.6, -6.2), Vector3(0.6, 3.2, 5.8), wall)
	Kit.box_body(self, "AlcoveBack", Vector3(0, 1.6, -9.1), Vector3(5.0, 3.2, 0.6), wall)
	Kit.box_mesh(self, "GateLintel", Vector3(0, 3.35, -3.3), Vector3(4.4, 0.5, 0.7), Style.stone())
	Kit.box_mesh(self, "GateGlowStrip", Vector3(0, 3.05, -3.0), Vector3(3.8, 0.06, 0.06), Kit.material(Style.TEAL, 2.4))
	_seal_mat = Kit.material(Style.TEAL, 1.4, 0.5)
	_seal_body = Kit.box_body(self, "Floodgate", SEAL_POS, Vector3(3.8, 3.0, 0.4), _seal_mat)
	for i in 5:
		Kit.box_mesh(_seal_body, "Bar", Vector3(-1.6 + i * 0.8, 0, 0.22), Vector3(0.12, 3.0, 0.08), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	_gate_label = Kit.label(self, "PINTU AIR TERKUNCI", Vector3(0, 3.9, -2.9), 40, 0.007, Color(0.7, 0.95, 1.0), true)
	_gate_label.name = "GateLabel"
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Rumah Pompa", ARTIFACT_POS)


func _build_switches() -> void:
	var base_mat := Style.stone()
	var conduit := Kit.material(Style.TEAL, 1.2)
	for i in GRID * GRID:
		var pos := _switch_pos(i)
		Kit.cylinder_body(self, "SwitchBase%d" % i, pos + Vector3(0, 0.45, 0), 0.5, 0.9, base_mat)
		var top_mat := Kit.material(Style.STONE_DARK)
		var top := MeshInstance3D.new()
		top.name = "SwitchTop%d" % i
		var disc := CylinderMesh.new()
		disc.top_radius = 0.38
		disc.bottom_radius = 0.38
		disc.height = 0.06
		top.mesh = disc
		top.material_override = top_mat
		top.position = pos + Vector3(0, 0.93, 0)
		add_child(top)
		var light := OmniLight3D.new()
		light.light_color = Style.TEAL
		light.light_energy = 0.0
		light.omni_range = 2.6
		light.position = pos + Vector3(0, 1.4, 0)
		add_child(light)
		Kit.label(self, str(i + 1), pos + Vector3(0, 1.25, 0), 44, 0.007, Style.TEXT, true)
		var item := Kit.interactable(self, "Switch%d" % i, pos, "", 1.0)
		item.prompt_callable = _switch_prompt.bind(i)
		item.enabled_callable = _switch_enabled
		item.interact_callable = _switch_interact.bind(i)
		_switches.append({"item": item, "top_mat": top_mat, "light": light})
		# Conduits show which switches are linked (right and down neighbours).
		if i % GRID < GRID - 1:
			Kit.box_mesh(self, "ConduitH%d" % i, pos + Vector3(SPACING * 0.5, 0.02, 0), Vector3(SPACING - 1.0, 0.03, 0.12), conduit)
		if i < GRID * (GRID - 1):
			Kit.box_mesh(self, "ConduitV%d" % i, pos + Vector3(0, 0.02, SPACING * 0.5), Vector3(0.12, 0.03, SPACING - 1.0), conduit)
	# Reset valve
	Kit.cylinder_body(self, "ResetBase", RESET_POS + Vector3(0, 0.35, 0), 0.4, 0.7, base_mat)
	Kit.cylinder_body(self, "ResetKnob", RESET_POS + Vector3(0, 0.78, 0), 0.25, 0.14, Kit.material(Style.WARM, 1.6)).collision_layer = 0
	_reset_item = Kit.interactable(self, "ResetValve", RESET_POS, "Buang Tekanan (setel ulang saklar)", 0.9)
	_reset_item.enabled_callable = _switch_enabled
	_reset_item.interact_callable = func(_p: Node) -> bool: return reset_switches()
	Kit.label(self, "BUANG TEKANAN", RESET_POS + Vector3(0.0, 1.15, 0.7), 30, 0.006, Style.WARM, true)
	_status_label = Kit.label(self, "Samakan saklar dengan papan target", Vector3(-5.2, 5.0, 0.4), 36, 0.008, Style.TEXT, true)
	_status_label.name = "StatusLabel"


func _build_board() -> void:
	var holder := Node3D.new()
	holder.name = "TargetBoard"
	holder.position = BOARD_CENTER
	add_child(holder)
	Kit.box_body(holder, "Back", Vector3.ZERO, Vector3(3.4, 3.2, 0.25), Style.stone())
	for sx in [-1.5, 1.5]:
		Kit.box_body(holder, "Post", Vector3(sx, -1.6, 0), Vector3(0.3, 2.2, 0.3), Style.stone(true))
	Kit.box_mesh(holder, "Rim", Vector3(0, 1.62, 0), Vector3(3.4, 0.06, 0.3), Kit.material(Style.TEAL, 2.0))
	Kit.label(holder, "TEKANAN TARGET", Vector3(0, 1.3, 0.14), 36, 0.0055, Style.GOLD)
	_count_label = Kit.label(holder, "Cocok 0/9", Vector3(0, -1.35, 0.14), 36, 0.0055, Style.TEXT)
	_count_label.name = "MatchCount"
	var on_mat := Kit.material(Style.TEAL, 2.4)
	var off_mat := Kit.material(Style.STONE_DARK)
	for i in GRID * GRID:
		var row := floori(i / float(GRID))
		var col := i % GRID
		var lamp_pos := Vector3((col - 1) * 0.9, (1 - row) * 0.8 + 0.1, 0.15)
		var lamp := Kit.box_mesh(holder, "Lamp%d" % i, lamp_pos, Vector3(0.58, 0.42, 0.08), on_mat if TARGET[i] else off_mat)
		lamp.name = "Lamp%d" % i
		# The lamp carries its switch number so the board reads as a map of the switches, not just a colour pattern.
		var number := Kit.label(holder, str(i + 1), lamp_pos + Vector3(0, 0, 0.05), 44, 0.0055, Color(0.02, 0.12, 0.14) if TARGET[i] else Style.TEXT)
		number.name = "LampNumber%d" % i
		var dot_mat := Kit.material(Style.CORAL, 1.2)
		_board_dots.append(dot_mat)
		# Wide bar = this switch matches, short stub = it does not (colour is only the second cue).
		_board_marks.append(Kit.box_mesh(holder, "Match%d" % i, lamp_pos + Vector3(0, -0.31, 0), Vector3(0.4, 0.07, 0.06), dot_mat))


func _build_signs() -> void:
	Style.sign_board(self, "SignLink", Vector3(-9.0, 0, 3.0), 90.0, Vector2(2.8, 2.2),
		"SAKLAR TEKANAN\nTiap saklar membalik\ndirinya dan 4 tetangga:\natas, bawah, kiri, kanan.\n(garis teal = terhubung)", 34)
	Style.sign_board(self, "SignHint", Vector3(-1.2, 0, 4.4), -90.0, Vector2(2.8, 2.2),
		"CATATAN PEMOMPA\nTekan dua kali = kembali.\nUrutan tidak penting.\nHanya 3 tekanan yang\ndiperlukan.", 34)
	Style.sign_board(self, "SignName", Vector3(2.6, 0, 8.4), 0.0, Vector2(3.0, 1.2),
		"RUMAH POMPA\nReruntuhan Pasang", 40, Style.TEAL)


func _switch_prompt(index: int) -> String:
	return "Tekan Saklar %d (%s)" % [index + 1, "aktif" if _state[index] else "mati"]


func _switch_enabled(_player: Node) -> bool:
	return not _solved


func _switch_interact(_player: Node, index: int) -> bool:
	return press_switch(index)
