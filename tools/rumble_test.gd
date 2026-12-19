# Buzzes every connected controller for one second so you can check rumble works.
# Run: godot --path . -s res://tools/rumble_test.gd
extends SceneTree
func _initialize():
	for i in 20: await process_frame
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		print("No controller found.")
	for d in pads:
		print("Rumbling: ", Input.get_joy_name(d), "  guid ", Input.get_joy_guid(d), "  known layout ", Input.is_joy_known(d))
		Input.start_joy_vibration(d, 1.0, 1.0, 1.0)
	for i in 90: await process_frame
	quit()
