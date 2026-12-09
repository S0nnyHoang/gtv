/// Ô nhập liệu mà bộ gõ làm việc cùng (InputMethodKit client, hoặc bản giả trong test).
/// Mọi vị trí tính theo UTF-16.
public protocol TextClient: AnyObject {
    /// nil nếu ứng dụng không cho biết vị trí con trỏ.
    func selectedRange() -> (location: Int, length: Int)?
    /// nil nếu ứng dụng không cho đọc văn bản.
    func text(location: Int, length: Int) -> String?
    func replaceText(location: Int, length: Int, with text: String)
    func setMarkedText(_ text: String)
    func insertText(_ text: String)
    /// Thay một đoạn bằng `text` qua marked text rồi chốt ngay (dùng cho ứng dụng Qt, xem `replace`).
    func replaceViaMarkedText(location: Int, length: Int, with text: String)
}

public enum Key: Equatable {
    case char(Character)
    case backspace
    /// Enter, Tab, mũi tên, tổ hợp Cmd/Ctrl/Option...: kết thúc từ.
    case other
}

/// Nối Engine với một ô nhập liệu: quyết định cho phím đi qua, thay văn bản hay dùng marked text,
/// và phát hiện khi văn bản bị thay đổi bởi thao tác mà bộ gõ không thấy (Cmd+A, Cmd+Z, chuột...).
public final class Session {
    public let engine = Engine()
    private var marked = false   // từ hiện tại dùng marked text (gạch chân)
    private var anchor = 0       // vị trí bắt đầu của từ đang gõ
    private var qtApp = false    // ô nhập liệu thuộc ứng dụng Qt (xem `replace`)
    private var terminal = false // từ hiện tại gõ ở chế độ terminal (xem `sendKeystrokes`)
    /// Các lần thay liền nhau của từ đang gõ (chưa có phím nào ứng dụng tự xử lý xen vào): chữ trước mỗi
    /// lần thay, và chữ sau lần thay cuối (xem `replace`).
    private var writesBefore: [String] = []
    private var lastWritten: String?
    /// Vừa xoá lùi khi không có từ nào đang gõ (vd. "hoir " → xoá " " và "r" → còn "hoi"): ở phím chữ tiếp
    /// theo, đọc lại từ trước con trỏ để gõ tiếp (gõ "r" → "hỏi") thay vì bắt đầu từ mới.
    private var continueWordOnNextChar = false
    /// Từ hiện tại đã được thay chữ (trên màn hình không còn đúng các phím đã gõ).
    private var wordReplaced = false

    // Nhận biết terminal nhúng trong IDE (xem `handle`, tham số `embeddedTerminalDetection`).
    private var embedded = false          // ô nhập liệu hiện tại là terminal nhúng (xterm.js)
    private var expectedAfterPass: Int?   // vị trí con trỏ sau phím vừa cho ứng dụng tự xử lý
    private var misses = 0                // số lần liên tiếp con trỏ không tiến lên như vậy
    private var zeroes = 0                // số lần liên tiếp con trỏ vẫn ở 0 sau phím ứng dụng tự xử lý
    private var cursorless = false        // ô nhập liệu không báo con trỏ thật: gõ bằng gạch chân

    /// Báo khi nhận ra loại ô nhập liệu (để ghi nhật ký chẩn đoán; không kèm nội dung gõ).
    public var onDetect: ((String) -> Void)?
    /// Chẩn đoán (không kèm nội dung gõ): việc bộ gõ làm với phím hiện tại, và các trường hợp bất thường
    /// (thay chữ thất bại, phải đọc lại màn hình, bỏ từ…).
    public var onTrace: ((String) -> Void)?
    public var onAnomaly: ((String) -> Void)?

    public init() {}

    public func reset() {
        engine.reset()
        marked = false
        terminal = false
        clearWrites()
        continueWordOnNextChar = false
        wordReplaced = false
        resetDetection()
    }

