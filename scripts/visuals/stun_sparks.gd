extends CPUParticles2D

## Configure subtle outward yellow square sparks around a hull radius in world pixels.
## The caller controls emission; particles already released fade in world space after recovery.
func configure(hull_radius: float) -> void:
	emitting = false
	z_index = 2
	amount = 16
	lifetime = 0.28
	local_coords = false
	emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	emission_sphere_radius = clampf(hull_radius, 12.0, 55.0)
	direction = Vector2.UP
	spread = 180.0
	gravity = Vector2.ZERO
	initial_velocity_min = 35.0
	initial_velocity_max = 90.0
	scale_amount_min = 2.0
	scale_amount_max = 3.5
	# The bright yellow is the original railgun warning colour; fade toward gold.
	var ramp: Gradient = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 1.0, 0.0, 0.95),
		Color(1.0, 0.82, 0.08, 0.65),
		Color(1.0, 0.68, 0.0, 0.0)
	])
	color_ramp = ramp
