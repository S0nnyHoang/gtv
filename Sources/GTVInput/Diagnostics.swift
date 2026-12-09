import Foundation

/// Chẩn đoán lỗi gõ khó tái hiện (bổ sung cho `Log`). Không ghi nội dung gõ: chỉ loại phím (chữ, số, dấu
/// cách…), vị trí con trỏ ứng dụng báo, độ dài từ đang gõ và việc bộ gõ đã làm.
///
/// - Bất thường (thay chữ thất bại, đọc lại màn hình, bỏ từ…) ghi ngay vào nhật ký, tối đa 20 dòng/phút.
/// - 300 phím gần nhất chỉ giữ trong bộ nhớ; ghi ra nhật ký khi người dùng chọn "Mở nhật ký chẩn đoán…"
///   (ngay sau khi gặp lỗi), kèm báo cáo crash gần đây của GTV.
///
/// Ô mật khẩu không bao giờ tới đây: macOS tắt bộ gõ khi ô mật khẩu được focus (Secure Input).
enum Diagnostics {
    private static let capacity = 300
    private static var ring: [String] = []
    private static var next = 0
    private static var anomalyMinute = 0
    private static var anomaliesThisMinute = 0
    private static let maxAnomaliesPerMinute = 20

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    /// Một phím (gọi trên luồng chính).
    static func trace(_ entry: @autoclosure () -> String) {
        let line = "\(formatter.string(from: Date())) \(entry())"
        if ring.count < capacity {
            ring.append(line)
        } else {
            ring[next] = line
        }
        next = (next + 1) % capacity
    }

    static func anomaly(_ app: String, _ message: String) {
        let minute = Int(Date().timeIntervalSince1970 / 60)
        if minute != anomalyMinute {
            if anomaliesThisMinute > maxAnomaliesPerMinute {
                Log.write("Bất thường: bỏ bớt \(anomaliesThisMinute - maxAnomaliesPerMinute) dòng trong phút trước")
            }
            anomalyMinute = minute
            anomaliesThisMinute = 0
        }
        anomaliesThisMinute += 1
        if anomaliesThisMinute <= maxAnomaliesPerMinute { Log.write("Bất thường [\(app)]: \(message)") }
    }

    /// Phân loại phím, không giữ ký tự.
    static func keyClass(_ ch: Character) -> String {
        if ch.isLetter { return ch.isUppercase ? "chữ hoa" : "chữ" }
        if ch.isNumber { return "số" }
        if ch == " " { return "dấu cách" }
        if let v = ch.unicodeScalars.first?.value, v < 0x20 || v == 0x7f {
            return v == 0x0d || v == 0x03 ? "Enter" : v == 0x09 ? "Tab" : "phím điều khiển"
        }
        return "dấu câu"
    }

    /// Ghi các phím gần nhất và chép báo cáo crash gần đây vào thư mục nhật ký.
    static func dump() {
        let lines = ring.count < capacity ? ring : Array(ring[next...] + ring[..<next])
        Log.write("— \(lines.count) phím gần nhất (không có nội dung gõ) —\n" + lines.joined(separator: "\n") +
                  "\n— hết —")
        copyCrashReports()
    }

    private static func copyCrashReports() {
        let fm = FileManager.default
        let source = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/DiagnosticReports")
        let target = Log.directory.appendingPathComponent("crash")
        let cutoff = Date().addingTimeInterval(-30 * 86400)
        let reports = ((try? fm.contentsOfDirectory(at: source, includingPropertiesForKeys: [.contentModificationDateKey]))
            ?? []).filter { url in
                let name = url.lastPathComponent
                guard name.hasPrefix("GTVInput") || name.hasPrefix("GTV-") || name.hasPrefix("GTV_") else { return false }
                let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                return (date ?? .distantPast) > cutoff
            }
        guard !reports.isEmpty else {
            Log.write("Không có báo cáo crash nào của GTV trong 30 ngày qua")
            return
        }
        try? fm.createDirectory(at: target, withIntermediateDirectories: true)
        for url in reports.suffix(10) {
            let dest = target.appendingPathComponent(url.lastPathComponent)
            if !fm.fileExists(atPath: dest.path) { try? fm.copyItem(at: url, to: dest) }
        }
        Log.write("Đã chép \(min(reports.count, 10)) báo cáo crash của GTV vào \(target.path)")
    }
}
