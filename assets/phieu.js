// Phiếu test cơ: mục kiểm tra, hiển thị phiếu, ô ký bằng ngón tay, mã QR
(function(){
  var ITEMS=[
    ['thang','Độ thẳng','Lăn trên mặt bàn, soi dọc thân. Ngọn và chuôi riêng từng phần.'],
    ['ren','Ren và khớp nối','Vặn thử: rơ, lỏng, ren mòn hoặc đã sửa.'],
    ['tip','Tip, ferrule, đầu ngọn','Độ mòn tip, nứt ferrule, đường kính đầu ngọn.'],
    ['nut','Vết nứt, cong vênh, sửa chữa','Soi dưới đèn: đầu chuôi, khớp, tay cầm, đuôi.'],
    ['that','Hàng thật','Logo, serial, chi tiết hoàn thiện đúng hãng.']
  ];
  var V={ok:['Đạt','ok'],loi:['Có lỗi','bad'],na:['Không áp dụng','na']};
  var ST={draft:'Thợ đang điền',submitted:'Chờ người mua xác nhận',confirmed:'Đã xác nhận',declined:'Người mua không đồng ý',void:'Đã hủy'};
  var esc=function(s){ return String(s==null?'':s).replace(/[&<>"']/g,function(c){return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];}); };
  function when(t){ return t?new Date(t).toLocaleString('vi-VN',{hour:'2-digit',minute:'2-digit',day:'2-digit',month:'2-digit',year:'numeric'}):''; }
  function photoUrl(p){ return /^https?:/.test(p)?p:CB.sb.storage.from('anh-co').getPublicUrl(p).data.publicUrl; }
  function link(code,key){ return location.origin+'/phieu-test/?ma='+encodeURIComponent(code)+'&k='+encodeURIComponent(key); }

  // Toàn bộ phiếu (dùng ở trang xem phiếu)
  function view(r){
    var pass=r.result==='pass', ck=r.checks||{};
    var h='<div class="pt-head"><div><div class="pt-eye">Phiếu test cơ Chợ Bida</div><h1>'+esc(r.code)+'</h1>'+
      '<div class="pt-sub">'+esc(r.cue_name)+(r.cue_code?' · mã '+esc(r.cue_code):'')+'</div></div>'+
      '<div class="pt-res '+(pass?'pass':'fail')+'">'+(pass?'ĐẠT':'KHÔNG ĐẠT')+'</div></div>';
    if(r.status==='void') h+='<div class="pt-warn">Phiếu này đã bị hủy'+(r.void_reason?': '+esc(r.void_reason):'')+'. Không dùng làm căn cứ.</div>';
    h+='<div class="pt-meta"><span>Trạng thái: <b>'+ST[r.status]+'</b></span>'+(r.seller_alias?'<span>Người bán: <b>'+esc(r.seller_alias)+'</b></span>':'')+
      (r.buyer_key?'<span>'+(r.order_kind==='test'?'Người đặt test':'Người mua')+': <b>'+esc(r.buyer_key)+'</b></span>':'')+'</div>';
    h+='<ul class="pt-list">'+ITEMS.map(function(it){ var c=ck[it[0]]||{}, v=V[c.v]||['Chưa chấm','na'];
      return '<li><span class="pt-ic '+v[1]+'"></span><div><b>'+it[1]+'</b>'+(c.n?'<p>'+esc(c.n)+'</p>':'')+'</div><em class="'+v[1]+'">'+v[0]+'</em></li>'; }).join('')+'</ul>';
    if(r.weight||r.tip_mm) h+='<div class="pt-meta">'+(r.weight?'<span>Cân nặng: <b>'+esc(r.weight)+'</b></span>':'')+(r.tip_mm?'<span>Đầu ngọn: <b>'+esc(r.tip_mm)+'</b></span>':'')+'</div>';
    if(r.summary) h+='<div class="pt-sum"><b>Nhận xét của thợ test</b><p>'+esc(r.summary)+'</p></div>';
    if(r.photos&&r.photos.length) h+='<div class="pt-ph">'+r.photos.map(function(p){ var u=photoUrl(p); return '<a href="'+esc(u)+'" target="_blank" rel="noopener"><img src="'+esc(u)+'" alt="Ảnh test" loading="lazy"></a>'; }).join('')+'</div>';
    if(r.video_url) h+='<p><a class="btn alt" target="_blank" rel="noopener" href="'+esc(r.video_url)+'">Xem video test</a></p>';
    h+='<div class="pt-sign"><div><span class="pt-ic ok"></span><div><b>Thợ test: '+esc(r.ctv_name)+'</b><p>Đã ký lúc '+when(r.ctv_signed_at)+'</p></div></div>'+
      '<div>'+(r.status==='confirmed'?'<span class="pt-ic ok"></span><div><b>Người '+(r.order_kind==='test'?'đặt test':'mua')+' đã xác nhận</b><p>'+(r.buyer_how==='sign'?'Ký tại chỗ':'Bấm đồng ý trên Chợ Bida')+' lúc '+when(r.buyer_at)+'</p></div>':
        r.status==='declined'?'<span class="pt-ic bad"></span><div><b>Người mua không đồng ý</b><p>'+esc(r.buyer_note||'')+'</p></div>':
        '<span class="pt-ic na"></span><div><b>Chờ người '+(r.order_kind==='test'?'đặt test':'mua')+' xác nhận</b></div>')+'</div></div>';
    h+='<p class="pt-foot">Phiếu đã nộp thì khóa, không ai sửa được, kể cả Chợ Bida. Tên và số điện thoại các bên được ẩn.</p>';
    return h;
  }

  // Ô ký: vẽ bằng ngón tay, trả về ảnh PNG
  function pad(canvas){
    var ctx=canvas.getContext('2d'), drawing=false, n=0, last=null;
    function size(){ var r=canvas.getBoundingClientRect(), d=Math.min(2,window.devicePixelRatio||1); canvas.width=r.width*d; canvas.height=r.height*d; ctx.setTransform(d,0,0,d,0,0); ctx.lineWidth=2.4; ctx.lineCap='round'; ctx.lineJoin='round'; ctx.strokeStyle='#14201B'; n=0; }
    function pt(e){ var r=canvas.getBoundingClientRect(); return {x:e.clientX-r.left,y:e.clientY-r.top}; }
    canvas.style.touchAction='none';
    canvas.addEventListener('pointerdown',function(e){ drawing=true; last=pt(e); canvas.setPointerCapture(e.pointerId); });
    canvas.addEventListener('pointermove',function(e){ if(!drawing) return; var p=pt(e); ctx.beginPath(); ctx.moveTo(last.x,last.y); ctx.lineTo(p.x,p.y); ctx.stroke(); last=p; n++; });
    ['pointerup','pointercancel'].forEach(function(t){ canvas.addEventListener(t,function(){ drawing=false; }); });
    size();
    return { clear:size, empty:function(){ return n<15; }, png:function(){ return canvas.toDataURL('image/png'); } };
  }

  function qr(text,cell){ var q=qrcode(0,'M'); q.addData(text); q.make(); return q.createSvgTag({cellSize:cell||4,margin:2,scalable:true}); }

  window.PHIEU={ITEMS:ITEMS,V:V,ST:ST,view:view,pad:pad,qr:qr,link:link,when:when,photoUrl:photoUrl};
})();