    /// Trả về true nếu bộ gõ đã xử lý phím (ứng dụng không cần xử lý nữa).
    /// `qtApp`: ứng dụng viết bằng Qt (Telegram Desktop…), cần cách thay riêng — xem `replace`.
    /// `terminal`: terminal (không thay được chữ đã gửi đi), dùng `sendKeystrokes`; `forceMarked` được ưu tiên.
    /// `embeddedTerminalDetection`: IDE có terminal nhúng (VS Code: xterm.js) — cùng một ứng dụng nhưng
    /// terminal cần gõ như `terminal`, còn editor thì không. Terminal xterm.js gửi ngay mỗi ký tự xuống shell
    /// rồi bỏ khỏi ô nhập, nên sau một phím ứng dụng tự xử lý, con trỏ không tiến lên như ở editor. Thấy vậy
    /// hai lần liền thì coi là terminal, cho tới khi có phím/thao tác có thể đổi chỗ focus (click, phím
    /// tắt, mũi tên, Enter, Tab…).
    public func handle(_ key: Key, _ client: TextClient, options: EngineOptions, forceMarked: Bool,
                       qtApp: Bool = false, terminal: Bool = false,
                       embeddedTerminalDetection: Bool = false) -> Bool {
        if !embeddedTerminalDetection { embedded = false; misses = 0 }
        var sel: (location: Int, length: Int)?
        var typed: Character?
        switch key {
        case .other:
            resetTracking()
        case .backspace:
            expectedAfterPass = nil
        case let .char(ch):
            if let v = ch.unicodeScalars.first?.value, v < 0x20 || v == 0x7f {
                resetTracking()              // Enter, Tab…
            } else {
                typed = ch
                sel = client.selectedRange()
                if let expected = expectedAfterPass, let sel, sel.length == 0 {
                    if embeddedTerminalDetection {
                        if sel.location < expected {
                            misses += 1
                            if misses >= 2 && !embedded {
                                embedded = true
                                onDetect?("terminal nhúng (xterm.js): gõ như terminal")
                            }
                        } else {
                            misses = 0
                        }
                    }
                    // Ô nhập liệu không báo con trỏ thật (luôn ở 0, vd. terminal giữ phiên shell ở tiến trình
                    // nền như Herdr): không thay chữ được, các từ sau gõ bằng gạch chân.
                    if sel.location == 0 {
                        zeroes += 1
                        if zeroes >= 2 && !cursorless {
                            cursorless = true
                            onDetect?("ô nhập liệu không báo con trỏ: gõ bằng gạch chân")
                        }
                    } else {
                        zeroes = 0
                    }
                }
            }
        }
        let handled = handleKey(key, client, options: options, forceMarked: forceMarked, qtApp: qtApp,
                                terminal: terminal)
        if let typed, let sel, !handled {
            expectedAfterPass = sel.location + typed.utf16.count
        } else {
            expectedAfterPass = nil
        }
        return handled
    }

    /// Phím có thể đổi chỗ focus/con trỏ: bỏ các quan sát dở dang và kết luận "terminal nhúng". Kết luận
    /// "không báo con trỏ" giữ tới khi đổi ô nhập liệu (`reset`).
    private func resetTracking() {
        embedded = false
        expectedAfterPass = nil
        misses = 0
        zeroes = 0
    }

    private func resetDetection() {
        resetTracking()
        cursorless = false
    }

    private func handleKey(_ key: Key, _ client: TextClient, options: EngineOptions, forceMarked: Bool,
                           qtApp: Bool, terminal: Bool) -> Bool {
        self.qtApp = qtApp
        switch key {
        case .other:
            breakWord(client)
            continueWordOnNextChar = false
            return false
        case .backspace:
            let handled = backspace(client)
            if engine.isEmpty && !marked && !terminal { continueWordOnNextChar = true }
            return handled
        case let .char(ch):
            if engine.isEmpty {
                engine.options = options
                wordReplaced = false
                self.terminal = (terminal || embedded) && !forceMarked
                if self.terminal {
                    marked = false
                } else {
                    let sel = client.selectedRange()
                    marked = forceMarked || sel == nil || cursorless
                    anchor = sel?.location ?? 0
                    if continueWordOnNextChar && !marked { resync(client) }
                }
                continueWordOnNextChar = false
            } else if embedded && !self.terminal && !marked && !wordReplaced && !forceMarked {
                // Vừa nhận ra terminal nhúng giữa từ: chưa thay chữ nào, shell có đúng các phím đã gõ.
                self.terminal = true
            } else if !marked && !self.terminal, case let sel = client.selectedRange(), !inSync(sel) {
                onAnomaly?("con trỏ (\(describe(sel))) không ở cuối từ đang gõ (cần \(anchor + engine.displayed.utf16.count)): đọc lại từ trên màn hình")
                resync(client)
            }
            guard let action = engine.process(ch) else {
                onTrace?("kết thúc từ")
                breakWord(client)
                return false
            }
            if marked {
                client.setMarkedText(engine.displayed)
                onTrace?("gạch chân: \(engine.displayed.count) ký tự")
                return true
            }
            if self.terminal { return sendKeystrokes(action, client) }
            return perform(action, client, retry: ch)
        }
    }

