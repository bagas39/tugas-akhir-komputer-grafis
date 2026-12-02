extends Node3D
## Kebun Cermin (symbol trial): a lantern fires a visible amber ray east along z=2 across a 2 m grid. Five reflectors stand on
## FIXED grid points; interacting rotates one by 45 deg (0 > 45 > 90 > 135 > 0). The ray is traced mechanically, segment by
## segment, and drawn as real beam pieces:
##   * 45 deg / 135 deg mirror: the ray turns 90 deg ("\" east>south, "/" east>north).
##   * edge-on (mirror line parallel to the ray, 0 deg or 90 deg): the ray passes straight through.
##   * face-on (mirror line perpendicular to the ray): the ray is absorbed and stops there.
##   * a stone pillar at (2,0) stops the ray; walls end it. A revisited (point, direction) ends it as a loop (finite).
## The ray reaching the Lensa Mercusuar from the south opens the Gerbang Cermin in front of the artifact. Solved is the trace,
## never a colour: every mirror shows its letter, angle, symbol and what the ray does to it in text; the status line spells out the path.
##
## Module-local layout (centre at origin, entry from +z, ALL collision within +/-5.2 m so the flat pad covers it):
##   Lantern (-4.4,2). Mirrors A(-2,2) B(-2,-2) C(2,-2) D(4,-2) E(2,2). Pillar (2,0). Lens (4,-3.8).
##   Gerbang (0,1.5,-3.0), artifact (0,0,-4.1). Mirror stands: mirror + (-1, +1) (a free cell centre).
##
## Interface: setup(player, session), is_solved(), get_artifact(), get_artifact_stand() (world), get_mirror_count(),
## get_mirror_interactable(i), get_mirror_stand(i) (world), get_angles() (degrees now), get_solution_angles(), get_press_order()
## (mirror indices to press, minimal, from the CURRENT angles), rotate_mirror(i), get_trace() ({points (world, y=beam height),
## hits [letters], outcomes, end, solved}), get_beam_pieces(), get_seal_bodies().
## Session key puzzle_progress[&"symbol_pillars"], artifact id &"forest_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/lighthouse_style.gd")

signal solved
signal mirror_rotated(index: int, angle: int)

const SOLVED_KEY := &"symbol_pillars"
const ANGLES_KEY := &"lighthouse_mirror_angles"
const ARTIFACT_ID := &"forest_artifact"
const ANGLES: Array[int] = [0, 45, 90, 135]
const LETTERS: Array[String] = ["A", "B", "C", "D", "E"]
const MIRROR_POS: Array[Vector2] = [Vector2(-2, 2), Vector2(-2, -2), Vector2(2, -2), Vector2(4, -2), Vector2(2, 2)]
## Starting angle indices (degrees 45, 90, 135, 0, 135): nothing reaches the lens.
const START: Array[int] = [1, 2, 3, 0, 3]
const LANTERN_POS := Vector2(-4.4, 2.0)
const RAY_START := Vector2(-3.95, 2.0)
const PILLAR_POS := Vector2(2.0, 0.0)
const PILLAR_RADIUS := 0.6
const LENS_POS := Vector2(4.0, -3.8)
const LENS_RADIUS := 0.4
const BOUND := 4.8
const BEAM_Y := 1.15
const MAX_STEPS := 16
const MAX_PIECES := 8
const GATE_POS := Vector3(0.0, 1.5, -3.0)
const ARTIFACT_POS := Vector3(0.0, 0.0, -4.1)
const REVEAL_STEP := 0.09

var _session: Node
var _built := false
var _solved := false
var _angle_idx: Array[int] = []
var _mirrors: Array[Dictionary] = []
var _pieces: Array[MeshInstance3D] = []
var _end_spark: MeshInstance3D
var _end_label: Label3D
var _lens_label: Label3D
var _lens_dome: MeshInstance3D
var _status_label: Label3D
var _gate_label: Label3D
var _door_bodies: Array[StaticBody3D] = []
var _artifact: Node3D
var _compass: Node3D
var _trace: Dictionary = {}
var _reveal: Tween


func _ready() -> void:

	_build()
