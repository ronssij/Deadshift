extends Node2D
# Deadshift prototype: scavenge the town by day, hold the walled base by night.
# World logic runs top-down in world units; everything is drawn isometric via iso().
# Run with `-- --demo` for a self-playing night used to check the build.

const SQ := 1.4142136
var WS := 1.0  # screen pixels per world unit in the town art (map.json "scale"); world units themselves never change
const CELL := 8.0
const GATE_DOORS := [Vector2(111.5, 360), Vector2(188.5, 360)]  # base gate doors, standing open on the gateway's edges (lookdev place(gate()))
const BASE_OFS := Vector2(810, 480)  # the base sits in the block beside the city-centre crossroads (lookdev BASE_OFS)
const CORE := Vector2(252, 500) + BASE_OFS
const CORE_MAX := 500.0
# Difficulty, picked when a slot starts and switched from the pause menu (quests.diff). Normal is the plain game; the others multiply:
# dmg: hits on Rook and barricades; core: hits on the generator; count: zombies by day, at night and in buildings;
# sense: how far they see and hear; loot: rounds, scrap, shells and the chance of meds
const DIFF := {
	"easy": {"dmg": 0.6, "core": 0.6, "count": 0.7, "sense": 0.8, "loot": 1.4},
	"normal": {"dmg": 1.0, "core": 1.0, "count": 1.0, "sense": 1.0, "loot": 1.0},
	"hard": {"dmg": 1.4, "core": 1.3, "count": 1.3, "sense": 1.2, "loot": 0.7}}
const DIFF_TEXT := {"easy": "Fewer, weaker dead. More supplies.", "normal": "The game as it's meant to be.", "hard": "More dead, sharper senses, less to find."}
const CORE_APPROACH := Vector2(236, 486) + BASE_OFS
const DAY_LEN := 960.0  # 16 min
const NIGHT_LEN := 240.0  # 4 min
const SKIP_LEN := 300.0  # how long before night the player can jump to nightfall
const SKIP_HOLD := 0.8  # seconds the key is held for it
var skip_t := 0.0  # how long it has been held
# what build mode can place. Spike strips have no health: they wear out by hits
const BUILDS := {
	"wood": {"name": "Barricade", "cost": 10, "hp": 150.0},
	"steel": {"name": "Steel barricade", "cost": 25, "hp": 400.0},
	"spikes": {"name": "Spike strip", "cost": 20},
}
const UPGRADE_NAMES := {"vest2": "plated vest", "steel": "steel barricade", "spikes": "spike strip", "flood": "floodlight"}
# quest points that open an upgrade for good; points are never spent
const UNLOCK := {"vest2": 25, "steel": 50, "spikes": 100, "flood": 200}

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
var panel := ""  # an open choice box: "bench" (the workbench), "loot" or "folk" (somebody at the base); the world stands still behind it
var pad_active := false
var inv_sel := 0  # focused card in the inventory: pistol, shotgun, bat, meds
var help_tab := -1  # -1: follow the last device used; 0 keyboard & mouse; 1 controller; 2 touch
var help_tabs: Array = []
var searches_done := 0
var inv_cards: Array = []
var portrait_box := Rect2()  # Rook's pixels in the idle cell, for the inventory portrait
var goto_mark := Vector2.INF
var goto_t := 0.0
var hero_selected := true  # selected from the start on keyboard and mouse too; clicking Rook (or R3) toggles it
const LOCK_RANGE := 70.0  # how close a zombie must be before Rook turns to it by himself
var lock_target = null  # zombie Rook auto-faces while selected
var lock_manual := false  # target picked with a right-stick flick: keep it until it dies or gets away
var pad_seen := false
var touch := preload("res://scripts/touch.gd").new()  # fingers on the screen: stick and buttons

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
var quests := Quests.new()  # this slot's quest chain (scripts/quests.gd); kept in user://quests<slot>.json, survives death
var minimap_on := true  # M / Share toggles it; kept in the profile
var quest_fail := false  # a task failed with Rook alive: the player picks load last save or restart quest
var is_night := false
var phase_t := 0.0
var core_hp := CORE_MAX
var scrap := 30
var meds := 1
var kills := 0
var spawn_left := 0
var spawn_total := 0
var spawn_cd := 0.0
var game_over := false
var over_why := ""
var over_ms := 0  # restart input is ignored for a moment so a held trigger doesn't skip the screen
var over_btn := Rect2()
var place_mode := false
var place_vertical := false
var place_kind := "wood"  # a BUILDS id
var msg_t := 0.0
var demo := false
var demo_built := false


func _ready() -> void:
	demo = "--demo" in OS.get_cmdline_user_args()
	# the home page opens the game; "Try again" after a death skips it
	home = not demo and OS.get_cmdline_user_args().is_empty() and not Engine.has_meta("ds_skip_home")
	Engine.remove_meta("ds_skip_home")
	var restore := Engine.has_meta("ds_load_save")
	Engine.remove_meta("ds_load_save")
	if restore:
		home = false
	_load_profile()
	_load_slots()
	# the intro plays once per launch, before the first home page; the music plays on every home page
	intro = home and not Engine.has_meta("ds_intro_done")
	Engine.set_meta("ds_intro_done", true)
	if not demo:
		_check_update()
		var again := Timer.new()
		again.wait_time = 60.0
		again.autostart = true
		again.timeout.connect(_check_update)
		add_child(again)
	if home and Engine.has_meta("ds_update_open"):
		_update_open()
	Engine.remove_meta("ds_update_open")
	if not demo:
		_start_music(MUSIC_HOME_DB if home else MUSIC_GAME_DB)
	show_help = false  # Controls page only on request (F1 / −); the corner hint says how to open it
	_setup_input()
	char_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/chars/meta.json"))

	var g := Sprite2D.new()
	g.texture = tex("res://assets/ground.png")
	g.centered = false
	map_info = JSON.parse_string(FileAccess.get_file_as_string("res://assets/map.json"))
	town_id = int(map_info.get("town", 1))
	WS = float(map_info.get("scale", 1.0))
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
	_build_fog()
	_build_edge_fog()
	ambient = CanvasModulate.new()
	add_child(ambient)
	ghost_layer = CanvasLayer.new()  # own layer so night darkness doesn't dim the silhouettes
	ghost_layer.layer = 1
	ghost_layer.follow_viewport_enabled = true
	add_child(ghost_layer)

	_build_props()
	town_loot_n = loot.size()
	for l in loot:
		if l.kind in InteriorScript.KINDS:
			l["door"] = true  # supplies of these places are inside: E at the spot walks in
	_build_grid()

	hero = HeroScript.new()
	hero.main = self
	hero.wpos = Vector2(165, 440) + BASE_OFS
	world_node.add_child(hero)
	hero.init()
	folk.setup(self)
	cam = Camera2D.new()
	cam.limit_left = -int(map_info.ox)
	cam.limit_top = -int(map_info.oy)
	cam.limit_right = int(map_info.w - map_info.ox)
	cam.limit_bottom = int(map_info.h - map_info.oy)
	cam_smooth = iso(hero.wpos)  # smoothing is done by hand in _update_camera
	cam.position = cam_smooth
	add_child(cam)

	_build_hud()
	touch.setup(self)
	get_tree().quit_on_go_back = false  # the phone's Back button works like Esc instead
	for i in 8:
		spawn_zombie(_spawn_point_day(), "walker")
	show_msg("Day 1. Scavenge the town, then get back to the base before dark.")
	if not demo and not home:
		_quest_begin()  # before load_game, which puts the quest back to the step the save had
	if restore and save_info != null:
		load_game()
	if "--ghosttest" in OS.get_cmdline_user_args():  # check: hero behind shop, zombie behind car
		hero.wpos = Vector2(OS.get_environment("GX").to_float(), OS.get_environment("GY").to_float()) if OS.get_environment("GX") != "" else Vector2(100, 90)
		spawn_zombie(Vector2(205, 80), "walker")
		zombies[-1].think = 99.0
		if OS.get_environment("CAMZ") != "":
			cam.zoom = Vector2.ONE * OS.get_environment("CAMZ").to_float()
	if demo:
		phase_t = DAY_LEN - 4.0


func _layer(z: int) -> Node2D:
	var n := Node2D.new()
	n.z_index = z
	add_child(n)
	return n


var occluders: Array = []  # {rect: screen Rect2, key: draw order, img: Image}
var thin_props: Array = []  # long thin props (walls, fences, gate doors): {r: world footprint, sy: their draw-order y, x: runs along x}


# Draw order for a character. Props sort by their middle, so next to a long wall's end a character on the far
# side would draw over it. Near a wall or fence, sort just behind or in front of it by which side they are on.
func sort_y(w: Vector2) -> float:
	var y := iso(w).y
	for t in thin_props:
		var r: Rect2 = t.r
		var along: float = w.x if t.x else w.y
		var across: float = w.y if t.x else w.x
		var lo: float = r.position.x if t.x else r.position.y
		var hi: float = r.end.x if t.x else r.end.y
		var mid: float = r.get_center().y if t.x else r.get_center().x
		if along < lo - 3.0 or along > hi + 3.0 or absf(across - mid) > 14.0:
			continue
		y = minf(y, t.sy - 0.5) if across < mid else maxf(y, t.sy + 0.5)
	return y

var _ghost_mats := {}
var ghost_layer: CanvasLayer
var cam: Camera2D
var cam_offset := Vector2.ZERO
var shake := 0.0
var cam_smooth := Vector2.ZERO  # smoothed camera centre
var cam_goal := Vector2.ZERO
var pad_xhair := Vector2.ZERO  # controller crosshair, screen-space offset from Rook (world-iso units)
var xh_move_ms := -100000  # last time the right stick moved
var mouse_move_ms := 0  # last time the mouse moved
const AIM_SHOW_MS := 2500  # crosshair / cursor hide after this long untouched
const XH_HOME := 10.0  # crosshair this close to Rook counts as parked: auto lock-on, camera drifts home
var cam_drag := false


var click_block := true  # the button went down in a menu (or before this scene loaded): no walking or building until it is let go
var melee_block := false  # set when B closes a menu; cleared once B is let go


func _unhandled_input(e: InputEvent) -> void:
	if home or paused or show_help or inv_open or panel != "" or game_over:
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
	# follow smoothly at full screen resolution: no pixel snapping, which made the map move in
	# uneven whole-pixel jumps (about 5.6 screen px each) at crouch and crawl speeds
	cam_goal = target
	cam_smooth = cam_smooth.lerp(target, 1.0 - exp(-8.0 * delta))
	cam.position = cam_smooth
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
	elif place_mode:
		pass  # building: the spot stays where the stick left it
	elif Time.get_ticks_msec() - xh_move_ms > AIM_SHOW_MS:
		pad_xhair = Vector2.ZERO  # left alone until it faded: park it so auto lock-on comes back (camera stays put)
	elif pad_xhair.length() < XH_HOME * 1.8:  # released near Rook: snap home
		pad_xhair = Vector2.ZERO
		cam_offset = cam_offset.lerp(Vector2.ZERO, minf(1.0, delta * 4.0))  # parked: camera eases back to Rook
	# keep it on screen; whatever would go past the edge moves the camera instead
	var margin := 18.0 / z
	var half := vp / (2.0 * z)
	var rel := iso(hero.wpos) + pad_xhair - cam_goal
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
	var p: Vector2 = iso(a.wpos)
	var key: float = (a.position.y - iso(Vector2.ZERO).y) / iso(Vector2(1, 1)).y * 2.0  # the nudged draw order, as x + y
	var body := Rect2(p + Vector2(-4, -21), Vector2(8, 19))
	for o in occluders:
		if o.key <= key or not o.rect.intersects(body):
			continue
		# a grid over the whole body, so a prop covering only his side, or chain-link with holes, still counts
		for dx in [-3, 0, 3]:
			for dy in [-3, -7, -11, -15, -19]:
				var q := Vector2i(p + Vector2(dx, dy) - o.rect.position)
				if q.x >= 0 and q.y >= 0 and q.x < o.img.get_width() and q.y < o.img.get_height() and o.img.get_pixel(q.x, q.y).a > 0.5:
					return true
	return false


# ---------- fog of war ----------
# Far parts of the map sit under drifting haze: thick where Rook has never been, thinner where he has
# explored. Zombies out in the fog are hidden. The fog closes in at night.
const FOG_ON := false  # off for now, see BACKLOG.md
const FOG_CELL := 8.0
const FOG_SEE := 150.0  # explored radius around Rook
var fog_rect: ColorRect
var fog_mat: ShaderMaterial
var fog_img: Image
var fog_tex: ImageTexture
var fog_cell := Vector2i(-9999, -9999)
var fog_outer := 250.0


func _build_fog() -> void:
	if not FOG_ON:
		return
	var node := _layer(9)  # above the world, below tracers and the crosshair
	fog_rect = ColorRect.new()
	fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fog_rect.light_mask = 0  # street lamps and the flashlight don't light the fog itself
	node.add_child(fog_rect)
	fog_mat = ShaderMaterial.new()
	fog_mat.shader = load("res://scripts/fog.gdshader")
	fog_rect.material = fog_mat
	var n := int(ceil((map_info.gmax - map_info.gmin) / FOG_CELL))
	fog_img = Image.create(n, n, false, Image.FORMAT_L8)
	fog_tex = ImageTexture.create_from_image(fog_img)
	fog_mat.set_shader_parameter("explored", fog_tex)
	fog_mat.set_shader_parameter("gmin", float(map_info.gmin))
	fog_mat.set_shader_parameter("ws", WS)
	fog_mat.set_shader_parameter("gsize", n * FOG_CELL)


func _update_fog(delta: float) -> void:
	if not FOG_ON:
		return
	var c := Vector2i(((hero.wpos - Vector2(GMIN, GMIN)) / FOG_CELL).floor())
	if c != fog_cell:
		fog_cell = c
		var r := int(FOG_SEE / FOG_CELL)
		var n := fog_img.get_width()
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var p := c + Vector2i(dx, dy)
				if dx * dx + dy * dy <= r * r and p.x >= 0 and p.y >= 0 and p.x < n and p.y < n:
					fog_img.set_pixel(p.x, p.y, Color.WHITE)
		fog_tex.update(fog_img)
	# smaller clear circle at night
	var want := 190.0 if is_night else 250.0
	fog_outer = lerpf(fog_outer, want, minf(1.0, delta * 0.5))
	fog_mat.set_shader_parameter("outer", fog_outer)
	fog_mat.set_shader_parameter("inner", fog_outer - 110.0)
	fog_mat.set_shader_parameter("hero_w", hero.wpos)
	fog_mat.set_shader_parameter("t", time)
	fog_mat.set_shader_parameter("tint", ambient.color)  # fog darkens with the day/night light like the town
	var half := get_viewport_rect().size / (2.0 * cam.zoom.x) + Vector2(40, 40)
	fog_rect.position = cam.get_screen_center_position() - half
	fog_rect.size = half * 2.0


# ---------- edge haze ----------
# A wall of dust where the town ends hides the map edge and the dead ends of the roads.
# Rook and the dead can't walk out past the edge. Loot sits right up to it, so the limit is tight.
const EDGE_WALK := 8.0  # nobody walks closer than this to the map edge
const EDGE_FOG := 230.0  # haze starts this far in, solid just past the edge
var edge_rect: ColorRect
var edge_mat: ShaderMaterial


func _build_edge_fog() -> void:
	var node := _layer(9)
	edge_rect = ColorRect.new()
	edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	edge_rect.light_mask = 0
	node.add_child(edge_rect)
	edge_mat = ShaderMaterial.new()
	edge_mat.shader = load("res://scripts/edge_fog.gdshader")
	edge_mat.set_shader_parameter("map_size", float(map_info.map))
	edge_mat.set_shader_parameter("ws", WS)
	edge_mat.set_shader_parameter("depth", EDGE_FOG)
	edge_rect.material = edge_mat


func _update_edge_fog() -> void:
	edge_mat.set_shader_parameter("t", time)
	edge_mat.set_shader_parameter("tint", ambient.color)
	var half := get_viewport_rect().size / (2.0 * cam.zoom.x) + Vector2(40, 40)
	edge_rect.position = cam.get_screen_center_position() - half
	edge_rect.size = half * 2.0


func walk_clamp(p: Vector2) -> Vector2:
	if interior != null and interior.bounds.grow(80.0).has_point(p):
		var b: Rect2 = interior.bounds
		return p.clamp(b.position, b.end + Vector2(0, 10))
	return p.clamp(Vector2(EDGE_WALK, EDGE_WALK), Vector2(map_info.map - EDGE_WALK, map_info.map - EDGE_WALK))


func fog_seen(p: Vector2) -> bool:
	if not FOG_ON:
		return true
	var c := Vector2i(((p - Vector2(GMIN, GMIN)) / FOG_CELL).floor())
	var n := fog_img.get_width()
	return c.x >= 0 and c.y >= 0 and c.x < n and c.y < n and fog_img.get_pixel(c.x, c.y).r > 0.5


func in_fog(p: Vector2) -> bool:
	if not FOG_ON:
		return false
	return p.distance_to(hero.wpos) > fog_outer - 20.0


func _update_ghosts() -> void:
	hero.ghost.visible = not hero.dead and _occluded(hero)
	for p in folk.people:
		p.visible = p.state != "out" and not in_fog(p.wpos)
		p.ghost.visible = p.visible and _occluded(p)
	for z in zombies:
		z.visible = not in_fog(z.wpos)
		z.ghost.visible = z.visible and not z.dead and _occluded(z)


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
	p.bus = "Sfx"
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
	return Vector2((w.x - w.y) / SQ, (w.x + w.y) / (2.0 * SQ)) * WS


func to_world(s: Vector2) -> Vector2:
	s /= WS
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
		if p.get("bike", 0) > 0:
			_add_bike(w, Vector2(0, 1) if p.bike == 2 else Vector2(1, 0))
			continue
		var s := _prop_sprite("res://assets/props/p%d.png" % i, Vector2(p.ax, p.ay), w)
		s.light_mask = 2
		world_node.add_child(s)
		_add_occluder(p, w)
		var fw: float = p.fp[2] - p.fp[0]
		var fd: float = p.fp[3] - p.fp[1]
		if p.h >= 8 and maxf(fw, fd) > 16.0 and minf(fw, fd) <= 6.0:
			thin_props.append({"r": Rect2(w + Vector2(p.fp[0], p.fp[1]), Vector2(fw, fd)), "sy": s.position.y, "x": fw > fd})
		var area: float = (p.fp[2] - p.fp[0]) * (p.fp[3] - p.fp[1])
		if p.h >= 14 and not (area < 40.0 and p.h > 45.0):  # skip lamp and traffic-light poles
			var img: Image = s.texture.get_image()
			occluders.append({"rect": Rect2(s.position - Vector2(p.ax, p.ay), img.get_size()), "key": w.x + w.y, "img": img})
		var sh := _prop_sprite("res://assets/props/p%d_sh.png" % i, Vector2(p.ax, p.ay), w)
		shadow_node.add_child(sh)
		if p.h >= 8 and p.fp[0] < p.fp[2]:
			rects.append(Rect2(w.x + p.fp[0], w.y + p.fp[1], p.fp[2] - p.fp[0], p.fp[3] - p.fp[1]))
			if p.h >= BUILDING_H and area >= BUILDING_AREA:
				building_rects.append(rects[-1])
		if p.loot != null:
			loot.append({"pos": Vector2(p.loot[0], p.loot[1]), "searched": false, "kind": str(p.get("lk", "")) if p.get("lk") != null else ""})
		if p.lamp:
			_add_light(iso(w + Vector2(p.lo[0], p.lo[1])), 64.0, Color(1, 0.84, 0.6), 0.9, "lamp")
		if p.fire:
			_add_light(iso(w), 84.0, Color(1, 0.6, 0.3), 1.1, "fire")
		if p.win != null:
			for wv in p.win:
				_add_light(iso(w + Vector2(wv[0], wv[1])) - Vector2(0, wv[2] * 0.866 * WS), 20.0, Color(1, 0.75, 0.45), 0.9, "win")
		if w in BURNING:
			_set_on_fire(s, p, w)


# ---------- burning buildings and cars ----------
# Props that are on fire, by their spot in the town. The buildings hold no supplies and no quest goes there.
const BURNING: Array[Vector2] = [
	Vector2(829, 629), Vector2(1432, 909), Vector2(569, 1332), Vector2(1685, 632), Vector2(508, 1891), Vector2(836, 2139),  # buildings
	Vector2(760, 1020), Vector2(640, 262), Vector2(350, 640), Vector2(1140, 1290), Vector2(1400, 1100),  # cars
]
var burning: Array = []  # the burning sprites
var flame_mat: ShaderMaterial
var smoke_mat: ShaderMaterial
var char_mat: ShaderMaterial


func _set_on_fire(s: Sprite2D, p: Dictionary, w: Vector2) -> void:
	if flame_mat == null:
		flame_mat = _shader_mat("flame")
		smoke_mat = _shader_mat("smoke")
		char_mat = _shader_mat("char")
	var img := s.texture.get_image()
	var big: bool = p.h >= BUILDING_H
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(w)
	s.material = char_mat
	# along the roof (or the car's top): each flame stands on the first solid pixel of its column, a little way in
	var flames: Array[Rect2] = []
	var n := 6 if big else 3
	for i in n:
		var x := int(img.get_width() * (0.2 + 0.6 * (i + 0.5) / n))
		var top := 0
		while top < img.get_height() - 1 and img.get_pixel(x, top).a < 0.5:
			top += 1
		var sz := Vector2(rng.randi_range(18, 28), rng.randi_range(30, 48)) if big else Vector2(rng.randi_range(14, 18), rng.randi_range(18, 28))
		flames.append(Rect2(Vector2(x - sz.x / 2.0, top + (14.0 if big else 8.0) - sz.y).floor() + s.offset, sz))
	# and out of the two walls we see
	if big:
		for i in 4:
			var k := rng.randf_range(0.2, 0.8)
			var at := Vector2(lerpf(p.fp[0], p.fp[2], k), p.fp[3]) if i % 2 == 0 else Vector2(p.fp[2], lerpf(p.fp[1], p.fp[3], k))
			var sz := Vector2(rng.randi_range(9, 13), rng.randi_range(16, 24))
			flames.append(Rect2((iso(at) - Vector2(sz.x / 2.0, minf(p.h, 60.0) * rng.randf_range(0.25, 0.7) * 0.866 * WS + sz.y)).floor(), sz))
	var smoke := Vector2(170, 240) if big else Vector2(90, 150)
	var mid: Rect2 = flames[n / 2]
	_fire_quads(s, smoke_mat, [Rect2((Vector2(mid.get_center().x - smoke.x * 0.3, mid.end.y - 6.0 - smoke.y)).floor(), smoke)], rng)
	_fire_quads(s, flame_mat, flames, rng)
	_add_light(iso(w + Vector2(p.fp[2], p.fp[3]) * 0.8), 120.0 if big else 70.0, Color(1, 0.55, 0.25), 1.2, "fire")
	burning.append(s)


func _shader_mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/%s.gdshader" % file)
	return m


# Rectangles the shader paints fire or smoke on. Drawn once; only the shader's clock moves.
func _fire_quads(parent: Node2D, mat: ShaderMaterial, quads: Array, rng: RandomNumberGenerator) -> void:
	var white := GradientTexture2D.new()  # gives the rectangles their 0..1 coordinates
	white.width = 4
	white.height = 4
	var q := Node2D.new()
	q.material = mat
	q.light_mask = 0
	var cols: Array[Color] = []
	for r in quads:
		cols.append(Color(rng.randf(), r.size.x / 255.0, r.size.y / 255.0))
	q.draw.connect(func():
		for i in quads.size():
			q.draw_texture_rect(white, quads[i], false, cols[i]))
	parent.add_child(q)


# ---------- bikes ----------
var bikes: Array = []  # {pos, facing, spr}
var ride_hint_until := 0.0


func _add_bike(p: Vector2, dir: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = tex("res://assets/chars/bike.png")
	s.region_enabled = true
	s.offset = Vector2(char_meta.cell[0] / 2.0 - char_meta.anchor[0], char_meta.cell[1] / 2.0 - char_meta.anchor[1])
	s.light_mask = 2
	world_node.add_child(s)
	var b := {"pos": p, "facing": posmod(roundi((dir.angle() - PI / 4) / (PI / 4)), 8), "spr": s}
	_place_bike(b)
	bikes.append(b)


func _place_bike(b: Dictionary) -> void:
	b.spr.position = iso(b.pos)
	b.spr.region_rect = Rect2(0, b.facing * char_meta.cell[1], char_meta.cell[0], char_meta.cell[1])


func bike_near(p: Vector2):
	for b in bikes:
		if b.spr.visible and b.pos.distance_to(p) < 16.0:
			return b
	return null


func mount(b: Dictionary) -> void:
	hero.riding = b
	hero.wpos = push_out(b.pos, hero.radius)
	hero.facing = b.facing
	b.spr.visible = false
	ride_hint_until = time + 3.0
	sfx("click", b.pos, -10.0)


func dismount() -> void:
	var b: Dictionary = hero.riding
	hero.riding = null
	b.pos = hero.wpos
	b.facing = hero.facing
	_place_bike(b)
	b.spr.visible = true
	hero.wpos = push_out(hero.wpos + Vector2.from_angle(PI / 4 + hero.facing * PI / 4).orthogonal() * 7.0, hero.radius)


# ---------- home page, save and load ----------
# One save slot. It is written at dawn, when pausing and when the window closes, and deleted when the run ends.
const SLOTS := 3
var slot := 1  # the slot this run saves to
var slots: Array = []  # each slot's saved run (Dictionary) or null
var home_del := 0  # slot waiting for "delete?" confirmation, 0 = none


func _slot_path(i: int) -> String:
	return "user://save%d.json" % i


func _load_slots() -> void:
	# the old single save becomes slot 1
	if FileAccess.file_exists("user://save.json") and not FileAccess.file_exists(_slot_path(1)):
		DirAccess.rename_absolute("user://save.json", _slot_path(1))
	slots.clear()
	for i in range(1, SLOTS + 1):
		slots.append(JSON.parse_string(FileAccess.get_file_as_string(_slot_path(i))) if FileAccess.file_exists(_slot_path(i)) else null)
	slot = Engine.get_meta("ds_slot", 1)
	save_info = slots[slot - 1]


func _home_delete_request() -> void:
	var it: String = _home_items()[clampi(home_sel, 0, _home_items().size() - 1)]
	if it.begins_with("slot") and (slots[int(it.right(1)) - 1] != null or FileAccess.file_exists(_quest_path(int(it.right(1))))):
		home_del = int(it.right(1))
		home_sel = 1  # "No" first
const PROFILE_PATH := "user://profile.cfg"
var home := false
var home_new := 0  # empty slot waiting for its difficulty, 0 = none
var new_diff := "normal"
var home_sel := 0
var home_edit := false  # typing the name
var home_edit_ms := 0
var home_rows: Array = []  # [rect, item] for mouse clicks
var player_name := "Rook"
var save_info = null  # the saved run (Dictionary) or null
var light_ok := false  # dark enough for the flashlight


func _load_profile() -> void:
	var cf := ConfigFile.new()
	if cf.load(PROFILE_PATH) == OK:
		player_name = _clean_name(str(cf.get_value("player", "name", "Rook")))
		music_level = clampi(int(cf.get_value("audio", "music", 7)), 0, 10)
		music_on = bool(cf.get_value("audio", "music_on", true))
		sound_level = clampi(int(cf.get_value("audio", "sound", 8)), 1, 10)
		minimap_on = bool(cf.get_value("hud", "minimap", true))
		update_check = bool(cf.get_value("updates", "check", true))
		auto_heal = clampi(int(cf.get_value("game", "auto_heal_at", 5)), 0, 9)


# ---------- update alert: asks GitHub at launch and every half hour whether a newer build is out ----------
const Updates := preload("res://scripts/updates.gd")
var version := Updates.label(Updates.stamp())
var update_check := true  # the Settings switch, kept in the profile
var update_new := false  # a newer build is out
var update_rel := {}  # its download, when this copy can update itself; {} sends the player to the download page
const Updater := preload("res://scripts/updater.gd")
var updater = null  # the update screen is open
const UPDATE_EVERY := 30 * 60 * 1000  # ms between questions; GitHub allows 60 an hour


# last: when it last asked, -1 for never
func _update_due(now: int, last: int) -> bool:
	return not OS.has_feature("mobile") and update_check and not update_new and (last < 0 or now - last >= UPDATE_EVERY)


func _check_update() -> void:
	update_new = Engine.get_meta("ds_update_new", false)
	update_rel = Engine.get_meta("ds_update_rel", {})
	var build := Updates.this_build()
	var now := Time.get_ticks_msec()
	if build <= 0 or not _update_due(now, Engine.get_meta("ds_update_ms", -1)):
		return
	Engine.set_meta("ds_update_ms", now)
	var req := HTTPRequest.new()
	req.timeout = 10.0
	req.body_size_limit = 1 << 20
	add_child(req)
	req.request_completed.connect(_update_reply.bind(build))
	req.request_completed.connect(func(_r, _c, _h, _b): req.queue_free())
	req.request(Updates.API)


# no internet, a refusal or an odd reply all mean no notice; it asks again later
func _update_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, build: int) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	update_new = Updates.newer(body.get_string_from_utf8(), build)
	Engine.set_meta("ds_update_new", update_new)
	if update_new and Updater.can_install():
		update_rel = Updates.release(body.get_string_from_utf8())
		Engine.set_meta("ds_update_rel", update_rel)
	if update_new and not home:
		show_msg("A new update is out. Get it from the pause menu.")


