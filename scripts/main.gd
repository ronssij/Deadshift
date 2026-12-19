extends Node2D
# Deadshift prototype: scavenge the town by day, hold the walled base by night.
# World logic runs top-down in world units; everything is drawn isometric via iso().
# Run with `-- --demo` for a self-playing night used to check the build.

const SQ := 1.4142136
const CELL := 8.0
const CORE := Vector2(252, 500)
const CORE_MAX := 500.0
const CORE_APPROACH := Vector2(236, 486)
const DAY_LEN := 150.0
const NIGHT_LEN := 120.0
const BARRICADE_COST := 10
const BARRICADE_HP := 150.0

var ZT := {
	"walker": {"speed": 19.0, "hp": 55.0, "dmg": 10.0, "bullet": 1.0, "w": 50},
	"runner": {"speed": 56.0, "hp": 35.0, "dmg": 8.0, "bullet": 1.0, "w": 18},
	"bloater": {"speed": 12.0, "hp": 120.0, "dmg": 15.0, "bullet": 1.0, "w": 8},
	"riot": {"speed": 18.0, "hp": 160.0, "dmg": 15.0, "bullet": 0.4, "w": 8},
	"crawler": {"speed": 9.0, "hp": 30.0, "dmg": 7.0, "bullet": 1.0, "w": 10},
	"screamer": {"speed": 22.0, "hp": 40.0, "dmg": 5.0, "bullet": 1.0, "w": 7},
}
var KEYS := [
	[0.0, Color8(40, 52, 96)], [4.5, Color8(44, 56, 100)], [6.0, Color8(200, 140, 130)],
	[7.5, Color8(255, 236, 214)], [9.0, Color8(255, 255, 255)], [16.5, Color8(255, 252, 240)],
	[18.0, Color8(255, 190, 140)], [19.5, Color8(110, 90, 140)], [21.0, Color8(48, 60, 108)],
	[24.0, Color8(40, 52, 96)],
]
var GMIN := -150.0
var GN := 225
var map_info: Dictionary
var paused := false
var show_help := true
var inv_open := false
var pad_active := false
var inv_sel := 0  # focused card in the inventory: pistol, shotgun, bat, meds
var help_tab := -1  # -1: follow the last device used; 0 keyboard & mouse; 1 controller
var help_tabs: Array = []
var searches_done := 0
var inv_cards: Array = []
var goto_mark := Vector2.INF
var goto_t := 0.0
var hero_selected := false
var lock_target = null  # zombie Rook auto-faces while selected
var lock_manual := false  # target picked with a right-stick flick: keep it until it dies or gets away
var pad_seen := false
var pad_test := false
var pad_seen_inputs := {}
var pad_test_rects := {}
var pad_b_hold := 0.0
var pad_rumble_armed := false
var help_test_rect := Rect2()

var ZombieScript := preload("res://scripts/zombie.gd")
var HeroScript := preload("res://scripts/hero.gd")

var char_meta: Dictionary
var tex_cache := {}
var rects: Array[Rect2] = []
var astar := AStarGrid2D.new()
var world_node: Node2D
var shadow_node: Node2D
var decal_node: Node2D
var fx_node: Node2D
var ambient: CanvasModulate
var hero
var zombies: Array = []
var barricades: Array = []
var loot: Array = []
var decals: Array = []
var fx: Array = []
var lights: Array = []
var barricade_tex := {}
var hud := {}
# Pixel font (tools/make_font.py): drawn at 8 (1x) or 16 (2x) so every glyph pixel is one game pixel.
var ui_font: FontFile = _make_ui_font()


static func _make_ui_font() -> FontFile:
	var f: FontFile = load("res://assets/ui/pixel.fnt")
	f.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_INTEGER_ONLY
	f.fallbacks = [ThemeDB.fallback_font]  # anything the pixel font lacks
	return f


static func px(size: int) -> int:
	return 8 if size < 12 else 16
var _cone: ImageTexture
var _radial: GradientTexture2D

var time := 0.0
var day := 1
var is_night := false
var phase_t := 0.0
var core_hp := CORE_MAX
var scrap := 30
var meds := 1
var kills := 0
var spawn_left := 0
var spawn_total := 0
var spawn_cd := 0.0
var light_device := true
var game_over := false
var over_why := ""
var over_ms := 0  # restart input is ignored for a moment so a held trigger doesn't skip the screen
var over_btn := Rect2()
var place_mode := false
var place_vertical := false
var msg_t := 0.0
var demo := false
var demo_built := false


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	# the Controls page opens on first launch only, not after "Try again"
	show_help = not demo and not "--ghosttest" in OS.get_cmdline_user_args() and not Engine.has_meta("ds_restarted")
	_setup_input()
	char_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/chars/meta.json"))

	var g := Sprite2D.new()
	g.texture = tex("res://assets/ground.png")
	g.centered = false
	map_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map.json"))
	GMIN = map_info.gmin
	GN = int(ceil((map_info.gmax - map_info.gmin) / CELL))
	g.position = Vector2(-map_info.ox, -map_info.oy)
	g.z_index = -3
	add_child(g)
	decal_node = _layer(-2)
	decal_node.draw.connect(_draw_decals)
	shadow_node = _layer(-1)
	shadow_node.modulate = Color(0, 0, 0, 0.28)
	world_node = _layer(0)
	world_node.y_sort_enabled = true
	fx_node = _layer(10)
	fx_node.draw.connect(_draw_fx)
	ambient = CanvasModulate.new()
	add_child(ambient)
	ghost_layer = CanvasLayer.new()  # own layer so night darkness doesn't dim the silhouettes
	ghost_layer.layer = 1
	ghost_layer.follow_viewport_enabled = true
	add_child(ghost_layer)

	_build_props()
	_build_grid()

	hero = HeroScript.new()
	hero.main = self
	hero.wpos = Vector2(165, 440)
	world_node.add_child(hero)
	hero.init()
	cam = Camera2D.new()
	cam.limit_left = -int(map_info.ox)
	cam.limit_top = -int(map_info.oy)
	cam.limit_right = int(map_info.w - map_info.ox)
	cam.limit_bottom = int(map_info.h - map_info.oy)
	cam.position_smoothing_enabled = true
	cam.position_smoothing_speed = 8.0
	cam.position = iso(hero.wpos)
	add_child(cam)

	_build_hud()
	for i in 8:
		spawn_zombie(_spawn_point_day(), "walker")
	show_msg("Day 1. Scavenge the town, then get back to the base before dark.")
	if "--ghosttest" in OS.get_cmdline_user_args():  # check: hero behind shop, zombie behind car
		hero.wpos = Vector2(OS.get_environment("GX").to_float(), OS.get_environment("GY").to_float()) if OS.get_environment("GX") != "" else Vector2(100, 90)
		spawn_zombie(Vector2(205, 80), "walker")
		zombies[-1].think = 99.0
		if OS.get_environment("CAMZ") != "":
			cam.zoom = Vector2.ONE * OS.get_environment("CAMZ").to_float()
	if demo:
		phase_t = DAY_LEN - 4.0
		light_device = false


func _layer(z: int) -> Node2D:
	var n := Node2D.new()
	n.z_index = z
	add_child(n)
	return n


var occluders: Array = []  # {rect: screen Rect2, key: draw order, img: Image}
var _ghost_mats := {}
var ghost_layer: CanvasLayer
var cam: Camera2D
var cam_offset := Vector2.ZERO
var shake := 0.0
var pad_xhair := Vector2.ZERO  # controller crosshair, screen-space offset from Rook (world-iso units)
var xh_move_ms := -100000  # last time the right stick moved
var mouse_move_ms := 0  # last time the mouse moved
const AIM_SHOW_MS := 2500  # crosshair / cursor hide after this long untouched
const XH_HOME := 10.0  # crosshair this close to Rook counts as parked: auto lock-on, camera drifts home
var cam_drag := false


func _unhandled_input(e: InputEvent) -> void:
	if paused or show_help or inv_open or pad_test or game_over:
		return
	# Mouse camera: middle-drag or two-finger swipe pans, wheel or pinch zooms, Space snaps back to Rook.
	if e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_MIDDLE:
			cam_drag = e.pressed
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(1.1)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(1.0 / 1.1)
	elif e is InputEventMouseMotion and cam_drag:
		cam_offset -= e.relative / cam.zoom.x
	elif e is InputEventPanGesture:
		cam_offset += e.delta * 8.0 / cam.zoom.x
	elif e is InputEventMagnifyGesture:
		_zoom(e.factor)
	elif e is InputEventKey and e.pressed and e.physical_keycode == KEY_SPACE:
		cam_offset = Vector2.ZERO
		pad_xhair = Vector2.ZERO
	elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_RIGHT_STICK:
		cam_offset = Vector2.ZERO  # R3: crosshair and camera back to Rook
		pad_xhair = Vector2.ZERO


func _zoom(f: float) -> void:
	var z := clampf(cam.zoom.x * f, 0.6, 2.5)
	cam.zoom = Vector2(z, z)


func _update_camera(delta: float) -> void:
	# cursor at the window edge scrolls the camera across the map
	var vp := get_viewport_rect().size
	var m := get_viewport().get_mouse_position()
	if not pad_active and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and DisplayServer.window_is_focused() and Rect2(Vector2.ZERO, vp).has_point(m):
		var e := 12.0
		var d := Vector2(-1 if m.x < e else (1 if m.x > vp.x - e else 0), -1 if m.y < e else (1 if m.y > vp.y - e else 0))
		cam_offset += d * 320.0 * delta / cam.zoom.x
	# keep the free-look offset inside the map so the camera can't drift off into nothing
	var target := iso(hero.wpos) + cam_offset
	var half := get_viewport_rect().size / (2.0 * cam.zoom.x)
	var lo := Vector2(cam.limit_left, cam.limit_top) + half
	var hi := Vector2(cam.limit_right, cam.limit_bottom) - half
	target = Vector2(clampf(target.x, minf(lo.x, hi.x), maxf(lo.x, hi.x)), clampf(target.y, minf(lo.y, hi.y), maxf(lo.y, hi.y)))
	cam_offset = target - iso(hero.wpos)
	cam.position = target
	if pad_active:
		_update_crosshair(delta, vp)
	# hit shake: works on every setup, including controllers macOS won't rumble
	shake = maxf(0.0, shake - delta * 3.0)
	cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 4.0


func _update_crosshair(delta: float, vp: Vector2) -> void:
	# right stick drives a crosshair; pushing it past the screen edge scrolls the map like the mouse does
	var rs := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	# worn sticks rest at ~0.2; ignore that, then rescale so small pushes still aim finely
	const DZ := 0.3
	rs = Vector2.ZERO if rs.length() < DZ else rs.normalized() * minf(1.0, (rs.length() - DZ) / (1.0 - DZ))
	var z := cam.zoom.x
	if rs.length() > 0.0:
		xh_move_ms = Time.get_ticks_msec()
		pad_xhair += rs * rs.length() * 260.0 * delta / z
	elif Time.get_ticks_msec() - xh_move_ms > AIM_SHOW_MS:
		pad_xhair = Vector2.ZERO  # left alone until it faded: park it so auto lock-on comes back (camera stays put)
	elif pad_xhair.length() < XH_HOME * 1.8:  # released near Rook: snap home
		pad_xhair = Vector2.ZERO
		cam_offset = cam_offset.lerp(Vector2.ZERO, minf(1.0, delta * 4.0))  # parked: camera eases back to Rook
	# keep it on screen; whatever would go past the edge moves the camera instead
	var margin := 18.0 / z
	var half := vp / (2.0 * z)
	var rel := iso(hero.wpos) + pad_xhair - cam.position
	var inner := rel.clamp(-half + Vector2(margin, margin), half - Vector2(margin, margin))
	cam_offset += rel - inner
	pad_xhair -= rel - inner


func xhair_world() -> Vector2:
	return to_world(iso(hero.wpos) + pad_xhair)


func xhair_parked() -> bool:
	return pad_xhair.length() < XH_HOME


