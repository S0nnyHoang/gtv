import XCTest
@testable import VietEngine

/// Ô nhập liệu giả, mô phỏng hành vi của ứng dụng thật.
private final class Field: TextClient {
    var units: [UInt16] = []          // văn bản (UTF-16)
    var sel = (location: 0, length: 0)
    var readable = true               // ứng dụng có cho đọc văn bản không
    var suggestions: [String] = []    // gợi ý tự động kiểu thanh địa chỉ
    /// Mô phỏng ứng dụng Qt (Telegram): chuỗi chèn vào trùng ký tự phím đang bấm thì bị coi là nhấn
    /// phím thường — bỏ qua vùng cần thay, chèn tại con trỏ.
    var qtStyle = false
    /// Mô phỏng ô nhập liệu trong trang web (Chrome, Electron): marked text bỏ qua vùng cần thay,
    /// đặt tại con trỏ; thay trực tiếp thì đúng.
    var chromiumStyle = false
    /// Mô phỏng terminal: không cho biết con trỏ, không đọc/thay được; mọi ký tự gửi xuống shell ngay,
    /// DEL (0x7f) xoá ký tự cuối dòng lệnh.
    var terminalStyle = false
    /// Mô phỏng VS Code: sau khi bộ gõ thay chữ, đọc văn bản vẫn ra nội dung cũ cho tới phím thường tiếp theo.
    var staleAfterReplace = false
    /// Mô phỏng terminal xterm.js trong VS Code: mọi chữ vào ô nhập được gửi ngay xuống shell (DEL xoá một
    /// ký tự), ô nhập chỉ còn chữ vừa nhận; thay một đoạn thì shell nhận thêm chữ mới chứ không xoá gì.
    var xtermStyle = false
    var detectEmbedded = false
    /// Mô phỏng ô nhập liệu không báo con trỏ (Herdr): luôn ở 0, không đọc được chữ, chữ đi thẳng xuống shell.
    var cursorlessStyle = false
    private var shell = ""
    private var staleUnits: [UInt16]?
    private var currentKey: Character?

    let session = Session()
    var options = EngineOptions()

    var text: String { xtermStyle || cursorlessStyle ? shell : String(decoding: units, as: UTF16.self) }

    // MARK: TextClient
    func selectedRange() -> (location: Int, length: Int)? {
        if cursorlessStyle { return (0, 0) }
        return terminalStyle ? nil : sel
    }
    func text(location: Int, length: Int) -> String? {
        let units = staleUnits ?? self.units
        guard readable, !terminalStyle, !cursorlessStyle, location >= 0, location + length <= units.count else { return nil }
        return String(decoding: units[location..<location + length], as: UTF16.self)
    }
    func replaceText(location: Int, length: Int, with s: String) {
        if terminalStyle || xtermStyle || cursorlessStyle { insertAtCursor(s); return }   // bỏ qua vùng cần thay
        if staleAfterReplace, staleUnits == nil { staleUnits = units }
        if qtStyle, let k = currentKey, s == String(k) || s.isEmpty {
            // Qt: chuỗi trùng phím đang bấm -> coi như phím thường; chuỗi rỗng -> bị bỏ qua.
            if !s.isEmpty { insertAtCursor(s) }
            return
        }
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        sel = (location + s.utf16.count, 0)
        autocomplete()
    }
    func setMarkedText(_ text: String) {}
    func replaceViaMarkedText(location: Int, length: Int, with s: String) {
        if chromiumStyle { insertAtCursor(s); return }
        // Qt và ứng dụng Cocoa: marked text thay đúng vùng, sau đó chốt.
        units.replaceSubrange(location..<location + length, with: Array(s.utf16))
        sel = (location + s.utf16.count, 0)
    }
    func insertText(_ text: String) { insertAtCursor(text) }

    private func insertAtCursor(_ text: String) {
        staleUnits = nil
        if xtermStyle || cursorlessStyle {
            for c in text { if c == "\u{7f}" { if !shell.isEmpty { shell.removeLast() } } else { shell.append(c) } }
            units = Array(text.utf16.suffix(1))
            sel = (units.count, 0)
            return
        }
        if terminalStyle {
            var line = self.text
            for c in text { if c == "\u{7f}" { if !line.isEmpty { line.removeLast() } } else { line.append(c) } }
            units = Array(line.utf16)
            sel = (units.count, 0)
            return
        }
        units.replaceSubrange(sel.location..<sel.location + sel.length, with: Array(text.utf16))
        sel = (sel.location + text.utf16.count, 0)
        autocomplete()
    }

    // MARK: Thao tác của người dùng
    func type(_ keys: String) {
        for k in keys {
            currentKey = k
            if !session.handle(.char(k), self, options: options, forceMarked: false, qtApp: qtStyle,
                              terminal: terminalStyle, embeddedTerminalDetection: detectEmbedded) {
                insertText(String(k))        // ứng dụng tự xử lý phím
            }
            currentKey = nil
        }
    }

