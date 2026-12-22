extends Node2D

# 手感量測（乾淨物理場景）：同一高度落在彈性 0.55 的地板，量第一次反彈的最高點
#   godot --headless --path . res://tests/feel_test.tscn

const FLOOR_Y := 820.0
const DROP_Y := 300.0
const N := 4
const FLOOR_TOP := 810.0

var balls: Array = []
var names := ["old_m0.80_default", "m0.72_b0.65", "m0.72_b0.85", "m0.60_b0.80"]
var landed: Array = []
var apex: Array = []
var t := 0.0


func _ready() -> void:
	for i in N:
		landed.append(false)
		apex.append(0.0)
	_make_floor()
	var xs := [110.0, 290.0, 450.0, 620.0]
	var mass_set := [0.80, 0.72, 0.72, 0.60]
	var bounce_set := [-1.0, 0.65, 0.85, 0.80]
	for i in N:
		var b := RigidBody2D.new()
		b.position = Vector2(xs[i], DROP_Y)
		b.collision_layer = 1
		b.collision_mask = 2
		b.gravity_scale = 1.10
		b.linear_damp = 0.02
		b.angular_damp = 0.06
		b.continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
		b.contact_monitor = true
		b.max_contacts_reported = 6
		b.mass = float(mass_set[i])
		if float(bounce_set[i]) > 0.0:
			var pm := PhysicsMaterial.new()
			pm.bounce = float(bounce_set[i])
			pm.friction = 0.08
			b.physics_material_override = pm
		var cs := CollisionShape2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 25.0
		cs.shape = shape
		b.add_child(cs)
		add_child(b)
		balls.append(b)


func _make_floor() -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	body.position = Vector2(360, FLOOR_Y)
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.55
	mat.friction = 0.06
	body.physics_material_override = mat
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(700, 20)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _process(delta: float) -> void:
	t += delta
	if balls.size() < N:
		return
	for i in N:
		var b: RigidBody2D = balls[i]
		if not is_instance_valid(b):
			continue
		var y: float = b.position.y
		if not landed[i] and y > FLOOR_TOP - 40.0:
			landed[i] = true
		if landed[i] and b.linear_velocity.y < 0.0:
			apex[i] = maxf(float(apex[i]), FLOOR_TOP - y)
	if t > 3.0:
		for i in N:
			var ratio: float = float(apex[i]) / (FLOOR_TOP - DROP_Y)
			print("%s  apex=%.1f  rebound_ratio=%.3f" % [names[i], apex[i], ratio])
		get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
