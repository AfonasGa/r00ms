extends Node

const HOLD_TIME := 0.42
const OFFER_TIME := 3.0
const REACH := 2.0

var game
var held_slot := -1
var held_time := 0.0
var hold_consumed := false
var outgoing: Dictionary = {}
var incoming: Dictionary = {}
var offers: Dictionary = {}
var sequence := 0
var reserved_slot := -1


func local_key() -> String:
	if game.net.mode == "steam":
		return "steam_%d" % game.net.steam_id
	return "enet_%d" % game.get_multiplayer().get_unique_id()


func reset() -> void:
	held_slot = -1
	reserved_slot = -1
	outgoing.clear()
	incoming.clear()
	offers.clear()


func press(index: int) -> void:
	if held_slot >= 0 or game.state != 0:
		return
	held_slot = index
	held_time = 0.0
	hold_consumed = false


func release(index: int, canceled: bool = false) -> void:
	if held_slot != index:
		return
	held_slot = -1
	if not canceled and not hold_consumed:
		game.ui_mgr.use_inventory(index)


func locked(index: int) -> bool:
	return outgoing.get("slot", -1) == index


func _participant(key: String) -> Node3D:
	if key == local_key():
		return game.player_body if game.state == 0 else null
	var player: Dictionary = game.avatar_mgr.remote_players.get(key, {})
	if player.is_empty() or bool(player.get("dead", false)):
		return null
	return player.get("node") as Node3D


func _near(sender: String, receiver: String) -> bool:
	var a := _participant(sender)
	var b := _participant(receiver)
	return is_instance_valid(a) and is_instance_valid(b) and a.global_position.distance_squared_to(b.global_position) <= REACH * REACH


func _target() -> String:
	var best := 0.9
	var target := ""
	for key: String in game.avatar_mgr.remote_players:
		if not _near(local_key(), key):
			continue
		var node := _participant(key)
		var offset := node.global_position + Vector3.UP * 1.25 - (game.cam as Camera3D).global_position
		var aim: float = -game.cam.global_basis.z.dot(offset.normalized())
		if aim > best:
			target = key
			best = aim
	return target


func tick(delta: float) -> void:
	if not game.net.is_online():
		outgoing.clear()
		incoming.clear()
		offers.clear()
	if held_slot >= 0 and not hold_consumed and game.net.is_online():
		held_time += delta
		if held_time >= HOLD_TIME:
			hold_consumed = true
			_offer(held_slot)
	for offer in [outgoing, incoming]:
		if not offer.is_empty() and not _valid(offer):
			offer.clear()
	if incoming.is_empty():
		reserved_slot = -1
	if game.net.is_host:
		for key in offers.keys():
			if not _valid(offers[key]):
				offers.erase(key)


func _valid(offer: Dictionary) -> bool:
	return Time.get_ticks_msec() < int(offer.get("deadline", 0)) and _near(offer["from"], offer["to"])


func _send(packet: Dictionary) -> void:
	packet["seed"] = game.room_mgr.world_seed
	game.net.broadcast_entity_event(packet)


func _offer(index: int) -> void:
	var target := _target()
	var item: String = game.player_ctrl.inventory[index]
	if target.is_empty() or item.is_empty() or not outgoing.is_empty() or game.player_ctrl.is_action_locked() or game.player_ctrl.is_hiding:
		return
	sequence += 1
	outgoing = {"k":"item_offer", "from":local_key(), "to":target, "slot":index, "item":item, "id":sequence, "seed":game.room_mgr.world_seed, "inventory":game.player_ctrl.inventory.duplicate(), "deadline":Time.get_ticks_msec() + int(OFFER_TIME * 1000)}
	game.player_ctrl.trigger_pickup_anim()
	if game.net.is_host:
		receive(outgoing.duplicate(), local_key(), true)
	else:
		_send(outgoing.duplicate())


func accept() -> bool:
	if incoming.is_empty() or not _valid(incoming):
		return false
	if reserved_slot >= 0:
		return true
	var index := -1
	for candidate in range(game.player_ctrl.inventory.size()):
		if candidate != game.terminal.pickup_slot and game.player_ctrl.inventory[candidate] == "":
			index = candidate
			break
	if index < 0:
		game.ui_mgr.show_toast(RoomsI18n.t("inventory_full"), 1.5)
		return true
	reserved_slot = index
	var packet := {"k":"item_accept", "from":incoming["from"], "id":incoming["id"], "slot":index, "inventory":game.player_ctrl.inventory.duplicate(), "seed":game.room_mgr.world_seed}
	if game.net.is_host:
		receive(packet, local_key(), true)
	else:
		_send(packet)
	return true


func receive(packet: Dictionary, sender: String, from_host: bool) -> void:
	var kind := String(packet.get("k", ""))
	if kind == "item_offer" and game.net.is_host:
		var receiver := String(packet.get("to", ""))
		var index := int(packet.get("slot", -1))
		if sender == receiver or not _near(sender, receiver) or index < 0 or index >= 3 or not packet.get("item") in RoomScene.CONSUMABLES:
			return
		var inventory: Variant = game.player_ctrl.inventory if sender == local_key() else packet.get("inventory")
		if not inventory is Array or inventory.size() != 3 or inventory[index] != packet["item"]:
			return
		if offers.has(sender) and _valid(offers[sender]):
			return
		var offer := {"k":"item_invite", "from":sender, "to":receiver, "id":int(packet.get("id", -1)), "slot":index, "item":packet["item"], "deadline":Time.get_ticks_msec() + int(OFFER_TIME * 1000)}
		offers[sender] = offer
		_send(offer.duplicate())
		receive(offer.duplicate(), local_key(), true)
	elif kind == "item_invite" and from_host and packet.get("to") == local_key():
		packet["deadline"] = Time.get_ticks_msec() + int(OFFER_TIME * 1000)
		incoming = packet
		game.ui_mgr.show_toast(RoomsI18n.t("item_transfer_offer", [RoomsI18n.t("item_" + String(packet["item"]))]), OFFER_TIME)
	elif kind == "item_accept" and game.net.is_host:
		var owner := String(packet.get("from", ""))
		var offer: Dictionary = offers.get(owner, {})
		if offer.is_empty() or not _valid(offer) or offer["to"] != sender or offer["id"] != packet.get("id"):
			return
		var index := int(packet.get("slot", -1))
		if index < 0 or index >= 3:
			return
		var inventory: Variant = game.player_ctrl.inventory if sender == local_key() else packet.get("inventory")
		if not inventory is Array or inventory.size() != 3 or inventory[index] != "":
			return
		offers.erase(owner)
		var result := offer.duplicate()
		result["k"] = "item_commit"
		result["dest_slot"] = index
		_send(result.duplicate())
		receive(result, local_key(), true)
	elif kind == "item_commit" and from_host:
		if packet.get("from") == local_key():
			var index := int(packet["slot"])
			if game.player_ctrl.inventory[index] == packet["item"]:
				game.player_ctrl.inventory[index] = ""
			outgoing.clear()
		elif packet.get("to") == local_key():
			var index := int(packet["dest_slot"])
			if game.player_ctrl.inventory[index] == "":
				game.player_ctrl.inventory[index] = packet["item"]
			reserved_slot = -1
			incoming.clear()
			game.audio.play_pickup()
		game.ui_mgr.refresh_inventory()