func ghost_material(is_hero: bool) -> ShaderMaterial:
	if not _ghost_mats.has(is_hero):
		var sh := Shader.new()
		sh.code = """shader_type canvas_item;
uniform vec4 tint : source_color;
void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	float a = texture(TEXTURE, UV).a;
	float n = max(max(texture(TEXTURE, UV + vec2(px.x, 0.0)).a, texture(TEXTURE, UV - vec2(px.x, 0.0)).a),
		max(texture(TEXTURE, UV + vec2(0.0, px.y)).a, texture(TEXTURE, UV - vec2(0.0, px.y)).a));
	if (a > 0.5) { COLOR = vec4(tint.rgb, tint.a * 0.4); }
	else if (n > 0.5) { COLOR = vec4(mix(tint.rgb, vec3(1.0), 0.45), 1.0); }
	else { COLOR = vec4(0.0); }
}"""
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("tint", Color(0.35, 0.95, 0.9, 0.6) if is_hero else Color(1.0, 0.3, 0.25, 0.5))
		_ghost_mats[is_hero] = m
	return _ghost_mats[is_hero]


func _occluded(a) -> bool:
	var p: Vector2 = a.position
	var key: float = a.wpos.x + a.wpos.y
	for o in occluders:
		if o.key <= key or not o.rect.grow(2).has_point(p + Vector2(0, -12)):
			continue
		for dy in [-5, -12, -19]:
			var q := Vector2i(p + Vector2(0, dy) - o.rect.position)
			if q.x >= 0 and q.y >= 0 and q.x < o.img.get_width() and q.y < o.img.get_height() and o.img.get_pixel(q.x, q.y).a > 0.5:
				return true
	return false


func _update_ghosts() -> void:
	hero.ghost.visible = not hero.dead and _occluded(hero)
	for z in zombies:
		z.ghost.visible = not z.dead and _occluded(z)


var sfx_cache := {}
var groans := 0


func sfx(name: String, w: Vector2, db := 0.0, pitch := 1.0) -> void:
	if not sfx_cache.has(name):
		sfx_cache[name] = load("res://assets/sfx/%s.wav" % name)
	var p := AudioStreamPlayer2D.new()
	p.stream = sfx_cache[name]
	p.position = iso(w)
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.92, 1.08)
	p.max_distance = 520.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func groan(w: Vector2, pitch: float) -> void:
	if groans >= 5:  # cap overlapping groans so a horde doesn't turn to mush
		return
	groans += 1
	sfx("groan%d" % randi_range(1, 3), w, -9.0, pitch)
	get_tree().create_timer(1.6).timeout.connect(func(): groans -= 1)


func tex(path: String) -> Texture2D:
	if not tex_cache.has(path):
		tex_cache[path] = load(path)
	return tex_cache[path]


# ---------- projection ----------

func iso(w: Vector2) -> Vector2:
	return Vector2((w.x - w.y) / SQ, (w.x + w.y) / (2.0 * SQ))


func to_world(s: Vector2) -> Vector2:
	return Vector2((s.x * SQ + s.y * 2.0 * SQ) / 2.0, (s.y * 2.0 * SQ - s.x * SQ) / 2.0)


func screen_dir_to_world(v: Vector2) -> Vector2:
	if v == Vector2.ZERO:
		return v
	return to_world(v).normalized()


func mouse_world() -> Vector2:
	return to_world(get_global_mouse_position())


# ---------- world build ----------

func _build_props() -> void:
	var props: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/props/props.json"))
	for p in props:
		var w := Vector2(p.x, p.y)
		var i := int(p.i)
		var gate := w == Vector2(148, 360) or w == Vector2(192, 360)
		var s := _prop_sprite("res://assets/props/p%d.png" % i, Vector2(p.ax, p.ay), w)
		s.light_mask = 2
		world_node.add_child(s)
		_add_occluder(p, w)
		var area: float = (p.fp[2] - p.fp[0]) * (p.fp[3] - p.fp[1])
		if p.h >= 14 and not (area < 40.0 and p.h > 45.0):  # skip lamp and traffic-light poles
			var img: Image = s.texture.get_image()
			occluders.append({"rect": Rect2(s.position - Vector2(p.ax, p.ay), img.get_size()), "key": w.x + w.y, "img": img})
		var sh := _prop_sprite("res://assets/props/p%d_sh.png" % i, Vector2(p.ax, p.ay), w)
		shadow_node.add_child(sh)
		if w == Vector2(320, 445):
			barricade_tex["h"] = i
		elif w == Vector2(330, 150):
			barricade_tex["v"] = i
		if p.h >= 8 and not gate and p.fp[0] < p.fp[2]:
			rects.append(Rect2(w.x + p.fp[0], w.y + p.fp[1], p.fp[2] - p.fp[0], p.fp[3] - p.fp[1]))
		if p.loot != null:
			loot.append({"pos": Vector2(p.loot[0], p.loot[1]), "searched": false})
		if p.lamp:
			_add_light(iso(w + Vector2(p.lo[0], p.lo[1])), 64.0, Color(1, 0.84, 0.6), 0.9, "lamp")
		if p.fire:
			_add_light(iso(w), 84.0, Color(1, 0.6, 0.3), 1.1, "fire")
		if p.win != null:
			for wv in p.win:
				_add_light(iso(w + Vector2(wv[0], wv[1])) - Vector2(0, wv[2] * 0.866), 20.0, Color(1, 0.75, 0.45), 0.9, "win")


func _add_occluder(p: Dictionary, w: Vector2) -> void:
	# Footprint diamond blocks the flashlight. Chain-link (thin) and small props let light through.
	var x0: float = p.fp[0]
	var y0: float = p.fp[1]
	var x1: float = p.fp[2]
	var y1: float = p.fp[3]
	if p.h < 14 or x0 >= x1 or minf(x1 - x0, y1 - y0) < 2.2 or (x1 - x0) * (y1 - y0) < 40.0:
		return
	if w == Vector2(148, 360) or w == Vector2(192, 360):
		return
	var poly := OccluderPolygon2D.new()
	poly.polygon = PackedVector2Array([iso(w + Vector2(x0, y0)), iso(w + Vector2(x1, y0)), iso(w + Vector2(x1, y1)), iso(w + Vector2(x0, y1))])
	var o := LightOccluder2D.new()
	o.occluder = poly
	add_child(o)


func _prop_sprite(path: String, anchor: Vector2, w: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex(path)
	s.centered = false
	s.offset = -anchor
	s.position = iso(w)
	return s


func _build_grid() -> void:
	astar.region = Rect2i(0, 0, GN, GN)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for r in rects:
		for c in _cells_of(r):
			astar.set_point_solid(c, true)


func _cells_of(r: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := cell_of(r.position - Vector2(3, 3))
	var b := cell_of(r.end + Vector2(3, 3))
	for y in range(a.y, b.y + 1):
		for x in range(a.x, b.x + 1):
			out.append(Vector2i(x, y))
	return out


func cell_of(w: Vector2) -> Vector2i:
	return Vector2i(clampi(int(floor((w.x - GMIN) / CELL)), 0, GN - 1), clampi(int(floor((w.y - GMIN) / CELL)), 0, GN - 1))


func cell_center(c: Vector2i) -> Vector2:
	return Vector2(GMIN + (c.x + 0.5) * CELL, GMIN + (c.y + 0.5) * CELL)


func find_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var ca := cell_of(a)
	if astar.is_point_solid(ca):
		return out
	if b == CORE:
		b = CORE_APPROACH  # core cell is solid; route to an open spot beside it inside the base
	var ids := astar.get_id_path(ca, cell_of(b), true)
	for i in range(1, ids.size()):
		out.append(cell_center(ids[i]))
	return out


func random_open_point(near: Vector2, r: float) -> Vector2:
	for i in 8:
		var p := near + Vector2(randf_range(-r, r), randf_range(-r, r))
		p = p.clamp(Vector2(GMIN + 40, GMIN + 40), Vector2(map_info.gmax - 40, map_info.gmax - 40))
		if not astar.is_point_solid(cell_of(p)):
			return p
	return near


func push_out(p: Vector2, rad: float) -> Vector2:
	for r in rects:
		p = _push(p, rad, r)
	for b in barricades:
		p = _push(p, rad, b.rect)
	return p


func _push(p: Vector2, rad: float, r: Rect2) -> Vector2:
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	var d := p - q
	var l := d.length()
	if l >= rad:
		return p
	if l < 0.001:
		var dl := p.x - r.position.x
		var dr := r.end.x - p.x
		var du := p.y - r.position.y
		var dd := r.end.y - p.y
		var m := minf(minf(dl, dr), minf(du, dd))
		if m == dl:
			return Vector2(r.position.x - rad, p.y)
		if m == dr:
			return Vector2(r.end.x + rad, p.y)
		if m == du:
			return Vector2(p.x, r.position.y - rad)
		return Vector2(p.x, r.end.y + rad)
	return q + d / l * rad


# ---------- lights ----------

func _radial_tex() -> GradientTexture2D:
	if _radial == null:
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 1))
		gr.set_color(1, Color(1, 1, 1, 0))
		_radial = GradientTexture2D.new()
		_radial.gradient = gr
		_radial.fill = GradientTexture2D.FILL_RADIAL
		_radial.fill_from = Vector2(0.5, 0.5)
		_radial.fill_to = Vector2(1.0, 0.5)
		_radial.width = 128
		_radial.height = 128
	return _radial


func cone_tex() -> ImageTexture:
	if _cone == null:
		var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var v := Vector2(x, y - 64)
				var a := absf(v.angle())
				var r := v.length() / 128.0
				var k := clampf(1.0 - r, 0.0, 1.0) * clampf((0.42 - a) / 0.12, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, k))
		_cone = ImageTexture.create_from_image(img)
	return _cone


func _add_light(pos: Vector2, radius: float, col: Color, energy: float, kind: String) -> void:
	var l := PointLight2D.new()
	l.texture = _radial_tex()
	l.texture_scale = radius * 2.0 / 128.0
	l.color = col
	l.position = pos
	l.scale = Vector2(1, 0.5) if kind != "win" else Vector2.ONE
	l.range_item_cull_mask = 3
	add_child(l)
	lights.append({"light": l, "kind": kind, "energy": energy})


func ambient_at(h: float) -> Color:
	for i in KEYS.size() - 1:
		var a: float = KEYS[i][0]
		var b: float = KEYS[i + 1][0]
		if h >= a and h <= b:
			return (KEYS[i][1] as Color).lerp(KEYS[i + 1][1], (h - a) / (b - a))
	return KEYS[0][1]


func game_hour() -> float:
	if is_night:
		return fmod(19.0 + 11.0 * phase_t / NIGHT_LEN, 24.0)
	return 6.0 + 13.0 * phase_t / DAY_LEN


func light_hour() -> float:
	if light_device:
		var t := Time.get_time_dict_from_system()
		return t.hour + t.minute / 60.0
	return game_hour()


func _update_lights() -> void:
	var a := ambient_at(light_hour())
	ambient.color = a
	var lum := a.r * 0.3 + a.g * 0.59 + a.b * 0.11
	var nk := clampf((0.8 - lum) / 0.5, 0.0, 1.0)
	for l in lights:
		var e: float = l.energy * nk
		if l.kind == "fire":
			e *= 0.8 + 0.2 * sin(time * 17.0) * sin(time * 7.0)
		l.light.energy = e
		l.light.visible = e > 0.01
	hero.flash.energy = 1.3 * nk
	hero.flash.visible = nk > 0.01 and not hero.dead and hero.light_on


# ---------- game loop ----------

