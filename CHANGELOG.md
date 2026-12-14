# Nhật ký thay đổi

Mỗi phiên bản là một mục `## <phiên bản> — <ngày>`. Nội dung của mục được dùng nguyên văn làm release
note trên trang GitHub Releases (workflow `Release`). Phiên bản phải khớp `MARKETING_VERSION` trong
`project.yml`.

## 1.11.5 — 2026-12-14

### Thay đổi
- Nhật ký chẩn đoán (`~/Library/Logs/GTV/gtv.log`) để gửi kèm khi báo lỗi: menu GTV → "Mở nhật ký chẩn
  đoán…". Không ghi nội dung gõ, chỉ ghi sự kiện (phiên bản, cài đặt, đổi bộ gõ, cách gõ cho từng ứng
  dụng, Secure Input, cập nhật, lỗi). Ghi kèm các trường hợp bất thường khi gõ, và 300 phím gần nhất
  (chỉ loại phím và việc bộ gõ đã làm) lúc mở nhật ký, cùng báo cáo crash gần đây của GTV.

### Sửa lỗi
- Bản 1.11.4 cài trước ngày 09/12 không có nhật ký chẩn đoán dù release note có ghi: tính năng này được
  thêm vào bản 1.11.4 sau khi đã phát hành nên tự động cập nhật không đưa tới máy đã cài. Từ giờ mỗi
  lần phát hành đều tăng phiên bản.

## 1.11.4 — 2026-12-03

### Thay đổi
- Hỗ trợ terminal Herdr (gõ không gạch chân như các terminal khác). Herdr được tự thêm vào danh sách
  "Chế độ terminal" một lần, kể cả khi đã từng chỉnh danh sách này.
- Ứng dụng không báo vị trí con trỏ cho bộ gõ (vd. terminal mới chưa có trong danh sách) trước đây không gõ
  được tiếng Việt; giờ GTV tự nhận ra sau vài phím và gõ bằng gạch chân.

### Sửa lỗi
- Sau khi cập nhật, menu đã báo phiên bản mới nhưng bộ gõ vẫn chạy code cũ (các lỗi đã sửa vẫn còn) cho
  tới khi thoát GTV rồi mở lại. Nguyên nhân: macOS mở lại bộ gõ từ file cũ đúng lúc đang chép bản mới.
- Cập nhật bằng tay (kéo GTV.app mới từ DMG vào Applications) mà không mở lại GTV thì bộ gõ cũ vẫn chạy
  cho tới khi thoát GTV. Giờ GTV tự nhận ra bản mới và cập nhật bộ gõ (áp dụng cho các lần cập nhật từ
  bản 1.11.4 trở đi).

## 1.11.3 — 2026-12-03

### Thay đổi
- VS Code, Cursor, Windsurf, VSCodium: gõ được tiếng Việt trong terminal tích hợp mà không cần gạch chân;
  GTV tự nhận ra đang gõ ở terminal hay editor. Từ đầu tiên gõ ngay sau khi chuyển vào terminal có thể
  chưa kịp nhận ra nếu cần thêm dấu ngay ở 2–3 phím đầu (vd. `ass`).

### Sửa lỗi
- VS Code: khi không dùng gạch chân, các lần biến đổi liên tiếp làm mất phím hoặc mất dấu (vd. `ass` ra
  `á` thay vì `as`, `owf` ra `ò` thay vì `ờ`, `ừ` gõ thêm `f` ra `ù` thay vì `ưf`).
- Bật "Chế độ terminal" cho ứng dụng không phải terminal (VS Code, Telegram, trình duyệt…) làm chữ bị
  chèn ký tự lạ hoặc dấu cách (`ass` ra `a á ass`). Giờ chế độ terminal chỉ có tác dụng với terminal
  thật, ứng dụng khác vẫn gõ như thường; mục này chỉ hiện trong menu khi đang ở terminal.

## 1.11.2 — 2026-11-11

### Thay đổi
- Terminal (Terminal, iTerm2, Ghostty, kitty, Alacritty, WezTerm, Warp…): gõ tiếng Việt không còn gạch
  chân. Chữ được gửi xuống shell ngay nên gợi ý tự động (zsh-autosuggestions, fish…) hiện bình thường,
  không phải bấm Tab.
- Menu GTV: thêm "Chế độ terminal cho <ứng dụng>" để bật cho terminal chưa có trong danh sách. Nếu một
  terminal gõ bị lỗi, bật "Dùng gạch chân cho <ứng dụng>" để quay lại cách cũ.

