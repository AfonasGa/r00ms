class_name PlayerController
extends Node

## Handles local player physics, stamina, wet floor, noclip, camera look/FOV/bob,
## flashlight & gummy shakerlight logic, first-person dummi hand/viewmodel, and hiding transitions.

var game: Node3D = null
var player_body: CharacterBody3D = null
var player_col: CollisionShape3D = null
var cam: Camera3D = null
var flashlight: SpotLight3D = null
var audio: RoomsAudio = null
var assets: RoomAssets = null
var settings: SettingsManager = null
var admin: AdminController = null
var room_mgr: RoomManager = null
var avatar_mgr: AvatarManager = null
var net: RoomsNet = null

# Movement & Stamina
var is_sprinting := false
var stamina := 1.0
var stamina_regen_delay := 0.0
var exhausted := false
var pant_timer := 0.0
var pant_inhale := false

# Camera & Look
var target_yaw := 0.0
var target_pitch := 0.0
var yaw := 0.0
var pitch := 0.0
var cam_roll := 0.0
var fov := 75.0
var gait_strength := 0.0
var bob_phase := PI * 0.62
var movement_camera_offset := Vector3.ZERO
var shake_amount := 0.0
var revive_heartbeat_timer := 0.0
var revive_beat_accum := 0.0
var revive_last_beat_idx := -1
var revive_cam_offset := Vector3.ZERO
var revive_cam_rot := Vector3.ZERO

# Hand & Door Animations
var door_hand_timer := 0.0
var door_hand_slam := false
const BATTERY_MODEL := preload("res://assets/models/items/battery_dcell.glb")
const RELOAD_DURATION := 3.15
const RELOAD_FIRST_INSERT := 1.23
const RELOAD_SECOND_INSERT := 1.91
const RELOAD_CLOSE := 2.63

var battery_inspect_timer := 0.0
var reload_elapsed := -1.0
var flashlight_cap: Node3D
var reload_cell: Node3D
var pickup_hand_timer := 0.0
var vm_equip_t := 1.0
var vm_click_jolt := 0.0
var damage_kick := 0.0

# Locker / Fridge / Under-Desk Hiding
var is_hiding := false
var hiding_room_idx := -1
var hiding_locker_idx := -1
var locker_fwd := Vector3.FORWARD
var locker_eye := Vector3.ZERO
var locker_exit := Vector3.ZERO
var target_hide_yaw := 0.0
var target_hide_pitch := 0.0
var hide_yaw_offset := 0.0
var hide_pitch_offset := 0.0
var hide_time := 0.0
var locker_transition_t := 1.0
var locker_transition_entering := false
var locker_transition_duration := 1.00
var locker_exit_face_locker := false
var locker_exit_from_yaw := 0.0
var locker_exit_to_yaw := 0.0
var locker_reach_pivot: Node3D
var locker_door_start_angle := 0.0
var locker_cam_from := Vector3.ZERO
var hiding_kind := "locker"
var hiding_door_pivot: Node3D = null
var hiding_eye_local_y := 1.48
var locker_enter_from_yaw := 0.0
var hiding_door_lifted := false
var a085_grab_locked := false
var breach_knockback_t := 0.0
var breach_land_dip := 0.0

# Flashlights & Batteries
var light_on := true
var active_tool := 0 # 0 = standard, 1 = gummy
var has_gummy := false
const ADRENALINE_MODEL := preload("res://assets/models/items/adrenaline_syringe.glb")
const INJECTION_DURATION := 1.18
var adrenaline_time := 0.0
var injection_time := 0.0
var injection_overdose := false
var injection_model: Node3D
var syringe_plunger: Node3D
var plunger_rest := Vector3.ZERO
var inventory: Array[String] = ["", "", ""]
var tool_swap_only := false
var std_battery := 150.0
var gummy_battery := 100.0
var _flashlight_before_switch := true
var batteries := 0
var was_light_before_hide := true
var std_low_power := false
var std_low_power_regen := 0.0
var std_low_flicker_t := 0.0
var is_shaking_gummy := false
var is_covering_gummy := false
var cover_hand_blend := 0.0
var rmb_held := false

# Viewmodel nodes
var vm_holder: Node3D = null
var vm_std: Node3D = null
var vm_gummy: Node3D = null
var vm_std_bulb: MeshInstance3D = null
var vm_gummy_bulb: MeshInstance3D = null
var vm_shake_time := 0.0
var gummy_hold_accum := 0.0
var gummy_pump_phase := 0.0
var vm_bulb_on_mat: StandardMaterial3D
var vm_bulb_off_mat: StandardMaterial3D
var vm_gummy_on_mat: StandardMaterial3D
var anim_hand: Node3D = null
var interaction_hand_model: Node3D
var door_hand_model: Node3D
var cover_hand: Node3D = null
var held_battery: Node3D = null
var ambient_dust: CPUParticles3D = null

# Mobile input inputs fed from UI/Input
var joy_vec := Vector2.ZERO
var mobile_sprint_held := false
var mobile_gummy_held := false


func initialize(
	p_game: Node3D,
	p_body: CharacterBody3D,
	p_col: CollisionShape3D,
	p_cam: Camera3D,
	p_flash: SpotLight3D,
	p_audio: RoomsAudio,
	p_assets: RoomAssets,
	p_settings: SettingsManager,
	p_admin: AdminController,
	p_room_mgr: RoomManager,
	p_avatar_mgr: AvatarManager,
	p_net: RoomsNet
) -> void:
	game = p_game
	player_body = p_body
	player_col = p_col
	cam = p_cam
	flashlight = p_flash
	audio = p_audio
	assets = p_assets
	settings = p_settings
	admin = p_admin
	room_mgr = p_room_mgr
	avatar_mgr = p_avatar_mgr
	net = p_net
	build_viewmodel()
	_build_ambient_dust()


func _build_ambient_dust() -> void:
	if cam == null:
		return
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in range(16):
		for x in range(16):
			var dx := (float(x) + 0.5) / 16.0 - 0.5
			var dy := (float(y) + 0.5) / 16.0 - 0.5
			var d := sqrt(dx * dx + dy * dy) * 2.0
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			img.set_pixel(x, y, Color(0.92, 0.95, 1.0, a))
	var dot_tex := ImageTexture.create_from_image(img)

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = dot_tex
	mat.albedo_color = Color(0.85, 0.90, 0.98, 0.24)
	mat.emission_enabled = true
	mat.emission = Color(0.42, 0.48, 0.58)
	mat.emission_energy_multiplier = 0.22
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.no_depth_test = false

	var quad := QuadMesh.new()
	quad.size = Vector2(0.024, 0.024)
	quad.material = mat

	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.0))
	curve.add_point(Vector2(0.22, 1.0))
	curve.add_point(Vector2(0.78, 1.0))
	curve.add_point(Vector2(1.0, 0.0))

	ambient_dust = CPUParticles3D.new()
	ambient_dust.name = "AmbientDust"
	ambient_dust.position = Vector3(0.0, 0.0, -2.6)
	ambient_dust.mesh = quad
	ambient_dust.amount = 44
	ambient_dust.lifetime = 5.5
	ambient_dust.preprocess = 3.0
	ambient_dust.local_coords = false
	ambient_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ambient_dust.emission_box_extents = Vector3(3.2, 1.7, 3.2)
	ambient_dust.direction = Vector3(0.0, -0.35, 0.0)
	ambient_dust.spread = 180.0
	ambient_dust.gravity = Vector3(0.0, -0.018, 0.0)
	ambient_dust.initial_velocity_min = 0.02
	ambient_dust.initial_velocity_max = 0.08
	ambient_dust.scale_amount_min = 0.65
	ambient_dust.scale_amount_max = 1.45
	ambient_dust.scale_amount_curve = curve
	ambient_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(ambient_dust)


func set_dust_enabled(en: bool) -> void:
	if ambient_dust != null:
		ambient_dust.visible = en
		ambient_dust.emitting = en


func is_action_locked(include_door_hand: bool = true) -> bool:
	return locker_transition_t < 1.0 or (include_door_hand and door_hand_timer > 0.0) or battery_inspect_timer > 0.0 or injection_time > 0.0 or reload_elapsed >= 0.0 or bool(game.call("mine_survival_active"))


