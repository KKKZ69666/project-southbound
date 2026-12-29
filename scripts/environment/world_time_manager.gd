class_name WorldTimeManager
extends Node
## Centralized 24-hour world clock for MILESTONE 87 (Extended Stage 2).
##
## MANDATORY CONFIGURATION:
## - 1 complete in-game day (24 hours) = 60 real-world minutes (3600.0 real seconds) at 1x.
## - 1 in-game hour = 2.5 real minutes (150.0 real seconds).
## - 1 in-game minute = 2.5 real seconds.

signal time_changed(hour: int, minute: int, day: int)
signal hour_changed(hour: int, day: int)
signal day_changed(day: int)

const REAL_SECONDS_PER_GAME_DAY := 3600.0
const GAME_HOURS_PER_REAL_SECOND := 24.0 / REAL_SECONDS_PER_GAME_DAY # 1/150 = 0.006666667

var current_day: int = 1
var total_hours: float = 15.0 # Starts at 15:00 warm afternoon
var time_scale: float = 1.0   # 1.0 = 60 real minutes per 24h in-game day
var is_paused: bool = false

var current_hour: int = 15
var current_minute: int = 0

func _ready() -> void:
	_sync_discrete_fields(false)

func _process(delta: float) -> void:
	if is_paused or get_tree().paused or time_scale <= 0.0:
		return
	advance_real_seconds(delta)

func advance_real_seconds(real_delta: float) -> void:
	if real_delta <= 0.0:
		return
	var added_hours := real_delta * GAME_HOURS_PER_REAL_SECOND * time_scale
	advance_game_hours(added_hours)

func advance_game_hours(hours_delta: float) -> void:
	var prev_hour := current_hour
	var prev_min := current_minute
	var prev_day := current_day

	total_hours += hours_delta
	while total_hours >= 24.0:
		total_hours -= 24.0
		current_day += 1
	while total_hours < 0.0:
		total_hours += 24.0
		current_day = maxi(1, current_day - 1)

	_sync_discrete_fields(false)
	if current_day != prev_day:
		day_changed.emit(current_day)
	if current_hour != prev_hour:
		hour_changed.emit(current_hour, current_day)
	if current_minute != prev_min or current_hour != prev_hour or current_day != prev_day:
		time_changed.emit(current_hour, current_minute, current_day)

func set_time(hour: float, minute: float = 0.0, day: int = -1) -> void:
	if day >= 1:
		current_day = day
	total_hours = fposmod(hour + minute / 60.0, 24.0)
	_sync_discrete_fields(true)

func set_time_scale(scale_val: float) -> void:
	time_scale = clampf(scale_val, 0.0, 120.0)

func set_paused(paused: bool) -> void:
	is_paused = paused

func _sync_discrete_fields(emit_all: bool) -> void:
	var total_mins := int(floor(total_hours * 60.0)) % 1440
	current_hour = total_mins / 60
	current_minute = total_mins % 60
	if emit_all:
		time_changed.emit(current_hour, current_minute, current_day)
		hour_changed.emit(current_hour, current_day)

func get_formatted_time() -> String:
	return "%02d:%02d" % [current_hour, current_minute]

func get_phase_name() -> String:
	var h := total_hours
	if h < 4.0:
		return "Late Night"
	if h < 5.0:
		return "Pre-Dawn"
	if h < 6.5:
		return "Sunrise"
	if h < 11.5:
		return "Morning"
	if h < 14.5:
		return "Midday"
	if h < 17.5:
		return "Afternoon"
	if h < 19.0:
		return "Sunset"
	return "Night"

func get_save_dict() -> Dictionary:
	return {
		"current_day": current_day,
		"total_hours": total_hours,
	}

func load_save_dict(data: Dictionary) -> void:
	var d := int(data.get("current_day", 1))
	var th := float(data.get("total_hours", 15.0))
	if d >= 1 and th >= 0.0 and th < 24.0:
		current_day = d
		total_hours = th
		_sync_discrete_fields(true)
