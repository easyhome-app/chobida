-- Cập nhật 7 (21/12/2026): PHIẾU TEST ĐIỆN TỬ có ký xác nhận + PHÂN LUỒNG ĐƠN HÀNG
-- Chạy SAU cap-nhat-6.sql. Chạy lại nhiều lần vẫn an toàn.
--
-- Luồng phiếu test:
--   1. Chợ Bida (trang quản lý) bấm "Tạo phiếu test" cho đơn, chọn thợ test  -> phiếu "Chờ thợ điền", đơn "Đang test cơ"
--   2. Thợ mở link riêng, điền 5 mục, ảnh/video, kết luận, ký tên             -> phiếu "Chờ người mua xác nhận"
--      Nếu người mua đứng cạnh: người mua ký luôn trên máy thợ (nhập 4 số cuối SĐT) -> phiếu "Đã xác nhận"
--   3. Người mua ở xa: xem phiếu ở trang Tra cứu đơn, bấm Đồng ý (-> "Đã xác nhận") hoặc Không đồng ý (-> đơn "Đang xử lý khiếu nại")
--   4. Phiếu đã ký thì KHÓA: không ai sửa, không ai xóa, kể cả quản lý. Chỉ hủy được phiếu CHƯA có người mua xác nhận (ghi lý do).
--
-- Phân luồng đơn: trạng thái đơn chỉ được đi theo đúng thứ tự (xem orders_flow bên dưới).
--   "Đang test cơ" và "Đã test xong" chỉ do phiếu test đặt, không chọn tay được.
--   Đơn hàng lướt chỉ giao được khi phiếu test ĐẠT và người mua đã xác nhận.

-- 1) Bảng phiếu test
create sequence if not exists public.report_seq start 1001;
create table if not exists public.test_reports (
  id uuid primary key default gen_random_uuid(),
  code text unique not null default ('PT' || nextval('public.report_seq')),
  order_id uuid not null references public.orders(id),
  prev_status text not null,                       -- trạng thái đơn trước khi tạo phiếu (để trả về nếu hủy phiếu)
  cue_code text,
  cue_name text not null,
  ctv_id uuid references public.ctv(id),
  ctv_name text not null,
  token text unique not null default replace(gen_random_uuid()::text, '-', ''),           -- link riêng của thợ
  view_key text unique not null default substr(replace(gen_random_uuid()::text, '-', ''), 1, 12), -- link xem công khai
  mode text not null default 'remote' check (mode in ('meet', 'remote')),
  status text not null default 'draft' check (status in ('draft', 'submitted', 'confirmed', 'declined', 'void')),
  checks jsonb not null default '{}'::jsonb,       -- {thang:{v:'ok'|'loi'|'na', n:'ghi chú'}, ren:..., tip:..., nut:..., that:...}
  weight text check (char_length(weight) <= 30),
  tip_mm text check (char_length(tip_mm) <= 30),
  result text check (result in ('pass', 'fail')),
  summary text check (char_length(summary) <= 800),
  video_url text check (char_length(video_url) <= 300),
  photos text[] not null default '{}',
  ctv_sig text check (ctv_sig is null or (ctv_sig like 'data:image/png;base64,%' and length(ctv_sig) <= 300000)),
  ctv_signed_at timestamptz,
  buyer_sig text check (buyer_sig is null or (buyer_sig like 'data:image/png;base64,%' and length(buyer_sig) <= 300000)),
  buyer_how text check (buyer_how in ('sign', 'online')),
  buyer_at timestamptz,
  buyer_note text check (char_length(buyer_note) <= 800),
  void_reason text check (char_length(void_reason) <= 300),
  voided_at timestamptz,
  created_at timestamptz not null default now(),
  submitted_at timestamptz
);
create unique index if not exists test_reports_one_active on public.test_reports (order_id) where status <> 'void';
create index if not exists test_reports_cue on public.test_reports (cue_code);
alter table public.test_reports enable row level security;
drop policy if exists test_reports_staff_read on public.test_reports;
create policy test_reports_staff_read on public.test_reports for select to authenticated using (public.is_staff());
-- Không có quyền thêm/sửa/xóa trực tiếp: mọi thay đổi đi qua các hàm bên dưới.

