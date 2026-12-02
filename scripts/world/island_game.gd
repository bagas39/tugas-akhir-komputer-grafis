extends Node3D
## One scene owns one island session. Campaign saves retain earlier cleared sessions across voyages.
const SESSION = preload("res://scripts/world/session_progress.gd")
const INTERACTOR = preload("res://scripts/interaction/interactor.gd")
const PRESENTATION = preload("res://scripts/ui/island_presentation.gd")
const SYMBOL = preload("res://scenes/objectives/symbol_pillars.tscn")
const ENERGY = preload("res://scenes/objectives/energy_path.tscn")
const SUMMIT = preload("res://scenes/objectives/summit_route.tscn")
const BOSS = preload("res://scenes/boss/gatekeeper_encounter.tscn")
const CHECKPOINT = preload("res://scenes/world/checkpoint.tscn")
const POTION = preload("res://scenes/world/potion_pickup.tscn")
const STANDARD = preload("res://scenes/enemies/standard_melee.tscn")
const HEAVY = preload("res://scenes/enemies/heavy_melee.tscn")
const RANGED = preload("res://scenes/enemies/ranged_enemy.tscn")
const QA_RUNNER := "res://scripts/tests/island_playthrough.gd"
const TIDAL_QA_RUNNER := "res://scripts/tests/tidal_playthrough.gd"
const CAMPAIGN_QA_RUNNER := "res://scripts/tests/campaign_playthrough.gd"
const SAVE = preload("res://scripts/world/island_save.gd")
const CAMPAIGN := preload("res://scripts/world/campaign_flow.gd")
const LANDMARKS = preload("res://scripts/world/island_landmarks.gd")
const ATMOSPHERE = preload("res://scripts/world/island_atmosphere.gd")
const PASSAGE = preload("res://scripts/world/central_passage.gd")
const ISLANDS := {
	1: {"terrain": "res://scripts/world/island_terrain.gd", "trials": ""},
	2: {"terrain": "res://scripts/world/tidal_island.gd", "trials": "res://scripts/objectives/tidal_trials.gd"},
	3: {"terrain": "res://scripts/world/lighthouse_island.gd", "trials": "res://scripts/objectives/lighthouse_trials.gd"},
}
const PROGRESS := preload("res://scripts/world/campaign_progress.gd")

@export var island_seed: int = 42
@export var procedural: bool = true
@export var start_in_menu: bool = true
var island_index := 1
var show_arrival_intro := false
var replay_campaign: Dictionary = {}
var _completed_island_sessions: Dictionary = {}
var session: Node
var interactor: Node
var terrain: Node3D
var boss: Node3D
var presentation: CanvasLayer
var objectives: Node3D
var passage: Node3D
var pending_save: Dictionary = {}
var _run_active := false
var _qa_mode := false
var _save_elapsed := 0.0
var _save_dirty := false
var _saved_elapsed := 0.0
@onready var player: CharacterBody3D = $Player

