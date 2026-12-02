extends Node3D
## Pantai Latihan: fixed authored beach tutorial on the melee/third-person rig. Three checkpoint sections walk north (-Z):
##   0 gerak & pandang -> 1 lompat & interaksi -> 2 tempur dasar (serang, blok, hindar, satu musuh pemaaf, ramuan opsional).
## The scene root receives `campaign_save` before _ready. Finishing a section calls Flow.checkpoint_tutorial (saved step = section
## the player now stands in); the final E on the boat calls Flow.complete_tutorial. A failed write keeps the gate closed and
## the same E interaction retries it.

const FLOW := preload("res://scripts/world/campaign_flow.gd")
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")
const SESSION := preload("res://scripts/world/session_progress.gd")
const INTERACTOR := preload("res://scripts/interaction/interactor.gd")
const POTION := preload("res://scenes/world/potion_pickup.tscn")
const DUMMY := preload("res://scenes/combat/training_dummy.tscn")
const STANDARD := preload("res://scenes/enemies/standard_melee.tscn")
const WATER_SHADER := "res://shaders/island/island_water.gdshader"
const SKY_SHADER := "res://shaders/island/island_sky.gdshader"
const ROCKS := [
	"res://assets/third_party/kaykit/forest_nature/Rock_1_A_Color1.gltf",
	"res://assets/third_party/kaykit/forest_nature/Rock_1_F_Color1.gltf",
	"res://assets/third_party/kaykit/forest_nature/Rock_2_C_Color1.gltf",
	"res://assets/third_party/kaykit/forest_nature/Rock_3_B_Color1.gltf",
]
const BARREL := "res://assets/third_party/kaykit/dungeon/barrel_large.gltf"
const CRATES := "res://assets/third_party/kaykit/dungeon/crates_stacked.gltf"
const CHEST := "res://assets/third_party/kaykit/dungeon/chest.gltf"
const TORCH := "res://assets/third_party/kaykit/dungeon/torch_lit.gltf"

signal section_changed(index: int)
signal step_completed(id: StringName)
signal tutorial_finished

const FOG := Color(0.72, 0.81, 0.86)
const SAND := Color("e8d5a3")
const WET_SAND := Color("c4aa72")
const DRY_SAND := Color("d2b980")
const WOOD := Color("8a6038")
const DARK_WOOD := Color("5e3f24")
const STONE := Color("7d7a72")
const LEAF := Color("3f8f4a")
const RED := Color("d9443a")
const GOLD := Color("e8c468")

const HALF_WIDTH := 14.4
const SOUTH_Z := 46.0
const NORTH_Z := -86.0
const GATE_Z: Array[float] = [0.0, -40.0]
const SPAWNS: Array[Vector3] = [Vector3(0.0, 0.1, 38.0), Vector3(0.0, 0.1, -3.0), Vector3(0.0, 0.1, -44.0)]
const FLAG_POS := Vector3(0.0, 0.0, 8.0)
const LOG_Z := -12.0
const LEVER_POS := Vector3(-6.0, 0.0, -28.0)
const POTION_POS := Vector3(6.0, 0.0, -28.0)
const DUMMY_POS := Vector3(-7.0, 0.0, -54.0)
const GUARD_SPAWN := Vector3(5.0, 0.0, -72.0)
const BOAT_STATION_POS := Vector3(0.0, 0.0, -98.3)
const WALK_GOAL := 10.0
const LOOK_GOAL := 1.0
const BLOCK_GOAL := 1.0
const GOAL_RADIUS := 3.0
const GUARD_TUNING := {"max_health": 40, "damage": 8, "move_speed": 2.2, "detect_range": 13.0, "leash_range": 34.0,
	"windup": 1.0, "recovery": 1.5, "cooldown": 2.0, "chain_count": 1, "stagger_time": 0.6}

## Per section: title, steps [id, text, optional].
const SECTIONS := [
	{"title": "Gerak & Pandang", "steps": [
		[&"walk", "Berjalan di pasir", false],
		[&"look", "Putar kamera dengan mouse", false],
		[&"goal", "Capai bendera tujuan di utara", false]]},
	{"title": "Lompat & Interaksi", "steps": [
		[&"jump", "Lompati batang kayu", false],
		[&"lever", "Tarik tuas gerbang", false],
		[&"potion_pickup", "Ambil ramuan latihan", true]]},
	{"title": "Dasar Pertempuran", "steps": [
		[&"hit", "Robohkan papan latihan", false],
		[&"block", "Tahan blok 1 detik", false],
		[&"dodge", "Hindar satu kali", false],
		[&"enemy", "Kalahkan Penjaga Latihan", false],
		[&"potion_drink", "Minum ramuan saat terluka", true]]},
]
const HINTS := {
	&"walk": "W A S D berjalan mengikuti arah kamera. Tahan Shift untuk berlari.",
	&"look": "Gerakkan mouse untuk memutar kamera, scroll untuk zoom. Esc menjeda.",
	&"goal": "Jalan ke bendera merah bercincin emas di utara.",
	&"jump": "Tekan Space untuk melompat melewati batang kayu. Tidak perlu presisi.",
	&"lever": "Dekati tuas di dekat pedestal kayu, lalu tekan E.",
	&"hit": "Klik kiri untuk menyerang papan. Klik berturut-turut menyambung kombo 3 serangan.",
	&"block": "Tahan klik kanan untuk memblok: damage turun, tetapi stamina terkuras.",
	&"dodge": "Tekan Alt untuk berguling menghindar (25 stamina, kebal sesaat).",
	&"enemy": "Penjaga mengangkat senjata lalu menyerang: tanda peringatan muncul sebelum pukulan. Blok atau hindar, lalu balas saat ia pulih.",
}
const CONTROLS := [
	"W A S D gerak  •  Mouse kamera  •  Scroll zoom  •  Shift lari  •  Esc jeda",
	"Space lompat  •  E interaksi  •  W A S D gerak  •  Mouse kamera  •  Esc jeda",
	"Klik kiri serang  •  Klik kanan blok  •  Alt hindar  •  Q ramuan  •  Space lompat  •  E interaksi  •  Esc jeda",
]

## Interactable with a caller-controlled availability and prompt; every training prop uses it.
class Station extends "res://scripts/interaction/interactable.gd":
	signal used
	var available := true

	func can_interact(_player: Node) -> bool:
		return available

	func interact(_player: Node) -> bool:
		if not available:
			return false
		used.emit()
		return true


## Supplied by the caller (Flow) before the scene enters the tree.
var campaign_save: Dictionary = {}
var section := 0

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Camera3D

var session: Node
var interactor: Node
var world: Node3D
var enemies: Node3D
var dummy: Node
var potion_pickup: Node3D