## Partial progress lives in session.puzzle_progress[ANGLES_KEY] (five indices 0..3, a fresh copy per write).
func _store_angles() -> void:
	if _session == null:
		return
	var copy: Array = []
	copy.assign(_angle_idx)
	_session.puzzle_progress[ANGLES_KEY] = copy
	_session.status_changed.emit()


func _restore_angles() -> void:
	if _session == null:
		return
	var saved: Variant = _session.puzzle_progress.get(ANGLES_KEY)
	if not (saved is Array) or (saved as Array).size() != MIRROR_POS.size():
		return
	var restored: Array[int] = []
	for v in saved:
		if not (v is int or v is float) or int(v) != v or int(v) < 0 or int(v) >= ANGLES.size():
			return
		restored.append(int(v))
	_angle_idx.assign(restored)
	_retrace(false)




func setup(_player: Node3D, session: Node = null) -> void:
	_build()
	_session = Kit.resolve_session(get_tree(), session)
	if _session != null and not _session.status_changed.is_connected(_refresh_compass):
		_session.status_changed.connect(_refresh_compass)
	_restore_angles()
	if Kit.is_progress(_session, SOLVED_KEY) and not _solved:
		_solved = true
		_angle_idx.assign(_best_solution(_angle_idx)["state"])
		_retrace(false)
		_apply_solved(false)
	_refresh_compass()


func is_solved() -> bool:
	return _solved


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_POS + Vector3(0, 0, 1.5))


func get_seal_bodies() -> Array[StaticBody3D]:
	return _door_bodies.duplicate()


func get_mirror_count() -> int:
	return _mirrors.size()


func get_mirror_interactable(index: int) -> Node3D:
	return _mirrors[index]["item"] as Node3D


func get_mirror_stand(index: int) -> Vector3:
	var p := MIRROR_POS[index]
	return to_global(Vector3(p.x - 1.0, 0.0, p.y + 1.0))


func get_angles() -> Array[int]:
	var result: Array[int] = []
	for i in _angle_idx:
		result.append(ANGLES[i])
	return result


## Angles (degrees) of the cheapest solved configuration from the current angles.
func get_solution_angles() -> Array[int]:
	var result: Array[int] = []
	for i in _best_solution(_angle_idx)["state"]:
		result.append(ANGLES[i])
	return result


## Mirror indices to interact with (a mirror repeats once per 45 deg step) to solve from the current angles.
func get_press_order() -> Array[int]:
	var order: Array[int] = []
	var best := _best_solution(_angle_idx)
	for i in _angle_idx.size():
		for _n in posmod(int(best["state"][i]) - _angle_idx[i], ANGLES.size()):
			order.append(i)
	return order


## World-space trace of the current ray: points (polyline), hits (mirror letters in order reached), outcomes
## ("A: belok" / "B: lurus" / "C: terserap"), end (&"lens" | &"wall" | &"pillar" | &"face" | &"loop"), solved.
func get_trace() -> Dictionary:
	var out := _trace.duplicate()
	var pts: Array[Vector3] = []
	for p: Vector2 in _trace["points"]:
		pts.append(to_global(Vector3(p.x, BEAM_Y, p.y)))
	out["points"] = pts
	return out


func get_beam_pieces() -> Array[MeshInstance3D]:
	return _pieces.duplicate()


## Same effect as pressing E on mirror `index`.
func rotate_mirror(index: int) -> bool:
	if _solved or index < 0 or index >= _mirrors.size():
		return false
	_angle_idx[index] = (_angle_idx[index] + 1) % ANGLES.size()
	Kit.play(self, Kit.SFX_STONE)
	_store_angles()
	mirror_rotated.emit(index, ANGLES[_angle_idx[index]])
	_retrace(true)
	if _trace["solved"]:
		_solve()
	return true

# ------------------------------------------------------------------ logic

static func _mirror_dir(angle_deg: int) -> Vector2:
	return Vector2(cos(deg_to_rad(angle_deg)), sin(deg_to_rad(angle_deg)))