func _ready() -> void:
	get_tree().auto_accept_quit = false
	var args := OS.get_cmdline_user_args()
	var qa_campaign := args.has("--qa-campaign")
	if qa_campaign and not get_tree().root.has_node(^"QaCampaign"):
		# Construct first: the runner selects its scratch save before the title reads Continue state.
		var qa: Node = (load(CAMPAIGN_QA_RUNNER) as GDScript).new()
		qa.name = &"QaCampaign"
		get_tree().root.add_child.call_deferred(qa)
		qa.attach.call_deferred(self, args)
	if args.has("--playtest") and not qa_campaign and not args.has("--qa-playthrough") \
			and not args.has("--qa-tidal-playthrough") and not args.has("--qa-no-save"):
		# Manual playtest profile: a private save so the player's real campaign is never read, replaced or cleared.
		DirAccess.make_dir_recursive_absolute("user://manual_playtest")
		SAVE.save_path = "user://manual_playtest/island_save.json"
	var qa_playthrough := not qa_campaign and args.has("--qa-playthrough")
	var qa_tidal := not qa_campaign and args.has("--qa-tidal-playthrough")
	_qa_mode = qa_playthrough or qa_tidal or args.has("--qa-no-save")
	for argument in args:
		if argument.begins_with("--seed="):
			island_seed = argument.trim_prefix("--seed=").to_int()
	if qa_playthrough or qa_tidal:
		start_in_menu = false
		if args.has("--qa-baseline"):
			procedural = false
	if qa_tidal:
		island_index = 2
	if not pending_save.is_empty():
		island_seed = int(pending_save["island_seed"])
		procedural = bool(pending_save["procedural"])
		island_index = int(pending_save.get("active_island", 1))
		_completed_island_sessions = pending_save.get("completed_island_sessions", {})
	for path in ["World", "DummyNear", "DummyFar", "HUD"]:
		var old := get_node_or_null(path)
		if old != null:
			old.free()
	if start_in_menu and pending_save.is_empty() and not is_replay():
		_build_title()
		return
	var definition: Dictionary = ISLANDS[island_index]
	var world_script := load(definition["terrain"]) as GDScript
	terrain = world_script.new()
	terrain.name = "World"
	terrain.configure(island_seed, procedural)
	add_child(terrain)
	player.position = get_world_anchor(&"spawn") + Vector3(0, 0.1, 0)
	session = SESSION.new()
	session.name = "Session"
	session.player_path = NodePath("../Player")
	if island_index != 1:
		session.death_y = world_script.FALL_Y
	add_child(session)
	if not pending_save.is_empty() and not session.import_state(pending_save["session"]):
		pending_save.clear()
	session.initialize(player)
	interactor = INTERACTOR.new()
	interactor.name = "Interactor"
	interactor.player_path = NodePath("../Player")
	add_child(interactor)
	var trial_script: String = definition["trials"]
	objectives = Node3D.new() if trial_script.is_empty() else (load(trial_script) as GDScript).new()
	objectives.name = "Objectives"
	add_child(objectives)
	if not trial_script.is_empty():
		objectives.build(player, session, terrain.layout["anchors"])
	else:
		_add_objective(SYMBOL, "SymbolPillars", get_world_anchor(&"symbol"))
		_add_objective(ENERGY, "EnergyPath", get_world_anchor(&"energy"))
		_add_objective(SUMMIT, "SummitRoute", get_world_anchor(&"summit"))
	boss = BOSS.instantiate()
	boss.name = "BossEncounter"
	boss.tidal_variant = island_index == 2
	boss.lighthouse_variant = island_index == 3
	boss.position = get_world_anchor(&"boss")
	add_child(boss)
	boss.setup(player, session)
	if island_index == 3:
		terrain.set_beacon_lit(session.puzzle_progress.get(SAVE.KEY_LIGHTHOUSE_BEACON_LIT, false))
		boss.beacon_lit.connect(_on_beacon_lit)
	_add_checkpoint(&"camp", "CampCheckpoint", terrain.layout["camp"])
	_add_checkpoint(&"symbol_checkpoint", "SymbolCheckpoint", get_world_anchor(&"symbol_checkpoint"))
	_add_checkpoint(&"energy_checkpoint", "EnergyCheckpoint", get_world_anchor(&"energy_checkpoint"))
	if island_index == 2:
		_add_checkpoint(&"summit_foot", "AqueductCheckpoint", get_world_anchor(&"foothill_checkpoint"))
	elif island_index == 3:
		_add_checkpoint(&"summit_foot", "CliffCheckpoint", get_world_anchor(&"foothill_checkpoint"))
		_add_checkpoint(&"summit_top", "SummitCheckpoint", get_world_anchor(&"summit_checkpoint"))
	for config: Dictionary in terrain.layout["potions"]:
		var potion = POTION.instantiate()
		potion.pickup_id = config["id"]
		potion.position = config["position"]
		terrain.add_child(potion)
	_build_encounters()
	if island_index == 1:
		passage = PASSAGE.new()
		passage.name = "CentralPassage"
		add_child(passage)
		passage.build(terrain, session, island_seed)
		var landmarks := LANDMARKS.new()
		landmarks.name = "Landmarks"
		add_child(landmarks)
		landmarks.build(terrain)
	var atmosphere := ATMOSPHERE.new()
	atmosphere.name = "Atmosphere"
	add_child(atmosphere)
	atmosphere.build(self, terrain, island_index)
	if not pending_save.is_empty():
		_restore_saved_player()
	presentation = PRESENTATION.new()
	presentation.name = "Presentation"
	add_child(presentation)
	presentation.setup(self, player, session, interactor, boss, island_index, is_replay())
	presentation.set_run_options(island_seed, procedural, _saved_elapsed)
	boss.encounter_started.connect(func(): save_run())
	boss.encounter_won.connect(func(): save_run())
	boss.completed.connect(_on_island_completed)
	session.status_changed.connect(_mark_save_dirty)
	player.potion_drunk.connect(func(_healed: int): _mark_save_dirty())
	if start_in_menu:
		presentation.show_menu()
	elif session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false):
		presentation.show_completion(false)
	else:
		presentation.begin_play(show_arrival_intro)
	if (qa_playthrough and island_index == 1) or qa_tidal:
		var runner: Node = (load(TIDAL_QA_RUNNER if qa_tidal else QA_RUNNER) as GDScript).new()
		runner.name = "QaPlaythrough"
		add_child(runner)
		runner.attach.call_deferred(self, args)