    func backspace() {
        if session.handle(.backspace, self, options: options, forceMarked: false, qtApp: qtStyle,
                          terminal: terminalStyle, embeddedTerminalDetection: detectEmbedded) { return }
        if terminalStyle || xtermStyle || cursorlessStyle { insertAtCursor("\u{7f}"); return }
        if sel.length > 0 {
            units.removeSubrange(sel.location..<sel.location + sel.length)
        } else if sel.location > 0 {
            let before = String(decoding: units[0..<sel.location], as: UTF16.self)
            let n = before.last!.utf16.count
            units.removeSubrange(sel.location - n..<sel.location)
            sel.location -= n
        }
        sel.length = 0
    }

    /// Cmd+A — ứng dụng tự xử lý, bộ gõ không thấy.
    func selectAll() { sel = (0, units.count) }

    private func autocomplete() {
        let t = text
        guard sel.location == units.count, !t.isEmpty,
              let s = suggestions.first(where: { $0.hasPrefix(t) && $0 != t }) else { return }
        let rest = Array(s.utf16.dropFirst(units.count))
        units += rest
        sel.length = rest.count
    }
}

final class SessionTests: XCTestCase {
    func testTypingThroughSession() {
        let f = Field()
        f.type("Tooi yeeu tieengs Vieetj, ddepj lawms!")
        XCTAssertEqual(f.text, "Tôi yêu tiếng Việt, đẹp lắm!")
    }

    /// Gõ, Cmd+A, Delete, gõ lại — bộ gõ không thấy Cmd+A.
    func testSelectAllDeleteRetype() {
        let cases: [(String, String, String)] = [
            ("uw", "uw", "ư"), ("ow", "ow", "ơ"), ("ee", "ee", "ê"), ("w", "w", "ư"),
            ("oo thees", "oo", "ô"), ("dd", "dd", "đ"), ("vieetj", "aa", "â"),
        ]
        for readable in [true, false] {
            for (first, again, expected) in cases {
                let f = Field()
                f.readable = readable
                f.type(first)
                f.selectAll()
                f.backspace()
                f.type(again)
                XCTAssertEqual(f.text, expected, "\(first) -> \(again), readable=\(readable)")
            }
        }
    }

    /// Cmd+A rồi gõ đè luôn (không xoá).
    func testSelectAllOverwrite() {
        for readable in [true, false] {
            let f = Field()
            f.readable = readable
            f.type("ow")
            f.selectAll()
            f.type("uw")
            XCTAssertEqual(f.text, "ư", "readable=\(readable)")
        }
    }

    /// Thanh địa chỉ có gợi ý tự động đang bôi đen sau con trỏ.
    func testAutocomplete() {
        let f = Field()
        f.suggestions = ["dantri.com.vn", "oops.com", "tuoitre.vn"]
        f.type("dd")
        XCTAssertEqual(f.text, "đ")
        let g = Field()
        g.suggestions = f.suggestions
        g.type("oo")
        XCTAssertEqual(g.text, "ô")
        let h = Field()
        h.suggestions = f.suggestions
        h.type("tuoi")
        XCTAssertEqual(h.text, "tuoitre.vn")
        h.type("o")                          // gợi ý "tre.vn" đang bôi đen bị thay luôn
        XCTAssertEqual(h.text, "tuôi")
    }

    /// Backspace khi có gợi ý tự động: chỉ xoá gợi ý, từ đang gõ giữ nguyên.
    func testBackspaceOnSuggestion() {
        let f = Field()
        f.suggestions = ["vietnamnet.vn"]
        f.type("vie")
        XCTAssertEqual(f.text, "vietnamnet.vn")
        f.backspace()
        XCTAssertEqual(f.text, "vie")
        f.type("e")
        XCTAssertEqual(f.text, "viê")
    }

    /// Văn bản đổi ngoài tầm bộ gõ (Cmd+Z, dán...) ở giữa từ.
    func testExternalEdit() {
        let f = Field()
        f.type("tieng")
        f.units = Array("xin chao".utf16)
        f.sel = (8, 0)
        f.type("f")
        XCTAssertEqual(f.text, "xin chào")
    }

    /// Telegram (Qt): "[[" từng ra "ơ[" vì chuỗi thay vào trùng ký tự phím vừa bấm.
    func testQtStyleApp() {
        let cases: [(String, String)] = [
            ("[[", "["), ("]]", "]"), ("[[[", "[["), ("ww", "w"), ("t[[", "t["),
            ("vieetj", "việt"), ("dduwowngf", "đường"), ("ass", "as"), ("aaa", "aa"),
        ]
        for (keys, expected) in cases {
            let f = Field()
            f.qtStyle = true
            f.type(keys)
            XCTAssertEqual(f.text, expected, keys)
        }
    }

