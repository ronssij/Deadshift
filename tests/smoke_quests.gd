extends SceneTree
# Headless smoke test: quests wired into the real game (main.gd), on save slot 3.
# Clears slot 3's files first. Back up user saves before running (see the quests plan).
# Run: godot --headless --path . -s res://tests/smoke_quests.gd

const Q := preload("res://scripts/quests.gd")

var fails := 0
var m


func check(ok: bool, name: String, why := "") -> void:
	if ok:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, ": ", why)


func tick(pos: Vector2) -> void:
	m._quest_event("tick", {"pos": pos, "riding": false, "chased": false, "scrap": 0, "meds": 0})


func file_quests() -> Q:
	return Q.from_dict(JSON.parse_string(FileAccess.get_file_as_string(m._quest_path(3))))


func _init() -> void:
	for f in ["user://save3.json", "user://quests3.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	m = load("res://scripts/main.gd").new()
	root.add_child(m)
	await process_frame
	await process_frame

	check(not m.quests.cur.is_empty() and m.quests.order[0] == "first_light", "fresh_slot_deals", str(m.quests.order))

	# task 3 is drawn from the pool; pin it, since some draws finish by themselves on the first frame
	m.quests.cur.tasks[2] = {"type": "kill", "zombie": "walker", "n": 3, "text": "Kill 3 walkers"}
	m._quest_save()
	var civic := Vector2.ZERO
	for l in m.loot:
		if l.kind == "civic":
			civic = l.pos
	tick(civic)
	check(m.quests.cur.step == 1 and FileAccess.file_exists(m._quest_path(3)), "reach_advances_and_saves", "step=%d" % m.quests.cur.step)

	# a run save remembers the quest step; loading it puts the quest back there
	m.save_game()
	var saved: Dictionary = m.save_info.duplicate(true)
	check(saved.has("quest") and int(saved.quest.step) == 1, "save_has_quest_step", str(saved.get("quest")))
	m.quests.cur.step = 3
	m.save_info = saved
	m.load_game()
	check(m.quests.cur.step == 1, "load_restores_step", "step=%d" % m.quests.cur.step)

	# an old run save with no quest data leaves the quest as it is
	saved.erase("quest")
	m.quests.cur.step = 2
	m.save_info = saved
	m.load_game()
	check(m.quests.cur.step == 2, "old_save_keeps_step", "step=%d" % m.quests.cur.step)

	# a failed task, "Restart quest": back to task 1, the run carries on
	m.quests.cur.step = 3
	m.quest_fail = true
	var day0: int = m.day
	m._quest_fail_pick(1)
	check(m.quests.cur.step == 0 and not m.quest_fail and m.day == day0, "fail_restart_quest", "step=%d fail=%s" % [m.quests.cur.step, m.quest_fail])

	# a failed task, "Load last save": a game started from the save gets the save's step, not the quest file's
	m.quests.cur.step = 2
	m.save_game()
	m.quests.cur.step = 4
	m._quest_save()
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	Engine.set_meta("ds_load_save", true)
	var m2 = load("res://scripts/main.gd").new()
	root.add_child(m2)
	await process_frame
	await process_frame
	check(m2.quests.cur.step == 2, "load_last_save_restores_step", "step=%d" % m2.quests.cur.step)
	m2.queue_free()
	m.quests.cur.step = 2

	# review fixes ------------------------------------------------------
	# a save made while a task has failed would trap the player in that failure
	m.save_game()
	var before: String = FileAccess.get_file_as_string("user://save3.json")
	m.quest_fail = true
	m.day += 1
	m.save_game()
	check(FileAccess.get_file_as_string("user://save3.json") == before, "no_save_while_failed")
	m.day -= 1
	m.quest_fail = false

	# a run save from an earlier quest leaves a different current quest alone
	m.quests.cur.step = 2
	m.save_game()
	var older: Dictionary = m.save_info.duplicate(true)
	var real_id: String = m.quests.cur.id
	m.quests.cur.id = "running_on_empty"
	m.quests.cur.step = 0
	m.save_info = older
	m.load_game()
	check(m.quests.cur.step == 0, "other_quest_keeps_step", "step=%d" % m.quests.cur.step)
	m.quests.cur.id = real_id

	# search tasks point somewhere
	var keep: Dictionary = m.quests.cur.duplicate(true)
	m.quests.cur.tasks = [{"type": "search", "kinds": ["jail"], "kind": "jail", "n": 1, "text": "Search the jail"}]
	m.quests.cur.step = 0
	check(m._quest_target() != null, "search_has_target")

	# barricades rebuilt from a save are not new builds
	m.quests.cur.tasks = [{"type": "build", "n": 3, "text": "Build 3 barricades"}]
	m.quests.cur.prog = 0
	m._add_barricade(Vector2(400, 400), false, 100.0)
	check(m.quests.cur.prog == 0, "loaded_barricade_not_counted", "prog=%d" % m.quests.cur.prog)

	# finishing a quest says what it earned, even with the next quest announced
	m.quests.cur.tasks = [{"type": "build", "n": 1, "text": "Build a barricade"}]
	m.quests.cur.prog = 0
	m._quest_event("build", {})
	check(m.cheer.get("pts", 0) > 0 and m.cheer.name != "", "quest_done_celebrates", str(m.cheer))
	m.quests.cur = keep
	m.quests.done -= 1

	# death: the run save goes, the quest file stays, the quest restarts with the same tasks
	var tasks: Array = m.quests.to_dict().cur.tasks
	m.end_game("test")
	var fq := file_quests()
	check(not FileAccess.file_exists("user://save3.json") and fq.cur.step == 0 and fq.to_dict().cur.tasks == tasks, "death_restarts_quest", "step=%d" % fq.cur.step)

	for f in ["user://save3.json", "user://quests3.json"]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
