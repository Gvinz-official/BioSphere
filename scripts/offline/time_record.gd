class_name TimeRecord
extends RefCounted
## Time checkpoints stored in each save, used to validate offline time (GDD §9.3).

## Trusted session time (unix seconds) of the last successful save.
var last_save_unix: int = 0
## Highest trusted time ever observed by this save. Never decreases.
## A launch clock far below it means the system clock was rolled back.
var highest_seen_unix: int = 0
## Offline time up to this moment has already been credited. Never decreases,
## so the same interval cannot be paid out twice.
var offline_claimed_until_unix: int = 0
## Number of detected clock anomalies (informational, never punitive).
var anomaly_count: int = 0


func to_dict() -> Dictionary:
	return {
		"last_save_unix": last_save_unix,
		"highest_seen_unix": highest_seen_unix,
		"offline_claimed_until_unix": offline_claimed_until_unix,
		"anomaly_count": anomaly_count,
	}


static func from_dict(data: Dictionary) -> TimeRecord:
	var r := TimeRecord.new()
	r.last_save_unix = maxi(int(data.get("last_save_unix", 0)), 0)
	r.highest_seen_unix = maxi(int(data.get("highest_seen_unix", 0)), 0)
	r.offline_claimed_until_unix = maxi(int(data.get("offline_claimed_until_unix", 0)), 0)
	r.anomaly_count = maxi(int(data.get("anomaly_count", 0)), 0)
	return r


func duplicate_record() -> TimeRecord:
	return TimeRecord.from_dict(to_dict())
