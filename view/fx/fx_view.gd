class_name FxView
extends Node3D
## Plays FxLogic events: crossbow/tower bolts, hit sparks, dust, completion puffs,
## destruction debris + smoke, building smoke columns and capture shimmer rings.
## Particles are CPUParticles3D (no GPU particles); every material is the fogged
## unshaded res://shaders/fx.gdshader, so nothing shows outside current vision.
## Reads the World only.

const FX_SHADER := preload("res://shaders/fx.gdshader")

const MAX_PROJECTILES := 64
const MAX_SPARKS := 48
const MAX_DUST := 96
const MAX_DEBRIS := 24
const MAX_PUFFS := 24
const MAX_SMOKE := 32

const BOLT_SPEED := 18.0  # m/s
const BOLT_ARC := 0.2  # peak height per metre of flight (clears unit health bars)
const BOLT_START_Y := 0.55
const BOLT_END_Y := 0.45
const DEBRIS_SMOKE_TIME := 3.0
const HOME_JUMP := 1.5  # m: a target whose position jumps further in one frame (Rail Link) is not followed
const DUST_SOFT_CAP := MAX_DUST * 3 / 4  # walking dust is skipped above this many live puffs

var player := 0
var entity_view: EntityView  # optional: building top heights and the shared ring mesh

var _projectiles: Array = []  # [{node, pos: Vector3, goal: Vector3, to_id, traveled, h0, spark, homing}]
var _bolt_pool: Array = []  # idle bolt MeshInstance3Ds
## kind -> [{node, age, life, active, smoke?}]: nodes are created up to the kind's cap,
## then reused in place (restarted); nothing is freed during play.
var _pools := {"spark": [], "dust": [], "debris": [], "puff": []}
var _smoke: Dictionary = {}  # building id -> {node, kind}
var _smoke_pool: Array = []  # idle smoke column CPUParticles3Ds
var _grads: Dictionary = {}
var _curves: Dictionary = {}
var _rings: Dictionary = {}  # enclave id -> MeshInstance3D
var _mats: Dictionary = {}
var _meshes: Dictionary = {}


func play(events: Array, world: World) -> void:
	var incoming := {}  # target ids a bolt is flying at: their hit sparks wait for the bolt
	for ev in events:
		if ev.type == "shot" and ev.ranged:
			incoming[ev.to_id] = true
	for ev in events:
		match ev.type:
			"shot":
				if ev.ranged:
					_spawn_bolt(ev, world)
			"hit":
				if incoming.has(ev.get("id", -1)):
					for p in _projectiles:
						if p.to_id == ev.id:
							p.spark = true
				else:
					_spark(_ground(ev.at, 0.5))
			"died":
				_dust(_ground(ev.at, 0.05), 8)
			"dust":
				if count("dust") < DUST_SOFT_CAP:
					_dust(_ground(ev.at, 0.05), 3)
			"completed":
				_puff(_ground(ev.at, 0.1), ev.footprint)
			"destroyed":
				_debris(_ground(ev.at, 0.3), ev.footprint)


## Per frame: bolts home on their target while it is seen (not across a teleport),
## bursts age out and go back to their pool.
func advance(delta: float, world: World) -> void:
	var i := 0
	while i < _projectiles.size():
		var p: Dictionary = _projectiles[i]
		if p.homing:
			_rehome(p, world)
		if _fly(p, delta):
			if p.spark:
				_spark(p.goal)
			p.node.visible = false
			_bolt_pool.append(p.node)
			_projectiles.remove_at(i)
			continue
		i += 1
	for kind in _pools:
		for b in _pools[kind]:
			if not b.active:
				continue
			b.age += delta
			if b.has("smoke") and b.age >= DEBRIS_SMOKE_TIME:
				b.smoke.emitting = false
			if b.age >= b.life:
				b.active = false