## The opaque title UI does not need the playable world. Player stats still supply new-campaign defaults.
func _build_title() -> void:
	presentation = PRESENTATION.new()
	presentation.name = "Presentation"
	add_child(presentation)
	presentation.setup(self, player, null, null, null, 1, false)
	presentation.set_run_options(island_seed, procedural, 0.0)
	presentation.show_menu()

func _add_checkpoint(id: StringName, title: String, location: Vector3) -> void:
	var shrine = CHECKPOINT.instantiate()
	shrine.name = title
	shrine.checkpoint_id = id
	shrine.position = location
	terrain.add_child(shrine)

func _on_beacon_lit() -> void:
	terrain.set_beacon_lit(true)
	save_run()

func _on_island_completed() -> void:
	session.puzzle_progress[SAVE.KEY_ISLAND_COMPLETED] = true
	var saved := is_replay() or save_run()
	presentation.show_completion()
	if not saved and not _qa_mode:
		presentation.show_completion_save_error()


func _add_objective(scene: PackedScene, title: String, location: Vector3) -> void:
	var module := scene.instantiate() as Node3D
	module.name = title
	module.position = location
	objectives.add_child(module)
	module.setup(player, session)

func _build_encounters() -> void:
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	add_child(enemies)
	# Encounter composition is staged in the layout: melee-only introduction, single-ranged mixed pack, then heavy anchor.
	# Keep combat tuning local to the island; labs retain their baseline archetype contracts.
	var scenes := {"standard": STANDARD, "heavy": HEAVY, "ranged": RANGED}
	var tuning := {
		"standard": {"move_speed": 4.4, "damage": 26, "detect_range": 10.0, "leash_range": 16.0,
			"windup": 0.5, "recovery": 0.45, "cooldown": 0.45, "walk_anim_speed": 1.7},
		"heavy": {"move_speed": 3.1, "damage": 42, "detect_range": 10.0, "leash_range": 16.0,
			"windup": 0.9, "recovery": 0.85, "cooldown": 0.7, "walk_anim_speed": 1.2},
		"ranged": {"move_speed": 3.6, "damage": 22, "detect_range": 11.0, "leash_range": 17.0,
			"windup": 0.7, "recovery": 0.5, "cooldown": 0.85, "walk_anim_speed": 1.5},
	}
	for config: Dictionary in terrain.layout["encounters"]:
		var kind: String = config["archetype"]
		var enemy = (scenes[kind] as PackedScene).instantiate()
		enemy.enemy_id = config["id"]
		enemy.position = config["position"]
		enemy.player_path = NodePath("../../Player")
		enemy.overrides = tuning[kind].duplicate()
		enemies.add_child(enemy)
		session.register_enemy(enemy)