func _process(delta: float) -> void:
	# mouse crosshair only while the mouse is in use (always on menus so they can be clicked)
	var menu := pad_test or show_help or inv_open or paused or game_over
	var want := Input.MOUSE_MODE_VISIBLE if menu or (not pad_active and Time.get_ticks_msec() - mouse_move_ms < AIM_SHOW_MS) else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	if pad_test:
		# B closes after a short flash (so it still shows as working); both triggers squeezed = rumble test
		if pad_b_hold > 0.0:
			pad_b_hold += delta
			if pad_b_hold > 0.3:
				if OS.get_environment("DS_PADLOG") != "":
					print("TESTER closed by B")
				pad_test = false
				pad_b_hold = 0.0
		var trig := false
		for d in Input.get_connected_joypads():
			if Input.get_joy_axis(d, JOY_AXIS_TRIGGER_LEFT) > 0.8 and Input.get_joy_axis(d, JOY_AXIS_TRIGGER_RIGHT) > 0.8:
				trig = true
				if not pad_rumble_armed:
					Input.start_joy_vibration(d, 1.0, 1.0, 0.8)
		pad_rumble_armed = trig
		if Input.is_action_just_pressed("goto"):
			_pad_test_click(hud.ctl.get_local_mouse_position())
		Input.action_release("pause")  # don't let + or Esc pause the game on the way out
		hud.ctl.queue_redraw()
		return
	if game_over:
		# dead: only "Try again" works; every other control is ignored
		show_help = false
		inv_open = false
		paused = false
		time += delta
		var ready := Time.get_ticks_msec() - over_ms > 900
		var click := Input.is_action_just_pressed("goto") and over_btn.has_point(hud.ctl.get_local_mouse_position())
		if ready and (Input.is_action_just_pressed("restart") or Input.is_action_just_pressed("nav_ok") or click):
			Engine.set_meta("ds_restarted", true)
			get_tree().reload_current_scene()
		_update_hud()
		fx_node.queue_redraw()
		return
	if Input.is_action_just_pressed("back") and (show_help or inv_open or paused):
		# controller B works like Esc: closes the Controls page, the inventory, or the pause screen
		show_help = false
		inv_open = false
		paused = false
	elif Input.is_action_just_pressed("help") or (paused and not show_help and Input.is_action_just_pressed("nav_ok") and pad_active):
		show_help = not show_help
		inv_open = false
		help_tab = -1
	elif show_help:
		# switch tabs: Tab / LB / RB / arrow keys, or click a tab
		var cur := help_tab if help_tab >= 0 else (1 if pad_active else 0)
		if Input.is_action_just_pressed("inventory") or Input.is_action_just_pressed("build") or Input.is_action_just_pressed("left") or Input.is_action_just_pressed("right"):
			help_tab = 1 - cur
		if Input.is_action_just_pressed("goto"):
			for t in help_tabs:
				if t.rect.has_point(hud.ctl.get_local_mouse_position()):
					help_tab = t.i
			if cur == 1 and help_test_rect.has_point(hud.ctl.get_local_mouse_position()):
				pad_test = true
		if cur == 1 and Input.is_action_just_pressed("nav_ok"):
			pad_test = true
	if (Input.is_action_just_pressed("inventory") or Input.is_action_just_pressed("inventory_home")) and not game_over and not show_help and not paused:
		inv_open = not inv_open
		inv_sel = ["pistol", "shotgun", "bat"].find(hero.weapon)
	elif inv_open:
		# D-pad, left stick or arrow keys move the focus; A / Enter / E picks it
		if Input.is_action_just_pressed("nav_left"):
			inv_sel = (inv_sel + 3) % 4 if inv_sel < 3 else 3
		if Input.is_action_just_pressed("nav_right"):
			inv_sel = (inv_sel + 1) % 3 if inv_sel < 3 else 3
		if Input.is_action_just_pressed("nav_down"):
			inv_sel = 3
		if Input.is_action_just_pressed("nav_up") and inv_sel == 3:
			inv_sel = ["pistol", "shotgun", "bat"].find(hero.weapon)
		if Input.is_action_just_pressed("nav_ok"):
			if inv_sel == 3:
				_use_meds()
			elif _equip(["pistol", "shotgun", "bat"][inv_sel]):
				inv_open = false
	if Input.is_action_just_pressed("pause") and not game_over:
		if show_help or inv_open:
			show_help = false
			inv_open = false
		else:
			paused = not paused
	if Input.is_action_just_pressed("next_weapon") and not paused and not show_help:
		var order := ["pistol", "shotgun", "bat"] if hero.has_shotgun else ["pistol", "bat"]
		_equip(order[(order.find(hero.weapon) + 1) % order.size()])
	for i in 3:
		if Input.is_action_just_pressed("slot%d" % (i + 1)) and not paused and not show_help:
			_equip(["pistol", "shotgun", "bat"][i])
	if inv_open and Input.is_action_just_pressed("goto"):
		var m: Vector2 = hud.ctl.get_local_mouse_position()
		for c in inv_cards:
			if c.rect.has_point(m):
				if c.id == "meds":
					_use_meds()
				elif c.id != "scrap":
					_equip(c.id)
					inv_open = false
	if paused or show_help or inv_open:
		# the world is frozen: no camera, crosshair or other game controls until it's closed
		_update_hud()
		fx_node.queue_redraw()
		return
	time += delta
	if Input.is_action_just_pressed("fullscreen"):
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if Input.is_action_just_pressed("flashlight") and not hero.dead:
		hero.light_on = not hero.light_on
		sfx("click", hero.wpos, -4.0)
	if Input.is_action_just_pressed("light"):
		light_device = not light_device
		show_msg("Lighting: " + ("your device clock" if light_device else "game day/night cycle"))
	if Input.is_action_just_pressed("skip") and not is_night:
		phase_t = DAY_LEN
	if Input.is_action_just_pressed("build") or Input.is_action_just_pressed("build_alt"):
		place_mode = not place_mode
	if Input.is_action_just_pressed("rotate"):
		place_vertical = not place_vertical
	if place_mode and (Input.is_action_just_pressed("goto") or (pad_active and Input.is_action_just_pressed("fire"))):
		_try_place(cursor_world())
	elif not place_mode and not hero.dead and Input.is_action_just_pressed("goto") and _mouse_on_hero():
		# clicking Rook selects him: while selected he turns to face the nearest dead and aims at it
		hero_selected = not hero_selected
		sfx("click", hero.wpos, -8.0)
		goto_t = 99.0  # holding the button after selecting doesn't start a walk
	elif not place_mode and not hero.dead and Input.is_action_pressed("goto"):
		goto_t -= delta
		if Input.is_action_just_pressed("goto") or goto_t <= 0.0:
			# click (or hold) to walk there; clicking a supply spot walks to it; searching is always E
			goto_t = 0.25
			var target := mouse_world()
			var l = loot_near(target)
			if l != null:
				target = l.pos
			hero.walk_to(target)
			goto_mark = target
	if hero.goto_path.is_empty():
		goto_mark = Vector2.INF
	_update_lock()

	phase_t += delta
	if not is_night and phase_t >= DAY_LEN:
		_start_night()
	elif is_night and phase_t >= NIGHT_LEN:
		_start_day()
	if not is_night and DAY_LEN - phase_t < 20.0 and DAY_LEN - phase_t + delta >= 20.0:
		show_msg("Dusk is coming. 20 seconds until night.")

	if is_night:
		spawn_cd -= delta
		if spawn_left > 0 and spawn_cd <= 0.0:
			# packs of 3-5 from one edge, all spawned in the first half of the night
			var n := mini(spawn_left, randi_range(3, 5))
			spawn_left -= n
			spawn_cd = NIGHT_LEN * 0.5 / (spawn_total / 4.0)
			var sp := _spawn_point_night()
			for i in n:
				spawn_zombie(sp + Vector2(randf_range(-20, 20), randf_range(-20, 20)), _pick_type(), true)
	else:
		spawn_cd -= delta
		if _alive_count() < 22 and spawn_cd <= 0.0:
			spawn_cd = 2.0
			spawn_zombie(_spawn_point_day(), "walker" if randf() < 0.8 else "crawler")

	hero.tick(delta)
	for z in zombies.duplicate():
		z.tick(delta)
	_separate()
	_update_ghosts()
	_update_camera(delta)

	for f in fx:
		f.t += delta
	fx = fx.filter(func(f): return f.t < f.life)
	msg_t -= delta
	_update_lights()
	_update_hud()
	fx_node.queue_redraw()


func _separate() -> void:
	var alive := zombies.filter(func(z): return not z.dead)
	for i in alive.size():
		var a = alive[i]
		for j in range(i + 1, alive.size()):
			var b = alive[j]
			var d: Vector2 = b.wpos - a.wpos
			var m: float = a.radius + b.radius
			var l := d.length()
			if l < m and l > 0.001:
				var push := d / l * (m - l) * 0.5
				a.wpos -= push
				b.wpos += push
		if not hero.dead:
			var dh: Vector2 = a.wpos - hero.wpos
			var mh: float = a.radius + hero.radius
			if dh.length() < mh and dh.length() > 0.001:
				a.wpos = hero.wpos + dh.normalized() * mh


func _alive_count() -> int:
	return zombies.filter(func(z): return not z.dead).size()


func _start_night() -> void:
	is_night = true
	phase_t = 0.0
	spawn_total = 24 + 14 * (day - 1)
	spawn_left = spawn_total
	spawn_cd = 2.0
	show_msg("Night %d. They're coming. Hold the base." % day)


func _start_day() -> void:
	is_night = false
	phase_t = 0.0
	day += 1
	for l in loot:
		l.searched = false
		l.erase("items")
	show_msg("Dawn. You survived night %d. The town has been restocked." % (day - 1))


func _pick_type() -> String:
	var total := 0
	for k in ZT:
		total += _weight(k)
	var r := randi() % total
	for k in ZT:
		r -= _weight(k)
		if r < 0:
			return k
	return "walker"


func _weight(k: String) -> int:
	if day == 1 and k == "riot":
		return 0
	return ZT[k].w


func _spawn_point_day() -> Vector2:
	var half: float = map_info.map / 2.0
	for i in 12:
		var p := random_open_point(Vector2(half, half), half)
		if p.distance_to(hero.wpos) > 200.0 and not Rect2(30, 360, 240, 180).has_point(p):
			return p
	return Vector2(map_info.map, map_info.map) * 0.8


func _spawn_point_night() -> Vector2:
	# the horde gathers in the dark 380-600 units from the base, out of Rook's sight
	for i in 16:
		var p := CORE + Vector2.from_angle(randf() * TAU) * randf_range(380.0, 600.0)
		p = p.clamp(Vector2(GMIN + 40, GMIN + 40), Vector2(map_info.gmax - 40, map_info.gmax - 40))
		if p.distance_to(hero.wpos) > 180.0 and not astar.is_point_solid(cell_of(p)):
			return p
	return CORE + Vector2(500, -200)


func spawn_zombie(p: Vector2, kind: String, night := false) -> void:
	var z = ZombieScript.new()
	z.main = self
	z.wpos = p
	world_node.add_child(z)
	z.init(kind)
	if night:  # each night's horde is tougher and faster than the last
		z.hp *= 1.0 + 0.2 * (day - 1)
		z.max_hp = z.hp
		z.spd_mult = 1.0 + 0.06 * (day - 1)
	zombies.append(z)


func remove_zombie(z) -> void:
	zombies.erase(z)
	z.ghost.queue_free()
	z.queue_free()


func on_zombie_died(z) -> void:
	kills += 1
	blood(z.wpos, 6)
	if z.kind == "bloater":
		explode(z.wpos, 30.0, 30.0)
	else:
		sfx("death", z.wpos, -5.0, z.voice)


func explode(p: Vector2, r: float, dmg: float) -> void:
	fx.append({"type": "boom", "pos": p, "r": r, "t": 0.0, "life": 0.6})
	sfx("explode", p, 2.0)
	if not hero.dead and hero.wpos.distance_to(p) < r:
		hero.hurt(dmg)
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < r:
			z.damage(dmg, (z.wpos - p).normalized())
	for b in barricades.duplicate():
		if b.rect.grow(r * 0.5).has_point(p):
			damage_barricade(b, dmg)


func scream(p: Vector2) -> void:
	fx.append({"type": "ring", "pos": p, "t": 0.0, "life": 0.8})
	sfx("scream", p, 0.0)
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < 170.0:
			z.frenzy = 7.0
			z.target = "hero"


func noise(p: Vector2, r: float) -> void:
	for z in zombies:
		if not z.dead and z.target == null and z.wpos.distance_to(p) < r:
			z.target = "hero"
			z.think = 2.0