func _update_open() -> void:
	if update_rel.is_empty():
		OS.shell_open(Updates.PAGE)
		return
	updater = Updater.new()
	updater.rel = update_rel
	updater.app = Updater.app_of(OS.get_executable_path())
	add_child(updater)
	home_sel = 0


func _update_close() -> void:
	updater.cancel()
	updater.queue_free()
	updater = null
	home_sel = maxi(0, _home_items().find("update"))


var auto_heal := 5  # Settings: use a med at this health or less, in tenths (5 is 50%); 0 is off


func _set_auto_heal(level: int) -> void:
	auto_heal = clampi(level, 0, 9)
	var cf := ConfigFile.new()
	cf.load(PROFILE_PATH)
	cf.set_value("game", "auto_heal_at", auto_heal)
	cf.save(PROFILE_PATH)


# the current task asks Rook to carry meds: auto heal leaves them alone
func meds_wanted() -> bool:
	var t := quests.task()
	return t.get("type", "") == "collect" and t.get("res", "") == "meds"


func _set_update_check(on: bool) -> void:
	update_check = on
	var cf := ConfigFile.new()
	cf.load(PROFILE_PATH)
	cf.set_value("updates", "check", on)
	cf.save(PROFILE_PATH)


# names keep letters, digits, spaces and - ' . only (a stray key like ` doesn't end up as the name)
func _clean_name(s: String) -> String:
	var out := ""
	for ch in s:
		if ch == " " or ch in "-'." or (ch.to_upper() != ch.to_lower()) or ch.is_valid_int():
			out += ch
	out = out.left(14).strip_edges()
	return out if out != "" else "Rook"


func _saved_when(d: Dictionary) -> String:
	var t: float = d.phase_t
	var h := fmod(19.0 + 11.0 * t / NIGHT_LEN, 24.0) if d.night else 6.0 + 13.0 * t / DAY_LEN
	return "%s %d, %02d:%02d" % ["Night" if d.night else "Day", int(d.day), int(h), int(fmod(h, 1.0) * 60.0)]


# ---------- pause menu: resume, save any time, restart from the last save (asks first) ----------
var pause_sel := 0
var pause_confirm := false
var pause_rows: Array = []  # [rect, item]
var pause_note := ""
var pause_note_ms := 0


func _pause_items() -> Array:
	return ["yes", "no"] if pause_confirm else ["resume", "save", "diff", "restart", "settings", "title"] + (["update"] if update_new and update_check else [])


func _pause_tick() -> void:
	var items := _pause_items()
	pause_sel = clampi(pause_sel, 0, items.size() - 1)
	var k := 1 if pause_confirm else 0
	if Input.is_action_just_pressed("nav_down") or (pause_confirm and Input.is_action_just_pressed("nav_right")):
		pause_sel = (pause_sel + 1) % items.size()
	if Input.is_action_just_pressed("nav_up") or (pause_confirm and Input.is_action_just_pressed("nav_left")):
		pause_sel = (pause_sel - 1 + items.size()) % items.size()
	var m: Vector2 = pointer()
	var pick := ""
	for r in pause_rows:
		if r[0].has_point(m) and Time.get_ticks_msec() - mouse_move_ms < 100:
			pause_sel = items.find(r[1])
	if Input.is_action_just_pressed("nav_ok"):
		pick = items[pause_sel]
	if Input.is_action_just_pressed("goto"):
		for r in pause_rows:
			if r[0].has_point(m):
				pick = r[1]
				if pick == "music":
					_music_click(r[0], m)
					pick = ""
				elif pick == "diff":
					var from_right: float = r[0].end.x - 10.0 - m.x
					var w := _tw("<  %s  >" % quests.diff.to_upper(), 6)
					if from_right < w + 6.0:  # on "<  LEVEL  >": its left half goes down, the right half up
						_cycle_diff(-1 if from_right > w / 2.0 else 1)
						pick = ""
	if not pause_confirm and items[pause_sel] == "music":
		_music_row_input(Rect2())
	if pick == "music":
		_set_music(music_level if music_level > 0 else 5, not music_on or music_level == 0)
	if not pause_confirm and items[pause_sel] == "diff":
		if Input.is_action_just_pressed("nav_left"):
			_cycle_diff(-1)
		if Input.is_action_just_pressed("nav_right"):
			_cycle_diff(1)
	match pick:
		"resume", "diff":  # OK on the difficulty keeps the level shown and plays on
			paused = false
		"save":
			save_game()
			pause_note = "Saved: " + _saved_when(save_info)
			pause_note_ms = Time.get_ticks_msec()
		"restart":
			if save_info != null:
				pause_confirm = true
				pause_sel = 1  # "No" is the safe default
		"settings":
			show_help = true
			set_sel = 0
			set_tab = 0
			help_tab = -1
		"title":
			save_game()  # keep the run, so the slot can be continued from the main menu
			get_tree().reload_current_scene()
		"update":
			save_game()
			if update_rel.is_empty():
				_update_open()  # the download page; the run stays paused
			else:
				Engine.set_meta("ds_update_open", true)  # the update screen lives on the home page
				get_tree().reload_current_scene()
		"yes":
			Engine.set_meta("ds_skip_home", true)
			Engine.set_meta("ds_load_save", true)
			get_tree().reload_current_scene()
		"no":
			pause_confirm = false
			pause_sel = _pause_items().find("restart")
	if k != (1 if pause_confirm else 0):
		pause_rows.clear()


func _cycle_diff(by: int) -> void:
	var ks := DIFF.keys()
	quests.diff = ks[posmod(ks.find(quests.diff) + by, ks.size())]
	_quest_save()


# the line under the pause menu's Difficulty label
func _diff_note() -> String:
	if quests.pays_at() != quests.diff:
		return "This quest pays %s. The next pays %s." % [quests.pays_at().capitalize(), quests.diff.capitalize()]
	return DIFF_TEXT[quests.diff]


func _draw_pause(vp: Vector2) -> void:
	var c: Control = hud.ctl
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.45))
	var W := 220.0
	var items := _pause_items()
	pause_rows.clear()
	if pause_confirm:
		var H := 92.0
		var r := Rect2(((vp - Vector2(W + 40, H)) / 2.0).floor(), Vector2(W + 40, H))
		c.draw_style_box(_sb(C_PANEL, C_AMBER), r)
		_t(r.position + Vector2(0, 20), "RESTART FROM LAST SAVE?", 8, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_t(r.position + Vector2(0, 36), "Back to " + _saved_when(save_info) + ".", 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		_t(r.position + Vector2(0, 48), "Everything since then is lost.", 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		for i in 2:
			var b := Rect2(r.position + Vector2(20 + i * (r.size.x - 40) / 2.0 + 4 * i, 60), Vector2((r.size.x - 48) / 2.0, 22))
			var sel := i == pause_sel
			c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else C_PANEL, (C_RED if i == 0 else C_AMBER) if sel else C_EDGE, 3), b)
			_t(b.position + Vector2(0, 15), ["YES, RESTART", "NO"][i], 8, C_TEXT if sel else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, b.size.x)
			pause_rows.append([b, items[i]])
		return
	W = MENU_W
	var y := vp.y * 0.24 + 32
	c.draw_texture(PAUSED_LOGO, Vector2((vp.x - PAUSED_LOGO.get_width()) / 2.0, y - 10 - PAUSED_LOGO.get_height()).floor())
	for i in items.size():
		var it: String = items[i]
		var r := Rect2((vp.x - W) / 2.0, y, W, MENU_H2 if it == "diff" else MENU_H)
		y += r.size.y + MENU_GAP
		var sel := i == pause_sel
		var off := it == "restart" and save_info == null
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else C_PANEL, C_AMBER if sel else C_EDGE, 3), r)
		if it == "music":
			_draw_music_row(Rect2(r.position + Vector2(0, 1), r.size), sel)
			pause_rows.append([r, it])
			continue
		var txt: String = {"resume": "RESUME", "save": "SAVE GAME", "diff": "DIFFICULTY", "restart": "RESTART FROM LAST SAVE", "settings": "SETTINGS", "title": "MAIN MENU", "update": "NEW UPDATE AVAILABLE"}[it]
		_t(r.position + Vector2(10, 15), txt, 8, C_MUTE if off else (C_AMBER if sel or it == "update" else C_TEXT))
		var sub := ""
		if it == "restart":
			sub = "no save yet" if off else _saved_when(save_info)
		elif it in ["title", "update"]:
			sub = "saves first"
		elif it == "diff":
			sub = "<  %s  >" % quests.diff.to_upper()
			_t(r.position + Vector2(10, 28), _diff_note(), 7, C_TEXT if sel else C_MUTE)
		_t(r.position + Vector2(0, 14), sub, 6, C_AMBER if it == "diff" else C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 10)
		pause_rows.append([r, it])
	if pause_note != "" and Time.get_ticks_msec() - pause_note_ms < 2500:
		_t(Vector2(0, y + 10), pause_note, 7, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	_t(Vector2(0, vp.y - 14), by_device("", "D-pad move   A select   + / B resume", "Arrows / mouse move   Enter / click select   Esc resume"), 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _home_items() -> Array:
	if updater != null:
		return {"offer": ["upd_go", "upd_no"], "get": ["upd_no"], "install": ["upd_wait"], "ready": ["upd_restart"], "fail": ["upd_page", "upd_no"]}[updater.state]
	if home_del > 0:
		return ["del_yes", "del_no"]
	if home_new > 0:
		return ["diff_easy", "diff_normal", "diff_hard", "diff_back"]
	var a := []
	for i in range(1, SLOTS + 1):
		a.append("slot%d" % i)
	# drawn above the logo, but last in the list: a reply landing late never moves what is picked
	return a + ["name", "music", "quit"] + (["update"] if update_new and update_check else [])


func _home_tick() -> void:
	var items := _home_items()
	home_sel = clampi(home_sel, 0, items.size() - 1)
	if home_edit:
		if home_kb:
			_kb_tick()
		return
	if Time.get_ticks_msec() - home_edit_ms < 200:
		return
	if home_new > 0:  # the cards sit side by side with Back under them
		if home_sel < 3 and Input.is_action_just_pressed("nav_right"):
			home_sel = (home_sel + 1) % 3
		if home_sel < 3 and Input.is_action_just_pressed("nav_left"):
			home_sel = (home_sel + 2) % 3
		if Input.is_action_just_pressed("nav_down") or Input.is_action_just_pressed("nav_up"):
			home_sel = 3 if home_sel < 3 else 1
	else:
		if Input.is_action_just_pressed("nav_down"):
			home_sel = (home_sel + 1) % items.size()
		if Input.is_action_just_pressed("nav_up"):
			home_sel = (home_sel - 1 + items.size()) % items.size()
	var m: Vector2 = pointer()
	var pick := ""
	for r in home_rows:
		if r[0].has_point(m) and Time.get_ticks_msec() - mouse_move_ms < 100:
			home_sel = items.find(r[1])
	if Input.is_action_just_pressed("nav_ok") or Input.is_action_just_pressed("restart"):
		pick = items[home_sel]
	if Input.is_action_just_pressed("goto"):
		for r in home_rows:
			if r[0].has_point(m):
				pick = r[1]
				if pick == "music":
					_music_click(r[0], m)
					pick = ""
	if items[home_sel] == "music":
		_music_row_input(Rect2())
	if pick == "music":
		_set_music(music_level if music_level > 0 else 5, not music_on or music_level == 0)
	if pick.begins_with("slot"):
		var i := int(pick.right(1))
		if slots[i - 1] == null and _slot_quests(i).is_empty():  # a brand new slot: pick its difficulty first
			home_new = i
			home_sel = 1
			return
		_start_slot(i)
	elif pick == "diff_back":
		_diff_back()
	elif pick.begins_with("diff_"):
		new_diff = pick.trim_prefix("diff_")
		var i := home_new
		home_new = 0
		_start_slot(i)
	match pick:
		"del_yes":
			DirAccess.remove_absolute(_slot_path(home_del))
			DirAccess.remove_absolute(_quest_path(home_del))  # a deleted slot starts its quests over too
			slots[home_del - 1] = null
			home_sel = home_del - 1
			home_del = 0
		"del_no":
			home_sel = home_del - 1
			home_del = 0
		"name":
			home_edit = true
			home_kb = pad_active  # controller: on-screen keyboard
			kb_was = player_name
			kb_sel = Vector2i.ZERO
		"quit":
			get_tree().quit()
		"update":
			_update_open()
		"upd_go":
			updater.start()
		"upd_no":
			_update_close()
		"upd_restart":
			updater.restart()
		"upd_page":
			OS.shell_open(Updates.PAGE)
			_update_close()


func _diff_back() -> void:
	home_sel = home_new - 1
	home_new = 0


func _start_slot(i: int) -> void:
	slot = i
	Engine.set_meta("ds_slot", slot)
	save_info = slots[slot - 1]
	home = false
	_stop_music()
	_quest_begin()
	if save_info != null:
		load_game(true)
	else:
		show_msg("Day 1. Scavenge the town, then get back to the base before dark.")


# on-screen keyboard for naming with a controller: D-pad moves, A types, DEL deletes, + or DONE keeps it, B backs out
const KB_ROWS := ["ABCDEFGHIJ", "KLMNOPQRST", "UVWXYZ-'. ", "0123456789"]
const KB_KEYS := ["CAPS", "DEL", "CLEAR", "DONE"]
var kb_caps := false  # caps lock: every letter capital
var home_kb := false
var kb_sel := Vector2i.ZERO  # column, row; row KB_ROWS.size() is the DEL / DONE row
var kb_rows: Array = []  # [rect, char or key] for mouse clicks
var kb_was := ""  # the name before editing, put back when B backs out


func _finish_name() -> void:
	home_edit = false
	home_kb = false
	home_edit_ms = Time.get_ticks_msec()
	player_name = _clean_name(player_name)
	var cf := ConfigFile.new()
	cf.load(PROFILE_PATH)  # keep the other settings in it
	cf.set_value("player", "name", player_name)
	cf.save(PROFILE_PATH)


func _kb_type(k: String) -> void:
	if k == "DEL":
		player_name = player_name.left(-1)
	elif k == "CLEAR":
		player_name = ""
	elif k == "DONE":
		_finish_name()
	elif k == "CAPS":
		kb_caps = not kb_caps
	elif player_name.length() < 14:
		player_name += k if _kb_upper() else k.to_lower()


# letters come out small; caps lock makes them capital
func _kb_upper() -> bool:
	return kb_caps


func _kb_tick() -> void:
	var nrow: int = KB_ROWS.size() + 1
	var width := func(r: int) -> int: return KB_KEYS.size() if r == KB_ROWS.size() else KB_ROWS[r].length()
	if Input.is_action_just_pressed("nav_down"):
		kb_sel.y = (kb_sel.y + 1) % nrow
	if Input.is_action_just_pressed("nav_up"):
		kb_sel.y = (kb_sel.y - 1 + nrow) % nrow
	if Input.is_action_just_pressed("nav_right"):
		kb_sel.x += 1
	if Input.is_action_just_pressed("nav_left"):
		kb_sel.x -= 1
	kb_sel.x = posmod(kb_sel.x, width.call(kb_sel.y)) if Input.is_action_just_pressed("nav_left") or Input.is_action_just_pressed("nav_right") else mini(kb_sel.x, width.call(kb_sel.y) - 1)
	var m: Vector2 = pointer()
	if Input.is_action_just_pressed("goto"):
		for r in kb_rows:
			if r[0].has_point(m):
				_kb_type(r[1])
				return
	if Input.is_action_just_pressed("nav_ok"):
		_kb_type(KB_KEYS[kb_sel.x] if kb_sel.y == KB_ROWS.size() else KB_ROWS[kb_sel.y][kb_sel.x])
	elif Input.is_action_just_pressed("back"):
		player_name = kb_was
		_finish_name()
	elif Input.is_action_just_pressed("pause"):
		_finish_name()


# text followed by a blinking 1-pixel caret, like a text field
func _caret_text(p: Vector2, s: String, col: Color) -> void:
	_t(p, s, 8, col)
	if Time.get_ticks_msec() / 500 % 2 == 0:
		hud.ctl.draw_rect(Rect2(p + Vector2(_tw(s, 8) + 1, -8), Vector2(1, 9)), col)


func _draw_kb(vp: Vector2, y: float) -> void:
	var c: Control = hud.ctl
	kb_rows.clear()
	var K := 18.0
	var W := K * 10 + 20
	var r := Rect2((vp.x - W) / 2.0, y, W, K * (KB_ROWS.size() + 1) + 34)
	c.draw_style_box(_sb(Color(0.05, 0.06, 0.07, 0.97), C_AMBER), r)
	# the name sits in a text field with a thin caret after the last letter
	var fr := Rect2(r.position + Vector2(10, 5), Vector2(W - 20, 14))
	c.draw_style_box(_sb(Color(0, 0, 0, 0.5), C_EDGE, 2), fr)
	_t(fr.position + Vector2(5, 10), "NAME", 6, C_MUTE)
	_caret_text(fr.position + Vector2(34, 10.5), player_name, C_AMBER)
	for ri in KB_ROWS.size() + 1:
		var keys: Array = KB_KEYS if ri == KB_ROWS.size() else Array(KB_ROWS[ri].split(""))
		var kw := (K * 10) / keys.size() if ri == KB_ROWS.size() else K
		for ci in keys.size():
			var b := Rect2(r.position + Vector2(10 + ci * kw, 22 + ri * K), Vector2(kw - 2, K - 2))
			var sel := kb_sel == Vector2i(ci, ri)
			c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else C_PANEL, C_AMBER if sel else C_EDGE, 2), b)
			var lab: String = "SPACE" if keys[ci] == " " else keys[ci]
			if ri < KB_ROWS.size() and lab != "SPACE" and not _kb_upper():
				lab = lab.to_lower()
			var kc := C_AMBER if sel or (lab == "CAPS" and kb_caps) else C_TEXT
			if lab == "CAPS" and kb_caps and not sel:  # lit while on
				c.draw_style_box(_sb(Color(0.2, 0.14, 0.04, 0.95), C_AMBER, 2), b)
			if lab == "SPACE":  # a little space-bar bracket
				c.draw_rect(Rect2(b.position + Vector2(4, 10), Vector2(b.size.x - 8, 1)), kc)
				c.draw_rect(Rect2(b.position + Vector2(4, 8), Vector2(1, 2)), kc)
				c.draw_rect(Rect2(b.position + Vector2(b.size.x - 5, 8), Vector2(1, 2)), kc)
			else:
				_t(b.position + Vector2(0, 12), lab, 8, kc, HORIZONTAL_ALIGNMENT_CENTER, b.size.x)
			kb_rows.append([b, keys[ci]])
	_t(Vector2(0, r.end.y + 10), "" if touch.on else "D-pad move   A type   + done   B back", 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _name_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed:
		return
	get_viewport().set_input_as_handled()
	home_kb = false  # typing on a real keyboard hides the on-screen one
	if e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
		_finish_name()
	elif e.keycode == KEY_BACKSPACE:
		player_name = player_name.left(-1)
	elif e.unicode >= 32 and player_name.length() < 14 and _clean_name("a" + char(e.unicode)) == "a" + char(e.unicode):
		player_name += char(e.unicode)


# --- intro: an emergency broadcast breaking up, a loading bar, "press Enter",
# then the logo flickers on under a dying light and rises to the home page ---
const LOGO := preload("res://assets/ui/logo.png")
const PAUSED_LOGO := preload("res://assets/ui/paused.png")
const MENU_W := 220.0  # home and pause menu rows share one size: MENU_H tall (MENU_H2 with a second line), MENU_GAP apart
const MENU_H := 22.0
const MENU_H2 := 36.0
const MENU_GAP := 4.0
const MUSIC := preload("res://assets/music/title.wav")
const LOAD_FROM := 5.2  # loading bar runs from here...
const PRESS_AT := 7.9  # ...to here, where the intro waits for Enter / A / a click
const LOGO_FROM := 8.0  # the logo reveal starts once the player presses
const INTRO_LEN := 11.6
const BROADCAST := [
	[0.6, "EMERGENCY BROADCAST SYSTEM"],
	[1.6, "...all residents are advised to remain indoors..."],
	[2.9, "...do not approach the infected. do not attempt to fight them..."],
	[4.1, "...this is not a drill. stay tuned for further instructions."],
]
var intro := false
var intro_t := 0.0
var music: AudioStreamPlayer


# music volume (0-10) and on/off, set from the home page or the pause menu, kept in the profile.
# It runs through its own "Music" bus, so the setting covers the home page and play alike.
var music_level := 7
var music_on := true
var sound_level := 8  # sound effects: volume only, 1-10, never muted
var set_sel := 0  # Settings page focus: 0 music, 1 sounds, 2 update check, 3 auto heal
var set_tab := 0  # Settings page tab: 0 general, 1 controls
var set_tabs: Array = []  # tab rects, for clicks
const MUSIC_HOME_DB := -6.0
const MUSIC_GAME_DB := -15.0  # quieter under play, so groans and gunshots stay in front


func _start_music(target_db: float) -> void:
	for bn in ["Music", "Sfx"]:
		if AudioServer.get_bus_index(bn) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bn)
	_apply_music()
	var st: AudioStreamWAV = MUSIC
	st.loop_mode = AudioStreamWAV.LOOP_FORWARD
	st.loop_end = int(st.get_length() * st.mix_rate)
	music = AudioStreamPlayer.new()
	music.stream = st
	music.bus = "Music"
	music.volume_db = -40.0
	add_child(music)
	music.play()
	create_tween().tween_property(music, "volume_db", target_db, 3.0)


# once a run starts the music drops back under the game
func _stop_music() -> void:
	if music != null:
		create_tween().tween_property(music, "volume_db", MUSIC_GAME_DB, 2.5)


func _apply_music() -> void:
	var b := AudioServer.get_bus_index("Music")
	if b < 0:
		return
	AudioServer.set_bus_mute(b, not music_on or music_level == 0)
	AudioServer.set_bus_volume_db(b, linear_to_db(music_level / 10.0) if music_level > 0 else -80.0)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), linear_to_db(sound_level / 10.0))


func _set_sound(level: int) -> void:
	sound_level = clampi(level, 1, 10)
	_apply_music()
	var cf := ConfigFile.new()
	cf.load(PROFILE_PATH)
	cf.set_value("audio", "sound", sound_level)
	cf.save(PROFILE_PATH)


func _set_music(level: int, on: bool) -> void:
	music_level = clampi(level, 0, 10)
	music_on = on
	_apply_music()
	var cf := ConfigFile.new()
	cf.load(PROFILE_PATH)
	cf.set_value("audio", "music", music_level)
	cf.set_value("audio", "music_on", music_on)
	cf.save(PROFILE_PATH)


# left / right change the level, A / Enter / a click on the label turn it on or off, a click on the bar sets it
func _music_row_input(r: Rect2) -> void:
	if Input.is_action_just_pressed("nav_left"):
		_set_music(music_level - 1, true)
	if Input.is_action_just_pressed("nav_right"):
		_set_music(music_level + 1, true)


func _music_click(r: Rect2, m: Vector2) -> void:
	var bar := _music_bar_rect(r)
	if bar.grow(2).has_point(m):
		_set_music(int(ceil((m.x - bar.position.x) / bar.size.x * 10.0)), true)
	else:
		_set_music(music_level, not music_on)


func _music_bar_rect(r: Rect2) -> Rect2:
	return Rect2(r.end.x - 10 - 70, r.position.y + r.size.y / 2.0 - 3, 70, 6)


func _draw_music_row(r: Rect2, sel: bool) -> void:
	_draw_level_row(r, "MUSIC", music_level, music_on and music_level > 0, sel)


func _draw_level_row(r: Rect2, label: String, level: int, on: bool, sel: bool) -> void:
	var c: Control = hud.ctl
	_t(r.position + Vector2(10, 14), label, 8, C_AMBER if sel else C_TEXT)
	var bar := _music_bar_rect(r)
	for i in 10:
		var lit := on and i < level
		c.draw_rect(Rect2(bar.position + Vector2(i * 7, 0), Vector2(5, bar.size.y)), (C_AMBER if sel else C_TEXT) if lit else C_TRACK)
	_t(Vector2(bar.position.x - 40, r.position.y + 13), "off" if not on else "%d%%" % (level * 10), 6, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, 34)


func _intro_tick(delta: float) -> void:
	var press := Input.is_action_just_pressed("nav_ok") or Input.is_action_just_pressed("goto") or Input.is_action_just_pressed("back") or Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("restart")
	if intro_t < PRESS_AT:
		intro_t = minf(intro_t + delta, PRESS_AT)
		if press and intro_t > 0.3:
			intro_t = PRESS_AT  # skip the broadcast and the bar, straight to "press Enter"
	elif intro_t < LOGO_FROM:
		if press:
			intro_t = LOGO_FROM
	else:
		intro_t += delta
		if intro_t >= INTRO_LEN or (press and intro_t > LOGO_FROM + 0.3):
			intro = false
			home_edit_ms = Time.get_ticks_msec()  # the press doesn't also pick a menu item


# pseudo-random on/off flicker of a dying light; settles to steady after `until`
func _flicker(t: float, until: float) -> float:
	if t >= until:
		return 1.0
	var k := t / until
	var on := sin(t * 37.0) + sin(t * 23.0 + 1.3) + sin(t * 61.0 + 2.1) > 1.6 - 2.6 * k
	return (0.9 if on else 0.08 * k)


func _logo_pos(vp: Vector2) -> Vector2:
	return Vector2(((vp.x - LOGO.get_width()) / 2.0), vp.y * 0.24 - LOGO.get_height() + 6).floor()


