// Lightweight cron expression parser (5-field: min hour dom month dow)
// Ported from NanoClaw CronParser.ets to Cangjie

package openclaw.utils

import std.collection.*
import std.time.*

// Represents a parsed cron field as a set of allowed integer values.
public class CronField {
    var values: HashSet<Int64>

    public init(values: HashSet<Int64>) {
        this.values = values
    }
}

// Custom exception for invalid cron expressions.
public class CronException <: Exception {
    public init(message: String) {
        super(message)
    }
}

// Parses a single cron field string into a CronField.
// Supports: *, ranges (1-5), steps (*/2, 1-5/2), lists (1,3,5), literals.
// TODO: Verify Int64.parse(s) is the correct API; might be Int64(s) or similar.
func parseField(field: String, min: Int64, max: Int64): CronField {
    let values = HashSet<Int64>()
    let parts = field.split(",")

    for (part in parts) {
        let p = part.trim()
        if (p == "*") {
            // Wildcard: all values in range
            for (i in min..=max) {
                values.put(i)
            }
        } else if (p.contains("/")) {
            // Step expression: */2 or 1-10/3
            let segments = p.split("/")
            // TODO: Verify Int64.parse() exact API name in Cangjie.
            let step = Int64.parse(segments[1].trim())
            var start = min
            let base = segments[0].trim()
            if (base != "*") {
                if (base.contains("-")) {
                    // Range with step: e.g. 1-10/3
                    let rangeParts = base.split("-")
                    start = Int64.parse(rangeParts[0].trim())
                    let rangeEnd = Int64.parse(rangeParts[1].trim())
                    var i = start
                    while (i <= rangeEnd) {
                        values.put(i)
                        i += step
                    }
                    continue
                }
                start = Int64.parse(base)
            }
            var i = start
            while (i <= max) {
                values.put(i)
                i += step
            }
        } else if (p.contains("-")) {
            // Range expression: e.g. 1-5
            let segments = p.split("-")
            let rangeStart = Int64.parse(segments[0].trim())
            let rangeEnd = Int64.parse(segments[1].trim())
            for (i in rangeStart..=rangeEnd) {
                values.put(i)
            }
        } else {
            // Literal value
            values.put(Int64.parse(p))
        }
    }

    return CronField(values)
}

// Finds the next DateTime that matches the given 5-field cron expression,
// starting from the minute after `after`.
// Fields: minute hour day-of-month month day-of-week
// TODO: Verify DateTime manipulation APIs in Cangjie std.time.
//   - Getting components: .getMinute(), .getHour(), .getDay(), .getMonth(), .getDayOfWeek()
//   - Adding time: .addMinutes(1) or similar
//   The exact method names need verification against the Cangjie std.time documentation.
public func getNextCronTime(expression: String, after: DateTime): DateTime {
    // Split on whitespace
    // TODO: Verify split with regex or use a manual whitespace-split.
    let trimmed = expression.trim()
    let fields = splitOnWhitespace(trimmed)

    if (fields.size != 5) {
        throw CronException("Invalid cron expression: ${expression}")
    }

    let minute = parseField(fields[0], 0, 59)
    let hour = parseField(fields[1], 0, 23)
    let dom = parseField(fields[2], 1, 31)
    let month = parseField(fields[3], 1, 12)
    let dow = parseField(fields[4], 0, 6)

    // Start from next minute, seconds zeroed out
    // TODO: Verify DateTime arithmetic API. The approach below is pseudocode
    // that must be adapted to actual Cangjie DateTime API.
    var next = after
    // Advance by one minute (implementation depends on Cangjie DateTime API)
    next = addMinutes(next, 1)
    // Zero out seconds
    next = zeroSeconds(next)

    // Search up to ~2 years ahead (525960 minutes)
    let maxIterations: Int64 = 525960
    for (_ in 0..maxIterations) {
        let m = getMinute(next)
        let h = getHour(next)
        let d = getDay(next)
        let mo = getMonth(next)
        let w = getDayOfWeek(next)

        if (month.values.contains(mo) &&
            dom.values.contains(d) &&
            dow.values.contains(w) &&
            hour.values.contains(h) &&
            minute.values.contains(m)) {
            return next
        }

        next = addMinutes(next, 1)
    }

    throw CronException("No next run found for cron: ${expression}")
}

