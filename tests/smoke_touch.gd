extends SceneTree
# Playing by touch in the real game: godot --headless --path . -s res://tests/smoke_touch.gd
# Sends real finger events. Uses save slot 3 and removes its files afterwards.

var m
var fails := 0


func check(ok: bool, name: String, info = "") -> void:
	print("PASS " + name if ok else "FAIL %s %s" % [name, info])
	if not ok:
		fails += 1


func frames(n := 2) -> void:
	for i in n:
		await process_frame


func down(p: Vector2, finger := 0) -> void:  # p in HUD coordinates
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = root.get_final_transform() * p
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func up(p: Vector2, finger := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = finger
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func drag(p: Vector2, finger := 0) -> void:
	var e := InputEventScreenDrag.new()
	e.index = finger
	e.position = root.get_final_transform() * p
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func at(id: String) -> Vector2:
	var s: Dictionary = m.touch.spots()
	if not s.has(id):
		check(false, "button_is_there_" + id, str(s.keys()))
		return Vector2(-50, -50)
	return s[id].get_center()


func tap(p: Vector2) -> void:
	down(p)
	await frames()
	up(p)
	await frames()


func key(k: Key) -> void:
	for on in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = on
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames()


func clear_zombies() -> void:
	for z in m.zombies.duplicate():
		m.remove_zombie(z)
	m.spawn_cd = 999.0


func zombie(off: Vector2):
	m.spawn_zombie(m.hero.wpos + off, "walker")
	var z = m.zombies[-1]
	z.hp = 9999.0
	return z


func _init() -> void:
	Engine.set_meta("ds_slot", 3)
	Engine.set_meta("ds_skip_home", true)
	m = load("res://scripts/main.gd").new()
	root.add_child(m)
	await frames(10)
	clear_zombies()
	m.show_help = false
	var h = m.hero
	h.wpos = m.CORE + Vector2(0, 60)
	var vp: Vector2 = m.hud.ctl.size

	# the buttons: hidden until somebody touches the screen, gone again with a key
	check(not m.touch.on, "off_at_first")
	var ground := vp * Vector2(0.55, 0.45)
	await tap(ground)
	check(m.touch.on, "first_touch_shows_them")
	check(h.goto_path.is_empty() and m.goto_mark == Vector2.INF, "tapping_the_ground_does_not_walk", str(m.goto_mark))
	await key(KEY_M)
	check(not m.touch.on and not m.pad_active, "a_key_hides_them")
	m.minimap_on = true
	await tap(ground)
	check(m.touch.on and m.hero_selected, "touch_brings_them_back")

	# nothing overlaps, everything is on screen and big enough for a finger, on a narrow and a wide phone
	for wide in [Vector2(640, 360), Vector2(800, 360)]:
		for building in [false, true]:
			m.place_mode = building
			var s: Dictionary = m.touch.spots(wide)
			for a in s:
				check(Rect2(Vector2.ZERO, wide).encloses(s[a]), "on_screen_%s_%d" % [a, wide.x], str(s[a]))
				check(minf(s[a].size.x, s[a].size.y) >= 36.0, "big_enough_%s_%d" % [a, wide.x], str(s[a].size))
				for b in s:
					if a < b:
						check(not s[a].intersects(s[b]), "apart_%s_%s_%d" % [a, b, wide.x], "%s %s" % [s[a], s[b]])
	m.place_mode = false

	# the stick: appears under the thumb, points where it's pushed, runs when pushed all the way
	var st := Vector2(100, vp.y - 100)
	h.wpos = m.CORE + Vector2(0, 60)
	var from: Vector2 = m.iso(h.wpos)
	down(st)
	await frames()
	check(m.iso(h.wpos).distance_to(from) < 0.5, "thumb_down_does_not_move_him")
	drag(st + Vector2(20, 0))
	await frames(20)
	var went: Vector2 = m.iso(h.wpos) - from
	check(went.x > 0.5 and absf(went.y) < went.x * 0.3, "stick_right_goes_right", str(went))
	check(not Input.is_action_pressed("run"), "half_push_walks")
	drag(st + Vector2(80, 0))
	await frames()
	check(Input.is_action_pressed("run"), "full_push_runs")
	# a second thumb works at the same time
	down(at("attack"), 1)
	await frames()
	check(Input.is_action_pressed("fire") and Input.is_action_pressed("right"), "two_thumbs")
	up(at("attack"), 1)
	await frames()
	check(not Input.is_action_pressed("fire") and Input.is_action_pressed("right"), "one_thumb_lifts")
	up(st + Vector2(80, 0))
	await frames()
	check(not Input.is_action_pressed("right") and not Input.is_action_pressed("run"), "stick_lets_go")

	# each button does what its key does
	h.stance = 0
	await tap(at("duck"))
	check(h.stance == 1, "duck_tap_crouches", str(h.stance))
	await tap(at("duck"))
	check(h.stance == 0, "duck_tap_stands", str(h.stance))
	down(at("duck"))
	await create_timer(0.6).timeout
	up(at("duck"))
	await frames()
	check(h.stance == 2, "duck_hold_crawls", str(h.stance))
	h.stance = 0
	h.ammo = 1
	h.reserve = 20
	h.action = ""
	await tap(at("reload"))
	check(h.action == "reload", "reload", h.action)
	h.action = ""
	h.weapon = "pistol"
	await tap(at("slot3"))
	check(h.weapon == "bat", "hotbar_picks_the_bat", h.weapon)
	h.action = ""
	await tap(at("slot1"))
	check(h.weapon == "pistol", "hotbar_picks_the_pistol", h.weapon)
	h.hp = 40.0
	m.meds = 1
	await tap(at("heal"))
	check(m.meds == 0 and h.hp > 40.0, "hotbar_heals", str(h.hp))
	m.light_ok = true
	var lit: bool = h.light_on
	await tap(at("light"))
	check(h.light_on != lit or not m.light_ok, "flashlight")
	await tap(at("map"))
	check(not m.minimap_on, "minimap_hides")
	await tap(at("map"))
	check(m.minimap_on, "minimap_comes_back")

	# Use: only there when something can be used
	h.wpos = m.CORE + Vector2(0, 60)
	h.weapon = "pistol"
	var spot = m.loot.filter(func(l): return not l.searched and not l.get("door", false))[0]
	h.wpos = spot.pos + Vector2(0, 300)
	for l in m.loot:
		if l.pos.distance_to(h.wpos) < 60.0:
			l.searched = true
	h.wpos = spot.pos
	spot.searched = false
	m.is_night = false
	await frames()
	check(m.touch.spots().has("use"), "use_at_a_supply_spot", str(m.touch.spots().keys()))
	if m.touch.spots().has("use"):
		down(at("use"))
		await frames(5)
		check(h.search_t > 0.0, "use_searches", str(h.search_t))
		up(at("use"))
		await frames()
	spot.searched = true
	m.panel = ""
	await frames()
	check(m.loot_near(h.wpos) != null or m._use_prompt() != null or not m.touch.spots().has("use"), "no_use_with_nothing_there")

	# picking another zombie: drag off Attack towards it and let go
	h.wpos = m.CORE + Vector2(0, 60)
	clear_zombies()
	h.weapon = "bat"
	var near = zombie(m.screen_dir_to_world(Vector2(-1, 0)) * 40.0)
	var far = zombie(m.screen_dir_to_world(Vector2(1, 0)) * 60.0)
	near.think = 99.0
	far.think = 99.0
	await frames()
	check(m.lock_target == near, "locks_the_nearest")
	var a := at("attack")
	down(a)
	await frames()
	drag(a + Vector2(60, 0))
	await frames()
	up(a + Vector2(60, 0))
	await frames()
	check(m.lock_target == far, "drag_picks_the_other")
	await frames(10)
	check(m.lock_target == far, "and_stays_on_it")
	m.remove_zombie(far)
	await frames()
	check(m.lock_target != null and m.lock_target != far, "gone_goes_back_to_the_nearest")
	clear_zombies()

	# building
	h.wpos = m.CORE + Vector2(0, 60)
	m.scrap = 60
	var n: int = m.barricades.size()
	await tap(at("build"))
	check(m.place_mode, "build_opens")
	check(not m.touch.spots().has("attack") and m.touch.spots().has("place"), "build_has_its_own_buttons")
	var turned: bool = m.place_vertical
	await tap(at("turn"))
	check(m.place_vertical != turned, "turn")
	m.cam_smooth = m.iso(h.wpos)  # he was moved by hand: let the camera catch up
	await frames(30)
	var spot2: Vector2 = m.get_viewport().get_canvas_transform() * m.iso(h.wpos + Vector2(20, 25))
	down(spot2 - Vector2(10, 0))
	await frames()
	drag(spot2)
	await frames()
	check(m.cursor_world().distance_to(m.to_world(m.get_viewport().get_canvas_transform().affine_inverse() * spot2)) < 3.0, "finger_moves_the_outline", str(m.cursor_world()))
	up(spot2)
	await frames()
	check(m.barricades.size() == n and m.build_order == null, "dragging_builds_nothing")
	await tap(at("place"))
	check(m.build_order != null or m.barricades.size() > n, "place_builds")
	await tap(at("done"))
	check(not m.place_mode, "done_closes")

	# opening a menu lets go of everything held
	down(st)
	drag(st + Vector2(80, 0))
	down(at("attack"), 1)
	await frames()
	m.paused = true
	await frames()
	check(not Input.is_action_pressed("right") and not Input.is_action_pressed("fire") and not Input.is_action_pressed("run"), "menu_lets_go")
	up(st + Vector2(80, 0))
	up(at("resume") if m.touch.spots().has("resume") else st, 1)
	m.paused = false
	await frames()
	down(st)
	drag(st + Vector2(80, 0))
	await frames()
	m.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await frames()
	check(not Input.is_action_pressed("right"), "leaving_the_game_lets_go")
	up(st)

	# menus take taps
	await tap(at("pause"))
	check(m.paused, "pause")
	await frames()
	var res := Vector2.ZERO
	for r in m.pause_rows:
		if r[1] == "resume":
			res = r[0].get_center()
	await tap(res)
	check(not m.paused, "tap_resume")

	# the bag: a tap looks at a thing, the buttons use or drop it
	m.meds = 2
	h.hp = 50.0
	await tap(at("bag"))
	check(m.inv_open, "bag_opens")
	await frames()
	var card := -1
	for i in m.inv_cards.size():
		if m.inv_cards[i].id == "meds":
			card = i
	await tap(m.inv_cards[card].rect.get_center())
	check(m.inv_sel == card and m.meds == 2, "tap_only_picks_it", "%d %d" % [m.inv_sel, m.meds])
	await tap(at("item_use"))
	check(m.meds == 1, "use_uses_it", str(m.meds))
	await tap(at("item_drop"))
	check(m.meds == 0, "drop_drops_it", str(m.meds))
	await tap(at("close"))
	check(not m.inv_open, "bag_closes")

	# every small menu can be left with a tap on one of its own rows
	for kind in ["loot", "bench"]:
		h.wpos = spot.pos
		spot.searched = false
		m.loot_open = spot
		m.panel = kind
		await frames(3)
		check(m.panel == kind, "open_" + kind, m.panel)
		await tap(m.panel_rows[-1][0].get_center())
		check(m.panel == "", "tap_leaves_" + kind, m.panel)
	spot.searched = true

	# settings: a Touch page beside the other two, and a way out
	m.show_help = true
	m.set_tab = 1
	await frames()
	check(m._ctl_tab() == 2, "controls_page_follows_touch", str(m._ctl_tab()))
	await tap(at("close"))
	check(not m.show_help, "settings_close")

	# the phone's Back button works like Esc and leaves the buttons up
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(3)
	check(m.paused and m.touch.on, "back_pauses")
	m.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(3)
	check(not m.paused, "back_resumes")

	# switching to another app pauses and saves
	DirAccess.remove_absolute(m._slot_path(3))
	m.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(m.paused and FileAccess.file_exists(m._slot_path(3)), "leaving_the_app_saves")
	m.paused = false

	# two fingers on the ground zoom
	var z0: float = m.cam.zoom.x
	var mid := vp * Vector2(0.6, 0.5)
	down(mid - Vector2(20, 0))
	down(mid + Vector2(20, 0), 1)
	drag(mid + Vector2(60, 0), 1)
	await frames()
	check(m.cam.zoom.x > z0 * 1.2, "pinch_zooms", str(m.cam.zoom.x))
	up(mid)
	up(mid, 1)

	# holding the clock jumps to nightfall in the last 5 minutes
	m.phase_t = m.DAY_LEN - 100.0
	down(at("clock"))
	await frames(3)
	check(m.skip_t > 0.0, "clock_hold_counts", str(m.skip_t))
	up(at("clock"))
	await frames()
	check(m.skip_t == 0.0, "clock_let_go_stops")

	# trying it on a computer: the mouse is the finger and doesn't walk Rook as well
	m.touch.as_mouse = true
	Input.emulate_touch_from_mouse = true
	h.goto_path.clear()
	m.goto_mark = Vector2.INF
	for p in [ground, at("attack")]:
		for pressed in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = pressed
			e.position = root.get_final_transform() * p
			e.global_position = e.position
			Input.parse_input_event(e)
			Input.flush_buffered_events()
			await frames()
			if p != ground:
				check(Input.is_action_pressed("fire") == pressed, "mouse_finger_attack_%s" % pressed)
	check(m.touch.on and h.goto_path.is_empty() and m.goto_mark == Vector2.INF, "mouse_finger_does_not_walk", str(m.goto_mark))
	Input.emulate_touch_from_mouse = false

	DirAccess.remove_absolute(m._slot_path(3))
	DirAccess.remove_absolute(m._quest_path(3))
	print("DONE fails=%d" % fails)
	quit()