func _draw_logo(p: Vector2, a := 1.0) -> void:
	hud.ctl.draw_texture(LOGO, p, Color(1, 1, 1, a))
	_draw_beta(p, a)


# the tag beside the logo's top right corner; when the game is finished, drop it and the word in tools/build.sh
func _draw_beta(p: Vector2, a: float) -> void:
	var r := Rect2(p + Vector2(LOGO.get_width() + 6, 2), Vector2(_tw("BETA", 7) + 8, 12))
	hud.ctl.draw_rect(r, Color(C_AMBER, a))
	_t(r.position + Vector2(4, 9), "BETA", 7, Color(0.08, 0.07, 0.05, a))


# loading progress for the bar: quick bursts with short stalls, like a real load
func _load_k(t: float) -> float:
	var k := clampf(t / (PRESS_AT - LOAD_FROM - 0.3), 0.0, 1.0)
	return clampf(k + 0.06 * sin(k * 19.0) * (1.0 - k), 0.0, 1.0)


const LOAD_STEPS := ["loading assets", "building the town", "loading saved gameplay", "waking the dead", "ready"]


func _load_bar(vp: Vector2) -> Rect2:
	return Rect2(floorf((vp.x - 150) / 2.0), vp.y - 44, 150, 5)  # small, near the bottom


func _draw_loading(vp: Vector2, t: float) -> void:
	var c: Control = hud.ctl
	var k := _load_k(t)
	var bar := _load_bar(vp)
	# segmented bar: 25 cells, lit ones red, the newest one flashing
	var cells := 25
	var cw := bar.size.x / cells
	var lit := int(k * cells)
	c.draw_rect(bar.grow(2), Color(0.35, 0.3, 0.28, 0.6), false, 1.0)
	for i in cells:
		var r := Rect2(Vector2(bar.position.x + i * cw + 0.5, bar.position.y).floor(), Vector2(floorf(cw - 1.0), bar.size.y))
		var col := C_TRACK
		if i < lit:
			col = Color(0.62, 0.1, 0.08)
		elif i == lit and k < 1.0:
			col = Color(0.95, 0.4, 0.25, 0.4 + 0.4 * sin(t * 14.0))
		c.draw_rect(r, col)
	var step: String = LOAD_STEPS[mini(int(k * (LOAD_STEPS.size() - 1)), LOAD_STEPS.size() - 1)]
	if k < 1.0:
		step += ".".repeat(int(t * 3.0) % 4)
	_t(bar.position + Vector2(0, bar.size.y + 10), step, 6, C_MUTE)
	_t(bar.position + Vector2(0, bar.size.y + 10), "%d%%" % int(k * 100.0), 6, C_AMBER, HORIZONTAL_ALIGNMENT_RIGHT, bar.size.x)


func _draw_intro(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var t := intro_t
	var fade_bg := clampf((t - LOGO_FROM - 2.2) / 1.4, 0.0, 1.0)  # the town shows through at the end
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, lerpf(1.0, 0.55, fade_bg)))
	if t < LOGO_FROM:
		# broadcast: typed lines, with static and a rolling bar; it stays up while the game loads
		for b in BROADCAST:
			var lt: float = t - b[0]
			if lt <= 0.0:
				continue
			var s: String = b[1]
			var shown := s.left(int(lt * 38.0))
			var y := vp.y * 0.36 + BROADCAST.find(b) * 14
			var col := C_RED if BROADCAST.find(b) == 0 else C_MUTE
			if randf() < 0.04 and shown.length() < s.length():
				shown = shown.left(maxi(0, shown.length() - randi_range(2, 6)))  # dropout
			_t(Vector2(0, y), shown, 7, col, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		for i in 40:
			c.draw_rect(Rect2(randf() * vp.x, randf() * vp.y, randf_range(1, 6), 1), Color(1, 1, 1, randf_range(0.03, 0.12)))
		var bar := fmod(t * 90.0, vp.y + 40) - 20
		c.draw_rect(Rect2(0, bar, vp.x, 14), Color(1, 1, 1, 0.025))
	if t > 4.6 and t < 5.0:  # the signal dies in a burst of static
		for i in 300:
			c.draw_rect(Rect2(randf() * vp.x, randf() * vp.y, 2, 1), Color(1, 1, 1, randf_range(0.1, 0.4)))
	if t >= LOAD_FROM and t < LOGO_FROM:
		_draw_loading(vp, t - LOAD_FROM)
	if t >= PRESS_AT and t < LOGO_FROM:
		if int(Time.get_ticks_msec() / 500) % 2 == 0:
			_t(Vector2(0, _load_bar(vp).position.y - 10), by_device("TAP  TO  START", "PRESS  A  TO  START", "PRESS  ENTER  TO  START"), 8, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	if t >= LOGO_FROM:
		# the logo flickers on at double size in a soft warm glow, then shrinks up to its home-page spot
		var lt := t - LOGO_FROM
		var a := _flicker(lt, 1.8)
		var rise := clampf((lt - 2.2) / 1.4, 0.0, 1.0)
		rise = rise * rise * (3.0 - 2.0 * rise)
		var sc := lerpf(2.0, 1.0, rise)
		var sz := LOGO.get_size() * sc
		var home_pos := _logo_pos(vp)
		var mid := (vp - sz) / 2.0 - Vector2(0, 8)
		var p := mid.lerp(home_pos, rise).floor()
		var ctr := p + sz / 2.0
		var glow := a * (1.0 - rise)
		for i in 28:  # soft glow: stacked faint ellipses, widest first
			var k := 1.0 - i / 28.0
			var rx := sz.x * (0.45 + 0.9 * k)
			c.draw_set_transform(ctr, 0.0, Vector2(1.0, 0.38))
			c.draw_circle(Vector2.ZERO, rx, Color(0.85, 0.35, 0.12, 0.011 * glow))
		c.draw_set_transform(Vector2.ZERO)
		for i in 22:  # embers drifting up through the glow
			var q := fmod(lt * (0.12 + (i % 5) * 0.03) + i * 0.137, 1.0)
			var ex := ctr.x + (fmod(i * 53.7, 1.0 * sz.x * 1.4) - sz.x * 0.7) + sin(lt * 1.3 + i) * 6.0
			var ey := ctr.y + sz.y * 1.2 - q * sz.y * 3.2
			c.draw_rect(Rect2(Vector2(ex, ey).floor(), Vector2(1, 1)), Color(1, 0.6, 0.25, 0.8 * glow * sin(q * PI)))
		# a thin rule that grows out from under the logo
		var rule := clampf((lt - 0.9) / 0.8, 0.0, 1.0) * (1.0 - rise)
		var rw := sz.x * 0.8 * rule
		c.draw_rect(Rect2(Vector2(ctr.x - rw / 2.0, p.y + sz.y + 6).floor(), Vector2(rw, 1).floor()), Color(0.75, 0.2, 0.12, 0.8 * a))
		c.draw_texture_rect(LOGO, Rect2(p, sz.floor()), false, Color(1, 1, 1, a))
		if rise >= 1.0:
			_draw_beta(p, a)
	if t > 0.8 and (t < PRESS_AT or t >= LOGO_FROM):
		_t(Vector2(0, vp.y - 8), by_device("Tap to skip", "A / Enter skip", "Enter / click skip"), 6, Color(C_MUTE, 0.6), HORIZONTAL_ALIGNMENT_RIGHT, vp.x - 8)


# the update screen, in the home page's middle
func _draw_update(vp: Vector2, y: float, items: Array) -> void:
	var c: Control = hud.ctl
	var W := 340.0
	var o := Vector2(floorf((vp.x - W) / 2.0), y)
	var mb := 1048576.0
	var lines := []  # [text, colour]
	match updater.state:
		"offer":
			for n in updater.rel.notes:
				var part := _wrap(n, 7, W - 44)
				for k in part.size():
					lines.append([("- " if k == 0 else "  ") + part[k], C_TEXT])
			if lines.size() > 9:
				lines = lines.slice(0, 8) + [["  and more", C_MUTE]]
			lines.append(["%.0f MB. Your saves stay." % (updater.rel.size / mb), C_MUTE])
		"get":
			lines = [["%.1f of %.1f MB" % [updater.got() / mb, updater.rel.size / mb], C_TEXT], ["The game you have now stays until the new one is ready.", C_MUTE]]
		"install":
			lines = [["Checking and unpacking the new version.", C_TEXT], ["This takes a few seconds.", C_MUTE]]
		"ready":
			lines = [["The new version is ready.", C_TEXT], ["The game closes and opens again by itself.", C_MUTE]]
		"fail":
			lines = [["Nothing was changed. You can keep playing this version,", C_TEXT], ["or download the new one from the web page.", C_TEXT]]
	var bar: bool = updater.state in ["get", "install"]
	var H := 30.0 + (26.0 if bar else 0.0) + lines.size() * 12.0 + 38.0
	c.draw_style_box(_sb(C_PANEL, C_RED if updater.state == "fail" else C_AMBER), Rect2(o, Vector2(W, H)))
	_t(o + Vector2(0, 18), {"offer": "NEW UPDATE", "get": "DOWNLOADING UPDATE", "install": "INSTALLING UPDATE", "ready": "UPDATE READY", "fail": "THE UPDATE DIDN'T WORK"}[updater.state], 8,
		C_RED if updater.state == "fail" else C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, W)
	var ly := o.y + 36
	if bar:
		var br := Rect2(o.x + 20, ly - 5, W - 76, 10)
		if updater.state == "get":
			var k: float = clampf(updater.got() / float(updater.rel.size), 0.0, 1.0)
			_hbar(br, k, C_AMBER)
			_t(br.position + Vector2(0, 9), "%d%%" % int(k * 100.0), 8, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, W - 40)
		else:  # no telling how far along: a block runs along the bar
			_hbar(br, 0.0, C_AMBER)
			var at := (sin(Time.get_ticks_msec() / 500.0) + 1.0) / 2.0 * (br.size.x - 50)
			_hbar(Rect2(br.position + Vector2(floorf(at), 0), Vector2(50, 10)), 1.0, C_AMBER)
		ly += 26
	for l in lines:
		if updater.state == "offer":
			_t(Vector2(o.x + 20, ly), l[0], 7, l[1])
		else:
			_t(Vector2(o.x, ly), l[0], 7, l[1], HORIZONTAL_ALIGNMENT_CENTER, W)
		ly += 12
	var bw := (W - 40 - 6 * (items.size() - 1)) / items.size()
	for i in items.size():
		var b := Rect2(o + Vector2(20 + i * (bw + 6), H - 32), Vector2(bw, 22))
		var s2: bool = i == home_sel and items[i] != "upd_wait"
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if s2 else C_PANEL, C_AMBER if s2 else C_EDGE, 3), b)
		_t(b.position + Vector2(0, 15), {"upd_go": "UPDATE NOW", "upd_no": {"offer": "LATER", "get": "CANCEL", "fail": "BACK"}.get(updater.state, ""), "upd_wait": "PLEASE WAIT",
			"upd_restart": "RESTART TO FINISH", "upd_page": "OPEN THE PAGE"}[items[i]], 8, C_TEXT if s2 else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, bw)
		home_rows.append([b, items[i]])
	var back := by_device("", "   B back", "   Esc back") if "upd_no" in items else ""
	_t(Vector2(0, vp.y - 14), by_device("", "D-pad move   A select", "Arrows / mouse move   Enter / click select") + back, 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _draw_home(vp: Vector2) -> void:
	var c: Control = hud.ctl
	if intro:
		_draw_intro(vp)
		return
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.55))
	_draw_logo(_logo_pos(vp))
	_t(Vector2(0, vp.y * 0.24 + 14), "Scavenge by day. Hold the base by night.", 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
	var items := _home_items()
	home_rows.clear()
	var W := 220.0
	var y := vp.y * 0.24 + 32
	if updater != null:
		_draw_update(vp, y, items)
		return
	if home_del > 0:
		var d = slots[home_del - 1]
		var cr := Rect2((vp.x - W - 40) / 2.0, y, W + 40, 92)
		c.draw_style_box(_sb(C_PANEL, C_RED), cr)
		_t(cr.position + Vector2(0, 20), "DELETE SLOT %d?" % home_del, 8, C_RED, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		_t(cr.position + Vector2(0, 36), "%s, %s." % [str(d.get("name", "")), _saved_when(d)] if d != null else "No run saved; its quests start over.", 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		_t(cr.position + Vector2(0, 48), "This run is gone for good.", 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		for i in 2:
			var b := Rect2(cr.position + Vector2(20 + i * (cr.size.x - 40) / 2.0 + 4 * i, 60), Vector2((cr.size.x - 48) / 2.0, 22))
			var s2 := i == home_sel
			c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if s2 else C_PANEL, (C_RED if i == 0 else C_AMBER) if s2 else C_EDGE, 3), b)
			_t(b.position + Vector2(0, 15), ["YES, DELETE", "NO"][i], 8, C_TEXT if s2 else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, b.size.x)
			home_rows.append([b, items[i]])
		_t(Vector2(0, vp.y - 14), by_device("", "D-pad move   A select   B back", "Arrows / mouse move   Enter / click select   Esc back"), 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		return
	if home_new > 0:
		# three cards side by side; what the level pays is the biggest thing on each
		var CW := 112.0
		var cr := Rect2(((vp.x - CW * 3 - 36) / 2.0), y, CW * 3 + 36, 190)
		c.draw_style_box(_sb(C_PANEL, C_AMBER), cr)
		_t(cr.position + Vector2(0, 17), "SLOT %d: CHOOSE YOUR DIFFICULTY" % home_new, 8, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		_t(cr.position + Vector2(0, 30), "You can change it later from the pause menu.", 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		for i in 3:
			var k: String = items[i].trim_prefix("diff_")
			var hue: Color = [Color(0.45, 0.8, 0.55), C_AMBER, C_RED.lightened(0.15)][i]
			var s2 := i == home_sel
			var b := Rect2(cr.position + Vector2(12 + i * (CW + 6), 40), Vector2(CW, 118))
			c.draw_style_box(_sb(Color(hue.darkened(0.78), 0.95) if s2 else C_PANEL, hue if s2 else C_EDGE, 3), b)
			_t(b.position + Vector2(0, 15), k.to_upper(), 8, hue if s2 else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, CW)
			for n in i + 1:
				_icon("kills", b.position + Vector2(CW / 2.0 - 4 + (n - i / 2.0) * 12.0, 21))
			var pay := "x%s" % str(Quests.DIFF_POINTS[k]).trim_suffix(".0")
			var grow := 2.0 + (0.12 * sin((Time.get_ticks_msec() / 1000.0) * 4.0) if s2 else 0.0)
			var pw := ui_font.get_string_size(pay, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
			for sh in [[Vector2(2, 2), Color(0, 0, 0, 0.8)], [Vector2.ZERO, hue if s2 else hue.darkened(0.25)]]:
				c.draw_set_transform(b.position + Vector2(CW / 2.0, 60) + sh[0], 0.0, Vector2(grow, grow))
				c.draw_string(ui_font, Vector2(-pw / 2.0, 0), pay, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, sh[1])
			c.draw_set_transform(Vector2.ZERO)
			_t(b.position + Vector2(0, 73), "QUEST POINTS", 7, C_TEXT if s2 else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, CW)
			c.draw_rect(Rect2(b.position + Vector2(12, 79), Vector2(CW - 24, 1)), C_EDGE)
			var ln := _wrap(DIFF_TEXT[k], 7, CW - 12)
			for n in ln.size():
				_t(b.position + Vector2(0, 90 + n * 11), ln[n], 7, C_TEXT if s2 else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, CW)
			home_rows.append([b, items[i]])
		var bb := Rect2(cr.position + Vector2(cr.size.x / 2.0 - 40, 165), Vector2(80, 17))
		var bs := home_sel == 3
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if bs else C_PANEL, C_AMBER if bs else C_EDGE, 3), bb)
		_t(bb.position + Vector2(0, 12), "BACK", 8, C_TEXT if bs else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, bb.size.x)
		home_rows.append([bb, items[3]])
		_t(Vector2(0, vp.y - 14), by_device("", "D-pad move   A select   B back", "Arrows / mouse move   Enter / click select   Esc back"), 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)
		return
	W = MENU_W
	for i in items.size():
		var it: String = items[i]
		if it == "update":
			var ur := Rect2((vp.x - W) / 2.0, 12, W, MENU_H)
			var us := i == home_sel
			c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if us else C_PANEL, C_AMBER, 3), ur)
			_t(ur.position + Vector2(10, 15), "NEW UPDATE AVAILABLE", 8, C_AMBER)
			_t(ur.position + Vector2(0, 15), "GET IT" if update_rel.is_empty() else "UPDATE", 8, C_TEXT if us else C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 10)
			home_rows.append([ur, it])
			continue
		var qd := _slot_quests(int(it.right(1))) if it.begins_with("slot") else {}
		var used: bool = it.begins_with("slot") and (slots[int(it.right(1)) - 1] != null or not qd.is_empty())
		var r := Rect2((vp.x - W) / 2.0, y, W, MENU_H2 if used else MENU_H)  # a slot in use has a second line
		y += r.size.y + MENU_GAP
		var sel := i == home_sel
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else C_PANEL, C_AMBER if sel else C_EDGE, 3), r)
		if it == "music":
			_draw_music_row(Rect2(r.position + Vector2(0, 1), r.size), sel)
			home_rows.append([r, it])
			continue
		var txt: String = {"name": "NAME", "quit": "QUIT"}.get(it, "")
		var sub := ""
		if it.begins_with("slot"):
			var d = slots[int(it.right(1)) - 1]
			txt = ("SLOT %s  " % it.right(1)) + ("CONTINUE" if d != null else "NEW GAME")
			sub = "Day %d" % int(d.day) if d != null else "empty"
			if used:
				var line := str(d.get("name", "")) + "  " if d != null else ""
				line += str(qd.get("diff", "normal")).capitalize()
				if int(qd.get("points", 0)) > 0:
					line += "  %d pts" % int(qd.points)
				_t(r.position + Vector2(10, 28), line, 7, C_TEXT if sel else C_MUTE)
		elif it == "name":
			txt = "NAME  " + ("" if home_edit else player_name)
			if home_edit and not home_kb:
				_caret_text(r.position + Vector2(10 + _tw(txt, 8), 15), player_name, C_AMBER)
			sub = "type, Enter to keep" if home_edit else "change"
		_t(r.position + Vector2(10, 15), txt, 8, C_AMBER if sel else C_TEXT)
		_t(r.position + Vector2(0, 14), sub, 6, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 10)
		home_rows.append([r, it])
	if home_kb:
		c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.5))
		_draw_kb(vp, vp.y * 0.24 + 42)
		return
	_t(Vector2(0, vp.y - 14), by_device("", "D-pad move   A select   X delete slot", "Arrows / mouse move   Enter / click select   Delete: delete slot"), 6, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, vp.x)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		touch.back()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and touch.on:
		touch.release_all()
	elif what == NOTIFICATION_APPLICATION_PAUSED and hero != null and not home and not game_over:
		paused = true  # the phone switched to another app, and may close this one without asking
		save_game()


func save_game() -> void:
	# never while a task has failed: the last save is the way back out of that failure
	if demo or home or game_over or hero == null or quest_fail:
		return
	var h = hero
	var d := {
		"name": player_name, "day": day, "night": is_night, "phase_t": phase_t, "core_hp": core_hp,
		"scrap": scrap, "meds": meds, "kills": kills, "searches": searches_done, "spawn": [spawn_left, spawn_total, spawn_cd], "vest": vest, "vest_lv": vest_lv, "riot": riot, "backpack": backpack, "floodlight": floodlight,
		"hero": {"pos": [h.wpos.x, h.wpos.y] if interior == null else [door_l.pos.x, door_l.pos.y + 6.0], "hp": h.hp, "armor": h.armor, "ammo": h.ammo, "reserve": h.reserve, "mag": h.mag, "stash": h.stash,
			"gun": h.gun, "shotgun": h.has_shotgun, "weapon": h.weapon, "light": h.light_on, "stance": h.stance, "facing": h.facing,
			"bike": bikes.find(h.riding)},
		"quest": {"id": quests.cur.get("id", ""), "step": quests.cur.get("step", 0), "prog": quests.cur.get("prog", 0), "seen": quests.cur.get("seen", []).duplicate()},
		"town": town_id, "loot": loot.slice(0, town_loot_n).map(func(l): return [l.searched, l.get("items"), l.get("opened", false)]),
		"barricades": barricades.map(func(b): return [b.c.x, b.c.y, b.v, b.hp, b.steel]),
		"spikes": spikes.map(func(b): return [b.c.x, b.c.y, b.v, b.hits]),
		"drops": drops.map(func(l): return [l.pos.x, l.pos.y, l.items, l.at]),
		"folk": folk.to_dict(),
		"bikes": bikes.map(func(b): return [b.pos.x, b.pos.y, b.facing]),
		"zombies": zombies.filter(func(z): return not z.dead and not z.indoor).map(func(z): return [z.wpos.x, z.wpos.y, z.kind, z.hp, z.max_hp, z.spd_mult]),
	}
	_write_save(d)
	_quest_save()


func _write_save(d: Dictionary) -> void:
	var f := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	save_info = d
	slots[slot - 1] = d


func load_game(morning := false) -> void:
	var d: Dictionary = save_info
	player_name = str(d.get("name", player_name))
	day = int(d.day)
	is_night = d.night
	phase_t = d.phase_t
	core_hp = d.core_hp
	scrap = int(d.scrap)
	meds = int(d.meds)
	kills = int(d.kills)
	searches_done = int(d.searches)
	spawn_left = int(d.spawn[0])
	spawn_total = int(d.spawn[1])
	spawn_cd = d.spawn[2]
	var s: Dictionary = d.hero
	var h = hero
	h.hp = s.hp
	vest = d.get("vest", false)
	vest_lv = int(d.get("vest_lv", 0))
	riot = d.get("riot", false)
	backpack = d.get("backpack", false)
	h.armor = minf(float(s.get("armor", 0.0)), armor_max())
	h.gun = s.gun
	h.ammo = int(s.ammo)
	h.reserve = int(s.reserve)
	h.mag = int(s.mag)
	for g in s.stash:
		h.stash[g] = [int(s.stash[g][0]), int(s.stash[g][1])]
	h.has_shotgun = s.shotgun
	h.weapon = s.weapon
	h.light_on = s.light
	h.stance = int(s.stance)
	h.facing = int(s.facing)
	# a save from an older town layout: its loot list belongs to other buildings, so every spot starts unsearched
	var same_town: bool = int(d.get("town", 1)) == town_id
	for i in (mini(loot.size(), d.loot.size()) if same_town else 0):
		loot[i].searched = d.loot[i][0]
		loot[i]["opened"] = d.loot[i].size() > 2 and d.loot[i][2]
		loot[i].erase("items")
		var it = d.loot[i][1]
		if it != null:
			loot[i]["items"] = {"ammo": int(it.ammo), "scrap": int(it.scrap), "meds": int(it.meds), "shells": int(it.shells), "shotgun": it.shotgun, "riot": it.get("riot", false)}
	for b in d.barricades:
		_add_barricade(Vector2(b[0], b[1]), b[2], b[3], b.size() > 4 and b[4])
	for b in d.get("spikes", []):
		_add_spikes(Vector2(b[0], b[1]), b[2], int(b[3]))
	_clear_drops()
	for l in d.get("drops", []) if same_town else []:
		_add_drop(Vector2(l[0], l[1]), {"ammo": int(l[2].ammo), "scrap": int(l[2].scrap), "meds": int(l[2].meds), "shells": int(l[2].shells), "shotgun": false}, int(l[3]))
	if d.get("floodlight", false):
		_add_floodlight()
	for i in mini(bikes.size(), d.bikes.size()):
		bikes[i].pos = Vector2(d.bikes[i][0], d.bikes[i][1])
		bikes[i].facing = int(d.bikes[i][2])
		_place_bike(bikes[i])
	for z in zombies.duplicate():
		remove_zombie(z)
	for z in d.zombies:
		spawn_zombie(Vector2(z[0], z[1]), z[2])
		zombies[-1].hp = z[3]
		zombies[-1].max_hp = z[4]
		zombies[-1].spd_mult = z[5]
	if int(s.bike) >= 0 and int(s.bike) < bikes.size():
		mount(bikes[int(s.bike)])
	h.wpos = Vector2(s.pos[0], s.pos[1])
	h.sync()
	cam_smooth = iso(h.wpos)
	cam.position = cam_smooth
	if morning:
		# picking a run back up from the home page always starts at 6:00 on the saved day;
		# a save made at night goes back to that day's morning and the horde is gone
		if is_night:
			for z in zombies.duplicate():
				remove_zombie(z)
			for i in 8:
				spawn_zombie(_spawn_point_day(), "walker")
		is_night = false
		phase_t = 0.0
		spawn_left = 0
	folk.from_dict(d.get("folk", {}), morning)
	show_msg("Welcome back, %s. %s %d." % [player_name, "Night" if is_night else "Day", day])
	# the quest goes back to where it stood in this save (older saves have no quest data: leave it)
	# (only when it's the same quest: a save from before the last quest finished leaves the new one alone)
	if d.has("quest") and not quests.cur.is_empty() and str(d.quest.get("id", "")) == quests.cur.id:
		quests.cur.step = clampi(int(d.quest.step), 0, quests.cur.tasks.size() - 1)
		quests.cur.prog = int(d.quest.prog)
		quests.cur.seen = Array(d.quest.get("seen", [])).duplicate()
		quests.cur.spoiled = false
		if quests.task().get("type", "") == "escort":
			quests.cur.step -= 1  # saves don't keep the survivor: they're back in hiding
	quest_fail = false


func _add_occluder(p: Dictionary, w: Vector2) -> void:
	# Footprint diamond blocks the flashlight. Chain-link (thin) and small props let light through.
	var x0: float = p.fp[0]
	var y0: float = p.fp[1]
	var x1: float = p.fp[2]
	var y1: float = p.fp[3]
	if p.h < 14 or x0 >= x1 or minf(x1 - x0, y1 - y0) < 2.2 or (x1 - x0) * (y1 - y0) < 40.0:
		return
	if w - BASE_OFS in GATE_DOORS:
		return  # the open gate doors let the flashlight through the gateway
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
	if interior != null and interior.bounds.grow(80.0).has_point(a):
		return interior.path(a, b)
	var out := PackedVector2Array()
	var ca := open_cell(astar, (a - Vector2(GMIN, GMIN)) / CELL)
	if astar.is_point_solid(ca):
		return out
	if b == CORE:
		b = CORE_APPROACH  # core cell is solid; route to an open spot beside it inside the base
	var ids := astar.get_id_path(ca, cell_of(b), true)
	for i in range(1 if ca == cell_of(a) else 0, ids.size()):
		out.append(cell_center(ids[i]))
	return out


# True when one can walk straight from a to b without touching a blocked cell or a barricade's
func straight_clear(a: Vector2, b: Vector2) -> bool:
	var inside: bool = interior != null and interior.bounds.grow(80.0).has_point(a)
	var g: AStarGrid2D = interior.astar if inside else astar
	var n := maxi(1, ceili(a.distance_to(b) / 2.0))
	for i in n + 1:
		var q := a.lerp(b, float(i) / n)
		var c: Vector2i = interior.cell(q) if inside else cell_of(q)
		if g.is_point_solid(c) or g.get_point_weight_scale(c) > 1.0:
			return false
	return true


