extends RefCounted
# Touch controls: a stick, the buttons and the drags. They press the same actions the keys and the controller do,
# and count as a controller for aiming (Rook turns to the nearest zombie by himself), so no game rule lives here
# except which zombie a drag off Attack picks.
# Try them on a computer, with the mouse as the finger: DEADSHIFT_TOUCH=1 godot --path .

const ACTION := {"attack": "fire", "bat": "melee", "reload": "reload", "use": "interact", "duck": "stance_pad",
	"bag": "inventory", "build": "build", "light": "flashlight", "pause": "pause", "clock": "skip", "map": "minimap",
	"slot1": "slot1", "slot2": "slot2", "slot3": "slot3", "heal": "heal",
	"place": "fire", "turn": "rotate", "done": "back", "build1": "slot1", "build2": "slot2", "build3": "slot3",
	"close": "back", "item_use": "nav_ok", "item_drop": "reload"}
const LABEL := {"attack": "ATTACK", "bat": "BAT", "reload": "RELOAD", "duck": "DUCK", "bag": "BAG", "build": "BUILD", "light": "LIGHT", "pause": "PAUSE",
	"map": "MAP", "place": "PLACE", "turn": "TURN", "done": "DONE", "close": "CLOSE", "item_use": "USE", "item_drop": "DROP"}
const ROUND := ["attack", "bat", "reload", "use", "duck", "place", "turn", "done"]
const STICK_R := 38.0  # how far the thumb pushes for full speed; there and beyond, Rook runs
const DIRS := {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}

var m  # main.gd
var on := false  # a finger was the last thing used
var fingers := {}  # finger index -> {"kind": "stick" | "button" | "free" | "mouse", "from", "at", "id"}
var at := Vector2.ZERO  # the last finger to touch a menu
var was_menu := false
var as_mouse := false  # the mouse plays the finger, for trying this on a computer


func setup(main) -> void:
	m = main
	Input.emulate_mouse_from_touch = false  # only menus want a click, and _click sends those
	as_mouse = OS.has_environment("DEADSHIFT_TOUCH")
	Input.emulate_touch_from_mouse = as_mouse
	if as_mouse or OS.has_feature("mobile"):
		_show()


func _show() -> void:
	on = true
	m.pad_active = true
	m.hero_selected = true


func hide() -> void:
	if on:
		release_all()
		on = false


func menu() -> bool:
	return m.home or m.game_over or m.quest_fail or m.paused or m.show_help or m.inv_open or m.panel != ""


# every button on the screen right now and where it is
func spots(v := Vector2.ZERO) -> Dictionary:
	if v == Vector2.ZERO:
		v = m.hud.ctl.size
	if m.home or m.game_over or m.quest_fail:
		return {}
	if m.inv_open:  # the bag takes the right half
		return {"close": Rect2(12, v.y - 48, 80, 36), "item_use": Rect2(98, v.y - 48, 80, 36), "item_drop": Rect2(184, v.y - 48, 80, 36)}
	if m.show_help:
		return {"close": Rect2(v.x / 2.0 - 40, v.y - 40, 80, 36)}
	if m.paused or m.panel != "":  # these menus have their own way out
		return {"bag": Rect2(v.x / 2.0 - 40, v.y - 40, 80, 36)} if m.panel == "loot" and not m.paused else {}
	var s := {"bag": Rect2(v.x - 267, 9, 44, 36), "pause": Rect2(v.x - 219, 9, 44, 36), "build": Rect2(v.x - 267, 49, 44, 36), "light": Rect2(v.x - 219, 49, 44, 36),
		"clock": Rect2(v.x - 172, 8, 164, 64)}
	if m.interior == null:
		s["map"] = m._mini_box(v) if m.minimap_on else Rect2(v.x - 52, 76, 44, 36)
	if m.place_mode:
		s["place"] = _circle(v - Vector2(62, 62), 32)
		s["turn"] = _circle(v - Vector2(122, 36), 19)
		s["done"] = _circle(v - Vector2(118, 83), 19)
		for i in m.BUILDS.size():
			s["build%d" % (i + 1)] = m._build_rect(i, v)
		return s
	s["attack"] = _circle(v - Vector2(62, 62), 32)
	s["bat"] = _circle(v - Vector2(122, 36), 19)
	s["reload"] = _circle(v - Vector2(118, 83), 19)
	s["duck"] = _circle(Vector2(155, v.y - 34), 18)
	for i in 4:
		s[["slot1", "slot2", "slot3", "heal"][i]] = m._hot_rect(i, v)
	if use_label() != "":
		s["use"] = _circle(v - Vector2(78, 125), 22)
	return s