-- 2) Khóa phiếu: đã nộp thì không sửa nội dung; chỉ được đi submitted -> confirmed/declined/void; không xóa
create or replace function public.test_reports_lock() returns trigger
language plpgsql as $$
begin
  if tg_op = 'DELETE' then raise exception 'Phiếu test không xóa được. Muốn bỏ thì Hủy phiếu (ghi lý do).'; end if;
  if old.status = 'draft' then
    if new.status not in ('draft', 'submitted', 'confirmed', 'void') then raise exception 'Bước phiếu không hợp lệ'; end if;
    return new;
  end if;
  if old.status in ('confirmed', 'declined', 'void') then
    raise exception 'Phiếu % đã khóa, không sửa được', old.code;
  end if;
  -- old.status = 'submitted'
  if new.status not in ('confirmed', 'declined', 'void') then raise exception 'Phiếu % đã nộp, không sửa được', old.code; end if;
  if (new.checks, new.weight, new.tip_mm, new.result, new.summary, new.video_url, new.photos, new.ctv_sig, new.ctv_signed_at,
      new.order_id, new.cue_code, new.cue_name, new.ctv_id, new.ctv_name, new.code, new.token, new.view_key, new.mode, new.submitted_at)
     is distinct from
     (old.checks, old.weight, old.tip_mm, old.result, old.summary, old.video_url, old.photos, old.ctv_sig, old.ctv_signed_at,
      old.order_id, old.cue_code, old.cue_name, old.ctv_id, old.ctv_name, old.code, old.token, old.view_key, old.mode, old.submitted_at) then
    raise exception 'Phiếu % đã nộp, nội dung không sửa được', old.code;
  end if;
  return new;
end $$;
drop trigger if exists test_reports_lock on public.test_reports;
create trigger test_reports_lock before update or delete on public.test_reports
  for each row execute function public.test_reports_lock();

-- 3) Phân luồng trạng thái đơn hàng
create or replace function public.orders_flow() returns trigger
language plpgsql as $$
declare ok boolean := false; f text := old.status; t text := new.status; by_flow boolean := coalesce(current_setting('cb.flow', true), '') = 'on';
begin
  if t is not distinct from f then return new; end if;
  if t in ('inspecting', 'approved') and not by_flow then
    raise exception 'Trạng thái "%" do phiếu test đặt. Bấm "Tạo phiếu test" ở đơn này.', case t when 'inspecting' then 'Đang test cơ' else 'Đã test xong' end;
  end if;
  if by_flow then return new; end if;
  if t = 'cancelled' and coalesce(new.paid_amount, 0) > 0 then
    raise exception 'Đơn % đang giữ tiền của khách. Chọn "Đã hoàn tiền" sau khi trả lại tiền, không chọn Hủy.', old.code;
  end if;
  ok := case f
    when 'new'        then t in ('confirmed', 'cancelled')
    when 'confirmed'  then t in ('paid', 'cancelled') or (old.kind = 'new' and t = 'shipping')
    when 'paid'       then t in ('refunded') or (old.kind = 'new' and t = 'shipping')
    when 'inspecting' then t in ('refunded', 'cancelled')
    when 'approved'   then t in ('shipping', 'delivered', 'refunded', 'cancelled') or (old.kind = 'test' and t = 'done')
    when 'shipping'   then t in ('delivered', 'disputed')
    when 'delivered'  then t in ('done', 'disputed')
    when 'disputed'   then t in ('done', 'refunded', 'delivered')
    else false end;
  if not ok then
    raise exception 'Đơn % không chuyển thẳng từ "%" sang "%" được. Làm đúng thứ tự các bước.', old.code, f, t;
  end if;
  if t = 'done' and old.kind = 'used' and new.payout_at is null then
    raise exception 'Đơn % chưa ghi chuyển tiền cho người bán. Bấm "Đã chuyển tiền người bán".', old.code;
  end if;
  return new;