    /// Chốt từ đang gõ (khi ô nhập liệu mất focus, click chuột...).
    public func commit(_ client: TextClient?) {
        if marked, !engine.isEmpty, let client {
            client.insertText(engine.finishWord().text)
        }
        reset()
    }

    // MARK: -

    /// Con trỏ có đang nằm ngay sau từ đang gõ không.
    private func inSync(_ sel: (location: Int, length: Int)?) -> Bool {
        guard let sel else { return false }
        return sel.location == anchor + engine.displayed.utf16.count
    }

    private func backspace(_ client: TextClient) -> Bool {
        guard !engine.isEmpty else { return false }
        if terminal {
            let handled = sendKeystrokes(engine.backspace(), client)
            if engine.isEmpty { terminal = false }
            return handled
        }
        if marked {
            _ = engine.backspace()
            client.setMarkedText(engine.displayed)
            if engine.isEmpty { marked = false }
            return true
        }
        let sel = client.selectedRange()
        guard let sel, inSync(sel) else {
            onAnomaly?("xoá lùi khi con trỏ (\(describe(sel))) không khớp từ đang gõ: bỏ từ")
            engine.reset()          // văn bản đã đổi ngoài tầm bộ gõ (vd. Cmd+A): bỏ từ đang gõ
            return false
        }
        if sel.length > 0 { return false }   // chỉ xoá phần gợi ý tự động đang bôi đen sau từ
        return perform(engine.backspace(), client, retry: nil)
    }

    private func breakWord(_ client: TextClient) {
        guard !engine.isEmpty else { return }
        let (text, action) = engine.finishWord()
        if marked {
            client.insertText(text)
        } else if terminal {
            _ = sendKeystrokes(action, client)
        } else if case let .replace(old, new) = action {
            _ = replace(old, new, client)
        }
        marked = false
        terminal = false
        clearWrites()
    }

    /// Terminal gửi ngay mỗi ký tự xuống chương trình đang chạy (shell...), không có văn bản để thay hay
    /// đọc lại. Thay vào đó gửi đi như người gõ phím: ký tự xoá lùi (DEL, 0x7f — đúng mã phím Delete gửi
    /// xuống terminal) cho phần khác nhau rồi đến phần chữ mới, vd. "tiê" + "s" → DEL + "ế".
    /// Không gạch chân nên shell thấy chữ ngay (gợi ý tự động của zsh, fish… vẫn hiện).
    /// Bộ gõ không kiểm tra được màn hình: từ đang gõ bị bỏ khi gặp phím khác (mũi tên, Enter, click...).
    private func sendKeystrokes(_ action: Action, _ client: TextClient) -> Bool {
        guard case let .replace(old, new) = action else { return false }
        let common = zip(old, new).prefix(while: { $0 == $1 }).count
        // Mỗi DEL xoá một ký tự hiển thị trên dòng lệnh.
        let deletes = old.count - common
        let insert = String(new.dropFirst(common))
        guard deletes > 0 || !insert.isEmpty else { return true }
        client.insertText(String(repeating: "\u{7f}", count: deletes) + insert)
        onTrace?("terminal: gửi xoá lùi ×\(deletes) + \(insert.count) ký tự")
        wordReplaced = true
        return true
    }

    private func perform(_ action: Action, _ client: TextClient, retry ch: Character?) -> Bool {
        guard case let .replace(old, new) = action else {
            clearWrites()   // ứng dụng tự xử lý phím này (và cập nhật lại nội dung)
            return false
        }
        if replace(old, new, client, typed: ch) { return true }
        // Không khớp với màn hình: đọc lại từ trước con trỏ rồi xử lý phím này tiếp từ đó.
        resync(client)
        onAnomaly?("đọc lại từ trên màn hình: \(engine.isEmpty ? "không nhận được từ nào" : "được \(engine.displayed.count) ký tự")")
        guard let ch else { engine.reset(); return false }
        if let a = engine.process(ch), case let .replace(o, n) = a {
            if replace(o, n, client, typed: ch) { return true }
            onAnomaly?("thay lại vẫn thất bại: bỏ từ, phím đi thẳng vào ứng dụng")
            engine.reset()
        }
        return false
    }

