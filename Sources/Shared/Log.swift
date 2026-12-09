import Foundation

/// Nhật ký chẩn đoán: ~/Library/Logs/GTV/gtv.log (bộ gõ và GTV.app cùng ghi). Người dùng gửi file này khi
/// báo lỗi (menu GTV → "Mở nhật ký chẩn đoán…").
///
/// KHÔNG BAO GIỜ ghi nội dung người dùng gõ (có thể là mật khẩu, tin nhắn): chỉ ghi sự kiện — phiên bản,
/// cài đặt, đổi bộ gõ, ứng dụng được focus và cách gõ được chọn, cập nhật, lỗi.
///
/// Ghi ở luồng nền, nối vào cuối file (O_APPEND: nhiều tiến trình cùng ghi không lẫn dòng). Quá 512 KB thì
/// đổi thành gtv.1.log (giữ một bản cũ), tổng tối đa khoảng 1 MB.
enum Log {
    static let directory = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Logs/GTV")
    static let fileURL = directory.appendingPathComponent("gtv.log")
    private static let previousURL = directory.appendingPathComponent("gtv.1.log")
    private static let maxSize = 512 * 1024
    private static let queue = DispatchQueue(label: "gtv.log", qos: .utility)

    /// Ghi ngay trên luồng gọi (GTV.app thoát bằng exit() ngay sau khi làm xong việc).
    static var synchronous = false

    /// Tên tiến trình trong mỗi dòng: "IM" (bộ gõ) hoặc "App" (GTV.app), kèm phiên bản.
    private static let source: String = {
        let info = Bundle.main.infoDictionary
        let name = Bundle.main.bundleIdentifier == "com.gtv.inputmethod.GTV" ? "IM" : "App"
        return "\(name) \(info?["CFBundleShortVersionString"] as? String ?? "?")"
    }()

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f
    }()

    static func write(_ message: @autoclosure () -> String) {
        let date = Date()
        let text = message()
        let work = { append("\(formatter.string(from: date)) [\(source)] \(text)\n") }
        if synchronous { queue.sync(execute: work) } else { queue.async(execute: work) }
    }

    /// Thông tin hệ thống cho dòng đầu mỗi lần khởi động.
    static var systemSummary: String {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "macOS \(os.majorVersion).\(os.minorVersion).\(os.patchVersion), \(arch), build \(build), " +
            "\(Bundle.main.bundlePath)"
    }

    private static func append(_ line: String) {
        let fm = FileManager.default
        try? fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if let size = (try? fm.attributesOfItem(atPath: fileURL.path))?[.size] as? Int, size > maxSize {
            try? fm.removeItem(at: previousURL)
            try? fm.moveItem(at: fileURL, to: previousURL)
        }
        let fd = open(fileURL.path, O_WRONLY | O_APPEND | O_CREAT, 0o644)
        guard fd >= 0 else { return }
        defer { close(fd) }
        let data = Array(line.utf8)
        _ = data.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, $0.count) }
    }
}