func _rehome(p: Dictionary, world: World) -> void:
	var t := world.get_entity(p.to_id) if world != null else null
	if t == null or not FxLogic.seen_by(world, player, t):
		return
	if Vector2(t.pos - t.prev_pos).length() > float(UnitAnimator.MAX_STEP_MILLI):
		p.homing = false
		return
	var g := _ground(Vector2(t.prev_pos).lerp(Vector2(t.pos), 0.5), BOLT_END_Y)
	var goal: Vector3 = p.goal
	if Vector2(g.x - goal.x, g.z - goal.z).length() > HOME_JUMP:
		p.homing = false
		return
	p.goal = g


func projectile_count() -> int:
	return _projectiles.size()


func projectile_goal(i: int) -> Vector3:
	return _projectiles[i].goal


## Live effects of a kind: spark, dust, debris, puff, smoke, ring.
func count(kind: String) -> int:
	if kind == "smoke":
		return _smoke.size()
	if kind == "ring":
		return _rings.size()
	var n := 0
	for b in _pools.get(kind, []):
		if b.active:
			n += 1
	return n


## Smoke columns: damaged buildings dark from the roof, working ones light from a
## chimney corner. Damaged wins. At most MAX_SMOKE.
func set_smoke(damaged: Array, working: Array, world: World) -> void:
	var want := {}
	for id in working:
		want[id] = "light"
	for id in damaged:
		want[id] = "dark"
	for id in _smoke.keys():
		if want.get(id, "") != _smoke[id].kind:
			_smoke[id].node.emitting = false
			_smoke_pool.append(_smoke[id].node)
			_smoke.erase(id)
	for id in want:
		if _smoke.has(id) or _smoke.size() >= MAX_SMOKE:
			continue
		var e := world.get_entity(id)
		if e == null:
			continue
		var fp := float(maxi(e.footprint, 1))
		var top := _top(e)
		var at := _ground(Vector2(e.pos), top)
		if want[id] == "light":
			at += Vector3(fp * 0.25, 0.0, -fp * 0.25)
		var node: CPUParticles3D = _smoke_pool.pop_back() if not _smoke_pool.is_empty() else null
		if node == null:
			node = _particles(12, 2.2, 0.17, "soft")
			add_child(node)
		_config_smoke(node, want[id] == "dark", fp)
		node.position = at
		_start(node)
		_smoke[id] = {"node": node, "kind": want[id]}


## Pulsing team-coloured rings under enclaves being captured (seen by the player).
func set_capture(world: World) -> void:
	var want := {}
	for id in world.sorted_ids():
		var e: Entity = world.entities[id]
		if e.kind == "building" and e.capture_player >= 0 and FxLogic.seen_by(world, player, e):
			want[id] = e
	for id in _rings.keys():
		var r: MeshInstance3D = _rings[id]
		if not want.has(id) or r.get_meta("capturer") != want[id].capture_player:
			r.queue_free()
			_rings.erase(id)
	for id in want:
		if _rings.has(id):
			continue
		var e: Entity = want[id]
		var ring := MeshInstance3D.new()
		ring.mesh = entity_view.ring_mesh() if entity_view != null else _ring_mesh()
		ring.material_override = _ring_material(e.capture_player)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r := float(maxi(e.footprint, 1)) * 1.15
		ring.scale = Vector3(r, 1.0 if entity_view != null else 0.15, r)
		ring.set_meta("capturer", e.capture_player)
		add_child(ring)
		ring.position = _ground(Vector2(e.pos), 0.08)
		_rings[id] = ring


# --- projectiles ---------------------------------------------------------------