end $$;
drop trigger if exists orders_flow on public.orders;
create trigger orders_flow before update of status on public.orders
  for each row execute function public.orders_flow();

-- 4) Quản lý tạo phiếu test cho đơn
create or replace function public.staff_new_report(p_order uuid, p_ctv uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o record; t record; c record; r record;
begin
  if not public.is_staff() then raise exception 'Chỉ Chợ Bida tạo phiếu test'; end if;
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  if o.kind not in ('used', 'test') then raise exception 'Đơn này không cần phiếu test'; end if;
  if o.kind = 'used' and o.status not in ('confirmed', 'paid') then
    raise exception 'Đơn % đang "%": chỉ tạo phiếu khi đơn đã xác nhận hoặc đã thanh toán', o.code, o.status; end if;
  if o.kind = 'test' and o.status not in ('new', 'confirmed') then
    raise exception 'Đơn % đang "%": không tạo phiếu được', o.code, o.status; end if;
  if exists (select 1 from public.test_reports where order_id = o.id and status <> 'void') then
    raise exception 'Đơn % đã có phiếu test. Hủy phiếu cũ trước nếu muốn làm lại.', o.code; end if;
  select * into t from public.ctv where id = p_ctv;
  if not found then raise exception 'Chọn thợ test'; end if;
  if t.status <> 'active' then raise exception 'Thợ % chưa ở trạng thái Đang làm', t.name; end if;
  select code, name into c from public.cues where code = o.items->0->>'code';
  insert into public.test_reports (order_id, prev_status, cue_code, cue_name, ctv_id, ctv_name, mode)
  values (o.id, o.status, coalesce(c.code, o.items->0->>'code'), coalesce(c.name, o.items->0->>'name', 'Cơ của khách'),
          t.id, t.name, case when o.delivery = 'meet' then 'meet' else 'remote' end)
  returning * into r;
  perform set_config('cb.flow', 'on', true);
  update public.orders set status = 'inspecting', ctv_id = t.id, updated_at = now() where id = o.id;
  return jsonb_build_object('code', r.code, 'token', r.token, 'key', r.view_key);
end $$;
revoke all on function public.staff_new_report(uuid, uuid) from public, anon;
grant execute on function public.staff_new_report(uuid, uuid) to authenticated;

-- 5) Quản lý hủy phiếu (chỉ khi người mua chưa xác nhận). Đơn quay về trạng thái trước khi test.
create or replace function public.staff_void_report(p_code text, p_reason text) returns text
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if not public.is_staff() then raise exception 'Chỉ Chợ Bida hủy phiếu'; end if;
  if coalesce(trim(p_reason), '') = '' then raise exception 'Ghi lý do hủy phiếu'; end if;
  select * into r from public.test_reports where code = upper(trim(p_code)) for update;
  if not found then raise exception 'Không tìm thấy phiếu'; end if;
  if r.status not in ('draft', 'submitted') then raise exception 'Phiếu % đã khóa, không hủy được', r.code; end if;
  update public.test_reports set status = 'void', void_reason = left(p_reason, 300), voided_at = now() where id = r.id;
  perform set_config('cb.flow', 'on', true);
  update public.orders set status = r.prev_status, updated_at = now() where id = r.order_id and status = 'inspecting';
  return 'ok';
end $$;
revoke all on function public.staff_void_report(text, text) from public, anon;
grant execute on function public.staff_void_report(text, text) to authenticated;

