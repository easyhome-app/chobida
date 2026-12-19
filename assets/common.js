(function(){
  var C = window.CHOBIDA || {};
  var live = !!(C.supabaseUrl && C.supabaseKey && window.supabase);
  var sb = live ? window.supabase.createClient(C.supabaseUrl, C.supabaseKey) : null;
  var KIND = { lo:'Cơ lỗ', carom:'Cơ carom', pha:'Cơ phá, nhảy', ngon:'Ngọn rời', chuoi:'Chuôi rời', khac:'Khác' };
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
  function listNew(){ if(!newP) newP=fetch('/assets/co-moi.json').then(function(r){return r.ok?r.json():[];}).catch(function(){return [];}); return newP; }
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
  window.CB = { C:C, live:live, sb:sb, KIND:KIND, BRANDS:BRANDS, vnd:vnd, esc:esc, km:km, kmText:kmText, listCues:listCues, getCue:getCue, sendRequest:sendRequest, zaloLink:zaloLink };
})();
