// Đánh giá người bán, người mua. Tên thật luôn ẩn: người bán hiện mã CB-XXXXX, người mua hiện mã K-XXXXX.
(function(){
  var esc=function(s){ return CB.esc(s==null?'':String(s)); };
  var TAGS_SELLER=['Đúng mô tả','Cơ thẳng, đẹp','Đóng gói kỹ','Giao nhanh','Nhiệt tình','Sai mô tả','Chậm trả lời'];
  var TAGS_BUYER=['Thanh toán nhanh','Lịch sự','Nhận hàng đúng hẹn','Bom hàng','Đổi ý vô lý','Khó liên lạc'];
  var CONTACT=/(\+?84|0)[\s.\-]*([0-9][\s.\-]*){8,10}|zalo|facebook\.com|fb\.com|m\.me\/|https?:\/\//i;
  function stars(n){ n=Math.round(Number(n)||0); var h=''; for(var i=1;i<=5;i++) h+='<i class="'+(i<=n?'on':'')+'">★</i>'; return '<span class="stars" aria-label="'+n+' trên 5 sao">'+h+'</span>'; }
  function month(d){ d=new Date(d); return (d.getMonth()+1)+'/'+d.getFullYear(); }
  function day(d){ return new Date(d).toLocaleDateString('vi-VN'); }
  function review(r, who){ return '<div class="rv">'+stars(r.stars)+(r.tags&&r.tags.length?' <span class="rv-tags">'+r.tags.map(function(t){return '<em>'+esc(t)+'</em>';}).join('')+'</span>':'')+
      (r.comment?'<p>'+esc(r.comment)+'</p>':r.hidden?'<p class="rv-hid">Lời nhận xét đã được Chợ Bida ẩn vì vi phạm quy định. Số sao vẫn được tính.</p>':'')+'<small>'+(who||('Khách '+esc(r.buyer)))+(r.item?' · mua '+esc(r.item):'')+' · '+day(r.created_at)+'</small></div>'; }
  function repBox(rep, opts){
    if(!rep) return '';
    var top='<div class="rep-hd"><span class="rep-av">'+esc(rep.alias.slice(3,5))+'</span><div><b>Người bán '+esc(rep.alias)+'</b><div class="rep-meta">'+
      (rep.n?stars(rep.avg)+' <b>'+String(rep.avg).replace('.',',')+'</b> · '+rep.n+' đánh giá':'<span class="rep-new">Người bán mới</span>')+
      ' · Đã bán '+rep.sold+' · Tham gia '+month(rep.since)+'</div></div></div>';
    var note='<p class="rep-note">Tên thật và số điện thoại của người bán, người mua đều được Chợ Bida giữ kín. Chỉ người đã mua qua Chợ Bida mới đánh giá được.</p>';
    var list=rep.reviews&&rep.reviews.length?rep.reviews.slice(0,(opts&&opts.all)?50:5).map(function(r){return review(r);}).join(''):'<p class="rep-note">Chưa có đánh giá. Mua qua Chợ Bida để được giữ tiền đến khi bạn hài lòng.</p>';
    var more=opts&&opts.link?'<a class="btn line rep-link" href="/nguoi-ban/?ma='+encodeURIComponent(rep.alias)+'">Xem trang người bán'+(rep.live>1?' và '+(rep.live-1)+' món khác':'')+'</a>':'';
    return '<div class="rep card2">'+top+note+list+more+'</div>';
  }
  function dist(rep){ if(!rep||!rep.n) return ''; var d=rep.dist||{}; var h='';
    for(var i=5;i>=1;i--){ var n=d[i]||0, w=Math.round(n*100/rep.n); h+='<div class="dist"><span>'+i+' ★</span><i><b style="width:'+w+'%"></b></i><span>'+n+'</span></div>'; }
    return '<div class="dists">'+h+'</div>'; }
  async function rep(alias){ if(!CB.live||!alias) return null; var r=await CB.sb.rpc('seller_rep',{p_alias:alias}); return r.error?null:r.data; }
  // Ô chấm sao: trả về HTML, gắn sự kiện bằng bind(root, onSend)
  function form(tags, title){ return '<div class="rate-f"><b>'+esc(title)+'</b><div class="star-in" role="radiogroup">'+[1,2,3,4,5].map(function(i){return '<button type="button" data-s="'+i+'" aria-label="'+i+' sao">★</button>';}).join('')+'</div>'+
      '<div class="tag-in">'+tags.map(function(t){return '<button type="button" data-t="'+esc(t)+'">'+esc(t)+'</button>';}).join('')+'</div>'+
      '<textarea rows="2" maxlength="300" placeholder="Nhận xét thêm (không ghi số điện thoại, tên thật)"></textarea><button type="button" class="btn rate-send">Gửi đánh giá</button><p class="err"></p></div>'; }
  function bind(root, onSend){
    var s=0, tg=[], err=root.querySelector('.err');
    root.querySelectorAll('.star-in button').forEach(function(b){ b.onclick=function(){ s=+b.dataset.s; root.querySelectorAll('.star-in button').forEach(function(x){ x.classList.toggle('on',+x.dataset.s<=s); }); }; });
    root.querySelectorAll('.tag-in button').forEach(function(b){ b.onclick=function(){ var t=b.dataset.t, i=tg.indexOf(t); if(i>=0) tg.splice(i,1); else if(tg.length<6) tg.push(t); b.classList.toggle('on',i<0); }; });
    root.querySelector('.rate-send').onclick=async function(){ var c=root.querySelector('textarea').value.trim(); err.textContent='';
      if(!s){ err.textContent='Chọn số sao trước nhé.'; return; }
      if(CONTACT.test(c)){ err.textContent='Nhận xét không ghi số điện thoại, Zalo, Facebook hay link.'; return; }
      this.disabled=true; try{ await onSend(s,tg,c); }catch(e){ err.textContent=(e&&e.message)||'Chưa gửi được'; this.disabled=false; } };
  }
  window.RATE={dist:dist,TAGS_SELLER:TAGS_SELLER,TAGS_BUYER:TAGS_BUYER,CONTACT:CONTACT,stars:stars,review:review,repBox:repBox,rep:rep,form:form,bind:bind};
})();