func build_viewmodel() -> void:
	vm_bulb_on_mat = StandardMaterial3D.new()
	vm_bulb_on_mat.albedo_color = Color(1.0, 0.96, 0.86)
	vm_bulb_on_mat.emission_enabled = true
	vm_bulb_on_mat.emission = Color(1.0, 0.95, 0.82)
	vm_bulb_on_mat.emission_energy_multiplier = 0.7

	vm_bulb_off_mat = StandardMaterial3D.new()
	vm_bulb_off_mat.albedo_color = Color(0.22, 0.24, 0.28)
	vm_bulb_off_mat.roughness = 0.25

	vm_gummy_on_mat = StandardMaterial3D.new()
	vm_gummy_on_mat.albedo_color = Color(0.32, 1.0, 0.52)
	vm_gummy_on_mat.emission_enabled = true
	vm_gummy_on_mat.emission = Color(0.28, 1.0, 0.48)
	vm_gummy_on_mat.emission_energy_multiplier = 0.8

	vm_holder = Node3D.new()
	vm_holder.position = Vector3(0.24, -0.21, -0.34)
	cam.add_child(vm_holder)

	vm_std = preload("res://assets/models/items/flashlight_tactical.glb").instantiate() as Node3D
	vm_holder.add_child(vm_std)
	vm_std_bulb = vm_std.get_node("Emitter") as MeshInstance3D
	flashlight_cap = vm_std.get_node("TailCap") as Node3D
	reload_cell = BATTERY_MODEL.instantiate() as Node3D
	reload_cell.hide()
	reload_cell.rotation.x = -PI * 0.5
	vm_std.add_child(reload_cell)

	vm_gummy = preload("res://assets/models/items/shakerlight_gummy.glb").instantiate() as Node3D
	vm_gummy.hide()
	vm_holder.add_child(vm_gummy)
	vm_gummy_bulb = vm_gummy.get_node("Emitter") as MeshInstance3D

	var grip_model := preload("res://assets/models/player/fp_tool_grip.glb")
	var flashlight_grip := grip_model.instantiate() as Node3D
	flashlight_grip.position = Vector3(0.019, 0.008, -0.015)
	vm_std.add_child(flashlight_grip)

	var shaker_grip := grip_model.instantiate() as Node3D
	shaker_grip.scale = Vector3(1.25, 1.24, 1.0)
	shaker_grip.position = Vector3(0.023, 0.011, -0.015)
	vm_gummy.add_child(shaker_grip)

	anim_hand = Node3D.new()
	interaction_hand_model = preload("res://assets/models/player/fp_reach_hand.glb").instantiate() as Node3D
	anim_hand.add_child(interaction_hand_model)
	door_hand_model = preload("res://assets/models/player/fp_left_reach.glb").instantiate() as Node3D
	door_hand_model.hide()
	anim_hand.add_child(door_hand_model)
	anim_hand.name = "InteractionHand"
	anim_hand.hide()
	cam.add_child(anim_hand)

	held_battery = BATTERY_MODEL.instantiate() as Node3D
	held_battery.name = "HeldBattery"
	held_battery.hide()
	held_battery.position = Vector3(0.012, 0.043, -0.487)
	held_battery.rotation = Vector3(0.22, 0.14, 1.28)
	held_battery.scale = Vector3.ONE * 2.0
	anim_hand.add_child(held_battery)

	cover_hand = preload("res://assets/models/player/fp_cover_hand.glb").instantiate() as Node3D
	cover_hand.name = "CoverHand"
	cover_hand.hide()
	cam.add_child(cover_hand)

	for model in [vm_std, vm_gummy, anim_hand, cover_hand]:
		var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
		if model is MeshInstance3D:
			meshes.append(model)
		for part in meshes:
			var mesh := part as MeshInstance3D
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh.layers = 2

	flashlight.light_cull_mask &= ~2
	injection_model = ADRENALINE_MODEL.instantiate() as Node3D
	injection_model.scale = Vector3.ONE * 0.027
	injection_model.hide()
	cam.add_child(injection_model)
	for mesh: MeshInstance3D in injection_model.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.layers = 2
	syringe_plunger = injection_model.find_child("Plunger", true, false) as Node3D
	if syringe_plunger != null:
		plunger_rest = syringe_plunger.position


func is_light_exposed() -> bool:
	if is_hiding:
		return false
	if active_tool == 0:
		return light_on and std_battery > 0.05 and reload_elapsed < 0.0
	if not has_gummy or gummy_battery <= 0.05:
		return false
	return not is_covering_gummy


func reset_for_run(start_room: int = 0) -> void:
	inventory.fill("")
	adrenaline_time = 0.0
	injection_time = 0.0
	injection_overdose = false
	if injection_model != null:
		injection_model.hide()
	locker_reach_pivot = null
	_cancel_flashlight_reload()
	bob_phase = PI * 0.62
	gait_strength = 0.0
	stamina = 1.0
	stamina_regen_delay = 0.0
	exhausted = false
	is_sprinting = false
	door_hand_timer = 0.0
	door_hand_slam = false
	battery_inspect_timer = 0.0
	pickup_hand_timer = 0.0
	vm_equip_t = 1.0
	vm_click_jolt = 0.0
	damage_kick = 0.0
	pant_timer = 0.0

	is_hiding = false
	hiding_room_idx = -1
	hiding_locker_idx = -1
	hiding_kind = "locker"
	hiding_door_pivot = null
	hiding_eye_local_y = 1.48
	locker_transition_t = 1.0
	locker_transition_duration = 1.00
	target_hide_yaw = 0.0
	target_hide_pitch = 0.0
	hide_yaw_offset = 0.0
	hide_pitch_offset = 0.0
	hide_time = 0.0
	if player_col != null:
		player_col.disabled = false

	light_on = true
	active_tool = 0
	_flashlight_before_switch = true
	has_gummy = false
	tool_swap_only = false
	std_battery = 150.0
	gummy_battery = 100.0
	batteries = 0
	if start_room >= 50:
		batteries = 2
	if start_room >= 150:
		batteries = 4
	std_low_power = false
	std_low_power_regen = 0.0
	std_low_flicker_t = 0.0
	vm_shake_time = 0.0
	gummy_hold_accum = 0.0
	gummy_pump_phase = 0.0
	rmb_held = false
	is_shaking_gummy = false
	is_covering_gummy = false
	cover_hand_blend = 0.0

	if vm_holder != null:
		vm_holder.visible = true
	if anim_hand != null:
		anim_hand.visible = false
	if cover_hand != null:
		cover_hand.visible = false

	if player_body != null:
		player_body.position = Vector3(0.0, 0.05, 4.0)
		player_body.velocity = Vector3.ZERO
		player_body.rotation = Vector3.ZERO
	target_yaw = 0.0
	target_pitch = 0.0
	yaw = 0.0
	pitch = 0.0
	cam_roll = 0.0
	movement_camera_offset = Vector3.ZERO
	hiding_door_lifted = false
	a085_grab_locked = false
	breach_knockback_t = 0.0
	breach_land_dip = 0.0
	fov = settings.base_fov if settings != null else 75.0
	if cam != null:
		cam.fov = fov
		cam.position = Vector3(0.0, 1.48, 0.0)
		cam.rotation = Vector3.ZERO
		apply_camera_rotation()
	if flashlight != null:
		flashlight.visible = true


func equip_gummy() -> void:
	has_gummy = true
	gummy_battery = 100.0
	_change_active_tool(1)


func set_active_tool(tool_idx: int) -> void:
	if tool_swap_only or reload_elapsed >= 0.0 or tool_idx not in [0, 1] or tool_idx == active_tool or (tool_idx == 1 and not has_gummy):
		return
	_change_active_tool(tool_idx)


func swap_held_light(tool_idx: int, charge: float, low_power: bool) -> void:
	tool_swap_only = true
	has_gummy = tool_idx == 1
	if tool_idx == 1:
		gummy_battery = charge
	else:
		std_battery = charge
		std_low_power = low_power
		std_low_power_regen = 0.0
		std_low_flicker_t = 0.0
	_change_active_tool(tool_idx)


func _change_active_tool(tool_idx: int) -> void:
	if tool_idx == active_tool:
		return
	if tool_idx == 1:
		_flashlight_before_switch = light_on
		light_on = true
	else:
		light_on = _flashlight_before_switch and std_battery > 0.0
	active_tool = tool_idx
	vm_equip_t = 0.0
	rmb_held = false
	mobile_gummy_held = false
	audio.play_flashlight_click()


func trigger_pickup_anim() -> void:
	pickup_hand_timer = 0.28


func trigger_damage_kick(amount: float = 0.14) -> void:
	damage_kick = maxf(damage_kick, amount)


func trigger_revive_heartbeat() -> void:
	revive_heartbeat_timer = 2.4
	revive_beat_accum = 0.0
	revive_last_beat_idx = -1


