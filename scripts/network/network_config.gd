class_name NetworkConfig
extends RefCounted
## Central configuration constants & runtime-tunable parameters for MILESTONE 87
## Stage 3.3 Local Wi-Fi (ENet/UDP) Multiplayer.
## Designed for seamless future migration to a headless Linux dedicated server.

const DEFAULT_PORT: int = 7777
const MIN_PORT: int = 1024
const MAX_PORT: int = 65535

const DEFAULT_MAX_PLAYERS: int = 2
const ABSOLUTE_MAX_PLAYERS: int = 8

## Configurable snapshot replication rate (Hz). Default: 20 updates/sec.
const DEFAULT_SNAPSHOT_HZ: float = 20.0
const MIN_SNAPSHOT_HZ: float = 10.0
const MAX_SNAPSHOT_HZ: float = 30.0

## World time & weather sync heartbeat interval (seconds)
const WORLD_SYNC_INTERVAL_SEC: float = 5.0

## Client connection timeout watchdog (seconds)
const CONNECT_TIMEOUT_SEC: float = 8.0

## Server-side security & validation limits
const MAX_MOVE_SPEED_MPS: float = 12.5 # Allows sprint + downhill/vehicle margin; rejects teleports
const MAX_TELEPORT_CORRECTION_DIST: float = 8.0
const MAX_WORLD_COORD_ABS: float = 680.0
const MAX_CLIENT_PACKETS_PER_SEC: int = 45 # Rate-limit ceiling per peer

## Remote player visual interpolation smoothing
const REMOTE_POS_LERP_SPEED: float = 14.0
const REMOTE_ROT_LERP_SPEED: float = 14.0
const REMOTE_SNAP_DISTANCE: float = 10.0

## Distinct subtle accent colors for up to 8 connected players (nametag / HUD indicator)
const PLAYER_ACCENTS: Array[Color] = [
	Color(1.00, 0.84, 0.30), # P1 (Host / RyuDX Gold)
	Color(0.32, 0.86, 0.96), # P2 (Cyan)
	Color(0.42, 0.92, 0.56), # P3 (Emerald)
	Color(0.98, 0.52, 0.34), # P4 (Coral)
	Color(0.78, 0.56, 0.98), # P5 (Violet)
	Color(0.98, 0.72, 0.24), # P6 (Amber)
	Color(0.96, 0.44, 0.68), # P7 (Rose)
	Color(0.64, 0.90, 0.36), # P8 (Lime)
]

## Curated non-overlapping sidewalk spawn offsets around Bundaran Simpang 87
const SPAWN_OFFSETS: Array[Vector3] = [
	Vector3(2.8, 0.25, 11.0),
	Vector3(5.2, 0.25, 11.0),
	Vector3(0.4, 0.25, 11.0),
	Vector3(2.8, 0.25, 13.4),
	Vector3(5.2, 0.25, 13.4),
	Vector3(0.4, 0.25, 13.4),
	Vector3(7.4, 0.25, 11.0),
	Vector3(-1.8, 0.25, 11.0),
]

static func is_valid_port(port: int) -> bool:
	return port >= MIN_PORT and port <= MAX_PORT

static func is_valid_ipv4(ip_str: String) -> bool:
	var s := ip_str.strip_edges()
	if s == "localhost":
		return true
	var parts := s.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		if not p.is_valid_int():
			return false
		var v := int(p)
		if v < 0 or v > 255:
			return false
	return true

static func clamp_max_players(count: int) -> int:
	return clampi(count, 2, ABSOLUTE_MAX_PLAYERS)

static func get_spawn_for_slot(slot_index: int) -> Vector3:
	return SPAWN_OFFSETS[slot_index % SPAWN_OFFSETS.size()]

static func get_accent_for_slot(slot_index: int) -> Color:
	return PLAYER_ACCENTS[slot_index % PLAYER_ACCENTS.size()]
