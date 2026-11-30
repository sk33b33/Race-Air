class_name Explosion
extends Node3D
## Demolition fireball: a burst of flame particles, a smoke puff, a fast
## expanding shock shell and a bright flash light. Frees itself when done.
## Visual only (spawned by the race manager at the wrecked car).

const LIFE := 2.2


func _ready() -> void:
	var fire := _particles(Graphics.particles(120), 0.9, 8.0, 3.0,
			[Color(1.0, 0.85, 0.45, 0.9), Color(1.0, 0.45, 0.08, 0.8), Color(0.75, 0.1, 0.03, 0.5), Color(0.1, 0.05, 0.05, 0.0)], 1.5, 3.2, false)
	add_child(fire)
	var smoke := _particles(Graphics.particles(40), 1.8, 6.0, -1.5,
			[Color(0.25, 0.2, 0.25, 0.0), Color(0.18, 0.15, 0.2, 0.55), Color(0.1, 0.1, 0.12, 0.0)], 1.6, 3.4, false)
	add_child(smoke)
	# Shock shell.
	var shell := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.45, 0.15, 0.35)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.material = m
	shell.mesh = sm
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 6.0
	light.omni_range = 22.0
	add_child(light)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(shell, "scale", Vector3.ONE * 7.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.tween_property(light, "light_energy", 0.0, 0.9).set_ease(Tween.EASE_IN)
	tw.chain().tween_interval(LIFE)
	tw.chain().tween_callback(queue_free)
	fire.emitting = true
	smoke.emitting = true


## Additive particles overlap to white, so fire and smoke use normal
## blending (fire is unshaded, so it still glows).
func _particles(amount: int, life: float, speed: float, gravity_y: float, colors: Array, size_a: float, size_b: float, additive := false) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.92
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-15, -10, -15), Vector3(30, 25, 30))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, gravity_y, 0)
	pm.damping_min = 4.0
	pm.damping_max = 8.0
	pm.scale_min = size_a
	pm.scale_max = size_b
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for k in colors.size():
		offs.append(float(k) / (colors.size() - 1))
		cols.append(colors[k])
	var g := Gradient.new()
	g.offsets = offs
	g.colors = cols
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	qm.vertex_color_use_as_albedo = true
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	var gr := GradientTexture2D.new()
	var gg := Gradient.new()
	gg.set_color(0, Color(1, 1, 1, 1))
	gg.set_color(1, Color(1, 1, 1, 0))
	gr.gradient = gg
	gr.fill = GradientTexture2D.FILL_RADIAL
	gr.fill_from = Vector2(0.5, 0.5)
	gr.fill_to = Vector2(1.0, 0.5)
	qm.albedo_texture = gr
	q.material = qm
	p.draw_pass_1 = q
	return p
