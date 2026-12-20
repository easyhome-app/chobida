-- Cập nhật 6: đánh giá người bán, người mua; tên ẩn danh; chặn số điện thoại trong tin đăng
-- Chạy 1 lần trong Supabase → SQL Editor. Chạy lại cũng không sao.

-- 1) Chuỗi bí mật để mã hóa số điện thoại người mua (không ai đọc được, kể cả khách)
create table if not exists public.app_secret (k text primary key, v text not null);
alter table public.app_secret enable row level security;   -- không có policy nào: chỉ hàm hệ thống đọc được
insert into public.app_secret (k, v) values ('salt', md5(random()::text || clock_timestamp()::text) || md5(random()::text))
  on conflict (k) do nothing;

-- Mã người mua: K-XXXXX, suy ra từ số điện thoại + chuỗi bí mật, không đảo ngược được
create or replace function public.buyer_key(p_phone text) returns text
language sql stable security definer set search_path = public as $$
  select 'K-' || upper(substr(md5((select v from public.app_secret where k = 'salt')
         || regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')), 1, 5));
$$;
revoke all on function public.buyer_key(text) from public, anon, authenticated;

-- Mã người bán: CB-XXXXX, hiện công khai thay cho tên thật
alter table public.profiles add column if not exists alias text
  generated always as ('CB-' || upper(substr(md5(user_id::text), 1, 5))) stored;

-- 2) Đơn hàng biết người bán và mã người mua (để chấm điểm hai chiều)
alter table public.orders add column if not exists seller_id uuid;
alter table public.orders add column if not exists buyer_key text;

create or replace function public.orders_fill() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  new.buyer_key := public.buyer_key(new.phone);
  if new.kind = 'used' and new.seller_id is null then
    select seller_id into new.seller_id from public.cues where code = new.items->0->>'code';
  end if;
  return new;
end $$;
drop trigger if exists orders_fill on public.orders;
create trigger orders_fill before insert or update of phone on public.orders
  for each row execute function public.orders_fill();
update public.orders set phone = phone where buyer_key is null;   -- điền cho đơn cũ

-- 3) Bảng đánh giá: b2s = người mua chấm người bán, s2b = người bán chấm người mua
create table if not exists public.reviews (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  dir text not null check (dir in ('b2s', 's2b')),
  seller_id uuid,
  buyer_key text,
  cue_name text,
  stars int not null check (stars between 1 and 5),
  tags text[] not null default '{}',
  comment text check (char_length(comment) <= 300),
  hidden boolean not null default false,          -- Chợ Bida chỉ ẩn LỜI nhận xét vi phạm, số sao vẫn tính
  created_at timestamptz not null default now(),
  unique (order_id, dir)
);
create index if not exists reviews_seller_idx on public.reviews (seller_id, dir);
create index if not exists reviews_buyer_idx on public.reviews (buyer_key, dir);
alter table public.reviews enable row level security;
drop policy if exists reviews_staff on public.reviews;
drop policy if exists reviews_staff_sel on public.reviews;
drop policy if exists reviews_staff_upd on public.reviews;
create policy reviews_staff_sel on public.reviews for select to authenticated using (public.is_staff());
create policy reviews_staff_upd on public.reviews for update to authenticated using (public.is_staff()) with check (public.is_staff());

-- Điểm đánh giá cố định mãi: không ai xóa hay sửa số sao được (kể cả Chợ Bida), chỉ được ẩn lời nhận xét
create or replace function public.reviews_lock() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then raise exception 'Đánh giá không xóa được'; end if;
  if new.stars <> old.stars or new.dir <> old.dir or new.order_id <> old.order_id
     or new.seller_id is distinct from old.seller_id or new.buyer_key is distinct from old.buyer_key
     or new.tags <> old.tags or new.comment is distinct from old.comment or new.created_at <> old.created_at then
    raise exception 'Chỉ được ẩn hoặc hiện lời nhận xét, không sửa được đánh giá';
  end if;
  return new;
end $$;
drop trigger if exists reviews_lock on public.reviews;
create trigger reviews_lock before update or delete on public.reviews
  for each row execute function public.reviews_lock();

-- Che số điện thoại, link Zalo/Facebook trong lời nhận xét
create or replace function public.mask_contact(t text) returns text
language sql immutable as $$
  select regexp_replace(regexp_replace(coalesce(t, ''),
         '(\+?84|0)[\s.\-]*([0-9][\s.\-]*){8,10}', '***', 'g'),
         '(https?://\S+|zalo\.me\S*|fb\.com\S*|facebook\.com\S*)', '***', 'gi');
$$;

-- Người mua chấm người bán (bằng mã đơn + số điện thoại, sau khi đã bấm hài lòng)
create or replace function public.rate_seller(p_code text, p_phone text, p_stars int, p_tags text[] default '{}', p_comment text default null)
returns text language plpgsql security definer set search_path = public as $$
declare o record;
begin
  select * into o from public.orders where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g');
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if o.kind <> 'used' or o.seller_id is null then raise exception 'Đơn này không có người bán để đánh giá'; end if;
  if o.buyer_ok_at is null and o.status <> 'done' then raise exception 'Bạn nhận hàng xong mới đánh giá được'; end if;
  if p_stars not between 1 and 5 then raise exception 'Chọn từ 1 đến 5 sao'; end if;
  insert into public.reviews (order_id, dir, seller_id, buyer_key, cue_name, stars, tags, comment)
  values (o.id, 'b2s', o.seller_id, o.buyer_key, o.items->0->>'name', p_stars, coalesce(p_tags[1:6], '{}'),
          nullif(left(public.mask_contact(p_comment), 300), ''))
  on conflict (order_id, dir) do nothing;
  if not found then raise exception 'Bạn đã đánh giá đơn này rồi'; end if;
  return 'ok';
end $$;
revoke all on function public.rate_seller(text, text, int, text[], text) from public;
grant execute on function public.rate_seller(text, text, int, text[], text) to anon, authenticated;

-- Người bán chấm người mua (đăng nhập, chỉ đơn của mình, khi đã giao)
create or replace function public.rate_buyer(p_code text, p_stars int, p_tags text[] default '{}', p_comment text default null)
returns text language plpgsql security definer set search_path = public as $$
declare o record;
begin
  select * into o from public.orders where code = upper(trim(p_code)) and seller_id = auth.uid();
  if not found then raise exception 'Không tìm thấy đơn của bạn'; end if;
  if o.status not in ('delivered', 'done', 'cancelled', 'refunded') then raise exception 'Đơn chưa xong, chưa đánh giá được'; end if;
  if p_stars not between 1 and 5 then raise exception 'Chọn từ 1 đến 5 sao'; end if;
  insert into public.reviews (order_id, dir, seller_id, buyer_key, cue_name, stars, tags, comment)
  values (o.id, 's2b', o.seller_id, o.buyer_key, o.items->0->>'name', p_stars, coalesce(p_tags[1:6], '{}'),
          nullif(left(public.mask_contact(p_comment), 300), ''))
  on conflict (order_id, dir) do nothing;
  if not found then raise exception 'Bạn đã đánh giá đơn này rồi'; end if;
  return 'ok';
end $$;
revoke all on function public.rate_buyer(text, int, text[], text) from public;
grant execute on function public.rate_buyer(text, int, text[], text) to authenticated;

-- Người bán xem đơn của mình: chỉ thấy mã người mua, không thấy tên, số điện thoại, địa chỉ
create or replace function public.seller_orders() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'code', o.code, 'name', o.items->0->>'name', 'price', o.subtotal, 'status', o.status,
           'buyer', o.buyer_key, 'created_at', o.created_at, 'payout_at', o.payout_at,
           'payout_amount', o.payout_amount,
           'rated', exists (select 1 from public.reviews r where r.order_id = o.id and r.dir = 's2b'),
           'got', (select jsonb_build_object('stars', r.stars, 'tags', r.tags, 'comment', case when r.hidden then null else r.comment end)
                   from public.reviews r where r.order_id = o.id and r.dir = 'b2s'))
         order by o.created_at desc), '[]'::jsonb)
  from public.orders o where o.seller_id = auth.uid() and auth.uid() is not null;