# The cell a path starts from: the one q (in cells) is in, or when that's blocked because someone stands right
# against a wall, the nearest open one.
func open_cell(g: AStarGrid2D, q: Vector2) -> Vector2i:
	var c := Vector2i(q.floor()).clamp(Vector2i.ZERO, g.region.size - Vector2i.ONE)
	if not g.is_point_solid(c):
		return c
	var best := c
	var bd := INF
	for x in range(-2, 3):
		for y in range(-2, 3):
			var n := c + Vector2i(x, y)
			var d := q.distance_to(Vector2(n) + Vector2(0.5, 0.5))
			if d < bd and g.is_in_boundsv(n) and not g.is_point_solid(n):
				best = n
				bd = d
	return best


func random_open_point(near: Vector2, r: float) -> Vector2:
	for i in 8:
		var p := near + Vector2(randf_range(-r, r), randf_range(-r, r))
		p = walk_clamp(p)
		if not astar.is_point_solid(cell_of(p)):
			return p
	return near


# ---------- buildings: cover ----------
# Rook pressed against a building wall can't be seen. Zombies still hear him, but only come to
# the sound and sniff around; they don't attack him there. Buildings also stop bullets.
const BUILDING_H := 30.0  # props this tall with this big a footprint count as buildings (not cars, lamps, fences)
const BUILDING_AREA := 1200.0
const HUG_DIST := 6.0  # Rook within this many units of a building wall is hugging it
var building_rects: Array = []
var hugging := false
# ---------- buildings you can walk into ----------
var InteriorScript := preload("res://scripts/interior.gd")
var SurvivorScript := preload("res://scripts/survivor.gd")
var interior = null  # the building Rook is inside, or null
var door_l = null  # the town supply spot he came in by
var town_loot_n := 0  # loot past this index belongs to the open interior
var room_state := {}  # door index -> {"caches": [[searched, items, opened]], "dead": [spot indexes still standing]}; cleared at dawn
var survivor = null  # the one hiding or following; at the base they join folk
var folk := Folk.new()
var cam_limits := []
var fade := 0.0


func door_near(p: Vector2):
	if interior != null:
		return null
	for i in town_loot_n:
		var l: Dictionary = loot[i]
		if l.get("door", false) and l.pos.distance_to(p) < 16.0:
			return l
	return null


func survivor_near(p: Vector2) -> bool:
	return survivor != null and not survivor.dead and survivor.state == "hiding" and survivor.wpos.distance_to(p) < 22.0


# E: somebody at the base, the door or a hiding survivor; false when there's nothing here to use
func try_use(p: Vector2) -> bool:
	var o = folk.near(p)
	if o != null and hero.riding == null:
		if o.state == "home":  # (down: holding E helps them, see folk.gd)
			folk.talk = o
			open_panel("folk")
		return true
	if survivor_near(p):
		survivor.state = "follow"
		show_msg("\"You came back for me?\" They'll follow you. Get them to the base.")
		sfx("click", p, -6.0)
		_quest_event("rescue", {})
		return true
	var d = door_near(p)
	if d != null and hero.riding == null:
		enter(d)
		return true
	return folk.body_near(p) != null  # holding E buries them, see folk.gd


func enter(d: Dictionary) -> void:
	var i := loot.find(d)
	door_l = d
	interior = InteriorScript.new()
	add_child(interior)
	interior.build(self, d, i, d.kind)
	var st: Dictionary = room_state.get(i, {})
	for j in interior.caches.size():
		var c: Dictionary = interior.caches[j]
		if st.has("caches") and j < st.caches.size():
			c.searched = st.caches[j][0]
			if st.caches[j][1] != null:
				c["items"] = st.caches[j][1]
			c["opened"] = st.caches[j][2]
		loot.append(c)
	for j in interior.zombie_spots.size():
		if st.has("dead") and not j in st.dead:
			continue
		var zp: Vector2 = interior.zombie_spots[j]
		spawn_zombie(zp, interior._st.zt[j % interior._st.zt.size()])
		zombies[-1].indoor = true
		zombies[-1].set_meta("spot", j)
		zombies[-1].facing = randi() % 8
	# the dead chasing Rook lose him at the door and wait around outside it
	for z in zombies:
		if not z.indoor and z.chasing:
			z.chasing = false
			z.target = d.pos + Vector2(randf_range(-20, 20), randf_range(15, 30))
			z.heard_t = 12.0
	# the rescue: whoever the quest sends Rook for is hiding in the farthest room
	var t := quests.task()
	var sent: bool = t.get("type", "") in ["enter", "rescue"] and _rescue_door() == d.pos and interior.survivor_spot != Vector2.INF
	if sent and t.type == "enter":
		_clear_survivor()
	if sent and survivor == null:
		survivor = folk.newcomer()
		survivor.wpos = interior.survivor_spot
		survivor.sync()
	cam_limits = [cam.limit_left, cam.limit_top, cam.limit_right, cam.limit_bottom]
	cam.limit_left = -10000000
	cam.limit_top = -10000000
	cam.limit_right = 10000000
	cam.limit_bottom = 10000000
	_move_party(interior.spawn)
	_show_drops()
	edge_rect.visible = false
	fade = 1.0
	sfx("click", hero.wpos, -4.0, 0.6)
	var name: String = Quests.kind_name(d.kind)
	show_msg("Inside the %s. It's dark in here: %s for the flashlight, but the beam wakes the dead." % [name, by_device("Light", "D-Up", "Q")] if not light_ok or not hero.light_on else "Inside the %s. Keep the beam off the sleepers." % name)
	_quest_event("enter", {"pos": d.pos})


func leave() -> void:
	var i := loot.find(door_l)
	var st := {"caches": [], "dead": []}
	for c in interior.caches:
		st.caches.append([c.searched, c.get("items"), c.get("opened", false)])
	for z in zombies.duplicate():
		if z.indoor:
			if not z.dead:
				st.dead.append(z.get_meta("spot"))
			remove_zombie(z)
	room_state[i] = st
	loot.resize(town_loot_n)
	interior.free_all()
	interior = null
	cam.limit_left = cam_limits[0]
	cam.limit_top = cam_limits[1]
	cam.limit_right = cam_limits[2]
	cam.limit_bottom = cam_limits[3]
	_move_party(push_out(door_l.pos + Vector2(0, 6), hero.radius))
	edge_rect.visible = true
	fade = 1.0
	door_l = null
	_show_drops()


# Rook, and the survivor if they're following, to a new spot (through a door)
func _move_party(p: Vector2) -> void:
	hero.wpos = p
	hero.goto_path = PackedVector2Array()
	goto_mark = Vector2.INF
	hero.sync()
	cam_smooth = iso(p)
	cam.position = cam_smooth
	if survivor != null and survivor.state == "follow":
		survivor.wpos = push_out(p + Vector2(-8, 4), survivor.radius)
		survivor.path = PackedVector2Array()
		survivor.sync()


func _update_interior(delta: float) -> void:
	fade = maxf(0.0, fade - delta * 2.5)
	if survivor != null:
		survivor.tick(delta)
		if survivor.state == "follow" and in_base(survivor.wpos) and not quests.task().get("type", "") in ["enter", "rescue", "escort"]:
			folk.join(survivor)  # safe
			survivor = null
	if interior != null and hero.wpos.y > interior.bounds.end.y + 1.0:
		leave()


# where the dead last saw Rook: the door he went in by while he's inside
func hero_seen_pos() -> Vector2:
	return door_l.pos if interior != null else hero.wpos


func zombie_woke(z) -> void:
	groan(z.wpos, 0.8)
	shake = maxf(shake, 0.5)
	fx.append({"type": "text", "pos": z.wpos, "text": "!", "t": 0.0, "life": 1.0})


func survivor_died() -> void:
	show_msg("%s is dead." % survivor.who)
	if interior == null:  # (the inside of a building isn't a place on the map: no body to come back to)
		folk.leave_body(survivor)
	_quest_event("survivor_dead", {})
	_clear_survivor()


func _clear_survivor() -> void:
	if survivor != null:
		survivor.ghost.queue_free()
		survivor.queue_free()
		survivor = null


# the door of the building the rescue sends Rook into
func _rescue_door() -> Vector2:
	for t in quests.cur.get("tasks", []):
		if t.type == "enter":
			return t.pos
	return Vector2.INF
var town_id := 1  # which town layout the map was exported from; saves from another layout skip loot  # updated every frame


func _hugging_building() -> bool:
	for r in building_rects:
		if r.grow(hero.radius + HUG_DIST).has_point(hero.wpos):
			return true
	return false


func _ray_rect(o: Vector2, d: Vector2, r: Rect2) -> float:
	# distance along the ray to where it enters the rect, or INF
	var t0 := -INF
	var t1 := INF
	for a in 2:
		if absf(d[a]) < 0.00001:
			if o[a] < r.position[a] or o[a] > r.end[a]:
				return INF
			continue
		var ta := (r.position[a] - o[a]) / d[a]
		var tb := (r.end[a] - o[a]) / d[a]
		t0 = maxf(t0, minf(ta, tb))
		t1 = minf(t1, maxf(ta, tb))
	return t0 if t0 <= t1 and t0 >= 0.0 else INF


func push_out(p: Vector2, rad: float) -> Vector2:
	p = walk_clamp(p)
	for r in rects:
		p = _push(p, rad, r)
	for b in barricades:
		p = _push(p, rad, b.rect)
	if interior != null:
		for r in interior.solids:
			p = _push(p, rad, r)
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
	l.texture_scale = radius * WS * 2.0 / 128.0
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
	flame_mat.set_shader_parameter("t", time)
	smoke_mat.set_shader_parameter("t", time)
	# the flashlight only works at night and in the last 20 s of dusk; daylight switches it off
	light_ok = is_night or DAY_LEN - phase_t < 20.0
	if interior != null:  # indoors it's dark at any hour; the windows let a little day in
		var dl := clampf((lum - 0.25) / 0.5, 0.0, 1.0)
		ambient.color = interior.ambient(dl)
		interior.update_lights(time, dl)
		hero.flash.energy = 1.3
		light_ok = true
	if not light_ok:
		hero.light_on = false
	hero.flash.visible = not hero.dead and hero.light_on


# ---------- game loop ----------

func _process(delta: float) -> void:
	touch.tick(delta)
	# mouse crosshair only while the mouse is in use (always on menus so they can be clicked)
	var menu := home or show_help or inv_open or panel != "" or paused or game_over or quest_fail
	var want := Input.MOUSE_MODE_VISIBLE if menu or (not pad_active and Time.get_ticks_msec() - mouse_move_ms < AIM_SHOW_MS) else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != want:
		Input.mouse_mode = want
	click_block = (click_block or menu or touch.on) and Input.is_action_pressed("goto")
	if home:
		hud.msg.visible = false
		if intro:
			_intro_tick(delta)
		else:
			_home_tick()
		_update_lights()
		hud.ctl.queue_redraw()
		return
	if game_over:
		# dead: only "Try again" works; every other control is ignored
		show_help = false
		inv_open = false
		panel = ""
		paused = false
		time += delta
		var ready := Time.get_ticks_msec() - over_ms > 900
		var click := Input.is_action_just_pressed("goto") and over_btn.has_point(pointer())
		if ready and (Input.is_action_just_pressed("restart") or Input.is_action_just_pressed("nav_ok") or click):
			Engine.set_meta("ds_skip_home", true)
			get_tree().reload_current_scene()
		_update_hud()
		fx_node.queue_redraw()
		return
	var bag_was_open := inv_open  # the press that closes the bag does nothing in the cache under it
	if Input.is_action_just_pressed("back") and paused and pause_confirm:
		pause_confirm = false
	elif Input.is_action_just_pressed("back") and (show_help or inv_open or paused or panel != "" or place_mode):
		# controller B works like Esc: closes the Controls page, the inventory, the pause screen, or build mode
		_cancel_build()
		if not show_help and not inv_open:
			panel = ""
		show_help = false
		inv_open = false
		paused = false
		melee_block = true  # B is also melee: the press that closes a menu must not swing the bat
	elif Input.is_action_just_pressed("help"):
		show_help = not show_help
		inv_open = false
		help_tab = -1
	elif show_help:
		# Settings: Tab / LB / RB switch General and Controls. General: up / down pick Music, Sounds, Updates or Auto heal,
		# left / right set the level, A / Enter turns a switch on and off. Controls: left / right switch keyboard and controller.
		if Input.is_action_just_pressed("inventory") or Input.is_action_just_pressed("build"):
			set_tab = 1 - set_tab
		var d := int(Input.is_action_just_pressed("nav_right")) - int(Input.is_action_just_pressed("nav_left"))
		if set_tab == 0:
			if Input.is_action_just_pressed("nav_up"):
				set_sel = posmod(set_sel - 1, 4)
			if Input.is_action_just_pressed("nav_down"):
				set_sel = (set_sel + 1) % 4
			if d != 0:
				if set_sel == 0:
					_set_music(music_level + d, true)
				elif set_sel == 1:
					_set_sound(sound_level + d)
				elif set_sel == 2:
					_set_update_check(d > 0)
				else:
					_set_auto_heal(auto_heal + d)
			if Input.is_action_just_pressed("nav_ok") and set_sel == 3:
				_set_auto_heal(0 if auto_heal > 0 else 5)
			if Input.is_action_just_pressed("nav_ok") and set_sel == 2:
				_set_update_check(not update_check)
			if Input.is_action_just_pressed("nav_ok") and set_sel == 0:
				_set_music(music_level if music_level > 0 else 5, not music_on or music_level == 0)
		elif d != 0:
			help_tab = posmod(_ctl_tab() + d, 3)
		if Input.is_action_just_pressed("goto"):
			var m: Vector2 = pointer()
			for t in set_tabs:
				if t.rect.has_point(m):
					set_tab = t.i
			if set_tab == 1:
				for t in help_tabs:
					if t.rect.has_point(m):
						help_tab = t.i
			else:
				for i in set_rows.size():
					if set_rows[i].has_point(m):
						set_sel = i
						if i == 0:
							_music_click(set_rows[i], m)
						elif i == 2:
							_set_update_check(not update_check)
						elif i == 3 and not _music_bar_rect(set_rows[i]).grow(2).has_point(m):
							_set_auto_heal(0 if auto_heal > 0 else 5)
						elif _music_bar_rect(set_rows[i]).grow(2).has_point(m):
							var bar := _music_bar_rect(set_rows[i])
							var level := int(ceil((m.x - bar.position.x) / bar.size.x * 10.0))
							if i == 3:
								_set_auto_heal(level)
							else:
								_set_sound(level)
	if place_mode and not paused and not show_help and panel == "" and BUILD_ENDS.any(func(a): return Input.is_action_just_pressed(a) and not (a == "fire" and pad_active)):
		_cancel_build()  # and Rook does what was asked (on a controller RT puts the thing up instead)
	if (Input.is_action_just_pressed("inventory") or Input.is_action_just_pressed("inventory_home")) and not game_over and not show_help and not paused and not quest_fail and panel in ["", "loot"]:
		inv_open = not inv_open
		inv_sel = ["pistol", "shotgun", "bat"].find(hero.weapon)
	elif inv_open:
		# D-pad, left stick or arrow keys move the focus; A / Enter / E picks it
		# cards: the three weapons (0-2, a column), then the bag slots (a grid of INV_COLS)
		var last := 2 + bag_slots()
		if Input.is_action_just_pressed("nav_up"):
			inv_sel = inv_sel - 1 if inv_sel <= 2 else (inv_sel - INV_COLS if inv_sel - INV_COLS >= 3 else 2)
		if Input.is_action_just_pressed("nav_down"):
			inv_sel = inv_sel + 1 if inv_sel <= 2 else mini(inv_sel + INV_COLS, last)
		if Input.is_action_just_pressed("nav_left") and inv_sel > 3:
			inv_sel -= 1
		if Input.is_action_just_pressed("nav_right") and inv_sel >= 3:
			inv_sel = mini(inv_sel + 1, last)
		inv_sel = clampi(inv_sel, 0, last)
		if Input.is_action_just_pressed("nav_ok") and inv_sel < inv_cards.size():
			_inv_use(inv_cards[inv_sel].id)
		elif Input.is_action_just_pressed("reload"):
			var at: Vector2 = pointer()
			for n in inv_cards.size():  # with the mouse: what it points at
				if not pad_active and inv_cards[n].rect.has_point(at) and Time.get_ticks_msec() - mouse_move_ms < 3000:
					inv_sel = n
			_drop_slot(inv_sel - 3)
	if Input.is_action_just_pressed("minimap") and not game_over and not show_help and not paused:
		minimap_on = not minimap_on
		var cf := ConfigFile.new()
		cf.load(PROFILE_PATH)
		cf.set_value("hud", "minimap", minimap_on)
		cf.save(PROFILE_PATH)
	if Input.is_action_just_pressed("pause") and not game_over and not quest_fail:
		if show_help or inv_open:
			show_help = false
			inv_open = false
		elif panel != "":
			panel = ""
		elif place_mode and not paused:
			_cancel_build()
		else:
			paused = not paused
			pause_confirm = false
			pause_sel = 0
	if Input.is_action_just_pressed("next_weapon") and not paused and not show_help and panel == "":
		var order := ["pistol", "shotgun", "bat"] if hero.has_shotgun else ["pistol", "bat"]
		_equip(order[(order.find(hero.weapon) + 1) % order.size()])
	for i in 3:
		if Input.is_action_just_pressed("slot%d" % (i + 1)) and not paused and not show_help and panel == "":
			if place_mode:
				_pick_build(BUILDS.keys()[i])
			else:
				_equip(["pistol", "shotgun", "bat"][i])
	if inv_open and Input.is_action_just_pressed("goto"):
		var m: Vector2 = pointer()
		for n in inv_cards.size():
			if inv_cards[n].rect.has_point(m):
				inv_sel = n
				if not touch.on:  # a finger only picks it; the Use and Drop buttons do the rest
					_inv_use(inv_cards[n].id)
	elif inv_open and not pad_active and Input.is_action_just_pressed("fire"):  # right click
		for n in inv_cards.size():
			if inv_cards[n].rect.has_point(pointer()):
				inv_sel = n
				_drop_slot(n - 3)
	if paused and not show_help:
		_pause_tick()
	if quest_fail and not paused and not show_help:
		_quest_fail_tick()
	var in_panel := panel != ""  # the press that closes it does nothing else
	if in_panel and not show_help and not inv_open and not bag_was_open:
		_panel_tick()
	if paused or show_help or inv_open or quest_fail or in_panel:
		# the world is frozen: no camera, crosshair or other game controls until it's closed
		_update_hud()
		fx_node.queue_redraw()
		return
	time += delta
	if Input.is_action_just_pressed("fullscreen"):
		var fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if fs else DisplayServer.WINDOW_MODE_FULLSCREEN)
	if Input.is_action_just_pressed("flashlight") and not hero.dead:
		if light_ok:
			hero.light_on = not hero.light_on
			sfx("click", hero.wpos, -4.0)
		else:
			show_msg("It's daylight. The flashlight works once it gets dark.")
	var can_skip: bool = not is_night and not place_mode and not hero.dead  # (D-pad left turns a barricade in build mode)
	if can_skip and DAY_LEN - phase_t > SKIP_LEN:
		if Input.is_action_just_pressed("skip"):
			show_msg("You can jump to nightfall in the last 5 minutes of the day.")
		can_skip = false
	skip_t = skip_t + delta if can_skip and Input.is_action_pressed("skip") else 0.0
	if skip_t >= SKIP_HOLD:
		skip_t = 0.0
		phase_t = DAY_LEN
	if place_mode and Input.is_action_just_pressed("build_alt"):  # D-pad right: the next one that's open
		var ids := BUILDS.keys().filter(unlocked)
		_pick_build(ids[(ids.find(place_kind) + 1) % ids.size()])
	elif Input.is_action_just_pressed("build") or Input.is_action_just_pressed("build_alt"):
		if place_mode:  # pressed again: turn it
			place_vertical = not place_vertical
		place_mode = true
	if Input.is_action_just_pressed("rotate"):
		place_vertical = not place_vertical
	if place_mode and not click_block and (Input.is_action_just_pressed("goto") or (pad_active and Input.is_action_just_pressed("fire"))):
		var on_row := false
		for b in (build_rows if Input.is_action_just_pressed("goto") else []):
			if b[0].has_point(pointer()):
				_pick_build(b[1])
				on_row = true
		if not on_row:
			_order_build(cursor_world())
	elif not place_mode and not click_block and not hero.dead and Input.is_action_just_pressed("goto") and _mouse_on_hero():
		# clicking Rook selects him: while selected he turns to face the nearest dead and aims at it
		hero_selected = not hero_selected
		sfx("click", hero.wpos, -8.0)
		goto_t = 99.0  # holding the button after selecting doesn't start a walk
	elif not place_mode and not click_block and not hero.dead and Input.is_action_pressed("goto"):
		goto_t -= delta
		if Input.is_action_just_pressed("goto") or goto_t <= 0.0:
			# click (or hold) to walk there; clicking a supply spot walks to it; searching is always E
			goto_t = 0.25
			var target := mouse_world()
			var on_map = _minimap_pick() if Input.is_action_just_pressed("goto") else null
			if on_map != null:
				target = on_map
				goto_t = 99.0  # the minimap scrolls as he walks: one click, one place
			var l = loot_near(target)
			if l != null:
				target = l.pos
			hero.walk_to(target)
			goto_mark = target
	_tick_build_order()
	_tick_spikes(delta)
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
		if _alive_count() < roundi(22 * df("count")) and spawn_cd <= 0.0:
			spawn_cd = 2.0
			spawn_zombie(_spawn_point_day(), "walker" if randf() < 0.8 else "crawler")

	if melee_block and not Input.is_action_pressed("melee"):
		melee_block = false
	hero.tick(delta)
	hugging = not hero.dead and _hugging_building()
	_update_interior(delta)
	folk.tick(delta)
	_quest_event("tick", {"pos": hero.wpos, "in_base": in_base(hero.wpos), "survivor_home": survivor != null and survivor.state == "follow" and in_base(survivor.wpos), "riding": hero.riding != null, "scrap": scrap, "meds": meds,
		"chased": zombies.any(func(z): return not z.dead and z.chasing)})
	for z in zombies.duplicate():
		z.tick(delta)
	_separate()
	_update_ghosts()
	_update_camera(delta)
	_update_fog(delta)
	_update_edge_fog()

	for f in fx:
		f.t += delta
	fx = fx.filter(func(f): return f.t < f.life)
	msg_t -= delta
	if not cheer.is_empty():
		cheer.t += delta
		if cheer.t >= CHEER_LEN:
			cheer = {}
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


func df(k: String) -> float:
	return DIFF[quests.diff][k]


func _alive_count() -> int:
	return zombies.filter(func(z): return not z.dead).size()


func _start_night() -> void:
	folk.dusk()
	is_night = true
	phase_t = 0.0
	spawn_total = roundi((24 + 14 * (day - 1)) * df("count"))
	spawn_left = spawn_total
	spawn_cd = 2.0
	show_msg("Night %d. They're coming. Hold the base." % day)
	_quest_event("dusk", {"in_base": in_base(hero.wpos), "core_frac": core_hp / CORE_MAX})


func _start_day() -> void:
	is_night = false
	phase_t = 0.0
	day += 1
	room_state.clear()  # buildings restock, and new dead wander in
	for l in loot:
		l.searched = false
		l.erase("items")
		l.erase("opened")  # restocked: searching it counts again
	show_msg("Dawn. You survived night %d. The town has been restocked." % (day - 1))
	_quest_event("dawn", {"core_frac": core_hp / CORE_MAX})
	folk.dawn()  # after the quest has judged the night
	save_game()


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
		if p.distance_to(hero.wpos) > 200.0 and not Rect2(Vector2(30, 360) + BASE_OFS, Vector2(240, 180)).has_point(p):
			return p
	return Vector2(map_info.map, map_info.map) * 0.8


func _spawn_point_night() -> Vector2:
	# the horde gathers in the dark 380-600 units from the base, out of Rook's sight
	for i in 16:
		var p := CORE + Vector2.from_angle(randf() * TAU) * randf_range(380.0, 600.0)
		p = walk_clamp(p)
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
	_quest_event("kill", {"zombie": z.kind, "weapon": z.last_weapon, "night": is_night, "shrieked": z.shrieked})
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
	for o in folk.people:
		if o.wpos.distance_to(p) < r:
			o.hurt(dmg)
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < r:
			z.damage(dmg, (z.wpos - p).normalized(), "blast")
	for b in barricades.duplicate():
		if b.rect.grow(r * 0.5).has_point(p):
			damage_barricade(b, dmg)


func scream(p: Vector2) -> void:
	fx.append({"type": "ring", "pos": p, "t": 0.0, "life": 0.8})
	sfx("scream", p, 0.0)
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < 170.0:
			z.frenzy = 7.0
			z.chasing = true
			z.target = "hero"


func noise(p: Vector2, r: float, gunfire := false) -> void:
	# every noise is Rook's: zombies within earshot chase him until he gets far enough away (zombie.gd LOSE_DIST).
	# Crouched or crawling, Rook's noises go unheard; only gunfire still carries.
	if hero.stance != 0 and not gunfire:
		return
	r *= df("sense")
	for z in zombies:
		if z.dead or z.wpos.distance_to(p) >= r or z.target is Dictionary:
			continue
		if hugging:
			z.chasing = false  # Rook is in cover: they come to the sound, not for him
			z.target = p + Vector2(randf_range(-20, 20), randf_range(-20, 20))
			z.heard_t = 8.0
			continue
		z.chasing = true
		z.target = "hero"


func raycast_zombie(o: Vector2, d: Vector2, rng: float) -> Dictionary:
	# bullets stop at the first building wall; the result has "t" (and "z" only if a zombie was hit)
	var best := {}
	var bt := rng
	for r in building_rects + (interior.walls if interior != null else []):
		var wt := _ray_rect(o, d, r)
		if wt < bt:
			bt = wt
			best = {"t": wt}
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
			z.damage(dmg, rel.normalized(), "bat")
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
	core_hp -= d * df("core")
	if core_hp <= 0.0:
		core_hp = 0.0
		end_game("The generator is destroyed. The base has fallen.")


func end_game(why: String) -> void:
	if game_over:
		return
	game_over = true
	over_why = why
	over_ms = Time.get_ticks_msec()
	DirAccess.remove_absolute(_slot_path(slot))  # death is final: "Try again" starts a fresh run in this slot
	quests.restart_quest()  # ...but finished quests stay finished; only the current one starts over
	_quest_save()
	slots[slot - 1] = null
	save_info = null


# ---------- quests ----------

func _quest_path(i: int) -> String:
	return "user://quests%d.json" % i


const BASE_AREA := Rect2(Vector2(30, 360) + BASE_OFS, Vector2(240, 180))


func in_base(p: Vector2) -> bool:
	return BASE_AREA.has_point(p)


func _quest_world() -> Dictionary:
	var places := {}
	for l in loot.slice(0, town_loot_n):
		var k: String = l.get("kind", "")
		if not places.has(k):
			places[k] = []
		places[k].append(l.pos)
	return {"places": places, "base": BASE_AREA.get_center()}


const DUSK_LEN := 180.0  # the last stretch of daylight that counts as dusk for quests (s)


func _is_dusk() -> bool:
	return is_night or DAY_LEN - phase_t <= DUSK_LEN


func _quest_save() -> void:
	if demo:
		return
	var f := FileAccess.open(_quest_path(slot), FileAccess.WRITE)
	f.store_string(JSON.stringify(quests.to_dict()))
	f.close()


func _quest_load() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(_quest_path(slot))) if FileAccess.file_exists(_quest_path(slot)) else null
	quests = Quests.from_dict(d if d is Dictionary else {})