func process_a075_blind_death_pose(delta: float, prog: float) -> void:
	# Both Dummi hands fly up across the screen to shield the player's blinded eyes while camera recoils!
	var recoil := ease(clampf(prog * 1.45, 0.0, 1.0), 0.32)
	var fall := ease(clampf((prog - 0.35) / 0.65, 0.0, 1.0), 1.6)
	cam.fov = lerpf(cam.fov, 104.0 - 16.0 * fall, clampf(1.0 - exp(-10.0 * delta), 0.0, 1.0))
	cam.rotation.x = lerpf(cam.rotation.x, clampf(pitch + 0.34 * recoil - 0.42 * fall, -1.35, 1.35), clampf(1.0 - exp(-11.0 * delta), 0.0, 1.0))
	cam.rotation.z = lerpf(cam.rotation.z, 0.42 * recoil + 0.32 * fall, clampf(1.0 - exp(-9.0 * delta), 0.0, 1.0))
	cam.position.y = lerpf(cam.position.y, 1.48 - 0.62 * fall, clampf(1.0 - exp(-7.0 * delta), 0.0, 1.0))
	if vm_holder != null:
		vm_holder.position = vm_holder.position.lerp(Vector3(0.42, -0.58, -0.18), clampf(1.0 - exp(-10.0 * delta), 0.0, 1.0))
	if anim_hand != null:
		anim_hand.visible = true
		interaction_hand_model.show()
		door_hand_model.hide()
		anim_hand.position = anim_hand.position.lerp(Vector3(0.10, -0.02, -0.22), clampf(1.0 - exp(-14.0 * delta), 0.0, 1.0))
		anim_hand.rotation = anim_hand.rotation.lerp(Vector3(0.32, 0.58, -0.45), clampf(1.0 - exp(-14.0 * delta), 0.0, 1.0))
	if cover_hand != null:
		cover_hand.visible = true
		cover_hand.position = cover_hand.position.lerp(Vector3(-0.08, 0.02, -0.24), clampf(1.0 - exp(-14.0 * delta), 0.0, 1.0))
		cover_hand.rotation = cover_hand.rotation.lerp(Vector3(0.24, -0.42, 0.38), clampf(1.0 - exp(-14.0 * delta), 0.0, 1.0))


func apply_camera_rotation() -> void:
	player_body.rotation = Vector3(0.0, yaw, 0.0)
	var inspect_pitch := 0.0
	if battery_inspect_timer > 0.0:
		var prog := 2.0 - battery_inspect_timer
		if prog < 0.6:
			inspect_pitch = ease(prog / 0.6, 0.4) * 0.28
		elif prog < 1.4:
			inspect_pitch = 0.28
		else:
			inspect_pitch = ease((2.0 - prog) / 0.6, 0.4) * 0.28
	cam.rotation = Vector3(pitch + inspect_pitch + damage_kick * 0.65 + revive_cam_rot.x, 0.0, cam_roll + damage_kick * 0.85 + revive_cam_rot.z)
	cam.position = Vector3(0.0, 1.48 + revive_cam_offset.y, 0.0)
	if not is_hiding:
		cam.position += movement_camera_offset



func toggle_flashlight(entities: EntityDirector, ui_mgr: UIManager) -> void:
	if is_action_locked():
		return
	if active_tool == 1:
		light_on = true
		return
	if std_battery <= 0.0 and not light_on:
		audio.play_flashlight_click()
		vm_click_jolt = 1.0
		return
	light_on = not light_on
	vm_click_jolt = 1.0
	audio.play_flashlight_click()
	if is_hiding and light_on and entities.darkness_phase > 0:
		if active_tool == 0 and not std_low_power and std_battery > 0.5:
			entities.repel_darkness_with_flashlight()
			hide_time = 0.0
			std_low_power = true
			std_battery = minf(std_battery, 30.0)
			std_low_power_regen = 0.0
			audio.play_flashlight_low_power()


func try_reload_flashlight(_ui_mgr: UIManager) -> void:
	if is_hiding or is_action_locked() or active_tool != 0:
		return
	if std_battery >= 149.9 and not std_low_power:
		return
	if batteries < 2:
		return
	reload_elapsed = 0.0


func _cancel_flashlight_reload() -> void:
	reload_elapsed = -1.0
	if flashlight_cap != null:
		flashlight_cap.rotation.x = 0.0
		reload_cell.hide()


func _animate_flashlight_reload(delta: float) -> void:
	var previous := reload_elapsed
	reload_elapsed = minf(reload_elapsed + delta, RELOAD_DURATION)
	var t := reload_elapsed
	var lift := smoothstep(0.0, 0.30, t) * (1.0 - smoothstep(2.87, RELOAD_DURATION, t))
	var dump := smoothstep(0.65, 0.86, t) * (1.0 - smoothstep(0.99, 1.20, t))
	var tap := sin(smoothstep(0.78, 0.97, t) * TAU) * 0.10
	vm_holder.position = vm_holder.position.lerp(Vector3(0.12, -0.145 - dump * 0.025, -0.42), lift)
	vm_holder.rotation = vm_holder.rotation.lerp(Vector3(0.18 + dump * 0.72 + tap, -0.78, 0.12), lift)

	var open_amount := smoothstep(0.40, 0.64, t) * (1.0 - smoothstep(RELOAD_CLOSE, 2.85, t))
	flashlight_cap.rotation.x = 1.85 * open_amount
	if (previous < 0.40 and t >= 0.40) or (previous < 2.85 and t >= 2.85):
		audio.play_flashlight_click()
	if previous < 0.84 and t >= 0.84:
		_drop_spent_battery(-1.0)
	if previous < 0.94 and t >= 0.94:
		_drop_spent_battery(1.0)

	var rest := Vector3(-0.25, -0.39, -0.24)
	var palm := rest
	var reaching := false
	var cap_tab := cam.to_local(flashlight_cap.to_global(Vector3(0.0, 0.037, 0.015)))
	if t < 0.78:
		var grasp := smoothstep(0.20, 0.40, t) * (1.0 - smoothstep(0.64, 0.78, t))
		palm = rest.lerp(cap_tab, grasp)
		reaching = grasp > 0.015
	elif t >= 2.48:
		var grasp := smoothstep(2.48, RELOAD_CLOSE, t) * (1.0 - smoothstep(2.85, 3.04, t))
		palm = rest.lerp(cap_tab, grasp)
		reaching = grasp > 0.015

	var second := t >= RELOAD_SECOND_INSERT
	var insert_start := RELOAD_SECOND_INSERT if second else RELOAD_FIRST_INSERT
	var insert_t := t - insert_start
	var slot_x := 0.006 if second else -0.006
	var mouth := Vector3(slot_x, 0.0, 0.147)
	var seated := Vector3(slot_x, 0.0, 0.077)
	reload_cell.visible = insert_t >= 0.0 and insert_t < 0.50
	if reload_cell.visible:
		var approach := smoothstep(0.0, 0.27, insert_t)
		var push := smoothstep(0.27, 0.50, insert_t)
		var align := Vector3(slot_x - 0.09, -0.17, 0.245).lerp(mouth, approach)
		reload_cell.position = align.lerp(seated, push)
		reload_cell.rotation = Vector3(lerpf(-1.04, -PI * 0.5, approach), 0.0, lerpf(-0.36, 0.0, approach))
		palm = cam.to_local(reload_cell.global_position) + Vector3(-0.014, -0.025, 0.018)
		reaching = true
	elif insert_t >= 0.50 and insert_t < 0.57:
		palm = (cam.to_local(vm_std.to_global(mouth)) + Vector3(-0.014, -0.025, 0.018)).lerp(rest, smoothstep(0.50, 0.57, insert_t))
		reaching = true
	if (previous < RELOAD_FIRST_INSERT + 0.50 and t >= RELOAD_FIRST_INSERT + 0.50) or (previous < RELOAD_SECOND_INSERT + 0.50 and t >= RELOAD_SECOND_INSERT + 0.50):
		audio.play_flashlight_click()

	if reaching:
		_pose_left_reach(palm)
	else:
		anim_hand.hide()

	if t >= RELOAD_DURATION:
		batteries -= 2
		std_battery = 150.0
		std_low_power = false
		std_low_power_regen = 0.0
		std_low_flicker_t = 0.0
		_cancel_flashlight_reload()


func _drop_spent_battery(side: float) -> void:
	var room := room_mgr.room_by_idx.get(room_mgr.current_room_idx) as RoomScene
	if room == null:
		return
	var shape := CylinderShape3D.new()
	shape.radius = 0.008
	shape.height = 0.055
	var cell := RigidBody3D.new()
	cell.collision_layer = 0
	cell.collision_mask = 1
	cell.contact_monitor = true
	cell.max_contacts_reported = 1
	var collider := CollisionShape3D.new()
	collider.shape = shape
	cell.add_child(collider)
	cell.add_child(BATTERY_MODEL.instantiate())
	room.add_child(cell)
	room.register_dynamic_node(cell)
	cell.global_transform = vm_std.global_transform * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(side * 0.006, 0.0, 0.129))
	cell.linear_velocity = vm_std.global_basis.z * 0.60 + cam.global_basis.x * side * 0.09
	cell.angular_velocity = Vector3(5.5, side * 2.0, 4.0)
	cell.body_entered.connect(func(_body: Node) -> void: audio.play_battery_drop(cell.global_position), CONNECT_ONE_SHOT)
	var lifetime := cell.create_tween()
	lifetime.tween_interval(8.0)
	lifetime.tween_callback(cell.queue_free)