func _circle(c: Vector2, r: float) -> Rect2:
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


# what Use does right here; "" when there is nothing to use
func use_label() -> String:
	if m.hero.riding != null:
		return "GET OFF"
	var u = m._use_prompt()
	if u != null:
		if not u[1]:
			return ""
		var s: String = u[0].trim_prefix("Hold to ")
		return {"Get": "GET OUT", "Go": "ENTER", "Use": "BENCH"}.get(s.get_slice(" ", 0), s.get_slice(" ", 0).to_upper())
	return "SEARCH" if m.loot_near(m.hero.wpos) != null else ""


func input(e: InputEvent) -> void:
	if e is InputEventScreenTouch and e.pressed:
		if not on:
			_show()
		_down(e.index, e.position)
	elif e is InputEventScreenTouch:
		_up(e.index, e.position)
	elif e is InputEventScreenDrag and fingers.has(e.index):
		_move(e.index, e.position)


# true for events this file sent itself, and for the mouse while it plays the finger
func mine(e: InputEvent) -> bool:
	return e is InputEventScreenTouch or e is InputEventScreenDrag or e.has_meta("touch") or (as_mouse and e is InputEventMouse)


func _down(i: int, p: Vector2) -> void:
	var f := {"kind": "free", "from": p, "at": p, "id": ""}
	fingers[i] = f
	var s := spots()
	for id in s:
		if s[id].has_point(p):
			f.kind = "button"
			f.id = id
			Input.action_press(ACTION[id])
			return
	var v: Vector2 = m.hud.ctl.size
	if menu():
		f.kind = "mouse"
		_click(p, true)
	elif p.x < v.x * (0.3 if m.place_mode else 0.45) and p.y > 110.0:
		if not fingers.values().any(func(o): return o.kind == "stick"):
			f.kind = "stick"
	else:
		for o in fingers.values():  # the other thumb landed first and hasn't pushed: they are two fingers zooming
			if o.kind == "stick" and o.at.distance_to(o.from) < 8.0 and not m.place_mode:
				o.kind = "free"
		_point(f)


func _move(i: int, p: Vector2) -> void:
	var f: Dictionary = fingers[i]
	var free := fingers.values().filter(func(o): return o.kind == "free")
	var gap: float = free[0].at.distance_to(free[1].at) if free.size() == 2 else 0.0
	f.at = p
	match f.kind:
		"stick":
			var v: Vector2 = (p - f.from) / STICK_R
			for d in DIRS:
				var k := v.limit_length(1.0).dot(DIRS[d])
				if k > 0.0:
					Input.action_press(d, k)
				else:
					Input.action_release(d)
			if v.length() >= 1.0:
				Input.action_press("run")
			else:
				Input.action_release("run")
		"mouse":
			_motion(p)
		"free":
			if free.size() == 2 and gap > 1.0:
				m._zoom(free[0].at.distance_to(free[1].at) / gap)
			elif free.size() == 1:
				_point(f)


func _up(i: int, p: Vector2) -> void:
	if not fingers.has(i):
		return
	var f: Dictionary = fingers[i]
	fingers.erase(i)
	f.at = p
	_let_go(f)
	if f.id == "attack" and p.distance_to(f.from) > 40.0:
		_pick_zombie((p - f.from).normalized())


func _let_go(f: Dictionary) -> void:
	match f.kind:
		"stick":
			for a in DIRS.keys() + ["run"]:
				Input.action_release(a)
		"button":
			Input.action_release(ACTION[f.id])
		"mouse":
			_click(f.at, false)


