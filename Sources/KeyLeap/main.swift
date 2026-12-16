import AppKit
import KeyLeapCore

let app = NSApplication.shared
#if KEYLEAP_DEBUG_TOOLS
// 调试版：先确定数据目录（AppState 初始化时就会读取路径），失败则直接退出，绝不回落到正式数据。
guard let debugTools = DebugToolsSession.bootstrap() else {
    exit(1)
}
let delegate = AppDelegate(debugTools: debugTools)
#else
let instanceLock = SingleInstanceLock()
guard instanceLock.acquire(at: AppPaths.instanceLockURL) else {
    let bundleID = Bundle.main.bundleIdentifier ?? AppIdentity.bundleIdentifier
    let currentPID = ProcessInfo.processInfo.processIdentifier
    NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        .first { $0.processIdentifier != currentPID }?
        .activate()
    exit(0)
}
let delegate = AppDelegate(instanceLock: instanceLock)
#endif
app.delegate = delegate
app.run()
