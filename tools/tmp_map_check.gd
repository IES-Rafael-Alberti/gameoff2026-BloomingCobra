extends SceneTree


func _init() -> void:
	for path in ["res://assets/scenes/rooms/1.tscn", "res://assets/scenes/rooms/4.tscn"]:
		var packed := load(path) as PackedScene
		var state := packed.get_state()
		var room_id := ""
		var cell := Vector2i.ZERO
		var shape := 0
		for i in state.get_node_property_count(0):
			var prop := String(state.get_node_property_name(0, i))
			var value: Variant = state.get_node_property_value(0, i)
			if prop == "room_id":
				room_id = String(value)
			elif prop == "map_cell":
				cell = value
			elif prop == "map_shape":
				shape = int(value)
		print("%s -> room_id=%s cell=%s shape=%d" % [path, room_id, cell, shape])
	quit()