var _materials: Dictionary = {}
var _scene_cache: Dictionary = {}
var _done: Dictionary = {}
var _gates_open: Array[bool] = [false, false]
var _doors: Array[Node3D] = []
var _gate_signs: Array[Label3D] = []
var _retry_pending := false
var _final_ready := false
var _finished := false
var _guard: Node
var _lever_station: Station
var _retry_station: Station
var _boat_station: Station
var _lever_handle: Node3D
var _walked := 0.0
var _look_total := 0.0
var _block_time := 0.0
var _last_pos := Vector3.ZERO
var _last_yaw := 0.0
var _was_dodging := false
var _banner_time := 0.0
var _hud_section_shown := -1

const HUD_MARGIN := 16.0
const GUIDE_WIDTH := 372.0

var _hp_bar: ProgressBar
var _stamina_bar: ProgressBar
var _hp_value: Label
var _stamina_value: Label
var _potion_label: Label
var _section_index: Label
var _section_title: Label
var _section_bar: ProgressBar
var _progress_label: Label
var _step_list: VBoxContainer
var _hint_label: Label
var _controls_label: Label
var _prompt_label: Label
var _prompt_panel: PanelContainer
var _banner_label: Label
var _banner_panel: PanelContainer
var _error_label: Label
var _error_panel: PanelContainer
var _step_labels: Dictionary = {}
var _step_glyphs: Dictionary = {}
var _step_state: Dictionary = {}
var _shown_prompt := ""
var _check_on: Texture2D
var _check_off: Texture2D


func _ready() -> void:
	get_tree().auto_accept_quit = false
	for path in ["World", "DummyNear", "DummyFar", "HUD"]:
		var old := get_node_or_null(path)
		if old != null:
			old.free()
	section = clampi(int(campaign_save.get("tutorial_step", 0)), 0, SECTIONS.size() - 1)
	_build_environment()
	session = SESSION.new()
	session.name = "Session"
	session.player_path = NodePath("../Player")
	add_child(session)
	session.initialize(player)
	interactor = INTERACTOR.new()
	interactor.name = "Interactor"
	interactor.player_path = NodePath("../Player")
	add_child(interactor)
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	enemies = Node3D.new()
	enemies.name = "Enemies"
	add_child(enemies)
	_build_world()
	_build_stations()
	_build_hud()
	_hook_pause_menu()
	for i in section:
		_open_gate(i, true)
	_place_player(section)
	session.checkpoint_transform = player.global_transform
	_last_pos = player.global_position
	_last_yaw = camera.get_yaw()
	player.potion_drunk.connect(_on_potion_drunk)
	player.died.connect(_on_player_died)
	session.respawned.connect(_on_respawned)
	_refresh_section()
	_lever_station.available = false
	_update_stations()
	_say("Selamat datang di Pantai Latihan. Ikuti daftar langkah di kanan atas.", 5.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		FLOW.quit(self)


# --- Public test/inspection surface -----------------------------------------------------------------------------------

func get_step_state() -> Dictionary:
	return _done.duplicate()


func is_gate_open(index: int) -> bool:
	return _gates_open[index]


func get_guard() -> Node:
	return _guard


func is_finished() -> bool:
	return _finished


# --- Progress ---------------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _finished:
		return
	var here := player.global_position
	var moved := Vector2(here.x - _last_pos.x, here.z - _last_pos.z).length()
	if moved < 2.5 and not player.is_dead():
		_walked += moved
	_last_pos = here
	var yaw: float = camera.get_yaw()
	_look_total += absf(angle_difference(_last_yaw, yaw))
	_last_yaw = yaw
	if player.is_blocking():
		_block_time += delta
	var dodging: bool = player.is_dodging()
	var dodge_started := dodging and not _was_dodging
	_was_dodging = dodging
	if player.is_dead():
		return
	match section:
		0:
			if _walked >= WALK_GOAL:
				_mark(&"walk")
			if _look_total >= LOOK_GOAL:
				_mark(&"look")
			if Vector2(here.x - FLAG_POS.x, here.z - FLAG_POS.z).length() <= GOAL_RADIUS:
				_mark(&"goal")
		1:
			if here.z < LOG_Z - 1.2:
				_mark(&"jump")
			if potion_pickup != null and not potion_pickup.visible:
				_mark(&"potion_pickup")
		2:
			if dummy != null and dummy.health.is_dead:
				_mark(&"hit")
			if _block_time >= BLOCK_GOAL:
				_mark(&"block")
			if dodge_started:
				_mark(&"dodge")
			if _done.has(&"hit") and _done.has(&"block") and _done.has(&"dodge") and _guard == null:
				_spawn_guard()
	_update_stations()


func _mark(id: StringName) -> void:
	if _done.has(id):
		return
	_done[id] = true
	step_completed.emit(id)
	_say("Langkah selesai: %s" % _step_name(id), 2.5)
	_try_finish_section()


func _required_done() -> bool:
	for step: Array in SECTIONS[section]["steps"]:
		if not step[2] and not _done.has(step[0]):
			return false
	return true


func _try_finish_section() -> void:
	if _finished or not _required_done():
		return
	if section == SECTIONS.size() - 1:
		_final_ready = true
		_say("Latihan selesai! Naik perahu di ujung dermaga (tekan E).", 8.0)
		return
	if FLOW.checkpoint_tutorial(campaign_save, section + 1):
		_retry_pending = false
		_clear_error()
		_open_gate(section, false)
		section += 1
		session.checkpoint_transform = _spawn_transform(section)
		_refresh_section()
		section_changed.emit(section)
		_say("Bagian %d selesai! Progres tersimpan, gerbang terbuka. Lanjut ke utara." % section, 6.0)
	else:
		_retry_pending = true
		_show_error("Gagal menyimpan progres latihan. Progres sebelumnya tetap aman. Tekan E pada %s untuk mencoba lagi." % [
			"tiang di dekat bendera" if section == 0 else "tuas"])


func _complete_tutorial() -> void:
	if _finished or not _final_ready:
		return
	if FLOW.complete_tutorial(self, campaign_save):
		_finished = true
		_boat_station.available = false
		_clear_error()
		_say("Perahu berlayar menuju Peta Pelayaran...", 6.0)
		tutorial_finished.emit()
	else:
		_show_error("Gagal menyimpan progres. Tekan E pada perahu untuk mencoba lagi.")


func _spawn_guard() -> void:
	_guard = STANDARD.instantiate()
	_guard.name = "PenjagaLatihan"
	_guard.enemy_id = &"tutorial_guard"
	_guard.position = GUARD_SPAWN
	_guard.player_path = NodePath("../../Player")
	_guard.overrides = GUARD_TUNING.duplicate()
	enemies.add_child(_guard)
	session.register_enemy(_guard)
	_guard.defeated.connect(func(_id: StringName) -> void: _mark(&"enemy"))
	_say("Penjaga Latihan muncul di utara. Dekati dan kalahkan dia; ia lambat dan lemah.", 6.0)


func _on_potion_drunk(healed: int) -> void:
	if section == 2 and healed > 0:
		_mark(&"potion_drink")


func _on_player_died() -> void:
	_say("Kamu tumbang. Bangkit di titik latihan...", 3.0)


func _on_respawned() -> void:
	_last_pos = player.global_position
	_say("Bangkit! Coba lagi, tidak ada hukuman.", 3.0)


func _spawn_transform(index: int) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, PI), SPAWNS[index])


