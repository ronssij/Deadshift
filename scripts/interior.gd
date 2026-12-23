extends Node2D
# A building's inside: rooms split by walls with doorways, furniture, supply caches, room lights, and the
# dead asleep in the dark. Built far past the town when Rook walks in through a door, freed when he walks out.
# Walls are low (a cut-away view) so Rook stays in sight; they still block light, bullets and the way.
# The same door always gives the same layout (seeded by the door's index).

const ORIGIN := Vector2(6000, 6000)  # far past the town's edge
const T := 4.0  # wall thickness
const WALL_H := 12.0
const DOOR_W := 18.0  # doorways between rooms
const ENTRY_W := 22.0  # the front door gap in the south wall
const CELL := 4.0  # path grid
const ZH := 0.866  # height to screen, as the props are drawn

# kind: size [w, d], floor colours, wall colour, furniture [w, d, h, colour], dead [min, max] and their types,
# how its rooms are lit (weights: generator lamp, flickering tube, fire barrel, nothing), supply caches [min, max]
const STYLES := {
	"pharmacy": {"size": [120, 90], "floor": ["#cfcabb", "#bdb8a8"], "wall": "#8f9a96", "items": [[30, 6, 14, "#d8d4ca"], [20, 6, 11, "#6f8f86"], [14, 8, 10, "#9a8a6a"]],
		"z": [2, 3], "zt": ["walker", "crawler"], "light": [1, 3, 0, 2], "caches": [2, 3]},
	"liquor": {"size": [100, 80], "floor": ["#6a5a48", "#5c4e3e"], "wall": "#6e5f50", "items": [[30, 6, 14, "#5a3a26"], [12, 10, 9, "#3c2c22"]],
		"z": [1, 3], "zt": ["walker", "crawler"], "light": [0, 2, 1, 3], "caches": [1, 2]},
	"gun": {"size": [100, 80], "floor": ["#56524c", "#4a4742"], "wall": "#5d5a55", "items": [[30, 6, 14, "#3a3632"], [16, 8, 10, "#6a5e4a"]],
		"z": [2, 3], "zt": ["walker", "runner"], "light": [1, 2, 0, 2], "caches": [2, 2]},
	"hardware": {"size": [140, 100], "floor": ["#8a8478", "#7e786c"], "wall": "#7a7468", "items": [[36, 6, 16, "#a0452e"], [14, 10, 8, "#6a6a62"], [10, 10, 12, "#8a6a3a"]],
		"z": [2, 4], "zt": ["walker", "crawler"], "light": [0, 2, 1, 2], "caches": [2, 3]},
	"grocery": {"size": [170, 120], "floor": ["#b7b1a2", "#a7a192"], "wall": "#8c8577", "items": [[40, 6, 13, "#c9c4b0"], [40, 6, 13, "#7a8a6a"], [16, 10, 10, "#9a9a92"]],
		"z": [3, 5], "zt": ["walker", "crawler", "bloater"], "light": [0, 2, 1, 3], "caches": [2, 4]},
	"police": {"size": [170, 130], "floor": ["#5f6670", "#565c66"], "wall": "#6a7280", "items": [[16, 10, 9, "#6a4a32"], [20, 5, 16, "#5a6270"], [10, 10, 8, "#3a3a3e"]],
		"z": [3, 5], "zt": ["walker", "riot", "crawler"], "light": [2, 3, 0, 2], "caches": [2, 4]},
	"fire": {"size": [160, 120], "floor": ["#7a6e64", "#6e635a"], "wall": "#8a3a2e", "items": [[20, 5, 16, "#8a2a22"], [16, 10, 9, "#5a5048"], [24, 12, 6, "#6a6a6a"]],
		"z": [2, 4], "zt": ["walker", "crawler"], "light": [1, 2, 1, 2], "caches": [2, 3]},
	"civic": {"size": [180, 130], "floor": ["#9a8a72", "#8a7a64"], "wall": "#a89a84", "items": [[18, 10, 9, "#5a3a26"], [26, 6, 15, "#4a3424"], [10, 10, 12, "#6a5a4a"]],
		"z": [3, 5], "zt": ["walker", "crawler", "screamer"], "light": [1, 2, 1, 2], "caches": [2, 3]},
	"school": {"size": [220, 150], "floor": ["#a49a84", "#958b76"], "wall": "#8a9a8c", "items": [[8, 6, 7, "#8a6a42"], [8, 6, 7, "#7a5a3a"], [24, 5, 15, "#4a6a7a"], [18, 8, 8, "#5a4a3a"]],
		"z": [4, 6], "zt": ["walker", "crawler", "screamer"], "light": [0, 3, 1, 4], "caches": [3, 4]},
	"mall": {"size": [230, 160], "floor": ["#c2bcae", "#b2ac9e"], "wall": "#9a9488", "items": [[40, 6, 13, "#8a6a8a"], [16, 16, 8, "#6a6a62"], [30, 6, 14, "#3a6a8a"]],
		"z": [4, 7], "zt": ["walker", "crawler", "bloater", "runner"], "light": [0, 2, 2, 3], "caches": [3, 5]},
	# wards of beds and curtains, gurneys left in the halls; the emergency generator still feeds some tubes
	"hospital": {"size": [240, 170], "floor": ["#d6d2c6", "#c6c2b6"], "wall": "#b8c4c0", "items": [[16, 9, 7, "#e8e4da"], [16, 9, 7, "#d8d4ca"], [3, 18, 14, "#7a9a92"], [14, 6, 6, "#9aa0a3"], [20, 6, 13, "#c9d0cc"]],
		"z": [5, 8], "zt": ["walker", "walker", "crawler", "bloater"], "light": [1, 4, 0, 3], "caches": [3, 5]},
	"jail": {"size": [200, 140], "floor": ["#5a5a58", "#504f4d"], "wall": "#6a6a66", "items": [[14, 6, 6, "#7a7a76"], [20, 5, 16, "#4a4a48"], [10, 10, 8, "#3a3a38"]],
		"z": [4, 6], "zt": ["walker", "riot", "crawler"], "light": [1, 3, 0, 3], "caches": [2, 4]},
}
const KINDS := ["hospital", "pharmacy", "liquor", "gun", "hardware", "grocery", "police", "fire", "civic", "school", "mall", "jail"]

