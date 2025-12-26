extends Node

signal state_received(state_data)
signal connection_established
signal connection_closed

var socket = WebSocketPeer.new()
var connected = false
var server_url = "ws://127.0.0.1:8080"

func _ready():
	connect_to_server()

func connect_to_server():
	print("Connecting to simulation server at ", server_url)
	# Set larger buffer size to handle many agents (1MB)
	socket.inbound_buffer_size = 1024 * 1024
	socket.outbound_buffer_size = 1024 * 1024
	var err = socket.connect_to_url(server_url)

	if err != OK:
		print("Error connecting to server: ", err)
		# Retry after 2 seconds
		await get_tree().create_timer(2.0).timeout
		connect_to_server()

func _process(_delta):
	socket.poll()

	var state = socket.get_ready_state()

	# Debug: print state every 60 frames (~1 second)
	if Engine.get_frames_drawn() % 60 == 0:
		print("WebSocket state: ", state)

	if state == WebSocketPeer.STATE_OPEN:
		if not connected:
			connected = true
			print("Connected to simulation server!")
			connection_established.emit()

		# Receive all available messages
		while socket.get_available_packet_count():
			var packet = socket.get_packet()
			var json_string = packet.get_string_from_utf8()

			var json = JSON.new()
			var parse_result = json.parse(json_string)

			if parse_result == OK:
				var data = json.data
				state_received.emit(data)
			else:
				print("JSON parse error: ", json.get_error_message())

	elif state == WebSocketPeer.STATE_CLOSING:
		pass

	elif state == WebSocketPeer.STATE_CLOSED:
		if connected:
			var code = socket.get_close_code()
			var reason = socket.get_close_reason()
			print("WebSocket closed with code: %d, reason: %s" % [code, reason])
			connected = false
			connection_closed.emit()

			# Try to reconnect
			await get_tree().create_timer(2.0).timeout
			connect_to_server()

func send_message(message: Dictionary):
	if connected:
		var json_string = JSON.stringify(message)
		socket.send_text(json_string)

func select_agent(agent_id: String):
	send_message({
		"type": "select_agent",
		"agent_id": agent_id
	})

func send_control(action: String):
	send_message({
		"type": "control",
		"action": action
	})

func _exit_tree():
	socket.close()
