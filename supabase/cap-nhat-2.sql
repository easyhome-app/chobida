-- Thêm phân loại Cơ mới / Cơ cũ và lọc theo hãng. Chạy một lần trong SQL Editor.
alter table public.cues add column if not exists is_new boolean not null default false;
create index if not exists cues_brand_idx on public.cues(brand);
create or replace view public.cues_public with (security_invoker = false) as
  select id, code, name, kind, brand, shaft, weight, condition, description, price, area, province,
         lat, lng, photos, video_url, verified, check_note, allow_direct, allow_safe, status,
         sold_price, sold_at, created_at, is_new
  from public.cues where status in ('live', 'reserved', 'sold');
grant select on public.cues_public to anon, authenticated;
