// Cấu hình Chợ Bida. Lấy 2 giá trị Supabase ở: Project Settings → API.
// Để trống thì web chạy bằng dữ liệu mẫu.
window.CHOBIDA = {
  supabaseUrl: 'https://vnfoxchobikdhnvnxxim.supabase.co',   // ví dụ https://abcdxyz.supabase.co
  supabaseKey: 'sb_publishable_F_95w-snYZURKoqiapOFtQ_kHD-mZFz',   // khóa "publishable" hoặc "anon public", KHÔNG dùng khóa secret
  zalo: '0789466686',
  feePercent: 10,    // phí mua qua Chợ Bida, người bán trả
  depositPercent: 10,
  showNew: false,      // 21/12/2026: tạm ẩn toàn bộ cơ mới, web chỉ làm đồ lướt
  holdDays: 3,       // khách có 3 ngày kiểm tra trước khi Chợ Bida chuyển tiền cho người bán
  // Phí test cơ (đặt riêng). Mua hàng cũ qua Chợ Bida thì được test miễn phí.
  testFees: [ [5000000, 100000], [20000000, 200000], [Infinity, 300000] ],
  testFarFee: 50000, // ngoài nội thành
  bank: { bin: '970441', name: 'VIB', account: '012323456', holder: 'NGUYEN DUY HIEN', memoPrefix: 'CHOBIDA' }
};
