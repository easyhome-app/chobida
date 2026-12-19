-- Chợ Bida: cơ sở dữ liệu giai đoạn 0
-- Chạy một lần trong Supabase: SQL Editor → New query → dán toàn bộ file → Run.

create extension if not exists pgcrypto;

-- Quản trị viên (giai đoạn 0 chỉ admin đăng cơ)
create table if not exists public.staff (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  role text not null default 'admin' check (role in ('admin', 'kiemdinh')),
  created_at timestamptz not null default now()
);

create or replace function public.is_staff() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.staff where user_id = auth.uid())
$$;

-- Cơ đang bán. Mã cơ dạng C001, dùng chung cho web, biên nhận, nội dung chuyển khoản
create sequence if not exists public.cue_no start 1;
create table if not exists public.cues (
  id uuid primary key default gen_random_uuid(),
  code text not null unique default ('C' || lpad(nextval('public.cue_no')::text, 3, '0')),
  name text not null,                       -- Predator REVO 12.4, ngọn carbon
  kind text not null default 'lo' check (kind in ('lo', 'carom', 'pha', 'ngon', 'chuoi', 'khac')),
  brand text,                               -- hãng: Predator, Fury, Cuetec...
  is_new boolean not null default false,    -- true = cơ mới nguyên hộp, false = cơ cũ
  shaft text,                               -- Carbon 12,4 mm
  weight text,                              -- 19 oz
  condition text,                           -- Thẳng, tip mới thay
  description text,
  price int not null check (price >= 0),
  area text not null,                       -- phường, tỉnh (không ghi địa chỉ nhà)
  province text not null default 'Huế',
  lat numeric(6,2),                         -- làm tròn ~1 km để bảo vệ người bán
  lng numeric(6,2),
  photos text[] not null default '{}',
  video_url text,                           -- link TikTok/YouTube
  verified boolean not null default false,  -- đã có phiếu kiểm định
  check_note text,                          -- tóm tắt phiếu kiểm định
  allow_direct boolean not null default true,
  allow_safe boolean not null default true,
  status text not null default 'live' check (status in ('pending', 'live', 'reserved', 'sold', 'hidden')),
  owner_name text,                          -- chủ cơ ký gửi: CHỈ admin xem
  owner_phone text,
  owner_floor int,                          -- giá sàn chủ muốn nhận
  sold_price int,
  sold_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists cues_status_idx on public.cues(status, created_at desc);
create index if not exists cues_brand_idx on public.cues(brand);

-- Thông tin công khai (không có thông tin chủ cơ)
create or replace view public.cues_public with (security_invoker = false) as
  select id, code, name, kind, brand, shaft, weight, condition, description, price, area, province,
         lat, lng, photos, video_url, verified, check_note, allow_direct, allow_safe, status,
         sold_price, sold_at, created_at, is_new
  from public.cues where status in ('live', 'reserved', 'sold');
grant select on public.cues_public to anon, authenticated;

-- Yêu cầu mua của khách
create table if not exists public.requests (
  id uuid primary key default gen_random_uuid(),
  cue_id uuid references public.cues(id) on delete set null,
  cue_code text,
  mode text not null check (mode in ('direct', 'safe')),  -- mua trực tiếp / mua qua Chợ Bida
  name text not null check (char_length(name) between 1 and 80),
  phone text not null check (phone ~ '^[0-9 +.]{9,15}$'),
  message text check (char_length(message) <= 500),
  status text not null default 'new' check (status in ('new', 'contacted', 'done', 'cancelled')),
  created_at timestamptz not null default now()
);

alter table public.staff enable row level security;
alter table public.cues enable row level security;
alter table public.requests enable row level security;

drop policy if exists staff_self on public.staff;
create policy staff_self on public.staff for select to authenticated using (user_id = auth.uid());

drop policy if exists cues_staff_all on public.cues;
create policy cues_staff_all on public.cues for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

drop policy if exists req_insert on public.requests;
create policy req_insert on public.requests for insert to anon, authenticated
  with check (status = 'new');
drop policy if exists req_staff on public.requests;
create policy req_staff on public.requests for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- Kho ảnh cơ: ai cũng xem, chỉ admin tải lên
insert into storage.buckets (id, name, public) values ('anh-co', 'anh-co', true)
  on conflict (id) do nothing;
drop policy if exists anh_co_staff_write on storage.objects;
create policy anh_co_staff_write on storage.objects for insert to authenticated
  with check (bucket_id = 'anh-co' and public.is_staff());
drop policy if exists anh_co_staff_delete on storage.objects;
create policy anh_co_staff_delete on storage.objects for delete to authenticated
  using (bucket_id = 'anh-co' and public.is_staff());

-- Sau khi tạo tài khoản admin (Authentication → Users → Add user), chạy:
-- insert into public.staff (user_id, email) select id, email from auth.users where email = 'EMAIL_CUA_ANH';
