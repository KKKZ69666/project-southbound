class_name LANSessionManager
extends RefCounted
## Local Wi-Fi / LAN address helper, input validator, and session state tracker.
## Purely local-network focused: requires zero cloud services or public internet.

enum SessionRole {
	OFFLINE,
	HOST,
	CLIENT,
	DEDICATED_SERVER,
}

enum ConnectionState {
	DISCONNECTED,
	CONNECTING,
	CONNECTED,
	ERROR,
}

var role: SessionRole = SessionRole.OFFLINE
var state: ConnectionState = ConnectionState.DISCONNECTED
var server_ip: String = "127.0.0.1"
var port: int = NetworkConfig.DEFAULT_PORT
var max_players: int = NetworkConfig.DEFAULT_MAX_PLAYERS
var last_error: String = ""
var local_display_name: String = "RyuDX"

static func get_local_lan_ip() -> String:
	var best_ip := "127.0.0.1"
	for addr in IP.get_local_addresses():
		# Filter IPv4 private LAN ranges (192.168.x.x, 10.x.x.x, 172.16-31.x.x)
		if addr.contains(":") or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			return addr
		best_ip = addr
	return best_ip

static func validate_join_target(ip_str: String, port_val: int) -> String:
	var clean := ip_str.strip_edges()
	if clean == "":
		return "Please enter the Host's LAN IP address (e.g. 192.168.1.10)."
	if not NetworkConfig.is_valid_ipv4(clean):
		return "Invalid IPv4 address: '%s'." % clean
	if not NetworkConfig.is_valid_port(port_val):
		return "Port must be between %d and %d." % [NetworkConfig.MIN_PORT, NetworkConfig.MAX_PORT]
	return ""

func get_status_text() -> String:
	match role:
		SessionRole.OFFLINE:
			return "Offline (Singleplayer)"
		SessionRole.HOST:
			return "Hosting LAN (%s:%d)" % [get_local_lan_ip(), port]
		SessionRole.DEDICATED_SERVER:
			return "Dedicated Server (:%d)" % port
		SessionRole.CLIENT:
			match state:
				ConnectionState.CONNECTING:
					return "Connecting to %s:%d..." % [server_ip, port]
				ConnectionState.CONNECTED:
					return "Connected to %s:%d" % [server_ip, port]
				ConnectionState.ERROR:
					return "Error: %s" % last_error
				_:
					return "Disconnected"
	return "Offline"
