extends Node3D
## Tanjung Mercusuar trials for the third island: Kebun Cermin (symbol), Ruang Pemberat (energy), Punggung Tebing (summit).
## Add this node to the island root at the world origin, then call `build(player, session, anchors)`.
## `anchors` supplies the three module centres (keys &"symbol", &"energy", &"summit") from the active layout. Symbol and energy
## modules keep every collider within +/-5.2 m of their centre (flat pad); the summit module within +/-4.5 m.
##
## Interface: build(), get_module(id) (&"symbol" | &"energy" | &"summit"), get_mirror_garden(), get_weight_room(),
## get_cliff_ridge(), get_artifacts() ({artifact id: pickup node}), is_built().
## Module getters are documented in lighthouse_mirror_garden.gd, lighthouse_weight_room.gd and lighthouse_cliff_ridge.gd.
## Session flags: symbol_pillars, energy_path, summit_shortcut. Artifact ids: forest_artifact, energy_artifact, summit_artifact.
## Lighthouse restoration (`lighthouse_beacon_lit`) and island completion are NOT handled here.

const MirrorGarden := preload("res://scripts/objectives/lighthouse_mirror_garden.gd")
const WeightRoom := preload("res://scripts/objectives/lighthouse_weight_room.gd")
const CliffRidge := preload("res://scripts/objectives/lighthouse_cliff_ridge.gd")

var _modules: Dictionary = {}
var _built := false


func build(player: Node3D, session: Node, anchors: Dictionary) -> void:
	if _built:
		return
	_built = true
	_modules[&"symbol"] = _add_module(MirrorGarden, "KebunCermin", &"symbol", anchors, player, session)
	_modules[&"energy"] = _add_module(WeightRoom, "RuangPemberat", &"energy", anchors, player, session)
	_modules[&"summit"] = _add_module(CliffRidge, "PunggungTebing", &"summit", anchors, player, session)


func is_built() -> bool:
	return _built


func get_module(id: StringName) -> Node3D:
	return _modules.get(id) as Node3D


func get_mirror_garden() -> Node3D:
	return get_module(&"symbol")


func get_weight_room() -> Node3D:
	return get_module(&"energy")


func get_cliff_ridge() -> Node3D:
	return get_module(&"summit")


func get_artifacts() -> Dictionary:
	var result := {}
	for module_id in _modules:
		var module = _modules[module_id]
		var item: Node3D = module.get_artifact() as Node3D
		result[StringName(item.get(&"pickup_id"))] = item
	return result


func _add_module(script: Script, node_name: String, id: StringName, anchors: Dictionary, player: Node3D, session: Node) -> Node3D:
	var module = Node3D.new()
	module.set_script(script)
	module.name = node_name
	module.position = anchors[id]
	add_child(module)
	module.setup(player, session)
	return module