$$;
revoke all on function public.seller_orders() from public;
grant execute on function public.seller_orders() to authenticated;

-- Uy tín công khai của một người bán (theo mã CB-XXXXX)
create or replace function public.seller_rep(p_alias text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'alias', p.alias,
    'since', p.created_at,
    'blocked', p.blocked,
    'sold', (select count(*) from public.cues c where c.seller_id = p.user_id and c.status = 'sold'),
    'live', (select count(*) from public.cues c where c.seller_id = p.user_id and c.status = 'live'),
    'n', (select count(*) from public.reviews r where r.seller_id = p.user_id and r.dir = 'b2s'),
    'avg', (select round(avg(stars)::numeric, 1) from public.reviews r where r.seller_id = p.user_id and r.dir = 'b2s'),
    'dist', (select jsonb_object_agg(stars, n) from (select stars, count(*) n from public.reviews r
             where r.seller_id = p.user_id and r.dir = 'b2s' group by stars) d),
    'reviews', coalesce((select jsonb_agg(x) from (
        select r.stars, r.tags, case when r.hidden then null else r.comment end as comment, r.hidden,
               r.buyer_key as buyer, r.cue_name as item, r.created_at
        from public.reviews r where r.seller_id = p.user_id and r.dir = 'b2s'
        order by r.created_at desc limit 50) x), '[]'::jsonb))
  from public.profiles p where p.alias = upper(trim(p_alias));
$$;
revoke all on function public.seller_rep(text) from public;
grant execute on function public.seller_rep(text) to anon, authenticated;