func try_shake_gummy(amount: float = 10.0) -> void:
	if is_action_locked() or active_tool != 1 or not has_gummy:
		return
	light_on = true
	gummy_battery = minf(gummy_battery + amount, 100.0)
	shake_amount = maxf(shake_amount, 0.012)
	vm_shake_time = 0.36
	audio.play_gummy_shake()


func enter_locker(r_idx: int, l_idx: int, entities: EntityDirector, ui_mgr: UIManager) -> void:
	if is_action_locked() or is_hiding:
		return
	if entities != null and entities.a075_active and entities.a075_phase == 3:
		return
	var r: RoomScene = room_mgr.room_by_idx.get(r_idx) as RoomScene
	if r == null or l_idx < 0 or l_idx >= r.lockers.size():
		return
	if avatar_mgr.is_locker_occupied(r_idx, l_idx):
		return
	var locker_data: Dictionary = r.lockers[l_idx]
	if locker_data.get("broken", false):
		return
	var lnode: Node3D = locker_data["node"]

	is_hiding = true
	hiding_room_idx = r_idx
	hiding_locker_idx = l_idx
	hiding_kind = String(locker_data.get("kind", "locker"))
	hiding_door_pivot = locker_data.get("door_pivot") as Node3D
	locker_reach_pivot = hiding_door_pivot
	hiding_door_lifted = false
	a085_grab_locked = false
	hide_time = 0.0
	entities.reset_darkness_state()
	target_hide_yaw = 0.0
	target_hide_pitch = 0.0
	hide_yaw_offset = 0.0
	hide_pitch_offset = 0.0
	target_pitch = 0.0
	pitch = 0.0
	was_light_before_hide = light_on
	if hiding_kind == "under_desk":
		light_on = false
	player_col.disabled = true
	if vm_holder != null:
		vm_holder.visible = false

	locker_cam_from = cam.global_position
	locker_transition_t = 0.0
	locker_transition_entering = true
	locker_transition_duration = 1.00

	var eye_loc: Vector3 = locker_data.get("eye_local", Vector3(0.0, 1.48, 0.05))
	var exit_loc: Vector3 = locker_data.get("exit_local", Vector3(0.0, 0.05, 1.05))
	hiding_eye_local_y = eye_loc.y

	var gt := lnode.global_transform
	locker_fwd = gt.basis.z.normalized()
	locker_enter_from_yaw = atan2(locker_fwd.x, locker_fwd.z)
	locker_eye = gt * eye_loc
	locker_exit = gt * exit_loc

	if is_instance_valid(locker_reach_pivot):
		locker_door_start_angle = locker_reach_pivot.rotation.y

	if hiding_kind == "under_desk":
		audio.play_desk_crawl(true)
	else:
		audio.play_locker_toggle(true)
	if net != null and net.is_online():
		net.broadcast_locker_action(r_idx, l_idx, true, false)


func exit_locker(face_locker: bool, entities: EntityDirector) -> void:
	if is_action_locked() or not is_hiding or a085_grab_locked:
		return
	if entities != null and entities.a075_active and entities.a075_phase == 3:
		return
	var prev_kind := hiding_kind
	var prev_door_pivot := hiding_door_pivot
	var was_door_lifted := hiding_door_lifted
	locker_reach_pivot = null if was_door_lifted else prev_door_pivot
	var prev_room_idx := hiding_room_idx
	var prev_locker_idx := hiding_locker_idx
	locker_cam_from = cam.global_position
	locker_transition_t = 0.0
	locker_transition_entering = false
	locker_exit_face_locker = face_locker
	locker_transition_duration = 0.70 if face_locker else 1.00

	is_hiding = false
	hiding_room_idx = -1
	hiding_locker_idx = -1
	hiding_kind = "locker"
	hiding_door_pivot = null
	hiding_door_lifted = false
	a085_grab_locked = false
	hiding_eye_local_y = 1.48
	entities.reset_darkness_state()

	player_body.position = locker_exit
	player_body.velocity = Vector3.ZERO
	player_col.disabled = false

	var exit_yaw := atan2(locker_fwd.x, locker_fwd.z) if face_locker else atan2(-locker_fwd.x, -locker_fwd.z)
	locker_exit_from_yaw = player_body.rotation.y
	locker_exit_to_yaw = exit_yaw + (0.0 if face_locker else hide_yaw_offset)
	target_yaw = locker_exit_to_yaw
	target_pitch = 0.0 if face_locker else hide_pitch_offset
	yaw = locker_exit_from_yaw
	pitch = cam.rotation.x
	target_hide_yaw = 0.0
	target_hide_pitch = 0.0
	hide_yaw_offset = 0.0
	hide_pitch_offset = 0.0
	light_on = true if active_tool == 1 else was_light_before_hide
	if vm_holder != null:
		vm_holder.visible = true

	if is_instance_valid(locker_reach_pivot):
		locker_door_start_angle = locker_reach_pivot.rotation.y

	if prev_kind == "under_desk":
		audio.play_desk_crawl(false)
	else:
		audio.play_locker_toggle(false)
	if net != null and net.is_online() and prev_room_idx >= 0 and prev_locker_idx >= 0:
		net.broadcast_locker_action(prev_room_idx, prev_locker_idx, false, face_locker)


func force_leave_hiding_for_warp(entities: EntityDirector, ui_mgr: UIManager) -> void:
	if is_instance_valid(locker_reach_pivot):
		locker_reach_pivot.rotation.y = 0.0
	locker_reach_pivot = null
	locker_transition_t = 1.0
	locker_transition_entering = false
	door_hand_timer = 0.0
	if is_hiding and is_instance_valid(hiding_door_pivot):
		hiding_door_pivot.rotation.y = 0.0
	if is_hiding and hiding_room_idx >= 0 and hiding_locker_idx >= 0 and net != null and net.is_online():
		net.broadcast_locker_action(hiding_room_idx, hiding_locker_idx, false, false)
	is_hiding = false
	hiding_room_idx = -1
	hiding_locker_idx = -1
	hiding_kind = "locker"
	hiding_door_pivot = null
	hiding_eye_local_y = 1.48
	hide_time = 0.0
	entities.reset_darkness_state()
	hide_yaw_offset = 0.0
	hide_pitch_offset = 0.0
	target_hide_yaw = 0.0
	target_hide_pitch = 0.0
	ui_mgr.hide_locker_mask()
	player_col.disabled = false
	if vm_holder != null:
		vm_holder.visible = true
	if anim_hand != null:
		anim_hand.visible = false
	light_on = true if active_tool == 1 else was_light_before_hide


func force_eject_from_locker_breach(launch_vel: Vector3, ui_mgr: UIManager, entities: EntityDirector) -> void:
	locker_transition_t = 1.0
	locker_transition_entering = false

	var exit_pos := locker_exit + Vector3(0.0, 0.25, 0.0)
	if player_body != null:
		player_body.global_position = exit_pos
	if cam != null:
		cam.global_position = exit_pos + Vector3(0.0, 1.48, 0.0)

	var horiz_launch := Vector3(launch_vel.x, 0.0, launch_vel.z)
	var away_dir := horiz_launch.normalized() if horiz_launch.length() > 0.1 else locker_fwd
	var away_yaw := atan2(-away_dir.x, -away_dir.z)
	yaw = away_yaw
	target_yaw = away_yaw
	pitch = -0.08
	target_pitch = -0.08
	cam_roll = 0.28 if (randi() % 2 == 0) else -0.28
	if player_body != null:
		player_body.rotation.y = away_yaw
		player_body.velocity = launch_vel

	breach_knockback_t = 0.85
	breach_land_dip = 0.0
	trigger_damage_kick(0.45)
	shake_amount = 0.42

	if is_hiding and hiding_room_idx >= 0 and hiding_locker_idx >= 0 and net != null and net.is_online():
		net.broadcast_locker_action(hiding_room_idx, hiding_locker_idx, false, false)

	is_hiding = false
	hiding_room_idx = -1
	hiding_locker_idx = -1
	hiding_kind = "locker"
	hiding_door_pivot = null
	hiding_door_lifted = false
	a085_grab_locked = false
	hiding_eye_local_y = 1.48
	hide_time = 0.0
	entities.reset_darkness_state()
	hide_yaw_offset = 0.0
	hide_pitch_offset = 0.0
	target_hide_yaw = 0.0
	target_hide_pitch = 0.0
	ui_mgr.hide_locker_mask()
	if player_col != null:
		player_col.disabled = false
	if vm_holder != null:
		vm_holder.visible = true
	if anim_hand != null:
		anim_hand.visible = false
	light_on = true if active_tool == 1 else was_light_before_hide


