extends Node

const MODEL := preload("res://assets/models/items/forecast_phone.glb")
const GRIP := preload("res://assets/models/player/fp_tool_grip.glb")
const ITEM := "forecast_phone"
const READ_TIME := 2.45
const BREAK_FRAME := 3.13
const HOLD_TIME := 2.1
const RELEASE_FRAME := 4.16
const BREAK_SPEED := 0.72
var game
var dock: Node3D
var model: Node3D
var grip: Node3D
var brace_grip: Node3D
var lid: Node3D
var monitor: Label3D
var rings: MeshInstance3D
var animation: AnimationPlayer
var signal_material: StandardMaterial3D
var elapsed := -1.0


func setup(owner_game: Node) -> void:
	game = owner_game


func use(slot: int) -> bool:
	if elapsed >= 0.0 or game.terminal.elapsed >= 0.0 or game.terminal.slot >= 0:
		return false
	if not is_instance_valid(dock):
		_build_viewmodel()
	game.player_ctrl.inventory[slot] = ""
	elapsed = 0.0
	monitor.hide()
	rings.show()
	brace_grip.hide()
	_set_signal_color(Color("#dbe6dd"))
	dock.position = Vector3(0.20, -0.75, -0.61)
	dock.show()
	animation.play(&"phone/use")
	animation.pause()
	animation.seek(0.0, true)
	game.audio.play_flashlight_click()
	return true


func reset() -> void:
	elapsed = -1.0
	if is_instance_valid(dock):
		dock.hide()


func tick(delta: float) -> void:
	if elapsed < 0.0:
		return
	if game.state != 0:
		if game.state != 1:
			reset()
		return
	var before := elapsed
	elapsed += delta
	var sample := elapsed
	if elapsed >= READ_TIME:
		sample = READ_TIME + maxf(elapsed - READ_TIME - HOLD_TIME, 0.0)
	sample = BREAK_FRAME + (sample - BREAK_FRAME) * BREAK_SPEED if sample > BREAK_FRAME else sample
	if elapsed >= READ_TIME and before < READ_TIME:
		var room: int = game.entity_dir.forecast_door_room()
		monitor.text = "A-%03d" % room if room >= 0 else RoomsI18n.t("phone_no_signal")
		monitor.show()
		_set_signal_color(Color("#933e48"))
		game.audio.play_architect_blip()
	if before < BREAK_FRAME + HOLD_TIME and elapsed >= BREAK_FRAME + HOLD_TIME:
		monitor.hide()
		rings.hide()
		game.audio.play_flashlight_click()
	if sample >= animation.get_animation(&"phone/use").length:
		game.audio.play_door_impact(game.player_body.global_position)
		reset()
		return
	animation.seek(sample, true)
	var raise_weight := smoothstep(0.0, 0.46, elapsed)
	var brace := smoothstep(2.83, BREAK_FRAME, sample)
	var drop_weight := smoothstep(RELEASE_FRAME, 4.73, sample)
	dock.position = Vector3(0.20, -0.75, -0.61).lerp(Vector3(0.18, -0.27, -0.66), raise_weight)
	dock.position += Vector3(-0.15, 0.035, -0.15) * brace
	dock.position.y -= drop_weight * 0.50
	grip.position = Vector3(0.08 - brace * 0.09, -0.14 - drop_weight * 0.18, 0.03)
	brace_grip.visible = brace > 0.01 and drop_weight < 0.82
	if brace_grip.visible:
		var lid_edge := dock.to_local(lid.to_global(Vector3(0.67, -0.16, -0.68)))
		brace_grip.position = Vector3(0.36, -0.60, 0.06).lerp(lid_edge + Vector3(0.10, -0.045, 0.03), brace)
		brace_grip.position.y -= 0.22 * drop_weight
	game.player_ctrl.vm_holder.hide()


func _set_signal_color(color: Color) -> void:
	signal_material.albedo_color = color
	signal_material.emission = color


func _build_viewmodel() -> void:
	dock = Node3D.new()
	game.cam.add_child(dock)
	dock.rotation = Vector3(0.62, -0.1, -0.10)
	model = MODEL.instantiate() as Node3D
	model.scale = Vector3.ONE * 0.15
	dock.add_child(model)
	grip = GRIP.instantiate() as Node3D
	dock.add_child(grip)
	grip.scale = Vector3.ONE * 0.78
	grip.rotation = Vector3(0.2, 0.0, -0.4)
	grip.position = Vector3(0.08, -0.14, 0.03)
	brace_grip = GRIP.instantiate() as Node3D
	dock.add_child(brace_grip)
	brace_grip.basis = Basis.from_euler(Vector3(0.26, 0.12, 0.66)).scaled_local(Vector3(-0.73, 0.73, 0.73))
	lid = model.find_child("Lid hinge", true, false) as Node3D
	animation = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var merged := Animation.new()
	var tracks := {}
	for name_key in animation.get_animation_list():
		if name_key == &"RESET":
			continue
		var part := animation.get_animation(name_key)
		merged.length = maxf(merged.length, part.length)
		for track in range(part.get_track_count()):
			var key := "%s#%d" % [part.track_get_path(track), part.track_get_type(track)]
			var count := part.track_get_key_count(track)
			if not tracks.has(key) or count > tracks[key][2]:
				tracks[key] = [part, track, count]
	for entry: Array in tracks.values():
		(entry[0] as Animation).copy_track(entry[1], merged)
	var library := AnimationLibrary.new()
	library.add_animation(&"use", merged)
	animation.add_animation_library(&"phone", library)
	var glass := model.find_child("Display glass", true, false) as Node3D
	monitor = Label3D.new()
	monitor.font_size = 82
	monitor.outline_size = 10
	monitor.pixel_size = 0.002
	monitor.modulate = Color("#ff7770")
	monitor.outline_modulate = Color("#190c13")
	monitor.rotation.x = -PI * 0.5
	monitor.position = Vector3(0.0, 0.046, 0.0)
	glass.add_child(monitor)
	rings = model.find_child("Broken signal rings", true, false) as MeshInstance3D
	signal_material = StandardMaterial3D.new()
	signal_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	signal_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	rings.material_override = signal_material
	for mesh: MeshInstance3D in dock.find_children("*", "MeshInstance3D", true, false):
		mesh.layers = 2
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