func raycast_zombie(o: Vector2, d: Vector2, rng: float) -> Dictionary:
	# ponytail: bullets ignore walls; add ray-vs-rect blocking if shooting through buildings feels wrong.
	var best := {}
	var bt := rng
	for z in zombies:
		if z.dead:
			continue
		var rel: Vector2 = z.wpos - o
		var t := rel.dot(d)
		if t <= 0.0 or t >= bt:
			continue
		if (rel - d * t).length() < z.radius + 2.0:
			bt = t
			best = {"z": z, "t": t}
	return best


func melee(o: Vector2, d: Vector2, r: float, dmg: float) -> void:
	fx.append({"type": "slash", "pos": o, "dir": d, "t": 0.0, "life": 0.2})
	var hit := false
	for z in zombies:
		if z.dead:
			continue
		var rel: Vector2 = z.wpos - o
		if rel.length() < r + z.radius and rel.normalized().dot(d) > 0.45:
			z.damage(dmg, rel.normalized())
			hit = true
	if hit:
		sfx("hit", o)


func add_tracer(a: Vector2, b: Vector2) -> void:
	fx.append({"type": "tracer", "a": a, "b": b, "t": 0.0, "life": 0.07})


func blood(p: Vector2, n: int) -> void:
	for i in n:
		decals.append([iso(p + Vector2(randf_range(-5, 5), randf_range(-5, 5))), randi_range(1, 2), Color(0.35 + randf() * 0.15, 0.05, 0.05, 0.85)])
	if decals.size() > 600:
		decals = decals.slice(decals.size() - 600)
	decal_node.queue_redraw()


func damage_core(d: float) -> void:
	core_hp -= d
	if core_hp <= 0.0:
		core_hp = 0.0
		end_game("The generator is destroyed. The base has fallen.")


func end_game(why: String) -> void:
	if game_over:
		return
	game_over = true
	over_why = why
	over_ms = Time.get_ticks_msec()


func show_msg(s: String) -> void:
	hud.msg.text = s
	msg_t = 4.0


# ---------- loot ----------

func loot_near(p: Vector2):
	if is_night:
		return null
	for l in loot:
		if not l.searched and l.pos.distance_to(p) < 16.0:
			return l
	return null


func loot_items(l: Dictionary) -> Dictionary:
	# contents are rolled the first time anyone looks, so peeking shows exactly what searching gives
	if not l.has("items"):
		var it := {"ammo": randi_range(6, 18), "scrap": randi_range(5, 15), "meds": 1 if randf() < 0.3 else 0, "shells": 0, "shotgun": false}
		# the shotgun turns up in roughly one search in five (guaranteed by the 7th); after that, shells do
		if not hero.has_shotgun and (randf() < 0.2 or searches_done >= 6):
			it.shotgun = true
		elif hero.has_shotgun and randf() < 0.5:
			it.shells = randi_range(2, 6)
		l["items"] = it
	return l.items


func collect(l: Dictionary) -> void:
	var it := loot_items(l)
	l.searched = true
	l.erase("items")
	hero.add_reserve("pistol", it.ammo)
	scrap += it.scrap
	meds += it.meds
	var txt := "+%d ammo  +%d scrap" % [it.ammo, it.scrap] + ("  +1 meds" if it.meds else "")
	if it.shotgun and not hero.has_shotgun:
		hero.has_shotgun = true
		hero.stash["shotgun"] = [hero.SG_MAG, 6]
		txt = "FOUND A SHOTGUN!  " + txt
		show_msg("Found a shotgun! Press 2 or open Tab to equip it.")
		sfx("pump", l.pos, 0.0)
	elif it.shells > 0:
		hero.add_reserve("shotgun", it.shells)
		txt += "  +%d shells" % it.shells
	searches_done += 1
	fx.append({"type": "text", "pos": l.pos, "text": txt, "t": 0.0, "life": 2.0})
	noise(l.pos, 60.0)


# ---------- barricades ----------

func _barricade_rect(c: Vector2, vertical: bool) -> Rect2:
	var sz := Vector2(9, 40) if vertical else Vector2(40, 9)
	return Rect2(c - sz / 2.0, sz)


func _place_center(m: Vector2) -> Vector2:
	return Vector2(round(m.x / 4.0) * 4.0, round(m.y / 4.0) * 4.0)


func _can_place(r: Rect2) -> bool:
	if scrap < BARRICADE_COST or hero.wpos.distance_to(r.get_center()) > 60.0:
		return false
	if r.grow(hero.radius).has_point(hero.wpos):
		return false
	for o in rects:
		if o.intersects(r):
			return false
	for b in barricades:
		if b.rect.intersects(r):
			return false
	return true


func _try_place(m: Vector2) -> void:
	var c := _place_center(m)
	var r := _barricade_rect(c, place_vertical)
	if not _can_place(r):
		return
	scrap -= BARRICADE_COST
	var i: int = barricade_tex["v" if place_vertical else "h"]
	var props: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/props/props.json"))
	var p: Dictionary = props[i]
	var s := _prop_sprite("res://assets/props/p%d.png" % i, Vector2(p.ax, p.ay), c)
	s.light_mask = 2
	world_node.add_child(s)
	var sh := _prop_sprite("res://assets/props/p%d_sh.png" % i, Vector2(p.ax, p.ay), c)
	shadow_node.add_child(sh)
	var b := {"rect": r, "hp": BARRICADE_HP, "spr": s, "sh": sh}
	barricades.append(b)
	for cc in _cells_of(r):
		astar.set_point_weight_scale(cc, 30.0)


func barricade_blocking(p: Vector2, rad: float, dir: Vector2):
	for b in barricades:
		var r: Rect2 = b.rect
		var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
		var d := q - p
		if d.length() < rad + 2.5 and (d.length() < 0.01 or d.normalized().dot(dir) > 0.3):
			return b
	return null


func damage_barricade(b: Dictionary, d: float) -> void:
	if not barricades.has(b):
		return
	b.hp -= d
	if b.hp <= 0.0:
		barricades.erase(b)
		b.spr.queue_free()
		b.sh.queue_free()
		for cc in _cells_of(b.rect):
			astar.set_point_weight_scale(cc, 1.0)
		fx.append({"type": "boom", "pos": b.rect.get_center(), "r": 12.0, "t": 0.0, "life": 0.4})
		sfx("hit", b.rect.get_center(), 4.0, 0.55)


# ---------- demo (self-play for testing) ----------

func demo_input() -> Dictionary:
	if not demo_built and hero.wpos.distance_to(Vector2(165, 400)) < 8.0:
		demo_built = true
		place_vertical = false
		_try_place(Vector2(130, 360))
		_try_place(Vector2(170, 360))
	var target := Vector2(165, 400)
	if Engine.get_process_frames() % 300 == 0:
		print("demo t=%d night=%s hp=%d core=%d scrap=%d barricades=%d alive=%d kills=%d" % [time, is_night, hero.hp, core_hp, scrap, barricades.size(), _alive_count(), kills])
	var mv := Vector2.ZERO
	if hero.wpos.distance_to(target) > 6.0:
		mv = (target - hero.wpos).normalized()
	var aim: Vector2 = hero.wpos + Vector2(0, -1)
	var best := 180.0
	for z in zombies:
		if not z.dead and z.wpos.distance_to(hero.wpos) < best:
			best = z.wpos.distance_to(hero.wpos)
			aim = z.wpos
	var close := best < 18.0
	return {"move": mv, "aim": aim, "fire": best < 170.0 and not close and not "--idle" in OS.get_cmdline_user_args(), "run": false,
		"reload": hero.ammo == 0, "melee": close and hero.action == "" and not "--idle" in OS.get_cmdline_user_args(), "interact": false, "heal": hero.hp < 50.0}


# ---------- drawing ----------

func _draw_decals() -> void:
	for d in decals:
		decal_node.draw_rect(Rect2(d[0], Vector2(d[1], d[1])), d[2])


func _equip(w: String) -> bool:
	if w == "shotgun" and not hero.has_shotgun:
		show_msg("No shotgun yet. Search buildings to find one.")
		return false
	if hero.weapon == w:
		return true
	if hero.action == "":
		hero.equip(w)
		sfx("pump" if w == "shotgun" else "click", hero.wpos, -6.0)
		show_msg("Equipped: " + WEAPONS[w][0].capitalize())
		return true
	return false


func _use_meds() -> void:
	if meds > 0 and hero.hp < hero.max_hp:
		meds -= 1
		hero.hp = minf(hero.max_hp, hero.hp + 40.0)


func _update_lock() -> void:
	if not hero_selected or hero.dead:
		lock_target = null
		return
	var valid: bool = lock_target != null and is_instance_valid(lock_target) and not lock_target.dead \
		and lock_target.wpos.distance_to(hero.wpos) < 240.0
	if pad_active and not xhair_parked():
		# crosshair out: lock onto whatever zombie it's over, otherwise aim at the crosshair itself
		lock_target = _nearest_zombie(xhair_world(), 18.0)
		lock_manual = lock_target != null
		return
	if valid and lock_manual:
		return
	lock_manual = false
	lock_target = _nearest_zombie(hero.wpos, 200.0)


func _mouse_on_hero() -> bool:
	# the sprite stands ~26 px tall above its feet; accept clicks on the body, not just the feet
	var m := get_global_mouse_position() - iso(hero.wpos)
	return Rect2(-7, -28, 14, 30).has_point(m)


func _nearest_zombie(p: Vector2, r: float):
	var best = null
	var bd := r
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < bd:
			bd = z.wpos.distance_to(p)
			best = z
	return best


