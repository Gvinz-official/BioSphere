class_name TimeValidator
extends RefCounted
## Decides how much offline time may be credited (GDD §9.2–9.3).
##
## Honest limit: a fully offline device whose clock and files are controlled
## by the player cannot be protected absolutely. These checks stop the cheap
## abuses (rolling the clock back and forth, re-claiming the same interval,
## absurd jumps) without ever destroying progress, and the offline cap bounds
## what any single manipulation can yield.

enum Status {
	OK,
	FIRST_LAUNCH, ## No previous checkpoint; nothing to credit.
	CLOCK_ROLLED_BACK, ## Clock is earlier than a time already observed.
	IMPLAUSIBLE_JUMP, ## Gap longer than any plausible absence; credited only up to the cap.
}

## Clock corrections smaller than this (NTP sync, drift) are not anomalies.
const ROLLBACK_TOLERANCE_SEC: int = 10 * 60
## Gaps longer than this are flagged as suspicious.
const MAX_PLAUSIBLE_GAP_SEC: int = 400 * 24 * 3600


class Result:
	var status: Status = Status.OK
	## now − start of the unclaimed interval, before any limits (can be negative).
	var raw_elapsed_sec: int = 0
	## Seconds the offline system may pay for: anomaly policy and cap applied.
	var credited_sec: int = 0
	var suspicious: bool = false


static func evaluate(record: TimeRecord, now_unix: int, offline_cap_sec: int) -> Result:
	var result := Result.new()
	if record.last_save_unix <= 0:
		result.status = Status.FIRST_LAUNCH
		return result

	var start := maxi(record.last_save_unix, record.offline_claimed_until_unix)
	result.raw_elapsed_sec = now_unix - start

	if now_unix < record.highest_seen_unix - ROLLBACK_TOLERANCE_SEC:
		# Conservative fallback: pay nothing until real time passes the
		# already-claimed point again. Progress itself is untouched.
		result.status = Status.CLOCK_ROLLED_BACK
		result.suspicious = true
		return result

	var elapsed := maxi(result.raw_elapsed_sec, 0)
	if elapsed > MAX_PLAUSIBLE_GAP_SEC:
		result.status = Status.IMPLAUSIBLE_JUMP
		result.suspicious = true
	result.credited_sec = clampi(elapsed, 0, maxi(offline_cap_sec, 0))
	return result


## Returns the record after the interval up to [param now_unix] is claimed.
## Must be persisted immediately after offline rewards are granted.
static func commit(record: TimeRecord, now_unix: int, result: Result = null) -> TimeRecord:
	var r := record.duplicate_record()
	r.last_save_unix = now_unix
	r.highest_seen_unix = maxi(r.highest_seen_unix, now_unix)
	r.offline_claimed_until_unix = maxi(r.offline_claimed_until_unix, now_unix)
	if result != null and result.suspicious:
		r.anomaly_count += 1
	return r
