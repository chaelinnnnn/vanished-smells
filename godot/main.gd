extends Node3D
## Dreamt Air Records: The Index of Vanished Smells (Godot / Meta Quest version)
## Left stick up/down: choose a smell. Left stick left/right: jump category.
## Right stick left/right: push the film. Sound plays only while the film moves.
## A/B or X/Y: next / previous smell. Desktop: arrow keys.

const Smells = preload("res://smells.gd")
const CATS := ["Food", "Flowers & Plants", "Places", "Animal"]
const CAT_LABEL := ["Food", "Plants", "Places", "Animal"]

const ARC := PI * 170.0 / 180.0   # wall: 170 degrees wide
const RAD := 1.5                  # 1.5 m away
const WALL_H := 3.8               # 3.8 m tall
const SEGS := 96
const MIX_LEN := 24.6             # seconds per smell composition

var smells: Array = Smells.LIST
var cur := 0
var pos := 0.0
var prev_pos := 0.0
var vel := 0.0
var last_slot := -1
var still := 0.0
var started := false
var vol := 0.0

var wall_mat: ShaderMaterial
var tex_cache := {}
var player: AudioStreamPlayer
var left: XRController3D
var right: XRController3D
var xr_on := false

var flip_t := 0.0
var flip_held := false
var seg_held := false
var btn_prev := {}

# UI
var list_rows: Array = []
var list_cats: Array = []
var orn_meta: Label3D
var orn_name: Label3D
var orn_hint: Label3D
var orn_bar: MeshInstance3D
var ui_nodes: Array = []
var ui_a := 1.0


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.2, 0.21)
	env.environment = e
	add_child(env)

	var origin := XROrigin3D.new()
	add_child(origin)
	var cam := XRCamera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	origin.add_child(cam)
	left = XRController3D.new()
	left.tracker = &"left_hand"
	origin.add_child(left)
	right = XRController3D.new()
	right.tracker = &"right_hand"
	origin.add_child(right)

	# flat preview pose (used until the headset takes over, and on desktop)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 1.6, 0), Vector3(0, 1.45, -1.5))
	cam.fov = 72
	var xri := XRServer.find_interface("OpenXR")
	if xri and xri.is_initialized():
		get_viewport().use_xr = true
		xr_on = true
		# face the wall: recentre on the headset as soon as the session starts
		if xri.has_signal("session_begun"):
			xri.session_begun.connect(_recentre)
		get_tree().create_timer(1.0).timeout.connect(_recentre)
		get_tree().create_timer(3.0).timeout.connect(_recentre)
		print("Dreamt Air: XR on")
	else:
		print("Dreamt Air: XR not available, flat preview")

	_build_wall()
	_build_list()
	_build_ornament()

	player = AudioStreamPlayer.new()
	add_child(player)
	player.finished.connect(_on_finished)

	choose(0, true)


func _recentre() -> void:
	XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)