### Sửa lỗi
- Sau khi GTV cập nhật hoặc khởi động lại, cửa sổ đang mở chưa áp dụng cài đặt riêng của ứng dụng
  (loại trừ, gạch chân) cho tới khi chuyển sang ứng dụng khác.

## 1.11.1 — 2026-10-12

### Sửa lỗi
- Xoá lùi vào một từ đã gõ xong rồi gõ tiếp dấu không có tác dụng (vd. `hoir ` → xoá còn `hoi` → gõ `r`
  ra `hoir` thay vì `hỏi`).

## 1.11 — 2026-10-09

### Tính năng mới
- Tự động cập nhật: GTV tự kiểm tra bản mới khi khởi động và mỗi 24 giờ. Khi có bản mới, hiện thông
  báo kèm nội dung cập nhật, có thể cài ngay, bỏ qua phiên bản đó hoặc nhắc sau.
- Menu GTV: thêm "Kiểm tra cập nhật…" và tuỳ chọn "Tự động kiểm tra cập nhật".

## 1.10.5 — 2026-10-06

### Sửa lỗi
- Telex: gõ `ww`, `[[`, `]]` trong ô nhập liệu của trang web (Chrome, ô "Ask Google"…) và các ứng dụng
  Electron như Claude desktop ra `ưw`, `ơ[`, `ư]` thay vì `w`, `[`, `]`.

## 1.10.4 — 2026-10-05

### Sửa lỗi
- Telegram Desktop: gõ `[[`, `]]`, `ww` ra `ơ[`, `ư]`, `ưw`.

## 1.10.3 — 2026-10-05

### Thay đổi
- Telex: gõ `[` hai lần ra dấu `[` (thay vì `ơơ`), tương tự `]` → `]`, `{` → `{`, `}` → `}`.

## 1.10.2 — 2026-10-03

### Sửa lỗi
- Sau khi gập máy (hoặc máy ngủ) rồi mở lại, bộ gõ ở lại ABC thay vì quay về GTV.

## 1.10.1 — 2026-10-03

### Thay đổi
- Kiểu viết thân mật luôn bật, bỏ tuỳ chọn trong menu.

## 1.10 — 2026-10-03

### Tính năng mới
- Hỗ trợ kiểu viết thân mật: `zậy`, `zị`, `dzô`, `qá` (phụ âm đầu `z`, `dz`, `q` không cần `u`).

## 1.9.3 — 2026-10-02

### Sửa lỗi
- Khoá màn hình rồi mở khoá, bộ gõ ở lại ABC thay vì quay về GTV.

## 1.9.2 — 2026-10-02

### Tính năng mới
- Hiện phiên bản trong menu GTV.

## 1.9 — 2026-10-02

### Thay đổi
- Icon bộ gõ cùng kích thước với icon ABC; icon ứng dụng trong danh sách loại trừ.
- Lần cài đầu: nếu không bật được bộ gõ, hiện hướng dẫn thêm bằng tay.

## 1.8 — 2026-10-02

### Tính năng mới
- Tự chọn GTV khi đăng nhập (tắt được trong menu).

## 1.7 — 2026-10-02

### Thay đổi
- Tiếng Anh là một chế độ của GTV ("English (GTV)"): chuyển Anh/Việt không còn nháy cửa sổ.
- Âm báo của hệ thống khi chuyển Anh/Việt (tắt được trong menu).

## 1.6 — 2026-10-02

### Thay đổi
- Phím chuyển Anh/Việt mặc định là ⌘⇧ (Command + Shift); thêm lựa chọn ⌥⇧.
- Mặc định đặt dấu kiểu cũ (`hòa`, `thúy`).
- Danh sách ứng dụng loại trừ hiện dạng menu con.

## 1.5 — 2026-10-02

### Thay đổi
- Mọi cài đặt nằm trong menu bộ gõ của macOS; biểu tượng V/E riêng thành tuỳ chọn.
- Ứng dụng loại trừ không bao giờ gõ tiếng Việt.

## 1.4 — 2026-10-02

### Tính năng mới
- Ứng dụng không gõ tiếng Việt (vd. IDE): tự chuyển sang tiếng Anh khi dùng ứng dụng đó.

## 1.0 – 1.3 — 2026-10-02

### Tính năng mới
- Bộ gõ tiếng Việt cho macOS: Telex, VNI, Telex đơn giản; Unicode dựng sẵn, Unicode tổ hợp, TCVN3.
- Không gạch chân chữ đang gõ; không lỗi "dđ" ở thanh địa chỉ trình duyệt.
- Tự khôi phục từ tiếng Anh, bỏ dấu tự do, gõ lặp để huỷ dấu.
- App riêng: mở GTV là tự cài và chọn bộ gõ; phím tắt chuyển Anh/Việt.
