extends Node3D
## Katup Pasang (energy trial): four sluice valves, each with a water level 0..3. Interacting with a valve raises its
## level by one (3 wraps to 0). Three stone tablets give ordering clues (X lebih rendah dari Y); each tablet lamp turns teal
## while its clue holds. All three clues true = one chain of strictly increasing levels = unique solution, which opens
## the Pintu Pasang doors in front of the artifact.
##
## Module-local layout (centre at origin, entry from +z, all collision within +/-10.5 m):
##   Sluice frames z=4, x=-6,-2,2,6 (index 0..3 = Jingga, Teal, Emas, Karang). Valve wheels z=6.4 (stand z=7.6).
##   Clue tablets z=0.6 (x=-6,0,6, raised so gates never hide them). Pintu Pasang (0,1.5,-4.5). Artifact (0,0,-7.4).
##
## Interface: setup(player, session), is_solved(), get_artifact(), get_artifact_stand() (world), get_valve_count(),
## get_valve_interactable(i), get_valve_stand(i) (world), get_levels(), get_target_levels(), get_press_order()
## (valve indices to interact with, in order, from the CURRENT levels; order is free), get_clue_states(), turn_valve(i),
## get_seal_bodies(). Session key puzzle_progress[&"energy_path"], artifact id &"energy_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/tidal_style.gd")

signal solved
signal valve_turned(index: int, level: int)

const SOLVED_KEY := &"energy_path"
const ARTIFACT_ID := &"energy_artifact"
const LEVELS := 4
const GATE_Z := 4.0
const VALVE_Z := 6.4
const GATE_XS: Array[float] = [-6.0, -2.0, 2.0, 6.0]
const NAMES: Array[String] = ["Jingga", "Teal", "Emas", "Karang"]
const COLORS: Array[Color] = [Style.WARM, Style.TEAL, Style.GOLD, Style.CORAL]
## Each clue: [lower valve, higher valve]. Teal < Karang < Jingga < Emas.
const CLUES: Array[Vector2i] = [Vector2i(1, 3), Vector2i(3, 0), Vector2i(0, 2)]
const TARGET_LEVELS: Array[int] = [2, 0, 3, 1]
const START_LEVELS: Array[int] = [3, 2, 1, 0]
const SEAL_Z := -4.5
const ARTIFACT_POS := Vector3(0.0, 0.0, -7.4)

var _session: Node
var _built := false
var _solved := false
var _levels: Array[int] = []
var _valves: Array[Dictionary] = []
var _tablets: Array[Dictionary] = []
var _status_label: Label3D
var _door_label: Label3D
var _door_bodies: Array[StaticBody3D] = []
var _door_mat: StandardMaterial3D
var _artifact: Node3D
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
		_levels.assign(TARGET_LEVELS)
		_refresh(false)
		_apply_solved(false)
	_refresh_compass()


func is_solved() -> bool:
	return _solved


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_POS + Vector3(0, 0, 1.4))


func get_seal_bodies() -> Array[StaticBody3D]:
	return _door_bodies.duplicate()


func get_valve_count() -> int:
	return _valves.size()


func get_valve_interactable(index: int) -> Node3D:
	return _valves[index]["item"] as Node3D


func get_valve_stand(index: int) -> Vector3:
	return to_global(Vector3(GATE_XS[index], 0.0, VALVE_Z + 1.2))


func get_levels() -> Array[int]:
	return _levels.duplicate()


func get_target_levels() -> Array[int]:
	return TARGET_LEVELS.duplicate()


## Valve indices to interact with (each valve repeated as often as needed) to reach the target from the current levels.
func get_press_order() -> Array[int]:
	var order: Array[int] = []
	for i in _levels.size():
		var presses := posmod(TARGET_LEVELS[i] - _levels[i], LEVELS)
		for _n in presses:
			order.append(i)
	return order


## One bool per clue tablet: true while the clue currently holds.
func get_clue_states() -> Array[bool]:
	var states: Array[bool] = []
	for clue in CLUES:
		states.append(_levels[clue.x] < _levels[clue.y])
	return states