    /// Ô nhập liệu trong trang web (ô "Ask Google" của Chrome, Claude desktop): bản 1.10.4 dùng marked
    /// text cho "[[" ở mọi ứng dụng nên ra "ơ[". Chỉ ứng dụng Qt mới dùng marked text.
    func testChromiumWebField() {
        let cases: [(String, String)] = [
            ("[[", "["), ("]]", "]"), ("ww", "w"), ("t[[", "t["), ("vieetj", "việt"), ("dduwowngf", "đường"),
        ]
        for (keys, expected) in cases {
            let f = Field()
            f.chromiumStyle = true
            f.type(keys)
            XCTAssertEqual(f.text, expected, keys)
        }
    }

    /// Xoá lùi vào một từ đã gõ xong rồi gõ tiếp: "hoirr " → xoá " ", "r" → "hoi" → gõ "r" → "hỏi".
    func testContinueWordAfterBackspace() {
        let f = Field()
        f.type("hoirr ")
        XCTAssertEqual(f.text, "hoir ")
        f.backspace(); f.backspace()
        XCTAssertEqual(f.text, "hoi")
        f.type("r")
        XCTAssertEqual(f.text, "hỏi")

        let g = Field()
        g.type("viet ")
        g.backspace(); g.backspace()          // "vie"
        g.type("etj")
        XCTAssertEqual(g.text, "việt")

        let h = Field()
        h.type("toi ")
        h.backspace()                         // xoá dấu cách, còn "toi"
        h.type("f")
        XCTAssertEqual(h.text, "tòi")

        // Gõ sau dấu cách vẫn là từ mới, không nối vào từ trước
        let k = Field()
        k.type("toi f")
        XCTAssertEqual(k.text, "toi f")

        // Ứng dụng không cho đọc văn bản: không đọc lại được, gõ như từ mới (không ghi sai chỗ)
        let m = Field()
        m.readable = false
        m.type("hoirr ")
        m.backspace(); m.backspace()
        m.type("r")
        XCTAssertEqual(m.text, "hoir")
    }

    func testBackspaceInWord() {
        let f = Field()
        f.type("vieetj")
        f.backspace()
        f.backspace()
        XCTAssertEqual(f.text, "vi")
        f.type("eets")
        XCTAssertEqual(f.text, "viết")
    }

    /// Terminal: gửi DEL + chữ mới, không gạch chân, không cần đọc màn hình.
    func testTerminal() {
        let f = Field()
        f.terminalStyle = true
        f.type("Tooi yeeu tieengs Vieetj, ddepj lawms! ")
        XCTAssertEqual(f.text, "Tôi yêu tiếng Việt, đẹp lắm! ")
        f.type("hoaf ")   // dấu đặt lại vị trí khi gõ tiếp
        XCTAssertEqual(f.text, "Tôi yêu tiếng Việt, đẹp lắm! hòa ")

        let v = Field()
        v.terminalStyle = true
        v.options.method = .vni
        v.type("tie6ng1 Vie65t git status")
        XCTAssertEqual(v.text, "tiếng Việt git status")

        // Xoá lùi giữa từ rồi gõ tiếp; tự khôi phục từ tiếng Anh; "ww" -> "w"
        let b = Field()
        b.terminalStyle = true
        b.type("vieetj")
        b.backspace(); b.backspace()
        b.type("eets ls -la ww")
        XCTAssertEqual(b.text, "viết ls -la w")
        let r = Field()
        r.terminalStyle = true
        r.type("cd tesst ")
        XCTAssertEqual(r.text, "cd test ")
    }

    /// VS Code: đọc văn bản ngay sau lần thay của bộ gõ vẫn ra nội dung cũ.
    func testStaleAfterReplace() {
        let cases = [("ass", "as"), ("aas", "ấ"), ("aaa", "aa"), ("owf", "ờ"), ("ddaaf", "đầ"),
                     ("uwowf", "ườ"), ("nguwowif", "người"), ("tieengs Vieetj", "tiếng Việt"),
                     ("vieetj", "việt"), ("uwff", "ưf"), ("owff", "ơf"), ("ooff", "ôf"),
                     ("aaff", "âf"), ("ddaaff", "đâf"), ("uwf", "ừ"), ("aass", "âs")]
        for (keys, expected) in cases {
            let f = Field()
            f.staleAfterReplace = true
            f.type(keys)
            XCTAssertEqual(f.text, expected, keys)
        }
        let b = Field()
        b.staleAfterReplace = true
        b.type("vieetj")
        b.backspace(); b.backspace()
        b.type("eets")
        XCTAssertEqual(b.text, "viết")
    }

