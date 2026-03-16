package openclaw.entryability

// TODO: 确认仓颉鸿蒙 SDK 中以下 import 路径
// import ohos.ability.AbilityConstant
// import ohos.ability.UIAbility
// import ohos.ability.Want
// import ohos.configuration.ConfigurationConstant
// import ohos.hilog
// import ohos.window.WindowStage
// TODO: 确认 dbService / configService / agentCore / taskScheduler 的 import 路径
// import openclaw.services.dbService
// import openclaw.services.configService
// import openclaw.services.agentCore
// import openclaw.services.taskScheduler

let DOMAIN: UInt32 = 0x0000

class EntryAbility <: UIAbility {

    override func onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): Unit {
        try {
            this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET)
        } catch (e: Exception) {
            hilog.error(DOMAIN, "OHClaw", "Failed to set colorMode: ${e.toString()}")
        }
        hilog.info(DOMAIN, "OHClaw", "OHClaw starting...")
    }

    override func onDestroy(): Unit {
        taskScheduler.stop()
        hilog.info(DOMAIN, "OHClaw", "OHClaw destroyed")
    }

    override func onWindowStageCreate(windowStage: WindowStage): Unit {
        hilog.info(DOMAIN, "OHClaw", "Initializing services...")
        try {
            dbService.init_(this.context)
            configService.init_(this.context)
            agentCore.init_(this.context.filesDir, this.context)
            taskScheduler.start()
            hilog.info(DOMAIN, "OHClaw", "All services initialized")
        } catch (e: Exception) {
            hilog.error(DOMAIN, "OHClaw", "Service init failed: ${e.toString()}")
        }

        // TODO: 确认仓颉中 windowStage.loadContent 的回调签名
        windowStage.loadContent("pages/Index") { err =>
            if (err.code != 0) {
                hilog.error(DOMAIN, "OHClaw", "Failed to load content: ${err.toString()}")
                return
            }
            hilog.info(DOMAIN, "OHClaw", "Content loaded successfully")
        }
    }

    override func onWindowStageDestroy(): Unit {
        hilog.info(DOMAIN, "OHClaw", "Window stage destroyed")
    }

    override func onForeground(): Unit {
        hilog.info(DOMAIN, "OHClaw", "App in foreground")
    }

    override func onBackground(): Unit {
        hilog.info(DOMAIN, "OHClaw", "App in background")
    }
}