func _spawn_bolt(ev: Dictionary, world: World) -> void:
	if _projectiles.size() >= MAX_PROJECTILES:
		_bolt_pool.append(_projectiles[0].node)
		_projectiles.remove_at(0)
	var h0 := BOLT_START_Y
	var src := world.get_entity(ev.get("from_id", -1)) if world != null else null
	if src != null and src.kind == "building":
		h0 = _top(src) * 0.9
	var start := _ground(ev.from, h0)
	var node: MeshInstance3D = _bolt_pool.pop_back() if not _bolt_pool.is_empty() else null
	if node == null:
		node = MeshInstance3D.new()
		node.mesh = _bolt_mesh()
		node.material_override = _material("bolt", Color(1.0, 0.9, 0.65), 1.6)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	node.visible = true
	node.position = start
	var p := {"node": node, "pos": start, "goal": _ground(ev.to, BOLT_END_Y), "to_id": ev.to_id,
			"traveled": 0.0, "h0": h0, "spark": false, "homing": true}
	_projectiles.append(p)
	_fly(p, 0.0)


## Moves a bolt along its arc; true once it reached the goal.
func _fly(p: Dictionary, delta: float) -> bool:
	var pos: Vector3 = p.pos
	var goal: Vector3 = p.goal
	var flat := Vector2(goal.x - pos.x, goal.z - pos.z)
	var remaining := flat.length()
	var step := BOLT_SPEED * delta
	var arrived := step >= remaining
	var move := flat if arrived else flat / maxf(remaining, 0.0001) * step
	pos.x += move.x
	pos.z += move.y
	p.traveled += move.length()
	remaining = maxf(remaining - move.length(), 0.0)
	var total: float = p.traveled + remaining
	var k: float = p.traveled / total if total > 0.0001 else 1.0
	var y: float = lerpf(p.h0, goal.y, k) + BOLT_ARC * total * 4.0 * k * (1.0 - k)
	var old: Vector3 = p.node.position
	var now := Vector3(pos.x, y, pos.z)
	p.pos = pos
	var dir := now - old
	if dir.length_squared() < 1e-8:
		dir = Vector3(flat.x, 0.0, flat.y)
	if dir.length_squared() > 1e-8:
		p.node.basis = Basis.looking_at(dir.normalized(), Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT)
	p.node.position = now
	return arrived and delta > 0.0


# --- bursts (pooled) -------------------------------------------------------------

## A pool entry of `kind` to (re)use: an idle one, a new one while under `cap`, else
## the oldest live one. The caller configures it, then _fire() places and restarts it.
func _acquire(kind: String, cap: int) -> Dictionary:
	var list: Array = _pools[kind]
	var oldest: Dictionary = {}
	for b in list:
		if not b.active:
			return b
		if oldest.is_empty() or b.age > oldest.age:
			oldest = b
	if list.size() < cap:
		var b := _make(kind)
		add_child(b.node)
		list.append(b)
		return b
	return oldest


func _fire(b: Dictionary, at: Vector3, life: float) -> void:
	b.node.position = at
	b.age = 0.0
	b.life = life
	b.active = true
	_start(b.node)


