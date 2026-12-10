extends Node

const ITEM := "terminal_cross"
const WAITING_TEXT := "destroy --f\nwaiting for target..."
const TOOL_GRIP := preload("res://assets/models/player/fp_tool_grip.glb")
const TARGETS := ["A-60", "A-60'", "A-075", "A-085", "A-90", "A-120", "A-160"]
const SCAN_TIME := 1.65
const GLITCH_TIME := 3.5
const DESTROY_TIME := 5.65
const WARNING_TIME := 6.25
const DROP_TIME := 8.00
const LAND_TIME := 8.62
const STOMP_TIME := 9.32
const SCENE_TIME := 10.0
const REST_POSE := Vector3(0.255, -0.232, -0.62)
const LOW_POSE := Vector3(0.29, -0.53, -0.51)
const READ_POSE := Vector3(0.105, -0.198, -0.57)
var game
var slot := -1
var elapsed := -1.0
var display: Label3D
var warning: Label3D
var device: Node3D
var dock: Node3D
var debris: Node3D
var boot: Node3D
var shin: Node3D
var secured: Dictionary = {}
var fragments: Array[Node3D] = []
var _remote_devices: Array[Node3D] = []
var claimed_room := -1
var pickup_slot := -1
var pickup_deadline := 0
var _equip := 0.0
var _chair_elapsed := -1.0
var _chair_aimed := false
var _drop_origin := Vector3.ZERO
var _landing := Vector3.ZERO
var _drop_basis := Basis.IDENTITY


static func make_device() -> Node3D:
	var root := Node3D.new()
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color("#353837")
	shell.roughness = 0.83
	var screen := StandardMaterial3D.new()
	screen.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	screen.albedo_color = Color("#090b0a")
	_box(root, Vector3.ZERO, Vector3(0.27, 0.32, 0.05), shell)
	_box(root, Vector3(0, 0.005, 0.027), Vector3(0.242, 0.278, 0.007), screen)
	var label := Label3D.new()
	label.name = "Display"
	label.position = Vector3(-0.109, 0.125, 0.033)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "monospace"])
	label.font = mono
	label.font_size = 28
	label.pixel_size = 0.00057
	label.outline_size = 0
	label.no_depth_test = false
	label.modulate = Color("#d3eed6")
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	root.add_child(label)
	return root


static func _box(root: Node3D, at: Vector3, dimensions: Vector3, material: Material) -> void:
	var shape := BoxMesh.new()
	shape.size = dimensions
	var panel := MeshInstance3D.new()
	panel.mesh = shape
	panel.material_override = material
	panel.position = at
	root.add_child(panel)


func setup(owner_game: Node) -> void:
	game = owner_game
	dock = Node3D.new()
	owner_game.cam.add_child(dock)
	dock.position = LOW_POSE
	dock.scale = Vector3.ONE * 0.78
	dock.rotation = Vector3(-0.27, -0.13, -0.14)
	device = make_device()
	dock.add_child(device)
	display = device.get_node("Display")
	warning = display.duplicate() as Label3D
	warning.position.y = -0.049
	warning.modulate = Color("#ff563f")
	warning.text = "YOU WILL REGRET THIS!"
	device.add_child(warning)
	warning.hide()
	var sleeve := StandardMaterial3D.new()
	sleeve.albedo_color = Color("#596269")
	_attach_grip(1.0)
	_attach_grip(-1.0)
	boot = Node3D.new()
	owner_game.cam.add_child(boot)
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("#23282b")
	rubber.roughness = 0.94
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color("#3d4951")
	canvas.roughness = 0.91
	_box(boot, Vector3(0, -0.024, -0.024), Vector3(0.139, 0.047, 0.249), rubber)
	_box(boot, Vector3(0, 0.012, -0.059), Vector3(0.126, 0.045, 0.164), canvas)
	_box(boot, Vector3(0, 0.042, 0.035), Vector3(0.115, 0.113, 0.121), canvas)
	shin = Node3D.new()
	boot.add_child(shin)
	_box(shin, Vector3.ZERO, Vector3(0.125, 0.104, 1.0), sleeve)
	for root in [dock, boot]:
		for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			mesh.layers = 2
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset()


