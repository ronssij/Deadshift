extends SceneTree
# Click-to-walk in the real game: godot --headless --path . -s res://tests/smoke_clicks.gd
# Uses save slot 3 and removes its files afterwards.

var m
var fails := 0


func check(ok: bool, name: String, info = "") -> void:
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

	# a click that picks something in a menu stays down a moment after the menu closes: it must not send Rook walking
	for menu in ["resume", "difficulty", "bag", "slot"]:
		m.hero.goto_path.clear()
		m.hero.wpos = m.CORE + Vector2(-20, 12)
		if menu == "bag":  # scrap opens build mode: the same click must not place anything
			m.scrap = 30
			m.inv_open = true
		elif menu == "slot":
			m.home = true
			m.home_new = 3
		else:
			m.paused = true
			m.pause_sel = 0
		m.hud.ctl.queue_redraw()
		for i in 4:
			await process_frame
		var at := Vector2.INF
		if menu == "bag":
			for c in m.inv_cards:
				if c.id == "scrap":
					at = c.rect.get_center()
		else:
			for r2 in (m.home_rows if menu == "slot" else m.pause_rows):
				if r2[1] == {"resume": "resume", "difficulty": "diff", "slot": "diff_normal"}[menu]:
					at = r2[0].position + Vector2(30, 10)
		check(at != Vector2.INF, "%s_has_a_row" % menu)
		var ev := InputEventMouseMotion.new()
		ev.position = root.get_final_transform() * at
		ev.global_position = ev.position
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		Input.action_press("goto")
		var walked := false
		for i in 25:
			await process_frame
			m._process(0.05)
			walked = walked or not m.hero.goto_path.is_empty() or m.goto_mark != Vector2.INF or m.build_order != null
		check(not (m.home or m.paused or m.inv_open), "%s_closes" % menu, [m.home, m.paused, m.inv_open])
		check(not walked, "%s_click_doesnt_walk" % menu)
		Input.action_release("goto")
		await process_frame
		m.place_mode = false
		m.build_order = null
	m.hero.goto_path.clear()
	await click(m.hud.ctl.size / 2.0 + Vector2(-60, 30))
	check(not m.hero.goto_path.is_empty(), "the_next_click_walks")
	m.hero.goto_path.clear()

	# pressed against a wall: he still finds the way round
	var end := walk(Vector2(1009.27, 546.47), Vector2(940.45, 411.42))
	check(end.distance_to(Vector2(940.45, 411.42)) < 8.0, "walks_round_from_a_wall", str(end))

	# open ground: a click in any direction is a straight walk, not a diagonal leg and then a straight one
	seed(5)
	for dir in {"up_right": Vector2(1, -1), "down_right": Vector2(1, 1), "down_left": Vector2(-1, 1), "up_left": Vector2(-1, -1), "off_the_road": Vector2(2, -1.25), "up": Vector2(0, -1)}.values():
		var tried := 0
		var off := 0.0
		for t in 4000:
			var a := Vector2(randf_range(300, 2000), randf_range(300, 1500))
			var to: Vector2 = a + m.to_world(dir.normalized() * 180.0)
			var open := true
			for i in 61:
				var q := a.lerp(to, i / 60.0)
				if m.push_out(q, 16.0) != q:
					open = false
					break
			if not open:
				continue
			m.hero.wpos = a
			m.hero.walk_to(to)
			for q in m.hero.goto_path:
				off = maxf(off, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, to)))
			tried += 1
			if tried == 20:
				break
		check(tried == 20 and off < 1.0, "straight_%s" % dir, "%d tried, %.1f off the line" % [tried, off])

	# two arrow keys at once follow the roads (which run along the world's axes), walking, crouched, crawling and riding
	var spot := Vector2(1009.27, 546.47)
	for t in 20000:
		var q := Vector2(randf_range(400, 1900), randf_range(400, 1400))
		if m.push_out(q, 60.0) == q:
			spot = q
			break
	for how in ["walk", "crouch", "crawl", "ride"]:
		for ks in [[KEY_UP, KEY_RIGHT, Vector2.UP], [KEY_DOWN, KEY_LEFT, Vector2.DOWN], [KEY_DOWN, KEY_RIGHT, Vector2.RIGHT], [KEY_UP, KEY_LEFT, Vector2.LEFT], [KEY_W, KEY_D, Vector2.UP]]:
			m.hero.goto_path.clear()
			m.hero.wpos = spot
			m.hero.stance = ["walk", "crouch", "crawl"].find(how) if how != "ride" else 0
			m.hero.riding = m.bikes[0] if how == "ride" else null
			for down in [true, false]:
				for k in [ks[0], ks[1]]:
					var e := InputEventKey.new()
					e.physical_keycode = k
					e.pressed = down
					Input.parse_input_event(e)
				Input.flush_buffered_events()
				if down:
					for i in 10:
						m.hero.tick(0.05)
			var went: Vector2 = m.hero.wpos - spot
			check(went.length() > 4.0 and went.normalized().distance_to(ks[2]) < 0.01, "%s_%s_%s_follows_the_road" % [how, OS.get_keycode_string(ks[0]), OS.get_keycode_string(ks[1])], str(went))
	m.hero.riding = null
	m.hero.stance = 0

	# across town he still gets there, round whatever is in the way
	var lost := 0
	for i in 25:
		var a: Vector2 = m.random_open_point(Vector2(1100, 900), 700.0)
		var to: Vector2 = m.random_open_point(a, 300.0)
		if m.astar.is_point_solid(m.cell_of(a)) or m.astar.is_point_solid(m.cell_of(to)) or m.find_path(a, to).is_empty() or m.find_path(a, to)[-1].distance_to(to) > 8.0:
			continue
		if walk(a, to).distance_to(to) > 8.0:
			lost += 1
	check(lost == 0, "arrives_across_town", "%d walks got stuck" % lost)

	# a barricade across the straight line is walked round, not into
	var mid := Vector2.INF
	for t in 4000:
		var q := Vector2(randf_range(300, 2000), randf_range(300, 1500))
		if m.push_out(q, 70.0) == q:
			mid = q
			break
	check(mid != Vector2.INF, "found_open_ground")
	m._add_barricade(mid, false, 150.0)
	var past := walk(mid + Vector2(3, -40), mid + Vector2(-5, 40))
	check(past.distance_to(mid + Vector2(-5, 40)) < 8.0, "walks_round_a_barricade", str(past - mid))
	m.damage_barricade(m.barricades[-1], 9999.0)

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