func _quest_next(announce := true) -> void:
	# roll the next quest; seeded from the deal so the same slot rolls the same quest again
	var rng := RandomNumberGenerator.new()
	rng.seed = quests.seed_val + quests.done * 7919
	quests.start_next(_quest_world(), rng)
	if announce and not quests.cur.is_empty():
		show_msg("New quest: %s. %s." % [quests.cur.name, quests.task().text])


func _quest_begin() -> void:
	_quest_load()
	if quests.order.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = randi()
		quests.deal(rng)
		quests.diff = new_diff
		_quest_next()
	elif quests.cur.is_empty() and not quests.all_done():
		_quest_next()
	_quest_save()


func _quest_event(kind: String, d: Dictionary) -> void:
	if demo or game_over or quests.cur.is_empty():
		return
	var qname: String = quests.cur.name
	var level: String = quests.cur.level
	var pays := quests.reward(level)
	var open := UNLOCK.keys().filter(unlocked)
	match quests.event(kind, d):
		"task":
			show_msg("Task done. Next: %s." % quests.task().text)
			_quest_save()
		"quest":
			_quest_next(false)
			_celebrate(qname, level, pays, UNLOCK.keys().filter(func(k): return unlocked(k) and not k in open))
			_quest_save()
		"fail":
			quest_fail = true
			quest_fail_ms = Time.get_ticks_msec()
			sfx("quest_fail", hero.wpos, -3.0)
			if pad_active:
				Input.start_joy_vibration(0, 0.35, 0.0, 0.6)


func _slot_quests(i: int) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(_quest_path(i))) if FileAccess.file_exists(_quest_path(i)) else null
	return d if d is Dictionary else {}


var quest_fail_sel := 0
var quest_fail_rows: Array = []
var quest_fail_ms := -100000  # when it failed; the game stands still meanwhile, so this runs on the real clock
const FAIL_CHOICE := 2.0  # the two choices come up (and take input) after this long (s), so a click meant for a fight can't pick one
const FAIL_WORDS := {  # by the task that failed
	"home": "Night fell before you made it back, %s.",
	"survive": "The night took too much, %s.",
	"rescue": "They were waiting for you, %s.",
	"escort": "They almost made it home, %s."}


func _quest_fail_tick() -> void:
	if Time.get_ticks_msec() - quest_fail_ms < FAIL_CHOICE * 1000.0:
		return
	if Input.is_action_just_pressed("nav_left") or Input.is_action_just_pressed("nav_right") or Input.is_action_just_pressed("nav_up") or Input.is_action_just_pressed("nav_down"):
		quest_fail_sel = 1 - quest_fail_sel
	if save_info == null:
		quest_fail_sel = 1  # no save to go back to: only "Restart quest"
	var m: Vector2 = pointer()
	for r in quest_fail_rows:
		if r[0].has_point(m) and Time.get_ticks_msec() - mouse_move_ms < 100 and (r[1] == 1 or save_info != null):
			quest_fail_sel = r[1]
	if Input.is_action_just_pressed("nav_ok"):
		_quest_fail_pick(quest_fail_sel)
	elif Input.is_action_just_pressed("goto"):
		for r in quest_fail_rows:
			if r[0].has_point(m) and (r[1] == 1 or save_info != null):
				_quest_fail_pick(r[1])


# the quest done celebration's sad twin: the colour drains out, the letters sag, ash falls
func _draw_quest_fail(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var t := (Time.get_ticks_msec() - quest_fail_ms) / 1000.0
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.03, 0.04, 0.07, 0.72 * clampf(t / 0.9, 0.0, 1.0)))
	# ash drifting down the whole screen (worked out from t, nothing stored)
	for i in 70:
		var r1 := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var r2 := fposmod(sin(i * 78.233) * 12543.123, 1.0)
		var p := Vector2(r1 * vp.x + sin(t * 0.7 + i) * 9.0, fposmod(r2 * vp.y + t * (9.0 + 12.0 * r1), vp.y))
		c.draw_rect(Rect2(p.floor(), Vector2(1, 1) if i % 3 else Vector2(2, 2)), Color(0.72, 0.74, 0.78, (0.3 + 0.45 * r2) * clampf(t / 1.5, 0.0, 1.0)))
	var W := 300.0
	var H := 132.0
	var a0 := clampf(t / 0.6, 0.0, 1.0)
	var box := Rect2(((vp - Vector2(W, H)) / 2.0).floor(), Vector2(W, H))
	var worn := Color(0.62, 0.3, 0.27)  # the usual red, drained
	c.draw_style_box(_sb(Color(C_PANEL, 0.92 * a0), Color(worn, 0.8 * a0)), box)
	# the title: letters settle one by one, then sink and lean, each its own amount
	var title := "QUEST FAILED"
	var x := vp.x / 2.0 - ui_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	for i in title.length():
		var cw := ui_font.get_string_size(title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var a := clampf((t - 0.2 - 0.07 * i) / 0.5, 0.0, 1.0)
		var sag := ease(clampf((t - 1.1 - 0.05 * i) / 1.2, 0.0, 1.0), -2.0)
		var own := fposmod(sin(i * 4.7 + 1.3) * 917.3, 1.0)
		var at := Vector2(x + cw, box.position.y + 34 - 5.0 * (1.0 - a) + sag * (1.0 + 4.0 * own))
		for pass_ in [[Vector2(2, 2), Color(0, 0, 0, 0.9 * a)], [Vector2.ZERO, Color(worn.lightened(0.18), a)]]:
			c.draw_set_transform(at + pass_[0], sag * (own - 0.5) * 0.22, Vector2(2, 2))
			c.draw_string(ui_font, Vector2(-cw / 2.0, 0), title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pass_[1])
		x += cw * 2.0
	c.draw_set_transform(Vector2.ZERO)
	# which quest, what was lost, and a little hope
	var words: String = FAIL_WORDS.get(quests.task().get("type", ""), "Not this time, %s.") % player_name.strip_edges()
	_t(box.position + Vector2(0, 58), str(quests.cur.get("name", "")), 8, Color(C_TEXT, clampf((t - 0.9) / 0.4, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, W)
	_t(box.position + Vector2(0, 73), words, 8, Color(C_MUTE.lightened(0.15), clampf((t - 1.2) / 0.4, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, W)
	_t(box.position + Vector2(0, 87), "The points you earned are still yours.", 7, Color(C_MUTE, clampf((t - 1.5) / 0.4, 0.0, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, W)
	quest_fail_rows.clear()
	if t < FAIL_CHOICE:
		return
	for i in 2:
		var off := i == 0 and save_info == null
		var b := Rect2(box.position + Vector2(20 + i * (W - 40) / 2.0 + 4 * i, 99), Vector2((W - 48) / 2.0, 22))
		var sel := i == quest_fail_sel
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else C_PANEL, C_AMBER if sel else C_EDGE, 3), b)
		_t(b.position + Vector2(0, 15), ["LOAD LAST SAVED", "RESTART QUEST"][i], 8, C_MUTE if off else (C_TEXT if sel else C_MUTE), HORIZONTAL_ALIGNMENT_CENTER, b.size.x)
		quest_fail_rows.append([b, i])


func _quest_target() -> Variant:
	# where the current task points: a marked place, the base for "home" and "survive", or the nearest cache to loot
	var t := quests.task()
	if t.is_empty():
		return null
	var target = _quest_target_town(t)
	if interior != null and target != null and not interior.bounds.grow(20.0).has_point(target):
		return interior.exit_pos  # the way there starts back out the door
	return target


func _quest_target_town(t: Dictionary) -> Variant:
	if t.type == "rescue":
		return survivor.wpos if survivor != null else _rescue_door()
	if t.type == "escort":
		return BASE_AREA.get_center() if interior == null else interior.exit_pos
	if t.has("pos") and t.pos != Vector2.ZERO:
		return t.pos
	if t.type == "reach_all":
		var left: Array = quests.unvisited()
		left.sort_custom(func(a, b): return hero.wpos.distance_to(a) < hero.wpos.distance_to(b))
		return left[0] if not left.is_empty() else null
	if t.type == "search":
		# the nearest spot of that kind still to search (or the nearest of the kind, if all are done till dawn)
		var best = null
		var best_any = null
		for l in loot:
			if not l.get("kind", "") in t.kinds:
				continue
			if best_any == null or hero.wpos.distance_to(l.pos) < hero.wpos.distance_to(best_any):
				best_any = l.pos
			if not l.searched and not l.get("opened", false) and (best == null or hero.wpos.distance_to(l.pos) < hero.wpos.distance_to(best)):
				best = l.pos  # one he already opened doesn't count again before dawn
		return best if best != null else best_any
	if t.type in ["home", "survive", "build"]:
		return BASE_AREA.get_center()
	if t.type == "collect":
		var best = null
		for l in loot:
			if not l.searched and (best == null or hero.wpos.distance_to(l.pos) < hero.wpos.distance_to(best)):
				best = l.pos
		return best
	return null


func _quest_line(t: Dictionary) -> String:
	var line: String = t.text
	if int(t.get("n", 1)) > 1 and t.type in ["search", "kill", "kill_with", "kill_each", "reach_all", "build"]:
		line += "  %d/%d" % [int(quests.cur.prog), int(t.n)]
	elif t.type == "collect":
		line += "  %d/%d" % [mini(scrap if t.res == "scrap" else meds, int(t.n)), int(t.n)]
	var z: String = t.get("zombie", "")
	if z == "riot" and day < 2:
		line += " (riot zombies come out from night 2)"
	elif z in ["runner", "bloater", "riot"] and not is_night:
		line += " (they come out at night)"
	if t.type == "kill_each":
		line = "Kill one of each: " + ", ".join(quests.missing())
	if t.get("when", "") == "dusk" and not _is_dusk():
		line += " (3 min before night)"
	elif t.get("when", "") == "night" and not is_night:
		line += " (wait for night)"
	if t.type == "search" and not loot.any(func(l): return l.get("kind", "") in t.kinds and not l.searched and not l.get("opened", false)):
		line += " (restocks at dawn)"
	if t.type == "reach_unseen" and quests.cur.get("spoiled", false):
		line = "Spotted. Lose them, then come back."
	return line


func _draw_quest(vp: Vector2) -> void:
	if demo or quests.order.is_empty():
		return
	var c: Control = hud.ctl
	var t := quests.task()
	var line := "Every quest in this town is finished." if t.is_empty() else _quest_line(t)
	var lines := _wrap(line, 6, 168.0)
	var r := Rect2(8, 76, 184, 25 + 11 * lines.size())  # as wide as the stat panel above; a long task makes it taller
	c.draw_style_box(_sb(C_PANEL, C_EDGE), r)
	var x := r.position.x + 8
	_t(Vector2(x, r.position.y + 13), "%d pts" % quests.points, 7, C_AMBER, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 16)
	for i in lines.size():
		_t(Vector2(x, r.position.y + 27 + 11 * i), lines[i], 6, C_MUTE if t.is_empty() else C_TEXT)
	if t.is_empty():
		_t(Vector2(x, r.position.y + 13), "QUESTS DONE", 7, C_AMBER)
		return
	_t(Vector2(x, r.position.y + 13), "%s  %d/%d" % [str(quests.cur.name).to_upper(), int(quests.cur.step) + 1, quests.cur.tasks.size()], 7, C_AMBER)
	# marker: on screen, a ring on the ground and a badge with the task's icon above it;
	# off screen, the badge sits on the screen edge with a notch toward the place and the distance under it
	if interior == null and folk.people.any(func(p): return p.state == "down"):
		return  # somebody is down: that marker comes first
	var target = _quest_target()
	if target == null or paused or show_help or inv_open or quest_fail or panel != "":
		return
	var ct := get_viewport().get_canvas_transform()
	var sp: Vector2 = ct * iso(target)
	var pulse := 0.5 + 0.5 * sin(time * 4.0)
	var icon := _task_icon(t)
	if Rect2(Vector2(8, 8), vp - Vector2(16, 16)).has_point(sp):
		# ring on the ground: a fixed ring and one that swells and fades, squashed to lie flat
		var grow := fmod(time, 1.4) / 1.4
		c.draw_set_transform(sp, 0.0, Vector2(1, 0.5))
		c.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 32, MARK_INK, 3.0)
		c.draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 32, C_AMBER, 1.0)
		c.draw_arc(Vector2.ZERO, 12.0 + 10.0 * grow, 0.0, TAU, 32, Color(C_AMBER, 0.7 * (1.0 - grow)), 1.0)
		c.draw_set_transform(Vector2.ZERO)
		var bc := sp + Vector2(0, -36 - 2 * pulse)
		c.draw_line(bc + Vector2(0, 12), sp + Vector2(0, -3), Color(C_AMBER, 0.5), 1.0)
		_marker_badge(bc, icon, Vector2(0, 1))
		return
	_edge_mark(vp, sp, icon, "%d m" % int(round(hero.wpos.distance_to(target) / M_UNITS)))


# a badge on the edge of the screen, pointing at a place off it (sp: where that is in screen terms)
func _edge_mark(vp: Vector2, sp: Vector2, icon: String, under: String) -> void:
	var ctr := vp / 2.0
	var d := (sp - ctr).normalized()
	var inner := Rect2(Vector2(30, 34), vp - Vector2(60, 84))  # clear of the corner hints at the bottom
	var k := minf(absf((inner.size.x / 2.0) / d.x) if d.x != 0 else INF, absf((inner.size.y / 2.0) / d.y) if d.y != 0 else INF)
	var bc := _clear_of_bars(ctr + d * k, vp)
	_marker_badge(bc, icon, d)
	_t(bc + Vector2(-20, 24), under, 6, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, 40)


# whoever is down: how long they have, over their head or on the screen's edge
func _draw_down(vp: Vector2) -> void:
	if interior != null or paused or show_help or inv_open or quest_fail or panel != "":
		return
	if folk.bury_t > 0.0:
		_hbar(Rect2(get_viewport().get_canvas_transform() * iso(hero.wpos) + Vector2(-20, -40), Vector2(40, 4)), folk.bury_t / Folk.BURY_LEN, C_AMBER)
	for p in folk.people:
		if p.state != "down":
			continue
		var sp: Vector2 = get_viewport().get_canvas_transform() * iso(p.wpos)
		var left := "%s  %d s" % [p.who, ceili(p.down_t)]
		if not Rect2(Vector2(8, 8), vp - Vector2(16, 16)).has_point(sp):
			_edge_mark(vp, sp, "meds", "%d s" % ceili(p.down_t))
			continue
		_t(sp + Vector2(-40, -32), left, 7, C_RED, HORIZONTAL_ALIGNMENT_CENTER, 80)
		_hbar(Rect2(sp + Vector2(-20, -28), Vector2(40, 4)), p.help_t / Folk.HELP_LEN if p.help_t > 0.0 else p.down_t / Folk.DOWN_LEN, C_AMBER if p.help_t > 0.0 else C_RED)


# what stands along the bottom of the screen right now: quick bar, corner hints, and the build row or a cache's box
func _bars(vp: Vector2) -> Array:
	var out := [Rect2(vp.x / 2.0 - 98, vp.y - 30, 196, 30), Rect2(vp.x - 135, vp.y - 24, 135, 24)]
	if touch.on:
		out = touch.spots(vp).values()
	elif update_new and update_check:
		out.append(Rect2(vp.x - 135, vp.y - 40, 135, 16))
	if place_mode and not touch.on:
		out.append(Rect2(vp.x / 2.0 - 160, vp.y - 76, 320, 46))
	if peek_r.has_area():
		out.append(peek_r)
	return out


# where the quest badge (and the distance under it) goes so it doesn't cover any of them: straight up
func _clear_of_bars(p: Vector2, vp: Vector2) -> Vector2:
	var bars := _bars(vp)
	bars.sort_custom(func(a, b): return a.position.y > b.position.y)  # lowest first: moving up can meet the next
	for r in bars:
		if r.intersects(Rect2(p - Vector2(16, 14), Vector2(32, 42))):
			p.y = r.position.y - 30
	return p


const MINI_SPAN := 0.4  # share of the whole map the minimap shows around Rook

var mini_src := Rect2()  # the part of the ground image (iso pixels) the minimap shows this frame


func _mini(p: Vector2, r: Rect2) -> Vector2:
	# world point to a spot on the minimap
	var q := (iso(p) + Vector2(map_info.ox, map_info.oy) - mini_src.position) / mini_src.size
	return (r.position + q * r.size).floor()


func _mini_box(vp: Vector2) -> Rect2:
	var W := 164.0
	return Rect2(vp.x - 8 - W, 76, W, floorf(W * map_info.h / map_info.w) + 8)


# the place in town under the cursor when it's on the minimap, else null
func _minimap_pick() -> Variant:
	var r := _mini_box(hud.ctl.size).grow(-4)
	var m: Vector2 = pointer()
	if not minimap_on or interior != null or not r.has_point(m):
		return null
	var q := (m - r.position) / r.size * mini_src.size + mini_src.position
	return walk_clamp(to_world(q - Vector2(map_info.ox, map_info.oy)))


func _draw_minimap(vp: Vector2) -> void:
	# the town around Rook, top-right under the clock: base, quest place, what the camera shows, Rook
	var c: Control = hud.ctl
	var box := _mini_box(vp)
	c.draw_style_box(_sb(C_PANEL, C_EDGE), box)
	var r := box.grow(-4)
	var full := Vector2(map_info.w, map_info.h)
	var size := full * MINI_SPAN
	var ctr := iso(hero.wpos) + Vector2(map_info.ox, map_info.oy)
	mini_src = Rect2((ctr - size / 2.0).clamp(Vector2.ZERO, full - size), size)
	c.draw_texture_rect_region(tex("res://assets/ground.png"), r, mini_src, Color(0.85, 0.82, 0.78))
	# what the camera shows
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var off := Vector2(map_info.ox, map_info.oy) - mini_src.position
	var a := (inv * Vector2.ZERO + off) / mini_src.size
	var b := (inv * vp + off) / mini_src.size
	var view := Rect2(r.position + a * r.size, (b - a) * r.size).intersection(r)
	if view.has_area():
		c.draw_rect(view, Color(1, 1, 1, 0.35), false, 1.0)
	# the base
	var bo := Vector2(30, 360) + BASE_OFS
	var base := PackedVector2Array()
	for k in [Vector2.ZERO, Vector2(240, 0), Vector2(240, 180), Vector2(0, 180), Vector2.ZERO]:
		base.append(_mini(bo + k, r).clamp(r.position, r.end))
	c.draw_polyline(base, C_NIGHT if is_night else C_TEXT, 1.0)
	# the quest's place (held on the edge when it's outside the area shown)
	var target = _quest_target()
	if target != null:
		var t := _mini(target, r).clamp(r.position + Vector2(4, 4), r.end - Vector2(4, 4))
		var s := 3.0 + 1.0 * sin(time * 4.0)
		c.draw_colored_polygon(PackedVector2Array([t + Vector2(0, -s - 1), t + Vector2(s + 1, 0), t + Vector2(0, s + 1), t + Vector2(-s - 1, 0)]), Color(0, 0, 0, 0.8))
		c.draw_colored_polygon(PackedVector2Array([t + Vector2(0, -s), t + Vector2(s, 0), t + Vector2(0, s), t + Vector2(-s, 0)]), C_AMBER)
	# Rook
	var h := _mini(hero.wpos, r)
	c.draw_circle(h, 2.5, Color(0, 0, 0, 0.85))
	c.draw_circle(h, 1.6, C_TEXT)


const MARK_INK := Color(0.05, 0.04, 0.03, 0.9)
const M_UNITS := 8.0  # world units per metre, for the distance under the edge marker (Rook is about 2 m tall)


func _task_icon(t: Dictionary) -> String:
	match t.get("type", ""):
		"search":
			return "crate"
		"kill", "kill_with", "kill_each":
			return "kills"
		"collect":
			return t.get("res", "scrap")
		"home", "survive", "build":
			return "home"
	return "flag"


func _marker_badge(ctr: Vector2, icon: String, d: Vector2) -> void:
	# a dark square badge with an amber rim, a notch pointing along d, and the task's icon at 1.5x
	var c: Control = hud.ctl
	var n := d.orthogonal()
	var tip := ctr + d * 15.0
	c.draw_colored_polygon(PackedVector2Array([tip + d * 2, ctr + d * 8 + n * 7, ctr + d * 8 - n * 7]), MARK_INK)
	c.draw_colored_polygon(PackedVector2Array([tip, ctr + d * 8 + n * 5, ctr + d * 8 - n * 5]), C_AMBER)
	var r := Rect2(ctr - Vector2(11, 11), Vector2(22, 22))
	c.draw_style_box(_sb(Color(0.07, 0.07, 0.07, 0.95), C_AMBER, 4), r)
	c.draw_set_transform(ctr - Vector2(6, 6), 0.0, Vector2(1.5, 1.5))
	_icon(icon, Vector2.ZERO)
	c.draw_set_transform(Vector2.ZERO)


func _quest_fail_pick(i: int) -> void:
	# 0: load last save (the quest goes back to where that save had it); 1: restart the quest, the run carries on
	if i == 0 and save_info != null:
		Engine.set_meta("ds_skip_home", true)
		Engine.set_meta("ds_load_save", true)
		get_tree().reload_current_scene()
		return
	quests.restart_quest()
	_quest_save()
	quest_fail = false
	_clear_survivor()  # the rescue starts over: they're back in hiding (or simply gone)
	if not quests.cur.is_empty():
		show_msg("%s starts over. %s." % [quests.cur.name, quests.task().text])


func show_msg(s: String) -> void:
	hud.msg.text = s
	msg_t = 4.0


# ---------- loot ----------

func loot_near(p: Vector2):
	if is_night:
		return _drop_near(p)
	for l in loot:
		if not l.searched and not l.get("door", false) and l.pos.distance_to(p) < 16.0:
			return l
	return _drop_near(p)


# ---------- things Rook dropped: a sack on the ground, opened like a cache, that stays until it's emptied ----------
var drops: Array = []  # {pos, items, searched, opened, at: door index of the building it lies in or -1, spr}


# a pile gives way to anything else E does here
func _drop_near(p: Vector2):
	if door_near(p) != null or bench_near(p) or bike_near(p) != null or survivor_near(p) or folk.near(p) != null:
		return null
	for l in drops:
		if l.at == _here() and l.pos.distance_to(p) < 16.0:
			return l
	return null


func _here() -> int:
	return -1 if interior == null else loot.find(door_l)


func _drop(k: String, n: int) -> void:
	match k:
		"meds": meds -= n
		"scrap": scrap -= n
		"ammo": hero.add_reserve("pistol", -n)
		"shells": hero.add_reserve("shotgun", -n)
	var l = _drop_near(hero.wpos)
	if l == null:
		l = _add_drop(_drop_spot(), {"ammo": 0, "scrap": 0, "meds": 0, "shells": 0, "shotgun": false}, _here())
	l.items[k] += n
	sfx("click", hero.wpos, -4.0, 0.7)
	fx.append({"type": "text", "pos": l.pos, "text": "-%d %s" % [n, k], "t": 0.0, "life": 2.0})


# at Rook's feet, or the nearest free ground where a pile can be reached without E doing something else
func _drop_spot() -> Vector2:
	for r in [0.0, 12.0, 20.0, 28.0, 36.0, 44.0]:
		for i in (8 if r > 0.0 else 1):
			var p: Vector2 = hero.wpos + Vector2.from_angle(i * PI / 4) * r
			if door_near(p) != null or bench_near(p) or bike_near(p) != null or push_out(p, hero.radius).distance_to(p) > 0.5:
				continue
			var way := 0.0
			var last: Vector2 = hero.wpos
			for q in find_path(hero.wpos, p):
				way += last.distance_to(q)
				last = q
			if r == 0.0 or (last.distance_to(p) < 8.0 and way < r + 24.0):  # not over a wall
				return p
	return hero.wpos


func _add_drop(p: Vector2, items: Dictionary, at: int) -> Dictionary:
	var s := _build_sprite("sack", p)
	s.light_mask = 2
	world_node.add_child(s)
	drops.append({"pos": p, "items": items, "searched": false, "opened": true, "at": at, "spr": s})
	_show_drops()
	return drops[-1]


# every building's inside is the same place on the map: only this one's piles show
func _show_drops() -> void:
	for l in drops:
		l.spr.visible = l.at == _here()


func _clear_drops() -> void:
	for l in drops:
		l.spr.queue_free()
	drops.clear()


func loot_items(l: Dictionary) -> Dictionary:
	# contents are rolled the first time anyone looks, so peeking shows exactly what searching gives
	if not l.has("items"):
		var k: String = l.get("kind", "")
		# themed places: police stations, the jail and gun shops hold more rounds, pharmacies and fire stations more meds, gas stations, garages and hardware more scrap
		var am := 2 if k in ["police", "jail", "gun"] else 1
		var sc := 2 if k in ["gas", "garage", "hardware"] else 1
		var md := 0.95 if k == "hospital" else (0.8 if k in ["pharmacy", "fire"] else 0.3)
		var lt := df("loot")
		var it := {"ammo": roundi(randi_range(6, 18) * am * lt), "scrap": roundi(randi_range(5, 15) * sc * lt), "meds": 1 if randf() < md * lt else 0, "shells": 0, "shotgun": false}
		# the shotgun turns up in roughly one search in five (guaranteed by the 7th); after that, shells do
		if not hero.has_shotgun and (randf() < 0.2 or searches_done >= 6):
			it.shotgun = true
		elif hero.has_shotgun and randf() < (0.9 if am == 2 else 0.5):
			it.shells = roundi(randi_range(2, 6) * lt)
		it["riot"] = k == "police" and not riot and randf() < RIOT_CHANCE
		l["items"] = it
	return l.items


# the search is done: the cache lies open, and the player picks what to take. What's left stays for another trip.
var loot_open := {}  # the cache the loot panel shows


func open_loot(l: Dictionary) -> void:
	loot_items(l)
	var first: bool = not l.get("opened", false)
	l["opened"] = true
	if l.get("room", false) and interior != null and interior.caches.all(func(c): return c.get("opened", false)):
		door_l["opened"] = true  # nothing in there counts for a search task any more
	_loot_noise(l, 15.0)
	loot_open = l
	open_panel("loot")
	if first:
		searches_done += 1
		_quest_event("search", {"kind": l.get("kind", ""), "dusk": _is_dusk()})


# how many of k can come out of the open cache right now
func _loot_fits(k: String) -> int:
	var it: Dictionary = loot_open.items
	if k == "shotgun":
		return 1 if it.shotgun and not hero.has_shotgun else 0
	if k == "riot":
		return 1 if it.get("riot", false) and not riot else 0
	return 0 if k == "shells" and not hero.has_shotgun else mini(it[k], _bag_room(k))


# id: one kind of item, "all" for everything that fits, or "close"
func _loot_pick(id: String) -> void:
	if id == "close":
		panel = ""
		return
	var l := loot_open
	var it: Dictionary = l.items
	var txt := ""
	for k in (LOOT_IDS if id == "all" else [id]):
		var n := _loot_fits(k)
		if n == 0:
			continue
		match k:
			"meds": meds += n
			"scrap": scrap += n
			"ammo": hero.add_reserve("pistol", n)
			"shells": hero.add_reserve("shotgun", n)
			"shotgun":
				hero.has_shotgun = true
				hero.stash["shotgun"] = [hero.SG_MAG, 6]
				it.shotgun = false
				show_msg("Found a shotgun! Press 2 or open Tab to equip it.")
			"riot":  # worn right away, over or instead of the scrap vest
				riot = true
				vest = true
				hero.armor = armor_max()
				it.riot = false
				show_msg("Found riot armor! It takes %d damage before your health drops." % int(RIOT_ARMOR))
		if not k in LOOT_ONE:
			it[k] -= n
		txt += "%s+%s" % ["  " if txt != "" else "", LOOT_ONE[k].to_upper() if k in LOOT_ONE else "%d %s" % [n, k]]
	if txt == "":
		sfx("dry", hero.wpos, -8.0)
		return
	sfx("pump" if txt.contains("SHOTGUN") else "click", l.pos, -4.0)
	fx.append({"type": "text", "pos": l.pos, "text": txt, "t": 0.0, "life": 2.0})
	if it.ammo + it.scrap + it.meds + it.shells > 0 or _loot_fits("shotgun") + _loot_fits("riot") > 0:
		if id == "all":
			panel_note = "Bag full. %s opens it to make room." % by_device("Bag", "LB", "Tab")
		return
	panel = ""
	if drops.has(l):
		l.spr.queue_free()
		drops.erase(l)
		return
	l.searched = true
	l.erase("items")
	if l.get("room", false) and interior != null and interior.caches.all(func(c): return c.searched):
		door_l.searched = true  # emptied: the door's marker goes out till dawn


# ---------- the workbench by the generator: gear made from scrap ----------
const VEST_COST := 40
const VEST_ARMOR := 50.0
const VEST_PATCH := 2.0  # armor one scrap restores
const VEST_UP := [["vest1", "REINFORCED VEST", 60, 65.0], ["vest2", "PLATED VEST", 100, 80.0]]  # made in this order: id, label, scrap, armor
const RIOT_ARMOR := 100.0
const RIOT_CHANCE := 0.15  # how often a police supply spot holds it
const LOOT_IDS := ["shotgun", "riot", "meds", "ammo", "scrap", "shells"]
const LOOT_ONE := {"shotgun": "Shotgun", "riot": "Riot armor"}  # found once, takes no bag slot
const PACK_COST := 60
const PACK_SLOTS := 5
const BENCH_DIST := 28.0
var vest := false  # wears armor: the scrap vest, or the riot armor
var vest_lv := 0  # how many of VEST_UP the scrap vest has had
var riot := false
var backpack := false


# the base's side of the workbench
const REPAIR_HP := 5.0  # generator health one scrap restores
const MEND_HP := 15.0  # barricade health one scrap restores, the same rate as building one
const FLOOD_COST := 80
var bench_tab := 0  # 0 gear, 1 base
var bench_tabs: Array = []  # tab rects, for clicks
var floodlight := false


func unlocked(id: String) -> bool:
	return quests.points >= UNLOCK.get(id, 0)


func _repair_cost() -> int:
	return mini(scrap, ceili((CORE_MAX - core_hp) / REPAIR_HP))


# damaged barricades in and around the base
func _to_mend() -> Array:
	return barricades.filter(func(b): return b.hp < _bar_max(b) and BASE_AREA.grow(80.0).has_point(b.c))


func _mend_cost() -> int:
	return mini(scrap, ceili(_to_mend().reduce(func(a, b): return a + _bar_max(b) - b.hp, 0.0) / MEND_HP))


func mend(left: float) -> void:
	for b in _to_mend():
		var add := minf(left, _bar_max(b) - b.hp)
		b.hp += add
		left -= add


func bench_near(p: Vector2) -> bool:
	return p.distance_to(CORE) < BENCH_DIST


func armor_max() -> float:
	return RIOT_ARMOR if riot else (VEST_ARMOR if vest_lv == 0 else VEST_UP[vest_lv - 1][3])


# whose sheets Rook wears; armor that's torn up is gone from sight
func hero_look() -> String:
	return "hero" if hero.armor <= 0.0 else ("hero_riot" if riot else "hero_vest")


# can the vest get upgrade i now, leaving the scrap aside
func _vest_up_open(i: int) -> bool:
	return vest and not riot and vest_lv == i and unlocked(VEST_UP[i][0])


# scrap the next patch takes: all the vest needs, or all there is
func _patch_cost() -> int:
	return mini(scrap, ceili((armor_max() - hero.armor) / VEST_PATCH))


func _bench_pick(id: String) -> void:
	var done := ""
	match id:
		"close":
			panel = ""
			return
		"vest":
			if not vest and scrap >= VEST_COST:
				scrap -= VEST_COST
				vest = true
				hero.armor = VEST_ARMOR
				done = "You're wearing a scrap vest."
			elif vest and _patch_cost() > 0:
				var n := _patch_cost()
				scrap -= n
				hero.armor = minf(armor_max(), hero.armor + n * VEST_PATCH)
				done = "%s patched: %d / %d." % ["Riot armor" if riot else "Vest", ceili(hero.armor), int(armor_max())]
		"vest1", "vest2":
			var i := 0 if id == "vest1" else 1
			if _vest_up_open(i) and scrap >= VEST_UP[i][2]:
				scrap -= VEST_UP[i][2]
				hero.armor += VEST_UP[i][3] - armor_max()  # the new plates are whole, the old damage stays
				vest_lv += 1
				done = "Your vest now has %d armor." % int(armor_max())
		"pack":
			if not backpack and scrap >= PACK_COST:
				scrap -= PACK_COST
				backpack = true
				done = "Your bag now has %d slots." % bag_slots()
		"repair":
			var n := _repair_cost()
			if not is_night and n > 0:
				scrap -= n
				core_hp = minf(CORE_MAX, core_hp + n * REPAIR_HP)
				done = "Generator repaired: %d / %d." % [ceili(core_hp), int(CORE_MAX)]
		"mend":
			var n := _mend_cost()
			if not is_night and n > 0:
				scrap -= n
				mend(n * MEND_HP)
				done = "Barricades mended."
		"bed":
			if folk.beds < Folk.MAX_BEDS and scrap >= Folk.BED_COST:
				scrap -= Folk.BED_COST
				folk.add_bed()
				done = "The base has %d beds." % folk.beds
		"flood":
			if not floodlight and unlocked("flood") and scrap >= FLOOD_COST:
				scrap -= FLOOD_COST
				_add_floodlight()
				done = "The floodlight is up. It comes on at dusk."
	if done == "":
		sfx("dry", hero.wpos, -8.0)
		return
	panel_note = done
	sfx("reload", hero.wpos, -4.0)


func _folk_pick(id: String) -> void:
	if id == "close":
		panel = ""
	elif is_night or folk.talk.guest:
		sfx("dry", hero.wpos, -8.0)
	else:
		folk.talk.job = id
		sfx("click", hero.wpos, -6.0)
		panel_note = "A scavenger may not come back." if id == "scavenger" else "%s is your %s." % [folk.talk.who, id]


# ---------- choice box shared by the workbench, an opened cache and the people at the base ----------
var panel_sel := 0
var panel_rows: Array = []  # [rect, id]
var panel_note := ""


func open_panel(what: String) -> void:
	panel = what
	panel_sel = 0
	panel_note = ""
	place_mode = false


# rows: id, label, sub (right side), note (second line, "" for none), ok (can be picked)
func panel_items() -> Array:
	var out: Array = []
	if panel == "loot":
		var it: Dictionary = loot_open.items
		var some := false
		for k in LOOT_IDS:
			var n: int = _loot_fits(k) if k in LOOT_ONE else int(it[k])
			if n == 0:
				continue
			var fit := _loot_fits(k)
			some = some or fit > 0
			out.append({"id": k, "label": LOOT_ONE[k] if k in LOOT_ONE else "%s  x%d" % [BAG_NAMES[k][0], n], "note": "", "ok": fit > 0,
				"sub": "take" if fit == n else ("needs a shotgun" if k == "shells" and not hero.has_shotgun else "bag full" if fit == 0 else "room for %d" % fit)})
		out.push_front({"id": "all", "label": "TAKE ALL", "sub": "", "note": "", "ok": some})
		out.append({"id": "close", "label": "LEAVE THE REST", "sub": "", "note": "", "ok": true})
		return out
	if panel == "folk":
		for k in Folk.JOBS:
			out.append({"id": k, "label": Folk.JOBS[k][0], "sub": "now" if folk.talk.job == k and not folk.talk.guest else "", "ok": not is_night and not folk.talk.guest,
				"note": "No bed: moves on at dawn." if folk.talk.guest else ("Jobs change by daylight." if is_night else Folk.JOBS[k][1])})
		out.append({"id": "close", "label": "CLOSE", "sub": "", "note": "", "ok": true})
		return out
	if bench_tab == 1:
		var bad := _to_mend().size()
		for q in [["repair", "REPAIR THE GENERATOR", core_hp < CORE_MAX, _repair_cost(), "Health %d / %d. One scrap restores %d." % [ceili(core_hp), int(CORE_MAX), int(REPAIR_HP)]],
				["mend", "MEND BARRICADES", bad > 0, _mend_cost(), "%d damaged. One scrap restores %d health." % [bad, int(MEND_HP)] if bad > 0 else "The ones round the base are sound."]]:
			var dark: bool = is_night and q[2]
			out.append({"id": q[0], "label": q[1], "ok": q[2] and q[3] > 0 and not dark, "sub": "%d scrap" % maxi(1, q[3]) if q[2] else "good as new",
				"note": "Too dangerous at night. Wait for daylight." if dark else q[4]})
		var open := unlocked("flood")
		out.append({"id": "bed", "label": "ANOTHER BED", "ok": folk.beds < Folk.MAX_BEDS and scrap >= Folk.BED_COST, "sub": "done" if folk.beds >= Folk.MAX_BEDS else "%d scrap" % Folk.BED_COST,
			"note": "%d of %d beds taken." % [folk.residents().size(), folk.beds]})
		out.append({"id": "flood", "label": "FLOODLIGHT", "ok": open and not floodlight and scrap >= FLOOD_COST, "sub": "done" if floodlight else ("%d scrap" % FLOOD_COST if open else "%d points" % UNLOCK.flood),
			"note": "Lights the gate at night: aim from farther." if open or floodlight else "Locked. You have %d quest points." % quests.points})
		out.append({"id": "close", "label": "CLOSE", "sub": "", "note": "", "ok": true})
		return out
	var worn: bool = vest and hero.armor < armor_max()
	out.append({"id": "vest", "label": ("PATCH THE RIOT ARMOR" if riot else "PATCH THE VEST") if vest else "SCRAP VEST", "ok": _patch_cost() > 0 if vest else scrap >= VEST_COST,
		"sub": ("%d scrap" % maxi(1, _patch_cost()) if worn else "good as new") if vest else "%d scrap" % VEST_COST,
		"note": "Armor %d / %d. One scrap restores %d." % [ceili(hero.armor), int(armor_max()), int(VEST_PATCH)] if vest else "Takes every hit until its %d armor is gone." % int(VEST_ARMOR)})
	if vest and not riot:
		for i in VEST_UP.size():
			var u: Array = VEST_UP[i]
			var open := unlocked(u[0])
			out.append({"id": u[0], "label": u[1], "ok": _vest_up_open(i) and scrap >= u[2], "sub": "done" if vest_lv > i else ("%d scrap" % u[2] if open else "%d points" % UNLOCK[u[0]]),
				"note": "Up to %d armor. " % int(u[3]) + ("You have %d quest points." % quests.points if not open else ("Needs the reinforced vest." if vest_lv < i else ""))})
	out.append({"id": "pack", "label": "BIGGER BACKPACK", "ok": not backpack and scrap >= PACK_COST, "sub": "done" if backpack else "%d scrap" % PACK_COST,
		"note": "%d bag slots." % bag_slots() if backpack else "%d more bag slots." % PACK_SLOTS})
	out.append({"id": "close", "label": "CLOSE", "sub": "", "note": "", "ok": true})
	return out


func _panel_tick() -> void:
	if panel == "bench":
		var tab := bench_tab
		if Input.is_action_just_pressed("nav_left"):
			tab = 0
		elif Input.is_action_just_pressed("nav_right"):
			tab = 1
		for i in bench_tabs.size():
			if Input.is_action_just_pressed("goto") and bench_tabs[i].has_point(pointer()):
				tab = i
		if tab != bench_tab:
			bench_tab = tab
			panel_sel = 0
			panel_note = ""
			panel_rows.clear()  # the old tab's rows can't be clicked any more
			sfx("click", hero.wpos, -8.0)
	var items := panel_items()
	panel_sel = clampi(panel_sel, 0, items.size() - 1)
	panel_sel = posmod(panel_sel + int(Input.is_action_just_pressed("nav_down")) - int(Input.is_action_just_pressed("nav_up")), items.size())
	var m: Vector2 = pointer()
	var pick := ""
	for i in panel_rows.size():
		if panel_rows[i][0].has_point(m):
			if Time.get_ticks_msec() - mouse_move_ms < 100:
				panel_sel = mini(i, items.size() - 1)
			if Input.is_action_just_pressed("goto"):
				pick = panel_rows[i][1]
	if Input.is_action_just_pressed("nav_ok"):
		pick = items[panel_sel].id
	if pick != "":
		panel_note = ""
		if panel == "loot":
			_loot_pick(pick)
		elif panel == "folk":
			_folk_pick(pick)
		else:
			_bench_pick(pick)


func _draw_panel(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var items := panel_items()
	var W := 244.0
	var H := 48.0
	for it in items:
		H += (MENU_H2 if it.note != "" else MENU_H) + MENU_GAP
	if panel == "bench":
		H += 20.0
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.35))
	var o := ((vp - Vector2(W, H)) / 2.0).floor()
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 0.97), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(12, 18), "WORKBENCH" if panel == "bench" else folk.talk.who.to_upper() if panel == "folk" else ("DROPPED THINGS" if drops.has(loot_open) else "SUPPLY CACHE"), 8, C_AMBER)
	_t(o + Vector2(0, 18), "%d scrap" % scrap if panel == "bench" else "health %d / %d" % [ceili(folk.talk.hp), int(folk.talk.max_hp)] if panel == "folk" else "bag %d / %d" % [_bag_stacks().size(), bag_slots()], 7, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, W - 12)
	var y := o.y + 26
	bench_tabs.clear()
	if panel == "bench":
		for i in 2:
			var tr := Rect2(o.x + 12 + i * (W - 24) / 2.0, y, (W - 24) / 2.0, 16)
			_t(tr.position + Vector2(0, 11), ["GEAR", "BASE"][i], 8, C_AMBER if i == bench_tab else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, tr.size.x)
			c.draw_rect(Rect2(tr.position + Vector2(0, 15), Vector2(tr.size.x, 1)), C_AMBER if i == bench_tab else C_EDGE)
			bench_tabs.append(tr)
		y += 20
	panel_rows.clear()
	for i in items.size():
		var it: Dictionary = items[i]
		var r := Rect2(o.x + 12, y, W - 24, MENU_H2 if it.note != "" else MENU_H)
		y += r.size.y + MENU_GAP
		var sel := i == panel_sel
		c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if sel else Color(0.11, 0.12, 0.13), C_AMBER if sel else C_EDGE, 3), r)
		var tx := r.position.x + 10
		if panel == "loot" and it.id in LOOT_IDS:
			_icon(it.id, Vector2(tx, r.position.y + 7))
			tx += 14
		_t(Vector2(tx, r.position.y + 15), it.label, 8, C_MUTE if not it.ok else (C_AMBER if sel else C_TEXT))
		_t(r.position + Vector2(0, 15), it.sub, 7, C_TEXT if it.ok and sel else C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 10)
		if it.note != "":
			_t(Vector2(tx, r.position.y + 28), it.note, 7, C_TEXT if sel else C_MUTE)
		panel_rows.append([r, it.id])
	_t(Vector2(o.x, y + 9), panel_note if panel_note != "" else by_device("", "A: pick   B: close", "E / click: pick   Esc: close") if panel == "folk" else (by_device("", "A: pick   LB: open the bag   B: close", "E / click: pick   Tab: open the bag   Esc: close") if panel != "bench" else by_device("", "Left / right: tab   A: pick   B: close", "Left / right: tab   E / click: pick   Esc: close")), 6, C_AMBER if panel_note != "" else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, W)