var main
var kind := ""
var door: Dictionary  # the town supply spot this door belongs to
var bounds := Rect2()  # walkable inside, between the outer walls
var exit_pos := Vector2.ZERO  # the front door, on the south wall
var spawn := Vector2.ZERO  # where Rook stands after walking in
var rooms: Array = []  # Rect2
var walls: Array = []  # Rect2: stop bullets and light
var solids: Array = []  # Rect2: walls and furniture, for push_out
var caches: Array = []  # loot spots, same shape as main.loot entries plus "room": true
var zombie_spots: Array = []  # Vector2, the dead asleep in here
var survivor_spot := Vector2.INF
var astar := AStarGrid2D.new()
var blocks: Array = []  # wall and furniture nodes in the y-sorted world
var lights: Array = []  # {light, kind, energy, pos}
var _st: Dictionary
var _floor: Array = []  # [PackedVector2Array, Color]
var _rng := RandomNumberGenerator.new()


class Block extends Node2D:
	var polys: Array = []  # [PackedVector2Array, Color]

	func _draw() -> void:
		for p in polys:
			draw_colored_polygon(p[0], p[1])
			draw_polyline(p[0] + PackedVector2Array([p[0][0]]), Color(0, 0, 0, 0.35), 1.0)


func build(m, d: Dictionary, seed_i: int, k: String) -> void:
	main = m
	door = d
	kind = k
	_st = STYLES[k]
	_rng.seed = seed_i * 7919 + 17
	z_index = -3
	var sz := Vector2(_st.size[0], _st.size[1])
	bounds = Rect2(ORIGIN - sz / 2.0, sz)
	exit_pos = Vector2(bounds.get_center().x, bounds.end.y + T)
	spawn = Vector2(exit_pos.x, bounds.end.y - 10.0)
	_split_rooms()
	_outer_walls()
	_grid()
	var keep: Array = [spawn]  # points that must stay reachable from the door
	for r in rooms:
		keep.append(r.get_center())
	_furnish(keep)
	_place_caches()
	_place_dead()
	_rng.seed = seed_i + 7919  # the lights stay put when a difficulty switch changes how many dead were placed
	_light_rooms()
	_paint_floor()
	queue_redraw()


