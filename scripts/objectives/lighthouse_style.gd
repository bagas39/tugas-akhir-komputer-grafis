extends RefCounted
## Shared look and small builders for the Tanjung Mercusuar trials (Kebun Cermin, Ruang Pemberat, Punggung Tebing):
## cool sea-stone, warm brass and an amber lighthouse beam; every state also has a text or shape cue (never colour alone).
## Use via `const Style := preload("res://scripts/objectives/lighthouse_style.gd")`.

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const ARTIFACT_SCENE := preload("res://scenes/world/artifact_pickup.tscn")

const REGION := "Tanjung Mercusuar"
const AMBER := Color(1.0, 0.76, 0.28)
const AMBER_DEEP := Color(0.62, 0.38, 0.10)
const SEA := Color(0.30, 0.68, 0.92)
const SEA_DEEP := Color(0.10, 0.28, 0.46)
const OK := Color(0.62, 1.0, 0.72)
const WARN := Color(1.0, 0.45, 0.38)
const BRASS := Color(0.78, 0.52, 0.22)
const STONE := Color(0.62, 0.63, 0.62)
const STONE_DARK := Color(0.34, 0.36, 0.38)
const TEXT := Color(0.96, 0.95, 0.88)

## Half-width of the flat puzzle pad: every collider of a module stays inside +/-PAD (flat terrain is guaranteed there).
const PAD := 5.2


static func stone(dark := false) -> StandardMaterial3D:
	return Kit.material(STONE_DARK if dark else STONE)


## Stone slab with a glowing rim and a Label3D on its +z face (rotate with `yaw_deg`). `base` > 0 lifts it on two posts.
static func sign_board(parent: Node, node_name: String, pos: Vector3, yaw_deg: float, size: Vector2, text: String, font_px := 36, color := TEXT, base := 0.0) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	parent.add_child(holder)
	var mid := base + size.y * 0.5
	Kit.box_body(holder, "Slab", Vector3(0, mid, 0), Vector3(size.x, size.y, 0.22), stone())
	Kit.box_mesh(holder, "Rim", Vector3(0, base + size.y + 0.02, 0), Vector3(size.x, 0.06, 0.26), Kit.material(AMBER, 2.0))
	if base > 0.0:
		for sx in [-1.0, 1.0]:
			Kit.box_body(holder, "Post", Vector3(sx * (size.x * 0.5 - 0.22), base * 0.5, 0), Vector3(0.26, base, 0.26), stone(true))
	var lab := Kit.label(holder, text, Vector3(0, mid, 0.125), font_px, 0.0055, color)
	lab.name = "Text"
	return holder


static func compass(parent: Node3D, marker_name: String, pos: Vector3, label_text: String, hint: String, artifact_id: StringName) -> Node3D:
	var marker := Kit.compass_marker(parent, marker_name, pos, label_text, REGION, hint)
	marker.set_meta(&"artifact_id", artifact_id)
	return marker


static func artifact(parent: Node3D, pickup_id: StringName, display_name: String, pos: Vector3) -> Node3D:
	var item := ARTIFACT_SCENE.instantiate() as Node3D
	item.set(&"pickup_id", pickup_id)
	item.set(&"display_name", display_name)
	item.name = "ArtifactPickup"
	item.position = pos
	parent.add_child(item)
	return item


## Billboard label that stays legible from the third-person camera: height ~ font_px * pixel, outlined.
static func tag(parent: Node, text: String, pos: Vector3, font_px := 40, color := TEXT) -> Label3D:
	return Kit.label(parent, text, pos, font_px, 0.006, color, true)


static func corner_pillar(parent: Node, pos: Vector3) -> void:
	Kit.dungeon(parent, "pillar", pos)
	Kit.cylinder_body(parent, "PillarCollision", pos + Vector3(0, 2.0, 0), 0.6, 4.0)


## Emissive and translucent pieces skip shadow cascades.
static func trim_shadows(root: Node) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		var mat := inst.material_override as BaseMaterial3D
		if mat != null and (mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			inst.cast_shadow = off
