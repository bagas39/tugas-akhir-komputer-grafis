extends Node3D
## Punggung Tebing (summit trial): the climb itself is the terrain ridge (CapeWorld's spawn_summit/energy_summit routes); this
## module is the reward at the top. It holds the summit artifact and a ONE-WAY handle (tuas): pulling it once opens the
## return shortcut for good (puzzle_progress[&"summit_shortcut"]); there is no way to push it back, and it can be pulled
## before or after taking the artifact, so neither order can dead-end the island.
##
## Module-local layout (centre at origin, entry from +z, collision within +/-4.5 m of the centre on flat ground):
##   Artifact (0,0,-2.5). Handle post (3,0,0.5), stand (3,0,1.9). Signs at (-2.7,0,2.2) and (0,0,3.9).
##
## Interface: setup(player, session), is_solved() (artifact collected), get_artifact(), get_artifact_stand() (world),
## get_shortcut_lever(), get_shortcut_stand() (world), is_shortcut_open(), open_shortcut(). Signal shortcut_opened.
## Session key puzzle_progress[&"summit_shortcut"], artifact id &"summit_artifact".

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const Style := preload("res://scripts/objectives/lighthouse_style.gd")

signal shortcut_opened

const SHORTCUT_KEY := &"summit_shortcut"
const ARTIFACT_ID := &"summit_artifact"
const ARTIFACT_POS := Vector3(0.0, 0.0, -2.5)
const ARTIFACT_STAND := Vector3(0.0, 0.0, -1.0)
const HANDLE_POS := Vector3(3.0, 0.0, 0.5)
const HANDLE_STAND := Vector3(3.0, 0.0, 1.9)

var _session: Node
var _built := false
var _open := false
var _artifact: Node3D
var _lever: Node3D
var _handle: Node3D
var _handle_label: Label3D
var _status_label: Label3D
var _compass: Node3D


func _ready() -> void:
	_build()


func setup(_player: Node3D, session: Node = null) -> void:
	_build()
	_session = Kit.resolve_session(get_tree(), session)
	if _session != null and not _session.status_changed.is_connected(_refresh_compass):
		_session.status_changed.connect(_refresh_compass)
	if Kit.is_progress(_session, SHORTCUT_KEY) and not _open:
		_set_open(false)
	_refresh_compass()


## True once the artifact was collected.
func is_solved() -> bool:
	return _session != null and _session.is_collected(ARTIFACT_ID)


func get_artifact() -> Node3D:
	return _artifact


func get_artifact_stand() -> Vector3:
	return to_global(ARTIFACT_STAND)


func get_shortcut_lever() -> Node3D:
	return _lever


func get_shortcut_stand() -> Vector3:
	return to_global(HANDLE_STAND)


func is_shortcut_open() -> bool:
	return _open


## Same effect as pulling the handle. One-way: returns false once open.
func open_shortcut() -> bool:
	if _open:
		return false
	Kit.mark_progress(_session, SHORTCUT_KEY)
	_set_open(true)
	shortcut_opened.emit()
	return true


func _set_open(animate: bool) -> void:
	_open = true
	if animate and is_inside_tree():
		create_tween().tween_property(_handle, "rotation_degrees:z", -55.0, 0.6).set_trans(Tween.TRANS_QUAD)
		Kit.play(self, Kit.SFX_LOCK)
		Kit.play(self, Kit.SFX_SPELL)
	else:
		_handle.rotation_degrees.z = -55.0
	_handle_label.text = "TUAS TERTARIK\nJalan pintas terbuka"
	_handle_label.modulate = Style.OK
	_status_label.text = "Jalan pintas terbuka selamanya - turun lewat jalan pintas."
	_status_label.modulate = Style.OK
	_refresh_compass()


func _refresh_compass() -> void:
	if _compass == null:
		return
	var collected := is_solved()
	_compass.set_meta(&"done", collected and _open)
	_compass.set_meta(&"hint", "Tarik tuas puncak untuk membuka jalan pintas" if collected and not _open else ("Artefak diambil" if collected else "Daki punggung tebing menuju puncak"))

# ------------------------------------------------------------------ construction

func _build() -> void:
	if _built:
		return
	_built = true
	Kit.tile_floor(self, -3.5, 3.5, -3.5, 3.5, 0.02, false)
	Kit.dungeon(self, "rubble_large", Vector3(-3.8, 0, -3.0), 60.0, 0.7)
	Kit.dungeon(self, "rubble_half", Vector3(4.0, 0, -3.2), 200.0, 0.8)
	Kit.box_mesh(self, "ArtifactDais", Vector3(0, 0.04, ARTIFACT_POS.z), Vector3(1.8, 0.08, 1.8), Style.stone(true))
	Kit.box_mesh(self, "ArtifactDaisRim", Vector3(0, 0.09, ARTIFACT_POS.z), Vector3(1.9, 0.02, 1.9), Kit.material(Style.AMBER, 1.6))
	_artifact = Style.artifact(self, ARTIFACT_ID, "Artefak Punggung Tebing", ARTIFACT_POS)
	# One-way handle: stone post, brass arm that tilts and never returns.
	Kit.cylinder_body(self, "HandleBase", HANDLE_POS + Vector3(0, 0.45, 0), 0.3, 0.9, Style.stone(true))
	_handle = Node3D.new()
	_handle.name = "HandleArm"
	_handle.position = HANDLE_POS + Vector3(0, 0.95, 0)
	_handle.rotation_degrees.z = 40.0
	add_child(_handle)
	Kit.box_mesh(_handle, "Arm", Vector3(0, 0.4, 0), Vector3(0.12, 0.8, 0.12), Kit.material(Style.BRASS, 0.0, 1.0, 0.4))
	Kit.box_mesh(_handle, "Grip", Vector3(0, 0.82, 0), Vector3(0.34, 0.12, 0.12), Kit.material(Style.AMBER, 2.0))
	_lever = Kit.interactable(self, "ShortcutHandle", HANDLE_POS, "Tarik Tuas Puncak (searah, buka jalan pintas)", 1.0)
	_lever.enabled_callable = func(_p: Node) -> bool: return not _open
	_lever.interact_callable = func(_p: Node) -> bool: return open_shortcut()
	_handle_label = Style.tag(self, "TUAS JALAN PINTAS\nsekali tarik, permanen", HANDLE_POS + Vector3(0, 2.1, 0), 34, Style.AMBER)
	_handle_label.name = "HandleLabel"
	_status_label = Style.tag(self, "Ambil artefak, lalu tarik tuas untuk membuka jalan pintas.", Vector3(0, 3.6, 0.0), 36, Style.TEXT)
	_status_label.name = "StatusLabel"
	Style.sign_board(self, "SignRidge", Vector3(-2.7, 0, 2.2), 0.0, Vector2(3.2, 2.0),
		"PUNGGUNG TEBING\nPuncak tanjung.\nTuas di timur membuka\njalan pintas pulang.", 32)
	Style.sign_board(self, "SignName", Vector3(0, 0, 3.9), 0.0, Vector2(3.0, 1.2),
		"PUNGGUNG TEBING\nTanjung Mercusuar", 38, Style.AMBER)
	Style.trim_shadows(self)
	_compass = Style.compass(self, "CompassMarker", Vector3(0, 1.0, 0), "Punggung Tebing", "Daki punggung tebing menuju puncak", ARTIFACT_ID)