# ---------- the wall: the print fills the view, the film sits on top
func _build_wall() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SEGS:
		var u0 := float(i) / SEGS
		var u1 := float(i + 1) / SEGS
		var a0 := -ARC / 2.0 + ARC * u0
		var a1 := -ARC / 2.0 + ARC * u1
		# left edge of the view is u = 0; wall centred straight ahead (-Z)
		var p0 := Vector3(sin(a0) * RAD, 0, -cos(a0) * RAD)
		var p1 := Vector3(sin(a1) * RAD, 0, -cos(a1) * RAD)
		var up := Vector3(0, WALL_H, 0)
		var quad := [[p0, Vector2(u0, 1)], [p1, Vector2(u1, 1)], [p1 + up, Vector2(u1, 0)],
				[p0, Vector2(u0, 1)], [p1 + up, Vector2(u1, 0)], [p0 + up, Vector2(u0, 0)]]
		for q in quad:
			st.set_uv(q[1])
			st.add_vertex(q[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	wall_mat = ShaderMaterial.new()
	wall_mat.shader = load("res://wall.gdshader")
	mi.material_override = wall_mat
	add_child(mi)


func wall_tex(i: int) -> Texture2D:
	var n: int = smells[i][0]
	if not tex_cache.has(n):
		tex_cache[n] = load("res://walls/%02d.png" % n)
	return tex_cache[n]


# ---------- small helpers for flat UI in 3D
func _panel(parent: Node3D, size: Vector2, at: Vector3, col: Color, prio := 0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = col
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.render_priority = prio
	mat.no_depth_test = true
	m.material_override = mat
	m.position = at
	parent.add_child(m)
	return m


func _label(parent: Node3D, text: String, size: int, at: Vector3, col := Color.WHITE, left_align := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0005
	l.modulate = col
	l.outline_size = 0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if left_align else HORIZONTAL_ALIGNMENT_CENTER
	l.position = at
	l.double_sided = true
	l.render_priority = 10
	l.no_depth_test = true
	parent.add_child(l)
	return l


# ---------- list window on the left
func _build_list() -> void:
	var win := Node3D.new()
	add_child(win)
	win.position = Vector3(-0.66, 1.45, -0.72)
	win.look_at(Vector3(0, 1.4, 0), Vector3.UP, true)
	ui_nodes.append(_panel(win, Vector2(0.5, 0.7), Vector3.ZERO, Color(0.33, 0.33, 0.36, 0.72)))
	ui_nodes.append(_label(win, "Records", 64, Vector3(-0.22, 0.30, 0.002)))
	ui_nodes.append(_label(win, "40 vanished smells · 2326", 32, Vector3(-0.22, 0.265, 0.002), Color(1, 1, 1, 0.6)))
	for k in 4:
		var l := _label(win, CAT_LABEL[k], 30, Vector3(-0.18 + k * 0.12, 0.215, 0.002), Color.WHITE, false)
		list_cats.append(l)
		ui_nodes.append(l)
	for r in 7:
		var y := 0.14 - r * 0.07
		var meta := _label(win, "", 26, Vector3(-0.2, y + 0.015, 0.002), Color(1, 1, 1, 0.55))
		var nm := _label(win, "", 44, Vector3(-0.2, y - 0.012, 0.002))
		list_rows.append([meta, nm])
		ui_nodes.append(meta)
		ui_nodes.append(nm)
	# highlight behind the current row (row 3 is the middle)
	ui_nodes.append(_panel(win, Vector2(0.46, 0.062), Vector3(0, 0.14 - 3 * 0.07, 0.001), Color(1, 1, 1, 0.18), 1))


func _draw_list() -> void:
	var cc: String = smells[cur][3]
	for k in 4:
		list_cats[k].modulate = Color.WHITE if CATS[k] == cc else Color(1, 1, 1, 0.45)
		list_cats[k].font_size = 34 if CATS[k] == cc else 30
	for r in 7:
		var i := cur + r - 3
		var row: Array = list_rows[r]
		if i < 0 or i >= smells.size():
			row[0].text = ""
			row[1].text = ""
			continue
		var s: Array = smells[i]
		row[0].text = "%02d  %s" % [s[0], s[2]]
		row[1].text = str(s[1])
		var a: float = 1.0 - max(0.0, abs(r - 3) - 1.0) * 0.3
		row[0].modulate = Color(1, 1, 1, 0.55 * a)
		row[1].modulate = Color(1, 1, 1, a)


# ---------- ornament under the view: now playing
func _build_ornament() -> void:
	var o := Node3D.new()
	add_child(o)
	o.position = Vector3(0.12, 0.9, -0.95)
	o.look_at(Vector3(0, 1.6, 0), Vector3.UP, true)
	ui_nodes.append(_panel(o, Vector2(1.04, 0.16), Vector3.ZERO, Color(0.33, 0.33, 0.36, 0.75)))
	orn_meta = _label(o, "", 30, Vector3(-0.46, 0.035, 0.002), Color(1, 1, 1, 0.6))
	orn_name = _label(o, "", 56, Vector3(-0.46, -0.015, 0.002))
	orn_hint = _label(o, "", 32, Vector3(0.1, 0.03, 0.002), Color(1, 1, 1, 0.75))
	ui_nodes.append(_panel(o, Vector2(0.36, 0.008), Vector3(0.28, -0.025, 0.001), Color(1, 1, 1, 0.18), 1))
	orn_bar = _panel(o, Vector2(0.36, 0.008), Vector3(0.28, -0.025, 0.0015), Color(1, 1, 1, 0.95), 2)
	ui_nodes += [orn_meta, orn_name, orn_hint, orn_bar]


func _draw_orn(progress: float, moving: bool) -> void:
	var s: Array = smells[cur]
	orn_meta.text = "%02d  ·  %s" % [s[0], s[2]]
	orn_name.text = str(s[1])
	orn_hint.text = "Playing while you push" if moving else "<   Push the film   >"
	var p: float = clamp(progress, 0.02, 1.0)
	orn_bar.scale.x = p
	orn_bar.position.x = 0.28 - 0.18 * (1.0 - p)


# ---------- choosing a smell
func choose(i: int, force := false) -> void:
	i = clampi(i, 0, smells.size() - 1)
	if i == cur and not force:
		return
	cur = i
	wall_mat.set_shader_parameter("print_tex", wall_tex(cur))
	player.stop()
	player.stream = load("res://sounds/%02d.ogg" % smells[cur][0])
	started = false
	_draw_list()
	_draw_orn(0.0, false)
	# warm up the neighbours so flipping stays smooth
	for d in [-1, 1]:
		var j: int = cur + d
		if j >= 0 and j < smells.size():
			wall_tex(j)


func first_of(cat: String) -> int:
	for i in smells.size():
		if smells[i][3] == cat:
			return i
	return cur


func _on_finished() -> void:
	started = false


func pulse(c: XRController3D, amp: float, secs: float) -> void:
	if xr_on and c:
		c.trigger_haptic_pulse("haptic", 0.0, amp, secs, 0.0)


# ---------- input
func _read_xr(dt: float) -> void:
	var l: Vector2 = left.get_vector2("primary")
	var r: Vector2 = right.get_vector2("primary")
	# left stick: browse
	if abs(l.y) > 0.55:
		flip_t -= dt
		if flip_t <= 0.0:
			choose(cur + (1 if l.y < 0 else -1))
			pulse(left, 0.45, 0.018)
			flip_t = 0.14 if flip_held else 0.38
			flip_held = true
	else:
		flip_t = 0.0
		flip_held = false
	if abs(l.x) > 0.7:
		if not seg_held:
			var k := CATS.find(smells[cur][3])
			var n := clampi(k + (1 if l.x > 0 else -1), 0, 3)
			choose(first_of(CATS[n]))
			pulse(left, 0.6, 0.03)
			seg_held = true
	else:
		seg_held = false
	# right stick: push the film
	if abs(r.x) > 0.12:
		pos += r.x * 14.0 * dt
	# face buttons: next / previous
	for pair in [[right, "ax_button", 1], [right, "by_button", -1], [left, "ax_button", 1], [left, "by_button", -1]]:
		var c: XRController3D = pair[0]
		var key: String = str(c.tracker) + str(pair[1])
		var p: bool = c.is_button_pressed(pair[1])
		if p and not btn_prev.get(key, false):
			choose(cur + int(pair[2]))
		btn_prev[key] = p


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		if ev.keycode == KEY_UP:
			choose(cur - 1)
		elif ev.keycode == KEY_DOWN:
			choose(cur + 1)


# ---------- loop
func _process(delta: float) -> void:
	var dt: float = min(delta, 0.05)
	if xr_on:
		_read_xr(dt)
	if Input.is_key_pressed(KEY_RIGHT):
		pos += 10.0 * dt
	if Input.is_key_pressed(KEY_LEFT):
		pos -= 10.0 * dt

	vel = vel * 0.8 + ((pos - prev_pos) / max(dt, 0.001)) * 0.2
	prev_pos = pos
	wall_mat.set_shader_parameter("pos", pos)

	var slot := posmod(int(floor(-pos)), 4)
	if slot != last_slot:
		if last_slot >= 0:
			pulse(right, 0.25, 0.012)
		last_slot = slot

	var moving: bool = abs(vel) > 0.6
	if moving:
		still = 0.0
		if not started:
			started = true
			player.stream_paused = false
			player.play(0.0)
		elif player.stream_paused:
			player.stream_paused = false
	else:
		still += dt
		if still > 0.25 and player.playing and not player.stream_paused:
			player.stream_paused = true
	var target: float = min(1.0, abs(vel) / 8.0)
	vol += (target - vol) * (1.0 - exp(-dt / 0.08))
	player.volume_db = linear_to_db(max(vol * 0.95, 0.0001))

	var prog := 0.0
	if started:
		prog = clamp(player.get_playback_position() / MIX_LEN, 0.0, 1.0)
	_draw_orn(prog, moving)

	# the windows fade back while the film moves
	ui_a += ((0.25 if moving else 1.0) - ui_a) * (1.0 - exp(-dt * (3.0 if moving else 6.0)))
	for n in ui_nodes:
		if n is Label3D:
			n.transparency = 1.0 - ui_a
		elif n is MeshInstance3D:
			n.transparency = 1.0 - ui_a
