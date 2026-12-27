extends SceneTree
# Rescues in the real game, one after another:
# godot --headless --path . -s res://tests/smoke_rescue.gd
# Uses save slot 3 and removes its files; puts the profile back as it was.

const PROFILE := "user://profile.cfg"

var m
var fails := 0


func check(ok: bool, name: String, info = "") -> void:
	print("PASS " + name if ok else "FAIL %s %s" % [name, info])
	if not ok:
		fails += 1


func game() -> void:
	if m != null:
		m.queue_free()
		await process_frame
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	m = load("res://scripts/main.gd").new()
	root.add_child(m)
	for i in 5:
		await process_frame
	for z in m.zombies.duplicate():
		m.remove_zombie(z)
	m.set_process(false)  # stepped by hand from here


func press(a: String) -> void:
	Input.action_press(a)
	m._process(0.016)  # in the same frame: "just pressed" lasts only that long
	Input.action_release(a)
	await process_frame


# a quest that sends Rook in there for somebody
func send(door: Dictionary) -> void:
	m.quests.cur = {"id": "medicine_run", "name": "Test", "level": "medium", "step": 0, "prog": 0, "spoiled": false, "seen": [], "tasks": [
		{"type": "enter", "n": 1, "kind": door.kind, "kinds": [door.kind], "pos": door.pos, "text": "Get in"},
		{"type": "rescue", "n": 1, "text": "Find them"}, {"type": "escort", "n": 1, "text": "Bring them"}, {"type": "survive", "n": 1, "text": "Survive"}]}


func rescue(door: Dictionary, name: String) -> void:
	send(door)
	m.hero.wpos = door.pos
	m.enter(door)
	check(m.quests.task().type == "rescue" and m.survivor != null and m.survivor.state == "hiding", name + "_waits_inside", m.survivor)
	if m.survivor == null or m.survivor.state != "hiding":
		m.leave()
		return
	m.leave()
	m.enter(door)
	check(m.survivor.state == "hiding" and m.survivor.wpos == m.interior.survivor_spot, name + "_still_there_on_a_second_visit")
	check(m.try_use(m.survivor.wpos) and m.quests.task().type == "escort", name + "_found")
	m.leave()
	m.hero.wpos = m.CORE_APPROACH
	m.survivor.wpos = m.CORE_APPROACH
	for i in 5:
		m._process(0.05)
		await process_frame
	check(m.quests.task().type == "survive" and m.survivor == null and m.folk.people[-1].state == "home", name + "_brought_home", [m.quests.task().type, m.survivor])


func _init() -> void:
	var had := FileAccess.file_exists(PROFILE)
	var was := FileAccess.get_file_as_bytes(PROFILE)
	await game()
	var doors: Array = m.loot.filter(func(l): return l.get("door", false))
	await rescue(doors[0], "first")
	await rescue(doors[1], "second")
	var people: int = m.world_node.get_children().filter(func(c): return c.get_script() == m.SurvivorScript and not c.is_queued_for_deletion()).size()
	check(people == 2 and not m.folk.people[0].guest and m.folk.people[1].guest, "one_bed_one_guest", people)

	for f in ["user://save3.json", "user://quests3.json"]:
		DirAccess.remove_absolute(f)
	if had:
		var f := FileAccess.open(PROFILE, FileAccess.WRITE)
		f.store_buffer(was)
		f.close()
	else:
		DirAccess.remove_absolute(PROFILE)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