func _attach_grip(side: float) -> void:
	var hand := TOOL_GRIP.instantiate() as Node3D
	dock.add_child(hand)
	hand.transform = Transform3D(
		Basis.from_euler(Vector3(0.28, side * 0.13, side * -0.22)).scaled_local(Vector3(side * 0.70, 0.70, 0.76)),
		Vector3(side * 0.095, -0.071, -0.026)
	)


func reset() -> void:
	game.audio.stop_terminal_warning()
	_chair_elapsed = -1.0
	_chair_aimed = false
	slot = -1
	elapsed = -1.0
	secured.clear()
	claimed_room = -1
	pickup_slot = -1
	_equip = 0.0
	if dock != null:
		dock.hide()
	if boot != null:
		boot.hide()
	if is_instance_valid(debris):
		debris.queue_free()
	debris = null
	for fragment in fragments:
		if is_instance_valid(fragment):
			fragment.queue_free()
	fragments.clear()
	for remote_device in _remote_devices:
		if is_instance_valid(remote_device):
			remote_device.queue_free()
	_remote_devices.clear()


func toggle(index: int) -> bool:
	if elapsed >= 0.0:
		return false
	slot = -1 if slot == index else index
	_chair_elapsed = -1.0
	_chair_aimed = false
	display.text = WAITING_TEXT
	display.modulate = Color("#d3eed6")
	warning.hide()
	return true


func request_pickup(pickup: Node3D) -> bool:
	if pickup_slot >= 0:
		return true
	var available := -1
	for index in range(game.player_ctrl.inventory.size()):
		if index != game.item_transfer.reserved_slot and game.player_ctrl.inventory[index] == "":
			available = index
			break
	if available < 0:
		game.ui_mgr.show_toast(RoomsI18n.t("inventory_full"), 1.5)
		return false
	var room := pickup.get_parent() as RoomScene
	if room == null:
		return false
	pickup_slot = available
	pickup_deadline = Time.get_ticks_msec() + 3000
	var packet := {"k":"terminal_pickup", "room":room.index, "seed":game.room_mgr.world_seed}
	if game.net.is_host:
		grant_pickup(room.index, game.item_transfer.local_key())
	else:
		game.net.broadcast_entity_event(packet)
	return true


func grant_pickup(room_index: int, owner: String) -> void:
	if claimed_room >= 0:
		return
	var room := game.room_mgr.room_by_idx.get(room_index) as RoomScene
	var player := game.item_transfer._participant(owner) as Node3D
	if not is_instance_valid(room) or not is_instance_valid(player):
		return
	for pickup in room._dynamic_nodes:
		if pickup.get_meta("pickup_kind", "") != ITEM or pickup.global_position.distance_squared_to(player.global_position) > 9.0:
			continue
		finish_pickup(room_index, owner)
		game.net.broadcast_entity_event({"k":"terminal_pickup_grant", "room":room_index, "owner":owner, "seed":game.room_mgr.world_seed})
		return


func finish_pickup(room_index: int, owner: String) -> void:
	if claimed_room >= 0:
		return
	claimed_room = room_index
	var room := game.room_mgr.room_by_idx.get(room_index) as RoomScene
	if room != null:
		for pickup in room._dynamic_nodes:
			if pickup.get_meta("pickup_kind", "") == ITEM:
				pickup.hide()
				pickup.set_meta("picked_up", true)
				pickup.set_deferred("collision_layer", 0)
	var index := pickup_slot
	pickup_slot = -1
	if owner == game.item_transfer.local_key() and index >= 0 and game.player_ctrl.inventory[index] == "":
		game.player_ctrl.inventory[index] = ITEM
		game.player_ctrl.trigger_pickup_anim()
		game.audio.play_pickup()
		game.ui_mgr.refresh_inventory()


