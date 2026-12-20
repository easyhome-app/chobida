-- Cập nhật 4: phụ kiện, đơn hàng (checkout), dịch vụ test cơ, cộng tác viên (CTV)
-- Chạy 1 lần trong Supabase → SQL Editor. Chạy lại cũng không sao.

-- 1) Phụ kiện mới và cũ: lơ, tip, bao/hộp cơ, găng tay, nối cơ, khác
alter table public.cues drop constraint if exists cues_kind_check;
alter table public.cues add constraint cues_kind_check
  check (kind in ('lo','carom','pha','ngon','chuoi','pk_lo','pk_tip','pk_bao','pk_gang','pk_noi','khac'));

-- 2) Đơn hàng: new = hàng mới (giỏ hàng), used = hàng cũ mua qua Chợ Bida, test = đặt test cơ
create sequence if not exists public.order_seq start 1001;
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  code text unique not null default ('DH' || nextval('public.order_seq')),
  kind text not null check (kind in ('new','used','test')),
  items jsonb not null,
  subtotal bigint not null default 0,
  test_fee bigint not null default 0,
  ship_fee bigint,
  total bigint,
  deposit bigint,
  name text not null check (char_length(name) between 1 and 80),
  phone text not null check (phone ~ '^[0-9 +.]{9,15}$'),
  province text check (char_length(province) <= 60),
  address text check (char_length(address) <= 300),
  note text check (char_length(note) <= 500),
  delivery text not null default 'ship' check (delivery in ('ship','pickup','meet')),
  pay text not null default 'cod' check (pay in ('cod','bank')),
  test_role text check (test_role in ('buyer','seller')),
  test_when text check (char_length(test_when) <= 80),
  status text not null default 'new' check (status in
    ('new','confirmed','paid','inspecting','approved','shipping','delivered','disputed','done','cancelled','refunded')),
  paid_amount bigint not null default 0,          -- tiền khách đã chuyển, Chợ Bida đang giữ
  payout_amount bigint,                           -- tiền chuyển cho người bán (đã trừ phí)
  payout_at timestamptz,                          -- ngày Chợ Bida chuyển tiền cho người bán
  buyer_ok_at timestamptz,                        -- ngày khách bấm đã nhận, hài lòng
  dispute_note text check (char_length(dispute_note) <= 800),
  ctv_id uuid,
  inspect_url text,
  staff_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists orders_created_idx on public.orders (created_at desc);
alter table public.orders enable row level security;
drop policy if exists orders_staff on public.orders;
create policy orders_staff on public.orders for all to authenticated
  using (public.is_staff()) with check (public.is_staff());

