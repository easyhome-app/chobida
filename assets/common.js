(function(){
  var C = window.CHOBIDA || {};
  var live = !!(C.supabaseUrl && C.supabaseKey && window.supabase);
  var sb = live ? window.supabase.createClient(C.supabaseUrl, C.supabaseKey) : null;
  var KIND = { lo:'Cơ lỗ', carom:'Cơ carom', pha:'Cơ phá, nhảy', ngon:'Ngọn rời', chuoi:'Chuôi rời', pk_lo:'Lơ (phấn)', pk_tip:'Tip, đầu cơ', pk_bao:'Bao, hộp cơ', pk_gang:'Găng tay', pk_noi:'Nối cơ', khac:'Phụ kiện khác' };
  function isAcc(k){ return /^pk_/.test(k||'') || k==='khac'; }
  // Hãng cơ phổ biến ở Việt Nam (tên hãng là thông tin chung). Thêm hãng mới vào đây.
  var BRANDS = ['Predator','Mezz','Cuetec','Fury','Peri','Jacoby','Longoni','Tarik','How','JFlowers','Dragon','Poison','Lucasi','Mit','Universal','Leadsuper','Cuppa','Dufferin','Infinity','Viking','Meucci','McDermott','Schon','Rhino','Libre','Molinari','Adam','Konllen','Khác'];
  var DEMO = [
    { code:'C001', name:'Mezz EC7, ngọn WX700', kind:'lo', brand:'Mezz', is_new:false, shaft:'Maple 12,5 mm', weight:'19,5 oz', condition:'Thẳng, xước nhẹ ở cán', price:7800000, area:'Phú Hội, Huế', province:'Huế', lat:16.46, lng:107.60, verified:true, check_note:'Độ thẳng đạt, ren chặt, hàng chính hãng', status:'live', photos:[], allow_direct:true, allow_safe:true },
    { code:'C002', name:'Predator REVO 12.4, ngọn carbon', kind:'lo', brand:'Predator', is_new:false, shaft:'Carbon 12,4 mm', weight:'19 oz', condition:'Thẳng, tip mới thay', price:13500000, area:'Hải Châu, Đà Nẵng', province:'Đà Nẵng', lat:16.05, lng:108.21, verified:true, status:'live', photos:[], allow_direct:true, allow_safe:true },
    { code:'C003', name:'Fury DL, kèm bao', kind:'lo', brand:'Fury', is_new:false, shaft:'Maple 13 mm', weight:'19 oz', condition:'Tip cần thay', price:2200000, area:'Hương Thủy, Huế', province:'Huế', lat:16.40, lng:107.69, verified:false, status:'live', photos:[], allow_direct:true, allow_safe:true },
    { code:'C004', name:'Libre carom 3 băng', kind:'carom', brand:'Libre', is_new:false, shaft:'Maple 11,8 mm', weight:'18 oz', condition:'Thẳng', price:3500000, area:'Đông Hà, Quảng Trị', province:'Quảng Trị', lat:16.82, lng:107.10, verified:false, status:'sold', sold_price:3300000, photos:[], allow_direct:true, allow_safe:true }
    ,{ code:'C005', name:'Cuetec Cynergy 15K, ngọn carbon 12,5', kind:'lo', brand:'Cuetec', is_new:true, shaft:'Carbon 12,5 mm', weight:'19 oz', condition:'Mới nguyên hộp, bảo hành hãng', price:16500000, area:'Chợ Bida, Huế', province:'Huế', verified:true, check_note:'Hàng mới chính hãng, có tem', status:'live', photos:[], allow_direct:true, allow_safe:true }
  ];
  function vnd(n){ return n ? n.toLocaleString('vi-VN') + 'đ' : 'Liên hệ báo giá'; }
  function esc(s){ return String(s==null?'':s).replace(/[&<>"']/g,function(c){return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];}); }
  function km(a,b){ if(!a||!b||a.lat==null||b.lat==null) return null; var R=6371,dLa=(b.lat-a.lat)*Math.PI/180,dLo=(b.lng-a.lng)*Math.PI/180;
    var x=Math.sin(dLa/2)*Math.sin(dLa/2)+Math.cos(a.lat*Math.PI/180)*Math.cos(b.lat*Math.PI/180)*Math.sin(dLo/2)*Math.sin(dLo/2); return 2*R*Math.asin(Math.sqrt(x)); }
  function kmText(d){ if(d==null) return ''; return d<1 ? 'dưới 1 km' : 'cách ' + (d<10 ? d.toFixed(1).replace('.',',') : Math.round(d)) + ' km'; }
  // Danh mục cơ mới của đối tác: file tĩnh assets/co-moi.json (mã M001...)
  var newP=null;
  function listNew(){ if(C.showNew===false) return Promise.resolve([]); if(!newP) newP=fetch('/assets/co-moi.json').then(function(r){return r.ok?r.json():[];}).then(function(a){return a.filter(function(c){return !c.hidden;});}).catch(function(){return [];}); return newP; }
  async function listCues(){
    var nw = await listNew();
    if(!live) return DEMO.concat(nw);
    var r = await sb.from('cues_public').select('*').order('created_at',{ascending:false}).limit(500);
    if(r.error) throw r.error; return r.data.concat(nw);
  }
  async function getCue(code){
    if(/^M\d+$/.test(code)){ var nw=await listNew(); return nw.find(function(c){return c.code===code;})||null; }
    if(!live) return DEMO.find(function(c){return c.code===code;})||null;
    var r = await sb.from('cues_public').select('*').eq('code',code).maybeSingle();
    if(r.error) throw r.error; return r.data;
  }
  async function sendRequest(req){
    if(!live){ await new Promise(function(r){setTimeout(r,400);}); return; }
    var r = await sb.from('requests').insert(req); if(r.error) throw r.error;
  }
  function zaloLink(text){ return 'https://zalo.me/' + (C.zalo||''); }
  // Giỏ hàng (chỉ hàng mới). Hàng cũ đi luồng mua qua Chợ Bida riêng, mỗi đơn một món.
  var CK='cb_cart';
  function cart(){ try{ return JSON.parse(localStorage.getItem(CK))||[]; }catch(e){ return []; } }
  function saveCart(a){ localStorage.setItem(CK, JSON.stringify(a)); badge(); }
  function addCart(c,qty){ var a=cart(), f=a.find(function(x){return x.code===c.code;});
    if(f) f.qty=Math.min(10,f.qty+(qty||1)); else a.push({code:c.code,name:c.name,price:c.price||0,brand:c.brand||'',img:(c.photos&&c.photos[0])||'',url:c.url||('/co/?ma='+c.code),qty:qty||1});
    saveCart(a); }
  function badge(){ var n=cart().reduce(function(s,x){return s+x.qty;},0);
    document.querySelectorAll('[data-cart-n]').forEach(function(el){ el.textContent=n; el.classList.toggle('hide',!n); }); }
  document.addEventListener('DOMContentLoaded', badge);
  function digits(s){ return String(s||'').replace(/\D/g,''); }
  async function placeOrder(o){
    if(!live){ await new Promise(function(r){setTimeout(r,400);}); return 'DH-MAU'; }
    var r = await sb.rpc('place_order', { p:o });
    if(!r.error) return r.data;
    // Chưa chạy cap-nhat-4.sql: vẫn lưu thành yêu cầu để không mất khách
    var msg=(o.kind==='used'?'[MUA QUA CHỢ BIDA] ':'[ĐƠN HÀNG MỚI] ')+o.items.map(function(i){return i.code+' x'+i.qty;}).join(', ')+' | '+(o.province||'')+' '+(o.address||'')+' | '+o.delivery+'/'+o.pay+(o.note?' | '+o.note:'');
    var r2 = await sb.from('requests').insert({ cue_code:o.items[0].code, mode:'safe', name:o.name, phone:o.phone, message:msg.slice(0,500) });
    if(r2.error) throw r.error; return null;
  }
  async function trackOrder(code, phone){
    if(!live) return null;
    var r = await sb.rpc('track_order', { p_code:code, p_phone:phone }); if(r.error) throw r.error; return r.data;
  }
  function qr(amount, memo){ var k=C.bank; return 'https://img.vietqr.io/image/'+k.bin+'-'+k.account+'-compact2.png?amount='+amount+'&addInfo='+encodeURIComponent(memo)+'&accountName='+encodeURIComponent(k.holder); }

  // Thu nhỏ ảnh và gắn logo Chợ Bida ở góc dưới phải (xóa luôn thông tin vị trí trong ảnh)
  var _logo=null;
  function logoImg(){ if(_logo) return _logo; _logo=new Promise(function(ok){ var im=new Image(); im.onload=function(){ ok(im); }; im.onerror=function(){ ok(null); }; im.src='/assets/logo-toi.svg'; }); return _logo; }
  async function photo(f, max){ max=max||1600; var lg=await logoImg();
    return new Promise(function(ok){ var im=new Image(); im.onload=function(){ var s=Math.min(1,max/Math.max(im.width,im.height)), c=document.createElement('canvas');
      c.width=Math.round(im.width*s); c.height=Math.round(im.height*s); var x=c.getContext('2d'); x.drawImage(im,0,0,c.width,c.height);
      if(lg){ var w=Math.round(Math.max(110,Math.min(c.width,c.height)*0.24)), h=Math.round(w*248/928), pad=Math.round(h*0.28), m=Math.round(Math.min(c.width,c.height)*0.03);
        var bx=c.width-w-pad*2-m, by=c.height-h-pad*2-m, r=(h+pad*2)/2;
        x.globalAlpha=.55; x.fillStyle='#0B3F30'; x.beginPath(); x.moveTo(bx+r,by); x.arcTo(bx+w+pad*2,by,bx+w+pad*2,by+h+pad*2,r); x.arcTo(bx+w+pad*2,by+h+pad*2,bx,by+h+pad*2,r); x.arcTo(bx,by+h+pad*2,bx,by,r); x.arcTo(bx,by,bx+w+pad*2,by,r); x.closePath(); x.fill();
        x.globalAlpha=.92; x.drawImage(lg,bx+pad,by+pad,w,h); x.globalAlpha=1; }
      c.toBlob(ok,'image/jpeg',max<1000?0.78:0.82); }; im.src=URL.createObjectURL(f); }); }
  // Giá đồ lướt: giá bán + giá mới gạch ngang + % rẻ hơn
  function off(c){ return (!c.is_new && c.new_price && c.price && c.new_price>c.price)?Math.round((1-c.price/c.new_price)*100):0; }
  function cut(c){ return (c.price_cut_at && c.prev_price>c.price && (Date.now()-new Date(c.price_cut_at))<14*864e5)?Math.round((1-c.price/c.prev_price)*100):0; }
  function priceOld(c){ var o=off(c), k=cut(c);
    return (o?'<span class="pold"><s>'+vnd(c.new_price)+'</s><b>-'+o+'%</b></span>':'')+(k?'<span class="pcut">Vừa giảm '+k+'% (từ '+vnd(c.prev_price)+')</span>':''); }
  window.CB = { C:C, live:live, sb:sb, KIND:KIND, BRANDS:BRANDS, vnd:vnd, esc:esc, km:km, kmText:kmText, listCues:listCues, getCue:getCue, sendRequest:sendRequest, zaloLink:zaloLink, isAcc:isAcc, cart:cart, saveCart:saveCart, addCart:addCart, badge:badge, digits:digits, placeOrder:placeOrder, trackOrder:trackOrder, qr:qr, photo:photo, off:off, cut:cut, priceOld:priceOld };
})();