func intercept(cause: String) -> bool:
	if not cause in TARGETS or slot < 0 or elapsed >= 0.0 or game.state != 0:
		return false
	if game.player_ctrl.inventory[slot] != ITEM or secured.has(cause):
		return false
	if game.item_transfer.locked(slot):
		return false
	game.player_ctrl.inventory[slot] = ""
	slot = -1
	elapsed = 0.0
	_equip = 1.0
	display.text = "destroy --f\nfound!\n" + cause
	game.audio.play_flashlight_click()
	game.ui_mgr.refresh_inventory()
	freeze(cause)
	if game.net.is_online():
		game.net.broadcast_entity_event({"k": "terminal_confirm" if game.net.is_host else "terminal_capture", "cause": cause, "owner":game.item_transfer.local_key(), "seed": game.room_mgr.world_seed})
	return true


func show_remote_break(owner: String) -> void:
	if owner == game.item_transfer.local_key():
		return
	var peer: Dictionary = game.avatar_mgr.remote_players.get(owner, {})
	var avatar := peer.get("node") as Node3D
	if not is_instance_valid(avatar):
		return
	var shell := make_device()
	shell.hide()
	game.add_child(shell)
	_remote_devices.push_back(shell)
	var drop := shell.create_tween()
	drop.tween_interval(DROP_TIME)
	drop.tween_callback(func() -> void:
		if is_instance_valid(avatar):
			shell.global_position = avatar.global_position - avatar.global_basis.z * 0.52 + Vector3.UP * 0.85
			shell.rotation.y = avatar.global_rotation.y
			shell.show()
	)
	drop.tween_property(shell, "position:y", -0.82, LAND_TIME - DROP_TIME).as_relative().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.parallel().tween_property(shell, "rotation:x", -PI * 0.5, LAND_TIME - DROP_TIME)
	drop.tween_interval(STOMP_TIME - LAND_TIME)
	drop.tween_callback(func() -> void:
		if shell.visible:
			game.audio.play_door_impact(shell.global_position)
			_shatter(shell.global_position)
		_remote_devices.erase(shell)
		shell.queue_free()
	)


func freeze(cause: String) -> void:
	if cause in TARGETS and not secured.has(cause):
		var target := game.entity_dir.terminal_target_node(cause) as Node3D
		secured[cause] = {"age":0.0, "node":target, "origin":target.position if is_instance_valid(target) else Vector3.ZERO, "scale":target.scale if is_instance_valid(target) else Vector3.ONE}


func blocks(cause: String) -> bool:
	return secured.has(cause)


func stomp_in_progress() -> bool:
	return elapsed >= 7.7 and elapsed < SCENE_TIME


func tick(delta: float) -> void:
	if pickup_slot >= 0 and (not game.net.is_online() or Time.get_ticks_msec() >= pickup_deadline):
		pickup_slot = -1
	if game.state == 1 and not game.net.is_online():
		return
	_tick_targets(delta)
	if elapsed >= 0.0:
		if game.state == 0 or game.state == 1:
			_tick_scene(delta)
		else:
			_end_scene()
		return
	if slot >= 0 and game.player_ctrl.inventory[slot] != ITEM:
		slot = -1
	var raised: bool = slot >= 0 and game.state == 0 and not game.player_ctrl.is_hiding and not game.player_ctrl.is_action_locked()
	_equip = move_toward(_equip, 1.0 if raised else 0.0, delta * 4.2)
	dock.visible = _equip > 0.02 and game.state == 0
	var lift := smoothstep(0.0, 1.0, _equip)
	var sway: float = sin(game.player_ctrl.bob_phase) * 0.009 * game.player_ctrl.gait_strength
	dock.position = LOW_POSE.lerp(REST_POSE + Vector3(sway, absf(sway) * 0.3, 0), lift)
	dock.rotation = Vector3(-0.49, -0.07, -0.22).lerp(Vector3(-0.27, -0.13, -0.14), lift)


