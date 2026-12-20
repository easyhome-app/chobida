-- Cập nhật 5: tin đăng khắt khe hơn + Điểm Chợ Bida (nhận ký gửi, test cơ)
-- Chạy 1 lần trong Supabase → SQL Editor. Chạy lại cũng không sao.

-- 1) Thông số bắt buộc của tin đăng
alter table public.cues add column if not exists tip_mm text;        -- đường kính đầu ngọn
alter table public.cues add column if not exists joint text;         -- kiểu ren
alter table public.cues add column if not exists bought_year text;   -- năm mua
alter table public.cues add column if not exists defects text;       -- lỗi đã biết ("Không có" nếu không có)
alter table public.cues add column if not exists want_point boolean not null default false; -- người bán muốn mang cơ đến Điểm Chợ Bida
alter table public.cues add column if not exists point text;         -- mã điểm đang giữ cơ (null = người bán tự giữ)

-- 2) Các Điểm Chợ Bida
create table if not exists public.points (
  code text primary key,                       -- HUE, DNG...
  name text not null,
  province text not null,
  address text,
  map_url text,
  open_hours text,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.points enable row level security;
drop policy if exists points_read on public.points;
create policy points_read on public.points for select to anon, authenticated using (active = true or public.is_staff());
drop policy if exists points_staff on public.points;
create policy points_staff on public.points for all to authenticated using (public.is_staff()) with check (public.is_staff());
insert into public.points (code, name, province, address, open_hours)
  values ('HUE', 'Điểm Chợ Bida Huế (Còi Billiards)', 'Huế', '08 Tôn Thất Dương Kỵ, Huế', '9:00 đến 21:00 hằng ngày')
  on conflict (code) do update set address = excluded.address, open_hours = excluded.open_hours;

-- Đăng ký mở Điểm Chợ Bida ở tỉnh khác
create table if not exists public.point_apply (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  phone text not null check (phone ~ '^[0-9 +.]{9,15}$'),
  shop text not null check (char_length(shop) <= 120),
  province text not null check (char_length(province) <= 60),
  address text check (char_length(address) <= 300),
  note text check (char_length(note) <= 800),
  can_repair boolean not null default false,
  status text not null default 'new' check (status in ('new','talking','active','rejected')),
  created_at timestamptz not null default now()
);
alter table public.point_apply enable row level security;
drop policy if exists pa_ins on public.point_apply;
create policy pa_ins on public.point_apply for insert to anon, authenticated with check (status = 'new');
drop policy if exists pa_staff on public.point_apply;
create policy pa_staff on public.point_apply for all to authenticated using (public.is_staff()) with check (public.is_staff());

-- 3) Xem công khai: thêm thông số mới (không có thông tin chủ cơ)
drop view if exists public.cues_public;
create view public.cues_public with (security_invoker = false) as
  select id, code, name, kind, brand, shaft, weight, condition, description, price, area, province,
         lat, lng, photos, video_url, verified, check_note, allow_direct, allow_safe, status,
         sold_price, sold_at, created_at, is_new, tip_mm, joint, bought_year, defects, point
  from public.cues where status in ('live', 'reserved', 'sold');
grant select on public.cues_public to anon, authenticated;

-- 4) Người bán không tự gắn "đang ở Điểm Chợ Bida"
drop policy if exists cues_seller_ins on public.cues;
create policy cues_seller_ins on public.cues for insert to authenticated
  with check (seller_id = auth.uid() and status = 'pending' and verified = false and is_new = false and point is null and public.not_blocked());
drop policy if exists cues_seller_upd on public.cues;
create policy cues_seller_upd on public.cues for update to authenticated
  using (seller_id = auth.uid() and status in ('pending', 'rejected'))
  with check (seller_id = auth.uid() and status = 'pending' and verified = false and is_new = false and point is null);
