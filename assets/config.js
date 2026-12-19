// Cấu hình Chợ Bida. Lấy 2 giá trị Supabase ở: Project Settings → API.
// Để trống thì web chạy bằng dữ liệu mẫu.
window.CHOBIDA = {
  supabaseUrl: 'https://vnfoxchobikdhnvnxxim.supabase.co',   // ví dụ https://abcdxyz.supabase.co
  supabaseKey: 'sb_publishable_F_95w-snYZURKoqiapOFtQ_kHD-mZFz',   // khóa "publishable" hoặc "anon public", KHÔNG dùng khóa secret
  zalo: '0789466686',
  feePercent: 10,    // phí mua qua Chợ Bida, người bán trả
  depositPercent: 10,
  bank: { bin: '970441', name: 'VIB', account: '012323456', holder: 'NGUYEN DUY HIEN', memoPrefix: 'CHOBIDA' }
};
