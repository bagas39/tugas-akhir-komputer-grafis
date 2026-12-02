extends SceneTree
## Peta Pelayaran with three islands: layout never overlaps or leaves the chart, locked messages name the predecessor,
## TAMAT only when all three are cleared. Run: godot --headless --path . --script res://scripts/tests/lighthouse_chart_regression.gd

const CHART := preload("res://scripts/ui/voyage_map.gd")
const UI := preload("res://scripts/ui/ui_theme.gd")
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL: ", what)


func _text(chart: Node) -> String:
	var all := ""
	for type in ["Label", "Button"]:
		for c: Control in chart.find_children("*", type, true, false):
			all += String(c.get(&"text")) + "\n"
	return all


func _run() -> void:
	for sz in [Vector2i(1280, 720), Vector2i(1024, 576), Vector2i(960, 540), Vector2i(800, 600)]:
		var chart := CHART.new()
		chart.configure(PackedStringArray(["cleared", "ready", "locked"]), 3)
		var holder := Control.new()
		holder.size = Vector2(sz)
		root.add_child(holder)
		holder.add_child(chart)
		await process_frame
		await process_frame
		var r: float = chart._radius
		var panel_top: float = chart.find_child("DetailPanel", true, false).position.y
		for i in 3:
			var c: Vector2 = chart._centers[i]
			var tag := "%s island %d" % [sz, i + 1]
			_check(c.x - r * 1.3 >= 0.0 and c.x + r * 1.3 <= sz.x, tag + " inside horizontally")
			_check(c.y - r * 1.3 >= 92.0 - 0.5, tag + " clears the title bar")
			for j in range(i + 1, 3):
				_check(c.distance_to(chart._centers[j]) >= r * 2.6, "%s no overlap with %d" % [tag, j + 1])
		_check(chart._centers[0].y + r * 1.05 + chart._label_height(UI.SIZE_SMALL + (2 if chart.size.x > 900.0 else 0)) <= panel_top, str(sz) + " labels clear of detail panel")
		_check(chart._routes.size() == 2, "two route legs")
		holder.queue_free()
		await process_frame

	var chart := CHART.new()
	chart.configure(PackedStringArray(["cleared", "locked", "locked"]), 3)
	root.add_child(chart)
	await process_frame
	_check("Pulau 2 untuk membuka" in _text(chart), "locked Pulau 3 names the Pulau 2 predecessor")
	chart.configure(PackedStringArray(["cleared", "cleared", "locked"]), 2)
	_check("Pulau 2 untuk membuka" not in _text(chart) and "PETA PELAYARAN" in _text(chart), "two cleared is not the ending")
	chart.configure(PackedStringArray(["cleared", "cleared", "ready"]), 3, 3)
	_check("Berlayar" in _text(chart) and "TAMAT" not in _text(chart), "Pulau 3 ready")
	chart.configure(PackedStringArray(["cleared", "cleared", "continue"]), 3)
	_check("Lanjutkan" in _text(chart), "Pulau 3 continue")
	var requested := []
	chart.island_requested.connect(func(i: int) -> void: requested.append(i))
	chart.find_child("ActionButton", true, false).pressed.emit()
	_check(requested == [3], "action requests island 3")
	chart.configure(PackedStringArray(["cleared", "cleared", "cleared"]), 3)
	_check("TAMAT" in _text(chart) and "Main Ulang" in _text(chart), "all three cleared shows the ending")
	chart.configure(PackedStringArray(["cleared", "cleared"]), 2)
	_check("TAMAT" not in _text(chart), "a short status list pads Pulau 3 as locked")
	print("lighthouse_chart_regression: ", "PASS" if _failures == 0 else "%d FAIL" % _failures)
	quit(0 if _failures == 0 else 1)