func store_item(kind: String) -> bool:
	if not kind in RoomScene.CONSUMABLES:
		return false
	var reserved: int = game.get("item_transfer").reserved_slot
	var terminal_pickup: int = game.get("terminal").pickup_slot
	var slot := -1
	for index in range(inventory.size()):
		if index != reserved and index != terminal_pickup and inventory[index].is_empty():
			slot = index
			break
	if slot < 0:
		return false
	inventory[slot] = kind
	return true


func use_inventory_slot(slot: int) -> bool:
	if slot < 0 or slot >= inventory.size() or is_hiding or is_action_locked():
		return false
	var phone: Node = game.get("forecast_phone")
	if phone.get("elapsed") >= 0.0:
		return false
	if inventory[slot] == "forecast_phone":
		return bool(phone.call("use", slot))
	if inventory[slot] == "terminal_cross":
		return bool(game.get("terminal").toggle(slot))
	if inventory[slot] != "adrenaline":
		return false
	inventory[slot] = ""
	injection_overdose = adrenaline_time > 0.0
	injection_time = INJECTION_DURATION
	audio.play_pickup()
	return true


func advance_injection(delta: float) -> void:
	adrenaline_time = maxf(adrenaline_time - delta, 0.0)
	if injection_time <= 0.0:
		return
	var before := injection_time
	injection_time = maxf(injection_time - delta, 0.0)
	if before > 0.48 and injection_time <= 0.48:
		audio.play_flashlight_click()
		if injection_overdose:
			game.call("adrenaline_overdose")
			return
		adrenaline_time = 60.0
		stamina = 1.0
		exhausted = false


func _pose_injection() -> void:
	injection_model.visible = injection_time > 0.0
	if injection_time <= 0.0:
		return
	var t := INJECTION_DURATION - injection_time
	var lift := smoothstep(0.0, 0.28, t)
	var press := smoothstep(0.38, 0.58, t)
	var recover := smoothstep(0.94, INJECTION_DURATION, t)
	var hand := Vector3(-0.25, -0.49, -0.25).lerp(Vector3(-0.13, -0.16, -0.44), lift)
	hand = hand.lerp(Vector3(0.035, -0.31, -0.35), press).lerp(Vector3(-0.24, -0.51, -0.25), recover)
	_pose_left_reach(hand)
	injection_model.position = hand + Vector3(0.02, 0.024, -0.012)
	injection_model.rotation = Vector3(0.12, -0.55 + press * 0.23, -0.26 - press * 0.40)
	if syringe_plunger != null:
		syringe_plunger.position = plunger_rest + Vector3.RIGHT * (1.72 * smoothstep(0.50, 0.72, t))


func process_flashlight(delta: float, active_modifiers: Dictionary, entities: EntityDirector, ui_mgr: UIManager, rng: RandomNumberGenerator) -> void:
	advance_injection(delta)
	if admin.inf_battery and admin.is_active(active_modifiers, net):
		std_battery = 150.0
		gummy_battery = 100.0
	if std_low_flicker_t > 0.0:
		std_low_flicker_t = maxf(std_low_flicker_t - delta, 0.0)
	if entities.a60_prime_flicker_gap_t > 0.0:
		entities.a60_prime_flicker_gap_t = maxf(entities.a60_prime_flicker_gap_t - delta, 0.0)
	if entities.a60_prime_flicker_snd_cd > 0.0:
		entities.a60_prime_flicker_snd_cd = maxf(entities.a60_prime_flicker_snd_cd - delta, 0.0)

	if active_tool == 1:
		light_on = true

	var has_charge := (std_battery > 0.0) if active_tool == 0 else (gummy_battery > 0.05)
	var is_lit := light_on and has_charge and reload_elapsed < 0.0
	if is_lit:
		var power_mult := 1.0
		if active_tool == 0:
			if room_mgr.highest_opened >= 50:
				var prev_bat := std_battery
				std_battery = maxf(std_battery - delta, 0.0)
				if prev_bat > 30.0 and std_battery <= 30.0 and not std_low_power:
					std_low_power = true
					std_low_flicker_t = 0.85
					audio.play_flashlight_low_power()
				if std_battery <= 0.0:
					light_on = false
					audio.play_flashlight_click()
			if std_low_power:
				flashlight.light_color = Color(1.0, 0.78, 0.56)
				flashlight.spot_range = 14.0
				flashlight.spot_angle = 30.0
				power_mult = 0.44
			else:
				flashlight.light_color = Color(1.0, 0.96, 0.88)
				flashlight.spot_range = 24.0
				flashlight.spot_angle = 36.0
		else:
			gummy_battery = maxf(gummy_battery - delta * 10.0, 0.0)
			flashlight.light_color = Color(0.35, 1.0, 0.52)
			if is_covering_gummy:
				# Left hand covers the Gummy emitter: light is muffled to a faint glow around the fingers
				flashlight.spot_range = 2.0
				flashlight.spot_angle = 52.0
				power_mult = 0.04
			else:
				flashlight.spot_range = 20.0
				flashlight.spot_angle = 40.0
				if gummy_battery < 25.0:
					power_mult = clampf(0.32 + (gummy_battery / 25.0) * 0.68, 0.32, 1.0)

		var cur_bat := std_battery if active_tool == 0 else gummy_battery
		var flicker := 1.0
		if std_low_flicker_t > 0.0 and active_tool == 0:
			flicker = rng.randf_range(0.05, 0.75)
		elif entities.a60_prime_flicker_active and entities.a60_prime_flicker_gap_t <= 0.0:
			flicker = rng.randf_range(0.04, 0.92) if rng.randf() < 0.72 else 1.0
			if entities.a60_prime_flicker_snd_cd <= 0.0:
				entities.a60_prime_flicker_snd_cd = rng.randf_range(0.11, 0.19)
				audio.play_flashlight_flicker()
		elif cur_bat < 8.0 and rng.randf() < 0.22:
			flicker = rng.randf_range(0.25, 0.85)
		flashlight.light_energy = 2.6 * power_mult * flicker
		flashlight.visible = not (active_tool == 0 and std_battery <= 0.0)
	else:
		flashlight.visible = false

	if vm_std_bulb != null:
		vm_std_bulb.material_override = vm_bulb_on_mat if (is_lit and active_tool == 0) else vm_bulb_off_mat
	if vm_gummy_bulb != null:
		vm_gummy_bulb.material_override = vm_gummy_on_mat if (is_lit and active_tool == 1) else vm_bulb_off_mat