func _place_player(index: int) -> void:
	player.global_transform = _spawn_transform(index)
	player.velocity = Vector3.ZERO
	camera.set(&"_focus", camera.get_target_focus())
	camera.call(&"_place", 0.0)


func _update_stations() -> void:
	_lever_station.available = section == 1 and (not _done.has(&"lever") or _retry_pending)
	_retry_station.available = section == 0 and _retry_pending
	_boat_station.available = _final_ready and not _finished


func _on_lever_used() -> void:
	if not _done.has(&"lever"):
		create_tween().tween_property(_lever_handle, "rotation_degrees:x", 45.0, 0.4)
		_mark(&"lever")
	elif _retry_pending:
		_try_finish_section()


func _open_gate(index: int, instant: bool) -> void:
	_gates_open[index] = true
	var door := _doors[index]
	_gate_signs[index].hide()
	if instant:
		door.position.y = -1.7
	else:
		create_tween().tween_property(door, "position:y", -1.7, 1.2).set_trans(Tween.TRANS_SINE)


# --- Environment ------------------------------------------------------------------------------------------------------

func _build_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load(SKY_SHADER) as Shader
	sky_mat.set_shader_parameter("horizon_color", FOG)
	sky_mat.set_shader_parameter("ground_color", FOG)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.93, 1.0)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_light_color = FOG
	env.fog_density = 1.0
	env.fog_depth_begin = 45.0
	env.fog_depth_end = 150.0
	env.fog_depth_curve = 1.5
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.12
	($WorldEnvironment as WorldEnvironment).environment = env
	var sun := $KeyLight as DirectionalLight3D
	sun.rotation_degrees = Vector3(-42.0, -28.0, 0.0)
	sun.light_color = Color(1.0, 0.94, 0.82)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.shadow_bias = 0.1
	sun.shadow_normal_bias = 2.0
	sun.directional_shadow_max_distance = 70.0
	camera.far = 420.0


func _build_world() -> void:
	# Sand strip (walkable), wet sand along the shore, sloping sea bed, dunes to the west.
	_box(world, "Sand", Vector3(0.0, -0.5, -20.0), Vector3(30.0, 1.0, 132.0), SAND)
	_box(world, "WetSand", Vector3(13.2, 0.01, -20.0), Vector3(3.2, 0.02, 132.0), WET_SAND, false)
	_box(world, "ShoreSlope", Vector3(18.5, -0.85, -20.0), Vector3(8.0, 0.3, 134.0), WET_SAND, false, Vector3(0.0, 0.0, -11.0))
	_box(world, "NorthSlope", Vector3(0.0, -0.85, -90.0), Vector3(30.0, 0.3, 8.0), WET_SAND, false, Vector3(-11.0, 0.0, 0.0))
	_box(world, "DuneLow", Vector3(-22.0, 0.5, -20.0), Vector3(14.0, 1.0, 134.0), DRY_SAND, false)
	_box(world, "DuneHigh", Vector3(-34.0, 1.3, -20.0), Vector3(12.0, 2.6, 134.0), DRY_SAND.darkened(0.08), false)
	_box(world, "DuneBack", Vector3(-46.0, 2.6, -20.0), Vector3(12.0, 5.2, 134.0), Color("a9a06a"), false)
	_build_sea()
	_build_boundaries()
	_build_section0()
	_build_section1()
	_build_section2()
	_build_decor()