func release_all() -> void:
	for f in fingers.values():
		_let_go(f)
	fingers.clear()


# building: the outline goes where the finger is
func _point(f: Dictionary) -> void:
	if m.place_mode:
		m.pad_xhair = m.get_viewport().get_canvas_transform().affine_inverse() * f.at - m.iso(m.hero.wpos)
		m.xh_move_ms = Time.get_ticks_msec()


# the next zombie that way on the screen, from the one Rook is on now
func _pick_zombie(dir: Vector2) -> void:
	var from: Vector2 = m.iso(m.lock_target.wpos if is_instance_valid(m.lock_target) else m.hero.wpos)
	var z = m._nearest_zombie(m.hero.wpos, 240.0, func(o): return o != m.lock_target and (m.iso(o.wpos) - from).normalized().dot(dir) > 0.7)
	if z != null:
		m.lock_target = z
		m.lock_manual = true


func _motion(p: Vector2) -> void:
	at = p
	var e := InputEventMouseMotion.new()
	_send(e, p)


func _click(p: Vector2, pressed: bool) -> void:
	_motion(p)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	_send(e, p)


func _send(e: InputEventMouse, p: Vector2) -> void:
	e.position = m.get_viewport().get_final_transform() * p
	e.global_position = e.position
	e.set_meta("touch", true)
	Input.parse_input_event(e)


# the phone's Back button: what Esc does
func back() -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ESCAPE
		e.physical_keycode = KEY_ESCAPE
		e.pressed = pressed
		e.set_meta("touch", true)
		Input.parse_input_event(e)


func tick(delta: float) -> void:
	if menu() != was_menu:
		was_menu = not was_menu
		release_all()
	if on and not was_menu and not m.place_mode:
		m.pad_xhair = Vector2.ZERO
		m.cam_offset = m.cam_offset.lerp(Vector2.ZERO, minf(1.0, delta * 4.0))


func draw(v: Vector2) -> void:
	if not on:
		return
	var c: Control = m.hud.ctl
	var held := fingers.values().filter(func(f): return f.kind == "button").map(func(f): return f.id)
	var s := spots(v)
	for id in s:
		if not LABEL.has(id) and id != "use" or (id == "map" and m.minimap_on):
			continue  # these are drawn by the HUD itself
		var r: Rect2 = s[id]
		var hot: bool = id in ["attack", "place", "use"] or id in held or (id == "build" and m.place_mode) or (id == "light" and m.hero.light_on)
		var bg := Color(0.3, 0.2, 0.05, 0.85) if id in held else Color(0.05, 0.06, 0.07, 0.62)
		var edge: Color = m.C_AMBER if hot else Color(1, 1, 1, 0.45)
		if id in ROUND:
			c.draw_circle(r.get_center(), r.size.x / 2.0, bg, true, -1.0, true)
			c.draw_arc(r.get_center(), r.size.x / 2.0, 0, TAU, 48, edge, 1.5, true)
		else:
			c.draw_style_box(m._sb(bg, edge, 4), r)
		m._t(Vector2(r.position.x, r.get_center().y + 3), use_label() if id == "use" else LABEL[id], 8 if id in ["attack", "place"] else 7,
			m.C_AMBER if hot else m.C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	if menu():
		return
	var st := fingers.values().filter(func(f): return f.kind == "stick")
	var c0: Vector2 = Vector2(82, v.y - 72) if st.is_empty() else st[0].from
	var knob: Vector2 = Vector2.ZERO if st.is_empty() else (st[0].at - c0).limit_length(STICK_R)
	var a := 0.8 if st.is_empty() else 1.0
	c.draw_circle(c0, STICK_R, Color(0.05, 0.06, 0.07, 0.55 * a), true, -1.0, true)
	c.draw_arc(c0, STICK_R, 0, TAU, 64, m.C_AMBER if knob.length() >= STICK_R - 0.1 else Color(1, 1, 1, 0.6 * a), 1.5, true)
	c.draw_circle(c0 + knob, 16, Color(1, 1, 1, 0.55 * a), true, -1.0, true)