-- Khi phiếu được xác nhận: đơn hàng lướt đạt -> "Đã test xong" (được giao); đơn đặt test -> "Hoàn tất".
-- Đơn hàng lướt KHÔNG đạt: đơn giữ "Đang test cơ", quản lý hoàn tiền cho khách.
create or replace function public.report_apply(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r record; o record;
begin
  select * into r from public.test_reports where id = p_id;
  select * into o from public.orders where id = r.order_id;
  perform set_config('cb.flow', 'on', true);
  if r.status = 'confirmed' then
    if o.kind = 'test' then
      update public.orders set status = 'done', updated_at = now() where id = o.id and status = 'inspecting';
    elsif r.result = 'pass' then
      update public.orders set status = 'approved', updated_at = now() where id = o.id and status = 'inspecting';
    end if;
  elsif r.status = 'declined' then
    update public.orders set status = 'disputed', updated_at = now(),
      dispute_note = left('Không đồng ý phiếu test ' || r.code || ': ' || coalesce(r.buyer_note, ''), 800)
      where id = o.id and status = 'inspecting';
  end if;
end $$;
revoke all on function public.report_apply(uuid) from public, anon, authenticated;

-- 6) Thợ test mở link riêng
create or replace function public.ctv_report(p_token text) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object('id', r.id, 'code', r.code, 'status', r.status, 'mode', r.mode, 'cue_code', r.cue_code, 'cue_name', r.cue_name,
         'ctv_name', r.ctv_name, 'checks', r.checks, 'weight', r.weight, 'tip_mm', r.tip_mm, 'result', r.result, 'summary', r.summary,
         'video_url', r.video_url, 'photos', r.photos, 'view_key', r.view_key, 'submitted_at', r.submitted_at, 'buyer_at', r.buyer_at,
         'order_code', o.code, 'order_kind', o.kind, 'test_when', o.test_when, 'province', o.province, 'delivery', o.delivery)
  from public.test_reports r join public.orders o on o.id = r.order_id
  where r.token = p_token and r.status <> 'void';
$$;
revoke all on function public.ctv_report(text) from public;
grant execute on function public.ctv_report(text) to anon, authenticated;