## Same effect as pressing E on the valve.
func turn_valve(index: int) -> bool:
	if _solved or index < 0 or index >= _valves.size():
		return false
	_levels[index] = (_levels[index] + 1) % LEVELS
	Kit.play(self, Kit.SFX_STONES)
	valve_turned.emit(index, _levels[index])
	_refresh(true)
	var states := get_clue_states()
	if not states.has(false):
		_solve()
	else:
		var holds := states.count(true)
		_say("Katup %s level %d - prasasti benar %d/3" % [NAMES[index], _levels[index], holds], Style.TEXT)
	return true

# ------------------------------------------------------------------ logic

func _solve() -> void:
	_solved = true
	Kit.mark_progress(_session, SOLVED_KEY)
	_apply_solved(true)
	solved.emit()


func _apply_solved(animate: bool) -> void:
	for body in _door_bodies:
		body.set_deferred(&"collision_layer", 0)
	_door_label.text = "PINTU PASANG TERBUKA"
	_door_label.modulate = Color(0.6, 1.0, 0.7)
	var sides := [-1.0, 1.0]
	for i in _door_bodies.size():
		var target_x: float = sides[i] * 2.9
		if animate:
			create_tween().tween_property(_door_bodies[i], "position:x", target_x, 1.3).set_trans(Tween.TRANS_QUAD)
		else:
			_door_bodies[i].position.x = target_x
	if animate:
		Kit.play(self, Kit.SFX_SPELL)
		Kit.play(self, Kit.SFX_LOCK)
		_say("Pasang seimbang! Pintu Pasang terbuka - ambil artefak.", Color(0.6, 1.0, 0.7))
	else:
		_say("Pintu Pasang terbuka", Color(0.6, 1.0, 0.7))


func _gate_height(level: int) -> float:
	return 0.15 + level * 0.45 + 0.5


func _refresh(animate: bool) -> void:
	for i in _valves.size():
		var v := _valves[i]
		var level := _levels[i]
		var slab: Node3D = v["slab"]
		var water: Node3D = v["water"]
		var wheel: Node3D = v["wheel"]
		var water_h := 0.25 + level * 0.5
		var slab_y := _gate_height(level)
		var spin := -90.0 * float(level)
		if animate:
			var tween := create_tween().set_parallel(true)
			tween.tween_property(slab, "position:y", slab_y, 0.45).set_trans(Tween.TRANS_QUAD)
			tween.tween_property(water, "scale:y", water_h, 0.45)
			tween.tween_property(water, "position:y", water_h * 0.5, 0.45)
			tween.tween_property(wheel, "rotation_degrees:y", spin, 0.45)
		else:
			slab.position.y = slab_y
			water.scale.y = water_h
			water.position.y = water_h * 0.5
			wheel.rotation_degrees.y = spin
		(v["label"] as Label3D).text = "%s\nLevel %d" % [NAMES[i], level]
	var states := get_clue_states()
	for k in _tablets.size():
		var ok: bool = states[k]
		Kit.set_glow(_tablets[k]["lamp_mat"], Style.TEAL if ok else Style.CORAL, 2.4 if ok else 1.2)
		(_tablets[k]["text"] as Label3D).text = _tablet_text(k, ok)