# how much noise a cache makes, from what's in it (0..1): scrap metal and a shotgun clank, loose rounds
# and shells rattle, a pill bottle barely does
func loot_loudness(it: Dictionary) -> float:
	return clampf(it.scrap * 0.03 + it.ammo * 0.01 + it.shells * 0.025 + it.meds * 0.02 + (0.3 if it.shotgun else 0.0), 0.0, 1.0)


# one rummage while searching: never the same twice, some quiet shuffles, now and then a clank
func loot_rummage(l: Dictionary) -> void:
	var v := loot_loudness(loot_items(l))
	var k := randf_range(0.4, 1.2)
	# speaker volume stays the same; how loud it is in the game shows only on screen (ring and tag)
	sfx("loot%d" % randi_range(1, 3), l.pos, -10.0, randf_range(0.9, 1.1))
	_loot_noise(l, (8.0 + 32.0 * v) * k)


func _loot_noise(l: Dictionary, r: float) -> void:
	r *= 0.7 if hero.stance > 0 else 1.0  # crouching while searching keeps it quieter
	noise(l.pos, r)
	var lvl := 0 if r < 16.0 else (1 if r < 28.0 else 2)  # judged per sound, so it changes as you search
	l["last_lvl"] = lvl
	l["last_t"] = time
	fx.append({"type": "noise", "pos": l.pos, "r": r, "c": LOOT_TAG[lvl][1], "t": 0.0, "life": 0.6})


const LOOT_TAG := [["QUIET", Color(0.45, 0.8, 0.5)], ["NOISY", Color(0.85, 0.63, 0.23)], ["LOUD", Color(0.85, 0.27, 0.2)]]


# ---------- barricades ----------

func _place_rect(c: Vector2, vertical: bool, kind := place_kind) -> Rect2:
	var sz := Vector2(40, 16 if kind == "spikes" else 9)
	if vertical:
		sz = Vector2(sz.y, sz.x)
	return Rect2(c - sz / 2.0, sz)


func _pick_build(kind: String) -> void:
	if unlocked(kind):
		place_kind = kind
		sfx("click", hero.wpos, -8.0)
	else:
		sfx("dry", hero.wpos, -8.0)
		show_msg("%s: opens at %d quest points. You have %d." % [BUILDS[kind].name, UNLOCK[kind], quests.points])


func _place_center(m: Vector2) -> Vector2:
	return Vector2(round(m.x / 4.0) * 4.0, round(m.y / 4.0) * 4.0)


const PLACE_CLUTTER := 16.0  # props no longer than this on either side (lamp posts, poles, trash, tires, crates) don't stop a barricade; fences, walls and gate doors do
const PLACE_SNAP := 16.0  # a blocked spot slides to the nearest free one this far away


func _can_place(r: Rect2, near := true, pool = null) -> bool:
	return _place_why(r, near, pool) == ""


# why one can't go in r, or "" when it can
func _place_why(r: Rect2, near := true, pool = null, kind := place_kind) -> String:
	if scrap < BUILDS[kind].cost:
		return "Need %d scrap" % BUILDS[kind].cost
	if near and hero.wpos.distance_to(r.get_center()) > 60.0:
		return "Too far"
	if kind != "spikes" and r.grow(hero.radius).has_point(hero.wpos):
		return "Rook is in the way"
	for b in barricades:
		if b.rect.intersects(r):
			return "Barricade already there"
	for b in spikes:
		if b.rect.intersects(r):
			return "Spikes already there"
	for o in (rects if pool == null else pool):
		if o.intersects(r) and maxf(o.size.x, o.size.y) > PLACE_CLUTTER:
			return "Blocked"
	return ""


# the free barricade centre nearest c (c itself when free), or null when nothing within PLACE_SNAP fits
func _free_spot(c: Vector2, vertical: bool):
	var area := _place_rect(c, vertical).grow(PLACE_SNAP + 1.0)
	var pool: Array = []  # only the props near the cursor, so the search stays cheap
	for o in rects:
		if o.intersects(area):
			pool.append(o)
	if _can_place(_place_rect(c, vertical), false, pool):
		return c
	var best = null
	var bd := INF
	var n := int(PLACE_SNAP / 4.0)
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var q := c + Vector2(i, j) * 4.0
			var d := q.distance_to(c)
			if d <= PLACE_SNAP and d < bd and _can_place(_place_rect(q, vertical), false, pool):
				best = q
				bd = d
	return best


# building where the player points (mouse or right stick): Rook walks over and puts it up when he gets there
var build_order = null  # {c, v, stand, kind} or null


# whatever Rook does, other than walking or running, closes build mode
const BUILD_ENDS := ["fire", "melee", "reload", "interact", "heal", "crouch", "crawl", "stance_pad", "flashlight", "next_weapon", "inventory", "inventory_home"]


func _cancel_build() -> void:
	place_mode = false
	if build_order != null:  # he was on his way to put one up
		build_order = null
		hero.goto_path.clear()


func _order_build(m: Vector2) -> void:
	var found = _free_spot(_place_center(m), place_vertical)
	if found == null:
		sfx("dry", hero.wpos, -8.0)
		show_msg("Can't build there: %s." % _place_why(_place_rect(_place_center(m), place_vertical), false).to_lower())
		return
	var c: Vector2 = found
	# stand beside the long side facing Rook, out of the barricade's footprint
	var side := Vector2(1, 0) if place_vertical else Vector2(0, 1)
	var stand: Vector2 = c + side * signf(side.dot(hero.wpos - c) + 0.001) * (hero.radius + (10.5 if place_kind == "spikes" else 7.0))
	build_order = {"c": c, "v": place_vertical, "stand": stand, "kind": place_kind}
	if hero.wpos.distance_to(stand) > 6.0:
		hero.walk_to(stand)
		goto_mark = stand


func _tick_build_order() -> void:
	if build_order == null:
		return
	var o: Dictionary = build_order
	if hero.dead or hero.riding != null:
		build_order = null
	elif hero.wpos.distance_to(o.stand) < 8.0 or (hero.goto_path.is_empty() and hero.wpos.distance_to(o.c) < 40.0):
		build_order = null
		hero.goto_path.clear()
		var why := _place_why(_place_rect(o.c, o.v, o.kind), true, null, o.kind)
		if why == "":
			_build(o.c, o.v, o.kind)
			sfx("hit", o.c, -6.0, 0.7)
		else:
			show_msg("Can't build there: %s." % why.to_lower())
	elif hero.goto_path.is_empty():
		build_order = null  # the player walked off: drop the order


func _try_place(m: Vector2) -> void:
	var c := _place_center(m)
	if _can_place(_place_rect(c, place_vertical)):
		_build(c, place_vertical, place_kind)


func _build(c: Vector2, vertical: bool, kind: String) -> void:
	scrap -= BUILDS[kind].cost
	if kind == "spikes":
		_add_spikes(c, vertical, SPIKE_HITS)
	else:
		_add_barricade(c, vertical, BUILDS[kind].hp, kind == "steel")
		_quest_event("build", {})


func _bar_max(b: Dictionary) -> float:
	return BUILDS["steel" if b.steel else "wood"].hp


# a sprite of something built, from assets/props/<id>.png; build.json has where each one stands
func _build_sprite(id: String, c: Vector2, sh := "") -> Sprite2D:
	if build_meta.is_empty():
		build_meta = JSON.parse_string(FileAccess.get_file_as_string("res://assets/props/build.json"))
	return _prop_sprite("res://assets/props/%s%s.png" % [id, sh], Vector2(build_meta[id][0], build_meta[id][1]), c)


func _add_barricade(c: Vector2, vertical: bool, hp: float, steel := false) -> void:
	var r := _place_rect(c, vertical, "wood")
	var id := "%s_%s" % ["steel" if steel else "wood", "v" if vertical else "h"]
	var s := _build_sprite(id, c)
	# draw order: behind a wall or fence it's on the far side of, in front of one it's on the near side of
	var dy := sort_y(c) - s.position.y
	s.position.y += dy
	s.offset.y -= dy
	s.light_mask = 2
	world_node.add_child(s)
	var sh := _build_sprite(id, c, "_sh")
	shadow_node.add_child(sh)
	var b := {"rect": r, "hp": hp, "spr": s, "sh": sh, "c": c, "v": vertical, "steel": steel}
	barricades.append(b)
	thin_props.append({"r": r, "sy": s.position.y, "x": not vertical, "bar": b})  # characters sort past it like a wall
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
		thin_props = thin_props.filter(func(t): return t.get("bar") != b)
		b.spr.queue_free()
		b.sh.queue_free()
		for cc in _cells_of(b.rect):
			astar.set_point_weight_scale(cc, 1.0)
		fx.append({"type": "boom", "pos": b.rect.get_center(), "r": 12.0, "t": 0.0, "life": 0.4})
		sfx("hit", b.rect.get_center(), 4.0, 0.55)


# ---------- spike strips: hurt and slow the dead that walk over them, until they wear out ----------
const SPIKE_DMG := 15.0
const SPIKE_EVERY := 0.5
const SPIKE_SLOW := 0.5
const SPIKE_HITS := 30
const SPIKE_WORN := 10  # looks bent with this many hits left
var spikes: Array = []  # {rect, c, v, hits, spr}
var spike_t := 0.0
var build_meta := {}


func _add_spikes(c: Vector2, vertical: bool, hits: int) -> void:
	var s := Sprite2D.new()
	decal_node.add_child(s)  # flat on the ground: everyone is drawn over it
	spikes.append({"rect": _place_rect(c, vertical, "spikes"), "c": c, "v": vertical, "hits": hits, "spr": s})
	_spike_look(spikes[-1])


func _spike_look(b: Dictionary) -> void:
	var s := _build_sprite("%s_%s" % ["bent" if b.hits <= SPIKE_WORN else "spikes", "v" if b.v else "h"], b.c)
	b.spr.queue_free()
	b.spr = s
	decal_node.add_child(s)


func on_spikes(p: Vector2) -> bool:
	return spikes.any(func(b): return b.rect.has_point(p))


func _tick_spikes(delta: float) -> void:
	spike_t += delta
	if spike_t < SPIKE_EVERY:
		return
	spike_t = 0.0
	for b in spikes.duplicate():
		for z in zombies.duplicate():
			if z.dead or not b.rect.has_point(z.wpos):
				continue
			z.damage(SPIKE_DMG, Vector2.ZERO, "spikes")
			b.hits -= 1
			if b.hits == SPIKE_WORN:
				_spike_look(b)
			elif b.hits <= 0:
				spikes.erase(b)
				b.spr.queue_free()
				sfx("hit", b.c, -2.0, 0.7)
				break


# ---------- the floodlight on the watchtower, over the gateway ----------
const FLOOD_TOWER := Vector2(60, 395) + BASE_OFS  # the tower's spot, keep in step with lookdev place(tower(),...)
const FLOOD_SPOT := Vector2(150, 335) + BASE_OFS
const FLOOD_R := 90.0
const FLOOD_LOCK := 140.0  # how far Rook aims at one standing in it


func _add_floodlight() -> void:
	floodlight = true
	var s := _build_sprite("flood", FLOOD_TOWER)
	s.position.y += 0.5  # just in front of the tower it's wired to
	s.offset.y -= 0.5
	s.light_mask = 2
	world_node.add_child(s)
	_add_light(iso(FLOOD_SPOT), FLOOD_R, Color(0.95, 0.97, 1.0), 1.3, "flood")
	_add_light(iso(FLOOD_TOWER) - Vector2(0, 88 * 0.866 * WS), 16.0, Color(0.95, 0.97, 1.0), 1.2, "flood")


# ---------- demo (self-play for testing) ----------