    /// Bỏ trạng thái hiện tại, nạp lại từ đang nằm ngay trước con trỏ (nếu đọc được).
    private func resync(_ client: TextClient) {
        engine.reset()
        clearWrites()
        guard let sel = client.selectedRange() else { return }
        anchor = sel.location
        guard sel.location > 0 else { return }
        let len = min(sel.location, 16)
        guard let text = client.text(location: sel.location - len, length: len) else { return }
        let word = String(text.reversed().prefix(while: { $0.isLetter }).reversed())
        // Chỉ nạp khi thấy trọn từ (đứng sau ký tự không phải chữ, hoặc ở đầu văn bản).
        guard !word.isEmpty, word.utf16.count < len || len == sel.location else { return }
        if engine.seed(word) { anchor = sel.location - word.utf16.count }
    }

    /// `typed`: ký tự của phím vừa bấm (nếu việc thay đổi do phím đó gây ra).
    private func replace(_ old: String, _ new: String, _ client: TextClient, typed: Character? = nil) -> Bool {
        let oldLen = old.utf16.count
        guard let sel = client.selectedRange(), sel.location >= oldLen,
              sel.location == anchor + oldLen else {
            let sel = client.selectedRange()
            onAnomaly?("thay chữ thất bại: con trỏ ở \(describe(sel)), cần \(anchor + oldLen)")
            return false
        }
        var stale = false
        if oldLen > 0, let current = client.text(location: sel.location - oldLen, length: oldLen), current != old {
            // VS Code (Monaco) không cập nhật nội dung cho bộ gõ sau các lần thay của bộ gõ cho tới khi có
            // phím thường xen vào: vẫn đọc ra chữ trước các lần thay đó (vd. "u" → "ư" → "ừ", gõ tiếp "f" vẫn
            // đọc thấy "u"). Coi như khớp, nếu không thì phím bị nuốt ("ass" → "á", "uwff" → "ù").
            guard lastWritten == old, writesBefore.contains(current) else {
                onAnomaly?("thay chữ thất bại: chữ trên màn hình khác trạng thái bộ gõ (\(oldLen) ký tự)")
                return false
            }
            stale = true
        }
        // Chỉ thay phần khác nhau để ứng dụng phải làm ít việc nhất.
        var common = 0
        var oi = old.startIndex, ni = new.startIndex
        while oi < old.endIndex, ni < new.endIndex, old[oi] == new[ni] {
            common += old[oi].utf16.count
            oi = old.index(after: oi)
            ni = new.index(after: ni)
        }
        let deleteLen = oldLen - common
        let insert = String(new[ni...])
        let start = sel.location - deleteLen
        // Vùng đang bôi đen sau từ (gợi ý tự động) cũng bị thay luôn.
        let length = deleteLen + sel.length
        if qtApp, let typed, insert == String(typed), length > 0 {
            // Chuỗi thay vào trùng ký tự phím vừa bấm (vd. "ơ" + "[" -> "[", "ư" + "w" -> "w"): ứng dụng Qt
            // (Telegram...) coi đó là nhấn phím thường, bỏ qua vùng cần thay (và bỏ qua cả lệnh thay bằng
            // chuỗi rỗng) -> "ơ[". Đi qua marked text thì Qt xử lý theo đường của bộ gõ.
            // Chỉ dùng cho Qt: ô nhập liệu trong trang web (Chrome, Electron) lại bỏ qua vùng cần thay
            // của marked text, còn cách thay trực tiếp thì đúng.
            client.replaceViaMarkedText(location: start, length: length, with: insert)
        } else {
            client.replaceText(location: start, length: length, with: insert)
        }
        onTrace?("thay: xoá \(deleteLen), chèn \(insert.utf16.count)" + (sel.length > 0 ? ", kèm \(sel.length) ký tự gợi ý" : "") +
                 (qtApp && insert == typed.map { String($0) } && length > 0 ? " (Qt: qua marked text)" : "") +
                 (stale ? " (ứng dụng báo chữ cũ)" : ""))
        writesBefore.append(old)
        lastWritten = new
        wordReplaced = true
        return true
    }

    private func describe(_ sel: (location: Int, length: Int)?) -> String {
        guard let sel else { return "không rõ" }
        return sel.length > 0 ? "\(sel.location)+\(sel.length)" : "\(sel.location)"
    }

    private func clearWrites() {
        writesBefore.removeAll()
        lastWritten = nil
    }
}