-- 4) Tra cứu đơn: thêm cờ đã đánh giá
create or replace function public.track_order(p_code text, p_phone text) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object('code', code, 'kind', kind, 'items', items, 'subtotal', subtotal, 'test_fee', test_fee,
         'ship_fee', ship_fee, 'total', total, 'deposit', deposit, 'delivery', delivery, 'pay', pay, 'status', status,
         'inspect_url', inspect_url, 'paid_amount', paid_amount, 'buyer_ok_at', buyer_ok_at, 'dispute_note', dispute_note,
         'test_when', test_when, 'created_at', created_at,
         'has_seller', seller_id is not null,
         'reviewed', exists (select 1 from public.reviews r where r.order_id = o.id and r.dir = 'b2s'))
  from public.orders o
  where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g')
  limit 1;
$$;
revoke all on function public.track_order(text, text) from public;
grant execute on function public.track_order(text, text) to anon, authenticated;

-- 5) Giá mới (giá hãng hiện tại) để hiện % giảm cho đồ lướt
alter table public.cues add column if not exists new_price bigint check (new_price is null or new_price >= 0);

-- 6) Người bán tự giảm giá (lên ngay, không cần duyệt lại), tự gỡ tin, báo đã bán
alter table public.cues add column if not exists prev_price bigint;
alter table public.cues add column if not exists price_cut_at timestamptz;

create or replace function public.seller_cut_price(p_code text, p_price bigint) returns text
language plpgsql security definer set search_path = public as $$
declare c record;
begin
  select * into c from public.cues where code = upper(trim(p_code)) and seller_id = auth.uid();
  if not found then raise exception 'Không tìm thấy tin của bạn'; end if;
  if c.status not in ('live', 'reserved') then raise exception 'Chỉ giảm giá được tin đang bán'; end if;
  if p_price is null or p_price >= c.price then raise exception 'Giá mới phải thấp hơn giá đang bán. Muốn tăng giá thì bấm Sửa tin.'; end if;
  if p_price < 10000 then raise exception 'Giá chưa đúng'; end if;
  update public.cues set prev_price = c.price, price = p_price, price_cut_at = now() where id = c.id;
  return 'ok';
end $$;
revoke all on function public.seller_cut_price(text, bigint) from public;
grant execute on function public.seller_cut_price(text, bigint) to authenticated;

create or replace function public.seller_set_status(p_code text, p_status text) returns text
language plpgsql security definer set search_path = public as $$
declare c record;
begin
  if p_status not in ('hidden', 'sold') then raise exception 'Trạng thái không hợp lệ'; end if;
  select * into c from public.cues where code = upper(trim(p_code)) and seller_id = auth.uid();
  if not found then raise exception 'Không tìm thấy tin của bạn'; end if;
  if c.status not in ('live', 'pending') then raise exception 'Tin này đang có người giữ hoặc đã xong, nhắn Chợ Bida để đổi'; end if;
  update public.cues set status = p_status, sold_at = case when p_status = 'sold' then now() else sold_at end where id = c.id;
  return 'ok';
end $$;
revoke all on function public.seller_set_status(text, text) from public;
grant execute on function public.seller_set_status(text, text) to authenticated;

-- Người bán sửa được cả tin đang bán hoặc đã gỡ: sửa xong tin quay về Chờ duyệt
drop policy if exists cues_seller_upd on public.cues;
create policy cues_seller_upd on public.cues for update to authenticated
  using (seller_id = auth.uid() and status in ('pending', 'rejected', 'live', 'hidden'))
  with check (seller_id = auth.uid() and status = 'pending' and verified = false and is_new = false and point is null);

-- Xem công khai: thêm mã người bán (CB-XXXXX), vẫn không có tên, số điện thoại
drop view if exists public.cues_public;
create view public.cues_public with (security_invoker = false) as
  select c.id, c.code, c.name, c.kind, c.brand, c.shaft, c.weight, c.condition, c.description, c.price, c.area, c.province,
         c.lat, c.lng, c.photos, c.video_url, c.verified, c.check_note, c.allow_direct, c.allow_safe, c.status,
         c.sold_price, c.sold_at, c.created_at, c.is_new, c.tip_mm, c.joint, c.bought_year, c.defects, c.point,
         c.new_price, c.prev_price, c.price_cut_at, p.alias as seller_alias
  from public.cues c left join public.profiles p on p.user_id = c.seller_id
  where c.status in ('live', 'reserved', 'sold');
grant select on public.cues_public to anon, authenticated;

-- 6) Người bán không được ghi số điện thoại, Zalo, Facebook trong tin (Chợ Bida đứng giữa)
create or replace function public.cues_no_contact() returns trigger
language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if public.is_staff() then return new; end if;
  t := concat_ws(' ', new.name, new.description, new.defects, new.shaft, new.weight, new.area);
  if t ~ '(\+?84|0)[\s.\-]*([0-9][\s.\-]*){8,10}' or t ~* '(zalo|facebook\.com|fb\.com|m\.me/|https?://)' then
    raise exception 'Tin đăng không được ghi số điện thoại, Zalo, Facebook hay link. Người mua liên hệ qua Chợ Bida.';
  end if;
  return new;
end $$;
drop trigger if exists cues_no_contact on public.cues;
create trigger cues_no_contact before insert or update on public.cues
  for each row execute function public.cues_no_contact();
