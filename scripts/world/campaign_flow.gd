extends RefCounted
## Campaign navigation. Persist a destination before fading; replay never enters the save path.

const SAVE := preload("res://scripts/world/island_save.gd")
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")
const ISLAND_SCENE := "res://scenes/world/island_game.tscn"
const TUTORIAL_SCENE := "res://scenes/world/beach_tutorial.tscn"
const MAP_SCRIPT := "res://scripts/ui/voyage_map.gd"
const TRANSITION := &"campaign_transition"
const QUITTING := &"campaign_quitting"


static func start_tutorial(origin: Node, seed_value: int, procedural: bool, resources: Dictionary) -> bool:
	var campaign := {"version": SAVE.VERSION, "active_island": 0, "tutorial_step": 0,
		"island_seed": seed_value, "procedural": procedural, "elapsed_seconds": 0.0,
		"session": _empty_session(), "player": resources}
	if is_transitioning(origin) or SAVE.write_save(campaign) != OK:
		return false
	_queue_scene(origin, _make_tutorial.bind(campaign))
	return true


static func checkpoint_tutorial(campaign: Dictionary, step: int) -> bool:
	var updated := campaign.duplicate()
	updated["tutorial_step"] = step
	if SAVE.write_save(updated) != OK:
		return false
	campaign["tutorial_step"] = step
	return true


static func complete_tutorial(origin: Node, campaign: Dictionary) -> bool:
	var updated := campaign.duplicate()
	updated["tutorial_step"] = 0
	updated["active_island"] = 1
	updated["at_voyage_map"] = true
	updated["session"] = _empty_session()
	if is_transitioning(origin) or SAVE.write_save(updated) != OK:
		return false
	open_map(origin, updated, 1)
	return true


static func open_saved(origin: Node, campaign: Dictionary) -> void:
	if int(campaign["active_island"]) == 0:
		_queue_scene(origin, _make_tutorial.bind(campaign))
	elif campaign.get("at_voyage_map", false) or _is_cleared(campaign["session"]):
		open_map(origin, campaign)
	else:
		_open_island(origin, campaign, int(campaign["active_island"]), _at_initial_landing(campaign))


static func open_title(origin: Node) -> void:
	if not is_transitioning(origin):
		_queue_scene(origin, func() -> Node: return (load(ISLAND_SCENE) as PackedScene).instantiate(), "Memuat menu utama…")


static func open_map(origin: Node, campaign: Dictionary, revealed_island := 0) -> void:
	if not is_transitioning(origin):
		_queue_scene(origin, _make_map.bind(campaign, revealed_island))


static func _make_map(campaign: Dictionary, revealed_island: int) -> Control:
	var map: Control = (load(MAP_SCRIPT) as GDScript).new()
	map.name = "VoyageMap"
	var statuses := _map_statuses(campaign)
	var focus := 2 if statuses[1] != "locked" else 1
	map.configure(statuses, focus, revealed_island)
	map.island_requested.connect(_select_island.bind(map, campaign))
	map.menu_requested.connect(open_title.bind(map))
	map.quit_requested.connect(quit.bind(map))
	return map


static func is_transitioning(origin: Node) -> bool:
	return origin.has_meta(TRANSITION) or origin.has_meta(QUITTING)


static func quit(origin: Node, exit_code := 0) -> void:
	if origin.has_meta(QUITTING):
		return
	origin.set_meta(QUITTING, true)
	var tree := origin.get_tree()
	tree.paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	UI_THEME.release_resources()
	var effects := tree.root.get_node_or_null(^"CombatVfxHub")
	if effects != null:
		await effects.release_audio()
		effects.queue_free()
	origin.queue_free()
	# Let the renderer and mixer see scene destruction before ending the process.
	tree.create_timer(0.1, true).timeout.connect(tree.quit.bind(exit_code))


static func _map_statuses(campaign: Dictionary) -> PackedStringArray:
	var current := int(campaign["active_island"])
	var cleared := _is_cleared(campaign["session"])
	if current == 1:
		return PackedStringArray(["cleared", "ready"]) if cleared else PackedStringArray([
			"ready" if _at_initial_landing(campaign) else "continue", "locked"])
	return PackedStringArray(["cleared", "cleared" if cleared else (
		"ready" if _at_initial_landing(campaign) else "continue")])


