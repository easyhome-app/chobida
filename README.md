# Chợ Bida (chobida.vn)

Chợ cơ bida cũ miền Trung. Web tĩnh (HTML, CSS, JS) + Supabase. Chạy trên Cloudflare Pages.

- `index.html`: trang chủ, lọc theo loại, "Gần bạn" (vị trí làm tròn ~1 km), "Đã kiểm định"
- `co/?ma=C001`: trang từng cây, hai cách mua: trực tiếp hoặc qua Chợ Bida (cọc 10% qua VietQR)
- `quan-ly/`: admin đăng cơ bằng điện thoại, đổi trạng thái, xem yêu cầu mua
- `supabase/schema.sql`: chạy một lần trong SQL Editor
- `assets/config.js`: điền supabaseUrl, supabaseKey (khóa publishable). Để trống thì chạy dữ liệu mẫu.

Giai đoạn 0: chỉ admin đăng cơ. Mở cho khách tự đăng sau khi đăng ký sàn TMĐT với Bộ Công Thương.
