# Vietlott 6/45 - Data Tool & Web Scraper (Flutter & Dart)

Ứng dụng cào, kiểm tra và bóc tách dữ liệu kết quả xổ số **Vietlott Mega 6/45** từ trang web chính thức:
`https://vietlott.vn/vi/trung-thuong/ket-qua-trung-thuong/645`

Phát triển bằng **Dart & Flutter**, hỗ trợ cả giao diện đồ họa hiện đại (**GUI Dashboard**) và công cụ dòng lệnh (**CLI**).

---

## 🌟 Tính Năng Nổi Bật

1. **🚀 Worker Pool High-Performance Scraper**:
   - Sử dụng mô hình xử lý bất đồng bộ Worker Pool với **10 worker song song** (tùy chỉnh 1 - 20 workers).
   - Tự động retries khi gặp lỗi mạng và có chế độ tự động bỏ qua các file đã tải.
   - Tự động nhận diện kỳ mới nhất (**Auto-Detect End ID**) dựa trên dữ liệu thô hiện có.

2. **📜 Định Dạng File Text Đẹp & Sạch**:
   - Tự động loại bỏ mã script/style rỗng, căn chỉnh văn bản gọn gàng, chia từng khối thông tin theo dòng dễ đọc trong thư mục `vietlott_645_raw/`.

3. **🔍 Checker (Kiểm Tra File Thiếu & Lỗi)**:
   - Quét toàn bộ dải kỳ quay từ Start ID đến End ID.
   - Phát hiện các kỳ chưa tải, file rỗng 0-byte hoặc file bị lỗi HTML.
   - Xuất danh sách các kỳ thiếu vào file `missing.txt`.

4. **🔁 Cào Bù (Scrape Missing List)**:
   - Đọc danh sách từ file `missing.txt` và chỉ tiến hành cào bù các kỳ còn thiếu mà không cần cào lại từ đầu.

5. **📅 Thuật Toán Âm Lịch & Thứ Trong Tuần (Lunar Calculator)**:
   - Tính thứ trong tuần: `mon`, `tue`, `wed`, `thu`, `fri`, `sat`, `sun`.
   - Chuyển đổi Dương lịch sang Âm lịch (thuật toán Hồ Ngọc Đức, múi giờ Việt Nam +7) với nhãn tháng nhuận (`a!`) hoặc tháng thường (`al`).

6. **⚙️ Parser (Bóc Tách Dữ Liệu → vietlott_6-45.txt)**:
   - Đọc toàn bộ file thô trong `vietlott_645_raw/` và trích xuất thành dòng cơ sở dữ liệu định dạng chuẩn.

7. **💻 Giao Diện GUI Modern Slate Navy & Console Log Thời Gian Thực**:
   - Bảng điều khiển trực quan với các nút bấm chức năng: **Scraper**, **Cào Bù**, **Checker**, **Parser**, **Folder**.
   - Khung xem Log màu tối với bộ lọc log, tự động cuộn (Auto-scroll), sao chép và xóa log.
   - Hiển thị tiến trình %, tốc độ cào (trang/giây), đếm thời gian và trạng thái từng worker theo thời gian thực.

---

## 📄 Định Dạng File Dữ Liệu Đầu Ra (`vietlott_6-45.txt`)

Mỗi dòng biểu diễn kết quả của 1 kỳ quay thưởng:

```text
#01544-02/08/2026/sun/(20/06/2026al)-031220252737-29.649.534.500-1-28-1470-22884
```

| Phần dữ liệu | Ví dụ | Ý nghĩa |
|---|---|---|
| Mã kỳ quay | `#01544` | Kỳ quay thưởng 5 chữ số |
| Ngày quay | `02/08/2026` | Ngày mở thưởng (Dương lịch `dd/mm/yyyy`) |
| Thứ trong tuần | `sun` | Thứ mở thưởng (`sun`, `wed`, `fri`...) |
| Ngày Âm lịch | `(20/06/2026al)` | Ngày Âm lịch (`al`: tháng thường, `a!`: tháng nhuận) |
| Bộ số kết quả | `031220252737` | 6 số trúng thưởng ghép liền (mỗi số 2 chữ số) |
| Giá trị Jackpot | `29.649.534.500` | Giá trị giải Jackpot (đồng) |
| Số giải Jackpot | `1` | Số lượng vé trúng giải Jackpot |
| Số giải Nhất | `28` | Số lượng vé trúng giải Nhất |
| Số giải Nhì | `1470` | Số lượng vé trúng giải Nhì |
| Số giải Ba | `22884` | Số lượng vé trúng giải Ba |

