extends TestCase

const T0: int = 1_800_000_000
const CAP: int = 7200


func _record(last_save: int) -> TimeRecord:
	var r := TimeRecord.new()
	r.last_save_unix = last_save
	r.highest_seen_unix = last_save
	r.offline_claimed_until_unix = last_save
	return r


func test_first_launch_credits_nothing() -> void:
	var res := TimeValidator.evaluate(TimeRecord.new(), T0, CAP)
	check_eq(res.status, TimeValidator.Status.FIRST_LAUNCH)
	check_eq(res.credited_sec, 0)


func test_normal_absence() -> void:
	var res := TimeValidator.evaluate(_record(T0), T0 + 600, CAP)
	check_eq(res.status, TimeValidator.Status.OK)
	check_eq(res.credited_sec, 600)
	check(not res.suspicious)


func test_cap_limits_credit() -> void:
	var res := TimeValidator.evaluate(_record(T0), T0 + 86400, CAP)
	check_eq(res.status, TimeValidator.Status.OK)
	check_eq(res.raw_elapsed_sec, 86400)
	check_eq(res.credited_sec, CAP)


func test_rollback_credits_nothing_and_is_flagged() -> void:
	var res := TimeValidator.evaluate(_record(T0), T0 - 3600, CAP)
	check_eq(res.status, TimeValidator.Status.CLOCK_ROLLED_BACK)
	check_eq(res.credited_sec, 0)
	check(res.suspicious)


func test_small_clock_correction_is_tolerated() -> void:
	var res := TimeValidator.evaluate(_record(T0), T0 - 60, CAP)
	check_eq(res.status, TimeValidator.Status.OK)
	check_eq(res.credited_sec, 0)


func test_implausible_jump_is_flagged_and_capped() -> void:
	var res := TimeValidator.evaluate(_record(T0), T0 + 10 * 365 * 86400, CAP)
	check_eq(res.status, TimeValidator.Status.IMPLAUSIBLE_JUMP)
	check(res.suspicious)
	check_eq(res.credited_sec, CAP)


func test_claimed_interval_cannot_be_credited_twice() -> void:
	var record := _record(T0)
	var first := TimeValidator.evaluate(record, T0 + 1000, CAP)
	check_eq(first.credited_sec, 1000)
	record = TimeValidator.commit(record, T0 + 1000, first)
	var again := TimeValidator.evaluate(record, T0 + 1000, CAP)
	check_eq(again.credited_sec, 0, "same moment pays nothing")
	var later := TimeValidator.evaluate(record, T0 + 1300, CAP)
	check_eq(later.credited_sec, 300, "only the new interval")


func test_forward_then_back_manipulation_yields_nothing_extra() -> void:
	var record := _record(T0)
	# Player moves the clock a day forward, claims the capped reward...
	var jump := TimeValidator.evaluate(record, T0 + 86400, CAP)
	record = TimeValidator.commit(record, T0 + 86400, jump)
	# ...then restores the real clock (T0 + 10 min) and plays/saves.
	var back := TimeValidator.evaluate(record, T0 + 600, CAP)
	check_eq(back.status, TimeValidator.Status.CLOCK_ROLLED_BACK)
	check_eq(back.credited_sec, 0)
	record = TimeValidator.commit(record, T0 + 600, back)
	check_eq(record.highest_seen_unix, T0 + 86400, "highest seen never decreases")
	check_eq(record.offline_claimed_until_unix, T0 + 86400, "claim never decreases")
	check_eq(record.anomaly_count, 1)
	# Real time must pass the claimed point before anything is paid again.
	var next_day := TimeValidator.evaluate(record, T0 + 86400 + 300, CAP)
	check_eq(next_day.credited_sec, 300)


func test_record_roundtrip_sanitizes_negative_values() -> void:
	var r := TimeRecord.from_dict({"last_save_unix": -5, "highest_seen_unix": 10, "anomaly_count": 2})
	check_eq(r.last_save_unix, 0)
	check_eq(r.highest_seen_unix, 10)
	check_eq(TimeRecord.from_dict(r.to_dict()).anomaly_count, 2)