create or replace function public.report_fill(r_id uuid, p jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare ph text[];
begin
  select coalesce(array_agg(x), '{}') into ph from jsonb_array_elements_text(coalesce(p->'photos', '[]'::jsonb)) x;
  if array_length(ph, 1) > 12 then raise exception 'Tối đa 12 ảnh'; end if;
  if exists (select 1 from unnest(ph) x where x not like 'phieu/' || r_id::text || '/%') then raise exception 'Ảnh không hợp lệ'; end if;
  update public.test_reports set
    checks = coalesce(p->'checks', '{}'::jsonb),
    weight = nullif(left(trim(p->>'weight'), 30), ''),
    tip_mm = nullif(left(trim(p->>'tip_mm'), 30), ''),
    result = case when p->>'result' in ('pass', 'fail') then p->>'result' end,
    summary = nullif(left(trim(p->>'summary'), 800), ''),
    video_url = nullif(left(trim(p->>'video_url'), 300), ''),
    photos = ph
  where id = r_id and status = 'draft';
end $$;
revoke all on function public.report_fill(uuid, jsonb) from public, anon, authenticated;

create or replace function public.ctv_save(p_token text, p jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  select * into r from public.test_reports where token = p_token and status <> 'void' for update;
  if not found then raise exception 'Link phiếu không đúng hoặc phiếu đã hủy'; end if;
  if r.status <> 'draft' then raise exception 'Phiếu đã nộp, không sửa được'; end if;
  perform public.report_fill(r.id, p);
  return 'ok';
end $$;
revoke all on function public.ctv_save(text, jsonb) from public;
grant execute on function public.ctv_save(text, jsonb) to anon, authenticated;

-- Thợ nộp phiếu và ký. Người mua đứng cạnh thì ký luôn (p_buyer_sig + 4 số cuối SĐT đặt đơn).
create or replace function public.ctv_submit(p_token text, p jsonb, p_ctv_sig text, p_buyer_sig text default null, p_last4 text default null) returns text
language plpgsql security definer set search_path = public as $$
declare r record; o record; k text; v text; bad int := 0;
begin
  select * into r from public.test_reports where token = p_token and status <> 'void' for update;
  if not found then raise exception 'Link phiếu không đúng hoặc phiếu đã hủy'; end if;
  if r.status <> 'draft' then raise exception 'Phiếu đã nộp rồi'; end if;
  perform public.report_fill(r.id, p);
  select * into r from public.test_reports where id = r.id;
  foreach k in array array['thang', 'ren', 'tip', 'nut', 'that'] loop
    v := r.checks->k->>'v';
    if v is null or v not in ('ok', 'loi', 'na') then raise exception 'Chưa chấm đủ 5 mục kiểm tra'; end if;
    if v = 'loi' then bad := bad + 1;
      if coalesce(trim(r.checks->k->>'n'), '') = '' then raise exception 'Mục có lỗi phải ghi rõ lỗi gì'; end if;
    end if;
  end loop;
  if r.result is null then raise exception 'Chọn kết luận Đạt hoặc Không đạt'; end if;
  if (r.result = 'fail' or bad > 0) and r.summary is null then raise exception 'Ghi nhận xét chung (bắt buộc khi có lỗi hoặc không đạt)'; end if;
  if coalesce(array_length(r.photos, 1), 0) < 2 and r.video_url is null then raise exception 'Cần ít nhất 2 ảnh hoặc 1 link video'; end if;
  if p_ctv_sig is null or p_ctv_sig not like 'data:image/png;base64,%' or length(p_ctv_sig) < 2000 then raise exception 'Thợ test chưa ký'; end if;
  update public.test_reports set status = 'submitted', ctv_sig = p_ctv_sig, ctv_signed_at = now(), submitted_at = now() where id = r.id;
  if p_buyer_sig is not null then
    select * into o from public.orders where id = r.order_id;
    if p_buyer_sig not like 'data:image/png;base64,%' or length(p_buyer_sig) < 2000 then raise exception 'Người mua chưa ký'; end if;
    if right(regexp_replace(o.phone, '\D', '', 'g'), 4) <> right(regexp_replace(coalesce(p_last4, ''), '\D', '', 'g'), 4) then
      raise exception '4 số cuối điện thoại người mua không khớp với đơn'; end if;
    update public.test_reports set status = 'confirmed', buyer_sig = p_buyer_sig, buyer_how = 'sign', buyer_at = now() where id = r.id;
    perform public.report_apply(r.id);
    return 'confirmed';
  end if;
  return 'submitted';
end $$;
revoke all on function public.ctv_submit(text, jsonb, text, text, text) from public;
grant execute on function public.ctv_submit(text, jsonb, text, text, text) to anon, authenticated;

-- 7) Người đặt đơn (ở xa) xác nhận phiếu trên trang Tra cứu đơn
create or replace function public.buyer_report_answer(p_code text, p_phone text, p_ok boolean, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare o record; r record;
begin
  select * into o from public.orders where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g');
  if not found then raise exception 'Không tìm thấy đơn'; end if;
  select * into r from public.test_reports where order_id = o.id and status <> 'void' for update;
  if not found or r.status <> 'submitted' then raise exception 'Phiếu test chưa sẵn sàng hoặc đã xác nhận'; end if;
  if p_ok then
    update public.test_reports set status = 'confirmed', buyer_how = 'online', buyer_at = now() where id = r.id;
  else
    if coalesce(trim(p_note), '') = '' then raise exception 'Cho Chợ Bida biết bạn không đồng ý điểm nào'; end if;
    update public.test_reports set status = 'declined', buyer_how = 'online', buyer_at = now(), buyer_note = left(p_note, 800) where id = r.id;
  end if;
  perform public.report_apply(r.id);
  return case when p_ok then 'confirmed' else 'declined' end;
end $$;
revoke all on function public.buyer_report_answer(text, text, boolean, text) from public;
grant execute on function public.buyer_report_answer(text, text, boolean, text) to anon, authenticated;

-- 8) Xem phiếu công khai (link + QR). Không lộ tên, SĐT, chữ ký.
create or replace function public.report_view(p_code text, p_key text) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object('code', r.code, 'status', r.status, 'mode', r.mode, 'cue_code', r.cue_code, 'cue_name', r.cue_name,
         'ctv_name', r.ctv_name, 'checks', r.checks, 'weight', r.weight, 'tip_mm', r.tip_mm, 'result', r.result, 'summary', r.summary,
         'video_url', r.video_url, 'photos', r.photos, 'ctv_signed_at', r.ctv_signed_at, 'buyer_how', r.buyer_how, 'buyer_at', r.buyer_at,
         'buyer_note', case when r.status = 'declined' then r.buyer_note end, 'void_reason', r.void_reason, 'created_at', r.created_at,
         'order_kind', o.kind, 'buyer_key', o.buyer_key, 'test_role', o.test_role,
         'seller_alias', (select p.alias from public.cues c join public.profiles p on p.user_id = c.seller_id where c.code = r.cue_code))
  from public.test_reports r join public.orders o on o.id = r.order_id
  where r.code = upper(trim(p_code)) and r.view_key = p_key and r.status <> 'draft';
$$;
revoke all on function public.report_view(text, text) from public;
grant execute on function public.report_view(text, text) to anon, authenticated;

-- 9) Ảnh phiếu: thợ tải lên thư mục phieu/<id phiếu>/ khi phiếu còn đang điền
create or replace function public.report_upload_ok(p_id text) returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from public.test_reports where id::text = p_id and status = 'draft');
$$;
grant execute on function public.report_upload_ok(text) to anon, authenticated;
drop policy if exists anh_co_phieu_write on storage.objects;
create policy anh_co_phieu_write on storage.objects for insert to anon, authenticated
  with check (bucket_id = 'anh-co' and (storage.foldername(name))[1] = 'phieu' and public.report_upload_ok((storage.foldername(name))[2]));

