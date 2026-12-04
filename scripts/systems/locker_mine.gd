extends Node3D

const FUSE := 2.0
const DEBRIS_TIME := 3.8

var room_index: int
var locker_index: int
var exploded := false
var _fuse := 0.0
var _debris_age := 0.0
var _hit_player := false
var _tick: AudioStreamPlayer3D
var _pivot: Node3D
var _door_motion: Tween
var _fragments: Array[Dictionary] = []


func arm(room: RoomScene, index: int, pivot: Node3D) -> void:
	room_index = room.index
	locker_index = index
	_pivot = pivot
	_tick = _sound("res://assets/sound/occupied/mine_tick.wav", -32.0, 3.2, 0.55)
	_tick.finished.connect(_tick.play)
	_door_motion = create_tween().set_trans(Tween.TRANS_SINE)
	_door_motion.tween_property(pivot, "rotation:y", -0.07, 0.29)
	_door_motion.tween_interval(0.13)
	_door_motion.tween_property(pivot, "rotation:y", 0.0, 0.22)


func update_fuse(delta: float, has_player: bool) -> bool:
	_fuse = _fuse + delta if has_player else 0.0
	return _fuse >= FUSE


func explode(local_inside: bool) -> void:
	exploded = true
	_hit_player = local_inside
	_tick.stop()
	_stop_peek()
	_sound("res://assets/sound/occupied/mine_blast.mp3", -5.0, 26.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.36, 0.38, 0.37)
	material.metallic = 0.40
	material.roughness = 0.62
	var scatter := RandomNumberGenerator.new()
	scatter.seed = room_index * 331 + locker_index
	for i in range(13):
		var panel := MeshInstance3D.new()
		var shape := BoxMesh.new()
		shape.size = Vector3(scatter.randf_range(0.23, 0.48), scatter.randf_range(0.23, 0.68), 0.034)
		panel.mesh = shape
		panel.material_override = material
		add_child(panel)
		panel.position = Vector3(scatter.randf_range(-0.31, 0.31), 0.40 + float(i % 5) * 0.33, 0.44)
		panel.rotation = Vector3(scatter.randf(), scatter.randf(), scatter.randf())
		var angle := TAU * float(i) / 13.0
		var direction := global_basis * Vector3(sin(angle), 0.0, cos(angle) + 0.38)
		_fragments.append({
			"mesh": panel,
			"velocity": direction.normalized() * scatter.randf_range(5.5, 11.0) + Vector3.UP * scatter.randf_range(2.0, 5.0),
			"spin": Vector3(scatter.randf_range(-8.0, 8.0), scatter.randf_range(-7.0, 7.0), scatter.randf_range(-9.0, 9.0)),
		})


func update_fragments(delta: float, player: CharacterBody3D, can_hit: bool) -> Vector3:
	_debris_age += delta
	if _debris_age >= DEBRIS_TIME:
		queue_free()
		return Vector3.ZERO
	var knock := Vector3.ZERO
	var chest := player.global_position + Vector3.UP * 0.94
	var space := get_world_3d().direct_space_state
	for fragment in _fragments:
		var panel := fragment["mesh"] as MeshInstance3D
		var velocity: Vector3 = fragment["velocity"]
		if velocity.is_zero_approx():
			continue
		var start := panel.global_position
		var finish := start + velocity * delta
		var ray := PhysicsRayQueryParameters3D.create(start, finish, 1, [player.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			finish = hit["position"]
		if can_hit and not _hit_player and _debris_age < 1.15 and velocity.length_squared() > 14.0:
			var closest := Geometry3D.get_closest_point_to_segment(chest, start, finish)
			if chest.distance_squared_to(closest) < 0.22:
				_hit_player = true
				knock = velocity.normalized() * 4.0 + Vector3.UP * 1.3
		panel.global_position = finish
		var spin: Vector3 = fragment["spin"]
		panel.rotation += spin * delta
		fragment["velocity"] = velocity + Vector3.DOWN * 12.0 * delta if hit.is_empty() else Vector3.ZERO
	return knock


func close() -> void:
	if not exploded:
		_stop_peek()
	_tick.stop()
	hide()
	queue_free()


func _stop_peek() -> void:
	if _door_motion != null:
		_door_motion.kill()
	if is_instance_valid(_pivot):
		_pivot.rotation.y = 0.0


func _sound(path: String, gain: float, distance_limit: float, unit_distance: float = 2.5) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.bus = &"Entities"
	source.stream = load(path) as AudioStream
	source.volume_db = gain
	source.unit_size = unit_distance
	source.max_distance = distance_limit
	source.position = Vector3(0.0, 1.12, 0.29)
	add_child(source)
	source.play()
	return source