## Builds a pool node with the kind's fixed settings (one_shot set before it ever emits).
func _make(kind: String) -> Dictionary:
	var b := {"age": 0.0, "life": 0.0, "active": false}
	match kind:
		"spark":
			var p := _particles(10, 0.45, 0.08, "glow")
			p.one_shot = true
			p.explosiveness = 1.0
			p.direction = Vector3.UP
			p.spread = 75.0
			p.initial_velocity_min = 1.2
			p.initial_velocity_max = 2.4
			p.gravity = Vector3(0, -9.0, 0)
			p.color_ramp = _grad("spark")
			b.node = p
		"dust":
			var p := _particles(3, 0.8, 0.13, "soft")
			p.one_shot = true
			p.explosiveness = 0.9
			p.direction = Vector3.UP
			p.spread = 70.0
			p.initial_velocity_min = 0.25
			p.initial_velocity_max = 0.6
			p.gravity = Vector3(0, 0.25, 0)
			p.scale_amount_curve = _curve(0.6, 1.5)
			p.color_ramp = _grad("dust")
			b.node = p
		"puff":
			var p := _particles(18, 1.0, 0.18, "soft")
			p.one_shot = true
			p.explosiveness = 0.95
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_height = 0.05
			p.direction = Vector3.UP
			p.spread = 35.0
			p.initial_velocity_min = 0.4
			p.initial_velocity_max = 0.9
			p.gravity = Vector3(0, 0.3, 0)
			p.scale_amount_curve = _curve(0.7, 1.6)
			p.color_ramp = _grad("puff")
			b.node = p
		"debris":
			var root := Node3D.new()
			var cubes := _particles(16, 1.3, 0.16, "soft")
			cubes.one_shot = true
			cubes.explosiveness = 1.0
			cubes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			cubes.direction = Vector3.UP
			cubes.spread = 55.0
			cubes.initial_velocity_min = 2.5
			cubes.initial_velocity_max = 4.5
			cubes.gravity = Vector3(0, -12.0, 0)
			cubes.angular_velocity_min = -360.0
			cubes.angular_velocity_max = 360.0
			cubes.scale_amount_min = 0.6
			cubes.scale_amount_max = 1.3
			cubes.color_initial_ramp = _grad("debris_tint")
			cubes.color_ramp = _grad("debris_fade")
			root.add_child(cubes)
			var smoke := _particles(12, 2.2, 0.17, "soft")
			root.add_child(smoke)
			b.node = root
			b.cubes = cubes
			b.smoke = smoke
	return b


func _spark(at: Vector3) -> void:
	_fire(_acquire("spark", MAX_SPARKS), at, 0.5)


func _dust(at: Vector3, amount: int) -> void:
	var b := _acquire("dust", MAX_DUST)
	_set_amount(b.node, amount)
	_fire(b, at, 1.0)


func _puff(at: Vector3, footprint: int) -> void:
	var fp := float(maxi(footprint, 1))
	var b := _acquire("puff", MAX_PUFFS)
	var p: CPUParticles3D = b.node
	_set_amount(p, int(10 + 8 * fp))
	p.emission_ring_radius = fp * 0.6
	p.emission_ring_inner_radius = fp * 0.5
	_fire(b, at, 1.2)


## Voxel cube debris flung out of the ruin, plus smoke that lingers DEBRIS_SMOKE_TIME.
func _debris(at: Vector3, footprint: int) -> void:
	var fp := float(maxi(footprint, 1))
	var b := _acquire("debris", MAX_DEBRIS)
	var cubes: CPUParticles3D = b.cubes
	_set_amount(cubes, int(10 + 6 * fp))
	cubes.emission_box_extents = Vector3(fp * 0.35, 0.3, fp * 0.35)
	var smoke: CPUParticles3D = b.smoke
	_config_smoke(smoke, true, fp)
	_set_amount(smoke, int(12 + 4 * fp))
	smoke.emission_box_extents = Vector3(fp * 0.4, 0.2, fp * 0.4)
	_fire(b, at, DEBRIS_SMOKE_TIME + smoke.lifetime)


## Smoke column settings (dark: damage / ruins, light: working chimney) on a pooled node.
func _config_smoke(p: CPUParticles3D, dark: bool, fp: float) -> void:
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.12, 0.05, 0.12) * (1.6 if dark else 1.0) * clampf(fp * 0.5, 0.5, 1.5)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.55
	p.gravity = Vector3(0.12, 0.1, 0.04)
	p.angular_velocity_min = -40.0
	p.angular_velocity_max = 40.0
	p.scale_amount_curve = _curve(0.6, 1.9)
	p.color_ramp = _grad("smoke_dark" if dark else "smoke_light")


static func _set_amount(p: CPUParticles3D, n: int) -> void:
	n = maxi(n, 1)
	if p.amount != n:  # resizing reallocates the particle buffers: only when it differs
		p.amount = n


## Starts every CPUParticles3D in `node` (itself or its children). Done after one_shot
## and placement are set: toggling one_shot on an already emitting system loses the burst.
static func _start(node: Node) -> void:
	var list: Array = [node]
	list.append_array(node.get_children())
	for n in list:
		if n is CPUParticles3D and n.is_inside_tree():  # starting reads the global transform
			n.emitting = true
			n.restart()