func start_new_campaign(seed_value: int, use_procedural: bool) -> bool:
	return CAMPAIGN.start_tutorial(self, seed_value, use_procedural, {
		"hp": player.max_hp, "stamina": player.max_stamina, "potions": player.starting_potions})


func is_replay() -> bool:
	return not replay_campaign.is_empty()


func return_to_voyage_map() -> bool:
	if CAMPAIGN.is_transitioning(self):
		return false
	if is_replay():
		CAMPAIGN.open_map(self, replay_campaign)
		return true
	if player.is_dead() or session.is_respawn_pending():
		return false
	var parked := _save_payload()
	parked["at_voyage_map"] = true
	if not _qa_mode and SAVE.write_save(parked) != OK:
		return false
	var cleared: bool = session.puzzle_progress.get(SAVE.KEY_ISLAND_COMPLETED, false)
	var highest := PROGRESS.highest_unlocked(island_index, cleared)
	var opened := highest if highest > island_index else 0
	CAMPAIGN.open_map(self, parked, opened)
	return true

func get_world_anchor(id: StringName) -> Vector3:
	return terrain.layout["anchors"][id]

func has_saved_run() -> bool:
	return SAVE.has_save()

func continue_saved_run() -> bool:
	if CAMPAIGN.is_transitioning(self) or is_replay():
		return false
	var saved := SAVE.read_save()
	if saved.is_empty():
		return false
	CAMPAIGN.open_saved(self, saved)
	return true

func begin_run() -> void:
	_run_active = true
	_mark_save_dirty()

func _mark_save_dirty() -> void:
	_save_dirty = true

func _process(delta: float) -> void:
	if not _run_active or _qa_mode or is_replay():
		return
	_save_elapsed += delta
	if _save_elapsed >= 5.0 or (_save_dirty and _save_elapsed >= 0.5):
		_save_elapsed = 0.0
		# Periodic resource persistence also catches damage without writing every stamina tick.
		save_run()

func save_run() -> bool:
	if not _run_active or _qa_mode or is_replay() or CAMPAIGN.is_transitioning(self) or session == null:
		return false
	# Death is an in-flight transaction. Persist only after checkpoint/boss respawn resolves.
	if player.is_dead() or session.is_respawn_pending():
		return false
	var result: Error = SAVE.write_save(_save_payload())
	_save_dirty = result != OK
	return result == OK

func _save_payload() -> Dictionary:
	return {
		"version": SAVE.VERSION, "active_island": island_index, "completed_island_sessions": _completed_island_sessions,
		"island_seed": island_seed, "procedural": procedural,
		"elapsed_seconds": presentation.get_run_time(),
		"session": session.export_state(),
		"player": {"hp": player.get_node("Health").current_health,
			"stamina": player.stamina, "potions": player.potion_count},
	}

func _restore_saved_player() -> void:
	_saved_elapsed = float(pending_save.get("elapsed_seconds", 0.0))
	player.restore_for_respawn()
	player.global_transform = session.checkpoint_transform
	var resources: Dictionary = pending_save["player"]
	var progress: Dictionary = session.puzzle_progress
	if progress.get(&"gatekeeper_started", false) and not progress.get(&"gatekeeper_defeated", false):
		resources = boss.get_snapshot()
		player.global_position = boss.to_global(Vector3(0, 0.1, 13.5))
	var health := player.get_node("Health")
	health.current_health = clampi(int(resources["hp"]), 1, player.max_hp)
	player.stamina = clampf(float(resources["stamina"]), 0.0, player.max_stamina)
	player.potion_count = clampi(int(resources["potions"]), 0, player.max_potions)
	health.health_changed.emit(health.current_health, health.max_health)
	player.resources_changed.emit()
	pending_save = {}

func quit_run(exit_code: int = 0) -> void:
	CAMPAIGN.quit(self, exit_code)


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST:
		return
	if CAMPAIGN.is_transitioning(self):
		quit_run()
	elif is_instance_valid(presentation):
		presentation.request_quit()
