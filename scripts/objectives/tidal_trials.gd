extends Node3D
## Reruntuhan Pasang trials for the second island: Rumah Pompa (symbol), Katup Pasang (energy), Akuaduk (summit).
## Add this node to the island root at the world origin, then call `build(player, session, anchors)`.
## `anchors` supplies the three module centres from the active layout. Collisions stay within +/-10.5 m of each centre.
##
## Interface: build(), get_module(id) (&"symbol" | &"energy" | &"summit"), get_pump_house(), get_valve_array(),
## get_aqueduct(), get_artifacts() ({artifact id: pickup node}), is_built().
## Module getters are documented in tidal_pump_house.gd, tidal_valve_array.gd and tidal_aqueduct.gd.
## Session flags: symbol_pillars, energy_path, summit_shortcut. Artifact ids: forest_artifact, energy_artifact, summit_artifact.

const PumpHouse := preload("res://scripts/objectives/tidal_pump_house.gd")
const ValveArray := preload("res://scripts/objectives/tidal_valve_array.gd")
const Aqueduct := preload("res://scripts/objectives/tidal_aqueduct.gd")

var _modules: Dictionary = {}
var _built := false


func build(player: Node3D, session: Node, anchors: Dictionary) -> void:
	if _built:
		return
	_built = true
	_modules[&"symbol"] = _add_module(PumpHouse, "RumahPompa", &"symbol", anchors, player, session)
	_modules[&"energy"] = _add_module(ValveArray, "KatupPasang", &"energy", anchors, player, session)
	_modules[&"summit"] = _add_module(Aqueduct, "Akuaduk", &"summit", anchors, player, session)


func is_built() -> bool:
	return _built


func get_module(id: StringName) -> Node3D:
	return _modules.get(id) as Node3D


func get_pump_house() -> Node3D:
	return get_module(&"symbol")


func get_valve_array() -> Node3D:
	return get_module(&"energy")


func get_aqueduct() -> Node3D:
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