func _split_rooms() -> void:
	# split the biggest room across its long side until rooms are about 70-90 across; each split wall has a doorway
	rooms = [bounds]
	for i in 6:
		rooms.sort_custom(func(a, b): return a.get_area() > b.get_area())
		var r: Rect2 = rooms[0]
		var along_x := r.size.x >= r.size.y
		var long := r.size.x if along_x else r.size.y
		if long < 90.0:
			break
		var cut := roundf(long * _rng.randf_range(0.4, 0.6))
		if along_x and absf(r.position.x + cut - spawn.x) < 16.0 and r.end.y >= bounds.end.y - 1.0:
			cut = roundf(spawn.x - r.position.x + (20.0 if _rng.randf() < 0.5 else -20.0))  # never a wall across the front door
		var short := r.size.y if along_x else r.size.x
		var gap := _rng.randf_range(6.0, short - DOOR_W - 6.0)
		rooms.remove_at(0)
		if along_x:
			var x := r.position.x + cut
			rooms.append(Rect2(r.position, Vector2(cut - T / 2.0, r.size.y)))
			rooms.append(Rect2(Vector2(x + T / 2.0, r.position.y), Vector2(r.size.x - cut - T / 2.0, r.size.y)))
			_wall(Rect2(x - T / 2.0, r.position.y, T, gap))
			_wall(Rect2(x - T / 2.0, r.position.y + gap + DOOR_W, T, r.size.y - gap - DOOR_W))
		else:
			var y := r.position.y + cut
			rooms.append(Rect2(r.position, Vector2(r.size.x, cut - T / 2.0)))
			rooms.append(Rect2(Vector2(r.position.x, y + T / 2.0), Vector2(r.size.x, r.size.y - cut - T / 2.0)))
			_wall(Rect2(r.position.x, y - T / 2.0, gap, T))
			_wall(Rect2(r.position.x + gap + DOOR_W, y - T / 2.0, r.size.x - gap - DOOR_W, T))


func _outer_walls() -> void:
	var b := bounds
	_wall(Rect2(b.position.x - T, b.position.y - T, b.size.x + 2 * T, T))
	_wall(Rect2(b.position.x - T, b.position.y, T, b.size.y + T))
	_wall(Rect2(b.end.x, b.position.y, T, b.size.y + T))
	var gx := exit_pos.x - ENTRY_W / 2.0
	_wall(Rect2(b.position.x, b.end.y, gx - b.position.x, T))
	_wall(Rect2(gx + ENTRY_W, b.end.y, b.end.x - gx - ENTRY_W, T))


func _wall(r: Rect2) -> void:
	if r.size.x < 0.5 or r.size.y < 0.5:
		return
	walls.append(r)
	_solid(r, WALL_H, Color(_st.wall), true)