## Pure trace over a state (angle indices); positions are local (x, z).
static func trace_state(state: Array) -> Dictionary:
	var points: Array[Vector2] = [RAY_START]
	var hits: Array[String] = []
	var outcomes: Array[String] = []
	var visited := {}
	var pos := RAY_START
	var dir := Vector2i(1, 0)
	var end := &"loop"
	var is_solved := false
	for _step in MAX_STEPS:
		var d := Vector2(dir)
		var best_along := INF
		var best_kind := &""
		var best_index := -1
		for i in MIRROR_POS.size():
			var along := _along(pos, MIRROR_POS[i], d)
			if along < best_along:
				best_along = along
				best_kind = &"mirror"
				best_index = i
		var pa := _along(pos, PILLAR_POS, d)
		if pa < best_along:
			best_along = pa
			best_kind = &"pillar"
		var la := _along(pos, LENS_POS, d)
		if la < best_along:
			best_along = la
			best_kind = &"lens"
		if best_kind == &"":
			points.append(_wall_point(pos, dir))
			end = &"wall"
			break
		if best_kind == &"pillar":
			points.append(pos + d * (best_along - PILLAR_RADIUS))
			end = &"pillar"
			break
		if best_kind == &"lens":
			points.append(pos + d * (best_along - LENS_RADIUS))
			end = &"lens"
			is_solved = dir == Vector2i(0, -1)
			break
		var key := "%d_%d_%d" % [best_index, dir.x, dir.y]
		if visited.has(key):
			end = &"loop"
			break
		visited[key] = true
		pos = MIRROR_POS[best_index]
		points.append(pos)
		hits.append(LETTERS[best_index])
		var t := _mirror_dir(ANGLES[int(state[best_index])])
		var dot := d.dot(t)
		if absf(dot) > 0.99:
			outcomes.append("%s: lurus" % LETTERS[best_index])
		elif absf(dot) < 0.01:
			outcomes.append("%s: terserap" % LETTERS[best_index])
			end = &"face"
			break
		else:
			var r := 2.0 * dot * t - d
			dir = Vector2i(roundi(r.x), roundi(r.y))
			outcomes.append("%s: belok %s" % [LETTERS[best_index], _dir_word(dir)])
	return {"points": points, "hits": hits, "outcomes": outcomes, "end": end, "solved": is_solved}


## Distance along `d` to `target` if it lies on the ray line ahead of `pos`, else INF.
static func _along(pos: Vector2, target: Vector2, d: Vector2) -> float:
	var delta := target - pos
	var along := delta.dot(d)
	if along < 0.05 or absf(delta.cross(d)) > 0.1:
		return INF
	return along


static func _wall_point(pos: Vector2, dir: Vector2i) -> Vector2:
	if dir.x != 0:
		return Vector2(BOUND * dir.x, pos.y)
	return Vector2(pos.x, BOUND * dir.y)


static func _dir_word(dir: Vector2i) -> String:
	if dir.x > 0:
		return "Timur"
	if dir.x < 0:
		return "Barat"
	return "Selatan" if dir.y > 0 else "Utara"


## Fewest 45 deg steps over every angle combination whose trace hits the lens: {state, presses}.
static func _best_solution(from: Array) -> Dictionary:
	var best_state: Array[int] = []
	var best_cost := 1000
	var n := MIRROR_POS.size()
	for code in int(pow(ANGLES.size(), n)):
		var state: Array[int] = []
		var rest := code
		for _i in n:
			state.append(rest % ANGLES.size())
			rest = floori(rest / float(ANGLES.size()))
		var cost := 0
		for i in n:
			cost += posmod(state[i] - int(from[i]), ANGLES.size())
		if cost < best_cost and trace_state(state)["solved"]:
			best_cost = cost
			best_state = state
	return {"state": best_state, "presses": best_cost}


func _retrace(animate: bool) -> void:
	_trace = trace_state(_angle_idx)
	_refresh_beam(animate)
	_refresh_mirrors()
	var path := "Sumber"
	for letter: String in _trace["hits"]:
		path += " > " + letter
	var end: StringName = _trace["end"]
	match end:
		&"lens":
			path += " > Lensa" if _trace["solved"] else " > Lensa (arah salah)"
		&"wall":
			path += " > dinding"
		&"pillar":
			path += " > pilar"
		&"face":
			path += " (terserap)"
		&"loop":
			path += " (berputar)"
	_say("Sinar: %s" % path, Style.OK if _trace["solved"] else Style.TEXT)


func _solve() -> void:
	_solved = true
	Kit.mark_progress(_session, SOLVED_KEY)
	_apply_solved(true)
	solved.emit()


