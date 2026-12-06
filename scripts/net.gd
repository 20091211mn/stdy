extends Node
## الشبكة: استضافة/انضمام عبر ENet + اكتشاف الألعاب في الشبكة المحلية (Hotspot / Wi-Fi).

signal players_changed
signal connection_failed(reason: String)
signal hosts_changed

const PORT := 7777
const DISCOVERY_PORT := 7778
const MAX_PLAYERS := 4

var local_name := "لاعب"
var local_char := 0
## id -> {"name": String, "char": int}
var players := {}
var solo := false
## آخر سبب لانقطاع الاتصال، تعرضه القائمة الرئيسية عند العودة إليها
var last_error := ""
## ip -> {"name": String, "count": int, "time": float}
var found_hosts := {}
## الوقت المنقضي في المراحل السابقة (يُحمل من غرفة إلى التي بعدها)
var carried_time := 0.0

var _broadcast: PacketPeerUDP
var _listen: PacketPeerUDP
var _bc_timer := 0.0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)


func host_game(is_solo := false) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	solo = is_solo
	players = {1: {"name": local_name, "char": local_char}}
	if not solo:
		_broadcast = PacketPeerUDP.new()
		_broadcast.set_broadcast_enabled(true)
		_broadcast.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	players_changed.emit()
	return OK


func join_game(ip: String) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK


func leave() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = null
	players.clear()
	solo = false
	if _broadcast:
		_broadcast.close()
		_broadcast = null


func is_online() -> bool:
	var peer := multiplayer.multiplayer_peer
	return peer != null and not (peer is OfflineMultiplayerPeer) \
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or a.begins_with("172."):
			out.append(a)
	return out


# ------------------------------------------------------------ اكتشاف الألعاب

func start_discovery() -> void:
	stop_discovery()
	_listen = PacketPeerUDP.new()
	if _listen.bind(DISCOVERY_PORT) != OK:
		_listen = null


func stop_discovery() -> void:
	if _listen:
		_listen.close()
		_listen = null
	found_hosts.clear()


func _process(delta: float) -> void:
	if _broadcast and multiplayer.is_server():
		_bc_timer -= delta
		if _bc_timer <= 0.0:
			_bc_timer = 1.0
			var msg := JSON.stringify({"game": "stdy", "name": local_name, "count": players.size()})
			_broadcast.put_packet(msg.to_utf8_buffer())
	if _listen:
		var changed := false
		while _listen.get_available_packet_count() > 0:
			var pkt := _listen.get_packet()
			var ip := _listen.get_packet_ip()
			var data = JSON.parse_string(pkt.get_string_from_utf8())
			if data is Dictionary and data.get("game") == "stdy":
				found_hosts[ip] = {"name": str(data.get("name", "?")), "count": int(data.get("count", 1)),
					"time": Time.get_ticks_msec() / 1000.0}
				changed = true
		var now := Time.get_ticks_msec() / 1000.0
		for ip in found_hosts.keys():
			if now - float(found_hosts[ip]["time"]) > 4.0:
				found_hosts.erase(ip)
				changed = true
		if changed:
			hosts_changed.emit()


# ------------------------------------------------------------ أحداث الشبكة

func _on_connected() -> void:
	_register.rpc_id(1, local_name, local_char)


func _on_failed() -> void:
	leave()
	connection_failed.emit("تعذّر الاتصال بالمضيف. تأكدوا أن الجميع على نفس الشبكة وأن العنوان صحيح.")


func _on_server_lost() -> void:
	leave()
	last_error = "انقطع الاتصال بالمضيف."
	connection_failed.emit(last_error)
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_peer_connected(_id: int) -> void:
	pass


func _on_peer_disconnected(id: int) -> void:
	if players.has(id):
		players.erase(id)
		players_changed.emit()
		if multiplayer.is_server():
			_sync_players.rpc(players)


@rpc("any_peer", "reliable")
func _register(pname: String, pchar: int) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if get_tree().current_scene and get_tree().current_scene.name in ["Game", "Room2"]:
		_kick.rpc_id(id, "اللعبة بدأت بالفعل.")
		return
	# اختيار شخصية غير مستخدمة إن كانت مكررة
	var used := []
	for p in players.values():
		used.append(int(p["char"]))
	if pchar in used:
		for c in App.CHARACTERS.size():
			if not c in used:
				pchar = c
				break
	players[id] = {"name": pname.substr(0, 16), "char": pchar}
	_sync_players.rpc(players)
	players_changed.emit()


@rpc("authority", "reliable", "call_remote")
func _sync_players(all: Dictionary) -> void:
	players = all
	players_changed.emit()


@rpc("authority", "reliable")
func _kick(reason: String) -> void:
	leave()
	connection_failed.emit(reason)


func start_game() -> void:
	if not multiplayer.is_server():
		return
	if _broadcast:
		_broadcast.close()
		_broadcast = null
	_load_game.rpc()


@rpc("authority", "reliable", "call_local")
func _load_game() -> void:
	App.sfx("start", -1.0)
	get_tree().change_scene_to_file("res://scenes/game.tscn")


## المضيف: ينقل الجميع إلى المرحلة الثانية (المكتبة)
func goto_room2(elapsed: float) -> void:
	if not multiplayer.is_server():
		return
	_load_room2.rpc(elapsed)


@rpc("authority", "reliable", "call_local")
func _load_room2(elapsed: float) -> void:
	carried_time = elapsed
	get_tree().change_scene_to_file("res://scenes/room2.tscn")
