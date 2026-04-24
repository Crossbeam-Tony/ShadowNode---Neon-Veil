extends CPUParticles2D

func _ready() -> void:
	z_as_relative = false
	z_index = 110
	one_shot = true
	emitting = false
	amount = 28
	lifetime = 0.32
	explosiveness = 0.92
	randomness = 0.45
	lifetime_randomness = 0.35
	direction = Vector2(0, -1)
	spread = 170.0
	gravity = Vector2(0, 120)
	initial_velocity_min = 95.0
	initial_velocity_max = 240.0
	angular_velocity_min = -6.0
	angular_velocity_max = 6.0
	scale_amount_min = 0.9
	scale_amount_max = 2.4
	color = Color(1.0, 0.94, 0.5, 0.96)
	color_ramp = _make_spark_gradient()
	emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	emission_sphere_radius = 3.0
	finished.connect(queue_free)
	## Parents often [code]add_child[/code] then assign [member Node2D.global_position]. [method _ready] runs in between,
	## so emitting here would burst at world origin (looks like a random map corner). Defer one frame.
	call_deferred("_begin_emit")


func _begin_emit() -> void:
	if not is_inside_tree():
		return
	emitting = true

func _make_spark_gradient() -> Gradient:
	var g := Gradient.new()
	g.colors = PackedColorArray([
		Color(1.0, 1.0, 0.92, 1.0),
		Color(1.0, 0.88, 0.28, 0.9),
		Color(1.0, 0.5, 0.08, 0.4),
		Color(0.75, 0.15, 0.02, 0.0)
	])
	g.offsets = PackedFloat32Array([0.0, 0.22, 0.55, 1.0])
	return g