func process_movement(delta: float, active_modifiers: Dictionary, chat_open: bool, entities: EntityDirector, rng: RandomNumberGenerator) -> void:
	movement_camera_offset = Vector3.ZERO
	gait_strength *= exp(-16.0 * delta)
	if entities.a075_active and entities.a075_phase == 3:
		player_body.velocity = Vector3.ZERO
		is_sprinting = false
		return

	if is_action_locked(false) or chat_open:
		is_sprinting = false
		player_body.velocity.x = 0.0
		player_body.velocity.z = 0.0
		player_body.move_and_slide()
		return

	if is_hiding:
		entities.process_darkness_in_hiding(delta)
		return

	var inp := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		inp.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		inp.y += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		inp.x += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		inp.x -= 1.0
	if joy_vec.length_squared() > 0.01:
		inp += joy_vec
	if inp.length_squared() > 1.0:
		inp = inp.normalized()

	var adm_on := admin.is_active(active_modifiers, net)
	if admin.noclip and adm_on:
		var cam_b: Basis = cam.global_transform.basis
		var fly_dir: Vector3 = (-cam_b.z) * -inp.y + cam_b.x * inp.x
		if Input.is_key_pressed(KEY_SPACE):
			fly_dir += Vector3.UP
		if Input.is_key_pressed(KEY_CTRL):
			fly_dir += Vector3.DOWN
		var fly_spd: float = 11.0 * admin.speed_mult
		if Input.is_key_pressed(KEY_SHIFT):
			fly_spd *= 2.2
		player_body.global_position += fly_dir * fly_spd * delta
		player_body.velocity = Vector3.ZERO
		return

	var moving := inp.length_squared() > 0.01
	var boosted := adrenaline_time > 50.0
	var recovery := adrenaline_time > 40.0 and not boosted
	var inf_stam := (admin.inf_stamina and adm_on) or boosted
	var wants_sprint := (Input.is_key_pressed(KEY_SHIFT) or mobile_sprint_held) and moving and not recovery and (not exhausted) and (stamina > 0.01 or inf_stam)
	is_sprinting = wants_sprint
	if inf_stam:
		stamina = 1.0
		exhausted = false
	elif wants_sprint:
		var drain_rate := 0.75 if bool(active_modifiers.get("sprint_fatigue", false)) else 0.34
		stamina = maxf(stamina - delta * drain_rate, 0.0)
		stamina_regen_delay = 0.65
		if stamina <= 0.01:
			exhausted = true
			pant_timer = 0.08
	else:
		if stamina_regen_delay > 0.0:
			stamina_regen_delay = maxf(stamina_regen_delay - delta, 0.0)
		else:
			var rec_rate := 0.12 if exhausted else 0.22
			stamina = minf(stamina + delta * rec_rate, 1.0)
		if exhausted and stamina >= 0.35:
			exhausted = false

	if exhausted:
		pant_timer -= delta
		if pant_timer <= 0.0:
			pant_timer = 0.44
			audio.play_pant(pant_inhale)
			pant_inhale = not pant_inhale

	var move_roll := -inp.x * 0.014 if settings.head_bob_enabled else 0.0
	cam_roll = lerpf(cam_roll, move_roll, 1.0 - exp(-10.0 * delta))

	var speed := 3.7
	if wants_sprint:
		speed = 8.45 if boosted else 6.2
	elif exhausted:
		speed = 2.8
	if is_shaking_gummy:
		speed *= 0.5
	if adm_on:
		speed *= admin.speed_mult
	var dir := player_body.transform.basis * Vector3(inp.x, 0.0, inp.y)

	var knocked_back := breach_knockback_t > 0.0
	if knocked_back:
		breach_knockback_t = maxf(breach_knockback_t - delta, 0.0)
		var kb_drag := 1.15 if not player_body.is_on_floor() else 4.2
		player_body.velocity.x = lerpf(player_body.velocity.x, 0.0, minf(delta * kb_drag, 1.0))
		player_body.velocity.z = lerpf(player_body.velocity.z, 0.0, minf(delta * kb_drag, 1.0))
		if not player_body.is_on_floor() or player_body.velocity.y > 0.0:
			player_body.velocity.y -= 18.0 * delta
		else:
			if breach_land_dip < 0.05 and breach_knockback_t > 0.15:
				breach_land_dip = 0.58
				shake_amount = maxf(shake_amount, 0.24)
			player_body.velocity.y = 0.0
	else:
		var accel_factor := 15.0 if moving else 22.0
		if bool(active_modifiers.get("wet_floor", false)):
			accel_factor = 1.65
		var response := 1.0 - exp(-accel_factor * delta)
		player_body.velocity.x = lerpf(player_body.velocity.x, dir.x * speed, response)
		player_body.velocity.z = lerpf(player_body.velocity.z, dir.z * speed, response)
		if not player_body.is_on_floor():
			player_body.velocity.y -= 18.0 * delta
		else:
			player_body.velocity.y = 0.0

	breach_land_dip = lerpf(breach_land_dip, 0.0, clampf(1.0 - exp(-5.5 * delta), 0.0, 1.0))
	player_body.move_and_slide()

	var travel := player_body.get_position_delta()
	var ground_distance := Vector2(travel.x, travel.z).length()
	if player_body.is_on_floor() and not knocked_back and ground_distance > delta * 0.25:
		gait_strength = smoothstep(0.25, 3.7, ground_distance / delta)
		var step_length := 2.0 if wants_sprint else 1.7
		var next_phase := bob_phase + ground_distance * PI / step_length
		if floori(next_phase / PI) > floori(bob_phase / PI):
			audio.play_step(wants_sprint, _detect_floor_surface(), gait_strength)
		bob_phase = fposmod(next_phase, TAU)
	elif gait_strength < 0.03:
		bob_phase = PI * 0.62

	shake_amount = maxf(shake_amount - delta * 0.14, 0.0)
	var shake_off := Vector3(
		rng.randf_range(-shake_amount, shake_amount),
		rng.randf_range(-shake_amount, shake_amount),
		0.0
	)
	var bob_y := -absf(sin(bob_phase)) * 0.024 * gait_strength if settings.head_bob_enabled else 0.0
	var breath_bob := sin(float(Time.get_ticks_msec()) * 0.0055) * 0.012 if exhausted and settings.head_bob_enabled else 0.0
	if locker_transition_t >= 1.0:
		movement_camera_offset = Vector3(0.0, -breach_land_dip + bob_y + breath_bob, 0.0) + shake_off * 0.60

	room_mgr.update_player_current_room(player_body.position, settings.room_vis_radius)


func _detect_floor_surface() -> String:
	for i in range(player_body.get_slide_collision_count()):
		var kc := player_body.get_slide_collision(i)
		if kc != null and kc.get_normal().y > 0.5:
			var col := kc.get_collider()
			if col != null and col.has_meta("floor_surface"):
				return String(col.get_meta("floor_surface"))
	var space_state := player_body.get_world_3d().direct_space_state
	if space_state != null:
		var p := player_body.global_position
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.35, 0), p - Vector3(0, 0.55, 0), 0xFFFFFFFF, [player_body.get_rid()])
		var hit := space_state.intersect_ray(q)
		if not hit.is_empty():
			var c: Object = hit.get("collider")
			if c != null and c.has_meta("floor_surface"):
				return String(c.get_meta("floor_surface"))
	return "carpet"


var is_spectating_mode := false

func set_spectating(spectating: bool) -> void:
	is_spectating_mode = spectating
	if spectating:
		injection_time = 0.0
		if injection_model != null:
			injection_model.hide()
		_cancel_flashlight_reload()
		if vm_holder != null:
			vm_holder.visible = false
		if anim_hand != null:
			anim_hand.visible = false
		if cover_hand != null:
			cover_hand.visible = false
		if held_battery != null:
			held_battery.visible = false
		door_hand_timer = 0.0
		pickup_hand_timer = 0.0
		battery_inspect_timer = 0.0
		is_covering_gummy = false
		cover_hand_blend = 0.0
	elif vm_holder != null:
		vm_holder.visible = true