func _particles(amount: int, life: float, size: float, mat: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.mesh = _cube_mesh(size)
	p.material_override = _material(mat, Color(1, 1, 1, 1), 1.25 if mat == "glow" else 1.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.local_coords = false
	p.emitting = false  # started by _start once fully configured and placed
	return p


# --- resources -----------------------------------------------------------------

func _material(key: String, tint: Color, energy: float, pulse: float = 0.0) -> ShaderMaterial:
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = FX_SHADER
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("pulse", pulse)
	_mats[key] = m
	return m


func _ring_material(capturer: int) -> ShaderMaterial:
	var col: Color = EntityView.TEAM_COLORS[capturer] if capturer < EntityView.TEAM_COLORS.size() else EntityView.NEUTRAL_COLOR
	return _material("ring_%d" % capturer, col.lightened(0.25), 1.3, 5.0)


func _cube_mesh(size: float) -> Mesh:
	var key := "cube_%.3f" % size
	if not _meshes.has(key):
		var b := BoxMesh.new()
		b.size = Vector3(size, size, size)
		_meshes[key] = b
	return _meshes[key]


func _bolt_mesh() -> Mesh:
	if not _meshes.has("bolt"):
		var b := BoxMesh.new()
		b.size = Vector3(0.07, 0.07, 0.5)
		_meshes["bolt"] = b
	return _meshes["bolt"]


func _ring_mesh() -> Mesh:
	if not _meshes.has("ring"):
		var t := TorusMesh.new()
		t.inner_radius = 0.5
		t.outer_radius = 0.6
		_meshes["ring"] = t
	return _meshes["ring"]


## Colour ramps, built once per effect kind.
func _grad(key: String) -> Gradient:
	if _grads.has(key):
		return _grads[key]
	var colors: Array = {
		"spark": [Color(1.0, 0.85, 0.3, 1.0), Color(1.0, 0.5, 0.1, 0.9), Color(0.85, 0.25, 0.05, 0.0)],
		"dust": [Color(0.74, 0.64, 0.47, 0.55), Color(0.70, 0.62, 0.48, 0.0)],
		"puff": [Color(0.97, 0.95, 0.88, 0.75), Color(0.95, 0.92, 0.85, 0.0)],
		"debris_tint": [Color(0.42, 0.38, 0.33), Color(0.55, 0.45, 0.32), Color(0.30, 0.29, 0.28)],
		"debris_fade": [Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)],
		"smoke_dark": [Color(0.08, 0.075, 0.07, 0.0), Color(0.1, 0.095, 0.09, 0.7), Color(0.22, 0.21, 0.2, 0.0)],
		"smoke_light": [Color(0.85, 0.85, 0.83, 0.0), Color(0.82, 0.82, 0.8, 0.32), Color(0.88, 0.88, 0.86, 0.0)],
	}[key]
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colors.size():
		offs.append(float(i) / float(maxi(colors.size() - 1, 1)))
		cols.append(colors[i])
	g.offsets = offs
	g.colors = cols
	_grads[key] = g
	return g


## Linear scale curves, built once per (from, to).
func _curve(from: float, to: float) -> Curve:
	var key := "%.2f_%.2f" % [from, to]
	if _curves.has(key):
		return _curves[key]
	var c := Curve.new()
	c.max_value = maxf(from, to)
	c.add_point(Vector2(0.0, from))
	c.add_point(Vector2(1.0, to))
	_curves[key] = c
	return c


func _top(e: Entity) -> float:
	if entity_view != null:
		return entity_view.top_height(e)
	return VoxelModels.height(e.type) if VoxelModels.has_model(e.type) else 1.0


static func _ground(milli: Vector2, y: float) -> Vector3:
	var w := EntityView.to_world(milli)
	w.y = y
	return w
