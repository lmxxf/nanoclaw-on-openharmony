package openclaw.entryability

// TODO: 确认仓颉鸿蒙 SDK 中以下 import 路径
// import ohos.hilog
// import ohos.file.BackupExtensionAbility
// import ohos.file.BundleVersion

let DOMAIN: UInt32 = 0x0000

class EntryBackupAbility <: BackupExtensionAbility {

    override func onBackup(): Unit {
        hilog.info(DOMAIN, "testTag", "onBackup ok")
    }

    override func onRestore(bundleVersion: BundleVersion): Unit {
        hilog.info(DOMAIN, "testTag", "onRestore ok ${bundleVersion.toString()}")
    }
}