func process_camera_and_viewmodel(delta: float, lock_mask: ColorRect, a075_threat: bool = false) -> void:
	if is_spectating_mode:
		if vm_holder != null:
			vm_holder.visible = false
		if anim_hand != null:
			anim_hand.visible = false
		if cover_hand != null:
			cover_hand.visible = false
		if held_battery != null:
			held_battery.visible = false
		return

	if revive_heartbeat_timer > 0.0:
		revive_heartbeat_timer = maxf(revive_heartbeat_timer - delta, 0.0)
		revive_beat_accum += delta
		var beat_cycle := 0.68
		var beat_idx := int(revive_beat_accum / beat_cycle)
		var beat_t := fmod(revive_beat_accum, beat_cycle)
		if beat_idx != revive_last_beat_idx:
			revive_last_beat_idx = beat_idx
			if audio != null:
				audio.play_heartbeat(lerpf(-1.0, 5.0, revive_heartbeat_timer / 2.4))
			if game != null and is_instance_valid(game):
				var um = game.get("ui_mgr")
				if um != null:
					um.call("pulse_damage", 0.50 * (revive_heartbeat_timer / 2.4))
		var pulse := 0.0
		if beat_t < 0.12:
			pulse = sin((beat_t / 0.12) * PI) * 0.10
		elif beat_t > 0.15 and beat_t < 0.25:
			pulse = sin(((beat_t - 0.15) / 0.10) * PI) * 0.06
		var weight := clampf(revive_heartbeat_timer / 2.4, 0.0, 1.0)
		revive_cam_offset.y = pulse * 0.85 * weight
		revive_cam_rot.x = -pulse * 0.75 * weight
		revive_cam_rot.z = pulse * 0.35 * weight
	else:
		revive_cam_offset = Vector3.ZERO
		revive_cam_rot = Vector3.ZERO

	var exiting_locker := not is_hiding and not locker_transition_entering and locker_transition_t < 1.0
	var look_alpha := 1.0 - exp(-18.0 * delta)
	if not exiting_locker:
		yaw = lerpf(yaw, target_yaw, look_alpha)
	pitch = lerpf(pitch, target_pitch, look_alpha)
	hide_yaw_offset = lerpf(hide_yaw_offset, target_hide_yaw, look_alpha)
	hide_pitch_offset = lerpf(hide_pitch_offset, target_hide_pitch, look_alpha)

	var target_fov := (settings.base_fov - 9.0) if is_hiding else settings.base_fov
	if not is_hiding and settings.head_bob_enabled:
		var hspd := Vector2(player_body.velocity.x, player_body.velocity.z).length()
		if hspd > 4.6:
			target_fov = settings.base_fov + 3.0
	fov = lerpf(fov, target_fov, 1.0 - exp(-10.0 * delta))
	cam.fov = fov

	if locker_transition_t < 1.0:
		var dur := maxf(locker_transition_duration, 0.05)
		locker_transition_t = minf(locker_transition_t + delta / dur, 1.0)

	if is_action_locked():
		mobile_gummy_held = false

	# Holding RMB with Gummy Shakerlight [2] during A-075 (or holding F anytime) covers the lens with the left hand!
	var rmb_active := mobile_gummy_held or (rmb_held and not settings.mobile_controls_enabled)
	var wants_cover := (not is_action_locked()) and (not is_hiding) and active_tool == 1 and has_gummy and ((a075_threat and rmb_active) or Input.is_key_pressed(KEY_F))
	is_covering_gummy = wants_cover
	cover_hand_blend = lerpf(cover_hand_blend, 1.0 if is_covering_gummy else 0.0, clampf(1.0 - exp(-16.0 * delta), 0.0, 1.0))

	if cover_hand != null:
		var in_playing_state := (game == null or int(game.get("state")) == 0)
		cover_hand.visible = (cover_hand_blend > 0.02) and (not is_hiding) and in_playing_state
		if cover_hand.visible:
			var cb := ease(cover_hand_blend, 0.35)
			cover_hand.position = Vector3(-0.34, -0.44, -0.14).lerp(Vector3(0.18, -0.17, -0.46), cb)
			cover_hand.rotation = Vector3(-0.35, 0.25, 0.55).lerp(Vector3(0.10, -0.34, -0.12), cb)

	var shaking_gummy := (not is_action_locked()) and (not is_covering_gummy) and rmb_active and active_tool == 1 and has_gummy
	is_shaking_gummy = shaking_gummy
	if shaking_gummy:
		light_on = true
		gummy_battery = minf(gummy_battery + delta * 26.7, 100.0)
		gummy_pump_phase += delta * 15.0
		vm_shake_time = 0.14
		gummy_hold_accum += delta
		if gummy_hold_accum >= 0.36:
			gummy_hold_accum -= 0.36
			audio.play_gummy_shake()
	else:
		gummy_hold_accum = 0.0

	if is_hiding:
		if locker_transition_t < 1.0:
			var prev_t := maxf(locker_transition_t - delta / maxf(locker_transition_duration, 0.05), 0.0)
			if locker_transition_t >= 0.72 and prev_t < 0.72 and active_tool == 0:
				light_on = false
		if vm_holder != null:
			vm_holder.visible = (locker_transition_t >= 0.94 and (light_on or shaking_gummy))
			if vm_holder.visible:
				vm_std.visible = (active_tool == 0)
				vm_gummy.visible = (active_tool == 1)
				vm_holder.position = Vector3(0.18, -0.19, -0.28)
				_update_gummy_pump(delta, shaking_gummy)
		var t_ease := ease(locker_transition_t, 0.26)
		var base_yaw := atan2(-locker_fwd.x, -locker_fwd.z)
		player_body.global_position = locker_eye - Vector3(0.0, hiding_eye_local_y, 0.0)
		if locker_transition_t < 1.0 and hiding_kind != "under_desk":
			var turn_p := ease(clampf((locker_transition_t - 0.26) / 0.58, 0.0, 1.0), -2.0)
			player_body.rotation.y = lerp_angle(locker_enter_from_yaw, base_yaw + hide_yaw_offset, turn_p)
		else:
			player_body.rotation.y = lerp_angle(player_body.rotation.y, base_yaw + hide_yaw_offset, clampf(1.0 - exp(-14.0 * delta) + t_ease * 0.25, 0.0, 1.0))
		yaw = player_body.rotation.y
		target_yaw = yaw
		cam.rotation.x = lerpf(cam.rotation.x, hide_pitch_offset, 1.0 - exp(-16.0 * delta))
		var crawl_roll := sin(locker_transition_t * PI) * (0.07 if hiding_kind == "under_desk" else 0.03) if locker_transition_t < 1.0 else 0.0
		cam.rotation.z = lerpf(cam.rotation.z, crawl_roll, 1.0 - exp(-12.0 * delta))
		var max_mask := 0.0 if hiding_door_lifted else (0.20 if hiding_kind == "under_desk" else 0.36)
		shake_amount = maxf(shake_amount - delta * 0.14, 0.0)
		var hide_shake := Vector3(
			randf_range(-shake_amount, shake_amount),
			randf_range(-shake_amount, shake_amount),
			0.0
		) if shake_amount > 0.001 else Vector3.ZERO
		if locker_transition_t < 1.0:
			if hiding_kind == "under_desk":
				var t_xz := ease(locker_transition_t, 0.32)
				var t_y := ease(locker_transition_t, 0.55)
				cam.global_position = Vector3(
					lerpf(locker_cam_from.x, locker_eye.x, t_xz),
					lerpf(locker_cam_from.y, locker_eye.y, t_y),
					lerpf(locker_cam_from.z, locker_eye.z, t_xz)
				) + hide_shake
			else:
				var move_p := smoothstep(0.28, 0.90, locker_transition_t)
				cam.global_position = locker_cam_from.lerp(locker_eye, move_p) + hide_shake
			if lock_mask != null:
				lock_mask.color = Color(0.0, 0.0, 0.0, lerpf(0.0, max_mask, t_ease))
				lock_mask.visible = (lock_mask.color.a > 0.004)
		else:
			cam.global_position = locker_eye + hide_shake
			if lock_mask != null:
				var cur_a := lerpf(lock_mask.color.a, max_mask, clampf(1.0 - exp(-9.0 * delta), 0.0, 1.0))
				lock_mask.color = Color(0.0, 0.0, 0.0, cur_a)
				lock_mask.visible = (cur_a > 0.004)
	else:
		if exiting_locker:
			target_yaw = locker_exit_to_yaw
			yaw = target_yaw
			if locker_transition_t < 1.0:
				var exit_turn_p := ease(locker_transition_t, -1.8)
				yaw = lerp_angle(locker_exit_from_yaw, target_yaw, exit_turn_p)
		apply_camera_rotation()
		var fl_lag_x := clampf((target_pitch - pitch) * 0.45, -0.14, 0.14)
		var fl_lag_y := clampf((target_yaw - yaw) * 0.45, -0.18, 0.18)
		flashlight.rotation.x = lerpf(flashlight.rotation.x, fl_lag_x, 1.0 - exp(-14.0 * delta))
		flashlight.rotation.y = lerpf(flashlight.rotation.y, fl_lag_y, 1.0 - exp(-14.0 * delta))

		# Natural subtle camera roll when strafing/turning
		var strafe_dot := player_body.velocity.dot(cam.global_transform.basis.x)
		var strafe_tilt := clampf(-strafe_dot * 0.0035, -0.025, 0.025) if settings.head_bob_enabled else 0.0
		cam.rotation.z = lerpf(cam.rotation.z, strafe_tilt, 1.0 - exp(-10.0 * delta))

		if door_hand_timer > 0.0:
			door_hand_timer = maxf(door_hand_timer - delta, 0.0)
		if pickup_hand_timer > 0.0:
			pickup_hand_timer = maxf(pickup_hand_timer - delta, 0.0)
		if vm_equip_t < 1.0:
			vm_equip_t = minf(vm_equip_t + delta / 0.24, 1.0)
		if vm_click_jolt > 0.0:
			vm_click_jolt = maxf(vm_click_jolt - delta * 6.5, 0.0)
		if damage_kick > 0.0:
			damage_kick = maxf(damage_kick - delta * 1.4, 0.0)

		_process_fp_hand(delta)

		if vm_holder != null:
			vm_holder.visible = true
			vm_std.visible = (active_tool == 0)
			vm_gummy.visible = (active_tool == 1)
			var t_sec_vm := float(Time.get_ticks_msec()) * 0.001
			var bob_amp := gait_strength if settings.head_bob_enabled else 0.0
			var sprint_amt := 1.0 if is_sprinting else 0.0
			var bx := sin(bob_phase) * (0.017 if is_sprinting else 0.011) * bob_amp + sin(t_sec_vm * 1.4) * 0.003
			var by := absf(sin(bob_phase)) * (-0.022 if is_sprinting else -0.014) * bob_amp + cos(t_sec_vm * 1.8) * 0.003
			var equip_dip := (1.0 - ease(vm_equip_t, 0.35)) * -0.22
			var click_kick := sin(vm_click_jolt * PI) * 0.018
			var dip_y := equip_dip
			if battery_inspect_timer > 0.0 or pickup_hand_timer > 0.0:
				dip_y -= 0.14
			elif door_hand_timer > 0.0:
				dip_y -= 0.045
			var cov_x := -0.05 * cover_hand_blend
			var cov_y := 0.03 * cover_hand_blend
			vm_holder.position = vm_holder.position.lerp(Vector3(0.24 + bx + cov_x - 0.015 * sprint_amt, -0.21 + by + dip_y + cov_y - 0.012 * click_kick, -0.34 + 0.02 * click_kick), 1.0 - exp(-15.0 * delta))
			vm_holder.rotation.x = lerpf(vm_holder.rotation.x, fl_lag_x * 0.75 + 0.08 * cover_hand_blend - 0.10 * sprint_amt - 0.14 * click_kick + equip_dip * 2.4, 1.0 - exp(-15.0 * delta))
			vm_holder.rotation.y = lerpf(vm_holder.rotation.y, fl_lag_y * 0.75 + 0.16 * cover_hand_blend + 0.08 * sprint_amt, 1.0 - exp(-15.0 * delta))
			vm_holder.rotation.z = lerpf(vm_holder.rotation.z, -0.08 * sprint_amt + sin(bob_phase) * 0.025 * bob_amp, 1.0 - exp(-14.0 * delta))
			_update_gummy_pump(delta, shaking_gummy)

		if locker_transition_t < 1.0:
			var t_out := smoothstep(0.13, 0.98, locker_transition_t)
			var tgt_pos := player_body.global_position + Vector3(0.0, 1.48, 0.0)
			cam.global_position = locker_cam_from.lerp(tgt_pos, t_out)
			cam.rotation.z = lerpf(cam.rotation.z, sin(locker_transition_t * PI) * (-0.05 if locker_exit_face_locker else 0.03), 1.0 - exp(-14.0 * delta))
			if lock_mask != null:
				lock_mask.color = Color(0.0, 0.0, 0.0, lerpf(0.32, 0.0, t_out))
				lock_mask.visible = (lock_mask.color.a > 0.004)
		elif lock_mask != null:
			lock_mask.color = Color(0.0, 0.0, 0.0, 0.0)
			lock_mask.visible = false
		if reload_elapsed >= 0.0:
			_animate_flashlight_reload(delta)

	if is_hiding or exiting_locker:
		_pose_locker_reach()
	_pose_injection()
	_sync_flashlight_emitter()


