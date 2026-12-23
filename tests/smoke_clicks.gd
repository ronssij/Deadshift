extends SceneTree
# Click-to-walk in the real game: godot --headless --path . -s res://tests/smoke_clicks.gd
# Uses save slot 3 and removes its files afterwards.

var m
var fails := 0


func check(ok: bool, name: String, info := "") -> void:
	print("PASS " + name if ok else "FAIL %s %s" % [name, info])
	if not ok:
		fails += 1


func click(p: Vector2) -> void:  # p in HUD coordinates
	var e := InputEventMouseMotion.new()
	e.position = root.get_final_transform() * p
	e.global_position = e.position
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	Input.action_press("goto")
	for i in 2:
		await process_frame
	Input.action_release("goto")
	await process_frame


# where an ordered walk ends up, stepping it the way hero.gd does
func walk(from: Vector2, to: Vector2) -> Vector2:
	var h = m.hero
	h.wpos = from
	h.walk_to(to)
	for t in 1500:
		while not h.goto_path.is_empty() and h.wpos.distance_to(h.goto_path[0]) < 3.0:
			h.goto_path.remove_at(0)
		if h.goto_path.is_empty():
			break
		h.move((h.goto_path[0] - h.wpos).normalized())
	h.goto_path.clear()
	return h.wpos


func _init() -> void:
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	m = load("res://scripts/main.gd").new()
	root.add_child(m)
	for i in 10:
		await process_frame
	for z in m.zombies.duplicate():
		m.remove_zombie(z)

	# the minimap: Rook heads for the place under the cursor, not the ground hidden behind the panel
	m.minimap_on = true
	var vp: Vector2 = m.hud.ctl.size
	var box := Rect2(vp.x - 172, 76, 164, 8 + floorf(164.0 * m.map_info.h / m.map_info.w))
	var r := box.grow(-4)
	for off in [Vector2(-60, 0), Vector2(50, 20), Vector2(0, -30)]:
		m.hero.goto_path.clear()
		var at: Vector2 = m._mini(m.hero.wpos, r) + off
		await click(at)
		var got: Vector2 = m._mini(m.goto_mark, r) if m.goto_mark != Vector2.INF else Vector2.INF
		check(got.distance_to(at) < 4.0, "minimap_click_%s" % off, "clicked %s, Rook sent to %s" % [at, got])
	m.hero.goto_path.clear()

	# every burning building and car is still where BURNING says, and none of the buildings holds supplies
	check(m.burning.size() == m.BURNING.size(), "all_fires_lit", str(m.burning.size()))
	for q in JSON.parse_string(FileAccess.get_file_as_string("res://assets/props/props.json")):
		if Vector2(q.x, q.y) in m.BURNING and q.loot != null:
			check(false, "burning_has_supplies", str(q.i))

	# pause menu, Difficulty: the arrows change it, OK or a click on the rest of the row goes back to the game
	m.quests.diff = "normal"
	m.paused = true
	m.pause_sel = 2
	for i in 3:
		await process_frame
	var row: Rect2 = m.pause_rows[2][0]
	await click(Vector2(row.end.x - 14, row.position.y + 10))
	check(m.paused and m.quests.diff == "hard", "right_arrow_harder", m.quests.diff)
	await click(Vector2(row.end.x - 10 - m._tw("<  HARD  >", 6) + 3, row.position.y + 10))
	check(m.paused and m.quests.diff == "normal", "left_arrow_easier", m.quests.diff)
	await click(row.position + Vector2(30, 10))
	check(not m.paused and m.quests.diff == "normal", "row_click_resumes", m.quests.diff)
	m.paused = true
	m.pause_sel = 2
	await process_frame
	Input.action_press("nav_ok")
	for i in 2:
		await process_frame
	Input.action_release("nav_ok")
	check(not m.paused and m.quests.diff == "normal", "ok_resumes", m.quests.diff)
	m.paused = false
	m.hero.goto_path.clear()

	# pressed against a wall: he still finds the way round
	var end := walk(Vector2(1009.27, 546.47), Vector2(940.45, 411.42))
	check(end.distance_to(Vector2(940.45, 411.42)) < 8.0, "walks_round_from_a_wall", str(end))

	# indoors: the dark outside the walls doesn't send him out the front door, the doorstep does
	for l in m.loot:
		if l.get("door", false):
			m.enter(l)
			break
	var b: Rect2 = m.interior.bounds
	for p in [Vector2(b.get_center().x, b.position.y - 40), Vector2(b.position.x - 40, b.get_center().y), Vector2(b.position.x + 10, b.end.y + 40)]:
		var e := walk(m.interior.spawn, p)
		check(b.grow(1.0).has_point(e), "stays_inside_%s" % (p - b.get_center()), str(e - b.get_center()))
	var out := walk(m.interior.spawn, m.interior.exit_pos + Vector2(3, 12))
	check(out.y > b.end.y + 1.0, "front_door_still_leaves", str(out - b.get_center()))

	for f in ["save3.json", "quests3.json"]:
		if FileAccess.file_exists("user://" + f):
			DirAccess.remove_absolute("user://" + f)
	print("DONE fails=%d" % fails)
	quit(1 if fails else 0)
