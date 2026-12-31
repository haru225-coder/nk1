extends SceneTree

var _run_done := false


func _init() -> void:
	call_deferred("_run_guarded")


func _run_guarded() -> void:
	await _run()
	if not _run_done:
		quit(1)


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var fl := root.get_node("Fleet")
	fl.set("ships", [{"type": "fu_ship_medium", "name": "福船", "crew": 40,
		"sail_level": 1, "armor_level": 1, "cargo": {}, "durability": 240, "max_durability": 240}])
	fl.set("water", 400)
	fl.set("food", 400)
	fl.set("morale", 72)
	seed(1260)
	var want := randi()
	seed(1260)
	var os_world: Node3D = (load("res://scenes/OpenSea3D.tscn") as PackedScene).instantiate()
	root.add_child(os_world)
	for _i in range(6):
		await process_frame
	print("rng after init: ", randi(), " want ", want)
	seed(1260)
	want = randi()
	seed(1260)
	var ship: Node3D = os_world.get("ship")
	ship.set("manual_control", false)
	var np: Dictionary = os_world.call("_nearest_port_info")
	print("nearest_port=", np, " ship_pos=", ship.global_position)
	os_world.call("set_day_hour", 6.0)
	print("rng after day_hour: ", randi(), " want ", want)
	seed(1260)
	want = randi()
	seed(1260)
	var days: int = os_world.call("step_day_advance", 25.0)
	print("days=", days, " rng after step_day=", randi(), " want ", want)
	var diag: Dictionary = os_world.call("get_diagnostics")
	print("event_active=", diag.get("event_active"), " kind=", diag.get("event_kind"), " weather=", diag.get("weather_host_mode"))
	print("nearest after=", os_world.call("_nearest_port_info"), " ship_pos=", ship.global_position)
	root.remove_child(os_world)
	os_world.free()
	_run_done = true
	quit(0)