---

## 🚀 Hướng Dẫn Sử Dụng

### 1. Cài Đặt Bằng File MSI (Dành Cho Windows User)
- Bạn chỉ cần chạy file installer: `vietlott_645_scraper_1.0.0.msi` (nằm ngoài màn hình Desktop hoặc thư mục `dist/`).
- Ứng dụng sẽ tự động được cài vào `C:\Program Files\Vietlott 6-45 Data Tool\` và tạo lối tắt trên Desktop & Start Menu.

---

### 2. Chạy Giao Diện Đồ Họa (GUI) Từ Mã Nguồn

```bash
# Mở ứng dụng chế độ Debug:
flutter run -d windows

# Mở ứng dụng chế độ Release:
flutter run -d windows --release
```

---

### 3. Sử Dụng Công Cụ Dòng Lệnh (CLI)

Bạn có thể cào hoặc xử lý dữ liệu trực tiếp trong Terminal bằng script `bin/scrape.dart`:

```bash
# 🚀 1. Cào dữ liệu theo dải kỳ (Mặc định từ kỳ 1 -> 1544, 10 workers):
dart run bin/scrape.dart scraper --start=1 --end=1544 --workers=10 --out=vietlott_645_raw

# 🔍 2. Kiểm tra file thiếu/lỗi và tạo file missing.txt:
dart run bin/scrape.dart checker --start=1 --end=1544 --out=vietlott_645_raw

# 🔁 3. Cào bù các kỳ trong missing.txt:
dart run bin/scrape.dart missing --workers=10 --out=vietlott_645_raw

# ⚙️ 4. Bóc tách dữ liệu xuất ra file vietlott_6-45.txt:
dart run bin/scrape.dart parser --out=vietlott_645_raw
```

---

## 📦 Hướng Dẫn Tự Đóng Gói Bộ Cài `.msi` (WiX Toolset)

Dự án có sẵn kịch bản đóng gói WiX Toolset tại thư mục `wix/`:

```powershell
# 1. Biên dịch bản Release Windows:
flutter build windows --release

# 2. Thu hoạch file cài đặt bằng heat.exe:
C:\tools\wix3\bin\heat.exe dir "build\windows\x64\runner\Release" -cg ReleaseComponents -dr INSTALLFOLDER -scom -sreg -sfrag -srd -gg -win64 -out wix/release_files.wxs

# 3. Biên dịch kịch bản WiX:
C:\tools\wix3\bin\candle.exe -out wix\ wix\main.wxs wix\release_files.wxs

# 4. Liên kết đóng gói ra file MSI:
C:\tools\wix3\bin\light.exe -sice:ICE80 -sice:ICE60 -b "build\windows\x64\runner\Release" -out dist\vietlott_645_scraper_1.0.0.msi wix\main.wixobj wix\release_files.wixobj
```

---

## 📁 Cấu Trúc Dự Án

```text
viet_lott_645_scraper/
├── bin/
│   └── scrape.dart             # Script điều khiển dòng lệnh CLI
├── lib/
│   ├── main.dart               # Entrypoint ứng dụng Flutter
│   ├── models/
│   │   ├── log_entry.dart      # Data model cho nhật ký log
│   │   └── scraper_state.dart  # Data model trạng thái worker & tiến trình
│   ├── services/
│   │   ├── scraper_engine.dart # Động cơ cào dữ liệu Worker Pool
│   │   ├── checker_service.dart# Dịch vụ kiểm tra file thiếu
│   │   ├── parser_service.dart # Dịch vụ bóc tách xuất vietlott_6-45.txt
│   │   ├── logger_service.dart # Dịch vụ ghi log thời gian thực
│   │   └── lunar_calculator.dart# Thuật toán chuyển đổi Âm lịch
│   └── ui/
│       └── scraper_dashboard.dart # Giao diện đồ họa chính Dashboard
├── wix/                        # Kịch bản đóng gói bộ cài Windows MSI
├── dist/                       # Thư mục chứa bộ cài .msi hoàn chỉnh
└── pubspec.yaml                # Khai báo thư viện & cấu hình Flutter
```
