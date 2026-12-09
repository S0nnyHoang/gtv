import Cocoa
import InputMethodKit

// Việc cài đặt/đăng ký bộ gõ do GTV.app (Sources/GTVLauncher) đảm nhiệm.
let connectionName = Bundle.main.infoDictionary?["InputMethodConnectionName"] as? String
    ?? "com.gtv.inputmethod.GTV_Connection"
let server = IMKServer(name: connectionName, bundleIdentifier: Bundle.main.bundleIdentifier)

Log.write("Khởi động bộ gõ — \(Log.systemSummary)")
Log.write("Cài đặt: \(Settings.shared.summary)")

let app = NSApplication.shared
app.setActivationPolicy(.accessory)   // không hiện trên Dock
StatusController.shared.start()
_ = Modes.shared
Updater.shared.start()
withExtendedLifetime(server) {
    app.run()
}