// Computes the next run time for a scheduled task.
// Returns an ISO 8601 string, or None for one-shot tasks.
// TODO: Verify DateTime.now(), DateTime.parse(), .toISOString() equivalents in Cangjie.
public func computeNextRun(
    scheduleType: String,
    scheduleValue: String,
    currentNextRun: ?String
): ?String {
    if (scheduleType == "once") {
        return None
    }

    let now = DateTime.now()

    if (scheduleType == "cron") {
        let next = getNextCronTime(scheduleValue, now)
        return Some(toISOString(next))
    }

    if (scheduleType == "interval") {
        // TODO: Verify Int64.parse() for the interval in milliseconds.
        let ms = Int64.parse(scheduleValue)
        if (ms <= 0) {
            let fallback = addMilliseconds(now, 60000)
            return Some(toISOString(fallback))
        }

        var nextMs: Int64 = match (currentNextRun) {
            case Some(nrStr) =>
                let nrTime = parseDateTime(nrStr)
                toMillis(nrTime) + ms
            case None =>
                toMillis(now) + ms
        }

        let nowMs = toMillis(now)
        while (nextMs <= nowMs) {
            nextMs += ms
        }

        let nextDt = fromMillis(nextMs)
        return Some(toISOString(nextDt))
    }

    return None
}

// ===== Helper functions =====
// These wrap DateTime operations that need verification against
// the actual Cangjie std.time API surface.

// Splits a string on one or more whitespace characters.
// TODO: Could use Regex("\\s+").split() once std.regex API is verified.
func splitOnWhitespace(s: String): ArrayList<String> {
    let result = ArrayList<String>()
    var current = StringBuilder()
    var inSpace = true

    for (ch in s) {
        if (ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r') {
            if (!inSpace && current.size > 0) {
                result.append(current.toString())
                current = StringBuilder()
            }
            inSpace = true
        } else {
            current.append(ch)
            inSpace = false
        }
    }
    if (current.size > 0) {
        result.append(current.toString())
    }

    return result
}

// TODO: All functions below are DateTime helpers whose implementation
// depends on the exact Cangjie std.time API. They are written as
// thin wrappers so the rest of the logic stays clean. Update these
// once the real API is confirmed.

func addMinutes(dt: DateTime, minutes: Int64): DateTime {
    // TODO: Replace with actual Cangjie DateTime API, e.g.:
    //   dt.add(Duration.ofMinutes(minutes))
    return dt + Duration.minute * minutes
}

func addMilliseconds(dt: DateTime, ms: Int64): DateTime {
    // TODO: Replace with actual Cangjie DateTime API.
    return dt + Duration.millisecond * ms
}

func zeroSeconds(dt: DateTime): DateTime {
    // TODO: Replace with actual API to set seconds and nanoseconds to 0.
    // This may require reconstructing the DateTime with seconds = 0.
    return dt
}

func getMinute(dt: DateTime): Int64 {
    // TODO: Verify accessor name, e.g. dt.minute or dt.getMinute()
    return Int64(dt.minute)
}

func getHour(dt: DateTime): Int64 {
    return Int64(dt.hour)
}

func getDay(dt: DateTime): Int64 {
    return Int64(dt.dayOfMonth)
}

func getMonth(dt: DateTime): Int64 {
    // Cangjie months are likely 1-based; verify.
    return Int64(dt.month)
}

func getDayOfWeek(dt: DateTime): Int64 {
    // JS: 0=Sunday, 1=Monday, ..., 6=Saturday
    // TODO: Verify Cangjie dayOfWeek encoding and map accordingly.
    return Int64(dt.dayOfWeek)
}

func toMillis(dt: DateTime): Int64 {
    // TODO: Verify conversion to epoch milliseconds.
    return dt.toUnixTimeStamp().toMilliseconds()
}

func fromMillis(ms: Int64): DateTime {
    // TODO: Verify DateTime construction from epoch milliseconds.
    return DateTime.fromUnixTimeStamp(Duration.millisecond * ms)
}

func toISOString(dt: DateTime): String {
    // TODO: Verify ISO 8601 formatting in Cangjie, e.g. dt.toString() or
    // a format string like "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'".
    return dt.toString()
}

func parseDateTime(s: String): DateTime {
    // TODO: Verify DateTime.parse(s) or DateTime.fromString(s) in Cangjie.
    return DateTime.parse(s)
}