func _build_sea() -> void:
	var half := 160.0
	var res := 256
	var range_m := 6.0
	var data := PackedByteArray()
	data.resize(res * res)
	for j in res:
		var z := -half + (float(j) + 0.5) / float(res) * 2.0 * half
		for i in res:
			var x := -half + (float(i) + 0.5) / float(res) * 2.0 * half
			var d := minf(minf(16.0 - x, z - NORTH_Z), SOUTH_Z + 2.0 - z)
			data[j * res + i] = int(clampf(d / range_m * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	var image := Image.create_from_data(res, res, false, Image.FORMAT_R8, data)
	var material := ShaderMaterial.new()
	material.shader = load(WATER_SHADER) as Shader
	material.set_shader_parameter("shore_tex", ImageTexture.create_from_image(image))
	material.set_shader_parameter("shore_half_extent", half)
	material.set_shader_parameter("shore_range", range_m)
	var plane := PlaneMesh.new()
	plane.size = Vector2(300.0, 300.0)
	plane.subdivide_width = 96
	plane.subdivide_depth = 96
	var sea := MeshInstance3D.new()
	sea.name = "Sea"
	sea.mesh = plane
	sea.material_override = material
	sea.position = Vector3(150.0, -0.3, -22.0)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(sea)
	var south := MeshInstance3D.new()
	south.name = "SeaSouth"
	south.mesh = plane
	south.material_override = material
	south.position = Vector3(-20.0, -0.32, 200.0)
	south.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(south)
	var north := MeshInstance3D.new()
	north.name = "SeaNorth"
	north.mesh = plane
	north.material_override = material
	north.position = Vector3(0.0, -0.34, -236.0)
	north.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(north)


func _build_boundaries() -> void:
	var bounds := Node3D.new()
	bounds.name = "Boundaries"
	world.add_child(bounds)
	var length := SOUTH_Z - NORTH_Z + 30.0
	var mid_z := (SOUTH_Z + NORTH_Z - 14.0) * 0.5
	_wall(bounds, "WestWall", Vector3(-HALF_WIDTH, 3.0, mid_z), Vector3(0.6, 6.0, length))
	_wall(bounds, "EastWall", Vector3(HALF_WIDTH, 3.0, mid_z), Vector3(0.6, 6.0, length))
	_wall(bounds, "SouthWall", Vector3(0.0, 3.0, SOUTH_Z - 0.3), Vector3(30.0, 6.0, 0.6))
	_wall(bounds, "NorthWestWall", Vector3(-9.0, 3.0, NORTH_Z), Vector3(11.6, 6.0, 0.6))
	_wall(bounds, "NorthEastWall", Vector3(9.0, 3.0, NORTH_Z), Vector3(11.6, 6.0, 0.6))
	_wall(bounds, "PierWestWall", Vector3(-3.2, 3.0, NORTH_Z - 7.0), Vector3(0.6, 6.0, 14.0))
	_wall(bounds, "PierEastWall", Vector3(3.2, 3.0, NORTH_Z - 7.0), Vector3(0.6, 6.0, 14.0))
	_wall(bounds, "PierEndWall", Vector3(0.0, 3.0, NORTH_Z - 14.4), Vector3(6.4, 6.0, 0.6))
	# Visible shore line: rope posts with foam-white caps mark where the sea begins.
	var z := SOUTH_Z - 3.0
	while z > NORTH_Z + 1.0:
		_box(world, "ShorePost", Vector3(HALF_WIDTH - 0.2, 0.45, z), Vector3(0.18, 0.9, 0.18), WOOD, false)
		z -= 6.0
	_box(world, "ShoreRope", Vector3(HALF_WIDTH - 0.2, 0.75, mid_z + 7.0), Vector3(0.05, 0.05, SOUTH_Z - NORTH_Z - 4.0), Color("d8c9a3"), false)


func _build_section0() -> void:
	# Start camp: wrecked boat, signpost, campfire and a rock arch to look at.
	var wreck := Node3D.new()
	wreck.name = "Shipwreck"
	wreck.position = Vector3(-9.0, 0.0, 36.0)
	wreck.rotation_degrees.y = 25.0
	world.add_child(wreck)
	_box(wreck, "Hull", Vector3(0.0, 0.7, 0.0), Vector3(3.2, 1.4, 8.0), DARK_WOOD, true, Vector3(0.0, 0.0, 12.0))
	_box(wreck, "Deck", Vector3(0.0, 1.45, 0.5), Vector3(2.7, 0.15, 6.5), WOOD, false, Vector3(0.0, 0.0, 12.0))
	_box(wreck, "Mast", Vector3(0.0, 3.2, 0.5), Vector3(0.22, 4.8, 0.22), WOOD, false, Vector3(18.0, 0.0, 12.0))
	_box(wreck, "TornSail", Vector3(0.0, 3.6, -0.6), Vector3(0.05, 2.2, 2.0), Color("e8e0cc"), false, Vector3(18.0, 0.0, 12.0))
	_label3d(world, "KAPAL KARAM", Vector3(-9.0, 4.6, 36.0), 44, GOLD)
	_signpost(Vector3(4.5, 0.0, 34.0), "PANTAI LATIHAN\nBagian 1: Gerak & Pandang")
	var camp := Node3D.new()
	camp.name = "Campfire"
	camp.position = Vector3(10.0, 0.0, 22.0)
	world.add_child(camp)
	for i in 6:
		var angle := TAU * float(i) / 6.0
		_box(camp, "Stone%d" % i, Vector3(cos(angle) * 0.9, 0.18, sin(angle) * 0.9), Vector3(0.45, 0.36, 0.45), STONE, false, Vector3(0.0, rad_to_deg(angle), 0.0))
	_box(camp, "LogA", Vector3(0.0, 0.2, 0.0), Vector3(1.3, 0.22, 0.22), DARK_WOOD, false, Vector3(0.0, 35.0, 8.0))
	_box(camp, "LogB", Vector3(0.0, 0.2, 0.0), Vector3(1.3, 0.22, 0.22), DARK_WOOD, false, Vector3(0.0, -35.0, -8.0))
	_prop(TORCH, camp, Vector3(0.0, 0.1, 0.0), 0.0, 1.6)
	var fire := OmniLight3D.new()
	fire.position = Vector3(0.0, 1.0, 0.0)
	fire.light_color = Color(1.0, 0.6, 0.25)
	fire.light_energy = 1.2
	fire.omni_range = 7.0
	camp.add_child(fire)
	_label3d(world, "API UNGGUN", Vector3(10.0, 3.0, 22.0), 40, GOLD)
	var arch := Node3D.new()
	arch.name = "RockArch"
	arch.position = Vector3(-10.0, 0.0, 18.0)
	world.add_child(arch)
	_box(arch, "PillarL", Vector3(-1.8, 1.6, 0.0), Vector3(1.4, 3.2, 1.4), STONE, false, Vector3(0.0, 12.0, 4.0))
	_box(arch, "PillarR", Vector3(1.8, 1.5, 0.0), Vector3(1.4, 3.0, 1.4), STONE.darkened(0.08), false, Vector3(0.0, -8.0, -3.0))
	_box(arch, "Lintel", Vector3(0.0, 3.2, 0.0), Vector3(5.4, 1.0, 1.5), STONE.lightened(0.08), false, Vector3(0.0, 0.0, 3.0))
	_label3d(world, "LENGKUNG KARANG", Vector3(-10.0, 5.2, 18.0), 40, GOLD)
	# Goal flag with a gold ring on the sand.
	var flag := Node3D.new()
	flag.name = "FlagGoal"
	flag.position = FLAG_POS
	world.add_child(flag)
	_box(flag, "Pole", Vector3(0.0, 2.0, 0.0), Vector3(0.14, 4.0, 0.14), WOOD, false)
	_box(flag, "Cloth", Vector3(0.7, 3.4, 0.0), Vector3(1.3, 0.8, 0.05), RED, false)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 2.6
	torus.outer_radius = 3.0
	torus.material = _mat(GOLD, 1.0, 0.9)
	ring.mesh = torus
	ring.position.y = 0.05
	ring.scale.y = 0.15
	flag.add_child(ring)
	_label3d(flag, "TUJUAN", Vector3(0.0, 4.6, 0.0), 48, GOLD)
	_build_gate(0, "GERBANG 1 TERKUNCI\nSelesaikan semua langkah wajib Bagian 1")


func _build_section1() -> void:
	_signpost(Vector3(4.5, 0.0, -2.0), "Bagian 2: Lompat & Interaksi")
	var log_body := StaticBody3D.new()
	log_body.name = "LogBarrier"
	log_body.position = Vector3(0.0, 0.4, LOG_Z)
	log_body.collision_layer = 1
	log_body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(28.0, 0.8, 1.0)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	log_body.add_child(collider)
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.5
	cylinder.bottom_radius = 0.5
	cylinder.height = 28.0
	cylinder.material = _mat(WOOD)
	var visual := MeshInstance3D.new()
	visual.mesh = cylinder
	visual.rotation_degrees.z = 90.0
	visual.position.y = 0.1
	log_body.add_child(visual)
	world.add_child(log_body)
	for x in [-6.0, 6.0]:
		_box(world, "LogStake", Vector3(x, 0.55, LOG_Z + 1.2), Vector3(0.25, 1.1, 0.25), DARK_WOOD, false)
	_signpost(Vector3(6.0, 0.0, LOG_Z + 3.0), "LOMPATI BATANG KAYU\nSpace")
	# Lever pedestal and potion crate station.
	var lever := Node3D.new()
	lever.name = "LeverBase"
	lever.position = LEVER_POS
	world.add_child(lever)
	_box(lever, "Pedestal", Vector3(0.0, 0.5, 0.0), Vector3(0.9, 1.0, 0.9), STONE, false)
	_lever_handle = Node3D.new()
	_lever_handle.name = "Handle"
	_lever_handle.position = Vector3(0.0, 1.05, 0.0)
	_lever_handle.rotation_degrees.x = -45.0
	lever.add_child(_lever_handle)
	_box(_lever_handle, "Stick", Vector3(0.0, 0.5, 0.0), Vector3(0.12, 1.0, 0.12), RED, false)
	_box(_lever_handle, "Knob", Vector3(0.0, 1.05, 0.0), Vector3(0.28, 0.28, 0.28), GOLD, false)
	_label3d(world, "TUAS GERBANG", Vector3(LEVER_POS.x, 3.2, LEVER_POS.z), 44, GOLD)
	_prop(CRATES, world, Vector3(9.5, 0.0, -30.0), 0.4, 1.0)
	potion_pickup = POTION.instantiate()
	potion_pickup.name = "TutorialPotion"
	potion_pickup.pickup_id = &"tutorial_potion"
	potion_pickup.position = POTION_POS
	world.add_child(potion_pickup)
	_label3d(world, "RAMUAN (opsional)", Vector3(POTION_POS.x, 2.4, POTION_POS.z), 36, GOLD)
	_build_gate(1, "GERBANG 2 TERKUNCI\nSelesaikan semua langkah wajib Bagian 2")


func _build_section2() -> void:
	_signpost(Vector3(4.5, 0.0, -42.0), "Bagian 3: Dasar Pertempuran")
	# Arena ring of stones, practice board, torches and the pier.
	for i in 24:
		var angle := TAU * float(i) / 24.0
		_box(world, "ArenaStone%d" % i, Vector3(cos(angle) * 11.0, 0.22, -66.0 + sin(angle) * 11.0), Vector3(0.7, 0.44, 0.7), STONE, false, Vector3(0.0, rad_to_deg(angle), 0.0))
	dummy = DUMMY.instantiate()
	dummy.name = "PapanLatihan"
	dummy.position = DUMMY_POS
	world.add_child(dummy)
	_label3d(world, "PAPAN LATIHAN", Vector3(DUMMY_POS.x, 3.0, DUMMY_POS.z), 44, GOLD)
	_label3d(world, "AREA PENJAGA", Vector3(5.0, 4.0, -72.0), 44, RED)
	for x in [-9.0, 9.0]:
		_prop(TORCH, world, Vector3(x, 0.0, -48.0), 0.0, 2.0)
	# Pier with a sailboat at its end.
	_box(world, "Pier", Vector3(0.0, -0.15, NORTH_Z - 7.0), Vector3(6.0, 0.3, 14.0), WOOD)
	for z in [-88.0, -92.0, -96.0, -100.0]:
		for x in [-3.0, 3.0]:
			_box(world, "PierPost", Vector3(x, 0.6, z), Vector3(0.25, 1.2, 0.25), DARK_WOOD, false)
	var boat := Node3D.new()
	boat.name = "Perahu"
	boat.position = Vector3(0.0, -0.1, -104.0)
	world.add_child(boat)
	_box(boat, "Hull", Vector3(0.0, 0.4, 0.0), Vector3(2.6, 0.8, 6.0), Color("a0522d"), false)
	_box(boat, "Bow", Vector3(0.0, 0.4, -3.4), Vector3(1.6, 0.8, 1.4), Color("a0522d"), false, Vector3(0.0, 45.0, 0.0))
	_box(boat, "Mast", Vector3(0.0, 2.6, -0.4), Vector3(0.18, 4.4, 0.18), WOOD, false)
	_box(boat, "Sail", Vector3(0.0, 2.8, 0.5), Vector3(0.05, 3.0, 2.2), Color("f1ead6"), false)
	_label3d(world, "PERAHU", Vector3(0.0, 5.6, -104.0), 48, GOLD)


func _build_gate(index: int, text: String) -> void:
	var z: float = GATE_Z[index]
	var gate := Node3D.new()
	gate.name = "Gate%d" % index
	gate.position = Vector3(0.0, 0.0, z)
	world.add_child(gate)
	for side in [[-1.0, "Left"], [1.0, "Right"]]:
		var body := StaticBody3D.new()
		body.name = "Fence" + side[1]
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = Vector3(side[0] * 8.7, 1.5, 0.0)
		var shape := BoxShape3D.new()
		shape.size = Vector3(11.4, 3.0, 0.6)
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
		gate.add_child(body)
		var x := -5.0
		while x <= 5.0:
			_box(body, "Post", Vector3(x, 0.0, 0.0), Vector3(0.45, 3.0, 0.45), WOOD, false)
			x += 0.9
	var door := StaticBody3D.new()
	door.name = "Door"
	door.collision_layer = 1
	door.collision_mask = 0
	door.position = Vector3(0.0, 1.5, 0.0)
	var door_shape := BoxShape3D.new()
	door_shape.size = Vector3(6.0, 3.0, 0.6)
	var door_collider := CollisionShape3D.new()
	door_collider.shape = door_shape
	door.add_child(door_collider)
	var planks := MeshInstance3D.new()
	var plank_mesh := BoxMesh.new()
	plank_mesh.size = Vector3(6.0, 3.0, 0.5)
	plank_mesh.material = _mat(DARK_WOOD)
	planks.mesh = plank_mesh
	door.add_child(planks)
	var bar := MeshInstance3D.new()
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(6.2, 0.3, 0.6)
	bar_mesh.material = _mat(GOLD, 0.6)
	bar.mesh = bar_mesh
	door.add_child(bar)
	gate.add_child(door)
	_doors.append(door)
	var board := _label3d(gate, text, Vector3(0.0, 4.2, 0.0), 44, RED)
	_gate_signs.append(board)


func _build_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20240611
	for i in 34:
		var z := rng.randf_range(NORTH_Z + 4.0, SOUTH_Z - 2.0)
		var x := -HALF_WIDTH - rng.randf_range(1.0, 8.0)
		if i % 3 == 0:
			_palm(world, Vector3(x, 0.4, z), rng.randf_range(4.5, 6.5), rng.randf() * TAU)
		else:
			_prop(ROCKS[i % ROCKS.size()], world, Vector3(x, 0.0, z), rng.randf() * TAU, rng.randf_range(1.2, 2.4))
	for i in 10:
		var z := rng.randf_range(NORTH_Z + 6.0, SOUTH_Z - 4.0)
		_palm(world, Vector3(HALF_WIDTH + rng.randf_range(0.8, 2.0), -0.15, z), rng.randf_range(4.0, 5.5), PI + rng.randf_range(-0.6, 0.6))
	for i in 7:
		_prop(ROCKS[i % ROCKS.size()], world, Vector3(-12.0 + float(i) * 4.0, 0.0, SOUTH_Z + 1.4), rng.randf() * TAU, rng.randf_range(2.0, 3.0))
	_prop(BARREL, world, Vector3(-12.0, 0.0, 30.0), 0.3, 1.0)
	_prop(BARREL, world, Vector3(-12.6, 0.0, 31.4), 1.1, 1.0)
	_prop(CHEST, world, Vector3(-11.6, 0.0, 28.0), 0.9, 1.0)
	for i in 6:
		_prop(ROCKS[i % ROCKS.size()], world, Vector3(-13.6 + float(i % 2), 0.0, -4.0 - float(i) * 12.0), rng.randf() * TAU, 1.0)


func _build_stations() -> void:
	_lever_station = _station("LeverStation", LEVER_POS, "Tarik tuas gerbang", 1.2)
	_lever_station.used.connect(_on_lever_used)
	_retry_station = _station("RetryStation0", Vector3(3.0, 0.0, 8.0), "Simpan ulang progres latihan", 0.8)
	_retry_station.available = false
	_retry_station.used.connect(_try_finish_section)
	_box(_retry_station, "Marker", Vector3(0.0, 0.5, 0.0), Vector3(0.3, 1.0, 0.3), GOLD, false)
	_boat_station = _station("BoatStation", BOAT_STATION_POS, "Naik perahu menuju Peta Pelayaran", 1.0)
	_boat_station.available = false
	_boat_station.used.connect(_complete_tutorial)


func _station(station_name: String, where: Vector3, prompt: String, focus: float) -> Station:
	var station := Station.new()
	station.name = station_name
	station.position = where
	station.prompt_text = prompt
	station.focus_height = focus
	world.add_child(station)
	return station


# --- Primitive builders -----------------------------------------------------------------------------------------------

func _mat(color: Color, rough := 1.0, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [color.to_html(), rough, emission]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	material.metallic_specular = 0.0
	if emission > 0.0:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = emission
	_materials[key] = material
	return material


func _box(parent: Node, node_name: String, pos: Vector3, size: Vector3, color: Color, solid := true, rot_deg := Vector3.ZERO) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _mat(color)
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	if not solid:
		visual.name = node_name
		visual.position = pos
		visual.rotation_degrees = rot_deg
		parent.add_child(visual)
		return visual
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.rotation_degrees = rot_deg
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	body.add_child(visual)
	parent.add_child(body)
	return body


func _wall(parent: Node, node_name: String, pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	parent.add_child(body)


func _label3d(parent: Node, text: String, pos: Vector3, font_size: int, color: Color, pixel_size := 0.008) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.position = pos
	label.font = UI_THEME.title_font()
	label.font_size = font_size
	label.pixel_size = pixel_size
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = color
	label.outline_size = 18
	label.outline_modulate = Color(0.03, 0.05, 0.08, 1.0)
	label.visibility_range_end = 70.0
	parent.add_child(label)
	return label


func _signpost(pos: Vector3, text: String) -> void:
	_box(world, "SignPost", pos + Vector3(0.0, 1.0, 0.0), Vector3(0.2, 2.0, 0.2), DARK_WOOD, false)
	_box(world, "SignBoard", pos + Vector3(0.0, 1.9, 0.0), Vector3(2.8, 1.0, 0.12), WOOD, false, Vector3(0.0, 15.0, 0.0))
	# Lettering sits on the board face (not floating above it) so it reads against dark wood, not bright sand.
	_label3d(world, text, pos + Vector3(0.0, 1.9, 0.3), 26, UI_THEME.TEXT, 0.0055)


func _prop(path: String, parent: Node3D, pos: Vector3, yaw: float, scale_factor: float) -> void:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path)
	var scene := _scene_cache[path] as PackedScene
	if scene == null:
		return
	var node := scene.instantiate() as Node3D
	node.position = pos
	node.rotation.y = yaw
	node.scale = Vector3.ONE * scale_factor
	parent.add_child(node)


func _palm(parent: Node3D, pos: Vector3, height: float, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = height
	trunk_mesh.material = _mat(WOOD)
	var trunk := MeshInstance3D.new()
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(height * 0.07, height * 0.5, 0.0)
	trunk.rotation.z = deg_to_rad(-8.0)
	root.add_child(trunk)
	var crown := Node3D.new()
	crown.position = Vector3(height * 0.139, height * 0.99, 0.0)
	root.add_child(crown)
	var leaf_mesh := BoxMesh.new()
	leaf_mesh.size = Vector3(2.8, 0.05, 0.6)
	leaf_mesh.material = _mat(LEAF)
	for i in 7:
		var pivot := Node3D.new()
		pivot.rotation.y = TAU * float(i) / 7.0
		crown.add_child(pivot)
		var droop := Node3D.new()
		droop.rotation.z = deg_to_rad(-22.0)
		pivot.add_child(droop)
		var leaf := MeshInstance3D.new()
		leaf.mesh = leaf_mesh
		leaf.position.x = 1.3
		droop.add_child(leaf)


# --- HUD --------------------------------------------------------------------------------------------------------------

func _build_hud() -> void:
	_check_on = load(UI_THEME.ADV + "checkbox_beige_checked.png") as Texture2D
	_check_off = load(UI_THEME.ADV + "checkbox_beige_empty.png") as Texture2D
	var layer := CanvasLayer.new()
	layer.name = "TutorialHud"
	add_child(layer)
	var root := Control.new()
	root.name = "Root"
	root.theme = UI_THEME.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_vitals(root)
	_build_guide(root)
	_build_bottom_stack(root)


## Top-left: labelled, numeric HP and Stamina plus the potion count with its Q key.
func _build_vitals(root: Control) -> void:
	var vitals := PanelContainer.new()
	vitals.name = "Vitals"
	vitals.theme_type_variation = &"HudPanel"
	vitals.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.position = Vector2(HUD_MARGIN, HUD_MARGIN)
	root.add_child(vitals)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals.add_child(column)
	var hp := _vital_row(column, &"hp", UI_THEME.HP, "Nyawa", &"HpBar", 20.0)
	_hp_bar = hp["bar"]
	_hp_value = hp["value"]
	var stamina := _vital_row(column, &"stamina", UI_THEME.STAMINA, "Stamina", &"StaminaBar", 14.0)
	_stamina_bar = stamina["bar"]
	_stamina_value = stamina["value"]
	var potion := HBoxContainer.new()
	potion.name = "PotionRow"
	potion.add_theme_constant_override("separation", 8)
	potion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(potion)
	potion.add_child(_icon_rect(&"potion", UI_THEME.GOOD))
	potion.add_child(_text("PotionName", "Ramuan", 16, UI_THEME.TEXT, 56.0))
	_potion_label = _text("PotionLabel", "", 16, UI_THEME.GOLD, 40.0)
	potion.add_child(_potion_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	potion.add_child(spacer)
	potion.add_child(_key_cap("Q", 24.0))
	potion.add_child(_text("PotionKeyHint", "minum", UI_THEME.SIZE_SMALL, UI_THEME.MUTED))


func _vital_row(parent: Control, icon_id: StringName, tint: Color, title: String, variation: StringName, bar_height: float) -> Dictionary:
	var row := HBoxContainer.new()
	row.name = "%sRow" % title
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	row.add_child(_icon_rect(icon_id, tint))
	row.add_child(_text("%sName" % title, title, 16, UI_THEME.TEXT, 56.0))
	var bar := _bar(variation, bar_height, 130.0)
	bar.name = String(variation)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	var value := _text("%sValue" % title, "", 16, UI_THEME.TEXT, 58.0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(value)
	return {"bar": bar, "value": value}


## Top-right: self-contained mission panel (section, progress, checklist, hint and controls).
func _build_guide(root: Control) -> void:
	var guide := PanelContainer.new()
	guide.name = "GuidePanel"
	guide.theme_type_variation = &"HudPanel"
	guide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.anchor_left = 1.0
	guide.anchor_right = 1.0
	guide.offset_left = -(GUIDE_WIDTH + HUD_MARGIN)
	guide.offset_right = -HUD_MARGIN
	guide.offset_top = HUD_MARGIN
	guide.custom_minimum_size.x = GUIDE_WIDTH
	root.add_child(guide)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide.add_child(column)
	_section_index = _text("SectionIndex", "", UI_THEME.SIZE_SMALL, UI_THEME.MUTED)
	column.add_child(_section_index)
	_section_title = Label.new()
	_section_title.name = "SectionTitle"
	_section_title.theme_type_variation = &"HeadingLabel"
	_section_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_section_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_section_title)
	var progress := HBoxContainer.new()
	progress.name = "ProgressRow"
	progress.add_theme_constant_override("separation", 8)
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(progress)
	_section_bar = ProgressBar.new()
	_section_bar.name = "SectionBar"
	_section_bar.max_value = float(SECTIONS.size())
	_section_bar.show_percentage = false
	_section_bar.custom_minimum_size = Vector2(0.0, 12.0)
	_section_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_section_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_section_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_child(_section_bar)
	_progress_label = _text("ProgressText", "", UI_THEME.SIZE_SMALL, UI_THEME.GOLD, 32.0)
	_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	progress.add_child(_progress_label)
	column.add_child(UI_THEME.divider(12.0))
	_step_list = VBoxContainer.new()
	_step_list.name = "StepList"
	_step_list.add_theme_constant_override("separation", 4)
	_step_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_step_list)
	_hint_label = _text("Hint", "", 15, UI_THEME.TEXT)
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_hint_label)
	column.add_child(UI_THEME.divider(12.0))
	var controls_title := _text("ControlsTitle", "KONTROL", UI_THEME.SIZE_SMALL, UI_THEME.GOLD)
	controls_title.add_theme_font_override("font", UI_THEME.title_font())
	column.add_child(controls_title)
	_controls_label = _text("Controls", "", UI_THEME.SIZE_SMALL, UI_THEME.MUTED)
	_controls_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_controls_label)


## Bottom centre, growing upward: save error, framed interaction prompt, then the transient message. Kept off the
## screen centre so the character stays in clear air.
func _build_bottom_stack(root: Control) -> void:
	var stack := VBoxContainer.new()
	stack.name = "BottomStack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.add_theme_constant_override("separation", 8)
	stack.anchor_left = 0.0
	stack.anchor_right = 1.0
	stack.anchor_top = 1.0
	stack.anchor_bottom = 1.0
	stack.offset_left = 80.0
	stack.offset_right = -80.0
	stack.offset_top = -HUD_MARGIN - 8.0
	stack.offset_bottom = -HUD_MARGIN - 8.0
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(stack)

	_error_panel = _stack_panel(stack, "SaveErrorPanel", &"Pill")
	var error_box := (UI_THEME.theme().get_stylebox("panel", "Pill").duplicate() as StyleBoxFlat)
	error_box.bg_color = Color(0.18, 0.05, 0.06, 0.94)
	error_box.border_color = UI_THEME.DANGER
	_error_panel.add_theme_stylebox_override("panel", error_box)
	_error_label = _wrapped_label("SaveError", UI_THEME.SIZE_BODY, UI_THEME.TEXT)
	_error_panel.add_child(_error_label)
	_error_panel.hide()

	_prompt_panel = _stack_panel(stack, "PromptPanel", &"HudPanel")
	var prompt_row := HBoxContainer.new()
	prompt_row.add_theme_constant_override("separation", 10)
	prompt_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_child(prompt_row)
	prompt_row.add_child(_key_cap("E", 32.0))
	_prompt_label = _text("Prompt", "", UI_THEME.SIZE_HEADING - 4, UI_THEME.TEXT)
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt_row.add_child(_prompt_label)
	_prompt_panel.hide()

	_banner_panel = _stack_panel(stack, "BannerPanel", &"Pill")
	_banner_label = _wrapped_label("Banner", UI_THEME.SIZE_BODY, UI_THEME.GOLD)
	_banner_panel.add_child(_banner_label)
	_banner_panel.hide()


func _stack_panel(parent: Control, node_name: String, variation: StringName) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme_type_variation = variation
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(panel)
	return panel


func _wrapped_label(node_name: String, font_size: int, color: Color) -> Label:
	var label := _text(node_name, "", font_size, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _text(node_name: String, text: String, font_size: int, color: Color, min_width := 0.0) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.custom_minimum_size.x = min_width
	return label


func _icon_rect(icon_id: StringName, tint: Color) -> TextureRect:
	var rect := TextureRect.new()
	rect.name = "Icon_%s" % icon_id
	rect.texture = UI_THEME.icon(icon_id)
	rect.modulate = tint
	rect.custom_minimum_size = Vector2(22.0, 22.0)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


## Keyboard key art for a key name; falls back to a bracketed label when no art exists.
func _key_cap(key_name: String, px: float) -> Control:
	var tex := UI_THEME.key_texture(key_name)
	if tex == null:
		return _text("Key_%s" % key_name, "[%s]" % key_name, UI_THEME.SIZE_BODY, UI_THEME.GOLD)
	var rect := TextureRect.new()
	rect.name = "Key_%s" % key_name
	rect.texture = tex
	rect.custom_minimum_size = Vector2(px, px)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _bar(variation: StringName, height: float, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.theme_type_variation = variation
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(width, height)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return bar


func _refresh_section() -> void:
	_hud_section_shown = section
	_section_index.text = "BAGIAN %d DARI %d" % [section + 1, SECTIONS.size()]
	_section_title.text = SECTIONS[section]["title"]
	_controls_label.text = CONTROLS[section]
	for child in _step_list.get_children():
		_step_list.remove_child(child)
		child.free()
	_step_labels.clear()
	_step_glyphs.clear()
	_step_state.clear()
	for step: Array in SECTIONS[section]["steps"]:
		var row := HBoxContainer.new()
		row.name = "Row_%s" % step[0]
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_step_list.add_child(row)
		var glyph := TextureRect.new()
		glyph.name = "Glyph"
		glyph.texture = _check_off
		glyph.custom_minimum_size = Vector2(22.0, 22.0)
		glyph.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		glyph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(glyph)
		var label := _text("Step_%s" % step[0], "", 16, UI_THEME.TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(label)
		_step_labels[step[0]] = label
		_step_glyphs[step[0]] = glyph
		_step_state[step[0]] = -1


func _step_name(id: StringName) -> String:
	for step: Array in SECTIONS[section]["steps"]:
		if step[0] == id:
			return step[1]
	return String(id)


func _step_detail(id: StringName) -> String:
	match id:
		&"walk":
			return " (%d/%d m)" % [mini(int(_walked), int(WALK_GOAL)), int(WALK_GOAL)]
		&"look":
			return " (%d%%)" % mini(int(_look_total / LOOK_GOAL * 100.0), 100)
		&"hit":
			return " (HP %d)" % dummy.health.current_health if dummy != null else ""
		&"block":
			return " (%.1f/%.1f d)" % [minf(_block_time, BLOCK_GOAL), BLOCK_GOAL]
		&"enemy":
			if _guard == null:
				return " (muncul setelah 3 langkah di atas)"
			return " (HP %d)" % _guard.get_node("Health").current_health
	return ""


func _process(delta: float) -> void:
	var health: Node = player.get_health()
	if health != null:
		_show_vital(_hp_bar, _hp_value, float(health.current_health), float(health.max_health))
	_show_vital(_stamina_bar, _stamina_value, player.stamina, player.max_stamina)
	_set_text(_potion_label, "%d/%d" % [player.potion_count, player.max_potions])
	var prompt: String = interactor.get_prompt()
	if prompt != _shown_prompt:
		_shown_prompt = prompt
		_prompt_label.text = prompt.trim_prefix("[E] ")
		_prompt_panel.visible = prompt != ""
	if _hud_section_shown != section:
		_refresh_section()
	var first_hint := ""
	var completed := 0
	var required := 0
	var current_found := false
	for step: Array in SECTIONS[section]["steps"]:
		var id: StringName = step[0]
		var finished := _done.has(id)
		var is_current: bool = not finished and not step[2] and not current_found
		if is_current:
			current_found = true
		var state := 2 if finished else (1 if is_current else (3 if step[2] else 0))
		var label: Label = _step_labels[id]
		_set_text(label, "%s%s%s" % [step[1], " (opsional)" if step[2] else "", "" if finished else _step_detail(id)])
		if _step_state[id] != state:
			_step_state[id] = state
			_style_step(id, state)
		if not step[2]:
			required += 1
			if finished:
				completed += 1
			elif first_hint == "" and HINTS.has(id):
				first_hint = HINTS[id]
	_section_bar.value = float(section) + float(completed) / float(maxi(required, 1))
	_set_text(_progress_label, "%d/%d" % [completed, required])
	var hurt: bool = health != null and health.current_health < health.max_health * 0.6
	if section == 2 and hurt and player.potion_count > 0 and not player.is_dead():
		first_hint = "Terluka? Tekan Q untuk minum ramuan (1,5 detik, tidak bisa saat diserang)."
	if _final_ready:
		first_hint = "Semua selesai. Naik perahu di ujung dermaga utara (E)."
	elif _retry_pending:
		first_hint = "Progres belum tersimpan. Tekan E pada penanda untuk mencoba lagi."
	elif section == 0 and _done.size() == 3 and not _gates_open[0]:
		first_hint = "Menyimpan..."
	_set_text(_hint_label, first_hint)
	_hint_label.visible = first_hint != ""
	if _banner_time > 0.0:
		_banner_time -= delta
		if _banner_time <= 0.0:
			_banner_label.text = ""
			_banner_panel.hide()
		elif _banner_time < 1.0:
			_banner_panel.modulate.a = _banner_time


func _set_text(label: Label, text: String) -> void:
	if label.text != text:
		label.text = text


func _show_vital(bar: ProgressBar, value_label: Label, value: float, maximum: float) -> void:
	bar.max_value = maximum
	bar.value = value
	_set_text(value_label, "%d/%d" % [ceili(value), ceili(maximum)])


func _style_step(id: StringName, state: int) -> void:
	var glyph: TextureRect = _step_glyphs[id]
	var label: Label = _step_labels[id]
	glyph.texture = _check_on if state == 2 else _check_off
	match state:
		2:
			glyph.modulate = UI_THEME.GOOD
			label.add_theme_color_override("font_color", UI_THEME.GOOD)
		1:
			glyph.modulate = UI_THEME.GOLD
			label.add_theme_color_override("font_color", UI_THEME.GOLD)
		3:
			glyph.modulate = Color(UI_THEME.MUTED, 0.75)
			label.add_theme_color_override("font_color", UI_THEME.MUTED)
		_:
			glyph.modulate = Color.WHITE
			label.add_theme_color_override("font_color", UI_THEME.TEXT)


func _say(text: String, seconds: float) -> void:
	_banner_label.text = text
	_fit_width(_banner_label, text)
	_banner_panel.modulate.a = 1.0
	_banner_panel.show()
	_banner_time = seconds


func _show_error(text: String) -> void:
	_error_label.text = text
	_fit_width(_error_label, text)
	_error_panel.show()


func _clear_error() -> void:
	_error_panel.hide()


## Sizes an autowrapping label to its text (capped to the screen) so a shrink-wrapped panel keeps a sensible width.
func _fit_width(label: Label, text: String) -> void:
	var font := label.get_theme_font("font")
	var font_size := label.get_theme_font_size("font_size")
	var width := 0.0
	for line in text.split("\n"):
		width = maxf(width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var limit := minf(maxf(get_viewport().get_visible_rect().size.x - 200.0, 240.0), 640.0)
	label.custom_minimum_size.x = clampf(width + 4.0, 0.0, limit)


func _hook_pause_menu() -> void:
	var resume: Button = camera.get_resume_button()
	var box := resume.get_parent()
	var title := Button.new()
	title.name = "MenuJudul"
	title.text = "Menu Judul (progres tersimpan)"
	title.custom_minimum_size = Vector2(260.0, 48.0)
	title.focus_mode = Control.FOCUS_ALL
	title.pressed.connect(func() -> void: FLOW.open_title(self))
	UI_THEME.hover_button(title)
	box.add_child(title)
	var quit := Button.new()
	quit.name = "Keluar"
	quit.text = "Keluar"
	quit.custom_minimum_size = Vector2(260.0, 48.0)
	quit.focus_mode = Control.FOCUS_ALL
	quit.pressed.connect(func() -> void: FLOW.quit(self))
	UI_THEME.hover_button(quit)
	box.add_child(quit)