func _say(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.modulate = color


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected: bool = _session != null and _session.is_collected(ARTIFACT_ID)
	_compass.set_meta(&"done", collected)
	_compass.set_meta(&"hint", "Pintu Pasang terbuka - ambil artefak" if _solved else "Atur level katup sesuai tiga prasasti")

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	_levels.assign(START_LEVELS)
	_build_ruins()
	_build_alcove()
	for i in GATE_XS.size():
		_build_valve(i)
	_build_tablets()
	_build_signs()
	_refresh(false)
	Style.trim_shadows(self)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Katup Pasang", "Atur level katup sesuai tiga prasasti", ARTIFACT_ID)


func _build_ruins() -> void:
	Kit.tile_floor(self, -10.0, 10.0, -10.0, 10.0, 0.0, false)
	for pos in [Vector3(-10, 0, -9.5), Vector3(10, 0, -9.5), Vector3(10, 0, 9.5), Vector3(-10, 0, 9.5)]:
		Style.corner_pillar(self, pos)
	Kit.dungeon(self, "rubble_large", Vector3(-8.5, 0, -2.0), 40.0, 0.8)
	Kit.dungeon(self, "rubble_half", Vector3(8.5, 0, -3.5), 200.0)
	Kit.dungeon(self, "crates_stacked", Vector3(8.8, 0, 8.0), 15.0)
	Kit.box_body(self, "CratesCollision", Vector3(8.8, 0.8, 8.0), Vector3(1.8, 1.6, 1.8))
	var brass := Kit.material(Style.BRASS, 0.0, 1.0, 0.4)
	Style.pipe(self, "MainChannel", Vector3(-9.6, 0.25, 9.0), Vector3(-9.6, 0.25, -8.0), 0.25, Kit.material(Style.TEAL_DEEP, 0.8, 1.0, 0.5))
	Style.pipe(self, "ChannelBrass", Vector3(-9.6, 0.62, 9.0), Vector3(-9.6, 0.62, -8.0), 0.07, brass)


func _build_alcove() -> void:
	var wall := Style.stone(true)
	Kit.box_body(self, "AlcoveWest", Vector3(-2.2, 1.6, -7.4), Vector3(0.6, 3.2, 5.8), wall)
	Kit.box_body(self, "AlcoveEast", Vector3(2.2, 1.6, -7.4), Vector3(0.6, 3.2, 5.8), wall)
	Kit.box_body(self, "AlcoveBack", Vector3(0, 1.6, -10.1), Vector3(5.0, 3.2, 0.6), wall)
	Kit.box_mesh(self, "DoorLintel", Vector3(0, 3.4, SEAL_Z), Vector3(4.4, 0.5, 0.7), Style.stone())
	_door_mat = Kit.material(Style.TEAL_DEEP, 0.9, 0.8)
	for side in [-1.0, 1.0]:
		var door := Kit.box_body(self, "Door%s" % ("West" if side < 0 else "East"), Vector3(side * 0.95, 1.5, SEAL_Z), Vector3(1.9, 3.0, 0.4), _door_mat)
		Kit.box_mesh(door, "Glow", Vector3(-side * 0.8, 0, 0.22), Vector3(0.1, 2.6, 0.06), Kit.material(Style.TEAL, 2.4))
		_door_bodies.append(door)
	_door_label = Kit.label(self, "PINTU PASANG TERKUNCI", Vector3(0, 4.2, SEAL_Z + 0.5), 40, 0.007, Color(0.7, 0.95, 1.0), true)
	_door_label.name = "DoorLabel"
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Katup Pasang", ARTIFACT_POS)


func _build_valve(index: int) -> void:
	var x: float = GATE_XS[index]
	var color: Color = COLORS[index]
	var stone := Style.stone()
	# Sluice frame (posts collide, lintel and gate are visual).
	for sx in [-1.15, 1.15]:
		Kit.cylinder_body(self, "Post%d_%d" % [index, int(sx * 10)], Vector3(x + sx, 1.6, GATE_Z), 0.22, 3.2, stone)
	Kit.box_mesh(self, "Lintel%d" % index, Vector3(x, 3.3, GATE_Z), Vector3(2.8, 0.3, 0.5), stone)
	Kit.box_mesh(self, "ColorBand%d" % index, Vector3(x, 3.0, GATE_Z + 0.27), Vector3(2.0, 0.12, 0.05), Kit.material(color, 2.2))
	var slab := Kit.box_mesh(self, "Gate%d" % index, Vector3(x, _gate_height(0), GATE_Z), Vector3(1.9, 1.0, 0.2), Kit.material(color.lerp(Style.STONE, 0.35), 0.6, 1.0, 0.6))
	var water := Kit.box_mesh(self, "Water%d" % index, Vector3(x, 0.125, GATE_Z - 0.7), Vector3(1.9, 1.0, 0.7), Kit.material(Style.TEAL, 1.0, 0.45))
	# Level ticks on the right post: 0..3 beside the slab's resting heights.
	for lvl in LEVELS:
		Kit.label(self, str(lvl), Vector3(x + 1.15, _gate_height(lvl), GATE_Z + 0.26), 30, 0.005, Style.TEXT)
	# Valve control.
	var pos := Vector3(x, 0.0, VALVE_Z)
	Kit.cylinder_body(self, "ValveBase%d" % index, pos + Vector3(0, 0.5, 0), 0.4, 1.0, stone)
	var wheel := Node3D.new()
	wheel.name = "Wheel%d" % index
	wheel.position = pos + Vector3(0, 1.08, 0)
	add_child(wheel)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.22
	torus.outer_radius = 0.38
	var rim := MeshInstance3D.new()
	rim.mesh = torus
	rim.material_override = Kit.material(color, 1.6, 1.0, 0.4)
	wheel.add_child(rim)
	Kit.box_mesh(wheel, "Spoke", Vector3.ZERO, Vector3(0.75, 0.05, 0.07), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	Kit.box_mesh(wheel, "SpokeCross", Vector3.ZERO, Vector3(0.07, 0.05, 0.75), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	Kit.box_mesh(wheel, "Pointer", Vector3(0.0, 0.06, -0.3), Vector3(0.08, 0.08, 0.2), Kit.material(Color.WHITE, 2.0))
	var label := Kit.label(self, "", pos + Vector3(0, 2.0, 0), 34, 0.0065, color, true)
	label.name = "ValveLabel%d" % index
	var item := Kit.interactable(self, "Valve%d" % index, pos, "", 1.22)
	item.prompt_callable = _valve_prompt.bind(index)
	item.enabled_callable = _valve_enabled
	item.interact_callable = _valve_interact.bind(index)
	_valves.append({"item": item, "slab": slab, "water": water, "wheel": wheel, "label": label})


## Tablet text: title with live BENAR/BELUM status, the clue in words, and the same clue as a "<" chain so it reads at a glance.
func _tablet_text(k: int, holds: bool) -> String:
	var clue := CLUES[k]
	return "PRASASTI %d - %s\nKatup %s lebih\nrendah dari %s\n%s < %s" % [k + 1, "BENAR" if holds else "BELUM", NAMES[clue.x], NAMES[clue.y], NAMES[clue.x], NAMES[clue.y]]


func _build_tablets() -> void:
	var xs: Array[float] = [-6.0, 0.0, 6.0]
	for k in CLUES.size():
		var holder := Style.sign_board(self, "Tablet%d" % k, Vector3(xs[k], 0, 0.6), 0.0, Vector2(3.7, 1.9), _tablet_text(k, false), 42, Style.TEXT, 3.7)
		(holder.get_node(^"Text") as Label3D).pixel_size = 0.007
		var lamp_mat := Kit.material(Style.CORAL, 1.2)
		Kit.box_mesh(holder, "ClueLamp", Vector3(1.68, 3.7 + 1.9 - 0.2, 0.13), Vector3(0.3, 0.2, 0.06), lamp_mat)
		_tablets.append({"lamp_mat": lamp_mat, "text": holder.get_node(^"Text")})
	_status_label = Kit.label(self, "Atur level katup sesuai prasasti", Vector3(0, 6.5, 0.6), 38, 0.008, Style.TEXT, true)
	_status_label.name = "StatusLabel"


func _build_signs() -> void:
	Style.sign_board(self, "SignRules", Vector3(-9.0, 0, 5.5), 90.0, Vector2(2.8, 2.2),
		"KATUP PASANG\nPutar katup: level +1\n(0 > 1 > 2 > 3 > 0).\nLevel 0 terendah.\nLampu teal = prasasti benar", 34)
	Style.sign_board(self, "SignName", Vector3(3.2, 0, 9.0), 0.0, Vector2(3.0, 1.2),
		"KATUP PASANG\nReruntuhan Pasang", 40, Style.WARM)


func _valve_prompt(index: int) -> String:
	return "Putar Katup %s (level %d > %d)" % [NAMES[index], _levels[index], (_levels[index] + 1) % LEVELS]


func _valve_enabled(_player: Node) -> bool:
	return not _solved


func _valve_interact(_player: Node, index: int) -> bool:
	return turn_valve(index)