func _draw_fx() -> void:
	if hero_selected and not hero.dead:
		# selection ring at Rook's feet
		var hp := iso(hero.wpos)
		var pulse := 0.75 + 0.25 * sin(time * 5.0)
		fx_node.draw_set_transform(hp, 0.0, Vector2(1, 0.5))
		fx_node.draw_arc(Vector2.ZERO, 10.0, 0, TAU, 24, Color(0.35, 0.95, 0.85, pulse), 1.5)
		fx_node.draw_set_transform(Vector2.ZERO)
		fx_node.draw_colored_polygon(PackedVector2Array([hp + Vector2(-3, -34), hp + Vector2(3, -34), hp + Vector2(0, -30)]), Color(0.35, 0.95, 0.85, pulse))
		if lock_target != null and is_instance_valid(lock_target):
			# red corner brackets on the zombie he's facing
			# crawlers lie low and wide: fit the box to their body
			var low: bool = lock_target.kind == "crawler"
			var zp: Vector2 = iso(lock_target.wpos) + Vector2(0, -5 if low else -12)
			var half := Vector2(12, 7) if low else Vector2(9, 15)
			var col := Color(0.95, 0.3, 0.25, 0.9)
			for sx in [-1, 1]:
				for sy in [-1, 1]:
					var cnr: Vector2 = zp + Vector2(sx * half.x, sy * half.y)
					fx_node.draw_line(cnr, cnr - Vector2(sx * 4, 0), col, 1.5)
					fx_node.draw_line(cnr, cnr - Vector2(0, sy * 4), col, 1.5)
	var xh_idle := Time.get_ticks_msec() - xh_move_ms
	if pad_active and not hero.dead and not xhair_parked() and xh_idle < AIM_SHOW_MS:
		# only while the stick is being used; fades out over the last half second
		var fa := clampf((AIM_SHOW_MS - xh_idle) / 500.0, 0.0, 1.0)
		var xp := iso(hero.wpos) + pad_xhair
		var on := lock_target != null and is_instance_valid(lock_target)
		var xc := Color(0.95, 0.3, 0.25, 0.95 * fa) if on else Color(0.92, 0.95, 0.9, 0.9 * fa)
		fx_node.draw_arc(xp, 6.0, 0, TAU, 24, Color(0, 0, 0, 0.6 * fa), 3.0)
		fx_node.draw_arc(xp, 6.0, 0, TAU, 24, xc, 1.5)
		for dv in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
			fx_node.draw_line(xp + dv * 3.0, xp + dv * 10.0, xc, 1.5)
	if goto_mark != Vector2.INF:
		var gp := iso(goto_mark)
		var r := 5.0 + 1.5 * sin(time * 8.0)
		fx_node.draw_arc(gp, r, 0, TAU, 16, Color(0.95, 0.8, 0.4, 0.85), 1.0)

	var font := ui_font
	for f in fx:
		var k: float = f.t / f.life
		match f.type:
			"tracer":
				fx_node.draw_line(iso(f.a) + Vector2(0, -13), iso(f.b) + Vector2(0, -9), Color(1, 0.9, 0.55, 1.0 - k), 1.0)
			"boom":
				_draw_iso_circle(f.pos, f.r * (0.4 + k), Color(0.65, 0.8, 0.25, 0.55 * (1.0 - k)), true)
			"ring":
				_draw_iso_circle(f.pos, 20.0 + 150.0 * k, Color(1, 0.3, 0.25, 0.7 * (1.0 - k)), false)
			"slash":
				var c := iso(f.pos) + Vector2(0, -8)
				var a := iso(f.dir).angle()
				fx_node.draw_arc(c, 13.0, a - 0.9, a + 0.9, 10, Color(1, 1, 0.9, 0.9 * (1.0 - k)), 1.5)
			"text":
				fx_node.draw_string(font, iso(f.pos) + Vector2(-59, -19 - 10 * k), f.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 8, Color(0, 0, 0, 1.0 - k))
				fx_node.draw_string(font, iso(f.pos) + Vector2(-60, -20 - 10 * k), f.text, HORIZONTAL_ALIGNMENT_CENTER, 120, 8, Color(1, 0.85, 0.4, 1.0 - k))

	if not is_night:
		for l in loot:
			if not l.searched:
				var p := iso(l.pos) + Vector2(0, -10 + 2.0 * sin(time * 3.0))
				fx_node.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)]), Color(1, 0.8, 0.25))
	var spot = loot_near(hero.wpos)
	if spot != null and not game_over:
		var hp := iso(hero.wpos)
		if hero.search_t > 0.0:
			fx_node.draw_rect(Rect2(hp + Vector2(-10, -30), Vector2(20, 3)), Color(0, 0, 0, 0.7))
			fx_node.draw_rect(Rect2(hp + Vector2(-10, -30), Vector2(20 * hero.search_t / 1.5, 3)), Color(1, 0.8, 0.25))

	for z in zombies:
		if not z.dead and (z.wpos.distance_to(hero.wpos) < 75.0 or time - z.last_hit < 4.0):
			_zbar(iso(z.wpos) + Vector2(-8, -17 if z.kind == "crawler" else -31), z.hp / z.max_hp)
	for b in barricades:
		if b.hp < BARRICADE_HP:
			_bar(iso(b.rect.get_center()) + Vector2(-10, -20), b.hp / BARRICADE_HP)
	if core_hp < CORE_MAX:
		_bar(iso(CORE) + Vector2(-12, -22), core_hp / CORE_MAX)

	if place_mode and not game_over:
		var r := _barricade_rect(_place_center(cursor_world()), place_vertical)
		var ok := _can_place(r)
		var pts := PackedVector2Array([iso(r.position), iso(Vector2(r.end.x, r.position.y)), iso(r.end), iso(Vector2(r.position.x, r.end.y))])
		fx_node.draw_colored_polygon(pts, Color(0.3, 1, 0.4, 0.35) if ok else Color(1, 0.3, 0.3, 0.35))



func _text(p: Vector2, s: String, c: Color) -> void:
	fx_node.draw_string(ui_font, p + Vector2(1, 1), s, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, Color(0, 0, 0, 0.9))
	fx_node.draw_string(ui_font, p, s, HORIZONTAL_ALIGNMENT_CENTER, 80, 8, c)


func _zbar(p: Vector2, k: float) -> void:
	fx_node.draw_rect(Rect2(p - Vector2(1, 1), Vector2(18, 4)), Color(0, 0, 0, 0.75))
	var col := Color(0.35, 0.85, 0.3) if k > 0.6 else (Color(0.95, 0.75, 0.2) if k > 0.3 else Color(0.9, 0.2, 0.15))
	fx_node.draw_rect(Rect2(p, Vector2(16 * clampf(k, 0, 1), 2)), col)


func _bar(p: Vector2, k: float) -> void:
	fx_node.draw_rect(Rect2(p, Vector2(24, 3)), Color(0, 0, 0, 0.7))
	fx_node.draw_rect(Rect2(p, Vector2(24 * clampf(k, 0, 1), 3)), Color(0.85, 0.25, 0.2))


func _draw_iso_circle(p: Vector2, r: float, c: Color, filled: bool) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var a := TAU * i / 24.0
		pts.append(iso(p + Vector2(cos(a), sin(a)) * r))
	if filled:
		fx_node.draw_colored_polygon(pts, c)
	else:
		pts.append(pts[0])
		fx_node.draw_polyline(pts, c, 1.5)


# ---------- HUD ----------

func _build_hud() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 5
	add_child(cl)
	hud.ctl = Control.new()
	hud.ctl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl.add_child(hud.ctl)
	hud.ctl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.ctl.draw.connect(_draw_hud)
	hud.msg = _label(cl, 11, Control.PRESET_TOP_WIDE, HORIZONTAL_ALIGNMENT_CENTER, Vector2(8, 80))
	hud.over = _label(cl, 12, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER, Vector2.ZERO)
	hud.over.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud.over.grow_vertical = Control.GROW_DIRECTION_BOTH
	hud.over.visible = false
	Input.set_default_cursor_shape(Input.CURSOR_CROSS)


func _label(parent: Node, size: int, preset: int, align: int, margin: Vector2) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = ui_font
	ls.font_size = px(size)
	ls.shadow_size = 0
	ls.shadow_offset = Vector2(1, 1) * (px(size) / 8)
	ls.shadow_color = Color(0, 0, 0, 0.9)
	l.label_settings = ls
	l.horizontal_alignment = align
	parent.add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	l.offset_left += margin.x
	l.offset_right -= margin.x
	l.offset_top += margin.y
	l.offset_bottom += margin.y
	return l


func _update_hud() -> void:
	# modals own the screen: no messages or game-over text on top of them
	hud.msg.visible = msg_t > 0.0 and not show_help and not inv_open and not game_over
	hud.over.visible = false  # game over is drawn in _draw_game_over
	hud.msg.modulate.a = clampf(msg_t, 0.0, 1.0)
	hud.ctl.queue_redraw()


# --- HUD drawing: two stat panels, context chips, pause and controls modal ---

const C_PANEL := Color(0.06, 0.07, 0.08, 0.84)
const C_EDGE := Color(1, 1, 1, 0.1)
const C_TEXT := Color(0.93, 0.92, 0.89)
const C_MUTE := Color(0.64, 0.67, 0.68)
const C_AMBER := Color(0.85, 0.63, 0.23)
const C_RED := Color(0.85, 0.27, 0.2)
const C_NIGHT := Color(0.55, 0.65, 1.0)
const C_TRACK := Color(1, 1, 1, 0.08)


func _sb(bg: Color, edge: Color, r := 3) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = edge
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)  # square, hard-edged panels to match the pixel art
	sb.anti_aliasing = false
	return sb


func _t(p: Vector2, s: String, size: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	hud.ctl.draw_string(ui_font, p, s, align, w, px(size), c)


func _tw(s: String, size: int) -> float:
	return ui_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px(size)).x


func _hbar(r: Rect2, k: float, c: Color) -> void:
	hud.ctl.draw_rect(r, C_TRACK)
	hud.ctl.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), c)
	hud.ctl.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), 1)), c.lightened(0.3))


func _key(p: Vector2, s: String) -> float:
	var w := maxf(12.0, _tw(s, 7) + 8.0)
	hud.ctl.draw_style_box(_sb(Color(0.2, 0.22, 0.24), Color(1, 1, 1, 0.18), 2), Rect2(p, Vector2(w, 11)))
	hud.ctl.draw_rect(Rect2(p + Vector2(1, 10), Vector2(w - 2, 1)), Color(0, 0, 0, 0.5))
	_t(p + Vector2(0, 8), s, 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
	return w


func _icon(kind: String, p: Vector2) -> void:
	var c: Control = hud.ctl
	match kind:
		"scrap":
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(4, 0), p + Vector2(8, 4), p + Vector2(4, 8), p + Vector2(0, 4)]), C_AMBER)
			c.draw_rect(Rect2(p + Vector2(3, 3), Vector2(2, 2)), C_PANEL)
		"meds":
			c.draw_rect(Rect2(p + Vector2(3, 0), Vector2(2, 8)), C_RED)
			c.draw_rect(Rect2(p + Vector2(0, 3), Vector2(8, 2)), C_RED)
		"ammo":  # three rounds
			for i in 3:
				c.draw_rect(Rect2(p + Vector2(1 + i * 2.5, 2), Vector2(1.5, 6)), C_AMBER)
				c.draw_rect(Rect2(p + Vector2(1 + i * 2.5, 1), Vector2(1.5, 1.5)), Color(0.75, 0.75, 0.72))
		"shells":  # two red shotgun shells with brass bases
			for i in 2:
				c.draw_rect(Rect2(p + Vector2(1.5 + i * 3, 1), Vector2(2, 5)), C_RED)
				c.draw_rect(Rect2(p + Vector2(1.5 + i * 3, 6), Vector2(2, 2)), C_AMBER)
		"shotgun":
			c.draw_rect(Rect2(p + Vector2(0, 3), Vector2(3, 3)), Color(0.5, 0.32, 0.18))
			c.draw_rect(Rect2(p + Vector2(2, 3), Vector2(6, 1.5)), Color(0.7, 0.72, 0.75))
			c.draw_rect(Rect2(p + Vector2(3, 4.5), Vector2(3, 1)), Color(0.45, 0.47, 0.5))
		"crate":
			c.draw_rect(Rect2(p, Vector2(8, 8)), Color(0.55, 0.38, 0.2))
			c.draw_rect(Rect2(p, Vector2(8, 8)), Color(0.3, 0.2, 0.1), false, 1.0)
			c.draw_line(p + Vector2(1, 1), p + Vector2(7, 7), Color(0.3, 0.2, 0.1), 1.0)
		"kills":
			c.draw_circle(p + Vector2(4, 3.5), 3.5, C_TEXT)
			c.draw_rect(Rect2(p + Vector2(2, 6), Vector2(4, 2)), C_TEXT)
			c.draw_rect(Rect2(p + Vector2(2, 2), Vector2(1.5, 1.5)), C_PANEL)
			c.draw_rect(Rect2(p + Vector2(4.5, 2), Vector2(1.5, 1.5)), C_PANEL)


