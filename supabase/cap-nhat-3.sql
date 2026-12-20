-- Người bán tự đăng ký, gửi tin, Chợ Bida duyệt rồi mới đăng. Chạy một lần trong SQL Editor.

-- Hồ sơ người bán (1 tài khoản = 1 hồ sơ)
create table if not exists public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null check (char_length(full_name) between 2 and 80),
  phone text not null check (phone ~ '^[0-9 +.]{9,15}$'),
  province text,
  blocked boolean not null default false,       -- admin khóa người bán vi phạm
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;
drop policy if exists prof_self on public.profiles;
create policy prof_self on public.profiles for select to authenticated using (user_id = auth.uid() or public.is_staff());
drop policy if exists prof_ins on public.profiles;
create policy prof_ins on public.profiles for insert to authenticated with check (user_id = auth.uid() and blocked = false);
drop policy if exists prof_upd on public.profiles;
create policy prof_upd on public.profiles for update to authenticated
  using (user_id = auth.uid() or public.is_staff()) with check ((user_id = auth.uid() and blocked = false) or public.is_staff());

-- Tin đăng của người bán
alter table public.cues add column if not exists seller_id uuid references auth.users(id) on delete set null;
alter table public.cues add column if not exists reject_note text;
alter table public.cues drop constraint if exists cues_status_check;
alter table public.cues add constraint cues_status_check check (status in ('pending', 'live', 'reserved', 'sold', 'hidden', 'rejected'));
create index if not exists cues_seller_idx on public.cues(seller_id);

create or replace function public.not_blocked() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where user_id = auth.uid() and blocked = false)
$$;

-- Người bán: chỉ tạo tin "chờ duyệt", không tự gắn "đã kiểm định" hay "cơ mới"
drop policy if exists cues_seller_ins on public.cues;
create policy cues_seller_ins on public.cues for insert to authenticated
  with check (seller_id = auth.uid() and status = 'pending' and verified = false and is_new = false and public.not_blocked());
drop policy if exists cues_seller_sel on public.cues;
create policy cues_seller_sel on public.cues for select to authenticated using (seller_id = auth.uid());
-- Sửa tin khi đang chờ duyệt hoặc bị từ chối (sửa xong quay lại chờ duyệt)
drop policy if exists cues_seller_upd on public.cues;
create policy cues_seller_upd on public.cues for update to authenticated
  using (seller_id = auth.uid() and status in ('pending', 'rejected'))
  with check (seller_id = auth.uid() and status = 'pending' and verified = false and is_new = false);
drop policy if exists cues_seller_del on public.cues;
create policy cues_seller_del on public.cues for delete to authenticated
  using (seller_id = auth.uid() and status in ('pending', 'rejected'));

-- Ảnh: người bán tải ảnh vào thư mục riêng u/<mã tài khoản>/
drop policy if exists anh_co_seller_write on storage.objects;
create policy anh_co_seller_write on storage.objects for insert to authenticated
  with check (bucket_id = 'anh-co' and (storage.foldername(name))[1] = 'u' and (storage.foldername(name))[2] = auth.uid()::text);
