// Logger utility for OpenClaw on OpenHarmony
// Ported from Logger.ets (ArkTS) to Cangjie

package openclaw.utils

// TODO: Verify the correct Cangjie import path for hilog on OpenHarmony.
// Possible candidates:
//   import ohos.hilog.*
//   import @ohos.hilog.*
// The API surface should mirror ArkTS hilog (debug/info/warn/error).
import ohos.hilog.*

let DOMAIN: Int64 = 0x0000
let TAG: String = "OHClaw"

public class Logger {
    public static func debug(msg: String): Unit {
        hilog.debug(DOMAIN, TAG, msg)
    }

    public static func info(msg: String): Unit {
        hilog.info(DOMAIN, TAG, msg)
    }

    public static func warn(msg: String): Unit {
        hilog.warn(DOMAIN, TAG, msg)
    }

    public static func error(msg: String): Unit {
        hilog.error(DOMAIN, TAG, msg)
    }
}