func demo_input() -> Dictionary:
	if not demo_built and hero.wpos.distance_to(Vector2(165, 400) + BASE_OFS) < 8.0:
		demo_built = true
		place_vertical = false
		_try_place(Vector2(130, 360) + BASE_OFS)
		_try_place(Vector2(170, 360) + BASE_OFS)
	var target := Vector2(165, 400) + BASE_OFS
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
	# held a little farther out than it starts, so a zombie at the edge doesn't make him flick back and forth
	lock_target = _nearest_zombie(hero.wpos, LOCK_RANGE + (15.0 if valid else 0.0))
	if lock_target == null and floodlight and light_ok:  # the ones in the floodlight stand out from farther
		lock_target = _nearest_zombie(hero.wpos, FLOOD_LOCK + (15.0 if valid else 0.0), func(z): return z.wpos.distance_to(FLOOD_SPOT) < FLOOD_R)


func _mouse_on_hero() -> bool:
	# the sprite stands ~26 px tall above its feet; accept clicks on the body, not just the feet
	var m := get_global_mouse_position() - iso(hero.wpos)
	return Rect2(-7, -28, 14, 30).has_point(m)


func _nearest_zombie(p: Vector2, r: float, ok := func(_z): return true):
	var best = null
	var bd := r
	for z in zombies:
		if not z.dead and z.wpos.distance_to(p) < bd and ok.call(z):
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
			"noise":
				_draw_iso_circle(f.pos, f.r * (0.3 + 0.7 * k), Color(f.c.r, f.c.g, f.c.b, 0.12 * (1.0 - k)), true)
				_draw_iso_circle(f.pos, f.r * (0.3 + 0.7 * k), Color(f.c.r, f.c.g, f.c.b, 0.95 * (1.0 - k)), false)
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
			if not l.searched and fog_seen(l.pos):  # spots out in unexplored fog stay hidden
				_loot_mark(l.pos)
	for l in drops:
		if l.at == _here() and (interior != null or fog_seen(l.pos)):
			_loot_mark(l.pos)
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
		if b.hp < _bar_max(b):
			_bar(iso(b.rect.get_center()) + Vector2(-10, -20), b.hp / _bar_max(b))
	if core_hp < CORE_MAX:
		_bar(iso(CORE) + Vector2(-12, -22), core_hp / CORE_MAX)

	if place_mode and not game_over:
		# the ghost shows where it will really go (slid to a free spot if the cursor's is blocked), or red with the reason
		var want := _place_center(cursor_world())
		var found = _free_spot(want, place_vertical)
		var ok := found != null
		var r := _place_rect(found if ok else want, place_vertical)
		var pts := PackedVector2Array([iso(r.position), iso(Vector2(r.end.x, r.position.y)), iso(r.end), iso(Vector2(r.position.x, r.end.y))])
		fx_node.draw_colored_polygon(pts, Color(0.3, 1, 0.4, 0.35) if ok else Color(1, 0.3, 0.3, 0.35))
		if not ok:
			_text(iso(r.get_center()) + Vector2(-40, -14), _place_why(r, false), Color(1, 0.55, 0.5))
	if build_order != null:
		var r2 := _place_rect(build_order.c, build_order.v, build_order.kind)
		var q := PackedVector2Array([iso(r2.position), iso(Vector2(r2.end.x, r2.position.y)), iso(r2.end), iso(Vector2(r2.position.x, r2.end.y)), iso(r2.position)])
		fx_node.draw_polyline(q, Color(1, 0.75, 0.25, 0.6 + 0.3 * sin(time * 8.0)), 1.0)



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
	hud.msg = _label(cl, 11, Control.PRESET_TOP_LEFT, HORIZONTAL_ALIGNMENT_CENTER, Vector2.ZERO)
	hud.msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# a panel in the HUD style, so messages read on bright ground by day and in the dark
	var msb := _sb(Color(C_PANEL, 0.92), C_EDGE)
	msb.set_content_margin_all(3)
	msb.content_margin_left = px(10)
	msb.content_margin_right = px(10)
	hud.msg.add_theme_stylebox_override("normal", msb)
	hud.over = _label(cl, 12, Control.PRESET_CENTER, HORIZONTAL_ALIGNMENT_CENTER, Vector2.ZERO)
	hud.over.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hud.over.grow_vertical = Control.GROW_DIRECTION_BOTH
	hud.over.visible = false
	# a rotting zombie hand for the mouse (tools/make_cursor.py); the click point is the finger tip
	var hand := tex("res://assets/ui/cursor.png")
	for shape in [Input.CURSOR_ARROW, Input.CURSOR_CROSS, Input.CURSOR_POINTING_HAND]:
		Input.set_custom_mouse_cursor(hand, shape, Vector2(5, 2))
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
	hud.msg.visible = msg_t > 0.0 and not home and not paused and not show_help and not inv_open and not game_over and not quest_fail and panel == ""
	hud.over.visible = false  # game over is drawn in _draw_game_over
	hud.msg.modulate.a = clampf(msg_t, 0.0, 1.0)
	if hud.msg.visible:
		# in the gap between the stat panel and the clock, wrapped to fit it, under the building's name when inside
		var x0 := 8.0 + 184.0 + 6.0
		var x1: float = hud.ctl.size.x - 8.0 - 164.0 - 6.0 - (98.0 if touch.on else 0.0)
		var w := minf(_tw(hud.msg.text, 11) + 18.0, x1 - x0)
		hud.msg.size = Vector2(w, 0)
		hud.msg.position = Vector2(floorf((x0 + x1 - w) / 2.0), 8.0 if interior == null else 26.0)
	hud.ctl.queue_redraw()


# --- HUD drawing: two stat panels, context chips, pause and controls modal ---

const C_PANEL := Color(0.06, 0.07, 0.08, 0.84)
const C_EDGE := Color(1, 1, 1, 0.1)
const C_TEXT := Color(0.93, 0.92, 0.89)
const C_MUTE := Color(0.64, 0.67, 0.68)
const C_AMBER := Color(0.85, 0.63, 0.23)
const C_ARMOR := Color(0.5, 0.64, 0.78)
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


# s broken at spaces into lines no wider than w
func _wrap(s: String, size: int, w: float) -> Array:
	var out := [""]
	for word in s.split(" ", false):
		var longer: String = (out[-1] + " " + word).strip_edges()
		if out[-1] != "" and _tw(longer, size) > w:
			out.append(word)
		else:
			out[-1] = longer
	return out


func _hbar(r: Rect2, k: float, c: Color) -> void:
	hud.ctl.draw_rect(r, C_TRACK)
	hud.ctl.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), r.size.y)), c)
	hud.ctl.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(k, 0.0, 1.0), 1)), c.lightened(0.3))


# where the finger or the mouse is on the HUD. A tap doesn't move the computer's own cursor, which is what Godot reports
func pointer() -> Vector2:
	return touch.at if touch.on else hud.ctl.get_local_mouse_position()


# the words for the device in use: a finger, a controller, or keyboard and mouse
func by_device(finger: String, pad: String, keys: String) -> String:
	return finger if touch.on else (pad if pad_active else keys)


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
		"riot":  # a chest guard with shoulder pads
			c.draw_rect(Rect2(p + Vector2(0, 0), Vector2(8, 3)), Color(0.36, 0.46, 0.56))
			c.draw_rect(Rect2(p + Vector2(1.5, 1), Vector2(5, 7)), Color(0.24, 0.32, 0.41))
			c.draw_rect(Rect2(p + Vector2(2.5, 2.5), Vector2(3, 1.5)), Color(0.85, 0.83, 0.72))
		"crate":
			c.draw_rect(Rect2(p, Vector2(8, 8)), Color(0.55, 0.38, 0.2))
			c.draw_rect(Rect2(p, Vector2(8, 8)), Color(0.3, 0.2, 0.1), false, 1.0)
			c.draw_line(p + Vector2(1, 1), p + Vector2(7, 7), Color(0.3, 0.2, 0.1), 1.0)
		"flag":  # a rag on a pole
			c.draw_rect(Rect2(p + Vector2(1, 0), Vector2(1, 8)), C_TEXT)
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(2, 0), p + Vector2(8, 1.5), p + Vector2(2, 4)]), C_AMBER)
		"home":  # a shack
			c.draw_colored_polygon(PackedVector2Array([p + Vector2(4, 0), p + Vector2(8, 4), p + Vector2(0, 4)]), C_AMBER)
			c.draw_rect(Rect2(p + Vector2(1, 4), Vector2(6, 4)), C_TEXT)
			c.draw_rect(Rect2(p + Vector2(3, 5), Vector2(2, 3)), C_PANEL)
		"kills":
			c.draw_circle(p + Vector2(4, 3.5), 3.5, C_TEXT)
			c.draw_rect(Rect2(p + Vector2(2, 6), Vector2(4, 2)), C_TEXT)
			c.draw_rect(Rect2(p + Vector2(2, 2), Vector2(1.5, 1.5)), C_PANEL)
			c.draw_rect(Rect2(p + Vector2(4.5, 2), Vector2(1.5, 1.5)), C_PANEL)


# the amber diamond that floats over something to pick up
func _loot_mark(w: Vector2) -> void:
	var p := iso(w) + Vector2(0, -10 + 2.0 * sin(time * 3.0))
	fx_node.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -3), p + Vector2(3, 0), p + Vector2(0, 3), p + Vector2(-3, 0)]), Color(1, 0.8, 0.25))


var peek_r := Rect2()  # the supply box on screen, empty when it isn't shown


func _draw_peek(vp: Vector2) -> void:
	peek_r = Rect2()
	# standing at a supply spot: a loot window showing what's inside before spending time (and noise) on it
	var spot = loot_near(hero.wpos)
	if spot == null or game_over or inv_open or paused or panel != "" or place_mode:
		return
	var c: Control = hud.ctl
	var it := loot_items(spot)
	var slots := []
	if it.shotgun:
		slots.append(["shotgun", "", "SHOTGUN", true])
	if it.get("riot", false) and not riot:
		slots.append(["riot", "", "ARMOR", true])
	if it.ammo > 0:
		slots.append(["ammo", "%d" % it.ammo, "AMMO", false])
	if it.shells > 0:
		slots.append(["shells", "%d" % it.shells, "SHELLS", false])
	if it.scrap > 0:
		slots.append(["scrap", "%d" % it.scrap, "SCRAP", false])
	if it.meds > 0:
		slots.append(["meds", "%d" % it.meds, "MEDS", false])
	const SW := 36.0  # slot width
	const SH := 28.0
	const GAP := 4.0
	var W := maxf(164.0, slots.size() * (SW + GAP) - GAP + 20.0)
	var H := 104.0
	var r := Rect2(Vector2(floor((vp.x - W) / 2.0), vp.y - H - (46.0 if touch.on else 30.0)), Vector2(W, H))
	peek_r = r
	# hard pixel drop shadow, then the panel
	c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.55))
	c.draw_style_box(_sb(C_PANEL, C_EDGE), r)
	c.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	# header: crate icon, title, loud tag
	_icon("crate", r.position + Vector2(10, 8))
	_t(r.position + Vector2(22, 16), "DROPPED THINGS" if drops.has(spot) else "SUPPLY CACHE", 7, C_AMBER)
	# noise tag: shows how loud the last rummage was, only while it still rings out
	if hero.search_t > 0.0 and spot.has("last_lvl") and time - spot.last_t < 0.5:
		var lt: Array = LOOT_TAG[spot.last_lvl]
		var tag := Rect2(Vector2(r.end.x - 38, r.position.y + 8), Vector2(28, 10))
		c.draw_rect(tag, Color(lt[1].r * 0.4, lt[1].g * 0.4, lt[1].b * 0.4))
		c.draw_rect(tag, lt[1], false, 1.0)
		_t(tag.position + Vector2(0, 8), lt[0], 6, lt[1], HORIZONTAL_ALIGNMENT_CENTER, tag.size.x)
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
	var key := by_device("", "A", "E")
	var lbl := "LOOTING..." if hero.search_t > 0.0 else by_device("HOLD SEARCH TO LOOT", "HOLD TO LOOT", "HOLD TO LOOT")
	var kw := maxf(12.0, _tw(key, 7) + 8.0) if key != "" else -5.0
	var x0 := b.position.x + (b.size.x - kw - 5 - _tw(lbl, 7)) / 2.0
	if key != "":
		_key(Vector2(x0, b.position.y + 2), key)
	_t(Vector2(x0 + kw + 5, b.position.y + 11), lbl, 7, C_TEXT if hero.search_t > 0.0 else C_AMBER)


# what E (A) does right here, as a chip under Rook: drawn on the HUD so night and dark rooms don't dim it
func _use_prompt() -> Variant:
	if game_over or home or inv_open or paused or panel != "":
		return null
	if survivor_near(hero.wpos):
		return ["Get them out", true]
	var o = folk.near(hero.wpos)
	if o != null and hero.riding == null:
		return ["Talk to " + o.who, true] if o.state == "home" else (["Hold to help " + o.who, true] if meds > 0 else ["%s needs meds" % o.who, false])
	var d = door_near(hero.wpos)
	if d != null and hero.riding == null:
		return ["Go inside the " + Quests.kind_name(d.kind), true]
	var b = folk.body_near(hero.wpos)
	if b != null:
		return ["Hold to bury " + b.name, true]
	if interior != null and hero.wpos.distance_to(interior.exit_pos) < 24.0:
		return ["Walk out the door to leave", false]
	if loot_near(hero.wpos) == null and hero.riding == null and bike_near(hero.wpos) != null:
		return ["Ride bike", true]
	if loot_near(hero.wpos) == null and hero.riding == null and bench_near(hero.wpos):
		return ["Use the workbench", true]
	if hero.riding != null and time < ride_hint_until:
		return ["Get off", true]
	var g = folk.grave_near(hero.wpos)
	if g != null:
		return ["%s. Lost on day %d." % [g.name, g.day], false]
	return null


func _draw_use_prompt() -> void:
	var u = _use_prompt()
	if u == null:
		return
	var c: Control = hud.ctl
	var key := by_device("", "A", "E") if u[1] else ""
	var kw := maxf(12.0, _tw(key, 7) + 8.0) + 5.0 if key != "" else 0.0
	var w := kw + _tw(u[0], 8) + 14.0
	var sp: Vector2 = get_viewport().get_canvas_transform() * iso(hero.wpos)
	var r := Rect2((sp + Vector2(-w / 2.0, 14)).floor(), Vector2(w, 17))
	c.draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.55))
	c.draw_style_box(_sb(C_PANEL, C_AMBER if u[1] else C_EDGE), r)
	if key != "":
		_key(r.position + Vector2(7, 3), key)
	_t(r.position + Vector2(7 + kw, 12), u[0], 8, C_TEXT if u[1] else C_MUTE)


func _draw_hud() -> void:
	var c: Control = hud.ctl
	var vp := c.size
	if home:
		_draw_home(vp)
		return
	if show_help:
		_draw_controls(vp)
		touch.draw(vp)
		return

	_draw_peek(vp)
	_draw_use_prompt()
	# left: survivor
	var L := Rect2(8, 8, 184, 64)
	c.draw_style_box(_sb(C_PANEL, C_EDGE), L)
	var x := L.position.x + 8
	var y := L.position.y
	var ay := 5 if vest else 9  # with armor: the health on top, the armor under it
	if vest:
		_t(Vector2(x, y + 20), "ARMOR", 6, C_MUTE)
		_hbar(Rect2(x + 32, y + 14, 112, 6), hero.armor / armor_max(), C_ARMOR)
		_t(Vector2(x + 148, y + 21), "%d" % ceili(hero.armor), 8, C_TEXT if hero.armor > 0.0 else C_RED, HORIZONTAL_ALIGNMENT_RIGHT, 20)
	_t(Vector2(x, y + ay + 6), "HP", 7, C_MUTE)
	var hk: float = hero.hp / hero.max_hp
	var hc := C_RED if hk > 0.3 or fmod(time, 0.6) < 0.3 else C_RED.lightened(0.4)
	_hbar(Rect2(x + 32, y + ay, 112, 6) if vest else Rect2(x + 26, y + ay, 118, 7), hk, hc)
	_t(Vector2(x + 148, y + ay + 7), "%d" % hero.hp, 8, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 20)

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
	elif not is_night and left <= SKIP_LEN and not place_mode:
		var s := "Hold %s: nightfall" % by_device("here", "D-Left", "N")
		var sw := _tw(s, 7)
		_t(Vector2(x, y + 34), s, 7, C_AMBER, HORIZONTAL_ALIGNMENT_RIGHT, 148)
		if skip_t > 0.0:
			c.draw_rect(Rect2(x + 148 - sw, y + 37, sw * skip_t / SKIP_HOLD, 2), C_AMBER)
	_t(Vector2(x, y + 54), "BASE", 7, C_MUTE)
	var bk := core_hp / CORE_MAX
	_hbar(Rect2(x + 28, y + 47, 92, 7), bk, C_AMBER if bk > 0.4 else C_RED)
	_t(Vector2(x + 124, y + 55), "%d%%" % int(bk * 100.0), 8, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, 24)

	# bottom chips
	if place_mode and not game_over:
		_draw_build_row(vp)
	else:
		build_rows.clear()
	if not touch.on:  # its buttons stand here
		var hp := Vector2(vp.x - 8, vp.y - 20)
		_key(hp - Vector2(_tw("Controls", 7) + 22, 0), "−" if pad_active else "F1")
		_t(hp + Vector2(-_tw("Controls", 7), 8), "Controls", 7, C_MUTE)
		var ix := hp.x - _tw("Controls", 7) - 30 - _tw("Inventory", 7)
		_key(Vector2(ix - 26, hp.y), "LB" if pad_active else "Tab")
		_t(Vector2(ix, hp.y + 8), "Inventory", 7, C_MUTE)
		if update_new and update_check and not game_over and not paused:
			var ux := vp.x - 8 - _tw("Update available", 7)
			_key(Vector2(ux - 26, vp.y - 36), "+" if pad_active else "Esc")
			_t(Vector2(ux, vp.y - 28), "Update available", 7, C_AMBER)
	if not game_over and not home and not inv_open and not paused and not (touch.on and panel != ""):
		_draw_hotbar(vp)
	if not game_over and minimap_on and not inv_open and interior == null:
		_draw_minimap(vp)  # the inventory takes the right half, where the minimap sits
	if not game_over:
		_draw_quest(vp)
		_draw_down(vp)
	if interior != null and not inv_open:
		var nm: String = Quests.kind_name(interior.kind).to_upper()
		var w := _tw(nm, 8) + 20
		var r := Rect2((vp.x - w) / 2, 8, w, 16)
		c.draw_style_box(_sb(C_PANEL, C_EDGE), r)
		_t(r.position + Vector2(0, 11), nm, 8, C_AMBER, HORIZONTAL_ALIGNMENT_CENTER, w)
	if not cheer.is_empty() and not (paused or inv_open or quest_fail or game_over):
		_draw_cheer(vp)
	if fade > 0.0:
		c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, fade))
	if not touch.menu():
		touch.draw(vp)
	if inv_open:
		_draw_inventory(vp)
	if panel != "" and not paused and not game_over and not inv_open:
		_draw_panel(vp)
	if touch.menu():
		touch.draw(vp)
	if quest_fail and not paused and not game_over:
		_draw_quest_fail(vp)
	if paused and not game_over:
		_draw_pause(vp)
	if game_over and not show_help:
		_draw_game_over(vp)


# ---------- quest done: the game cheers for the player ----------

const CHEER_LEN := 5.0
const PRAISE := {
	"easy": ["Nice work, %s!", "You did it, %s!", "Good going, %s!"],
	"medium": ["That's how it's done, %s!", "The base is proud of you, %s!", "Brilliant work, %s!"],
	"hard": ["Unbelievable, %s! What a fight!", "They'll tell stories about you, %s!", "Nothing can stop you, %s!"]}
const CONFETTI := [Color(0.95, 0.72, 0.25), Color(0.9, 0.35, 0.25), Color(0.45, 0.8, 0.6), Color(0.95, 0.92, 0.85), Color(0.5, 0.65, 0.95)]
var cheer := {}  # {"t","name","pts","praise","next"} while it plays


func _celebrate(qname: String, level: String, pts: int, opened := []) -> void:
	cheer = {"t": 0.0, "name": qname, "pts": pts, "praise": PRAISE[level].pick_random() % player_name.strip_edges(),
		"next": "Every quest is done. This town is yours." if quests.cur.is_empty() else "Next quest: %s" % quests.cur.name,
		"unlock": "" if opened.is_empty() else "Unlocked: %s" % ", ".join(opened.map(func(k): return UPGRADE_NAMES[k]))}
	sfx("quest", hero.wpos, -3.0)
	if pad_active:
		Input.start_joy_vibration(0, 0.2, 0.5, 0.35)


# 0..1 with a springy overshoot
func _pop(k: float) -> float:
	k = clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * k * k * k + 1.7 * k * k