func _solid(r: Rect2, h: float, col: Color, wall := false) -> void:
	solids.append(r)
	var b := Block.new()
	var c := r.get_center()
	b.position = main.iso(c)
	var a := r.position
	var e := r.end
	var P := func(x: float, y: float, z: float) -> Vector2: return main.iso(Vector2(x, y)) - Vector2(0, z * ZH * main.WS) - b.position
	b.polys = [
		[PackedVector2Array([P.call(a.x, e.y, 0), P.call(e.x, e.y, 0), P.call(e.x, e.y, h), P.call(a.x, e.y, h)]), col],
		[PackedVector2Array([P.call(e.x, a.y, 0), P.call(e.x, e.y, 0), P.call(e.x, e.y, h), P.call(e.x, a.y, h)]), col.darkened(0.3)],
		[PackedVector2Array([P.call(a.x, a.y, h), P.call(e.x, a.y, h), P.call(e.x, e.y, h), P.call(a.x, e.y, h)]), col.darkened(0.65) if wall else col.lightened(0.15)],
	]
	main.world_node.add_child(b)
	blocks.append(b)
	var lng := maxf(r.size.x, r.size.y)
	if lng > 16.0 and minf(r.size.x, r.size.y) <= 6.0:
		main.thin_props.append({"r": r, "sy": b.position.y, "x": r.size.x > r.size.y, "room": true})
	if wall:  # walls throw the flashlight's shadow
		var o := LightOccluder2D.new()
		var poly := OccluderPolygon2D.new()
		poly.polygon = PackedVector2Array([main.iso(a), main.iso(Vector2(e.x, a.y)), main.iso(e), main.iso(Vector2(a.x, e.y))])
		o.occluder = poly
		add_child(o)


func _grid() -> void:
	var g := bounds.grow(T + 8.0)
	astar.region = Rect2i(0, 0, ceili(g.size.x / CELL), ceili(g.size.y / CELL))
	astar.cell_size = Vector2(CELL, CELL)
	astar.offset = g.position
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for r in solids:
		_mark(r, true)


func _mark(r: Rect2, on: bool) -> void:
	var g := r.grow(3.0)  # a body's radius
	for cx in range(floori((g.position.x - astar.offset.x) / CELL), ceili((g.end.x - astar.offset.x) / CELL)):
		for cy in range(floori((g.position.y - astar.offset.y) / CELL), ceili((g.end.y - astar.offset.y) / CELL)):
			if astar.is_in_bounds(cx, cy):
				astar.set_point_solid(Vector2i(cx, cy), on)


func cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int((p.x - astar.offset.x) / CELL), 0, astar.region.size.x - 1), clampi(int((p.y - astar.offset.y) / CELL), 0, astar.region.size.y - 1))


func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if b.y <= bounds.end.y or absf(b.x - exit_pos.x) > ENTRY_W:
		b = b.clamp(bounds.position + Vector2(4, 4), bounds.end - Vector2(4, 4))  # only the doorstep leads out, not the dark round the walls
	var ca: Vector2i = main.open_cell(astar, (a - astar.offset) / CELL)
	if astar.is_point_solid(ca):
		return out
	var ids := astar.get_id_path(ca, cell(b), true)
	for i in range(1 if ca == cell(a) else 0, ids.size()):
		out.append(astar.offset + (Vector2(ids[i]) + Vector2(0.5, 0.5)) * CELL)
	return out


func _reachable(keep: Array) -> bool:
	for p in keep:
		if astar.get_id_path(cell(spawn), cell(p), false).is_empty() and cell(p) != cell(spawn):
			return false
	return true


func _free(r: Rect2, pad: float) -> bool:
	if not bounds.grow(-2.0).encloses(r):
		return false
	var g := r.grow(pad)
	for s in solids:
		if g.intersects(s):
			return false
	if g.intersects(Rect2(exit_pos - Vector2(ENTRY_W, 28), Vector2(ENTRY_W * 2, 30))):
		return false  # keep the way in clear
	for c in caches:
		if g.has_point(c.pos):
			return false
	return true


func _furnish(keep: Array) -> void:
	for r in rooms:
		var n := int(r.get_area() / 1500.0) + _rng.randi_range(0, 1)
		for i in n * 4:
			if n <= 0:
				break
			var it: Array = _st.items[_rng.randi_range(0, _st.items.size() - 1)]
			var sz := Vector2(it[0], it[1])
			if _rng.randf() < 0.4:
				sz = Vector2(sz.y, sz.x)
			if sz.x > r.size.x - 12.0 or sz.y > r.size.y - 12.0:
				continue
			# against a wall more often than not, like real rooms
			var p := Vector2(_rng.randf_range(r.position.x + 4, r.end.x - sz.x - 4), _rng.randf_range(r.position.y + 4, r.end.y - sz.y - 4))
			if _rng.randf() < 0.5:
				p.y = r.position.y + 2.0 if sz.x > sz.y else p.y
				p.x = p.x if sz.x > sz.y else r.position.x + 2.0
			var rr := Rect2(p, sz)
			# keep doorways open: nothing within 10 of a wall's gap
			if not _free(rr, 6.0) or keep.any(func(k): return rr.grow(4.0).has_point(k)):
				continue
			_mark(rr, true)
			if not _reachable(keep):
				_mark(rr, false)
				for s in solids:
					_mark(s, true)
				continue
			_solid(rr, it[2], Color(it[3]))
			n -= 1


