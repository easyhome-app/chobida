// Luồng mua hàng: hàng mới (giỏ hàng), hàng cũ qua Chợ Bida (Chợ Bida giữ tiền), đặt test cơ
(function(){
  var C=window.CHOBIDA||{};
  var STEPS={
    used:[
      ['Đặt mua','Gửi đơn, chưa cần trả tiền.'],
      ['Chợ Bida xác nhận và giữ món','Liên hệ người bán trong vòng 2 giờ (giờ làm việc), khóa món ở trạng thái "Có người giữ".'],
      ['Thanh toán vào Chợ Bida','Chuyển khoản toàn bộ, hoặc cọc 10% rồi trả phần còn lại khi nhận. Tiền nằm ở Chợ Bida, người bán chưa nhận.'],
      ['Chợ Bida kiểm tra cơ','Test tại Điểm Chợ Bida Huế, hoặc kiểm tra qua video call nếu người bán ở xa (cơ từ 10 triệu: gửi về Điểm Huế test nếu bạn muốn). Bạn nhận video và phiếu test. Không đạt thì hoàn 100%.'],
      ['Giao hàng hoặc hẹn nhận','Đóng ống cứng giao tận nơi, hoặc nhận tại điểm hẹn có thợ test Chợ Bida.'],
      ['Bạn kiểm tra '+(C.holdDays||3)+' ngày','Đúng phiếu test thì bấm "Đã nhận, hài lòng". Có vấn đề thì bấm "Khiếu nại", Chợ Bida đứng ra xử lý với người bán.'],
      ['Chợ Bida chuyển tiền cho người bán','Chỉ khi bạn đã hài lòng hoặc hết '+(C.holdDays||3)+' ngày không khiếu nại.']
    ],
    'new':[
      ['Đặt hàng','Gửi đơn, chưa cần trả tiền.'],
      ['Chợ Bida xác nhận','Báo còn hàng, phí giao và thời gian giao qua Zalo trong ngày.'],
      ['Thanh toán','Chuyển khoản theo mã QR, hoặc trả tiền khi nhận hàng.'],
      ['Giao hàng','Đóng ống cứng, giao toàn quốc.'],
      ['Hoàn tất','Có vấn đề khi nhận hàng, Chợ Bida xử lý đổi trả với hãng.']
    ],
    test:[
      ['Đặt lịch test','Gửi thông tin cây cơ và giờ muốn test.'],
      ['Chợ Bida xếp thợ test','Chốt giờ, địa điểm và phí qua Zalo.'],
      ['Thợ test kiểm tra','Kiểm tra tận nơi, quay video, lập phiếu test.'],
      ['Nhận phiếu test','Bạn nhận phiếu và video, rồi trả phí test.']
    ]
  };
  // trạng thái → bước đang làm (tính từ 0); số bằng độ dài nghĩa là xong hết
  var AT={
    used:{'new':1,confirmed:2,paid:3,inspecting:3,approved:4,shipping:4,delivered:6,disputed:5,done:7},
    'new':{'new':1,confirmed:2,paid:3,shipping:3,delivered:4,done:5},
    test:{'new':1,confirmed:2,inspecting:2,approved:3,delivered:3,done:4}
  };
  var LABEL={'new':'Chờ Chợ Bida xác nhận',confirmed:'Đã xác nhận, chờ thanh toán',paid:'Chợ Bida đã nhận tiền và đang giữ',inspecting:'Đang test cơ',approved:'Test đạt, chuẩn bị giao',shipping:'Đang giao',delivered:'Đã nhận hàng',disputed:'Đang xử lý khiếu nại',done:'Hoàn tất',cancelled:'Đã hủy',refunded:'Đã hoàn tiền'};
  function steps(kind,status){
    var a=STEPS[kind]||STEPS['new'], at=status==null?-1:(AT[kind]||{})[status];
    return '<ol class="steps">'+a.map(function(s,i){ var cl=at==null?'':i<at?'done':i===at?'now':'';
      return '<li class="'+cl+'"><b>'+s[0]+'</b><span>'+s[1]+'</span></li>'; }).join('')+'</ol>';
  }
  function testFee(price){ var t=C.testFees||[[Infinity,200000]]; for(var i=0;i<t.length;i++) if((price||0)<t[i][0]) return t[i][1]; return t[t.length-1][1]; }
  var SHIELD='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3 4 6v6c0 4.5 3.4 8.3 8 9 4.6-.7 8-4.5 8-9V6l-8-3z"/><path d="m8.5 12 2.5 2.5 4.5-5"/></svg>';
  function usedBox(c){
    var m=encodeURIComponent(c.code);
    return '<div class="hold">'+SHIELD+'<div><b>Chợ Bida đứng giữa giao dịch</b><br><span>Bạn trả tiền vào Chợ Bida. Nhận hàng, kiểm tra ổn rồi Chợ Bida mới chuyển tiền cho người bán. Có khiếu nại, Chợ Bida xử lý.</span></div></div>'+
      '<div class="buy"><a class="btn" href="/thanh-toan/?ma='+m+'">Mua qua Chợ Bida</a>'+
      (c.allow_direct?'<a class="btn line" href="/thanh-toan/?ma='+m+'&cach=hen">Hẹn xem tận tay</a>':'')+'</div>'+
      '<p class="pmeta">Được test cơ miễn phí trước khi giao. Người mua không mất phí dịch vụ. <a href="/test-co/?ma='+m+'">Chỉ muốn đặt test cơ?</a></p>'+
      '<details class="card2" style="margin-top:12px"><summary style="cursor:pointer;font-weight:700">Mua qua Chợ Bida diễn ra thế nào?</summary>'+steps('used')+'</details>';
  }
  window.FLOW={STEPS:STEPS,LABEL:LABEL,steps:steps,testFee:testFee,usedBox:usedBox};
})();