    /// Phím tắt/mũi tên… (ứng dụng tự xử lý).
    /// Terminal xterm.js trong VS Code: nhận ra sau vài phím rồi gõ như terminal.
    func testEmbeddedTerminal() {
        let f = Field()
        f.xtermStyle = true
        f.detectEmbedded = true
        f.type("echo tieengs Vieetj ddepj lawms ass owf uwff vieetj")
        f.backspace(); f.backspace()
        f.type("eets nguwowif")
        XCTAssertEqual(f.text, "echo tiếng Việt đẹp lắm as ờ ưf viết người")

        // Nhận ra ngay trong từ đầu tiên (trước khi phải thay chữ)
        let g = Field()
        g.xtermStyle = true
        g.detectEmbedded = true
        g.type("tieengs")
        XCTAssertEqual(g.text, "tiếng")

        // Phím có thể đổi chỗ focus (vd. chuyển sang editor) xoá kết luận
        _ = g.session.handle(.other, g, options: g.options, forceMarked: false, embeddedTerminalDetection: true)
        g.type(" ")
        XCTAssertEqual(g.text, "tiếng ")
    }

    /// Editor (con trỏ luôn tiến lên) không bao giờ bị coi là terminal nhúng: bật nhận diện vẫn gõ y hệt.
    func testEmbeddedDetectionKeepsEditorBehavior() {
        let inputs = ["tieengs Vieetj ddepj lawms ass owf uwff", "Tooi yeeu tieengs Vieetj, ddepj lawms!",
                      "nguwowif hoaf thuyr aaa ddaaf", "git status tesst [[ ]] ww"]
        for input in inputs {
            for stale in [false, true] {
                let plain = Field(), detect = Field()
                plain.staleAfterReplace = stale
                detect.staleAfterReplace = stale
                detect.detectEmbedded = true
                plain.type(input); detect.type(input)
                plain.backspace(); detect.backspace()
                plain.type("xs"); detect.type("xs")
                XCTAssertEqual(detect.text, plain.text, input)
                XCTAssertFalse(detect.text.contains("\u{7f}"), input)
            }
        }
        let a = Field()
        a.detectEmbedded = true
        a.suggestions = ["dantri.com.vn", "oops.com"]
        a.type("dd")
        XCTAssertEqual(a.text, "đ")
    }

    /// Ô nhập liệu không báo con trỏ (Herdr): nhận ra sau vài phím, các từ sau gõ bằng gạch chân.
    func testCursorlessField() {
        let f = Field()
        f.cursorlessStyle = true
        f.type("echo tieengs Vieetj ass owf ")
        XCTAssertEqual(f.text, "echo tiếng Việt as ờ ")
        // Phím mũi tên/Enter không xoá kết luận (vẫn là ô nhập liệu đó)
        _ = f.session.handle(.other, f, options: f.options, forceMarked: false)
        f.type("\r")
        f.type("ddaay laf ")
        XCTAssertEqual(f.text, "echo tiếng Việt as ờ \rđây là ")
        // Đổi ô nhập liệu (reset) thì quan sát lại từ đầu
        f.session.reset()
        f.type("hoaf ")
        XCTAssertEqual(f.text, "echo tiếng Việt as ờ \rđây là hoaf ")
    }

    /// Ô nhập liệu thường bắt đầu từ vị trí 0 (ô trống) không bị coi là không báo con trỏ.
    func testEmptyFieldNotCursorless() {
        let f = Field()
        f.type("tieengs Vieetj ass owf")
        f.selectAll(); f.backspace()
        f.type("aa ddaay laf hoaf")
        XCTAssertEqual(f.text, "â đây là hòa")
    }

    /// Chẩn đoán: báo bất thường khi văn bản đổi ngoài tầm bộ gõ, và không bao giờ kèm chữ đã gõ.
    func testDiagnosticsHooks() {
        let f = Field()
        var traces: [String] = [], anomalies: [String] = []
        f.session.onTrace = { traces.append($0) }
        f.session.onAnomaly = { anomalies.append($0) }
        f.type("vieetj")
        XCTAssertTrue(traces.contains { $0.hasPrefix("thay:") }, "\(traces)")
        f.selectAll()      // Cmd+A: bộ gõ không thấy
        f.backspace()
        XCTAssertFalse(anomalies.isEmpty)

        let g = Field()
        g.readable = false
        var gAnomalies: [String] = []
        g.session.onAnomaly = { gAnomalies.append($0) }
        g.type("ow")
        g.selectAll()
        g.type("uw")
        XCTAssertEqual(g.text, "ư")
        for message in traces + anomalies + gAnomalies {
            for word in ["vieetj", "việt", "viêt", "ơ", "ư", "uw", "ow"] {
                XCTAssertFalse(message.contains(word), "lộ nội dung gõ: \(message)")
            }
        }
    }
}