static func _select_island(island: int, map: Control, campaign: Dictionary) -> void:
	if is_transitioning(map) or island < 1 or island > 2:
		return
	var status := _map_statuses(campaign)[island - 1]
	if status == "locked":
		return
	if status == "cleared":
		_open_island(map, campaign, island, false, true)
		return
	var next := campaign.duplicate()
	if island != int(campaign["active_island"]):
		next["active_island"] = island
		next["first_island_session"] = campaign["session"]
		next["session"] = _empty_session()
	next["at_voyage_map"] = false
	if SAVE.write_save(next) != OK:
		map.show_error("Gagal menyimpan keberangkatan. Progres sebelumnya aman. Coba lagi.")
		return
	_open_island(map, next, island, status == "ready")


static func _make_tutorial(campaign: Dictionary) -> Node:
	var tutorial: Node = (load(TUTORIAL_SCENE) as PackedScene).instantiate()
	tutorial.campaign_save = campaign
	return tutorial


static func _open_island(origin: Node, campaign: Dictionary, island: int, show_intro: bool, replay := false) -> void:
	_queue_scene(origin, _make_island.bind(campaign, island, show_intro, replay), "Memuat Pulau %d…" % island)


static func _make_island(campaign: Dictionary, island: int, show_intro: bool, replay: bool) -> Node:
	var next: Node = (load(ISLAND_SCENE) as PackedScene).instantiate()
	next.island_seed = int(campaign["island_seed"])
	next.procedural = bool(campaign["procedural"])
	next.island_index = island
	next.start_in_menu = false
	next.show_arrival_intro = show_intro
	if replay:
		next.replay_campaign = campaign
	else:
		next.pending_save = campaign
	return next


static func _queue_scene(origin: Node, make_scene: Callable, loading_text := "") -> void:
	origin.set_meta(TRANSITION, true)
	_replace_scene.call_deferred(origin, make_scene, loading_text)


static func _replace_scene(origin: Node, make_scene: Callable, loading_text: String) -> void:
	if not is_instance_valid(origin) or origin.has_meta(QUITTING):
		return
	var tree := origin.get_tree()
	await UI_THEME.fade_out(tree)
	if not is_instance_valid(origin) or origin.has_meta(QUITTING):
		return
	var loading: CanvasLayer
	if not loading_text.is_empty() and UI_THEME.animated():
		loading = _show_loading(tree.root, loading_text)
		# Synchronous world construction blocks the main thread. Paint the cue before starting it.
		await RenderingServer.frame_post_draw
		if not is_instance_valid(origin) or origin.has_meta(QUITTING):
			loading.queue_free()
			return
	var next: Node = make_scene.call()
	var root := tree.root
	root.remove_child(origin)
	origin.queue_free()
	tree.paused = false
	root.add_child(next)
	tree.current_scene = next
	if loading != null:
		loading.queue_free()
	UI_THEME.fade_in(tree, UI_THEME.FADE_IN_TIME, 2)


static func _show_loading(root: Window, text: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = &"VoyageLoading"
	layer.layer = UI_THEME.FADE_LAYER + 1
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.theme = UI_THEME.theme()
	label.add_theme_font_override(&"font", UI_THEME.title_font())
	label.add_theme_font_size_override(&"font_size", UI_THEME.SIZE_HEADING)
	label.add_theme_color_override(&"font_color", UI_THEME.GOLD)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text = text
	layer.add_child(label)
	root.add_child(layer)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer


static func _empty_session() -> Dictionary:
	return {"checkpoint_id": "", "checkpoint_transform": SAVE.encode_transform(Transform3D.IDENTITY),
		"collected": {}, "killed": [], "puzzle_progress": {}}


static func _is_cleared(session: Dictionary) -> bool:
	return session["puzzle_progress"].get(String(SAVE.KEY_ISLAND_COMPLETED), false)


static func _at_initial_landing(campaign: Dictionary) -> bool:
	return campaign["session"]["checkpoint_transform"] == SAVE.encode_transform(Transform3D.IDENTITY)