func _apply_solved(animate: bool) -> void:
	for body in _door_bodies:
		body.set_deferred(&"collision_layer", 0)
	_gate_label.text = "GERBANG CERMIN TERBUKA"
	_gate_label.modulate = Style.OK
	for i in _door_bodies.size():
		var target_x: float = [-1.9, 1.9][i]
		if animate:
			create_tween().tween_property(_door_bodies[i], "position:x", target_x, 1.2).set_trans(Tween.TRANS_QUAD)
		else:
			_door_bodies[i].position.x = target_x
	if animate:
		Kit.play(self, Kit.SFX_SPELL)
		Kit.play(self, Kit.SFX_LOCK)
		_say("Sinar tepat di Lensa! Gerbang Cermin terbuka - ambil artefak.", Style.OK)
	_refresh_mirrors()


func _say(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.modulate = color


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected: bool = _session != null and _session.is_collected(ARTIFACT_ID)
	_compass.set_meta(&"done", collected)
	_compass.set_meta(&"hint", "Gerbang Cermin terbuka - ambil artefak" if _solved else "Putar cermin agar sinar mengenai lensa")


## Beam pieces follow the trace; on a change they light up one after another so the ray visibly steps through the mirrors.
func _refresh_beam(animate: bool) -> void:
	if _reveal != null and _reveal.is_valid():
		_reveal.kill()
	var pts: Array[Vector2] = _trace["points"]
	var segments := pts.size() - 1
	var tween: Tween = null
	if animate and is_inside_tree():
		tween = create_tween()
		_reveal = tween
	for i in _pieces.size():
		var piece := _pieces[i]
		if i >= segments:
			piece.visible = false
			continue
		var a := pts[i]
		var b := pts[i + 1]
		var length := a.distance_to(b)
		var mid := (a + b) * 0.5
		piece.position = Vector3(mid.x, BEAM_Y, mid.y)
		piece.scale = Vector3(length, 1.0, 1.0)
		piece.rotation_degrees.y = 0.0 if absf(b.x - a.x) > absf(b.y - a.y) else 90.0
		if tween != null:
			piece.visible = false
			tween.tween_interval(REVEAL_STEP)
			tween.tween_callback(piece.set_visible.bind(true))
		else:
			piece.visible = true
	var end_point := pts[pts.size() - 1]
	_end_spark.position = Vector3(end_point.x, BEAM_Y, end_point.y)
	_end_label.position = Vector3(end_point.x, BEAM_Y + 0.7, end_point.y)
	_end_label.text = _end_text(_trace["end"], _trace["solved"], _trace["hits"])
	var lit: bool = _trace["end"] == &"lens" and _trace["solved"]
	_lens_dome.visible = lit
	_lens_label.text = "LENSA\nTERANG" if lit else "LENSA\nmenunggu sinar\ndari Selatan"
	_lens_label.modulate = Style.OK if lit else Style.TEXT


func _end_text(end: StringName, is_solved: bool, hits: Array) -> String:
	match end:
		&"lens":
			return "Tepat di lensa!" if is_solved else "Salah arah"
		&"wall":
			return "Ujung: dinding"
		&"pillar":
			return "Ujung: pilar"
		&"face":
			return "Terserap di %s" % hits[hits.size() - 1]
		_:
			return "Sinar berputar"


func _refresh_mirrors() -> void:
	var outcomes: Array[String] = _trace["outcomes"]
	for i in _mirrors.size():
		var m := _mirrors[i]
		var angle := ANGLES[_angle_idx[i]]
		(m["pivot"] as Node3D).rotation_degrees.y = -float(angle)
		var line := "tidak kena sinar"
		for text in outcomes:
			if text.begins_with(LETTERS[i] + ":"):
				line = "sinar " + text.substr(3)
		(m["label"] as Label3D).text = "CERMIN %s\n%s\n%s" % [LETTERS[i], _angle_text(angle), line]
		var hit := line != "tidak kena sinar"
		Kit.set_glow(m["lamp_mat"], Style.AMBER if hit else Style.STONE_DARK, 2.4 if hit else 0.0)
		(m["lamp"] as Node3D).scale = Vector3.ONE * (1.0 if hit else 0.55)


static func _angle_text(angle: int) -> String:
	match angle:
		0:
			return "0° -"
		45:
			return "45° \\"
		90:
			return "90° |"
		_:
			return "135° /"

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	_angle_idx.assign(START)
	_build_ruins()
	_build_alcove()
	_build_optics()
	_build_signs()
	Style.trim_shadows(self)
	_retrace(false)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Kebun Cermin", "Putar cermin agar sinar mengenai lensa", ARTIFACT_ID)


func _build_ruins() -> void:
	Kit.tile_floor(self, -Style.PAD, Style.PAD, -Style.PAD, Style.PAD, 0.02, false)
	Style.corner_pillar(self, Vector3(PILLAR_POS.x, 0, PILLAR_POS.y))
	Kit.dungeon(self, "rubble_half", Vector3(-4.2, 0, -3.6), 30.0, 0.8)
	Kit.dungeon(self, "rubble_half", Vector3(4.3, 0, 4.0), 200.0, 0.7)
	Kit.label(self, "PILAR\n(menghalangi sinar)", Vector3(PILLAR_POS.x + 0.9, 2.1, PILLAR_POS.y + 0.9), 30, 0.006, Style.STONE, true)


func _build_alcove() -> void:
	var wall := Style.stone(true)
	Kit.box_body(self, "AlcoveWest", Vector3(-1.4, 1.6, -4.1), Vector3(0.6, 3.2, 2.0), wall)
	Kit.box_body(self, "AlcoveEast", Vector3(1.4, 1.6, -4.1), Vector3(0.6, 3.2, 2.0), wall)
	Kit.box_body(self, "AlcoveBack", Vector3(0, 1.6, -4.95), Vector3(3.4, 3.2, 0.3), wall)
	Kit.box_mesh(self, "GateLintel", Vector3(0, 3.35, -3.0), Vector3(3.4, 0.5, 0.5), Style.stone())
	var door_mat := Kit.material(Style.SEA_DEEP, 0.9, 0.85)
	for side in [-1.0, 1.0]:
		var door := Kit.box_body(self, "Door%s" % ("West" if side < 0 else "East"), Vector3(side * 0.55, 1.5, -3.0), Vector3(1.1, 3.0, 0.3), door_mat)
		Kit.box_mesh(door, "Glow", Vector3(-side * 0.45, 0, 0.17), Vector3(0.1, 2.6, 0.05), Kit.material(Style.AMBER, 2.4))
		_door_bodies.append(door)
	_gate_label = Kit.label(self, "GERBANG CERMIN TERKUNCI", Vector3(0, 4.1, -3.0), 40, 0.006, Style.SEA, true)
	_gate_label.name = "GateLabel"
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Kebun Cermin", ARTIFACT_POS)


func _build_optics() -> void:
	var stone := Style.stone()
	var brass := Kit.material(Style.BRASS, 0.0, 1.0, 0.4)
	# Lantern: brass housing with an amber lens facing east.
	Kit.cylinder_body(self, "LanternBase", Vector3(LANTERN_POS.x, 0.45, LANTERN_POS.y), 0.45, 0.9, stone)
	Kit.box_mesh(self, "LanternHead", Vector3(LANTERN_POS.x, 1.12, LANTERN_POS.y), Vector3(0.7, 0.5, 0.7), brass)
	Kit.box_mesh(self, "LanternLens", Vector3(LANTERN_POS.x + 0.37, 1.12, LANTERN_POS.y), Vector3(0.06, 0.34, 0.34), Kit.material(Style.AMBER, 3.0))
	Style.tag(self, "SUMBER CAHAYA\n(sinar ke Timur)", Vector3(LANTERN_POS.x, 2.2, LANTERN_POS.y), 32, Style.AMBER)
	# Lens receptor.
	Kit.cylinder_body(self, "LensBase", Vector3(LENS_POS.x, 0.55, LENS_POS.y), LENS_RADIUS, 1.1, stone)
	Kit.box_mesh(self, "LensRing", Vector3(LENS_POS.x, 1.14, LENS_POS.y), Vector3(0.95, 0.08, 0.95), Kit.material(Style.AMBER_DEEP, 0.6))
	_lens_dome = Kit.box_mesh(self, "LensGlow", Vector3(LENS_POS.x, 1.5, LENS_POS.y), Vector3(0.5, 0.5, 0.5), Kit.material(Style.AMBER, 3.0), 45.0)
	_lens_label = Style.tag(self, "LENSA", Vector3(LENS_POS.x, 2.4, LENS_POS.y), 32, Style.TEXT)
	_lens_label.name = "LensLabel"
	# Beam pieces: unit-width boxes scaled to each segment length; 0.14 m so it reads at the third-person camera distance.
	var beam_mat := Kit.material(Style.AMBER, 3.2)
	for i in MAX_PIECES:
		var piece := Kit.box_mesh(self, "Beam%d" % i, Vector3.ZERO, Vector3(1.0, 0.14, 0.14), beam_mat)
		piece.visible = false
		_pieces.append(piece)
	_end_spark = Kit.box_mesh(self, "BeamEnd", Vector3.ZERO, Vector3(0.34, 0.34, 0.34), Kit.material(Style.AMBER, 4.0), 45.0)
	_end_label = Style.tag(self, "", Vector3.ZERO, 34, Style.AMBER)
	_end_label.name = "BeamEndLabel"
	# Mirrors.
	for i in MIRROR_POS.size():
		_build_mirror(i)
	_status_label = Style.tag(self, "Sinar: -", Vector3(0, 4.7, 3.2), 38, Style.TEXT)
	_status_label.name = "StatusLabel"


func _build_mirror(index: int) -> void:
	var p := MIRROR_POS[index]
	var base := Vector3(p.x, 0.0, p.y)
	Kit.cylinder_body(self, "MirrorBase%d" % index, base + Vector3(0, 0.4, 0), 0.32, 0.8, Style.stone())
	var pivot := Node3D.new()
	pivot.name = "MirrorPivot%d" % index
	pivot.position = base + Vector3(0, BEAM_Y, 0)
	add_child(pivot)
	# Plate along local x (the mirror line), a brass frame, and a notch on the lit face.
	Kit.box_mesh(pivot, "Frame", Vector3.ZERO, Vector3(1.1, 0.5, 0.1), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	Kit.box_mesh(pivot, "Glass", Vector3(0, 0, 0.0), Vector3(1.0, 0.42, 0.13), Kit.material(Style.SEA, 1.0, 0.9, 0.1))
	Kit.box_mesh(pivot, "Arrow", Vector3(0.62, 0, 0), Vector3(0.18, 0.18, 0.18), Kit.material(Style.AMBER, 1.6), 45.0)
	var lamp_mat := Kit.material(Style.STONE_DARK)
	var lamp := Kit.box_mesh(self, "HitLamp%d" % index, base + Vector3(0, 0.9, 0), Vector3(0.3, 0.3, 0.3), lamp_mat, 45.0)
	var label := Style.tag(self, "", base + Vector3(0, 2.35, 0), 30, Style.TEXT)
	label.name = "MirrorLabel%d" % index
	var item := Kit.interactable(self, "Mirror%d" % index, base, "", 1.0)
	item.prompt_callable = _mirror_prompt.bind(index)
	item.enabled_callable = _mirror_enabled
	item.interact_callable = _mirror_interact.bind(index)
	_mirrors.append({"item": item, "pivot": pivot, "label": label, "lamp": lamp, "lamp_mat": lamp_mat})


func _build_signs() -> void:
	Style.sign_board(self, "SignRules", Vector3(-3.0, 0, 4.5), 0.0, Vector2(4.0, 2.7),
		"KEBUN CERMIN\nTiap tekan: cermin +45°\n(0° -  >  45° \\  >  90° |  >  135° /)\nMiring (45°/135°): sinar belok.\nSejajar sinar: sinar lurus.\nTegak lurus: sinar terserap.\nArahkan sinar ke LENSA.", 30)
	Style.sign_board(self, "SignName", Vector3(2.6, 0, 4.5), 0.0, Vector2(3.0, 1.2),
		"KEBUN CERMIN\nTanjung Mercusuar", 38, Style.AMBER)


func _mirror_prompt(index: int) -> String:
	var angle := ANGLES[_angle_idx[index]]
	var next := ANGLES[(_angle_idx[index] + 1) % ANGLES.size()]
	return "Putar Cermin %s (%d° > %d°)" % [LETTERS[index], angle, next]


func _mirror_enabled(_player: Node) -> bool:
	return not _solved


func _mirror_interact(_player: Node, index: int) -> bool:
	return rotate_mirror(index)