func _sync_flashlight_emitter() -> void:
	var emitter := vm_std_bulb if active_tool == 0 else vm_gummy_bulb
	if emitter == null:
		return
	flashlight.global_transform = emitter.global_transform.orthonormalized()
	flashlight.position -= flashlight.basis.z * 0.012


func _pose_locker_reach() -> void:
	if not is_instance_valid(locker_reach_pivot) or hiding_door_lifted:
		anim_hand.hide()
		return
	var t := locker_transition_t * locker_transition_duration
	var reach_time := 0.13 if locker_transition_entering else 0.09
	var open_time := 0.18 if not locker_transition_entering and locker_exit_face_locker else 0.23
	var close_start := 0.68 if locker_transition_entering else (0.42 if locker_exit_face_locker else 0.62)
	var open_angle := -PI * (0.62 if not locker_transition_entering and locker_exit_face_locker else 0.64)
	var close_angle := -0.05 if locker_transition_entering else 0.0
	var open_progress := smoothstep(reach_time, reach_time + open_time, t)
	var close_progress := smoothstep(close_start, locker_transition_duration, t)
	locker_reach_pivot.rotation.y = lerpf(lerpf(locker_door_start_angle, open_angle, open_progress), close_angle, close_progress)
	if locker_transition_t >= 1.0:
		locker_reach_pivot = null
		anim_hand.hide()
		return
	var reach := smoothstep(0.0, reach_time, t)
	reach *= 1.0 - smoothstep(0.33, 0.55, t)
	var handle := locker_reach_pivot.to_global(Vector3(0.72, 1.05, 0.061 if locker_transition_entering else -0.044))
	var palm := cam.to_local(handle)
	if reach <= 0.015 or palm.z >= -0.08:
		anim_hand.hide()
		return
	_pose_left_reach(Vector3(-0.25, -0.34, -0.22).lerp(palm, reach))


func _pose_left_reach(palm: Vector3) -> void:
	var shoulder := Vector3(-0.25, -0.26, 0.10)
	var model_shoulder := Vector3(-0.30, -0.24, 0.24)
	var model_tip := Vector3(-0.009, 0.008, -0.511)
	var source := Basis.looking_at(model_tip - model_shoulder)
	var direction := palm - shoulder
	var stretch := Basis.from_scale(Vector3(1.0, 1.0, direction.length() / model_tip.distance_to(model_shoulder)))
	var pose := Basis.looking_at(direction) * stretch * source.transposed()
	anim_hand.transform = Transform3D(pose, shoulder - pose * model_shoulder)
	anim_hand.show()
	interaction_hand_model.hide()
	door_hand_model.show()


func _update_gummy_pump(delta: float, shaking_gummy: bool) -> void:
	if vm_shake_time > 0.0 or shaking_gummy:
		if not shaking_gummy:
			vm_shake_time = maxf(vm_shake_time - delta, 0.0)
			gummy_pump_phase += delta * 15.0
		var pump := sin(gummy_pump_phase)
		vm_gummy.position = vm_gummy.position.lerp(Vector3(0.0, pump * 0.085, -0.012 * cos(gummy_pump_phase)), 1.0 - exp(-22.0 * delta))
		vm_gummy.rotation = vm_gummy.rotation.lerp(Vector3(pump * 0.24, 0.0, 0.0), 1.0 - exp(-22.0 * delta))
	else:
		vm_gummy.position = vm_gummy.position.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))
		vm_gummy.rotation = vm_gummy.rotation.lerp(Vector3.ZERO, 1.0 - exp(-16.0 * delta))


func _show_left_reach(mirror_battery: bool = false) -> void:
	interaction_hand_model.hide()
	door_hand_model.show()
	anim_hand.position.x *= -1.0
	anim_hand.rotation.y *= -1.0
	anim_hand.rotation.z *= -1.0
	if mirror_battery:
		held_battery.position.x = -absf(held_battery.position.x)


func _process_fp_hand(delta: float) -> void:
	if anim_hand == null:
		return
	anim_hand.scale = Vector3.ONE
	held_battery.position.x = absf(held_battery.position.x)
	interaction_hand_model.show()
	door_hand_model.hide()
	if door_hand_timer > 0.0:
		anim_hand.visible = true
		var pd := 1.0 - clampf(door_hand_timer / 0.25, 0.0, 1.0)
		var reach_mul := 1.32 if door_hand_slam else 1.0
		if pd < 0.45:
			var rp_d := ease(pd / 0.45, 0.4)
			anim_hand.position = Vector3(0.32, -0.28, 0.02).lerp(Vector3(-0.04, -0.12, -0.24 * reach_mul), rp_d)
			anim_hand.rotation = Vector3(0.06 * rp_d, 0.24 * rp_d * reach_mul, -0.14 * rp_d)
		else:
			var sp_d := (pd - 0.45) / 0.55
			var push_arc := sin(sp_d * PI * 0.5)
			anim_hand.position = Vector3(-0.04, -0.12, -0.24 * reach_mul).lerp(Vector3(0.34, -0.30, 0.02), sp_d) + Vector3(0.18 * push_arc * reach_mul, 0.03 * push_arc, -0.08 * push_arc)
			anim_hand.rotation = Vector3(0.04, lerpf(0.24 * reach_mul, -0.45 * reach_mul, sp_d), -0.12 * (1.0 - sp_d))
		_show_left_reach()
	elif pickup_hand_timer > 0.0:
		anim_hand.visible = true
		if held_battery != null:
			held_battery.visible = false
		var pp := 1.0 - clampf(pickup_hand_timer / 0.28, 0.0, 1.0)
		var grab_arc := sin(pp * PI)
		anim_hand.position = Vector3(0.30, -0.32, 0.02).lerp(Vector3(0.06, -0.14, -0.26), grab_arc)
		anim_hand.rotation = Vector3(-0.18 * grab_arc, 0.22 * grab_arc, -0.16 * grab_arc)
	elif battery_inspect_timer > 0.0:
		battery_inspect_timer = maxf(battery_inspect_timer - delta, 0.0)
		anim_hand.visible = true
		if held_battery != null:
			held_battery.visible = true
		var prog := 2.0 - battery_inspect_timer
		if prog < 0.6:
			var t1 := ease(prog / 0.6, 0.4)
			anim_hand.position = Vector3(0.28, -0.36, -0.05).lerp(Vector3(0.11, -0.03, -0.25), t1)
			anim_hand.rotation = Vector3(-0.12, 0.22, 0.28).lerp(Vector3(0.26, -0.14, -0.18), t1)
		elif prog < 1.4:
			var t2 := (prog - 0.6) / 0.8
			var bob := sin(t2 * PI * 2.0) * 0.015
			anim_hand.position = Vector3(0.11, -0.03 + bob, -0.25)
			anim_hand.rotation = Vector3(0.26 + bob * 0.5, -0.14, -0.18)
		else:
			var t3 := ease((prog - 1.4) / 0.6, 1.8)
			anim_hand.position = Vector3(0.11, -0.03, -0.25).lerp(Vector3(0.32, -0.44, 0.02), t3)
			anim_hand.rotation = Vector3(0.26, -0.14, -0.18).lerp(Vector3(-0.15, 0.32, 0.12), t3)
		_show_left_reach(true)
		if battery_inspect_timer <= 0.0:
			if held_battery != null:
				held_battery.visible = false
			anim_hand.visible = false
	else:
		if held_battery != null:
			held_battery.visible = false
		anim_hand.visible = false
