// Text formatting utilities for OpenClaw on OpenHarmony
// Ported from NanoClaw router.ts - TextFormatter.ets to Cangjie

package openclaw.utils

// TODO: Verify std.regex import path and API surface in Cangjie for OpenHarmony.
// The Regex class should support pattern matching and replacement.
import std.regex.*
import std.random.*
import std.time.*

// Escapes XML special characters in a string.
// Uses simple string replacement (no regex needed).
public func escapeXml(s: String): String {
    if (s.isEmpty()) {
        return ""
    }
    // Order matters: & must be replaced first to avoid double-escaping.
    var result = s
    result = result.replace("&", "&amp;")
    result = result.replace("<", "&lt;")
    result = result.replace(">", "&gt;")
    result = result.replace("\"", "&quot;")
    return result
}

// Strips <internal>...</internal> tags and their content, then trims whitespace.
// TODO: Verify Regex constructor and replaceAll API in Cangjie std.regex.
public func stripInternalTags(text: String): String {
    let pattern = Regex("<internal>[\\s\\S]*?</internal>")
    let result = pattern.replaceAll(text, "")
    return result.trim()
}

// Strips HTML tags from a string, returning plain text.
// Removes <script> and <style> blocks first, then all remaining tags.
// TODO: Verify Regex flags (case-insensitive) syntax in Cangjie std.regex.
public func stripHtmlTags(html: String): String {
    // Remove script blocks
    let scriptPattern = Regex("(?i)<script[\\s\\S]*?</script>")
    var result = scriptPattern.replaceAll(html, "")

    // Remove style blocks
    let stylePattern = Regex("(?i)<style[\\s\\S]*?</style>")
    result = stylePattern.replaceAll(result, "")

    // Remove all remaining HTML tags, replace with space
    let tagPattern = Regex("<[^>]+>")
    result = tagPattern.replaceAll(result, " ")

    // Collapse multiple whitespace into single space
    let wsPattern = Regex("\\s+")
    result = wsPattern.replaceAll(result, " ")

    return result.trim()
}

// Truncates text to a maximum length, appending '...[truncated]' if exceeded.
public func truncateText(text: String, maxLength: Int64): String {
    if (text.size <= maxLength) {
        return text
    }
    // TODO: Verify substring API name in Cangjie String. Might be
    // .substring(start, end) or slice or subscript-based.
    return text[0..maxLength] + "...[truncated]"
}

// Generates a unique ID from timestamp and random components.
// TODO: Verify DateTime.now() and Random API in Cangjie std.time / std.random.
// The original JS used base-36 encoding; Cangjie may need a manual
// implementation or a different approach for compact IDs.
public func generateId(): String {
    // Use current time in milliseconds as the timestamp part
    let now = DateTime.now()
    let timestamp = now.toUnixTimeStamp().toMilliseconds()

    // Use random number for uniqueness
    let rng = Random()
    let randomPart = rng.nextUInt64()

    // Format as hex strings for compactness
    // TODO: Verify Int64/UInt64 .toString(radix) or toHexString() in Cangjie.
    let tsHex = timestamp.toString()
    let rndHex = randomPart.toString()

    return "${tsHex}-${rndHex}"
}