func _draw_peek(vp: Vector2) -> void:
	# standing at a supply spot: a loot window showing what's inside before spending time (and noise) on it
	var spot = loot_near(hero.wpos)
	if spot == null or game_over or inv_open or paused:
		return
	var c: Control = hud.ctl
	var it := loot_items(spot)
	var slots := []
	if it.shotgun:
		slots.append(["shotgun", "", "SHOTGUN", true])
	slots.append(["ammo", "%d" % it.ammo, "AMMO", false])
	if it.shells > 0:
		slots.append(["shells", "%d" % it.shells, "SHELLS", false])
	slots.append(["scrap", "%d" % it.scrap, "SCRAP", false])
	if it.meds > 0:
		slots.append(["meds", "%d" % it.meds, "MEDS", false])
	const SW := 36.0  # slot width
	const SH := 28.0
	const GAP := 4.0
	var W := maxf(164.0, slots.size() * (SW + GAP) - GAP + 20.0)
	var H := 104.0
	var r := Rect2(Vector2(floor((vp.x - W) / 2.0), vp.y - H - 30.0), Vector2(W, H))
	# hard pixel drop shadow, then the panel
	c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.55))
	c.draw_style_box(_sb(C_PANEL, C_EDGE), r)
	c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	# header: crate icon, title, loud tag
	_icon("crate", r.position + Vector2(10, 8))
	_t(r.position + Vector2(22, 16), "SUPPLY CACHE", 7, C_AMBER)
	var tag := Rect2(Vector2(r.end.x - 36, r.position.y + 8), Vector2(26, 10))
	c.draw_rect(tag, Color(0.35, 0.08, 0.06))
	c.draw_rect(tag, C_RED, false, 1.0)
	_t(tag.position + Vector2(0, 8), "LOUD", 6, C_RED, HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
	# item slots: icon at 2x, count in the corner, name underneath
	var sx: float = r.position.x + floor((W - (slots.size() * (SW + GAP) - GAP)) / 2.0)
	var sy := r.position.y + 24.0
	for s in slots:
		var sr := Rect2(Vector2(sx, sy), Vector2(SW, SH))
		c.draw_rect(sr, Color(0.05, 0.06, 0.07))
		c.draw_rect(sr, C_AMBER if s[3] else Color(1, 1, 1, 0.16), false, 1.0)
		c.draw_rect(Rect2(sr.position + Vector2(1, 1), Vector2(SW - 2, 1)), Color(1, 1, 1, 0.06))
		c.draw_set_transform(sr.get_center() - Vector2(8, 10), 0.0, Vector2(2, 2))
		_icon(s[0], Vector2.ZERO)
		c.draw_set_transform(Vector2.ZERO)
		if s[1] != "":
			_t(sr.end - Vector2(_tw(s[1], 7) + 1, 1), s[1], 7, Color(0, 0, 0, 0.9))
			_t(sr.end - Vector2(_tw(s[1], 7) + 2, 2), s[1], 7, C_TEXT)
		_t(Vector2(sx, sy + SH + 9), s[2], 6, C_AMBER if s[3] else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, SW)
		sx += SW + GAP
	# hold-to-loot button that fills as Rook searches
	var b := Rect2(Vector2(r.position.x + 10, r.end.y - 24), Vector2(W - 20, 15))
	c.draw_rect(b, Color(0.2, 0.14, 0.05))
	c.draw_rect(Rect2(b.position, Vector2(b.size.x * clampf(hero.search_t / 1.5, 0, 1), b.size.y)), C_AMBER.darkened(0.25))
	c.draw_rect(b, C_AMBER, false, 1.0)
	var key := "A" if pad_active else "E"
	var lbl := "LOOTING..." if hero.search_t > 0.0 else "HOLD TO LOOT"
	var kw := maxf(12.0, _tw(key, 7) + 8.0)
	var x0 := b.position.x + (b.size.x - kw - 5 - _tw(lbl, 7)) / 2.0
	_key(Vector2(x0, b.position.y + 2), key)
	_t(Vector2(x0 + kw + 5, b.position.y + 11), lbl, 7, C_TEXT if hero.search_t > 0.0 else C_AMBER)


func _draw_hud() -> void:
	var c: Control = hud.ctl
	var vp := c.size
	if pad_test:
		_draw_pad_test(vp)
		return
	if show_help:
		_draw_controls(vp)
		return

	_draw_peek(vp)
	# left: survivor
	var L := Rect2(8, 8, 184, 64)
	c.draw_style_box(_sb(C_PANEL, C_EDGE), L)
	var x := L.position.x + 8
	var y := L.position.y
	_t(Vector2(x, y + 15), "HP", 7, C_MUTE)
	var hk: float = hero.hp / hero.max_hp
	var hc := C_RED if hk > 0.3 or fmod(time, 0.6) < 0.3 else C_RED.lightened(0.4)
	_hbar(Rect2(x + 26, y + 9, 118, 7), hk, hc)
	_t(Vector2(x + 148, y + 16), "%d" % hero.hp, 8, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 20)

	_t(Vector2(x, y + 33), {"pistol": "PISTOL", "shotgun": "SHOTGUN", "bat": "BAT"}[hero.weapon], 6, C_AMBER)
	if hero.weapon == "bat":
		_t(Vector2(x + 44, y + 33), "Bat (silent)", 7, C_TEXT)
	for i in (hero.mag if hero.weapon != "bat" else 0):
		var pr := Rect2(x + 44 + i * (5 if hero.mag > 6 else 9), y + 24, 3 if hero.mag > 6 else 7, 9)
		c.draw_rect(pr, C_AMBER if i < hero.ammo else C_TRACK)
		if i < hero.ammo:
			c.draw_rect(Rect2(pr.position, Vector2(pr.size.x, 2)), C_AMBER.lightened(0.35))
	if hero.action == "reload":
		var rk: float = hero.action_t / 1.2
		c.draw_rect(Rect2(x + 44, y + 34, 58 * rk, 1), C_TEXT)
		_t(Vector2(x + 44, y + 33), "RELOADING", 6, C_TEXT)
	if hero.weapon != "bat":
		_t(Vector2(x + 108, y + 33), "/ %d" % hero.reserve, 8, C_TEXT if hero.reserve > 0 else C_RED)

	var cy := y + 44
	for item in [["scrap", scrap, x], ["meds", meds, x + 58], ["kills", kills, x + 116]]:
		_icon(item[0], Vector2(item[2], cy + 2))
		_t(Vector2(item[2] + 12, cy + 10), str(item[1]), 8, C_TEXT)
		_t(Vector2(item[2] + 12 + _tw(str(item[1]), 8) + 3, cy + 10), item[0], 6, C_MUTE)

	# right: the clock and the base
	var R := Rect2(vp.x - 8 - 164, 8, 164, 64)
	c.draw_style_box(_sb(C_PANEL, C_EDGE), R)
	x = R.position.x + 8
	var pc := C_NIGHT if is_night else C_AMBER
	var h := game_hour()
	_t(Vector2(x, y + 17), ("NIGHT %d" if is_night else "DAY %d") % day, 10, pc)
	_t(Vector2(x, y + 17), "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)], 10, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 148)
	var length := NIGHT_LEN if is_night else DAY_LEN
	var left: float = maxf(0.0, length - phase_t)
	_hbar(Rect2(x, y + 22, 148, 3), phase_t / length, pc)
	_t(Vector2(x, y + 34), ("Dawn in %d:%02d" if is_night else "Night in %d:%02d") % [int(left) / 60, int(left) % 60], 7, C_MUTE)
	if not is_night and left < 20.0:
		_t(Vector2(x, y + 34), "GET TO THE BASE", 7, C_RED, HORIZONTAL_ALIGNMENT_RIGHT, 148)
	_t(Vector2(x, y + 54), "BASE", 7, C_MUTE)
	var bk := core_hp / CORE_MAX
	_hbar(Rect2(x + 28, y + 47, 92, 7), bk, C_AMBER if bk > 0.4 else C_RED)
	_t(Vector2(x + 124, y + 55), "%d%%" % int(bk * 100.0), 8, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 24)

	# bottom chips
	if place_mode and not game_over:
		var s := "BUILD   click: place (%d scrap)   T: rotate   B: exit" % BARRICADE_COST
		var w := _tw(s, 8) + 16
		var r := Rect2((vp.x - w) / 2, vp.y - 26, w, 16)
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.9), C_AMBER), r)
		_t(r.position + Vector2(0, 11), s, 8, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)
	var hp := Vector2(vp.x - 8, vp.y - 20)
	_key(hp - Vector2(_tw("Controls", 7) + 22, 0), "−" if pad_active else "F1")
	_t(hp + Vector2(-_tw("Controls", 7), 8), "Controls", 7, C_MUTE)
	var ix := hp.x - _tw("Controls", 7) - 30 - _tw("Inventory", 7)
	_key(Vector2(ix - 26, hp.y), "LB" if pad_active else "Tab")
	_t(Vector2(ix, hp.y + 8), "Inventory", 7, C_MUTE)
	if inv_open:
		_draw_inventory(vp)

	if paused and not game_over:
		c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.35))
		var r := Rect2((vp.x - 220) / 2, vp.y / 2 - 30, 220, 52)
		c.draw_style_box(_sb(C_PANEL, C_AMBER), r)
		_t(r.position + Vector2(0, 22), "PAUSED", 14, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, 220)
		_t(r.position + Vector2(0, 38), ("+ resume    A or − controls    B back" if pad_active else "Esc / P resume    F1 controls"), 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, 220)
	if game_over and not show_help:
		_draw_game_over(vp)


func _draw_game_over(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var k := clampf((Time.get_ticks_msec() - over_ms) / 600.0, 0.0, 1.0)  # fade in
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.08, 0.0, 0.0, 0.6 * k))
	var W := 300.0
	var H := 150.0
	var r := Rect2(((vp - Vector2(W, H)) / 2.0).floor() + Vector2(0, (1.0 - k) * 10.0), Vector2(W, H))
	c.draw_style_box(_sb(Color(0.07, 0.06, 0.06, 0.97), C_EDGE, 4), r)
	c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(W - 2, 2)), C_RED)
	var base := over_why.begins_with("The generator")
	_t(r.position + Vector2(0, 30), "THE BASE HAS FALLEN" if base else "ROOK IS DOWN", 15, C_RED, HORIZONTAL_ALIGNMENT_CENTER, W)
	_t(r.position + Vector2(0, 44), "The generator was destroyed." if base else "The dead got him.", 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, W)
	# stats
	var stats := [["%d" % (day - 1), "NIGHTS SURVIVED"], ["%d" % kills, "ZOMBIES DOWN"], ["%d" % searches_done, "SUPPLIES FOUND"]]
	for i in 3:
		var sx := r.position.x + 16 + i * (W - 32) / 3.0
		_t(Vector2(sx, r.position.y + 76), stats[i][0], 15, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, (W - 32) / 3.0)
		_t(Vector2(sx, r.position.y + 89), stats[i][1], 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, (W - 32) / 3.0)
	# try again button
	over_btn = Rect2(r.position + Vector2((W - 150) / 2.0, H - 40), Vector2(150, 22))
	var ready := Time.get_ticks_msec() - over_ms > 900
	var hov := over_btn.has_point(c.get_local_mouse_position())
	c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if hov else Color(0.2, 0.14, 0.05, 0.95), C_AMBER if ready else C_EDGE, 3), over_btn)
	var lbl := "TRY AGAIN"
	var key := "A" if pad_active else "Enter"
	var kw := maxf(12.0, _tw(key, 7) + 8.0)
	var tw := _tw(lbl, 8)
	var x0 := over_btn.position.x + (over_btn.size.x - kw - 6 - tw) / 2.0
	_key(Vector2(x0, over_btn.position.y + 5.5), key)
	_t(Vector2(x0 + kw + 6, over_btn.position.y + 15), lbl, 8, C_AMBER if ready else C_MUTE)


const HELP := [
	["MOVE & FIGHT", [[["L-Click"], "Walk there (hold to steer)"], [["Click Rook"], "Select, face nearest zombie"], [["W", "A", "S", "D"], "Move"], [["Shift"], "Run"], [["C"], "Crouch: harder to spot"], [["Z"], "Crawl: hardest to spot"], [["R-Click"], "Attack, equipped weapon"], [["F"], "Quick bat swing"], [["R"], "Reload"]]],
	["SURVIVE", [[["Tab", "I"], "Inventory, switch weapon"], [["1", "2", "3"], "Pistol / shotgun / bat"], [["E"], "Search supplies (hold)"], [["H"], "Use meds"], [["B", "T"], "Build / rotate barricade"], [["Q"], "Flashlight on / off"]]],
	["CAMERA", [[["Mid-drag"], "Pan the map"], [["Swipe"], "Pan (trackpad)"], [["Edge"], "Cursor at edge scrolls"], [["Scroll"], "Zoom"], [["Space"], "Back to Rook"]]],
	["GAME", [[["Esc", "P"], "Pause"], [["N"], "Skip to night"], [["L"], "Lighting: device / game"], [["F11"], "Fullscreen"], [["F1"], "Show / hide this"]]],
]


const WEAPONS := {
	"pistol": ["PISTOL", "Loud. Draws the dead.", "1"],
	"shotgun": ["SHOTGUN", "Wide spread. Very loud.", "2"],
	"bat": ["BAT", "Barbed wire. Silent.", "3"],
}