func check_chair(delta: float) -> void:
	if elapsed >= 0.0 or slot < 0:
		return
	if _chair_elapsed >= 0.0:
		var before := _chair_elapsed
		_chair_elapsed += delta
		if before < 1.0 and _chair_elapsed >= 1.0:
			display.text += "\npermission denied"
		if _chair_elapsed >= 2.2:
			_chair_elapsed = -1.0
			display.text = WAITING_TEXT
		return
	if _equip < 0.95 or game.player_ctrl.is_hiding or game.player_ctrl.is_action_locked():
		return
	var camera := game.cam as Camera3D
	var body := game.player_body as CharacterBody3D
	var origin := camera.global_position
	var ray := PhysicsRayQueryParameters3D.create(origin, origin - camera.global_basis.z * 3.0, 1, [body.get_rid()])
	ray.collide_with_areas = true
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(ray)
	var collider: Object = hit.get("collider")
	var aimed := collider != null and collider.has_meta("terminal_chair")
	if aimed and not _chair_aimed:
		_chair_elapsed = 0.0
		display.text = "destroy --f\nfound!"
		game.audio.play_flashlight_click()
	_chair_aimed = aimed


func _tick_targets(delta: float) -> void:
	for cause: String in secured.keys():
		var capture: Dictionary = secured[cause]
		var age := float(capture["age"]) + delta
		capture["age"] = age
		var target := capture["node"] as Node3D
		if is_instance_valid(target) and age >= GLITCH_TIME:
			var distortion := smoothstep(GLITCH_TIME, DESTROY_TIME, age)
			var jitter := sin(floorf(age * 11.0) * 8.3)
			target.position = capture["origin"] + Vector3(jitter * 0.27, absf(jitter) * 0.12, jitter * 0.06) * distortion
			target.scale = capture["scale"] * Vector3(1.0 + jitter * 0.23 * distortion, 1.0 - 0.61 * distortion, 1.0)
		if age >= DESTROY_TIME:
			if is_instance_valid(target):
				target.position = capture["origin"]
				target.scale = capture["scale"]
			game.entity_dir.remove_terminal_target(cause)
			secured.erase(cause)


func _tick_scene(delta: float) -> void:
	var before := elapsed
	elapsed += delta
	dock.visible = elapsed < DROP_TIME
	if dock.visible:
		var raise_weight := smoothstep(0.0, 0.68, elapsed)
		var recoil := sin(elapsed * 31.0) * smoothstep(GLITCH_TIME, DESTROY_TIME, elapsed) * (1.0 - smoothstep(DESTROY_TIME, WARNING_TIME, elapsed))
		var throw_weight := smoothstep(7.43, DROP_TIME, elapsed)
		var throw_pose := Vector3(0.29, -0.30, -0.77)
		dock.position = REST_POSE.lerp(READ_POSE, raise_weight).lerp(throw_pose, throw_weight) + Vector3(recoil * 0.012, 0, 0)
		dock.rotation = Vector3(-0.27, -0.13, -0.14).lerp(Vector3(-0.12, 0, -0.035), raise_weight).lerp(Vector3(-0.88, 0.19, -0.34), throw_weight)
	if elapsed >= SCAN_TIME and before < SCAN_TIME:
		display.text += "\ntrying to destroy..."
		game.audio.play_flashlight_click()
	if elapsed >= DESTROY_TIME and before < DESTROY_TIME:
		display.text += "\n[OK]"
		game.audio.play_architect_blip()
	if elapsed >= WARNING_TIME and before < WARNING_TIME:
		warning.show()
		game.audio.play_terminal_warning()
	if elapsed >= DROP_TIME and before < DROP_TIME:
		_drop_device()
	if is_instance_valid(debris) and elapsed < LAND_TIME:
		var fall := clampf((elapsed - DROP_TIME) / (LAND_TIME - DROP_TIME), 0.0, 1.0)
		debris.global_position = _drop_origin.lerp(_landing, fall * fall) + Vector3.UP * sin(fall * PI) * 0.11
		debris.global_basis = _drop_basis.slerp(Basis(Vector3.RIGHT, -PI * 0.5), fall)
	if elapsed >= LAND_TIME and before < LAND_TIME and is_instance_valid(debris):
		debris.global_position = _landing
		debris.global_basis = Basis(Vector3.RIGHT, -PI * 0.5)
		game.audio.play_battery_drop(_landing)
	if elapsed >= STOMP_TIME and before < STOMP_TIME and is_instance_valid(debris):
		game.audio.play_door_impact(_landing)
		_shatter(_landing)
		debris.queue_free()
		debris = null
	if elapsed >= SCENE_TIME:
		_end_scene()


