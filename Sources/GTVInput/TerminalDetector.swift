import AppKit

/// Nhận biết ứng dụng terminal: tiến trình đang mở thiết bị pty (/dev/ptmx) để nói chuyện với shell.
/// Chế độ terminal (gửi xoá lùi + chữ mới, xem `Session`) chỉ dùng được ở đó: ứng dụng thường chèn ký tự
/// xoá lùi vào văn bản thành ký tự lạ ("a␡á"), nên dù người dùng bật chế độ terminal vẫn gõ như thường.
/// Đọc danh sách file đang mở của tiến trình cùng người dùng qua libproc, không cần cấp quyền.
enum TerminalDetector {
    private static var cache: [String: Bool] = [:]

    /// Kiểm tra lại (gọi khi ô nhập liệu được focus: ứng dụng có thể đã khởi động lại, terminal vừa mở
    /// hoặc đóng cửa sổ).
    static func refresh(_ bundleID: String) {
        cache[bundleID] = detect(bundleID)
    }

    static func isTerminal(_ bundleID: String) -> Bool {
        if let known = cache[bundleID] { return known }
        let result = detect(bundleID)
        cache[bundleID] = result
        return result
    }

    private static func detect(_ bundleID: String) -> Bool {
        guard !bundleID.isEmpty,
              let pid = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?
                .processIdentifier else { return false }
        return hasPty(pid)
    }

    private static func hasPty(_ pid: pid_t) -> Bool {
        let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard size > 0 else { return false }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(size) / stride)
        let filled = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, size)
        guard filled > 0 else { return false }
        for fd in fds.prefix(Int(filled) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_VNODE) {
            var info = vnode_fdinfowithpath()
            let n = proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDVNODEPATHINFO, &info,
                                   Int32(MemoryLayout<vnode_fdinfowithpath>.size))
            guard n > 0 else { continue }
            let path = withUnsafeBytes(of: info.pvip.vip_path) { raw in
                String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
            }
            if path == "/dev/ptmx" { return true }
        }
        return false
    }
}