func _draw_inventory(vp: Vector2) -> void:
	var c: Control = hud.ctl
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.55))
	var W := 398.0
	var H := 176.0
	var o := ((vp - Vector2(W, H)) / 2.0).floor()
	var m := c.get_local_mouse_position()
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 0.97), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(16, 24), "INVENTORY", 13, C_TEXT)
	_t(o + Vector2(16, 24), "Pick a weapon to equip", 7, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 32)
	inv_cards.clear()
	var i := 0
	for id in WEAPONS:
		var r := Rect2(o + Vector2(16 + i * 124, 36), Vector2(118, 78))
		var locked: bool = id == "shotgun" and not hero.has_shotgun
		var on: bool = hero.weapon == id
		var bg := Color(0.25, 0.18, 0.05, 0.95) if on else (Color(0.16, 0.17, 0.18) if r.has_point(m) and not locked else Color(0.11, 0.12, 0.13))
		c.draw_style_box(_sb(bg, C_AMBER if on else C_EDGE, 3), r)
		_key(r.position + Vector2(6, 6), WEAPONS[id][2])
		_t(r.position + Vector2(24, 15), WEAPONS[id][0], 8, C_AMBER if on else (C_MUTE if locked else C_TEXT))
		if on:
			_t(r.position + Vector2(0, 15), "EQUIPPED", 6, C_AMBER, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6)
		if locked:
			_t(r.position + Vector2(0, 44), "?", 16, C_TRACK.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
			_t(r.position + Vector2(6, 62), "Not found yet.", 6, C_MUTE)
			_t(r.position + Vector2(6, 73), "Search buildings", 7, C_TEXT)
		else:
			_weapon_icon(id, r.position + Vector2(r.size.x / 2, 38))
			_t(r.position + Vector2(6, 62), WEAPONS[id][1], 6, C_MUTE)
			var am: Array = hero.ammo_of(id) if id != "bat" else []
			_t(r.position + Vector2(6, 73), ("Ammo %d / %d" % [am[0], am[1]]) if id != "bat" else "Hits hard, short reach", 7, C_TEXT)
		inv_cards.append({"id": id, "rect": r})
		i += 1
	# supplies
	var sy := o.y + 122
	var mr := Rect2(o.x + 16, sy, 180, 22)
	c.draw_style_box(_sb(Color(0.16, 0.17, 0.18) if mr.has_point(m) else Color(0.11, 0.12, 0.13), C_EDGE, 3), mr)
	_icon("meds", mr.position + Vector2(7, 7))
	_t(mr.position + Vector2(20, 15), "Meds x%d" % meds, 8, C_TEXT)
	_t(mr.position + Vector2(0, 15), "click: +40 HP", 6, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, mr.size.x - 6)
	inv_cards.append({"id": "meds", "rect": mr})
	# focus ring for D-pad / stick / arrow-key navigation
	var fr: Rect2 = inv_cards[clampi(inv_sel, 0, 3)].rect.grow(2)
	var fa := 0.6 + 0.4 * sin(time * 6.0)
	c.draw_rect(fr, Color(0.35, 0.95, 0.85, fa), false, 1.0)
	var sr := Rect2(o.x + 202, sy, 180, 22)
	c.draw_style_box(_sb(Color(0.11, 0.12, 0.13), C_EDGE, 3), sr)
	_icon("scrap", sr.position + Vector2(7, 7))
	_t(sr.position + Vector2(20, 15), "Scrap x%d" % scrap, 8, C_TEXT)
	_t(sr.position + Vector2(0, 15), "barricade: %d" % BARRICADE_COST, 6, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, sr.size.x - 6)
	var fx := o.x + 16
	fx += _key(Vector2(fx, o.y + H - 22), "1") + 2
	fx += _key(Vector2(fx, o.y + H - 22), "2") + 2
	fx += _key(Vector2(fx, o.y + H - 22), "3") + 4
	_t(Vector2(fx, o.y + H - 14), "click, or D-pad + A", 7, C_MUTE)
	_t(Vector2(o.x, o.y + H - 14), "Tab / B / Home close   paused", 7, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 16)


# Weapon sprites, one character per pixel (drawn at 2x so they sit on the game's pixel grid).
const WPAL := {"o": Color(0.07, 0.06, 0.06), "h": Color(0.82, 0.84, 0.88), "G": Color(0.56, 0.59, 0.64), "g": Color(0.33, 0.35, 0.4),
	"w": Color(0.36, 0.2, 0.11), "W": Color(0.56, 0.34, 0.18), "L": Color(0.76, 0.52, 0.3), "t": Color(0.2, 0.18, 0.18),
	"T": Color(0.34, 0.31, 0.3), "n": Color(0.75, 0.75, 0.72), "s": Color(0.78, 0.8, 0.82), "S": Color(0.43, 0.45, 0.48), "r": Color(0.62, 0.16, 0.12)}
const WSPR := {
	"pistol": [
		"oooooooooooooooooo..",
		"ohhhhhhhhhhhhhhhhGo.",
		"oGGGgGGgGGgGGGGGGGGo",
		"oggggggggggggggggggo",
		".oooooogggoooooooooo",
		"....owwwo.og.o......",
		"....owLwo..oo.......",
		"...owwLwo...........",
		"...owLwwo...........",
		"..owwwwwo...........",
		"..oooooo............"],
	"shotgun": [
		"...........oooooooooooooooooooooooooo.",
		"ooo........ohhhhhhhhhhhhhhhhhhhhhhhhGo",
		"oWWoo......oGGGGGGGGGGGGGGGGGGGGGGGGGo",
		"oWLWWoooooooggggggooooooooooooooooooo.",
		"oWWLLWWWWWWWgggggoWLWLWLWLWLWo........",
		"oWWWWLLWWWWoggggooWLWLWLWLWLWo........",
		".owwwwwwwooooooo.owwwwwwwwwwwo........",
		"..ooooooo..og....ooooooooooooo........",
		"...........oo........................."],
	"bat": [
		"....................s.s...s.s....s..........",
		"..............s.s....s.....s.ooooo.oooooooo.",
		"...............s....oo.ooooooLLLLLsLLLLLLLLo",
		".oooooooooooooooo.ooLLsLLLLLsLLWWWsWWWWWWWWo",
		"oTtTtTtTtTtwwLLLLsLLLLWsWWWWWsWWWWWsWWWWWWWo",
		"otTtTtTtTtTwwWWWWsWWWWWsWWWWWsWWWWWsWWWWWWWo",
		"oTtTtTtTtTtwwWWWWWSWWWWWSWWWWWSWWWWWSWWWWWWo",
		"otTtTtTtTtTwwwwwwwSwwwWWSWWWWWSWWWWWSWWWWWWo",
		".ooooooooooooooooooowwwwwSwwwwwSWWWWWSWWWWWo",
		"....................sosoooosowwSwwwwwSwwwwwo",
		"..........................s.sooososoooosooo.",
		"......................................s.s..."],
}


func _weapon_icon(id: String, p: Vector2, sc := 2.0) -> void:
	var c: Control = hud.ctl
	var rows: Array = WSPR[id]
	var w := 0
	for row in rows:
		w = maxi(w, row.length())
	var o := (p - Vector2(w, rows.size()) * sc / 2.0).floor()
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			var ch := row[x]
			if ch != ".":
				c.draw_rect(Rect2(o + Vector2(x, y) * sc, Vector2(sc, sc)), WPAL[ch])


const HELP_PAD := [
	["MOVE & FIGHT", [[["L-Stick"], "Move"], [["LT"], "Run"], [["L3"], "Tap crouch, hold crawl"], [["R-Stick"], "Aim; edge scrolls map"], [["RT"], "Attack, equipped weapon"], [["B"], "Quick bat swing"], [["X"], "Reload"]]],
	["SURVIVE", [[["Y"], "Next weapon"], [["Home", "LB"], "Inventory (D-pad + A to pick)"], [["A"], "Search supplies (hold)"], [["D-Up"], "Flashlight on / off"], [["D-Down"], "Use meds"], [["RB", "RT"], "Build / place barricade"], [["D-Left"], "Rotate barricade"]]],
	["CAMERA", [[["R3"], "Crosshair back to Rook"], [["R-Stick"], "Pull back: camera home"], [["Mouse"], "Pan, zoom, edge scroll"]]],
	["GAME", [[["+"], "Pause / restart"], [["B"], "Back: close menu, resume"], [["−"], "Show / hide this"]]],
]


# --- controller tester: a pad diagram where every input lights up as the game receives it ---

const PAD_BTNS := [
	# [button index, label, position from the pad centre, size]
	[JOY_BUTTON_Y, "Y", Vector2(96, -42), 13], [JOY_BUTTON_B, "B", Vector2(116, -24), 13],
	[JOY_BUTTON_A, "A", Vector2(96, -6), 13], [JOY_BUTTON_X, "X", Vector2(76, -24), 13],
	[JOY_BUTTON_DPAD_UP, "^", Vector2(-56, 22), 11], [JOY_BUTTON_DPAD_DOWN, "v", Vector2(-56, 46), 11],
	[JOY_BUTTON_DPAD_LEFT, "<", Vector2(-68, 34), 11], [JOY_BUTTON_DPAD_RIGHT, ">", Vector2(-44, 34), 11],
	[JOY_BUTTON_BACK, "−", Vector2(-24, -38), 11], [JOY_BUTTON_GUIDE, "Home", Vector2(0, -52), 13],
	[JOY_BUTTON_START, "+", Vector2(24, -38), 11],
	[JOY_BUTTON_LEFT_SHOULDER, "LB", Vector2(-100, -78), 0], [JOY_BUTTON_RIGHT_SHOULDER, "RB", Vector2(100, -78), 0],
]


func _pad_input_seen(e: InputEvent) -> void:
	if e is InputEventJoypadButton and e.pressed:
		pad_seen_inputs[e.button_index] = true
	elif e is InputEventJoypadMotion and absf(e.axis_value) > 0.5:
		pad_seen_inputs["axis%d" % e.axis] = true


func _pad_test_click(m: Vector2) -> void:
	if OS.get_environment("DS_PADLOG") != "":
		print("TESTER CLICK at ", m, " close ", pad_test_rects.get("close"), " vib ", pad_test_rects.get("vibrate"))
	if pad_test_rects.get("close", Rect2()).has_point(m):
		pad_test = false
	elif pad_test_rects.get("vibrate", Rect2()).has_point(m):
		for d in Input.get_connected_joypads():
			Input.start_joy_vibration(d, 1.0, 1.0, 0.8)


func _draw_pad_test(vp: Vector2) -> void:
	var c: Control = hud.ctl
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.7))
	var W := 400.0
	var H := 300.0
	var o := ((vp - Vector2(W, H)) / 2.0).floor()
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 0.97), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(16, 24), "CONTROLLER TEST", 13, C_TEXT)
	var pads := Input.get_connected_joypads()
	var pname := Input.get_joy_name(pads[0]) if not pads.is_empty() else "No controller connected"
	_t(o + Vector2(16, 24), pname, 7, C_MUTE if not pads.is_empty() else C_RED, HORIZONTAL_ALIGNMENT_RIGHT, W - 32)
	_t(o + Vector2(16, 38), "Press every button. Bright green = pressed now. Green outline = it works.", 7, C_MUTE)
	_t(o + Vector2(16, 48), "Grey = the game never received it (your Mac or connection drops it).", 7, C_MUTE)
	var dev := pads[0] if not pads.is_empty() else 0
	var ctr := o + Vector2(W / 2, 176)
	# pad body
	var body := PackedVector2Array([ctr + Vector2(-150, -62), ctr + Vector2(150, -62), ctr + Vector2(168, 40), ctr + Vector2(130, 78),
		ctr + Vector2(80, 50), ctr + Vector2(-80, 50), ctr + Vector2(-130, 78), ctr + Vector2(-168, 40)])
	c.draw_colored_polygon(body, Color(0.17, 0.15, 0.26))
	c.draw_polyline(body + PackedVector2Array([body[0]]), Color(1, 1, 1, 0.12), 1.0)
	# triggers
	for t in [[JOY_AXIS_TRIGGER_LEFT, "LT", -100.0], [JOY_AXIS_TRIGGER_RIGHT, "RT", 100.0]]:
		var v := Input.get_joy_axis(dev, t[0])
		var r := Rect2(ctr + Vector2(t[2] - 22, -104), Vector2(44, 9))
		c.draw_rect(r, C_TRACK)
		c.draw_rect(Rect2(r.position, Vector2(44 * clampf(v, 0, 1), 9)), Color(0.35, 0.9, 0.45))
		var seen: bool = pad_seen_inputs.has("axis%d" % t[0])
		c.draw_rect(r, Color(0.35, 0.9, 0.45) if seen else Color(1, 1, 1, 0.2), false, 1.0)
		_t(r.position + Vector2(0, 8), t[1], 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 44)
	# sticks (dot follows the stick; the ring lights on L3 / R3)
	for s in [[JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, JOY_BUTTON_LEFT_STICK, Vector2(-100, -18), "L3"], [JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, JOY_BUTTON_RIGHT_STICK, Vector2(44, 26), "R3"]]:
		var p: Vector2 = ctr + s[3]
		var down := Input.is_joy_button_pressed(dev, s[2])
		var seen: bool = pad_seen_inputs.has(s[2])
		c.draw_circle(p, 17, Color(0.35, 0.9, 0.45) if down else Color(0.09, 0.09, 0.12))
		c.draw_arc(p, 17, 0, TAU, 24, Color(0.35, 0.9, 0.45) if seen else Color(1, 1, 1, 0.2), 1.0)
		var sv := Vector2(Input.get_joy_axis(dev, s[0]), Input.get_joy_axis(dev, s[1]))
		c.draw_circle(p + sv * 10.0, 4, C_TEXT)
		_t(p + Vector2(-20, 30), s[4], 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, 40)
	# buttons
	for b in PAD_BTNS:
		var p: Vector2 = ctr + b[2]
		var down := Input.is_joy_button_pressed(dev, b[0])
		var seen: bool = pad_seen_inputs.has(b[0])
		var fill := Color(0.35, 0.9, 0.45) if down else Color(0.09, 0.09, 0.12)
		var edge := Color(0.35, 0.9, 0.45) if seen else Color(1, 1, 1, 0.25)
		if b[3] == 0:  # bumper
			var r := Rect2(p - Vector2(24, 6), Vector2(48, 12))
			c.draw_rect(r, fill)
			c.draw_rect(r, edge, false, 1.0)
			_t(r.position + Vector2(0, 9), b[1], 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 48)
		else:
			var rad: float = b[3] * 0.62
			c.draw_circle(p, rad, fill)
			c.draw_arc(p, rad, 0, TAU, 20, edge, 1.0)
			_t(p + Vector2(-20, 3), b[1], 6 if b[1].length() > 2 else 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 40)
	# vibration test + close
	pad_test_rects.clear()
	var vr := Rect2(o + Vector2(16, H - 28), Vector2(110, 16))
	c.draw_style_box(_sb(Color(0.11, 0.12, 0.13), C_EDGE, 3), vr)
	_t(vr.position + Vector2(0, 11), "Vibrate: LT + RT / click", 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, vr.size.x)
	pad_test_rects["vibrate"] = vr
	var cr := Rect2(o + Vector2(W - 126, H - 28), Vector2(110, 16))
	c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95), C_AMBER, 3), cr)
	_t(cr.position + Vector2(0, 11), "Close: B / Esc / click", 7, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
	pad_test_rects["close"] = cr


func _draw_controls(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var tab := help_tab if help_tab >= 0 else (1 if pad_active else 0)
	var help: Array = HELP_PAD if tab == 1 else HELP
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.62))
	# height comes from the content, so rows never run into the footer
	const ROW := 15.0
	const HEAD := 13.0
	const GAP := 9.0
	var tallest := 0.0  # size for the taller tab so switching tabs doesn't resize the window
	for hs in [HELP, HELP_PAD]:
		var col_h := [0.0, 0.0]
		for si in hs.size():
			col_h[si / 2] += HEAD + hs[si][1].size() * ROW + (GAP if si % 2 == 0 else 0.0)
		tallest = maxf(tallest, maxf(col_h[0], col_h[1]))
	var W := 440.0
	var H: float = 46.0 + tallest + 34.0
	var o := ((vp - Vector2(W, H)) / 2.0).floor()
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 0.97), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(18, 26), "CONTROLS", 14, C_TEXT)
	# tabs
	help_tabs.clear()
	var tx := o.x + W - 18
	for i in [1, 0]:
		var label: String = ["KEYBOARD & MOUSE", "CONTROLLER"][i]
		var tw := _tw(label, 7) + 16
		tx -= tw
		var r := Rect2(tx, o.y + 13, tw, 16)
		var on: bool = i == tab
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if on else Color(0.11, 0.12, 0.13), C_AMBER if on else C_EDGE, 3), r)
		_t(r.position + Vector2(0, 11), label, 7, C_AMBER if on else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, tw)
		help_tabs.append({"i": i, "rect": r})
		tx -= 4
	c.draw_rect(Rect2(o + Vector2(18, 34), Vector2(W - 36, 1)), C_EDGE)
	var cy := [o.y + 46, o.y + 46]
	for si in help.size():
		var sec: Array = help[si]
		var col := si / 2
		var p := Vector2(o.x + 18 + col * 214, cy[col])
		cy[col] += HEAD + sec[1].size() * ROW + GAP
		_t(p + Vector2(0, 7), sec[0], 7, C_AMBER)
		for ri in sec[1].size():
			var line: Array = sec[1][ri]
			var kx: float = p.x
			var ky: float = p.y + HEAD + ri * ROW
			for ki in line[0].size():
				if ki > 0:
					kx += 2
				kx += _key(Vector2(kx, ky), line[0][ki]) + 1
			_t(Vector2(p.x + 92, ky + 8), line[1], 8, C_TEXT)
	c.draw_rect(Rect2(o + Vector2(18, H - 26), Vector2(W - 36, 1)), C_EDGE)
	if tab == 1:
		help_test_rect = Rect2(o + Vector2(W - 18 - 150, H - 46), Vector2(150, 16))
		var hov := help_test_rect.has_point(c.get_local_mouse_position())
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if hov else Color(0.16, 0.13, 0.06), C_AMBER, 3), help_test_rect)
		_t(help_test_rect.position + Vector2(0, 11), "TEST CONTROLLER  (A / click / F2)", 7, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, 150)
	else:
		help_test_rect = Rect2()
	var fx := o.x + 18
	fx += _key(Vector2(fx, o.y + H - 19), "B" if tab == 1 else "F1") + 4
	_t(Vector2(fx, o.y + H - 11), "close and play. Game paused.   Switch tab: click, Tab, LB / RB or arrows.", 7, C_MUTE)