func _draw_cheer(vp: Vector2) -> void:
	# centred, in the space above Rook so a fight stays visible
	var c: Control = hud.ctl
	var t: float = cheer.t
	var out := clampf((CHEER_LEN - t) / 0.4, 0.0, 1.0)  # fades and lifts away at the end
	var W := maxf(250.0, maxf(_tw(cheer.praise, 8), maxf(_tw(cheer.next, 7), _tw(cheer.unlock, 8))) + 24.0)
	var top := 80.0 - 10.0 * (1.0 - out)
	var mid := Vector2(vp.x / 2.0, top + 25)
	# light rays turning slowly behind the title
	for i in 12:
		var a := TAU * i / 12.0 + t * 0.35
		var ln := 105.0 * _pop(t / 0.5)
		if ln > 1.0:
			c.draw_colored_polygon(PackedVector2Array([mid, mid + Vector2.from_angle(a - 0.1) * ln, mid + Vector2.from_angle(a + 0.1) * ln]), Color(C_AMBER, 0.13 * out))
	# the box opens out from its middle
	var w := floorf(W * ease(clampf(t / 0.3, 0.0, 1.0), 0.3))  # no overshoot: the task panel and minimap are right beside it
	var box := Rect2(floorf(mid.x - w / 2.0), top, w, 86 if cheer.unlock == "" else 101)
	c.draw_style_box(_sb(Color(C_PANEL, 0.88 * out), Color(C_AMBER, 0.9 * out)), box)
	# the title: letters spring in one by one, then ride a small wave, with a glint running across
	var title := "QUEST DONE!"
	var x := mid.x - ui_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	for i in title.length():
		var cw := ui_font.get_string_size(title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var s := 2.0 * _pop((t - 0.12 - 0.045 * i) / 0.3)
		if s > 0.05 and t > 0.12 + 0.045 * i:
			var wave := roundf(sin(t * 5.0 - i * 0.55) * 1.6) if t > 0.9 else 0.0
			var at := Vector2(x + cw, mid.y + 12 + wave)
			var glint := clampf(1.0 - absf(fmod(t, 1.6) * 14.0 - 2.0 - i) / 1.5, 0.0, 1.0)
			for pass_ in [[Vector2(2, 2), Color(0, 0, 0, 0.9 * out)], [Vector2.ZERO, Color(C_AMBER.lightened(0.15 + 0.7 * glint), out)]]:
				c.draw_set_transform(at + pass_[0], 0.0, Vector2(s, s))
				c.draw_string(ui_font, Vector2(-cw / 2.0, 0), title[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, pass_[1])
		x += cw * 2.0
	c.draw_set_transform(Vector2.ZERO)
	# which quest, the points counting up, a word of praise, then what's next
	var a1 := clampf((t - 0.75) / 0.25, 0.0, 1.0) * out
	var pts := int(round(cheer.pts * clampf((t - 0.85) / 0.7, 0.0, 1.0)))
	var tail := "   +%d points" % pts
	var full: float = _tw(cheer.name + "   +%d points" % cheer.pts, 8)
	_t(Vector2(mid.x - full / 2.0, top + 52), cheer.name, 8, Color(C_TEXT, a1))
	_t(Vector2(mid.x - full / 2.0 + _tw(cheer.name, 8), top + 52), tail, 8, Color(C_AMBER.lightened(0.5 if t > 1.55 and t < 1.75 else 0.0), a1))
	_t(Vector2(mid.x - W / 2.0, top + 66), cheer.praise, 8, Color(C_TEXT, clampf((t - 1.2) / 0.25, 0.0, 1.0) * out), HORIZONTAL_ALIGNMENT_CENTER, W)
	_t(Vector2(mid.x - W / 2.0, top + 79), cheer.next, 7, Color(C_MUTE, clampf((t - 2.0) / 0.3, 0.0, 1.0) * out), HORIZONTAL_ALIGNMENT_CENTER, W)
	if cheer.unlock != "":
		_t(Vector2(mid.x - W / 2.0, top + 93), cheer.unlock, 8, Color(C_AMBER, clampf((t - 1.6) / 0.3, 0.0, 1.0) * out), HORIZONTAL_ALIGNMENT_CENTER, W)
	# confetti: two bursts from the box's sides, falling and fluttering (worked out from t, nothing stored)
	for i in 90:
		var side := -1.0 if i % 2 == 0 else 1.0
		var tt := t - 0.15 - (0.9 if i % 3 == 0 else 0.0)
		if tt <= 0.0:
			continue
		var r1 := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var r2 := fposmod(sin(i * 78.233) * 12543.123, 1.0)
		var v := Vector2(-side * (r1 * 170.0 - 45.0), -70.0 - 100.0 * r2)
		var p := Vector2(mid.x + side * W / 2.0, top + 50) + v * (1.0 - exp(-tt * 1.8)) / 1.8 + Vector2(sin(tt * 5.0 + i) * 4.0, 26.0 * tt * tt * (0.6 + 0.6 * r1))
		var flip := absf(cos(tt * (5.0 + 5.0 * r2) + i))
		var life := clampf((3.0 + r2 - tt) / 0.6, 0.0, 1.0) * out
		c.draw_rect(Rect2(p.floor(), Vector2(3, 1 + roundf(2.0 * flip))), Color(CONFETTI[i % CONFETTI.size()], life))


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
	_t(r.position + Vector2(0, 30), "THE BASE HAS FALLEN" if base else player_name.to_upper() + " IS DOWN", 15, C_RED, HORIZONTAL_ALIGNMENT_CENTER, W)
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
	var hov := over_btn.has_point(pointer())
	c.draw_style_box(_sb(Color(0.3, 0.2, 0.05, 0.95) if hov else Color(0.2, 0.14, 0.05, 0.95), C_AMBER if ready else C_EDGE, 3), over_btn)
	var lbl := "TRY AGAIN"
	var key := by_device("", "A", "Enter")
	var kw := maxf(12.0, _tw(key, 7) + 8.0) if key != "" else -6.0
	var tw := _tw(lbl, 8)
	var x0 := over_btn.position.x + (over_btn.size.x - kw - 6 - tw) / 2.0
	if key != "":
		_key(Vector2(x0, over_btn.position.y + 5.5), key)
	_t(Vector2(x0 + kw + 6, over_btn.position.y + 15), lbl, 8, C_AMBER if ready else C_MUTE)


const HELP := [
	["MOVE & FIGHT", [[["L-Click"], "Walk there (hold to steer)"], [["Click Rook"], "Select, face nearest zombie"], [["W", "A", "S", "D"], "Move"], [["Shift"], "Run"], [["C"], "Crouch: harder to spot"], [["Z"], "Crawl: hardest to spot"], [["R-Click"], "Attack, equipped weapon"], [["F"], "Quick bat swing"], [["R"], "Reload"]]],
	["SURVIVE", [[["Tab", "I"], "Inventory (R drops a slot)"], [["1", "2", "3"], "Pistol / shotgun / bat"], [["E"], "Search supplies (hold)"], [["E"], "Get on / off a bike"], [["E"], "Workbench: gear, base repairs"], [["H"], "Use meds"], [["B"], "Build; again to rotate"], [["Q"], "Flashlight (zombies see it)"]]],
	["CAMERA", [[["Mid-drag"], "Pan the map"], [["Swipe"], "Pan (trackpad)"], [["Edge"], "Cursor at edge scrolls"], [["Scroll"], "Zoom"], [["Space"], "Back to Rook"]]],
	["GAME", [[["Esc", "P"], "Pause, save, restart"], [["N"], "Jump to nightfall (hold)"], [["M"], "Show / hide minimap"], [["F11"], "Fullscreen"], [["F1"], "Show / hide this"]]],
]


const WEAPONS := {
	"pistol": ["PISTOL", "Loud. Draws the dead.", "1"],
	"shotgun": ["SHOTGUN", "Wide spread. Very loud.", "2"],
	"bat": ["BAT", "Barbed wire. Silent.", "3"],
}


# The bag: ammo, shells, scrap and meds take slots in stacks; loot that doesn't fit stays in the cache.
const BAG_SLOTS := 15  # plus PACK_SLOTS with the bigger backpack
const STACK := {"meds": 3, "ammo": 30, "shells": 12, "scrap": 25}
const BAG_NAMES := {"meds": ["Meds", "+40 HP. Click or H to use."], "ammo": ["Pistol rounds", "Loose 9 mm rounds. Click to ready the pistol."],
	"shells": ["Shotgun shells", "Buckshot. Click to ready the shotgun."], "scrap": ["Scrap", "Builds and repairs the base. Click to build."]}


const INV_COLS := 5


# picking a card: a weapon equips it, meds heal, rounds or shells equip their gun, scrap starts building
func _inv_use(id: String) -> void:
	match id:
		"meds":
			if meds == 0 or hero.hp >= hero.max_hp:
				sfx("dry", hero.wpos, -8.0)
			_use_meds()
		"ammo":
			_equip("pistol")
		"shells":
			_equip("shotgun")
		"scrap":
			inv_open = false
			panel = ""
			place_mode = true
		"":
			pass
		_:
			if _equip(id):
				inv_open = false


# drops everything in one bag slot
func _drop_slot(n: int) -> void:
	var st := _bag_stacks()
	if n < 0 or n >= st.size():
		sfx("dry", hero.wpos, -8.0)
		return
	_drop(st[n][0], st[n][1])


func bag_slots() -> int:
	return BAG_SLOTS + (PACK_SLOTS if backpack else 0)


func _bag_count(k: String) -> int:
	match k:
		"meds": return meds
		"scrap": return scrap
		"ammo": return hero.ammo_of("pistol")[1]
		"shells": return hero.ammo_of("shotgun")[1] if hero.has_shotgun else 0
	return 0


# the bag's stacks in slot order, [kind, count]
func _bag_stacks() -> Array:
	var out: Array = []
	for k in STACK:
		var n := _bag_count(k)
		while n > 0:
			out.append([k, mini(n, STACK[k])])
			n -= STACK[k]
	return out


# how many more of kind k fit: the empty slots plus room left in its last stack
func _bag_room(k: String) -> int:
	var n := _bag_count(k)
	var used := _bag_stacks().size()
	return maxi(0, bag_slots() - used) * STACK[k] + (posmod(-n, STACK[k]) if n > 0 else 0)


func _draw_inventory(vp: Vector2) -> void:
	# a panel over the right half of the screen: Rook and his gear on top, the bag grid below
	var c: Control = hud.ctl
	var W := floorf(vp.x / 2.0) - 8.0
	var o := Vector2(vp.x - W - 8.0, 8.0)
	var H := vp.y - 16.0
	var m := pointer()
	var tip := ""
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 1.0), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(14, 24), "INVENTORY", 13, C_TEXT)
	_t(o + Vector2(14, 24), "paused", 7, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 28)
	inv_cards.clear()
	# Rook
	var pr := Rect2(o.x + 14, o.y + 48, 96, 96)
	c.draw_style_box(_sb(Color(0.11, 0.12, 0.13), C_EDGE, 3), pr)
	var cm: Dictionary = char_meta
	var cw := Vector2(cm.cell[0], cm.cell[1])
	var f := int(time * 6.0) % int(cm.chars.hero.idle)
	# just Rook, cut out of the idle cell around his feet anchor and blown up
	var it: Texture2D = tex("res://assets/chars/%s_idle.png" % hero_look())
	if portrait_box.size == Vector2.ZERO:  # Rook's own pixels in the first idle frame, so he sits in the middle
		portrait_box = Rect2(it.get_image().get_region(Rect2i(Vector2i.ZERO, Vector2i(cw))).get_used_rect()).grow(1)
	var src := Rect2(portrait_box.position + Vector2(f * cw.x, 0), portrait_box.size)
	var dst := src.size * floorf((pr.size.y - 6.0) / src.size.y)  # biggest whole-pixel scale that fits
	c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # sharp pixels, no smearing
	var at := (pr.get_center() - dst / 2.0 - Vector2(0, 4)).floor()
	# soft ground shadow under his feet: stacked faint ovals fade out from the middle
	var feet := Vector2(at.x + dst.x / 2.0, at.y + dst.y - 4.0)
	for k in 4:
		c.draw_set_transform(feet, 0.0, Vector2(1, 0.3))
		c.draw_circle(Vector2.ZERO, dst.x * (0.6 - k * 0.12), Color(0, 0, 0, 0.18))
	c.draw_set_transform(Vector2.ZERO)
	c.draw_texture_rect_region(it, Rect2(at, dst), src)
	_t(Vector2(pr.position.x, o.y + 42), "ROOK", 7, C_MUTE)
	# gear: the three weapons
	var gx := pr.end.x + 8
	_t(Vector2(gx, o.y + 42), "GEAR", 7, C_MUTE)
	for id in WEAPONS:
		var k: int = inv_cards.size()
		var r := Rect2(gx, o.y + 48 + k * 32, o.x + W - 14 - gx, 28)
		var locked: bool = id == "shotgun" and not hero.has_shotgun
		var on: bool = hero.weapon == id
		var bg := Color(0.25, 0.18, 0.05, 0.95) if on else (Color(0.16, 0.17, 0.18) if r.has_point(m) and not locked else Color(0.11, 0.12, 0.13))
		c.draw_style_box(_sb(bg, C_AMBER if on else C_EDGE, 3), r)
		_key(r.position + Vector2(4, 7), WEAPONS[id][2])
		if locked:
			_t(r.position + Vector2(22, 18), "? Not found yet", 7, C_MUTE)
		else:
			var w: int = WSPR[id][0].length()
			_weapon_icon(id, r.position + Vector2(48, 14), minf(1.0, 48.0 / w))
			_t(r.position + Vector2(78, 18), WEAPONS[id][0], 8, C_AMBER if on else C_TEXT)
			var am: Array = hero.ammo_of(id) if id != "bat" else []
			_t(r.position + Vector2(0, 18), ("%d / %d" % [am[0], am[1]]) if id != "bat" else "melee", 7, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 6)
		if r.has_point(m) or inv_sel == k:
			tip = "%s: %s" % [WEAPONS[id][0], "not found yet, search buildings" if locked else WEAPONS[id][1]]
		inv_cards.append({"id": id, "rect": r})
	# stats under the gear
	var sy := pr.end.y + 4
	_icon("meds", Vector2(gx, sy))
	_t(Vector2(gx + 12, sy + 8), "%d / %d HP" % [int(hero.hp), int(hero.max_hp)], 7, C_TEXT)
	if vest:
		_t(Vector2(pr.position.x, sy + 8), "%s %d / %d" % ["Riot" if riot else "Vest", ceili(hero.armor), int(armor_max())], 7, C_ARMOR if hero.armor > 0.0 else C_RED)
	_icon("kills", Vector2(gx + 90, sy))
	_t(Vector2(gx + 102, sy + 8), "%d kills" % kills, 7, C_TEXT)
	# the bag
	var stacks := _bag_stacks()
	var by := pr.end.y + 30
	_t(Vector2(o.x + 14, by - 6), "BAG", 7, C_MUTE)
	_t(Vector2(o.x + 14, by - 6), "%d / %d slots" % [stacks.size(), bag_slots()], 7, C_RED if stacks.size() >= bag_slots() else C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 28)
	var cols := INV_COLS
	var cs := floorf((W - 28 - (cols - 1) * 4) / cols)
	var rh := 26.0 if backpack else 34.0  # four rows with the bigger backpack, in the same space
	for n in bag_slots():
		var r := Rect2(o.x + 14 + (n % cols) * (cs + 4), by + (n / cols) * rh, cs, rh - 4.0)
		var hov := r.has_point(m)
		c.draw_style_box(_sb(Color(0.16, 0.17, 0.18) if hov and n < stacks.size() else Color(0.11, 0.12, 0.13), C_EDGE, 3), r)
		inv_cards.append({"id": stacks[n][0] if n < stacks.size() else "", "rect": r})
		if n < stacks.size():
			var kind: String = stacks[n][0]
			c.draw_set_transform(r.get_center() - Vector2(8, 10), 0.0, Vector2(2, 2))
			_icon(kind, Vector2.ZERO)
			c.draw_set_transform(Vector2.ZERO)
			_t(r.position + Vector2(0, r.size.y - 3.0), "%d" % stacks[n][1], 7, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 4)
			if hov or inv_sel == 3 + n:
				tip = "%s x%d: %s" % [BAG_NAMES[kind][0], _bag_count(kind), BAG_NAMES[kind][1]]
		elif hov or inv_sel == 3 + n:
			tip = "Empty slot."
	# focus ring for D-pad / stick / arrow-key navigation
	var fr: Rect2 = inv_cards[clampi(inv_sel, 0, inv_cards.size() - 1)].rect.grow(2)
	c.draw_rect(fr, Color(0.35, 0.95, 0.85, 0.6 + 0.4 * sin(time * 6.0)), false, 1.0)
	# what the hovered or focused thing is
	var ty := by + ceilf(bag_slots() / float(cols)) * rh + 4
	c.draw_style_box(_sb(Color(0.11, 0.12, 0.13), C_EDGE, 3), Rect2(o.x + 14, ty, W - 28, 20))
	_t(Vector2(o.x + 20, ty + 13), tip if tip != "" else by_device("Tap an item to pick it.", "Point at an item to see what it is.", "Point at an item to see what it is."), 7, C_TEXT if tip != "" else C_MUTE)
	var fx := o.x + 14
	var fy := o.y + H - 22
	if touch.on:
		return  # the Use, Drop and Close buttons stand beside the bag
	fx += _key(Vector2(fx, fy), "1") + 2
	fx += _key(Vector2(fx, fy), "2") + 2
	fx += _key(Vector2(fx, fy), "3") + 4
	_t(Vector2(fx, fy + 8), "or click / A", 7, C_MUTE)
	fx += _tw("or click / A", 7) + 12
	fx += _key(Vector2(fx, fy), "X" if pad_active else "R") + 4
	_t(Vector2(fx, fy + 8), "drop" if pad_active else "/ right click: drop", 7, C_MUTE)
	_t(Vector2(o.x, fy + 8), "Tab / B close", 7, C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, W - 14)


var build_rows: Array = []  # [rect, BUILDS id], for clicks


# build mode, above the quick bar: what can be placed, and the keys
func _build_rect(i: int, vp: Vector2) -> Rect2:
	return Rect2(floorf((vp.x - 318.0) / 2.0) + i * 107.0, vp.y - (84 if touch.on else 76), 104, 36 if touch.on else 24)


func _draw_build_row(vp: Vector2) -> void:
	var c: Control = hud.ctl
	build_rows.clear()
	for i in BUILDS.size():
		var id: String = BUILDS.keys()[i]
		var r := _build_rect(i, vp)
		var on := id == place_kind
		var open := unlocked(id)
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if on else Color(0.07, 0.08, 0.09, 0.9), C_AMBER if on else C_EDGE, 3), r)
		_t(r.position + Vector2(5, 10), str(i + 1), 6, C_AMBER if on else C_MUTE)
		_t(r.position + Vector2(14, 10), BUILDS[id].name, 7, C_TEXT if open else C_MUTE)
		_t(r.position + Vector2(14, 20), "%d scrap" % BUILDS[id].cost if open else "at %d points" % UNLOCK[id], 6, C_MUTE if not open else (C_AMBER if scrap >= BUILDS[id].cost else C_RED))
		build_rows.append([r, id])
	if touch.on:
		return
	var s := "R-stick: aim   RT: build   RB: rotate   D-Right: next   B: close" if pad_active else "Click: build there   1 2 3: pick   B: rotate   Esc or any action: close"
	var w := _tw(s, 7) + 16
	var r2 := Rect2(floorf((vp.x - w) / 2), vp.y - 49, w, 14)
	c.draw_style_box(_sb(C_PANEL, C_EDGE), r2)
	_t(r2.position + Vector2(0, 10), s, 7, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER, w)


func _hot_rect(n: int, vp: Vector2) -> Rect2:
	return Rect2(floorf((vp.x - 196.0) / 2.0) + n * 49.0, vp.y - (42 if touch.on else 30), 46, 36 if touch.on else 24)


# always-on quick bar, bottom centre: the three weapons and meds, so switching never needs the inventory
func _draw_hotbar(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var items := ["pistol", "shotgun", "bat", "meds"]
	var sw := 46.0
	for n in items.size():
		var id: String = items[n]
		var r := _hot_rect(n, vp)
		var on: bool = hero.weapon == id
		var locked: bool = id == "shotgun" and not hero.has_shotgun
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.92) if on else Color(0.07, 0.08, 0.09, 0.85), C_AMBER if on else C_EDGE, 3), r)
		if not touch.on:
			_t(r.position + Vector2(3, 8), "H" if id == "meds" else str(n + 1), 6, C_AMBER if on else C_MUTE)
		if id == "meds":
			c.draw_set_transform(r.get_center() - Vector2(8, 8), 0.0, Vector2(2, 2))
			_icon("meds", Vector2.ZERO)
			c.draw_set_transform(Vector2.ZERO)
			_t(r.position + Vector2(0, r.size.y - 2), "%d" % meds, 6, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, sw - 3)
		elif locked:
			_t(r.position + Vector2(0, 17), "?", 8, C_TRACK.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, sw)
		else:
			var w: int = WSPR[id][0].length()
			_weapon_icon(id, r.get_center() + Vector2(2, -1), minf(1.0, 36.0 / w))
			if id != "bat":
				var am: Array = hero.ammo_of(id)
				_t(r.position + Vector2(0, r.size.y - 2), "%d" % (am[0] + am[1]), 6, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT, sw - 3)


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
	["MOVE & FIGHT", [[["L-Stick"], "Move"], [["LT"], "Run"], [["L3"], "Tap crouch, hold crawl"], [["P1"], "Paddle: set to L3 in 8BitDo app"], [["P2"], "Paddle: set to B (bat swing)"], [["R-Stick"], "Aim; edge scrolls map"], [["RT"], "Attack, equipped weapon"], [["B"], "Quick bat swing"], [["X"], "Reload"]]],
	["SURVIVE", [[["Y"], "Next weapon"], [["Home", "LB"], "Inventory (A picks, X drops)"], [["A"], "Search supplies (hold)"], [["A"], "Get on / off a bike"], [["A"], "Workbench: gear, base repairs"], [["D-Up"], "Flashlight (zombies see it)"], [["D-Down"], "Use meds"], [["RB", "RT"], "Build: R-stick aims, RT builds there"], [["D-Left"], "Rotate; hold: jump to nightfall"]]],
	["CAMERA", [[["R3"], "Crosshair back to Rook"], [["R-Stick"], "Pull back: camera home"], [["Mouse"], "Pan, zoom, edge scroll"]]],
	["GAME", [[["+"], "Pause, save, restart"], [["B"], "Back: close menu, resume"], [["Share"], "Show / hide minimap"], [["−"], "Show / hide this"]]],
]


const HELP_TOUCH := [
	["MOVE & FIGHT", [[["Stick"], "Move; push all the way to run"], [["Duck"], "Tap crouch, hold crawl"], [["Attack"], "Hold; aims by itself"], [["Attack"], "Drag off it: next zombie"], [["Bat"], "Quick bat swing"], [["Reload"], "Reload"]]],
	["SURVIVE", [[["Search"], "Shows up near things to use"], [["Bag"], "Tap an item, then Use or Drop"], [["Build"], "Drag the outline, then Place"], [["Light"], "Flashlight (zombies see it)"], [["Bottom row"], "Weapons and meds"]]],
	["CAMERA", [[["2 fingers"], "Zoom"]]],
	["GAME", [[["Clock"], "Hold: jump to nightfall"], [["Minimap"], "Tap: show / hide"], [["Pause"], "Save, settings, restart"]]],
]


var set_rows: Array = []  # Settings page: music and sounds row rects, for clicks


# controls tab: the one picked, else the controller when one is plugged in, else keyboard & mouse
func _ctl_tab() -> int:
	if help_tab >= 0:
		return help_tab
	if touch.on:
		return 2
	return 1 if not Input.get_connected_joypads().is_empty() else 0


# the plugged-in controller's name as the pad reports it, e.g. "8BitDo Ultimate 2"
func _pad_name() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return "CONTROLLER"
	var n := Input.get_joy_name(pads[0]).strip_edges().to_upper()
	return n.left(24) if n != "" else "CONTROLLER"


func _draw_controls(vp: Vector2) -> void:
	var c: Control = hud.ctl
	var tab := _ctl_tab()
	var help: Array = [HELP, HELP_PAD, HELP_TOUCH][tab]
	c.draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, 0.62))
	const ROW := 15.0
	const HEAD := 13.0
	const GAP := 9.0
	const TOP := 86.0  # title and tabs, the keyboard / controller switch
	# three columns: move & fight | survive | camera + game; always sized for both tabs, so switching never moves or resizes anything
	var col_of := func(si: int) -> int: return mini(si, 2)
	var key_w := [0.0, 0.0, 0.0]
	var txt_w := [0.0, 0.0, 0.0]
	var tallest := 0.0
	for hs in [HELP, HELP_PAD, HELP_TOUCH]:
		var col_h := [0.0, 0.0, 0.0]
		for si in hs.size():
			var ci: int = col_of.call(si)
			col_h[ci] += HEAD + hs[si][1].size() * ROW + (GAP if si >= 2 else 0.0)
			for line in hs[si][1]:
				var w := 0.0
				for ki in line[0].size():
					w += maxf(12.0, _tw(line[0][ki], 7) + 8.0) + 1 + (2 if ki > 0 else 0)
				key_w[ci] = maxf(key_w[ci], w)
				txt_w[ci] = maxf(txt_w[ci], _tw(line[1], 8))
		tallest = maxf(tallest, col_h.max())
	var cw := [0.0, 0.0, 0.0]
	for ci in 3:
		cw[ci] = key_w[ci] + 6 + txt_w[ci]
	var W := minf(vp.x - 8, maxf(440.0, 36 + cw[0] + cw[1] + cw[2] + 24))
	var gap := floorf((W - 36 - cw[0] - cw[1] - cw[2]) / 2.0)  # spare width goes between columns
	var H: float = TOP + tallest + 30.0
	var o := ((vp - Vector2(W, H)) / 2.0).floor()
	c.draw_style_box(_sb(Color(0.07, 0.08, 0.09, 0.97), C_EDGE, 4), Rect2(o, Vector2(W, H)))
	c.draw_rect(Rect2(o + Vector2(1, 1), Vector2(W - 2, 2)), C_AMBER)
	_t(o + Vector2(18, 24), "SETTINGS", 14, C_TEXT)
	_t(o + Vector2(18 + _tw("SETTINGS", 14) + 14, 24), version, 7, C_MUTE)  # what a player reports a problem with
	# General | Controls tabs, top right
	set_tabs.clear()
	var tx := o.x + W - 18
	for i in [1, 0]:
		var label: String = ["GENERAL", "CONTROLS"][i]
		var tw := _tw(label, 8) + 24
		tx -= tw
		var r := Rect2(tx, o.y + 12, tw, 18)
		var on: bool = i == set_tab
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if on else Color(0.11, 0.12, 0.13), C_AMBER if on else C_EDGE, 3), r)
		_t(r.position + Vector2(0, 13), label, 8, C_AMBER if on else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, tw)
		set_tabs.append({"i": i, "rect": r})
		tx -= 4
	c.draw_rect(Rect2(o + Vector2(18, 36), Vector2(W - 36, 1)), C_EDGE)
	set_rows.clear()
	help_tabs.clear()
	if set_tab == 0:
		# general: music, sounds, the update check and auto heal, one row each
		var aw := minf(W - 36, 320.0)
		for i in 4:
			var r := Rect2(Vector2(o.x + (W - aw) / 2.0, o.y + 70 + i * 30).floor(), Vector2(aw, 22))
			var sel := i == set_sel
			c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if sel else Color(0.11, 0.12, 0.13), C_AMBER if sel else C_EDGE, 3), r)
			if i == 0:
				_draw_level_row(r, "MUSIC", music_level, music_on and music_level > 0, sel)
			elif i == 1:
				_draw_level_row(r, "SOUNDS", sound_level, true, sel)
			elif i == 3:
				_draw_level_row(r, "AUTO HEAL AT", auto_heal, auto_heal > 0, sel)
			else:
				_t(r.position + Vector2(10, 14), "CHECK FOR UPDATES", 8, C_AMBER if sel else C_TEXT)
				_t(r.position + Vector2(0, 14), "ON" if update_check else "OFF", 8, C_AMBER if update_check else C_MUTE, HORIZONTAL_ALIGNMENT_RIGHT, aw - 10)
			set_rows.append(r)
		_t(Vector2(o.x, o.y + 200), ["Music can be switched off.", "Sounds only go down, never off.", "Asks GitHub for the newest build now and then. Sends nothing about you or your saves.",
			("Uses a med at %d%% health or less. Meds a quest asks you to carry are left alone." % (auto_heal * 10)) if auto_heal > 0 else "Off. Pick a health level and Rook uses a med when he drops to it."][set_sel], 7, C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, W)
		if touch.on:
			return  # the Close button stands under the page
		c.draw_rect(Rect2(o + Vector2(18, H - 24), Vector2(W - 36, 1)), C_EDGE)
		var ax := o.x + 18
		ax += _key(Vector2(ax, o.y + H - 18), "B" if pad_active else "F1") + 4
		_t(Vector2(ax, o.y + H - 10), "close.   Up / down: pick.   Left / right: level.   A / Enter: on / off.   Tab or LB / RB: switch tab.", 7, C_MUTE)
		return
	# controls: keyboard / controller tabs
	_t(o + Vector2(18, 56), "Showing:", 7, C_MUTE)
	tx = o.x + 18 + _tw("Showing:", 7) + 8
	for i in 3:
		var label: String = ["KEYBOARD & MOUSE", _pad_name(), "TOUCH"][i]
		var tw := _tw(label, 7) + 16
		var r := Rect2(tx, o.y + 45, tw, 16)
		var on: bool = i == tab
		c.draw_style_box(_sb(Color(0.25, 0.18, 0.05, 0.95) if on else Color(0.11, 0.12, 0.13), C_AMBER if on else C_EDGE, 3), r)
		_t(r.position + Vector2(0, 11), label, 7, C_AMBER if on else C_MUTE, HORIZONTAL_ALIGNMENT_CENTER, tw)
		help_tabs.append({"i": i, "rect": r})
		tx += tw + 4
	c.draw_rect(Rect2(o + Vector2(18, 79), Vector2(W - 36, 1)), C_EDGE)
	var cy := [o.y + TOP, o.y + TOP, o.y + TOP]
	var cx := [o.x + 18, o.x + 18 + cw[0] + gap, o.x + 18 + cw[0] + cw[1] + gap * 2]
	for si in help.size():
		var sec: Array = help[si]
		var col: int = col_of.call(si)
		var p := Vector2(cx[col], cy[col])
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
			_t(Vector2(p.x + key_w[col] + 6, ky + 8), line[1], 8, C_TEXT)
	if touch.on:
		return
	c.draw_rect(Rect2(o + Vector2(18, H - 24), Vector2(W - 36, 1)), C_EDGE)
	var fx := o.x + 18
	fx += _key(Vector2(fx, o.y + H - 18), "B" if tab == 1 else "F1") + 4
	_t(Vector2(fx, o.y + H - 10), "close.   Left / right: keyboard, controller or touch.   Tab or LB / RB: switch tab.", 7, C_MUTE)


func _setup_input() -> void:
	var keys := {
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"run": [KEY_SHIFT], "reload": [KEY_R], "interact": [KEY_E], "heal": [KEY_H], "build": [KEY_B],
		"rotate": [KEY_T], "skip": [KEY_N], "melee": [KEY_F], "restart": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_R], "fullscreen": [KEY_F11], "flashlight": [KEY_Q], "pause": [KEY_ESCAPE, KEY_P], "help": [KEY_F1], "inventory": [KEY_TAB, KEY_I], "slot1": [KEY_1], "slot2": [KEY_2], "slot3": [KEY_3],
		"crouch": [KEY_C], "crawl": [KEY_Z], "minimap": [KEY_M],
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
		"flashlight": JOY_BUTTON_DPAD_UP, "heal": JOY_BUTTON_DPAD_DOWN, "rotate": JOY_BUTTON_DPAD_LEFT, "skip": JOY_BUTTON_DPAD_LEFT,
		"pause": JOY_BUTTON_START, "help": JOY_BUTTON_BACK, "restart": JOY_BUTTON_START, "minimap": JOY_BUTTON_MISC1,
	}
	for a in pad_buttons:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad_buttons[a]
		InputMap.action_add_event(a, jb)
	# back paddles (8BitDo P1 / P2): one press to crouch, one to crawl, no stick click needed
	for a in [["crouch", JOY_BUTTON_PADDLE1], ["crawl", JOY_BUTTON_PADDLE2]]:
		var jb := InputEventJoypadButton.new()
		jb.button_index = a[1]
		InputMap.action_add_event(a[0], jb)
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
	touch.input(e)
	if home_edit:
		_name_input(e)
		return
	if home and not intro and updater == null and home_del == 0 and home_new == 0 and e.is_pressed() and not e.is_echo() and ((e is InputEventKey and e.keycode in [KEY_DELETE, KEY_BACKSPACE]) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_X)):
		_home_delete_request()
	elif home and updater != null and "upd_no" in _home_items() and e.is_pressed() and ((e is InputEventKey and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)):
		_update_close()
	elif home and home_del > 0 and e.is_pressed() and ((e is InputEventKey and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)):
		home_sel = home_del - 1
		home_del = 0
	elif home and home_new > 0 and e.is_pressed() and ((e is InputEventKey and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.button_index == JOY_BUTTON_B)):
		_diff_back()
	# remember which device was used last, so aim, placement and on-screen hints follow it
	if e is InputEventMouseMotion:
		mouse_move_ms = Time.get_ticks_msec()
	if touch.mine(e):
		pass
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.4):
		touch.hide()
		pad_active = true
		if not pad_seen:
			pad_seen = true
			hero_selected = true  # controller players get lock-on too; R3 toggles it
	elif e is InputEventMouseButton or e is InputEventKey or (e is InputEventMouseMotion and e.relative.length() > 3.0):
		touch.hide()
		pad_active = false




func cursor_world() -> Vector2:
	# where the player is pointing: the mouse, or with a controller a spot just in front of Rook
	if pad_active:
		return hero.wpos + hero.aim * 26.0 if xhair_parked() else xhair_world()
	return mouse_world()