-- Khách đặt đơn qua hàm này (không đọc được đơn của người khác)
create or replace function public.place_order(p jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_kind text := p->>'kind';
  v_items jsonb := p->'items';
  v_out jsonb := '[]'::jsonb;
  v_sub bigint := 0; v_fee bigint := 0; v_dep bigint;
  it jsonb; c record; q int; v_code text;
begin
  if v_kind not in ('new','used','test') then raise exception 'Loại đơn không hợp lệ'; end if;
  if jsonb_typeof(v_items) <> 'array' or jsonb_array_length(v_items) < 1 or jsonb_array_length(v_items) > 30 then
    raise exception 'Đơn chưa có sản phẩm'; end if;
  if (select count(*) from public.orders where phone = p->>'phone' and created_at > now() - interval '1 hour') >= 5 then
    raise exception 'Bạn đặt quá nhiều đơn, thử lại sau hoặc nhắn Zalo Chợ Bida'; end if;

  if v_kind = 'used' then
    if jsonb_array_length(v_items) <> 1 then raise exception 'Hàng cũ đặt từng món'; end if;
    select * into c from public.cues where code = v_items->0->>'code' and status = 'live' and is_new = false;
    if not found then raise exception 'Món này vừa có người giữ hoặc đã bán'; end if;
    v_out := jsonb_build_array(jsonb_build_object('code', c.code, 'name', c.name, 'price', c.price, 'qty', 1));
    v_sub := c.price;
    v_dep := round(c.price * 0.10 / 1000) * 1000;
  elsif v_kind = 'new' then
    for it in select * from jsonb_array_elements(v_items) loop
      q := greatest(1, least(10, coalesce((it->>'qty')::int, 1)));
      v_out := v_out || jsonb_build_object('code', left(it->>'code', 20), 'name', left(it->>'name', 200),
                                           'price', greatest(0, coalesce((it->>'price')::bigint, 0)), 'qty', q);
      v_sub := v_sub + greatest(0, coalesce((it->>'price')::bigint, 0)) * q;
    end loop;
  else -- test
    it := v_items->0;
    v_out := jsonb_build_array(jsonb_build_object('code', left(coalesce(it->>'code',''), 20), 'name', left(it->>'name', 200),
             'price', greatest(0, coalesce((it->>'price')::bigint, 0)), 'link', left(coalesce(it->>'link',''), 300), 'qty', 1));
    v_sub := greatest(0, coalesce((it->>'price')::bigint, 0));
    v_fee := case when v_sub < 5000000 then 100000 when v_sub < 20000000 then 200000 else 300000 end;
  end if;

  insert into public.orders (kind, items, subtotal, test_fee, deposit, name, phone, province, address, note, delivery, pay, test_role, test_when)
  values (v_kind, v_out, v_sub, v_fee, v_dep, left(p->>'name', 80), p->>'phone', left(p->>'province', 60), left(p->>'address', 300),
          left(p->>'note', 500), coalesce(p->>'delivery', 'ship'), coalesce(p->>'pay', 'cod'),
          case when v_kind = 'test' then coalesce(p->>'test_role', 'buyer') end, left(p->>'test_when', 80))
  returning code into v_code;
  return v_code;
end $$;
revoke all on function public.place_order(jsonb) from public;
grant execute on function public.place_order(jsonb) to anon, authenticated;

-- Khách tra cứu đơn bằng mã đơn + số điện thoại
create or replace function public.track_order(p_code text, p_phone text) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object('code', code, 'kind', kind, 'items', items, 'subtotal', subtotal, 'test_fee', test_fee,
         'ship_fee', ship_fee, 'total', total, 'deposit', deposit, 'delivery', delivery, 'pay', pay, 'status', status,
         'inspect_url', inspect_url, 'paid_amount', paid_amount, 'buyer_ok_at', buyer_ok_at, 'dispute_note', dispute_note, 'test_when', test_when, 'created_at', created_at)
  from public.orders
  where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g')
  limit 1;
$$;
revoke all on function public.track_order(text, text) from public;
grant execute on function public.track_order(text, text) to anon, authenticated;

-- 3) Cộng tác viên test cơ
create table if not exists public.ctv (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 80),
  phone text not null check (phone ~ '^[0-9 +.]{9,15}$'),
  area text not null check (char_length(area) <= 120),
  level text check (char_length(level) <= 40),
  experience text check (char_length(experience) <= 600),
  can_repair boolean not null default false,
  status text not null default 'new' check (status in ('new','active','paused','rejected')),
  rating numeric(3,2),
  created_at timestamptz not null default now()
);
alter table public.ctv enable row level security;
drop policy if exists ctv_apply on public.ctv;
create policy ctv_apply on public.ctv for insert to anon, authenticated with check (status = 'new' and rating is null);
drop policy if exists ctv_staff on public.ctv;
create policy ctv_staff on public.ctv for all to authenticated using (public.is_staff()) with check (public.is_staff());

-- 4) Khách xác nhận đã nhận hàng hài lòng, hoặc khiếu nại (Chợ Bida giữ tiền đến lúc này)
create or replace function public.buyer_answer(p_code text, p_phone text, p_ok boolean, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare o record;
begin
  select * into o from public.orders where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g');
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if o.status not in ('shipping','delivered') then raise exception 'Đơn chưa ở bước nhận hàng'; end if;
  if p_ok then
    update public.orders set status = 'delivered', buyer_ok_at = now(), updated_at = now() where id = o.id;
    return 'ok';
  else
    if coalesce(trim(p_note), '') = '' then raise exception 'Cho Chợ Bida biết lý do khiếu nại'; end if;
    update public.orders set status = 'disputed', dispute_note = left(p_note, 800), updated_at = now() where id = o.id;
    return 'disputed';
  end if;
end $$;
revoke all on function public.buyer_answer(text, text, boolean, text) from public;
grant execute on function public.buyer_answer(text, text, boolean, text) to anon, authenticated;