func _setup_input() -> void:
	var keys := {
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "reload": [KEY_R], "interact": [KEY_E], "heal": [KEY_H], "build": [KEY_B],
		"rotate": [KEY_T], "skip": [KEY_N], "light": [KEY_L], "melee": [KEY_F], "restart": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_R], "fullscreen": [KEY_F11], "flashlight": [KEY_Q], "pause": [KEY_ESCAPE, KEY_P], "help": [KEY_F1], "inventory": [KEY_TAB, KEY_I], "slot1": [KEY_1], "slot2": [KEY_2], "slot3": [KEY_3],
		"crouch": [KEY_C], "crawl": [KEY_Z],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a in [["goto", MOUSE_BUTTON_LEFT], ["fire", MOUSE_BUTTON_RIGHT]]:
		if not InputMap.has_action(a[0]):
			InputMap.add_action(a[0])
		var mb := InputEventMouseButton.new()
		mb.button_index = a[1]
		InputMap.action_add_event(a[0], mb)
	# Controller (8BitDo and other standard pads; Godot maps them to the Xbox layout).
	# Left stick moves, right stick aims, RT attacks, LT runs.
	var pad_buttons := {
		"interact": JOY_BUTTON_A, "melee": JOY_BUTTON_B, "reload": JOY_BUTTON_X, "next_weapon": JOY_BUTTON_Y,
		"inventory": JOY_BUTTON_LEFT_SHOULDER, "inventory_home": JOY_BUTTON_GUIDE, "build": JOY_BUTTON_RIGHT_SHOULDER, "build_alt": JOY_BUTTON_DPAD_RIGHT,
		"back": JOY_BUTTON_B, "stance_pad": JOY_BUTTON_LEFT_STICK,
		"flashlight": JOY_BUTTON_DPAD_UP, "heal": JOY_BUTTON_DPAD_DOWN, "rotate": JOY_BUTTON_DPAD_LEFT,
		"pause": JOY_BUTTON_START, "help": JOY_BUTTON_BACK, "restart": JOY_BUTTON_START,
	}
	for a in pad_buttons:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad_buttons[a]
		InputMap.action_add_event(a, jb)
	# menu navigation: D-pad, left stick, arrow keys; confirm with A / Enter / E
	var nav := {"nav_left": [JOY_BUTTON_DPAD_LEFT, KEY_LEFT, KEY_A, JOY_AXIS_LEFT_X, -1.0], "nav_right": [JOY_BUTTON_DPAD_RIGHT, KEY_RIGHT, KEY_D, JOY_AXIS_LEFT_X, 1.0],
		"nav_up": [JOY_BUTTON_DPAD_UP, KEY_UP, KEY_W, JOY_AXIS_LEFT_Y, -1.0], "nav_down": [JOY_BUTTON_DPAD_DOWN, KEY_DOWN, KEY_S, JOY_AXIS_LEFT_Y, 1.0]}
	if InputMap.has_action("nav_ok"):
		return  # restart reloads the scene; the actions are already set up
	for a in nav:
		InputMap.add_action(a, 0.5)
		var jb := InputEventJoypadButton.new()
		jb.button_index = nav[a][0]
		InputMap.action_add_event(a, jb)
		for k in [nav[a][1], nav[a][2]]:
			var ke := InputEventKey.new()
			ke.physical_keycode = k
			InputMap.action_add_event(a, ke)
		var jm := InputEventJoypadMotion.new()
		jm.axis = nav[a][3]
		jm.axis_value = nav[a][4]
		InputMap.action_add_event(a, jm)
	InputMap.add_action("nav_ok")
	for ev in [JOY_BUTTON_A, KEY_ENTER, KEY_E]:
		var e2: InputEvent
		if ev == JOY_BUTTON_A:
			e2 = InputEventJoypadButton.new()
			e2.button_index = ev
		else:
			e2 = InputEventKey.new()
			e2.physical_keycode = ev
		InputMap.action_add_event("nav_ok", e2)
	var pad_axes := [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0],
		["down", JOY_AXIS_LEFT_Y, 1.0], ["fire", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["run", JOY_AXIS_TRIGGER_LEFT, 1.0]]
	for a in pad_axes:
		var jm := InputEventJoypadMotion.new()
		jm.axis = a[1]
		jm.axis_value = a[2]
		InputMap.action_add_event(a[0], jm)
		InputMap.action_set_deadzone(a[0], 0.25)


func _input(e: InputEvent) -> void:
	# remember which device was used last, so aim, placement and on-screen hints follow it
	_pad_input_seen(e)
	if e is InputEventMouseMotion:
		mouse_move_ms = Time.get_ticks_msec()
	if e is InputEventJoypadButton and e.pressed and OS.get_environment("DS_PADLOG") != "":
		print("PAD BUTTON ", e.button_index, " tester=", pad_test, " help=", show_help)  # diagnostics: which buttons the OS passes through
	if e is InputEventKey and e.pressed and not e.echo and e.physical_keycode == KEY_F2:
		pad_test = not pad_test
		get_viewport().set_input_as_handled()
		return
	if pad_test:
		# the tester eats every input so pressing buttons doesn't play the game underneath
		if e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
			pad_test = false
		elif e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_B and pad_b_hold == 0.0:
			pad_b_hold = 0.001
		get_viewport().set_input_as_handled()
		return
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		pad_active = true
		if not pad_seen:
			pad_seen = true
			hero_selected = true  # controller players get lock-on by default; R3 toggles it
	elif e is InputEventMouseButton or e is InputEventKey or (e is InputEventMouseMotion and e.relative.length() > 3.0):
		pad_active = false




func cursor_world() -> Vector2:
	# where the player is pointing: the mouse, or with a controller a spot just in front of Rook
	if pad_active:
		return hero.wpos + hero.aim * 26.0 if xhair_parked() else xhair_world()
	return mouse_world()