-- 10) Tra cứu đơn: thêm thông tin phiếu test
create or replace function public.track_order(p_code text, p_phone text) returns jsonb
language sql security definer set search_path = public stable as $$
  select jsonb_build_object('code', code, 'kind', kind, 'items', items, 'subtotal', subtotal, 'test_fee', test_fee,
         'ship_fee', ship_fee, 'total', total, 'deposit', deposit, 'delivery', delivery, 'pay', pay, 'status', status,
         'inspect_url', inspect_url, 'paid_amount', paid_amount, 'buyer_ok_at', buyer_ok_at, 'dispute_note', dispute_note,
         'test_when', test_when, 'created_at', created_at,
         'has_seller', seller_id is not null,
         'reviewed', exists (select 1 from public.reviews r where r.order_id = o.id and r.dir = 'b2s'),
         'report', (select jsonb_build_object('code', t.code, 'key', t.view_key, 'status', t.status, 'result', t.result,
                     'summary', t.summary, 'submitted_at', t.submitted_at, 'buyer_at', t.buyer_at)
                    from public.test_reports t where t.order_id = o.id and t.status <> 'void' limit 1))
  from public.orders o
  where code = upper(trim(p_code))
    and regexp_replace(phone, '\D', '', 'g') = regexp_replace(p_phone, '\D', '', 'g')
  limit 1;
$$;
revoke all on function public.track_order(text, text) from public;
grant execute on function public.track_order(text, text) to anon, authenticated;

-- 11) Tin đăng hiện nhãn "Đã test cơ" + link phiếu đạt gần nhất
drop view if exists public.cues_public;
create view public.cues_public with (security_invoker = false) as
  select c.id, c.code, c.name, c.kind, c.brand, c.shaft, c.weight, c.condition, c.description, c.price, c.area, c.province,
         c.lat, c.lng, c.photos, c.video_url, c.verified, c.check_note, c.allow_direct, c.allow_safe, c.status,
         c.sold_price, c.sold_at, c.created_at, c.is_new, c.tip_mm, c.joint, c.bought_year, c.defects, c.point,
         c.new_price, c.prev_price, c.price_cut_at, p.alias as seller_alias,
         t.code as test_code, t.view_key as test_key, t.submitted_at as tested_at
  from public.cues c
  left join public.profiles p on p.user_id = c.seller_id
  left join lateral (select r.code, r.view_key, r.submitted_at from public.test_reports r
                     where r.cue_code = c.code and r.result = 'pass' and r.status in ('submitted', 'confirmed')
                     order by r.submitted_at desc limit 1) t on true
  where c.status in ('live', 'reserved', 'sold');
grant select on public.cues_public to anon, authenticated;