func _open_point(r: Rect2) -> Vector2:
	for i in 60:
		var p := Vector2(_rng.randf_range(r.position.x + 6, r.end.x - 6), _rng.randf_range(r.position.y + 6, r.end.y - 6))
		if not astar.is_point_solid(cell(p)) and _free(Rect2(p - Vector2(4, 4), Vector2(8, 8)), 2.0) \
				and not astar.get_id_path(cell(spawn), cell(p), false).is_empty():
			return p
	return Vector2.INF


# a free spot in rooms[i], else the next room along (farthest first)
func _spot(rs: Array, i: int) -> Vector2:
	for k in rs.size():
		var p := _open_point(rs[(i + k) % rs.size()])
		if p != Vector2.INF:
			return p
	return Vector2.INF


func _far_rooms() -> Array:
	var rs := rooms.duplicate()
	rs.sort_custom(func(a, b): return a.get_center().distance_to(spawn) > b.get_center().distance_to(spawn))
	return rs


func _place_caches() -> void:
	var rs := _far_rooms()
	var n := _rng.randi_range(_st.caches[0], _st.caches[1])
	for i in n:
		var p := _spot(rs, i)
		if p == Vector2.INF:
			continue
		caches.append({"pos": p, "searched": false, "kind": kind, "room": true})
		# a little crate marks it
		var cr := Rect2(p + Vector2(-3, -9), Vector2(7, 5))
		if _free(cr, 0.0):
			_solid(cr, 6.0, Color("#8a6a3a"))
			_mark(cr, true)


func _place_dead() -> void:
	var n := roundi(_rng.randi_range(_st.z[0], _st.z[1]) * main.df("count"))
	var rs := _far_rooms()
	survivor_spot = _spot(rs, 0)
	for i in n:
		var p := _spot(rs, i)
		if p != Vector2.INF and p.distance_to(spawn) > 45.0 and p.distance_to(survivor_spot) > 30.0:
			zombie_spots.append(p)


func _light_rooms() -> void:
	var w: Array = _st.light
	var total: float = w[0] + w[1] + w[2] + w[3]
	for r in rooms:
		var roll := _rng.randf() * total
		var k := "lamp" if roll < w[0] else ("tube" if roll < w[0] + w[1] else ("fire" if roll < w[0] + w[1] + w[2] else ""))
		var c: Vector2 = r.get_center()
		match k:
			"lamp": _light(c, 60.0, Color(1, 0.86, 0.62), 0.9, k)
			"tube": _light(c, 70.0, Color(0.78, 0.92, 1.0), 0.85, k)
			"fire":
				var p := _open_point(r)
				if p != Vector2.INF:
					var br := Rect2(p - Vector2(3, 3), Vector2(6, 6))
					_solid(br, 7.0, Color("#5a3a2a"))
					_mark(br, true)
					_light(p, 70.0, Color(1, 0.55, 0.25), 1.1, k)
		# daylight through the windows of rooms on the outer walls (none on the cut-away south side)
		if r.position.y <= bounds.position.y + 1.0 or r.position.x <= bounds.position.x + 1.0 or r.end.x >= bounds.end.x - 1.0:
			var wp := Vector2(c.x, r.position.y + 10.0) if r.position.y <= bounds.position.y + 1.0 else Vector2(r.position.x + 10.0 if r.position.x <= bounds.position.x + 1.0 else r.end.x - 10.0, c.y)
			_light(wp, 46.0, Color(0.85, 0.85, 0.8), 0.55, "day")
	_light(exit_pos - Vector2(0, 8), 40.0, Color(0.9, 0.88, 0.8), 0.6, "day")


