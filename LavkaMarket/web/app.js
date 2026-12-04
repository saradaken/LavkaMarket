/* LavkaMarket CEF UI  (window.LVM)
   หน้าเว็บที่ฝังเข้า CEF ของเกม: หน้าล็อกอิน Discord + หน้าราคา
   Lua -> page:  LVM.show(lang) / LVM.hide() / LVM.lang(c) / LVM.profile(json) / LVM.chunk(s)+LVM.recv() / LVM.status(t)
   page -> Lua:  cef.SendMessage('lvm|connect:<code>' | 'lvm|close' | 'lvm|lang:<c>' | 'lvm|sync')               */
(function () {
  var ICON = 'https://cdn.azresources.cloud/projects/arizona-rp/assets/images/donate/128/';
  var S = { rows: [], lang: 'th', profile: null, query: '', buf: '', status: '', fav: {}, page: 0 };
  var LOGO = 'data:image/png;base64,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';
  var PAGE = 15;   // การ์ดต่อหน้า (5 ต่อแถว x 3 แถว พอดีกล่อง)
  try { S.fav = JSON.parse(localStorage.getItem('lvmFav') || '{}') || {}; } catch (e) {}
  var panelExtraCls = function () { return ''; };   // คลาสเสริมของหน้าต่างหลัก
  function saveFav() { try { localStorage.setItem('lvmFav', JSON.stringify(S.fav)); } catch (e) {} }
  // โหมด: 'buy' = ฉันจะซื้อ (เห็นแค่ร้านขาย) / 'sell' = ฉันจะขาย (เห็นแค่ร้านรับซื้อ)
  // ไม่มีหน้าไหนวางสองฝั่งคู่กัน = ไม่เป็นเครื่องมือล่าส่วนต่างราคา
  S.mode = 'buy';
  // ฝั่งร้านรับซื้อ: เปิดใช้แล้ว (SELL_ON = true) ; ปิดกลับ = false (ข้อมูลยังเก็บตามปกติ แค่ไม่แสดง)
  var SELL_ON = true;
  var CARS_ON = false;
  var RICH_ON = true;   // ประกาศในกระดิ่งรองรับลิงก์ซ่อน [ข้อความ](https://…) + การ์ด/ไอคอน + รูป/GIF ![](https://…) + **ตัวหนา**
  var DEV_PAGES = false;   // หน้าที่ยังไม่ปล่อย (อสังหา/ประมูล + ร้านค้า): รุ่นปล่อยปิด
  var BUY_FEE = 0.02;   // ค่าธรรมเนียมฝั่งรับซื้อ 2% (ตามจริงของเซิร์ฟ) — เส้นเขียว = ราคารับซื้อ × 0.98
  // หมวดไอเทมตามประเภทของเกม (ITEM_TYPE_* จากหน้า UI ของเกม) รวมเป็นกลุ่มแบบในเกม
  var CATS = [
    { id: 'acc', ico: 'acc', ty: [3, 6, 73, 75], n: { th: 'อุปกรณ์เสริม', ru: 'Аксессуары', en: 'Accessories' } },
    { id: 'skin', ico: 'skin', ty: [10, 30, 71, 19], n: { th: 'สกิน', ru: 'Скины', en: 'Skins' } },
    { id: 'clothes', ico: 'clothes', ty: [12], n: { th: 'เสื้อผ้า', ru: 'Одежда', en: 'Clothes' } },
    { id: 'veh', ico: 'veh', ty: [2, 68], n: { th: 'ยานพาหนะ', ru: 'Транспорт', en: 'Vehicles' } },
    { id: 'tuning', ico: 'tuning', ty: [4, 7, 23, 24, 49, 55, 57, 77, 81], n: { th: 'จูนรถ', ru: 'Тюнинг', en: 'Tuning' } },
    { id: 'gun', ico: 'gun', ty: [9, 38, 41, 44, 50, 78, 79], n: { th: 'อาวุธ', ru: 'Оружие', en: 'Weapons' } },
    { id: 'improv', ico: 'improv', ty: [8, 20, 22, 32, 48, 59, 65, 66, 67], n: { th: 'อัปเกรด/ตีบวก', ru: 'Улучшения', en: 'Upgrades' } },
    { id: 'box', ico: 'box', ty: [0, 1, 25, 27, 33, 60, 74, 76], n: { th: 'กล่อง/รูเล็ต', ru: 'Ящики и рулетки', en: 'Boxes & roulettes' } },
    { id: 'food', ico: 'food', ty: [14, 31, 35, 36, 37, 40, 42, 51, 70, 72], n: { th: 'อาหาร/ยา', ru: 'Еда и аптечки', en: 'Food & meds' } },
    { id: 'prop', ico: 'prop', ty: [21], n: { th: 'อสังหา/แต่งบ้าน', ru: 'Недвижимость', en: 'Property' } },
    { id: 'other', ico: 'other', ty: [], n: { th: 'อื่น ๆ', ru: 'Другое', en: 'Other' } }
  ];
  var FAV_ON = false;   // หมวด "ติดดาว" (ฟีเจอร์ใหม่: รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ)
  FAV_ON = true; // @@MOB@@
  if (FAV_ON) CATS.unshift({ id: 'fav', ico: 'star', ty: [], n: { th: 'ติดดาว', ru: 'Избранное', en: 'Starred' } });
  var MK_OPTS = ['orig'];   // ตัวเลือกแบบหมุดของปุ่ม "ไปที่ร้าน": รุ่นปล่อย/ทดลองมีต้นฉบับของเกม (/findilavka) อย่างเดียว
  var FINDI_ON = false;   // ปุ่ม "ไปที่ร้าน" (/findilavka เลขแผง) ที่แถวร้านขาย: ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  FINDI_ON = true; // @@MOB@@
  S.setTab = 'map';   // แท็บที่เปิดอยู่ในหน้าตั้งค่า
  var VERDICT_ON = false;   // แถบสรุปใต้กราฟหน้าไอเทม ("ราคาขายต่ำสุดตอนนี้ ... ถูกกว่า/แพงกว่าราคาปกติ 30 วัน ~N%") + ป้าย "ถูกกว่า/แพงกว่าปกติ" บนแถวร้าน : เจ้าของสั่งถอดออกก่อน (4 ธ.ค.) รุ่นปล่อยปิดไว้
  var ERRDOT_ON = true;   // จุดแดงข้อผิดพลาด (โปรไฟล์/เมนูรายงาน) + สถานะเชื่อมต่อ (จุดข้างชื่อเซิร์ฟ) : ปล่อยใน 0.5.9
  var STALE_ON = false;   // แถวร้านที่ข้อมูลเก่าเกิน 30 นาทีให้สีจาง: ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  STALE_ON = true; // @@MOB@@
  var ITEMDESC_ON = false;   // คำอธิบายไอเทมต้นฉบับ (สี/อีโมจิ/ขึ้นบรรทัด) : ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  ITEMDESC_ON = true; //  
  var SIDEMINI_ON = false;   // แถบข้างซ้ายหุบเหลือแต่ไอคอน: ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  SIDEMINI_ON = true; //  
  var PIECE_ON = false;   // ค่าเฉพาะชิ้น (ก๊ก/верность/улучшение) ของร้านที่คลิก + ข้อความคงที่แบบมีสี : ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  var ITEMPAGE2_ON = false;   // หน้ารายละเอียดไอเทมจัดใหม่ (การ์ดข้อเสนอ + รายการร้านเต็มความกว้าง) : ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  ITEMPAGE2_ON = true; //  
  var NOTIF_ON = false;   // กระดิ่งแจ้งเตือน (ประกาศจากบอท Discord + มีอัปเดตใหม่) และเมนูโปรไฟล์แบบใหม่: ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  NOTIF_ON = true; // @@MOB@@
  var OUTSIDE_CLOSE = false;   // แตะ/คลิกนอกหน้าต่าง (พื้นมืดรอบ ๆ) = ปิดหน้าต่าง เหมือนกด ESC : ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  OUTSIDE_CLOSE = true; // @@MOB@@
  var OUTSIDE_DOUBLE = false;   // แตะนอกหน้าต่างต้อง "แตะสองครั้ง" ถึงปิด (ครั้งแรกขึ้นข้อความเตือน) กันเผลอปิด : ฟีเจอร์ใหม่ รุ่นปล่อยปิดไว้จนกว่าจะอนุมัติ
  OUTSIDE_DOUBLE = true; // @@MOB@@
  var INBOX_CLOG = false;   // กล่องการแจ้งเตือน: เอาปุ่ม ✕ ออก (ปิดด้วยแตะนอกกล่อง/ESC) แล้วใส่ปุ่ม "ประวัติเวอร์ชัน" แทน เปิดดูในกล่องเดียวกัน (ฟีเจอร์ใหม่: รุ่นปล่อยปิดไว้ ใช้ร่วมกับ OUTSIDE_CLOSE)
  INBOX_CLOG = true; // @@MOB@@
  function isStale(t) { t = +t || 0; return STALE_ON && t > 0 && Date.now() / 1000 - t > 1800; }
  var CAT_OF = {};
  for (var ci0 = 0; ci0 < CATS.length; ci0++) for (var cj0 = 0; cj0 < CATS[ci0].ty.length; cj0++) CAT_OF[CATS[ci0].ty[cj0]] = CATS[ci0].id;
  S.catOv = {};   // แก้หมวดรายชิ้นจากเซิร์ฟเวอร์ (/config)
  function catOf(r) { return (r && S.catOv[r.base]) || (r && r.ty != null && CAT_OF[r.ty]) || 'other'; }
  function catName(c) { return c.n[S.lang] || c.n.en; }
  S.cat = 'all'; S.catOpen = true;
  try { if (localStorage.getItem('lvmCatOpen') === '0') S.catOpen = false; } catch (e) {}
  try { var sc0 = localStorage.getItem('lvmCat'); if (sc0) S.cat = sc0; } catch (e) {}
  if (!FAV_ON && S.cat === 'fav') S.cat = 'all';   // เคยเลือกหมวดติดดาวในรุ่นเดฟ แล้วมาเปิดรุ่นปล่อย: กลับไปหมวดทั้งหมด (ไม่งั้นรายการว่าง)
  // ตลาดหน้าเดียว: ตัวกรองรายการ all = มีราคาฝั่งใดก็ได้ / sell = มีคนขาย / buy = มีคนรับซื้อ (S.mode ใช้เป็น "มุมมอง" ของหน้าไอเทมเท่านั้น)
  S.flt = 'all'; S.avail = 'now'; S.rng = '30d';
  try { var rg0 = localStorage.getItem('lvmRng'); if (rg0 === '1d' || rg0 === '7d' || rg0 === '30d') S.rng = rg0; } catch (e) {}
  try { var av0 = localStorage.getItem('lvmAvail'); if (av0 === 'gone' || av0 === 'now') S.avail = av0; } catch (e) {}
  try { var fl0 = localStorage.getItem('lvmFlt'); if (fl0 === 'sell' || fl0 === 'buy' || fl0 === 'all') S.flt = fl0; } catch (e) {}
  function sideOf(r) {
    if (S.avail === 'gone') return r.gone ? 1 : 0;   // "ยังไม่มีในตลาดตอนนี้": ไอเทมที่เคยเห็นแต่ตอนนี้ไม่มีร้าน
    if (r.gone) return 0;
    if (S.flt === 'sell') return r.sell ? r.ns || 1 : 0;
    if (S.flt === 'buy') return r.buy ? r.nb || 1 : 0;
    return (r.sell || r.buy) ? 1 : 0;
  }

  var T = {
    th: { title: 'LavkaMarket', sub: 'ตลาดกลางของผู้เล่น', login_h: 'เข้าสู่ระบบด้วย Discord',
          login_t: 'รับรหัสจากบอทในดิสคอร์ดของเรา แล้ววางด้านล่าง',
          code_ph: 'วางรหัสจากบอท เช่น LVKA-XXXX-XXXX', connect: 'เชื่อมต่อ', connecting: 'กำลังเชื่อม...',
          consent: 'เมื่อเชื่อมต่อ = ยินยอมแชร์เฉพาะข้อมูลตลาด (ราคา/จำนวน/ชื่อร้าน) ไม่ส่งข้อมูลส่วนตัว',
          search: 'ค้นหาไอเทม...', buy: 'ซื้อถูกสุด', sell: 'รับซื้อแพงสุด', none: 'ยังไม่มีข้อมูล เดินเปิดดูร้านในตลาด',
          logout: 'ออก', count: 'ไอเทม', empty_price: '-', buy_s: 'ซื้อ', sell_s: 'ขาย', profit: 'กำไร', nosell: 'ไม่มีขาย',
          kpi_items: 'ไอเทมที่มีขาย', kpi_buyers: 'ไอเทมที่มีคนรับซื้อ', bargain_t: 'ซื้อคุ้มตอนนี้', bargain_h: 'ราคาต่ำสุดถูกกว่าราคากลาง 15% ขึ้นไป (มีอย่างน้อย 3 ร้านขาย)', cheaper: 'ถูกกว่ากลาง', goodsell_t: 'ขายได้ราคา', goodsell_h: 'ราคารับซื้อสูงใกล้หรือเกินราคากลาง', recent_more: 'ดูทั้งหมด', flt_all: 'ทั้งหมด', flt_sell: 'มีคนขาย', flt_buy: 'มีคนรับซื้อ', open_mkt: 'เปิดตลาด', open_mkt_h: 'ดูร้านที่ขายและร้านรับซื้อในที่เดียว', av_now: 'มีในตลาดตอนนี้', av_gone: 'ยังไม่มีในตลาดตอนนี้', last_seen: 'เห็นล่าสุด', last_sell: 'ขายถูกสุดครั้งล่าสุด', last_buy: 'รับซื้อสูงสุดครั้งล่าสุด', gone_note: 'ตอนนี้ไม่มีร้านขายหรือรับซื้อ — ราคาด้านบนเป็นราคาครั้งล่าสุดที่เคยเห็น', rng_1d: '1 วัน', rng_7d: '7 วัน', rng_30d: '30 วัน', nav_cars: 'ตลาดรถ', nav_shops: 'ร้านค้า', sh_search: 'ค้นหาชื่อร้าน…', sh_sells: 'ขาย', sh_buys: 'รับซื้อ', sh_seen: 'เห็นล่าสุด', sh_none: 'ไม่พบร้าน', col_item: 'ไอเทม', sh_open: 'ดูร้าน', srv_old: 'ข้อมูลเก่า', n_sell: 'ร้านขาย', n_buy2: 'ร้านรับซื้อ', view_all: 'ดูร้านทั้งหมด', loading: 'กำลังโหลด…', no_sellers: 'ยังไม่เห็นร้านขาย', no_buyers: 'ยังไม่เห็นร้านรับซื้อ', col_shop: 'ร้าน', col_price: 'ราคา', col_qty: 'จำนวน', col_seen: 'เห็นล่าสุด', n_buy: 'ร้านรับ', med: 'กลาง', only_buy: 'ไม่มีคนขาย · ร้านรับซื้อราคานี้', shops: 'ร้าน',
          pull_t: 'ดึงข้อมูลตลาดจากกองกลาง', pull_h: 'ราคาจากผู้เล่น LavkaMarket ในเซิร์ฟนี้ แชร์เฉพาะข้อมูลตลาด (ราคา จำนวน ชื่อร้าน เลขแผง เวลารีสตาร์ทเซิร์ฟ และสถิติซื้อขายของแผงตัวเอง) ไม่แชร์แชท (อ่านประกาศรีสตาร์ทในเครื่องแล้วส่งแค่เวลา) พิกัด หรือรายชื่อผู้เล่น', pull_btn: 'เริ่มดึงข้อมูล', pull_run: 'กำลังดึงข้อมูลจากกองกลาง…', pull_ok: 'ได้ข้อมูลแล้ว', pull_shops: 'ร้าน', pull_err: 'ดึงไม่สำเร็จ ลองใหม่อีกครั้ง', pull_retry: 'ลองใหม่', pull_now: 'กดเพื่อดึงข้อมูลตอนนี้', pull_busy: 'กำลังดึง…', pull_wait: 'ยังไม่ได้ดึง', ago_now: 'เมื่อกี้', ago_m: 'นาทีที่แล้ว', ago_h: 'ชม.ที่แล้ว', ago_d: 'วันที่แล้ว', st_sell: 'มีคนขาย', st_buy: 'มีร้านรับซื้อ', mode_buy: 'ฉันจะซื้อ', tab_home: 'หน้าแรก', tab_market: 'ตลาด', hello: 'สวัสดี', home_sub: 'วันนี้จะซื้อหรือจะขาย? เลือกด้านล่างได้เลย', recent: 'เพิ่งเห็นล่าสุด', updated: 'อัปเดต', home_tip: 'ราคาทั้งหมดมาจากผู้เล่นที่ใช้ LavkaMarket เดินเปิดดูแผงร้านในเกม แชร์เฉพาะข้อมูลตลาด (ราคา จำนวน ชื่อร้าน เลขแผง เวลารีสตาร์ทเซิร์ฟ (เฉพาะเวลา ไม่ใช่ข้อความแชท) และสถิติซื้อขายของแผงตัวเอง) ไม่แชร์แชท พิกัด หรือรายชื่อผู้เล่น ยิ่งคนเปิดร้านเยอะ ราคายิ่งสด', hist_title: 'ประวัติราคา 30 วัน', hist_none: 'ยังไม่มีประวัติราคาของไอเทมนี้', hist_low: 'ต่ำสุด', hist_high: 'สูงสุด', hist_last: 'ล่าสุด', hist_lo_s: 'ราคาขายถูกสุด', hist_hi_b: 'ราคารับซื้อสูงสุด', fee_net: 'หลังหักค่าธรรมเนียม', hist_hi_b_fee: 'ราคารับซื้อสูงสุด (หลังหักค่าธรรมเนียม)', k_best_s: 'ขายถูกสุดตอนนี้', k_best_b: 'รับซื้อสูงสุดตอนนี้', k_srv: 'มีในเซิร์ฟ', info_title: 'ข้อมูลไอเทม', info_none: 'ยังไม่มีข้อมูลของไอเทมนี้ — เปิดหน้าต่าง "ข้อมูลไอเทม" ในเกมหนึ่งครั้ง แล้วจะแสดงที่นี่', info_bonus: 'ใส่แล้วได้', info_up: 'เมื่ออัปเกรด', info_desc: 'รายละเอียด', col_lvl: 'ตีบวก/ระดับ', n_lvls: 'ระดับ', brand_sub: 'ตลาดแผงร้าน', sec_main: 'หน้าหลัก', sec_mkt: 'ข้อมูลตลาด', sec_buy: 'ซื้อ', sec_market: 'มาร์เก็ต', cat_all: 'ทั้งหมด', m_disc: 'เชื่อมต่อผ่าน Discord', m_sec_app: 'แอป', m_sec_set: 'ตั้งค่า', m_ver: 'เวอร์ชัน', m_latest: 'เป็นเวอร์ชันล่าสุดแล้ว', m_new: 'มีเวอร์ชันใหม่', m_get: 'อัปเดต', m_sync: 'ดึงข้อมูลตลาดตอนนี้', m_sync_h: 'ปกติดึงเองทุก 10 นาที', u_check: 'กำลังตรวจเวอร์ชัน…', u_dl: 'กำลังดาวน์โหลด', u_done: 'อัปเดตแล้ว กำลังโหลดใหม่…', u_err: 'อัปเดตไม่สำเร็จ กดเพื่อลองใหม่', m_share: 'แชร์ข้อมูลตลาด', m_share_h: 'ส่งราคา/จำนวน/ชื่อร้าน/เลขแผงที่คุณเปิดดู และสถิติซื้อขายของแผงคุณ (ไม่มีชื่อผู้เล่น) เข้ากองกลาง', m_discord: 'Discord ของ LavkaMarket', m_logout: 'ออกจากระบบ', m_logout_q: 'ออกจากระบบใช่ไหม?', m_logout_h: 'ต้องเข้าสู่ระบบด้วย Discord ใหม่อีกครั้ง', m_cancel: 'ยกเลิก', sec_sell: 'ขาย', nav_buy: 'ร้านที่ขาย', nav_sell: 'ร้านรับซื้อ', srv_next: 'อัปเดตถัดไป', srv_upd: 'อัปเดตข้อมูลล่าสุด', srv_last: 'ล่าสุด', srv_shops: 'ร้านในพูล', min_u: 'นาที', uw_title: 'อัปเดต LavkaMarket', uw_new: 'มีอะไรใหม่', uw_files: 'ไฟล์ที่จะอัปเดต', uw_go: 'อัปเดตเลย', uw_later: 'ไว้ทีหลัง', uw_close: 'ปิด', uw_retry: 'ลองใหม่', uw_wait: 'รอคิว', uw_dl: 'กำลังดาวน์โหลด…', uw_ok: 'ตรวจแล้ว', uw_inst: 'กำลังติดตั้ง…', uw_done_f: 'เสร็จ', uw_done: 'อัปเดตเสร็จแล้ว กำลังโหลดสคริปต์ใหม่…', uw_err: 'อัปเดตไม่สำเร็จ', uw_latest: 'คุณใช้เวอร์ชันล่าสุดแล้ว', uw_nonotes: 'ปรับปรุงและแก้ไขเล็กน้อย', m_history: 'ประวัติเวอร์ชัน', clog_title: 'ประวัติเวอร์ชัน', clog_sub: 'การเปลี่ยนแปลงทุกเวอร์ชัน', clog_load: 'กำลังโหลด…', srv_n: 'ร้าน', srv_pick: 'ดูตลาดเซิร์ฟเวอร์', srv_mine: 'เซิร์ฟคุณ', srv_back: 'กลับตลาดเซิร์ฟของฉัน', srv_load: 'กำลังโหลด…', srv_none: 'ยังไม่มีเซิร์ฟอื่นที่มีข้อมูล', srv_viewing: 'กำลังดูตลาดเซิร์ฟอื่น', srv_wait: 'รอข้อมูลเซิร์ฟเวอร์…', sort_by: 'เรียง:', sort_shops: 'ร้านเยอะสุด', sort_new: 'อัปเดตล่าสุด', sort_name: 'ชื่อ A–Z', by_lvl: 'แยกตามระดับ', rng_h: '3 วัน (รายชั่วโมง)', rng_d: '90 วัน (รายวัน)', hist: 'ประวัติราคา', more: 'เพิ่มเติม ▾', less: 'ย่อ ▴', hist_none_h: 'ยังไม่มีข้อมูลรายชั่วโมง (เริ่มเก็บแล้ว)', lv_hint: 'กดชิปด้านบนเพื่อเน้นเส้น', lv_avg: 'กลาง', lv_avg30: 'กลาง 30 วัน', piece_s: 'ชิ้นที่ร้านนี้ขาย ·', piece_b: 'ร้านนี้รับซื้อ ·', mode_buy_h: 'ดูร้านที่ขาย', mode_sell: 'ฉันจะขาย', mode_sell_h: 'ดูร้านที่รับซื้อ', of: 'จาก', shown: 'แสดง',
          err_server: 'ยังไม่ได้ตั้งเซิร์ฟเวอร์ (พิมพ์ /lm url <ที่อยู่> ในเกม)', err_bad: 'รหัสไม่ถูกต้องหรือถูกแบน', err_full: 'คีย์นี้ถูกใช้กับตัวละครครบจำนวนแล้ว (กันแชร์คีย์)', checking: 'กำลังตรวจรหัส...',
          need_login: 'ต้องเข้าสู่ระบบก่อน', need_sub: 'เข้าสู่ระบบเพื่อเปิดตลาดกลาง LavkaMarket', code_title: 'ใส่รหัสเข้าใช้', back: 'ย้อนกลับ', opening: 'กำลังเปิด Discord...', have_key: 'มีคีย์อยู่แล้ว? ใส่คีย์', or: 'หรือ', waiting: 'กำลังรอยืนยันใน Discord…', err_oauth: 'ยืนยัน Discord ไม่สำเร็จ ลองใหม่', err_member: 'ยังไม่ได้เข้าเซิร์ฟเวอร์ Discord — เปิดลิงก์เชิญให้แล้ว', err_oauth_off: 'เซิร์ฟเวอร์ยังไม่เปิด OAuth ใช้คีย์แทน', err_join: 'เปิดลิงก์เชิญให้แล้ว — เข้าร่วมเซิร์ฟ แล้วรอสักครู่ จะเข้าเองอัตโนมัติ', login_steps: 'เบราว์เซอร์จะเปิดขึ้น กดอนุญาตครั้งเดียว ระบบจะเพิ่มคุณเข้าเซิร์ฟ Discord ของเราให้เอง แล้วกลับมาที่เกมได้เลย', use_code: 'รอนานไป? ใช้โค้ดจากบอทแทน', open_web: 'ไม่เปิดแอป Discord? เปิดในเบราว์เซอร์แทน', err_denied: 'ยกเลิกการเข้าสู่ระบบแล้ว กดปุ่มด้านบนเพื่อลองใหม่', notice_left: 'คุณออกจากเซิร์ฟเวอร์ Discord ของเราแล้ว จึงใช้งานไม่ได้ กดล็อกอินอีกครั้งเพื่อกลับเข้าเซิร์ฟและใช้ต่อ', notice_banned: 'บัญชีนี้ถูกระงับการใช้งาน', open_dc: 'เปิด Discord ของเรา (รับโค้ดที่นี่)', go_shop: 'ทำเครื่องหมายแผงนี้บนแผนที่', fav_empty: 'ยังไม่มีของติดดาว กดดาว ☆ บนการ์ดไอเทมเพื่อเพิ่ม', new_ver: 'มีเวอร์ชันใหม่', new_auto: 'กดอัปเดตเพื่อติดตั้งในเกม', new_man: 'ดาวน์โหลดไฟล์ใหม่จาก arz-wiki แล้วแทนที่ไฟล์เดิม', btn_upd: 'อัปเดต', btn_dl: 'ดาวน์โหลด' },
    ru: { title: 'LavkaMarket', sub: 'общий рынок игроков', login_h: 'Вход через Discord',
          login_t: 'Получите код у бота в нашем Discord и вставьте ниже',
          code_ph: 'Вставьте код, напр. LVKA-XXXX-XXXX', connect: 'Подключить', connecting: 'Подключение...',
          consent: 'Подключаясь = согласие делиться только рыночными данными (цена/кол-во/лавка). Личные данные не отправляются',
          search: 'Поиск предмета...', buy: 'дешевле всего', sell: 'скупка дороже', none: 'Нет данных. Откройте лавки на рынке',
          logout: 'Выход', count: 'предметов', empty_price: '-', buy_s: 'купить', sell_s: 'продать', profit: 'профит', nosell: 'нет в продаже',
          kpi_items: 'Предметов в продаже', kpi_buyers: 'Предметов со скупкой', bargain_t: 'Выгодно купить', bargain_h: 'Мин. цена ниже медианы на 15%+ (продают минимум 3 лавки)', cheaper: 'ниже медианы', goodsell_t: 'Выгодно продать', goodsell_h: 'Цена скупки у медианы или выше', recent_more: 'все', flt_all: 'все', flt_sell: 'продают', flt_buy: 'скупают', open_mkt: 'Открыть рынок', open_mkt_h: 'продают и скупают в одном месте', av_now: 'есть на рынке', av_gone: 'сейчас нет на рынке', last_seen: 'видели', last_sell: 'мин. цена продажи (в последний раз)', last_buy: 'макс. скупка (в последний раз)', gone_note: 'Сейчас никто не продаёт и не скупает — цены выше последние из виденных', rng_1d: '1 д.', rng_7d: '7 д.', rng_30d: '30 д.', nav_cars: 'авторынок', nav_shops: 'лавки', sh_search: 'поиск лавки…', sh_sells: 'продают', sh_buys: 'скупают', sh_seen: 'видели', sh_none: 'лавки не найдены', col_item: 'предмет', sh_open: 'открыть', srv_old: 'данные устарели', n_sell: 'продают', n_buy2: 'скупают', view_all: 'все лавки', loading: 'загрузка…', no_sellers: 'продавцов не видно', no_buyers: 'скупщиков не видно', col_shop: 'лавка', col_price: 'цена', col_qty: 'кол-во', col_seen: 'видели', n_buy: 'скупка', med: 'медиана', only_buy: 'никто не продаёт · скупают по этой цене', shops: 'лавок',
          pull_t: 'Загрузить рынок из общей базы', pull_h: 'Цены от игроков LavkaMarket на этом сервере. Передаются только рыночные данные (цена, кол-во, лавка, номер лавки время рестарта сервера и статистика сделок своей лавки); чат (объявление о рестарте читается локально, уходит только время), координаты и список игроков не передаются', pull_btn: 'Загрузить данные', pull_run: 'Загружаем данные из общей базы…', pull_ok: 'Готово', pull_shops: 'лавок', pull_err: 'Не удалось загрузить. Попробуйте снова', pull_retry: 'Повторить', pull_now: 'Нажмите, чтобы обновить сейчас', pull_busy: 'загрузка…', pull_wait: 'не загружено', ago_now: 'только что', ago_m: 'мин назад', ago_h: 'ч назад', ago_d: 'дн назад', st_sell: 'в продаже', st_buy: 'есть скупка', mode_buy: 'Хочу купить', tab_home: 'Главная', tab_market: 'Рынок', hello: 'Привет', home_sub: 'Покупаете или продаёте? Выберите ниже', recent: 'Недавно замечено', updated: 'обновлено', home_tip: 'Все цены собирают игроки LavkaMarket, открывая лавки в игре. Передаются только рыночные данные (цена, кол-во, лавка, номер лавки время рестарта сервера и статистика сделок своей лавки); чат (объявление о рестарте читается локально, уходит только время), координаты и список игроков не передаются. Чем больше лавок открыто, тем свежее цены', hist_title: 'История цены за 30 дней', hist_none: 'Истории цены пока нет', hist_low: 'мин', hist_high: 'макс', hist_last: 'последняя', hist_lo_s: 'мин. цена продажи', hist_hi_b: 'макс. цена скупки', fee_net: 'после комиссии', hist_hi_b_fee: 'макс. скупка (после комиссии)', k_best_s: 'Мин. цена сейчас', k_best_b: 'Макс. скупка сейчас', k_srv: 'На сервере', info_title: 'О предмете', info_none: 'Нет данных о предмете — откройте «Информация о предмете» в игре один раз, и она появится здесь', info_bonus: 'Даёт при надевании', info_up: 'При улучшении', info_desc: 'Описание', col_lvl: 'Улучш./ур.', n_lvls: 'уровн.', brand_sub: 'рынок лавок', sec_main: 'Главное', sec_mkt: 'Рынок', sec_buy: 'Покупка', sec_market: 'Маркет', cat_all: 'Все товары', m_disc: 'Вход через Discord', m_sec_app: 'Приложение', m_sec_set: 'Настройки', m_ver: 'Версия', m_latest: 'Последняя версия', m_new: 'Доступна версия', m_get: 'Обновить', m_sync: 'Обновить рынок сейчас', m_sync_h: 'Автоматически каждые 10 минут', u_check: 'Проверка версии…', u_dl: 'Загрузка', u_done: 'Обновлено, перезагрузка…', u_err: 'Ошибка обновления, нажмите ещё раз', m_share: 'Делиться данными рынка', m_share_h: 'Цены/кол-во/названия и номера лавок, которые вы открываете, и статистика продаж вашей лавки (без ников) уходят в общий пул', m_discord: 'Discord LavkaMarket', m_logout: 'Выйти', m_logout_q: 'Выйти из аккаунта?', m_logout_h: 'Нужно будет снова войти через Discord', m_cancel: 'Отмена', sec_sell: 'Продажа', nav_buy: 'Продают', nav_sell: 'Скупают', srv_next: 'Обновление через', srv_upd: 'Данные обновлены', srv_last: 'последнее', srv_shops: 'Лавок в базе', min_u: 'мин', uw_title: 'Обновление LavkaMarket', uw_new: 'Что нового', uw_files: 'Файлы обновления', uw_go: 'Обновить', uw_later: 'Позже', uw_close: 'Закрыть', uw_retry: 'Повторить', uw_wait: 'в очереди', uw_dl: 'загрузка…', uw_ok: 'проверено', uw_inst: 'установка…', uw_done_f: 'готово', uw_done: 'Обновлено, перезагрузка скрипта…', uw_err: 'Не удалось обновить', uw_latest: 'У вас последняя версия', uw_nonotes: 'Улучшения и исправления', m_history: 'История версий', clog_title: 'История версий', clog_sub: 'Изменения по всем версиям', clog_load: 'Загрузка…', srv_n: 'лавок', srv_pick: 'Рынок сервера', srv_mine: 'Ваш сервер', srv_back: 'Вернуться к своему серверу', srv_load: 'Загрузка…', srv_none: 'Других серверов с данными пока нет', srv_viewing: 'Вы смотрите рынок другого сервера', srv_wait: 'Ожидание данных…', sort_by: 'Сортировка:', sort_shops: 'Больше лавок', sort_new: 'Недавние', sort_name: 'Имя A–Я', by_lvl: 'По уровням', rng_h: '3 дня (по часам)', rng_d: '90 дней (по дням)', hist: 'История цены', more: 'ещё ▾', less: 'свернуть ▴', hist_none_h: 'Почасовых данных пока нет (сбор начат)', lv_hint: 'нажмите уровень сверху, чтобы выделить линию', lv_avg: 'медиана', lv_avg30: 'медиана 30 дн.', piece_s: 'Предмет в лавке ·', piece_b: 'Скупка в лавке ·', mode_buy_h: 'лавки, которые продают', mode_sell: 'Хочу продать', mode_sell_h: 'лавки, которые скупают', of: 'из', shown: 'показано',
          err_server: 'Сервер не задан (в игре: /lm url <адрес>)', err_bad: 'Неверный или заблокированный код', err_full: 'Ключ уже используется на максимуме персонажей', checking: 'Проверка кода...',
          need_login: 'Требуется вход', need_sub: 'Войдите, чтобы открыть рынок LavkaMarket', code_title: 'Введите код доступа', back: 'назад', opening: 'Открываю Discord...', have_key: 'Уже есть код? Ввести', or: 'или', waiting: 'Ожидание подтверждения в Discord…', err_oauth: 'Вход через Discord не удался', err_member: 'Вы не в нашем Discord — открываю приглашение', err_oauth_off: 'OAuth выключен — введите код', err_join: 'Приглашение открыто — вступите на сервер, вход произойдёт сам', login_steps: 'Откроется браузер: нажмите «Разрешить» один раз — вас сами добавят на наш Discord-сервер, затем возвращайтесь в игру', use_code: 'Долго ждёте? Войдите по коду от бота', open_web: 'Приложение Discord не открылось? Открыть в браузере', err_denied: 'Вход отменён. Нажмите кнопку выше, чтобы повторить', notice_left: 'Вы вышли с нашего Discord-сервера, поэтому доступ закрыт. Войдите снова — вас добавят обратно', notice_banned: 'Этот аккаунт заблокирован', open_dc: 'Открыть наш Discord (получить код)', go_shop: 'Отметить эту лавку на карте', fav_empty: 'Пока нет избранного: нажмите ☆ на карточке предмета', new_ver: 'Доступна новая версия', new_auto: 'Нажмите «Обновить», чтобы установить в игре', new_man: 'Скачайте новый файл на arz-wiki и замените старый', btn_upd: 'Обновить', btn_dl: 'Скачать' },
    en: { title: 'LavkaMarket', sub: 'players’ shared market', login_h: 'Sign in with Discord',
          login_t: 'Get a code from the bot in our Discord and paste it below',
          code_ph: 'Paste your code, e.g. LVKA-XXXX-XXXX', connect: 'Connect', connecting: 'Connecting...',
          consent: 'Connecting = you agree to share market data only (price/count/shop). No personal data is sent',
          search: 'Search item...', buy: 'cheapest', sell: 'highest buy', none: 'No data yet. Open stalls in the market',
          logout: 'Sign out', count: 'items', empty_price: '-', buy_s: 'buy', sell_s: 'sell', profit: 'profit', nosell: 'no sellers',
          kpi_items: 'Items on sale', kpi_buyers: 'Items with buyers', bargain_t: 'Good to buy now', bargain_h: 'Lowest price is 15%+ under the median (at least 3 shops selling)', cheaper: 'under median', goodsell_t: 'Good to sell', goodsell_h: 'Buy price near or above the median', recent_more: 'all', flt_all: 'all', flt_sell: 'on sale', flt_buy: 'has buyers', open_mkt: 'Open market', open_mkt_h: 'sellers and buyers in one place', av_now: 'on the market', av_gone: 'not on the market now', last_seen: 'last seen', last_sell: 'lowest sell (last seen)', last_buy: 'highest buy (last seen)', gone_note: 'No shop sells or buys it right now — prices above are the last ones seen', rng_1d: '1 day', rng_7d: '7 days', rng_30d: '30 days', nav_cars: 'car market', nav_shops: 'shops', sh_search: 'search shop…', sh_sells: 'selling', sh_buys: 'buying', sh_seen: 'seen', sh_none: 'no shops found', col_item: 'item', sh_open: 'open shop', srv_old: 'stale data', n_sell: 'selling', n_buy2: 'buying', view_all: 'all shops', loading: 'loading…', no_sellers: 'no sellers seen', no_buyers: 'no buyers seen', col_shop: 'shop', col_price: 'price', col_qty: 'qty', col_seen: 'seen', n_buy: 'buyer', med: 'median', only_buy: 'no sellers · buyers pay this', shops: 'shops',
          pull_t: 'Load market data from the pool', pull_h: 'Prices from LavkaMarket players on this server. Only market data is shared (price, amount, shop name, stall number server restart time and your own stall trade statistics); chat (the restart announcement is read locally, only the time is sent), coordinates and the player list are not shared', pull_btn: 'Load data', pull_run: 'Loading data from the pool…', pull_ok: 'Done', pull_shops: 'shops', pull_err: "Couldn't load. Try again", pull_retry: 'Try again', pull_now: 'Click to refresh now', pull_busy: 'loading…', pull_wait: 'not loaded', ago_now: 'just now', ago_m: 'min ago', ago_h: 'h ago', ago_d: 'd ago', st_sell: 'on sale', st_buy: 'has buyers', mode_buy: 'I want to buy', tab_home: 'Home', tab_market: 'Market', hello: 'Hello', home_sub: 'Buying or selling today? Pick below', recent: 'Recently seen', updated: 'updated', home_tip: 'All prices come from LavkaMarket players opening stalls in game. Only market data is shared (price, qty, shop name, stall number server restart time and your own stall trade statistics); chat (the restart announcement is read locally, only the time is sent), coordinates and the player list are not shared. The more stalls opened, the fresher the prices', hist_title: '30-day price history', hist_none: 'No price history for this item yet', hist_low: 'low', hist_high: 'high', hist_last: 'latest', hist_lo_s: 'lowest sell price', hist_hi_b: 'highest buy price', fee_net: 'after fee', hist_hi_b_fee: 'highest buy (after fee)', k_best_s: 'Lowest price now', k_best_b: 'Highest buy now', k_srv: 'On server', info_title: 'Item info', info_none: 'No info for this item yet — open the in-game "Item info" window once and it will show here', info_bonus: 'Gives when worn', info_up: 'When upgraded', info_desc: 'Description', col_lvl: 'Upgrade/tier', n_lvls: 'levels', brand_sub: 'shop market', sec_main: 'Main', sec_mkt: 'Market', sec_buy: 'Buy', sec_market: 'Market', cat_all: 'All items', m_disc: 'Signed in with Discord', m_sec_app: 'App', m_sec_set: 'Settings', m_ver: 'Version', m_latest: 'You are up to date', m_new: 'New version', m_get: 'Update', m_sync: 'Refresh market now', m_sync_h: 'Refreshes every 10 minutes by itself', u_check: 'Checking version…', u_dl: 'Downloading', u_done: 'Updated, reloading…', u_err: 'Update failed, tap to retry', m_share: 'Share market data', m_share_h: 'Prices/counts/shop names and stall numbers you open, plus your own stall\'s trade stats (no player names), go to the shared pool', m_discord: 'LavkaMarket Discord', m_logout: 'Log out', m_logout_q: 'Log out?', m_logout_h: 'You will need to sign in with Discord again', m_cancel: 'Cancel', sec_sell: 'Sell', nav_buy: 'Sellers', nav_sell: 'Buyers', srv_next: 'Next update', srv_upd: 'Data updated', srv_last: 'last', srv_shops: 'Shops in pool', min_u: 'min', uw_title: 'Update LavkaMarket', uw_new: "What's new", uw_files: 'Files to update', uw_go: 'Update now', uw_later: 'Later', uw_close: 'Close', uw_retry: 'Retry', uw_wait: 'waiting', uw_dl: 'downloading…', uw_ok: 'verified', uw_inst: 'installing…', uw_done_f: 'done', uw_done: 'Updated, reloading the script…', uw_err: 'Update failed', uw_latest: 'You have the latest version', uw_nonotes: 'Improvements and fixes', m_history: 'Version history', clog_title: 'Version history', clog_sub: 'Changes across all versions', clog_load: 'Loading…', srv_n: 'shops', srv_pick: 'Server market', srv_mine: 'Your server', srv_back: 'Back to my server', srv_load: 'Loading…', srv_none: 'No other servers with data yet', srv_viewing: 'Viewing another server', srv_wait: 'Waiting for server…', sort_by: 'Sort:', sort_shops: 'Most shops', sort_new: 'Recently updated', sort_name: 'Name A–Z', by_lvl: 'By level', rng_h: '3 days (hourly)', rng_d: '90 days (daily)', hist: 'Price history', more: 'more ▾', less: 'less ▴', hist_none_h: 'No hourly data yet (now collecting)', lv_hint: 'click a level above to highlight its line', lv_avg: 'median', lv_avg30: '30-day median', piece_s: 'Piece sold by ·', piece_b: 'Bought by ·', mode_buy_h: 'shops selling', mode_sell: 'I want to sell', mode_sell_h: 'shops buying', of: 'of', shown: 'shown',
          err_server: 'Server not set (in game: /lm url <address>)', err_bad: 'Invalid or banned code', err_full: 'This key is used on the max number of characters', checking: 'Checking code...',
          need_login: 'Login required', need_sub: 'Sign in to open the LavkaMarket', code_title: 'Enter your access code', back: 'back', opening: 'Opening Discord...', have_key: 'Already have a key? Enter it', or: 'or', waiting: 'Waiting for Discord confirmation…', err_oauth: 'Discord sign-in failed, try again', err_member: 'You are not in our Discord — opening invite', err_oauth_off: 'OAuth is off — use a key instead', err_join: 'Invite opened — join the server, you will be logged in automatically', login_steps: 'A browser will open: click Authorize once — you will be added to our Discord server automatically, then return to the game', use_code: 'Taking long? Use a code from the bot instead', open_web: 'Discord app did not open? Open in browser instead', err_denied: 'Sign-in cancelled. Press the button above to try again', notice_left: 'You left our Discord server, so access is off. Sign in again to be added back', notice_banned: 'This account is blocked', open_dc: 'Open our Discord (get your code)', go_shop: 'Mark this stall on the map', fav_empty: 'No starred items yet: tap ☆ on an item card', new_ver: 'New version available', new_auto: 'Press Update to install it in game', new_man: 'Download the new file from arz-wiki and replace the old one', btn_upd: 'Update', btn_dl: 'Download' }
  };
  T.th.prop = 'ประมูลบ้านและธุรกิจ'; T.ru.prop = 'Аукционы'; T.en.prop = 'Property auctions';
  T.th.set_t = 'ตั้งค่า'; T.ru.set_t = 'Настройки'; T.en.set_t = 'Settings';
  T.th.set_h = 'แผนที่ / หมุด'; T.ru.set_h = 'Карта / метка'; T.en.set_h = 'Map / marker';
  T.th.set_q = 'ค้นหาการตั้งค่า'; T.ru.set_q = 'Поиск настроек'; T.en.set_q = 'Search settings';   //@@MOB@@
  T.th.set_tab_map = 'แผนที่ / หมุด'; T.ru.set_tab_map = 'Карта / метка'; T.en.set_tab_map = 'Map / marker';   //@@MOB@@
  T.th.mk_sec = 'หมุด "ไปที่ร้าน"'; T.ru.mk_sec = 'Метка «К лавке»'; T.en.mk_sec = '"Go to shop" marker';   //@@MOB@@
  T.th.mk_orig = 'ต้นฉบับ (เกม)'; T.ru.mk_orig = 'Оригинал (игра)'; T.en.mk_orig = 'Original (game)';   //@@MOB@@
  T.th.mk_orig_h = 'ใช้คำสั่งของเกม /findilavka ให้เกมตั้งจุดเอง ตำแหน่งตรงตามที่เกมรู้'; T.ru.mk_orig_h = 'Команда игры /findilavka: игра сама ставит точку по своим данным'; T.en.mk_orig_h = 'Uses the game command /findilavka: the game sets the point from its own data';   //@@MOB@@
  T.th.out_again = 'แตะอีกครั้งเพื่อปิด'; T.ru.out_again = 'Нажмите ещё раз, чтобы закрыть'; T.en.out_again = 'Tap again to close';
  T.th.wel_t = 'ยินดีต้อนรับสู่ LavkaMarket'; T.ru.wel_t = 'Добро пожаловать в LavkaMarket'; T.en.wel_t = 'Welcome to LavkaMarket';
  T.th.wel_b = 'LavkaMarket คือตลาดกลางที่รวมราคาจากร้านในเกม ข้อมูลทั้งหมดมาจากผู้เล่นที่ใช้สคริปต์นี้\n## ข้อมูลขึ้นยังไง\n• เมื่อคุณเดินไปเปิดดูแผงร้านในเกม ราคาและของในแผงนั้นจะถูกส่งเข้าตลาดกลางให้ทุกคนเห็น\n• ถ้าคุณตั้งร้านเอง ร้านของคุณจะขึ้นตลาดเองภายในไม่กี่วินาที และอัปเดตทุกครั้งที่ตั้ง ถอด หรือขายของ\n• ตลาดแสดงเฉพาะร้านที่มีคนอัปเดตภายใน 2 ชั่วโมง ร้านที่ข้อมูลเก่ากว่า 30 นาทีจะแสดงสีจางลง\n• หลังเซิร์ฟรีสตาร์ท ร้านทั้งหมดจะหายแล้วค่อย ๆ กลับมาเมื่อมีคนเปิดแผงใหม่ ราคาเดิมยังดูได้ในกราฟและแท็บ "ยังไม่มีในตลาดตอนนี้"\n• ถ้าตลาดดูโล่ง แปลว่ายังไม่มีใครเปิดแผงช่วงนี้ ลองเดินเปิดดูร้านสักสองสามร้าน ข้อมูลจะเริ่มขึ้นทันที\n## ใช้งาน\n• ค้นหาไอเทม ดูราคาขายถูกสุด ราคารับซื้อสูงสุด กราฟราคา และกดปุ่มหมุดที่แถวร้านเพื่อให้เกมนำทางไปแผงนั้น\n## ความเป็นส่วนตัว\n• ส่งเฉพาะข้อมูลตลาด (ราคา จำนวน ชื่อร้าน เลขแผง) ไม่ส่งแชท พิกัดผู้เล่น หรือข้อมูลส่วนตัว ปิดการแชร์ได้ที่เมนูโปรไฟล์ > แชร์ข้อมูลตลาด\n\nประกาศปัญหาและอัปเดตใหม่จะแจ้งที่กระดิ่งนี้ ขอให้ค้าขายสนุกครับ';
  T.ru.wel_b = 'LavkaMarket — общий рынок, где собраны цены из лавок в игре. Все данные приходят от игроков, которые пользуются этим скриптом.\n## Как появляются данные\n• Когда вы подходите и открываете лавку в игре, цены и товары из неё отправляются в общий рынок, и их видят все.\n• Если вы ставите свою лавку, она появляется на рынке сама через несколько секунд и обновляется при каждой выставке, снятии или продаже.\n• Рынок показывает только лавки, обновлённые за последние 2 часа. Данные старше 30 минут отображаются блеклым цветом.\n• После рестарта сервера все лавки исчезают и постепенно возвращаются, когда кто-то открывает лавки заново. Прежние цены остаются на графике и во вкладке «сейчас нет на рынке».\n• Если рынок кажется пустым — сейчас никто не открывал лавки. Откройте несколько лавок, и данные сразу появятся.\n## Как пользоваться\n• Ищите предмет, смотрите самую низкую цену продажи, самую высокую цену скупки, график цены и нажмите кнопку-метку у лавки, чтобы игра показала путь к ней.\n## Приватность\n• Передаются только рыночные данные (цена, количество, название лавки, номер места). Чат, координаты игрока и личные данные не передаются. Отключить: меню профиля > Делиться данными рынка.\n\nО проблемах и обновлениях сообщим в этом колокольчике. Удачной торговли!';
  T.en.wel_b = 'LavkaMarket is a shared market that gathers prices from in-game shops. All data comes from players who use this script.\n## How data appears\n• When you walk up and browse a shop in game, its prices and items are sent to the shared market for everyone to see.\n• If you set up your own shop, it appears on the market by itself within a few seconds and updates whenever you list, take down or sell something.\n• The market shows only shops updated within the last 2 hours. Shops with data older than 30 minutes are shown faded.\n• After a server restart all shops disappear and slowly come back as people open stalls again. Earlier prices stay available in the chart and in the "not on the market now" tab.\n• If the market looks empty, nobody has opened stalls lately. Browse a few shops and data will start to appear right away.\n## How to use it\n• Search for an item, see the lowest sell price, the highest buy price and the price chart, and press the pin button on a shop row to have the game guide you to that stall.\n## Privacy\n• Only market data is sent (price, amount, shop name, stall number). No chat, player coordinates or personal data. Turn sharing off in the profile menu > Share market data.\n\nProblems and updates are announced in this bell. Happy trading!';
  T.th.ib_unread = 'ยังไม่อ่าน'; T.ru.ib_unread = 'не прочитано'; T.en.ib_unread = 'unread';
  T.th.dev_upd_t = 'อัปเดตรุ่น dev แล้ว'; T.ru.dev_upd_t = 'Dev-сборка обновлена'; T.en.dev_upd_t = 'Dev build updated';
  T.th.dev_upd_b = 'สคริปต์ถูกอัปเดตเป็นรุ่น dev ล่าสุดจากเซิร์ฟเวอร์เรียบร้อยแล้ว'; T.ru.dev_upd_b = 'Скрипт обновлён до последней dev-сборки с сервера.'; T.en.dev_upd_b = 'The script was updated to the latest dev build from the server.';
  T.th.ib_tab_a = 'ประกาศ'; T.ru.ib_tab_a = 'Объявления'; T.en.ib_tab_a = 'Announcements';
  T.th.ib_tab_u = 'อัปเดต'; T.ru.ib_tab_u = 'Обновления'; T.en.ib_tab_u = 'Updates';
  T.th.ib_all = 'ดูทั้งหมด'; T.ru.ib_all = 'Показать все'; T.en.ib_all = 'View all';
  T.th.ib_pick = 'เลือกประกาศทางซ้ายเพื่ออ่าน'; T.ru.ib_pick = 'Выберите уведомление слева'; T.en.ib_pick = 'Select a notification on the left';
  T.th.bell_t = 'การแจ้งเตือน'; T.ru.bell_t = 'Уведомления'; T.en.bell_t = 'Notifications';
  T.th.bell_read = 'อ่านทั้งหมด'; T.ru.bell_read = 'Прочитать все'; T.en.bell_read = 'Mark all read';
  T.th.bell_none = 'ยังไม่มีการแจ้งเตือน'; T.ru.bell_none = 'Пока нет уведомлений'; T.en.bell_none = 'No notifications yet';
  T.th.bell_upd = 'มีเวอร์ชันใหม่ '; T.ru.bell_upd = 'Доступна новая версия '; T.en.bell_upd = 'New version available ';
  T.th.bell_upd_h = 'กดเพื่ออัปเดต'; T.ru.bell_upd_h = 'Нажмите, чтобы обновить'; T.en.bell_upd_h = 'Click to update';
  T.th.bell_k_issue = 'พบปัญหา'; T.ru.bell_k_issue = 'Обнаружена проблема'; T.en.bell_k_issue = 'Issue found';
  T.th.bell_k_fixing = 'กำลังแก้ไข'; T.ru.bell_k_fixing = 'Исправляем'; T.en.bell_k_fixing = 'Working on a fix';
  T.th.bell_k_fixed = 'แก้ไขแล้ว'; T.ru.bell_k_fixed = 'Исправлено'; T.en.bell_k_fixed = 'Fixed';
  T.th.bell_k_update = 'อัปเดตใหม่'; T.ru.bell_k_update = 'Обновление'; T.en.bell_k_update = 'Update';
  T.th.bell_k_info = 'ประกาศ'; T.ru.bell_k_info = 'Объявление'; T.en.bell_k_info = 'Announcement';
  T.th.ago_now = 'ตอนนี้'; T.ru.ago_now = 'сейчас'; T.en.ago_now = 'now';
  T.th.ago_m = 'น.'; T.ru.ago_m = 'мин'; T.en.ago_m = 'm';
  T.th.ago_h = 'ชม.'; T.ru.ago_h = 'ч'; T.en.ago_h = 'h';
  T.th.ago_d = 'วัน'; T.ru.ago_d = 'д'; T.en.ago_d = 'd';
  T.th.pull_h = 'แชร์ข้อมูลตลาดและประมูลที่เปิดดูในเกม ไม่แชร์ชื่อเจ้าของประมูลหรือพิกัด';
  T.ru.pull_h = 'Общий рынок и данные открытых аукционов без имён владельцев и координат';
  T.en.pull_h = 'Share viewed market and auction data, without auction owner names or coordinates';
  function tr(k) { return (T[S.lang] && T[S.lang][k]) || T.en[k] || k; }
  function send(m) { try { window.cef.SendMessage(m, 0); } catch (e) {} }
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function money(n) { n = Math.floor(+n || 0); return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ','); }
  function shortK(n) { n = +n || 0; if (n >= 1e9) return (n / 1e9).toFixed(n >= 1e10 ? 0 : 1) + 'b'; if (n >= 1e6) return (n / 1e6).toFixed(n >= 1e7 ? 0 : 1) + 'm'; if (n >= 1e3) return Math.round(n / 1e3) + 'k'; return String(n); }

  var DPATH = 'M20.3 4.4A19.8 19.8 0 0 0 15.4 3l-.3.5a14 14 0 0 1 4.3 2.1A14 14 0 0 0 4.6 5.6 14 14 0 0 1 9 3.5L8.7 3a19.8 19.8 0 0 0-5 1.4A20.4 20.4 0 0 0 .1 18a19.9 19.9 0 0 0 6 3l.8-1.1a13 13 0 0 1-2-1l.5-.4a14.2 14.2 0 0 0 12.2 0l.5.4a13 13 0 0 1-2 1l.8 1.1a19.9 19.9 0 0 0 6-3 20.4 20.4 0 0 0-3.4-13.6zM8.3 14.6c-1 0-1.8-.9-1.8-2s.8-2 1.8-2 1.8.9 1.8 2-.8 2-1.8 2zm7.4 0c-1 0-1.8-.9-1.8-2s.8-2 1.8-2 1.8.9 1.8 2-.8 2-1.8 2z';
  function discordSvg(color) { return '<svg viewBox="0 0 24 24" width="22" height="22" fill="' + color + '"><path d="' + DPATH + '"/></svg>'; }
  var DISCORD_SVG = discordSvg('#fff');
  var LOCK_SVG = '<svg class="lvmLock" viewBox="0 0 24 24" width="38" height="38" fill="none" stroke="#7b8498" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="10.5" width="16" height="10.5" rx="2.2"/><path d="M8 10.5V7a4 4 0 0 1 8 0v3.5"/><circle cx="12" cy="15.5" r="1.3" fill="#7b8498" stroke="none"/></svg>';

  function css() {
    return '#lvmRoot,#lvmRoot *{box-sizing:border-box;margin:0;font-family:"Segoe UI",Tahoma,Arial,sans-serif}' +
      '#lvmRoot{position:fixed;inset:0;z-index:2147483000;display:flex;align-items:center;justify-content:center;' +
      'background:rgba(6,8,14,.86);color:#e7ecf3}' +   /* ไม่ใช้ backdrop-filter:blur - เกมเรนเดอร์สดข้างหลังทำให้กระพริบทุกเฟรม */
      '#lvmRoot.lvmIntro{animation:lvmFade .18s ease}' +
      '@keyframes lvmFade{from{opacity:0}to{opacity:1}}' +
      '@keyframes lvmIn{from{opacity:0;transform:translateY(10px) scale(.97)}to{opacity:1;transform:none}}' +
      '@keyframes lvmMenuIn{from{opacity:0;transform:translateY(-6px)}to{opacity:1;transform:none}}' +
      '@keyframes lvmSpin{to{transform:rotate(360deg)}}' +
      '@-webkit-keyframes lvmDotBlink{0%{opacity:1}50%{opacity:.2}100%{opacity:1}}@keyframes lvmDotBlink{0%{opacity:1}50%{opacity:.2}100%{opacity:1}}' +
      '#lvmRoot .lvmBurger{position:relative}#lvmRoot .lvmBurger.hasNew:after{content:"";position:absolute;top:-3px;right:-3px;width:10px;height:10px;border-radius:50%;background:#ff3b4a;box-shadow:0 0 0 2px #0e1420;-webkit-animation:lvmDotBlink 1.4s steps(1,end) infinite;animation:lvmDotBlink 1.4s steps(1,end) infinite}' +
      '.lvmSpin{width:17px;height:17px;border-radius:50%;border:2.5px solid rgba(88,101,242,.3);border-top-color:#5865F2;animation:lvmSpin .7s linear infinite;flex:none}' +
      '.lvmDWhite.busy{cursor:default;opacity:.92}' +
      '#lvmRoot.lvmIntro .lvmCard,#lvmRoot.lvmIntro .lvmPanel{animation:lvmIn .24s cubic-bezier(.2,.75,.3,1)}' +
      '#lvmRoot.lvmIntro .lvmLogin2{animation:lvmFade .22s ease}' +
      '.lvmCard{position:relative;width:420px;max-width:92vw;background:#111521;border:1px solid #232a3a;border-radius:18px;' +
      'box-shadow:0 24px 70px rgba(0,0,0,.6)}' +
      '.lvmLogin{padding:30px 28px;text-align:center}' +
      '#lvmRoot .lvmCard{width:440px;overflow:visible;background:#0e121b;border-color:#222a3a}' +
      '.lvmLHead{display:flex;align-items:center;gap:11px;padding:14px 16px;border-bottom:1px solid #1d2432;background:#0c1018;border-radius:18px 18px 0 0}' +
      '.lvmLHead>img{width:38px;height:38px;border-radius:10px;flex:none}' +
      '.lvmLBrand{flex:1;min-width:0;text-align:left}.lvmLBrand b{display:block;font-size:17px;font-weight:800;color:#eef1f6;letter-spacing:.2px}.lvmLBrand b span{color:#00b4d8}.lvmLBrand small{display:block;font-size:11.5px;color:#5d6578;margin-top:1px}' +
      '#lvmRoot .lvmLHead .lvmLoginLang{position:static}' +
      '.lvmLogin2{padding:30px 34px 22px;text-align:center;display:flex;flex-direction:column;align-items:center}' +
      '.lvmLock{width:64px;height:64px;padding:16px;border-radius:50%;background:rgba(88,101,242,.12);box-shadow:0 0 0 1px rgba(88,101,242,.25);margin:0 0 16px;box-sizing:border-box}' +
      '.lvmLock rect,.lvmLock path{stroke:#8f99ff}.lvmLock circle{fill:#8f99ff}' +
      '.lvmLTitle{font-size:19px;font-weight:800;color:#eef1f6}' +
      '.lvmLSub{font-size:13px;color:#8a93a6;margin-top:7px;line-height:1.55;max-width:320px}#lvmRoot .lvmLogin2 .lvmDWhite,#lvmRoot .lvmLogin2 .lvmIn{margin-top:22px}#lvmRoot .lvmLogin2 .lvmGo{margin-top:10px}' +
      '.lvmDWhite{margin-top:24px;background:#5865F2;color:#fff;border:0;width:100%;padding:13px;border-radius:12px;font-size:15px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:10px;cursor:pointer;box-shadow:0 6px 18px rgba(88,101,242,.3)}' +
      '.lvmDWhite:hover{background:#6873f5}.lvmDWhite.busy{background:#2a2f55;box-shadow:none;cursor:default}' +
      '.lvmDWhite .lvmSpin{border-color:rgba(255,255,255,.3);border-top-color:#fff}' +
      '.lvmOr{width:100%;display:flex;align-items:center;gap:10px;margin:6px 0 12px;color:#5d6578;font-size:11.5px}.lvmOr:before,.lvmOr:after{content:"";flex:1;height:1px;background:#1f2636}' +
      '.lvmBack{margin-top:14px;color:#8b93a4;font-size:13px;cursor:pointer}.lvmBack:hover{color:#cfd6e2}' +
      '.lvmHaveKey{width:100%;box-sizing:border-box;padding:11px;border-radius:12px;border:1px solid #2b3346;background:#121722;color:#cfd6e2;font-size:13.5px;font-weight:600;cursor:pointer}.lvmHaveKey:hover{border-color:#00b4d8;color:#fff}' +
      '.lvmLogo{font-size:24px;font-weight:800;letter-spacing:.5px}.lvmLogo span{color:#00b4d8}' +
      '.lvmSub{color:#8b93a4;font-size:13px;margin-top:4px}' +
      '.lvmDbtn{margin:20px 0 10px;background:#5865F2;border:0;color:#fff;width:100%;padding:12px;border-radius:11px;' +
      'font-size:15px;font-weight:700;display:flex;align-items:center;justify-content:center;gap:9px;cursor:default}' +
      '.lvmHint{color:#9aa3b4;font-size:12.5px;line-height:1.5;margin:6px 2px 14px}' +
      '.lvmIn{width:100%;padding:12px 13px;border-radius:11px;border:1px solid #2b3346;background:#0c1017;color:#fff;font-size:14px;outline:0}' +
      '.lvmIn:focus{border-color:#00b4d8}' +
      '.lvmGo{margin-top:12px;width:100%;padding:12px;border:0;border-radius:11px;background:#00b4d8;color:#04121a;font-weight:800;font-size:15px;cursor:pointer;transition:background .12s,transform .08s}' +
      '.lvmGo:hover{background:#28c6e8}.lvmGo:active{transform:scale(.98)}.lvmDWhite:active{transform:scale(.98)}' +
      '.lvmDWhite{transition:background .12s,transform .08s}.lvmX{transition:color .1s}.lvmProf{transition:background .12s}.lvmStar{transition:color .1s}' +
      '.lvmErr{color:#e24b4a;font-size:12.5px;margin-top:9px;min-height:15px;text-align:center}' +
      '.lvmConsent{display:flex;align-items:flex-start;gap:9px;text-align:left;color:#6f7a8c;font-size:11.5px;line-height:1.5;padding:12px 18px;border-top:1px solid #1d2432;background:#0c1018;border-radius:0 0 18px 18px}.lvmConsent svg{flex:none;margin-top:1px}' +
      '.lvmLangDd{position:relative;user-select:none}' +
      '.lvmLangCur{display:flex;align-items:center;gap:9px;padding:6px 11px;border-radius:10px;border:1px solid #2b3346;background:#0c1017;cursor:pointer;color:#e7ecf3}' +
      '.lvmLangCur:hover{border-color:#3a4458}.lvmLangCur b{font-size:13px;font-weight:700;letter-spacing:.5px}' +
      '.lvmCaret{font-size:9px;color:#8b93a4;margin-left:1px}' +
      '.lvmFlag{width:24px;height:18px;border-radius:3px;object-fit:cover;flex:none;box-shadow:0 0 0 1px rgba(255,255,255,.08)}' +
      '.lvmLangMenu{position:absolute;top:calc(100% + 7px);right:0;background:#141a27;border:1px solid #2b3346;border-radius:12px;padding:6px;min-width:168px;box-shadow:0 14px 34px rgba(0,0,0,.55);display:none;z-index:20}' +
      '.lvmLangMenu.open{display:block;animation:lvmMenuIn .15s ease}' +
      '.lvmLangOpt{transition:background .1s}' +
      '.lvmLangOpt{display:flex;align-items:center;gap:11px;padding:9px 12px;border-radius:9px;cursor:pointer;white-space:nowrap}' +
      '.lvmLangOpt b{font-size:13px;font-weight:700;letter-spacing:.5px;min-width:24px;color:#e7ecf3}' +
      '.lvmLName{font-size:13px;color:#8b93a4}' +
      '.lvmLangOpt:hover{background:#1b2230}.lvmLangOpt.on{background:#13324a}.lvmLangOpt.on b,.lvmLangOpt.on .lvmLName{color:#7fd3ff}' +
      '.lvmLoginLang{position:absolute;top:14px;right:14px;z-index:5}' +
      /* market */
      '.lvmPanel{position:relative;width:1240px;max-width:96vw;height:88vh;background:#0e121b;border:1px solid #222a3a;border-radius:16px;display:flex;flex-direction:column;overflow:hidden;box-shadow:0 24px 70px rgba(0,0,0,.6)}' +
      '.lvmTop{display:flex;align-items:center;gap:10px;padding:0 14px 0 0;height:62px;flex:none;border-bottom:1px solid #1d2432;background:#0c1018}' +
      '.lvmSearch{flex:1;min-width:0;max-width:520px;margin-left:16px;margin-right:auto}#lvmRoot .lvmTop .lvmIn{padding:9px 13px}' +
      '#lvmRoot .lvmTop .lvmBrand{width:214px;box-sizing:border-box;height:62px;padding:0 16px;border-right:1px solid #1d2432;flex:none}' +
      '#lvmRoot .lvmChips{display:flex;gap:8px;flex:none}#lvmRoot .lvmChip{display:flex;align-items:center;gap:6px;height:32px;padding:0 11px;border-radius:9px;background:#121620;border:1px solid rgba(255,255,255,.07);font-size:12px;color:#8a93a6;white-space:nowrap}#lvmRoot .lvmChip b{color:#eef1f6}#lvmRoot .lvmChip .dot{width:7px;height:7px;border-radius:50%;background:#2fd18b;box-shadow:0 0 6px #2fd18b}#lvmRoot .lvmChip .dot.off{background:#5d6578;box-shadow:none}#lvmRoot .lvmChip .dot.warn{background:#ff9f2e;box-shadow:0 0 6px #ff9f2e}#lvmRoot .lvmChip .dot.bad{background:#ff3b4a;box-shadow:0 0 6px #ff3b4a}#lvmRoot .lvmProf{position:relative}#lvmRoot .lvmErrDot{display:none;position:absolute;left:28px;top:0;width:10px;height:10px;border-radius:50%;background:#ff3b4a;box-shadow:0 0 0 2px #0e1420;pointer-events:none}#lvmRoot .lvmErrDot.on{display:block}#lvmRoot .lvmMI small.lvmErrTx{color:#ff6b76}#lvmRoot .lvmMI .lvmErrDot{display:inline-block;position:static;width:7px;height:7px;margin-right:5px;box-shadow:none;vertical-align:middle}' +
      '.lvmProf{display:flex;align-items:center;gap:8px;font-size:13px;color:#cfd6e2;cursor:pointer;padding:4px 6px 4px 5px;border-radius:11px;border:1px solid transparent}.lvmProf:hover{background:#1b2230}' +
      '#lvmRoot .lvmAcc{position:relative}#lvmRoot .lvmAcc.open .lvmProf{background:#1b2230;border-color:#2b3346}' +
      '#lvmRoot .lvmBurger{display:flex;align-items:center;justify-content:center;width:28px;height:28px;border-radius:8px;background:#141a26;color:#8a93a6;font-style:normal;margin-left:2px}#lvmRoot .lvmProf:hover .lvmBurger,#lvmRoot .lvmAcc.open .lvmBurger{color:#eef1f6;background:#232b3b}' +
      '#lvmRoot .lvmMenu{display:none;position:absolute;top:calc(100% + 8px);right:0;width:290px;background:#121722;border:1px solid #2b3346;border-radius:14px;padding:8px;box-shadow:0 18px 44px rgba(0,0,0,.6);z-index:30}' +
      '#lvmRoot .lvmAcc.open .lvmMenu{display:block;animation:lvmMenuIn .15s ease}' +
      '#lvmRoot .lvmMHead{display:flex;align-items:center;gap:11px;padding:8px 8px 12px;border-bottom:1px solid #1f2636;margin-bottom:4px}#lvmRoot .lvmMHead .lvmAv,#lvmRoot .lvmMHead img{width:40px;height:40px}' +
      '#lvmRoot .lvmMHead b{display:block;font-size:14.5px;color:#eef1f6}#lvmRoot .lvmMHead small{display:flex;align-items:center;gap:5px;font-size:11.5px;color:#8f99ff;margin-top:2px}#lvmRoot .lvmMHead small svg{width:14px;height:14px}' +
      '#lvmRoot .lvmMSec{font-size:10.5px;color:#5d6578;padding:9px 10px 4px;letter-spacing:.3px}' +
      '#lvmRoot .lvmMI{display:flex;align-items:center;gap:11px;padding:8px 10px;border-radius:10px;color:#cfd6e2;font-size:13.5px;cursor:pointer}#lvmRoot .lvmMI:hover{background:#1b2230}' +
      '#lvmRoot .lvmMI i{display:flex;width:20px;justify-content:center;color:#8a93a6;font-style:normal}#lvmRoot .lvmMI i svg{width:18px;height:18px}' +
      '#lvmRoot .lvmMI span{flex:1;min-width:0}#lvmRoot .lvmMI small{display:block;font-size:11px;color:#6f7a8c;margin-top:1px;line-height:1.35}' +
      '#lvmRoot .lvmMI em{font-style:normal;font-size:11.5px;font-weight:700;padding:3px 9px;border-radius:999px;background:#00b4d8;color:#04121a}#lvmRoot .lvmMI em.ok{background:transparent;color:#3ccf8e;font-size:14px;padding:0 4px}#lvmRoot .lvmMI em.arr{background:transparent;color:#5d6578;font-size:16px;padding:0 4px}' +
      '#lvmRoot .lvmMI.hot{background:rgba(0,180,216,.08)}#lvmRoot .lvmMI.hot i{color:#00b4d8}' +
      '#lvmRoot .lvmMI.busy i{animation:lvmSpin .8s linear infinite}' +
      '#lvmRoot .lvmMI.red{color:#ff6b6b}#lvmRoot .lvmMI.red i{color:#ff6b6b}#lvmRoot .lvmMI.red:hover{background:rgba(255,80,80,.1)}' +
      '#lvmRoot .lvmMSep{height:1px;background:#1f2636;margin:6px 4px}' +
      '#lvmRoot .lvmSw{flex:none;width:34px;height:20px;border-radius:999px;background:#2b3346;position:relative;transition:background .15s}#lvmRoot .lvmSw:after{content:"";position:absolute;top:3px;left:3px;width:14px;height:14px;border-radius:50%;background:#8a93a6;transition:left .15s,background .15s}' +
      '#lvmRoot .lvmSw.on{background:#1f9d6b}#lvmRoot .lvmSw.on:after{left:17px;background:#fff}' +
      '#lvmRoot .lvmOptPicker{padding:8px 10px 10px;color:#cfd6e2;font-size:13px}#lvmRoot .lvmOptChoices{display:flex;gap:5px;margin-top:8px}' +
      '#lvmRoot .lvmOptChoice{flex:1;min-width:0;padding:6px 2px;border:1px solid #303c50;border-radius:7px;background:#171f2d;color:#b8c3d4;font-size:11px;cursor:pointer}' +
      '#lvmRoot .lvmOptChoice:hover,#lvmRoot .lvmOptChoice:focus{border-color:#9baec9;outline:none}#lvmRoot .lvmOptChoice.on{border-color:#36cfe7;color:#e9fdff;background:#183442}' +
      '#lvmRoot .lvmMkH{padding:0 10px 8px;color:#8a93a6;font-size:11.5px;line-height:1.45}' +   //@@MOB@@
      '#lvmRoot .lvmUwC.lvmSet2{width:780px;max-width:94%;height:min(520px,86%);max-height:none;padding:0;display:flex;overflow:hidden;border-radius:16px}#lvmRoot .lvmSetNav{width:208px;flex:none;border-right:1px solid #232c3d;background:#0e131c;padding:14px 12px;display:flex;flex-direction:column;gap:4px;overflow-y:auto}#lvmRoot .lvmSetSearch{display:flex;align-items:center;gap:8px;padding:0 10px;margin-bottom:12px;border-radius:9px;background:#171f2d;border:1px solid #263047;color:#6f7a8c}#lvmRoot .lvmSetSearch input{flex:1;min-width:0;height:34px;border:0;outline:0;background:transparent;color:#e6ebf3;font-size:13px}#lvmRoot .lvmSetSearch svg{flex:none}' +   //@@MOB@@
      '#lvmRoot .lvmSetNi{display:flex;align-items:center;gap:11px;width:100%;padding:9px 11px;border:0;border-radius:9px;background:transparent;color:#aab4c6;font-size:13.5px;text-align:left;cursor:pointer}#lvmRoot .lvmSetNi:hover{background:#171f2d;color:#e6ebf3}#lvmRoot .lvmSetNi.on{background:#1f2a3c;color:#f1f5fb}#lvmRoot .lvmSetNi svg{flex:none;opacity:.9}#lvmRoot .lvmSetMain{flex:1;min-width:0;display:flex;flex-direction:column;background:#121722}#lvmRoot .lvmSetHead{display:flex;align-items:center;justify-content:space-between;padding:16px 22px 12px;border-bottom:1px solid #1e2636}#lvmRoot .lvmSetHead b{font-size:16px;color:#f1f5fb}#lvmRoot .lvmSetX{width:30px;height:30px;border-radius:8px;border:0;background:#171f2d;color:#aab4c6;font-size:15px;cursor:pointer}#lvmRoot .lvmSetX:hover{background:#232d42;color:#fff}#lvmRoot .lvmSetBody{flex:1;min-height:0;overflow-y:auto;padding:0 22px 14px}' +   //@@MOB@@
      '#lvmRoot .lvmSetNote{padding:14px 0 4px;font-size:12px;line-height:1.5;color:#6f7a8c}' +   //@@MOB@@
      '#lvmRoot .lvmSetRow{display:flex;align-items:center;justify-content:space-between;gap:18px;padding:15px 0;border-bottom:1px solid #1e2636}#lvmRoot .lvmSetRow.hid{display:none}#lvmRoot .lvmSetRow.wide{display:block}#lvmRoot .lvmSetTx{min-width:0;flex:1}#lvmRoot .lvmSetTx b{display:block;font-size:14px;font-weight:600;color:#eef2f8}#lvmRoot .lvmSetTx small{display:block;margin-top:3px;font-size:12px;line-height:1.45;color:#8a93a6}#lvmRoot .lvmSetCt{flex:none;max-width:60%}#lvmRoot .lvmSetCt.full{max-width:none;margin-top:10px}#lvmRoot .lvmSeg{display:flex;flex-wrap:wrap;gap:2px;padding:3px;border-radius:10px;background:#0e131c;border:1px solid #263047;justify-content:flex-end}#lvmRoot .lvmSegB{padding:6px 12px;border:0;border-radius:7px;background:transparent;color:#aab4c6;font-size:12.5px;cursor:pointer;white-space:nowrap}#lvmRoot .lvmSegB:hover{color:#fff}#lvmRoot .lvmSegB.on{background:#2a3550;color:#fff}' +   //@@MOB@@
      '#lvmRoot .lvmMAsk{padding:14px 10px 8px;text-align:center}#lvmRoot .lvmMAsk b{display:block;font-size:15px;color:#eef1f6}#lvmRoot .lvmMAsk small{display:block;font-size:12px;color:#8a93a6;margin-top:5px}' +
      '#lvmRoot .lvmMBtns{display:flex;gap:8px;margin-top:14px}#lvmRoot .lvmMB{flex:1;padding:9px;border-radius:10px;background:#1b2230;border:1px solid #2b3346;color:#cfd6e2;font-size:13px;font-weight:700;cursor:pointer}#lvmRoot .lvmMB:hover{background:#232b3b}' +
      '#lvmRoot .lvmMB.red{background:#e5484d;border-color:#e5484d;color:#fff}#lvmRoot .lvmMB.red:hover{background:#f05a5f}' +
      '.lvmLogout{color:#6f7a8c;font-size:13px;margin-left:2px}.lvmProf:hover .lvmLogout{color:#e24b4a}' +
      '.lvmAv{width:30px;height:30px;border-radius:50%;background:#5865F2;object-fit:cover}' +
      '#lvmRoot .lvmAvatarWrap{position:relative;display:inline-flex;align-items:center;justify-content:center;flex:none;width:30px;height:30px;border-radius:50%;isolation:isolate}' +
      '#lvmRoot .lvmAvatarWrap .lvmAv{position:relative;z-index:1;width:100%;height:100%;display:block}' +
      '#lvmRoot .lvmMHead .lvmAvatarWrap{width:40px;height:40px}' +
      (NOTIF_ON ?
        '#lvmRoot .lvmPanel.nt .lvmMenu{width:304px;padding:10px;border-radius:16px;background:#0f131c;border-color:#262e40}' +
        '#lvmRoot .lvmPanel.nt .lvmMHead{padding:6px 8px 12px;margin-bottom:6px}' +
        '#lvmRoot .lvmPanel.nt .lvmMI{gap:12px;padding:7px 8px}' +
        '#lvmRoot .lvmPanel.nt .lvmMI>i{width:34px;height:34px;flex:none;align-items:center;border-radius:10px;background:#1a1f33;color:#7f8dff}' +
        '#lvmRoot .lvmPanel.nt .lvmMI.hot>i{background:rgba(0,180,216,.16);color:#00b4d8}' +
        '#lvmRoot .lvmPanel.nt .lvmMI.red>i{background:rgba(255,80,80,.12)}' +
        '#lvmRoot .lvmMI.red{color:#cfd6e2;transition:background .15s,color .15s}#lvmRoot .lvmMI.red:hover,#lvmRoot .lvmMI.red:active{background:rgba(229,72,77,.16);color:#ff6b6b}#lvmRoot .lvmPanel.nt .lvmMI.red>i{background:rgba(229,72,77,.18);color:#e5484d}' +
        '#lvmRoot .lvmPanel.nt .lvmMSec{padding:10px 8px 4px}' +
        '#lvmRoot .lvmProf .lvmBurger{background:transparent;width:20px;margin-left:0}#lvmRoot .lvmPanel.nt .lvmBurger.hasNew:after{display:none}' +
        '#lvmRoot .lvmPanel.nt .lvmProf .lvmBurger{flex:none;display:flex;align-items:center;justify-content:center;position:relative;z-index:3;width:16px;height:16px;margin-left:2px;background:none;border:0;box-shadow:none;color:#c3cad8;filter:drop-shadow(0 0 1.5px rgba(0,0,0,.9))}#lvmRoot .lvmPanel.nt .lvmProf .lvmBurger svg{display:block;width:16px;height:16px;transition:transform .18s ease}#lvmRoot .lvmPanel.nt .lvmAcc.open .lvmProf .lvmBurger svg{transform:rotate(180deg)}' +
        '#lvmRoot .lvmBellW{position:relative;flex:none}' +
        '#lvmRoot .lvmBell{position:relative;display:flex;align-items:center;justify-content:center;width:36px;height:36px;border-radius:10px;background:#141a26;border:1px solid #232b3b;color:#9aa3b6;cursor:pointer}' +
        '#lvmRoot .lvmBell:hover,#lvmRoot .lvmBellW.open .lvmBell{background:#1d2535;color:#eef1f6}' +
        '#lvmRoot .lvmBell b{position:absolute;top:-5px;right:-5px;min-width:16px;height:16px;padding:0 4px;box-sizing:border-box;display:flex;align-items:center;justify-content:center;border-radius:8px;background:#ff3b4a;color:#fff;font-size:10px;line-height:1;text-align:center;font-variant-numeric:tabular-nums;box-shadow:0 0 0 2px #0e1420;font-weight:700}' +
        '#lvmRoot .lvmBell b.z{display:none}' +
        '#lvmRoot .lvmNotif{display:none;position:absolute;top:calc(100% + 8px);right:0;width:340px;max-width:80vw;background:#0f131c;border:1px solid #262e40;border-radius:16px;box-shadow:0 18px 44px rgba(0,0,0,.6);z-index:31;overflow:hidden}' +
        '#lvmRoot .lvmBellW.open .lvmNotif{display:block;animation:lvmMenuIn .15s ease}' +
        '#lvmRoot .lvmNH{display:flex;align-items:center;justify-content:space-between;padding:12px 14px;border-bottom:1px solid #1f2636}' +
        '#lvmRoot .lvmNH b{font-size:14px;color:#eef1f6;display:flex;align-items:center;gap:7px}#lvmRoot .lvmNH b svg{width:16px;height:16px;color:#7f8dff}' +
        '#lvmRoot .lvmNH span{font-size:11.5px;color:#9aa3b6;border:1px solid #2b3346;border-radius:8px;padding:5px 9px;cursor:pointer}#lvmRoot .lvmNH span:hover{background:#1b2230;color:#eef1f6}' +
        '#lvmRoot .lvmNL{max-height:340px;overflow-y:auto}' +
        '#lvmRoot .lvmNI{display:flex;gap:12px;padding:12px 14px;position:relative}#lvmRoot .lvmNI+.lvmNI{border-top:1px solid #1a2030}' +
        '#lvmRoot .lvmNI.go{cursor:pointer}#lvmRoot .lvmNI.go:hover{background:#151b29}' +
        '#lvmRoot .lvmNI>i{display:flex;align-items:center;justify-content:center;width:36px;height:36px;flex:none;border-radius:10px;font-style:normal}#lvmRoot .lvmNI>i svg{width:18px;height:18px}' +
        '#lvmRoot .lvmNI .tx{flex:1;min-width:0}#lvmRoot .lvmNI .tx b{display:block;font-size:13px;color:#e6eaf2}#lvmRoot .lvmNI .tx small{display:block;font-size:12px;color:#8a93a6;margin-top:2px;line-height:1.4;word-break:break-word}' +
        '#lvmRoot .lvmNI .tm{font-size:11px;color:#6f7a8c;white-space:nowrap}' +
        '#lvmRoot .lvmNI.un:before{content:"";position:absolute;left:5px;top:50%;width:5px;height:5px;margin-top:-2.5px;border-radius:50%;background:#00b4d8}' +
        '#lvmRoot .lvmNE{padding:26px 14px;text-align:center;color:#6f7a8c;font-size:12.5px}' +
        '#lvmRoot .lvmNI.k-issue>i{background:rgba(245,185,66,.14);color:#f5b942}#lvmRoot .lvmNI.k-fixing>i{background:rgba(255,138,76,.14);color:#ff8a4c}' +
        '#lvmRoot .lvmNI.k-fixed>i{background:rgba(60,207,142,.14);color:#3ccf8e}#lvmRoot .lvmNI.k-update>i{background:rgba(0,180,216,.14);color:#00b4d8}#lvmRoot .lvmNI.k-info>i{background:rgba(143,153,255,.14);color:#8f99ff}' +
        '#lvmRoot .lvmNI .tx small{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden}' +
        // อนิเมชันกระดิ่ง: เล่นต่อเนื่องจนกว่าจะกดอ่าน (ไม่มีข้อความค้าง = class "un" หลุด + ตัวเลข b.z ซ่อน) ใช้เฉพาะ transform/opacity (ไม่ทำให้ต้องวาดกรอบใหม่ทุกเฟรม เหมือนที่ box-shadow ทำ) · .quiet หยุดทั้งหมดตอนเปิดป๊อปอัปอ่านประกาศ
        '@keyframes lvmBellPing{0%{transform:scale(1);opacity:.75}70%,100%{transform:scale(2.3);opacity:0}}@keyframes lvmBellRing{0%,78%,100%{transform:rotate(0)}81%{transform:rotate(-14deg)}85%{transform:rotate(12deg)}89%{transform:rotate(-8deg)}93%{transform:rotate(4deg)}}' +
        '#lvmRoot .lvmBell b:after{content:"";position:absolute;left:0;top:0;right:0;bottom:0;border-radius:8px;border:2px solid #ff3b4a;box-sizing:border-box;pointer-events:none;animation:lvmBellPing 1.8s ease-out infinite;will-change:transform,opacity}#lvmRoot .lvmBell b.z:after{display:none}#lvmRoot .lvmBell.un svg{transform-origin:50% 12%;animation:lvmBellRing 3.2s ease-in-out infinite;will-change:transform}' +
        '#lvmRoot .lvmNH b.bk{cursor:pointer;color:#cfd6e2}#lvmRoot .lvmNH b.bk svg{color:#9aa3b6}#lvmRoot .lvmNH b.bk:hover{color:#fff}' +
        '#lvmRoot .lvmND{padding:14px;max-height:340px;overflow-y:auto}#lvmRoot .lvmND .hd{display:flex;align-items:center;gap:12px;margin-bottom:12px}' +
        '#lvmRoot .lvmND .hd i{display:flex;align-items:center;justify-content:center;width:40px;height:40px;flex:none;border-radius:11px;font-style:normal}#lvmRoot .lvmND .hd i svg{width:20px;height:20px}' +
        '#lvmRoot .lvmND .hd b{display:block;font-size:15px;color:#eef1f6;word-break:break-word}#lvmRoot .lvmND .hd small{display:block;font-size:11.5px;color:#6f7a8c;margin-top:2px}' +
        '#lvmRoot .lvmND .bd{font-size:13px;color:#cfd6e2;line-height:1.6;white-space:pre-wrap;word-break:break-word}' +
        '#lvmRoot .lvmND.k-issue .hd i{background:rgba(245,185,66,.14);color:#f5b942}#lvmRoot .lvmND.k-fixing .hd i{background:rgba(255,138,76,.14);color:#ff8a4c}#lvmRoot .lvmND.k-fixed .hd i{background:rgba(60,207,142,.14);color:#3ccf8e}#lvmRoot .lvmND.k-update .hd i{background:rgba(0,180,216,.14);color:#00b4d8}#lvmRoot .lvmND.k-info .hd i{background:rgba(143,153,255,.14);color:#8f99ff}' +
        '#lvmRoot .lvmBot{display:inline-flex;align-items:center;gap:5px;margin-bottom:3px}#lvmRoot .lvmBot i{display:flex;align-items:center;justify-content:center;width:16px;height:16px;border-radius:50%;background:#5865f2;color:#fff;font-style:normal}#lvmRoot .lvmBot i svg{width:11px;height:11px}' +
        '#lvmRoot .lvmBot b{display:inline;font-size:11.5px;color:#aab3ff}#lvmRoot .lvmBot em{font-style:normal;font-size:9px;font-weight:800;letter-spacing:.3px;display:inline-flex;align-items:center;box-sizing:border-box;height:1.6em;line-height:1;padding:0 5px;border-radius:4px;background:#5865f2;color:#fff}' +
        '#lvmRoot .lvmND .snd{margin-bottom:10px}#lvmRoot .lvmND .snd .lvmBot i{width:22px;height:22px}#lvmRoot .lvmND .snd .lvmBot i svg{width:14px;height:14px}#lvmRoot .lvmND .snd .lvmBot b{font-size:13px}#lvmRoot .lvmND .snd .lvmBot em{font-size:10px}' +
        '#lvmRoot .lvmNF{padding:11px;text-align:center;font-size:12.5px;color:#9aa3b6;border-top:1px solid #1f2636;cursor:pointer}#lvmRoot .lvmNF:hover{background:#151b29;color:#eef1f6}' +
        '#lvmRoot .lvmUwC.lvmIbPop{width:940px;max-width:94%;height:82%;max-height:none;padding:0;overflow:hidden;position:relative;background:#0f131c}#lvmRoot .lvmIbX{position:absolute;right:14px;top:12px;z-index:2;color:#7d8798;cursor:pointer;font-size:16px;padding:4px 9px;border-radius:8px}#lvmRoot .lvmIbX:hover{color:#fff;background:#1b2230}#lvmRoot .lvmNI.v2 .tx>b,#lvmRoot .lvmIbV2 .lvmIbI .tx>b{font-weight:500;color:#8f99ad}#lvmRoot .lvmNI.v2.un .tx>b,#lvmRoot .lvmIbV2 .lvmIbI.un .tx>b,#lvmRoot .lvmIbV2 .lvmIbI.clg .tx>b{font-weight:800;color:#f2f5fa}#lvmRoot .lvmNI.v2.un:before{left:3px;top:50%;margin-top:-4px;width:8px;height:8px;box-shadow:none}#lvmRoot .lvmIbV2 .lvmIbI.un:after{right:auto;left:-4px;bottom:auto;top:50%;margin-top:-4px;width:8px;height:8px;box-shadow:0 0 0 3px #0f131c}#lvmRoot .lvmIbT{display:flex;gap:6px;padding:0 14px 8px}#lvmRoot .lvmIbT span{flex:1;text-align:center;font-size:12.5px;font-weight:700;color:#9aa3b6;background:#131925;border:1px solid #1f2636;border-radius:9px;padding:6px 8px;cursor:pointer;user-select:none}#lvmRoot .lvmIbT span:hover{color:#eef1f6;background:#1a2231}#lvmRoot .lvmIbT span.on{color:#fff;background:#232b3b;border-color:#3a4660}#lvmRoot .lvmIbT em{font-style:normal;font-size:10.5px;background:#ff3b4a;color:#fff;border-radius:8px;padding:1px 6px;margin-left:6px}' +
        '#lvmRoot .lvmPanel.quiet,#lvmRoot .lvmPanel.quiet *,#lvmRoot .lvmPanel.quiet *:before,#lvmRoot .lvmPanel.quiet *:after{animation:none!important;transition:none!important}' +
        '#lvmRoot .lvmIbList,#lvmRoot .lvmIbD{will-change:scroll-position;transform:translateZ(0)}' +
        '#lvmRoot .lvmNI.k-welcome>i,#lvmRoot .lvmIbI.k-welcome>i,#lvmRoot .lvmIbD.k-welcome .hd i{background:#3a3020;color:#f5b942}' +
        '#lvmRoot .pin{display:inline-flex;color:#f5b942;vertical-align:middle}#lvmRoot .pin svg{width:15px;height:15px}#lvmRoot .lvmIbD .hd b .pin svg{width:18px;height:18px;margin-left:4px}' +
        '#lvmRoot ::-webkit-scrollbar{width:6px;height:6px}#lvmRoot ::-webkit-scrollbar-track,#lvmRoot ::-webkit-scrollbar-corner{background:transparent}#lvmRoot ::-webkit-scrollbar-thumb{background:#2a3242;border-radius:3px}#lvmRoot ::-webkit-scrollbar-thumb:hover{background:#3a4560}#lvmRoot ::-webkit-scrollbar-button{display:none;width:0;height:0}' +   // แถบเลื่อนทุกจุดในหน้าต่าง: บาง สีเข้ม ไม่มีปุ่มลูกศร (ผู้ใช้สั่ง 3 ธ.ค.)
        '#lvmRoot .lvmIbList::-webkit-scrollbar,#lvmRoot .lvmIbD::-webkit-scrollbar,#lvmRoot .lvmNL::-webkit-scrollbar,#lvmRoot .lvmUwC::-webkit-scrollbar{width:6px}' +
        '#lvmRoot .lvmIbList::-webkit-scrollbar-track,#lvmRoot .lvmIbD::-webkit-scrollbar-track,#lvmRoot .lvmNL::-webkit-scrollbar-track,#lvmRoot .lvmUwC::-webkit-scrollbar-track{background:transparent}' +
        '#lvmRoot .lvmIbList::-webkit-scrollbar-thumb,#lvmRoot .lvmIbD::-webkit-scrollbar-thumb,#lvmRoot .lvmNL::-webkit-scrollbar-thumb,#lvmRoot .lvmUwC::-webkit-scrollbar-thumb{background:#2a3242;border-radius:3px}' +
        '#lvmRoot .lvmIbList::-webkit-scrollbar-thumb:hover,#lvmRoot .lvmIbD::-webkit-scrollbar-thumb:hover,#lvmRoot .lvmNL::-webkit-scrollbar-thumb:hover,#lvmRoot .lvmUwC::-webkit-scrollbar-thumb:hover{background:#3a4560}' +
        '#lvmRoot .lvmIbList::-webkit-scrollbar-button,#lvmRoot .lvmIbD::-webkit-scrollbar-button,#lvmRoot .lvmNL::-webkit-scrollbar-button,#lvmRoot .lvmUwC::-webkit-scrollbar-button{display:none;width:0;height:0}' +
        '#lvmRoot .lvmIb{display:flex;gap:16px;padding:20px;height:100%;box-sizing:border-box;min-height:0}#lvmRoot .lvmIbL{width:350px;flex:none;display:flex;flex-direction:column;min-height:0}#lvmRoot .lvmIbR{flex:1;min-width:0;min-height:0}' +
        '#lvmRoot .lvmIbH{display:flex;align-items:center;justify-content:space-between;margin-bottom:12px}#lvmRoot .lvmIbH b{display:block;font-size:17px;color:#eef1f6}#lvmRoot .lvmIbH small{display:block;font-size:12px;color:#6f7a8c;margin-top:2px}' +
        '#lvmRoot .lvmIbH span{font-size:12px;color:#9aa3b6;border:1px solid #2b3346;border-radius:9px;padding:6px 11px;cursor:pointer}#lvmRoot .lvmIbH span:hover{background:#1b2230;color:#eef1f6}' +
        '#lvmRoot .lvmIbList{flex:1;overflow-y:auto;min-height:0;padding-right:4px}' +
        '#lvmRoot .lvmIbI{display:flex;gap:12px;padding:12px;margin-bottom:8px;border-radius:14px;background:#10141d;border:1px solid #1d2434;cursor:pointer;position:relative}#lvmRoot .lvmIbI:hover{background:#151b29}' +
        '#lvmRoot .lvmIbI.on{background:#1a2036;border-color:#4a58d6;box-shadow:0 0 0 1px rgba(74,88,214,.5)}' +
        '#lvmRoot .lvmIbI>i{display:flex;align-items:center;justify-content:center;width:40px;height:40px;flex:none;border-radius:11px;font-style:normal}#lvmRoot .lvmIbI>i svg{width:20px;height:20px}' +
        '#lvmRoot .lvmIbI .tx{flex:1;min-width:0}#lvmRoot .lvmIbI .tx b{display:block;font-size:13.5px;color:#e6eaf2}#lvmRoot .lvmIbI .tx small{display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical;overflow:hidden;font-size:12px;color:#8a93a6;margin-top:3px;line-height:1.4;word-break:break-word}' +
        '#lvmRoot .lvmIbI .tm{font-size:11px;color:#6f7a8c;white-space:nowrap}#lvmRoot .lvmIbI.un:after{content:"";position:absolute;right:12px;bottom:12px;width:7px;height:7px;border-radius:50%;background:#00b4d8}' +
        '#lvmRoot .lvmIbI.k-issue>i,#lvmRoot .lvmIbD.k-issue .hd i{background:rgba(245,185,66,.14);color:#f5b942}#lvmRoot .lvmIbI.k-fixing>i,#lvmRoot .lvmIbD.k-fixing .hd i{background:rgba(255,138,76,.14);color:#ff8a4c}#lvmRoot .lvmIbI.k-fixed>i,#lvmRoot .lvmIbD.k-fixed .hd i{background:rgba(60,207,142,.14);color:#3ccf8e}#lvmRoot .lvmIbI.k-update>i,#lvmRoot .lvmIbD.k-update .hd i{background:rgba(0,180,216,.14);color:#00b4d8}#lvmRoot .lvmIbI.k-info>i,#lvmRoot .lvmIbD.k-info .hd i{background:rgba(143,153,255,.14);color:#8f99ff}' +
        '#lvmRoot .lvmIbD{position:relative;height:100%;box-sizing:border-box;overflow-y:auto;background:#10141d;border:1px solid #1d2434;border-radius:16px;padding:22px 24px}#lvmRoot .lvmIbD .x{position:absolute;right:16px;top:14px;color:#6f7a8c;cursor:pointer;font-size:15px;padding:4px 8px}#lvmRoot .lvmIbD .x:hover{color:#fff}' +
        '#lvmRoot .lvmIbD .snd{margin-bottom:12px}#lvmRoot .lvmIbD .snd .lvmBot i{width:22px;height:22px}#lvmRoot .lvmIbD .snd .lvmBot i svg{width:14px;height:14px}#lvmRoot .lvmIbD .snd .lvmBot b{font-size:13px}#lvmRoot .lvmIbD .snd .lvmBot em{font-size:10px}' +
        '#lvmRoot .lvmIbD .hd{display:flex;align-items:center;gap:14px;margin-bottom:16px}#lvmRoot .lvmIbD .hd i{display:flex;align-items:center;justify-content:center;width:50px;height:50px;flex:none;border-radius:13px;font-style:normal}#lvmRoot .lvmIbD .hd i svg{width:24px;height:24px}' +
        '#lvmRoot .lvmIbD .hd b{display:block;font-size:23px;color:#eef1f6;word-break:break-word}#lvmRoot .lvmIbD .hd small{display:block;font-size:12px;color:#6f7a8c;margin-top:3px}' +
        '#lvmRoot .lvmIbD .bd .rtLink{white-space:nowrap;color:#5eb8ff;text-decoration:underline;cursor:pointer}#lvmRoot .lvmIbD .bd .rtLink:hover{color:#9bd3ff}#lvmRoot .lvmIbD .bd .rtImg{display:block;max-width:100%;max-height:340px;margin:10px 0;border-radius:12px;background:#0b0f16}' +
        '#lvmRoot .lvmCfC{width:420px;text-align:center;padding:22px 22px 18px}#lvmRoot .lvmCfC b{display:block;font-size:17px;color:#eef1f6;margin-bottom:8px}#lvmRoot .lvmCfC p{margin:0 0 12px;font-size:13px;color:#aab4c6;line-height:1.5}#lvmRoot .rtReal{font-size:12.5px;color:#cfe6ff;background:#0b0f16;border:1px solid #1d2434;border-radius:10px;padding:10px 12px;word-break:break-all;text-align:left;margin-bottom:14px;user-select:text}#lvmRoot .rtBtns{display:flex;gap:10px;justify-content:center}#lvmRoot .rtBtns span{padding:9px 20px;border-radius:10px;cursor:pointer;font-size:13.5px;font-weight:700;background:#1a2130;color:#cfd6e2}#lvmRoot .rtBtns .go{background:#3b6df2;color:#fff}' +
        '#lvmRoot .lvmIbD.rtC{padding:14px 20px 12px}#lvmRoot .lvmIbD.rtC .snd{margin-bottom:8px}#lvmRoot .lvmIbD.rtC .hd{margin-bottom:10px;gap:12px}#lvmRoot .lvmIbD.rtC .hd i{width:40px;height:40px;border-radius:11px}#lvmRoot .lvmIbD.rtC .hd i svg{width:20px;height:20px}#lvmRoot .lvmIbD.rtC .hd b{font-size:20px}#lvmRoot .lvmIbD.rtC .bd{font-size:15.5px;line-height:1.55}#lvmRoot .lvmIbD.rtC .bd .rtCard{margin:8px 0;padding:9px 14px 8px;font-size:15px;line-height:1.5;border-radius:12px}#lvmRoot .lvmIbD.rtC .bd .rtSub{margin-top:3px;font-size:12.5px;line-height:1.45}#lvmRoot .lvmIbD.rtC .bd .rtP + .rtSub{margin-top:9px}#lvmRoot .lvmIbD.rtC .bd .rtChip{gap:2px;min-width:54px;margin:0;padding:3px 4px 2px;font-size:11px}#lvmRoot .lvmIbD.rtC .bd .rtChip i{width:24px;height:24px}#lvmRoot .lvmIbD.rtC .bd .rtChip i svg,#lvmRoot .lvmIbD.rtC .bd .rtChip i img{width:21px;height:21px}#lvmRoot .lvmIbD.rtC .bd .rtChip small{font-size:9.5px}#lvmRoot .lvmIbD.rtC .bd .rtIcons{padding:0;margin:4px 0;gap:2px 10px}#lvmRoot .lvmIbD.rtC .bd .rtHr{margin:9px 0 7px}#lvmRoot .lvmIbD.rtC .bd .rtB{font-size:.78em;padding:0 8px}' +
        '#lvmRoot .lvmIbD .bd .rtChip{display:inline-flex;flex-direction:column;align-items:center;gap:3px;min-width:58px;margin:6px 4px 0 0;padding:5px 6px 4px;border-radius:10px;color:#dde6fb;font-size:12px;font-weight:600;line-height:1.2;cursor:pointer;text-decoration:none;white-space:nowrap;vertical-align:top}#lvmRoot .lvmIbD .bd .rtChip:hover{background:#1c2538;color:#fff}#lvmRoot .lvmIbD .bd .rtChip i{display:flex;align-items:center;justify-content:center;width:28px;height:28px;font-style:normal}#lvmRoot .lvmIbD .bd .rtChip i svg,#lvmRoot .lvmIbD .bd .rtChip i img{width:24px;height:24px;object-fit:contain}#lvmRoot .lvmIbD .bd .rtP{white-space:pre-wrap}#lvmRoot .lvmIbD .bd .rtCard{margin:12px 0;padding:12px 16px 10px;border-radius:14px;background:#121927;border:1px solid #212c42;font-size:16px;line-height:1.6}#lvmRoot .lvmIbD .bd .rtCard b{color:#f1f5ff}#lvmRoot .lvmIbD .bd .rtIcons{display:flex;flex-wrap:wrap;justify-content:flex-start;gap:6px 14px;padding:0;background:none;border:0}#lvmRoot .lvmIbD .bd .rtIcons .rtChip{margin:0;min-width:64px}#lvmRoot .lvmIbD .bd .rtAcc{border:2px solid #3560c8;background:#101a30}#lvmRoot .lvmIbD .bd .rtCode{font-family:Consolas,Menlo,monospace;font-size:.88em;background:#1b2438;color:#cfe0ff;padding:1px 7px;border-radius:5px}#lvmRoot .lvmIbD .bd .rtB{display:inline-block;margin:0 0 0 8px;padding:1px 9px;border-radius:6px;font-size:.76em;font-weight:700;vertical-align:middle;line-height:1.5}#lvmRoot .lvmIbD .bd .rtB.new,#lvmRoot .lvmIbD .bd .rtB.ok{background:#12301f;color:#4ade80}#lvmRoot .lvmIbD .bd .rtB.rec{background:#16294d;color:#8bbcff}#lvmRoot .lvmIbD .bd .rtP .rtB:first-child{margin-left:0;margin-right:8px}#lvmRoot .lvmIbD .bd .rtHr{border:0;border-top:1px solid #222c40;margin:18px 0 12px}#lvmRoot .lvmIbD .bd .rtChip small{font-size:10.5px;font-weight:700;color:#4ade80;margin-top:-2px}#lvmRoot .lvmIbD .bd .rtSub{margin-top:6px;font-size:13px;line-height:1.55;color:#8693aa}#lvmRoot .lvmIbD .bd .rtP + .rtSub{margin-top:14px}' +
        '#lvmRoot .lvmIbD .bd{font-size:18px;line-height:1.8;color:#d2d8e4;white-space:pre-wrap;word-break:break-word}' +
        '#lvmRoot .lvmIbD .bd .rtH2{font-size:.92em;font-weight:700;color:#f5b942;margin:1.35em 0 .35em;line-height:1.4;letter-spacing:.2px}#lvmRoot .lvmIbD .bd .rtLi{display:flex;gap:.55em;margin:.32em 0;align-items:flex-start}#lvmRoot .lvmIbD .bd .rtLi>i{flex:none;font-style:normal;color:#6f7a8c;width:.6em;text-align:center}#lvmRoot .lvmIbD .bd .rtLi>span{flex:1;min-width:0;white-space:normal}' +
        '#lvmRoot .lvmIbD.k-welcome .bd{font-size:14px;line-height:1.65;color:#cfd6e2;word-break:normal;overflow-wrap:break-word;max-width:660px}#lvmRoot .lvmIbD.k-welcome .bd .rtP{margin:0 0 .2em}#lvmRoot .lvmIbD.k-welcome .hd b{font-size:20px}' +
        '#lvmRoot .lvmIbD .ac{margin-top:18px}#lvmRoot .lvmIbD .ac .go{display:inline-block;padding:10px 18px;border-radius:11px;background:#00b4d8;color:#04121a;font-weight:700;font-size:13px;cursor:pointer}' +
        '#lvmRoot .lvmIbE{height:100%;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:10px;color:#4d576a;font-size:13px;border:1px dashed #232b3b;border-radius:16px}#lvmRoot .lvmIbE svg{width:34px;height:34px}' +
        '#lvmRoot .lvmSetS{font-size:11px;color:#6f7a8c;text-transform:uppercase;letter-spacing:.4px;margin:14px 0 8px}#lvmRoot .lvmSetS:first-of-type{margin-top:0}'
      : '') +
      '.lvmX{cursor:pointer;color:#8b93a4;font-size:20px;padding:0 4px}.lvmX:hover{color:#fff}' +
      /* stats row + product cards: ยกดีไซน์จากการ์ด LavkaPrices (ui.html .lvStat / .lvqC) */
      '#lvmRoot .lvmSort{display:flex;align-items:center;gap:6px;padding:10px 14px 0;flex:none}#lvmRoot .lvmSortL{font-size:12px;color:#5d6578;margin-right:4px}' +
      '#lvmRoot .lvmSortB{padding:6px 13px;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.07);color:#8a93a6;font-size:12px;font-weight:700;cursor:pointer}#lvmRoot .lvmSortB.on{background:#eef1f6;color:#10141d}' +
      '.lvmStatbar{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:12px;padding:12px 14px 2px}' +
      '.lvmTile{min-width:0;padding:11px 15px;border-radius:16px;background:#161a23;border:1px solid rgba(255,255,255,.07)}' +
      '.lvmTile small{color:#8a93a6;font-size:11.5px;display:block}.lvmTile b{display:block;font-size:21px;font-weight:800;margin-top:5px;color:#eef1f6;font-variant-numeric:tabular-nums}' +
      '.lvmTile em{font-style:normal;font-size:11.5px;color:#8a93a6;font-weight:400;margin-left:4px}' +
      '.lvmList{flex:1;overflow:auto;padding:14px;display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:12px;align-content:start;grid-auto-rows:max-content}' +
      '.lvqC{border-radius:16px;min-height:190px;flex-shrink:0;background:#161a23;border:1px solid rgba(255,255,255,.07);overflow:hidden;display:flex;flex-direction:column;transition:transform .15s,border-color .15s}' +
      '.lvqC:hover{transform:translateY(-3px);border-color:rgba(255,255,255,.13)}' +
      '.lvqImg{height:112px;display:flex;align-items:center;justify-content:center;position:relative;background:radial-gradient(circle at 50% 40%,rgba(255,255,255,.07),transparent 65%),#1c2130}' +
      '.lvqIco{width:78px;height:78px;border-radius:18px;background:#1c2130;display:flex;align-items:center;justify-content:center;overflow:hidden}' +
      '.lvqIco img{width:64px;height:64px;object-fit:contain;transition:transform .3s cubic-bezier(.2,.9,.3,1)}' +
      '.lvqC:hover .lvqIco img{transform:translateY(-3px) scale(1.06);filter:drop-shadow(0 6px 10px rgba(0,0,0,.5))}' +
      '.lvqBd{position:absolute;top:8px;left:8px;z-index:2;font-size:10.5px;font-weight:800;padding:3px 7px;border-radius:8px;max-width:55%;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      '.lvqBd.lvqG{background:#2fd18b;color:#052}.lvqBd.lvqY{background:#ffd23f;color:#331}.lvqBd.lvqM{background:rgba(255,255,255,.12);color:#eef1f6}' +
      '.lvmStar{position:absolute;top:7px;right:9px;z-index:2;font-size:17px;line-height:1;color:#5d6578;cursor:pointer}.lvmStar:hover{color:#eef1f6}.lvmStar.on{color:#ffd23f}' +
      '.lvqB{padding:10px 12px 12px;display:flex;flex-direction:column;gap:3px;flex:1;min-width:0}' +
      '.lvqN{font-size:13px;font-weight:600;color:#eef1f6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lvmGi{color:#b88cff;font-weight:800}' +
      '.lvqId{font-size:11px;color:#5d6578;font-variant-numeric:tabular-nums;margin-top:-2px}' +
      '.lvqP{font-size:19px;font-weight:800;color:#eef1f6;font-variant-numeric:tabular-nums}.lvqP.lvqMute{color:#8a93a6}' +
      '.lvqM{font-size:11.5px;color:#8a93a6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      '.lvqF{display:flex;align-items:center;gap:8px;margin-top:auto;padding-top:8px}' +
      '.lvqF .lvqDist{font-size:11px;color:#8a93a6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;flex:1;min-width:0}' +
      /* rarity tile (สีช่องของเกม + แสงวิ่ง) ยกจาก LavkaPrices ui.html .lvIcon.rar */
      '.lvqIco.rar{position:relative;background:radial-gradient(circle at 50% 30%,rgba(255,255,255,.30),rgba(255,255,255,0) 60%),linear-gradient(180deg,rgba(0,0,0,0) 45%,rgba(0,0,0,.38)),var(--rc);box-shadow:inset 0 0 0 1px rgba(255,255,255,.28),0 4px 14px rgba(0,0,0,.35)}' +
      '.lvqIco.rar::after{content:"";position:absolute;top:-20%;left:-60%;width:45%;height:140%;background:linear-gradient(100deg,transparent,rgba(255,255,255,.38),transparent);transform:translateX(0) rotate(12deg);animation:lvqShine 4.5s ease-in-out infinite;pointer-events:none}' +
      '.lvqIco.rar img{position:relative;z-index:1;filter:drop-shadow(0 3px 5px rgba(0,0,0,.45))}' +
      '@keyframes lvqShine{0%,62%{transform:translateX(0) rotate(12deg)}88%,100%{transform:translateX(420%) rotate(12deg)}}' +
      '.lvqIco.big{width:64px;height:64px;border-radius:16px;flex:none}.lvqIco.big img{width:54px;height:54px}' +
      '.lvqC{cursor:pointer}' +
      '.lvqPills{display:flex;flex-wrap:wrap;gap:5px;margin-top:5px;min-height:22px}' +
      '.lvqPill{font-size:11px;font-weight:700;padding:3px 8px;border-radius:8px;white-space:nowrap}' +
      '.lvqPill.s{background:rgba(255,210,63,.13);color:#ffd23f}.lvqPill.b{background:rgba(47,209,139,.13);color:#2fd18b}' +
      '.lvqMore{font-size:11.5px;color:#8a93a6;margin-left:auto;transition:color .12s}.lvqC:hover .lvqMore{color:#ffd23f}' +
      /* detail view */
      
      '.lvdTop{display:flex;align-items:center;gap:14px;padding:4px 2px 14px;border-bottom:1px solid #1d2432;margin-bottom:14px}' +
      '.lvdBack{padding:8px 13px;border-radius:10px;background:#161a23;border:1px solid rgba(255,255,255,.07);color:#cfd6e2;font-size:13px;font-weight:700;cursor:pointer;flex:none}.lvdBack:hover{background:#1c2130}' +
      '.lvdTitle{min-width:0}.lvdTitle b{display:block;font-size:18px;color:#eef1f6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lvdTitle small{color:#5d6578;font-size:12px}' +
      '#lvmRoot .lvqPills{flex-wrap:nowrap;gap:4px}#lvmRoot .lvqPill{font-size:10.5px;padding:3px 6px;min-width:0;overflow:hidden;text-overflow:ellipsis;letter-spacing:-.01em}#lvmRoot .lvqPill:before{margin-right:.15em}' +
      '#lvmRoot .lvqC.gone{opacity:.62}#lvmRoot .lvqC.gone:hover{opacity:1}#lvmRoot .lvqPill.g{background:rgba(138,147,166,.14);color:#aab2c3}' +
      '#lvmRoot .lvdGone{margin:0 0 12px;padding:10px 14px;border-radius:12px;background:#121620;border:1px solid rgba(255,255,255,.07);color:#8a93a6;font-size:12.5px}' +
      '#lvmRoot .lvdRng{display:flex;gap:6px;margin:2px 0 10px}#lvmRoot .lvdRng span{flex:1;text-align:center;padding:7px 0;border-radius:9px;background:#161c28;color:#8a93a6;font-size:12px;font-weight:700;cursor:pointer}#lvmRoot .lvdRng span:hover{color:#eef1f6}#lvmRoot .lvdRng span.on{background:#e9edf5;color:#10141c}' +
      '#lvmRoot .lvdVl{position:absolute;top:0;bottom:26px;width:1px;background:rgba(255,255,255,.28);pointer-events:none;display:none}' +
      '#lvmRoot .lvdDot{position:absolute;width:9px;height:9px;margin:-4.5px 0 0 -4.5px;border-radius:50%;border:2px solid #fff;pointer-events:none;display:none;box-sizing:border-box}#lvmRoot .lvdDot.s{background:#ffd23f}#lvmRoot .lvdDot.b{background:#2fd18b}' +
      '#lvmRoot .lvdTip{position:absolute;z-index:3;pointer-events:none;display:none;padding:8px 11px;border-radius:10px;background:#0d1118;border:1px solid rgba(255,255,255,.2);font-size:12px;color:#aab2c3;white-space:nowrap;line-height:1.7}#lvmRoot .lvdTip .lvdTD{color:#eef1f6;font-weight:700}#lvmRoot .lvdTip b{font-variant-numeric:tabular-nums}#lvmRoot .lvdTip b.s{color:#ffd23f}#lvmRoot .lvdTip b.b{color:#2fd18b}#lvmRoot .lvdTip i{display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:6px}#lvmRoot .lvdTip i.s{background:#ffd23f}#lvmRoot .lvdTip i.b{background:#2fd18b}' +
      '#lvmRoot .lvmSortSep{width:1px;height:18px;background:rgba(255,255,255,.12);margin:0 8px;align-self:center}' +
      '.lvmMode{display:flex;align-items:center;gap:12px;min-width:0;padding:11px 15px;border-radius:16px;background:#161a23;border:1px solid rgba(255,255,255,.07);cursor:pointer;transition:background .12s,border-color .12s;opacity:.62}' +
      '.lvmMode:hover{opacity:.9;background:#1a1f2b}.lvmMode.on{opacity:1;cursor:default}' +
      '.lvmMode i{font-style:normal;font-size:22px;flex:none}.lvmMode b{display:block;font-size:16px;color:#eef1f6}.lvmMode small{display:block;color:#8a93a6;font-size:11.5px;margin-top:2px}' +
      '.lvmMode.s.on{border-color:rgba(255,210,63,.55);background:rgba(255,210,63,.07)}.lvmMode.s.on b{color:#ffd23f}' +
      '.lvmMode.b.on{border-color:rgba(47,209,139,.55);background:rgba(47,209,139,.07)}.lvmMode.b.on b{color:#2fd18b}' +
      /* layout: sidebar tabs + main */
      '.lvmBody{flex:1;display:flex;min-height:0}' +
      '.lvmDetail{flex:1;overflow:auto;padding:14px 16px}' +
      '.lvmSide{width:214px;flex:none;padding:14px 10px;border-right:1px solid #1d2432;display:flex;flex-direction:column;gap:4px;background:#0c1018}' +
      '#lvmRoot .lvmBrand{display:flex;align-items:center;gap:10px}#lvmRoot .lvmBrand img{width:40px;height:40px;border-radius:11px;flex:none}' +
      '#lvmRoot .lvmBrand b{display:block;font-size:16px;font-weight:800;color:#eef1f6}#lvmRoot .lvmBrand b span{color:#00b4d8}#lvmRoot .lvmBrand small{display:block;font-size:11px;color:#5d6578}' +
      '#lvmRoot .lvmSideH{font-size:11px;color:#5d6578;padding:12px 12px 4px}#lvmRoot .lvmSideH:first-child{padding-top:2px}' +
      '#lvmRoot .lvmSideF{margin-top:auto}' +
      '#lvmRoot .lvmSrvC{background:#121620;border:1px solid rgba(255,255,255,.07);border-radius:14px;padding:11px;font-size:11.5px;color:#8a93a6}' +
      '#lvmRoot .lvmSrvH{display:flex;align-items:center;gap:9px;margin-bottom:10px}#lvmRoot .lvmSrvH b{display:block;font-size:13.5px;color:#eef1f6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}#lvmRoot .lvmSrvH small{display:block;font-size:10.5px;color:#5d6578;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      '#lvmRoot .lvmSrvNo{width:36px;height:36px;flex:none;border-radius:50%;background:radial-gradient(circle at 35% 30%,#33d1f0,#0a6e8a);color:#fff;font-size:14px;font-weight:800;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 2px rgba(0,180,216,.25);position:relative;overflow:hidden}#lvmRoot .lvmSrvNo img{position:absolute;left:0;top:0;width:100%;height:100%;object-fit:cover;border-radius:50%}' +
      '#lvmRoot .lvmSrvT{display:flex;align-items:center;gap:10px;background:#0e121b;border-radius:11px;padding:8px 10px;margin-bottom:8px}#lvmRoot .lvmSrvT svg{flex:none}#lvmRoot .lvmSrvT b{display:block;font-size:18px;color:#eef1f6;font-variant-numeric:tabular-nums}#lvmRoot .lvmSrvT i{display:block;font-style:normal;font-size:10.5px;color:#5d6578}' +
      '#lvmRoot .lvmSrvL b{color:#eef1f6}#lvmRoot .lvmSrvL{display:flex;align-items:center;gap:6px}#lvmRoot .lvmSrvL svg{width:14px;height:14px;color:#8a93a6}' +
      '#lvmRoot .lvmUw{position:absolute;left:0;top:0;right:0;bottom:0;background:rgba(5,8,14,.62);display:flex;align-items:center;justify-content:center;z-index:60}#lvmRoot .lvmUw.intro{animation:lvmFade .18s ease}@keyframes lvmFade{from{opacity:0}to{opacity:1}}' +
      '#lvmRoot .lvmUwC{width:440px;max-width:92%;max-height:86%;overflow-y:auto;background:#121722;border:1px solid #2b3346;border-radius:16px;padding:18px;box-shadow:0 24px 60px rgba(0,0,0,.6)}#lvmRoot .lvmUw.intro .lvmUwC{animation:lvmPop .22s cubic-bezier(.2,1.3,.4,1)}@keyframes lvmPop{from{opacity:0;transform:translateY(10px) scale(.96)}to{opacity:1;transform:none}}' +
      '#lvmRoot .lvmUwH{display:flex;align-items:center;gap:12px;margin-bottom:14px}#lvmRoot .lvmUwH img{width:40px;height:40px;border-radius:10px}#lvmRoot .lvmUwH b{display:block;font-size:16px;color:#eef1f6}#lvmRoot .lvmUwH small{display:block;font-size:12px;color:#8a93a6;margin-top:2px}#lvmRoot .lvmUwH small em{font-style:normal;color:#33d1f0;font-weight:700}' +
      '#lvmRoot .lvmUwS{font-size:11px;color:#6f7a8c;text-transform:uppercase;letter-spacing:.4px;margin:12px 0 6px}' +
      '#lvmRoot .lvmUwN{background:#0e121b;border-radius:11px;padding:10px 12px}#lvmRoot .lvmUwN h4{margin:0 0 5px;font-size:12px;color:#33d1f0}#lvmRoot .lvmUwN h4 span{color:#5d6578;font-weight:400;margin-left:6px}#lvmRoot .lvmUwN ul{margin:0 0 8px;padding-left:18px}#lvmRoot .lvmUwN ul:last-child{margin-bottom:0}#lvmRoot .lvmUwN li{font-size:12.5px;color:#cfd6e2;line-height:1.5;margin:2px 0}' +
      '#lvmRoot .lvmUwF{display:flex;align-items:center;gap:10px;padding:7px 10px;border-radius:10px;background:#0e121b;margin-bottom:5px;font-size:12.5px;color:#cfd6e2;position:relative;overflow:hidden}#lvmRoot .lvmUwF .nm{flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;font-family:Consolas,monospace;font-size:12px}#lvmRoot .lvmUwF .sz{color:#5d6578;font-size:11px}#lvmRoot .lvmUwF .st{font-size:11px;color:#6f7a8c;min-width:86px;text-align:right}' +
      '#lvmRoot .lvmUwF .ic{width:18px;height:18px;flex:none;border-radius:50%;border:2px solid #2b3346}#lvmRoot .lvmUwF.run .ic{border-color:#33d1f0 transparent #33d1f0 transparent;animation:lvmSpin .8s linear infinite}@keyframes lvmSpin{to{transform:rotate(360deg)}}' +
      '#lvmRoot .lvmUwF.ok .ic,#lvmRoot .lvmUwF.done .ic{border:none;background:#2fd18b;position:relative;animation:lvmPopIc .25s ease}#lvmRoot .lvmUwF.ok .ic:after,#lvmRoot .lvmUwF.done .ic:after{content:"";position:absolute;left:6px;top:3px;width:4px;height:8px;border:solid #0b0f17;border-width:0 2px 2px 0;transform:rotate(45deg)}@keyframes lvmPopIc{from{transform:scale(.3)}to{transform:scale(1)}}' +
      '#lvmRoot .lvmUwF.run .st{color:#33d1f0}#lvmRoot .lvmUwF.ok .st,#lvmRoot .lvmUwF.done .st{color:#2fd18b}#lvmRoot .lvmUwF.run:after{content:"";position:absolute;left:0;bottom:0;height:2px;width:40%;background:linear-gradient(90deg,transparent,#33d1f0,transparent);animation:lvmScan 1.1s ease-in-out infinite}@keyframes lvmScan{from{left:-40%}to{left:100%}}' +
      '#lvmRoot .lvmUwP{height:6px;border-radius:4px;background:#1b2230;overflow:hidden;margin:12px 0 4px}#lvmRoot .lvmUwP i{display:block;height:100%;border-radius:4px;background:linear-gradient(90deg,#0a6e8a,#33d1f0);transition:width .5s ease;background-size:200% 100%;animation:lvmBar 1.4s linear infinite}@keyframes lvmBar{from{background-position:200% 0}to{background-position:0 0}}' +
      '#lvmRoot .lvmUwM{font-size:12.5px;color:#8a93a6;margin-top:6px;display:flex;align-items:center;gap:8px}#lvmRoot .lvmUwM.ok{color:#2fd18b}#lvmRoot .lvmUwM.bad{color:#ff6b6b}#lvmRoot .lvmUwM .sp{width:14px;height:14px;border-radius:50%;border:2px solid #33d1f0;border-right-color:transparent;animation:lvmSpin .8s linear infinite;flex:none}' +
      '#lvmRoot .lvmUwB{display:flex;gap:8px;justify-content:flex-end;margin-top:16px}#lvmRoot .lvmUwB div{padding:9px 16px;border-radius:10px;font-size:13px;font-weight:700;cursor:pointer;background:#1b2230;color:#cfd6e2}#lvmRoot .lvmUwB div:hover{background:#232c3d}#lvmRoot .lvmUwB .go{background:#00b4d8;color:#04121a}#lvmRoot .lvmUwB .go:hover{background:#33d1f0}' +
      '#lvmRoot .lvmRing{position:relative;width:42px;height:42px;flex:none}#lvmRoot .lvmRing svg{width:42px;height:42px;-webkit-transform:rotate(-90deg);transform:rotate(-90deg)}' +
      '#lvmRoot .lvmRing circle{fill:none;stroke-width:3.5}#lvmRoot .lvmRing .bg{stroke:#232a38}#lvmRoot .lvmRing .fg{stroke:#00b4d8;stroke-linecap:round;stroke-dasharray:100.53;stroke-dashoffset:0}' +
      '@-webkit-keyframes lvmRing{to{stroke-dashoffset:100.53}}@keyframes lvmRing{to{stroke-dashoffset:100.53}}' +
      '#lvmRoot .lvmSrvT .lvmRing b{position:absolute;left:0;top:0;right:0;bottom:4px;display:flex;align-items:center;justify-content:center;font-size:14px;line-height:1}#lvmRoot .lvmSrvT .lvmRing small{position:absolute;left:0;right:0;bottom:7px;text-align:center;font-size:8px;color:#5d6578;line-height:1}' +
      '#lvmRoot .lvmSrvBack{margin-top:8px;padding:7px 9px;border-radius:9px;background:rgba(0,180,216,.1);border:1px solid rgba(0,180,216,.3);color:#33d1f0;font-size:11.5px;cursor:pointer;text-align:center}#lvmRoot .lvmSrvBack:hover{background:rgba(0,180,216,.18)}' +
      '#lvmRoot .lvmChipW{position:relative;flex:none}#lvmRoot .lvmChip.pick{cursor:pointer}#lvmRoot .lvmChip.pick:hover{border-color:rgba(255,255,255,.18)}#lvmRoot .lvmChip.pick.view{border-color:rgba(0,180,216,.55);background:rgba(0,180,216,.08)}#lvmRoot .lvmChip .cv{display:flex;color:#5d6578}#lvmRoot .lvmChip .cv svg{width:13px;height:13px}#lvmRoot .lvmChip>svg{width:14px;height:14px;color:#8a93a6}' +
      '#lvmRoot .lvmChipW .lvmMenu{left:0;right:auto;width:300px;max-height:420px;overflow-y:auto}#lvmRoot .lvmChipW.open .lvmMenu{display:block;animation:lvmMenuIn .15s ease}' +
      '#lvmRoot .lvmSH{padding:6px 8px 8px;font-size:11px;color:#6f7a8c;text-transform:uppercase;letter-spacing:.4px}#lvmRoot .lvmSE{padding:12px 10px;font-size:12px;color:#6f7a8c}' +
      '#lvmRoot .lvmSI{display:flex;align-items:center;gap:10px;padding:7px 8px;border-radius:10px;cursor:pointer;color:#cfd6e2}#lvmRoot .lvmSI:hover{background:#1b2230}#lvmRoot .lvmSI.on{background:rgba(0,180,216,.1)}' +
      '#lvmRoot .lvmSI .lvmSrvNo{width:30px;height:30px;font-size:12px}#lvmRoot .lvmSI .tx{flex:1;min-width:0}#lvmRoot .lvmSI b{display:block;font-size:13px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}#lvmRoot .lvmSI b i{font-style:normal;color:#5d6578;font-weight:600}' +
      '#lvmRoot .lvmSI small{display:block;font-size:11px;color:#6f7a8c}#lvmRoot .lvmSI em{font-style:normal;font-size:10px;padding:2px 6px;border-radius:6px;background:rgba(47,209,139,.12);color:#2fd18b;white-space:nowrap}#lvmRoot .lvmSI .ck{color:#33d1f0;font-weight:800}' +
      '.lvmNav{display:flex;align-items:center;gap:11px;padding:10px 12px;border-radius:11px;color:#8a93a6;font-size:14px;cursor:pointer;position:relative;transition:background .12s,color .12s}' +
      '#lvmRoot .lvmNav i{display:flex;align-items:center;justify-content:center}#lvmRoot .lvmNav span{flex:1}' +
      '#lvmRoot .lvmBadge{font-style:normal;min-width:22px;padding:1px 7px;border-radius:999px;background:#1f9d6b;color:#eafff5;font-size:11px;font-weight:800;text-align:center}' +
      '.lvmNav i{font-style:normal;font-size:17px;width:22px;text-align:center}.lvmNav:hover{background:#161a23;color:#eef1f6}' +
      '.lvmNav.on{background:rgba(255,210,63,.12);color:#ffd23f;font-weight:700}' +
      '#lvmRoot .lvmCats{flex:1 1 auto;min-height:0;overflow-y:auto;display:flex;flex-direction:column;gap:2px;margin:0 -4px 8px;padding:0 4px}' +
      '#lvmRoot .lvmCats::-webkit-scrollbar{width:4px}#lvmRoot .lvmCats::-webkit-scrollbar-thumb{background:#262d3d;border-radius:4px}' +
      '#lvmRoot .lvmNav.sub{padding:6px 10px 6px 12px;font-size:13px;gap:10px;margin-left:14px}#lvmRoot .lvmNav.sub svg{width:16px;height:16px}' +
      '#lvmRoot .lvmCats{border-left:1px solid #1f2636;margin-left:16px !important;padding-left:3px !important;margin-right:-6px !important}#lvmRoot .lvmNav.sub span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}#lvmRoot .lvmNav.sub{gap:8px !important;padding-left:9px !important}#lvmRoot .lvmCats .lvmNav.sub{margin-left:0}' +
      '#lvmRoot .lvmCats.shut{display:none}#lvmRoot .lvmSideGap{height:10px;flex:none}' +
      '#lvmRoot .lvmCaret2{display:flex;align-items:center;justify-content:center;width:22px;height:22px;margin:-4px -6px -4px 0;border-radius:6px;color:#5d6578;transition:transform .15s,background .12s}' +
      '#lvmRoot .lvmCaret2:hover{background:#1d2432;color:#eef1f6}#lvmRoot .lvmNav.par:not(.open) .lvmCaret2{transform:rotate(-90deg)}' +
      '#lvmRoot .lvmBadge.n{background:#1a2030;color:#8a93a6;font-weight:700}#lvmRoot .lvmNav.on .lvmBadge.n{background:rgba(255,210,63,.18);color:#ffd23f}' +
      '#lvmRoot .lvmNav.zero{opacity:.45}' +
      '.lvmNav.on:before{content:"";position:absolute;left:0;top:22%;bottom:22%;width:3px;border-radius:3px;background:#ffd23f;box-shadow:0 0 10px #ffd23f}' +
      '#lvmRoot .lvmSide,#lvmRoot .lvmTop .lvmBrand{transition:width .18s ease,padding .18s ease}#lvmRoot .lvmSideTg{display:flex;align-items:center;gap:11px;padding:7px 12px;border-radius:11px;color:#5d6578;font-size:12px;cursor:pointer;flex:none;white-space:nowrap;overflow:hidden}#lvmRoot .lvmSideTg:hover{background:#161a23;color:#eef1f6}#lvmRoot .lvmSideTg i{display:flex;align-items:center;justify-content:center;width:22px;flex:none;font-style:normal;transform:rotate(90deg);transition:transform .18s}#lvmRoot .lvmSideTg span{flex:1;min-width:0;overflow:hidden;text-overflow:ellipsis}#lvmRoot .lvmPanel.mini .lvmSideTg{justify-content:center;padding:7px 0;gap:0}#lvmRoot .lvmPanel.mini .lvmSideTg i{transform:rotate(-90deg)}#lvmRoot .lvmPanel.mini .lvmSideTg span{display:none}#lvmRoot .lvmPanel.mini .lvmSide{width:60px;padding:14px 5px}#lvmRoot .lvmPanel.mini .lvmTop .lvmBrand{width:60px;padding:0 9px;overflow:hidden}#lvmRoot .lvmPanel.mini .lvmTop .lvmBrand>div{display:none}#lvmRoot .lvmPanel.mini .lvmTop .lvmSearch{max-width:none}#lvmRoot .lvmPanel.mini .lvmSideH{display:none}#lvmRoot .lvmPanel.mini .lvmSideGap{height:6px}#lvmRoot .lvmPanel.mini .lvmNav{justify-content:center;padding:10px 0;gap:0}#lvmRoot .lvmPanel.mini .lvmNav span,#lvmRoot .lvmPanel.mini .lvmCaret2{display:none}#lvmRoot .lvmPanel.mini .lvmNav.sub{margin-left:0 !important;padding:7px 0 !important;gap:0 !important}#lvmRoot .lvmPanel.mini .lvmCats{margin:0 0 8px !important;padding:0 !important;border-left:0 !important}#lvmRoot .lvmPanel.mini .lvmCats.shut{display:flex}#lvmRoot .lvmPanel.mini .lvmBadge{position:absolute;top:5px;right:7px;min-width:0;width:8px;height:8px;padding:0;font-size:0;line-height:0;border-radius:50%}#lvmRoot .lvmPanel.mini .lvmNav.zero .lvmBadge{display:none}#lvmRoot .lvmPanel.mini .lvmSrvC{padding:5px 2px}#lvmRoot .lvmPanel.mini .lvmSrvH{justify-content:center;margin-bottom:6px}#lvmRoot .lvmPanel.mini .lvmSrvH>div,#lvmRoot .lvmPanel.mini .lvmSrvT>div,#lvmRoot .lvmPanel.mini .lvmSrvL,#lvmRoot .lvmPanel.mini .lvmSrvBack{display:none}#lvmRoot .lvmPanel.mini .lvmSrvT{justify-content:center;padding:3px 0;margin-bottom:0;background:none}' + // 
      '.lvmMain{flex:1;min-width:0;min-height:0;display:flex;flex-direction:column}' +
      '.lvmMkt{flex:1;min-height:0;display:flex;flex-direction:column}' +
      '#lvmRoot .lvmList{min-height:0;align-content:stretch}' +
      '#lvmRoot .lvqImg{flex:1;min-height:88px;height:auto}' +
      /* home */
      '.lvmHome{flex:1;overflow:auto;padding:22px 26px}' +
      '#lvmRoot .lvpPage{flex:1;min-height:0;display:flex;flex-direction:column;padding:22px 26px;gap:14px}' +
      '#lvmRoot .lvpHead{display:flex;align-items:center;gap:14px;flex-wrap:wrap}#lvmRoot .lvpHeadText{flex:1;min-width:180px}#lvmRoot .lvpEyebrow{color:#00b4d8;font-size:11px;letter-spacing:.13em;font-weight:800}#lvmRoot .lvpTitle{font-size:25px;line-height:1.2;margin:5px 0;color:#f4f6fa}#lvmRoot .lvpSub{font-size:12px;color:#939db0}' +
      '#lvmRoot .lvpRefresh,#lvmRoot .lvpTab,#lvmRoot .lvpPageBtn{border:1px solid #30384a;background:#171c28;color:#d5dbe5;border-radius:10px;padding:9px 14px;font-size:13px;font-weight:700;cursor:pointer}#lvmRoot .lvpRefresh:hover,#lvmRoot .lvpTab:hover,#lvmRoot .lvpPageBtn:hover{background:#222a39}#lvmRoot .lvpTab.on{border-color:#c9a838;background:rgba(255,210,63,.12);color:#ffd23f}#lvmRoot .lvpPageBtn:disabled{opacity:.35;cursor:default}' +
      '#lvmRoot .lvpTools{display:flex;gap:10px;align-items:center;flex-wrap:wrap}#lvmRoot .lvpTabs{display:flex;gap:6px}#lvmRoot .lvpSearch{flex:1;min-width:190px}#lvmRoot .lvpSearch .lvmIn{box-sizing:border-box;padding:10px 13px}' +
      '#lvmRoot .lvpMeta{color:#929db0;font-size:12px;display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap}#lvmRoot .lvpScroll{flex:1;min-height:0;overflow:auto;padding:2px}#lvmRoot .lvpEmpty{padding:36px;text-align:center;color:#929db0;background:#171c27;border:1px dashed #303849;border-radius:14px}#lvmRoot .lvpPager{color:#929db0;font-size:12px;display:flex;align-items:center;gap:10px}' +
      '#lvmRoot .lvpTable{width:100%;border-collapse:separate;border-spacing:0 7px;table-layout:fixed}#lvmRoot .lvpTable th{text-align:left;font-size:11px;color:#929db0;padding:6px 12px;font-weight:700}#lvmRoot .lvpTable td{background:#1a2230;padding:13px 12px;color:#dce4ef;font-size:13px;border-top:1px solid #2d3849;border-bottom:1px solid #2d3849;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}#lvmRoot .lvpTable td:first-child{border-left:1px solid #2d3849;border-radius:10px 0 0 10px}#lvmRoot .lvpTable td:last-child{border-right:1px solid #2d3849;border-radius:0 10px 10px 0}#lvmRoot .lvpTable .lvpPrice{color:#ffd23f;font-weight:800}#lvmRoot .lvpTable .lvpTime{color:#69d7e8;font-variant-numeric:tabular-nums;font-weight:700}' +
      '#lvmRoot .lvpView{display:flex;gap:5px;padding:4px;border-radius:11px;background:#151a24}#lvmRoot .lvpView .lvpTab{padding:7px 12px;border-color:transparent;background:transparent}#lvmRoot .lvpView .lvpTab.on{background:#293140;border-color:#374255;color:#fff}#lvmRoot .lvpMapLayout{height:100%;min-height:0;display:flex;gap:12px}#lvmRoot .lvpMapViewport{flex:1;min-width:0;overflow:auto;background:#0d1723;border:1px solid #2b3446;border-radius:14px;padding:10px}#lvmRoot .lvpMapImage{position:relative;max-width:none;margin:0 auto;background:#263b4c}#lvmRoot .lvpMapImage img{display:block;width:100%;height:auto}#lvmRoot .lvpMarker{position:absolute;transform:translate(-50%,-50%);width:22px;height:22px;padding:0;border:2px solid #fff;border-radius:50%;background:#00b4d8;color:#07111b;font-weight:900;font-size:10px;cursor:pointer;box-shadow:0 2px 6px #000b}#lvmRoot .lvpMarker.biz{background:#ffd23f}#lvmRoot .lvpMarker.selected{outline:3px solid #ff9d45;z-index:2}#lvmRoot .lvpMapInfo{width:210px;flex:none;background:#171e2a;border:1px solid #2b3446;border-radius:14px;padding:14px;box-sizing:border-box;color:#dce4ef;font-size:12px;line-height:1.7}#lvmRoot .lvpMapInfo b{color:#ffd23f}#lvmRoot .lvpMapFoot{display:flex;gap:8px;align-items:center;justify-content:space-between;color:#929db0;font-size:11px;flex-wrap:wrap}#lvmRoot .lvpZoom{display:flex;gap:5px}#lvmRoot .lvpZoom button{padding:5px 10px}#lvmRoot .lvpMapError{padding:18px;color:#ffd17d}#lvmRoot .lvpMapMissing{color:#ffca75} @media(max-width:900px){#lvmRoot .lvpMapLayout{flex-direction:column}#lvmRoot .lvpMapInfo{width:auto}}' +
      '.lvmRstBar{margin:8px 0;padding:8px 12px;border-radius:10px;background:rgba(255,210,63,.1);border:1px solid rgba(255,210,63,.35);color:#ffd23f;font-size:13px;font-weight:600;line-height:1.4}' +
      '.lvhHello b{display:block;font-size:22px;color:#eef1f6}.lvhHello small{color:#8a93a6;font-size:13px}' +
      '#lvmRoot .lvhGo{display:grid;grid-template-columns:' + '1fr' + ';gap:14px;margin:18px 0 24px}' +
      '.lvhBig{display:flex;align-items:center;gap:16px;padding:20px 22px;border-radius:18px;background:#161a23;border:1px solid rgba(255,255,255,.07);cursor:pointer;transition:transform .15s,border-color .15s,background .15s}' +
      '.lvhBig:hover{transform:translateY(-3px)}.lvhBig i{font-style:normal;font-size:34px}.lvhBig div{flex:1;min-width:0}' +
      '.lvhBig b{display:block;font-size:19px}.lvhBig small{color:#8a93a6;font-size:12.5px}.lvhBig em{font-style:normal;font-size:26px;color:#5d6578}' +
      '.lvhBig.s b{color:#ffd23f}.lvhBig.s:hover{border-color:rgba(255,210,63,.5);background:rgba(255,210,63,.06)}' +
      '.lvhBig.b b{color:#2fd18b}.lvhBig.b:hover{border-color:rgba(47,209,139,.5);background:rgba(47,209,139,.06)}' +
      '#lvmRoot .lvhSec{display:flex;align-items:baseline;gap:10px;margin-bottom:10px}.lvhSec b{font-size:15px;color:#eef1f6}.lvhSec small{color:#5d6578;font-size:12px}' +
      '.lvhRecent{display:grid;grid-template-columns:repeat(5,minmax(0,1fr));gap:10px}' +
      '.lvhItem{display:flex;align-items:center;gap:10px;padding:9px;border-radius:13px;background:#161a23;border:1px solid rgba(255,255,255,.06);cursor:pointer;min-width:0}.lvhItem:hover{border-color:rgba(255,255,255,.16)}' +
      '.lvhItem .lvqIco{width:44px;height:44px;border-radius:11px;flex:none}.lvhItem .lvqIco img{width:38px;height:38px}' +
      '.lvhTx{min-width:0}.lvhTx b{display:block;font-size:12.5px;color:#eef1f6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lvhTx small{color:#5d6578;font-size:11px}' +
      '#lvmRoot .lvhKpis{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px;margin:0 0 24px}' +
      '#lvmRoot .lvhK{padding:13px 15px;border-radius:14px;background:#121620;border:1px solid rgba(255,255,255,.06)}#lvmRoot .lvhK small{display:block;color:#8a93a6;font-size:11.5px;margin-bottom:3px}#lvmRoot .lvhK b{font-size:21px;color:#eef1f6}' +
      '#lvmRoot .lvhSec small.h{margin-left:auto;text-align:right}#lvmRoot .lvhBlk{margin-bottom:24px}' +
      '#lvmRoot .lvhItem .lvhTx small i{font-style:normal;color:#2fd18b;font-weight:700}#lvmRoot .lvhItem .lvhTx small u{text-decoration:none;color:#ffd23f}' +
      '#lvmRoot .lvhTip{margin-top:6px;padding:12px 14px;border-radius:12px;background:#121620;border:1px solid rgba(255,255,255,.05);color:#8a93a6;font-size:12.5px;line-height:1.55}' +
      /* การ์ดเริ่มดึงข้อมูล (ติดตั้งใหม่) + อนิเมชันระหว่างดึง */
      '#lvmRoot .lvhStart{margin:18px 0 24px;padding:30px 24px 26px;border-radius:16px;background:#121620;border:1px solid rgba(0,180,216,.18);display:flex;flex-direction:column;align-items:center;text-align:center;-webkit-animation:lvhIn .35s ease-out both;animation:lvhIn .35s ease-out both}' +
      '#lvmRoot .lvhStart .t{display:block;margin-top:14px;font-size:17px;font-weight:700;color:#eef1f6}#lvmRoot .lvhStart small{display:block;max-width:470px;margin-top:6px;color:#8a93a6;font-size:12.5px;line-height:1.55}' +
      '#lvmRoot .lvhPullBtn{margin-top:16px;padding:10px 22px;border-radius:11px;background:#00b4d8;color:#05222b;font-weight:700;font-size:13.5px;cursor:pointer;border:0;transition:transform .15s,filter .15s}#lvmRoot .lvhPullBtn:hover{-webkit-filter:brightness(1.12);filter:brightness(1.12);transform:translateY(-1px)}' +
      '#lvmRoot .lvhOrb{position:relative;width:66px;height:66px;display:flex;align-items:center;justify-content:center;color:#00b4d8}#lvmRoot .lvhOrb svg{position:relative;width:30px;height:30px}' +
      '#lvmRoot .lvhOrb:before{content:"";position:absolute;left:0;top:0;right:0;bottom:0;border-radius:50%;background:rgba(0,180,216,.1)}' +
      '#lvmRoot .lvhOrb.run:after{content:"";position:absolute;left:-6px;top:-6px;right:-6px;bottom:-6px;border-radius:50%;border:2px solid transparent;border-top-color:#00b4d8;border-right-color:rgba(0,180,216,.35);-webkit-animation:lvhSpin .9s linear infinite;animation:lvhSpin .9s linear infinite}' +
      '#lvmRoot .lvhOrb .p{position:absolute;left:0;top:0;right:0;bottom:0;border-radius:50%;border:2px solid rgba(0,180,216,.55);-webkit-animation:lvhPing 1.4s ease-out infinite;animation:lvhPing 1.4s ease-out infinite}' +
      '#lvmRoot .lvhOrb.run svg{-webkit-animation:lvhBob 1.1s ease-in-out infinite;animation:lvhBob 1.1s ease-in-out infinite}' +
      '#lvmRoot .lvhOrb.ok{color:#2ecc71}#lvmRoot .lvhOrb.ok:before{background:rgba(46,204,113,.13)}#lvmRoot .lvhOrb.ok svg{-webkit-animation:lvhPop .5s cubic-bezier(.2,1.6,.4,1) both;animation:lvhPop .5s cubic-bezier(.2,1.6,.4,1) both}' +
      '#lvmRoot .lvhOrb.err{color:#ff6b6b}#lvmRoot .lvhOrb.err:before{background:rgba(255,107,107,.12)}' +
      '#lvmRoot .lvhBar{width:240px;height:4px;margin-top:16px;border-radius:2px;background:#232a38;overflow:hidden}#lvmRoot .lvhBar i{display:block;width:40%;height:100%;border-radius:2px;background:#00b4d8;-webkit-animation:lvhBar 1.1s ease-in-out infinite;animation:lvhBar 1.1s ease-in-out infinite}' +
      '#lvmRoot .lvhCnt{display:block;margin-top:12px;font-size:32px;font-weight:800;line-height:1;color:#eef1f6;font-variant-numeric:tabular-nums}#lvmRoot .lvhCnt em{font-style:normal;font-size:14px;font-weight:600;color:#8a93a6;margin-left:6px}' +
      '@-webkit-keyframes lvhSpin{to{-webkit-transform:rotate(360deg)}}@keyframes lvhSpin{to{transform:rotate(360deg)}}' +
      '@-webkit-keyframes lvhPing{from{-webkit-transform:scale(1);opacity:.8}to{-webkit-transform:scale(1.7);opacity:0}}@keyframes lvhPing{from{transform:scale(1);opacity:.8}to{transform:scale(1.7);opacity:0}}' +
      '@-webkit-keyframes lvhBob{0%,100%{-webkit-transform:translateY(-2px)}50%{-webkit-transform:translateY(3px)}}@keyframes lvhBob{0%,100%{transform:translateY(-2px)}50%{transform:translateY(3px)}}' +
      '@-webkit-keyframes lvhBar{from{-webkit-transform:translateX(-100%)}to{-webkit-transform:translateX(250%)}}@keyframes lvhBar{from{transform:translateX(-100%)}to{transform:translateX(250%)}}' +
      '@-webkit-keyframes lvhPop{from{-webkit-transform:scale(.3);opacity:0}to{-webkit-transform:none;opacity:1}}@keyframes lvhPop{from{transform:scale(.3);opacity:0}to{transform:none;opacity:1}}' +
      '@-webkit-keyframes lvhIn{from{opacity:0;-webkit-transform:translateY(6px)}to{opacity:1;-webkit-transform:none}}@keyframes lvhIn{from{opacity:0;transform:translateY(6px)}to{opacity:1;transform:none}}' +
      /* วงนับถอยหลัง: กดเพื่อดึงตอนนี้ / หมุนระหว่างดึง */
      '#lvmRoot .lvmRing{cursor:pointer}#lvmRoot .lvmRing:hover .bg{stroke:#2c3546}#lvmRoot .lvmRing.busy svg{-webkit-animation:lvhSpinR 1s linear infinite;animation:lvhSpinR 1s linear infinite}#lvmRoot .lvmRing.busy .fg{-webkit-animation:none;animation:none;stroke-dasharray:24 77}' +
      '@-webkit-keyframes lvhSpinR{from{-webkit-transform:rotate(-90deg)}to{-webkit-transform:rotate(270deg)}}@keyframes lvhSpinR{from{transform:rotate(-90deg)}to{transform:rotate(270deg)}}' +
      /* price history chart */
      '.lvdSvg{display:block;width:100%;height:auto}' +
      '.lvdSum{display:flex;flex-wrap:wrap;gap:6px 18px;padding:8px 6px 2px;font-size:12px;color:#8a93a6}.lvdSum b{color:#eef1f6;font-variant-numeric:tabular-nums}.lvdSum i{font-style:normal;color:#5d6578}' +
      '#lvmRoot .lvdLeg{margin-left:auto}#lvmRoot .lvdLeg em{display:inline-block;width:16px;border-top:2px solid;vertical-align:middle;margin:0 5px 0 8px}.lvdLeg em.dash{border-top-style:dashed;opacity:.6}' +
      /* detail = dashboard เต็มพื้นที่: ซ้าย กราฟ+ร้าน / ขวา ข้อมูลไอเทม */
      '#lvmRoot .lvmDetail{display:flex;flex-direction:column;overflow:hidden;padding:12px 16px 14px}' +
      '#lvmRoot .lvdTop{flex:none;margin-bottom:12px;padding-bottom:12px}' +
      '#lvmRoot .lvdKpis{margin-left:auto;display:flex;gap:8px;flex:none}' +
      '.lvdKpi{min-width:112px;padding:7px 12px;border-radius:11px;background:#121620;border:1px solid rgba(255,255,255,.06)}' +
      '.lvdKpi small{display:block;font-size:10.5px;color:#5d6578}.lvdKpi b{display:block;font-size:14.5px;color:#eef1f6;font-variant-numeric:tabular-nums;white-space:nowrap}' +
      '.lvdKpi b.s{color:#ffd23f}.lvdKpi b.b{color:#2fd18b}' +
      '.lvdGrid{flex:1;min-height:0;display:flex;gap:14px}' +
      '.lvdLeft{flex:1;min-width:0;min-height:0;display:flex;flex-direction:column;gap:12px}' +
      '.lvdCol{background:#121620;border:1px solid rgba(255,255,255,.06);border-radius:14px;padding:10px;min-height:0}' +
      '#lvmRoot .lvdHist{flex:1.25;display:flex;flex-direction:column;min-height:190px}' +
      '#lvmRoot .lvdShops{flex:1;overflow:auto;min-height:120px}' +
      '.lvdChart{flex:1;min-height:120px;position:relative;overflow:hidden}' +
      '#lvmRoot .lvdHist{flex:2.2 1 0;min-height:290px;overflow-y:auto}#lvmRoot .lvdShops{flex:1 1 0;min-height:90px}#lvmRoot .lvdLeft{overflow-y:auto}#lvmRoot .lvdChart{flex:1 1 auto;min-height:110px}' +   // 
      '#lvmRoot .lvdChips{display:flex;flex-wrap:wrap;gap:6px;align-items:center;padding:8px 6px 2px}#lvmRoot .lvdChip{display:inline-flex;align-items:center;gap:6px;padding:3px 9px;border-radius:999px;border:1px solid var(--c);background:rgba(255,255,255,.04);color:#cfd6e2;font-size:12px;cursor:pointer;user-select:none}#lvmRoot .lvdChip i{width:8px;height:8px;border-radius:50%;background:var(--c)}#lvmRoot .lvdChip b{color:#eef1f6;font-weight:700}#lvmRoot .lvdChip.off{opacity:.38;border-style:dashed}#lvmRoot .lvdScale{margin-left:auto;font-size:10.5px;color:#5d6578;border:1px solid rgba(255,255,255,.12);border-radius:6px;padding:1px 6px}' +   // 
      '#lvmRoot .lvdInfo{width:330px;flex:none;overflow:auto;padding:12px 14px}' +
      '.lviKind{display:inline-block;padding:3px 9px;border-radius:8px;background:rgba(255,255,255,.06);font-size:11.5px;color:#cfd6e2;margin-bottom:8px}' +
      '.lviCnt{display:flex;align-items:baseline;justify-content:space-between;padding:9px 11px;border-radius:11px;background:rgba(56,140,255,.08);border:1px solid rgba(56,140,255,.22);margin-bottom:10px;font-size:12px;color:#8a93a6}' +
      '.lviCnt b{font-size:16px;color:#7fb4ff;font-variant-numeric:tabular-nums}' +
      '.lviH{font-size:11.5px;font-weight:800;color:#8a93a6;text-transform:uppercase;letter-spacing:.04em;margin:10px 0 6px}' +
      '.lviBon{display:flex;gap:8px;align-items:flex-start;padding:7px 10px;border-radius:9px;background:rgba(255,210,63,.07);margin-bottom:5px;font-size:12.5px;color:#ffe27a;line-height:1.35}' +
      '.lviBon:before{content:"+";font-weight:900;color:#ffd23f}' +
      '.lviUp{font-size:12px;color:#aeb6c6;padding:2px 0 2px 12px;position:relative;line-height:1.4}.lviUp:before{content:"";position:absolute;left:2px;top:8px;width:4px;height:4px;border-radius:2px;background:#5d6578}' +
      '.lviTx{font-size:12px;color:#aeb6c6;line-height:1.5;margin-bottom:6px}' +
      '.lviOk{margin-top:8px;font-size:12px;color:#2fd18b}' +
      '.lviRich{white-space:pre-wrap;word-break:break-word;font-size:12px;line-height:1.5;color:#cfd6e2;margin-bottom:8px}.lviRich .lviEm{font-style:normal;font-weight:500;display:inline-block;line-height:1;vertical-align:-.12em}' + // 
      '#lvmRoot .lviKind{margin-bottom:8px}#lvmRoot .lviCnt{margin-bottom:6px}#lvmRoot .lviH{margin:14px 0 7px}#lvmRoot .lviBon{margin-bottom:5px}#lvmRoot .lviTx{margin-bottom:7px}#lvmRoot .lviOk{margin-top:10px}' +
      '#lvmRoot .lvdInfo::-webkit-scrollbar,#lvmRoot .lvdShops::-webkit-scrollbar{width:6px}#lvmRoot .lvdInfo::-webkit-scrollbar-track,#lvmRoot .lvdShops::-webkit-scrollbar-track{background:transparent}' +
      '#lvmRoot .lvdInfo::-webkit-scrollbar-thumb,#lvmRoot .lvdShops::-webkit-scrollbar-thumb{background:#2a3242;border-radius:3px}' +
      '#lvmRoot .lvdHead.lv,#lvmRoot .lvdRow.lv{grid-template-columns:minmax(0,1fr) 70px 120px 52px 96px}#lvmRoot .lv>*:nth-child(2){text-align:center}' +
      '#lvmRoot .lvdRow{cursor:pointer;transition:background .12s}#lvmRoot .lvdRow:hover{background:rgba(255,255,255,.07)}' +
      '#lvmRoot .lvdRow.stale{opacity:.45}#lvmRoot .lvdRow.stale:hover{opacity:.85}' +
      '#lvmRoot .lvdRow.pick{background:rgba(56,140,255,.12);box-shadow:inset 0 0 0 1px rgba(56,140,255,.55)}' +
      '#lvmRoot .lvdRow.curlv{background:rgba(255,255,255,.035)}' +
      '#lvmRoot .lvdLvls{display:flex;flex-wrap:wrap;gap:6px;padding:0 6px 8px;flex:none}' +
      '#lvmRoot .lvdLvc{flex:1 1 130px;min-width:0;padding:6px 9px;border-radius:8px;background:rgba(255,255,255,.04);border:1px solid rgba(255,255,255,.08);cursor:pointer;display:flex;flex-wrap:wrap;align-items:center;gap:4px 8px}' +
      '#lvmRoot .lvdLvc:hover{background:rgba(255,255,255,.08)}' +
      '#lvmRoot .lvdLvc.on{border-color:rgba(56,140,255,.7);background:rgba(56,140,255,.13)}' +
      '#lvmRoot .lvdLvc b{font-size:14px;font-weight:800}#lvmRoot .lvdLvc b.s{color:#ffd23f}#lvmRoot .lvdLvc b.b{color:#2fd18b}' +
      '#lvmRoot .lvdLvc small{flex-basis:100%;font-size:11px;color:#8a93a6}' +
      '.lvdLv{display:inline-block;min-width:38px;padding:2px 7px;border-radius:7px;font-style:normal;font-size:11.5px;font-weight:800;background:rgba(255,255,255,.06);color:#8a93a6}' +
      '.lvdLv.e{background:rgba(185,120,255,.16);color:#c79bff}.lvdLv.t{background:rgba(255,170,60,.16);color:#ffb54a}.lvdLv.z{color:#aeb6c6}' +
      '#lvmRoot .lvdSub{font-size:11.5px;font-weight:800;color:#8a93a6;padding:12px 10px 6px;border-top:1px solid #1d2432;margin-top:6px}.lvdSub i{font-style:normal;color:#5d6578;margin-left:4px}' +
      '#lvmRoot .lviPiece{padding:10px 11px;border-radius:12px;background:rgba(56,140,255,.07);border:1px solid rgba(56,140,255,.25);margin-bottom:12px}' +
      '.lviPh{font-size:11.5px;color:#8a93a6;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lviPh b{color:#eef1f6}' +
      '#lvmRoot .lviPg{display:grid;grid-template-columns:1fr 1fr;gap:8px 10px;margin-top:8px}' +
      '.lviPg small{display:block;font-size:10.5px;color:#5d6578}.lviPg b{font-size:13.5px;color:#eef1f6;font-variant-numeric:tabular-nums}' +
      '.lviPg b.lv{font-size:17px;color:#c79bff}.lviPg b.s{color:#ffd23f}.lviPg b.b{color:#2fd18b}' +
      '.lviNone{color:#5d6578;font-size:12.5px;line-height:1.55;text-align:center;padding:30px 10px}.lviNone i{display:block;font-style:normal;font-size:30px;margin-bottom:8px;opacity:.6}' +
      '.lvdCap{font-size:13.5px;font-weight:800;padding:4px 6px 10px}.lvdCap.s{color:#ffd23f}.lvdCap.b{color:#2fd18b}.lvdCap i{font-style:normal;color:#8a93a6;font-weight:600;margin-left:4px}' +
      '.lvdHead,.lvdRow{display:grid;grid-template-columns:minmax(0,1fr) 120px 52px 96px;gap:8px;align-items:center;padding:7px 10px}' +
      '.lvdHead{font-size:11px;color:#5d6578}.lvdHead span:nth-child(n+2),.lvdRow>*:nth-child(n+2){text-align:right}' +
      '.lvdRow{border-radius:10px;background:rgba(255,255,255,.03);margin-bottom:5px;font-size:12.5px;color:#cfd6e2}' +
      '.lvdRow .sh.go{display:flex;align-items:center;gap:6px}.lvdRow .sh.go .shn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;min-width:36px}.lvdRow .lvdGo{flex:none;font-style:normal;display:inline-flex;align-items:center;justify-content:center;width:22px;height:22px;padding:0;border-radius:7px;background:rgba(0,180,216,.16);color:#4fd4ee;cursor:pointer}.lvdRow .lvdGo svg{width:14px;height:14px}.lvdRow .lvdGo:hover{background:rgba(0,180,216,.34);color:#fff}' +
      '.lvdRow .sh{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.lvdRow b{font-variant-numeric:tabular-nums;color:#eef1f6}' +
      '.lvdRow b.s{color:#ffd23f}.lvdRow b.b{color:#2fd18b}.lvdRow .m{color:#8a93a6;font-size:11.5px}' +
      '.lvdRow.best.s{box-shadow:inset 0 0 0 1px rgba(255,210,63,.35)}.lvdRow.best.b{box-shadow:inset 0 0 0 1px rgba(47,209,139,.35)}' +
      '.lvdEmpty{color:#5d6578;font-size:12.5px;text-align:center;padding:22px 0}' +
      '#lvmRoot .lvmSI.old{opacity:.5}#lvmRoot .lvmSI.old:hover{opacity:.85}#lvmRoot .lvsBar{flex:none}#lvmRoot .lvsBody{flex:1;min-height:0;overflow-y:auto}#lvmRoot .lvsTop{display:flex;align-items:center;gap:12px;margin-bottom:10px;color:#eef1f6}#lvmRoot .lvsTop small{color:#5d6578;font-size:12px}' +
      '#lvmRoot .lvsGrid{display:grid;grid-template-columns:repeat(auto-fill,minmax(180px,1fr));gap:12px;align-content:start;grid-auto-rows:max-content;padding:4px 2px 14px}' +
      '#lvmRoot .lvsTabs{display:flex;gap:8px;margin:2px 0 12px}#lvmRoot .lvsTab{padding:8px 16px;border-radius:11px;background:#161a23;border:1px solid rgba(255,255,255,.07);color:#aab2c2;font-size:13px;font-weight:800;cursor:pointer}#lvmRoot .lvsTab em{font-style:normal;margin-left:6px;color:#5d6578;font-size:12px}#lvmRoot .lvsTab.on{color:#fff}#lvmRoot .lvsTab.s.on{background:rgba(240,193,75,.14);border-color:rgba(240,193,75,.55);color:#f0c14b}#lvmRoot .lvsTab.b.on{background:rgba(55,200,113,.14);border-color:rgba(55,200,113,.55);color:#37c871}#lvmRoot .lvsSec{margin:12px 2px 6px;font-size:13px;font-weight:800;color:#e9edf5}#lvmRoot .lvsSec em{font-style:normal;color:#5d6578;font-size:12px;margin-left:4px}' +
      '#lvmRoot .lvsC{min-height:150px}#lvmRoot .lvsIcs{display:flex;justify-content:center;align-items:center;padding:14px 10px 4px;min-height:74px}#lvmRoot .lvsShopIco{width:58px;height:58px;border-radius:16px;display:flex;align-items:center;justify-content:center;color:#f0c14b;background:linear-gradient(145deg,#2a2f3d,#1a1e29);border:1px solid rgba(240,193,75,.35);box-shadow:0 4px 12px rgba(0,0,0,.35)}' +
      '.lvqTag{flex:none;padding:6px 12px;border-radius:11px;font-size:12.5px;font-weight:800}' +
      '.lvqTag.lvqBuy{background:linear-gradient(135deg,#ffd23f,#ffab1f);color:#151515}' +
      '.lvqTag.lvqSell{background:rgba(47,209,139,.15);color:#2fd18b;border:1px solid rgba(47,209,139,.4)}' +
      '.lvmMkt.lvmDet .lvmPager{display:none!important}' +
      '.lvmPager{display:flex;align-items:center;justify-content:center;gap:6px;padding:10px 14px;border-top:1px solid #1d2432;user-select:none}' +
      '#lvmRoot .lvmPg.gap{background:transparent;border-color:transparent;color:#5d6578;cursor:default}' +
      '#lvmRoot .lvmPgInfo{display:inline-block;width:150px;text-align:left}' +
      '.lvmPg{width:38px;min-width:38px;height:34px;padding:0;flex:none;border-radius:10px;background:#161a23;border:1px solid rgba(255,255,255,.07);color:#cfd6e2;font-size:13.5px;font-weight:700;display:flex;align-items:center;justify-content:center;cursor:pointer;transition:background .12s,border-color .12s}' +
      '.lvmPg:hover{background:#1c2130;border-color:rgba(255,255,255,.16)}' +
      '.lvmPg.on{background:linear-gradient(135deg,#ffd23f,#ffab1f);color:#151515;border-color:transparent;cursor:default}' +
      '.lvmPg.off{opacity:.35;cursor:default}.lvmPg.off:hover{background:#161a23;border-color:rgba(255,255,255,.07)}' +
      '.lvmPgGap{color:#5d6578;padding:0 2px}' +
      '.lvmPgInfo{color:#8a93a6;font-size:12px;margin-left:10px}' +
      '.lvmEmpty{grid-column:1/-1;color:#6f7a8c;text-align:center;padding:40px}' +
      '.lvmStat{color:#7b8498;font-size:12px;padding:6px 16px;border-top:1px solid #1d2432}';
  }

  function el(html) { var d = document.createElement('div'); d.innerHTML = html; return d.firstElementChild; }

  var LNAME = { th: 'ไทย', ru: 'Русский', en: 'English' };
  var CODE2 = { th: 'TH', ru: 'RU', en: 'EN' };
  var FLAG = { th: 'th', ru: 'ru', en: 'gb' };
  function flagImg(c) { return '<img class="lvmFlag" src="https://flagcdn.com/40x30/' + FLAG[c] + '.png" onerror="this.style.visibility=\'hidden\'">'; }
  function langDropdown() {
    var opts = '';
    ['th', 'ru', 'en'].forEach(function (c) {
      opts += '<div class="lvmLangOpt' + (S.lang === c ? ' on' : '') + '" data-l="' + c + '">' +
        flagImg(c) + '<b>' + CODE2[c] + '</b><span class="lvmLName">' + LNAME[c] + '</span></div>';
    });
    return '<div class="lvmLangDd">' +
      '<div class="lvmLangCur">' + flagImg(S.lang) + '<b>' + CODE2[S.lang] + '</b><i class="lvmCaret">▾</i></div>' +
      '<div class="lvmLangMenu">' + opts + '</div></div>';
  }

  var T_NOTICE = { left: 'notice_left', banned: 'notice_banned' };
  function loginStepLoad() {   // '1:<เวลา>' = อยู่ขั้นใส่โค้ด ; ค่าเก่า '1' (ไม่มีเวลา) หรือเกิน 600 วิ = กลับขั้น 0
    try {
      var m = String(localStorage.getItem('lvmLoginStep') || '').match(/^1:(\d+)$/);
      return m && Date.now() / 1000 - (+m[1]) < 600 ? 1 : 0;
    } catch (e) { return 0; }
  }
  function renderLogin(root) {
    root.className = '';
    if (S.loginStep == null) S.loginStep = loginStepLoad();   // ขั้นใส่โค้ดจำไว้แค่ 10 นาที (กันเกมรีโหลดระหว่างไปขอโค้ด) ; เกินนั้นเริ่มที่ปุ่ม Discord
    var step = S.loginStep || 0, inner;
    if (step === 0) {
      inner = LOCK_SVG +
        '<div class="lvmLTitle">' + esc(tr('need_login')) + '</div>' +
        '<div class="lvmLSub">' + esc(tr('need_sub')) + '</div>' +
        '<button class="lvmDWhite' + (S.oauthBusy ? ' busy' : '') + '" id="lvmDiscord">' +
          (S.oauthBusy ? '<span class="lvmSpin"></span><span>' + esc(tr('waiting')) + '</span>'
                       : discordSvg('#fff') + '<span>' + esc(tr('login_h')) + '</span>') + '</button>' +
        '<div style="margin-top:10px;font-size:12px;color:#8b93a7;line-height:1.5;text-align:center">' + esc(tr('login_steps')) + '</div>' +
        '<div class="lvmErr" id="lvmErr"></div>' +
        '<div class="lvmOr"><span>' + esc(tr('or')) + '</span></div>' +
        '<div class="lvmHaveKey" id="lvmHaveKey">' + esc(tr('have_key')) + '</div>';
    } else {
      inner = LOCK_SVG +
        '<div class="lvmLTitle">' + esc(tr('code_title')) + '</div>' +
        '<div class="lvmLSub">' + esc(tr('login_t')) + '</div>' +
        '<button class="lvmDWhite" id="lvmOpenDc" style="margin-bottom:12px">' + discordSvg('#fff') + '<span>' + esc(tr('open_dc')) + '</span></button>' +
        '<input id="lvmCode" class="lvmIn" placeholder="' + esc(tr('code_ph')) + '" autocomplete="off">' +
        '<button id="lvmGo" class="lvmGo">' + esc(tr('connect')) + '</button>' +
        '<div class="lvmErr" id="lvmErr"></div>' +
        '<div class="lvmBack" id="lvmBack">‹ ' + esc(tr('back')) + '</div>';
    }
    root.innerHTML = '<div class="lvmCard">' +
      '<div class="lvmLHead"><img src="' + LOGO + '" alt=""><div class="lvmLBrand"><b>Lavka<span>Market</span></b><small>' + esc(tr('brand_sub')) + '</small></div>' +
        '<div class="lvmLoginLang">' + langDropdown() + '</div></div>' +
      '<div class="lvmLogin2">' + inner + '</div>' +
      '<div class="lvmConsent"><svg viewBox="0 0 24 24" width="15" height="15" fill="none" stroke="#3ccf8e" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 3l7 3v5c0 4.5-3 8.3-7 10-4-1.7-7-5.5-7-10V6z"/><path d="M9 12l2 2 4-4"/></svg><span>' + esc(tr('consent')) + '</span></div>' +
    '</div>';
    if (step === 0) {
      root.querySelector('#lvmDiscord').onclick = function () {
        if (this.classList.contains('busy') || S.oauthBusy) return;   // กำลังล็อกอินอยู่ ไม่เริ่มซ้ำ
        S.oauthBusy = true;
        this.classList.add('busy');
        this.innerHTML = '<span class="lvmSpin"></span><span>' + esc(tr('waiting')) + '</span>';
        var e = document.getElementById('lvmErr'); if (e) e.textContent = '';
        send('lvm|oauth');   // ล็อกอินด้วย Discord จริง (Lua เปิดเบราว์เซอร์ + วนเช็กผล)
        setTimeout(function () { var b = document.getElementById('lvmDiscord'); if (b && S.oauthBusy && !document.getElementById('lvmWebBtn')) { var a = document.createElement('a'); a.id = 'lvmWebBtn'; a.href = '#'; a.textContent = tr('open_web'); a.style.cssText = 'display:block;margin-top:10px;font-size:13px;color:#00b4d8;text-align:center;cursor:pointer'; a.onclick = function (ev) { ev.preventDefault(); send('lvm|oauthweb'); }; b.parentNode.insertBefore(a, b.nextSibling); } }, 6000);
        setTimeout(function () { var h = document.getElementById('lvmHaveKey'); if (h && S.oauthBusy) { h.style.color = '#00b4d8'; h.style.fontWeight = '700'; h.textContent = tr('use_code'); } }, 30000);
      };
      var nt = S.profile && S.profile.notice, ne = document.getElementById('lvmErr');
      if (nt && ne && T_NOTICE[nt]) ne.textContent = tr(T_NOTICE[nt]);   // เหตุผลที่ถูกเด้งออก (ออกจากเซิร์ฟ / ถูกระงับ)
      root.querySelector('#lvmHaveKey').onclick = function () { send('lvm|oauthcancel'); S.oauthBusy = false; S.loginStep = 1; try { localStorage.setItem('lvmLoginStep', '1:' + Math.floor(Date.now() / 1000)); } catch (e) {} renderLogin(root); };
    } else {
      root.querySelector('#lvmGo').onclick = function () {
        var v = (root.querySelector('#lvmCode').value || '').trim(); if (!v) return;
        this.textContent = tr('checking'); send('lvm|connect:' + v);
      };
      root.querySelector('#lvmBack').onclick = function () { S.loginStep = 0; try { localStorage.setItem('lvmLoginStep', '0'); } catch (e) {} renderLogin(root); };
      root.querySelector('#lvmOpenDc').onclick = function () { send('lvm|discord'); };   // เปิดลิงก์เชิญ Discord ของเรา
      var inp = root.querySelector('#lvmCode'); if (inp) setTimeout(function () { try { inp.focus(); } catch (e) {} }, 30);
    }
    bindLangs(root);
  }

  function avatarHtml(p) {
    var avatar = p && p.avatar ? '<img class="lvmAv" src="' + esc(p.avatar) + '" onerror="this.style.visibility=\'hidden\'">' : '<div class="lvmAv"></div>';
    return '<span class="lvmAvatarWrap">' + avatar + '</span>';
  }


  function renderMarket(root) {
    root.className = '';
    S.oauthBusy = false;
    var p = S.profile || {};
    var tab = S.tab || 'home';
    function navItem(id, ico, key, m, badge, cat) {
      var on = tab === id && (!cat || cat === S.cat);
      return '<div class="lvmNav' + (on ? ' on' : '') + '" data-tab="' + id + '"' + (m ? ' data-m="' + m + '"' : '') + (cat ? ' data-cat="' + cat + '"' : '') + '><i>' + icon(ico) + '</i><span>' + esc(tr(key)) + '</span>' +
        (badge ? '<em class="lvmBadge" id="' + badge + '">0</em>' : '') + '</div>';
    }
    root.innerHTML = '<div class="lvmPanel' + (NOTIF_ON ? ' nt' : '') + (NOTIF_ON && S.inboxOpen ? ' quiet' : '') + panelExtraCls() + '">' +
      '<div class="lvmTop">' +
        '<div class="lvmBrand"><img src="' + LOGO + '" alt=""><div><b>Lavka<span>Market</span></b><small>' + esc(tr('brand_sub')) + '</small></div></div>' +
        '<div class="lvmSearch"><input id="lvmSearch" class="lvmIn" placeholder="' + esc(tr('search')) + '" autocomplete="off"></div>' +
        '<div class="lvmChipW" id="lvmChipW"><div class="lvmChips" id="lvmChips">' + chipsHtml() + '</div><div class="lvmMenu" id="lvmSrvMenu"></div></div>' +
        langDropdown() +
        (NOTIF_ON ? bellHtml() : '') +
        '<div class="lvmAcc" id="lvmAcc"><div class="lvmProf" id="lvmProf">' + avatarHtml(p) + (ERRDOT_ON ? '<i class="lvmErrDot' + (errUnseen() ? ' on' : '') + '" id="lvmErrDot"></i>' : '') + '<span>' + esc(p.name || '') + '</span>' +
          '<i class="lvmBurger' + (newerInfo() ? ' hasNew' : '') + '">' + icon(NOTIF_ON ? 'caret' : 'menu') + '</i></div><div class="lvmMenu" id="lvmMenu"></div></div>' +
        '<div class="lvmX" id="lvmClose">✕</div>' +
      '</div>' +
      '<div class="lvmBody">' +
        '<div class="lvmSide">' +
          '<div class="lvmSideH">' + esc(tr('sec_main')) + '</div>' + navItem('home', 'home', 'tab_home') +
          '<div class="lvmSideGap"></div>' + (DEV_PAGES ? navItem('property', 'home', 'prop') + navItem('shops', 'cart', 'nav_shops') : '') + (CARS_ON ? navItem('cars', 'car', 'nav_cars') : '') +
          '<div class="lvmNav par' + (tab === 'market' && S.cat === 'all' ? ' on' : '') + (S.catOpen ? ' open' : '') + '" data-tab="market" data-m="buy" data-cat="all" id="lvmCatPar"><i>' + icon('cart') + '</i><span>' + esc(tr('sec_market')) + '</span>' +
            '<em class="lvmBadge" id="lvmBadgeS">0</em><b class="lvmCaret2" id="lvmCatTog">' + icon('caret') + '</b></div>' +
          '<div class="lvmCats' + (S.catOpen ? '' : ' shut') + '" id="lvmCats">' + catNavs() + '</div>' +
          '<div class="lvmSideF" id="lvmSrv">' + srvHtml() + '</div>' +
        '</div>' +
        '<div class="lvmMain">' +
          '<div class="lvmHome" id="lvmHome"' + (tab === 'home' ? '' : ' style="display:none"') + '></div>' +
          (DEV_PAGES ? '<div class="lvpPage" id="lvmProperty"' + (tab === 'property' ? '' : ' style="display:none"') + '></div>' : '') +
          (DEV_PAGES ? '<div class="lvpPage" id="lvmShops"' + (tab === 'shops' ? '' : ' style="display:none"') + '></div>' : '') +
          (CARS_ON ? '<div class="lvpPage" id="lvmCars"' + (tab === 'cars' ? '' : ' style="display:none"') + '></div>' : '') +
          '<div class="lvmMkt" id="lvmMkt"' + (tab === 'market' ? '' : ' style="display:none"') + '>' +
            '<div id="lvmRstBar">' + rstBar() + '</div>' +
            '<div class="lvmSort" id="lvmSort"></div>' +
            '<div class="lvmList" id="lvmList"></div>' +
            '<div class="lvmDetail" id="lvmDetail" style="display:none"></div>' +
            '<div class="lvmPager" id="lvmPager"></div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="lvmStat" id="lvmStat">' + esc(S.status) + '</div>' +
      '<div id="lvmUw"></div>' +
    '</div>';
    if (SIDEMINI_ON) sideMiniInit(root); // 
    var tg = root.querySelector('#lvmCatTog');
    if (tg) tg.onmousedown = function () { window.__lvmTogHit = true; };
    var navs = root.querySelectorAll('.lvmNav');
    for (var ni = 0; ni < navs.length; ni++) navs[ni].onclick = function () {
      var c = this.getAttribute('data-cat');
      if (this.id === 'lvmCatPar') {
        // ลูกศร = พับ/กางอย่างเดียว; กดหัวข้อตอนอยู่หน้า "ทั้งหมด" แล้ว = พับ/กาง, ไม่งั้นไปหน้าทั้งหมด + กางให้เห็นหมวด
        var onAll = S.tab === 'market' && S.cat === 'all' && !S.detail;
        if (window.__lvmTogHit || onAll) { setCatOpen(!S.catOpen); window.__lvmTogHit = false; if (onAll || !S.catOpen) return; }
        else if (!S.catOpen) setCatOpen(true);
      }
      if (c && S.detail) closeDetail();
      if (c && c !== S.cat) { S.cat = c; S.page = 0; try { localStorage.setItem('lvmCat', c); } catch (e) {} paintList(); }
      setTab(this.getAttribute('data-tab'));
    };
    root.querySelector('#lvmHome').onclick = function (e) {
      if (e.target.closest && e.target.closest('[data-pull]')) { startPull(); return; }
      var go = e.target.closest && e.target.closest('[data-go]');
      if (go) { setTab('market'); return; }
      var it = e.target.closest && e.target.closest('[data-v]');
      if (it) { setTab('market'); openDetail(it.getAttribute('data-v')); }
    };
    root.querySelector('#lvmClose').onclick = function () { send('lvm|close'); hide(); };
    root.querySelector('#lvmUw').oninput = function (e) { var t = e.target; if (!t || !t.classList || !t.classList.contains('lvmSetQ')) return; S.setQ = t.value || ''; var q = S.setQ.toLowerCase(), rs = document.querySelectorAll('#lvmUw .lvmSetRow'); for (var i = 0; i < rs.length; i++) rs[i].classList.toggle('hid', !!q && (rs[i].getAttribute('data-q') || '').indexOf(q) < 0); };   //@@MOB@@
    root.querySelector('#lvmUw').onclick = function (e) {
      var ib = e.target.closest && e.target.closest('[data-ib]');   // NOTIF_ON: ป๊อปอัพประกาศ
      if (ib) {
        if (ib.getAttribute('data-ib') === 'url') { rtAsk(ib.getAttribute('data-u')); return; }
        var ik = ib.getAttribute('data-ib'), ls0 = document.querySelector('#lvmUw .lvmIbList'), top0 = ls0 ? ls0.scrollTop : 0;
        if (ik === 'sel') { S.inboxSel = ib.getAttribute('data-id'); if (!/^v/.test(S.inboxSel) || S.inboxSel === 'v' + curClogV()) { notifMark([S.inboxSel]); paintBell(); } }
        else if (ik === 'tab') { S.inboxTab = ib.getAttribute('data-t') === 'u' ? 'u' : 'a'; S.inboxSel = ''; if (S.inboxTab === 'u' && !(S.changelog && S.changelog.length)) send('lvm|cfgcheck'); }
        else if (ik === 'read') notifReadAll();
        else if (ik === 'upd') { var ni0 = newerInfo(); if (ni0) { notifMark(['u' + ni0.v]); paintBell(); S.inboxOpen = false; if (ni0.man) send('lvm|opendl'); else { S.upd = { s: 'check' }; send('lvm|update'); } } }
        paintUpd();
        var ls1 = document.querySelector('#lvmUw .lvmIbList'); if (ls1 && top0) ls1.scrollTop = top0;
        return;
      }
      var fa = e.target.closest && e.target.closest('[data-act]');   // ตัวเลือกในหน้าตั้งค่า
      if (fa) {
        var fact = fa.getAttribute('data-act');
        if (fact === 'set-tab') { var tb = fa.getAttribute('data-tab'); if (!/^map$/.test(tb)) return; S.setTab = tb; paintUpd(); return; }   //@@MOB@@
        return;
      }
      if (OUTSIDE_CLOSE && (e.target === this || (e.target.classList && e.target.classList.contains('lvmUw')))) { uwBackdropClose(); return; }   // แตะพื้นมืดหลังป๊อปอัพ = ปิดป๊อปอัพ
      var b = e.target.closest && e.target.closest('[data-uw]'); if (!b) return;
      S.setOpen = false; S.inboxOpen = false;
      var a = b.getAttribute('data-uw');
      if (a === 'go') { send('lvm|updgo'); }
      else if (a === 'retry') { S.upd = { s: 'check' }; paintUpd(); send('lvm|update'); }
      else { if (S.upd && S.upd.s === 'ask') send('lvm|updno'); S.upd = null; S.clog = false; paintUpd(); }
    };
    paintUpd();
    root.querySelector('#lvmProf').onclick = function (e) { e.stopPropagation(); srvMenu(false); toggleMenu(); };
    root.querySelector('#lvmChips').onclick = function (e) {
      var c = e.target.closest && e.target.closest('[data-pick]'); if (!c) return;
      e.stopPropagation(); toggleMenu(false); srvMenu();
    };
    root.querySelector('#lvmSrvMenu').onclick = function (e) {
      e.stopPropagation();
      var it = e.target.closest && e.target.closest('[data-srv]'); if (!it) return;
      pickSrv(it.getAttribute('data-srv')); srvMenu(false);
    };
    root.querySelector('#lvmSrv').onclick = function (e) {
      if (e.target.closest && e.target.closest('[data-srvback]')) pickSrv('');
      if (e.target.closest && e.target.closest('[data-pull]')) startPull();
    };
    var bellW = root.querySelector('#lvmBellW');   // NOTIF_ON
    if (bellW) bellW.onclick = function (e) {
      e.stopPropagation();
      var t = e.target.closest && e.target.closest('[data-n]');
      if (t) {
        var nk = t.getAttribute('data-n');
        if (nk === 'read') notifReadAll();
        else if (nk === 'open' || nk === 'all') { var nid = nk === 'open' ? t.getAttribute('data-id') : ''; toggleBell(false); var kn = '', al = notifItems(); for (var q = 0; q < al.length; q++) if (al[q].id === nid) kn = al[q].kind; S.inboxTab = kn === 'update' ? 'u' : 'a'; if (S.inboxTab === 'u' && !(S.changelog && S.changelog.length)) send('lvm|cfgcheck'); S.inboxSel = nid; if (nid) notifMark([nid]); S.inboxOpen = true; paintBell(); paintUpd(); }
        else if (nk === 'upd') { var ni = newerInfo(); toggleBell(false); if (ni) { notifMark(['u' + ni.v]); paintBell(); if (ni.man) send('lvm|opendl'); else { S.upd = { s: 'check' }; paintUpd(); send('lvm|update'); } } }
        return;
      }
      if (e.target.closest && e.target.closest('#lvmNotif')) return;
      toggleBell();
    };
    root.querySelector('#lvmMenu').onclick = function (e) {
      e.stopPropagation();
      var a = e.target.closest && e.target.closest('[data-act]'); if (!a) return;
      var act = a.getAttribute('data-act'), p = S.profile || {};
      if (act === 'logout') { S.menuAsk = true; paintMenu(); }
      else if (act === 'cancel') { S.menuAsk = false; paintMenu(); }
      else if (act === 'logout2') { toggleMenu(false); send('lvm|logout'); S.profile = null; S.profileJs = null; S.rows = []; S.oauthBusy = false; S.loginStep = 0; render(); }
      else if (act === 'share') { p.share = !p.share; send('lvm|share:' + (p.share ? 1 : 0)); paintMenu(); }
      else if (act === 'settings') { toggleMenu(false); S.setOpen = true; paintUpd(); }
      else if (act === 'sync') { send('lvm|sync'); a.classList.add('busy'); setTimeout(function () { a.classList.remove('busy'); }, 2500); }
      else if (act === 'update') { toggleMenu(false); S.upd = { s: 'check' }; paintUpd(); send('lvm|update'); }
      else if (act === 'opendl') { toggleMenu(false); send('lvm|opendl'); }   // รุ่น static: เปิดหน้าดาวน์โหลดบน arz-wiki
      else if (act === 'discord') send('lvm|discord');
      else if (act === 'changelog') { toggleMenu(false); S.clog = true; send('lvm|cfgcheck'); paintUpd(); }   // เปิดหน้าประวัติเวอร์ชัน (ขอ /config ล่าสุดด้วย)
    };
    if (!window.__lvmMenuDoc) {   // กดนอกเมนู / Esc = ปิด (ผูกครั้งเดียวต่อหน้า)
      window.__lvmMenuDoc = 1;
      document.addEventListener('click', function () { try { if (window.LVM && LVM.__closeMenu) LVM.__closeMenu(); } catch (e) {} });
      document.addEventListener('keydown', function (e) { if (e.keyCode === 27) try { if (window.LVM && LVM.__closeMenu) LVM.__closeMenu(); } catch (x) {} });
    }
    var si = root.querySelector('#lvmSearch');
    si.value = S.query || '';
    si.oninput = function () { S.query = (this.value || '').toLowerCase(); S.page = 0; if (S.tab !== 'market') setTab('market'); paintList(); };
    root.querySelector('#lvmPager').onclick = function (e) {
      var b = e.target.closest && e.target.closest('.lvmPg'); if (!b || b.classList.contains('off') || b.classList.contains('on')) return;
      goPage(+b.getAttribute('data-p'));
    };
    root.querySelector('#lvmSort').onclick = function (e) {
      var ab = e.target.closest && e.target.closest('[data-avail]');
      if (ab) { S.avail = ab.getAttribute('data-avail'); S.page = 0; try { localStorage.setItem('lvmAvail', S.avail); } catch (e3) {} paintList(); return; }
      var fb = e.target.closest && e.target.closest('[data-flt]');
      if (fb) { S.flt = fb.getAttribute('data-flt'); S.page = 0; try { localStorage.setItem('lvmFlt', S.flt); } catch (e2) {} paintList(); return; }
      var b = e.target.closest && e.target.closest('[data-sort]'); if (!b) return;
      S.sort = b.getAttribute('data-sort'); S.page = 0; paintList();
    };
    root.querySelector('#lvmList').onclick = function (e) {
      var s = e.target.closest && e.target.closest('.lvmStar');
      if (s) {
        var b = s.getAttribute('data-b'); if (S.fav[b]) delete S.fav[b]; else S.fav[b] = 1;
        saveFav(); paintList(); return;
      }
      var c = e.target.closest && e.target.closest('.lvqC');
      if (c) openDetail(c.getAttribute('data-v'));
    };
    si.addEventListener('input', function () { if (S.detail) closeDetail(); });
    bindLangs(root);
    paintList();
    paintHome();
    if (S.detail) { showDetail(true); paintDetail(); }   // เปลี่ยนภาษาระหว่างเปิดรายละเอียด = อยู่หน้าเดิม
  }
  function setMode(m) {
    if (m !== 'buy' && !(SELL_ON && m === 'sell')) return;
    var changed = m !== S.mode;
    S.mode = m; if (changed) S.page = 0;
    try { localStorage.setItem('lvmMode', m); } catch (e) {}
    var mbs = document.querySelectorAll('#lvmRoot .lvmMode');
    for (var j = 0; j < mbs.length; j++) mbs[j].classList.toggle('on', mbs[j].getAttribute('data-m') === m);
    syncNav();
    if (S.detail) paintDetail(); else paintList();
  }
  function isArr(a) { return Object.prototype.toString.call(a) === '[object Array]'; }
  function setTab(t) {
    if (t !== 'cars' && typeof C3D !== 'undefined' && C3D.cancelThumbnails) C3D.cancelThumbnails();
    S.tab = t;
    syncNav();
    var h = document.getElementById('lvmHome'), m = document.getElementById('lvmMkt'), p = document.getElementById('lvmProperty');
    if (h) h.style.display = t === 'home' ? '' : 'none';
    if (m) m.style.display = t === 'market' ? '' : 'none';
    if (p) p.style.display = t === 'property' ? 'flex' : 'none';
    var sp = document.getElementById('lvmShops'); if (sp) sp.style.display = t === 'shops' ? 'flex' : 'none';
    var cp = document.getElementById('lvmCars'); if (cp) cp.style.display = t === 'cars' ? 'flex' : 'none';
    if (t === 'market') { if (S.detail) closeDetail(); else fitRows(); }
    if (t === 'home') paintHome();
  }

  // แถวการ์ดสูงพอดีพื้นที่: 3 แถวเต็มกล่องพอดี (จอเล็กไปก็ไม่บีบต่ำกว่า 208px แต่เลื่อนดูแทน)
  // เขียน HTML ใหม่เฉพาะตอนเนื้อหาเปลี่ยนจริง (เขียนทับของเดิม = รูป/การ์ดโหลดใหม่ = กะพริบ)
  function setHtml(el, h) { if (!el || el.__h === h) return false; el.__h = h; el.innerHTML = h; return true; }
  function fitRows() {
    var list = document.getElementById('lvmList'); if (!list || !list.offsetHeight) return;
    var h = list.clientHeight - 28 - 2 * 12;
    var rowH = Math.max(MOBILE ? 150 : 206, Math.floor(h / 3));
    list.style.gridAutoRows = rowH + 'px';   // เงื่อนไข: 3 แถว x 5 = 15 ใบพอดีหน้า ; มือถือบีบการ์ดให้กระชับ (MOB_CSS) จึงลดขั้นต่ำได้   // ขั้นต่ำ: รูป 88 + ข้อความ ~106 + เผื่อฟอนต์มือถือที่ใหญ่กว่า (เดิม 190 ตัดราคาท้ายการ์ด)
    if (MOBILE) { var rt = document.getElementById('lvmRoot'); if (rt) { if (rowH < 170) rt.setAttribute('data-tight', '1'); else rt.removeAttribute('data-tight'); } }   // แถวเตี้ย (จอ 4:3 ฯลฯ) -> บีบการ์ดให้กระชับ ; จอยาวได้ขนาดแบบพีซี
  }
  if (!window.__lvmFit) { window.__lvmFit = 1; window.addEventListener('resize', function () { try { fitRows(); setTimeout(function () { try { fitRows(); } catch (e) {} }, 120); if (S.detail) drawChart(); } catch (e) {} }); }

  // หน้าแรก: ทางเข้า 2 โหมด + ไอเทมที่เพิ่งเห็นล่าสุด (ไม่มีราคา) + วิธีที่ข้อมูลเข้ามา
  // แถบแจ้งหลังเกมรีสตาร์ท (~2 ชม.) : ร้านทั้งหมดหายตอนรีสตาร์ท ผู้เล่นตั้งใหม่ ; ข้อมูล {at, n} มาจากสคริปต์ (LVM.rst)
  T.th.rst_bar = 'เซิร์ฟรีสตาร์ทเมื่อ {t} · ร้านกำลังกลับมา (เปิดแล้ว {n} ร้าน)'; T.ru.rst_bar = 'Сервер перезапущен в {t} · магазины возвращаются (открыто: {n})'; T.en.rst_bar = 'Server restarted at {t} · shops are coming back ({n} open)';
  function rstBar() {
    var R = S.rst; if (!R || !(R.at > 0) || Date.now() / 1000 - R.at > 7200 || Date.now() / 1000 < R.at) return '';
    var d = new Date(R.at * 1000), hh = ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2);
    return '<div class="lvmRstBar">🔄 ' + esc(tr('rst_bar').replace('{t}', hh).replace('{n}', String(R.n || 0))) + '</div>';
  }
  function paintRst() {
    var b = document.getElementById('lvmRstBar'); if (b) setHtml(b, rstBar());
    var h = document.getElementById('lvmRstHome'); if (h) setHtml(h, rstBar());
  }
  function paintHome() {
    var box = document.getElementById('lvmHome'); if (!box) return;
    var p = S.profile || {}, ns = 0, nb = 0, na0 = 0, last = 0, recent = [];
    for (var i = 0; i < S.rows.length; i++) {
      var r = S.rows[i], t = Math.max(+r.st || 0, +r.bt || 0);
      if (r.sell) ns++; if (r.buy) nb++; if (r.sell || r.buy) na0++;
      if (t > last) last = t;
      if (t) recent.push({ r: r, t: t });
    }
    recent.sort(function (a, b) { return (b.t - a.t) || ((a.r.__i || 0) - (b.r.__i || 0)); });
    var rec = '';
    for (var k = 0; k < recent.length && k < 5; k++) {
      var x = recent[k].r;
      rec += '<div class="lvhItem" data-v="' + esc(vidOf(x)) + '">' + icoHtml(x) +
        '<div class="lvhTx"><b title="' + esc(x.name) + '">' + esc(x.name) + (x.grade ? ' <span class="lvmGi">' + esc(x.grade) + '</span>' : '') + '</b><small>ID ' + esc(x.base) + ' · ' + esc(ago(recent[k].t)) + '</small></div></div>';
    }
    var hello = '<div class="lvhHello"><b>' + esc(tr('hello')) + (p.name ? ', ' + esc(p.name) : '') + '</b><small>' + esc(tr('home_sub')) + '</small></div><div id="lvmRstHome">' + rstBar() + '</div>';
    var sp = startHtml();
    if (sp) { setHtml(box, hello + sp + '<div class="lvhTip">' + esc(tr('home_tip')) + '</div>'); countUp(); return; }
    setHtml(box, hello +
      '<div class="lvhGo">' +
        '<div class="lvhBig s" data-go="market"><i>🛒</i><div><b>' + esc(tr('open_mkt')) + '</b><small>' + money(na0) + ' ' + esc(tr('count')) + ' · ' + esc(tr('open_mkt_h')) + '</small></div><em>›</em></div>' +
      '</div>' +
      '<div class="lvhBlk"><div class="lvhSec"><b>' + esc(tr('recent')) + '</b><small>' + (last ? esc(tr('updated')) + ' ' + esc(ago(last)) : '') + '</small></div>' +
      (rec ? '<div class="lvhRecent">' + rec + '</div>' : '<div class="lvdEmpty">' + esc(tr('none')) + '</div>') + '</div>' +
      '<div class="lvhTip">' + esc(tr('home_tip')) + '</div>');
  }

  // ติดตั้งใหม่ (srv.gate=1): ยังไม่ดึงกองกลางจนกว่าจะกด -> การ์ดเริ่มดึง / กำลังดึง / ได้ N ร้าน / ไม่สำเร็จ
  var PULL_SVG = {
    dl: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M12 12v9"/><path d="M8 17l4 4 4-4"/><path d="M20.4 16.4A5 5 0 0 0 18 7h-1.3A8 8 0 1 0 4 15.3"/></svg>',
    ok: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>',
    err: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 7.5v5.5"/><path d="M12 16.5h.01"/></svg>'
  };
  function startHtml() {
    var v = S.srv || {}, P = S.pull || {};
    var first = +v.gate || P.first;
    if (!first) return '';
    if (P.s === 'run') return '<div class="lvhStart"><div class="lvhOrb run"><i class="p"></i>' + PULL_SVG.dl + '</div>' +
      '<b class="t">' + esc(tr('pull_run')) + '</b><div class="lvhBar"><i></i></div></div>';
    if (P.s === 'ok' && P.until && Date.now() < P.until) return '<div class="lvhStart"><div class="lvhOrb ok">' + PULL_SVG.ok + '</div>' +
      '<b class="t">' + esc(tr('pull_ok')) + '</b><span class="lvhCnt" id="lvhCnt" data-n="' + (+P.n || 0) + '">0<em>' + esc(tr('pull_shops')) + '</em></span></div>';
    if (P.s === 'err') return '<div class="lvhStart"><div class="lvhOrb err">' + PULL_SVG.err + '</div>' +
      '<b class="t">' + esc(tr('pull_err')) + '</b><button class="lvhPullBtn" data-pull="1">' + esc(tr('pull_retry')) + '</button></div>';
    if (!+v.gate) return '';
    return '<div class="lvhStart"><div class="lvhOrb">' + PULL_SVG.dl + '</div>' +
      '<b class="t">' + esc(tr('pull_t')) + '</b><small>' + esc(tr('pull_h')) + '</small>' +
      '<button class="lvhPullBtn" data-pull="1">' + esc(tr('pull_btn')) + '</button></div>';
  }
  function countUp() {   // ตัวเลขจำนวนร้านวิ่งขึ้นจาก 0
    var el = document.getElementById('lvhCnt'); if (!el || el.__run) return; el.__run = 1;
    var n = +el.getAttribute('data-n') || 0, t0 = Date.now(), em = el.innerHTML.replace(/^[^<]*/, '');
    (function step() {
      var k = Math.min(1, (Date.now() - t0) / 700), e = 1 - Math.pow(1 - k, 3);
      el.innerHTML = money(Math.round(n * e)) + em;
      if (k < 1 && el.parentNode) setTimeout(step, 30);
    })();
  }
  function startPull() {
    if (S.pull && S.pull.s === 'run') return;
    S.pull = { s: 'run', first: !!(+((S.srv || {}).gate) || (S.pull && S.pull.first && S.pull.s === 'err')) };
    paintHome(); paintSrv(true); send('lvm|pull');
    var me = S.pull;
    setTimeout(function () { if (S.pull === me && me.s === 'run') { S.pull = { s: 'err', first: me.first }; paintHome(); paintSrv(true); } }, 30000);
  }

  function ago(t) {   // t = unix วินาที (เวลาที่ร้านนั้นถูกเห็นล่าสุด)
    t = +t || 0; if (!t) return '';
    var s = Math.max(0, Date.now() / 1000 - t);
    if (s < 90) return tr('ago_now');
    if (s < 3600) return Math.round(s / 60) + ' ' + tr('ago_m');
    if (s < 86400) return Math.round(s / 3600) + ' ' + tr('ago_h');
    return Math.round(s / 86400) + ' ' + tr('ago_d');
  }
  // การ์ดสินค้าแบบ LavkaPrices: รูปบนสุด + badge ซ้าย + ดาวขวา / ชื่อ + ไอดีไอเทม / ราคาใหญ่ / ร้าน·กลาง / ร้าน·อายุ + ป้ายซื้อ-ขาย
  // ช่องรูปไอเทม: สีพื้นของเกม (rarity) + แสงวิ่งผ่าน เหมือน LavkaPrices; ยังไม่รู้สี = เทาเข้ม
  function icoHtml(r, big) {
    var c = /^[0-9A-Fa-f]{6}$/.test(r.bg || '') ? r.bg : '3a4150';
    return '<div class="lvqIco rar' + (big ? ' big' : '') + '" style="--rc:#' + c + '">' +
      '<img src="' + ICON + esc(r.base) + '.webp" onerror="this.style.display=\'none\'"></div>';
  }
  function vidOf(r) { return String(r.vid || r.base); }
  // การ์ด 1 ใบต่อไอเทม (ทุกระดับ 0 / +N / ★N รวมกัน) เหมือนไอเทมธรรมดา; ระดับไปแยกดูในหน้ารายละเอียด
  function relinkDetail() {   // แถวใหม่มาแล้ว (เช่น เปลี่ยนภาษา = ชื่อไอเทมใหม่) : หน้ารายละเอียดที่เปิดอยู่ชี้ไปแถวใหม่ของไอเทมเดิม แล้ววาดใหม่
    if (!S.detail || S.detail.ph) return;
    var v = vidOf(S.detail);
    for (var i = 0; i < S.rows.length; i++) if (vidOf(S.rows[i]) === v) { var ch = S.rows[i].name !== S.detail.name; S.detail = S.rows[i]; if (ch) { try { paintDetail(); } catch (e) {} } return; }
  }
  function mergeRows(a) {
    if (Object.prototype.toString.call(a) !== '[object Array]') return [];
    var by = {}, out = [], live = {};
    S.bgv = {};
    for (var li = 0; li < a.length; li++) if (!a[li].gone) live[String(a[li].base || a[li].vid)] = 1;
    for (var i = 0; i < a.length; i++) {
      var x = a[i], b = String(x.base || x.vid), v = String(x.vid || b);
      if (x.gone && live[b]) continue;   // ระดับที่เคยเห็นของไอเทมที่ยังมีในตลาด: ไม่แยกเป็นการ์ดใหม่
      if (x.bg) S.bgv[v] = x.bg;
      var m = by[b];
      if (!m) { m = by[b] = { vid: b, base: b, name: x.name, bg: null, ns: 0, nb: 0, nlv: 0, st: 0, bt: 0 }; out.push(m); }
      m.nlv++;
      if (x.ty != null && m.ty == null) m.ty = x.ty; //  การ์ด 'ไม่มีในตลาดตอนนี้' เดิมทิ้ง ty ก่อน continue -> ตกหมวด Other ทั้งหมด
      if (x.gone) {   // เก็บวันที่เห็นล่าสุดและราคาครั้งล่าสุดของระดับที่เห็นล่าสุด
        m.gone = true;
        if (!m.gd || String(x.gd || '') > m.gd) { m.gd = String(x.gd || ''); m.gs = x.gs || null; m.gb = x.gb || null; }
        if (!m.bg) m.bg = x.bg || m.bg;
        continue;
      }
      if (v === b || !m.bg) m.bg = x.bg || m.bg;   // สีของตัวปกติก่อน
      if (x.sell && (!m.sell || x.sell < m.sell)) m.sellVid = v; // 
      if (x.sell && (!m.sell || x.sell < m.sell)) { m.sell = x.sell; m.sellShop = x.sellShop; m.sellCnt = x.sellCnt; }
      if (x.buy && (!m.buy || x.buy > m.buy)) m.buyVid = v; // 
      if (x.buy && (!m.buy || x.buy > m.buy)) { m.buy = x.buy; m.buyShop = x.buyShop; m.buyCnt = x.buyCnt; }
      m.ns += +x.ns || (x.sell ? 1 : 0); m.nb += +x.nb || (x.buy ? 1 : 0);
      m.st = Math.max(m.st, +x.st || 0); m.bt = Math.max(m.bt, +x.bt || 0);
      if (x.ty != null && m.ty == null) m.ty = x.ty;
      if (v === b) m.med = x.med;   // ราคากลางเฉพาะตัวปกติ (คนละระดับเอามาเฉลี่ยรวมไม่ได้)
    }
    return out;
  }
  // หน้าแรก: การ์ดไอเทมไม่มีราคา (รูป ชื่อ ID จำนวนร้าน) กดแล้วเปิดรายการร้านทั้งหมด
  function dayShort(d) { var m = /^\d{4}-(\d{2})-(\d{2})$/.exec(d || ''); return m ? m[2] + '/' + m[1] : ''; }
  function card(r) {
    var fav = S.fav[r.base] ? 1 : 0;
    var badge = '';
    var grade = r.grade ? ' <span class="lvmGi">' + esc(r.grade) + '</span>' : '';
    var pills = (r.sell ? '<span class="lvqPill s">' + (r.ns || 1) + ' ' + esc(tr('n_sell')) + '</span>' : '') +
      (r.buy ? '<span class="lvqPill b">' + (r.nb || 1) + ' ' + esc(tr('n_buy2')) + '</span>' : '');
    if (r.gone) pills = '<span class="lvqPill g">' + esc(tr('last_seen')) + ' ' + esc(dayShort(r.gd)) + '</span>' +
      (r.gs ? '<span class="lvqPill s">' + money(r.gs) + '</span>' : r.gb ? '<span class="lvqPill b">' + money(r.gb) + '</span>' : '');
    return '<div class="lvqC' + (r.gone ? ' gone' : '') + '" data-v="' + esc(vidOf(r)) + '">' +
      '<div class="lvqImg">' + badge +
        '<span class="lvmStar' + (fav ? ' on' : '') + '" data-b="' + esc(r.base) + '">' + (fav ? '★' : '☆') + '</span>' +
        icoHtml(r, 0, 0, 1) + '</div>' +
      '<div class="lvqB">' +
        '<div class="lvqN" title="' + esc(r.name) + '">' + esc(r.name) + grade + '</div>' +
        '<div class="lvqId">ID ' + esc(r.base) + (r.nlv > 1 ? ' · ' + r.nlv + ' ' + esc(tr('n_lvls')) : '') + '</div>' +
        '<div class="lvqPills">' + pills + '</div>' +
        '<div class="lvqF"><span class="lvqMore">' + esc(tr('view_all')) + ' ›</span></div>' +
      '</div></div>';
  }
  // หน้ารายละเอียด: ร้านขาย (ถูก->แพง) | ร้านรับซื้อ (แพง->ถูก)
  // ตีบวกสูงสุดของไอเทม (จากหน้าต่างข้อมูลในเกม "Улучшение: N/12")
  function upMaxOf(base) {
    var I = S.info || {};
    for (var k in I) if ((k === String(base) || k.indexOf(base + '~') === 0) && I[k] && I[k].upmax) return I[k].upmax;
    return 0;
  }
  // ป้ายระดับของชิ้น: ตีบวก "3/12" (ไม่มีตีบวก = 0/12) หรือดาว "★2"
  function lvlOf(vid, base) {
    // รูปแบบ: 557~e3 / 557~t2 / 10122~t3e8 (ดาวและตีบวกพร้อมกัน)
    var e = /~(?:t\d+)?e(\d+)/.exec(vid), t = /~t(\d+)/.exec(vid), mx = upMaxOf(base);
    var up = e ? '+' + e[1] + (mx ? '/' + mx : '') : (mx ? '0/' + mx : '');
    if (t) return { cls: 't', txt: '★' + t[1] + (up ? ' ' + up : '') };
    if (e) return { cls: 'e', txt: up };
    return mx ? { cls: 'z', txt: up } : null;
  }
  // ลำดับระดับ: ดาวก่อน แล้วตีบวก (0 < +3 < +8 < ★2 < ★2 +8 ...)
  function lvN(v) { var t = /~t(\d+)/.exec(v || ''), e = /~(?:t\d+)?e(\d+)/.exec(v || ''); return (t ? +t[1] * 100 : 0) + (e ? +e[1] : 0); }
  function sideList(d) { return d ? (S.mode !== 'sell' ? d.sell : d.buy) : null; }
  // ระดับที่กำลังดู (กราฟ/ข้อมูลตามระดับนี้): ที่เลือกไว้ > ตัวปกติ (ไม่มีระดับ) ถ้ามีขาย > แถวแรก (ราคาดีสุด)
  function curLv() {
    if (S.lv) return S.lv;
    var base = String(S.detail.base), L = sideList(S.detailData);
    if (L && L.length) {
      var cnt = {}, seen = {}, top = String(L[0].vid || base);
      for (var i = 0; i < L.length; i++) {
        var v = String(L[i].vid || base); if (v === base) return base;
        if (!seen[v + '|' + L[i].shop]) { seen[v + '|' + L[i].shop] = 1; cnt[v] = (cnt[v] || 0) + 1; }
        if (cnt[v] > (cnt[top] || 0)) top = v;
      }
      return top;
    }
    return base;
  }
  // สรุปแต่ละระดับ: ราคาดีสุดตอนนี้ / เฉลี่ยตอนนี้ (ทุกแถว ถ่วงตามจำนวน) / เฉลี่ย 30 วัน (จากกราฟ) / จำนวนร้าน
  // ราคากลางถ่วงตามจำนวนชิ้น: [[ราคา, จำนวน], ...]
  function medOf(ps, n) {
    ps = (ps || []).slice().sort(function (a, b) { return a[0] - b[0]; });
    var half = n / 2, acc = 0;
    for (var i = 0; i < ps.length; i++) { acc += ps[i][1]; if (acc >= half) return ps[i][0]; }
    return ps.length ? ps[ps.length - 1][0] : 0;
  }
  function levelStats(d) {
    var L = sideList(d) || [], sell = S.mode !== 'sell', g = {}, out = [];
    for (var i = 0; i < L.length; i++) {
      var x = L[i], v = String(x.vid || S.detail.base), e = g[v] || (g[v] = { vid: v, best: x.price, shop: x.shop, sum: 0, n: 0, shops: {} });
      if (sell ? x.price < e.best : x.price > e.best) { e.best = x.price; e.shop = x.shop; }
      var c = Math.max(1, +x.cnt || 1); e.sum += x.price * c; e.n += c; e.shops[x.shop] = 1; (e.ps || (e.ps = [])).push([+x.price, c]);
    }
    var H = S.hist && S.hist.base === String(S.detail.base) ? S.hist.levels : null;
    for (var k in g) {
      var s = g[k], ns = 0; for (var z in s.shops) ns++;
      var days = (H && H[k]) || [], hs = 0, hn = 0;
      var d30 = Math.round((Date.now() / 1000 + 3 * 3600) / 86400 - 0.5) - 29;
      for (var j = 0; j < days.length; j++) { if (dayNum(days[j].d) < d30) continue; var p = sell ? (days[j].sm || days[j].s) : (days[j].bm || days[j].b); if (p) { hs += +p; hn++; } }
      out.push({ vid: k, best: s.best, shop: s.shop, avg: medOf(s.ps, s.n), avg30: hn ? Math.round(hs / hn) : 0, shops: ns });
    }
    out.sort(function (a, b) { return lvN(a.vid) - lvN(b.vid); });
    return out;
  }
  // ทุกระดับที่รู้จัก (มีร้านตอนนี้ หรือมีประวัติ) เรียง 0 -> +N -> ★N
  function levelOrder() {
    var seen = {}, out = [], L = sideList(S.detailData) || [], base = String(S.detail.base);
    var H = S.hist && S.hist.base === base ? S.hist.levels : {};
    for (var i = 0; i < L.length; i++) { var v = String(L[i].vid || base); if (!seen[v]) { seen[v] = 1; out.push(v); } }
    var sell = S.mode !== 'sell';
    for (var k in H) if (!seen[k] && histPts(H[k], sell).length) { seen[k] = 1; out.push(k); }
    out.sort(function (a, b) { return lvN(a) - lvN(b); });
    return out;
  }
  // กราฟวาดเส้นเดียว = ระดับที่เลือก (ไม่ให้รก); ระดับอื่นดูโดยกดแท็บ ในหน้าเดิม
  function drawnLevels() { return [curLv()]; }
  function levelColor() { return S.mode !== 'sell' ? '#ffd23f' : '#2fd18b'; }
  // แท็บเลือกระดับ: แค่ชื่อระดับ (ราคา/สถิติอยู่แถวใต้กราฟ)
  function levelBar(d) {
    var st = levelStats(d), cur = curLv(), sell = S.mode !== 'sell';
    if (st.length < 2) return '';
    var h = '<div class="lvdLvls">';
    for (var i = 0; i < st.length; i++) {
      var x = st[i], L = lvlOf(x.vid, S.detail.base);
      h += '<div class="lvdLvc' + (x.vid === cur ? ' on' : '') + '" data-lv="' + esc(x.vid) + '">' +
        '<em class="lvdLv ' + (L ? L.cls : '') + '">' + esc(L ? L.txt : '0') + '</em>' +
        '<b class="' + (sell ? 's' : 'b') + '">' + money(x.best) + '</b>' +
        '<small>' + esc(tr('lv_avg')) + ' ' + money(x.avg) + (x.avg30 ? ' · ' + esc(tr('lv_avg30')) + ' ' + money(x.avg30) : '') + ' · ' + x.shops + ' ' + esc(tr('shops')) + '</small></div>';
    }
    return h + '</div>';
  }
  // รายการร้าน: ทุกระดับรวมกันในรายการเดียว เรียงตามราคา (เหมือนไอเทมธรรมดา) มีคอลัมน์ระดับบอก
  function shopRows(list, cls, emptyKey) {
    if (!list) return '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>';
    if (!list.length) return '<div class="lvdEmpty">' + esc(tr(emptyKey)) + '</div>';
    if (STALE_ON) { var fr = [], sl = []; for (var q = 0; q < list.length; q++) (isStale(list[q].t) ? sl : fr).push(list[q]); list = fr.concat(sl); }   // ข้อมูลเก่า (>30 นาที) ไปอยู่ท้าย ภายในกลุ่มยังเรียงตามราคาเดิม
    var base = S.detail.base, cur = curLv(), multi = false, anyLvl = false;   // ซ่อนคอลัมน์ระดับเมื่อทุกร้านเป็นของ +0 (ไอเทมธรรมดา) แสดงเมื่อมีร้านที่ระดับต่างจากฐาน
    for (var i = 0; i < list.length; i++) { var v0 = String(list[i].vid || base); if (v0 !== String(list[0].vid || base)) multi = true; if (v0 !== String(base)) anyLvl = true; }
    var cols = anyLvl ? ' lv' : '';
    var h = '<div class="lvdHead' + cols + '"><span>' + esc(tr('col_shop')) + '</span>' + (anyLvl ? '<span>' + esc(tr('col_lvl')) + '</span>' : '') +
      '<span>' + esc(tr('col_price')) + '</span><span>' + esc(tr('col_qty')) + '</span><span>' + esc(tr('col_seen')) + '</span></div>';
    for (var j = 0; j < list.length; j++) {
      var x = list[j], v = String(x.vid || base), L = lvlOf(v, base), pk = isPick(x, v);
      h += '<div class="lvdRow' + cols + (j === 0 ? ' best ' + cls : '') + (pk ? ' pick' : '') + (multi && v === cur ? ' curlv' : '') + (isStale(x.t) ? ' stale' : '') +
        '" data-shop="' + esc(x.shop) + '" data-vid="' + esc(v) + '" data-price="' + x.price + '">' +
        (FINDI_ON && (cls === 's' || cls === 'b') && +x.uid > 0
          ? '<span class="sh go" title="' + esc(x.shop) + '"><i class="lvdGo" data-uid="' + (+x.uid) + '" title="' + esc(tr('go_shop')) + ' №' + (+x.uid) + '">' + icon('pin') + '</i><span class="shn">' + esc(x.shop) + '</span></span>'
          : '<span class="sh" title="' + esc(x.shop) + '">' + esc(x.shop) + '</span>') +
        (anyLvl ? '<span>' + (L ? '<em class="lvdLv ' + L.cls + '">' + esc(L.txt) + '</em>' : '<em class="lvdLv">0</em>') + '</span>' : '') +
        '<b class="' + cls + '">' + money(x.price) + '</b><span class="m">x' + (x.cnt || 1) + '</span><span class="m">' + esc(ago(x.t)) + '</span></div>';
    }
    return h;
  }
  // แถวที่เลือก = ร้าน + ระดับ + ราคา (ร้านเดียววางหลายราคาได้)
  function isPick(x, v) { return !!S.pick && S.pick.shop === x.shop && S.pick.vid === v && (!S.pick.price || +S.pick.price === +x.price); }
  // ชิ้นที่เลือกจากรายการร้าน (ค่าเริ่มต้น = แถวแรกของระดับนี้)
  function pickedRow(d) {
    var list = sideList(d), base = String(S.detail.base), cur = curLv();
    if (!list || !list.length) return null;
    for (var i = 0; i < list.length; i++) if (isPick(list[i], String(list[i].vid || base))) return list[i];
    for (var j = 0; j < list.length; j++) if (String(list[j].vid || base) === cur) return list[j];
    return list[0];
  }
  function pieceHtml(x) {
    if (!x) return '';
    var sell = S.mode !== 'sell', v = String(x.vid || vidOf(S.detail)), L = lvlOf(v, S.detail.base);
    return '<div class="lviPiece"><div class="lviPh">' + esc(tr(sell ? 'piece_s' : 'piece_b')) + ' <b>' + esc(x.shop) + '</b></div>' +
      '<div class="lviPg">' +
        ((L && L.cls === 'z' && levelOrder().length < 2) ? '' : '<div><small>' + esc(tr('col_lvl')) + '</small><b class="lv">' + esc(L ? L.txt : '—') + '</b></div>') +
        '<div><small>' + esc(tr('col_price')) + '</small><b class="' + (sell ? 's' : 'b') + '">' + money(x.price) + '</b></div>' +
        '<div><small>' + esc(tr('col_qty')) + '</small><b>x' + (x.cnt || 1) + '</b></div>' +
        '<div><small>' + esc(tr('col_seen')) + '</small><b>' + esc(ago(x.t)) + '</b></div>' +
      '</div></div>';
  }
  function paintDetail() {
    var box = document.getElementById('lvmDetail'); if (!box) return;
    var r = S.detail, d = S.detailData && S.detailData.vid === vidOf(r) ? S.detailData : null;
    // จำตำแหน่งเลื่อน (หน้า + รายการร้านแต่ละกล่อง) ไว้ วาดใหม่แล้วใส่คืน — คลิกร้านแล้วไม่เด้งกลับไปบนสุด
    var keepSc = [], keepIn = [];
    for (var se = box; se; se = se.parentElement) if (se.scrollTop) keepSc.push([se, se.scrollTop]);
    var oldIn = box.querySelectorAll('.lvdShops');
    for (var si = 0; si < oldIn.length; si++) keepIn.push(oldIn[si].scrollTop);
    var CL = lvlOf(curLv(), r.base);   // ระดับที่กำลังดูอยู่
    if (CL && CL.cls === 'z' && levelOrder().length < 2) CL = null;   // ไอเทมปกติที่มีแต่ +0 ไม่ต้องโชว์ 0/13 (เปลี่ยนตามแถว/แถบที่กด ไม่เปลี่ยนหน้า)
    var grade = CL ? ' <span class="lvmGi">' + esc(CL.txt) + '</span>' : '';
    box.innerHTML =
      '<div class="lvdTop">' +
        '<span class="lvdBack" id="lvdBack">‹ ' + esc(tr('back')) + '</span>' +
        icoHtml({ base: r.base, bg: (S.bgv && S.bgv[curLv()]) || r.bg }, 1) +
        '<div class="lvdTitle"><b>' + esc(r.name) + grade + '</b><small>ID ' + esc(r.base) + '</small></div>' +
        '<div class="lvdKpis">' + kpis(r, d) + '</div>' +
      '</div>' +
      // แสดงฝั่งเดียวตามโหมด: ซ้าย = กราฟ 30 วัน + รายการร้าน, ขวา = ข้อมูลไอเทม (เหมือนหน้าต่างข้อมูลในเกม)
      (r.gone ? '<div class="lvdGone">' + esc(tr('gone_note')) + '</div>' : '') +
      '<div class="lvdGrid"><div class="lvdLeft">' +
        '<div class="lvdCol lvdHist"><div class="lvdCap ' + (S.mode === 'sell' ? 'b' : 's') + '">' + esc(tr('hist_title')) + (CL && levelOrder().length < 2 ? ' <i>' + esc(CL.txt) + '</i>' : '') + '</div>' +
          levelBar(d) +
          '<div class="lvdRng">' + ['1d', '7d', '30d'].map(function (k) { return '<span data-rng="' + k + '"' + ((S.rng || '30d') === k ? ' class="on"' : '') + '>' + esc(tr('rng_' + k)) + '</span>'; }).join('') + '</div>' +
          '<div class="lvdChart" id="lvdChart"></div><div id="lvdSumBox"></div></div>' +
        '<div class="lvdCol lvdShops lvdSellCol"><div class="lvdCap s">' + esc(tr('n_sell')) + (d ? ' <i>' + curCount(d.sell) + '</i>' : '') + '</div>' + shopRows(d && d.sell, 's', 'no_sellers') + '</div>' +
        '<div class="lvdCol lvdShops lvdBuyCol"><div class="lvdCap b">' + esc(tr('n_buy2')) + (d ? ' <i>' + curCount(d.buy) + '</i>' : '') + '</div>' + shopRows(d && d.buy, 'b', 'no_buyers') + '</div>' +
      '</div><div class="lvdCol lvdInfo">' + pieceHtml(pickedRow(d)) + infoHtml(r) + '</div></div>';
    box.querySelector('#lvdBack').onclick = closeDetail;
    // คลิกร้าน = ดูชิ้นของร้านนั้น + กราฟ/ข้อมูลเปลี่ยนเป็นระดับของชิ้นนั้น (อยู่หน้าเดิม ไม่สลับหน้า)
    var rws = box.querySelectorAll('.lvdRow[data-shop]');
    for (var i = 0; i < rws.length; i++) rws[i].onclick = function () {
      var inBuy = !!(this.closest && this.closest('.lvdBuyCol'));
      S.mode = inBuy ? 'sell' : 'buy';   // กดแถวฝั่งไหน มุมมอง (ระดับ/กราฟ/กล่องชิ้นที่เลือก) ตามฝั่งนั้น
      S.pick = { shop: this.getAttribute('data-shop'), vid: this.getAttribute('data-vid'), price: this.getAttribute('data-price') };
      S.lv = S.pick.vid; paintDetail();
    };
    var gos = box.querySelectorAll('.lvdGo[data-uid]');   // 📍 กดแล้วให้เกมตั้งจุดไปแผงนั้น (/findilavka) ; ไม่ให้ไปทริกเกอร์การเลือกแถว
    for (var gi = 0; gi < gos.length; gi++) gos[gi].onclick = function (e) { if (e && e.stopPropagation) e.stopPropagation(); send('lvm|findi:' + this.getAttribute('data-uid')); };
    var rgs = box.querySelectorAll('.lvdRng [data-rng]');
    for (var rk = 0; rk < rgs.length; rk++) rgs[rk].onclick = function () { S.rng = this.getAttribute('data-rng'); try { localStorage.setItem('lvmRng', S.rng); } catch (e) {} paintDetail(); };
    var lvc = box.querySelectorAll('.lvdLvc[data-lv]');
    for (var k = 0; k < lvc.length; k++) lvc[k].onclick = function () { S.lv = this.getAttribute('data-lv'); S.pick = null; paintDetail(); };
    drawChart();
    var newIn = box.querySelectorAll('.lvdShops');
    for (var sj = 0; sj < newIn.length && sj < keepIn.length; sj++) newIn[sj].scrollTop = keepIn[sj];
    for (var sk = 0; sk < keepSc.length; sk++) keepSc[sk][0].scrollTop = keepSc[sk][1];
  }
  // จำนวนร้าน (ไม่ใช่จำนวนแถว: ร้านเดียวหลายราคา = 1 ร้าน)
  function curCount(list) {
    var seen = {}, n = 0;
    for (var i = 0; i < (list || []).length; i++) if (!seen[list[i].shop]) { seen[list[i].shop] = 1; n++; }
    return n;
  }
  function drawChart() {
    var c = document.getElementById('lvdChart'), sb = document.getElementById('lvdSumBox');
    if (!c || !S.detail) return;
    // ใส่แถวสรุปก่อน แล้วค่อยวัดความสูงกล่อง (ไม่งั้นกราฟสูงเกินไปทับแถวสรุป)
    if (sb) sb.innerHTML = histChart(curLv(), 600, 200).sum || '';
    c.innerHTML = '';
    var o = histChart(curLv(), Math.max(320, c.clientWidth), Math.max(110, c.clientHeight));
    c.innerHTML = o.svg + '<div class="lvdVl"></div><div class="lvdDot s"></div><div class="lvdDot b"></div><div class="lvdTip"></div>';
    var M = o.model; c.onmousemove = null; c.onmouseleave = null;
    if (!M || !M.length) return;
    var vl = c.querySelector('.lvdVl'), ds = c.querySelector('.lvdDot.s'), db = c.querySelector('.lvdDot.b'), tip = c.querySelector('.lvdTip');
    function hide() { vl.style.display = ds.style.display = db.style.display = tip.style.display = 'none'; }
    c.onmouseleave = hide;
    c.onmousemove = function (e) {
      var rc = c.getBoundingClientRect(), mx = e.clientX - rc.left, best = M[0], bd = Infinity;
      for (var i = 0; i < M.length; i++) { var dd = Math.abs(M[i].x - mx); if (dd < bd) { bd = dd; best = M[i]; } }
      vl.style.left = best.x + 'px'; vl.style.display = 'block';
      if (best.s != null) { ds.style.left = best.x + 'px'; ds.style.top = best.ys + 'px'; ds.style.display = 'block'; } else ds.style.display = 'none';
      if (best.b != null) { db.style.left = best.x + 'px'; db.style.top = best.yb + 'px'; db.style.display = 'block'; } else db.style.display = 'none';
      tip.innerHTML = '<div class="lvdTD">' + esc(best.lab) + '</div>' +
        (best.s != null ? '<div><i class="s"></i>' + esc(tr('hist_lo_s')) + ' <b class="s">' + money(best.s) + '</b></div>' : '') +
        (best.b != null ? '<div><i class="b"></i>' + esc(tr('hist_hi_b')) + ' <b class="b">' + money(best.b) + '</b> <small>· ' + esc(tr('fee_net')) + ' ' + money(Math.round(best.bn)) + '</small></div>' : '');
      tip.style.display = 'block';
      var tw = tip.offsetWidth, left = best.x + 14; if (left + tw > c.clientWidth - 4) left = best.x - tw - 14; if (left < 4) left = 4;
      tip.style.left = left + 'px'; tip.style.top = '8px';
    };
  }
  // ตัวเลขหัวหน้า: ฝั่งเดียวตามโหมด (ไม่มีกำไร/ไม่เทียบสองฝั่ง)
  function kpis(r, d) {
    if (r.gone) {
      var gk = '<div class="lvdKpi"><small>' + esc(tr('last_seen')) + '</small><b>' + esc(dayShort(r.gd)) + '</b></div>';
      if (r.gs) gk += '<div class="lvdKpi"><small>' + esc(tr('last_sell')) + '</small><b class="s">' + money(r.gs) + '</b></div>';
      if (r.gb) gk += '<div class="lvdKpi"><small>' + esc(tr('last_buy')) + '</small><b class="b">' + money(r.gb) + '</b></div>';
      return gk;
    }
    var sell = S.mode !== 'sell', cls = sell ? 's' : 'b', inf = infoOf(r);
    var best = sell ? r.sell : r.buy, n = d ? curCount(sell ? d.sell : d.buy) : (sell ? r.ns : r.nb);
    var h = '<div class="lvdKpi"><small>' + esc(tr(sell ? 'k_best_s' : 'k_best_b')) + '</small><b class="' + cls + '">' + (best ? money(best) : '—') + '</b></div>';
    if (sell && r.med) h += '<div class="lvdKpi"><small>' + esc(tr('med')) + '</small><b>' + money(r.med) + '</b></div>';
    h += '<div class="lvdKpi"><small>' + esc(tr('shops')) + '</small><b>' + (n || 0) + '</b></div>';
    if (sell && (r.buy || (d && d.buy && d.buy.length))) h += '<div class="lvdKpi"><small>' + esc(tr('k_best_b')) + '</small><b class="b">' + (r.buy ? money(r.buy) : '—') + '</b></div>';
    if (inf && inf.count) h += '<div class="lvdKpi"><small>' + esc(tr('k_srv')) + '</small><b>' + esc(String(inf.count).replace(/\B(?=(\d{3})+(?!\d))/g, ',')) + '</b></div>';
    return h;
  }
  // ข้อมูลไอเทมจากหน้าต่าง "ИНФОРМАЦИЯ О ПРЕДМЕТЕ" ของเกม: เก็บเป็นบรรทัดดิบ แล้วจัดหมวดที่นี่
  function infoOf(r) {
    // ระดับดาว (~tN) ข้อมูลต่างกัน = ใช้ของระดับนั้นตรง ๆ; ตีบวก (+N) ใช้ของ id หลัก
    var I = S.info || {}, v = S.detail ? curLv() : vidOf(r), mt = /~t(\d+)/.exec(v);
    var raw = I[v] || (mt ? I[r.base + '~t' + mt[1]] : null) || I[r.base];   // เกรดตรงตัวก่อน แล้ว fallback ดาวล้วน / ตัวหลัก
    if (raw && !raw.count && I[r.base] && I[r.base].count) raw = { lines: raw.lines, upmax: raw.upmax, count: I[r.base].count, plus: I[r.base].plus };
    var dsc = ITEMDESC_ON ? String((raw && raw.desc) || (I[r.base] && I[r.base].desc) || '') : ''; // 
    if (dsc && (!raw || !raw.lines || (!raw.lines.length && !raw.count))) raw = { lines: [], upmax: 0, count: 0 }; // 
    var nm = String(r.name || '').replace(/\s+/g, ' ').trim().toLowerCase(), lastTx = false;
    if (!raw || !raw.lines || (!raw.lines.length && !raw.count)) return null;
    var out = { kind: '', count: raw.count ? raw.count + (raw.plus ? '+' : '') : 0, bonus: [], up: [], text: [], ok: '' }, sec = '';
    var lns = raw.lines;
    if (dsc && skinDyn(dsc)) lns = skinPre(raw.lines); // 
    for (var i = 0; i < lns.length; i++) {
      var t = String(lns[i] || '').replace(/\s+/g, ' ').trim();
      var wasTx = lastTx; lastTx = false;   // ต่อย่อหน้าเฉพาะเมื่อบรรทัดก่อนหน้าเป็นข้อความธรรมดา
      if (!t) { sec = ''; continue; }
      if (t.toLowerCase() === nm) continue;   // ชื่อไอเทมซ้ำกับหัว
      if (!/^\*/.test(t)) t = t.replace(/^[-–—•\s]+/, '');
      var m;
      if (m = /на сервере:\s*([\d\s.,]+\+?)/i.exec(t)) { out.count = out.count || m[1].replace(/[^\d]/g, ''); continue; }
      if (/^(Покупка предмета|Продажа предмета|Введите|В наличии|У вас|Стоимость|Осталось|Уровень улучшения|Улучшение|Установлен|Принадлежн|Верность|Класс качества|Владел|Срок|Прочност|Характеристики|Цена|Ваш)/i.test(t)) continue;   // ค่าของชิ้นที่ถือ/เฉพาะชิ้น ไม่ใช่ของไอเทม
      if (/^Предмет:/i.test(t)) continue;
      if (/^(?:СНЯТЬ|СНЯТИЕ СО СКУПКИ|ИНФОРМАЦИЯ О ПРЕДМЕТЕ|ВЫХОД|ЗАКРЫТЬ)$/i.test(t)) continue;   // หัว/ปุ่มของหน้าต่างเกมที่หลุดเข้ามาเป็นคำอธิบาย
      if (/^(?:(?:RU|EN|UA|KZ)\s+)?(?:(?:КУПИТЬ|ПРОДАТЬ|ОТМЕНА|ЗАКРЫТЬ|ВЫБРАТЬ|НАЗАД|ОК|ДА|НЕТ)\s*)+$/i.test(t)) continue;   // ปุ่มของหน้าต่าง   // แค่ชื่อไอเทม (มีบนหัวอยู่แล้ว)
      if (m = /дополнительно да[её]т\s*(.+)$/i.exec(t)) { out.bonus.push(m[1]); continue; }
      if (/^\*\s*/.test(t)) { out.up.push(t.replace(/^\*\s*/, '')); continue; }
      if (!out.kind && i < 2 && /^[^:]{2,20}:\s*\S/.test(t)) { out.kind = t; continue; }
      if (/специальное свойство/i.test(t)) { out.ok = t; continue; }
      // เกมตัดบรรทัดกลางประโยค -> ต่อบรรทัดที่ติดกันเป็นย่อหน้าเดียว
      if (wasTx && !/^["«]/.test(t)) out.text[out.text.length - 1] += ' ' + t; else out.text.push(t);
      lastTx = true; continue;
    }
    if (dsc) { out.desc = dsc; out.kind = ''; out.extra = descExtra(out.text, dsc); out.paras = skinDyn(dsc) ? skinParas(out.text, dsc) : []; out.text = []; } // 
    return out;
  }
  function infoHtml(r, foot) {   // foot (วัตถุ {h}) = โหมดการ์ดหน้าไอเทมใหม่ : ไม่ใส่หัวเรื่อง, ส่วน "มีในเซิร์ฟ/เก็บได้" ไปไว้ foot.h
    var o = infoOf(r), cap = foot ? '' : '<div class="lvdCap">' + esc(tr('info_title')) + '</div>';
    if (!o) return cap + '<div class="lviNone"><i>ⓘ</i>' + esc(tr('info_none')) + '</div>';
    var h = cap;
    if (o.desc) h += o.pc ? '<div class="lviRich lviPc">' + o.pc + '</div>' : descBlock(o); // 
    if (o.desc) { var xh = ''; for (var xi = 0; xi < o.extra.length; xi++) xh += '<div class="lviTx">' + esc(o.extra[xi]) + '</div>'; if (descCount(o.count)) xh += '<div class="lviTx">' + esc(descCount(o.count)) + '</div>'; if (foot) foot.h = xh; else h += xh; } // 
    if (o.kind) h += '<span class="lviKind">' + esc(o.kind) + '</span>';
    if (o.bonus.length) { h += '<div class="lviH">' + esc(tr('info_bonus')) + '</div>'; for (var i = 0; i < o.bonus.length; i++) h += '<div class="lviBon">' + esc(o.bonus[i].replace(/^\+/, '')) + '</div>'; }
    if (o.up.length) { h += '<div class="lviH">' + esc(tr('info_up')) + '</div>'; for (var j = 0; j < o.up.length; j++) h += '<div class="lviUp">' + esc(o.up[j]) + '</div>'; }
    if (o.text.length) { h += '<div class="lviH">' + esc(tr('info_desc')) + '</div>'; for (var k = 0; k < o.text.length; k++) h += '<div class="lviTx">' + esc(o.text[k]) + '</div>'; }
    if (o.ok) h += '<div class="lviOk">✓ ' + esc(o.ok) + '</div>';
    return h;
  }
  // กราฟเส้นราคารายวัน (SVG ในตัว): โหมดซื้อ = ราคาขายต่ำสุด, โหมดขาย = ราคารับซื้อสูงสุด, เส้นประ = ราคากลาง
  // ป้ายแกน Y: เลือกทศนิยมตามช่วงราคา (กันป้ายซ้ำ 12m 12m เวลาช่วงแคบ)
  function axisK(v, span) {
    var u = v >= 1e9 ? [1e9, 'b'] : v >= 1e6 ? [1e6, 'm'] : v >= 1e3 ? [1e3, 'k'] : [1, ''];
    var dec = span / u[0] < 0.5 ? 2 : span / u[0] < 5 ? 1 : 0;
    return (v / u[0]).toFixed(dec).replace(/\.0+$/, '') + u[1];
  }
  function dayNum(s) { var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(s || ''); return m ? Math.round(Date.UTC(+m[1], +m[2] - 1, +m[3]) / 86400000) : null; }
  function histPts(D, sell) {
    var pts = [];
    for (var i = 0; i < (D || []).length; i++) {
      var x = D[i], v = sell ? x.s : x.b, m = sell ? x.sm : x.bm, n = sell ? x.sn : x.bn, dn = dayNum(x.d);
      if (v && dn != null) pts.push({ d: x.d, dn: dn, v: +(m || v), m: +v, n: n || 0 });
    }
    return pts;
  }
  function hourNum(s) { var m = /^(\d{4})-(\d{2})-(\d{2}) (\d{2})$/.exec(s || ''); return m ? Math.round(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4]) / 3600000) : null; }
  // จุดกราฟแบบแกนเวลา: t = ชั่วโมงนับจาก epoch (เวลามอสโก) ; รายวัน = 00:00 ของวันนั้น
  function histPts2(D, sell, hourly) {
    var pts = [];
    for (var i = 0; i < (D || []).length; i++) {
      var x = D[i], v = sell ? x.s : x.b, m = sell ? x.sm : x.bm, n = sell ? x.sn : x.bn;
      var t = hourly ? hourNum(x.d) : (dayNum(x.d) == null ? null : dayNum(x.d) * 24);
      if (v && t != null) pts.push({ d: x.d, t: t, v: +(m || v), n: n || 0 });
    }
    return pts;
  }
  function fmtT(t, hourly) {
    var d = new Date(t * 3600000), p2 = function (n) { return ('0' + n).slice(-2); };
    var ds = p2(d.getUTCDate()) + '/' + p2(d.getUTCMonth() + 1);
    return hourly ? ds + ' ' + p2(d.getUTCHours()) + ':00' : ds + '/' + d.getUTCFullYear();
  }
  function histChart(vid, W, Ht) {
    // สองเส้นของเกรดที่กำลังดู: เหลือง = ขายถูกสุด, เขียว = รับซื้อสูงสุด (หักค่าธรรมเนียม) ; ปุ่มช่วงเวลา 1 วัน (รายชั่วโมง) / 7 วัน / 30 วัน
    var H = S.hist && S.detail && S.hist.base === String(S.detail.base) ? S.hist : null;
    if (!H) return { svg: '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>' };
    var rng = S.rng || '30d', hourly = rng === '1d';
    var nowH = Math.floor(Date.now() / 3600000) + 3, today = Math.floor(nowH / 24);
    var t0, t1 = hourly ? nowH : today * 24;
    function series(isSell, fee) {   // v = ราคาหลัก (ขายถูกสุด / รับซื้อสูงสุด) หักค่าธรรมเนียมถ้ามี ; raw = ราคาก่อนหัก
      var src = hourly ? ((H.hours || {})[vid]) : H.levels[vid], a = histPts2(src, isSell, hourly), o = [];
      var lim = hourly ? nowH - 24 : (rng === '7d' ? (today - 6) * 24 : (today - 29) * 24);
      for (var i = 0; i < a.length; i++) if (a[i].t >= lim) o.push({ d: a[i].d, t: a[i].t, v: a[i].v * (1 - (fee || 0)), raw: a[i].v, n: a[i].n });
      return o;
    }
    var SELL = '#ffd23f', BUY = '#2fd18b';
    var sellP = series(true, 0), buyP = series(false, BUY_FEE);
    if (sellP.length < 1 && buyP.length < 1) return { svg: '<div class="lvdEmpty">' + esc(tr(hourly ? 'hist_none_h' : 'hist_none')) + '</div>' };
    if (hourly) t0 = nowH - 24;
    else if (rng === '7d') t0 = (today - 6) * 24;
    else {
      var first = Infinity;
      if (sellP.length) first = Math.min(first, sellP[0].t);
      if (buyP.length) first = Math.min(first, buyP[0].t);
      var spanD = Math.min(29, Math.max(6, Math.ceil((t1 - first) / 24 * 1.08)));
      t0 = t1 - spanD * 24;
    }
    var rngT = Math.max(1, t1 - t0);
    var L = 62, R = 14, Tp = 12, B = 26, lo = Infinity, hi = -Infinity;
    function bound(a) { for (var j = 0; j < a.length; j++) { lo = Math.min(lo, a[j].v); hi = Math.max(hi, a[j].v); } }
    bound(sellP); bound(buyP);
    var pad = (hi - lo) * 0.12 || hi * 0.1 || 1; lo = Math.max(0, lo - pad); hi += pad;
    function X(tt) { return L + (W - L - R) * Math.min(1, Math.max(0, (tt - t0) / rngT)); }
    function Y(v) { return Tp + (Ht - Tp - B) * (1 - (v - lo) / (hi - lo)); }
    var g = '', gN = Ht > 260 ? 5 : 3;
    for (var k = 0; k <= gN; k++) {
      var gv = lo + (hi - lo) * k / gN, gy = Y(gv).toFixed(1);
      g += '<line x1="' + L + '" x2="' + (W - R) + '" y1="' + gy + '" y2="' + gy + '" stroke="rgba(255,255,255,.06)"/>' +
        '<text x="' + (L - 8) + '" y="' + gy + '" dy="4" text-anchor="end" fill="#5d6578" font-size="11">' + axisK(gv, hi - lo) + '</text>';
    }
    var xN = hourly ? 4 : (W > 640 ? 6 : 2);
    for (var q = 0; q <= xN; q++) {
      var tq = Math.round(t0 + q * rngT / xN), dtq = new Date(tq * 3600000), p2 = function (n) { return ('0' + n).slice(-2); };
      var lb = hourly ? p2(dtq.getUTCHours()) + ':00' : p2(dtq.getUTCDate()) + '/' + p2(dtq.getUTCMonth() + 1);
      g += '<text x="' + X(tq).toFixed(1) + '" y="' + (Ht - 6) + '" text-anchor="' + (q === 0 ? 'start' : q === xN ? 'end' : 'middle') + '" fill="#5d6578" font-size="11">' + lb + '</text>';
    }
    // เส้นแบบขั้นบันได: ราคาคงเดิมจนกว่าจะเห็นราคาใหม่ (ต่อถึงขอบขวา = ราคาล่าสุดที่เห็น)
    function pathOf(a) { var s = ''; for (var i = 0; i < a.length; i++) { var x = X(a[i].t).toFixed(1), y = Y(a[i].v).toFixed(1); s += i ? 'H' + x + 'V' + y : 'M' + x + ' ' + y; } return s + 'H' + X(t1).toFixed(1); }
    function dotsOf(a, col) { var s = ''; for (var i = 0; i < a.length; i++) s += '<circle cx="' + X(a[i].t).toFixed(1) + '" cy="' + Y(a[i].v).toFixed(1) + '" r="2.4" fill="' + col + '"/>'; return s; }
    var sellLab = tr('hist_lo_s');
    var svg = '<svg class="lvdSvg" width="' + W + '" height="' + Ht + '" viewBox="0 0 ' + W + ' ' + Ht + '" style="position:absolute;left:0;top:0;width:' + W + 'px;height:' + Ht + 'px">' + g;
    if (buyP.length) svg += '<path d="' + pathOf(buyP) + '" fill="none" stroke="' + BUY + '" stroke-width="2" stroke-linejoin="round"/>';
    if (sellP.length) svg += '<path d="' + pathOf(sellP) + '" fill="none" stroke="' + SELL + '" stroke-width="2.3" stroke-linejoin="round"/>';
    svg += dotsOf(buyP, BUY) + dotsOf(sellP, SELL) + '</svg>';
    // โมเดลสำหรับป้ายลอยตอนชี้: ทุกเวลาที่มีจุดของเส้นใดเส้นหนึ่ง + ราคาของแต่ละเส้น ณ เวลานั้น (ค่าล่าสุดก่อนหน้า)
    var ts = {}, i0;
    for (i0 = 0; i0 < sellP.length; i0++) ts[sellP[i0].t] = 1;
    for (i0 = 0; i0 < buyP.length; i0++) ts[buyP[i0].t] = 1;
    var tl = []; for (var tk in ts) tl.push(+tk); tl.sort(function (a, b) { return a - b; });
    function at(a, tt) { var r = null; for (var i = 0; i < a.length; i++) { if (a[i].t <= tt) r = a[i]; else break; } return r; }
    var model = [];
    for (var mi = 0; mi < tl.length; mi++) {
      var sp = at(sellP, tl[mi]), bp = at(buyP, tl[mi]);
      model.push({ x: X(tl[mi]), lab: fmtT(tl[mi], hourly), s: sp ? sp.v : null, ys: sp ? Y(sp.v) : null, b: bp ? bp.raw : null, bn: bp ? bp.v : null, yb: bp ? Y(bp.v) : null });
    }
    var sLast = sellP[sellP.length - 1], bLast = buyP[buyP.length - 1];
    // ตัวเลขข้างป้าย = ราคาปัจจุบันจากรายการร้านของระดับนี้ (ตรงกับตารางด้านล่าง) ; ไม่มีรายการ -> ใช้จุดล่าสุดของกราฟ
    var DD = S.detailData && S.detail && S.detailData.vid === vidOf(S.detail) ? S.detailData : null;
    function curBest(list, isMin) {
      var b = null, bv = String(S.detail ? S.detail.base : '');
      for (var i = 0; i < (list || []).length; i++) {
        if (String(list[i].vid || bv) !== String(vid)) continue;
        var pv = +list[i].price; if (!pv) continue;
        if (b === null || (isMin ? pv < b : pv > b)) b = pv;
      }
      return b;
    }
    var sNow = DD ? curBest(DD.sell, true) : null, bNow = DD ? curBest(DD.buy, false) : null;
    var sShow = sNow !== null ? sNow : (sLast ? sLast.v : null);
    var bShow = bNow !== null ? bNow : (bLast ? bLast.raw : null);
    var bNet = bShow !== null ? Math.round(bShow * (1 - BUY_FEE)) : null;
    var sum = '<div class="lvdSum">' +
      '<span class="lvdLeg"><em style="border-color:' + SELL + '"></em>' + esc(sellLab) + (sShow !== null ? ' <b style="color:' + SELL + '">' + money(sShow) + '</b>' : '') + '</span>' +
      '<span class="lvdLeg"><em style="border-color:' + BUY + '"></em>' + esc(tr('hist_hi_b')) + (bShow !== null ? ' <b style="color:' + BUY + '">' + money(bShow) + '</b>' : '') +
      (BUY_FEE > 0 && bNet !== null ? ' <small style="color:#8a93a8">· ' + esc(tr('fee_net')) + ' ' + money(bNet) + '</small>' : '') + '</span></div>';
    return { svg: svg, sum: sum, model: model };
  }
  function openDetail(vid, pick) {
    var r = null;
    for (var i = 0; i < S.rows.length; i++) if (vidOf(S.rows[i]) === vid) { r = S.rows[i]; break; }
    if (!r) return;
    S.detail = r; S.detailData = null; S.hist = null; S.pick = pick || null; S.lv = null; S.infoOpen = false;
    S.mode = (!r.sell && r.buy) ? 'sell' : 'buy';   // ไอเทมที่มีแต่คนรับซื้อ: มุมมองฝั่งรับซื้อ
    setTimeout(function () {   // server ไม่ตอบ = บอกว่ายังไม่มีประวัติ แทนหมุนค้าง
      if (S.detail === r && !S.hist) { S.hist = { base: String(r.base), levels: {} }; paintDetail(); }
    }, 8000);
    showDetail(true); paintDetail();
    send('lvm|item:' + vid);
  }
  function closeDetail() { S.detail = null; S.detailData = null; S.pick = null; S.lv = null; showDetail(false); }
  function showDetail(on) {
    var l = document.getElementById('lvmList'), p = document.getElementById('lvmPager'), d = document.getElementById('lvmDetail');
    if (l) l.style.display = on ? 'none' : '';
    var so = document.getElementById('lvmSort'); if (so) so.style.display = on ? 'none' : '';   // ปุ่มเรียงใช้กับรายการการ์ดเท่านั้น
    if (d) { d.style.display = on ? '' : 'none'; d.scrollTop = 0; }
    if (p) p.style.visibility = on ? 'hidden' : '';
    if (p && p.parentNode) p.parentNode.classList.toggle('lvmDet', !!on);   // หน้ารายละเอียด: ซ่อนแถบเปลี่ยนหน้าจริง (เดิม visibility:hidden ยังกินที่ ~70px ทำให้ท้ายรายการร้านโดนตัด)
    if (!on) fitRows();
  }
  function paintList() {
    var list = document.getElementById('lvmList'); if (!list) return;
    var q = S.query, rows = [], ns = 0, np = 0, na = 0, cn = {};
    for (var i = 0; i < S.rows.length; i++) {
      var r = S.rows[i];
      if (q && (String(r.name || '').toLowerCase().indexOf(q) < 0) && (String(r.base || '').indexOf(q) < 0)) continue;
      if (r.sell) ns++; if (r.buy) np++; if (r.sell || r.buy) na++;
      if (!sideOf(r)) continue;   // เฉพาะไอเทมที่ผ่านตัวกรอง
      if (!ibPass(r)) continue; // 
      var rc = catOf(r); cn[rc] = (cn[rc] || 0) + 1;
      if (FAV_ON && S.fav[r.base]) cn.fav = (cn.fav || 0) + 1;   // จำนวนของติดดาวที่ผ่านตัวกรอง
      if (FAV_ON && S.cat === 'fav') { if (!S.fav[r.base]) continue; }
      else if (S.cat !== 'all' && rc !== S.cat) continue;
      rows.push(r);
    }
    // sort แบบ stable (CEF ในเกมเป็น Chromium เก่า sort ไม่ stable) = ลำดับไม่สลับไปมาระหว่างหน้า
    if (q) rows = rows.concat(gaPhantoms(q)); // 
    for (var k = 0; k < rows.length; k++) rows[k].__i = k;
    // เรียง: ร้านเยอะสุด / อัปเดตล่าสุด / ชื่อ (ไม่มีเรียงตามราคา/กำไร = ไม่ใช่ที่ล่าดีล)
    var srt = S.sort || 'shops', fl = S.flt;
    function key(r) {
      if (S.avail === 'gone') return srt === 'name' ? 0 : -(parseInt(String(r.gd || '0').replace(/-/g, ''), 10) || 0);   // ล่าสุดก่อน
      if (srt === 'new') return -(fl === 'sell' ? (+r.st || 0) : fl === 'buy' ? (+r.bt || 0) : Math.max(+r.st || 0, +r.bt || 0));
      if (srt === 'name') return 0;
      return -(fl === 'sell' ? (+r.ns || 0) : fl === 'buy' ? (+r.nb || 0) : (+r.ns || 0) + (+r.nb || 0));
    }
    rows.sort(function (a, b) {
      return ((S.fav[b.base] ? 1 : 0) - (S.fav[a.base] ? 1 : 0)) || (key(a) - key(b)) ||
        (srt === 'name' ? (String(a.name).toLowerCase() < String(b.name).toLowerCase() ? -1 : String(a.name).toLowerCase() > String(b.name).toLowerCase() ? 1 : 0) : 0) || (a.__i - b.__i);
    });
    var so = document.getElementById('lvmSort');
    if (so) {
      var sh = '', av = [['now', 'av_now'], ['gone', 'av_gone']];
      for (var ai = 0; ai < av.length; ai++) sh += '<span class="lvmSortB flt' + (S.avail === av[ai][0] ? ' on' : '') + '" data-avail="' + av[ai][0] + '">' + esc(tr(av[ai][1])) + '</span>';
      sh += '<span class="lvmSortSep"></span>';
      var fo = [['all', 'flt_all'], ['sell', 'flt_sell'], ['buy', 'flt_buy']];
      if (S.avail === 'now') {
        for (var fi = 0; fi < fo.length; fi++) sh += '<span class="lvmSortB flt' + (S.flt === fo[fi][0] ? ' on' : '') + '" data-flt="' + fo[fi][0] + '">' + esc(tr(fo[fi][1])) + '</span>';
        sh += '<span class="lvmSortSep"></span>';
      }
      var opts = [['shops', 'sort_shops'], ['new', 'sort_new'], ['name', 'sort_name']]; sh += '<span class="lvmSortL">' + esc(tr('sort_by')) + '</span>';
      for (var oi = 0; oi < opts.length; oi++) sh += '<span class="lvmSortB' + (srt === opts[oi][0] ? ' on' : '') + '" data-sort="' + opts[oi][0] + '">' + esc(tr(opts[oi][1])) + '</span>';
      sh += ibFilterBar(S.rows); // 
      setHtml(so, sh);
    }
    var pages = Math.max(1, Math.ceil(rows.length / PAGE));
    if (S.page >= pages) S.page = pages - 1; if (S.page < 0) S.page = 0;
    var cs = [], from = S.page * PAGE, to = Math.min(rows.length, from + PAGE);
    for (var c = from; c < to; c++) cs.push(card(rows[c]));
    // จำนวนการ์ดเท่าเดิม = เปลี่ยนเฉพาะใบที่ข้อมูลเปลี่ยน (ใบอื่นไม่ถูกแตะ ไม่กะพริบ)
    var oc = list.__cs;
    if (oc && cs.length && oc.length === cs.length && list.children.length === cs.length) {
      for (var ci = 0; ci < cs.length; ci++) if (oc[ci] !== cs[ci]) list.replaceChild(el(cs[ci]), list.children[ci]);
      list.__cs = cs; list.__h = cs.join('');
    } else {
      list.__cs = cs.length ? cs : null;
      setHtml(list, cs.join('') || ('<div class="lvmEmpty">' + esc(tr(FAV_ON && S.cat === 'fav' ? 'fav_empty' : 'none')) + '</div>'));
    }
    var b1 = document.getElementById('lvmBadgeS'); if (b1) b1.textContent = money(na);
    for (var ck = 0; ck < CATS.length; ck++) {
      var cb = document.getElementById('lvmCatN_' + CATS[ck].id), cv = cn[CATS[ck].id] || 0;
      if (cb && cb.textContent !== money(cv)) { cb.textContent = money(cv); cb.parentNode.classList.toggle('zero', !cv); }
    }
    paintPager(pages, rows.length, from, to);
    fitRows();
  }
  // แถบเปลี่ยนหน้าตรงกลางด้านล่าง: ‹ 1 … 4 5 [6] 7 8 … 41 ›
  function paintPager(pages, total, from, to) {
    var pg = document.getElementById('lvmPager'); if (!pg) return;
    if (pages <= 1) { setHtml(pg, ''); pg.style.display = 'none'; return; }
    pg.style.display = '';
    var cur = S.page, h = '', slots = [];
    function btn(p, label, cls) { return '<span class="lvmPg' + (cls ? ' ' + cls : '') + '" data-p="' + p + '">' + label + '</span>'; }
    if (pages <= 7) { for (var p = 0; p < pages; p++) slots.push(p); }
    else if (cur <= 3) slots = [0, 1, 2, 3, 4, -1, pages - 1];
    else if (cur >= pages - 4) slots = [0, -1, pages - 5, pages - 4, pages - 3, pages - 2, pages - 1];
    else slots = [0, -1, cur - 1, cur, cur + 1, -1, pages - 1];
    h += btn(cur - 1, '‹', cur === 0 ? 'off' : '');
    for (var k = 0; k < slots.length; k++) h += slots[k] < 0 ? '<span class="lvmPg gap">…</span>' : btn(slots[k], slots[k] + 1, slots[k] === cur ? 'on' : '');
    h += btn(cur + 1, '›', cur === pages - 1 ? 'off' : '');
    h += '<span class="lvmPgInfo">' + (from + 1) + '–' + to + ' ' + esc(tr('of')) + ' ' + money(total) + '</span>';
    setHtml(pg, h);
  }
  function goPage(p) { S.page = p; paintList(); var l = document.getElementById('lvmList'); if (l) l.scrollTop = 0; }

  function bindLangs(root) {
    var dd = root.querySelector('.lvmLangDd'); if (!dd) return;
    var cur = dd.querySelector('.lvmLangCur'), menu = dd.querySelector('.lvmLangMenu');
    cur.onclick = function (e) { e.stopPropagation(); menu.classList.toggle('open'); };
    var opts = dd.querySelectorAll('.lvmLangOpt');
    for (var i = 0; i < opts.length; i++) opts[i].onclick = function (e) {
      e.stopPropagation(); S.lang = this.getAttribute('data-l'); send('lvm|lang:' + S.lang); render();
    };
    if (!document.__lvmLangClose) {
      document.__lvmLangClose = 1;
      document.addEventListener('click', function () {
        var m = document.querySelector('.lvmLangMenu.open'); if (m) m.classList.remove('open');
      });
    }
  }

  function root() { return document.getElementById('lvmRoot'); }
  // ชื่อเซิร์ฟจาก hostname เช่น "Arizona Role Play | Home" -> Home; เลขถ้ามีในชื่อ เช่น [33] / #33 / 33
  // เลขเซิร์ฟ Arizona ตามชื่อ (จากรายชื่อเซิร์ฟของลันเชอร์) -> โลโก้ทางการของเซิร์ฟ
  var SRVNUM = {"phoenix":1,"tucson":2,"scottdale":3,"chandler":4,"brainburg":5,"saint-rose":6,"mesa":7,"red-rock":8,"yuma":9,"surprise":10,"prescott":11,"glendale":12,"kingman":13,"winslow":14,"payson":15,"gilbert":16,"show low":17,"casa-grande":18,"page":19,"sun-city":20,"queen-creek":21,"sedona":22,"holiday":23,"wednesday":24,"yava":25,"faraway":26,"bumble bee":27,"christmas":28,"mirage":29,"love":30,"drake":31,"space":32,"home":33};
  var SRVICO = 'https://cdn.azresources.cloud/projects/arizona-rp/assets/images/project_icons/';
  var SRVICON = { vicecity: 'vc' };   // เซิร์ฟพิเศษที่ไม่มีเลข: ชื่อไฟล์ไอคอนบน CDN (Vice City = vc.webp, สกุลเงิน VC ไม่ใช่ SA)
  var SRVNORM = null;   // SRVNUM with only a-z in the names: casa-grande / saint-rose / sun-city / bumble bee ... match their hostnames
  function srvNum(name) {
    if (!SRVNORM) { SRVNORM = {}; for (var n in SRVNUM) SRVNORM[n.replace(/[^a-z]/g, '')] = SRVNUM[n]; }
    return SRVNORM[String(name || '').toLowerCase().replace(/[^a-z]/g, '')] || '';
  }
  // กุญแจเซิร์ฟ (hostname ที่ถูกตัดเหลือ 16 ตัว เช่น "phoenix.arizona-") -> ชื่อ / เลข
  function keyParts(key) {
    key = String(key || '');
    if (/^\d+\.\d+\.\d+\.\d+/.test(key)) return { short: key, num: '', key: key };
    var lb = key.split('.')[0].toLowerCase();
    var num = String(srvNum(lb));
    var short = lb.replace(/(^|[-\s])([a-z])/g, function (m, a, b) { return a + b.toUpperCase(); });
    return { short: short || key, num: num, key: key };
  }
  function srvLogo(num, short) {
    var ico = num || SRVICON[String(short || '').toLowerCase().replace(/[^a-z]/g, '')] || '';   // เลข หรือชื่อไอคอนพิเศษ (vc)
    return '<span class="lvmSrvNo">' + esc(num || (String(short).charAt(0) || '?').toUpperCase()) +
      (ico ? '<img src="' + SRVICO + esc(ico) + '.webp" onerror="this.parentNode.removeChild(this)">' : '') + '</span>';
  }
  function isOwnKey(k) { var o = String((S.srv || {}).own || ''); k = String(k || ''); return !!o && (k === o || k === o.slice(0, 16)); }
  function nowS() { return Date.now() / 1000 + (S.skew || 0); }
  function minLeft(v) {
    if (!v || !v.t) return '—';
    var left = v.t + (+v.every || 600) - nowS();
    return left <= 0 ? '…' : String(Math.ceil(left / 60));
  }
  // วงนับถอยหลัง: ค่าคงที่ ณ ตอนนี้ (ไม่ใช้อนิเมชันต่อเนื่อง 600 วิ — เกมวาดใหม่ทุกเฟรมแล้วกะพริบ); tickSrv ขยับทุก 15 วิ
  function ringOff(v) { var ev = +v.every || 600, el = v.t ? Math.max(0, Math.min(ev, nowS() - v.t)) : ev; return (100.53 * el / ev).toFixed(1); }
  function ringHtml(v) {
    var ev = +v.every || 600, el = v.t ? Math.max(0, Math.min(ev, nowS() - v.t)) : ev;
    var busy = S.pull && S.pull.s === 'run';
    return '<span class="lvmRing' + (busy ? ' busy' : '') + '" data-pull="1" title="' + esc(tr('pull_now')) + '"><svg viewBox="0 0 40 40"><circle class="bg" cx="20" cy="20" r="16"/>' +
      (v.t ? '<circle class="fg" cx="20" cy="20" r="16" style="stroke-dashoffset:' + ringOff(v) + '"/>' : '') +
      '</svg><b id="lvmSrvMin">' + esc(minLeft(v)) + '</b><small>' + esc(tr('min_u')) + '</small></span>';
  }
  function pickSrv(k) {
    if (isOwnKey(k)) k = '';
    var cur = (S.srv && +S.srv.view) ? String(S.srv.key || '') : '';
    if (k === cur) return;
    send('lvm|srv:' + k);
    if (S.detail) closeDetail();
    S.rows = []; paintList(); paintHome();
  }
  function srvMenuHtml() {
    var h = '<div class="lvmSH">' + esc(tr('srv_pick')) + '</div>', L = S.srvList, v = S.srv || {};
    if (!L) return h + '<div class="lvmSE">' + esc(tr('srv_load')) + '</div>';
    var items = [], hasOwn = false;
    for (var i = 0; i < L.length; i++) {
      var k = String(L[i].key || ''), own = isOwnKey(k);
      if (!k || (!own && /^\d+\.\d+\.\d+\.\d+/.test(k))) continue;
      if (own) { if (hasOwn) continue; hasOwn = true; }
      items.push({ key: k, shops: +L[i].shops || 0, t: +L[i].t || 0, own: own, old: !!L[i].old });
    }
    if (!hasOwn && v.own) items.unshift({ key: String(v.own), shops: null, t: 0, own: true });
    items.sort(function (a, b) { return (b.own ? 1 : 0) - (a.own ? 1 : 0); });
    for (var j = 0; j < items.length; j++) {
      var it = items[j], P = keyParts(it.key);
      var on = it.own ? !+v.view : (+v.view && it.key === String(v.key));
      h += '<div class="lvmSI' + (on ? ' on' : '') + (it.old ? ' old' : '') + '" data-srv="' + esc(it.own ? '' : it.key) + '">' + srvLogo(P.num, P.short) +
        '<div class="tx"><b>' + esc(P.short) + (P.num ? ' <i>#' + esc(P.num) + '</i>' : '') + '</b><small>' +
        (it.shops === null ? '—' : it.old ? esc(tr('srv_old')) + (it.t ? ' · ' + esc(ago(it.t)) : '') : money(it.shops) + ' ' + esc(tr('srv_n')) + (it.t ? ' · ' + esc(ago(it.t)) : '')) + '</small></div>' +
        (it.own ? '<em>' + esc(tr('srv_mine')) + '</em>' : '') + (on ? '<b class="ck">✓</b>' : '') + '</div>';
    }
    if (items.length < 2) h += '<div class="lvmSE">' + esc(tr('srv_none')) + '</div>';
    return h;
  }
  function paintSrvMenu() { var m = document.getElementById('lvmSrvMenu'), w = document.getElementById('lvmChipW'); if (m && w && w.classList.contains('open')) setHtml(m, srvMenuHtml()); }
  function srvMenu(on) {
    var w = document.getElementById('lvmChipW'); if (!w) return;
    if (on === undefined) on = !w.classList.contains('open');
    if (on && !w.classList.contains('open')) { S.srvList = null; send('lvm|srvlist'); }
    w.classList.toggle('open', !!on);
    if (on) { var m = document.getElementById('lvmSrvMenu'); if (m) setHtml(m, srvMenuHtml()); }
  }
  function srvParts() {
    var v0 = S.srv || {};
    if (+v0.view) { var Q = keyParts(v0.key); return { raw: Q.key, short: Q.short, num: Q.num, key: Q.key }; }
    var v = S.srv || {}, raw = String(v.name || '').replace(/\s+/g, ' ').trim();
    var short = (/\|\s*([^|]+)$/.exec(raw) || [])[1] || raw || String(v.key || '?');
    var num = (/(?:\[|#|№)\s*(\d{1,3})/.exec(raw) || /\b(\d{1,3})\b/.exec(short) || [])[1] || '';
    short = short.replace(/[\[#№]?\s*\d{1,3}\s*\]?/, '').trim() || short;
    var k = short.toLowerCase().replace(/[_\s]+/g, ' ').trim();
    if (!num) num = String(srvNum(k));
    if (!num) {   // ชื่อเกมไม่ใช่ชื่อเซิร์ฟ (เช่นช่วงอีเวนต์ hostname เปลี่ยนเป็น "XPayday!"): ใช้ชื่อจากกุญแจเซิร์ฟแทน ถ้ากุญแจเป็นเซิร์ฟที่รู้จัก
      var K = keyParts(v.key);
      if (K.num) return { raw: raw, short: K.short, num: K.num, key: K.key };
    }
    return { raw: raw, short: short, num: num, key: String(v.key || '') };
  }
  function srvHtml() {
    var v = S.srv, P = srvParts();
    if (!v) return '<div class="lvmSrvC">' + esc(tr('srv_wait')) + '</div>';
    return '<div class="lvmSrvC">' +
      '<div class="lvmSrvH">' + srvLogo(P.num, P.short) + '<div style="min-width:0"><b>' + esc(P.short) + (P.num ? ' <span style="color:#5d6578">#' + esc(P.num) + '</span>' : '') + '</b><small title="' + esc(P.raw) + '">' + esc(+v.view ? tr('srv_viewing') : (P.raw || P.key)) + '</small></div></div>' +
      '<div class="lvmSrvT">' + ringHtml(v) + '<div><i>' + esc(tr('srv_upd')) + '</i><b id="lvmSrvAgo">' + esc(agoTxt(v)) + '</b></div></div>' +
      '<div class="lvmSrvL" title="' + esc(tr('srv_shops')) + '">' + icon('shop') + '<b>' + money(+v.shops || 0) + '</b></div>' +
      (+v.view ? '<div class="lvmSrvBack" data-srvback="1">← ' + esc(tr('srv_back')) + '</div>' : '') +
    '</div>';
  }
  function chipsHtml() {
    var v = S.srv, P = srvParts(), fresh = v && v.t && (Date.now() / 1000 - v.t) < 3 * (+v.every || 60);
    if (!v) return '';
    var cn = connInfo();
    return '<span class="lvmChip pick' + (+v.view ? ' view' : '') + '" data-pick="1" title="' + esc(cn ? cn.txt : tr('srv_pick')) + '"><i class="dot' + (cn ? ' ' + cn.lv : (fresh ? '' : ' off')) + '"></i>' + esc(P.short) + (P.num ? ' <b>#' + esc(P.num) + '</b>' : '') + '<i class="cv">' + icon('caret') + '</i></span>' +
      '<span class="lvmChip" title="' + esc(tr('srv_shops')) + '">' + icon('shop') + '<b>' + money(+v.shops || 0) + '</b></span>';
  }
  // วาดการ์ด/ป้ายใหม่เฉพาะตอนข้อมูลเปลี่ยน (ชื่อ/จำนวนร้าน/รอบดึง/ภาษา); ทุกวินาทีแค่เปลี่ยนตัวเลข
  var srvSig = '';
  function paintSrv(force) {
    var v = S.srv, sig = v ? [v.name, v.key, v.view, v.shops, v.t, v.every, v.gate, S.pull && S.pull.s, S.lang].join('|') : 'none|' + S.lang;
    var e = document.getElementById('lvmSrv'), c = document.getElementById('lvmChips');
    if (force || sig !== srvSig || (e && !e.firstChild)) {
      srvSig = sig;
      if (e) e.innerHTML = srvHtml();
      setHtml(c, chipsHtml());
      return;
    }
    setHtml(c, chipsHtml());
    tickSrv();
  }
  // ไม่มีนับถอยหลังรายวินาที (หน้าเกมเปลี่ยนทุกวินาที = การ์ดกะพริบ): เปลี่ยนแค่ "อัปเดตล่าสุด" ตอนข้อความเปลี่ยน
  function agoTxt(v) {   // ข้อความ "อัปเดตล่าสุด": กำลังดึง / ยังไม่ได้ดึง / x นาทีที่แล้ว
    if (S.pull && S.pull.s === 'run') return tr('pull_busy');
    return v.t ? ago(v.t) : (+v.gate ? tr('pull_wait') : '—');
  }
  function tickSrv() {
    if (ERRDOT_ON && S.srv) { var cw = document.getElementById('lvmChips'); if (cw) setHtml(cw, chipsHtml()); }   // สถานะเชื่อมต่อเปลี่ยนตามเวลา (ส้ม/แดง)
    var v = S.srv, b = document.getElementById('lvmSrvAgo'); if (!v || !b) return;
    var ag = agoTxt(v);
    if (b.textContent !== ag) b.textContent = ag;
    var m = document.getElementById('lvmSrvMin'), ml = minLeft(v);   // เปลี่ยนแค่ตอนเลขนาทีเปลี่ยน (ไม่กะพริบ)
    if (m && m.textContent !== ml) m.textContent = ml;
    var fg = document.querySelector && document.querySelector('#lvmRoot .lvmRing .fg');
    if (fg && fg.style) { var ro = ringOff(v); if (fg.__o !== ro) { fg.__o = ro; fg.style.strokeDashoffset = ro; } }
  }
  // สคริปต์ถูกโหลดใหม่ทุกครั้งที่เปิดหน้า: ล้างตัวจับเวลาของรอบก่อน ไม่งั้นหลายตัวแย่งเขียนข้อความเดียวกัน = กะพริบ
  if (window.__lvmTick) clearInterval(window.__lvmTick);
  window.__lvmTick = setInterval(tickSrv, 15000);
  var ICO = {
    shop: '<path d="M4 9l1.5-5h13L20 9"/><path d="M4 9a2.7 2.7 0 0 0 5.3 0 2.7 2.7 0 0 0 5.4 0 2.7 2.7 0 0 0 5.3 0"/><path d="M5 11v9h14v-9"/><path d="M10 20v-5h4v5"/>',
    home: '<path d="M3 11l9-7 9 7"/><path d="M5 10v10h14V10"/>',
    car: '<path d="M4 16v-4l2-5h12l2 5v4"/><path d="M3 16h18"/><circle cx="7.5" cy="17.5" r="1.5"/><circle cx="16.5" cy="17.5" r="1.5"/><path d="M6 12h12"/>',
    cart: '<path d="M3 4h2l2.4 11h10.2L20 8H6.2"/><circle cx="9" cy="19" r="1.4"/><circle cx="17" cy="19" r="1.4"/>',
    caret: '<path d="M8 10l4 4 4-4"/>',
    sliders: '<path d="M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1"/><circle cx="15" cy="6" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="17" cy="18" r="2"/>',
    menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
    upd: '<path d="M12 4v11M7.5 10.5L12 15l4.5-4.5"/><path d="M5 19h14"/>',
    sync: '<path d="M20 11a8 8 0 0 0-14.3-4.5L4 8.5M4 4v4.5h4.5"/><path d="M4 13a8 8 0 0 0 14.3 4.5l1.7-2M20 20v-4.5h-4.5"/>',
    share: '<circle cx="6" cy="12" r="2.3"/><circle cx="18" cy="6" r="2.3"/><circle cx="18" cy="18" r="2.3"/><path d="M8 11l8-4M8 13l8 4"/>',
    logout: '<path d="M15 4h3a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-3"/><path d="M10 8l-4 4 4 4M6 12h10"/>',
    acc: '<circle cx="12" cy="13" r="5"/><path d="M9.5 8.5L8 3h8l-1.5 5.5M12 11v2l1.3 1"/>',
    skin: '<circle cx="12" cy="8" r="3.6"/><path d="M5 20c.8-4 3.6-6 7-6s6.2 2 7 6"/>',
    clothes: '<path d="M8 4l4 2 4-2 4 3-2.5 3.5L16 9.5V20H8V9.5L6.5 10.5 4 7z"/>',
    veh: '<path d="M4 15l1.6-5h12.8l1.6 5v3H4z"/><circle cx="7.5" cy="18" r="1.5"/><circle cx="16.5" cy="18" r="1.5"/><path d="M6.5 10l1.2-3h8.6l1.2 3"/>',
    tuning: '<path d="M14.5 5.5a4 4 0 0 0-5 5L4 16l4 4 5.5-5.5a4 4 0 0 0 5-5l-2.5 2.5-2.5-.5-.5-2.5z"/>',
    gun: '<circle cx="12" cy="12" r="7"/><path d="M12 3v4M12 17v4M3 12h4M17 12h4"/><circle cx="12" cy="12" r="1.2"/>',
    improv: '<path d="M12 3l2.6 5.4 5.9.8-4.3 4.1 1 5.8L12 16.4 6.8 19.1l1-5.8L3.5 9.2l5.9-.8z"/>',
    box: '<path d="M4 8l8-4 8 4v8l-8 4-8-4z"/><path d="M4 8l8 4 8-4M12 12v8"/>',
    food: '<rect x="4" y="6" width="16" height="13" rx="2"/><path d="M9 6V4h6v2M12 9.5v6M9 12.5h6"/>',
    prop: '<path d="M4 20V10l8-6 8 6v10z"/><path d="M10 20v-5h4v5"/>',
    flag: '<path d="M4 15s1-1 4-1 5 2 8 2 4-1 4-1V3s-1 1-4 1-5-2-8-2-4 1-4 1z"/><path d="M4 22v-7"/>',
    pin: '<path d="M12 21s-7-6.2-7-11.5a7 7 0 0 1 14 0C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.4"/>',
    star: '<path d="M12 3.5l2.7 5.5 6 .9-4.4 4.2 1 6L12 17.2 6.7 20.1l1-6L3.3 9.9l6-.9z"/>',
    other: '<circle cx="6" cy="12" r="1.4"/><circle cx="12" cy="12" r="1.4"/><circle cx="18" cy="12" r="1.4"/>',
    coin: '<circle cx="12" cy="12" r="8"/><path d="M14.8 9.2c-.5-.8-1.6-1.3-2.8-1.3-1.7 0-2.8.9-2.8 2s1 1.7 2.8 2.1 2.8 1 2.8 2.1-1.2 2-2.8 2c-1.3 0-2.4-.5-2.9-1.4M12 6.5v1.4M12 16.1v1.4"/>'
  };
  function setCatOpen(on) {
    S.catOpen = !!on;
    try { localStorage.setItem('lvmCatOpen', on ? '1' : '0'); } catch (e) {}
    var w = document.getElementById('lvmCats'), p = document.getElementById('lvmCatPar');
    if (w) w.classList.toggle('shut', !on);
    if (p) p.classList.toggle('open', !!on);
  }
  // ===== เมนูบัญชี (สามขีด): อัปเดต / ดึงข้อมูล / แชร์ข้อมูล / Discord / ออกจากระบบ (มียืนยัน) =====
  // ===== หน้าต่างอัปเดต: มีอะไรใหม่ -> กดอัปเดต -> ไฟล์ทีละไฟล์ (วงหมุน -> ✓) -> เสร็จ แล้วสคริปต์โหลดใหม่ =====
  function kb(n) { n = +n || 0; return n >= 1048576 ? (n / 1048576).toFixed(1) + ' MB' : Math.max(1, Math.round(n / 1024)) + ' KB'; }
  function updHtml(intro) {
    if (NOTIF_ON && S.inboxOpen) return inboxHtml(intro);
    if (NOTIF_ON && S.setOpen) return settingsHtml(intro);
    if (S.clog) return clogHtml(intro);
    var u = S.upd; if (!u) return '';
    var st = u.s, files = u.files || [], notes = u.notes || [], h = '';
    h += '<div class="lvmUw' + (intro ? ' intro' : '') + '"><div class="lvmUwC"><div class="lvmUwH"><img src="' + LOGO + '" alt=""><div><b>' + esc(tr('uw_title')) + '</b><small>' +
      esc(u.cur || '') + (u.ver ? ' → <em>' + esc(u.ver) + '</em>' : '') + '</small></div></div>';
    if (st === 'check') return h + '<div class="lvmUwM"><i class="sp"></i>' + esc(tr('u_check')) + '</div></div></div>';
    if (st === 'latest') return h + '<div class="lvmUwM ok">✓ ' + esc(tr('uw_latest')) + '</div><div class="lvmUwB"><div data-uw="close">' + esc(tr('uw_close')) + '</div></div></div></div>';
    if (st === 'ask' || notes.length) {
      h += '<div class="lvmUwS">' + esc(tr('uw_new')) + '</div><div class="lvmUwN">';
      if (!notes.length) h += '<ul><li>' + esc(tr('uw_nonotes')) + '</li></ul>';
      for (var i = 0; i < notes.length; i++) {
        var n = notes[i], L = n[S.lang] || n.en || n.th || [];
        h += '<h4>v' + esc(n.v) + (n.date ? '<span>' + esc(n.date) + '</span>' : '') + '</h4><ul>';
        for (var j = 0; j < L.length; j++) h += '<li>' + esc(L[j]) + '</li>';
        h += '</ul>';
      }
      h += '</div>';
    }
    if (files.length) {
      h += '<div class="lvmUwS">' + esc(tr('uw_files')) + '</div>';
      var a = +u.a || 0;
      for (var k = 0; k < files.length; k++) {
        var cls = '', lab = tr('uw_wait'), idx = k + 1;
        if (st === 'dl') { if (idx < a) { cls = 'ok'; lab = tr('uw_ok'); } else if (idx === a) { cls = 'run'; lab = tr('uw_dl'); } }
        else if (st === 'apply') { cls = 'run'; lab = tr('uw_inst'); }
        else if (st === 'done') { cls = 'done'; lab = tr('uw_done_f'); }
        else if (st === 'err') { cls = idx < a ? 'ok' : ''; lab = idx < a ? tr('uw_ok') : '—'; }
        else if (st === 'ask') { lab = ''; }
        h += '<div class="lvmUwF ' + cls + '"><i class="ic"></i><span class="nm">' + esc(files[k].path) + '</span><span class="sz">' + kb(files[k].size) + '</span><span class="st">' + esc(lab) + '</span></div>';
      }
    }
    if (st === 'dl' || st === 'apply' || st === 'done') {
      var tot = files.length || 1, got = st === 'dl' ? Math.max(0, (+u.a || 1) - 1) : tot;
      var pct = st === 'done' ? 100 : st === 'apply' ? 92 : Math.round(got / tot * 85) + 5;
      h += '<div class="lvmUwP"><i style="width:' + pct + '%"></i></div>';
    }
    if (st === 'done') h += '<div class="lvmUwM ok">✓ ' + esc(tr('uw_done')) + '</div>';
    if (st === 'err') h += '<div class="lvmUwM bad">✕ ' + esc(tr('uw_err')) + (u.a ? ' (' + esc(u.a) + ')' : '') + '</div><div class="lvmUwB"><div data-uw="close">' + esc(tr('uw_close')) + '</div><div class="go" data-uw="retry">' + esc(tr('uw_retry')) + '</div></div>';
    if (st === 'ask') h += '<div class="lvmUwB"><div data-uw="no">' + esc(tr('uw_later')) + '</div><div class="go" data-uw="go">' + esc(tr('uw_go')) + '</div></div>';
    return h + '</div></div>';
  }
  function clogHtml(intro) {   // หน้าประวัติเวอร์ชัน (ใช้กล่องเดียวกับหน้าต่างอัปเดต)
    var notes = S.changelog || [];
    var h = '<div class="lvmUw' + (intro ? ' intro' : '') + '"><div class="lvmUwC"><div class="lvmUwH"><img src="' + LOGO + '" alt=""><div><b>' + esc(tr('clog_title')) + '</b><small>' + esc(tr('clog_sub')) + '</small></div></div>';
    if (!notes.length) h += '<div class="lvmUwM"><i class="sp"></i>' + esc(tr('clog_load')) + '</div>';
    else {
      h += '<div class="lvmUwN">';
      for (var i = 0; i < notes.length; i++) {
        var n = notes[i], L = n[S.lang] || n.en || n.th || [];
        h += '<h4>v' + esc(n.v) + (n.date ? '<span>' + esc(n.date) + '</span>' : '') + '</h4><ul>';
        for (var j = 0; j < L.length; j++) h += '<li>' + esc(L[j]) + '</li>';
        h += '</ul>';
      }
      h += '</div>';
    }
    return h + '<div class="lvmUwB"><div data-uw="close">' + esc(tr('uw_close')) + '</div></div></div></div>';
  }
  function paintUpd() {
    var e = document.getElementById('lvmUw'); if (e) setHtml(e, updHtml(!e.firstChild));
    if (NOTIF_ON) { var pn = document.querySelector('#lvmRoot .lvmPanel'); if (pn && pn.classList) pn.classList.toggle('quiet', !!S.inboxOpen); }   // อ่านประกาศ: หยุดอนิเมชันทั้งหน้าต่าง (กันกะพริบตอนเลื่อน)
  }
  // สถานะอัปเดตจาก Lua (LVM.upd): check / dl a/b / done / err / latest
  function updLine(upd, lat) {
    var u = S.upd;
    if (u && u.s === 'check') return tr('u_check');
    if (u && u.s === 'dl') return tr('u_dl') + ' ' + u.a + '/' + u.b + '…';
    if (u && u.s === 'done') return tr('u_done');
    if (u && u.s === 'err') return tr('u_err');
    return upd ? tr('m_new') + ' ' + lat : tr('m_latest');
  }
  // มีเวอร์ชันใหม่ไหม: รุ่นอัปเดตเอง = S.latest (กองกลาง/GitHub), รุ่น static = S.newVer (ตรวจผ่าน arz-wiki) ; ใช้กับจุดแดงที่ปุ่มสามขีดและแถวเวอร์ชันในเมนู
  function newerInfo() {
    var p = S.profile || {}, ver = p.ver || '';
    if (!ver) return null;
    if (S.latest && verNewer(S.latest, ver)) return { v: S.latest, man: false };
    if (S.newVer && S.newVer.v && verNewer(S.newVer.v, ver)) return { v: S.newVer.v, man: true };
    return null;
  }
  function syncNewDot() { var b = document.querySelector && document.querySelector('#lvmRoot .lvmBurger'); if (b && b.classList) b.classList.toggle('hasNew', !!newerInfo()); if (NOTIF_ON) paintBell(); }
  function verNewer(a, b) {   // a ใหม่กว่า b ?
    a = String(a || '').split('.'); b = String(b || '').split('.');
    for (var i = 0; i < Math.max(a.length, b.length); i++) { var x = +a[i] || 0, y = +b[i] || 0; if (x !== y) return x > y; }
    return false;
  }
  function mkCur() { return (MK_OPTS.length > 1 && S.mk !== 'orig') ? 'custom' : 'orig'; }
  function setMapSection() {   // หมวด "แผนที่ / หมุด": เลือกแบบหมุดของปุ่ม "ไปที่ร้าน"
    var cur = mkCur();
    return '<div class="lvmSetS">' + esc(tr('mk_sec')) + '</div><div class="lvmOptPicker"><div class="lvmOptChoices">' + MK_OPTS.map(function (m) {
      return '<button type="button" class="lvmOptChoice' + (cur === m ? ' on' : '') + '" data-act="mk-style" data-mk="' + m + '" aria-pressed="' + (cur === m ? 'true' : 'false') + '">' + esc(tr('mk_' + m)) + '</button>';
    }).join('') + '</div></div><div class="lvmMkH">' + esc(tr('mk_' + cur + '_h')) + '</div>' + (MK_OPTS.length > 1 ? '<div class="lvmMkH">' + esc(tr('mk_check')) + '</div>' : '');
  }
  // ===== หน้าตั้งค่าแบบใหม่ (เมนูหมวดซ้าย + ช่องค้นหา + แถวตั้งค่า ชื่อ/คำอธิบายซ้าย ตัวควบคุมขวา) =====
  // เพิ่มหมวดใหม่: เพิ่มใน setCats() แล้วทำ setRowsFor() ของหมวดนั้น ; ตัวควบคุมใช้ data-act เดิมของหน้าตั้งค่า
  function setCats() {
    var c = [];
    if (FINDI_ON) c.push({ id: 'map', ico: 'pin', n: 'set_tab_map' });
    return c;
  }
  function setSeg(opts, cur, act, attr) {
    return '<div class="lvmSeg">' + opts.map(function (o) {
      return '<button type="button" class="lvmSegB' + (cur === o[0] ? ' on' : '') + '" data-act="' + act + '" data-' + attr + '="' + o[0] + '" aria-pressed="' + (cur === o[0] ? 'true' : 'false') + '">' + esc(o[1]) + '</button>';
    }).join('') + '</div>';
  }
  function setRow(title, desc, ctl, wide) {
    var q = (title + ' ' + (desc || '')).toLowerCase(), hid = S.setQ && q.indexOf(String(S.setQ).toLowerCase()) < 0;
    return '<div class="lvmSetRow' + (wide ? ' wide' : '') + (hid ? ' hid' : '') + '" data-q="' + esc(q) + '"><div class="lvmSetTx"><b>' + esc(title) + '</b>' + (desc ? '<small>' + esc(desc) + '</small>' : '') + '</div>' +
      (wide ? '<div class="lvmSetCt full">' + ctl + '</div>' : '<div class="lvmSetCt">' + ctl + '</div>') + '</div>';
  }
  function setRowsFor(id) {
    var h = '';
    if (id === 'map') {
      var cur = mkCur();
      h += setRow(tr('mk_sec'), tr('mk_' + cur + '_h'), setSeg(MK_OPTS.map(function (m) { return [m, tr('mk_' + m)]; }), cur, 'mk-style', 'mk'));
      if (MK_OPTS.length > 1) h += '<div class="lvmSetNote">' + esc(tr('mk_check')) + '</div>';
    }
    return h;
  }
  function settingsHtmlV2(intro) {
    var cats = setCats(), cur = S.setTab, ok = false, i, k, title = '';
    for (i = 0; i < cats.length; i++) if (cats[i].id === cur) ok = true;
    if (!ok && cats.length) cur = cats[0].id;
    var nav = '<div class="lvmSetSearch"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/></svg><input class="lvmSetQ" type="text" value="' + esc(S.setQ || '') + '" placeholder="' + esc(tr('set_q')) + '"></div>' +
      cats.map(function (c) { return '<button type="button" class="lvmSetNi' + (c.id === cur ? ' on' : '') + '" data-act="set-tab" data-tab="' + c.id + '">' + icon(c.ico) + '<span>' + esc(tr(c.n)) + '</span></button>'; }).join('');
    for (k = 0; k < cats.length; k++) if (cats[k].id === cur) title = tr(cats[k].n);
    return '<div class="lvmUw' + (intro ? ' intro' : '') + '"><div class="lvmUwC lvmSet2"><div class="lvmSetNav">' + nav + '</div>' +
      '<div class="lvmSetMain"><div class="lvmSetHead"><b>' + esc(title) + '</b><button type="button" class="lvmSetX" data-uw="close" aria-label="' + esc(tr('uw_close')) + '">✕</button></div>' +
      '<div class="lvmSetBody">' + setRowsFor(cur) + '</div></div></div></div>';
  }
  var settingsHtml = settingsHtmlV2;   // ใช้แบบใหม่ (รุ่นปล่อยที่ไม่มีบล็อกนี้ ใช้ settingsHtml เดิมข้างบน)
  function menuHtml() {
    var p = S.profile || {}, ver = p.ver || '', ni = newerInfo(), lat = ni ? ni.v : '', upd = !!ni, man = !!(ni && ni.man);
    if (S.menuAsk) {
      return '<div class="lvmMAsk"><b>' + esc(tr('m_logout_q')) + '</b><small>' + esc(tr('m_logout_h')) + '</small>' +
        '<div class="lvmMBtns"><span class="lvmMB" data-act="cancel">' + esc(tr('m_cancel')) + '</span><span class="lvmMB red" data-act="logout2">' + esc(tr('m_logout')) + '</span></div></div>';
    }
    return '<div class="lvmMHead">' + avatarHtml(p) + '<div><b>' + esc(p.name || '') + '</b><small>' + discordSvg('#8f99ff') + esc(tr('m_disc')) + '</small></div></div>' +
      '<div class="lvmMSec">' + esc(tr('m_sec_app')) + '</div>' +
      '<div class="lvmMI' + (upd ? ' hot' : '') + '"' + (upd ? ' data-act="' + (man ? 'opendl' : 'update') + '"' : '') + '><i>' + icon('upd') + '</i><span>' + esc(tr('m_ver')) + ' ' + esc(ver || '?') +
        '<small>' + esc(updLine(upd, lat)) + '</small></span>' + (upd && !(S.upd && /^(check|dl|done)$/.test(S.upd.s)) ? '<em>' + esc(tr(man ? 'btn_dl' : 'm_get')) + '</em>' : (upd ? '' : '<em class="ok">✓</em>')) + '</div>' +
      '<div class="lvmMI" data-act="sync"><i>' + icon('sync') + '</i><span>' + esc(tr('m_sync')) + '<small>' + esc(tr('m_sync_h')) + '</small></span></div>' +
      ((INBOX_CLOG && OUTSIDE_CLOSE) ? '' : '<div class="lvmMI" data-act="changelog"><i>' + icon('upd') + '</i><span>' + esc(tr('m_history')) + '</span><em class="arr">›</em></div>') +   // รุ่น dev: ประวัติเวอร์ชันย้ายไปอยู่ในกล่องการแจ้งเตือน (เอาออกจากเมนู)
      '<div class="lvmMSec">' + esc(tr('m_sec_set')) + '</div>' +
      (NOTIF_ON ? '<div class="lvmMI" data-act="settings"><i>' + icon('sliders') + '</i><span>' + esc(tr('set_t')) + '<small>' + esc(tr('set_h')) + '</small></span><em class="arr">›</em></div>' : '') +
      '<div class="lvmMI" data-act="share"><i>' + icon('share') + '</i><span>' + esc(tr('m_share')) + '<small>' + esc(tr('m_share_h')) + '</small></span><b class="lvmSw' + (p.share ? ' on' : '') + '"></b></div>' +
      '<div class="lvmMI" data-act="discord"><i>' + discordSvg('currentColor') + '</i><span>' + esc(tr('m_discord')) + '</span><em class="arr">›</em></div>' +
      '<div class="lvmMSep"></div>' +
      '<div class="lvmMI red" data-act="logout"><i>' + icon('logout') + '</i><span>' + esc(tr('m_logout')) + '</span></div>';
  }
  // ===== กระดิ่งแจ้งเตือน: ประกาศจากบอท Discord (ส่งมากับ /config) + "มีเวอร์ชันใหม่" ; อ่านแล้วจำไว้ในเครื่อง =====
  var NK_ICO = {
    issue: '<path d="M10.3 3.9 1.8 18a2 2 0 0 0 1.7 3h17a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/><path d="M12 9v4M12 17h.01"/>',
    fixing: '<path d="M14.7 6.3a4 4 0 0 0-5.4 5.4L3 18l3 3 6.3-6.3a4 4 0 0 0 5.4-5.4l-2.5 2.5-2.4-.6-.6-2.4z"/>',
    fixed: '<circle cx="12" cy="12" r="9"/><path d="m8 12 3 3 5-6"/>',
    update: '<circle cx="12" cy="12" r="9"/><path d="M12 16V8M8.5 11.5 12 8l3.5 3.5"/>',
    info: '<path d="m3 11 18-5v12L3 14v-3z"/><path d="M11.6 16.8a3 3 0 1 1-5.8-1.6"/>',   // ประกาศ = โทรโข่ง
    welcome: '<path d="M5.8 11.3 2 22l10.7-3.79"/><path d="M4 3h.01M22 8h.01M15 2h.01M22 20h.01"/><path d="m22 2-2.24.75a2.9 2.9 0 0 0-1.96 3.12c.1.86-.57 1.63-1.45 1.63h-.38c-.86 0-1.6.6-1.76 1.44L14 10"/><path d="m22 13-.82-.33c-.86-.34-1.82.2-1.98 1.11-.11.7-.72 1.22-1.43 1.22H17"/><path d="m11 2 .33.82c.34.86-.2 1.82-1.11 1.98C9.52 4.9 9 5.52 9 6.23V7"/><path d="M11 13c1.93 1.93 2.83 4.17 2 5-.83.83-3.07-.07-5-2-1.93-1.93-2.83-4.17-2-5 .83-.83 3.07.07 5 2Z"/>'
  };
  var STAR_SVG = '<svg viewBox="0 0 24 24" fill="currentColor" stroke="currentColor" stroke-width="1.4" stroke-linejoin="round"><path d="M12 2.8l2.9 5.9 6.5.9-4.7 4.6 1.1 6.5L12 17.6l-5.8 3.1 1.1-6.5L2.6 9.6l6.5-.9z"/></svg>';
  var BELL_SVG = '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/></svg>';
  function lsGet(k) { try { return localStorage.getItem(k) || ''; } catch (e) { return ''; } }
  function lsSet(k, v) { try { localStorage.setItem(k, v); } catch (e) {} }
  function agoText(at) {
    var s = Math.max(0, Date.now() / 1000 - (+at || 0));
    if (s < 60) return tr('ago_now');
    if (s < 3600) return Math.floor(s / 60) + tr('ago_m');
    if (s < 86400) return Math.floor(s / 3600) + tr('ago_h');
    return Math.floor(s / 86400) + tr('ago_d');
  }
  function notifRead() { var r = {}; try { var a = JSON.parse(lsGet('lvmNotifRd') || '[]'); for (var i = 0; i < a.length; i++) r[a[i]] = 1; } catch (e) {} return r; }
  function notifMark(ids) {
    var r = notifRead(), k; for (var i = 0; i < ids.length; i++) r[ids[i]] = 1;
    var a = Object.keys(r); if (a.length > 200) a = a.slice(a.length - 200);
    lsSet('lvmNotifRd', JSON.stringify(a));
  }
  function dupOfClog(txt) { var m = String(txt).match(/v(\d+\.\d+\.\d+)/), cn = S.changelog || []; if (!m) return false; for (var i = 0; i < cn.length; i++) if (cn[i].v === m[1]) return true; return false; }
  // ---- ข้อความประกาศแบบมีลิงก์/รูป (RICH_ON): [ข้อความ](https://…) = ลิงก์ซ่อน กดแล้วมีหน้ายืนยันแสดงลิงก์จริงก่อนเปิดเบราว์เซอร์ ; ![คำอธิบาย](https://…) = รูป/GIF (เฉพาะโฮสต์ที่อนุญาต) ; **ตัวหนา** ; อีโมจิพิมพ์ตรง ๆ ได้ ----
  var RT_IMG_HOSTS = ['cdn.discordapp.com', 'media.discordapp.net', 'media.tenor.com', 'i.imgur.com', 'raw.githubusercontent.com', 'user-images.githubusercontent.com', 'arz.lavkamarket.shop'];
  var RT_ICONS = {   // ไอคอนแพลตฟอร์มที่ใช้กับลิงก์ในประกาศ (วาดเอง/มีในโค้ดอยู่แล้ว ไม่โหลดจากเว็บ)
    github: '<svg viewBox="0 0 16 16" fill="currentColor"><path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27.68 0 1.36.09 2 .27 1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.013 8.013 0 0 0 16 8c0-4.42-3.58-8-8-8z"/></svg>',
    discord: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="' + DPATH + '"/></svg>',
    blast: '<img alt="blast.hk" src="data:image/png;base64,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">',
    wiki: '<img alt="arz-wiki" src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAFkAAABgCAYAAAB2ft7KAAAgA0lEQVR42u19a4xd13Xet9be59zHcMjhDKkHrQclUk6sR2uBtBwbkU3a8iu2UCOJCad17aiu5Udrp0gDFEWNUi7QBHBdBIkR1wpqI84DMYYNUtht/hgFGTRBUkGSLVuULIkSxee8OPf9OI+91+qPfc69d4ZkTIm0SMGzB4fgkHfuOffb66zHt751BthYG2tjbayNtbE21sbaWBtrY71ul6qSqtLr8drpdQCuKa5TACgALv5LiEg3zO/yLZcvAPjk9/x6+Cz2mr3FgpVqnue/BPABIX2jE4ky586ykb/qNHvfJqK2qloichtm+SpchD7/fCXJ80e9quh5S9S54Q9Vs7eUVr+B2iv3wcicO6iqmqt3Tr1T9c5755xPnffDXNWp98MzqsmbLuRKNtZPADhVvSdzruGc87l671RU1alqrqKpqg40d71MVTVzne8ePnzYqipvWPQlrAIsSvP8a4UV505FnfoC5FRFBuqlq2nekCRtuCwfpHk+fGDDml+BFSeqd+ben3PqJVfnnYr6AmCnfc18RzPX0iRb1f5g0YkmmrnuX86rmms127jmLopEHrLMcwp4AhgQKACFQEQgqvAq8OrhSUw/XVUQPvihvPt2IpJrEWi+VnJiAKKqNxvVTwAQFmFWgCFgCACGAnDeI3E5UhU4JuQwQmwiMvr5a/UuvVZ2nYlInchnjDHbvXcgIg5FXjgEChGFE4Xz48OLci/ra5LnH8y0v6ewZrMB8vlVmwyHw51Q/fWidKZx0U9QKEQ8vA8uQ1WhquF7FcrSXKbiej1N3WfX3R0bIE9asYmiT1hjdojAMzMREcovBsMQw3mHLMuCbxYFFBBVgJS6w74S6YOppncTkT906BBvgDy2Yq+qNxDh4yHEgYgm+SuGgsBEYFWoAt57eO8hXiHeQ1XZuczV4vp1EPk1usZ4L3v1KQqSzLl/Fhlzu4N4QzBrSUIt/gR82JrgLhDyDhaCh4IB0+q11Bj7kKh8FcCSqtK1wNTx1c4oOh3dRkSfLX1xMGMOFlxYripAYACEPM/hRSFeAO+hjgAhiILTPBMTmxtTDB8qwOWfdXfBRKT1af8xy7wrh1cGGEVWHI7zL1VDrgcVhQpBRAvX4SEKSpIhsjT5pKpuK9JC+pkEufDF2tLWVoV8DoASBLoG4OIgGbUW9II3fnAfIgL1woPB0Fsb7crz9OOFNdufVUtmIpK6r/5zA3OHRy7j6s6PDtA4TwYU3mXI8hy5c8hzjzx38D6AXMANAiHLE03ywUOqOgfAXe0qkK9WXtxut+dA+rnCYnVsvX7iKDpOKhdwH2GF/NnDS3gNEUy32/WVqr3bI//IteCb+WpZcW2q8omIKz/nkHpALS7kKtb4Zh25i7IYGVmwAuIDrxG+wL1+X7Ns8JuqOnO1fTO/lhasqhEROVWdNUSfBZyyEPEon5gspFGwFlwkcYD3DlmWA8pFekfw8BBSCIWAKCAQGe4PBmqMvSP36ReISADEGpg6et2CXLbsCzBNeUwkxEJEuaoaJ+lXmOPdzucaOIpLPAfOt2TVUGoH16GhAgRgTUSdXleE9Lcyze4nopSIfJk3r7/OkvT/aWyCvYwcd2xO4xa9X+88i9dO5Ri8CTC/6JB+2HL0Di+JMDO/wvOOsomR76AAv4gHFbdCuLqIcu8xTLrTU/Xpv/CafysHDldgfwRg4WLNVx3z0jqxt5clP6BLBHTyuOhJVXUawNwAg+utp90guouAfwTWuwDcZGEtIUKORIwKT1j5OJBd4EYLu0k4u7yERqcDW4lC4gEARov34FB6m8BzWFhEsYWq0/pUnerxFBQkBPQAfYHAP/ReniX1PxbRk95zq1arNYioeyEMjuCI2Yd9JehauKBXB/KElV5UQKLHj1fTG2dvrvDmHZ6zmwDdpQa7AL0VQrcr9KaIqzSGzcFDIBAfTkqGtcyDA4BjkOl8kBUgAs4sLqHRXQsyWZwHMjPDgGA4grUGIKfGGoltxLW4SgwGwwKIAACp76cALQA4AcIpAz4hihfZ2BMW9uRR4OTdRNk/gNU/CDqtv1WKW34y3aplWXZbHMd3iWT3qNKbAOwCMAfQFmPs9Nq3zOHgZZwaCIUbeK3v5QmbXQsyXzBkGEyCHINELwKyAXMgk4giRJGFsQCzwhgCE48skQAwGzImYoOILOKJczpkPuuzsQ3vZZWhLxoyT6viGe/xQhzHxwD0Jnz8RfUfNAkoEckZ1fp1wP0s7n5merP3cidU38CGY6K1Ltwjh0IFUGFIwQOH0E8IPkAuGsT8pcdiBSxZnFpaRKPbRRzHo9yZDZ1vyURgEJgNjDUwDLBhEAGmsPRJ+2ImNWAlYglVJyszEQE2RgwgLl6ZwSGHgnN4Oqvw3ydjvucw+G6d5k7Nz8+bj3zkI+fd/TQJcKrpvRbxlxl4YO2ndPDilZiksLTSFZS0OvFF4LySIJ9cWkSz14GNqyAVkHqw4RHIhs0IdIPCPxf/zwwYY0BE5wFNRIiMmYh1XKKjLFCANARcAQA2xhLDgsEAYohkL6WaHKzbLX96IebPlpE00eQO8vgOG9yUS+5YAQIRGyKBEDMTALOWq6WLVmI/pWR7TdNkMmAWFhkAZgPI2u0VVZD3IDajrR8Bva64YS4zGJAWSToRgSgQUs47MPnAtmIolqPbYzF/nGTdWSL6/fVud7SdLPofIxPf5CRLI2ZLRJaYjCpxeeuPbVMmRJaTu3+hYw2VM/p6dRgLiqoDhUmBiAsr5hBEKWw8szkvqkvBQpegh1ZW+FfnHLTotnjnoSW6E+njqKJUBRGTAoaIIoH3ygpm+9udweCdROQnawQmIp9l2Z2q+gEvmQp87NWHi6RSsUoXJB9fUysGBSdANAHmBbsAaxJcnbBoLShSEYGKwhdtLFE/agLIqHYvKNXCOLyG3qJhQmQjEFlYjkGwyDOYZJg5w3aKNPt11YN8vgM02V0gvzXJB5qkQ3SHXax2VtAbdpFLPiIhgXHf7TXHeHRWXXfeccZZ1jY8mXerrqFIixZX6Q5Cv9AXOSIRlMYVJTREG+IIkY1hjIV4Qpo6tJodLC2dw8lTZ3DyzGmsnGvySmMRg2F7D/CZbUTkDx48OA5g7cGpj1Wrm/7Eefbei/Hew2Vp6KGpgplgjYW1FnFcQWQsDNvix/0E3mUbQ9fe4sX38mqr+zLwLS6h2e3CxhEMI2QNsIXLKDOH4C6EBURFb5A4JNvQEBBHd2mRlXDwtwQGEcEag4gjiALiPQaDIbI0waDbQ3+QwHuBEoGZwYZRqcYwliSOI07T5OT2LXP7Z2ZueKlMKCwAdBu9jpsyea2+yRZIhW6PKiAC5z3SLCkamEAcR4jjGLVKFfVqLeSmiAE4CHz40aKzrzSZKeqrFPlr2WLFmvAwCim67hzBn5oikSRWjAJ+abEIwLKJYJhh2cCEyghJkqLV76Df7aHX7WM4TIuGrSCKYkRRXARQArOFYYbkmVhrqdlon9xyy51LOm5NBu6iXr/+B83G6tLmzXM7JBsWvNaofoQSgQwX4AnSLMdwmKClLUQ2gjEGlUoFmzdNo1KtQsEgEBQeomMQ1nahX6mrWBt+x0F4EmgZvb0hM4okpMUrVKGkgGFYE8FaG3qJTpAMErRaLbTbbfQ6fYh4MDFUQ+pn2MDaapnzjq6F1MNngqlaVZNOjxpnlubpXuo//vij0d69lIcU7rBamqWTx54/9u3V5eZvzV632bk0ZwMLUNg9FSn8GoMMgSAgDsVcLh65OAyTDI1WG5GNsGl6E6ZqU4hji9jaMctSwO9VYEYWTpeQP+sIaACg4vYO6asWuS+BDYVbH4BhCtesBMMGxkQgAqyxIBBEgGF7iHPnVtFsNJAOE7igXELFxrAmBpnJABsCpDW2SOUcLBmoANbEDrmLTp448Vg0Q3+kqvTII4+MPsgktTf7wnPP/dXM1un7pmc25VmeR2meQ1TgxcMVaY0QoL5Q85SWo4CBhfMO3gu8cxARVKtVbJqqoVqtoVatIapUECOCRz7KWi6pSFHAUozTK8uBIIotDBEMKwwZGMMgDoGPGWAqutsKxFGMSqUO5zzSYYJ+b4Bmo4Fuu41kmCN3HpVKSAWNMWAOVj7pkUqg2dAIZCXAMqFirWfx5vTJE81mt7v/Vz768adKXzwqRohIiyplVVU/evTpH/1Ffzi4d9t129MoQpykCSkolEwqgAiIGSQTUZuA3IWy3ViDyBiICrIsxWqaAGiCmVGt1VCvVDG9eRPq1XoRbIKNCmSkp5h0C+UrSmUnj3QYwbqNIRAFl2CKoEVMiLgCn3t02wOcbCyg2+ohzTJkSRqcGTOMsajUqoishZO8sDoq8mAa+/CR/oNGmQkTITI2lzSLzp453XN58i9/5aMff2p+fn5NIbKeuzBFEn3r44//v2/Zin3nLbfc4mwcmW6vT8qADx3hgiAvpKziR2CXOrX1OWzZTaaCByYOJXCtXkWtVsGm6iZEsYWlKOjeCi6OCx1cwNPizMoCWu02KvUaUHzQWqWCShSNrDdNE3Q7ffS6CZrNNtJhCvEOTAZMDGvCRqDISMq0T+DDpjMV2Uoov9VgFA+YGIaCuzIc5cmgF7WWz52a2bLpk2/Z98D35ufn4wMHDmSXxMKp6pa/e+xvftd7eei2nbeismnKu9yZ4A7Gm+QlkOUB6HGJPVmiTi6jNKqYcu9CeqeCyBhUqlVMT29GHMeo1+qwZEfvJ1AYGCw1VtDpdlGp1WGiCJYJ7ATpMEGv20Gn00en00aWORAiRFEMw1xsfEiWDCmYeSKFC5arLDDGjO4dU9wRxOPXsGFU49iLCDVWVjlLku/dcOOO37hnz55n5+fnzYEDB/yl8slcvCeO/vip32yca/z29huuj7dv25ZnLo9c0J6NC2wp2z9B2jpubp4PMutk8cajtMgyQ0TgCpdTrVZRrdQwVaujUq3CGouIK2h0GhgMh7BRFZ1eH2m/j2GzjWF/AIGCYKCiiOJ4LIIpLH78geW8RgEIYDsOwpY5uMSCoFXVwlfbPE2G0eLigka28uX3P/jgfyKiwXqu4ie2n0q1+oEDB+jQoUP/dXV5+Zljx499zQ/znXPXbXdxpWKSLKWyk888llOVaWz59/U4K5VES+kBbChDVGHYwtgYoh5OBL1BD51OGzYyiLiCG7bvAHvG0tkVJMMUA5dDnaAiAJsYtiR7hArNBgKfsf5uKoAcbQCCiyg0YuPipXBXgCKKYjBRPuz1o6XlpcXNM5t+Y9+7PzCvAF3IB19y+0lV6dChQ3zgwAGvqrf94PHHfi/L8gfnbrleNs9s1WQ4NKU/ntQMB4FJqWHT809RcA/lhwIFhWG5MaOsQwMFxsyoxnU0FltoNVqIKjGy3MHEFnnuCspzTNKxMoT9RN0TAtaIYZtUIxXvH65JAuFUpH9lwK1UrCRJgk6zyQD931133PHZW++44+i8zpujjxzVL33pS/KqG6kFJ+oPHz5siei4qh44+tT3/8Ppl09+8YabHLbNbXfDZGidcyNrFpHiwxEu1ncMHcPwEbigDydpyskb2xIjiioQB5x46QTSPMeu3bsRVQRpmiAyBk7GnF5ZKPBkma4SxIkTkE9wpdDi/Nbw2jRSCZGxvt9pm9VGA/V6/avvfO/7v0hEncMHD9r9dMBd0QF2VeVHHiF86UuQl1988VdPnz31+1u3zt44u20uB1GUeQc2FAKgTGjTAOhE64uIRjxBScaM0qMiVeKiAUUgMEWoxtP40ZNPo9VowdoIlWoFN996E1rtZiiUaCLYYoITJjMqCmUiWGPyenTCRYDgWUEMWGsRAa7TXLWtZrM9Nzf3797+rvc9CoQxuP3797srLgko/DTt23fE7ty16390zp175tkXnvtaliTvnN2+3U9Nb6LUpQxiqAkpFzEFWpGxDmQe72zhOgAagVymblCgUpnCiWMnsLraRDWuwTDBuRztdhszW2bQbrdGn0ChcN4X5bwWxaACvM43K02wcBrSNQCqBCbAMKmB+najYYfd3jO33Xbzp+/ee//fFK0lfTVz3PQqNBe2UAFNP//M07+z2mr9q23Xbcfs9lmf5blx3hdBr7DodU3csgBZH+FHIFNwOZVoCr1WH9///g8R2xoismATNi/zOW65+SZYa9AddIK7ApCXFqsKLa5j/Uec9GIiMnZXIESGVNJUOs2mES/zu2+++d/s3Lt34dVY72WJW4jIFX66B+BfHz9+7OmlxYUvs6XpmdlZ79PEQP049cFaIMdgjiuqkoaAClQJlagKyQk/fvYYIhMjjqNRd1oRNuHMmTPYufNWxLYSXBMB1o4315cs4IQLoXVxuLweVYUxrOkg0ebyEjZF0e/c/+EPf5GI5PHHH4/27t2bv+YKov3797uDB5XvuusQ33bb7q83V1Z+/NyLz31DgNtnZraI82AvUniDCZAnbtvQANVJFSKgJvjEKMYzz76ALHWIK/G4FVQQQswMUY+VcyvYceMOdLtdEIeMxGmo3GxJTOnEAM865pqoLM1Z0/4Qy4sLyQ0zs5//hfe/55so0rPLBfiKPLml3Olmr/nms2dOHZqZm9ttGCIAi/iLnmIMcvCfTARRYNPUJpw9tYLnnj2OalQNlgsNhQyFhoBoIOhzl+H6667H5s2b0R/0oQbIXT4qHiaLojXWPIqBCiLSLMuwePqsbJvZ/Mn73/Oebz3+6KPRnocfdldq3uSKiOuOHz9eve2225JmZ/FTuZevO+8BQ3zBruD621UBSwxShbURspTx5BM/LAJgMS+pGqjVCcXHaLxBBTfvvBXMjCRPoBDk3o3aTCWYk3/XNdo6OKOw/W73f7/rve//0L946KHo0UcfdVdyoOeKSP137tyZB8o0f6rT63SI3YxXrzQZ5UYgE6QQpoSSl8EFWRPZKn701FFkWYZqtQotAhNdQHqgSiN3dPbMWezavQtKgZYFh/HgUcnMNFJ+MlOpnwBEkXunW7Zsxdzc3GmX5/Twww/jSk9M8RUcFdME6bSJbETEoSVlDJjXH1wQMWPSxntFFFXx3PMvoNFooBZXztNNnNcpKXo3NrJQLzh75gzq9Tqo6EeuPX84Z8kXhx4fg62BYUPKBGKeIyJ96aWXrrhg/IoOrUSwu9jSVJon3hg2IIHKuhSKihk8GpUcqFbqWFlaxcLpRdQrNZgiA1Et+kak63qEEyJTT2Cy6HX6WF05hy1zs+gNejCG4bXIlyk0TEmDREBFQ0tNAWMt5c6BVG8XkW1EdO5Kg3xFlfbO+XtjUwMRCS5WVpcls7FgjlCp1OCc4qVjLyO2NVg2BbFEr0jjYazFyso55GmGWrUW+GJmKJ9PUBljYAvrttZSnuUKop/v9/u3/DRw4SsxpkBEvqWtrU78Xg933vvSBEdB4MIPAxETSAnPPPM80tRDlSGioFdeIoGZEEcxFhbOggioxBUYMAwFt1EyQzpZfRLBEDEzuc1bZ+pCbi+u0XEGAqBxHv88k7m7l/TEWMuWTWi1W7OGIKeCPrCeMcV1LJ9aQa/ZRSWugWjt1EhJnYYhVV53FJSpUYCDGFBV4XOHpdMLmLZVVE0MEEM5tM/IGBhrwdaCrYGwQIxCWanX6WqaDvaXk7LXGMhHqHijd9SiqSoUQsS0fhtK10oA1AsMGXSaHZx8+RSqtgpT6NmYzSVnliPPSWNRgGWDbDBEY3kFU7U6Yht0FcSFkpMmCNCi2iMmk2QJ9YeD/T30tpd9z2sI5H1eVSMPfZ9DdsH3pDVWrIijCMwGLx0/DmMYxnIQoLCOd+KVqjJooslpDM6triIZDLCpUgNPCF2YGaUNlG6MmSlMqcn1+SD/hXXTBlcX5FKL2027u8D61synsJaJKRAuPPlVCLRhCHGlipdefBndTj80hIomK0+0hkJ/beKgtUcpkeLCtxIRTPl0DDaIbISF02eRDRNUOQqjJUVlWXZDCnEwiBiquYoAeZ5+6JrKk4/giAk9Mf2lyJi6ini6kNyymFBSEcQmxqmTp3D27CKstUWzX4CJwakRkBiDivOOtUF18iEkMlHhnVteQb1SDap7Ihid/NmxXs9LIGV9pver6nRJ715VkFWV9mFfUUbZD5jwmAq6mHhbVVCNKuj3ujhx/OVCtBjGDYgLkCeBLvWaIa7BYO1R/vv5fmmsUTZMGA76WFlexlStFlLDouXP6wbimRlZlknu3M5+2v/F4kLM1bZkIiLppt27veq9ueYAlMZi6XJU1wHiERuL3Hm88MJLRZ5sIBB4OAgplKnIAiaF5sHtGBBYiimo4mAQTFFgjI7CrxOH93MqMNai2Wxj0B1gempTQb+WqicDppF6iFRVothWXZbsDx/xCbraIBfDGvxAxcRzucv9haYPVBXWWlhTwamTpzEcpLAcRCyjQFdIbgkIYI6KvNDZ0EnJ3KS7IGANymvGDcevN9ZiZXkFpAUFqkVzdRQ0GURBVJilKQZJ8g5V3QzscVfCZfBlPcftaY2JaX9EEQjnt6ZLP1mJ6lhZaWDx9AIqNkZZLaPMgWkMsCna9mU24EngWKAm5LoKHTdBIRN+Za1/Xn8dLs+xurKCahxDRcu3gJabGAzCDAcDES/3NjqNu4hIjxw5Yq4Wd0FEJJ0k2WWhbxtoD8XlrmFQVQmWYySDBKdPnEIU18BsQeRBAnh1QKG0hIbh0pLY12LaKIoiGGKB98JEILbkxRsRhQhgjB23r9ak52Zd2R2h2+mgUo0wvXkz+v0+/EgbElwVg0i9+Fq9FkfG7CPQ311NgogAILLubVUztb3jWt6yGpWxaERLHS/HOH3mFLxTGGPD8MvoeQBYE+k9jZvJTIyqrfjBoMfNdpslzdgag0q1glq9rtPT05I7x6kEznP9bVQWGpPfG2WsrpzD1NQ0qrUa+smweCCPFuclEDP1ez3U61MfEpWvXIkHYL9akEVVKXH99whynVDwrvmokbFot1potTpgY+C9jAXbpKOuNBUTgapAzAwm+CxN0FhaMt1OC7Vq9cm6rR/iiPpJf/hgp9l+92C6Z+JaVSvT0zlZE/lCPnYhdzEqUjgMxy4tLGDHLTcjsg6pz4Nf1pEqw+S5Q57nb+2jfw+AJ9dLYX/qIJcFSLvdnotreIfHgBiOQystWE7EUXiqkBMsnV0O/TvLE26kaDuJASmFGTsmxDZS109du7kcrZ5bhLHR3+/Z+9bf3X3PPX9JFFTrqvoHx5999v6Fkwv/ttlpvB/9XrRpy2Y3u22Oc/WcpmkgoJRH94uOGDggtjGc82g0GpiZ3YqsXwgf2QBadK9JvGE1GGYfAvDkkSNH+HL4DPsqg6WP6/xmY7Ejd4kqhFTG2UQmOSqVGhbPLiF3Rd9YFWuHvzAaYK9EVnzqtLW8ZPrtdiQ+fWz3rbf8tz3v/eCfEVFOAObn583Ro0ep0J39NYj+unHq1IPPPf/8F1ZbrQf63S62X3+9r0/VKMtyJj9W3cuEcskjqDN7xYBPrVpFmiWjAqYce/DeI0uT96rqfx5NH72GIBeNY75LRdR7EjZsJsVSbC0azRba3S5MZCCF+p6p1MgVbSVD4p33g3Y76iyvwKXZ8TfccutX9jyw/9tE1ABAOj9v6MABPylLVVU+dOAQzd5003dV9f+cffnlf/Lij5/79ytnzt4ztXka01u25LGJjFPhXHwoy0fau0LKRUCv00FcqYDAUPhxk0uVszQBILuB9k6imRdV5w3RAf9agVwMIvEcE5MhB1KF1zx0jAQYDodoNFpgNqPkX33gGSAekTWqRL7XbNlBu8s+yU7s2HHdH735Xfd9lWjLatkF37Nnj7uQYrL0j4XQZgjgz1X1Oy8+88znTr584jOdldXbDUWY3r7VsbXWiUdEBuRDjqil31ag1WqhVquNnjVVaqa9CoSp2mz2dwB4EfjIa2/JSZ716hSrNQa58xBvAgfgBL3eIBA1JsyRgIoRXa9Sq9a0126bbrtpe93Omc31Td9856/+028Q0QkUbqGYtM8vRWhTqE8NEfUB/BdV/bNjT/7g06dOnvnU6tLyjcKMbdu3+Ti2lOV5kCqXpJM1UCiSNEEcV6BQGIy6J7qycs696c655tXILgQAsv7wyeWlRZqbndOpTXWkWa941K7CmAhRpPBJCkMMZgjI+ywdRAsLZzHo9Ve3TFW+/p63v+MbtZ07jwNByLdv3z7/k7S+F1Oflu9BRGcBHFTVP/7R3z/26cUzS59aObswU9k0hdr0VL6pWmNRGF8okQxxGKMr+oFCwFSl4k+ffNlC9Vgczz4XJktffXZBl1Hx2cXFM99Nsvx9lVqUzW7danvDISdpjiRJ4JyDUQgyL8Pmqk07LTRWz50x1s7fedebf2/HXXedAIBHH300evjhh/3lpEjr22FP/OEfmr2f/nSZjex64m//9gsLi8u/HEfmpnq9jpmtW12lXiMYZoGSZwJFESyzRhB/8oVjxqeJ3P+ud/xyVJ39zuWmcHQ5j4EEsHP53PKfLy0uvNWoYmbrrApDvfdwacq9Zhtpb4DWytJSLTJ/cv99e/873XT7c5O/UuhKgXuRa5z037ufefzJjy0sLnx0qlr9OWaDar2GKI7BzCqkJJqj3+kiz4b9t9x33xcqW6775uUCfFkKojJfVtXZdrv5+ZMvvPTJxuq5N3hxzIaRZ7mD80drlfhPb7j+xv95x549xwDgSkugLuU6n3jiCVtq2lT1Daefff7djdVzv9Zutt7mvJ9mEhB5eMjq7NzW//WP79v7dYpnHrvYk1heU5nW5ECKqm5dXTqzp3mudZtCnIn46O1vvOspIkpLf7mysqIXmxB6LR7+d+TIES4lsKrKGAxuPH7ixO50ONwyVYvaUVx/dscb37isIrhcuewVt5T5+fmLMlXz8/NGDx68Zh59fvDgQT58+LC9mIEdPHiQr9nfjlaCffjwYVv+miDg9fHr6HR+3mz8WqONtbE21sbaWBtrY71+1v8HTa9FHnpeq4kAAAAASUVORK5CYII=">',
    web: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/></svg>'
  };
  function rtUrl(u) { u = String(u || '').trim(); return /^https:\/\/[^\s"'<>\\]{3,400}$/.test(u) ? u : ''; }
  function rtHost(u) { var m = /^https:\/\/([^\/:?#]+)/.exec(u); return m ? m[1].toLowerCase() : ''; }
  function rtInline(t) {
    return esc(t).replace(/\*\*([^*\n]+)\*\*/g, '<b>$1</b>').replace(/`([^`\n]+)`/g, '<code class="rtCode">$1</code>')
      .replace(/\[\[(new|rec|ok):([^\]\n]{1,24})\]\]/g, '<span class="rtB $1">$2</span>');
  }
  var RT_RE = /(!?)\[([^\]\n]{0,120})\]\(([^)\s]{1,400})\)/g;
  function richInline(s) {   // บรรทัดเดียว: ลิงก์ซ่อน / ป้ายไอคอน / รูป / ตัวหนา
    var out = '', last = 0, m;
    RT_RE.lastIndex = 0;
    while ((m = RT_RE.exec(s))) {
      out += rtInline(s.slice(last, m.index)); last = RT_RE.lastIndex;
      var url = rtUrl(m[3]);
      if (!url) { out += esc(m[0]); continue; }
      if (m[1] === '!' && RT_IMG_HOSTS.indexOf(rtHost(url)) >= 0) out += '<img class="rtImg" src="' + esc(url) + '" alt="' + esc(m[2]) + '" loading="lazy" referrerpolicy="no-referrer">';
      else {
        var im = /^icon:(\w+)\s*(.*)$/.exec(m[2]);   // [icon:github GitHub](url) = ป้ายไอคอน
        if (im) out += '<a class="rtChip" data-ib="url" data-u="' + esc(url) + '"><i>' + (RT_ICONS[im[1]] || RT_ICONS.web) + '</i>' + (function (lab) { var pp = lab.split('|'); return esc(pp[0] || rtHost(url)) + (pp[1] ? '<small>' + esc(pp[1]) + '</small>' : ''); })(im[2]) + '</a>';
        else out += '<a class="rtLink" data-ib="url" data-u="' + esc(url) + '">' + esc(m[2] || url) + '</a>';
      }
    }
    return out + rtInline(s.slice(last));
  }
  // บล็อก: บรรทัดขึ้นต้น "> " ต่อกัน = การ์ดหนึ่งใบ ; "-# " = ข้อความเล็กสีจาง (แบบ Discord) ; ที่เหลือเป็นข้อความธรรมดา
  function richText(raw) {
    var s = String(raw == null ? '' : raw);
    if (typeof RICH_ON === 'undefined' || !RICH_ON) return esc(s);
    var L = s.split('\n'), out = '', plain = [], card = null, cardAcc = false, i, ln;
    function flushPlain() { if (!plain.length) return; var t = plain.join('\n').replace(/^\n+|\n+$/g, ''); if (t) out += '<div class="rtP">' + t + '</div>'; plain = []; }
    function flushCard() { if (card) { var onlyIcons = card.every(function (x) { return /^<a class="rtChip"[\s\S]*<\/a>$/.test(x.trim()); }); out += '<div class="rtCard' + (onlyIcons ? ' rtIcons' : '') + (cardAcc ? ' rtAcc' : '') + '">' + card.join(onlyIcons ? ' ' : '<br>') + '</div>'; card = null; cardAcc = false; } }
    for (i = 0; i < L.length; i++) {
      ln = L[i];
      if (/^>> /.test(ln)) { flushPlain(); if (!card) { card = []; cardAcc = true; } card.push(richInline(ln.slice(3))); continue; }
      if (/^> ?/.test(ln)) { flushPlain(); card = card || []; card.push(richInline(ln.replace(/^> ?/, ''))); continue; }
      flushCard();
      if (/^---\s*$/.test(ln)) { flushPlain(); out += '<hr class="rtHr">'; continue; }
      if (/^-# /.test(ln)) { flushPlain(); out += '<div class="rtSub">' + richInline(ln.slice(3)) + '</div>'; continue; }
      if (/^## /.test(ln)) { flushPlain(); out += '<div class="rtH2">' + richInline(ln.slice(3)) + '</div>'; continue; }   // หัวข้อย่อย
      if (/^• /.test(ln)) { flushPlain(); out += '<div class="rtLi"><i>•</i><span>' + richInline(ln.slice(2)) + '</span></div>'; continue; }   // bullet เยื้องแบบ hanging indent
      plain.push(richInline(ln));
    }
    flushPlain(); flushCard();
    return out;
  }
  function plainText(raw) {   // ตัวอย่างสั้นในรายการ: เอาเครื่องหมายลิงก์/รูป/ตัวหนาออก
    var s = String(raw == null ? '' : raw);
    if (typeof RICH_ON === 'undefined' || !RICH_ON) return s;
    s = s.replace(/^---\s*$/gm, '').replace(/^(?:>> ?|> ?|-# |## )/gm, '').replace(/\[\[(?:new|rec|ok):([^\]\n]*)\]\]\s*/g, '').replace(/`([^`\n]+)`/g, '$1');
    return s.replace(/!\[[^\]\n]*\]\([^)\s]*\)/g, '').replace(/\[(?:icon:\w+\s*)?([^\]\n|]*)[^\]\n]*\]\([^)\s]*\)/g, '$1').replace(/\*\*([^*\n]+)\*\*/g, '$1');
  }
  function rtAsk(url) {   // หน้ายืนยันก่อนออกไปเว็บภายนอก: แสดงลิงก์จริง
    url = rtUrl(url); if (!url) return;
    var old = document.getElementById('lvmCf'); if (old && old.parentNode) old.parentNode.removeChild(old);
    var el = document.createElement('div'); el.id = 'lvmCf'; el.className = 'lvmUw'; el.style.zIndex = '90';
    el.innerHTML = '<div class="lvmUwC lvmCfC"><b>' + esc(tr('rt_t')) + '</b><p>' + esc(tr('rt_d')) + '</p><div class="rtReal">' + esc(url) + '</div>' +
      '<div class="rtBtns"><span class="no" data-cf="no">' + esc(tr('rt_no')) + '</span><span class="go" data-cf="go">' + esc(tr('rt_go')) + '</span></div></div>';
    el.onclick = function (e) {
      var t = e.target, c = t && t.getAttribute ? t.getAttribute('data-cf') : '';
      if (c === 'go') send('lvm|openurl:' + url);
      if (c || t === el) { if (el.parentNode) el.parentNode.removeChild(el); }
    };
    (document.getElementById('lvmRoot') || document.body).appendChild(el);
  }
  T.th.rt_t = 'ออกไปยังเว็บภายนอก'; T.ru.rt_t = 'Переход на внешний сайт'; T.en.rt_t = 'Leaving to an external site';
  T.th.rt_d = 'ลิงก์นี้จะเปิดในเบราว์เซอร์ของคุณ ตรวจสอบที่อยู่จริงด้านล่างก่อนกดเปิด'; T.ru.rt_d = 'Ссылка откроется в вашем браузере. Проверьте настоящий адрес ниже.'; T.en.rt_d = 'This link opens in your browser. Check the real address below first.';
  T.th.rt_go = 'เปิดลิงก์'; T.ru.rt_go = 'Открыть'; T.en.rt_go = 'Open link';
  T.th.rt_no = 'ยกเลิก'; T.ru.rt_no = 'Отмена'; T.en.rt_no = 'Cancel';
  var WEL_ID = 'w2';   // รหัสข้อความต้อนรับ (0.5.9: เขียนใหม่ อธิบายวิธีทำงาน) ; ผู้เล่นใหม่/ที่อัปเดตจะเห็นเป็น "ยังไม่อ่าน" และกล่องกระดิ่งเด้งเปิดที่ข้อความนี้ 1 ครั้ง (welcomeOnce)
  function notifItems() {
    var out = [], rd = notifRead(), ni = newerInfo(), nowS = Date.now() / 1000;
    if (INBOX_CLOG && OUTSIDE_CLOSE && S.devupd && S.devupd.at) out.push({ id: 'd' + S.devupd.at, kind: 'update', dv: true, title: tr('dev_upd_t'), text: tr('dev_upd_b'), at: S.devupd.at, un: !rd['d' + S.devupd.at] });   // รุ่น dev: สคริปต์เพิ่งอัปเดตตัวเอง (ดึงจากช่อง dev)
    out.push({ id: WEL_ID, kind: 'welcome', title: tr('wel_t'), text: tr('wel_b'), at: 0, un: !rd[WEL_ID], pin: true });   // ข้อความต้อนรับ: ทุกคนเห็น ปักไว้บนสุด ; เปลี่ยนเลข id เมื่อแก้ข้อความ = ทุกคนเห็นเป็นยังไม่อ่านอีกครั้ง
    if (ni) out.push({ id: 'u' + ni.v, kind: 'update', title: tr('bell_upd') + 'v' + ni.v, text: tr('bell_upd_h'), at: 0, un: !rd['u' + ni.v], upd: ni });
    if (INBOX_CLOG && OUTSIDE_CLOSE) { var cv = curClogV(); if (cv) out.push({ id: 'v' + cv, kind: 'update', clog: true, title: 'v' + cv, text: '', at: 0, un: !rd['v' + cv] }); }   // 0.5.9: การ์ดเวอร์ชันที่เพิ่งติดตั้ง = ยังไม่อ่าน 1 ครั้ง (นับในกระดิ่ง/แท็บอัปเดต ; การ์ดจริงมาจาก clogItems)
    var ns = S.notices || [];
    for (var i = 0; i < ns.length; i++) {
      var n = ns[i], k = NK_ICO[n.kind] ? n.kind : 'info';
      if (INBOX_CLOG && OUTSIDE_CLOSE && n.exp && nowS >= n.exp) continue;   // หมดอายุ (ตั้งเวลาจากบอท)
      if (INBOX_CLOG && OUTSIDE_CLOSE && k === 'update' && dupOfClog((n.title || '') + ' ' + (n[S.lang] || n.th || ''))) continue;   // ประกาศอัตโนมัติ "มีอัปเดตใหม่ vX" ซ้ำกับการ์ดเวอร์ชันในแท็บอัปเดต
      out.push({ id: 'n' + n.id, kind: k, title: n.title || tr('bell_k_' + k), text: n[S.lang] || n.th || '', at: n.at, un: !rd['n' + n.id] });
    }
    if (INBOX_CLOG && OUTSIDE_CLOSE) { var pinned = [], others = [], pi; for (pi = 0; pi < out.length; pi++) (out[pi].pin ? pinned : others).push(out[pi]); out = pinned.concat(others); }   // รายการติดดาวอยู่บนสุดเสมอ
    return out;
  }
  function notifUnread() { var it = notifItems(), c = 0; for (var i = 0; i < it.length; i++) if (it[i].un) c++; return c; }
  function bellHtml() {
    var c = notifUnread();
    return '<div class="lvmBellW" id="lvmBellW"><div class="lvmBell' + (c ? ' un' : '') + '" id="lvmBell">' + BELL_SVG + '<b id="lvmBellN" class="' + (c ? '' : 'z') + '">' + (c > 9 ? '9+' : c) + '</b></div><div class="lvmNotif" id="lvmNotif"></div></div>';
  }
  function botSender() {   // โปรไฟล์ผู้ส่งประกาศ: ไอคอนบอท + ชื่อ LavkaMarket BOT + ป้าย BOT
    return '<span class="lvmBot"><i><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="4" y="8" width="16" height="11" rx="3"/><path d="M12 8V4.5M9 13.5h.01M15 13.5h.01M9.5 16.5h5"/><circle cx="12" cy="3.6" r="1"/></svg></i><b>LavkaMarket</b><em>BOT</em></span>';
  }
  function fmtDate(at) {
    var d = new Date((at || Date.now() / 1000) * 1000), p2 = function (v) { return (v < 10 ? '0' : '') + v; };
    return d.getFullYear() + '-' + p2(d.getMonth() + 1) + '-' + p2(d.getDate()) + ' ' + p2(d.getHours()) + ':' + p2(d.getMinutes());
  }
  function nkSvg(k) { return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + NK_ICO[k] + '</svg>'; }
  // ป๊อปอัพ "การแจ้งเตือน" (ดีไซน์แบบกล่องจดหมาย): ซ้าย = รายการ , ขวา = การ์ดรายละเอียดของรายการที่เลือก (ข้อความยาวเลื่อนอ่านได้)
  // ===== รุ่น dev (INBOX_CLOG): กล่องการแจ้งเตือนมี 2 แท็บ "ประกาศ | อัปเดต" ; แท็บอัปเดตเป็นแชทไล่ตามเวอร์ชัน (จากประวัติเวอร์ชันของเซิร์ฟเวอร์) =====
  function vParts(v) { var a = String(v || '0').split(/[.\-]/), o = [], i; for (i = 0; i < 3; i++) o.push(parseInt(a[i], 10) || 0); return o; }
  function vNewer(a, b) { var x = vParts(a), y = vParts(b); for (var i = 0; i < 3; i++) { if (x[i] !== y[i]) return x[i] > y[i]; } return false; }
  function curClogV() {   // เวอร์ชันที่ติดตั้งอยู่ ถ้ามีการ์ดใน changelog
    var cv = (S.profile && S.profile.ver) || '', cn = S.changelog || [];
    for (var i = 0; i < cn.length; i++) if (cn[i].v === cv) return cv;
    return '';
  }
  function clogItems() {   // การ์ดต่อเวอร์ชัน เรียงใหม่สุดก่อน ; nw = ใหม่กว่าที่ติดตั้งอยู่
    var cn = (S.changelog || []).slice(), cur = (S.profile && S.profile.ver) || '0', out = [], i;
    cn.sort(function (a, b) { return vNewer(a.v, b.v) ? -1 : vNewer(b.v, a.v) ? 1 : 0; });
    for (i = 0; i < cn.length; i++) {
      var c = cn[i], L = c[S.lang] || c.en || c.th || [], t = Date.parse(c.date || '');
      out.push({ id: 'v' + c.v, kind: 'update', title: 'v' + c.v, text: L[0] || '', at: isNaN(t) ? 0 : t / 1000, date: c.date || '', un: c.v === cur && !notifRead()['v' + c.v], clog: true, nw: vNewer(c.v, cur), notes: L });
    }
    return out;
  }
  // แท็บ "อัปเดต" = เฉพาะ changelog (การ์ดต่อเวอร์ชัน) + การ์ด "มีเวอร์ชันใหม่ (กดเพื่ออัปเดต)" ; ข้อความประกาศอัปเดตจากทีม (ชนิด update ที่บอทส่ง) อยู่แท็บ "ประกาศ"
  function inUpdTab(x) { return !!(x.upd || x.dv || x.clog); }
  function inboxTabItems(all, tab) {
    if (tab !== 'u') return all.filter(function (x) { return !inUpdTab(x); });
    return all.filter(function (x) { return x.upd || x.dv; }).concat(clogItems());
  }
  function inboxHtml(intro) {
    var useTabs = INBOX_CLOG && OUTSIDE_CLOSE;   // dev: ไม่มีปุ่ม ✕ (ปิดด้วยแตะนอกกล่อง/ESC เหมือนหน้าต่างหลัก) + มี 2 แท็บ
    var all = notifItems(), tab = (useTabs && S.inboxTab === 'u') ? 'u' : 'a';
    var it = useTabs ? inboxTabItems(all, tab) : all, sel = null, i;
    for (i = 0; i < it.length; i++) if (it[i].id === S.inboxSel) sel = it[i];
    var n = 0, na = 0, nu = 0; for (i = 0; i < all.length; i++) if (all[i].un) { n++; if (inUpdTab(all[i])) nu++; else na++; }
    var l = '<div class="lvmIbH"><div><b>' + esc(tr('bell_t')) + '</b><small>' + it.length + ' · ' + esc(tr('ib_unread')) + ' ' + n + '</small></div><span data-ib="read">' + esc(tr('bell_read')) + '</span></div>';
    if (useTabs) l += '<div class="lvmIbT"><span class="' + (tab === 'a' ? 'on' : '') + '" data-ib="tab" data-t="a">' + esc(tr('ib_tab_a')) + (na ? '<em>' + na + '</em>' : '') + '</span><span class="' + (tab === 'u' ? 'on' : '') + '" data-ib="tab" data-t="u">' + esc(tr('ib_tab_u')) + (nu ? '<em>' + nu + '</em>' : '') + '</span></div>';
    l += '<div class="lvmIbList">';
    if (!it.length) l += '<div class="lvmNE">' + esc(tr('bell_none')) + '</div>';
    else if (useTabs && tab === 'u' && !(S.changelog && S.changelog.length)) l += '<div class="lvmUwM"><i class="sp"></i>' + esc(tr('clog_load')) + '</div>';
    for (i = 0; i < it.length; i++) {
      var x = it[i];
      l += '<div class="lvmIbI k-' + x.kind + (x.un ? ' un' : '') + (x.clog ? ' clg' : '') + (sel && sel.id === x.id ? ' on' : '') + '" data-ib="sel" data-id="' + esc(x.id) + '"><i>' + nkSvg(x.kind) + '</i><div class="tx"><b>' + esc(x.title) + '</b><small>' + esc(plainText(x.text)) + '</small></div>' + (x.pin ? '<span class="pin">' + STAR_SVG + '</span>' : x.nw ? '<span class="tm" style="color:#33d1f0;font-weight:800">NEW</span>' : x.at ? '<span class="tm">' + esc(agoText(x.at)) + '</span>' : '') + '</div>';
    }
    l += '</div>';
    var r = '';
    if (sel && sel.clog) {   // การ์ดเวอร์ชัน: รายการสิ่งที่เปลี่ยน
      var bl = '<ul>'; for (i = 0; i < sel.notes.length; i++) bl += '<li>' + esc(sel.notes[i]) + '</li>'; bl += '</ul>';
      r = '<div class="lvmIbD k-update"><div class="snd">' + botSender() + '</div><div class="hd"><i>' + nkSvg('update') + '</i><div><b>' + esc(sel.title) + '</b>' + (sel.date ? '<small>' + esc(sel.date) + '</small>' : '') + '</div></div><div class="bd"><div class="lvmUwN">' + bl + '</div></div></div>';
    } else if (sel) {
      var rtC = (typeof RICH_ON !== 'undefined' && RICH_ON && plainText(sel.text || '').length > 520 && /^(?:>|-# |---|.*\[icon:)/m.test(sel.text || '')) ? ' rtC' : '';   // ประกาศแบบการ์ดที่ยาว = กะทัดรัด (สั้นใช้ขนาดปกติที่โปร่งกว่า)
      r = '<div class="lvmIbD k-' + sel.kind + rtC + '">' + (sel.upd ? '' : '<div class="snd">' + botSender() + '</div>') +
        '<div class="hd"><i>' + nkSvg(sel.kind) + '</i><div><b>' + esc(sel.title) + (sel.pin ? ' <span class="pin">' + STAR_SVG + '</span>' : '') + '</b>' + (sel.at ? '<small>' + fmtDate(sel.at) + '</small>' : '') + '</div></div>' +
        '<div class="bd">' + richText(sel.text) + '</div>' + (sel.upd ? '<div class="ac"><span class="go" data-ib="upd">' + esc(tr('m_get')) + '</span></div>' : '') + '</div>';
    } else r = '<div class="lvmIbE">' + BELL_SVG + '<span>' + esc(tr('ib_pick')) + '</span></div>';
    return '<div class="lvmUw' + (intro ? ' intro' : '') + '"><div class="lvmUwC lvmIbPop' + (useTabs ? ' lvmIbV2' : '') + '">' + (useTabs ? '' : '<div class="lvmIbX" data-uw="close">✕</div>') + '<div class="lvmIb"><div class="lvmIbL">' + l + '</div><div class="lvmIbR">' + r + '</div></div></div></div>';
  }
  function notifHtml() {
    var it = notifItems();
    if (INBOX_CLOG && OUTSIDE_CLOSE) it = it.filter(function (x) { return x.pin || x.un; });   // เมนูกระดิ่งแสดงเฉพาะที่ยังไม่อ่าน (+ติดดาว) ; อ่านแล้วไปอยู่ในกล่อง "ดูทั้งหมด"
    var h = '<div class="lvmNH"><b>' + BELL_SVG + esc(tr('bell_t')) + '</b><span data-n="read">' + esc(tr('bell_read')) + '</span></div><div class="lvmNL">';
    if (!it.length) h += '<div class="lvmNE">' + esc(tr('bell_none')) + '</div>';
    for (var i = 0; i < it.length; i++) {
      var x = it[i];
      h += '<div class="lvmNI k-' + x.kind + (x.un ? ' un' : '') + ((INBOX_CLOG && OUTSIDE_CLOSE) ? ' v2' : '') + ' go"' + (x.upd ? ' data-n="upd"' : ' data-n="open" data-id="' + esc(x.id) + '"') + '><i><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + NK_ICO[x.kind] + '</svg></i>' +
        '<div class="tx">' + (x.upd ? '' : botSender()) + '<b>' + esc(x.title) + '</b><small>' + esc(plainText(x.text)) + '</small></div>' + (x.pin ? '<span class="pin">' + STAR_SVG + '</span>' : x.at ? '<span class="tm">' + esc(agoText(x.at)) + '</span>' : '') + '</div>';
    }
    return h + '</div><div class="lvmNF" data-n="all">' + esc(tr('ib_all')) + '</div>';
  }
  // จัดตัวหนังสือในป้าย (เลขกระดิ่ง / ป้าย BOT) ให้อยู่กึ่งกลางจริง : วัดหมึกของฟอนต์ที่เครื่องนั้นใช้อยู่ แล้วชดเชย (ฟอนต์ PC/Android/มือถือแต่ละรุ่นเว้นบนล่างไม่เท่ากัน)
  var inkCtx = null, inkBusy = false;
  function fixInk() {
    inkBusy = false;
    try {
      if (!inkCtx) inkCtx = document.createElement('canvas').getContext('2d');
      var els = document.querySelectorAll('#lvmRoot .lvmBell b, #lvmRoot .lvmBot em');
      for (var i = 0; i < els.length; i++) {
        var el = els[i], txt = el.textContent; if (!txt || !el.offsetHeight) continue;
        var cs = getComputedStyle(el), fs = parseFloat(cs.fontSize) || 10;
        inkCtx.font = cs.fontStyle + ' ' + cs.fontWeight + ' ' + cs.fontSize + ' ' + cs.fontFamily;
        var m = inkCtx.measureText(txt); if (!m.fontBoundingBoxAscent) return;
        var base = (fs - (m.fontBoundingBoxAscent + m.fontBoundingBoxDescent)) / 2 + m.fontBoundingBoxAscent;   // เส้นฐานในกล่องบรรทัดสูง 1em
        var dy = fs / 2 - (base - m.actualBoundingBoxAscent + base + m.actualBoundingBoxDescent) / 2;   // + = ต้องเลื่อนลง
        var t = Math.max(0, 2 * dy), b = Math.max(0, -2 * dy);
        var k = t.toFixed(2) + '/' + b.toFixed(2); if (el.getAttribute('data-ink') === k) continue;
        el.setAttribute('data-ink', k); el.style.paddingTop = t.toFixed(2) + 'px'; el.style.paddingBottom = b.toFixed(2) + 'px';
      }
    } catch (e) {}
  }
  function inkSoon() { if (inkBusy) return; inkBusy = true; (window.requestAnimationFrame || setTimeout)(fixInk, 16); }
  function inkStart() { try { new MutationObserver(inkSoon).observe(document.body, { childList: true, subtree: true, characterData: true }); inkSoon(); } catch (e) {} }
  if (document.body) inkStart(); else document.addEventListener('DOMContentLoaded', inkStart);
  function paintBell() {
    var n = document.getElementById('lvmBellN');
    if (n) { var c = notifUnread(); n.textContent = c > 9 ? '9+' : c; n.className = c ? '' : 'z'; var bl = document.getElementById('lvmBell'); if (bl && bl.classList) bl.classList.toggle('un', !!c); }
    var w = document.getElementById('lvmBellW'), p = document.getElementById('lvmNotif');
    if (w && p && w.classList.contains('open')) p.innerHTML = notifHtml();
    if (S.inboxOpen) paintUpd();
  }
  function toggleBell(on) {
    var w = document.getElementById('lvmBellW'); if (!w) return;
    if (on === undefined) on = !w.classList.contains('open');
    if (on) { toggleMenu(false); var p = document.getElementById('lvmNotif'); if (p) p.innerHTML = notifHtml(); }
    w.classList.toggle('open', !!on);
  }
  function notifReadAll() {
    var it = notifItems(), ids = []; for (var i = 0; i < it.length; i++) ids.push(it[i].id);
    notifMark(ids); paintBell();
  }
  function paintMenu() { var m = document.getElementById('lvmMenu'); if (m) m.innerHTML = menuHtml(); }
  function toggleMenu(on) {
    var a = document.getElementById('lvmAcc'); if (!a) return;
    if (on === undefined) on = !a.classList.contains('open');
    if (on && NOTIF_ON) toggleBell(false);
    S.menuAsk = false;
    if (on) { paintMenu(); send('lvm|cfgcheck'); }   // เปิดเมนู = ให้ Lua เช็กเวอร์ชันล่าสุดสด ๆ
    a.classList.toggle('open', !!on);
  }
  function catNavs() {
    var h = '';
    for (var i = 0; i < CATS.length; i++) {
      var c = CATS[i], on = S.tab === 'market' && S.cat === c.id;
      h += '<div class="lvmNav sub' + (on ? ' on' : '') + '" data-tab="market" data-m="buy" data-cat="' + c.id + '"><i>' + icon(c.ico) + '</i><span>' + esc(catName(c)) + '</span><em class="lvmBadge n" id="lvmCatN_' + c.id + '">0</em></div>';
    }
    return h;
  }
  function icon(k) { return '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">' + ICO[k] + '</svg>'; }
  // ไฮไลต์เมนูซ้าย: หน้า + โหมด (ซื้อ/ขาย อยู่ในเมนูเหมือน LavkaPrices)
  function syncNav() {
    var navs = document.querySelectorAll('#lvmRoot .lvmNav');
    for (var i = 0; i < navs.length; i++) {
      var m = navs[i].getAttribute('data-m');
      var c = navs[i].getAttribute('data-cat');
      navs[i].classList.toggle('on', navs[i].getAttribute('data-tab') === S.tab && (!c || c === S.cat));
    }
  }
  function render() {
    var r = root(); if (!r) return;
    if (S.profile && S.profile.connected) { renderMarket(r); welcomeOnce(); } else renderLogin(r);
  }
  // เปิดแผงครั้งแรกหลังติดตั้ง/อัปเดต (ข้อความต้อนรับ WEL_ID ยังไม่อ่านและยังไม่เคยเด้ง): เปิดกล่องกระดิ่งที่ข้อความต้อนรับให้ 1 ครั้ง ; ปิดได้ตามปกติ (ปุ่ม ✕/แตะนอกกล่อง) ปิดแล้วไม่เด้งอีก
  function welcomeOnce() {
    if (!NOTIF_ON || S.welShown) return;
    if (!document.getElementById('lvmBellW')) return;
    S.welShown = true;
    if (lsGet('lvmWelShown') === WEL_ID || notifRead()[WEL_ID]) return;
    lsSet('lvmWelShown', WEL_ID);
    S.inboxTab = 'a'; S.inboxSel = WEL_ID; notifMark([WEL_ID]); S.inboxOpen = true;
    paintBell(); paintUpd();
  }

  // ===== มือถือ (WebView ของ NeoMLoader) : window.LVM_MOBILE ถูกตั้งโดยหน้าเปลือกที่สคริปต์ Lua สร้าง · PC ไม่มีตัวแปรนี้ = ไม่ทำอะไรเลย =====
  // ปรับหน้าต่างให้พอดีทุกขนาดจอ: ย่อ/ขยายด้วย zoom ให้ "จอเสมือน" กว้างพอสำหรับเลย์เอาต์คอม แล้วให้หน้าต่างกินเกือบเต็มจอ
  // สัมผัส: ปุ่มใหญ่ขึ้น ไม่มี hover ค้าง เลื่อนลื่น กันเลือกข้อความ/ไฮไลต์ตอนแตะ
  var MOBILE = window.LVM_MOBILE === 1;   // ต้องเป็นเลข 1 เป๊ะ (หน้าเปลือกมือถือตั้งให้) กันตัวทดสอบ/หน้าเกมที่มี window.* แปลก ๆ
  var MOB_CSS = '#lvmRoot[data-mob]{background:rgba(6,8,14,.97)}' +
    '#lvmRoot[data-mob] .lvmPanel{width:var(--lvmW,96vw);max-width:none;height:var(--lvmH,92vh);border-radius:14px}' +
    '#lvmRoot[data-mob] .lvmCard{max-width:var(--lvmW,92vw)}' +
    '#lvmRoot[data-mob] .lvmMenu,#lvmRoot[data-mob] .lvmNotif{max-height:calc(var(--lvmH,90vh) - 90px);overflow-y:auto}' +
    '#lvmRoot[data-mob],#lvmRoot[data-mob] *{-webkit-tap-highlight-color:transparent;-webkit-user-select:none;user-select:none;touch-action:manipulation}' +
    '#lvmRoot[data-mob] input,#lvmRoot[data-mob] textarea{-webkit-user-select:text;user-select:text}' +
    '#lvmRoot[data-mob] button,#lvmRoot[data-mob] [onclick],#lvmRoot[data-mob] [data-act],#lvmRoot[data-mob] .lvhBig,#lvmRoot[data-mob] .lvhItem,#lvmRoot[data-mob] .lvhPullBtn{min-height:40px}' +
    '#lvmRoot[data-mob] .lvmTop{height:66px;gap:14px;padding-right:22px}#lvmRoot[data-mob] .lvmTop .lvmBrand{height:66px}' +   /* แถบบนโปร่งขึ้น: สูงขึ้น ช่องค้นหาใหญ่และยืดได้ ระยะห่างปุ่มกว้างขึ้น (เดิมแน่น) */
    '#lvmRoot[data-mob] .lvmSearch{max-width:none;margin-left:20px;margin-right:6px}#lvmRoot[data-mob] .lvmTop .lvmIn{padding:13px 16px;font-size:15px}' +
    '#lvmRoot[data-mob] .lvqImg{min-height:64px}' +
    '#lvmRoot[data-mob] .lvqImg{padding:5px 0;box-sizing:border-box}#lvmRoot[data-mob] .lvqImg .lvqIco{height:100%;max-height:78px;width:auto;aspect-ratio:1/1}#lvmRoot[data-mob] .lvqImg .lvqIco img{width:82%;height:82%}' +   /* ไอคอนย่อตามพื้นที่รูปที่เหลือ (เดิมสูง 78 คงที่ -> โดนตัดบนจอเตี้ย) */
    '#lvmRoot[data-mob] .lvqC{min-height:0}' +   /* การ์ดสูงเท่าแถวพอดี (min-height 190 ทำให้ล้นแถวบนจอเตี้ย แล้วทับแถวถัดไป) */
    '#lvmRoot[data-mob] .lvqPills{flex-wrap:nowrap;overflow:hidden}#lvmRoot[data-mob] .lvqPills>*{flex-shrink:0;white-space:nowrap}#lvmRoot[data-mob] .lvqPills>.lvqPill.g{flex-shrink:1;min-width:0;overflow:hidden;text-overflow:ellipsis}' +
    '#lvmRoot[data-mob] .lvqF{padding-top:6px}' +
    '#lvmRoot[data-mob][data-tight] .lvqImg{min-height:50px}#lvmRoot[data-mob][data-tight] .lvqIco{width:54px;height:54px;border-radius:15px}#lvmRoot[data-mob][data-tight] .lvqIco img{width:45px;height:45px}#lvmRoot[data-mob][data-tight] .lvqB{padding:6px 11px 8px;gap:2px}#lvmRoot[data-mob][data-tight] .lvqPills{margin-top:3px;min-height:20px}#lvmRoot[data-mob][data-tight] .lvqF{padding-top:3px}' +
    '#lvmRoot[data-mob] .lvdHist{flex:none;height:auto}' +   /* หน้ารายละเอียดไอเทม: การ์ดกราฟสูงตามเนื้อหา (เดิม min-height 190 เตี้ยกว่ากราฟ+แถบสรุปราคา บนจอเตี้ย แถบ "ราคาขายถูกสุด/รับซื้อสูงสุด" โดนการ์ดร้านขายทับครึ่งบรรทัด) */
    '#lvmRoot[data-mob] *{scrollbar-width:thin;overscroll-behavior:contain;-webkit-overflow-scrolling:touch}' +
    '#lvmRoot[data-mob] .lvhBig:hover,#lvmRoot[data-mob] .lvhPullBtn:hover{transform:none;-webkit-filter:none;filter:none}';
  function mobFit() {
    if (!MOBILE) return;
    var r = root(); if (!r) return;
    // zoom z ให้จอเสมือน (กว้าง innerWidth/z, สูง innerHeight/z) ไม่เล็กกว่า ~1100x560 ; ไม่ขยายเกิน 1 (จอใหญ่ไม่ต้องซูมเข้า)
    var iw = window.innerWidth || 960, ih = window.innerHeight || 540;
    // หน้าต่างกินราว 86% ของจอ (เหลือขอบรอบ ๆ) และคงอัตราส่วน ~1.5:1 (PC สูงราว 88vh = เตี้ยกว่านี้ทำให้เมนู/แถบข้างโดนตัด)
    // z = ซูมให้พื้นที่หน้าต่างสูงอย่างน้อย ~740 หน่วยเสมือน (เมนูโปรไฟล์/แถบข้างเห็นครบแบบ PC) ; จอใหญ่ไม่ซูมเข้าเกิน 1
    var FRAC = 0.95, RATIO = 1.5;   // เกือบเต็มจอ (เหลือขอบ ~2.5% รอบด้าน กันรอยบาก/ขอบโค้ง)
    var FRACH = 0.925;   // สูงเหลือ 92.5% : เว้นขอบบนราว 4.5% ให้พ้นข้อความเวอร์ชันของเกมที่มุมขวาบน (arizona, release_web...) ซึ่งเกมวาดทับหน้าต่างเสมอ
    var z = Math.min(1, iw * FRAC / 1100, ih * FRACH / 830);   // 830 = ความสูงหน้าต่างเสมือนแบบพีซี (การ์ดสูงเท่าพีซี ไม่ต้องบีบ) ; เดิม 740 if (z < 0.38) z = 0.38;
    r.setAttribute('data-mob', '1');   // attribute (ไม่ใช่ class) เพราะ render() เขียน className ใหม่ทับ
    r.style.zoom = String(z);
    var ew = iw / z, eh = ih / z, bw = ew * FRAC, bh = eh * FRACH, W, H;
    // จอยาว (เช่น 20:9) : ให้หน้าต่างกว้างขึ้นตามจอ แต่ไม่เกิน 2:1 ; สูงไม่เกิน 827 หน่วย (เท่าเดิม)
    var ratio = Math.max(RATIO, Math.min(bw / bh, 2.4));
    H = Math.min(bh, 827); W = H * ratio;
    if (W > bw) { W = bw; H = W / ratio; }
    r.style.setProperty('--lvmW', Math.floor(W) + 'px');
    r.style.setProperty('--lvmH', Math.floor(H) + 'px');
    r.style.boxSizing = 'border-box'; r.style.paddingTop = Math.round(0.015 * ih / z) + 'px';   // ดันหน้าต่างลงเล็กน้อย: ขอบบน ~4.5% ขอบล่าง ~3%
  }
  if (MOBILE && !window.__lvmMobFit) { window.__lvmMobFit = 1; window.addEventListener('resize', function () { try { mobFit(); } catch (e) {} }); }

  // แตะพื้นมืดหลังป๊อปอัพ (หรือแตะนอกหน้าต่างตอนมีป๊อปอัพ) = ปิดป๊อปอัพอย่างเดียว ไม่ปิดทั้งหน้าต่าง
  // คืน true ถ้ามีป๊อปอัพอยู่ (จัดการแล้ว/กลืนการแตะ) ; กำลังเช็ก/โหลด/ติดตั้งอัปเดตอยู่ = ไม่ปิดด้วยการแตะพื้น
  function uwBackdropClose() {
    if (!document.querySelector('#lvmUw .lvmUw')) return false;
    var u = S.upd;
    if (u && !(u.s === 'latest' || u.s === 'err' || u.s === 'ask')) return true;
    S.setOpen = false; S.inboxOpen = false;
    if (u && u.s === 'ask') send('lvm|updno');
    S.upd = null; S.clog = false; paintUpd();
    return true;
  }

  function mount() {
    var st = document.getElementById('lvmStyle');
    if (!st) { st = document.createElement('style'); st.id = 'lvmStyle'; document.head.appendChild(st); }
    st.textContent = css() + (MOBILE ? MOB_CSS : '') + (OUTSIDE_CLOSE ? '#lvmRoot #lvmClose{display:none}' : '');   // OUTSIDE_CLOSE: ไม่มีปุ่ม ✕ มุมบน (แตะนอกหน้าต่าง/ESC แทน)   // refresh CSS ทุกครั้ง เผื่อเคยโหลดโค้ดเก่าไว้
    if (!root()) { var r = document.createElement('div'); r.id = 'lvmRoot'; document.body.appendChild(r); }
    mobFit();
    render();
    // อนิเมชั่น "เด้งเข้า" เล่นแค่ตอนเปิด (ใส่คลาส lvmIntro ชั่วครู่) ไม่เล่นซ้ำตอน re-render = ไม่กระพริบเวลาคลิก
    var rt = root();
    if (rt) { rt.classList.add('lvmIntro'); setTimeout(function () { try { var x = root(); if (x) x.classList.remove('lvmIntro'); } catch (e) {} }, 340); }
    // กด ESC = ปิดเมนู (CEF โฟกัสที่หน้าเว็บตอนเคอเซอร์ขึ้น)
    // แตะ/คลิกพื้นมืดนอกหน้าต่าง = ปิด (ต้องเริ่มแตะและปล่อยที่พื้นมืดทั้งคู่ กันลากเมาส์/นิ้วจากในหน้าต่างออกมาแล้วปิดโดยไม่ตั้งใจ ; ถ้ามีเมนู/ดรอปดาวน์เปิดอยู่ แตะนอก = ปิดเมนูอย่างเดียวก่อน)
    // หน้าเกมบน PC (CEF) เป็นหน้าเดิมที่โค้ดถูกฝังซ้ำทุกครั้งที่เปิด: ต้องถอดตัวดักเหตุการณ์ของรอบก่อนทิ้งก่อนผูกใหม่ ไม่งั้นโค้ดรุ่นเก่ายังทำงานค้างอยู่
    if (document.__lvmOutOff) { try { document.__lvmOutOff(); } catch (e0) {} document.__lvmOutOff = null; }
    if (OUTSIDE_CLOSE) {
      // แตะพื้นมืดนอกหน้าต่าง = ปิด (ไม่มีปุ่ม ✕ แล้ว) · กันเผลอปิด:
      //  - ต้องเป็นการ "แตะ" ที่พื้นมืดทั้งตอนกดและตอนปล่อย ; ขยับนิ้วเกิน ~12px (ปัด/ลาก) หรือกดค้างเกิน 0.6 วิ ไม่นับ ; หลายนิ้ว (ซูม) ไม่นับ
      //  - ภายใน 0.7 วิหลังเปิดหน้าต่างไม่นับ (กันแตะเปิดแล้วหลุดปิดทันที)
      //  - มีช่องพิมพ์โฟกัสอยู่ (คีย์บอร์ดขึ้น) แตะนอก = แค่เลิกพิมพ์ ไม่ปิด · มีเมนูลอยเปิดอยู่ = ปิดเมนูก่อน · มีป๊อปอัพ = ปิดป๊อปอัพอย่างเดียว
      var od = null, outLast = 0, outTm = 0;
      var outToast = function () {
        var o = document.getElementById('lvmOutToast'); if (o) o.remove();
        o = document.createElement('div'); o.id = 'lvmOutToast'; o.textContent = tr('out_again');
        o.style.cssText = 'position:fixed;left:50%;bottom:5%;transform:translateX(-50%);z-index:2147483600;padding:9px 16px;border-radius:12px;background:rgba(18,24,36,.96);border:1px solid #2f3a52;color:#e7ecf3;font:600 13px "Segoe UI",Tahoma,Arial,sans-serif;box-shadow:0 10px 30px rgba(0,0,0,.5);pointer-events:none';
        document.body.appendChild(o);
        clearTimeout(outTm); outTm = setTimeout(function () { var x = document.getElementById('lvmOutToast'); if (x) x.remove(); }, 2000);
      };
      var onDown = function (e) {
        var r = root();
        if (e.isPrimary === false) { od = null; return; }
        var ok = !!(r && e.target === r && !r.querySelector('.lvmAcc.open,.lvmBellW.open,.lvmLangMenu.open'));   // เฉพาะเมนูที่ลอยอยู่ (กลุ่มหมวดในแถบข้างก็มีคลาส open แต่ไม่ใช่เมนู)
        od = ok ? { x: e.clientX, y: e.clientY, t: Date.now() } : null;
      };
      var onClick = function (e) {
        var r = root(), d = od; od = null;
        if (!r || !d || e.target !== r) return;
        if (Date.now() - d.t > 600) return;
        if (Math.abs(e.clientX - d.x) > 12 || Math.abs(e.clientY - d.y) > 12) return;
        if (Date.now() - (S.shownAt || 0) < 700) return;
        var ae = document.activeElement;
        if (ae && /^(INPUT|TEXTAREA|SELECT)$/.test(ae.tagName)) { try { ae.blur(); } catch (x) {} return; }
        if (uwBackdropClose()) return;
        if (OUTSIDE_DOUBLE) {   // ครั้งแรก: ขึ้นข้อความเตือน 2 วิ ; แตะอีกครั้งภายใน 2 วิ = ปิดจริง
          var nw = Date.now();
          if (nw - outLast > 2000) { outLast = nw; outToast(); return; }
          outLast = 0;
        }
        send('lvm|close'); hide();
      };
      document.addEventListener('pointerdown', onDown, true);
      document.addEventListener('click', onClick, true);
      document.__lvmOutOff = function () { document.removeEventListener('pointerdown', onDown, true); document.removeEventListener('click', onClick, true); };
    }
    if (!document.__lvmEsc) {
      document.__lvmEsc = 1;
      document.addEventListener('keydown', function (e) {
        if ((e.key === 'Escape' || e.keyCode === 27) && root()) {
          e.preventDefault(); e.stopPropagation();
          if (S.detail) { closeDetail(); return; }   // ESC ครั้งแรก = กลับหน้าการ์ด
          send('lvm|close'); hide();
        }
      }, true);
    }
  }
  function hide() { if (typeof C3D !== 'undefined' && C3D.cancelThumbnails) C3D.cancelThumbnails(); var r = root(); if (r) r.remove(); var ot = document.getElementById('lvmOutToast'); if (ot) ot.remove(); }


  /*IBGLYPH-BEGIN*/
  // เส้นของ glyph ไอคอนประเภทไอเทม (ฟอนต์ app.icon ของ Arizona RP) : ใช้เฉพาะเมื่อโหลดฟอนต์จากเครื่องไม่ได้ (มือถือ) ; เป็นของ Arizona RP ใช้โดยได้รับอนุญาตตามเจ้าของโปรเจกต์
  var IB_CI = { m: [1024, 927, -217], g: {
    '1fc22': [["M819 -170Q819 -80 767.5 -23Q716 34 625 52L625 157L442 157L442 52Q246 12 246 -199L453 -199Q454 -163 470 -135.5Q486 -108 535 -108Q571 -108 587.5 -125.5Q604 -143 604 -171Q604 -199 592.5 -214.5Q581 -230 551.5 -243.5Q522 -257 469 -278Q388 -305 341 -336Q294 -367 274.5 -408.5Q255 -450 255 -511L255 -512Q255 -597 303.5 -653Q352 -709 442 -728L442 -826L625 -826L625 -726Q717 -704 762.5 -639.5Q808 -575 808 -479L609 -479Q608 -519 591 -542.5Q574 -566 531 -566Q498 -566 483 -550Q468 -534 468 -511L468 -510Q468 -480 491 -464Q514 -448 560 -432Q660 -402 716.5 -366.5Q773 -331 796 -283.5Q819 -236 819 -170Z","#274200"],["M778 -211Q778 -121 726.5 -64Q675 -7 584 11L584 116L401 116L401 11Q205 -29 205 -240L412 -240Q413 -204 429 -176.5Q445 -149 495 -149Q530 -149 546.5 -166.5Q563 -184 563 -212Q563 -240 551.5 -255.5Q540 -271 510.5 -284.5Q481 -298 428 -319Q347 -346 300.5 -377Q254 -408 234 -449.5Q214 -491 214 -552L214 -553Q214 -638 262.5 -694Q311 -750 401 -769L401 -867L584 -867L584 -767Q676 -745 721.5 -680.5Q767 -616 767 -520L568 -520Q567 -559 550.5 -583Q534 -607 491 -607Q457 -607 442 -591Q427 -575 427 -552L427 -551Q427 -521 450 -505Q473 -489 519 -473Q619 -443 675.5 -407.5Q732 -372 755 -324.5Q778 -277 778 -211Z","#95ff00"],["M336 -6L360 -6L360 -12L336 -12L336 -6ZM324 -12L366 -12L366 -18L324 -18L324 -12ZM312 -18L372 -18L372 -24L312 -24L312 -18ZM306 -24L378 -24L378 -30L306 -30L306 -24ZM294 -30L384 -30L384 -36L294 -36L294 -30ZM288 -36L390 -36L390 -42L288 -42L288 -36ZM282 -42L402 -42L402 -48L282 -48L282 -42ZM270 -48L408 -48L408 -54L270 -54L270 -48ZM264 -54L414 -54L414 -60L264 -60L264 -54ZM264 -60L420 -60L420 -66L264 -66L264 -60ZM258 -66L426 -66L426 -72L258 -72L258 -66ZM252 -72L432 -72L432 -78L252 -78L252 -72ZM246 -78L438 -78L438 -84L246 -84L246 -78ZM246 -84L444 -84L444 -90L246 -90L246 -84ZM240 -90L450 -90L450 -96L240 -96L240 -90ZM234 -96L456 -96L456 -102L234 -102L234 -96ZM234 -102L462 -102L462 -108L234 -108L234 -102ZM228 -108L474 -108L474 -114L228 -114L228 -108ZM228 -114L480 -114L480 -120L228 -120L228 -114ZM222 -120L486 -120L486 -126L222 -126L222 -120ZM222 -126L492 -126L492 -132L222 -132L222 -126ZM222 -132L498 -132L498 -138L222 -138L222 -132ZM216 -138L504 -138L504 -144L216 -144L216 -138ZM216 -144L510 -144L510 -150L216 -150L216 -144ZM216 -150L462 -150L462 -156L216 -156L216 -150ZM216 -156L450 -156L450 -162L216 -162L216 -156ZM210 -162L438 -162L438 -168L210 -168L210 -162ZM210 -168L432 -168L432 -174L210 -174L210 -168ZM210 -174L426 -174L426 -180L210 -180L210 -174ZM210 -180L426 -180L426 -186L210 -186L210 -180ZM210 -186L420 -186L420 -192L210 -192L210 -186ZM210 -192L420 -192L420 -198L210 -198L210 -192ZM204 -198L420 -198L420 -204L204 -204L204 -198ZM564 -198L570 -198L570 -204L564 -204L564 -198ZM204 -204L414 -204L414 -210L204 -210L204 -204ZM564 -204L576 -204L576 -210L564 -210L564 -204ZM204 -210L414 -210L414 -216L204 -216L204 -210ZM564 -210L582 -210L582 -216L564 -216L564 -210ZM204 -216L414 -216L414 -222L204 -222L204 -216ZM564 -216L588 -216L588 -222L564 -222L564 -216ZM204 -222L414 -222L414 -228L204 -228L204 -222ZM564 -222L594 -222L594 -228L564 -228L564 -222ZM204 -228L414 -228L414 -234L204 -234L204 -228ZM564 -228L600 -228L600 -234L564 -234L564 -228ZM204 -234L414 -234L414 -240L204 -240L204 -234ZM558 -234L606 -234L606 -240L558 -240L558 -234ZM558 -240L618 -240L618 -246L558 -246L558 -240ZM558 -246L624 -246L624 -252L558 -252L558 -246ZM552 -252L630 -252L630 -258L552 -258L552 -252ZM546 -258L636 -258L636 -264L546 -264L546 -258ZM540 -264L642 -264L642 -270L540 -270L540 -264ZM534 -270L648 -270L648 -276L534 -276L534 -270ZM522 -276L654 -276L654 -282L522 -282L522 -276ZM510 -282L660 -282L660 -288L510 -288L510 -282ZM498 -288L666 -288L666 -294L498 -294L498 -288ZM480 -294L672 -294L672 -300L480 -300L480 -294ZM468 -300L678 -300L678 -306L468 -306L468 -300ZM450 -306L690 -306L690 -312L450 -312L450 -306ZM438 -312L696 -312L696 -318L438 -318L438 -312ZM420 -318L702 -318L702 -324L420 -324L420 -318ZM402 -324L708 -324L708 -330L402 -330L402 -324ZM390 -330L714 -330L714 -336L390 -336L390 -330ZM372 -336L720 -336L720 -342L372 -342L372 -336ZM360 -342L726 -342L726 -348L360 -348L360 -342ZM348 -348L732 -348L732 -354L348 -354L348 -348ZM336 -354L732 -354L732 -360L336 -360L336 -354ZM324 -360L732 -360L732 -366L324 -366L324 -360ZM312 -366L726 -366L726 -372L312 -372L312 -366ZM306 -372L720 -372L720 -378L306 -378L306 -372ZM294 -378L714 -378L714 -384L294 -384L294 -378ZM288 -384L702 -384L702 -390L288 -390L288 -384ZM282 -390L696 -390L696 -396L282 -396L282 -390ZM270 -396L690 -396L690 -402L270 -402L270 -396ZM264 -402L678 -402L678 -408L264 -408L264 -402ZM258 -408L672 -408L672 -414L258 -414L258 -408ZM258 -414L660 -414L660 -420L258 -420L258 -414ZM252 -420L648 -420L648 -426L252 -426L252 -420ZM252 -426L636 -426L636 -432L252 -432L252 -426ZM258 -432L624 -432L624 -438L258 -438L258 -432ZM264 -438L612 -438L612 -444L264 -444L264 -438ZM270 -444L594 -444L594 -450L270 -450L270 -444ZM276 -450L582 -450L582 -456L276 -456L276 -450ZM282 -456L564 -456L564 -462L282 -462L282 -456ZM294 -462L546 -462L546 -468L294 -468L294 -462ZM300 -468L528 -468L528 -474L300 -474L300 -468ZM306 -474L510 -474L510 -480L306 -480L306 -474ZM312 -480L492 -480L492 -486L312 -486L312 -480ZM318 -486L480 -486L480 -492L318 -492L318 -486ZM324 -492L468 -492L468 -498L324 -498L324 -492ZM330 -498L456 -498L456 -504L330 -504L330 -498ZM336 -504L450 -504L450 -510L336 -510L336 -504ZM342 -510L438 -510L438 -516L342 -516L342 -510ZM348 -516L438 -516L438 -522L348 -522L348 -516ZM354 -522L432 -522L432 -528L354 -528L354 -522ZM570 -522L768 -522L768 -528L570 -528L570 -522ZM366 -528L432 -528L432 -534L366 -534L366 -528ZM570 -528L768 -528L768 -534L570 -534L570 -528ZM372 -534L426 -534L426 -540L372 -540L372 -534ZM564 -534L768 -534L768 -540L564 -540L564 -534ZM378 -540L426 -540L426 -546L378 -546L378 -540ZM564 -540L768 -540L768 -546L564 -546L564 -540ZM384 -546L426 -546L426 -552L384 -552L384 -546ZM564 -546L768 -546L768 -552L564 -552L564 -546ZM390 -552L426 -552L426 -558L390 -558L390 -552ZM564 -552L768 -552L768 -558L564 -558L564 -552ZM396 -558L426 -558L426 -564L396 -564L396 -558ZM564 -558L762 -558L762 -564L564 -564L564 -558ZM402 -564L426 -564L426 -570L402 -570L402 -564ZM558 -564L762 -564L762 -570L558 -570L558 -564ZM408 -570L432 -570L432 -576L408 -576L408 -570ZM558 -570L762 -570L762 -576L558 -576L558 -570ZM414 -576L432 -576L432 -582L414 -582L414 -576ZM552 -576L762 -576L762 -582L552 -582L552 -576ZM420 -582L438 -582L438 -588L420 -588L420 -582ZM552 -582L762 -582L762 -588L552 -588L552 -582ZM426 -588L444 -588L444 -594L426 -594L426 -588ZM546 -588L762 -588L762 -594L546 -594L546 -588ZM438 -594L450 -594L450 -600L438 -600L438 -594ZM534 -594L756 -594L756 -600L534 -600L534 -594ZM444 -600L462 -600L462 -606L444 -606L444 -600ZM522 -600L756 -600L756 -606L522 -606L522 -600ZM450 -606L756 -606L756 -612L450 -612L450 -606ZM456 -612L756 -612L756 -618L456 -618L456 -612ZM462 -618L750 -618L750 -624L462 -624L462 -618ZM468 -624L750 -624L750 -630L468 -630L468 -624ZM474 -630L750 -630L750 -636L474 -636L474 -630ZM480 -636L744 -636L744 -642L480 -642L480 -636ZM486 -642L744 -642L744 -648L486 -648L486 -642ZM492 -648L738 -648L738 -654L492 -654L492 -648ZM498 -654L738 -654L738 -660L498 -660L498 -654ZM510 -660L732 -660L732 -666L510 -666L510 -660ZM516 -666L732 -666L732 -672L516 -672L516 -666ZM522 -672L726 -672L726 -678L522 -678L522 -672ZM528 -678L720 -678L720 -684L528 -684L528 -678ZM534 -684L714 -684L714 -690L534 -690L534 -684ZM540 -690L714 -690L714 -696L540 -696L540 -690ZM546 -696L708 -696L708 -702L546 -702L546 -696ZM552 -702L702 -702L702 -708L552 -708L552 -702ZM558 -708L696 -708L696 -714L558 -714L558 -708ZM564 -714L690 -714L690 -720L564 -720L564 -714ZM570 -720L678 -720L678 -726L570 -726L570 -720ZM582 -726L672 -726L672 -732L582 -732L582 -726ZM588 -732L666 -732L666 -738L588 -738L588 -732ZM594 -738L654 -738L654 -744L594 -744L594 -738ZM600 -744L642 -744L642 -750L600 -750L600 -744ZM606 -750L630 -750L630 -756L606 -756L606 -750Z","#bcff5e"]]
  } };   // ฟอนต์ client-icons (ไอคอนสี $) เฉพาะ glyph ที่ใช้ ; ชั้นสี COLR
  var IB_GM = [1000, 1000, 0];   // [unitsPerEm, ascent, descent] ของฟอนต์ app.icon
  var IB_GS = {
    'icon-activity': 'M32 -612Q34 -673 51 -718Q70 -771 112 -807Q138 -829 167 -847Q225 -883 330 -942Q365 -962 387 -972Q419 -987 446 -994Q490 -1004 535 -997Q573 -991 617 -971Q645 -958 696 -928Q757 -894 817 -858Q849 -838 871 -821Q899 -799 917 -776Q944 -742 956 -699Q967 -662 968 -612Q971 -518 969 -403Q967 -332 953 -289Q936 -239 895 -200Q863 -169 806 -136L789 -126Q696 -72 648 -46Q589 -14 543 -4Q486 7 430 -11Q393 -22 330 -58Q272 -90 197 -135Q132 -173 99 -206Q56 -251 41 -309Q33 -341 32 -387Q28 -502 32 -612ZM532 -512Q515 -552 480.5 -572.5Q446 -593 403 -588Q354 -582 323 -545Q313 -533 299 -503L244 -391Q230 -362 247 -345Q261 -333 278 -336.5Q295 -340 303 -356L364 -479Q373 -498 379 -504Q394 -521 418 -520.5Q442 -520 457 -504Q463 -498 471 -481Q475 -472 478 -469Q502 -430 545 -417Q588 -404 628 -419Q671 -436 691 -477L759 -613Q766 -628 761 -641Q756 -654 744 -660.5Q732 -667 718.5 -662.5Q705 -658 697 -642L637 -521Q628 -502 621 -495Q608 -482 590 -480Q572 -478 556 -486.5Q540 -495 532 -512Z',
    'icon-gun-skin': 'M866 -986Q858 -993 847 -992.5Q836 -992 828 -984L820 -976L801 -994Q796 -1000 788.5 -1000Q781 -1000 775.5 -995Q770 -990 769.5 -982.5Q769 -975 775 -969L794 -950L763 -919L752 -930Q744 -938 732.5 -938Q721 -938 713 -930L518 -735Q512 -729 510.5 -721.5Q509 -714 512 -706L492 -687Q488 -689 483 -689Q471 -689 463 -681L433 -650L404 -679Q392 -691 375.5 -691.5Q359 -692 346 -682L234 -591Q219 -579 218 -559.5Q217 -540 231 -526L270 -487L239 -457Q231 -449 231 -437Q231 -432 233 -428L214 -409Q207 -412 199 -410Q191 -408 186 -403L8 -225Q0 -217 0 -205.5Q0 -194 9 -186L111 -88Q120 -79 132.5 -80.5Q145 -82 153 -92L299 -297Q304 -305 303.5 -314.5Q303 -324 296 -331L281 -346L296 -362L320 -337L366 -201Q369 -193 376 -187.5Q383 -182 392 -182Q395 -182 399 -183L516 -215Q531 -219 536 -233Q539 -242 535.5 -251Q532 -260 524 -265L513 -272L477 -402L509 -429Q546 -403 588.5 -389.5Q631 -376 676 -376Q691 -376 706 -378Q714 -378 720 -383Q726 -388 729 -395L760 -475Q765 -489 756 -501.5Q747 -514 731 -512Q661 -505 599 -537L599 -543Q600 -562 593 -579Q586 -596 573 -610L559 -624L574 -640L601 -613Q609 -605 621 -605L622 -605Q635 -606 642 -615L813 -835Q819 -843 818.5 -853.5Q818 -864 811 -871L802 -881L867 -946Q875 -954 875 -966Q875 -978 866 -986ZM385 -445L371 -431Q366 -425 358.5 -425Q351 -425 345.5 -430.5Q340 -436 340 -443.5Q340 -451 345 -456L359 -470Q365 -476 372.5 -476Q380 -476 385.5 -470.5Q391 -465 391 -457.5Q391 -450 385 -445ZM309 -526L278 -556L372 -633L394 -611L309 -526ZM937 -438Q922 -438 908.5 -431Q895 -424 886 -412L813 -307Q807 -300 796.5 -299Q786 -298 779 -305L758 -326Q746 -338 728 -338L725 -338Q708 -338 695 -326L665 -295Q662 -292 662 -288Q662 -284 665 -281L844 -102Q847 -99 851 -99Q855 -99 858 -102L888 -133Q901 -145 901 -163L901 -165Q901 -183 888 -196L867 -216Q861 -223 861 -233.5Q861 -244 870 -250L975 -324Q987 -333 993.5 -346.5Q1000 -360 1000 -375Q1000 -401 981.5 -419Q963 -437 937 -437L937 -438ZM940 -358Q932 -358 926 -364Q920 -370 920 -378Q920 -386 926 -392Q932 -398 940.5 -398Q949 -398 954.5 -392Q960 -386 960 -378Q960 -370 954.5 -364Q949 -358 940 -358ZM660 -259Q657 -261 652.5 -261Q648 -261 645 -259L574 -187Q563 -176 563 -159.5Q563 -143 574 -131L589 -116Q595 -110 601 -114L636 -133L617 -98Q613 -92 619 -87L693 -12Q705 0 721.5 0Q738 0 750 -12L821 -83Q824 -86 824 -90Q824 -94 821 -97L660 -259Z',
    'icon-type-accessories': 'M703 -197Q659 -167 607 -151Q555 -135 500 -135Q445 -135 393 -151Q341 -167 297 -197L316 -109Q322 -84 342 -68Q362 -52 388 -52L612 -52Q638 -52 658 -68Q678 -84 684 -109L703 -197ZM297 -803Q341 -833 393 -849Q445 -865 500 -865Q555 -865 606.5 -849Q658 -833 702 -803L683 -890Q678 -916 658 -932Q638 -948 612 -948L388 -948Q362 -948 342 -932Q322 -916 316 -891L297 -803ZM500 -823Q588 -823 663 -779Q736 -736 779 -663Q823 -588 823 -500Q823 -412 779 -337Q736 -264 663 -221Q588 -177 500 -177Q412 -177 337 -221Q264 -264 221 -337Q177 -412 177 -500Q177 -588 221 -663Q264 -736 337 -779Q412 -823 500 -823ZM454 -660L454 -515Q454 -502 463 -492L580 -376Q589 -367 602 -367Q615 -367 624 -376Q633 -385 633 -398Q633 -411 624 -420L517 -528L517 -660Q517 -673 507.5 -682.5Q498 -692 485 -692Q472 -692 463 -682.5Q454 -673 454 -660Z',
    'icon-type-accessories-up': 'M589 -197Q544 -167 492.5 -151Q441 -135 385.5 -135Q330 -135 278.5 -151Q227 -167 182 -197L202 -109Q207 -84 227 -68Q247 -52 273 -52L498 -52Q523 -52 543 -68Q563 -84 569 -109L589 -197ZM182 -803Q227 -833 278.5 -849Q330 -865 385.5 -865Q441 -865 492 -849Q543 -833 588 -803L569 -890Q563 -916 543 -932Q523 -948 498 -948L273 -948Q247 -948 227 -932Q207 -916 202 -891L182 -803ZM385 -823Q473 -823 548 -779Q621 -736 664 -663Q708 -588 708 -500Q708 -412 664 -337Q621 -264 548 -221Q473 -177 385.5 -177Q298 -177 222 -221Q149 -264 107 -337Q62 -412 62 -500Q62 -588 107 -663Q149 -736 222 -779Q298 -823 385 -823ZM340 -660L340 -515Q340 -502 349 -492L465 -376Q475 -367 487.5 -367Q500 -367 509.5 -376Q519 -385 519 -398Q519 -411 510 -420L402 -528L402 -660Q402 -673 393 -682.5Q384 -692 371 -692Q358 -692 349 -682.5Q340 -673 340 -660ZM750 0Q731 0 717 -13.5Q703 -27 703 -47L703 -172L673 -172Q660 -172 648 -179Q636 -186 629.5 -199Q623 -212 625.5 -226.5Q628 -241 639 -252L737 -357Q755 -375 781 -375Q807 -375 825 -357L924 -251Q934 -241 936.5 -227.5Q939 -214 933.5 -201Q928 -188 916.5 -180Q905 -172 891 -172L859 -172L859 -47Q859 -27 845.5 -13.5Q832 0 812 0L750 0Z',
    'icon-type-box': 'M250 -997Q271 -1000 292 -1000L708 -1000Q729 -1000 750 -997L750 -625L625 -625Q625 -659 608 -687.5Q591 -716 562.5 -733Q534 -750 500 -750Q466 -750 437.5 -733Q409 -716 392 -687.5Q375 -659 375 -625L250 -625L250 -997ZM833 -625L1000 -625L1000 -708Q1000 -794 954 -866Q908 -936 833 -972L833 -625ZM625 -542L625 -500Q625 -466 608 -437.5Q591 -409 562.5 -392Q534 -375 500 -375Q466 -375 437.5 -392Q409 -409 392 -437.5Q375 -466 375 -500L375 -542L0 -542L0 -208Q0 -159 21.5 -116Q43 -73 81.5 -43.5Q120 -14 167 -4L167 -417Q167 -434 179 -446Q191 -458 208.5 -458Q226 -458 238 -446Q250 -434 250 -417L250 0L750 0L750 -417Q750 -434 762 -446Q774 -458 791.5 -458Q809 -458 821 -446Q833 -434 833 -417L833 -4Q880 -14 918.5 -43.5Q957 -73 978.5 -116Q1000 -159 1000 -208L1000 -542L625 -542ZM167 -625L167 -972Q92 -936 46 -866Q0 -794 0 -708L0 -625L167 -625ZM500 -458Q517 -458 529.5 -470.5Q542 -483 542 -500L542 -625Q542 -642 529.5 -654.5Q517 -667 500 -667Q483 -667 470.5 -654.5Q458 -642 458 -625L458 -500Q458 -483 470.5 -470.5Q483 -458 500 -458Z',
    'icon-type-cigarette': 'M958 -52Q941 -52 929 -64Q917 -76 917 -94L917 -260Q917 -278 929 -290Q941 -302 958.5 -302Q976 -302 988 -290Q1000 -278 1000 -260L1000 -94Q1000 -76 988 -64Q976 -52 958 -52ZM292 -302L104 -302Q76 -302 52 -288Q28 -274 14 -250Q0 -226 0 -198L0 -156Q0 -128 14 -104Q28 -80 52 -66Q76 -52 104 -52L292 -52L292 -302ZM792 -302L375 -302L375 -52L792 -52Q809 -52 821 -64Q833 -76 833 -94L833 -260Q833 -278 821 -290Q809 -302 792 -302ZM833 -427L833 -476Q833 -520 811.5 -558.5Q790 -597 752 -619L686 -659Q658 -676 641.5 -705Q625 -734 625 -766L625 -844Q625 -861 613 -873Q601 -885 583.5 -885Q566 -885 554 -873Q542 -861 542 -844L542 -766Q542 -712 569 -664Q596 -616 643 -588L709 -548Q728 -537 739 -517.5Q750 -498 750 -476L750 -427Q750 -410 762 -397.5Q774 -385 791.5 -385Q809 -385 821 -397.5Q833 -410 833 -427ZM1000 -510L1000 -541Q1000 -596 973 -644Q946 -692 899 -720L812 -772Q803 -777 797.5 -787Q792 -797 792 -808L792 -927Q792 -944 779.5 -956.5Q767 -969 750 -969Q733 -969 720.5 -956.5Q708 -944 708 -927L708 -808Q708 -775 724.5 -746Q741 -717 769 -700L856 -648Q884 -631 900.5 -602.5Q917 -574 917 -541L917 -510Q917 -493 929 -481Q941 -469 958.5 -469Q976 -469 988 -481Q1000 -493 1000 -510L1000 -510Z',
    'icon-type-cloth': 'M375 -1000L625 -1000Q625 -966 608 -937.5Q591 -909 562.5 -892Q534 -875 500 -875Q466 -875 437.5 -892Q409 -909 392 -937.5Q375 -966 375 -1000ZM867 -950Q792 -991 708 -998Q708 -942 679.5 -894.5Q651 -847 603.5 -819.5Q556 -792 500 -792Q444 -792 396.5 -819.5Q349 -847 320.5 -894.5Q292 -942 292 -998Q208 -991 133 -950Q71 -917 35.5 -856Q0 -795 0 -724L0 -624Q0 -590 17 -561.5Q34 -533 62.5 -516Q91 -499 125 -499L125 -625Q125 -642 137 -654.5Q149 -667 166.5 -667Q184 -667 196 -654.5Q208 -642 208 -625L208 -167Q208 -121 230.5 -83Q253 -45 291.5 -22.5Q330 0 375 0L625 0Q670 0 708.5 -22.5Q747 -45 769.5 -83Q792 -121 792 -167L792 -625Q792 -642 804 -654.5Q816 -667 833.5 -667Q851 -667 863 -654.5Q875 -642 875 -625L875 -500Q909 -500 937.5 -517Q966 -534 983 -562.5Q1000 -591 1000 -625L1000 -724Q1000 -795 964.5 -856Q929 -917 867 -950Z',
    'icon-type-cloth-up': 'M800 -33Q779 -33 764.5 -48Q750 -63 750 -83L750 -217L718 -217Q703 -217 690.5 -224.5Q678 -232 671.5 -245.5Q665 -259 667.5 -274.5Q670 -290 681 -302L786 -414Q806 -433 833.5 -433Q861 -433 880 -414L986 -301Q996 -291 999 -276.5Q1002 -262 996 -247.5Q990 -233 978 -225Q966 -217 951 -217L916 -217L916 -83Q916 -63 901.5 -48Q887 -33 867 -33L800 -33ZM300 -967L500 -967Q500 -940 486.5 -917Q473 -894 450 -880.5Q427 -867 400 -867Q373 -867 350 -880.5Q327 -894 313.5 -917Q300 -940 300 -967ZM694 -927Q634 -959 567 -965Q566 -920 543.5 -882Q521 -844 483 -822Q445 -800 400 -800Q355 -800 317 -822Q279 -844 256.5 -882Q234 -920 234 -965Q166 -959 106 -927Q57 -900 28.5 -851.5Q0 -803 0 -745L0 -666Q0 -639 13.5 -616Q27 -593 50 -579.5Q73 -566 100 -566L100 -667Q100 -680 110 -690Q120 -700 133.5 -700Q147 -700 157 -690Q167 -680 167 -667L167 -300Q167 -264 185 -233.5Q203 -203 233.5 -185Q264 -167 300 -167L500 -167Q536 -167 566.5 -185Q597 -203 615 -233.5Q633 -264 633 -300L633 -667Q633 -680 643 -690Q653 -700 666.5 -700Q680 -700 690 -690Q700 -680 700 -667L700 -567Q727 -567 750 -580.5Q773 -594 786.5 -616.5Q800 -639 800 -667L800 -745Q800 -803 771.5 -851.5Q743 -900 694 -927Z',
    'icon-type-currency': 'M500 -824Q412 -824 337 -779Q263 -737 221 -663Q176 -588 176 -500Q176 -412 221 -337Q263 -263 337 -221Q412 -176 500 -176Q588 -176 663 -221Q737 -263 779 -337Q824 -412 824 -500Q824 -588 779 -663Q737 -737 663 -779Q588 -824 500 -824ZM646 -500L500 -354L354 -500L500 -646L646 -500ZM854 -854Q783 -924 691.5 -962Q600 -1000 500 -1000Q400 -1000 308.5 -962Q217 -924 146.5 -853.5Q76 -783 38 -691.5Q0 -600 0 -500Q0 -400 38 -308.5Q76 -217 146.5 -146.5Q217 -76 308.5 -38Q400 0 500 0Q600 0 691.5 -38Q783 -76 853.5 -146.5Q924 -217 962 -308.5Q1000 -400 1000 -500Q1000 -600 962 -691.5Q924 -783 854 -854ZM500 -118Q396 -118 307 -170Q221 -221 170 -307Q118 -396 118 -500Q118 -604 170 -693Q221 -779 307 -830Q396 -882 500 -882Q604 -882 693 -830Q779 -779 830 -693Q882 -604 882 -500Q882 -396 830 -307Q779 -221 693 -170Q604 -118 500 -118Z',
    'icon-type-drink': 'M833 -666Q836 -706 812 -737Q792 -761 751 -782Q728 -794 676 -813Q640 -826 625 -833L625 -917Q642 -917 654.5 -929Q667 -941 667 -958.5Q667 -976 654.5 -988Q642 -1000 625 -1000L375 -1000Q358 -1000 345.5 -988Q333 -976 333 -958.5Q333 -941 345.5 -929Q358 -917 375 -917L375 -833L271 -792Q239 -784 213 -762.5Q187 -741 175 -709.5Q163 -678 167 -644.5Q171 -611 191 -583L625 -583Q642 -583 654.5 -571Q667 -559 667 -541.5Q667 -524 654.5 -512Q642 -500 625 -500L191 -500Q167 -462 167 -417Q167 -372 191 -333L625 -333Q642 -333 654.5 -321Q667 -309 667 -291.5Q667 -274 654.5 -262Q642 -250 625 -250L191 -250Q168 -212 168 -167Q168 -122 190 -83.5Q212 -45 250.5 -22.5Q289 0 333 0L667 0Q718 -1 760.5 -30.5Q803 -60 821 -108.5Q839 -157 826.5 -207Q814 -257 776 -292Q803 -315 817.5 -348Q832 -381 832 -417Q832 -453 817.5 -485.5Q803 -518 776 -542Q803 -565 818 -597.5Q833 -630 833 -666Z',
    'icon-type-food': 'M896 -896Q845 -946 780.5 -973Q716 -1000 644.5 -1000Q573 -1000 508 -973Q443 -946 393 -896Q327 -830 288 -678Q262 -572 251 -438Q246 -382 275 -334L117 -176Q109 -191 94.5 -199.5Q80 -208 63 -208Q37 -208 18.5 -190Q0 -172 0 -146Q0 -120 18.5 -101.5Q37 -83 63 -83Q77 -83 89 -89Q83 -77 83 -63Q83 -37 101.5 -18.5Q120 0 146 0Q172 0 190 -18.5Q208 -37 208 -63Q208 -80 199.5 -94.5Q191 -109 176 -117L334 -275Q375 -250 423 -250Q431 -250 438 -251Q545 -259 636 -279Q652 -282 661.5 -295.5Q671 -309 669 -325Q667 -341 667 -354Q667 -425 706 -482.5Q745 -540 808 -566Q875 -594 948 -577Q966 -573 981.5 -584Q997 -595 999 -614Q1005 -693 978 -766.5Q951 -840 896 -896L896 -896Z',
    'icon-type-grade': 'M417 0Q383 0 354 -17Q325 -34 308.5 -62.5Q292 -91 292 -125L292 -458L212 -458Q174 -458 142.5 -477Q111 -496 95 -528Q77 -565 83.5 -603.5Q90 -642 119 -671L382 -951Q414 -983 457 -994.5Q500 -1006 542.5 -994.5Q585 -983 617 -952L882 -670Q909 -643 916 -607Q923 -571 908.5 -535.5Q894 -500 863.5 -479.5Q833 -459 795 -458L709 -458L709 -125Q709 -91 692 -62.5Q675 -34 646.5 -17Q618 0 584 0L417 0Z',
    'icon-type-gun': 'M109 -607Q118 -604 129 -597Q151 -582 161 -561Q180 -520 155 -459Q121 -373 88 -281Q81 -261 84 -240.5Q87 -220 99 -203Q111 -186 129.5 -176.5Q148 -167 169 -167L285 -167Q312 -167 333 -184Q354 -201 360 -227L398 -407L503 -409Q540 -409 567.5 -432Q595 -455 603 -491L619 -567L851 -567Q858 -567 863 -572Q868 -577 868 -584L868 -592L900 -592Q907 -592 912 -596.5Q917 -601 917 -608L917 -621L98 -621Q99 -610 109 -607ZM452 -566Q451 -543 457 -525Q466 -501 487 -489Q490 -487 495 -487Q505 -487 509 -495Q513 -501 511 -507.5Q509 -514 503 -518Q484 -529 486 -567L584 -567L570 -497Q565 -473 546 -457.5Q527 -442 503 -442L405 -440L427 -544Q429 -553 436 -559Q443 -565 452 -566ZM900 -804L824 -804L824 -817Q824 -824 819 -828.5Q814 -833 807 -833Q800 -833 795 -828.5Q790 -824 790 -817L790 -804L194 -804Q175 -804 159 -795Q141 -814 111 -812Q104 -811 99.5 -806Q95 -801 95.5 -794Q96 -787 101.5 -782.5Q107 -778 114 -778Q128 -780 136 -772Q130 -762 128 -752L105 -654L917 -654L917 -788Q917 -795 912 -799.5Q907 -804 900 -804Z',
    'icon-type-gun-up': 'M109 -607Q118 -604 129 -597Q151 -582 161 -561Q180 -520 155 -459Q121 -373 88 -281Q81 -261 84 -240.5Q87 -220 99 -203Q111 -186 129.5 -176.5Q148 -167 169 -167L285 -167Q312 -167 333 -184Q354 -201 360 -227L398 -407L503 -409Q540 -409 567.5 -432Q595 -455 603 -491L619 -567L851 -567Q858 -567 863 -572Q868 -577 868 -584L868 -592L900 -592Q907 -592 912 -596.5Q917 -601 917 -608L917 -621L98 -621Q99 -610 109 -607ZM452 -566Q451 -543 457 -525Q466 -501 487 -489Q490 -487 495 -487Q505 -487 509 -495Q513 -501 511 -507.5Q509 -514 503 -518Q484 -529 486 -567L584 -567L570 -497Q565 -473 546 -457.5Q527 -442 503 -442L405 -440L427 -544Q429 -553 436 -559Q443 -565 452 -566ZM900 -804L824 -804L824 -817Q824 -824 819 -828.5Q814 -833 807 -833Q800 -833 795 -828.5Q790 -824 790 -817L790 -804L194 -804Q175 -804 159 -795Q141 -814 111 -812Q104 -811 99.5 -806Q95 -801 95.5 -794Q96 -787 101.5 -782.5Q107 -778 114 -778Q128 -780 136 -772Q130 -762 128 -752L105 -654L917 -654L917 -788Q917 -795 912 -799.5Q907 -804 900 -804ZM750 -125Q731 -125 717 -138.5Q703 -152 703 -172L703 -297L673 -297Q660 -297 648 -304Q636 -311 629.5 -324Q623 -337 625.5 -351.5Q628 -366 639 -377L737 -482Q755 -500 781 -500Q807 -500 825 -482L924 -376Q934 -366 936.5 -352.5Q939 -339 933.5 -326Q928 -313 916.5 -305Q905 -297 891 -297L859 -297L859 -172Q859 -152 845.5 -138.5Q832 -125 812 -125L750 -125Z',
    'icon-type-investment': 'M542 -958Q567 -958 589.5 -948.5Q612 -939 630 -921.5Q648 -904 657.5 -881Q667 -858 667 -833L667 -792L792 -792Q833 -792 871.5 -776Q910 -760 939 -730.5Q968 -701 984 -663Q1000 -625 1000 -583L1000 -250Q1000 -209 984 -170.5Q968 -132 939 -102.5Q910 -73 871.5 -57.5Q833 -42 792 -42L208 -42Q167 -42 128.5 -57.5Q90 -73 61 -102.5Q32 -132 16 -170.5Q0 -209 0 -250L0 -583Q0 -625 16 -663Q32 -701 61 -730.5Q90 -760 128.5 -776Q167 -792 208 -792L333 -792L333 -833Q333 -858 342.5 -881Q352 -904 370 -921.5Q388 -939 410.5 -948.5Q433 -958 458 -958L542 -958ZM444 -688L444 -630Q382 -619 350 -585Q320 -552 320 -504Q320 -467 332 -443Q346 -418 379.5 -400Q413 -382 474 -369Q510 -358 524 -353Q542 -345 548.5 -337.5Q555 -330 555 -315Q555 -300 543.5 -291Q532 -282 509 -282Q479 -282 465 -297Q454 -309 453 -333L313 -333Q313 -274 346 -236Q379 -198 444 -186L444 -125L570 -125L570 -185Q633 -196 666.5 -230Q700 -264 701 -317Q701 -356 686 -381Q670 -409 630.5 -429Q591 -449 518 -464Q488 -470 476 -479.5Q464 -489 464 -504Q464 -518 474 -525.5Q484 -533 506 -533Q532 -533 545 -520Q555 -508 557 -485L692 -485Q691 -541 662 -577Q631 -615 570 -628L570 -688L444 -688ZM458 -875Q441 -875 429 -863Q417 -851 417 -833L417 -792L583 -792L583 -833Q583 -851 571 -863Q559 -875 542 -875L458 -875Z',
    'icon-type-license': 'M542 -917L535 -917Q521 -954 489 -977Q457 -1000 417 -1000L333 -1000Q293 -1000 261 -977Q229 -954 215 -917L208 -917Q152 -917 104 -889Q56 -861 28 -813Q0 -765 0 -708L0 -208Q0 -152 28 -104Q56 -56 104 -28Q152 0 208 0L542 0Q598 0 646 -28Q694 -56 722 -104Q750 -152 750 -208L750 -708Q750 -765 722 -813Q694 -861 646 -889Q598 -917 542 -917ZM167 -250Q149 -250 137 -262Q125 -274 125 -291.5Q125 -309 137 -321Q149 -333 166.5 -333Q184 -333 196 -321Q208 -309 208 -291.5Q208 -274 196 -262Q184 -250 167 -250ZM583 -250L333 -250Q316 -250 304 -262Q292 -274 292 -291.5Q292 -309 304 -321Q316 -333 333 -333L583 -333Q601 -333 613 -321Q625 -309 625 -291.5Q625 -274 613 -262Q601 -250 583 -250ZM167 -417Q149 -417 137 -429Q125 -441 125 -458.5Q125 -476 137 -488Q149 -500 166.5 -500Q184 -500 196 -488Q208 -476 208 -458.5Q208 -441 196 -429Q184 -417 167 -417ZM583 -417L333 -417Q316 -417 304 -429Q292 -441 292 -458.5Q292 -476 304 -488Q316 -500 333 -500L583 -500Q601 -500 613 -488Q625 -476 625 -458.5Q625 -441 613 -429Q601 -417 583 -417ZM167 -583Q149 -583 137 -595.5Q125 -608 125 -625Q125 -642 137 -654.5Q149 -667 166.5 -667Q184 -667 196 -654.5Q208 -642 208 -625Q208 -608 196 -595.5Q184 -583 167 -583ZM583 -583L333 -583Q316 -583 304 -595.5Q292 -608 292 -625Q292 -642 304 -654.5Q316 -667 333 -667L583 -667Q601 -667 613 -654.5Q625 -642 625 -625Q625 -608 613 -595.5Q601 -583 583 -583Z',
    'icon-type-med': 'M792 -792L667 -792L667 -833Q667 -858 657.5 -881Q648 -904 630 -921.5Q612 -939 589.5 -948.5Q567 -958 542 -958L458 -958Q433 -958 410.5 -948.5Q388 -939 370 -921.5Q352 -904 342.5 -881Q333 -858 333 -833L333 -792L208 -792Q167 -792 128.5 -776Q90 -760 61 -730.5Q32 -701 16 -663Q0 -625 0 -583L0 -250Q0 -209 16 -170.5Q32 -132 61 -102.5Q90 -73 128.5 -57.5Q167 -42 208 -42L792 -42Q833 -42 871.5 -57.5Q910 -73 939 -102.5Q968 -132 984 -170.5Q1000 -209 1000 -250L1000 -583Q1000 -625 984 -663Q968 -701 939 -730.5Q910 -760 871.5 -776Q833 -792 792 -792ZM417 -833Q417 -851 429 -863Q441 -875 458 -875L542 -875Q559 -875 571 -863Q583 -851 583 -833L583 -792L417 -792L417 -833ZM625 -375L542 -375L542 -292Q542 -274 529.5 -262Q517 -250 500 -250Q483 -250 470.5 -262Q458 -274 458 -292L458 -375L375 -375Q358 -375 345.5 -387Q333 -399 333 -416.5Q333 -434 345.5 -446Q358 -458 375 -458L458 -458L458 -542Q458 -559 470.5 -571Q483 -583 500 -583Q517 -583 529.5 -571Q542 -559 542 -542L542 -458L625 -458Q642 -458 654.5 -446Q667 -434 667 -416.5Q667 -399 654.5 -387Q642 -375 625 -375Z',
    'icon-type-other': 'M94 -779Q115 -803 143 -820L393 -970Q442 -1000 500 -1000Q558 -1000 607 -970L857 -820Q885 -803 906 -779L500 -535L94 -779ZM542 -463L542 -5Q577 -12 607 -30L857 -180Q904 -208 931 -255.5Q958 -303 958 -358L958 -642Q958 -675 948 -706L542 -463ZM458 -463L52 -706Q42 -675 42 -642L42 -358Q42 -303 69 -255.5Q96 -208 143 -180L393 -30Q423 -12 458 -5L458 -463Z',
    'icon-type-property': 'M917 -761L917 -917Q917 -934 904.5 -946Q892 -958 875 -958Q858 -958 845.5 -946Q833 -934 833 -917L833 -818L617 -964Q563 -1000 500 -1000Q437 -1000 383 -964L92 -768Q49 -738 24.5 -692.5Q0 -647 0 -595L0 -208Q0 -152 28 -104Q56 -56 104 -28Q152 0 208 0L292 0Q309 0 321 -12Q333 -24 333 -42L333 -417Q333 -434 345.5 -446Q358 -458 375 -458L625 -458Q642 -458 654.5 -446Q667 -434 667 -417L667 -42Q667 -24 679 -12Q691 0 708 0L792 0Q848 0 896 -28Q944 -56 972 -104Q1000 -152 1000 -208L1000 -595Q1000 -644 978 -688Q956 -732 917 -761Z',
    'icon-type-quest': 'M983 -227L836 -374Q839 -401 833 -426Q831 -435 835 -444Q839 -453 848 -458Q879 -478 897.5 -511.5Q916 -545 916 -583.5Q916 -622 897.5 -655Q879 -688 848 -708Q839 -714 835 -722.5Q831 -731 833 -740Q842 -778 831.5 -814.5Q821 -851 794 -878Q767 -905 730 -915.5Q693 -926 656 -918Q647 -916 638.5 -920Q630 -924 624 -932Q604 -963 570.5 -981.5Q537 -1000 499.5 -1000Q462 -1000 428.5 -981.5Q395 -963 375 -932Q370 -924 361 -920Q352 -916 343 -918Q306 -926 269 -915.5Q232 -905 205 -878Q178 -851 168 -816Q157 -778 166 -740Q168 -731 164 -722.5Q160 -714 152 -709Q120 -688 101.5 -655Q83 -622 83 -583.5Q83 -545 101.5 -511.5Q120 -478 152 -458Q160 -453 164 -444Q168 -435 166 -426Q160 -401 164 -374L16 -227Q3 -214 -0.5 -196.5Q-4 -179 3 -162Q10 -145 25 -135Q40 -125 58 -125L123 -125L123 -60Q123 -34 141 -17.5Q159 -1 183 -1Q207 -1 224 -18L407 -201L408 -200Q421 -189 429 -185Q462 -167 499.5 -167Q537 -167 570 -185Q578 -189 590 -199L592 -200L774 -18Q792 -1 815.5 -1Q839 -1 857 -17.5Q875 -34 875 -60L875 -125L940 -125Q959 -125 973.5 -135Q988 -145 995 -162Q1002 -179 998.5 -196.5Q995 -214 982 -227L983 -227ZM500 -792Q528 -792 552 -778Q576 -764 590 -740Q604 -716 604 -687.5Q604 -659 590 -635Q576 -611 552 -597Q528 -583 500 -583Q472 -583 448 -597Q424 -611 410 -635Q396 -659 396 -687.5Q396 -716 410 -740Q424 -764 448 -778Q472 -792 500 -792ZM500 -542Q558 -542 602.5 -506.5Q647 -471 661 -416L650 -416Q606 -416 567 -397.5Q528 -379 500 -346Q471 -379 432 -397.5Q393 -416 349 -416L339 -416Q353 -471 397.5 -506.5Q442 -542 500 -542Z',
    'icon-type-scroll': 'M917 -208Q941 -208 960.5 -195.5Q980 -183 991 -162.5Q1002 -142 1000 -118Q999 -108 998 -104Q984 -58 945.5 -29Q907 0 858 0L468 0Q500 -47 500 -104Q500 -132 514 -156Q528 -180 552 -194Q576 -208 604 -208L917 -208ZM63 -1000Q37 -1000 18.5 -981.5Q0 -963 0 -938L0 -896Q0 -868 14 -844Q28 -820 52 -806Q76 -792 104 -792L125 -792L125 -938Q125 -963 106.5 -981.5Q88 -1000 63 -1000ZM194 -1000Q208 -970 208 -938L208 -110Q208 -69 235 -37Q262 -5 302 -1Q332 3 358.5 -10.5Q385 -24 401 -49Q417 -74 417 -104Q417 -155 442 -198Q467 -241 510 -266.5Q553 -292 604 -292L833 -292L833 -833Q833 -879 810.5 -917Q788 -955 750 -977.5Q712 -1000 667 -1000L194 -1000Z',
    'icon-type-source': 'M617 -515L500 -427L383 -515L500 -836L617 -515ZM302 -537L461 -973Q466 -985 476.5 -992.5Q487 -1000 500 -1000Q463 -1000 429 -984Q395 -968 371 -939L83 -596Q48 -550 42 -494L302 -537ZM539 -973L698 -537L958 -494Q951 -551 916 -597L629 -939Q606 -968 572 -984Q538 -1000 500 -1000Q514 -1000 524.5 -992.5Q535 -985 539 -973ZM459 -354L323 -456L49 -411Q63 -362 98 -326L380 -46Q413 -12 459 0L459 -354ZM677 -456L542 -354L542 0Q587 -11 619 -45L904 -327Q938 -363 952 -410L677 -456Z',
    'icon-type-tuning': 'M573 -549Q553 -549 539 -534.5Q525 -520 525 -500Q525 -480 539 -465.5Q553 -451 573.5 -451Q594 -451 608 -465.5Q622 -480 622 -500Q622 -520 608 -534.5Q594 -549 573 -549ZM606 -697L606 -609Q644 -598 667 -564L751 -592Q729 -633 691 -661.5Q653 -690 606 -697ZM771 -530L687 -503L687 -500Q687 -462 664 -431L716 -360Q743 -387 758 -423.5Q773 -460 773 -500Q773 -515 771 -530ZM573 -927L179 -927Q166 -927 156.5 -917.5Q147 -908 147 -894.5Q147 -881 156.5 -871.5Q166 -862 179 -862L348 -862Q294 -828 253 -781L32 -781Q19 -781 9.5 -771.5Q0 -762 0 -748.5Q0 -735 9.5 -725.5Q19 -716 32 -716L206 -716Q147 -616 147 -500Q147 -432 168 -369Q188 -307 225 -254L133 -254Q120 -254 110.5 -244.5Q101 -235 101 -221.5Q101 -208 110.5 -198.5Q120 -189 133 -189L282 -189Q312 -160 348 -138L36 -138Q22 -138 12.5 -128.5Q3 -119 3 -105.5Q3 -92 12.5 -82.5Q22 -73 36 -73L573 -73Q689 -73 789 -132Q885 -188 942 -285Q1000 -384 1000 -500Q1000 -616 942 -715Q885 -812 789 -868Q689 -927 573 -927ZM731 -287Q731 -287 731 -287L727 -284Q694 -261 655 -248Q616 -235 573.5 -235Q531 -235 492 -248Q453 -261 420 -284L416 -287Q366 -324 337.5 -380Q309 -436 309 -500Q309 -572 344.5 -632.5Q380 -693 441 -729Q502 -765 573.5 -765Q645 -765 706 -729Q767 -693 802.5 -632.5Q838 -572 838 -500Q838 -436 809.5 -380Q781 -324 731 -287ZM396 -592L480 -564Q503 -598 541 -609L541 -697Q494 -690 456 -661.5Q418 -633 396 -592ZM611 -393Q593 -386 573.5 -386Q554 -386 536 -393L484 -321Q526 -300 573.5 -300Q621 -300 663 -321L611 -393ZM460 -500Q460 -501 460 -502L460 -503L376 -530Q374 -515 374 -500Q374 -460 389 -423.5Q404 -387 431 -360L483 -431Q460 -462 460 -500Z',
    'icon-type-tuning-up': 'M813 0Q793 0 779.5 -13.5Q766 -27 766 -47L766 -172L736 -172Q722 -172 710 -179Q698 -186 692 -199Q686 -212 688.5 -226.5Q691 -241 701 -252L800 -357Q818 -375 843.5 -375Q869 -375 887 -357L987 -251Q996 -241 999 -227.5Q1002 -214 996.5 -201Q991 -188 979.5 -180Q968 -172 954 -172L922 -172L922 -47Q922 -27 908 -13.5Q894 0 875 0L813 0ZM430 -529Q415 -529 404 -518.5Q393 -508 393 -492.5Q393 -477 404 -466.5Q415 -456 430 -456Q445 -456 456 -466.5Q467 -477 467 -492.5Q467 -508 456 -518.5Q445 -529 430 -529ZM454 -640L454 -574Q483 -566 500 -541L563 -561Q547 -593 518.5 -614Q490 -635 454 -640ZM578 -515L515 -495L515 -493Q515 -464 498 -441L537 -387Q557 -408 568.5 -435Q580 -462 580 -493Q580 -504 578 -515ZM430 -813L134 -813Q124 -813 117 -805.5Q110 -798 110 -788Q110 -778 117 -771Q124 -764 134 -764L261 -764Q221 -739 189 -703L24 -703Q14 -703 7 -696Q0 -689 0 -679Q0 -669 7 -662Q14 -655 24 -655L154 -655Q110 -580 110 -493Q110 -442 125.5 -395Q141 -348 169 -308L100 -308Q90 -308 83 -301Q76 -294 76 -284Q76 -274 83 -266.5Q90 -259 100 -259L211 -259Q234 -238 261 -221L27 -221Q17 -221 10 -214Q3 -207 3 -197Q3 -187 10 -180Q17 -173 27 -173L430 -173Q517 -173 591 -216Q664 -259 706 -331Q750 -406 750 -492.5Q750 -579 706 -654Q664 -726 591 -769Q517 -812 430 -812L430 -813ZM548 -333Q548 -333 548 -333L545 -331Q493 -294 430 -294Q367 -294 315 -331L312 -333Q275 -361 253.5 -402.5Q232 -444 232 -493Q232 -546 258.5 -592Q285 -638 330.5 -664.5Q376 -691 430 -691Q484 -691 529.5 -664.5Q575 -638 602 -592Q629 -546 629 -493Q629 -444 607 -402.5Q585 -361 548 -333ZM297 -561L360 -541Q377 -566 406 -574L406 -640Q371 -635 342 -614Q313 -593 297 -561ZM458 -412Q445 -407 430 -407Q415 -407 402 -412L363 -359Q394 -343 430 -343Q466 -343 497 -359L458 -412ZM345 -493Q345 -493 345 -494L345 -495L282 -515Q280 -504 280 -493Q280 -462 291.5 -435Q303 -408 324 -387L362 -441Q345 -464 345 -493Z',
    'icon-type-vehicle': 'M994 -635Q987 -644 974 -644L877 -644Q832 -763 786 -793Q727 -832 610 -847Q500 -861 390 -847Q274 -832 214 -793Q168 -763 123 -644L26 -644Q13 -644 5.5 -634.5Q-2 -625 1 -614L15 -544Q17 -535 24 -529Q31 -523 40 -523L69 -523Q48 -500 37.5 -470.5Q27 -441 27 -410Q27 -373 41 -340Q55 -307 81 -283L82 -282L82 -185Q82 -169 93 -157.5Q104 -146 120 -146L210 -146Q226 -146 237.5 -157.5Q249 -169 249 -185L249 -224L751 -224L751 -185Q751 -169 762.5 -157.5Q774 -146 790 -146L880 -146Q896 -146 907 -157.5Q918 -169 918 -185L918 -280Q945 -305 959 -338Q973 -371 973 -407Q973 -439 962 -469Q951 -499 929 -523L960 -523Q969 -523 976 -529Q983 -535 985 -544L1000 -614Q1002 -625 994 -635ZM256 -729Q303 -760 404 -772Q500 -783 596 -772Q696 -760 744 -729Q758 -720 776 -685Q792 -653 810 -604L190 -604Q208 -653 224 -685Q242 -720 256 -729ZM141 -401Q141 -432 163 -454Q185 -476 216.5 -476Q248 -476 270 -454Q292 -432 292 -400.5Q292 -369 270 -347Q248 -325 216.5 -325Q185 -325 163 -347Q141 -369 141 -401ZM784 -325Q753 -325 731 -347Q709 -369 709 -400.5Q709 -432 731 -454Q753 -476 784.5 -476Q816 -476 838 -454Q860 -432 860 -400.5Q860 -369 838 -347Q816 -325 784 -325Z'
  };
  var IB_GW = {"icon-type-license":750};   // advance ของ glyph ที่ไม่เท่า upm
  /*IBGLYPH-END*/
  // ตัวช่วยกลางอิโมจิของเกม (ตอนนี้ $ = โค้ด :CASH:) : ใช้อักขระ U+1FC22 ของฟอนต์ client-icons ที่เกมมีอยู่แล้ว (ฟอนต์สีแบบ COLR) ; ฟอนต์มาจาก (1) หน้านี้ถ้าเกมประกาศไว้ หรือ (2) Lua อ่านจาก frontend.zip ของเครื่องผู้ใช้แล้วส่งมา (ibFont) ; ไม่ได้ทั้งคู่ = $ ที่วาดเอง ; ยังไม่เข้ารุ่นปล่อย
  var EMOJI = { CASH: { cp: 0x1FC22, price: ['.lvqPill.s', '.lvqPill.b', '.lvdRow b.s', '.lvdRow b.b', '.lvdKpi b.s', '.lvdKpi b.b'] } };
  var EMOJI_DRAWN = { CASH: 'data:image/svg+xml;utf8,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><text x="32" y="52" font-size="62" font-weight="700" text-anchor="middle" fill="#3fd070" font-family="Arial,Helvetica,sans-serif">$</text></svg>') };
  function ciSvg(cp) {   // glyph สีของฟอนต์ client-icons เป็น SVG (เฉพาะที่ฝังไว้ใน IB_CI) ; ไม่มี = ''
    var o = typeof IB_CI !== 'undefined' && IB_CI.g[cp.toString(16)]; if (!o) return '';
    var m = IB_CI.m, h = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 ' + (-m[1]) + ' ' + m[0] + ' ' + (m[1] - m[2]) + '">';
    for (var i = 0; i < o.length; i++) h += '<path fill="' + o[i][1] + '" d="' + o[i][0] + '"/>';
    return h + '</svg>';
  }
  if (ciSvg(0x1FC22)) EMOJI_DRAWN.CASH = 'data:image/svg+xml;utf8,' + encodeURIComponent(ciSvg(0x1FC22));   // มือถือ/ไม่มีฟอนต์: $ ตัวจริงของเกม (แทนตัว $ ที่วาดเอง)
  function cpStr(cp) { if (String.fromCodePoint) return String.fromCodePoint(cp); cp -= 0x10000; return String.fromCharCode(0xD800 + (cp >> 10), 0xDC00 + (cp & 1023)); }
  function emojiCss() {
    var css = '', code, fam = IBF.ci, base = 'display:inline-block;margin-right:.3em;vertical-align:.078em;line-height:1;';   // vertical-align:0 = กึ่งกลางภาพ $ อยู่ที่ราว .35em เหนือ baseline (กึ่งกลางตัวเลข/ข้อความ) ตามที่เจ้าของเห็นว่าพอดี
    // ไม่มีฟอนต์: ให้ภาพ $ มีกล่อง/ตำแหน่งเดียวกับ glyph ในฟอนต์ (กว้าง 1em สูง ascent+descent ฐานที่ baseline-descent) ; ไม่มีข้อมูลฟอนต์ใช้ค่าเดิม
    var cm = typeof IB_CI !== 'undefined' ? IB_CI.m : [1024, 927, -217], cw = .85, chh = .95, cva = -.115;   // $ ย่อเป็น .85 เท่า (สูง .95em) กึ่งกลางที่ราว .36em เหนือ baseline = กึ่งกลางตัวเลข ไม่ล้ำต่ำกว่าบรรทัด
    for (code in EMOJI) {
      var lc = code.toLowerCase(), ch = '\\' + EMOJI[code].cp.toString(16).toUpperCase(), sel = EMOJI[code].price.map(function (s) { return '#lvmRoot ' + s + ':before'; }).join(',');
      if (fam) {   // อักขระจากฟอนต์เกม
        css += '#lvmRoot .lvEm-' + lc + ':before,' + sel + '{content:"' + ch + '";font-family:"' + fam + '";font-style:normal;font-weight:400;' + base + 'font-size:.85em}';
      } else {     // วาดเอง
        css += '#lvmRoot .lvEm-' + lc + '{background-image:url("' + EMOJI_DRAWN[code] + '")}';
        css += sel + '{content:"";width:' + cw + 'em;height:' + chh + 'em;background:center/100% 100% no-repeat url("' + EMOJI_DRAWN[code] + '");' + base + 'vertical-align:' + cva + 'em}';
        css += '#lvmRoot .lvEm{display:inline-block;width:' + cw + 'em;height:' + chh + 'em;margin-right:.3em;vertical-align:' + cva + 'em;background-position:center;background-size:100% 100%;background-repeat:no-repeat}';
      }
    }
    return css;
  }
  function emojiApply() {
    var st = document.getElementById('lvmEmStyle');
    if (!st) { st = document.createElement('style'); st.id = 'lvmEmStyle'; document.head.appendChild(st); }
    st.textContent = emojiCss();
  }
  function emoji(code) { return EMOJI[code] ? '<i class="lvEm lvEm-' + code.toLowerCase() + '"></i>' : ''; }   // HTML ของไอคอน (ใช้เมื่อต้องแทรกในมาร์กอัป)
  // ---- โหลดฟอนต์ของเกม (ใช้ร่วมกับ itembadge) : k = 'icon' (app.icon ป้ายประเภท) | 'ci' (client-icons อิโมจิ) ----
  var IBF = { icon: '', ci: '', hn: '' }, IBF_CB = { icon: [], ci: [], hn: [] }, IBF_ASKED = {};
  var IBF_PAGE = { icon: ['icon', ''], ci: ['client-icons', cpStr(0x1FC22)], hn: ['HeadingNowRegular', '0123'] }, IBF_OWN = { icon: 'lvmIbIcon', ci: 'lvmIbCI', hn: 'lvmIbHN' };
  function ibFontDone(k, fam) { IBF[k] = fam || ''; var cbs = IBF_CB[k]; IBF_CB[k] = []; for (var i = 0; i < cbs.length; i++) { try { cbs[i](IBF[k]); } catch (e) {} } }
  function ibFont(k, cb) {   // เรียกซ้ำได้ ; cb(ชื่อฟอนต์ | '') เมื่อรู้ผล (ครั้งเดียว)
    if (IBF[k]) { if (cb) cb(IBF[k]); return; }
    if (cb) IBF_CB[k].push(cb);
    if (IBF_ASKED[k]) return; IBF_ASKED[k] = 1;
    var ask = function () { send('lvm|ibfont:' + k); setTimeout(function () { if (!IBF[k]) ibFontDone(k, ''); }, 5000); };
    try {
      document.fonts.load('16px "' + IBF_PAGE[k][0] + '"', IBF_PAGE[k][1]).then(function (l) { if (l && l.length) ibFontDone(k, IBF_PAGE[k][0]); else ask(); }, ask);
    } catch (e) { ask(); }
  }
  emojiApply();
  ibFont('ci', function () { emojiApply(); });   // ต้องการฟอนต์อิโมจิ ; ไม่ได้ = $ วาดเอง
  // คำอธิบายไอเทมต้นฉบับของเกม (เซิร์ฟเวอร์แนบเป็น desc: "{RRGGBB}" = สีของข้อความต่อจากนี้ ; ":uHEX:" = อีโมจิ (ฟอนต์ client-icons ของเกม) ; ขึ้นบรรทัด/เว้นวรรคตามเดิมด้วย white-space:pre-wrap)
  // ความปลอดภัย: ไม่ใส่ HTML ดิบเลย — ข้อความผ่าน esc() ทุกท่อน, สีรับเฉพาะ hex 6 ตัว, อีโมจิรับเฉพาะรหัสอักขระที่ตรวจช่วงแล้ว, ชื่อฟอนต์มาจากค่าคงที่ของเราเอง
  function emojiSpan(cp) {
    if (!(cp >= 0x20 && cp <= 0x10FFFF) || (cp >= 0xD800 && cp <= 0xDFFF)) return '';
    var fam = IBF.ci;
    if (!fam && cp >= 0x1FC00 && cp <= 0x1FCFF) { var cs = ciSvg(cp); return cs ? '<span class="lviEm" style="display:inline-block;width:.85em;height:.95em;vertical-align:-.115em">' + cs.replace('<svg ', '<svg style="width:100%;height:100%" ') + '</span>' : ''; }   // อักขระเฉพาะของเกม: มี glyph ที่ฝังไว้ = วาดเป็น SVG ; ไม่มี = ไม่แสดง (กันช่องสี่เหลี่ยมว่าง)
    return '<span class="lviEm"' + (fam ? ' style="font-family:\'' + fam + '\',sans-serif"' : '') + '>' + esc(cpStr(cp)) + '</span>';
  }
  function richHtml(src) {
    var s = String(src || '').replace(/\r/g, '').replace(/^[ \t]*\{\}[ \t]*\n?/gm, '').replace(/\n{3,}/g, '\n\n'), re = /\{([0-9A-Fa-f]{6})\}|:u([0-9a-fA-F]{4,6}):/g, out = '', col = '', last = 0, m;
    function flush(t) { if (!t) return; var e = esc(t); out += col ? '<span style="color:#' + col + '">' + e + '</span>' : e; }
    while ((m = re.exec(s))) {
      flush(s.slice(last, m.index)); last = re.lastIndex;
      if (m[1]) col = m[1].toLowerCase(); else out += emojiSpan(parseInt(m[2], 16));
    }
    flush(s.slice(last));
    return out;
  }
  function descKey(t) { return String(t || '').replace(/\{[0-9A-Fa-f]{6}\}|:u[0-9a-fA-F]{4,6}:/g, '').replace(/[^0-9A-Za-z\u0400-\u04FF\u0E00-\u0E7F]/g, '').toLowerCase(); }
  // ข้อความที่ขูดมาจากหน้าต่างเกมแต่ "ไม่อยู่" ในคำอธิบายต้นฉบับ (เช่น "Можно хранить в одной ячейке: 200 ед.") ยังแสดงต่อท้าย ; ที่ซ้ำกับต้นฉบับตัดออก
  var DESC_WL = /^(?:Можно хранить в одной ячейке:\s*[\d\s.,]+\s*ед\.?(?: предмета\.?)?)$/i;   // whitelist: แสดงเฉพาะบรรทัดที่รู้จักเท่านั้น
  function descExtra(texts, dsc) {
    var dk = descKey(dsc), out = [];
    for (var i = 0; i < texts.length; i++) { var t = String(texts[i] || '').replace(/\s+/g, ' ').trim(), k = descKey(t); if (k && dk.indexOf(k) < 0 && DESC_WL.test(t)) out.push(t); }
    return out;
  }
  function descCount(c) { return c ? 'Количество данного предмета на сервере: ' + String(c).replace(/\B(?=(\d{3})+(?!\d))/g, ' ') : ''; }   // เลขจาก count ที่เซิร์ฟเวอร์มี (ในเกมแสดงบรรทัดนี้ท้ายคำอธิบาย ; รูปแบบตัวคั่นหลักพันเป็นการสันนิษฐาน)
  // สกินที่ "ค่าเฉพาะชิ้น" ถูกเกมแทนที่ตอนแสดง (items.bin มี "Неизвестн…" เป็นที่ว่าง) : ข้อความคงที่ของไอเทมที่เหลืออยู่ในบรรทัดที่ขูดจากหน้าต่าง (เนื้อเรื่อง/วิธีได้มา/ย่อหน้าอธิบาย)
  // ต้องตัดทุกอย่างที่เป็นค่าของชิ้นเดียวออก (ระดับคุณภาพ, принадлежность, верность, улучшение N/M, бонус от улучшения, "Общий бонус(ก๊ก): +N", สถานะกลุ่มอนิเมชัน) — กันค่าของชิ้นหนึ่งไปโผล่เป็นของทุกชิ้น
  var SKIN_EMO = /^(?::[A-Za-z0-9_]+:|[\uD83C-\uD83E][\uDC00-\uDFFF]|[\u2600-\u27BF])/, EMO_NAMES = { boom: '\uD83D\uDCA5' };
  function skinDyn(dsc) { return /Неизвестн/.test(String(dsc || '')); }
  function skinHide(d) { return String(d || '').split('\n').filter(function (l) { return !/Неизвестн/.test(l); }).join('\n'); }   // "Неизвестный: ชื่อ" / "Принадлежность: Неизвестная" = ที่ว่างของ items.bin ไม่ใช่ข้อมูลจริง
  function skinSplit(d) { var m = /^([\s\S]*?Неизвестн[^\n]*?)(Скин можно[\s\S]*)$/.exec(String(d || '')); return m ? [m[1].replace(/\s+$/, ''), m[2]] : null; }   // ในเกมมีย่อหน้าคั่นระหว่างสองท่อนนี้ ; items.bin ติดกัน = บรรทัดหาย
  function skinPre(lines) {
    var out = [], skip = false, dropP = false;
    for (var i = 0; i < lines.length; i++) {
      var t = String(lines[i] || '').replace(/\s+/g, ' ').trim();
      if (!t) { skip = false; dropP = false; out.push(''); continue; }
      if (/^[-\u2013\u2014\u2022\s]*Бонус от улучшения\s*:/i.test(t)) { skip = true; continue; }   // ก้อนค่าของชิ้น (ต่อเนื่องจนบรรทัดว่าง)
      if (skip) continue;
      if (/^[-\u2013\u2014\u2022\s]*(?:Улучшение|Принадлежн|Приналежн|Верность|Одержимый|Класс качества|Характеристики)(?:\s|:|$)/i.test(t)) continue;
      if (/Рожден в/.test(t) || /Общий бонус/.test(t)) { dropP = true; continue; }   // ย่อหน้าโบนัสก๊ก = ค่าเฉพาะชิ้น (ชิ้นก๊กอื่น/ไม่มีก๊ก ไม่มีย่อหน้านี้) -> ไม่ใช่ข้อความคงที่
      if (dropP && !(SKIN_EMO.test(t) || /Группа анимаций|^Скин можно/.test(t))) continue;   // บรรทัดต่อของย่อหน้าที่ตัดทิ้ง
      dropP = false;
      t = t.replace(/^:([A-Za-z0-9_]+):/, function (a, n) { return EMO_NAMES[n] || a; });
      if (/Группа анимаций/i.test(t)) {   // ชื่อกลุ่มคงที่ ; วงเล็บท้าย (Нужно N верности / Активировано) เป็นสถานะของชิ้น
        t = t.replace(/\s*\([^)]*\)\s*$/, '').replace(/^(?::[A-Za-z0-9_]+:|[\uD83C-\uD83E][\uDC00-\uDFFF]|[\u2600-\u27BF])\s*/, '');
        if (out.length && out[out.length - 1] !== '') out.push('');
        out.push(t); out.push(''); continue;
      }
      t = t.replace(/\s*Общий бонус\s*\([^)]*\)\s*:\s*[+\-]?\d+\s*проц\.?\s*$/i, '');
      if (!t) continue;
      if ((SKIN_EMO.test(t) || /^Скин можно/.test(t)) && out.length && out[out.length - 1] !== '') out.push('');   // ย่อหน้าใหม่ (อีโมจินำหน้า / ประโยคท้ายที่ items.bin มีอยู่แล้ว ต้องแยกเพื่อกันซ้ำ)
      out.push(t);
    }
    return out;
  }
  function skinParas(texts, dsc) {   // ย่อหน้าคงที่ที่ยังไม่อยู่ใน desc ของ items.bin
    var dk = descKey(dsc), out = [];
    for (var i = 0; i < texts.length; i++) { var t = String(texts[i] || '').replace(/\s+/g, ' ').trim(), k = descKey(t); if (k && dk.indexOf(k) < 0 && !DESC_WL.test(t)) out.push(t); }
    return out;
  }
  function descBlock(o) {   // desc ของ items.bin + (สกิน) ย่อหน้าคงที่คั่นตรงที่เกมแทรก
    var sp = skinSplit(o.desc), h = '', hd = sp ? skinHide(sp[0]) : '';
    if (sp && o.paras && o.paras.length) {
      if (hd) h += '<div class="lviRich">' + richHtml(hd) + '</div>';
      for (var i = 0; i < o.paras.length; i++) h += '<div class="lviTx lviLore">' + richHtml(o.paras[i]) + '</div>';
      return h + '<div class="lviRich">' + richHtml(sp[1]) + '</div>';
    }
    return '<div class="lviRich">' + richHtml(sp ? (hd ? hd + '\n' : '') + sp[1] : (skinDyn(o.desc) ? skinHide(o.desc) : o.desc)) + '</div>';
  }
  ibFont('ci', function () { try { if (S.detail) paintDetail(); } catch (e) {} });   // ฟอนต์อิโมจิมาทีหลัง -> วาดหน้ารายละเอียดใหม่
  // แถบข้างซ้ายหุบเหลือแต่ไอคอน (กว้าง 60px) : ปุ่มหุบ/กางเป็นแถวแรกของแถบ ; จำค่าใน localStorage 'lvmSideMini' ('1' หุบ / '0' กาง) ; ไม่เคยเลือก = จอแคบ (<1100px) หรือมือถือ (data-mob) หุบเอง
  // CSS ทั้งหมดอยู่ใต้ .lvmPanel.mini (บรรทัด DEV ใน CSS) ; กราฟรายละเอียดมี ResizeObserver อยู่แล้ว (IP.ro) + ส่ง resize ของหน้าต่างหลังแอนิเมชันเผื่อส่วนอื่น
  T.th.side_min = 'ย่อแถบข้าง'; T.ru.side_min = 'Свернуть панель'; T.en.side_min = 'Collapse sidebar';
  T.th.side_max = 'ขยายแถบข้าง'; T.ru.side_max = 'Развернуть панель'; T.en.side_max = 'Expand sidebar';
  var SM_AUTO = null;   // หุบอัตโนมัติตอนเปิดหน้ารายละเอียดไอเทม (itempage2) : {restore: สถานะ mini ที่จะคืนตอนย้อนกลับ} ; ไม่เขียน localStorage
  function sideMiniWanted() {
    var v = null; try { v = localStorage.getItem('lvmSideMini'); } catch (e) {}
    if (v === '1') return true;
    if (v === '0') return false;
    var r = document.getElementById('lvmRoot');
    return (window.innerWidth || 9999) < 1100 || !!(r && r.hasAttribute('data-mob'));
  }
  function sideMiniApply(on) {
    var p = document.querySelector('#lvmRoot .lvmPanel'); if (!p) return;
    p.classList.toggle('mini', !!on);
    var tg = document.getElementById('lvmSideTg');
    if (tg) { tg.title = tr(on ? 'side_max' : 'side_min'); var sp = tg.querySelector('span'); if (sp) sp.textContent = tr('side_min'); }
  }
  function sideMiniSet(on) {
    if (SM_AUTO) SM_AUTO.restore = !!on;   // ผู้ใช้กดเองระหว่างอยู่ในหน้าไอเทม = ค่าที่คืนตอนย้อนกลับ
    try { localStorage.setItem('lvmSideMini', on ? '1' : '0'); } catch (e) {}
    sideMiniApply(on);
    setTimeout(function () { try { var ev = document.createEvent('Event'); ev.initEvent('resize', true, false); window.dispatchEvent(ev); } catch (e) {} }, 220);
  }
  function sideMiniInit(root) {
    var sd = root.querySelector('.lvmSide'); if (!sd) return;
    var tg = document.createElement('div'); tg.className = 'lvmSideTg'; tg.id = 'lvmSideTg';
    tg.innerHTML = '<i>' + icon('caret') + '</i><span></span>';
    tg.onclick = function () { var p = document.querySelector('#lvmRoot .lvmPanel'); sideMiniSet(!(p && p.classList.contains('mini'))); };
    sd.insertBefore(tg, sd.firstChild);
    sd.onmouseover = function (e) {   // ชื่อเมนู/เซิร์ฟเวอร์เป็น tooltip ตอนหุบ (ตั้งตอนชี้ ไม่ต้องแก้ตัวสร้างเมนู)
      var p = document.querySelector('#lvmRoot .lvmPanel'); if (!p || !p.classList.contains('mini') || !e.target.closest) return;
      var n = e.target.closest('.lvmNav');
      if (n) { if (!n.title) { var sp = n.querySelector('span'); if (sp) n.title = sp.textContent; } return; }
      var c = e.target.closest('.lvmSrvC');
      if (c && !c.title) { var b = c.querySelector('.lvmSrvH b'); if (b) c.title = b.textContent; }
    };
    sideMiniApply(SM_AUTO ? true : sideMiniWanted());
  }
  // ป้ายไอเทม: (1) ประเภทมุมขวาบน = อักขระของฟอนต์ app.icon ของเกม (ไม่มีฟอนต์ = SVG ที่วาดเอง) (2) effect overlay มุมซ้ายบน/พื้นหลังเคลื่อนไหว = ภาพจาก items.zip ของเกม (file:///arizona/items.zip/effects/ -> data URL จาก Lua -> ไม่แสดง) (3) ตัวกรองประเภท/เซ็ต (4) ป้ายราคา $ ที่มุมขวาล่างของช่อง
  // ตารางมาจากเซิร์ฟเวอร์เรา (/itembadge -> Lua แคช -> lvm|ib -> LVM.ib) : i[id]=[effect,set,flags(1=active,2=ซ่อนไอคอน)], eff[], sets[], cp{class:hex}, t2i{type:class}
  var IB = { d: null, fx: {}, fxAsk: {} };
  S.ibT = ''; S.ibS = 0; S.ibO = false;
  T.th.ib_all = 'ทั้งหมด'; T.ru.ib_all = 'Все'; T.en.ib_all = 'All';
  T.th.ib_set = 'เซ็ต'; T.ru.ib_set = 'Набор'; T.en.ib_set = 'Set';
  var IB_TN = { box: ['กล่อง', 'Коробки', 'Boxes'], vehicle: ['ยานพาหนะ', 'Транспорт', 'Vehicles'], accessories: ['เครื่องประดับ', 'Аксессуары', 'Accessories'], tuning: ['ชิ้นส่วนแต่ง', 'Тюнинг', 'Tuning'], license: ['ใบอนุญาต', 'Лицензии', 'Licenses'], gun: ['อาวุธ', 'Оружие', 'Weapons'], 'gun-skin': ['สกินอาวุธ', 'Скины оружия', 'Gun skins'], cloth: ['เสื้อผ้า', 'Одежда', 'Clothes'], other: ['อื่น ๆ', 'Прочее', 'Other'], source: ['วัตถุดิบ', 'Ресурсы', 'Resources'], food: ['อาหาร', 'Еда', 'Food'], currency: ['สกุลเงิน', 'Валюта', 'Currency'], scroll: ['ม้วน/เอกสาร', 'Свитки', 'Scrolls'], grade: ['เกรด', 'Грейды', 'Grades'], property: ['อสังหา', 'Недвижимость', 'Property'], med: ['ยา', 'Медицина', 'Medicine'], drink: ['เครื่องดื่ม', 'Напитки', 'Drinks'], cigarette: ['บุหรี่', 'Сигареты', 'Cigarettes'], investment: ['ลงทุน', 'Инвестиции', 'Investments'], quest: ['เควสต์', 'Квесты', 'Quests'], activity: ['ใช้งานได้', 'Активные', 'Active'] };
  var IB_SV = { box: 'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10', vehicle: 'M3 15v-3l2-5h14l2 5v3zM6 15v3M18 15v3M3 12h18', accessories: 'M12 4l5 3v5l-5 8-5-8V7z', tuning: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1', license: 'M3 6h18v12H3zM7 10h6M7 14h10', gun: 'M3 10h13l2 2h3v3h-6l-1 3h-3l1-3H5z', cloth: 'M8 4l-5 4 3 3 2-1v10h8V10l2 1 3-3-5-4a4 4 0 0 1-8 0z', other: 'M6 12h.01M12 12h.01M18 12h.01', source: 'M12 3l7 4v6l-7 8-7-8V7z', food: 'M7 3v8a3 3 0 0 0 6 0V3M10 3v18M17 3c-2 2-2 6 0 8v10', currency: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v10M9.5 9.5c0-2 5-2 5 0s-5 2-5 4 5 2 5 0', scroll: 'M6 4h11a2 2 0 0 1 2 2v12H8a2 2 0 0 1-2-2zM9 8h7M9 12h7', grade: 'M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z', property: 'M3 11l9-7 9 7M5 10v10h14V10', med: 'M9 3h6v6h6v6h-6v6H9v-6H3V9h6z', drink: 'M6 4h12l-1.5 16h-9zM7 9h10', cigarette: 'M3 15h14v3H3zM19 15v3M20 9c-2-2 2-3 0-5', investment: 'M3 20h18M6 16l4-5 3 3 5-7', quest: 'M12 4v10M12 18v.5', activity: 'M13 2L5 14h6l-1 8 8-12h-6z' };
  function ibBase(c) { return String(c || '').replace(/^icon-(type-)?/, '').replace(/-up$/, ''); }   // icon-type-cloth-up -> cloth ; icon-activity -> activity
  function ibEnt(r) { var d = IB.d; return d && r ? d.i[String(r.base)] || null : null; }
  var IB_T2I_X = { '83': 'gun' };   // ใช้กับ 'หมวด' เท่านั้น (ไม่วาดไอคอนมุมขวาบน): type 83 = อาวุธฝึก 'Тренировочный ...' 64 id ; เกมรุ่นที่ติดตั้ง (frontend.zip) ไม่รู้จัก type 83 -> ในเกมไม่มีไอคอนประเภท ; การจัดเข้าหมวดอาวุธเป็นสมมติฐานจากชื่อไอเทม
  var IB_CP_X = { 'icon-gun-skin': 'f1cc' };   // main.css ของเกม: .icon-gun-skin:before{content:"1cc"} (มีใน app.icon.ttf ตรวจ cmap แล้ว) แต่ตัวสร้างตารางเดิมจับเฉพาะ icon-type-*/icon-activity จึงไม่มีใน cp
  
  function ibClsOf(r) { var d = IB.d; return (d && r && r.ty != null && d.t2i[String(r.ty)]) || ''; }   // class เต็มของประเภท
  function ibShownCls(r) { var e = ibEnt(r), f = e ? e[2] : 0; if (f & 2) return ''; if (f & 1) return 'icon-activity'; return ibClsOf(r); }
  function ibGlyph(cls, big) {   // ไอคอนประเภท: ฟอนต์เกมถ้ามี ไม่งั้น SVG
    var d = IB.d, hx = (d && d.cp[cls]) || IB_CP_X[cls];
    if (IBF.icon && hx) return '<i class="lvIbG">' + String.fromCharCode(parseInt(hx, 16)) + '</i>';
    var gp = !IBF.icon && typeof IB_GS !== 'undefined' && IB_GS[cls];   // ไม่มีฟอนต์ (มือถือ): ใช้เส้น glyph ต้นฉบับที่ฝังไว้ (เล็กสุด) ก่อน SVG วาดเอง
    if (gp) { var gwd = (typeof IB_GW !== 'undefined' && IB_GW[cls]) || IB_GM[0]; return '<i class="lvIbG"><svg viewBox="0 ' + (-IB_GM[1]) + ' ' + gwd + ' ' + (IB_GM[1] - IB_GM[2]) + '" style="display:block;width:' + (gwd / IB_GM[0]).toFixed(3) + 'em;height:' + ((IB_GM[1] - IB_GM[2]) / IB_GM[0]).toFixed(3) + 'em;fill:currentColor"><path d="' + gp + '"/></svg></i>'; }
    var p = IB_SV[ibBase(cls)] || IB_SV.other;
    return '<svg viewBox="0 0 24 24" width="' + (big || 13) + '" height="' + (big || 13) + '" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="' + p + '"/></svg>';
  }
  var IB_CDN = 'https://cdn.azresources.cloud/projects/arizona-rp/assets/images/inventory/effects/';   // CDN ของเกมเอง (เกมโหลด effect จากที่นี่เมื่อไม่มีในเครื่อง) ; ไม่ผ่านเซิร์ฟเวอร์เรา
  IB.bad = {};
  function ibFxSrc(n) {   // ลำดับ: data URL จาก Lua (ถ้าได้มาแล้ว) -> file:/// ของเกม -> CDN ของเกม -> ''
    var b = IB.bad[n] || {};
    return typeof IB.fx[n] === 'string' ? IB.fx[n] : !b.f ? 'file:///arizona/items.zip/effects/' + n : !b.c ? IB_CDN + n : '';
  }
  function ibPriceVid(r) {   // vid ของชิ้นที่เป็นราคาที่โชว์บนการ์ด (การ์ดรวมหลายระดับ) ; ไม่มี = vid ของแถวเอง
    var v = S.flt === 'buy' ? (r.buy ? r.buyVid : r.sellVid) : (r.sell ? r.sellVid : r.buyVid);
    return v || r.vid || '';
  }
  var ICONBR_ON = false;
  ICONBR_ON = true; //    เลขมุมขวาล่างของไอคอนเหมือนในเกม: สกิน/ของตีบวก "+N" (จาก ~eN ใน vid) ; เครื่องประดับสะสม = เลข Класс качества (เฉพาะชิ้นที่มีข้อมูล /piece ตรงร้าน+ฝั่ง+vid+ราคา)
  function ibEnchBr(v) { var m = /~(?:t\d+)?e(\d+)/.exec(String(v || '')); return m && +m[1] > 0 ? '+' + m[1] : ''; }
  var IB_PRICE_ON = false;   // ป้ายราคาบนช่องภาพของการ์ดรายการตลาด: ปิดไว้ตามผู้ใช้สั่ง (โค้ดครบ เปิดกลับด้วยการเปลี่ยนเป็น true)
  function ibPrice(r) {
    if (!IB_PRICE_ON || r.gone) return '';
    var p = S.flt === 'buy' ? (r.buy || r.sell) : (r.sell || r.buy);
    if (!p) return '';
    var s; try { s = new Intl.NumberFormat('ru-RU').format(p); } catch (e) { s = String(p).replace(/\B(?=(\d{3})+(?!\d))/g, ' '); }
    return '<span class="lvIbP' + (s.length > 14 ? ' xs' : s.length > 11 ? ' sm' : '') + '">' + emoji('CASH') + '<b>' + esc(s) + '</b></span>';
  }
  icoHtml = function (r, big, np, nb) {   // nb = การ์ดรวมหลายร้าน/ระดับ : ไม่แสดงเลขมุม
    if (big && !r.vid && S.detail && String(S.detail.base) === String(r.base)) r = { base: r.base, bg: r.bg, vid: curLv(), ty: S.detail.ty };   // ภาพหัวหน้ารายละเอียด: ใช้ระดับที่หัวกำลังแสดง
    var multi = !big && !np && r.nlv > 1;   // การ์ดรวมหลายระดับ: พื้นสีปกติของไอเทม ไม่มีป้ายดาว (effect ของไอเทมเองยังแสดง)
    var pv = multi ? '' : ibPriceVid(r), bx = multi ? ((S.bgv && S.bgv[String(r.base)]) || (r.gone ? r.bg : '')) : ((S.bgv && S.bgv[pv]) || r.bg), c = /^[0-9A-Fa-f]{6}$/.test(bx || '') ? bx : (multi ? '131516' : '3a4150'), e = ibEnt(r), x = '', t = IB.d ? ibShownCls(r) : '', st = multi ? null : /~t(\d+)/.exec(String(ibPriceVid(r)));
    if (e && e[0]) { var n = IB.d.eff[e[0] - 1]; if (/^[\w-]+\.\w+$/.test(n) && IB.fx[n] !== 0 && ibFxSrc(n)) x = '<img class="lvIbFx" data-n="' + n + '" src="' + ibFxSrc(n) + '" onerror="LVM.ibfxErr(this)">'; }
    if (st) { var sn = 'number' + st[1] + '.webp'; if (IB.fx[sn] !== 0 && ibFxSrc(sn)) x += '<img class="lvIbFx" data-n="' + sn + '" src="' + ibFxSrc(sn) + '" onerror="LVM.ibfxErr(this)" onload="LVM.ibstar(this)">'; }   // ป้ายดาว = ภาพ effect numberN ของเกม ; โหลดไม่ได้ = ใช้ป้ายที่วาดเอง
    var br = ICONBR_ON && !nb ? (r.br ? String(r.br) : (multi ? '' : ibEnchBr(pv))) : '';   // มุมขวาล่าง: r.br (ผู้เรียกบอกมา เช่นเลขคลาสของชิ้นที่เลือก) หรือ +N จาก vid ; การ์ดรวมหลายระดับ = ไม่แสดง
    return '<div class="lvqIco rar' + (big ? ' big' : '') + '" style="--rc:#' + c + '">' +
      '<img src="' + ICON + esc(r.base) + '.webp" onerror="this.style.display=\'none\'">' + x +
      (st ? '<span class="lvIbS" style="background:#1d9bf0">' + st[1] + '</span>' : '') + (t ? '<span class="lvIbT">' + ibGlyph(t) + '</span>' : '') + (big || np ? '' : ibPrice(r)) + (br ? '<span class="lvIbN">' + esc(br) + '</span>' : '') + '</div>';
  };
  function ibPass(r) {   // ตัวกรองประเภท/เซ็ต
    if (!IB.d) return true;
    if (S.ibT && ibBase(ibClsOf(r)) !== S.ibT) return false;
    if (S.ibS) { var e = ibEnt(r); if (!e || e[1] !== S.ibS) return false; }
    return true;
  }
  // หมวดหมู่ตามประเภทไอเทมของเกม (เมื่อมีตาราง) : แทนหมวดเดิมในแถบซ้ายของหน้าตลาด (เดฟเท่านั้น ; รุ่นปล่อยยังเป็นหมวดเดิม) ; ไอคอนเดียวกับป้ายขวาบน ; active = หมวดแยก
  var IB_ORDER = ['cloth', 'accessories', 'gun', 'gun-skin', 'vehicle', 'tuning', 'box', 'scroll', 'license', 'grade', 'food', 'drink', 'cigarette', 'med', 'currency', 'investment', 'property', 'source', 'quest', 'activity', 'other'];
  var catOf0 = catOf, icon0 = icon;
  IB.cats = false;
  catOf = function (r) {
    if (!IB.cats) return catOf0(r);
    var b = ibBase(IB.d ? (ibShownCls(r) || ibClsOf(r)) : '');
    if (!b && IB.d && r && r.ty != null) b = IB_T2I_X[String(r.ty)] || '';
    return b && IB_TN[b] ? b : 'other';
  };
  icon = function (k) { return String(k).indexOf('ib:') === 0 ? '<span class="lvIbNav">' + ibGlyph(k.slice(3), 18) + '</span>' : icon0(k); };
  function ibCats() {   // เรียกเมื่อได้ตารางแล้ว: สลับ CATS เป็นหมวดตามเกม (คงหมวดติดดาวไว้)
    var d = IB.d, have = {}, k, i, out = [];
    if (!d) return;
    for (k in d.t2i) have[ibBase(d.t2i[k])] = 1;
    have.activity = 1; have.other = 1;
    if (FAV_ON) out.push(CATS[0].id === 'fav' ? CATS[0] : { id: 'fav', ico: 'star', ty: [], n: { th: 'ติดดาว', ru: 'Избранное', en: 'Starred' } });
    for (i = 0; i < IB_ORDER.length; i++) {
      var id = IB_ORDER[i]; if (!have[id] || !IB_TN[id]) continue;
      out.push({ id: id, ico: 'ib:' + (id === 'activity' ? 'icon-activity' : id === 'gun-skin' ? 'icon-gun-skin' : id === 'other' ? 'icon-type-other' : 'icon-type-' + id), ty: [], n: { th: IB_TN[id][0], ru: IB_TN[id][1], en: IB_TN[id][2] } });
    }
    CATS.length = 0; for (i = 0; i < out.length; i++) CATS.push(out[i]);
    IB.cats = true;
    var ok = S.cat === 'all'; for (i = 0; i < CATS.length; i++) if (CATS[i].id === S.cat) ok = true;
    if (!ok) S.cat = 'all';
    ibNavs();
  }
  function ibNavs() {   // วาดแถบหมวดซ้ายใหม่ + ผูกตัวกดเหมือนของเดิม (ใช้ตัวกดของหัวข้อ "มาร์เก็ต")
    var box = document.getElementById('lvmCats'), par = document.getElementById('lvmCatPar'); if (!box || !par) return;
    box.innerHTML = catNavs();
    var ns = box.querySelectorAll('.lvmNav'); for (var i = 0; i < ns.length; i++) ns[i].onclick = par.onclick;
    try { syncNav(); } catch (e) {}
  }
  function ibFilterBar(rows) {   // แถบกรอง: ชิปประเภท (เฉพาะที่มีในรายการ) + เซ็ต
    var d = IB.d; if (!d) return '';
    var seen = {}, order = [], lg = S.lang === 'ru' ? 1 : S.lang === 'en' ? 2 : 0, i, c;
    for (i = 0; i < rows.length; i++) { c = ibBase(ibClsOf(rows[i])); if (c && !seen[c]) { seen[c] = 1; order.push(c); } }
    order.sort(function (a, b) { var x = (IB_TN[a] || [a])[lg], y = (IB_TN[b] || [b])[lg]; return x < y ? -1 : x > y ? 1 : 0; });
    var h = '<div class="lvIbBar">';
    var cur = S.ibS > 0 && d.sets[S.ibS - 1] ? d.sets[S.ibS - 1] : tr('ib_all');   // dropdown ของเราเอง (select ของ CEF ในเกมกดเลือกไม่ติด/ป๊อปอัปถูกปิดตอนวาดแถบใหม่)
    h += '<div class="lvIbDd' + (S.ibO ? ' open' : '') + '" id="lvIbSet"><span class="lvIbDdB' + (S.ibS ? ' on' : '') + '" data-ibdd="1">' + esc(tr('ib_set')) + ': ' + esc(cur) + ' <i>▾</i></span>';
    if (S.ibO) {
      h += '<div class="lvIbDdL"><div class="lvIbDdO' + (S.ibS ? '' : ' on') + '" data-ibs="0">' + esc(tr('ib_all')) + '</div>';
      for (i = 0; i < d.sets.length; i++) h += '<div class="lvIbDdO' + (S.ibS === i + 1 ? ' on' : '') + '" data-ibs="' + (i + 1) + '">' + esc(d.sets[i]) + '</div>';
      h += '</div>';
    }
    return h + '</div></div>';
  }
  function ibCss() {   // ค่าทั้งหมดตามคอมโพเนนต์ช่องไอเทมของเกม (itembadge_research.md หัวข้อ 1.3) คูณด้วย --ibs = ขนาดช่องของเรา / 80
    var f = IBF.icon, P = function (n) { return 'calc(' + n + 'px * var(--ibs))'; }, SH = 'text-shadow:2px 2px 3px #111,2px 2px 4px #111;';
    return '#lvmRoot .lvqIco{--ibs:.975;position:relative;box-shadow:none;border-radius:' + P(10) + ';border:1px solid rgba(255,255,255,.25);box-sizing:border-box}' +
      '#lvmRoot .lvqIco.big{--ibs:.8}#lvmRoot[data-mob][data-tight] .lvqIco{--ibs:.675}#lvmRoot .lvhItem .lvqIco{--ibs:.55}' +
      '#lvmRoot .lvqIco.rar img:not(.lvIbFx){width:auto!important;height:85%!important;max-width:100%;object-fit:contain;filter:none!important}' +
      '#lvmRoot .lvqIco.rar{background:radial-gradient(circle,rgba(255,255,255,.1) 0,rgba(255,255,255,0) 70%),var(--rc)}#lvmRoot .lvqIco.rar::after{display:none}' +
      '#lvmRoot .lvqIco .lvIbT{position:absolute;top:' + P(8) + ';right:' + P(8) + ';z-index:3;font-size:' + P(14) + ';line-height:1;color:#fff;' + SH + 'pointer-events:none;display:block;font-style:normal}' +
      '#lvmRoot .lvqIco .lvIbT svg{display:block;width:' + P(14) + ';height:' + P(14) + ';filter:drop-shadow(0 1px 2px #000)}' +
      '#lvmRoot .lvqIco .lvIbS{position:absolute;top:' + P(5) + ';left:' + P(5) + ';z-index:3;min-width:' + P(19) + ';height:' + P(19) + ';padding:0 ' + P(2) + ';box-sizing:border-box;border-radius:' + P(4) + ';color:#fff;font:700 ' + P(13) + '/' + P(19) + ' Arial,sans-serif;text-align:center;' + SH + 'pointer-events:none}' +
      '#lvmRoot .lvqIco .lvIbN{position:absolute;right:' + P(6) + ';bottom:' + P(5) + ';z-index:3;font:700 ' + P(14) + '/1 Arial,sans-serif;color:#fff;white-space:nowrap;' + SH + 'pointer-events:none}' +
      '#lvmRoot .ip2OIco{display:flex;margin:2px 0 6px}#lvmRoot .ip2OIco .lvqIco.big{width:56px;height:56px}' +
      '#lvmRoot .lvIbG{font-family:"' + (f || 'sans-serif') + '"!important;font-style:normal;font-weight:400!important;line-height:1;display:block}' +
      '#lvmRoot .lvhItem .lvIbT,#lvmRoot .lvhItem .lvIbP{display:none}' +
      '#lvmRoot .lvqIco.rar img.lvIbFx{position:absolute!important;left:0;top:0;width:100%!important;height:100%!important;object-fit:contain;z-index:2;pointer-events:none;transform:none!important;filter:none!important;transition:none}' +
      '#lvmRoot .lvIbP{position:absolute;left:0;right:0;bottom:' + P(5) + ';z-index:3;display:flex;align-items:center;justify-content:center;gap:' + P(2) + ';pointer-events:none;overflow:hidden}' +   // กึ่งกลางแนวนอน (ต่างจากเกมที่ชิดขวา ตามผู้ใช้สั่ง)
      '#lvmRoot .lvIbP .lvEm{margin:0;font-size:' + P(9) + ';filter:drop-shadow(2px 2px 2px #111)}' +
      '#lvmRoot .lvIbP .lvEm:before{margin:0!important}' +
      '#lvmRoot .lvIbP b{font-family:"' + (IBF.hn || 'HeadingNowRegular') + '","Arial Narrow",Arial,sans-serif;font-weight:400;font-size:' + P(10) + ';line-height:' + P(10) + ';color:#fff;' + SH + 'white-space:nowrap}' +
      '#lvmRoot .lvIbP.sm b{font-size:' + P(8) + ';line-height:' + P(8) + '}#lvmRoot .lvIbP.xs b{font-size:' + P(7) + ';line-height:' + P(7) + '}' +
      '#lvmRoot .lvIbNav{display:inline-flex;align-items:center;justify-content:center;width:18px;height:18px}#lvmRoot .lvIbNav .lvIbG{font-size:16px}#lvmRoot .lvmSort{flex-wrap:wrap}#lvmRoot .lvIbBar{flex:1 0 100%;display:flex;align-items:center;gap:5px;flex-wrap:wrap;margin-top:6px}' +
      '#lvmRoot .lvIbChip{min-width:28px;height:26px;padding:0 9px;box-sizing:border-box;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.07);color:#8a93a6;font-size:12px;font-weight:700;cursor:pointer;display:inline-flex;align-items:center;justify-content:center}' +
      '#lvmRoot .lvIbChip.ic{padding:0;width:28px}#lvmRoot .lvIbChip.on{background:#eef1f6;color:#10141d}#lvmRoot .lvIbChip .lvIbG{font-size:15px}' +
      '#lvmRoot .lvIbDd{position:relative;margin-left:4px}#lvmRoot .lvIbDdB{height:26px;box-sizing:border-box;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.07);color:#8a93a6;font-size:12px;font-weight:700;padding:0 12px;display:inline-flex;align-items:center;gap:6px;cursor:pointer;max-width:240px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}#lvmRoot .lvIbDdB:hover,#lvmRoot .lvIbDd.open .lvIbDdB{color:#e8ecf5;border-color:rgba(255,255,255,.2)}#lvmRoot .lvIbDdB.on{background:#eef1f6;color:#10141d}#lvmRoot .lvIbDdB i{font-style:normal;font-size:10px}' +
      '#lvmRoot .lvIbDdL{position:absolute;left:0;top:30px;z-index:60;min-width:200px;max-height:300px;overflow-y:auto;padding:6px;background:#10141d;border:1px solid rgba(255,255,255,.14);border-radius:12px;box-shadow:0 14px 34px rgba(0,0,0,.55)}#lvmRoot .lvIbDdO{padding:7px 10px;border-radius:8px;color:#c7cedd;font-size:12.5px;font-weight:600;cursor:pointer;white-space:nowrap}#lvmRoot .lvIbDdO:hover{background:#1a2030;color:#fff}#lvmRoot .lvIbDdO.on{background:rgba(255,210,63,.14);color:#ffd23f}';
  }
  function ibApply() {
    var st = document.getElementById('lvmIbStyle');
    if (!st) { st = document.createElement('style'); st.id = 'lvmIbStyle'; document.head.appendChild(st); }
    st.textContent = ibCss();
    if (IB.cats) ibNavs();
    try { paintList(); } catch (e) {}
    try { if (S.tab === 'home') paintHome(); } catch (e2) {}
  }
  document.addEventListener('click', function (e) {
    var t = e.target && e.target.closest ? e.target.closest('[data-ibt]') : null;
    if (!t || !document.getElementById('lvmRoot') || !document.getElementById('lvmRoot').contains(t)) return;
    S.ibT = t.getAttribute('data-ibt') || ''; S.page = 0; paintList();
  }, false);
  document.addEventListener('click', function (e) {   // dropdown เซ็ต : กดปุ่ม = เปิด/ปิด ; กดตัวเลือก = กรอง ; กดที่อื่น = ปิด
    var root = document.getElementById('lvmRoot'); if (!root || !e.target || !e.target.closest || !root.contains(e.target)) return;
    var o = e.target.closest('[data-ibs]'), b = e.target.closest('[data-ibdd]');
    if (o) { S.ibS = parseInt(o.getAttribute('data-ibs'), 10) || 0; S.ibO = false; S.page = 0; paintList(); return; }
    if (b) { S.ibO = !S.ibO; paintList(); return; }
    if (S.ibO) { S.ibO = false; paintList(); }
  }, false);
  ibApply();
  ibFont('icon', function () { ibApply(); });
  ibFont('hn', function () { ibApply(); });
  send('lvm|ib');   // ขอตาราง (Lua ส่งจากแคช/ดึงจากเซิร์ฟเวอร์) ; ไม่มี = ไม่มีป้าย
  // กราฟประวัติราคาของไอเทมที่มีระดับดาว: เส้นเดียวต่อดาว (★1-★7 รวมทุกค่าตีบวกเป็นเส้นเดียวด้วยราคาต่ำสุดของวันนั้น) ; ไม่มีการ์ดแยกระดับ ; สเกล Y อัตโนมัติ (log เมื่อราคาต่างกัน > 4 เท่า) ; ไอเทมไม่มีดาว = ใช้กราฟเดิม
  var STAR_COL = ['#aeb6c6', '#5ab0ff', '#ffd23f', '#ff9f43', '#ff6b6b', '#c79bff', '#2fd18b', '#ff7ad9'];
  S.starOff = {};
  function starOf(v) { var m = /~t(\d+)/.exec(v || ''); return m ? +m[1] : 0; }
  function multiStar() {
    if (!S.detail) return false;
    if (NOSPLIT_ON) return false;   //  ไม่แยกกราฟตามระดับ (เจ้าของสั่ง 3 ธ.ค.)
    var order = levelOrder(), i;
    for (i = 0; i < order.length; i++) if (starOf(order[i])) return true;
    return false;
  }
  var levelBar0 = levelBar;
  levelBar = function (d) { return multiStar() ? '' : levelBar0(d); };
  var drawChart0 = drawChart;
  // ซีรีส์ต่อดาว: { star, pts:[{t,v}] } ; ราคาของวัน = ต่ำสุด (ฝั่งขาย) / สูงสุด (ฝั่งรับซื้อ) ในบรรดาชิ้นของดาวนั้น
  function starSeries(H, sell, hourly, lim) {   // v = ค่าที่วาด (ฝั่งรับซื้อหัก BUY_FEE เหมือนกราฟเดิม) ; raw = ราคาก่อนหัก
    var src = hourly ? (H.hours || {}) : H.levels, by = {}, vid, k, st;
    for (vid in src) {
      var a = histPts2(src[vid], sell, hourly);
      st = starOf(vid);
      for (k = 0; k < a.length; k++) {
        if (a[k].t < lim) continue;
        var g = by[st] || (by[st] = {}), cur = g[a[k].t], v = a[k].v;
        if (cur === undefined || (sell ? v < cur : v > cur)) g[a[k].t] = v;
      }
    }
    var out = [];
    for (st in by) {
      var ts = []; for (k in by[st]) ts.push(+k);
      ts.sort(function (x, y) { return x - y; });
      out.push({ star: +st, pts: ts.map(function (t) { return { t: t, raw: by[st][t], v: by[st][t] * (sell ? 1 : (1 - BUY_FEE)) }; }) });
    }
    out.sort(function (x, y) { return x.star - y.star; });
    return out;
  }
  function logTicks(lo, hi) {
    var out = [], p, m, v, mant = [1, 2, 5];
    for (p = Math.floor(Math.log(lo) / Math.LN10); p <= Math.ceil(Math.log(hi) / Math.LN10); p++)
      for (m = 0; m < mant.length; m++) { v = mant[m] * Math.pow(10, p); if (v >= lo && v <= hi) out.push(v); }
    if (out.length > 6) out = out.filter(function (x) { return /^1/.test(String(x)); });
    if (out.length > 6) out = out.filter(function (x, i) { return i % 2 === 0; });
    return out;
  }
  drawChart = function () {
    if (!multiStar()) return drawChart0();
    var c = document.getElementById('lvdChart'), sb = document.getElementById('lvdSumBox');
    if (!c || !S.detail) return;
    var H = S.hist && S.hist.base === String(S.detail.base) ? S.hist : null;
    if (!H) { c.innerHTML = '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>'; if (sb) sb.innerHTML = ''; return; }
    var rng = S.rng || '30d', hourly = rng === '1d', sell = S.mode !== 'sell';
    var nowH = Math.floor(Date.now() / 3600000) + 3, today = Math.floor(nowH / 24), t1 = hourly ? nowH : today * 24;
    var lim = hourly ? nowH - 24 : (rng === '7d' ? (today - 6) * 24 : (today - 29) * 24);
    var all = starSeries(H, sell, hourly, lim);
    if (!all.length) { c.innerHTML = '<div class="lvdEmpty">' + esc(tr(hourly ? 'hist_none_h' : 'hist_none')) + '</div>'; if (sb) sb.innerHTML = ''; return; }
    var vis = all.filter(function (s) { return !S.starOff[s.star]; }), i, j;
    // legend (กดซ่อน/แสดงเส้นได้) ใส่ก่อนแล้วค่อยวัดความสูงกล่องกราฟ
    var logMode = false, lo = Infinity, hi = -Infinity;
    for (i = 0; i < vis.length; i++) for (j = 0; j < vis[i].pts.length; j++) { lo = Math.min(lo, vis[i].pts[j].v); hi = Math.max(hi, vis[i].pts[j].v); }
    if (vis.length) logMode = lo > 0 && hi / lo > 4;
    if (sb) {
      sb.innerHTML = '<div class="lvdChips">' + all.map(function (s) {
        var last = s.pts[s.pts.length - 1].raw, col = STAR_COL[s.star % 8];
        return '<span class="lvdChip' + (S.starOff[s.star] ? ' off' : '') + '" data-star="' + s.star + '" style="--c:' + col + '"><i></i>' + (s.star ? '★' + s.star : '0') + ' <b>' + axisK(last, last) + '</b></span>';
      }).join('') + (logMode ? '<span class="lvdScale">log</span>' : '') + '</div>';
      var chips = sb.querySelectorAll('.lvdChip[data-star]');
      for (i = 0; i < chips.length; i++) chips[i].onclick = function () { var s = this.getAttribute('data-star'); S.starOff[s] = !S.starOff[s]; drawChart(); };
    }
    var W = Math.max(320, c.clientWidth), Ht = Math.max(110, c.clientHeight);
    c.innerHTML = '';
    if (!vis.length) { c.innerHTML = '<div class="lvdEmpty">—</div>'; return; }
    var t0;
    if (hourly) t0 = nowH - 24;
    else if (rng === '7d') t0 = (today - 6) * 24;
    else { var first = Infinity; for (i = 0; i < vis.length; i++) first = Math.min(first, vis[i].pts[0].t); t0 = t1 - Math.min(29, Math.max(6, Math.ceil((t1 - first) / 24 * 1.08))) * 24; }
    var rngT = Math.max(1, t1 - t0), L = 62, R = 14, Tp = 12, B = 26, y0, y1;
    if (logMode) { y0 = Math.log(lo / 1.15); y1 = Math.log(hi * 1.15); }
    else { var pad = (hi - lo) * 0.12 || hi * 0.1 || 1; y0 = Math.max(0, lo - pad); y1 = hi + pad; }
    function X(tt) { return L + (W - L - R) * Math.min(1, Math.max(0, (tt - t0) / rngT)); }
    function Y(v) { var f = ((logMode ? Math.log(v) : v) - y0) / (y1 - y0); return Tp + (Ht - Tp - B) * (1 - f); }
    var g = '', ticks = [], k;
    if (logMode) ticks = logTicks(Math.exp(y0), Math.exp(y1));
    else { var gN = Ht > 260 ? 5 : 3; for (k = 0; k <= gN; k++) ticks.push(y0 + (y1 - y0) * k / gN); }
    if (ticks.length < 2) ticks = [lo, hi];
    var span = Math.exp(y1) - Math.exp(y0);
    for (k = 0; k < ticks.length; k++) {
      var gy = Y(ticks[k]).toFixed(1);
      g += '<line x1="' + L + '" x2="' + (W - R) + '" y1="' + gy + '" y2="' + gy + '" stroke="rgba(255,255,255,.06)"/>' +
        '<text x="' + (L - 8) + '" y="' + gy + '" dy="4" text-anchor="end" fill="#5d6578" font-size="11">' + axisK(ticks[k], logMode ? ticks[k] : (y1 - y0)) + '</text>';
    }
    var xN = hourly ? 4 : (W > 640 ? 6 : 2), p2 = function (n) { return ('0' + n).slice(-2); };
    for (k = 0; k <= xN; k++) {
      var tq = Math.round(t0 + k * rngT / xN), dq = new Date(tq * 3600000);
      g += '<text x="' + X(tq).toFixed(1) + '" y="' + (Ht - 6) + '" text-anchor="' + (k === 0 ? 'start' : k === xN ? 'end' : 'middle') + '" fill="#5d6578" font-size="11">' + (hourly ? p2(dq.getUTCHours()) + ':00' : p2(dq.getUTCDate()) + '/' + p2(dq.getUTCMonth() + 1)) + '</text>';
    }
    var svg = '<svg class="lvdSvg" width="' + W + '" height="' + Ht + '" viewBox="0 0 ' + W + ' ' + Ht + '" style="position:absolute;left:0;top:0;width:' + W + 'px;height:' + Ht + 'px">' + g;
    function pathOf(a) { var s = ''; for (var q = 0; q < a.length; q++) { var x = X(a[q].t).toFixed(1), y = Y(a[q].v).toFixed(1); s += q ? 'H' + x + 'V' + y : 'M' + x + ' ' + y; } return s + 'H' + X(t1).toFixed(1); }
    for (i = 0; i < vis.length; i++) {
      var col = STAR_COL[vis[i].star % 8], a2 = vis[i].pts;
      if (a2.length > 1) svg += '<path d="' + pathOf(a2) + '" fill="none" stroke="' + col + '" stroke-width="2" stroke-linejoin="round"/>';
      for (j = 0; j < a2.length; j++) svg += '<circle cx="' + X(a2[j].t).toFixed(1) + '" cy="' + Y(a2[j].v).toFixed(1) + '" r="' + (a2.length > 1 ? 2.4 : 3.6) + '" fill="' + col + '"/>';
    }
    svg += '</svg>';
    var dots = vis.map(function (s) { return '<div class="lvdDot" style="background:' + STAR_COL[s.star % 8] + '"></div>'; }).join('');
    c.innerHTML = svg + '<div class="lvdVl"></div>' + dots + '<div class="lvdTip"></div>';
    var ts = {}; vis.forEach(function (s) { s.pts.forEach(function (p) { ts[p.t] = 1; }); });
    var tl = []; for (k in ts) tl.push(+k); tl.sort(function (x, y) { return x - y; });
    function at(a, tt) { var r = null; for (var q = 0; q < a.length; q++) { if (a[q].t <= tt) r = a[q]; else break; } return r; }
    var model = tl.map(function (tt) { return { t: tt, x: X(tt), lab: fmtT(tt, hourly), v: vis.map(function (s) { var p = at(s.pts, tt); return p ? { star: s.star, v: p.v, raw: p.raw, y: Y(p.v) } : null; }) }; });
    var vl = c.querySelector('.lvdVl'), ds = c.querySelectorAll('.lvdDot'), tip = c.querySelector('.lvdTip');
    function hide() { vl.style.display = tip.style.display = 'none'; for (var q = 0; q < ds.length; q++) ds[q].style.display = 'none'; }
    c.onmouseleave = hide;
    c.onmousemove = function (e) {
      var rc = c.getBoundingClientRect(), mx = e.clientX - rc.left, best = model[0], bd = Infinity;
      for (var q = 0; q < model.length; q++) { var dd = Math.abs(model[q].x - mx); if (dd < bd) { bd = dd; best = model[q]; } }
      vl.style.left = best.x + 'px'; vl.style.display = 'block';
      var rowsH = '';
      for (var z = 0; z < best.v.length; z++) {
        var it = best.v[z];
        if (it) { ds[z].style.left = best.x + 'px'; ds[z].style.top = it.y + 'px'; ds[z].style.display = 'block'; rowsH += '<div><i style="display:inline-block;width:8px;height:8px;border-radius:50%;margin-right:6px;background:' + STAR_COL[it.star % 8] + '"></i>' + (it.star ? '★' + it.star : '0') + ' <b>' + money(it.raw) + '</b>' + (!sell && BUY_FEE > 0 ? ' <small>· ' + esc(tr('fee_net')) + ' ' + money(Math.round(it.v)) + '</small>' : '') + '</div>'; }
        else ds[z].style.display = 'none';
      }
      tip.innerHTML = '<div class="lvdTD">' + esc(best.lab) + '</div>' + rowsH;
      tip.style.display = 'block';
      var tw = tip.offsetWidth, left = best.x + 14; if (left + tw > c.clientWidth - 4) left = best.x - tw - 14; if (left < 4) left = 4;
      tip.style.left = left + 'px'; tip.style.top = '8px';
    };
  };
  // ส่งรายงานปัญหา: ปุ่มในเมนูโปรไฟล์ -> หน้าต่างแสดง "เนื้อหาทั้งหมดที่จะส่ง" + ช่องอธิบาย + ส่ง/คัดลอก ; ส่งเฉพาะเมื่อผู้ใช้กดส่ง ; ได้รหัสสั้นกลับ (R-XXXX)
  T.th.rp_item = 'ส่งรายงานปัญหา'; T.ru.rp_item = 'Отправить отчёт о проблеме'; T.en.rp_item = 'Send a problem report';
  T.th.rp_item_h = 'ดูก่อนส่ง · ส่งเมื่อกดเท่านั้น'; T.ru.rp_item_h = 'Сначала просмотр · отправка только по кнопке'; T.en.rp_item_h = 'Review first · sent only when you press';
  T.th.rp_title = 'รายงานปัญหา'; T.ru.rp_title = 'Отчёт о проблеме'; T.en.rp_title = 'Problem report';
  T.th.rp_note = 'อธิบายปัญหา (ไม่บังคับ)'; T.ru.rp_note = 'Опишите проблему (необязательно)'; T.en.rp_note = 'Describe the problem (optional)';
  T.th.rp_what = 'เนื้อหาทั้งหมดที่จะส่ง (ไม่มีแชท ชื่อผู้เล่น พิกัด หรือคีย์)'; T.ru.rp_what = 'Всё, что будет отправлено (без чата, имён игроков, координат и ключей)'; T.en.rp_what = 'Everything that will be sent (no chat, player names, coordinates or keys)';
  T.th.rp_send = 'ส่ง'; T.ru.rp_send = 'Отправить'; T.en.rp_send = 'Send';
  T.th.rp_copy = 'คัดลอก'; T.ru.rp_copy = 'Копировать'; T.en.rp_copy = 'Copy';
  T.th.rp_close = 'ปิด'; T.ru.rp_close = 'Закрыть'; T.en.rp_close = 'Close';
  T.th.rp_sent = 'ส่งแล้ว รหัสรายงาน'; T.ru.rp_sent = 'Отправлено, код отчёта'; T.en.rp_sent = 'Sent, report code';
  T.th.rp_sending = 'กำลังส่ง…'; T.ru.rp_sending = 'Отправка…'; T.en.rp_sending = 'Sending…';
  T.th.rp_fail = 'ส่งไม่สำเร็จ'; T.ru.rp_fail = 'Не удалось отправить'; T.en.rp_fail = 'Could not send';
  // จุดแดงข้อผิดพลาด: Lua ส่งเฉพาะตัวเลข {n: ทั้งหมด, u: ที่ยังไม่เห็น, off: ตัวละครหลุด, pf: ดึงล้มเหลวติดกัน} ; เปิดหน้ารายงาน = u เป็น 0 (จนมีข้อผิดพลาดใหม่)
  T.th.err_found = 'พบข้อผิดพลาด {n} รายการ'; T.ru.err_found = 'Найдено ошибок: {n}'; T.en.err_found = '{n} error(s) found';
  T.th.cn_bad = 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ · ดึงข้อมูลล่าสุด {n} นาทีก่อน'; T.ru.cn_bad = 'Нет связи с сервером · данные обновлены {n} мин назад'; T.en.cn_bad = 'Cannot reach the server · last update {n} min ago';
  T.th.cn_bad0 = 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ · ยังดึงข้อมูลไม่สำเร็จ'; T.ru.cn_bad0 = 'Нет связи с сервером · данные ещё не получены'; T.en.cn_bad0 = 'Cannot reach the server · no data yet';
  T.th.cn_off = 'ตัวละครหลุดจากเกม · รอเชื่อมต่อใหม่'; T.ru.cn_off = 'Персонаж отключён от игры · ждём переподключения'; T.en.cn_off = 'Character disconnected · waiting to reconnect';
  function errTotal() { return ERRDOT_ON && S.errn ? (+S.errn.n || 0) : 0; }
  function errUnseen() { return ERRDOT_ON && S.errn ? (+S.errn.u || 0) > 0 : false; }
  function paintErrDot() {
    var d = document.getElementById('lvmErrDot'); if (d && d.classList) d.classList.toggle('on', errUnseen());
    var a = document.getElementById('lvmAcc'); if (a && a.classList && a.classList.contains('open')) paintMenu();
  }
  // สถานะเชื่อมต่อ (จุดข้างชื่อเซิร์ฟ): ส้มเมื่อดึง /pool ไม่ได้เกิน 10 นาที หรือล้มเหลวติดกัน 3 ครั้ง, แดงเกิน 30 นาที หรือล้มเหลวติดกัน 6 ครั้ง ; ตัวละครหลุดแยกข้อความ ; ปิดการดึงเอง (gate) ไม่นับ
  function connInfo() {
    var v = S.srv, c = S.errn; if (!ERRDOT_ON || !v || !c) return null;
    if (+c.off) return { lv: 'off', txt: tr('cn_off') };
    if (+v.gate) return null;
    var age = v.t ? Math.max(0, Date.now() / 1000 - v.t) : 0, pf = +c.pf || 0;
    var lv = (age > 1800 || pf >= 6) ? 'bad' : ((age > 600 || pf >= 3) ? 'warn' : '');
    if (!lv) return null;
    return { lv: lv, txt: v.t ? tr('cn_bad').replace('{n}', Math.round(age / 60)) : tr('cn_bad0') };
  }
  var menuHtml0 = menuHtml;
  menuHtml = function () {
    var h = menuHtml0();
    if (S.menuAsk) return h;
    return h.replace('<div class="lvmMSep"></div>', '<div class="lvmMI" data-act="report"><i>' + icon('flag') + '</i><span>' + esc(tr('rp_item')) + '<small' + (ERRDOT_ON && errTotal() ? ' class="lvmErrTx"' : '') + '>' + (ERRDOT_ON && errTotal() ? '<i class="lvmErrDot on"></i>' + esc(tr('err_found').replace('{n}', errTotal())) : esc(tr('rp_item_h'))) + '</small></span><em class="arr">›</em></div><div class="lvmMSep"></div>');
  };
  // บังคับอัปเดต (min_version): หน้าต่างกลางจอเท่านั้น (ไม่มีแถบแดง) ; Lua ส่ง cfg {updreq:{min,deadline,ub,rb,links:[...]}}
  // ก่อนเส้นตาย: เด้งครั้งเดียวต่อการเข้าเกม + เปิดซ้ำได้จากเมนู ; หลังเส้นตาย: ปิดไม่ได้ เด้งทุกครั้งที่เปิด /lm
  T.th.mv_title = 'ต้องอัปเดต LavkaMarket'; T.ru.mv_title = 'Нужно обновить LavkaMarket'; T.en.mv_title = 'LavkaMarket update required';
  T.th.mv_msg = 'ต้องอัปเดตเป็นรุ่น'; T.ru.mv_msg = 'Необходимо обновить до версии'; T.en.mv_msg = 'Please update to version';
  T.th.mv_blocked = 'หยุดส่งข้อมูลร้านขึ้นตลาดกลางแล้ว'; T.ru.mv_blocked = 'Отправка данных лавок в общую базу остановлена'; T.en.mv_blocked = 'Uploading shop data to the shared market has stopped';
  T.th.mv_expired = 'สคริปต์หยุดทำงานแล้ว ต้องอัปเดตก่อนใช้งาน'; T.ru.mv_expired = 'Скрипт остановлен — для работы нужно обновить'; T.en.mv_expired = 'The script has stopped — update it to keep using it';
  T.th.mv_left_d = 'เหลือ {n} วัน'; T.ru.mv_left_d = 'Осталось дней: {n}'; T.en.mv_left_d = '{n} day(s) left';
  T.th.mv_left_h = 'เหลือ {n} ชั่วโมง'; T.ru.mv_left_h = 'Осталось часов: {n}'; T.en.mv_left_h = '{n} hour(s) left';
  T.th.mv_later = 'ภายหลัง'; T.ru.mv_later = 'Позже'; T.en.mv_later = 'Later';
  T.th.mv_btn = 'อัปเดตเลย'; T.ru.mv_btn = 'Обновить'; T.en.mv_btn = 'Update now';
  T.th.mv_menu = 'ต้องอัปเดตเป็นรุ่นใหม่'; T.ru.mv_menu = 'Требуется обновление'; T.en.mv_menu = 'Update required';
  T.th.mv_links = 'หรือดาวน์โหลดจาก'; T.ru.mv_links = 'Или скачайте здесь'; T.en.mv_links = 'Or download from';
  var MV_ICO = { github: ['GitHub', 'GH', '#24292f'], blast: ['blast.hk', 'B', '#2b6cb0'], wiki: ['arz-wiki', 'W', '#2f855a'], discord: ['Discord', 'DC', '#5865f2'] };
  function mvExpired() { var u = S.updReq; return !!(u && (+u.rb || (+u.deadline && Date.now() / 1000 > +u.deadline))); }
  function mvLeft() {
    var u = S.updReq; if (!u || !+u.deadline) return '';
    if (mvExpired()) return tr('mv_expired');
    var sec = +u.deadline - Date.now() / 1000, d = Math.floor(sec / 86400);
    return d >= 1 ? tr('mv_left_d').replace('{n}', d) : tr('mv_left_h').replace('{n}', Math.max(1, Math.ceil(sec / 3600)));
  }
  // ผู้ใช้สั่ง 3 ธ.ค.: รุ่น 0.5.9 แจ้งผ่านกระดิ่งอย่างเดียว (ประกาศจากเซิร์ฟเวอร์ minv_notice) ; หน้าต่างกลางจอปิดไว้ เปิดใช้ภายหลังด้วย MV_MODAL_ON = true
  var MV_MODAL_ON = false;
  function mvShow() { if (MV_MODAL_ON && S.updReq) mvModal(mvExpired()); }
  function mvModal(force) {
    var u = S.updReq; if (!u) return;
    var exp = mvExpired(), k = 'lvmMvSeen:' + u.min, seen = !force && S.mvSeen === u.min;
    try { if (!force && sessionStorage.getItem(k)) seen = true; } catch (e) {}
    if (seen) return;
    var old = document.getElementById('lvmMvM'); if (old) old.remove();
    var r = document.getElementById('lvmRoot'); if (!r) return;
    S.mvSeen = u.min; try { sessionStorage.setItem(k, '1'); } catch (e) {}
    var o = document.createElement('div'); o.id = 'lvmMvM';
    o.style.cssText = 'position:absolute;inset:0;z-index:99998;background:rgba(5,7,12,.78);display:flex;align-items:center;justify-content:center';
    var links = '', i, key;
    for (i = 0; i < (u.links || []).length; i++) {
      key = u.links[i]; if (!MV_ICO[key]) continue;
      links += '<span data-mv="link" data-k="' + esc(key) + '" title="' + esc(MV_ICO[key][0]) + '" style="display:inline-flex;align-items:center;justify-content:center;width:38px;height:38px;border-radius:50%;background:' + MV_ICO[key][2] + ';color:#fff;font-weight:700;font-size:12px;cursor:pointer">' + MV_ICO[key][1] + '</span>';
    }
    var left = mvLeft();
    o.innerHTML = '<div style="width:min(480px,92%);display:flex;flex-direction:column;gap:12px;background:#121722;border:1px solid #7a1f2b;border-radius:14px;padding:22px;color:#e8ecf5;text-align:center">' +
      '<b style="font-size:18px;color:#ff8a8a">' + esc(tr('mv_title')) + '</b>' +
      '<div style="font-size:14px;line-height:1.55">' + esc(tr('mv_msg')) + ' <b>' + esc(u.min) + '</b>+</div>' +
      (+u.ub ? '<div style="font-size:13px;color:#ffb4b4">' + esc(tr('mv_blocked')) + '</div>' : '') +
      (left ? '<div style="font-size:15px;font-weight:700;color:' + (exp ? '#ff6b6b' : '#ffd479') + '">' + esc(left) + '</div>' : '') +
      '<div style="display:flex;gap:8px;justify-content:center">' + (exp ? '' : '<span class="lvmMB" data-mv="later">' + esc(tr('mv_later')) + '</span>') + '<span class="lvmMB" data-mv="go" style="background:#b8323f;color:#fff">' + esc(tr('mv_btn')) + '</span></div>' +
      (links ? '<div style="font-size:12px;color:#8a93a6">' + esc(tr('mv_links')) + '</div><div style="display:flex;gap:10px;justify-content:center">' + links + '</div>' : '') + '</div>';
    r.appendChild(o);
  }
  var menuHtml1 = menuHtml;
  menuHtml = function () {
    var h = menuHtml1();
    if (S.menuAsk || !S.updReq || !MV_MODAL_ON) return h;
    return h.replace('<div class="lvmMSep"></div>', '<div class="lvmMI" data-mv="open"><i>' + icon('sync') + '</i><span style="color:#ff8a8a">' + esc(tr('mv_menu')) + '<small>' + esc(S.updReq.min) + '+ ' + esc(mvLeft()) + '</small></span><em class="arr">›</em></div><div class="lvmMSep"></div>');
  };
  document.addEventListener('click', function (e) {
    var t = e.target && e.target.closest ? e.target.closest('[data-mv]') : null; if (!t) return;
    e.stopPropagation();
    var a = t.getAttribute('data-mv');
    if (a === 'open') { try { toggleMenu(false); } catch (e0) {} mvModal(true); return; }
    if (a === 'link') { send('lvm|mvlink:' + (t.getAttribute('data-k') || '')); return; }
    var m = document.getElementById('lvmMvM');
    if (a === 'later') { if (m) m.remove(); return; }
    if (a === 'go') { send('lvm|update'); if (!mvExpired() && m) m.remove(); }
  }, true);
  function rpClose() { var o = document.getElementById('lvmRp'); if (o) o.remove(); }
  function rpOpen() {
    rpClose();
    var r = document.getElementById('lvmRoot'); if (!r) return;
    var o = document.createElement('div'); o.id = 'lvmRp';
    o.style.cssText = 'position:absolute;inset:0;z-index:99999;background:rgba(5,7,12,.78);display:flex;align-items:center;justify-content:center';
    o.innerHTML = '<div style="width:min(720px,92%);max-height:90%;display:flex;flex-direction:column;gap:8px;background:#121722;border:1px solid rgba(255,255,255,.12);border-radius:14px;padding:16px;color:#e8ecf5">' +
      '<b style="font-size:16px">' + esc(tr('rp_title')) + '</b>' +
      '<label style="font-size:12px;color:#8a93a6">' + esc(tr('rp_note')) + '</label><textarea id="lvmRpNote" maxlength="1000" rows="3" style="width:100%;box-sizing:border-box;background:#0c1018;color:#e8ecf5;border:1px solid rgba(255,255,255,.1);border-radius:8px;padding:8px;font:13px sans-serif"></textarea>' +
      '<label style="font-size:12px;color:#8a93a6">' + esc(tr('rp_what')) + '</label><textarea id="lvmRpBody" readonly rows="12" style="width:100%;box-sizing:border-box;background:#0c1018;color:#9fb0c8;border:1px solid rgba(255,255,255,.1);border-radius:8px;padding:8px;font:11px/1.4 monospace"></textarea>' +
      '<div id="lvmRpRes" style="min-height:18px;font-size:13px"></div>' +
      '<div style="display:flex;gap:8px;justify-content:flex-end"><span class="lvmMB" data-rp="copy">' + esc(tr('rp_copy')) + '</span><span class="lvmMB" data-rp="close">' + esc(tr('rp_close')) + '</span><span class="lvmMB red" data-rp="send">' + esc(tr('rp_send')) + '</span></div></div>';
    r.appendChild(o);
    document.getElementById('lvmRpBody').value = '...';
    send('lvm|reportprep');
  }
  document.addEventListener('click', function (e) {
    var t = e.target && e.target.closest ? e.target.closest('[data-act="report"],[data-rp]') : null; if (!t) return;
    var rt = document.getElementById('lvmRoot'); if (!rt || !rt.contains(t)) return;
    if (t.getAttribute('data-act') === 'report') { e.stopPropagation(); try { toggleMenu(false); } catch (e1) {} if (ERRDOT_ON && S.errn) { S.errn.u = 0; paintErrDot(); } rpOpen(); return; }
    var a = t.getAttribute('data-rp'), b = document.getElementById('lvmRpBody');
    if (a === 'close') rpClose();
    else if (a === 'copy' && b) { try { b.select(); document.execCommand('copy'); } catch (e2) {} }
    else if (a === 'send' && !t.getAttribute('data-done')) { t.setAttribute('data-done', '1'); t.style.opacity = '.5'; var rr = document.getElementById('lvmRpRes'); if (rr) { rr.style.color = '#8a93a6'; rr.textContent = tr('rp_sending'); } send('lvm|reportsend:' + encodeURIComponent((document.getElementById('lvmRpNote') || {}).value || '')); }
  }, true);
  // ดักข้อผิดพลาดของหน้า (เฉพาะโค้ดของเรา: eval ไม่มีชื่อไฟล์) ส่งให้ Lua บันทึกใน buffer เดียวกับฝั่ง Lua (ผ่าน scrub) ; ไม่เกิน 20 ครั้งต่อการเปิดหน้า
  (function () {
    var n = 0;
    function rep(m) { if (n++ >= 20) return; send('lvm|jserr:' + String(m).slice(0, 240)); }
    window.addEventListener('error', function (e) { if (e && (!e.filename || /eval|lvm/i.test(String(e.filename)))) rep((e.message || 'error') + ' @' + (e.lineno || 0) + ':' + (e.colno || 0)); });
    window.addEventListener('unhandledrejection', function (e) { var r = e && e.reason; rep('promise: ' + ((r && r.message) || r)); });
  })();
  // หน้ารายละเอียดไอเทมแบบใหม่ (สไตล์ TradingView) : กราฟ Lightweight Charts (ฝังจาก web/vendor ตอน build เดฟเท่านั้น) + เลย์เอาต์ใหม่ ; ไม่มีไลบรารี = ใช้หน้าเดิม (drawChart เดิม)
  /*@@VENDOR lightweight-charts.standalone.production.js@@*/
  var drawChart1 = drawChart, paintDetail1 = paintDetail;
  var GA = {}, GA_PCT = 0.25;   // ราคาเฉลี่ย 30 วันของเกมต่อ id (จากเซิร์ฟเวอร์ผ่าน Lua) ; เกณฑ์ป้าย ถูกกว่า/แพงกว่าปกติ = ±25%
  T.th.ga_avg = 'ราคาขายเฉลี่ยจริง 30 วัน (เกม)'; T.ru.ga_avg = 'Ср. цена продажи за 30 дн. (игра)'; T.en.ga_avg = 'Avg sale price 30d (game)';
  T.th.ga_tip = 'ข้อมูลจากหน้าต่าง "ราคาเฉลี่ยตอนขาย" ของเกม เป็นค่าเดียว ไม่แยกฝั่งขาย/รับซื้อ'; T.ru.ga_tip = 'Данные из окна игры «Средняя цена при продаже»; одно значение, без разделения продажа/скупка'; T.en.ga_tip = 'From the in-game "average sale price" window; one value, not split into sell/buy';
  T.th.ga_noshop = 'ยังไม่มีร้าน'; T.ru.ga_noshop = 'Магазинов пока нет'; T.en.ga_noshop = 'No shops yet';
  T.th.ga_bhi = 'ให้ราคาสูงกว่าปกติ'; T.ru.ga_bhi = 'Цена скупки выше обычной'; T.en.ga_bhi = 'Bid above usual';
  T.th.ga_blo = 'ให้ราคาต่ำกว่าปกติ'; T.ru.ga_blo = 'Цена скупки ниже обычной'; T.en.ga_blo = 'Bid below usual';
  T.th.ga_cheap = 'ถูกกว่าปกติ'; T.ru.ga_cheap = 'Дешевле обычного'; T.en.ga_cheap = 'Below usual';
  T.th.ga_dear = 'แพงกว่าปกติ'; T.ru.ga_dear = 'Дороже обычного'; T.en.ga_dear = 'Above usual';
  var GA_ALL = null, GA_ASKED = false, GA_PH = {};
  function gaPhantoms(q) {   // ของที่มีแค่ราคาเฉลี่ยเกม (ยังไม่มีร้านในกองกลาง) ที่ตรงคำค้น : โผล่เฉพาะตอนค้นหา
    if (!GA_ASKED) { GA_ASKED = true; send('lvm|gavgall'); }
    if (!GA_ALL) return [];
    var have = {}, i, out = []; for (i = 0; i < S.rows.length; i++) if (!S.rows[i].ph) have[String(S.rows[i].base)] = 1;
    for (i = 0; i < GA_ALL.length && out.length < 40; i++) {
      var e = GA_ALL[i]; if (have[e.i]) continue;
      if (String(e.n || '').toLowerCase().indexOf(q) < 0 && e.i.indexOf(q) < 0) continue;
      var r = { vid: e.i, base: e.i, name: e.n, ty: e.y, ph: 1, nlv: 1 };
      if (S.cat !== 'all' && catOf(r) !== S.cat) continue;
      GA_PH[e.i] = r; out.push(r);
    }
    return out;
  }
  var card0 = card, openDetail0 = openDetail, closeDetail0 = closeDetail;
  card = function (r) {
    var h = card0(r);
    if (!r || !r.ph) return h;
    return h.replace('class="lvqC', 'class="lvqC lvqPh').replace('<div class="lvqPills"></div>', '<div class="lvqPills"><span class="lvqPill g">' + esc(tr('ga_noshop')) + '</span></div>');
  };
  openDetail = function (vid, pick) {
    var found = false; for (var i = 0; i < S.rows.length; i++) if (vidOf(S.rows[i]) === vid) { found = true; break; }
    if (!found && GA_PH[vid]) S.rows.push(GA_PH[vid]);
    return openDetail0(vid, pick);
  };
  closeDetail = function () { S.rows = S.rows.filter(function (r) { return !r.ph; }); return closeDetail0(); };
  T.th.ip_net = 'ได้สุทธิหลังค่าธรรมเนียม ≈'; T.ru.ip_net = 'Чистыми после комиссии ≈'; T.en.ip_net = 'Net after fee ≈';
  T.th.ip_lg_price = 'ราคา'; T.ru.ip_lg_price = 'Цена'; T.en.ip_lg_price = 'Price';
  T.th.ip_rc_own = 'ปกติ30ว'; T.ru.ip_rc_own = 'Обычн. 30д'; T.en.ip_rc_own = 'Typical 30d';
  T.th.ip_rc_nows = 'ขายต่ำสุด'; T.ru.ip_rc_nows = 'Мин. продажа'; T.en.ip_rc_nows = 'Best sell';
  T.th.ip_rc_nowb = 'รับซื้อสูงสุด'; T.ru.ip_rc_nowb = 'Макс. скупка'; T.en.ip_rc_nowb = 'Best buy';
  T.th.ip_rc_game = 'เกม30ว'; T.ru.ip_rc_game = 'Игра 30д'; T.en.ip_rc_game = 'Game 30d';
  var IP = { ch: null, ro: null, rng: '30d', side: 'sell', stat: null, type: 'line', cstar: null, cd: {}, refOff: {}, lgOff: false };
  try { IP.lgOff = localStorage.getItem('lvmIpLgOff') === '1'; } catch (e) { IP.lgOff = false; }
  try { IP.refOff = JSON.parse(localStorage.getItem('lvmIpRefOff') || '{}') || {}; } catch (e) { IP.refOff = {}; }   // ซ่อน/แสดงเส้นอ้างอิง: จำข้ามไอเทม/รีโหลด
  function ipCandles(key) {   // ข้อมูลแท่งเทียนจากเซิร์ฟเวอร์ผ่าน Lua : 'pending' | {fail:1} | {r:{candles:{vid:[{t,o,h,l,c}]}}, at}
    var e = IP.cd[key], now = Date.now();
    if (e && e !== 'pending' && now - e.at > 45000 && !e.re) { e.re = 1; send('lvm|candles:' + key); }   // เก่าเกิน 45 วิ: ขอใหม่เบื้องหลัง
    if (e) return e;
    IP.cd[key] = 'pending'; send('lvm|candles:' + key);
    setTimeout(function () { if (IP.cd[key] === 'pending') { IP.cd[key] = { fail: 1, at: Date.now() }; if (document.getElementById('lvdChart')) drawChart(); } }, 8000);
    return 'pending';
  }
  function ipCandleLines(cd, multi, sell, fee) {   // -> [{key,col,name,pts,cand}] ; ดาวเดียวกันรวมกัน (ขาย = ต่ำสุด, รับซื้อ = สูงสุด)
    var by = {}, vid, k, j, C = (cd && cd.r && cd.r.candles) || {};
    for (vid in C) {
      var st = multi ? starOf(vid) : 0, g = by[st] || (by[st] = {});
      for (j = 0; j < C[vid].length; j++) {
        var x = C[vid][j], cur = g[x.t];
        if (!cur) g[x.t] = { time: x.t, open: x.o, high: x.h, low: x.l, close: x.c };
        else { var f = sell ? Math.min : Math.max; cur.open = f(cur.open, x.o); cur.high = f(cur.high, x.h); cur.low = f(cur.low, x.l); cur.close = f(cur.close, x.c); }
      }
    }
    var out = [];
    for (k in by) {
      var ts = []; for (j in by[k]) ts.push(+j);
      ts.sort(function (a, b) { return a - b; });
      var stp = ((cd.r && cd.r.tf) || 5) * 60, nowT = Math.floor(Date.now() / 1000) + 3 * 3600, endT = nowT - nowT % stp, fill = [], prev = null, tt = ts.length ? ts[0] : 0, mp = {}, ti;
      for (ti = 0; ti < ts.length; ti++) mp[ts[ti]] = 1;
      if (ts.length) { for (ti = ts[0]; ti <= Math.max(endT, ts[ts.length - 1]) && fill.length < 400; ti += stp) fill.push(ti); ts = fill; }
      var cand = ts.map(function (t) {
        if (!by[k][t]) { var pv = prev || { close: 0 }; by[k][t] = { time: t, open: pv.close, high: pv.close, low: pv.close, close: pv.close, color: '#4a5263', wickColor: '#4a5263', borderColor: '#4a5263' }; }   // ไม่มีการเห็นราคาใหม่ = แท่งแบนเทา (ลากราคาก่อนหน้าต่อ)
        prev = by[k][t]; var q = by[k][t]; return fee ? { time: q.time, open: q.open * (1 - fee), high: q.high * (1 - fee), low: q.low * (1 - fee), close: q.close * (1 - fee) } : q; });
      out.push({ key: +k, col: multi ? (STAR_COL[+k] || '#aeb6c6') : (sell ? '#ffd23f' : '#2fd18b'), name: multi ? (+k ? '★' + k : '0') : '', cand: cand, pts: cand.map(function (q) { return { time: q.time, value: q.close }; }) });
    }
    out.sort(function (a, b) { return a.key - b.key; });
    return out;
  }
  T.th.ip_sell = 'ขาย'; T.ru.ip_sell = 'Продажа'; T.en.ip_sell = 'Sell';
  T.th.ip_buy = 'รับซื้อ'; T.ru.ip_buy = 'Скупка'; T.en.ip_buy = 'Buy';
  T.th.ip_line = 'เส้น'; T.ru.ip_line = 'Линия'; T.en.ip_line = 'Line';
  T.th.ip_candle = 'แท่งเทียน'; T.ru.ip_candle = 'Свечи'; T.en.ip_candle = 'Candles';
  T.th.ip_all = 'ทั้งหมด'; T.ru.ip_all = 'Всё'; T.en.ip_all = 'All';
    T.th.ip_few = 'ข้อมูลยังน้อย'; T.ru.ip_few = 'Мало данных'; T.en.ip_few = 'Not enough data';
  T.th.ip_nomin = 'รอข้อมูลรายนาที'; T.ru.ip_nomin = 'Ждём поминутные данные'; T.en.ip_nomin = 'Minute data pending';
  T.th.ip_lo = 'ต่ำสุด'; T.ru.ip_lo = 'Мин.'; T.en.ip_lo = 'Low';
  T.th.ip_hi = 'สูงสุด'; T.ru.ip_hi = 'Макс.'; T.en.ip_hi = 'High';
  T.th.ip_med = 'ราคากลาง'; T.ru.ip_med = 'Медиана'; T.en.ip_med = 'Median';
  T.th.ip_nowsell = 'ขายถูกสุดตอนนี้'; T.ru.ip_nowsell = 'Мин. продажа'; T.en.ip_nowsell = 'Lowest ask now';
  T.th.ip_nowbuy = 'รับซื้อสูงสุดตอนนี้'; T.ru.ip_nowbuy = 'Макс. скупка'; T.en.ip_nowbuy = 'Highest bid now';
  T.th.ip_avgs = 'ราคาตั้งขายปกติ 30 วัน'; T.ru.ip_avgs = 'Обычная цена выставления (30 дн.)'; T.en.ip_avgs = 'Typical listing price 30d';
  T.th.ip_avg_tip = 'มัธยฐานของราคาต่ำสุด/สูงสุดรายวัน 30 วัน (ไม่โดนค่าผิดปกติดึง)'; T.ru.ip_avg_tip = 'Медиана дневных мин./макс. цен за 30 дней (устойчива к выбросам)'; T.en.ip_avg_tip = 'Median of the daily lowest/highest price over 30 days (robust to outliers)';
  T.th.ip_avgb = 'ราคารับซื้อปกติ 30 วัน'; T.ru.ip_avgb = 'Обычная цена скупки (30 дн.)'; T.en.ip_avgb = 'Typical buy price 30d';
  function ipOwnAvg(vid, sell) {   // ค่าเฉลี่ยของข้อมูลเราเอง: เฉลี่ยของราคาขายต่ำสุด/รับซื้อสูงสุดรายวัน 30 วันล่าสุดของไอเทมนี้ (จาก hist เดิม) -> {v, n วัน} | null
    var H = S.hist && S.detail && S.hist.base === String(S.detail.base) ? S.hist : null, src = H && H.levels && H.levels[vid];
    if (!src) return null;
    var today = Math.floor((Math.floor(Date.now() / 3600000) + 3) / 24), vals = [];
    for (var i = 0; i < src.length; i++) {
      var dn = dayNum(src[i].d), p = sell ? src[i].s : src[i].b;
      if (dn != null && p && dn >= today - 29) vals.push(+p);
    }
    if (!vals.length) return null;
    vals.sort(function (a, b) { return a - b; });
    var m = vals.length >> 1;
    return { v: vals.length % 2 ? vals[m] : (vals[m - 1] + vals[m]) / 2, n: vals.length };   // มัธยฐาน
  }
  histPts2 = function (D, sell, hourly) {   // เดฟ: ราคาของช่วง = ต่ำสุดของฝั่งขาย / สูงสุดของฝั่งรับซื้อ (s / b) ไม่ใช่มัธยฐาน
    var pts = [];
    for (var i = 0; i < (D || []).length; i++) {
      var x = D[i], v = sell ? x.s : x.b, n = sell ? x.sn : x.bn;
      var t = hourly ? hourNum(x.d) : (dayNum(x.d) == null ? null : dayNum(x.d) * 24);
      if (v && t != null) pts.push({ d: x.d, t: t, v: +v, n: n || 0 });
    }
    return pts;
  };
  function ipFreshBest(d, sell) {   // ราคาดีที่สุด "ตอนนี้" จากแถวที่ไม่จาง (ข้อมูลไม่เก่ากว่า 30 นาที) ; ไม่มีแถวสด = null (ใช้ค่าเดิม)
    var L = d && (sell ? d.sell : d.buy), best = null, lv = null;
    try { lv = S.detail && d === S.detailData ? String(curLv()) : null; } catch (e) {}   // เฉพาะแถวของระดับที่กำลังดู (+2 ไม่ปนกับตัวปกติ) ; ไม่มีแถวสดของระดับนี้ = null (ใช้ค่าเดิมของหัวหน้า)
    for (var i = 0; L && i < L.length; i++) { var p = +L[i].price; if (!p || (STALE_ON && isStale(L[i].t))) continue; if (lv !== null && String(L[i].vid || S.detail.base) !== lv) continue; if (best === null || (sell ? p < best : p > best)) best = p; }
    return best;
  }
  var kpis0 = kpis;
  kpis = function (r, d) {   // หัวหน้า: "ขายถูกสุด/รับซื้อสูงสุดตอนนี้" ทั้งสองช่อง ใช้แถวสดเท่านั้น (ไม่นับแถวจาง) และเป็นราคาที่ตั้งจริง (ไม่หักค่าธรรมเนียม) = ค่าเดียวกับ legend/ป้ายเส้นในกราฟ
    var h = kpis0(r, d);
    if (!d || r.gone) return h;
    var fixes = [['k_best_s', ipFreshBest(d, true), r.sell], ['k_best_b', ipFreshBest(d, false), r.buy]];
    for (var i = 0; i < fixes.length; i++) {
      var f = fixes[i]; if (f[1] === null || !f[2] || f[1] === +f[2]) continue;
      var key = '<small>' + esc(tr(f[0])) + '</small><b class="', p0 = h.indexOf(key);   // หาช่อง KPI ตามป้าย แล้วแทนค่าในช่อง (ไม่ใช้ regex)
      if (p0 < 0) continue;
      var v0 = h.indexOf('>', p0 + key.length) + 1, v1 = h.indexOf('</b>', v0), d0 = h.lastIndexOf('<div class="lvdKpi">', p0);
      if (v0 > 0 && v1 > v0 && d0 >= 0) h = h.slice(0, d0) + '<div class="lvdKpi" title="' + esc(tr('ip_fresh_tip')) + '">' + h.slice(d0 + '<div class="lvdKpi">'.length, v0) + money(f[1]) + h.slice(v1);
    }
    return h;
  };
  T.th.ip_fresh_tip = 'ไม่นับร้านที่ข้อมูลเก่ากว่า 30 นาที (แถวจาง)'; T.ru.ip_fresh_tip = 'Без магазинов с данными старше 30 минут (блёклые строки)'; T.en.ip_fresh_tip = 'Excludes shops with data older than 30 minutes (faded rows)';
  /*GAUGE-BEGIN*/
  // เกจ "ราคาที่ซื้อขายจริงอยู่ฝั่งไหน" : B = ราคารับซื้อปกติ 30 วัน, S = ราคาตั้งขายปกติ 30 วัน (มัธยฐานของเรา), G = ราคาขายเฉลี่ยจริง 30 วันจากเกม ; pos = (G-B)/(S-B) ตัดค่า -0.2..1.2
  T.th.gg_low = 'ส่วนใหญ่ขายเข้าร้านรับซื้อ'; T.ru.gg_low = 'Чаще продают в скупку'; T.en.gg_low = 'Mostly sold to buy orders';
  T.th.gg_mid = 'ซื้อขายกันกลาง ๆ'; T.ru.gg_mid = 'Сделки примерно посередине'; T.en.gg_mid = 'Deals land mid-way';
  T.th.gg_high = 'ส่วนใหญ่ซื้อจากร้านขาย'; T.ru.gg_high = 'Чаще покупают из продажи'; T.en.gg_high = 'Mostly bought from sell listings';
  T.th.gg_below = 'ขายได้จริงต่ำกว่าราคารับซื้อปกติ'; T.ru.gg_below = 'Реально продают ниже обычной цены скупки'; T.en.gg_below = 'Actual sales below the usual buy price';
  T.th.gg_above = 'ขายได้จริงสูงกว่าราคาตั้งขายปกติ'; T.ru.gg_above = 'Реально продают выше обычной цены выставления'; T.en.gg_above = 'Actual sales above the usual listing price';
  T.th.gg_tip = 'ประมาณจากราคาเฉลี่ยของเกมเทียบกับราคาปกติของเรา ไม่ใช่ข้อมูลรายการจริง'; T.ru.gg_tip = 'Оценка: средняя цена игры относительно наших обычных цен, а не данные реальных сделок'; T.en.gg_tip = 'Estimate from the game average vs our typical prices, not actual trade data';
  T.th.gg_buy = 'รับซื้อ'; T.ru.gg_buy = 'Скупка'; T.en.gg_buy = 'Buy';
  T.th.gg_sell = 'ขาย'; T.ru.gg_sell = 'Продажа'; T.en.gg_sell = 'Sell';
  function ipGaugeOk(B, S, G, nB, nS, multi) { return !multi && B > 0 && S > 0 && G > 0 && S > B && nB >= 3 && nS >= 3; }   // ข้อมูลเราอย่างน้อย 3 วันทั้งสองฝั่ง ไม่ใช่การ์ดรวมหลายดาว
  function ipGaugePos(B, S, G) { var raw = (G - B) / (S - B); return { raw: raw, pos: Math.max(-0.2, Math.min(1.2, raw)) }; }
  function ipGaugeKey(raw) { return raw < 0 ? 'gg_below' : raw > 1 ? 'gg_above' : raw < 0.33 ? 'gg_low' : raw <= 0.66 ? 'gg_mid' : 'gg_high'; }
  /*GAUGE-END*/
  function ipOn() { return typeof LightweightCharts !== 'undefined' && !!LightweightCharts.createChart; }
  function ipDestroy() { try { if (IP.ro) IP.ro.disconnect(); } catch (e) {} IP.ro = null; try { if (IP.ch) IP.ch.remove(); } catch (e2) {} IP.ch = null; }
  function ipFmt(v) { v = +v || 0; return v >= 1e9 ? (v / 1e9).toFixed(v >= 1e10 ? 1 : 2).replace(/\.?0+$/, '') + 'b' : v >= 1e6 ? (v / 1e6).toFixed(v >= 1e7 ? 1 : 2).replace(/\.?0+$/, '') + 'm' : v >= 1e3 ? (v / 1e3).toFixed(v >= 1e4 ? 1 : 2).replace(/\.?0+$/, '') + 'k' : String(Math.round(v)); }
  function ipPts(src, sell, hourly, lim, fee) {   // จุดของชิ้นเดียว: {time(วินาที), value}
    var a = histPts2(src, sell, hourly), o = [], last = -1;
    for (var i = 0; i < a.length; i++) if (a[i].t >= lim && a[i].t > last) { last = a[i].t; o.push({ time: a[i].t * 3600, value: a[i].v * (1 - (fee || 0)) }); }
    return o;
  }
  function ipChg(pts, hoursAgo) {   // % เปลี่ยนจากจุดล่าสุดเทียบจุดล่าสุดที่เก่ากว่า hoursAgo ชั่วโมง (ไม่มี = null)
    if (!pts || pts.length < 2) return null;
    var last = pts[pts.length - 1], ref = null;
    for (var i = pts.length - 2; i >= 0; i--) if (pts[i].time <= last.time - hoursAgo * 3600) { ref = pts[i]; break; }
    return ref && ref.value ? (last.value - ref.value) / ref.value * 100 : null;
  }
  drawChart = function () {
    if (!ipOn()) return drawChart1();
    var c = document.getElementById('lvdChart'), sb = document.getElementById('lvdSumBox');
    if (!c || !S.detail) return;
    if (sb) sb.innerHTML = '';
    ipDestroy();
    var H = S.hist && S.hist.base === String(S.detail.base) ? S.hist : null;
    if (!H) { c.innerHTML = '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>'; return; }
    var rng = IP.rng, hourly = rng === '1d', sell = IP.side === 'sell', fee = 0;   // ทุกค่าในกราฟ = ราคาตั้งจริง (ไม่หักค่าธรรมเนียม) ตรงกับ DB/หัวหน้า ; เงินสุทธิดูใน tooltip ของ legend
    var nowH = Math.floor(Date.now() / 3600000) + 3, today = Math.floor(nowH / 24);
    var lim = hourly ? nowH - 24 : rng === '7d' ? (today - 6) * 24 : rng === '30d' ? (today - 29) * 24 : -1e9;
    var lines = [], multi = multiStar(), vid = curLv(), i, varOnly = !multi && String(vid) !== String(S.detail.base);   // หน้าระดับ +N/★N : สถิติ/กราฟต้องเป็นของระดับนั้นเท่านั้น
    var mm = rng === '1h' ? [1, 1, 'm'] : rng === '4h' ? [5, 4, 'm'] : rng === '1d' ? [15, 24, 'm'] : rng === '7d' ? [240, 168, 'h'] : rng === '30d' ? [1440, 720, 'd'] : [1440, 8760, 'd'];   // [tf นาที, ช่วงชั่วโมง, แหล่ง m=รายนาที h=รายชั่วโมง d=รายวัน] ; แท่งเทียนทุกช่วง (7D=4 ชม., 30D/ทั้งหมด=รายวัน)
    if (varOnly) mm = null;   // แท่งเทียนจากเซิร์ฟเวอร์รวมทุกระดับของไอเทม -> ใช้ hist รายระดับแทน
    var candOk = true, candle = IP.type === 'candle', intra = (!!mm && mm[0] < 1440) || hourly;
    if (mm) {
      var cdat = ipCandles(S.detail.base + '|' + mm[0] + '|' + (sell ? 'sell' : 'buy') + '|' + mm[1] + (mm[2] !== 'm' ? '|' + mm[2] : ''));
      if (cdat === 'pending') { c.innerHTML = '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>'; return; }
      if (cdat && !cdat.fail && cdat.r && cdat.r.candles && Object.keys(cdat.r.candles).length) lines = ipCandleLines(cdat, multi, sell, fee); else mm = null;   // ไม่มีข้อมูลจากเซิร์ฟเวอร์: ใช้ hist เดิม
    }
    if (mm) {
    } else if (multi) {
      var all = starSeries(H, sell, hourly, lim);
      for (i = 0; i < all.length; i++) lines.push({ key: all[i].star, col: STAR_COL[all[i].star] || '#aeb6c6', name: all[i].star ? '★' + all[i].star : '0', pts: all[i].pts.map(function (p) { return { time: p.t * 3600, value: p.raw }; }) });
    } else {
      lines.push({ key: 0, col: sell ? '#ffd23f' : '#2fd18b', name: '', pts: ipPts(ipSrcH2(H, vid, hourly), sell, hourly, lim, fee) });
    }
    var shown = lines.filter(function (l) { return !(multi && S.starOff[l.key]); }), pts1 = lines.length ? lines[0].pts : [];
    if (candle && mm && lines.length) {   // แท่งเทียนแสดงทีละดาว (เลือกจาก chip)
      var cs = lines[0]; for (i = 0; i < lines.length; i++) if (String(lines[i].key) === String(IP.cstar)) cs = lines[i];
      shown = [cs]; pts1 = cs.pts;
    } else candle = false;
    var maxN = 0; for (i = 0; i < lines.length; i++) maxN = Math.max(maxN, lines[i].pts.length);
    var many = maxN >= 2;
    var bar = '<div class="ipBar"><div class="ipGrp">' +
      [['1h', '', 0], ['4h', '', 0], ['1d', '', 0], ['7d', '', 0], ['30d', '', 0], ['all', '', 0]].map(function (b) {
        return '<span class="ipBtn' + (rng === b[0] ? ' on' : '') + (b[2] ? ' dis' : '') + '" data-iprng="' + b[0] + '"' + (b[2] ? ' title="' + esc(tr(b[1])) + '"' : '') + '>' + (b[0] === 'all' ? esc(tr('ip_all')) : b[0].toUpperCase()) + '</span>';
      }).join('') + '</div><div class="ipGrp"><span class="ipBtn' + (IP.type === 'line' ? ' on' : '') + '" data-iptype="line">' + esc(tr('ip_line')) + '</span><span class="ipBtn' + (IP.type === 'candle' ? ' on' : '') + '' + '" data-iptype="candle"' + '' + '>' + esc(tr('ip_candle')) + '</span></div>' +
      '<div class="ipGrp"><span class="ipBtn' + (sell ? ' on' : '') + '" data-ipside="sell">' + esc(tr('ip_sell')) + '</span><span class="ipBtn' + (!sell ? ' on' : '') + '" data-ipside="buy">' + esc(tr('ip_buy')) + '</span></div></div>';
    var chips = '';
    if (multi) chips = '<div class="ipLeg">' + lines.map(function (l) { var last = l.pts.length ? l.pts[l.pts.length - 1].value : 0; return '<span class="ipChip' + ((candle ? String(shown[0].key) !== String(l.key) : S.starOff[l.key]) ? ' off' : '') + '" data-ipst="' + l.key + '" style="--c:' + l.col + '"><i></i>' + esc(l.name) + ' <b>' + ipFmt(last) + '</b></span>'; }).join('') + '</div>';
    // สถิติของช่วง (จากเส้นที่แสดง)
    var lo = Infinity, hi = -Infinity, k, j;
    for (k = 0; k < shown.length; k++) for (j = 0; j < shown[k].pts.length; j++) { lo = Math.min(lo, shown[k].pts[j].value); hi = Math.max(hi, shown[k].pts[j].value); }
    var med = S.detail.med;
    IP.stat = { c24: ipChg(pts1, 24), c7: ipChg(pts1, 168), last: pts1.length ? pts1[pts1.length - 1].value : null };
    var gav = varOnly ? null : GA[String(S.detail.base)], oav = multi ? null : ipOwnAvg(vid, sell);
    var stats = '<div class="ipStats">' + (oav ? '<div><small title="' + esc(tr('ip_avg_tip')) + '">' + esc(tr(sell ? 'ip_avgs' : 'ip_avgb')) + '</small><b style="color:' + (sell ? '#ffd23f' : '#2fd18b') + '">' + ipFmt(oav.v) + '</b></div>' : '') + (gav ? '<div><small title="' + esc(tr('ga_tip')) + '">' + esc(tr('ga_avg')) + '</small><b style="color:#b392f0">' + ipFmt(gav.v) + '</b></div>' : '') + (many ? '<div><small>' + esc(tr('ip_lo')) + '</small><b>' + ipFmt(lo) + '</b></div><div><small>' + esc(tr('ip_hi')) + '</small><b>' + ipFmt(hi) + '</b></div>' : '') +
      (med ? '<div><small>' + esc(tr('ip_med')) + '</small><b>' + ipFmt(med) + '</b></div>' : '') +
      '<div><small>' + esc(tr('n_sell')) + '</small><b class="s">' + (S.detail.ns || 0) + '</b></div><div><small>' + esc(tr('n_buy2')) + '</small><b class="b">' + (S.detail.nb || 0) + '</b></div></div>';
    var fs0 = ipFreshBest(S.detailData, true), fb0 = ipFreshBest(S.detailData, false), rdefs = [];   // [คีย์, สี, ค่า] สำหรับ legend ซ้อนในกราฟ
    if (oav) rdefs.push(['own', sell ? '#ffd23f' : '#2fd18b', oav.v]);
    if (S.detail.sell || fs0 !== null) rdefs.push(['nows', '#ff6b6b', fs0 !== null ? fs0 : +S.detail.sell]);
    if (S.detail.buy || fb0 !== null) rdefs.push(['nowb', '#2fd18b', fb0 !== null ? fb0 : +S.detail.buy]);   // ราคาที่ตั้งจริง ตรงกับหัวหน้า (ไม่หักค่าธรรมเนียม ; เส้นราคาในกราฟโหมดรับซื้อหัก 2% แยกต่างหาก)
    if (gav) rdefs.push(['game', '#b392f0', gav.v]);
    var gauge = '', gB = ipOwnAvg(vid, false), gS = ipOwnAvg(vid, true);
    if (gB && gS && gav && ipGaugeOk(gB.v, gS.v, gav.v, gB.n, gS.n, multi)) {
      var gp = ipGaugePos(gB.v, gS.v, gav.v);
      gauge = '<div class="ipGauge" title="' + esc(tr('gg_tip')) + '"><small>' + esc(tr('gg_buy')) + ' ' + ipFmt(gB.v) + '</small><div class="gbar"><i style="left:' + ((gp.pos + 0.2) / 1.4 * 100).toFixed(1) + '%"></i></div><small>' + esc(tr('gg_sell')) + ' ' + ipFmt(gS.v) + '</small><em>' + esc(tr(ipGaugeKey(gp.raw))) + '</em></div>';
    }
    c.innerHTML = stats + gauge + bar + chips + '<div class="ipCv" id="ipCv">' + (many ? '' : '<div class="lvdEmpty">' + (gav ? esc(tr('ga_avg')) + ': <b style="color:#b392f0">' + money(gav.v) + '</b>' : esc(tr('ip_few'))) + '</div>') + '</div><div class="ipCredit">Charts by TradingView Lightweight Charts™</div>';
    var cv = c.querySelector('#ipCv');
    if (many && cv) {
      var w = Math.max(280, cv.clientWidth), h = Math.max(160, cv.clientHeight);
      var ch = IP.ch = LightweightCharts.createChart(cv, {
        width: w, height: h,
        layout: { background: { type: 'solid', color: 'transparent' }, textColor: '#8a93a6', fontSize: 11 },
        grid: { vertLines: { color: 'rgba(255,255,255,.04)' }, horzLines: { color: 'rgba(255,255,255,.06)' } },
        rightPriceScale: { borderColor: 'rgba(255,255,255,.1)' },
        timeScale: { borderColor: 'rgba(255,255,255,.1)', timeVisible: intra, secondsVisible: false },
        localization: { priceFormatter: ipFmt }, crosshair: { mode: 1 }
      });
      // เส้นอ้างอิง (ค่าเฉลี่ยเกม/ของเรา/ราคาตอนนี้): ถ้าอยู่ในช่วง 1/3..3 เท่าของข้อมูล ขยายแกนให้ครอบ ; ไกลกว่านั้น = ไม่วาดเส้น แต่ขึ้นลูกศร ↓/↑ ใต้กราฟบอกค่า
      var refs = [], outs = [], rlo = Infinity, rhi = -Infinity;
      function addRef(key, p, col, st, title) {
        p = +p; if (!(p > 0) || IP.refOff[key]) return;
        if (p >= lo / 3 && p <= hi * 3) { refs.push({ price: p, color: col, lineWidth: 1, lineStyle: st, axisLabelVisible: true, title: title }); rlo = Math.min(rlo, p); rhi = Math.max(rhi, p); }
        else outs.push((p < lo ? '↓ ' : '↑ ') + title + ' ' + ipFmt(p));
      }
      if (gav) addRef('game', gav.v, '#b392f0', 1, tr('ga_avg'));   // เส้นประจุด บาง: ค่าที่ขายได้จริงจากเกม (ไม่ใช่ราคาตั้งของฝั่งใด)
      if (oav) addRef('own', oav.v, sell ? '#ffd23f' : '#2fd18b', 2, tr(sell ? 'ip_avgs' : 'ip_avgb'));   // เส้นประ: ค่าเฉลี่ยของฝั่งที่เลือก (ข้อมูลเรา)
      var fs = ipFreshBest(S.detailData, true), fbu = ipFreshBest(S.detailData, false);   // ค่า "ตอนนี้" ไม่นับแถวจาง
      if (S.detail.sell) addRef('nows', fs !== null ? fs : S.detail.sell, '#ff6b6b', 2, tr('ip_nowsell'));
      if (S.detail.buy) addRef('nowb', (fbu !== null ? fbu : +S.detail.buy), '#2fd18b', 2, tr('ip_nowbuy'));
      var asc = function (orig) { var r = orig(); if (r && r.priceRange && rlo <= rhi) { r.priceRange.minValue = Math.min(r.priceRange.minValue, rlo); r.priceRange.maxValue = Math.max(r.priceRange.maxValue, rhi); } return r; };
      if (outs.length) { var oe = c.querySelector('.ipCredit'); if (oe) oe.textContent = outs.join('  ·  '); }
      var first = null;
      for (k = 0; k < shown.length; k++) {
        var ln = shown[k], se;
        if (candle) { se = ch.addCandlestickSeries({ upColor: '#26a69a', downColor: '#ef5350', borderVisible: false, wickUpColor: '#26a69a', wickDownColor: '#ef5350', autoscaleInfoProvider: asc, priceFormat: { type: 'custom', formatter: function (v) { return money(v); }, minMove: 1 } }); se.setData(ln.cand); first = se; continue; }
        var po = { lineColor: ln.col, lineWidth: 2, lineType: 1, priceFormat: { type: 'custom', formatter: function (v) { return money(v); }, minMove: 1 }, lastValueVisible: true, priceLineVisible: false, autoscaleInfoProvider: asc };
        if (!multi) { po.topColor = ln.col + '55'; po.bottomColor = ln.col + '00'; se = ch.addAreaSeries(po); } else { po.color = ln.col; se = ch.addLineSeries(po); }
        se.setData(ln.pts); if (!first) first = se;
      }
      if (first) for (var ri2 = 0; ri2 < refs.length; ri2++) first.createPriceLine(refs[ri2]);   // เส้นแนวนอนพร้อมป้ายแกนขวา
      // legend ซ้อนมุมบนซ้ายแบบ TradingView : แถวแรก = กราฟหลัก (ค่า/OHLC ตามเมาส์) ; แถวต่อไป = เส้นอ้างอิง ● ชื่อ ค่า + ปุ่มตา (ชี้แล้วโผล่ ; ซ่อนอยู่ = จาง 40% + ขีดฆ่าค้าง) ; ปุ่ม ˄/˅ ยุบทั้งก้อน
      var EYE = '<svg class="eye" viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M2 12s4-7 10-7 10 7 10 7-4 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
        lgm = '<div class="r" id="ipLgMain"><i style="--c:' + (shown.length ? shown[0].col : '#ffd23f') + '"></i><b id="ipLgVal"></b><span class="cl" data-iplg="1" title="">' + (IP.lgOff ? '˅' : '˄') + '</span></div>', lgr = '';
      if (!IP.lgOff) for (var li = 0; li < rdefs.length; li++) {
        var off = !!IP.refOff[rdefs[li][0]];
        var nk = rdefs[li][0], netTip = (nk === 'nowb' || (nk === 'own' && !sell)) ? ' title="' + esc(tr('ip_net') + ' ' + ipFmt(rdefs[li][2] * (1 - BUY_FEE))) + '"' : '';
        lgr += '<div class="r' + (off ? ' off' : '') + '"' + netTip + ' data-iprf="' + rdefs[li][0] + '" style="--c:' + rdefs[li][1] + '"><i></i><span>' + esc(tr('ip_rc_' + rdefs[li][0])) + '</span><b>' + ipFmt(rdefs[li][2]) + '</b>' + EYE + (off ? '<path d="M3 3l18 18"/>' : '') + '</svg></div>';
      }
      cv.insertAdjacentHTML('beforeend', '<div class="ipLg">' + lgm + lgr + '</div>');
      var lgv = cv.querySelector('#ipLgVal'), lastPt = first ? (candle ? shown[0].cand[shown[0].cand.length - 1] : shown[0].pts[shown[0].pts.length - 1]) : null;
      function lgShow(d) {
        if (!lgv) return;
        var mr = lgv.parentNode; if (mr) { var pv = d ? (d.close != null ? d.close : d.value) : null; if (!sell && pv) mr.title = tr('ip_net') + ' ' + ipFmt(pv * (1 - BUY_FEE)); else mr.removeAttribute('title'); }
        if (!d) { lgv.textContent = ''; return; }
        lgv.textContent = d.open != null ? 'O ' + ipFmt(d.open) + '  H ' + ipFmt(d.high) + '  L ' + ipFmt(d.low) + '  C ' + ipFmt(d.close) : tr('ip_lg_price') + '  ' + ipFmt(d.value);
      }
      lgShow(lastPt);
      if (first) ch.subscribeCrosshairMove(function (p) { var d = p && p.seriesData ? p.seriesData.get(first) : null; lgShow(d || lastPt); });
      ch.timeScale().fitContent();
      if (window.ResizeObserver) { IP.ro = new ResizeObserver(function () { try { if (IP.ch && cv.clientWidth > 50) IP.ch.applyOptions({ width: cv.clientWidth, height: Math.max(160, cv.clientHeight) }); } catch (e) {} }); IP.ro.observe(cv); }
    }
    c.onclick = function (e) {
      var t = e.target && e.target.closest ? e.target.closest('[data-iprng],[data-ipside],[data-ipst],[data-iptype],[data-iprf],[data-iplg]') : null; if (!t) return;
      if (t.getAttribute('data-iprng')) { if (t.className.indexOf('dis') >= 0) return; IP.rng = t.getAttribute('data-iprng'); }
      else if (t.getAttribute('data-ipside')) IP.side = t.getAttribute('data-ipside');
      else if (t.getAttribute('data-iptype')) IP.type = t.getAttribute('data-iptype');
      else if (t.getAttribute('data-iplg')) { IP.lgOff = !IP.lgOff; try { localStorage.setItem('lvmIpLgOff', IP.lgOff ? '1' : '0'); } catch (e5) {} }
      else if (t.getAttribute('data-iprf')) { var rk = t.getAttribute('data-iprf'); IP.refOff[rk] = !IP.refOff[rk]; try { localStorage.setItem('lvmIpRefOff', JSON.stringify(IP.refOff)); } catch (e4) {} }
      else { var st = t.getAttribute('data-ipst'); if (IP.type === 'candle') IP.cstar = st; else S.starOff[st] = !S.starOff[st]; }
      drawChart();
    };
  };
  paintDetail = function () {
    paintDetail1();
    var gb = S.detail && String(S.detail.base);
    if (gb && GA[gb] === undefined) { GA[gb] = null; send('lvm|gavg:' + gb); }
    var ga = gb && GA[gb];
    if (VERDICT_ON) {   // ป้าย ถูกกว่า/แพงกว่าปกติ ที่แถวร้าน (หน้าเดิม) : เจ้าของสั่งซ่อน (4 ธ.ค.) พร้อมแถบสรุป -> เทียบค่าเฉลี่ยของ "ฝั่งเดียวกัน" ของเรา (>=3 วัน) ไม่งั้นใช้ราคาขายเฉลี่ยจริงจากเกม ; เฉพาะชิ้นปกติ (ไม่มี ~tN/~eN)
      var rws = document.querySelectorAll('#lvmDetail .lvdRow[data-price]');
      for (var ri = 0; ri < rws.length; ri++) {
        var rv = String(rws[ri].getAttribute('data-vid') || gb), rp = +rws[ri].getAttribute('data-price'); if (rv.indexOf('~') >= 0 || !rp || rws[ri].querySelector('.gaTag')) continue;
        var inBuyCol = !!(rws[ri].closest && rws[ri].closest('.lvdBuyCol')), own = ipOwnAvg(rv, !inBuyCol), ref = own && own.n >= 3 ? own.v : (ga ? ga.v : 0);
        if (!ref) continue;
        var lo2 = rp <= ref * (1 - GA_PCT), hi2 = rp >= ref * (1 + GA_PCT), b2 = rws[ri].querySelector('b'); if (!(lo2 || hi2) || !b2) continue;
        // แถวขาย: ถูกกว่าปกติ = เขียว (ดีต่อคนซื้อ) / แพงกว่าปกติ = แดง ; แถวรับซื้อ: ให้ราคาสูงกว่าปกติ = เขียว (ดีต่อคนขาย) / ต่ำกว่าปกติ = แดง
        var tg = inBuyCol ? (hi2 ? 'ga_bhi' : 'ga_blo') : (lo2 ? 'ga_cheap' : 'ga_dear'), good = inBuyCol ? hi2 : lo2;
        var sp = document.createElement('span'); sp.className = 'gaTag ' + (good ? 'c' : 'd'); sp.textContent = tr(tg); b2.appendChild(sp);   // ป้ายอยู่ใต้ราคาในช่องเดียวกัน (เดิมแทรกเป็นช่องใหม่ ทำให้ตารางเลื่อนคอลัมน์)
      }
    }
    if (!ipOn()) return;
    var box = document.getElementById('lvmDetail'), ttl = box && box.querySelector('.lvdTitle'); if (!ttl || !S.detail) return;
    var r = S.detail, st = IP.stat, chips = '', d = IB.d, cl = d ? ibBase(ibClsOf(r)) : '', lg = S.lang === 'ru' ? 1 : S.lang === 'en' ? 2 : 0, e = ibEnt(r);
    if (cl && IB_TN[cl]) chips += '<span class="ipChipT">' + esc(IB_TN[cl][lg]) + '</span>';
    if (e && e[1] && d.sets[e[1] - 1]) chips += '<span class="ipChipT">' + esc(d.sets[e[1] - 1]) + '</span>';
    if (r.nlv > 1) chips += '<span class="ipChipT">' + r.nlv + ' ' + esc(tr('n_lvls')) + '</span>';
    function pc(v, lab) { return v == null ? '' : '<span class="ipPc ' + (v >= 0 ? 'up' : 'dn') + '">' + (v >= 0 ? '▲' : '▼') + ' ' + Math.abs(v).toFixed(1) + '% <small>' + lab + '</small></span>'; }
    var hv = st && st.last != null ? st.last : null;
    if (ITEMPAGE2_ON) { var hs = IP.side === 'sell', pr = (S.pick && (S.mode !== 'sell') === hs && +S.pick.price > 0) ? +S.pick.price : ipFreshBest(S.detailData, hs); if (pr) hv = pr; } // 
    if (HEADER2_ON) hv = (S.pick && +S.pick.price > 0) ? +S.pick.price : null;   //  ไม่ได้เลือกร้าน = ไม่แสดงราคา (ค้างจากการคลิกร้านเดิมไม่ได้) ; ยังโชว์ % 24h/7d
    var big = (hv != null || (HEADER2_ON && st && (st.c24 != null || st.c7 != null))) ? '<div class="ipPrice">' + (hv != null ? '<b' + (HEADER2_ON && S.mode === 'sell' ? ' style="color:#2fd18b"' : '') + '>' + money(hv) + '</b>' : '') + pc(st ? st.c24 : null, '24h') + pc(st ? st.c7 : null, '7d') + '</div>' : '';
    var old = ttl.querySelector('.ipHd'); if (old) old.remove();
    var hd = document.createElement('div'); hd.className = 'ipHd'; hd.innerHTML = chips + big; ttl.appendChild(hd);
  };
  (function () {
    if (!ipOn()) return;
    var st = document.createElement('style'); st.id = 'lvmIpStyle';
    st.textContent =
      '#lvmRoot .lvdLeft{display:grid!important;grid-template-columns:1fr 1fr;gap:12px;align-content:start;overflow-y:auto}' +
      '#lvmRoot .lvdLeft .lvdHist{grid-column:1/-1;flex:none;min-height:0;height:430px;display:flex;flex-direction:column}' +
      '#lvmRoot .lvdLeft .lvdHist .lvdCap,#lvmRoot .lvdLeft .lvdHist .lvdRng,#lvmRoot .lvdLeft .lvdHist .lvdLv,#lvmRoot .lvdLeft .lvdHist .lvdLvs{display:none}' +
      '#lvmRoot .lvdLeft .lvdChart{flex:1 1 auto;min-height:240px;display:flex;flex-direction:column}' +
      '#lvmRoot .lvdLeft .lvdShops{flex:none;height:320px;min-height:0}' +
      '#lvmRoot .ipStats{display:flex;gap:18px;flex-wrap:wrap;padding:2px 2px 8px}#lvmRoot .ipStats small{display:block;font-size:11px;color:#6b7489}#lvmRoot .ipStats b{font-size:14px;color:#e8ecf5}#lvmRoot .ipStats b.s{color:#ffd23f}#lvmRoot .ipStats b.b{color:#2fd18b}' +
      '#lvmRoot .ipBar{display:flex;gap:10px;flex-wrap:wrap;align-items:center;padding-bottom:8px}#lvmRoot .ipGrp{display:flex;gap:2px;background:#10141d;border-radius:8px;padding:2px}' +
      '#lvmRoot .ipBtn{padding:4px 10px;border-radius:6px;font-size:12px;font-weight:700;color:#8a93a6;cursor:pointer}#lvmRoot .ipBtn.on{background:#eef1f6;color:#10141d}#lvmRoot .ipBtn.dis{opacity:.35;cursor:not-allowed}' +
      '#lvmRoot .ipLeg{display:flex;gap:6px;flex-wrap:wrap;padding-bottom:6px}#lvmRoot .ipChip{display:inline-flex;align-items:center;gap:5px;padding:3px 9px;border-radius:999px;border:1px solid var(--c);font-size:12px;color:#e8ecf5;cursor:pointer}#lvmRoot .ipChip i{width:8px;height:8px;border-radius:50%;background:var(--c)}#lvmRoot .ipChip.off{opacity:.35}#lvmRoot .ipChip.off{text-decoration:line-through}' +
      '#lvmRoot .ipGauge{display:flex;align-items:center;gap:8px;flex-wrap:wrap;padding:0 2px 8px;font-size:11px;color:#8a93a6}#lvmRoot .ipGauge .gbar{position:relative;flex:0 1 220px;min-width:120px;height:6px;border-radius:3px;background:linear-gradient(90deg,#2a3140 0,#2a3140 14.3%,#2fd18b 14.3%,#ffd23f 85.7%,#2a3140 85.7%,#2a3140 100%)}#lvmRoot .ipGauge .gbar i{position:absolute;top:50%;width:12px;height:12px;margin:-6px 0 0 -6px;border-radius:50%;background:#b392f0;border:2px solid #10141d}#lvmRoot .ipGauge em{font-style:normal;color:#c7cedd}' +
      '#lvmRoot .ipLg{position:absolute;left:8px;top:4px;z-index:5;pointer-events:none;font-size:11px;line-height:1.6;color:#a9b2c3}#lvmRoot .ipLg .r{display:flex;align-items:center;gap:6px;pointer-events:auto;white-space:nowrap;width:max-content;max-width:100%}' +
      '#lvmRoot .ipLg .r i{width:7px;height:7px;border-radius:50%;background:var(--c);flex:none}#lvmRoot .ipLg .r b{font-weight:600;color:#c7cedd}#lvmRoot .ipLg .r span{cursor:pointer}' +
      '#lvmRoot .ipLg .eye{opacity:0;cursor:pointer;flex:none}#lvmRoot .ipLg .r:hover .eye{opacity:.9}#lvmRoot .ipLg .r.off{opacity:.4}#lvmRoot .ipLg .r.off .eye{opacity:.9}' +
      '#lvmRoot .ipLg .cl{cursor:pointer;opacity:.7;padding:0 4px;margin-left:2px}#lvmRoot .ipLg .cl:hover{opacity:1}' +
      '@media (hover:none){#lvmRoot .ipLg .eye{opacity:.5}}#lvmRoot[data-mob] .ipLg .eye{opacity:.5}' +
      '#lvmRoot .ipCv{position:relative;flex:1 1 auto;min-height:160px}#lvmRoot .ipCredit{font-size:10px;color:#4b5266;text-align:right;padding-top:3px}' +
      '#lvmRoot .ipHd{display:flex;gap:6px;flex-wrap:wrap;align-items:center;margin-top:4px}#lvmRoot .ipChipT{padding:2px 8px;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.08);font-size:11px;color:#9aa3b6}' +
      '#lvmRoot .ipPrice{display:flex;gap:10px;align-items:baseline}#lvmRoot .ipPrice b{font-size:20px;color:#ffd23f}#lvmRoot .ipPc{font-size:12px;font-weight:700}#lvmRoot .ipPc small{font-weight:400;color:#6b7489}#lvmRoot .ipPc.up{color:#2fd18b}#lvmRoot .ipPc.dn{color:#ff6b6b}' +
      '#lvmRoot .lvqC.lvqPh{opacity:.5}' +
      '#lvmRoot .lvdRow b .gaTag{display:block;width:max-content;margin:3px 0 0 auto;font-size:10px;padding:1px 7px}' +
      '#lvmRoot .lvdLeft .lvdHead,#lvmRoot .lvdLeft .lvdRow{grid-template-columns:minmax(64px,1fr) 104px 34px 62px;gap:6px;padding:7px 9px}' +
      '#lvmRoot .lvdLeft .lvdHead.lv,#lvmRoot .lvdLeft .lvdRow.lv{grid-template-columns:minmax(56px,1fr) 40px 100px 32px 58px}' +
      '#lvmRoot .lvdLeft .lvdRow .sh{overflow:hidden;text-overflow:ellipsis;white-space:nowrap}#lvmRoot .lvdLeft .lvdHead span{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +   // ตารางร้านครึ่งจอ: ช่องชื่อร้านไม่ถูกบีบจนหาย (ผู้ใช้สั่ง 3 ธ.ค.)
      '#lvmRoot .gaTag{font-size:11px;font-weight:800;padding:2px 8px;border-radius:999px;margin-right:6px;white-space:nowrap}#lvmRoot .gaTag.c{background:#1f8f63;color:#fff}#lvmRoot .gaTag.d{background:#c0392b;color:#fff}' +
      '#lvmRoot .lvdTitle,#lvmRoot .lvdTitle .ipHd,#lvmRoot .ipPrice,#lvmRoot .ipPrice b{overflow:visible!important;text-overflow:clip!important;max-width:none!important;white-space:nowrap}#lvmRoot .lvdTitle{flex:1 0 auto}#lvmRoot .lvdTitle .ipHd{flex-wrap:wrap}' +
      '@media (max-width:900px){#lvmRoot .lvdLeft{grid-template-columns:1fr!important}}' +
      '#lvmRoot[data-mob] .lvdLeft{grid-template-columns:1fr!important}';
    document.head.appendChild(st);
  })();
  // หน้ารายละเอียดไอเทมจัดใหม่ตามแบบของเจ้าของ (ITEMPAGE2_ON) : กราฟ + สรุปเขียว/แดง ซ้าย ; การ์ด "ข้อเสนอที่ถูกที่สุด" ขวา ; รายการร้านเต็มความกว้าง 5 แถว + ดูทั้งหมด ; การ์ดรายละเอียดพับได้
  // หลักการ: ไม่มีปุ่มทำธุรกรรมใด ๆ — สคริปต์ดูอย่างเดียว ; ครอบ paintDetail (ของ itempage) แล้วจัด DOM ใหม่หลังวาดเสร็จ ; ปิดธง = หน้าเดิมทุกอย่าง
  T.th.ip2_unpick = 'ปิดการ์ดชิ้นที่เลือก'; T.ru.ip2_unpick = 'Закрыть выбранный'; T.en.ip2_unpick = 'Close selected piece';
  var IP2 = { open: { sell: false, buy: false }, altOpen: {} };
  T.th.ip2_best_s = 'ข้อเสนอที่ถูกที่สุด'; T.ru.ip2_best_s = 'Лучшее предложение'; T.en.ip2_best_s = 'Best offer';
  T.th.ip2_best_b = 'ข้อเสนอรับซื้อสูงสุด'; T.ru.ip2_best_b = 'Лучшая скупка'; T.en.ip2_best_b = 'Best buy offer';
  T.th.ip2_all = 'ดูทั้งหมด {n} ร้าน'; T.ru.ip2_all = 'Показать все магазины: {n}'; T.en.ip2_all = 'Show all {n} shops';
  T.th.ip2_morep = '+{n} ราคา'; T.ru.ip2_morep = '+{n} цен'; T.en.ip2_morep = '+{n} prices';
  T.th.ip2_less = 'ย่อรายการ'; T.ru.ip2_less = 'Свернуть'; T.en.ip2_less = 'Collapse';
    T.th.ip2_goshop = 'ไปที่ร้าน'; T.ru.ip2_goshop = 'К магазину'; T.en.ip2_goshop = 'Go to shop';
  T.th.ip2_ss_lo = 'ราคาขายต่ำสุดตอนนี้ ({p}) ถูกกว่าราคาตั้งขายปกติ 30 วัน ประมาณ {n}%'; T.ru.ip2_ss_lo = 'Минимальная цена продажи сейчас ({p}) ниже обычной цены выставления за 30 дн. примерно на {n}%'; T.en.ip2_ss_lo = 'Lowest ask now ({p}) is about {n}% below the typical 30-day listing price';
  T.th.ip2_ss_hi = 'ราคาขายต่ำสุดตอนนี้ ({p}) แพงกว่าราคาตั้งขายปกติ 30 วัน ประมาณ {n}%'; T.ru.ip2_ss_hi = 'Минимальная цена продажи сейчас ({p}) выше обычной цены выставления за 30 дн. примерно на {n}%'; T.en.ip2_ss_hi = 'Lowest ask now ({p}) is about {n}% above the typical 30-day listing price';
  T.th.ip2_sb_hi = 'ราคารับซื้อสูงสุดตอนนี้ ({p}) สูงกว่าราคารับซื้อปกติ 30 วัน ประมาณ {n}%'; T.ru.ip2_sb_hi = 'Максимальная цена скупки сейчас ({p}) выше обычной цены скупки за 30 дн. примерно на {n}%'; T.en.ip2_sb_hi = 'Highest bid now ({p}) is about {n}% above the typical 30-day buy price';
  T.th.ip2_sb_lo = 'ราคารับซื้อสูงสุดตอนนี้ ({p}) ต่ำกว่าราคารับซื้อปกติ 30 วัน ประมาณ {n}%'; T.ru.ip2_sb_lo = 'Максимальная цена скупки сейчас ({p}) ниже обычной цены скупки за 30 дн. примерно на {n}%'; T.en.ip2_sb_lo = 'Highest bid now ({p}) is about {n}% below the typical 30-day buy price';
  T.th.ip2_same = 'ราคาตอนนี้ ({p}) ใกล้เคียงราคาปกติ 30 วัน'; T.ru.ip2_same = 'Цена сейчас ({p}) близка к обычной за 30 дн.'; T.en.ip2_same = 'Current price ({p}) is close to the typical 30-day price';
  T.th.ip2_old = 'เก่า'; T.ru.ip2_old = 'старые'; T.en.ip2_old = 'old';
  T.th.ip2_diff = 'ส่วนต่าง: {x} ({y}%)'; T.ru.ip2_diff = 'Разница: {x} ({y}%)'; T.en.ip2_diff = 'Spread: {x} ({y}%)';
  T.th.ip2_flip = 'ซื้อมาขายต่อได้ +{x} ({y}%)'; T.ru.ip2_flip = 'Можно купить и перепродать: +{x} ({y}%)'; T.en.ip2_flip = 'Buy & resell profit: +{x} ({y}%)';
  var paintDetail2 = paintDetail;
  function sm2Resize() { setTimeout(function () { try { var ev = document.createEvent('Event'); ev.initEvent('resize', true, false); window.dispatchEvent(ev); } catch (e) {} }, 220); }
  function sm2Enter() {   // เปิดหน้าไอเทม = หุบแถบข้างชั่วคราว (จำสถานะก่อนหน้า ไม่เขียนค่าที่จำถาวร)
    if (!ITEMPAGE2_ON || !SIDEMINI_ON || SM_AUTO) return;
    var p = document.querySelector('#lvmRoot .lvmPanel'); if (!p) return;
    SM_AUTO = { restore: p.classList.contains('mini') };
    if (!SM_AUTO.restore) { sideMiniApply(true); sm2Resize(); }
  }
  function sm2Leave() {   // ย้อนกลับ = คืนสถานะตามที่ผู้ใช้ตั้งไว้ล่าสุด
    if (!SM_AUTO) return;
    var rs = SM_AUTO.restore; SM_AUTO = null;
    sideMiniApply(rs); sm2Resize();
  }
  var openDetail2 = openDetail, closeDetail2 = closeDetail;
  openDetail = function (vid, pick) { var w = !S.detail; openDetail2(vid, pick); if (w && S.detail) sm2Enter(); };
  closeDetail = function () { closeDetail2(); sm2Leave(); };
  function ip2Rows(list) {   // ข้อมูลเก่า (>30 นาที) ไปท้าย ; ภายในกลุ่มยังเรียงตามราคาเดิม
    list = list || [];
    if (!STALE_ON) return list;
    var fr = [], sl = [];
    for (var q = 0; q < list.length; q++) (isStale(list[q].t) ? sl : fr).push(list[q]);
    return fr.concat(sl);
  }
  function ip2Tag(x, inBuy) {   // ป้าย ถูกกว่า/แพงกว่าปกติ (ตรรกะเดียวกับป้ายหน้าเดิม) ; เฉพาะชิ้นปกติ (ไม่มี ~tN/~eN)
    if (!VERDICT_ON) return '';   // ป้ายถูก/แพงกว่าปกติ: เจ้าของสั่งซ่อน (4 ธ.ค.) ใช้ธงเดียวกับแถบสรุป ; ป้าย "เก่า" และ +N ไม่เกี่ยว
    var gb = String(S.detail.base), rv = String(x.vid || gb), rp = +x.price;
    if (rv.indexOf('~') >= 0 || !rp || (STALE_ON && isStale(x.t))) return '';   // ข้อมูลเก่า = ไม่ตัดสินถูก/แพง
    var own = ipOwnAvg(rv, !inBuy), g = GA[gb], ref = own && own.n >= 3 ? own.v : (g ? g.v : 0);
    if (!ref) return '';
    var lo = rp <= ref * (1 - GA_PCT), hi = rp >= ref * (1 + GA_PCT);
    if (!(lo || hi)) return '';
    return '<span class="gaTag ' + ((inBuy ? hi : lo) ? 'c' : 'd') + '">' + esc(tr(inBuy ? (hi ? 'ga_bhi' : 'ga_blo') : (lo ? 'ga_cheap' : 'ga_dear'))) + '</span>';
  }
  function ip2Go(x, cls) {   // ปุ่ม "ไปที่ร้าน" : เฉพาะมีเลขแผง (uid>0) และเปิด FINDI_ON ; ส่งแค่คำสั่งตั้งจุดนำทาง ไม่ใช่ธุรกรรม
    return (FINDI_ON && +x.uid > 0) ? '<span class="ip2Go ' + (cls || '') + '" data-uid="' + (+x.uid) + '" title="' + esc(tr('go_shop')) + ' №' + (+x.uid) + '">' + icon('pin') + '<span>' + esc(tr('ip2_goshop')) + ' ›</span></span>' : '';
  }
  function ip2Shop(x) { var n = String(x.shop || ''); return '<b class="ip2Shn"' + (n.length > 26 ? ' title="' + esc(n) + '"' : '') + '>' + esc(n) + '</b>'; }
  // 1 ร้าน (ไอเทม+ระดับเดียวกัน) = 1 การ์ด : ราคาหลัก = ต่ำสุดของร้าน (รับซื้อ = สูงสุด) ; ราคาอื่นเป็นป้ายเล็ก (ขายต่ำ->สูง รับซื้อสูง->ต่ำ) ; ลำดับร้านตามราคาหลัก
  var ALT_MAX = 3;
  function ip2Groups(rows, inBuy) {
    var gi = {}, out = [], i, k;
    for (i = 0; i < rows.length; i++) {
      k = String(rows[i].shop) + '|' + String(rows[i].vid || S.detail.base);
      if (gi[k] === undefined) { gi[k] = out.length; out.push([rows[i]]); } else out[gi[k]].push(rows[i]);
    }
    out = out.map(function (G) {
      if (G.length < 2) return G;
      G = G.slice().sort(function (a, b) { return inBuy ? b.price - a.price : a.price - b.price; });
      var p0 = G[0].price;
      var rest = G.slice(1).sort(function (a, b) { return inBuy ? b.price - a.price : a.price - b.price; });   // ป้ายราคา: ขายต่ำ->สูง, รับซื้อสูง->ต่ำ
      return [G[0]].concat(rest);
    });
    return out.map(function (G, ix) { return [G, ix]; }).sort(function (a, b) {   // เรียงร้านตามราคาหลัก (ข้อมูลเก่าท้ายสุดเหมือนเดิม) ; เท่ากันคงลำดับเดิม
      var sa = STALE_ON && isStale(a[0][0].t) ? 1 : 0, sb = STALE_ON && isStale(b[0][0].t) ? 1 : 0;
      if (sa !== sb) return sa - sb;
      var pa = a[0][0].price, pb = b[0][0].price;
      if (pa !== pb) return inBuy ? pb - pa : pa - pb;
      var ta = +a[0][0].t || 0, tb = +b[0][0].t || 0; return ta !== tb ? tb - ta : a[1] - b[1];   // ราคาเท่ากัน: อัปเดตล่าสุดก่อน
    }).map(function (z) { return z[0]; });
  }
  function ip2Alts(G, gk, cls, side) {
    if (!G || G.length < 2) return '';
    var alts = G.slice(1), open = !!(IP2.altOpen && IP2.altOpen[side + gk]), show = open ? alts : alts.slice(0, ALT_MAX), h = '<div class="ip2Alts">';
    for (var a = 0; a < show.length; a++) {
      var y = show[a], vv = String(y.vid || S.detail.base);
      h += '<span class="ip2Alt ' + cls + (isPick(y, vv) ? ' pick' : '') + '" data-altprice="' + (+y.price) + '"><b>' + money(y.price) + '</b> x' + (y.cnt || 1) + '</span>';
    }
    if (alts.length > ALT_MAX) h += '<span class="ip2Alt more" data-ip2alt="' + esc(side + gk) + '">' + (open ? '▴' : esc(tr('ip2_morep').replace('{n}', String(alts.length - ALT_MAX)))) + '</span>';
    return h + '</div>';
  }
  function ip2List(list, side, limit) {   // side = 'sell' | 'buy' (ฝั่งของรายการ)
    var inBuy = side === 'buy', cls = inBuy ? 'b' : 's', base = String(S.detail.base), cur = curLv();
    if (!list) return '<div class="lvdEmpty">' + esc(tr('loading')) + '</div>';
    if (!list.length) return '<div class="lvdEmpty">' + esc(tr(inBuy ? 'no_buyers' : 'no_sellers')) + '</div>';
    var rows = ip2Rows(list), anyLvl = false, multi = false, i;
    for (i = 0; i < rows.length; i++) { var v0 = String(rows[i].vid || base); if (v0 !== base) anyLvl = true; if (v0 !== String(rows[0].vid || base)) multi = true; }
    var open = IP2.open[side], groups = ip2Groups(rows, inBuy), n = groups.length, lim = open ? n : Math.min(n, limit);
    var h = '<div class="ip2Tb' + (anyLvl ? ' lv' : '') + (FINDI_ON ? ' go' : '') + '">';
    for (i = 0; i < lim; i++) {
      var G = groups[i], x = G[0], v = String(x.vid || base), L = lvlOf(v, base), pk = isPick(x, v), gk = String(x.shop) + '|' + v;
      h += '<div class="ip2Row ' + cls + (i === 0 ? ' best' : '') + (pk ? ' pick' : '') + (multi && v === cur ? ' curlv' : '') + (isStale(x.t) ? ' stale' : '') + (G.length > 1 ? ' multi' : '') + '" data-side="' + side + '" data-shop="' + esc(x.shop) + '" data-vid="' + esc(v) + '" data-price="' + x.price + '">' +
        '<div class="ip2Nm">' + ip2Shop(x) + '<small><span class="ip2Age">' + esc(ago(x.t)) + '</span>' + (isStale(x.t) ? '<u class="ip2Old">' + esc(tr('ip2_old')) + '</u>' : '') + ip2Tag(x, inBuy) + (typeof ip2PcBadge === 'function' ? ip2PcBadge(x, side) : '') + '</small></div>' +
        (anyLvl ? '<span class="ip2Lv">' + (L ? '<em class="lvdLv ' + L.cls + '">' + esc(L.txt) + '</em>' : '<em class="lvdLv">0</em>') + '</span>' : '') +
        '<span class="ip2Q">x' + (x.cnt || 1) + '</span><b class="ip2P ' + cls + '">' + money(x.price) + '</b>' + (ip2Go(x, '') || (FINDI_ON ? '<span class="ip2GoPh"></span>' : '')) + ip2Alts(G, gk, cls, side) + '</div>';
    }
    h += '</div>';
    if (n > limit) h += '<div class="ip2Tg" data-ip2tg="' + side + '">' + esc(open ? tr('ip2_less') : tr('ip2_all').replace('{n}', String(curCount(list)))) + ' ' + (open ? '▴' : '▾') + '</div>';
    return h;
  }
  function ip2PickRow(d) {   // แถวที่ผู้ใช้คลิกจริงเท่านั้น (ไม่เดา "ดีที่สุด" แทน) ; ไม่ตรงกับรายการปัจจุบัน = ไม่มี
    if (!S.pick || !d) return null;
    var sell = S.mode !== 'sell', L = sell ? d.sell : d.buy, base = String(S.detail.base);
    for (var i = 0; L && i < L.length; i++) if (isPick(L[i], String(L[i].vid || base))) return L[i];
    return null;
  }
  function ip2PieceBox(d) {   // กล่องค่าเฉพาะของชิ้นที่คลิก (กล่องเดี่ยว ไม่มีการ์ดราคา/ร้าน) : แสดงเฉพาะเมื่อคลิกแถวร้านและมีข้อมูลชิ้น (หรือข้อความ "ยังไม่มีข้อมูลชิ้นนี้") ; กด ✕ หรือคลิกแถวเดิมซ้ำ = ยกเลิก
    var sell = S.mode !== 'sell', side = sell ? 'sell' : 'buy', x = ip2PickRow(d);
    if (!x || typeof ip2Piece !== 'function') return '';
    var body = ip2Piece(x, side) || ip2PieceNone(x, side);
    if (!body) return '';
    var base = String(S.detail.base), v = String(x.vid || base), L = lvlOf(v, base), showL = L && !(L.cls === 'z' && levelOrder().length < 2);
    return '<div class="ip2Card ip2Offer"><span class="ip2X" data-ip2x="1" title="' + esc(tr('ip2_unpick')) + '">\u2715</span><div class="ip2Cap">' + esc(x.shop) + (showL ? ' <em class="lvdLv ' + L.cls + '">' + esc(L.txt) + '</em>' : '') + '</div>' +
      (typeof ICONBR_ON !== 'undefined' && ICONBR_ON && typeof ip2ClassNum === 'function' ? '<div class="ip2OIco">' + icoHtml({ base: base, bg: (S.bgv && S.bgv[v]) || '', vid: v, br: ip2ClassNum(x, side) }, 1) + '</div>' : '') +
      body + '</div>';
  }
  function ip2Sum(d) {
    if (!VERDICT_ON) return '';   // ประโยคสรุปใต้กราฟ : ราคาตอนนี้ (แถวสดของระดับที่เลือก) เทียบมัธยฐาน 30 วันของฝั่งเดียวกัน ; ข้อมูลไม่พอ = ไม่แสดง
    if (!d || !S.detail || S.detail.gone) return '';
    var sell = S.mode !== 'sell', cur = curLv(), base = String(S.detail.base), L = ip2Rows(sell ? d.sell : d.buy), best = null, i;
    for (i = 0; i < L.length; i++) {
      var p = +L[i].price; if (!p || String(L[i].vid || base) !== cur || (STALE_ON && isStale(L[i].t))) continue;
      if (best === null || (sell ? p < best : p > best)) best = p;
    }
    var avg = ipOwnAvg(cur, sell);
    if (best === null || !avg || avg.n < 3 || !(avg.v > 0)) return '';
    var diff = (best - avg.v) / avg.v * 100, n = Math.round(Math.abs(diff));
    var key, good;
    if (n < 1) { key = 'ip2_same'; good = null; }
    else if (sell) { key = diff < 0 ? 'ip2_ss_lo' : 'ip2_ss_hi'; good = diff < 0; }
    else { key = diff > 0 ? 'ip2_sb_hi' : 'ip2_sb_lo'; good = diff > 0; }
    return '<div class="ip2Sum ' + (good === null ? 'n' : good ? 'g' : 'r') + '">' + esc(tr(key).replace('{p}', ipFmt(best)).replace('{n}', String(n))) + '</div>';
  }
  function ip2Chips(r) {   // ชิปประเภท/เซ็ตของไอเทม (ตารางจากเซิร์ฟเวอร์ : itembadge) ; ไม่มีข้อมูล = ไม่แสดง
    var c = '';
    try {
      var d = IB.d, cl = d ? ibBase(ibClsOf(r)) : '', lg = S.lang === 'ru' ? 1 : S.lang === 'en' ? 2 : 0, e = ibEnt(r);
      if (cl && IB_TN[cl]) c += '<span class="ipChipT">' + esc(IB_TN[cl][lg]) + '</span>';
      if (e && e[1] && d.sets[e[1] - 1]) c += '<span class="ipChipT">' + esc(d.sets[e[1] - 1]) + '</span>';
    } catch (er) { c = ''; }
    return c ? '<div class="ip2Chips">' + c + '</div>' : '';
  }
  function ip2Desc(r, dlg) {   // การ์ดรายละเอียด (กางตลอด เลื่อนในการ์ด) : หัว + ชิป + เนื้อหา + ท้าย (มีในเซิร์ฟ / เก็บได้ต่อช่อง)
    if (!dlg && typeof HEADER2_ON !== 'undefined' && HEADER2_ON) return '';   // HEADER2: ย้ายไปอยู่ในกล่องข้อมูล (hd2DlgOpen)
    var ft = { h: '' }, body = infoHtml(r, ft);
    return '<div class="ip2Card ip2DescC"><div class="ip2Cap">' + esc(tr('info_title')) + '</div>' + ip2Chips(r) + '<div class="ip2DescBd">' + body + '</div>' + (ft.h ? '<div class="ip2DescFt">' + ft.h + '</div>' : '') + '</div>';
  }
  function ip2Tab() {   // แท็บที่แสดง : ที่ผู้ใช้กดในหน้านี้ ; ไม่มี = ตามปุ่มขาย/รับซื้อของกราฟ (IP.side) ; เปลี่ยนไอเทม = เริ่มใหม่
    var b = String(S.detail.base);
    if (IP2.base !== b) { IP2.base = b; IP2.tab = null; IP2.open = { sell: false, buy: false }; }
    return IP2.tab || IP.side || 'sell';
  }
  function ip2Best(L, cur, base) {   // ราคาดีที่สุดของระดับที่ดูอยู่ (เฉพาะแถวสด ถ้าไม่มีแถวสดใช้ทั้งหมด) ; side = ใครเรียกกำหนดจากรายการ
    var out = null, all = null;
    for (var i = 0; i < (L || []).length; i++) { if (String(L[i].vid || base) !== cur) continue; (all || (all = [])).push(+L[i].price); if (!(STALE_ON && isStale(L[i].t))) (out || (out = [])).push(+L[i].price); }
    return out || all;
  }
  function ip2Diff(d) {   // "ส่วนต่าง" = ขายถูกสุด − รับซื้อสูงสุด (ระดับเดียวกัน) ; รับซื้อ ≥ ขาย = ซื้อมาขายต่อได้ (เขียว) ; ขาดฝั่งใดฝั่งหนึ่ง = ไม่แสดง
    if (!d || !S.detail) return '';
    var cur = curLv(), base = String(S.detail.base), sp = ip2Best(d.sell, cur, base), bp = ip2Best(d.buy, cur, base);
    if (!sp || !bp) return '';
    var lo = Math.min.apply(null, sp), hi = Math.max.apply(null, bp);
    if (!(lo > 0) || !(hi > 0)) return '';
    var flip = hi >= lo, diff = flip ? hi - lo : lo - hi, pct = (diff / lo * 100).toFixed(1).replace(/\.0$/, '');
    return '<span class="ip2Diff' + (flip ? ' g' : '') + '">' + esc(tr(flip ? 'ip2_flip' : 'ip2_diff').replace('{x}', ipFmt(diff)).replace('{y}', pct)) + '</span>';
  }
  function ip2Shops(d) {   // การ์ดเดียวมีแท็บ [ร้านขาย N] [ร้านรับซื้อ M] + ส่วนต่าง ; ลำดับแถวในแต่ละแท็บเดิม (ขายถูก→แพง / รับซื้อแพง→ถูก)
    var tab = ip2Tab(), h = '<div class="ip2Hd"><div class="ip2Tabs">';
    var sides = ['sell', 'buy'];
    for (var i = 0; i < 2; i++) {
      var sd = sides[i];
      h += '<span class="ip2Tab ' + (sd === 'sell' ? 's' : 'b') + (tab === sd ? ' on' : '') + '" data-ip2tab="' + sd + '">' + esc(tr(sd === 'sell' ? 'n_sell' : 'n_buy2')) + ' <i>' + (d ? curCount(d[sd]) : 0) + '</i></span>';
    }
    return h + '</div></div>' + ip2List(d && d[tab], tab, 4);   // แสดง 4 แถว ปุ่ม "ดูทั้งหมด" ขึ้นมาพอดีหน้าจอ (เจ้าของสั่ง 3 ธ.ค.) ; ไม่แสดงข้อความ "ซื้อมาขายต่อได้ +N" แล้ว (เจ้าของสั่งลบ 3 ธ.ค.)
  }
  function ip2Data() { return S.detail && S.detailData && S.detailData.vid === vidOf(S.detail) ? S.detailData : null; }
  function ip2Refresh() {   // วาดเฉพาะการ์ดร้านใหม่ (ไม่แตะกราฟ)
    var el = document.getElementById('ip2Shops'); if (el && S.detail) el.innerHTML = ip2Shops(ip2Data());
  }
  function ip2Build() {
    var box = document.getElementById('lvmDetail'), grid = box && box.querySelector('.lvdGrid'), hist = grid && grid.querySelector('.lvdHist');
    if (!grid || !hist || !S.detail) return;
    var r = S.detail, d = S.detailData && S.detailData.vid === vidOf(r) ? S.detailData : null, sell = S.mode !== 'sell';
    var wrap = document.createElement('div'); wrap.className = 'ip2';
    wrap.innerHTML =
      '<div class="ip2Top' + (typeof HEADER2_ON !== 'undefined' && HEADER2_ON ? ' ip2NoSide' : '') + '"><div class="ip2Chart"></div><div class="ip2Side">' + (typeof HEADER2_ON !== 'undefined' && HEADER2_ON ? '' : ip2PieceBox(d)) + ip2Desc(r) + '</div>' +
      '<div class="ip2Sec ip2Card ip2ShopsC" id="ip2Shops">' + ip2Shops(d) + '</div></div>';
    wrap.querySelector('.ip2Chart').appendChild(hist);   // ย้ายโหนดกราฟเดิม (ปุ่มระดับ/ช่วงเวลา/กราฟ ทำงานเหมือนเดิม)
    var sm = ip2Sum(d); if (sm) wrap.querySelector('.ip2Chart').insertAdjacentHTML('beforeend', sm);
    grid.parentNode.replaceChild(wrap, grid);
    wrap.onclick = function (e) {
      var t = e && e.target && e.target.closest ? e.target : null; if (!t) return;
      var go = t.closest('.ip2Go[data-uid]');
      if (go) { if (e.stopPropagation) e.stopPropagation(); send('lvm|findi:' + go.getAttribute('data-uid')); return; }
      var tg = t.closest('[data-ip2tg]');
      var tb = t.closest('[data-ip2tab]');
      if (tb) { IP2.tab = tb.getAttribute('data-ip2tab'); ip2Refresh(); return; }
      if (t.closest('[data-ipside]')) { IP2.tab = null; ip2Refresh(); return; }   // ปุ่มขาย/รับซื้อของกราฟ (ตัวกราฟจัดการเองไปแล้วตอน bubble) : แท็บตามกราฟ
      if (tg) { var sd = tg.getAttribute('data-ip2tg'); IP2.open[sd] = !IP2.open[sd]; ip2Refresh(); return; }
      if (t.closest('[data-ip2x]')) { S.pick = null; paintDetail(); return; }
      var alt = t.closest('[data-ip2alt]');
      if (alt) { var ak = alt.getAttribute('data-ip2alt'); IP2.altOpen[ak] = !IP2.altOpen[ak]; ip2Refresh(); return; }
      var row = t.closest('.ip2Row[data-shop]');
      var ap = t.closest('.ip2Alt[data-altprice]');
      if (row && ap) {   // คลิกป้ายราคารอง = เลือกชิ้นราคานั้นของร้านนี้
        var apr = ap.getAttribute('data-altprice');
        if (S.pick && S.pick.shop === row.getAttribute('data-shop') && S.pick.vid === row.getAttribute('data-vid') && String(S.pick.price) === String(apr)) { S.pick = null; paintDetail(); return; }
        S.mode = row.getAttribute('data-side') === 'buy' ? 'sell' : 'buy'; IP2.tab = row.getAttribute('data-side');
        S.pick = { shop: row.getAttribute('data-shop'), vid: row.getAttribute('data-vid'), price: apr }; S.lv = S.pick.vid; paintDetail(); return;
      }
      if (row && S.pick && S.pick.shop === row.getAttribute('data-shop') && S.pick.vid === row.getAttribute('data-vid') && String(S.pick.price) === String(row.getAttribute('data-price'))) { S.pick = null; paintDetail(); return; }   // คลิกแถวเดิมซ้ำ = ยกเลิก
      if (row) {   // คลิกร้าน = ดูชิ้นของร้านนั้น (การ์ดขวาบน + ระดับ/กราฟ) ; แถวฝั่งไหนก็เปลี่ยนมุมมองเป็นฝั่งนั้น
        S.mode = row.getAttribute('data-side') === 'buy' ? 'sell' : 'buy'; IP2.tab = row.getAttribute('data-side');
        S.pick = { shop: row.getAttribute('data-shop'), vid: row.getAttribute('data-vid'), price: row.getAttribute('data-price') };
        S.lv = S.pick.vid; paintDetail();
      }
    };
  }
  paintDetail = function () {
    if (!ITEMPAGE2_ON) return paintDetail2();
    var box = document.getElementById('lvmDetail'), keep = [], inner = box && box.querySelector('.ip2');
    var innerTop = inner ? inner.scrollTop : 0, shEl = box && box.querySelector('.ip2ShopsC'), shTop = shEl ? shEl.scrollTop : 0, dsEl = box && box.querySelector('.ip2DescBd'), dsTop = dsEl ? dsEl.scrollTop : 0;   // เลื่อนรายการร้าน/คำอธิบายอยู่ แล้วคลิก = ไม่เด้งกลับบนสุด
    for (var se = box; se; se = se.parentElement) if (se.scrollTop) keep.push([se, se.scrollTop]);
    paintDetail2();
    try { ip2Build(); } catch (e) { try { console.error('ip2', e); } catch (e2) {} return; }   // พลาด = ปล่อยหน้าเดิมไว้ (ไม่พัง)
    if (!box) return;
    box.classList.add('ip2On');
    try { drawChart(); } catch (e3) {}   // โหนดกราฟย้ายที่แล้ว : วาดใหม่ให้ขนาดตรง
    var ni = box.querySelector('.ip2'); if (ni) ni.scrollTop = innerTop;
    var nsh = box.querySelector('.ip2ShopsC'); if (nsh && shTop) nsh.scrollTop = shTop;
    var nds = box.querySelector('.ip2DescBd'); if (nds && dsTop) nds.scrollTop = dsTop;
    for (var k = 0; k < keep.length; k++) keep[k][0].scrollTop = keep[k][1];
  };
  (function () {
    var st = document.createElement('style'); st.id = 'lvmIp2Style';
    st.textContent =
      '#lvmRoot .ip2{flex:1;min-height:0;overflow-y:auto;display:flex;flex-direction:column;gap:14px;padding:0 4px 8px 0}' +
      '#lvmRoot .ip2Top{display:grid;grid-template-columns:minmax(0,1fr) 340px;grid-template-areas:"chart side" "shops side";grid-template-rows:auto 1fr;gap:14px;align-items:start}#lvmRoot .ip2Chart{grid-area:chart}#lvmRoot .ip2ShopsC{grid-area:shops;min-width:0}' +
      '#lvmRoot .ip2Chart{min-width:0;display:flex;flex-direction:column;gap:8px}' +
      '#lvmRoot .ip2Chart .lvdHist{flex:none;min-height:0;height:430px;overflow:visible;display:flex;flex-direction:column}' +
      '#lvmRoot .ip2Chart .lvdHist .lvdCap,#lvmRoot .ip2Chart .lvdHist .lvdRng,#lvmRoot .ip2Chart .lvdHist .lvdLv,#lvmRoot .ip2Chart .lvdHist .lvdLvs{display:none}' +
      '#lvmRoot .ip2Chart .lvdChart{flex:1 1 auto;min-height:240px;display:flex;flex-direction:column}' +
      '#lvmRoot .ip2Side{grid-area:side;display:flex;flex-direction:column;gap:12px;min-width:0;position:sticky;top:0;align-self:start}' +
      '#lvmRoot .ip2Card{background:#10141d;border:1px solid rgba(255,255,255,.08);border-radius:12px;padding:14px 16px;min-width:0}' +
      '#lvmRoot .ip2Cap{font-size:12px;font-weight:700;color:#8a93a6;margin-bottom:6px}' +
      '#lvmRoot .ip2P.s{color:#ffd23f}#lvmRoot .ip2P.b{color:#2fd18b}' +
      '#lvmRoot .ip2Q{color:#a9b2c3;font-weight:700;white-space:nowrap}' +
      '#lvmRoot .ip2Go{display:inline-flex;align-items:center;gap:5px;padding:4px 10px;border-radius:8px;border:1px solid rgba(255,255,255,.14);color:#c7cedd;font-size:12px;font-weight:700;cursor:pointer;white-space:nowrap;flex:none}#lvmRoot .ip2Go:hover{background:#1a2030;color:#fff}#lvmRoot .ip2Go svg{width:13px;height:13px}' +
      '#lvmRoot .ip2Sum{padding:9px 14px;border-radius:10px;font-size:13px;font-weight:600;line-height:1.45}#lvmRoot .ip2Sum.g{background:rgba(47,209,139,.12);color:#2fd18b}#lvmRoot .ip2Sum.r{background:rgba(255,107,107,.12);color:#ff6b6b}#lvmRoot .ip2Sum.n{background:#10141d;color:#a9b2c3}' +
      '#lvmRoot .ip2Hd{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap;margin-bottom:10px}#lvmRoot .ip2Tabs{display:flex;gap:6px}#lvmRoot .ip2Tab{padding:6px 14px;border-radius:8px;font-size:13px;font-weight:700;color:#8a93a6;cursor:pointer;border:1px solid transparent}#lvmRoot .ip2Tab i{font-style:normal;opacity:.8}#lvmRoot .ip2Tab.s.on{background:rgba(255,210,63,.14);color:#ffd23f;border-color:rgba(255,210,63,.45)}#lvmRoot .ip2Tab.b.on{background:rgba(47,209,139,.14);color:#2fd18b;border-color:rgba(47,209,139,.45)}#lvmRoot .ip2Tab:not(.on):hover{color:#e8ecf5}#lvmRoot .ip2Diff{font-size:13px;font-weight:700;color:#a9b2c3}#lvmRoot .ip2Diff.g{color:#2fd18b}' +
      '#lvmRoot .ip2Tb{display:flex;flex-direction:column;gap:6px}' +
      '#lvmRoot .ip2Row{display:grid;grid-template-columns:minmax(0,1fr) 56px 128px;align-items:center;gap:14px;padding:10px 14px;background:#10141d;border:1px solid rgba(255,255,255,.06);border-radius:10px;cursor:pointer}' +
      '#lvmRoot .ip2Tb.go .ip2Row{grid-template-columns:minmax(0,1fr) 56px 128px 124px}#lvmRoot .ip2Tb.lv .ip2Row{grid-template-columns:minmax(0,1fr) 76px 56px 128px}#lvmRoot .ip2Tb.lv.go .ip2Row{grid-template-columns:minmax(0,1fr) 76px 56px 128px 124px}#lvmRoot .ip2Lv,#lvmRoot .ip2Q,#lvmRoot .ip2P{display:flex;justify-content:flex-end;align-items:center;min-width:0;white-space:nowrap}#lvmRoot .ip2Lv .lvdLv{white-space:nowrap}#lvmRoot .ip2Nm{justify-self:start;align-items:flex-start;text-align:left}#lvmRoot .ip2Q{text-align:right}' +
      '#lvmRoot .ip2Alts{grid-column:1/-1;display:flex;flex-wrap:wrap;gap:6px;margin-top:-2px}#lvmRoot .ip2Alt{display:inline-flex;align-items:center;gap:4px;padding:2px 9px;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.1);font-size:11px;color:#9aa3b6;white-space:nowrap;cursor:pointer}#lvmRoot .ip2Alt b{font-weight:700;color:#c7cedd}#lvmRoot .ip2Alt.s.pick{border-color:rgba(255,210,63,.6)}#lvmRoot .ip2Alt.b.pick{border-color:rgba(47,209,139,.6)}#lvmRoot .ip2Alt.more{color:#ffd23f}' +
      '#lvmRoot .ip2Row:hover{background:#151a26}#lvmRoot .ip2Row.pick{border-color:rgba(255,210,63,.55)}#lvmRoot .ip2Row.b.pick{border-color:rgba(47,209,139,.55)}#lvmRoot .ip2Row.stale .ip2Age{opacity:.45}#lvmRoot .ip2Old{text-decoration:none;font-size:10px;font-weight:700;padding:1px 6px;border-radius:999px;background:#2a3140;color:#9aa3b6}' +
      '#lvmRoot .ip2Nm{min-width:0;display:flex;flex-direction:column;gap:2px}#lvmRoot .ip2Shn{overflow:hidden;text-overflow:ellipsis;white-space:nowrap;color:#e8ecf5;font-size:14px}' +
      '#lvmRoot .ip2Nm small{color:#6b7489;font-size:11px;display:flex;align-items:center;gap:6px;flex-wrap:wrap}' +
      '#lvmRoot .ip2P{font-size:16px;font-weight:800;text-align:right;white-space:nowrap}' +
      '#lvmRoot .ip2Tg,#lvmRoot .ip2DescHd{cursor:pointer;color:#8a93a6;font-size:13px;font-weight:700;text-align:center;padding:8px}#lvmRoot .ip2Tg:hover,#lvmRoot .ip2DescHd:hover{color:#e8ecf5}' +
      '#lvmRoot .ip2DescC{display:flex;flex-direction:column;min-height:0}#lvmRoot .ip2Chips{display:flex;gap:6px;flex-wrap:wrap;margin-bottom:8px}#lvmRoot .ip2DescBd{overflow-y:auto;max-height:calc(100vh - 430px);min-height:140px;padding-right:4px;font-size:13px;line-height:1.5}#lvmRoot .ip2DescFt{border-top:1px solid rgba(255,255,255,.08);margin-top:8px;padding-top:8px;font-size:12px;color:#9aa3b6}#lvmRoot .ip2DescC .lviLore{margin:8px 0}' +
      '#lvmRoot .ip2On .lvdGone{margin-bottom:10px}' +
      '#lvmRoot .ip2Offer{position:relative}#lvmRoot .ip2X{position:absolute;top:8px;right:10px;width:22px;height:22px;line-height:22px;text-align:center;border-radius:6px;color:#8a93a6;cursor:pointer;font-size:12px}#lvmRoot .ip2X:hover{background:#1a2030;color:#fff}' +
      '#lvmRoot .ip2On .lvdTitle small{display:block;margin-top:2px;line-height:1.3;color:#8a93a6}' +
      '@media (max-width:900px){#lvmRoot .ip2Top{grid-template-columns:1fr;grid-template-areas:"chart" "side" "shops";grid-template-rows:auto}#lvmRoot .ip2Side{position:static}#lvmRoot .ip2DescBd{max-height:340px}}' +
      '@media (max-width:900px){#lvmRoot[data-mob] .ip2Top{grid-template-columns:1fr;grid-template-areas:"chart" "side" "shops";grid-template-rows:auto}#lvmRoot[data-mob] .ip2Side{position:static}#lvmRoot[data-mob] .ip2DescBd{max-height:340px}#lvmRoot[data-mob] .ip2Chart .lvdHist{height:360px}}' +
      '@media (max-width:760px){#lvmRoot[data-mob] .ip2Row,#lvmRoot[data-mob] .ip2Tb.lv .ip2Row,#lvmRoot[data-mob] .ip2Tb.go .ip2Row,#lvmRoot[data-mob] .ip2Tb.lv.go .ip2Row{grid-template-columns:minmax(0,1fr) auto auto;row-gap:6px;column-gap:10px}#lvmRoot[data-mob] .ip2Row .ip2Nm{grid-area:1/1}#lvmRoot[data-mob] .ip2Row .ip2Lv{grid-area:1/2/2/4}#lvmRoot[data-mob] .ip2Row .ip2Go,#lvmRoot[data-mob] .ip2Row .ip2GoPh{grid-area:2/1}#lvmRoot[data-mob] .ip2Row .ip2Q{grid-area:2/2}#lvmRoot[data-mob] .ip2Row .ip2P{grid-area:2/3}}';
    document.head.appendChild(st);
  })();
  // หัวหน้ารายละเอียดไอเทมแบบใหม่ (HEADER2_ON, ตามแบบอ้างอิงของเจ้าของ 3 ธ.ค.) : แถวชื่อ = ชื่อ + ชิปหมวด/ID ; ราคาใหญ่ + ▲▼ 24h/7d ใต้ชื่อ ; กล่องตัวเลขขวา = Ask/Bid/Median/ร้าน/บนเซิร์ฟ (ไม่มี Spread/ⓘ เจ้าของสั่งลบ 3 ธ.ค.)
  // ไม่มีข้อมูลใหม่/ไม่ส่งอะไรออก : ใช้ค่าที่หน้าเดิมมีอยู่แล้ว ; ปิดธง = หัวเดิมทุกอย่าง ; ไอเทมที่หายไป (r.gone) ใช้ KPI เดิม
  var HEADER2_ON = false;
  HEADER2_ON = true; //  
  T.th.hd2_ask = 'ขายถูกสุด'; T.ru.hd2_ask = 'Ask (продажа)'; T.en.hd2_ask = 'Ask';
  T.th.hd2_bid = 'รับซื้อสูงสุด'; T.ru.hd2_bid = 'Bid (скупка)'; T.en.hd2_bid = 'Bid';
  T.th.hd2_info = 'ข้อมูลไอเทม'; T.ru.hd2_info = 'Информация о предмете'; T.en.hd2_info = 'Item info';
  var NOSPLIT_ON = false;
  NOSPLIT_ON = true; //  
  function ipSrcH2(H, vid, hourly) {   // ไม่แยกกราฟตามระดับ : รวมทุกระดับเป็นชุดเดียว (ขาย = ต่ำสุด, รับซื้อ = สูงสุด, จำนวน = ผลรวม)
    var M = hourly ? (H.hours || {}) : H.levels;
    if (!NOSPLIT_ON) return M[vid];
    var by = {}, k, j, x, e;
    for (k in M) for (j = 0; j < (M[k] || []).length; j++) {
      x = M[k][j]; e = by[x.d];
      if (!e) { by[x.d] = e = { d: x.d, sn: 0, bn: 0 }; }
      ['s', 'sm'].forEach(function (f) { if (x[f] && (!e[f] || +x[f] < e[f])) e[f] = +x[f]; });
      ['b', 'bm'].forEach(function (f) { if (x[f] && +x[f] > (e[f] || 0)) e[f] = +x[f]; });
      e.sn += +x.sn || 0; e.bn += +x.bn || 0;
    }
    var out = []; for (k in by) out.push(by[k]);
    out.sort(function (a, b) { return a.d < b.d ? -1 : a.d > b.d ? 1 : 0; });
    return out;
  }
  var levelBarH2 = levelBar;
  levelBar = function (d) { return NOSPLIT_ON ? '' : levelBarH2(d); };   // ไม่มีการ์ดเลือกระดับ
  function hd2Shops(d, r) {   // จำนวนร้านที่ไม่ซ้ำ (ทั้งขาย+รับซื้อ) ; ไม่มีรายการ = ใช้ตัวเลขสรุปเดิม
    if (!d) return (r.ns || 0) + (r.nb || 0);
    var seen = {}, n = 0, L = (d.sell || []).concat(d.buy || []);
    for (var i = 0; i < L.length; i++) if (!seen[L[i].shop]) { seen[L[i].shop] = 1; n++; }
    return n;
  }
  function hd2Kpi(lab, val, cls, tip) { return '<div class="lvdKpi"' + (tip ? ' title="' + esc(tip) + '"' : '') + '><small>' + esc(lab) + '</small><b' + (cls ? ' class="' + cls + '"' : '') + '>' + val + '</b></div>'; }
  var kpis1 = kpis;
  kpis = function (r, d) {
    if (!HEADER2_ON || r.gone) return kpis1(r, d);
    var ask = ipFreshBest(d, true) || +r.sell || 0, bid = ipFreshBest(d, false) || +r.buy || 0, inf = infoOf(r), h = '';
    h += hd2Kpi(tr('hd2_ask'), ask ? money(ask) : '—', 's', ask && ipFreshBest(d, true) ? tr('ip_fresh_tip') : '');
    h += hd2Kpi(tr('hd2_bid'), bid ? money(bid) : '—', 'b', bid && ipFreshBest(d, false) ? tr('ip_fresh_tip') : '');
    if (r.med) h += hd2Kpi(tr('med'), money(r.med), '');
    h += hd2Kpi(tr('shops'), String(hd2Shops(d, r)), '');
    if (inf && inf.count) h += hd2Kpi(tr('k_srv'), esc(String(inf.count).replace(/\B(?=(\d{3})+(?!\d))/g, ',')), '');
    return h;
  };
  function hd2Build() {   // หลังวาดหน้าเสร็จ : ใส่คลาสจัดหัว + ID เป็นชิป
    var box = document.getElementById('lvmDetail'), ttl = box && box.querySelector('.lvdTitle'); if (!ttl || !S.detail) return;
    box.classList.add('hd2');
    var sm = ttl.querySelector('small'); if (sm) sm.className = 'hd2Id';
    if (!S.lv && !S.pick) {   // ยังไม่ได้เลือกร้าน/ระดับ = หัวแสดงแบบ base (ไม่มี +N/เกรดที่ curLv เดา) ; curLv ของกราฟ/แถวไม่เปลี่ยน
      var gi = ttl.querySelector('.lvmGi'); if (gi) gi.remove();
      var ic = box.querySelector('.lvdTop .lvqIco'), tm = document.createElement('div');
      if (ic) { tm.innerHTML = icoHtml({ base: S.detail.base, bg: (S.bgv && S.bgv[String(S.detail.base)]) || S.detail.bg, vid: String(S.detail.base), ty: S.detail.ty }, 1); if (tm.firstChild) ic.parentNode.replaceChild(tm.firstChild, ic); }
    }
    var hasInfo = false; try { hasInfo = !!(infoOf(S.detail) || hd2Piece()); } catch (e) {}   // ไม่มีทั้งข้อมูลไอเทมและข้อมูลชิ้น = ไม่มีปุ่ม/ไม่มีกล่อง
    var ob = ttl.querySelector('.hd2I'); if (!hasInfo) { if (ob) ob.remove(); HD2.dlg = false; }
    else if (!ob) ttl.insertAdjacentHTML('beforeend', '<span class="hd2I" role="button" title="' + esc(tr('hd2_info')) + '"><svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><circle cx="12" cy="12" r="9"/><path d="M12 11v6M12 7.5v.5"/></svg></span>');
    var bs = String(S.detail.base); if (HD2.base !== bs) { HD2.base = bs; HD2.dlg = false; }
    hd2DlgOpen(HD2.dlg);
    hd2Fit(ttl); setTimeout(function () { hd2Fit(ttl); }, 300);   // วัดซ้ำหลังเลย์เอาต์/ฟอนต์นิ่ง
  }
  // ชื่อยาวจนป้าย (ID/ประเภท/แท็ก/ⓘ) ตกบรรทัดแบบกระจัดกระจาย → ให้ชื่ออยู่แถวบนเต็มแถว แล้วป้ายทั้งหมดอยู่แถวล่างพร้อมกัน
  function hd2Fit(ttl) {
    if (!ttl) return;
    ttl.classList.remove('hd2Long');
    var b = ttl.querySelector('b'); if (!b) return;
    var chips = ttl.querySelectorAll('.hd2Id,.hd2I,.ipHd > .ipChipT'), bt = b.offsetTop, wrapped = false, i;
    for (i = 0; i < chips.length; i++) if (chips[i].offsetTop > bt + 6) { wrapped = true; break; }
    if (wrapped) ttl.classList.add('hd2Long');
  }
  if (!window.__lvmHd2Fit) { window.__lvmHd2Fit = 1; window.addEventListener('resize', function () { try { var t = document.querySelector('#lvmDetail.hd2 .lvdTitle'); if (t) hd2Fit(t); } catch (e) {} }); }
  var HD2 = { dlg: false, base: '' };
  function hd2Piece() {   // กล่องข้อมูลรายชิ้นของร้านที่เลือก (ตัวสร้างเดิม ip2PieceBox)
    var d = S.detailData && S.detail && S.detailData.vid === vidOf(S.detail) ? S.detailData : null;
    return S.detail ? ip2PieceBox(d) : '';
  }
  function hd2Close() { hd2DlgOpen(false); }   // ปิดกล่อง = ไม่ล้างร้านที่เลือก (เป็นของหัวราคา)
  function hd2DlgOpen(on) {   // กล่องข้อมูลไอเทม (ขนาดจำลอง ~480px กลางจอ เลื่อนในกล่อง)
    var old = document.getElementById('lvmHd2Dlg'), rt = document.getElementById('lvmRoot'); HD2.dlg = !!on;
    if (old) old.remove();
    if (!on || !rt || !S.detail) return;
    var o = document.createElement('div'); o.id = 'lvmHd2Dlg';
    o.innerHTML = '<div class="hd2Box"><span class="hd2X" role="button">✕</span>' + hd2Piece() + (infoOf(S.detail) ? ip2Desc(S.detail, 1) : '') + '</div>';
    o.onclick = function (e) { if (e.target === o || (e.target.closest && e.target.closest('.hd2X,[data-ip2x]'))) hd2Close(); };
    rt.appendChild(o);
  }
  document.addEventListener('click', function (e) { var t = e.target; if (t && t.closest && t.closest('.hd2I')) { e.stopPropagation(); if (document.getElementById('lvmHd2Dlg')) hd2Close(); else hd2DlgOpen(true); } }, true);
  document.addEventListener('keydown', function (e) {
    if ((e.key === 'Escape' || e.keyCode === 27) && document.getElementById('lvmHd2Dlg')) { e.preventDefault(); e.stopPropagation(); e.stopImmediatePropagation(); hd2Close(); }
  }, true);
  var paintDetailH2 = paintDetail;
  paintDetail = function () {
    paintDetailH2.apply(this, arguments);
    if (HEADER2_ON) try { hd2Build(); } catch (e) { try { console.error('hd2', e); } catch (e2) {} }
  };
  (function () {
    var st = document.createElement('style'); st.id = 'lvmHd2Style';
    st.textContent =
      '#lvmRoot .hd2 .lvdTop{flex-wrap:wrap;align-items:flex-start;gap:10px 14px}' +
      '#lvmRoot .hd2 .lvdTitle{flex:1 1 300px;min-width:240px;display:flex;flex-wrap:wrap;align-items:center;gap:6px 8px}' +
      '#lvmRoot .hd2 .lvdTitle b{display:block;font-size:20px}#lvmRoot .hd2 .lvdTitle.hd2Long>b{flex:0 0 100%;white-space:normal!important}' +
      '#lvmRoot .hd2 .lvdTitle .ipHd{display:contents}' +
      '#lvmRoot .hd2 .hd2Id,#lvmRoot .hd2 .ipChipT{display:inline-block;margin:0;padding:2px 8px;border-radius:999px;background:#151a24;border:1px solid rgba(255,255,255,.08);font-size:11px;line-height:1.4;color:#9aa3b6}' +
      '#lvmRoot .hd2 .ipPc small{display:inline!important;margin:0 0 0 4px}' +
      '#lvmRoot .hd2 .ipPrice{flex:0 0 100%;order:20;align-items:baseline;gap:12px;margin-top:2px}#lvmRoot .hd2 .ipPrice b{font-size:22px;line-height:1.15}#lvmRoot .hd2 .ipPc{font-size:13px}' +
      '#lvmRoot .hd2 .ip2Top.ip2NoSide{grid-template-columns:minmax(0,1fr);grid-template-areas:"chart" "shops"}' +
      '#lvmRoot .hd2 .hd2I{display:inline-flex;align-items:center;justify-content:center;width:26px;height:26px;border-radius:50%;background:#151a24;border:1px solid rgba(255,255,255,.12);color:#9aa3b6;cursor:pointer}#lvmRoot .hd2 .hd2I:hover{color:#e8ecf5;border-color:rgba(255,255,255,.3)}' +
      '#lvmHd2Dlg{position:fixed;inset:0;z-index:99999;background:rgba(0,0,0,.6);display:flex;align-items:center;justify-content:center}#lvmHd2Dlg .hd2Box{position:relative;display:flex;flex-direction:column;width:min(480px,92vw);max-height:80vh;box-sizing:border-box;padding:6px;background:#10141d;border:1px solid rgba(255,255,255,.12);border-radius:10px}' +
      '#lvmHd2Dlg .hd2X{position:absolute;top:8px;right:12px;z-index:2;cursor:pointer;color:#9aa3b6;font-size:16px}#lvmHd2Dlg .hd2X:hover{color:#fff}#lvmHd2Dlg .hd2Box{overflow-y:auto}#lvmHd2Dlg .ip2Offer .ip2X{display:none}#lvmHd2Dlg .ip2Offer{margin-bottom:8px}#lvmHd2Dlg .ip2DescC{flex:none;margin:0}#lvmHd2Dlg .ip2DescBd{max-height:none;overflow:visible;min-height:0}' +
      '#lvmRoot #lvmHd2Dlg .ip2DescC{flex:none!important;min-height:auto!important;height:auto!important;overflow:visible!important}#lvmRoot #lvmHd2Dlg .ip2DescBd{flex:none!important;min-height:auto!important;max-height:none!important;overflow:visible!important}#lvmRoot #lvmHd2Dlg .ip2DescFt{position:static}' +
      '#lvmRoot .hd2 .lvdKpis{flex-wrap:wrap;justify-content:flex-end;max-width:100%}#lvmRoot .hd2 .lvdKpi{min-width:92px;padding:6px 10px}' +
      '@media (max-width:900px){#lvmRoot[data-mob] .hd2 .lvdKpis{margin-left:0;justify-content:flex-start;width:100%}}' +
      // เดสก์ท็อป: ทั้งหน้าไม่เลื่อน — เลื่อนเฉพาะกล่องคำอธิบาย (ขวา) กับรายการร้าน/ราคา (ล่าง) ; จอแคบ/มือถือใช้แบบเดิม (เลื่อนทั้งหน้า)
      '@media (min-width:901px){' +
      '#lvmRoot .hd2 .ip2{overflow-y:auto;overflow-x:hidden;padding-right:0}' +
      '#lvmRoot .hd2 .ip2Top{flex:1 0 auto;min-height:0;grid-template-rows:minmax(420px,1fr) auto;align-items:stretch}' +
      '#lvmRoot .hd2 .ip2Chart{min-height:0}#lvmRoot .hd2 .ip2Chart .lvdHist{flex:1 1 auto;height:auto;min-height:400px}#lvmRoot .hd2 .ip2Chart .lvdChart{min-height:260px}' +
      '#lvmRoot .hd2 .ip2Side{position:static;align-self:stretch;min-height:0;overflow:hidden}' +
      '#lvmRoot .hd2 .ip2DescC{flex:1 1 auto;min-height:0}#lvmRoot .hd2 .ip2DescBd{flex:1 1 auto;max-height:none;min-height:0}' +
      '#lvmRoot .hd2 .ip2ShopsC{min-height:0;overflow-y:auto}#lvmRoot .hd2 .ip2ShopsC .ip2Hd{position:sticky;top:-14px;z-index:2;background:#10141d;padding:14px 0 8px;margin:-14px 0 4px}' +
      '}';
    document.head.appendChild(st);
  })();
  // จำหน้าที่เปิดอยู่ข้ามการรีโหลดสคริปต์ (/lm rs, auto-reload) : เก็บไว้ที่ window.__lvmNav ของหน้า CEF เดิม (หน้าไม่ถูกโหลดใหม่ตอนสคริปต์รีโหลด)
  // เข้าเกมใหม่/เชื่อมต่อใหม่ = CEF สร้างหน้าใหม่ window ว่าง = ไม่จำ ; ไม่เขียน localStorage ; เก่ากว่า 10 นาที = ไม่ใช้ ; ไม่เก็บอะไรนอกจากสถานะหน้าจอ (ไม่มีข้อมูลผู้เล่น)
  var NAV0 = window.__lvmNav || null, NAV_TTL = 600000;
  function navSave() {
    if (NAV0) return;   // ยังไม่ได้คืนค่า = ห้ามเขียนทับค่าเดิม
    try {
      window.__lvmNav = { at: Date.now(), tab: S.tab, sort: S.sort || '', page: S.page || 0, q: S.query || '', ibT: S.ibT || '', ibS: S.ibS || 0, mode: S.mode,
        base: S.detail ? String(S.detail.base) : '', lv: S.detail ? S.lv || '' : '', t2: S.detail ? IP2.tab || '' : '', side: S.detail ? IP.side || '' : '' };
    } catch (e) {}
  }
  function navApply() {   // เรียกตอนเปิดแผง (LVM.show) : คืนแท็บ/การเรียง/หน้า/ค้นหา/ตัวกรอง ; หน้าไอเทมรอแถวมาก่อน (navRows)
    var n = NAV0; NAV0 = null;
    if (!n || Date.now() - n.at > NAV_TTL) return;
    try {
      if (n.q) { S.query = String(n.q); var si = document.getElementById('lvmSearch'); if (si) si.value = S.query; }
      if (/^(shops|new|name)$/.test(n.sort)) S.sort = n.sort;
      S.ibT = n.ibT || ''; S.ibS = +n.ibS || 0; S.page = +n.page || 0;
      if (n.tab === 'market' || n.base) { setTab('market'); paintList(); }
      if (n.base) S.navDet = { n: n, until: Date.now() + 25000 };
      navRows();
    } catch (e) { try { console.error('nav', e); } catch (e2) {} }
  }
  function navRows() {   // แถวมาแล้ว = เปิดหน้าไอเทมที่ค้างไว้ (รอได้ 25 วินาที)
    var nd = S.navDet; if (!nd || S.detail) return;
    if (Date.now() > nd.until) { S.navDet = null; return; }
    var hit = null; for (var i = 0; i < S.rows.length; i++) if (String(S.rows[i].base) === nd.n.base && !S.rows[i].ph) { hit = S.rows[i]; break; }
    if (!hit) return;
    S.navDet = null;
    try {
      openDetail(vidOf(hit));
      if (S.detail) { if (nd.n.mode) S.mode = nd.n.mode; if (nd.n.lv) S.lv = nd.n.lv; if (nd.n.t2) IP2.tab = nd.n.t2; if (nd.n.side) IP.side = nd.n.side; paintDetail(); }
    } catch (e) {}
  }
  var paintList_nv = paintList, paintDetail_nv = paintDetail, setTab_nv = setTab, openDetail_nv = openDetail, closeDetail_nv = closeDetail;
  paintList = function () { var r = paintList_nv.apply(this, arguments); navSave(); return r; };
  paintDetail = function () { var r = paintDetail_nv.apply(this, arguments); navSave(); return r; };
  setTab = function (t) { var r = setTab_nv.apply(this, arguments); navSave(); return r; };
  openDetail = function () { var r = openDetail_nv.apply(this, arguments); navSave(); return r; };
  closeDetail = function () { var r = closeDetail_nv.apply(this, arguments); navSave(); return r; };
  // การ์ดไอเทมในรายการมาร์เก็ต : "อัปเดตล่าสุด X นาทีก่อน" = เวลาล่าสุดของร้านที่มีไอเทมนั้น (max ของฝั่งขาย/รับซื้อ) ; เก่ากว่า 30 นาที = จาง (ตามกติกา STALE)
  T.th.cu_upd = 'อัปเดตล่าสุด'; T.ru.cu_upd = 'Обновлено'; T.en.cu_upd = 'Updated';
  var card_cu = card;
  card = function (r) {
    var h = card_cu(r);
    if (!r || r.gone) return h;
    var t = Math.max(+r.st || 0, +r.bt || 0); if (!t) return h;
    return h.replace('<span class="lvqMore">', '<span class="lvqUp' + (isStale(t) ? ' old' : '') + '">' + esc(tr('cu_upd')) + ' ' + esc(ago(t)) + '</span><span class="lvqMore">');
  };
  (function () {
    var st = document.createElement('style'); st.id = 'lvmCuStyle';
    st.textContent = '#lvmRoot .lvqUp{font-size:10.5px;color:#7d879b;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;min-width:0}#lvmRoot .lvqUp.old{opacity:.5}#lvmRoot .lvqF .lvqMore{flex:none}';
    document.head.appendChild(st);
  })();
  window.LVM = {
    __v: 1,
    show: function (lang) { S.shownAt = Date.now(); if (lang && T[lang]) S.lang = lang; S.tab = 'home'; S.detail = null; S.detailData = null; S.hist = null; mount();
      navApply(); // 
    },
    hide: hide,
    lang: function (c) { if (T[c]) { S.lang = c; render(); } },
    profile: function (js) {   // โปรไฟล์เดิมซ้ำ = ไม่วาดทั้งหน้าใหม่ (กันกะพริบ)
      if (js === S.profileJs && document.getElementById('lvmSrv')) return;
      S.profileJs = js; try { S.profile = JSON.parse(js); } catch (e) {}
      render();
    },
    loginError: function (k) {
      S.oauthBusy = false;
      var e = document.getElementById('lvmErr'); if (e) e.textContent = k ? tr(k) : '';
      var g = document.getElementById('lvmGo'); if (g) g.textContent = tr('connect');
      var d = document.getElementById('lvmDiscord');
      if (d) { d.classList.remove('busy'); d.innerHTML = discordSvg('#fff') + '<span>' + esc(tr('login_h')) + '</span>'; }
    },
    loginWait: function (k) {   // ข้อความระหว่างรอ (เช่น รอเข้าเซิร์ฟ) โดยไม่รีเซ็ตปุ่ม = spinner ยังหมุนอยู่
      var e = document.getElementById('lvmErr'); if (e) e.textContent = k ? tr(k) : '';
    },
    server: function (js) {
      var g0 = S.srv && +S.srv.gate;
      try { S.srv = JSON.parse(js); } catch (e) {}
      if (S.srv && S.srv.now) S.skew = S.srv.now - Date.now() / 1000;   // นาฬิกาเกม vs หน้าเว็บ
      paintSrv(); paintSrvMenu();
      if (g0 !== (S.srv && +S.srv.gate)) paintHome();
    },
    // ผลการดึงกองกลาง: { s: 'run' | 'ok' | 'err', n }
    pull: function (js) {
      var o = {}; try { o = JSON.parse(js) || {}; } catch (e) {}
      var first = !!(S.pull && S.pull.first) || !!(S.srv && +S.srv.gate);
      S.pull = { s: String(o.s || ''), n: +o.n || 0, first: first };
      if (S.pull.s === 'ok' && first) {   // โชว์ "ได้ N ร้าน" ครู่หนึ่ง แล้วเข้าหน้าแรกปกติ
        var me = S.pull; me.until = Date.now() + 1900;
        setTimeout(function () { if (S.pull === me) { me.first = false; paintHome(); } }, 1950);
      }
      paintHome(); paintSrv(true);
    },
    errn: function (o) { if (!ERRDOT_ON) return; S.errn = o || null; paintErrDot(); paintSrv(true); },
    rst: function (o) { S.rst = o && o.at > 0 ? o : null; paintRst(); },
    status: function (t) { S.status = t || ''; var s = document.getElementById('lvmStat'); if (s) s.textContent = S.status; },
    chunk: function (s) { S.buf += s; },
    recv: function () { var a; try { a = JSON.parse(S.buf) || []; } catch (e) { a = []; } S.buf = ''; S.rows = mergeRows(a); relinkDetail(); paintList(); paintHome();
      navRows(); // 
    },
    // ค่าจากเซิร์ฟเวอร์: ที่อยู่รูป (img.item / img.server) + แก้หมวดรายชิ้น (cat) — เปลี่ยนจริงค่อยวาดใหม่
    newver: function (js) { try { S.newVer = JSON.parse(js); } catch (e) { S.newVer = null; } syncNewDot(); var a = document.getElementById('lvmAcc'); if (a && a.classList.contains('open')) paintMenu(); },
    upd: function (js) { try { S.upd = JSON.parse(js); } catch (e) { S.upd = null; } var a = document.getElementById('lvmAcc'); if (a && a.classList.contains('open')) paintMenu(); paintUpd(); },
    __closeMenu: function () { toggleMenu(false); srvMenu(false); if (NOTIF_ON) toggleBell(false); },
    srvList: function (js) { var a; try { a = JSON.parse(js); } catch (e) { a = []; } S.srvList = Object.prototype.toString.call(a) === '[object Array]' ? a : []; paintSrvMenu(); },
    cfg: function (js) {
      var c; try { c = JSON.parse(js) || {}; } catch (e) { return; }
      if (c.devupd && c.devupd.at && (!S.devupd || S.devupd.at !== c.devupd.at)) { S.devupd = { at: +c.devupd.at }; try { paintBell(); } catch (ed) {} }   // รุ่น dev: ประกาศการอัปเดตตัวเอง
      var img = c.img || {}, ch = false, ov = {}, k;
      if (c.latest && String(c.latest) !== S.latest) {   // เวอร์ชันล่าสุดเปลี่ยน -> รีเฟรชเมนูสดถ้าเปิดอยู่
        S.latest = String(c.latest); syncNewDot();
        var am = document.getElementById('lvmAcc'); if (am && am.classList.contains('open')) paintMenu();
      }
      if (c.updreq && typeof c.updreq === 'object' && /^[\d.?]+$/.test(String(c.updreq.min))) { S.updReq = { min: String(c.updreq.min), deadline: +c.updreq.deadline || 0, ub: +c.updreq.ub || 0, rb: +c.updreq.rb || 0, links: c.updreq.links || [] }; mvShow(); }   // บังคับอัปเดต
      if (NOTIF_ON && Object.prototype.toString.call(c.notices) === '[object Array]') { S.notices = c.notices; paintBell(); }   // ประกาศจากบอท Discord
      if (Object.prototype.toString.call(c.clog) === '[object Array]') { S.changelog = c.clog; if (S.clog || S.inboxOpen) paintUpd(); if (INBOX_CLOG && OUTSIDE_CLOSE) { try { paintBell(); } catch (eb) {} } }   // ข้อมูลประวัติมาแล้ว: นับประกาศซ้ำใหม่ (เลขกระดิ่ง)   // ประวัติเวอร์ชัน
      if (/^https:\/\//.test(img.item || '') && img.item !== ICON) { ICON = img.item; ch = true; }
      if (/^https:\/\//.test(img.server || '') && img.server !== SRVICO) { SRVICO = img.server; ch = true; }
      for (k in (c.cat || {})) for (var ci = 0; ci < CATS.length; ci++) if (CATS[ci].id === c.cat[k]) ov[k] = c.cat[k];
      if (JSON.stringify(ov) !== JSON.stringify(S.catOv)) { S.catOv = ov; ch = true; }
      if (!ch) return;
      var l = document.getElementById('lvmList'); if (l) { l.__cs = null; l.__h = null; }
      paintList(); paintHome(); paintSrv(true);
    },
    rows: function (js) { var a; try { a = JSON.parse(js) || []; } catch (e) { a = []; } S.rows = mergeRows(a); relinkDetail(); paintList(); paintHome();
      navRows(); // 
    },
    hist: function (js) {   // ประวัติราคารายวันจาก server (/history)
      var d = null; try { d = JSON.parse(js); } catch (e) {}
      if (!d || !S.detail || String(d.vid) !== vidOf(S.detail)) return;
      var isArr = function (a) { return Object.prototype.toString.call(a) === '[object Array]'; };
      var lv = {};
      if (d.levels && typeof d.levels === 'object') for (var k in d.levels) if (isArr(d.levels[k])) lv[k] = d.levels[k];
      if (!lv[String(d.vid)] && isArr(d.days)) lv[String(d.vid)] = d.days;   // server รุ่นเก่า (ไม่มี levels)
      var hr = {};
      if (d.hours && typeof d.hours === 'object') for (var hk in d.hours) if (isArr(d.hours[hk])) hr[hk] = d.hours[hk];
      S.hist = { base: String(d.vid), levels: lv, hours: hr };
      S.info = S.info || {};
      if (d.info && isArr(d.info.lines)) S.info[String(d.info.vid)] = d.info;
      if (isArr(d.infos)) for (var j = 0; j < d.infos.length; j++) if (d.infos[j] && isArr(d.infos[j].lines)) S.info[String(d.infos[j].vid)] = d.infos[j];
      paintDetail();
    },
    ib: function (js) { var d; try { d = JSON.parse(js); } catch (e) { return; } if (!d || !d.i || !d.eff || !d.sets) return; IB.d = d; ibCats(); ibApply(); },   // 
    ibfont: function (js) { var o; try { o = JSON.parse(js); } catch (e) { return; } if (!o || !IBF_OWN[o.k]) return; var k = o.k; try { var ff = new FontFace(IBF_OWN[k], 'url(data:font/ttf;base64,' + o.b64 + ')'); ff.load().then(function () { document.fonts.add(ff); ibFontDone(k, IBF_OWN[k]); }, function () { ibFontDone(k, ''); }); } catch (e2) { ibFontDone(k, ''); } },   // 
    ibfx: function (js) { var o; try { o = JSON.parse(js); } catch (e) { return; } if (!o || !/^[\w-]+\.\w+$/.test(o.n || '') || String(o.u).indexOf('data:image/') !== 0) return; IB.fx[o.n] = o.u; var im = document.querySelectorAll('img.lvIbFx'); for (var i = 0; i < im.length; i++) if (im[i].getAttribute('data-n') === o.n) { im[i].setAttribute('data-t', '1'); im[i].src = o.u; im[i].style.display = ''; } },   // 
    candles: function (js) { var o; try { o = JSON.parse(js); } catch (e) { return; } if (!o || !o.q) return; var key = String(o.q); IP.cd[key] = (o.r && o.r.ok) ? { r: o.r, at: Date.now() } : { fail: 1, at: Date.now() }; if (document.getElementById('lvdChart')) { try { drawChart(); } catch (e2) {} } },   // 
    reportData: function (txt) { var b = document.getElementById('lvmRpBody'); if (b) b.value = String(txt); },  
    reportResult: function (js) { var o; try { o = JSON.parse(js); } catch (e) { return; } var r = document.getElementById('lvmRpRes'); if (r) { r.style.color = o.ok ? '#2fd18b' : '#ff6b6b'; r.textContent = o.ok ? (tr('rp_sent') + ': ' + o.id) : (tr('rp_fail') + ': ' + (o.err || '')); } if (!o.ok) { var sb = document.querySelector('#lvmRp [data-rp="send"]'); if (sb) { sb.removeAttribute('data-done'); sb.style.opacity = ''; } } },  
    gameavgAll: function (js) { var a; try { a = JSON.parse(js); } catch (e) { return; } if (!a || !a.length) return; GA_ALL = a; for (var i = 0; i < a.length; i++) if (!GA[a[i].i]) GA[a[i].i] = { v: +a[i].v, t: +a[i].t || 0 }; try { paintList(); } catch (e2) {} },   // 
    gameavg: function (js) { var o; try { o = JSON.parse(js); } catch (e) { return; } if (!o || !o.id || !(+o.v > 0)) return; GA[String(o.id)] = { v: +o.v, t: +o.t || 0 }; if (document.getElementById('lvdChart')) { try { paintDetail(); } catch (e2) {} } },   // 
    ibstar: function (img) { var q = img.parentNode.querySelector('.lvIbS'); if (q) q.style.display = 'none'; },   // 
    ibfxErr: function (img) { var n = img.getAttribute('data-n'), u = String(img.src), b = IB.bad[n] = IB.bad[n] || {}; if (u.indexOf('file:') === 0) b.f = 1; else if (u.indexOf('https:') === 0) b.c = 1; else IB.fx[n] = 0; var nx = IB.fx[n] === 0 ? '' : ibFxSrc(n); if (nx) { img.src = nx; return; } img.style.display = 'none'; if (IB.fx[n] !== 0 && !IB.fxAsk[n]) { IB.fxAsk[n] = 1; send('lvm|ibfx:' + n); setTimeout(function () { if (typeof IB.fx[n] !== 'string') IB.fx[n] = 0; }, 5000); } },   // 
    item: function (js) {   // รายการร้านของไอเทมที่เปิดอยู่ (ตอบกลับจาก lvm|item:<vid>)
      var d = null; try { d = JSON.parse(js); } catch (e) {}
      if (!d || !S.detail || String(d.vid) !== vidOf(S.detail)) return;
      // Lua encodeJson ตารางว่าง = {} ไม่ใช่ [] -> บังคับเป็น array
      d.vid = String(d.vid);
      d.sell = Object.prototype.toString.call(d.sell) === '[object Array]' ? d.sell : [];
      d.buy = Object.prototype.toString.call(d.buy) === '[object Array]' ? d.buy : [];
      S.detailData = d; paintDetail();
    },
    info: function (js) {   // ข้อมูลไอเทม {vid, lines:[...], count}: ทีละชิ้นหรือเป็น {vid:{...}} ทั้งชุด
      var d = null; try { d = JSON.parse(js); } catch (e) {}
      if (!d) return;
      S.info = S.info || {};
      if (d.lines) S.info[String(d.vid)] = d; else for (var k in d) if (d[k] && d[k].lines) S.info[k] = d[k];
      if (S.detail) paintDetail();
    }
  };
})();
