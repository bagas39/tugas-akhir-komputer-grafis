extends RefCounted
## Shared look and small builders for the Reruntuhan Pasang trials (Rumah Pompa, Katup Pasang, Akuaduk):
## KayKit stone, teal water glow, warm brass valves, readable stone signs.
## Use via `const Style := preload("res://scripts/objectives/tidal_style.gd")`.

const Kit := preload("res://scripts/objectives/objective_kit.gd")
const ARTIFACT_SCENE := preload("res://scenes/world/artifact_pickup.tscn")

const REGION := "Reruntuhan Pasang"
const TEAL := Color(0.16, 0.86, 0.80)
const TEAL_DEEP := Color(0.07, 0.42, 0.48)
const WARM := Color(1.0, 0.58, 0.22)
const GOLD := Color(1.0, 0.82, 0.30)
const CORAL := Color(1.0, 0.40, 0.35)
const BRASS := Color(0.78, 0.52, 0.22)
const STONE := Color(0.50, 0.53, 0.54)
const STONE_DARK := Color(0.30, 0.34, 0.36)
const TEXT := Color(0.90, 0.96, 0.92)


static func stone(dark := false) -> StandardMaterial3D:
	return Kit.material(STONE_DARK if dark else STONE)


## Visual-only cylinder joining `a` and `b` (pipes, conduits, aqueduct channel).
static func pipe(parent: Node, node_name: String, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 14
	var inst := MeshInstance3D.new()
	inst.name = node_name
	inst.mesh = mesh
	inst.material_override = mat
	var y := (b - a).normalized()
	var ref := Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
	var x := y.cross(ref).normalized()
	var z := x.cross(y)
	inst.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	parent.add_child(inst)
	return inst


## Stone slab with a glowing rim and a Label3D on its +z face (rotate with `yaw_deg`). `base` > 0 lifts it on two posts.
## Keep text lines <= ~26 characters per 2.8 m of width.
static func sign_board(parent: Node, node_name: String, pos: Vector3, yaw_deg: float, size: Vector2, text: String, font_px := 36, color := TEXT, base := 0.0) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	holder.position = pos
	holder.rotation_degrees.y = yaw_deg
	parent.add_child(holder)
	var mid := base + size.y * 0.5
	Kit.box_body(holder, "Slab", Vector3(0, mid, 0), Vector3(size.x, size.y, 0.22), stone())
	Kit.box_mesh(holder, "Rim", Vector3(0, base + size.y + 0.02, 0), Vector3(size.x, 0.06, 0.26), Kit.material(TEAL, 2.0))
	if base > 0.0:
		for sx in [-1.0, 1.0]:
			Kit.box_body(holder, "Post", Vector3(sx * (size.x * 0.5 - 0.22), base * 0.5, 0), Vector3(0.26, base, 0.26), stone(true))
	var lab := Kit.label(holder, text, Vector3(0, mid, 0.125), font_px, 0.0055, color)
	lab.name = "Text"
	return holder


## Registers a compass marker with explicit artifact id metadata.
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


## Corner pillar with matching cylinder collision.
static func corner_pillar(parent: Node, pos: Vector3) -> void:
	Kit.dungeon(parent, "pillar", pos)
	Kit.cylinder_body(parent, "PillarCollision", pos + Vector3(0, 2.0, 0), 0.6, 4.0)


## Emissive and translucent pieces skip shadow cascades; floor tiles are handled by the tile builder.
static func trim_shadows(root: Node) -> void:
	var off := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var inst := node as MeshInstance3D
		var mat := inst.material_override as BaseMaterial3D
		if mat != null and (mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED):
			inst.cast_shadow = off