func _light(p: Vector2, radius: float, col: Color, energy: float, k: String) -> void:
	var l := PointLight2D.new()
	l.texture = main._radial_tex()
	l.texture_scale = radius * main.WS * 2.0 / 128.0
	l.color = col
	l.position = main.iso(p)
	l.scale = Vector2(1, 0.5)
	l.range_item_cull_mask = 3
	l.shadow_enabled = true
	l.shadow_item_cull_mask = 1
	add_child(l)
	lights.append({"light": l, "kind": k, "energy": energy, "seed": _rng.randf() * 100.0})


# daylight: 0 at night, up to 1 at noon
func update_lights(t: float, daylight: float) -> void:
	for l in lights:
		var e: float = l.energy
		match l.kind:
			"tube":  # a dying tube: mostly on, dropping out in short bursts
				var s: float = sin(t * 2.3 + l.seed) * sin(t * 5.1 + l.seed * 2.0)
				e *= 0.0 if s > 0.55 else (0.5 if s > 0.45 else 1.0)
			"fire":
				e *= 0.8 + 0.2 * sin(t * 17.0 + l.seed) * sin(t * 7.0)
			"day":
				e *= daylight
		l.light.energy = e
		l.light.visible = e > 0.01


func ambient(daylight: float) -> Color:
	return Color(0.05, 0.05, 0.08).lerp(Color(0.16, 0.15, 0.17), daylight)


func _paint_floor() -> void:
	var a: Color = Color(_st.floor[0])
	var b: Color = Color(_st.floor[1])
	var x := bounds.position.x
	while x < bounds.end.x:
		var y := bounds.position.y
		while y < bounds.end.y:
			var e := Vector2(minf(x + 8.0, bounds.end.x), minf(y + 8.0, bounds.end.y))
			var c := a if (int((x - bounds.position.x) / 8.0) + int((y - bounds.position.y) / 8.0)) % 2 == 0 else b
			c = c.darkened(_rng.randf() * 0.12)  # grime
			_floor.append([PackedVector2Array([main.iso(Vector2(x, y)), main.iso(Vector2(e.x, y)), main.iso(e), main.iso(Vector2(x, e.y))]), c])
			y += 8.0
		x += 8.0
	# the doorstep
	var g := Vector2(exit_pos.x - ENTRY_W / 2.0, bounds.end.y)
	_floor.append([PackedVector2Array([main.iso(g), main.iso(g + Vector2(ENTRY_W, 0)), main.iso(g + Vector2(ENTRY_W, T)), main.iso(g + Vector2(0, T))]), a.darkened(0.3)])
	# stains and dried blood, debris
	for i in int(bounds.get_area() / 900.0):
		var p := Vector2(_rng.randf_range(bounds.position.x, bounds.end.x), _rng.randf_range(bounds.position.y, bounds.end.y))
		var rad := _rng.randf_range(3.0, 9.0)
		var pts := PackedVector2Array()
		for j in 10:
			pts.append(main.iso(p + Vector2.from_angle(j * TAU / 10.0) * rad * _rng.randf_range(0.7, 1.1)))
		_floor.append([pts, Color(0.35, 0.08, 0.06, 0.5) if _rng.randf() < 0.35 else Color(0.1, 0.09, 0.07, 0.35)])


func _draw() -> void:
	var v := bounds.grow(600.0)  # the void around the building
	draw_colored_polygon(PackedVector2Array([main.iso(v.position), main.iso(Vector2(v.end.x, v.position.y)), main.iso(v.end), main.iso(Vector2(v.position.x, v.end.y))]), Color(0.02, 0.02, 0.03))
	for f in _floor:
		draw_colored_polygon(f[0], f[1])


func free_all() -> void:
	for b in blocks:
		b.queue_free()
	main.thin_props = main.thin_props.filter(func(t): return not t.get("room", false))
	queue_free()
