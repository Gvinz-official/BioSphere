extends Node
## Session clock for saves and offline progress (GDD §9.3).
##
## During a session, time advances from a monotonic timer anchored to the
## system clock at launch. Changing the system clock while the game runs
## therefore does not affect timestamps written to saves. Between launches
## only the system clock exists; [TimeValidator] checks it against the
## checkpoints stored in the save.

## Drift between system clock and session clock that is reported as a change.
const CLOCK_CHANGE_REPORT_SEC: int = 120

var _session_start_unix: int = 0
var _session_start_ticks_msec: int = 0


func _ready() -> void:
	_session_start_unix = int(Time.get_unix_time_from_system())
	_session_start_ticks_msec = Time.get_ticks_msec()


## Restarts the session clock from the system clock, as at launch. Used when
## the app returns from the background (the monotonic timer may not have run).
func reanchor() -> void:
	_session_start_unix = int(Time.get_unix_time_from_system())
	_session_start_ticks_msec = Time.get_ticks_msec()


## Trusted current time in unix seconds for this session.
func now_unix() -> int:
	return _session_start_unix + (Time.get_ticks_msec() - _session_start_ticks_msec) / 1000


func session_seconds() -> int:
	return (Time.get_ticks_msec() - _session_start_ticks_msec) / 1000


## True if the system clock was changed noticeably during this session.
func system_clock_changed_in_session() -> bool:
	var system_now := int(Time.get_unix_time_from_system())
	return absi(system_now - now_unix()) > CLOCK_CHANGE_REPORT_SEC


func evaluate_offline(record: TimeRecord, offline_cap_sec: int) -> TimeValidator.Result:
	return TimeValidator.evaluate(record, now_unix(), offline_cap_sec)