func _drop_device() -> void:
	var cam := game.cam as Camera3D
	var body := game.player_body as CharacterBody3D
	var forward := -cam.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	_drop_origin = device.global_position
	_drop_basis = device.global_basis.orthonormalized()
	var ahead := body.global_position + forward * 1.03
	var space := body.get_world_3d().direct_space_state
	var barrier := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP * 0.36, ahead + Vector3.UP * 0.36, 1, [body.get_rid()])
	var wall := space.intersect_ray(barrier)
	if not wall.is_empty():
		ahead = (wall["position"] as Vector3) - forward * 0.24
	var ground := PhysicsRayQueryParameters3D.create(ahead + Vector3.UP * 0.65, ahead - Vector3.UP * 1.0, 1, [body.get_rid()])
	var floor_hit := space.intersect_ray(ground)
	_landing = (floor_hit.get("position", Vector3(ahead.x, body.global_position.y, ahead.z)) as Vector3) + Vector3.UP * 0.032
	debris = make_device()
	game.add_child(debris)
	debris.global_position = _drop_origin
	debris.global_basis = _drop_basis


func apply_viewmodel() -> void:
	var cam := game.cam as Camera3D
	if dock.visible or elapsed >= 0.0:
		game.player_ctrl.vm_holder.hide()
	if elapsed < 7.7 or elapsed >= SCENE_TIME:
		boot.hide()
		return
	var gaze := smoothstep(7.7, 8.44, elapsed) * (1.0 - smoothstep(9.42, SCENE_TIME, elapsed))
	cam.rotation.x -= gaze * 0.60
	var lift := smoothstep(8.67, 9.02, elapsed) * (1.0 - smoothstep(9.09, STOMP_TIME, elapsed))
	boot.visible = elapsed >= 8.67 and elapsed < 9.56
	if boot.visible:
		var reach := smoothstep(8.67, STOMP_TIME, elapsed)
		var retreat := smoothstep(STOMP_TIME, 9.56, elapsed)
		var heel := cam.to_global(Vector3(0.18, -0.36, -0.28))
		var line := _landing - cam.global_position
		line.y = 0.0
		var foot := heel.lerp(_landing + Vector3.UP * 0.052 - line.normalized() * 0.042, reach * (1.0 - retreat))
		boot.global_position = foot + Vector3.UP * (lift * 0.29)
		boot.global_basis = Basis.looking_at(line.normalized(), Vector3.UP).rotated(cam.global_basis.x, lift * 0.46)
		var ankle := Vector3(0, 0.082, 0.04)
		var knee := boot.to_local(cam.to_global(Vector3(0.19, -0.83, -0.34)))
		var leg := knee - ankle
		shin.position = ankle.lerp(knee, 0.5)
		shin.basis = Basis.looking_at(leg.normalized(), Vector3.UP).scaled_local(Vector3(1.0, 1.0, leg.length()))


func _end_scene() -> void:
	elapsed = -1.0
	_equip = 0.0
	dock.hide()
	boot.hide()
	warning.hide()
	if is_instance_valid(debris):
		debris.queue_free()
	debris = null


func _shatter(at: Vector3) -> void:
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color("#404947")
	for i in range(6):
		var piece := Node3D.new()
		fragments.append(piece)
		game.add_child(piece)
		piece.global_position = at + Vector3.UP * 0.035
		_box(piece, Vector3.ZERO, Vector3(0.055, 0.015, 0.044), shell)
		var angle := TAU * float(i) / 6.0
		var scatter := piece.create_tween().set_parallel(true)
		scatter.tween_property(piece, "global_position", at + Vector3(cos(angle), 0.02, sin(angle)) * 0.26, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		scatter.tween_property(piece, "rotation", Vector3(angle, angle * 0.3, PI * 0.5), 0.24)
		scatter.chain().tween_interval(3.0)
		scatter.chain().tween_callback(func() -> void:
			fragments.erase(piece)
			piece.queue_free()
		)
