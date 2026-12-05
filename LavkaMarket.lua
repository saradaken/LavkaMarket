--[[
    LavkaMarket.lua  -  own market tracker for Arizona RP / SA-MP  (CEF UI)
    - collects shop data itself from the CEF packets the game sends when you open a stall (no LavkaPrices needed)
    - never calls the arz.market API  ->  cannot be blocked by it
    - UI is a real web page injected into the game (LavkaMarket/web/app.js): Discord login + prices + icons, 3 langs
    - shares MARKET DATA ONLY (price / count / shop name / server / time). never tokens / registry / personal data.
    files (moonloader folder):
      LavkaMarket.lua                 <- the script (MoonLoader loads it from here)
      LavkaMarket/                    <- everything else of ours lives in this one folder
        settings.ini  market_db.json  web/app.js  web/items.json  logs/*.log
    commands:  /lm        open / close the market window
               /lm key <code> | url <url> | share on|off | lang th|ru|en | sync | reload
]]

script_name('LavkaMarket')
script_author('LavkaMarket')
script_version('0.5.12')

local okEffil, effil = pcall(require, 'effil')
local okFFI, ffi     = pcall(require, 'ffi')

-- ===== มือถือ (Android: NeoMLoader) : ตรวจจับ + ทำให้พาสแบบ Windows (\) ใช้ได้ =====
-- MOB = nil บน PC ; บนมือถือเป็นตาราง (ฟังก์ชันส่งต่อหน้าเว็บอยู่ในบล็อกมือถือด้านล่าง)
local MOB = nil
do
    local okWd, wd0 = pcall(getWorkingDirectory)
    if okWd and type(wd0) == 'string' and wd0:find('/Android/media/', 1, true) then
        MOB = {}
        local function fx(p) if type(p) == 'string' then return (p:gsub('\\', '/')) end return p end
        local o_open, o_rename, o_remove = io.open, os.rename, os.remove
        io.open = function(p, m) return o_open(fx(p), m) end
        os.rename = function(a, b) return o_rename(fx(a), fx(b)) end
        os.remove = function(p) return o_remove(fx(p)) end
        for _, n in ipairs({ 'doesFileExist', 'doesDirectoryExist', 'createDirectory' }) do
            local f = rawget(_G, n)
            if f then _G[n] = function(p, ...) return f(fx(p), ...) end end
        end
    end
end

local DISCORD_INVITE = 'https://arz.lavkamarket.shop/discord'    -- ลิงก์ถาวรของเรา: เซิร์ฟเวอร์ส่งต่อไปลิงก์เชิญจริง (เปลี่ยนที่ server/discord_invite.json ไม่ต้องปล่อยสคริปต์ใหม่)
-- url เซิร์ฟเวอร์กองกลาง: ใส่ตรงนี้ทีเดียว คนที่รับสคริปต์ไปจะต่อได้เลยไม่ต้องพิมพ์ /lm url
-- เช่น quick tunnel = 'https://xxxx.trycloudflare.com' (เปลี่ยนทุกครั้ง)  หรือโดเมนตัวเอง = 'https://api.yourdomain.xyz' (คงที่)
local DEFAULT_URL = 'https://arz.lavkamarket.shop'
local GH_RAW = 'https://raw.githubusercontent.com/saradaken/LavkaMarket/main/dist'   -- อัปเดตหลักผ่าน GitHub (ไฟล์เดียว) · ถ้าโหลดไม่ได้ค่อยใช้เซิร์ฟกองกลางเป็นสำรอง
local function openUrl(u)
    if MOB and MOB.openLink then pcall(MOB.openLink, u); return end --@@MOB@@
    if okFFI then
        pcall(function()
            pcall(ffi.cdef, 'int ShellExecuteA(void*, const char*, const char*, const char*, const char*, int);')
            ffi.load('shell32').ShellExecuteA(nil, 'open', u, nil, nil, 1)
        end)
    else
        pcall(os.execute, 'explorer "' .. u .. '"')
    end
end

-- ล็อกอิน Discord บน PC แบบเดียวกับมือถือ: เปิดแอป Discord ก่อนด้วย discord://action/oauth2/authorize?... ;
-- ShellExecute คืน <=32 เมื่อไม่มีแอปรับโปรโตคอล -> fallback เบราว์เซอร์ทันที (คืนค่า >32 = ระบบรับคำสั่งแล้ว แต่ยืนยันไม่ได้ว่าแอปเปิดจริง จึงมีปุ่ม "เปิดในเบราว์เซอร์แทน" ในหน้าล็อกอิน)
function LVM_openAuth(u)
    u = tostring(u or '')
    LVM_oauthWeb = u
    if MOB and MOB.openLink then openUrl(u); return 'mob' end
    local q = u:match('^https://discord%.com/oauth2/authorize(%?.*)$')
    if q and okFFI then
        local okc, r = pcall(function()
            pcall(ffi.cdef, 'int ShellExecuteA(void*, const char*, const char*, const char*, const char*, int);')
            return ffi.load('shell32').ShellExecuteA(nil, 'open', 'discord://action/oauth2/authorize' .. q, nil, nil, 1)
        end)
        if okc and tonumber(r) and tonumber(r) > 32 then return 'app' end
        LVM_loginLog('discord app not opened (shell=' .. tostring(r) .. ') -> browser')
    end
    openUrl(u); return 'web'
end
-- ปุ่ม "เปิดในเบราว์เซอร์แทน": เปิดลิงก์ https ตรง ๆ (ข้ามแอป)
function LVM_openWeb()
    local u = tostring(LVM_oauthWeb or ''); if u == '' then return end
    if MOB and MOB.openLink then
        pcall(function() if rawget(_G, 'openLink') then _G.openLink(u) else pcall(ffi.cdef, 'void _Z12AND_OpenLinkPKc(const char* link);'); ffi.C._Z12AND_OpenLinkPKc(u) end end)
        return
    end
    if okFFI then pcall(function() ffi.load('shell32').ShellExecuteA(nil, 'open', u, nil, nil, 1) end) else pcall(os.execute, 'explorer "' .. u .. '"') end
end

local DIR   = getWorkingDirectory()
-- ไฟล์ทั้งหมดของเราอยู่ในโฟลเดอร์เดียว: moonloader\LavkaMarket\ (สคริปต์ .lua ต้องอยู่ที่ moonloader เอง)
local BASE  = DIR .. '\\LavkaMarket'
local ITEMS = DIR .. '\\config\\lavka_items.json'   -- (สำรอง อ่านอย่างเดียว) ตารางไอเทมของ LavkaPrices ถ้ามี
local MKDBF = BASE .. '\\market_db.json'
local RES   = BASE .. '\\web\\app.js'
local ITEMS_RES = BASE .. '\\web\\items.json'
local INIF  = BASE .. '\\settings.ini'
local LOGD  = BASE .. '\\logs'

local function fileExists(p) local f = io.open(p, 'rb'); if f then f:close(); return true end; return false end
local function mkdir(p)
    if doesDirectoryExist and doesDirectoryExist(p) then return end
    if createDirectory then pcall(createDirectory, p) else os.execute('mkdir "' .. p .. '" 2>nul') end
end
local function copyFile(a, b)
    local fi = io.open(a, 'rb'); if not fi then return false end
    local data = fi:read('*a'); fi:close()
    local fo = io.open(b, 'wb'); if not fo then return false end
    fo:write(data); fo:close(); return true
end
-- ย้ายไฟล์รุ่นเก่า (config\ / resource\lavkamarket\) เข้าโฟลเดอร์ใหม่ครั้งเดียว
local function migrateOld()
    mkdir(BASE); mkdir(BASE .. '\\web'); mkdir(LOGD)
    local moves = {
        { DIR .. '\\config\\lavka_market.ini', INIF },
        { DIR .. '\\config\\lavka_market_db.json', MKDBF },
        { DIR .. '\\config\\lavka_market_own.log', LOGD .. '\\own.log' },
        { DIR .. '\\config\\lavka_market_dlg.log', LOGD .. '\\dlg.log' },
        { DIR .. '\\config\\lavkamarket_infodiag.txt', LOGD .. '\\infodiag.txt' },
        { DIR .. '\\resource\\lavkamarket\\app.js', RES },
        { DIR .. '\\resource\\lavkamarket\\items.json', ITEMS_RES },
    }
    for _, m in ipairs(moves) do
        if fileExists(m[1]) then
            if not fileExists(m[2]) then
                if not os.rename(m[1], m[2]) and copyFile(m[1], m[2]) then os.remove(m[1]) end
            elseif m[1]:find('\\resource\\lavkamarket\\', 1, true) then
                os.remove(m[1])   -- มีของใหม่ในโฟลเดอร์เราแล้ว: ลบของเก่าทิ้ง
            end
        end
    end
end
pcall(migrateOld)
-- ความเป็นส่วนตัว (0.5.9): own.log/dlg.log รุ่นก่อนเคยบันทึกข้อความที่พิมพ์ในกล่องตั้งราคา/ไดอะล็อก -> ลบไฟล์เก่าครั้งเดียว (4 ไฟล์ตามชื่อ ไม่ใช้ wildcard) ;
-- ธง MKDB.ownlog_purged กันลบซ้ำ ; own.log ใหม่หลังจากนี้ยังถูกเขียนต่อตามปกติ (เฉพาะ QTY/BUYORDER/CANCEL ที่ไม่มีข้อความที่ผู้เล่นพิมพ์)
function LVM_ownLogPurge()
    if type(MKDB) ~= 'table' or MKDB.ownlog_purged then return end
    for _, f in ipairs({ LOGD .. '\\own.log', LOGD .. '\\dlg.log', DIR .. '\\config\\lavka_market_own.log', DIR .. '\\config\\lavka_market_dlg.log' }) do
        pcall(os.remove, f)
    end
    MKDB.ownlog_purged = os.time(); dbDirty = true
end

-- แจกไฟล์เดียว: ตัว release ฝังไฟล์หน้าเว็บไว้ในสคริปต์ (publish.py เติมแทนบรรทัด EMBED ข้างล่าง)
-- เปิดครั้งแรก/เปลี่ยนรุ่น -> เขียนออกไปที่ LavkaMarket\web\ ; ตัวพัฒนา (EMBED = nil) ข้ามไป ใช้ไฟล์ที่มีอยู่
local EMBED = nil --@@EMBED@@
local function extractEmbed()
    if type(EMBED) ~= 'table' or type(EMBED.files) ~= 'table' then return end
    local sf = BASE .. '\\web\\.stamp'
    local f = io.open(sf, 'rb'); local cur = f and f:read('*a') or ''; if f then f:close() end
    if cur == EMBED.stamp and fileExists(RES) then return end
    mkdir(BASE); mkdir(BASE .. '\\web')
    for name, data in pairs(EMBED.files) do
        if tostring(name):match('^[%w_%-]+%.%w+$') then
            local p = BASE .. '\\web\\' .. name
            local fo = io.open(p .. '.new', 'wb')
            if fo then fo:write(data); fo:close(); os.remove(p); os.rename(p .. '.new', p) end
        end
    end
    local fo = io.open(sf, 'wb'); if fo then fo:write(EMBED.stamp); fo:close() end
end
pcall(extractEmbed)
local STATIC = (type(EMBED) == 'table' and EMBED.static == true)   -- เวอร์ชัน static (blast.hk): ไม่มีตัวอัปเดตในตัว + ฝัง items.json ครบ
local CLOG = (type(EMBED) == 'table') and EMBED.clog or nil        -- changelog ฝังในตัว (static) -> หน้าประวัติใช้ได้ออฟไลน์
local BUILD_STAMP = (type(EMBED) == 'table') and EMBED.stamp or nil   -- รหัสรุ่นที่ build (เช่น 0.5.5-695805fc / 0.5.5-dev-...) ไว้รายงานเวอร์ชัน
EMBED = nil   -- ไม่ต้องถือข้อมูล ~1 MB ไว้ในหน่วยความจำ

-- ไฟล์ตั้งค่า ini แบบง่าย (มีแค่หมวด [main]) - ไม่พึ่ง inicfg เพราะ inicfg บังคับอยู่ใน moonloader\config
local function iniLoad(path, def)
    local t = {}
    for sec, kv in pairs(def) do t[sec] = {}; for k, v in pairs(kv) do t[sec][k] = v end end
    local f = io.open(path, 'r'); if not f then return t end
    local sec
    for line in f:lines() do
        line = line:gsub('\r', '')
        local sn = line:match('^%s*%[([^%]]+)%]%s*$')
        if sn then sec = sn; t[sec] = t[sec] or {}
        elseif sec then
            local k, v = line:match('^%s*([^=;#%s][^=]-)%s*=%s*(.-)%s*$')
            if k then local n = tonumber(v); t[sec][k] = (n and tostring(n) == v) and n or v end
        end
    end
    f:close(); return t
end
local function iniSave(t, path)
    local f = io.open(path, 'w'); if not f then return false end
    for sec, kv in pairs(t) do
        f:write('[', sec, ']\n')
        for k, v in pairs(kv) do f:write(k, '=', tostring(v), '\n') end
    end
    f:close(); return true
end
local BUY_T, SELL_T = 28, 13

-- ===== config / state =====
local cfg = iniLoad(INIF, { main = { code = '', url = '', share = 0, lang = 'en' } })
local function saveCfg() pcall(iniSave, cfg, INIF) end
-- ติดตั้งใหม่: ยังไม่ดึงข้อมูลกองกลางเอง จนกว่าผู้ใช้กด "เริ่มดึงข้อมูล" ในหน้าแรก
-- (ผู้ใช้เดิมที่ล็อกอินอยู่แล้ว = ถือว่ากดแล้ว ไม่ต้องเห็นหน้านี้)
if cfg.main.pulled == nil then cfg.main.pulled = (tostring(cfg.main.code or '') ~= '') and 1 or 0 end
local function pullOk() return tonumber(cfg.main.pulled) == 1 end
-- แชร์ข้อมูลตลาดเปิดเป็นค่าเริ่มต้น (หน้าล็อกอินแจ้งแล้วว่าเชื่อมต่อ = ยินยอมแชร์เฉพาะข้อมูลตลาด)
-- เว้นแต่ผู้ใช้สั่งปิดเองด้วย /lm share off (shareSet=1 = ผู้ใช้เลือกเองแล้ว ไม่ทับ)
if tostring(cfg.main.shareSet or '') ~= '1' then cfg.main.share = 1 end
local lang = ({ th = 1, ru = 1, en = 1 })[tostring(cfg.main.lang)] and tostring(cfg.main.lang) or 'en'   -- default สากล: ติดตั้งใหม่ = อังกฤษ (ผู้ใช้สลับภาษาได้)

local ITEMNAME = {}
local MKDB     = { shops = {} }
local POOL     = {}
local MARKET   = {}
local dbDirty, uiDirty = false, false
local pending  = nil
local lastUp   = {}   -- ส่งขึ้น pool ล่าสุดเมื่อไร แยกตามเซิร์ฟ
local curSrv   = nil  -- เซิร์ฟที่เห็นล่าสุด (เปลี่ยน = ล้าง POOL)
local openShop = nil  -- ร้านที่เพิ่งเปิด {name, t}
local ownOpenAt = nil -- เวลาที่เปิดหน้าจัดการแผงตัวเองล่าสุด (os.clock)
local lastAnon = nil  -- รายการที่มาโดยยังไม่มีหัวหน้าต่าง (แผงตัวเองส่งรายการมาก่อนหัว)
local ownNote = nil   -- ฟังก์ชันจดบันทึกแผงตัวเอง (ตั้งค่าตอนโหลด samp.events)
local ownMode = 'sell' -- กำลังตั้งขาย / ตั้งรับซื้อ (ดูจากเมนูแผงที่เลือก)
local click    = nil  -- ช่องที่เพิ่งคลิกในร้าน {slot, type, t} (จาก clickOnBlock)
local shopLevels      -- นิยามด้านล่าง
local panelOpen = false
local profile   = { connected = (tostring(cfg.main.code or '') ~= '') }

-- ===== chat i18n (หน้าเว็บมี i18n ของตัวเองใน app.js) =====
local CL = {
    th = { ready = 'พร้อม - /lm เปิดหน้าตลาด · เดินเปิดดูร้านเพื่อเก็บข้อมูล', keysaved = 'บันทึกรหัสแล้ว',
           urlset = 'ตั้ง url กองกลาง: %s', shareset = 'แชร์ข้อมูล: %s', langset = 'ภาษา: %s', on = 'เปิด', off = 'ปิด',
           updnone = 'ใช้เวอร์ชันล่าสุดอยู่แล้ว', upd_static = 'เวอร์ชันนี้อัปเดตผ่าน Discord/GitHub (ไม่มีตัวอัปเดตในตัว)',
           upddone = 'อัปเดตเป็นเวอร์ชัน %s แล้ว กำลังโหลดสคริปต์ใหม่...', upderr = 'อัปเดตไม่สำเร็จ (%s) ลองใหม่อีกครั้ง',
           reload = 'โหลดใหม่: %d ไอเทม', nores = 'ไม่พบไฟล์ LavkaMarket/web/app.js',
           arznew = 'มีเวอร์ชันใหม่ %s ดาวน์โหลดที่ %s',
           dup_self = 'พบ LavkaMarket ซ้ำสองไฟล์ -> ปิดไฟล์นี้ (%s) แล้ว (ใช้อีกไฟล์ที่ใหม่กว่า) ลบไฟล์นี้ออกจากโฟลเดอร์ moonloader ได้เลย',
           dup_other = 'พบ LavkaMarket ซ้ำสองไฟล์ -> ปิดสำเนาเก่า (%s) แล้ว ลบไฟล์นั้นออกจากโฟลเดอร์ moonloader ได้เลย',
           mark_set = 'ทำเครื่องหมายแผง %s บนแผนที่/เรดาร์แล้ว (วงสีฟ้า) เดินไปจนใกล้ เครื่องหมายจะหายเอง',
           mark_arrived = 'ถึงแผง №%s แล้ว', mark_other = 'ตลาดนี้เป็นของอีกเซิร์ฟเวอร์ ไปจากที่คุณอยู่ไม่ได้',
           mark_find = 'ยังไม่รู้ตำแหน่งแผง №%s จึงให้เกมตั้งจุดให้ (/findilavka)' },
    ru = { ready = 'Готово - /lm открыть рынок · открывайте лавки для сбора', keysaved = 'Код сохранён',
           urlset = 'Сервер пула: %s', shareset = 'Поделиться: %s', langset = 'Язык: %s', on = 'вкл', off = 'выкл',
           updnone = 'У вас последняя версия', upd_static = 'Эта версия обновляется через Discord/GitHub (без встроенного апдейтера)',
           upddone = 'Обновлено до версии %s, перезагрузка скрипта...', upderr = 'Не удалось обновить (%s), попробуйте ещё раз',
           reload = 'Обновлено: %d предметов', nores = 'Нет файла LavkaMarket/web/app.js',
           arznew = 'Вышла новая версия %s: %s',
           dup_self = 'Найдены две копии LavkaMarket -> этот файл (%s) отключён (работает более новая). Его можно удалить из папки moonloader',
           dup_other = 'Найдены две копии LavkaMarket -> старая копия (%s) отключена. Удалите этот файл из папки moonloader',
           mark_set = 'Лавка %s отмечена на карте/радаре (голубой круг). Подойдите — метка исчезнет сама',
           mark_arrived = 'Вы у лавки №%s', mark_other = 'Этот рынок на другом сервере: отсюда не дойти',
           mark_find = 'Положение лавки №%s пока неизвестно — просим игру отметить точку (/findilavka)' },
    en = { ready = 'ready - /lm opens the market · open stalls to collect', keysaved = 'code saved',
           urlset = 'pool server: %s', shareset = 'share: %s', langset = 'language: %s', on = 'on', off = 'off',
           updnone = 'you already have the latest version', upd_static = 'This version updates via Discord/GitHub (no built-in updater)',
           upddone = 'updated to version %s, reloading the script...', upderr = 'update failed (%s), please try again',
           reload = 'reloaded: %d items', nores = 'missing LavkaMarket/web/app.js',
           arznew = 'New version %s available: %s',
           dup_self = 'Two copies of LavkaMarket found -> this file (%s) was switched off (the newer one keeps running). You can delete it from the moonloader folder',
           dup_other = 'Two copies of LavkaMarket found -> the older copy (%s) was switched off. Delete that file from the moonloader folder',
           mark_set = 'Stall %s marked on the map/radar (blue circle). Walk there; the marker clears itself',
           mark_arrived = 'You reached stall №%s', mark_other = 'This market belongs to another server: you cannot walk there from here',
           mark_find = 'Stall №%s position not known yet, asking the game to mark it (/findilavka)' },
}
local function ct(k) return (CL[lang] and CL[lang][k]) or CL.en[k] or k end
local function msg(k, a)
    local s = ct(k); if a ~= nil then local ok, r = pcall(string.format, s, a); if ok then s = r end end
    sampAddChatMessage('[LavkaMarket] ' .. s, 0x88CCFF)
end

-- ===== helpers =====
local function readJson(path)
    local f = io.open(path, 'r'); if not f then return nil end
    local s = f:read('*a'); f:close()
    local ok, t = pcall(decodeJson, s); return ok and t or nil
end
local function myNick()
    local ok, id = pcall(function() return select(2, sampGetPlayerIdByCharHandle(PLAYER_PED)) end)
    if ok and id then local ok2, nm = pcall(sampGetPlayerNickname, id); if ok2 then return nm end end
    return nil
end
-- ชื่อไอเทม: LavkaMarket/web/items.json  {"id":["ชื่อรัสเซีย","ชื่อไทย"?]} ติดไปกับสคริปต์ (ไม่พึ่งไฟล์สคริปต์อื่น)
-- ถ้าไม่มีไฟล์นี้ ใช้ config/lavka_items.json แทน
-- ช่องที่ 3 = สีพื้นหลังไอเทมของเกม (rarity) เป็น hex 6 หลัก; เรียนรู้เพิ่มจากหน้าต่างกระเป๋า/ร้านเก็บใน MKDB.bg
local ITEMNAME_TH, ITEMBG, ITEMTYPE = {}, {}, {}   -- ITEMTYPE = ประเภทไอเทมของเกม (ITEM_TYPE_*) ช่องที่ 4
local function loadItems()
    ITEMNAME, ITEMNAME_TH, ITEMBG, ITEMTYPE = {}, {}, {}, {}
    local t = readJson(ITEMS_RES)
    if type(t) == 'table' then
        for k, v in pairs(t) do
            if type(v) == 'table' then
                if v[1] and v[1] ~= '' then ITEMNAME[k] = v[1] end
                if v[2] and v[2] ~= '' then ITEMNAME_TH[k] = v[2] end
                if v[3] and v[3] ~= '' then ITEMBG[k] = v[3] end
                if tonumber(v[4]) then ITEMTYPE[k] = tonumber(v[4]) end
            end
        end
    end
    local o = readJson(ITEMS)   -- เติมช่องที่ยังขาด
    if type(o) == 'table' then
        for k, v in pairs(o) do
            local nm = (type(v) == 'table' and v[1]) or (type(v) == 'string' and v) or nil
            if nm and nm ~= '' and not ITEMNAME[k] then ITEMNAME[k] = nm end
        end
    end
end
-- สีตามเกรดก่อน (vid) ถ้ายังไม่เคยเห็นเกรดนั้น ใช้สีของ id หลัก
-- สีพื้นขึ้นกับระดับดาว (ไม่ขึ้นกับตีบวก): 10122~t3e8 -> ใช้สีของ 10122~t3
local function tierKey(vid)
    vid = tostring(vid)
    local base, t = vid:match('^(%d+)~t(%d+)')
    return t and (base .. '~t' .. t) or (vid:match('^(%d+)') or vid)
end
local function bgOf(vid)
    vid = tostring(vid)
    local base, tk = vid:match('^(%d+)') or vid, tierKey(vid)
    local B = (MKDB and MKDB.bg) or {}
    return B[vid] or ITEMBG[vid] or B[tk] or ITEMBG[tk] or B[base] or ITEMBG[base]
end
local function nameOf(id)
    id = tostring(id)
    return (lang == 'th' and ITEMNAME_TH[id]) or ITEMNAME[id] or ('#' .. id)
end

local function makeVid(it)
    local base = tostring(it.item)
    local ench = tonumber(it.enchant); if ench and (ench <= 0 or ench > 20) then ench = nil end
    local tier = tonumber(tostring(it.effect or ''):match('number(%d+)')); if tier and tier <= 0 then tier = nil end
    -- รหัสแยกระดับ: ดาว+ตีบวกพร้อมกันได้ เช่น Shadow Moon ★3 +8 = 10122~t3e8
    if tier and ench then return base .. '~t' .. tier .. 'e' .. ench
    elseif tier then return base .. '~t' .. tier
    elseif ench then return base .. '~e' .. ench end
    return base
end
local function splitVid(vid)
    local base, tag = tostring(vid):match('^(%d+)~?(.*)$'); base = base or tostring(vid)
    local t, e = tag:match('t(%d+)'), tag:match('e(%d+)')
    local parts = {}
    if t then parts[#parts + 1] = '\226\152\133' .. t end   -- ★N
    if e then parts[#parts + 1] = '+' .. e end
    return base, table.concat(parts, ' ')
end

-- เซิร์ฟที่เล่นอยู่ (ip:port) = กุญแจแยกข้อมูลร้านในเครื่องและใน pool
-- เข้าเซิร์ฟด้วย IP หรือชื่อโดเมน = เซิร์ฟเดียวกัน: แปลง IP ของ Arizona เป็นชื่อโดเมนก่อนใช้เป็นคีย์
-- (ไม่งั้น "80.66.82.235:7777" กับ "home.arizona-rp.com:7777" ถูกนับเป็นคนละเซิร์ฟ ข้อมูลแยกกัน)
local ARZ_IP = {
    ['185.169.134.3'] = 'phoenix', ['185.169.134.4'] = 'tucson', ['185.169.134.43'] = 'scottdale',
    ['185.169.134.44'] = 'chandler', ['185.169.134.45'] = 'brainburg', ['185.169.134.5'] = 'saintrose',
    ['185.169.134.59'] = 'mesa', ['185.169.134.61'] = 'redrock', ['185.169.134.107'] = 'yuma',
    ['185.169.134.109'] = 'surprise', ['185.169.134.166'] = 'prescott', ['185.169.134.171'] = 'glendale',
    ['185.169.134.172'] = 'kingman', ['185.169.134.173'] = 'winslow', ['185.169.134.174'] = 'payson',
    ['80.66.82.191'] = 'gilbert', ['80.66.82.190'] = 'showlow', ['80.66.82.188'] = 'casagrande',
    ['80.66.82.168'] = 'page', ['80.66.82.159'] = 'suncity', ['80.66.82.200'] = 'queencreek',
    ['80.66.82.144'] = 'sedona', ['80.66.82.132'] = 'holiday', ['80.66.82.128'] = 'wednesday',
    ['80.66.82.113'] = 'yava', ['80.66.82.82'] = 'faraway', ['80.66.82.87'] = 'bumblebee',
    ['80.66.82.54'] = 'christmas', ['80.66.82.39'] = 'mirage', ['80.66.82.33'] = 'love',
    ['80.66.82.22'] = 'drake', ['80.66.82.199'] = 'space', ['80.66.82.235'] = 'home',
    ['80.66.82.147'] = 'vicecity',
}
local function canonKey(k)
    k = tostring(k or '')
    local ip, rest = k:match('^(%d+%.%d+%.%d+%.%d+)(.*)$')
    if ip and ARZ_IP[ip] then
        local port = rest:match('^:(%d+)$')
        return ARZ_IP[ip] .. '.arizona-rp.com:' .. (port and #port >= 4 and port or '7777')
    end
    return k
end
local function serverKey()
    local ok, ip, port = pcall(sampGetCurrentServerAddress)
    if ok and ip and tostring(ip) ~= '' then return canonKey(tostring(ip) .. ':' .. tostring(port)) end
    return '?'
end
-- ร้านที่จำไว้ในเครื่อง แยกตามเซิร์ฟ: MKDB.srv["ip:port"] = { [ชื่อร้าน] = {...} } (ไม่รวมกันข้ามเซิร์ฟ)
local viewSrv = nil
local function viewKey() return viewSrv or serverKey() end
local function myShops()
    local k = serverKey()
    MKDB.srv = MKDB.srv or {}
    if not MKDB.srv[k] then MKDB.srv[k] = {} end
    return MKDB.srv[k], k
end
local function loadDB()
    local t = readJson(MKDBF)
    if type(t) ~= 'table' then t = {} end
    -- ไฟล์รูปแบบเก่า (shops ก้อนเดียว ไม่รู้ว่ามาจากเซิร์ฟไหน): เก็บแยกไว้เฉย ๆ ไม่แสดง ไม่ส่ง
    if type(t.shops) == 'table' and next(t.shops) and not t.legacy then t.legacy = t.shops end
    t.shops = nil
    if type(t.srv) ~= 'table' then t.srv = {} end
    -- ข้อมูลเก่าที่เก็บด้วยคีย์ IP: ย้ายไปรวมกับคีย์ชื่อโดเมน (ร้านชื่อซ้ำเก็บอันที่ใหม่กว่า)
    for _, tb in ipairs({ 'srv', 'ownq' }) do
        local box = t[tb]
        if type(box) == 'table' then
            local moves = {}
            for k in pairs(box) do local c = canonKey(k); if c ~= k then moves[#moves + 1] = { k, c } end end
            for _, m in ipairs(moves) do
                local from, to = box[m[1]], box[m[2]]
                if type(to) ~= 'table' then box[m[2]] = from
                elseif type(from) == 'table' then
                    for name, s in pairs(from) do
                        local cur = to[name]
                        local ts = type(s) == 'table' and (tonumber(s.t) or 0) or 0
                        local tc = type(cur) == 'table' and (tonumber(cur.t) or 0) or -1
                        if cur == nil or ts > tc then to[name] = s end
                    end
                end
                box[m[1]] = nil; dbDirty = true
            end
        end
    end
    MKDB = t
end
-- lastUp จำข้ามการโหลดสคริปต์ซ้ำ: เดิมอยู่ในหน่วยความจำอย่างเดียว -> ทุกครั้งที่โหลด/รีโหลดสคริปต์ส่งร้านในเครื่องทั้งหมด (~346 ร้าน) ซ้ำ ; เก็บเวลาส่งสำเร็จล่าสุดต่อเซิร์ฟใน MKDB.lu
function LVM_luGet(srv) local lu = MKDB and MKDB.lu; return type(lu) == 'table' and tonumber(lu[srv]) or 0 end
function LVM_luSet(srv) MKDB.lu = type(MKDB.lu) == 'table' and MKDB.lu or {}; MKDB.lu[srv] = os.time(); dbDirty = true end
local function saveDB()
    local f = io.open(MKDBF, 'w'); if not f then return end
    f:write(encodeJson(MKDB)); f:close(); dbDirty = false
end

local function mergeInto(out, shops)
    if type(shops) ~= 'table' then return end
    for name, s in pairs(shops) do
        local cur = out[name]
        if not cur or (tonumber(s.t) or 0) > (tonumber(cur.t) or 0) then out[name] = s end
    end
end
-- ร้านนี้ต้องซ่อนไหม : เจ้าของไม่อยู่ในรายชื่อออนไลน์ -> ซ่อน
-- เจ้าของกลับมาออนไลน์ "ไม่ได้แปลว่าร้านเปิดอยู่ด้วยของเดิม" (แผงอาจถูกปล่อย / ตั้งใหม่ / เปลี่ยนของ) -> ยังซ่อนต่อ จนกว่าจะมีข้อมูลร้านที่ใหม่กว่าตอนที่เขาหายไป (เจ้าของส่งเอง หรือมีคนเปิดดูแล้ว)
function LVM_shopHidden(name, sh, onl)
    local k = tostring(name):lower()
    if not onl[k] then return true end
    local off = type(LVMQ) == 'table' and LVMQ.offAt and LVMQ.offAt[k]
    if off and type(sh) == 'table' and (tonumber(sh.t) or 0) <= off then return true end
    return false
end
-- เส้นตัดรีสตาร์ท: เกมรีสตาร์ททุกวัน ร้านทั้งหมดหาย -> ร้านที่ t เก่ากว่าเวลารีสตาร์ทล่าสุดของเซิร์ฟที่ดูอยู่ไม่แสดง (รวมร้านตัวเองจนกว่าจะส่งใหม่หลังรีสตาร์ท)
-- แหล่งเวลา: (ก) ประกาศรีสตาร์ทในแชทที่เราอ่านในเครื่อง (ประมวลผลแล้วทิ้ง เก็บแค่เวลา) (ข) กองกลางบอกมากับ /pool (field rst ; ผู้เล่น >=2 คนยืนยัน) ; ไม่มีข้อมูล = ไม่ตัด
function LVM_rstCut()
    local now, best, sk = os.time(), 0, viewKey()
    local function take(at)
        at = tonumber(at)
        if at and at <= now and now - at < 43200 and at > best then best = at end
    end
    take(type(LVMQ) == 'table' and type(LVMQ.poolRst) == 'table' and LVMQ.poolRst[sk])
    take(type(MKDB) == 'table' and type(MKDB.rst) == 'table' and MKDB.rst[sk])
    return best
end
local function mergedShops()
    if LVMQ and LVMQ.offline then return {} end   -- ตัวละครหลุด: ไม่แสดงราคา/ร้านเก่า (ข้อมูลตลาดเปลี่ยนตลอด) จนกว่าจะดึงใหม่สำเร็จหลังกลับเข้าเกม
    local out = {}; if not viewSrv then mergeInto(out, (myShops())) end; mergeInto(out, POOL)
    -- ข้อมูลร้านที่ไม่มีใครอัปเดตเกิน maxAge ชั่วโมง (ค่าเริ่มต้น 24 ; 0 = ไม่จำกัด) ไม่แสดง
    -- ซ่อนเฉพาะตอนแสดงผล: ข้อมูลในไฟล์/บนกองกลางไม่ถูกลบ ถ้ามีใครส่งฉบับใหม่มา ร้านจะกลับมาเอง
    local h = tonumber(cfg.main.maxAge); if h == nil then h = 2 end   -- 4 ธ.ค.: ค่าเริ่มต้น 2 ชม. = เท่ากับเพดานของ /pool (shopTtlHours) ให้ PC เห็นตลาดเท่ากับมือถือ ; ร้านตัวเองยกเว้น (ส่งซ้ำทุก ~90 วิตอนเปิดร้านอยู่แล้ว)
    local lim = h > 0 and (os.time() - h * 3600) or nil
    local rcut = LVM_rstCut and LVM_rstCut() or 0
    local meL = lim and myNick and myNick() or nil; meL = meL and meL ~= '' and tostring(meL):lower() or nil
    for name, s in pairs(out) do
        if type(s) == 'table' then
            local t = tonumber(s.t) or 0
            if (lim and t < lim and not (meL and tostring(name):lower() == meL)) or (tonumber(s.closed) and tonumber(s.closed) >= t) or (rcut > 0 and t < rcut) then out[name] = nil end
        end
    end
    local onl = (not viewSrv) and type(LVMQ) == 'table' and LVMQ.onl or nil
    if onl then for name, sh in pairs(out) do if LVM_shopHidden(name, sh, onl) then out[name] = nil end end end   -- เจ้าของร้านไม่อยู่ในรายชื่อออนไลน์ = ซ่อน ; กลับมาแล้วยังซ่อนจนกว่าจะมีข้อมูลร้านที่ใหม่กว่าตอนที่เขาหายไป (เฉพาะตอนแสดง)
    return out
end

local function buildMarket()
    MARKET = {}
    local idx = {}
    for name, s in pairs(mergedShops()) do
        if type(s) == 'table' then
            for id, price in pairs(s.sell or {}) do
                price = tonumber(price)
                if price then
                    local e = idx[id]; if not e then e = {}; idx[id] = e end
                    local cnt = (s.sq and tonumber(s.sq[id])) or 1
                    if not e.sellMin or price < e.sellMin then e.sellMin, e.sellShop, e.sellCnt = price, name, cnt end
                    local ts = tonumber(s.t) or 0; if ts > (e.sellT or 0) then e.sellT = ts end   -- เวลา = ร้านที่ขายไอเทมนี้อัปเดตล่าสุด (ไม่ใช่เวลาของร้านราคาถูกสุด) ใช้กับ "เพิ่งเห็นล่าสุด"/เรียงใหม่สุด
                    e.ns = (e.ns or 0) + 1
                    e.sp = e.sp or {}; e.sp[#e.sp + 1] = price
                end
            end
            for id, price in pairs(s.buy or {}) do
                price = tonumber(price)
                if price then
                    local e = idx[id]; if not e then e = {}; idx[id] = e end
                    local cnt = (s.bq and tonumber(s.bq[id])) or 1
                    if not e.buyMax or price > e.buyMax then e.buyMax, e.buyShop, e.buyCnt = price, name, cnt end
                    local tb = tonumber(s.t) or 0; if tb > (e.buyT or 0) then e.buyT = tb end
                    e.nb = (e.nb or 0) + 1
                end
            end
        end
    end
    for id, e in pairs(idx) do
        e.vid = id
        e.base, e.grade = splitVid(id)
        e.name = nameOf(e.base)
        if e.sp and #e.sp >= 3 then   -- ราคากลาง (median) ของร้านที่ขาย
            table.sort(e.sp); e.med = e.sp[math.floor((#e.sp + 1) / 2)]
        end
        e.sp = nil
        MARKET[#MARKET + 1] = e
    end
    -- ไอเทมที่เคยมีคนขาย/รับซื้อ (จากประวัติบนกองกลาง) แต่ตอนนี้ไม่มีร้านเลย = "ยังไม่มีในตลาดตอนนี้" (เก็บไว้ดูราคาอ้างอิง)
    local G = type(LVMQ) == 'table' and LVMQ.gone
    if G and LVMQ.goneKey and LVMQ.goneKey ~= viewKey() then G = nil end -- 
    if not G and LVM_goneAsk then pcall(LVM_goneAsk, viewKey()) end --  ตลาดจาก cache (รีโหลด/สลับเซิร์ฟ) ยังไม่มีรายการ "ยังไม่มีในตลาด" ของเซิร์ฟนี้ -> ขอ /gone เอง
    if type(G) == 'table' then
        for id, g in pairs(G) do
            if not idx[id] then
                local base, grade = splitVid(id)
                MARKET[#MARKET + 1] = { vid = id, base = base, grade = grade, name = nameOf(base), gone = true,
                                        goneDay = g.d, goneSell = g.s, goneBuy = g.b }
            end
        end
    end
    table.sort(MARKET, function(a, b) return (a.name or '') < (b.name or '') end)
    uiDirty = true
end
-- เปลี่ยนภาษา = เปลี่ยนชื่อไอเทมตามภาษา แล้วให้ main loop วาดใหม่ (uiDirty)
local function renameMarket()
    for _, e in ipairs(MARKET) do e.name = nameOf(e.base) end
    table.sort(MARKET, function(a, b) return (a.name or '') < (b.name or '') end)
    uiDirty = true
end

-- ===== shop capture from CEF packets =====
local function qtyOf(text)
    local n = tonumber((tostring(text or ''):gsub('[^%d]', '')))
    return (n and n > 0 and n < 100000) and n or nil
end
local function readCefIn(bs)
    raknetBitStreamIgnoreBits(bs, 8)
    local sub = raknetBitStreamReadInt8(bs); if sub ~= 17 then return end
    raknetBitStreamIgnoreBits(bs, 32)
    local len = raknetBitStreamReadInt16(bs); if len < 0 then len = len + 65536 end
    local enc = raknetBitStreamReadInt8(bs)
    if enc ~= 0 then return raknetBitStreamDecodeString(bs, len + enc) end
    return raknetBitStreamReadString(bs, len)
end
-- ทุกราคาที่ร้านวาง: ช่องราคาเดียวกันรวมเป็นขั้นเดียว { {ราคา, จำนวน}, ... } สูงสุด 10 ขั้นต่อไอเทม
-- sell/sq, buy/bq = ขั้นที่ดีที่สุด (ถูกสุด / รับซื้อแพงสุด) ไว้ใช้กับการ์ดและกราฟ (และ client รุ่นเก่า)
-- จำนวนต่อช่อง: it.q (อ่านจากหน้าต่างซื้อ) > ตัวเลขในช่อง > 1
function shopLevels(list, asc, best, bestQ, lv)
    local g = {}
    for _, it in ipairs(list) do
        local k = it.vid
        g[k] = g[k] or {}
        local q = it.q or qtyOf(it.text) or 1
        g[k][it.price] = (g[k][it.price] or 0) + q
    end
    for k, byP in pairs(g) do
        local arr = {}
        for pr, q in pairs(byP) do arr[#arr + 1] = { pr, q } end
        table.sort(arr, function(a, b) if asc then return a[1] < b[1] end return a[1] > b[1] end)
        while #arr > 10 do table.remove(arr) end
        lv[k] = arr; best[k] = arr[1][1]; bestQ[k] = arr[1][2]
    end
end
-- ===== แผงของเราเอง: จำนวนจริงจากกล่อง "Введите количество и цену за один товар ( ชื่อ )" ที่เจ้าของตอบ "8,1370000" =====
-- ownQty[ราคา] = { n = จำนวน, name = ชื่อไอเทม (รัสเซีย) } ใช้ได้ทั้งของที่ตั้งขาย และของที่ตั้งรับซื้อ
-- จำลงไฟล์ (MKDB.ownq["ip:port"]["ราคา"]) เพื่อไม่หายตอนสคริปต์รีโหลด; ไม่ส่งขึ้น pool; เก็บ 14 วัน
local function ownQtyT()
    local k = serverKey()
    MKDB.ownq = MKDB.ownq or {}
    local t = MKDB.ownq[k]
    if type(t) ~= 'table' then t = {}; MKDB.ownq[k] = t end
    for p, m in pairs(t) do
        if type(m) ~= 'table' or os.time() - (tonumber(m.t) or 0) > 14 * 86400 then t[p] = nil end
    end
    return t
end
-- cp1251 -> UTF-8 (full table: the high range 0x80-0xBF holds dashes, bullets, quotes, numero sign ...;
-- the old converter only knew Cyrillic and turned all of those into '?', which damaged item descriptions)
local CP1251_HI = { [128]=0x402,[129]=0x403,[130]=0x201A,[131]=0x453,[132]=0x201E,[133]=0x2026,[134]=0x2020,[135]=0x2021,[136]=0x20AC,[137]=0x2030,[138]=0x409,[139]=0x2039,[140]=0x40A,[141]=0x40C,[142]=0x40B,[143]=0x40F,[144]=0x452,[145]=0x2018,[146]=0x2019,[147]=0x201C,[148]=0x201D,[149]=0x2022,[150]=0x2013,[151]=0x2014,[152]=false,[153]=0x2122,[154]=0x459,[155]=0x203A,[156]=0x45A,[157]=0x45C,[158]=0x45B,[159]=0x45F,[160]=0xA0,[161]=0x40E,[162]=0x45E,[163]=0x408,[164]=0xA4,[165]=0x490,[166]=0xA6,[167]=0xA7,[168]=0x401,[169]=0xA9,[170]=0x404,[171]=0xAB,[172]=0xAC,[173]=0xAD,[174]=0xAE,[175]=0x407,[176]=0xB0,[177]=0xB1,[178]=0x406,[179]=0x456,[180]=0x491,[181]=0xB5,[182]=0xB6,[183]=0xB7,[184]=0x451,[185]=0x2116,[186]=0x454,[187]=0xBB,[188]=0x458,[189]=0x405,[190]=0x455,[191]=0x457 }
local function u8char(cp)
    if cp < 0x80 then return string.char(cp) end
    if cp < 0x800 then return string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64) end
    return string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
end
local function cp2u(str)
    return (tostring(str or ''):gsub('[\128-\255]', function(char)
        local b = char:byte()
        local cp = b >= 192 and (0x410 + b - 192) or CP1251_HI[b]
        if not cp then return '?' end
        return u8char(cp)
    end))
end
-- หาช่องที่ตรงกับราคานี้: ชื่อไอเทมตรงก่อน, ถ้าไม่มีชื่อตรงแต่มีช่องราคานี้ช่องเดียว ก็ใช้ช่องนั้น
local function ownSlotsFor(slots, price, name)
    local hit, all = {}, {}
    for sk, e in pairs(slots or {}) do
        if e[2] == price then
            all[#all + 1] = sk
            local base = tostring(e[1]):match('^(%d+)')
            local full = ITEMNAME[base]
            if name and full and (full == name or (#name > 3 and full:sub(1, #name) == name)) then hit[#hit + 1] = sk end   -- ชื่อที่ถูกตัดวงเล็บปิด (ข้อมูลที่จำไว้จากรุ่นเก่า) ก็ยังจับคู่ได้
        end
    end
    if #hit > 0 then return hit end
    if #all == 1 then return all end
    return {}
end
-- force = ตั้งทับ (เพิ่งพิมพ์ใหม่) / ไม่ force = เติมเฉพาะช่องที่ยังไม่รู้จำนวน
local function ownFill(shop, force, price)
    for _, side in ipairs({ { '_sl', '_q' }, { '_bsl', '_qb' } }) do
        local slots = shop[side[1]]
        if slots then
            shop[side[2]] = shop[side[2]] or {}
            local q = shop[side[2]]
            for ps, m in pairs(ownQtyT()) do
                local p = tonumber(m.p) or tonumber(tostring(ps):match('^(%d+)'))   -- คีย์ใหม่ "ราคา|ชื่อ" (มีฟิลด์ p) หรือคีย์เก่า "ราคา"
                if p and (not price or p == price) then
                    for _, sk in ipairs(ownSlotsFor(slots, p, m.name)) do
                        if force or not q[sk] then
                            q[sk] = m.n
                        end
                    end
                end
            end
        end
    end
end
-- คิดขั้นราคาของแผงตัวเองใหม่จากช่องที่จำไว้ + จำนวน
local function ownRecalc(shop)
    local sl, bl = {}, {}
    for sk, e in pairs(shop._sl or {}) do sl[#sl + 1] = { vid = e[1], price = e[2], q = (shop._q or {})[sk] } end
    for sk, e in pairs(shop._bsl or {}) do bl[#bl + 1] = { vid = e[1], price = e[2], q = (shop._qb or {})[sk] } end
    -- รายการรับซื้อที่ตั้งผ่านเมนู "Добавить товар на покупку": อยู่ 12 ชม. (ยังไม่รู้ตอนกดยกเลิก)
    for vid, o in pairs(shop._ob or {}) do
        if os.time() - (o.t or 0) < 43200 then bl[#bl + 1] = { vid = vid, price = o.p, q = o.n } else shop._ob[vid] = nil end
    end
    shop.sell, shop.sq, shop.sl, shop.buy, shop.bq, shop.bl = {}, {}, {}, {}, {}, {}
    shopLevels(sl, true, shop.sell, shop.sq, shop.sl)
    shopLevels(bl, false, shop.buy, shop.bq, shop.bl)
    shop.t = os.time()
    LVMQ = LVMQ or {}; LVMQ.ownLive = true; LVMQ.subAt = os.clock() + 4   -- ownLive = รอบการเล่นนี้เห็นร้านตัวเองเปลี่ยนจริง (ใช้กับการส่งซ้ำ)   -- ร้านเราเปลี่ยน: ส่งขึ้นกองกลางใน ~4 วิ (ไม่รอรอบ 90 วิ)
    -- ร้านเราว่างแล้ว (ของขายหมด/ถอดชิ้นสุดท้าย): เซิร์ฟเวอร์ทิ้งร้านว่างที่ส่งไป (ไม่เก็บ) ทำให้ฉบับเก่าค้างในตลาดกลาง
    -- -> ใช้ทางเดียวกับ "ร้านปิด" (/shop/closed) ; ลงของใหม่เมื่อไรร้านก็กลับมาเอง (ownSellAdd/รายการเต็มใหม่ล้างธง closed)
    if not next(shop.sell) and not next(shop.buy) and shop == (myShops())[myNick() or ''] then
        LVMQ = LVMQ or {}
        if not shop.closed and not LVMQ.closed then
            LVMQ.closed = true; LVMQ.closedAt = os.clock()
        end
    end
    dbDirty = true; buildMarket(); uiDirty = true
end
local nameIdCache = {}
local function idByName(name)   -- ชื่อรัสเซีย -> ไอดี (เฉพาะชื่อที่มีไอดีเดียว)
    if not name or name == '' then return nil end
    if nameIdCache[name] ~= nil then return nameIdCache[name] or nil end
    local found
    for id, nm in pairs(ITEMNAME) do
        if nm == name then if found then found = false; break end; found = id end
    end
    nameIdCache[name] = found or false
    return found or nil
end
local function commit()
    local p = pending; pending = nil
    if p and not p.name then
        if next(p.buy) or next(p.sell) then lastAnon = p; lastAnon.at = os.clock() end
        return
    end
    if not p then return end
    -- ร้านชื่อเราเก็บเฉพาะจากหน้าจัดการแผงของเราเอง (p.own) — เจ้าของเห็นรายการของตัวเองครบทุกช่อง
    local mine = myNick(); if mine and p.name == mine and not p.own then return end
    if not (next(p.buy) or next(p.sell)) then return end
    local shop = { t = os.time(), ot = os.time(), buy = {}, sell = {}, sq = {}, bq = {}, sl = {}, bl = {}, _sl = {}, _q = {} }
    -- ช่องที่ร้านขาย (เก็บในเครื่องเท่านั้น ไม่ส่งขึ้น pool): _sl[ช่อง] = {vid, ราคา}, _q[ช่อง] = จำนวนจริงจากหน้าต่าง "В наличии"
    -- เปิดร้านเดิมซ้ำ: จำนวนที่เคยอ่านได้ยังใช้ต่อ ถ้าช่องนั้นยังเป็นของชิ้นเดิมราคาเดิม
    local old = (myShops())[p.name]
    local usedOld = {}   -- ช่องเก่าที่เอาจำนวนไปใช้แล้ว (ใช้ตัวละช่อง)
    for _, it in ipairs(p.sellL) do
        if it.slot then
            local sk = tostring(it.slot)
            shop._sl[sk] = { it.vid, it.price }
            local o = old and old._sl and old._sl[sk]
            if o and o[1] == it.vid and o[2] == it.price and old._q and old._q[sk] then shop._q[sk] = old._q[sk]; usedOld[sk] = true end
        end
    end
    -- ช่องที่ยังไม่รู้จำนวน: หยิบจากช่องเก่าที่เป็น "ไอเทมเดียวกัน ราคาเดียวกัน" (คีย์ช่องอะไรก็ได้ รวมช่องที่เพิ่งตั้งในรอบนี้ซึ่งคีย์เป็น n<เวลา>_<ลำดับ>) ใช้ตัวละช่องไม่ซ้ำ
    -- ไม่พึ่งชื่อไอเทมเลย (ชื่อที่มีวงเล็บ/ถูกตัด/แปลภาษา จับคู่พลาดได้) เดิมถ้าจับคู่ช่องเดิมไม่ได้ จำนวนที่เพิ่งพิมพ์จะหายเป็น 1 เมื่อเปิดเมนู [1]
    if old and old._sl and old._q then
        for _, it in ipairs(p.sellL) do
            local sk = it.slot and tostring(it.slot)
            if sk and not shop._q[sk] then
                for ok, oe in pairs(old._sl) do
                    if not usedOld[ok] and old._q[ok] and oe[1] == it.vid and oe[2] == it.price then
                        shop._q[sk] = old._q[ok]; usedOld[ok] = true; break
                    end
                end
            end
        end
    end
    if p.own and #p.buyL == 0 and old then
        shop._bsl, shop._qb = old._bsl, old._qb
    else
        shop._bsl, shop._qb = {}, {}
        for _, it in ipairs(p.buyL) do
            if it.slot then
                local sk = tostring(it.slot)
                shop._bsl[sk] = { it.vid, it.price }
                local o = old and old._bsl and old._bsl[sk]
                if o and o[1] == it.vid and o[2] == it.price and old._qb and old._qb[sk] then shop._qb[sk] = old._qb[sk] end
            end
        end
    end
    if p.own then ownFill(shop, false) end   -- จำนวนที่เจ้าของพิมพ์ไว้ (จำในไฟล์) -> ช่องที่ยังไม่รู้จำนวน
    for _, it in ipairs(p.buyL) do if it.slot then it.q = (shop._qb or {})[tostring(it.slot)] end end
    for _, it in ipairs(p.sellL) do if it.slot then it.q = shop._q[tostring(it.slot)] end end
    shopLevels(p.sellL, true, shop.sell, shop.sq, shop.sl)
    shopLevels(p.buyL, false, shop.buy, shop.bq, shop.bl)
    if serverKey() == '?' then return end
    local mine2 = myShops(); mine2[p.name] = shop; dbDirty = true; LVMQ = LVMQ or {}; LVMQ.ownLive = true; buildMarket()
    if p.own then
        shop._ob = old and old._ob or nil
        if #p.buyL > 0 then
            shop._qb = shop._qb or {}
            for sk, e in pairs(shop._bsl or {}) do
                local o = shop._ob and shop._ob[tostring(e[1]):match('^(%d+)')]
                if o and o.p == e[2] and not shop._qb[sk] then shop._qb[sk] = o.n end
            end
            shop._ob = nil
        end
        ownRecalc(shop)
    end
    if p.own and ownNote then
        local ns, nb = 0, 0
        for _ in pairs(shop.sell) do ns = ns + 1 end
        for _ in pairs(shop.buy) do nb = nb + 1 end
        pcall(ownNote, ('OWN stored: sell %d items, buy %d items'):format(ns, nb))
    end
    openShop = { name = p.name, t = os.clock() }
end
-- ===== แผงของเราเอง: ตั้งราคา/จำนวนเสร็จ -> เข้าข้อมูลร้านและส่งเข้าตลาดทันที ; กด "Снять" -> เอาออกทันที =====
-- (ไม่ต้องรอเปิดหน้าจัดการรอบหน้า; ช่องที่เพิ่มตรงนี้ใช้คีย์ชั่วคราว 'n..' แล้วรายการเต็มจากเกมจะมาแทนเมื่อเปิดหน้าจัดการ)
-- แชทผ่านสคริปต์ตามลำดับการโหลด และตัวแปลไทยเขียนทับข้อความระหว่างทาง : ถ้าเราถูกโหลดใหม่ (อัปเดต / /lm rs) เราจะอยู่หลังตัวแปลแล้วเห็นแต่ข้อความไทย
-- -> โหลดตัวแปลใหม่ให้ไปอยู่หลังเรา (วิธีเดียวกับ LavkaPrices) ; เปิดเกมใหม่โหลดเรียง A-Z เราอยู่หน้าอยู่แล้ว ไม่ต้องทำอะไร
function LVM_reorderRewriters()
    wait(1500)
    pcall(function()
        if not (isSampAvailable() and sampIsLocalPlayerSpawned()) then return end
        local done = {}
        for _, nm in ipairs({ 'ThaiChatTranslator', 'Thai3DTextBridge' }) do
            local sc = script.find(nm)
            if sc and sc ~= thisScript() then
                local path = sc.path
                sc:unload()
                wait(100)
                local ok, e = pcall(script.load, path)
                if ok and e then done[#done + 1] = nm end
            end
        end
    end)
end
-- ===== ข้อความต้นฉบับ (รัสเซีย) เมื่อผู้เล่นใช้แพตช์แปลไทย =====
-- ThaiChatTranslator แปลข้อความเซิร์ฟเวอร์ก่อนถึงสคริปต์อื่น แต่เก็บต้นฉบับ (CP1251) 50 บรรทัดล่าสุดไว้ให้อ่านผ่าน exports.rawChat(n)
-- -> ถ้าข้อความที่ได้รับเป็นไทย (หรือมีป้าย [[u8:) ให้หาต้นฉบับสีเดียวกันที่เพิ่งมา แล้วใช้ต้นฉบับแทน ; ไม่เจอก็ใช้ข้อความเดิม
function LVM_hasThai(str)
    for i = 1, #str - 2 do
        if str:byte(i) == 224 then
            local b2, b3 = str:byte(i + 1), str:byte(i + 2)
            if (b2 == 184 or b2 == 185) and b3 >= 128 and b3 <= 191 then return true end
        end
    end
    return false
end
function LVM_digits(str) return (tostring(str or ''):gsub('%D', '')) end
function LVM_rawOf(color, text)
    if type(text) ~= 'string' or #text > 600 then return text end
    if not (text:find('[[u8:', 1, true) or LVM_hasThai(text)) then return text end
    local ok, list = pcall(function()
        local sc = script.find('ThaiChatTranslator')
        return sc and sc.exports and sc.exports.rawChat and sc.exports.rawChat(8)
    end)
    if not ok or type(list) ~= 'table' then return text end
    local now = os.clock()
    local want = LVM_digits(text)
    for i = #list, 1, -1 do   -- ใหม่สุดก่อน : สีเดียวกัน + เพิ่งมาไม่เกิน 2 วิ + ลำดับตัวเลข (ราคา/จำนวน) ตรงกัน (ตัวเลขไม่เปลี่ยนตามภาษา)
        local e = list[i]
        if type(e) == 'table' and e.color == color and type(e.text) == 'string' and not e.text:find('[[u8:', 1, true)
            and now - (tonumber(e.t) or 0) < 2 and LVM_digits(e.text) == want then
            return e.text
        end
    end
    return text
end
-- O4 (3 ธ.ค.): ออเดอร์รับซื้อ = PENDING จนเกมตอบ 'Вы начали скупку товара <ชื่อ> в количестве <N> шт' (สี INFO 0x73B461FF ; หลักฐานจากบันทึกเดฟ) ;
-- ไม่มีข้อความภายใน 8 วิ / เกมแจ้งข้อผิดพลาด = ไม่เพิ่ม + log (ข้อความปฏิเสธจริงยังไม่รู้ จึงไม่เดา) ; ราคาไม่อยู่ในข้อความ ใช้ราคาจาก dialog ที่พิมพ์
function LVM_ownBuyPend(name, id, pr, n)
    LVMQ = LVMQ or {}; LVMQ.ownPB = LVMQ.ownPB or {}
    for i = #LVMQ.ownPB, 1, -1 do if LVMQ.ownPB[i].name == name then table.remove(LVMQ.ownPB, i) end end -- 0.5.11: ออเดอร์ใหม่ชื่อเดียวกันแทนตัวเก่า (กันจับคู่ราคาของรอบที่เกมปฏิเสธ หลักฐาน 4 ธ.ค. 22:30)
    LVMQ.ownPB[#LVMQ.ownPB + 1] = { name = name, id = id, pr = pr, n = n, t = os.clock() }
end
function LVM_ownBuyMsg(color, u)   -- คืน true = ข้อความนี้เป็นของการสคุป (จัดการแล้ว)
    if LVM_norm(color) ~= LVM_COLOR_INFO then return false end
    local nm, n = u:match('Вы начали скупку товара%s+(.-)%s+в количестве%s+(%d+)')
    if not nm then
        return false
    end
    n = tonumber(n)
    local L = type(LVMQ) == 'table' and LVMQ.ownPB
    local pick
    if type(L) == 'table' then
        for i, e in ipairs(L) do
            if e.n == n and e.name and (e.name == nm or nm:find(e.name, 1, true) or e.name:find(nm, 1, true)) then pick = i; break end
        end
    end
    if not pick then
        return true
    end
    local e = table.remove(L, pick)
    local mine = myNick()
    if not mine or serverKey() == '?' then return true end
    local ms = myShops(); local shop = ms[mine]
    if not shop then
        shop = { t = os.time(), ot = os.time(), buy = {}, sell = {}, sq = {}, bq = {}, sl = {}, bl = {}, _sl = {}, _q = {} }
        ms[mine] = shop
    end
    shop._ob = shop._ob or {}
    shop._ob[e.id] = { p = e.pr, n = e.n, t = os.time() }
    for sk, ent in pairs(shop._bsl or {}) do
        if tostring(ent[1]):match('^(%d+)') == e.id then shop._bsl[sk] = nil; if shop._qb then shop._qb[sk] = nil end end
    end
    ownRecalc(shop)
    return true
end
function LVM_ownBuyRej(u)
    local L = type(LVMQ) == 'table' and LVMQ.ownPB
    if type(L) ~= 'table' then return end
    for i = #L, 1, -1 do
        if os.clock() - L[i].t < 6 then
            table.remove(L, i)
        end
    end
end
function LVM_ownBuyTick()
    local L = type(LVMQ) == 'table' and LVMQ.ownPB
    if type(L) ~= 'table' then return end
    for i = #L, 1, -1 do
        if os.clock() - L[i].t > 8 then
            table.remove(L, i)
        end
    end
end
local ownSeq = 0
-- O1 (วิธีหลัก): เกมส่งอัปเดตแผงรายช่อง `playerInventory action=2 type=13` (ขาย) / 28 (ซื้อ) ทันทีตอนลง/ถอดของ (หลักฐาน log 20:45:57, 20:44:32) พร้อม slot จริง + item + enchant + effect + amount
-- -> เลิกใช้ช่องชั่วคราว 'n..' ของของที่ลงใหม่ : ใช้ slot จริง + makeVid(it) ; ช่องอื่นไม่ถูกแตะ (REPLACE ทั้งร้านยังมีช่องครบ) ; รับเฉพาะของที่ตรง PENDING add (id+ราคา) ของเราเอง หรือช่องชั่วคราวที่เพิ่งสร้าง <10 วิ
LVM_A2T = {}
function LVM_ownA2Place(shop, sk, slot, vid, pr, n, via)
    local rk = tostring(slot)
    shop._sl = shop._sl or {}; shop._q = shop._q or {}
    local old = shop._sl[rk]
    shop._sl[rk] = { vid, pr }; shop._q[rk] = n
    if sk and sk ~= rk then shop._sl[sk] = nil; shop._q[sk] = nil; LVM_A2T[sk] = nil end
end
function LVM_ownA2(data)
    if type(data) ~= 'table' or type(data.items) ~= 'table' then return end
    local ty = tonumber(data.type)
    if ty ~= SELL_T and ty ~= BUY_T then return end
    local mine = myNick()
    local shop = mine and (myShops())[mine]
    local list = LVMQ and LVMQ.ownPA
    if ty ~= SELL_T or not shop or #data.items ~= 1 then return end
    local it = data.items[1]
    if not it.item or it.slot == nil or (it.available or 1) == 0 or not tonumber(it.amount) then return end
    local vid, base, pr = makeVid(it), tostring(it.item), tonumber(it.amount)
    -- (a) action=2 มาก่อนข้อความยืนยัน: จดไว้ที่ PENDING add ที่ตรง ให้ ApplyAdd ใช้ช่องจริง
    if type(list) == 'table' then
        for i = #list, 1, -1 do
            local e = list[i]
            if tostring(e.id) == base and tonumber(e.pr) == pr and os.clock() - e.t < 8 then
                e.a2 = { slot = it.slot, vid = vid }
                return
            end
        end
    end
    -- (a2) ราคาไม่ตรงแต่มี PENDING ของ id เดียวกันเพียงรายการเดียว (<8 วิ) : ราคาจริงของช่องคือ amount จากเกม (ผู้ใช้แก้ราคาในไดอะล็อก) -> ใช้ amount ไม่ให้ 2 ช่องรวมเป็นราคาเดียวผิด
    local cand, nc = nil, 0
    if type(list) == 'table' then
        for i = #list, 1, -1 do
            local e = list[i]
            if tostring(e.id) == base and os.clock() - e.t < 8 and not e.a2 then cand = e; nc = nc + 1 end
        end
    end
    if nc == 1 then
        cand.a2 = { slot = it.slot, vid = vid, pr = pr }
        return
    end
    -- (b) ข้อความยืนยันมาก่อน: แทนช่องชั่วคราวที่เพิ่งสร้าง
    for sk, r in pairs(LVM_A2T) do
        if shop._sl and shop._sl[sk] and r.id == base and tonumber(r.pr) == pr and os.clock() - r.t < 10 then
            LVM_ownA2Place(shop, sk, it.slot, vid, pr, shop._q and shop._q[sk], 'after-confirm')
            pcall(ownRecalc, shop)
            return
        end
    end
end
function LVM_ownA2Apply(shop, sk, e)   -- เรียกจาก LVM_ownApplyAdd หลังสร้างช่องชั่วคราว
    if e.a2 then
        LVM_ownA2Place(shop, sk, e.a2.slot, e.a2.vid, e.a2.pr or e.pr, e.n, 'before-confirm')
    else
        LVM_A2T[sk] = { t = os.clock(), id = tostring(e.id), pr = e.pr }
    end
end
function LVM_ownSellAdd(name, n, pr)
    -- จด "รอยืนยัน" ไว้ก่อน ยังไม่แตะข้อมูลร้าน ; เพิ่มเข้าร้านตอนเกมส่ง "Товар ... успешно выставлен на продажу" (LVM_ownApplyAdd)
    local mine, id = myNick(), idByName(name)
    if not mine or not id or serverKey() == '?' then return false end
    LVMQ = LVMQ or {}; LVMQ.ownPA = LVMQ.ownPA or {}
    LVMQ.ownPA[#LVMQ.ownPA + 1] = { name = name, id = id, n = n, pr = pr, t = os.clock() }
    return true
end
function LVM_ownApplyAdd(e)
    local mine = myNick()
    if not mine or serverKey() == '?' then return end
    local ms = myShops(); local shop = ms[mine]
    if not shop then
        shop = { t = os.time(), ot = os.time(), buy = {}, sell = {}, sq = {}, bq = {}, sl = {}, bl = {}, _sl = {}, _q = {} }
        ms[mine] = shop
    end
    shop._sl = shop._sl or {}; shop._q = shop._q or {}
    ownSeq = ownSeq + 1
    local sk = 'n' .. os.time() .. '_' .. ownSeq
    shop._sl[sk] = { e.id, e.pr }; shop._q[sk] = e.n
    if LVM_ownA2Apply then pcall(LVM_ownA2Apply, shop, sk, e) end
    shop.closed = nil   -- ลงของใหม่ = ร้านกลับมาเปิด
    ownRecalc(shop)
end
-- ล้างรายการของร้านตัวเองที่จำไว้ (แผงถูกปล่อย/ลบ/หมดเช่า = ของกลับกระเป๋าหมด) : ล้างข้อมูลร้านทุกครั้งที่ปิดแผง
-- ไม่งั้นเปิดแผงใหม่แล้วของเก่าโผล่/จำนวนไปรวมกับของเก่า
function LVM_ownWipeSlots()
    local mine = myNick(); local shop = mine and (myShops())[mine]
    if type(shop) ~= 'table' then return end
    shop._sl, shop._q, shop._bsl, shop._qb, shop._ob = {}, {}, {}, {}, nil
    LVMQ = LVMQ or {}; LVMQ.ownPA = nil
    pcall(ownRecalc, shop)
end
-- เปิดสคริปต์ใหม่: ถ้ามีรายการร้านตัวเองค้างในไฟล์ (จากรอบก่อนที่แครช/ไฟดับ ไม่มีอะไรล้าง) ให้ล้าง = เริ่มว่าง (ถือว่ารายการร้านอยู่ในหน่วยความจำอย่างเดียว)
-- "สคริปต์เพิ่งถูกโหลดซ้ำ" (/lm rs, /rl, อัปเดตตัวเอง) ต่างจาก "เกมแครช/เปิดเกมใหม่": โหลดซ้ำช่องว่างสั้นมาก ส่วนเปิดเกมใหม่ต้องใช้เวลานาน
-- ไฟล์ alive.txt เขียนเวลาทุก ~5 วินาทีขณะสคริปต์ทำงาน ; ตอนโหลดอ่านค่าเก่าครั้งเดียว ถ้าห่างไม่เกิน 30 วินาที = โหลดซ้ำในเกมเดิม (แผงยังเปิดอยู่ ห้ามล้าง)
LVM_ALIVEF = BASE .. '\\alive.txt'
LVM_LOAD_GAP = (function()
    local f = io.open(LVM_ALIVEF, 'r'); if not f then return nil end
    local t = tonumber(f:read('*a')); f:close()
    return t and (os.time() - t) or nil
end)()
function LVM_aliveTouch()
    local f = io.open(LVM_ALIVEF, 'w'); if f then f:write(tostring(os.time())); f:close() end
end
function LVM_ownStartWipe()
    if LVM_LOAD_GAP and LVM_LOAD_GAP >= -5 and LVM_LOAD_GAP <= 30 then   -- โหลดซ้ำในเกมเดิม: แผงยังเปิดอยู่ ไม่ล้าง
        LVMQ = LVMQ or {}; LVMQ.ownLive = true   -- ร้านที่เก็บไว้เพิ่งยืนยันกับเกมเมื่อไม่กี่วินาทีก่อน ส่งซ้ำต่อได้
        return
    end
    local mine = myNick(); local shop = mine and (myShops())[mine]
    if type(shop) ~= 'table' then return end
    if not next(shop.sell or {}) and not next(shop.buy or {}) and not next(shop._sl or {}) and not next(shop._bsl or {}) then return end
    pcall(LVM_ownWipeSlots)
end
-- เมนูแผง: "[5] Прекратить аренду прилавка" = ปิดร้านทันที (ไม่มีกล่องยืนยัน) -> เอาออกจากตลาดด้วยทางเดียวกับ "ร้านถูกลบ"
-- ; ยืนยัน "Выставить лавку на продажу" (กล่อง 3010) = เปิดร้านใหม่ -> เลิกซ่อน
function LVM_ownMenuResp(id, button, input)
    if button ~= 1 or not ownOpenAt or os.clock() - ownOpenAt > 600 then return end
    local u = cp2u(input)
    if u:find('Прекратить аренду прилавка', 1, true) then
        LVMQ = LVMQ or {}
        LVMQ.closed = true; LVMQ.closedAt = os.clock()
        if ownNote then pcall(ownNote, 'CLOSE (menu 5)') end
        -- เลิกเช่าแผง = ของทั้งหมดกลับเข้ากระเป๋า : ล้างรายการที่จำไว้ ไม่งั้นเปิดแผงใหม่แล้วตั้งของชิ้นเดียวกัน จำนวนไปรวมกับของเก่า (เช่น ×2 กลายเป็น ×3) และมีของเก่าโผล่ในตลาด
        pcall(LVM_ownWipeSlots)
    elseif id == 3010 then
        local mine = myNick(); local shop = mine and (myShops())[mine]
        if type(shop) == 'table' and shop.closed then shop.closed = nil; shop.t = os.time(); dbDirty = true; buildMarket() end
        if ownNote then pcall(ownNote, 'OPEN (confirm)') end
    end
end
-- ข้อความยืนยันจากเกม: "Товар X успешно выставлен на продажу" / "...успешно удален из продажи" ; ไม่มาภายใน 8 วิ = ย้อนการเปลี่ยนแปลง
function LVM_norm(color) return (tonumber(color) or 0) % 4294967296 end
LVM_COLOR_INFO = 0x73B461FF    -- สีข้อความยืนยัน 'Товар ... успешно ...' ของเกม (ยืนยันจากล็อกจริง)
LVM_COLOR_TRADE = 0xAFAFAFFF   -- สีข้อความซื้อขายของเกม (กันคนพิมพ์ข้อความปลอมในแชท)
function LVM_ownShopNow() local mine = myNick(); return mine and (myShops())[mine], mine end
function LVM_ownConfirmMsg(color, text)
    if type(text) ~= 'string' or #text > 600 then return end
    local u = cp2u(text):gsub('{%x%x%x%x%x%x}', '')
    -- เกมปฏิเสธการตั้งของ (ข้อความที่รู้จักเท่านั้น ไม่ใช่ทุก [Ошибка]) -> ทิ้งรายการที่รออยู่ ไม่ต้องย้อนอะไร เพราะยังไม่ได้เพิ่มเข้าร้าน
    local rejected = false
    for _, ph in ipairs({ 'Минимальная стоимость', 'Максимальная стоимость', 'У вас недостаточно', 'Вы слишком далеко от вашей лавки',
            'Вы должны находиться в Гетто', 'Данные товары запрещено продавать не в Центре Гетто', 'Разрешено только в интерьере рынка SIM',
            'Вы не можете добавить на скупку товар на общую сумму' }) do   -- เงินสดไม่พอ (พิสูจน์ 4 ธ.ค. 22:30, สี 0xFF6347FF)
        if u:find(ph, 1, true) then rejected = true; break end
    end
    if rejected and LVM_ownBuyRej then pcall(LVM_ownBuyRej, u) end
    if LVM_ownBuyMsg and not rejected and LVM_ownBuyMsg(color, u) then return end
    if rejected and type(LVMQ) == 'table' and type(LVMQ.ownPA) == 'table' then
        for i = #LVMQ.ownPA, 1, -1 do
            if os.clock() - LVMQ.ownPA[i].t < 6 then
                table.remove(LVMQ.ownPA, i)
            end
        end
        return
    end
    local okA = u:find('успешно выставлен на продажу', 1, true)
    local okR = u:find('успешно удален из продажи', 1, true)
    if not okA and not okR and LVM_norm(color) == LVM_COLOR_INFO then   -- ข้อความถูกแปล/อ่านต้นฉบับไม่ได้: ใช้สี + สิ่งที่รออยู่
        LVMQ = LVMQ or {}
        local pa = type(LVMQ.ownPA) == 'table' and #LVMQ.ownPA > 0
        local pr = type(LVMQ.ownPR) == 'table' and #LVMQ.ownPR > 0
        if pa and not pr then okA = true elseif pr and not pa then okR = true end
    end
    if not okA and not okR then return end
    if LVM_norm(color) ~= LVM_COLOR_INFO then return end   -- กันคนพิมพ์ข้อความปลอมในแชท
    LVMQ = LVMQ or {}
    local nm = u:match('Товар%s+(.-)%s+успешно')
    if okA then
        local list = LVMQ.ownPA
        if type(list) ~= 'table' then return end
        local pick
        for i, e in ipairs(list) do if e.name and u:find(e.name, 1, true) then pick = i; break end end
        pick = pick or 1
        if list[pick] then
            local e = table.remove(list, pick)
            pcall(LVM_ownApplyAdd, e)   -- เกมยืนยันแล้ว: เพิ่มเข้าร้านตอนนี้
        end
        return
    end
    -- ถอดของ: เอาออกจากข้อมูลร้านตอนนี้เอง (ไม่ใช่ตอนกดปุ่ม)
    local shop = LVM_ownShopNow()
    if type(shop) ~= 'table' or type(shop._sl) ~= 'table' then return end
    local list, pick = LVMQ.ownPR, nil
    if type(list) == 'table' then
        for i, e in ipairs(list) do if e.name and u:find(e.name, 1, true) then pick = i; break end end
        pick = pick or (#list > 0 and 1 or nil)   -- ชื่อในข้อความถูกแปลเป็นไทย: ใช้ที่รออยู่เก่าสุด
    end
    local name, price
    if pick then
        local e = table.remove(list, pick); name, price = e.name, e.price
    elseif nm then
        name = nm   -- ไม่มีธงรอ (เช่นอ่านกล่องไม่ได้): ใช้ชื่อในข้อความ ถ้ามีช่องชื่อนี้ช่องเดียวก็เอาออกได้
    else
        return
    end
    local hit
    if price then
        hit = ownSlotsFor(shop._sl, price, name)
    else
        hit = {}
        for sk, e in pairs(shop._sl) do
            local base = tostring(e[1]):match('^(%d+)')
            if base and ITEMNAME[base] == name then hit[#hit + 1] = sk end
        end
        if #hit ~= 1 then return end
    end
    if #hit == 0 then return end
    shop._sl[hit[1]] = nil
    if shop._q then shop._q[hit[1]] = nil end
    ownRecalc(shop)
    if ownNote then pcall(ownNote, 'SELL REMOVED (confirmed) ' .. tostring(name)) end
end
function LVM_ownConfirmTick()
    pcall(LVM_ownBuyTick)
    local L = LVMQ
    if type(L) ~= 'table' then return end
    local now = os.clock()
    local shop = LVM_ownShopNow()
    if type(L.ownPA) == 'table' then
        for i = #L.ownPA, 1, -1 do
            local e = L.ownPA[i]
            if now - e.t > 8 then
                table.remove(L.ownPA, i)
                if ownNote then pcall(ownNote, 'PENDING add expired ' .. tostring(e.name)) end
            end
        end
    end
    if type(L.ownPR) == 'table' then
        for i = #L.ownPR, 1, -1 do
            if now - L.ownPR[i].t > 8 then
                table.remove(L.ownPR, i)
            end
        end
    end
end
-- มีคนซื้อของจากแผงเรา: "<ผู้ซื้อ> купил у вас <ของ (N шт.)>, вы получили <เงิน> от продажи (комиссия P процент(а))"
-- -> ลดจำนวนคงเหลือของช่องนั้น หมดแล้วเอาออก ; ราคาต่อชิ้น = เงินที่ได้ / (1 - ค่าคอม) / จำนวน ใช้เลือกช่องเมื่อมีหลายราคา
function LVM_moneyNum(str) local d = tostring(str or ''):gsub('[^%d]', ''); return tonumber(d) end
-- O2/O3 (3 ธ.ค.): ขายบางส่วนแล้วลด MKDB.ownq (จำนวนที่เจ้าของพิมพ์ไว้) ตามที่ขายจริง ; ถ้าไม่รู้ _q ของช่องนั้น ใช้ค่าใน ownq (ค่าที่เจ้าของพิมพ์เอง ไม่ใช่การเดา)
-- จับคู่เฉพาะ "ราคาเท่ากัน + ชื่อไอเทมตรง" และต้องเจอรายการเดียว ไม่ชัวร์ = ไม่ทำอะไร
function LVM_tradeOwnq(shop, qt, pick, slots, n)
    local e = slots and slots[pick]; if not e then return end
    local base = tostring(e[1]):match('^(%d+)'); local full = base and ITEMNAME[base]
    if not full then return end
    local t, hitk, cnt = ownQtyT(), nil, 0
    for k, m in pairs(t) do
        if type(m) == 'table' and tonumber(m.p) == tonumber(e[2]) and m.name and (m.name == full or (#m.name > 3 and full:sub(1, #m.name) == m.name)) then hitk = k; cnt = cnt + 1 end
    end
    if cnt ~= 1 then
        return
    end
    local m = t[hitk]
    shop[qt] = shop[qt] or {}
    if not shop[qt][pick] and tonumber(m.n) then
        shop[qt][pick] = m.n
    end
    local left = (tonumber(m.n) or 0) - n
    if left <= 0 then t[hitk] = nil else m.n = left end
    dbDirty = true
end
function LVM_chatTrade(color, text)
    if type(text) ~= 'string' or #text > 600 or LVM_norm(color) ~= LVM_COLOR_TRADE then return end
    local u = cp2u(text):gsub('{%x%x%x%x%x%x}', '')
    local who, item, got, pct = u:match('^%s*(.-) купил у вас (.+), вы получили (.-) от продажи %(комиссия (%d+) процент')
    local isBuy = false
    if not item then
        item = u:match('^%s*Вы купили (.-) у игрока .- за .+$')
        isBuy = item ~= nil
    end
    if not item then return end
    local nm, n = item:match('^(.-)%s*%((%d+) шт%.%)$')
    if not nm then nm, n = item, 1 end
    n = tonumber(n) or 1
    local shop = LVM_ownShopNow()
    if type(shop) ~= 'table' then return end
    local function nameOk(slotsTbl, name)
        local out = {}
        for sk, e in pairs(slotsTbl or {}) do
            local base = tostring(e[1]):match('^(%d+)')
            if base and ITEMNAME[base] == name then out[#out + 1] = sk end
        end
        return out
    end
    local nm2 = nm:gsub('%s*%(%+%d+%)$', '')
    local slots, qt = shop._sl, '_q'
    if isBuy then slots, qt = shop._bsl, '_qb' end
    local cand = nameOk(slots, nm); if #cand == 0 then cand = nameOk(slots, nm2) end
    if #cand == 0 then return end
    local pick = cand[1]
    if #cand > 1 then
        local best, bd
        local unit
        if not isBuy and got and pct then
            local g, c = LVM_moneyNum(got), tonumber(pct)
            if g and c and c < 100 and n > 0 then unit = g / (1 - c / 100) / n end
        end
        for _, sk in ipairs(cand) do
            local d = unit and math.abs((slots[sk][2] or 0) - unit) or (slots[sk][2] or 0)
            if not bd or d < bd then bd, best = d, sk end
        end
        pick = best or pick
    end
    do   -- สถิติซื้อขาย (ส่งโดย LVM_statFlush ถ้าเปิดแชร์): ชื่อของ ราคาต่อชิ้น จำนวน ชนิด เท่านั้น ไม่มีชื่อผู้ซื้อ/ผู้ขาย
        local sl = slots[pick]
        local unitp = sl and tonumber(sl[2])
        if unitp and unitp >= 1 then
            LVMQ = LVMQ or {}; LVMQ.statQ = LVMQ.statQ or {}
            if #LVMQ.statQ < 60 then LVMQ.statQ[#LVMQ.statQ + 1] = { item = nm, vid = tostring(sl[1]), price = unitp, count = n, action = isBuy and 'bought' or 'sold', t = os.time() } end
        end
    end
    pcall(LVM_tradeOwnq, shop, qt, pick, slots, n)
    local q = shop[qt] and shop[qt][pick]
    if not q then return end   -- ไม่รู้จำนวนคงเหลือ -> ไม่เดา
    q = q - n
    if q <= 0 then
        slots[pick] = nil; shop[qt][pick] = nil
    else
        shop[qt][pick] = q
    end
    ownRecalc(shop)
    if ownNote then pcall(ownNote, ('TRADE %s x%d -> left %d'):format(tostring(nm), n, math.max(q, 0))) end
end
local ownSellCancel = nil   -- กล่อง "Снятие с продажи" ที่เปิดอยู่ { id, name, price, n, t }
function LVM_ownSellDlg(id, title, text)
    local u = cp2u(text):gsub('{%x%x%x%x%x%x}', '')
    local t = cp2u(title):gsub('{%x%x%x%x%x%x}', '')
    if not (t:find('Снятие с продажи', 1, true) or u:find('снять с продажи', 1, true)) then return end
    local name = u:match('Предмет:%s*([^\n]-)%s*\n')
    if not name or name == '' then name = u:match('^%s*([^\n]-)%s*\n') end   -- ไอเทมบางชนิด (เช่นเคส) บรรทัดแรกเป็นชื่อเฉย ๆ ไม่มีคำว่า Предмет:
    local u2 = u:gsub('(%d)[%.,](%d%d%d)', '%1%2'):gsub('(%d)[%.,](%d%d%d)', '%1%2'):gsub('(%d)[%.,](%d%d%d)', '%1%2')
    local n = tonumber(u2:match('наличии:%s*(%d+)'))
    local pr = tonumber(u2:match('Стоимость:[^%d\n]-(%d+)'))
    if not name or not pr then return end
    ownSellCancel = { id = id, name = name, price = pr, n = n, t = os.clock() }
    local mine = myNick(); local shop = mine and (myShops())[mine]
    if not shop or not n then return end
    local hit = ownSlotsFor(shop._sl, pr, name)
    if #hit == 0 then return end
    shop._q = shop._q or {}
    shop._q[hit[1]] = n   -- จำนวนจริงในช่องนี้
    ownRecalc(shop)
end
function LVM_ownSellResp(id, button)
    local c = ownSellCancel
    if not c or c.id ~= id then return end
    ownSellCancel = nil
    if button ~= 1 or os.clock() - c.t > 300 then return end
    LVMQ = LVMQ or {}; LVMQ.ownPR = LVMQ.ownPR or {}
    LVMQ.ownPR[#LVMQ.ownPR + 1] = { name = c.name, price = c.price, t = os.clock() }   -- รอข้อความ "успешно удален из продажи"
end
-- หน้าต่าง "Покупка предмета" บอก "В наличии: N шт." ของช่องที่คลิก -> ตั้งจำนวนจริงของช่องนั้น แล้วคิดขั้นราคาใหม่
local function applyStock(name, slot, n)
    local shop = (myShops())[name]
    local sk = tostring(slot)
    if not shop or not shop._sl or not shop._sl[sk] or not n or n < 1 then return end
    shop._q = shop._q or {}
    if shop._q[sk] == n then return end
    shop._q[sk] = n
    local list = {}
    for k, e in pairs(shop._sl) do list[#list + 1] = { vid = e[1], price = e[2], q = shop._q[k] } end
    shop.sell, shop.sq, shop.sl = {}, {}, {}
    shopLevels(list, true, shop.sell, shop.sq, shop.sl)
    shop.t = os.time()   -- ให้รอบส่งถัดไปส่งร้านนี้ขึ้น pool อีกครั้ง
    dbDirty = true; buildMarket(); uiDirty = true
end
-- หน้าต่าง "Продажа предмета" (กดช่องรับซื้อของแผงคนอื่น) บอกว่าเขารับกี่ชิ้น -> ตั้งจำนวนของช่องนั้น
local function applyBuyStock(name, slot, n)
    local shop = (myShops())[name]
    local sk = tostring(slot)
    if not shop or not shop._bsl or not shop._bsl[sk] or not n or n < 1 then return end
    shop._qb = shop._qb or {}
    if shop._qb[sk] == n then return end
    shop._qb[sk] = n
    local list = {}
    for k, e in pairs(shop._bsl) do list[#list + 1] = { vid = e[1], price = e[2], q = shop._qb[k] } end
    shop.buy, shop.bq, shop.bl = {}, {}, {}
    shopLevels(list, false, shop.buy, shop.bq, shop.bl)
    shop.t = os.time()
    dbDirty = true; buildMarket(); uiDirty = true
end
local function feedInventory(js)
    local ok, arr = pcall(decodeJson, js)
    if not ok or type(arr) ~= 'table' or not arr[1] then return end
    local d = arr[1]; local data = d.data or {}
    -- เรียนสีพื้นหลังไอเทม (สีช่องของเกม) จากทุกหน้าต่างที่มีไอเทม: กระเป๋า แผงร้าน ฯลฯ
    if type(data.items) == 'table' then
        for _, it in ipairs(data.items) do
            local bg = tonumber(it.background)
            if it.item and bg and bg ~= 0 then
                local hex = string.format('%06X', math.floor((bg % 4294967296) / 256))
                -- เก็บตามระดับดาว (557~t2) เพราะสกินดาวต่างกันมีพื้นต่างกัน; ตีบวกไม่เปลี่ยนสี -> ไม่แยก
                local id = tierKey(makeVid(it))
                MKDB.bg = MKDB.bg or {}
                if MKDB.bg[id] ~= hex and ITEMBG[id] ~= hex then MKDB.bg[id] = hex; dbDirty = true; uiDirty = true end
            end
        end
    end
    if LVM_ownA2 and d.action == 2 then pcall(LVM_ownA2, data) end
    if d.action == 0 and (data.type == BUY_T or data.type == SELL_T) and type(data.items) == 'table' then
        pending = pending or { buy = {}, sell = {}, buyL = {}, sellL = {} }
        local list = data.type == BUY_T and pending.buyL or pending.sellL
        local seen = data.type == BUY_T and pending.buy or pending.sell
        for _, it in ipairs(data.items) do
            if (it.available or 0) ~= 0 and it.item and it.amount then
                local vid = makeVid(it)
                list[#list + 1] = { vid = vid, price = it.amount, text = it.text, slot = tonumber(it.slot) }
                seen[vid] = true
            end
        end
        pending.t = os.clock()
    elseif d.action == 1 then
        pending = pending or { buy = {}, sell = {}, buyL = {}, sellL = {} }
        local nm, mine = tostring(data.name or ''), myNick()
        if mine and (nm == mine or nm:match('%-%s*([%w_]+)%s*$') == mine) then
            -- หน้าจัดการแผงของเราเอง: รายการขาย (13) / รับซื้อ (28) มาก่อนหัวนี้ -> เก็บเป็นร้านชื่อเรา
            if not (next(pending.buy) or next(pending.sell)) and lastAnon and os.clock() - lastAnon.at < 5 then
                pending = lastAnon
            end
            lastAnon = nil
            pending.name = mine; pending.own = true; ownOpenAt = os.clock(); ownMode = 'sell'
        else
            pending.name = nm:match('%-%s*([%w_]+)%s*$')
        end
        pending.t = os.clock()
    end
end

local doMe   -- forward: panelShow เรียกก่อนนิยาม

-- ===== หมายเลขแผงของแต่ละร้าน (แบบ LavkaPrices): เรียนรู้จากป้าย 3 มิติรอบแผง แล้วแชร์เฉพาะ "ชื่อร้าน -> เลขแผง" (ไม่ส่งพิกัด) =====
-- ป้ายหมายเลขแผง ("Лавка №N") อยู่ห่างป้ายพนักงานขาย ("<บทบาท>\n{cccccc}<ชื่อเจ้าของ>") ราว 2.5-3 ม. : จับคู่แบบ "ใกล้ที่สุดทั้งสองทาง" ภายใน 4 ม.
-- ปุ่ม "ไปที่ร้าน" ส่ง /findilavka N เฉพาะตอนผู้เล่นกดเอง (เกมตั้งจุดบนแผนที่ให้ ไม่มีการเก็บหรือส่งพิกัดใด ๆ)
LVM_ST = { lbl = {}, dirty = false, map = {}, pend = {}, nextNet = 0, nextPair = 0, findiAt = -1e9 }
-- @@STALL_PURE_BEGIN@@
-- ข้อความป้าย -> 'o', ชื่อเจ้าของ  |  's', เลขแผง  |  nil
function LVM_stParse(text)
    if type(text) ~= 'string' or #text > 200 then return nil end
    local s
    if text:find('[[u8:', 1, true) then s = text:gsub('%[%[u8:(.-)%]%]', '%1')   -- ถูกสคริปต์แปลไทยทับแล้ว: เป็น UTF-8
    else s = cp2u(text) end                                                       -- ข้อความเดิมจากเกม (cp1251)
    local nick = s:match('{[cC][cC][cC][cC][cC][cC]}%s*([%w]+_[%w_]+)%s*$')
    if nick and #nick >= 3 and #nick <= 24 then return 'o', nick end
    local plain = s:gsub('{%x%x%x%x%x%x}', ''):gsub('%s+', ' ')
    local n = plain:match('Лавка%s*№%s*(%d+)') or plain:match('ร้านค้า%s*№%s*(%d+)') or plain:match('ร้านหมายเลข%s*(%d+)')
    n = tonumber(n)
    if n and n >= 1 and n <= 9999 then return 's', n end
    return nil
end
-- lbl[id] = { k = 'o'|'s', v = ชื่อ|เลข, x, y, z } -> { [ชื่อเจ้าของ] = เลขแผง }  (ต้องใกล้ที่สุดทั้งสองทางและไม่เกิน maxd เมตร)
function LVM_stPair(lbl, maxd)
    local owners, stalls, out = {}, {}, {}
    for _, l in pairs(lbl) do if l.k == 'o' then owners[#owners + 1] = l elseif l.k == 's' then stalls[#stalls + 1] = l end end
    local lim = (maxd or 4) ^ 2
    local function d2(a, b) local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z; return dx * dx + dy * dy + dz * dz end
    for _, o in ipairs(owners) do
        local bs, bd = nil, 1e18
        for _, st in ipairs(stalls) do local d = d2(o, st); if d < bd then bs, bd = st, d end end
        if bs and bd <= lim then
            local bo, bd2 = nil, 1e18
            for _, o2 in ipairs(owners) do local d = d2(o2, bs); if d < bd2 then bo, bd2 = o2, d end end
            if bo == o then out[o.v] = bs.v end
        end
    end
    return out
end
-- @@STALL_PURE_END@@
function LVM_stallLabel(id, pos, text)
    local k, v = LVM_stParse(text)
    if not k or type(pos) ~= 'table' then
        if LVM_ST.lbl[id] then LVM_ST.lbl[id] = nil; LVM_ST.dirty = true end
        return
    end
    LVM_ST.lbl[id] = { k = k, v = v, x = pos.x, y = pos.y, z = pos.z }
    LVM_ST.dirty = true
end
function LVM_stallLabelDel(id) if LVM_ST.lbl[id] then LVM_ST.lbl[id] = nil; LVM_ST.dirty = true end end
-- @@STALL_SEED_BEGIN@@
-- ป้ายที่มีอยู่แล้วก่อนสคริปต์โหลด/ก่อนเดินเข้าใกล้ จะไม่มีเหตุการณ์ "สร้างป้าย" ซ้ำ: อ่านตารางป้ายของเกมเป็นระยะ (ทุก 20 วินาที)
-- ปลอดภัย: เช็ก sampIs3dTextDefined ก่อนอ่านทุกใบเสมอ (อ่าน id ที่ไม่มีอยู่ทำให้เกมเด้ง) ; ใช้ตารางที่อ่านได้เป็นความจริงแทนของเดิม (ป้ายที่หายไปไม่ค้าง)
function LVM_stSeed()
    if type(sampIs3dTextDefined) ~= 'function' or type(sampGet3dTextInfoById) ~= 'function' then return end
    local ST = LVM_ST
    if os.clock() < (ST.seedAt or 0) then return end
    ST.seedAt = os.clock() + 20
    local new, n = {}, 0
    for id = 0, 2047 do
        local okd, isdef = pcall(sampIs3dTextDefined, id)
        if okd and isdef then
            local ok, text, color, x, y, z = pcall(sampGet3dTextInfoById, id)
            if ok and type(text) == 'string' and x then
                local k, v = LVM_stParse(text)
                if k then new[id] = { k = k, v = v, x = x, y = y, z = z }; n = n + 1 end
            end
        end
    end
    ST.lbl = new; ST.dirty = true
end
-- @@STALL_SEED_END@@
-- เลขแผงของร้าน (ชื่อเจ้าของ): ที่เรียนรู้เองในเครื่อง (สดสุด) ก่อน แล้วค่อยของกองกลาง
function LVM_stUid(name)
    local ST = LVM_ST
    if not viewSrv then
        local m = ST.map[serverKey()]; local e = m and m[name]
        if e and os.time() - e.t < 86400 then return e.n end
    end
    local p = POOL[name]
    return type(p) == 'table' and tonumber(p.uid) or nil
end
-- ผู้เล่นกดปุ่ม "ไปที่ร้าน" เอง: ทำเครื่องหมายของเราเองบนแผนที่/เรดาร์ที่แผงนั้น (จะหายเองเมื่อเดินไปถึง) ;
-- ถ้ายังไม่รู้ตำแหน่งแผง -> ใช้คำสั่งของเกม /findilavka ให้ (เฉพาะตอนผู้เล่นกดเอง)
function LVM_markStall(n)
    n = tonumber(n)
    if not n or n < 1 or n > 9999 or n ~= math.floor(n) then return end
    local ST = LVM_ST
    if os.clock() - ST.findiAt < 2 then return end
    ST.findiAt = os.clock()
    if viewSrv then return end
    pcall(sampSendChat, '/findilavka ' .. n)   -- รุ่นปล่อย: ต้นฉบับของเกมตั้งจุดให้เอง (เฉพาะตอนผู้เล่นกดเอง)
end




-- ===== CEF transport (ฝัง JS เข้าหน้าเกม) =====
local function cefEval(code)
    if #code > 32700 then return end
    if MOB then return MOB.eval(code) end --@@MOB@@
    local bs = raknetNewBitStream()
    raknetBitStreamWriteInt8(bs, 17); raknetBitStreamWriteInt32(bs, 0)
    raknetBitStreamWriteInt16(bs, #code); raknetBitStreamWriteInt8(bs, 0)
    raknetBitStreamWriteString(bs, code)
    raknetEmulPacketReceiveBitStream(220, bs); raknetDeleteBitStream(bs)
end
local B64 = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64(data)
    local out, blocks = {}, {}
    for i = 1, #data, 3 do
        local a, b, c = data:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
        out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1) ..
            (b and B64:sub(c3 + 1, c3 + 1) or '=') .. (c and B64:sub(c4 + 1, c4 + 1) or '=')
        if #out == 4096 then blocks[#blocks + 1] = table.concat(out); out = {} end
    end
    blocks[#blocks + 1] = table.concat(out)
    return table.concat(blocks)
end
local function jsText(str)   -- UTF-8 -> ปลอดภัยใน '...' (non-ASCII -> \uXXXX)
    local out, i, n = {}, 1, #str
    while i <= n do
        local c = str:byte(i); local cp, len
        if c < 0x80 then cp, len = c, 1
        elseif c < 0xE0 then cp, len = (c % 0x20) * 0x40 + (str:byte(i + 1) or 0) % 0x40, 2
        elseif c < 0xF0 then cp, len = (c % 0x10) * 0x1000 + (str:byte(i + 1) or 0) % 0x40 * 0x40 + (str:byte(i + 2) or 0) % 0x40, 3
        else cp, len = 0x3F, 4 end
        if cp < 0x80 then
            local ch = string.char(cp)
            if ch == '\\' then ch = '\\\\' elseif ch == "'" then ch = "\\'" elseif ch == '\n' then ch = '\\n' elseif ch == '\r' then ch = '' end
            out[#out + 1] = ch
        else out[#out + 1] = string.format('\\u%04X', cp) end
        i = i + len
    end
    return table.concat(out)
end
-- ส่งสตริง UTF-8 ก้อนใหญ่ข้ามไปหน้าเว็บผ่าน base64 (ไทย/รัสเซียไม่เพี้ยน) แล้วเรียก applyFn(decoded)
local function sendBig(varName, applyJs, utf8)
    local enc = b64(utf8)
    cefEval('window.' .. varName .. "='';")
    local i = 1
    while i <= #enc do
        local j = math.min(#enc, i + 24000 - 1)
        cefEval('window.' .. varName .. "+='" .. enc:sub(i, j) .. "';")
        i = j + 1
    end
    local chk, tag, stk = '', '', ''
    cefEval('try{' .. chk .. 'var __b=atob(window.' .. varName .. '),__a=new Uint8Array(__b.length);for(var __i=0;__i<__b.length;__i++)__a[__i]=__b.charCodeAt(__i);var __s=new TextDecoder("utf-8").decode(__a);' .. applyJs ..
        '}catch(e){try{cef.SendMessage("lvm|err:"+' .. tag .. 'String(e.message).split(", ").join(";")' .. stk .. ',0)}catch(x){}}window.' .. varName .. "='';")
end


local function loadPanel()
    if MOB then return MOB.load() end --@@MOB@@
    local f = io.open(RES, 'rb')
    if not f then msg('nores'); return false end
    local raw = f:read('*a'); f:close()
    -- ล้างของเก่าทิ้งก่อน กันหน้าเกมแคช UI/CSS เวอร์ชันเดิมไว้
    cefEval("try{if(window.LVM&&LVM.hide)LVM.hide();window.LVM=null;var s=document.getElementById('lvmStyle');if(s)s.remove();var r=document.getElementById('lvmRoot');if(r)r.remove();}catch(e){}")
    sendBig('__lvmSrc', '(0,eval)(__s)', raw)
    return true
end
local function pushProfile()
    -- โปรไฟล์ + ค่าที่เมนูในหน้าใช้ (เวอร์ชันสคริปต์ / แชร์ข้อมูลเปิดอยู่ไหม)
    local p = {}; for k, v in pairs(profile) do p[k] = v end
    p.ver = tostring(thisScript().version or ''); p.share = tonumber(cfg.main.share) == 1
    cefEval("if(window.LVM)LVM.profile('" .. jsText(encodeJson(p)) .. "')")
    if STATIC and CLOG then sendBig('__lvmCfg', 'if(window.LVM&&LVM.cfg)LVM.cfg(__s)', '{"clog":' .. CLOG .. '}') end   -- ส่ง changelog ที่ฝังไว้ให้หน้าประวัติ (แบ่งชิ้น: ก้อนยาว)
    if LVMQ and LVMQ.updJs then cefEval("if(window.LVM&&LVM.cfg)LVM.cfg('" .. LVMQ.updJs .. "')") end   -- ต้องอัปเดต (min_version)
    if LVMQ and LVMQ.latestSeen and not STATIC then cefEval("if(window.LVM&&LVM.cfg)LVM.cfg('{\"latest\":\"" .. LVMQ.latestSeen .. "\"}')") end   -- รุ่นล่าสุดที่รู้จากข้อมูลตลาด (เปิดหน้าต่างใหม่ก็เห็นจุดแดงทันที)
    if LVMQ and LVMQ.newVer then cefEval("if(window.LVM&&LVM.newver)LVM.newver('" .. jsText(encodeJson(LVMQ.newVer)) .. "')") end   -- รุ่น static: แจ้งเวอร์ชันใหม่ (ตรวจผ่าน arz-wiki)
end
-- การ์ดเซิร์ฟเวอร์ในหน้า: ชื่อเซิร์ฟ (hostname, เอาแค่ตัวอักษรละติน) / จำนวนร้านในพูล / ดึงล่าสุดเมื่อไหร่
local lastPullAt = 0
local PULL_EVERY = 600   -- ดึงราคาจาก pool ทุก 10 นาที (หน้าแสดงวงนับถอยหลัง)
local lastSrvJs, lastRowsJson   -- ส่งเข้าหน้าเฉพาะตอนข้อมูลเปลี่ยน (ส่งซ้ำ = หน้ากะพริบ)
local function pushServer()
    local ok, nm = pcall(sampGetCurrentServerName)
    if ok and nm then
        nm = tostring(nm):gsub('[^\32-\126]', ''):gsub('%s+', ' ')
    else
        nm = ''
    end
    local c = 0; for _ in pairs(mergedShops()) do c = c + 1 end   -- ร้านทั้งหมดที่ใช้แสดง (กองกลาง + ที่เครื่องเราเห็นเอง)
    local js = "if(window.LVM&&LVM.server)LVM.server('" .. jsText(encodeJson({ name = viewSrv and '' or nm, key = viewKey(), own = serverKey(),
        view = viewSrv and 1 or 0, shops = c, t = lastPullAt, every = PULL_EVERY, now = os.time(),
        gate = pullOk() and 0 or 1 })) .. "')"
    if js == lastSrvJs then return end
    lastSrvJs = js
    cefEval(js)
end
-- ค่าจากเซิร์ฟเวอร์เรา: ที่อยู่รูป + แก้หมวดรายชิ้น (หน้าเว็บมีค่าเริ่มต้นอยู่แล้ว ถ้ายังไม่ได้ก็ใช้ได้)
local cfgJs, lastCfg, cfgDl = nil, -1e9, nil   -- cfgDl = ลิงก์ดาวน์โหลดเวอร์ชันใหม่ (จาก /config)
-- cfgJs = ข้อความ JSON ของ /config (ใหญ่ ~40KB เพราะมีประวัติเวอร์ชัน): ส่งแบบแบ่งชิ้นเหมือนข้อมูลก้อนใหญ่อื่น (คำสั่งเดียวยาวเกินเพดานของเกม -> หายเงียบ ทำให้หน้าไม่รู้เลขรุ่นล่าสุด)
local function pushCfg() if cfgJs then sendBig('__lvmCfg', 'if(window.LVM&&LVM.cfg)LVM.cfg(__s)', cfgJs) end end
-- ตัวอ่านเลขไบต์ (ใช้กับตัวอ่านซิปของ itembadge ด้วย) 
LVM_EMOJI = { cache = {} }
function LVM_emU32(s, i) local a, b, c, d = s:byte(i, i + 3); return (a or 0) + (b or 0) * 256 + (c or 0) * 65536 + (d or 0) * 16777216 end
function LVM_emU16(s, i) local a, b = s:byte(i, i + 1); return (a or 0) + (b or 0) * 256 end
local function pushStatus(t)
    cefEval("if(window.LVM)LVM.status('" .. jsText(tostring(t or '')) .. "')")
end
-- สถานะการดึงกองกลาง ให้หน้าเล่นอนิเมชัน: run / ok (n ร้าน) / err
local lastManualPull = -1e9
local function pushPull(s, n)
    if panelOpen then cefEval("if(window.LVM&&LVM.pull)LVM.pull('" .. jsText(encodeJson({ s = s, n = n or 0 })) .. "')") end
end
local function pushRows()
    local rows, n, ng = {}, 0, 0
    pcall(LVM_pushRst)
    pcall(LVM_errTick, true)
    for _, e in ipairs(MARKET) do
        if e.gone then
            ng = ng + 1
            if ng <= 2500 then
                rows[#rows + 1] = { vid = e.vid, base = e.base, name = e.name, grade = e.grade ~= '' and e.grade or nil, bg = bgOf(e.vid),
                    gone = 1, gd = e.goneDay, gs = e.goneSell, gb = e.goneBuy, ty = ITEMTYPE[tostring(e.base)] }
            end
        else
            n = n + 1
            if n <= 2000 then   -- หน้าเว็บแบ่งหน้าเอง (20 ใบ/หน้า)
                rows[#rows + 1] = { vid = e.vid, base = e.base, name = e.name, grade = e.grade ~= '' and e.grade or nil, bg = bgOf(e.vid),
                    sell = e.sellMin, sellShop = e.sellShop, sellCnt = e.sellCnt,
                    buy = e.buyMax, buyShop = e.buyShop, buyCnt = e.buyCnt,
                    ns = e.ns, nb = e.nb, med = e.med, st = e.sellT, bt = e.buyT, ty = ITEMTYPE[tostring(e.base)] }
            end
        end
    end
    local json = encodeJson(rows)
    uiDirty = false
    if json == lastRowsJson then return end   -- เหมือนเดิม = ไม่ต้องวาดการ์ดใหม่
    lastRowsJson = json
    sendBig('__lvmD', 'if(window.LVM)LVM.rows(__s)', json)
end
-- หน้ารายละเอียดไอเทม: ทุกร้านที่ขาย (ถูก->แพง) และรับซื้อ (แพง->ถูก) ของไอเทม vid นี้ (ข้อมูลตลาดล้วน)
local function pushItem(vid)
    vid = tostring(vid)
    -- ทุกร้านของไอเทมนี้ทุกระดับ (ตีบวก +N / ดาว ★N) แต่ละแถวบอก vid ของชิ้นนั้น
    local base = vid:match('^(%d+)') or vid
    local sells, buys = {}, {}
    local function same(k) k = tostring(k); return k == base or k:sub(1, #base + 1) == base .. '~' end
    for name, s in pairs(mergedShops()) do
        if type(s) == 'table' then
            -- 1 แถวต่อราคา (ร้านเดียววางหลายราคาได้); ร้านที่ส่งมาแบบเก่าไม่มี sl/bl = 1 แถวจากราคาดีสุด
            local function add(out, best, bq, lv)
                for k, p in pairs(type(best) == 'table' and best or {}) do
                    if same(k) and tonumber(p) then
                        local L = type(lv) == 'table' and lv[k]
                        if type(L) == 'table' and L[1] then
                            for _, e in ipairs(L) do
                                if type(e) == 'table' and tonumber(e[1]) then
                                    out[#out + 1] = { shop = name, vid = tostring(k), price = tonumber(e[1]), cnt = tonumber(e[2]) or 1, t = tonumber(s.t) }
                                end
                            end
                        else
                            out[#out + 1] = { shop = name, vid = tostring(k), price = tonumber(p), cnt = (bq and tonumber(bq[k])) or 1, t = tonumber(s.t) }
                        end
                    end
                end
            end
            add(sells, s.sell, s.sq, s.sl)
            add(buys, s.buy, s.bq, s.bl)
        end
    end
    -- ราคาเท่ากัน: เรียงตามชื่อร้าน (ลำดับนิ่ง ไม่สลับไปมาทุกครั้งที่เปิด)
    table.sort(sells, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.shop < b.shop end)
    table.sort(buys, function(a, b) if a.price ~= b.price then return a.price > b.price end return a.shop < b.shop end)
    for _, r0 in ipairs(sells) do local okU, u = pcall(LVM_stUid, r0.shop); if okU then r0.uid = u end end   --@@MOB@@
    for _, r0 in ipairs(buys) do local okU, u = pcall(LVM_stUid, r0.shop); if okU then r0.uid = u end end   --@@MOB@@   -- ร้านรับซื้อก็มีปุ่ม "ไปที่ร้าน"
    sendBig('__lvmI', 'if(window.LVM)LVM.item(__s)', encodeJson({ vid = vid, sell = sells, buy = buys }))
end



local function setCursor(on)
    if MOB then return MOB.cursor(on) end --@@MOB@@
    -- Arizona CEF: window.executeEvent('cef.toggleServerCursor', `[แสดง, ล็อกกล้อง]`)  (arg เป็น backtick JSON)
    local a = on and '[true, true]' or '[false, false]'
    cefEval("try{window.executeEvent('cef.toggleServerCursor', `" .. a .. "`)}catch(e){}")
end
local function panelShow()
    if not loadPanel() then return end
    LVMQ = LVMQ or {}
    if os.clock() - (LVMQ.openChk or -1e9) > 300 then LVMQ.openChk = os.clock(); lastCfg = -1e9; LVMQ.arzAt = 0 end   -- เปิดหน้าต่าง = เช็กเวอร์ชันใหม่ทันที (จำกัด 5 นาทีครั้ง: คนเปิดปิดรัวก็ไม่ยิงถี่)
    lastSrvJs, lastRowsJson = nil, nil   -- เปิดใหม่ = หน้าว่าง ต้องส่งให้ครบ
    pushProfile()   -- ตั้งโปรไฟล์ก่อน show จะได้เรนเดอร์หน้าถูกเลย (ล็อกอินค้าง=เข้าตลาดเลย ไม่แว้บหน้าล็อกอิน)
    cefEval("if(window.LVM)LVM.show('" .. lang .. "')")
    pushCfg(); pushRows(); pushServer()
    panelOpen = true
    setCursor(true)
    if profile.connected and tostring(cfg.main.code or '') ~= '' then doMe() end   -- ตรวจรหัสซ้ำเงียบๆ (ยังใช้ได้=อยู่ต่อ, โดนแบน=เด้งออก)
end
local function panelHide()
    cefEval('if(window.LVM)LVM.hide()'); panelOpen = false
    setCursor(false)
end
local function panelToggle() if panelOpen then panelHide() else panelShow() end end

-- ===== มือถือ: ส่งต่อหน้าเว็บผ่านโมดูล webviews ของ NeoMLoader (ไม่มี CEF ของเกม) =====
-- Lua -> หน้า : wv.executeJS ; หน้า -> Lua : console.log('LVM:...') แล้วมาที่ wv.onAction (type=WV_ANSWER)
if MOB then
    local WV_ID = 91
    local wv, wvReady, wvMade = nil, false, false
    local queue = {}
    local function getWv()
        if wv then return wv end
        for _, name in ipairs({ 'webviews', 'webviews.init', 'lib.webviews' }) do
            local ok, m = pcall(require, name)
            if ok and type(m) == 'table' then wv = m; break end
        end
        if wv then MOB.neom = true end   -- มีโมดูล webviews = NeoMLoader (ใช้รายงานแพลตฟอร์ม)
        if wv and not MOB.cleaned then MOB.cleaned = true; pcall(wv.deleteBrowser, WV_ID) end   -- ล้างหน้าต่างค้างจากรอบก่อน
        return wv
    end
    local function flush()
        if not (wv and wvReady) then return end
        local q = queue; queue = {}
        for _, js in ipairs(q) do pcall(wv.executeJS, WV_ID, js) end
    end
    local function onAction(a)
        if type(a) ~= 'table' then return a end
        local t, m = a.type, a.msg
        if t == 'WV_ANSWER' and type(m) == 'string' and m:sub(1, 4) == 'LVM:' then
            pcall(LVM_FROMPAGE, m:sub(5))
        elseif t == 'WV_LOADED' then
            wvReady = true; flush()
        elseif t == 'WV_ERROR' then
            print('[LavkaMarket] webview error: ' .. tostring(m))
            if m == 'FILE_NOT_FOUND' then wvMade = false end
        end
        return a
    end
    function MOB.eval(code)
        if code:find('lvm|inf:', 1, true) then return end   -- ตัวอ่านหน้าต่างข้อมูลไอเทมของ PC (CEF ของเกม) ไม่ใช้บนมือถือ
        if not getWv() then return end
        if wvReady then pcall(wv.executeJS, WV_ID, code)
        else queue[#queue + 1] = code; if #queue > 400 then table.remove(queue, 1) end end
    end
    function MOB.load()
        if not getWv() then msg('nores'); return false end
        wv.onAction = onAction
        if wvMade then return true end
        local f = io.open(RES, 'rb')
        if not f then msg('nores'); return false end
        local js = f:read('*a'); f:close()
        js = js:gsub('</script', '<\\/script')
        local html = '<!doctype html><html><head><meta charset="utf-8">'
            .. '<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">'
            .. '<style>html,body{margin:0;height:100%;background:transparent;overflow:hidden}</style></head><body>'
            .. '<script>window.LVM_MOBILE=1;window.cef={SendMessage:function(m,u){console.log("LVM:"+m)}};window.executeEvent=function(){};</script>'
            .. '<script>' .. js .. '</script></body></html>'
        local out = BASE .. '\\web\\mobile.html'
        local fo = io.open(out, 'wb')
        if not fo then msg('nores'); return false end
        fo:write(html); fo:close()
        wvReady, queue = false, {}
        pcall(wv.deleteBrowser, WV_ID)   -- เคลียร์หน้าเก่าที่ค้างจากรอบก่อน (รีสคริปต์/แครช) ไม่งั้น createBrowser จะไม่ทำอะไรและได้หน้ารุ่นเก่า
        local w, h = 1920, 1080
        local okR, rw, rh = pcall(getScreenResolution)
        if okR and tonumber(rw) and tonumber(rh) then w, h = rw, rh end
        pcall(wv.createBrowserFromFile, WV_ID, 'LavkaMarket/web/mobile.html')
        pcall(wv.setPos, WV_ID, 0, 0)
        pcall(wv.setSize, WV_ID, w, h)
        pcall(wv.showCloseButton, WV_ID, false)
        pcall(wv.setClickable, WV_ID, true)
        pcall(wv.setVisible, WV_ID, true)
        wvMade = true
        pcall(MOB.front)
        return true
    end
    -- ซ่อน/คืน HUD เดิมของเกมตอนเปิด/ปิดหน้าต่าง: เรียก GTASA.setUIElementVisible(รหัสองค์ประกอบ, แสดงไหม) ผ่าน JNI
    -- ค่าเริ่มต้นซ่อนเฉพาะ HUD (รหัส 8) ; ปรับได้ด้วย /lm hud 8,40 | /lm hud off ; ดูรหัสองค์ประกอบ: /lm hud try <รหัส> <0|1>
    local function hudList()
        local s = tostring(cfg.main.mobhide or 'off')
        local t = {}
        if s ~= 'off' then for n in s:gmatch('%d+') do t[#t + 1] = tonumber(n) end end
        return t
    end
    local function hudCall(id, show)
        local ok1, envu = pcall(require, 'android.jnienv-util')
        local ok2, jraw = pcall(require, 'android.jni-raw')
        if not (ok1 and ok2 and jraw.activity) then print('[LavkaMarket] hud: no JNI (' .. tostring(envu) .. ' / ' .. tostring(jraw) .. ')'); return false end
        local ok, err = pcall(envu.CallVoidMethod, jraw.activity, 'setUIElementVisible', '(IZ)V', ffi.cast('jint', id), show and true or false)
        print('[LavkaMarket] hud id=' .. tostring(id) .. ' show=' .. tostring(show) .. ' -> ' .. tostring(ok) .. (ok and '' or (' ' .. tostring(err))))
        return ok
    end
    -- วิธีที่สอง: บอกเกมว่า "มี UI รหัสนี้เปิดอยู่" (GTASA.viewShownStatusChangedWrapper) เหมือนตอนเปิดหน้าต่างเควสต์ที่เกมซ่อน HUD เอง
    local function shownList()
        local t = {}
        for n in tostring(cfg.main.mobshown or ''):gmatch('%d+') do t[#t + 1] = tonumber(n) end
        return t
    end
    local function shownCall(id, shown)
        local ok1, envu = pcall(require, 'android.jnienv-util')
        local ok2, jraw = pcall(require, 'android.jni-raw')
        if not (ok1 and ok2 and jraw.activity) then return false end
        local ok, err = pcall(envu.CallVoidMethod, jraw.activity, 'viewShownStatusChangedWrapper', '(IZ)V', ffi.cast('jint', id), shown and true or false)
        print('[LavkaMarket] shown id=' .. tostring(id) .. ' shown=' .. tostring(shown) .. ' -> ' .. tostring(ok) .. (ok and '' or (' ' .. tostring(err))))
        return ok
    end
    function MOB.hud(show)
        for _, id in ipairs(hudList()) do hudCall(id, show) end
        for _, id in ipairs(shownList()) do shownCall(id, not show) end   -- show=false (หน้าต่างเปิด) -> shown=true
    end
    MOB.shownCall = shownCall
    -- ตัวช่วย Java ขนาดเล็ก (lvm/Ui, jar 852 ไบต์ ฝังในสคริปต์): ดัน WebView ของ webviews ขึ้นบนสุดของหน้าจอเกม = อยู่เหนือ HUD ทั้งหมด
    -- ต้องรันบนเธรด UI ของ Android ซึ่ง Lua ทำเองไม่ได้ จึงใช้คลาส Runnable ใน jar นี้ (โหลดผ่าน NeoMLoader InjectJar)
    local LVM_UIJAR = "PK\003\004\020\000\000\000\008\000\000\000!\0926\024\024CH\004\000\000\164\007\000\000\011\000\000\000classes.dex\141\149M\140\020E\020\199\127\213U=\223\187;\204.\176.\008\195\002\186\010\238,\017#:\196\004\017\204$\029!\184\187D\228`\239N34\206\214\012==\203rQ8q\128\196x\245\168\028L\140\009\137\137\225`\188\025\019\227A\140\135\189\152pPN\030L4\145\003\201\152\234\169\025\134\196\131\149t\255_\191\174z\031\255\238\247^=\216\200-\188\2482\015\010\141\237wn\221\251\233\211\207V\190\1918y\227\222\194\195\031>\250\226\144w\243v\026\218\192\198\242\225\018v\1694\188@_?\014\236\019P\004\206\011p\128\157\014l\005\014: \128_\028\184\163\224o\167\127=r\160\231\128#!%!'aV\194Q\009\167$\212%| \225c\009\159K\248F\194\207\018\030H\248S\194_\018\254\145\240H\130P\176K\193\030\005\251\021\028P0\175\224\136\130E\005+\010.)\216P\240\161\130\155\010>Qp[\193\151\010\190R\240\181\130o\021|\167\224G\005\155\010~U\240\135\130\135\170\159\131\011\164\1284\144\001\178@\014\200\003\005`\204r1A\159\011\147\19197X\146>7\007]PV\206XYZ\217\160\178{\028\235\207,\199\250\194\2186\254\204\218b\2297\092(Y\249\176\251X\1918\034\031\029\145=\023&\173\188\207\133\2376\254i\023\182Y\185\232\154\220\004\2116\199}I>\138\167\019,\240|\1309\014&\241\153\019\006\005O%\232p \201K\242L\146S\154\029\009\135\138\221\150\203r\130y\230\146<S\204&\188\026v\013\186\236Ir\158`g\226\223\176m0\195.\139{\019\028g\191}~6\1934\207\217x\133\253N&\215^\175\2153\231\239[BSGC\029\198\175!j\008\015\199\171\225x\030\219<_\215\163VX\175\248\237v\229\216j\028\174\135\241\213*\211C\253jK\199\129\142+\181\004\170l\025\190\209A\092Y\138\194*\147C\213z\024\092\169,\135\193\149Q\011C\229\155Q\171\2196\022.\249\235~\165\233\235F\229x\211\239t\170l\029Q\157\216X\013\218q\216\210UJ#\234S+\151\130\213\184\202\212\136\238LWk\127\165\025<\185\243\2378\010u\163J\198k\174\175U\150\194*b\025g\217C.{5s\243\216q6X1\017u\230\023#_w\218~\020\232\216\234\016\231p\206y\168s\158\231!|2~\189~\178\2337:\204\216\148\230\195\132\140y\127\213\1969\191\092;q\150\194\138\241\186\216:\025\181tL*\184\220\245\155\029\010\023B]7V_\191Z\171\227^H^\230\026A|\252b\216\172\031\139\025\027\200\199[]\029\1471\143\134\019\210\141 ~\203_\011P\230\187!\214H\181\218\129\174i\220\182\031u\002\220v7j\004\228\162`\173\181\030$\145\203\168\171\025\139\186\250\148^\010\023/F\129_'\215\009\226\211\254\234\251~#`\172\019\251Q<\248\202\253\255%7\242\223H\251\127\231\134\245'\135\245l\158\133\189\212\136l\174\172EgX\247\143\207\025\187\237\162\169\186w\005\188\227\008\198\147\183\198\151Y\198\215,yJ\162\1890AY\232\178\192a\0281\210I\132\2373\233\017\203\166\182fq\152\0173\092.\154j*8\237\005I\209\209e\151\211l\149\020uY\177\128.;(J\197\009\198(%\189\202\172m\198\131HO\255g,[\158\140%\139\193\254:\013L\153j\023\139\215A\151\147\206 v\011\023]4\251r\206\153\027\130W\210eJ\242\165\189Ut9\195!\010J\023\199P\020\092]\204\227RpgRS\232\2428\0019\247\136\155B\023\211(\230f7\165\020s\191mJ\167\247\170\220\249?O\187\232r\142clJ\217\155\251}\028\028WP\018\165\137\235\215\212\253\156\200^\203\139\236\237\188\200\222\205\139\236\173\194\148\184S\232\247\187\001\183\003\028\2047\147\235`\198\025n\006sn\208\195\205\1723\253l0\239L\139\025\204<\167\220\183cf\158(\2469M\250|\177\191\231\188\011\162\220?\243\158m\138F\159\244)\187\199\204\218\127\001PK\001\002\020\000\020\000\000\000\008\000\000\000!\0926\024\024CH\004\000\000\164\007\000\000\011\000\000\000\000\000\000\000\000\000\000\000\128\001\000\000\000\000classes.dexPK\005\006\000\000\000\000\001\000\001\0009\000\000\000q\004\000\000\000\000"
    local uiCls = nil
    local function uiHelper()
        if uiCls ~= nil then return uiCls end
        uiCls = false
        local ok1, envu = pcall(require, 'android.jnienv-util')
        local ok2, jraw = pcall(require, 'android.jni-raw')
        if not (ok1 and ok2 and jraw.activity) then return false end
        local dir = DIR .. '/lib/lvm'
        mkdir(dir)
        local path = dir .. '/LvmUi.jar'
        local f = io.open(path, 'rb'); local cur = f and f:read('*a') or ''; if f then f:close() end
        if cur ~= LVM_UIJAR then local fo = io.open(path, 'wb'); if fo then fo:write(LVM_UIJAR); fo:close() end end
        local ok, code, class = pcall(envu.InjectJar, path, 'lvm/Ui', 'init', '(Landroid/app/Activity;)V', jraw.activity)
        if ok and code and class then uiCls = { class = class, envu = envu, act = jraw.activity }
        else print('[LavkaMarket] ui helper: inject failed ' .. tostring(code) .. ' ' .. tostring(class)) end
        return uiCls
    end
    function MOB.front()
        local u = uiHelper(); if not u then return false end
        local ok, err = pcall(u.envu.CallStaticVoidMethod, u.class, 'front', '(Landroid/app/Activity;)V', u.act)
        if not ok then print('[LavkaMarket] ui front failed: ' .. tostring(err)) end
        return ok
    end
    -- เปิดลิงก์บนมือถือ: Discord มีแอปก็เข้าแอป ไม่มีแอปค่อยเข้าเว็บ
    function MOB.openLink(u)
        u = tostring(u or '')
        local target = nil
        local q = u:match('^https://discord%.com/oauth2/authorize(%?.*)$')
        if q then target = 'discord://action/oauth2/authorize' .. q
        elseif u:match('^https://discord%.gg/') or u:match('^https://discord%.com/invite/') then target = u end
        if target then
            local uh = uiHelper()
            local okE, env = pcall(require, 'android.jnienv')
            if uh and okE then
                local ok, r = pcall(uh.envu.CallStaticBooleanMethod, uh.class, 'openIn', '(Landroid/app/Activity;Ljava/lang/String;Ljava/lang/String;)Z', uh.act, env.NewStringUTF('com.discord'), env.NewStringUTF(target))
                if ok and (r == true or (tonumber(r) or 0) ~= 0) then return true end
            end
        end
        pcall(function() if rawget(_G, 'openLink') then _G.openLink(u) else pcall(ffi.cdef, 'void _Z12AND_OpenLinkPKc(const char* link);'); ffi.C._Z12AND_OpenLinkPKc(u) end end)
        return false
    end
    function MOB.purge()   -- ลบ WebView ที่ค้างจากสคริปต์รอบก่อน (หลังรีโหลดโมดูลใหม่เป็นสำเนาคลาสแยก ลบของเก่าผ่านโมดูลไม่ได้ ต้องลบจากโครงสร้างหน้าจอ)
        local u = uiHelper(); if not u then return false end
        return pcall(u.envu.CallStaticVoidMethod, u.class, 'purge', '(Landroid/app/Activity;)V', u.act)
    end
    -- ===== เก็บข้อมูลร้านบนมือถือ =====
    -- เกมมือถือส่งข้อมูลร้านเข้าหน้า UI ในรูปแพ็กเก็ตบีบอัดแบบเฉพาะ (อ่านตรง ๆ ไม่ได้) แต่เกมเขียนข้อความที่ถอดรหัสแล้วลง logcat ของตัวเอง:
    --   sendFrontendMessage: name:ARIZONA_GLOVO, id:60, subID:S   (บรรทัดถัดไป)  JSON: {...}
    -- ชุดข้อมูลเหมือนฝั่ง PC (type 13 = รายการขาย, 28 = รับซื้อ, subID 1 = {"name":"Торговая лавка - <เจ้าของ>"}) ; สคริปต์อ่าน logcat ของแอปเราเอง
    -- (เฉพาะแท็กของเกม) แล้วป้อนให้ feedInventory ตัวเดิม ไม่เก็บ/ไม่ส่ง/ไม่พิมพ์บรรทัดอื่นใด (ทิ้งทั้งหมดยกเว้นรายการร้านที่แกะได้)
    local lcChan, lcThread, lcCur = nil, nil, nil
    local lcN, lcG, lcF, lcErr, lcLog, lcSamp, lcT = 0, 0, 0, nil, -1, {}, 0   -- ตัวนับสำหรับดีบัก (จำนวนบรรทัด/ข้อความร้าน/ที่ป้อนสำเร็จ)
    local function lcStart()
        if lcThread ~= nil then return end
        lcThread = false
        if not okEffil then return end
        pcall(os.execute, "pkill -f 'logcat -T 1 -v raw -s GTASAMainClass' 2>/dev/null")   -- เก็บกวาดตัวอ่านเก่าจากสคริปต์รอบก่อน (รีโหลด)
        local ok, err = pcall(function()
            lcChan = effil.channel()
            lcThread = effil.thread(function(chan)
                local f = io.popen('logcat -T 1 -v raw -s GTASAMainClass:I TAG_LAVKASEND:D 2>/dev/null')
                if not f then return end
                for line in f:lines() do chan:push(line) end
            end)(lcChan)
        end)
        if not ok then print('[LavkaMarket] shop reader failed: ' .. tostring(err)); lcThread = false end
    end
    function MOB.pumpLog()
        if lcThread == nil then lcStart() end
        if not lcChan then return end
        for _ = 1, 400 do
            local line = lcChan:pop(0)
            if not line then break end
            lcN = lcN + 1
            lcSamp[#lcSamp + 1] = #line .. ':' .. line:sub(1, 12); if #lcSamp > 4 then table.remove(lcSamp, 1) end   -- รูปแบบบรรทัดล่าสุด (ความยาว + 12 ตัวแรก ไม่เก็บเนื้อหา)
            local ck = line:match('^sendITEM: (%b{})')   -- แตะช่องของในร้าน: ใช้แค่ slot/type เหมือน clickOnBlock ฝั่ง PC (จำนวน "В наличии" มากับกล่องที่เด้ง)
            if ck then
                click = { slot = tonumber(ck:match('"slot"%s*:%s*(%d+)')), type = tonumber(ck:match('"type"%s*:%s*(%d+)')), t = os.clock() }
            end
            local nm, sub = line:match('^sendFrontendMessage: name:([%w_]+), id:%d+, subID:(%d+)')   -- ชื่อมีขีดล่าง (ARIZONA_GLOVO) : %w อย่างเดียวไม่จับ
            if nm then
                lcCur = { name = nm, sub = tonumber(sub) }
            elseif lcCur then
                local js = line:match('^JSON: (%b{})')
                if js and lcCur.name == 'ARIZONA_GLOVO' then
                    lcG = lcG + 1
                    local okF, eF = pcall(feedInventory, '[{"action":' .. lcCur.sub .. ',"data":' .. js .. '}]')
                    if okF then lcF = lcF + 1 else lcErr = tostring(eF):sub(1, 120) end
                end
                if line:sub(1, 5) == 'JSON:' then lcCur = nil end
            end
        end
    end
    function MOB.logStat()   -- สถานะตัวอ่านร้าน (จำนวนเท่านั้น ไม่มีเนื้อหา) พิมพ์ลง log เมื่อมีความเคลื่อนไหวของข้อความร้าน
        if os.clock() - lcT < 10 then return end
        lcT = os.clock()
        local sig = lcN .. '/' .. lcG
        if sig ~= lcLog then lcLog = sig; print('[LavkaMarket] shop reader: lines=' .. lcN .. ' shopMsgs=' .. lcG .. ' fed=' .. lcF .. ' err=' .. tostring(lcErr) .. ' pending=' .. tostring(pending ~= nil) .. ' last=' .. table.concat(lcSamp, ' | ')) end
    end
    local lastFront = 0
    function LVM_mobTick()   -- เปิดหน้าต่างอยู่: ดันขึ้นบนสุดซ้ำทุก ~1.5 วิ (เกมอาจเพิ่ม view HUD ใหม่ทับ)
        pcall(MOB.pumpLog)   -- อ่านข้อมูลร้านที่เกมส่งเข้าหน้า UI (มือถือ)
        pcall(MOB.logStat)
        if not MOB.purged then MOB.purged = true; pcall(MOB.purge) end   -- เริ่มสคริปต์: เคลียร์หน้าต่างค้างก่อนอย่างอื่น (กันแผ่นโปร่งใสบังการแตะ)
        if not MOB.cleaned then pcall(getWv) end
        if panelOpen and wvMade and os.clock() - lastFront > 1.5 then lastFront = os.clock(); MOB.front() end
    end
    function MOB.close()   -- สคริปต์หยุด/รีโหลด: ปิดหน้าต่างเว็บและคืน HUD
        pcall(MOB.hud, true)
        if wv then pcall(wv.setClickable, WV_ID, false); pcall(wv.setVisible, WV_ID, false); pcall(wv.deleteBrowser, WV_ID) end
        wvMade, wvReady, queue = false, false, {}
    end
    function MOB.cursor(on)
        local w = getWv()   -- ไม่เช็ก wvMade: หลังรีโหลดสคริปต์ตัวแปรนี้รีเซ็ต แต่หน้าต่างเก่ายังอยู่ ต้องซ่อนให้ได้เสมอ
        if w then
            pcall(w.setClickable, WV_ID, on and true or false)   -- ซ่อนแล้วต้องไม่รับสัมผัสด้วย
            pcall(w.setVisible, WV_ID, on and true or false)
            if on and wvMade then pcall(MOB.front) end
        end
        pcall(MOB.hud, not on)
    end
end

-- ===== central pool over HTTP =====
local netBusy = false
local wantItem = nil     -- หน้าเว็บขอรายการร้านของไอเทม (ให้ main loop ส่ง ไม่ส่งจากใน hook)
local wantHist = nil     -- ขอประวัติราคา (ยิงจาก main loop ตอนเน็ตว่าง)
local wantPull = false   -- หลัง login สำเร็จ ให้ main loop ดึง pool (กันเรียก httpCall ซ้อนใน callback = coroutine crash)
local function srvUrl()   -- url กองกลาง: ใช้ที่ตั้งเองก่อน ถ้าไม่มีใช้ DEFAULT_URL ที่ฝังไว้
    local u = tostring(cfg.main.url or '')
    if u == '' then u = DEFAULT_URL or '' end
    return (u:gsub('/+$', ''))
end
-- url /me พร้อมชื่อตัวละคร (nick = handle สาธารณะ ไม่ใช่โทเคน) เพื่อผูกคีย์กับตัวละคร กันแชร์คีย์
local function meUrl(url, code)
    local nk = (myNick() or ''):gsub('[^%w_]', ''):sub(1, 24)
    return url .. '/me?nick=' .. nk
end
local function httpWorker()
    return effil.thread(function(method, url, body, key, ver)
        local requests = require('requests')
        -- UA แบบเบราว์เซอร์: กัน Cloudflare Browser Integrity Check (error 1010) บล็อก client
        local opt = { headers = { ['content-type'] = 'application/json',
            ['user-agent'] = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36' } }
        if url:match('^https://n%-api%.arizona%-rp%.com/api/map/%d+$') then opt.headers['referer'] = 'https://arizona-rp.com/' end
        if key and key ~= '' then opt.headers['x-lvm-key'] = key; if ver and ver ~= '' then opt.headers['x-lvm-ver'] = ver end end   -- รหัสอยู่ใน header ไม่อยู่ใน URL = ไม่ติดล็อกใคร
        if body then opt.data = body end
        local ok, r = pcall(requests.request, method, url, opt)
        if ok then return true, r.status_code, r.text end
        return false, 0, tostring(r)
    end)
end
local function httpCall(method, url, body, cb, keyOverride)
    if netBusy or not okEffil then return end
    netBusy = true
    -- แนบรหัสเฉพาะคำขอที่ไปเซิร์ฟเวอร์ของเราเท่านั้น (keyOverride = รหัสที่เพิ่งพิมพ์ในหน้าล็อกอิน ยังไม่ได้บันทึกลง cfg)
    local base, key = srvUrl(), tostring(keyOverride or cfg.main.code or '')
    if base == '' or url:sub(1, #base + 1) ~= base .. '/' then key = '' end
    if url:match('^https://n%-api%.arizona%-rp%.com/api/map/%d+$') then key = '' end
    -- เวอร์ชันสคริปต์ (เช่น 0.5.5-695805fc|static) ส่งไปกับคำขอที่ไปเซิร์ฟเวอร์เราเท่านั้น ไว้ดูว่าใครใช้รุ่นไหน ไม่มีข้อมูลส่วนตัว
    local ver = ''
    if key ~= '' then ver = tostring(BUILD_STAMP or thisScript().version or '') .. (STATIC and '|static' or '') end
    local th = httpWorker()(method, url, body, key, ver)
    lua_thread.create(function()
        local t0 = os.clock()
        while th:status() == 'running' do wait(50); if os.clock() - t0 > 25 then pcall(function() th:cancel() end); break end end
        netBusy = false
        local ok, codeN, text = th:get()
        pcall(cb, ok, codeN, text)
    end)
end

function doMe()
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    httpCall('GET', meUrl(url, code), nil, function(ok, codeN, text)
        if ok and codeN == 200 and text then
            local okj, d = pcall(decodeJson, text)
            if okj and type(d) == 'table' and d.connected then
                profile.name = d.name; profile.avatar = d.avatar; profile.connected = true
                if panelOpen then pushProfile() end
            end
        elseif ok and codeN == 403 then
            -- รหัสโดนแบน/ไม่ถูกต้องแล้ว: เด้งออกไปหน้าล็อกอินเอง (ไม่เตะคนที่เน็ตหลุดชั่วคราว)
            local why; local okj, d = pcall(decodeJson, text or '')
            if okj and type(d) == 'table' and d.reason then why = tostring(d.reason) end
            LVM_loginLog('key cleared by /me 403 reason=' .. tostring(why))
            cfg.main.code = ''; profile = { connected = false, notice = why }   -- notice = เหตุผลที่ถูกเด้งออก (left/banned) ให้หน้าล็อกอินบอกผู้ใช้
            saveCfg()
            if panelOpen then pushProfile() end
        end
    end)
end
local function doSubmit()
    if tonumber(cfg.main.share) ~= 1 then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    -- ส่งเฉพาะร้านของเซิร์ฟที่เล่นอยู่ ติดป้ายเซิร์ฟเดียวกับที่เก็บมา
    local mine, srv = myShops()
    if srv == '?' then return end
    local since = lastUp[srv] or 0
    if since == 0 and LVM_luGet then since = LVM_luGet(srv) end -- 
    -- ส่งร้านตัวเองซ้ำทุก ~90 วินาที : เวลา "อัปเดต" ของร้านสดอยู่เสมอขณะเจ้าของออนไลน์ (เซิร์ฟเวอร์ไม่ซ่อนอะไรตามนี้ ร้านที่เงียบหายเองเมื่อเก่าเกินอายุข้อมูล)
    -- ส่งซ้ำเฉพาะเมื่อรอบการเล่นนี้เห็นร้านเปลี่ยนจริง (ownLive) กันดันร้านเก่าที่ไม่รู้ว่ายังเป็นจริงไหมหลังแครชแล้วเปิดเกมใหม่ (เปิดเมนูแผง [1] อ่านใหม่ก็กลับมา)
    do
        local me = myNick()
        local sh = me and me ~= '' and not me:match('^Player_%x+$') and mine[me]
        if type(sh) == 'table' and LVMQ and LVMQ.ownLive and not sh.closed and (next(sh.sell or {}) or next(sh.buy or {})) and os.time() - (tonumber(sh.t) or 0) >= 60 then
            sh.t = os.time(); dbDirty = true
            local ST = LVM_ST   -- เลขแผงตัวเอง: ส่งซ้ำทุก 30 นาที (แถวเลขแผงบนเซิร์ฟเวอร์มีอายุเท่าร้าน)
            if ST and ST.myUid and ST.myUidSk == srv and os.time() - (ST.myUidAt or 0) > 1800 then ST.myUidAt = os.time(); ST.pend[me] = ST.myUid end
        end
    end
    local shops, n = {}, 0
    for name, s in pairs(mine) do
        if (tonumber(s.t) or 0) > since then
            shops[name] = { t = s.t, buy = s.buy, sell = s.sell, sq = s.sq, bq = s.bq, sl = s.sl, bl = s.bl }
            n = n + 1; if n >= 400 then break end
        end
    end
    if n == 0 then return end
    httpCall('POST', url .. '/submit', encodeJson({ server = srv, nick = myNick() or '', shops = shops }), function(ok, codeN, text)
        if ok and codeN == 200 and LVM_luSet then LVM_luSet(srv) end -- 
        if ok and codeN == 200 then lastUp[srv] = os.time(); if panelOpen then pushStatus(('sent %d / shared'):format(n)) end end
        if codeN == 426 then LVM_updReq(text) end
        -- 429 = เซิร์ฟเวอร์จำกัด 1 ครั้งต่อ 20 วินาทีต่อรหัส (รหัสเดียวกันใช้หลายเครื่องก็ชนกัน) : ลองใหม่ใน ~22 วินาที ไม่รอรอบ 90 วินาที
        if codeN == 429 then LVMQ = LVMQ or {}; LVMQ.subAt = os.clock() + 22 end   --@@MOB@@
    end)
end
-- ประวัติราคารายวันของไอเทม (หน้ารายละเอียด) -> LVM.hist(json)
local function doHist(vid)
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    httpCall('GET', url .. '/history?server=' .. viewKey() .. '&vid=' .. vid .. '&days=90&all=1', nil, function(ok, codeN, text)
        if ok and codeN == 200 and text and panelOpen then
            sendBig('__lvmH', 'if(window.LVM)LVM.hist(__s)', text)
        end
    end)
end
-- ===== errlog: ดักข้อผิดพลาด + ตรวจตัวเอง (เดฟเท่านั้น) =====
-- ข้อผิดพลาดที่ถูก pcall กลืน (callback httpCall, ขั้นตอนใน main loop ฯลฯ) -> บันทึกลง ring buffer ในหน่วยความจำ (<=300 บรรทัด) + ไฟล์ LavkaMarket\logs\lavka_err.log (หมุนเวียน ~60 KB)
-- ความเป็นส่วนตัว: ทุกข้อความผ่าน LVM_scrub ก่อนเขียน (ตัด code=/คีย์/token/HWID/พิกัด/รูปแบบแชท/ชื่อผู้เล่น Nick[id]/ข้อความยาว) ; ห้ามเก็บแชท/ชื่อคนอื่น/พิกัด
LVM_ERR = { buf = {}, seen = {}, okAt = nil, info = 0 }
LVM_quiet = {}   -- ฟังก์ชันที่ตั้งใจให้ล้มเป็นปกติ (แกะ JSON/อ่านไฟล์/require ไม่บังคับ): นับรวมใน LVM_ERR.info ไม่เขียนทุกบรรทัด
function LVM_scrub(s)
    s = tostring(s or '')
    s = s:gsub('[Cc][Oo][Dd][Ee]%s*=%s*[^%s,;"\']+', 'code=<x>')
    s = s:gsub('LVKA[%w%-_]*', '<key>')
    s = s:gsub('[Tt][Oo][Kk][Ee][Nn]%s*[=:]%s*[^%s,;"\']+', 'token=<x>')
    s = s:gsub('[Hh][Ww][Ii][Dd]%s*[=:]%s*[^%s,;"\']+', 'hwid=<x>')
    s = s:gsub('%a:[\\/][^%s"\']*', function(p) return '<path>' .. (p:match('[^\\/]+%.%w+:?%d*$') and ('/' .. p:match('[^\\/]+%.%w+:?%d*$')) or '') end)   -- พาธ Windows (มีชื่อผู้ใช้เครื่อง) เหลือแค่ชื่อไฟล์
    s = s:gsub('%d+%.%d+%.%d+%.%d+', '<ip>')
    s = s:gsub('%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x%x*', '<hex>')
    s = s:gsub('%-?%d+%.%d+%s*,%s*%-?%d+%.%d+[%s,]*%-?%d*%.?%d*', '<xyz>')
    s = s:gsub('%[[^%]\n]*%]%s*[%w_]+%[%d+%]%s*:[^\n]*', '<chat>')
    s = s:gsub('[%w_]+%[%d+%]', '<player>')
    s = s:gsub('"[^"\n]*"', function(q) return #q > 40 and '"<str>"' or q end)
    s = s:gsub("'[^'\n]*'", function(q) return #q > 40 and "'<str>'" or q end)
    s = s:gsub('[\128-\255]+', function(m) return #m > 24 and '<txt>' or m end)
    return s:sub(1, 300)
end
function LVM_errLog(where, msg)
    local m = LVM_scrub(tostring(where)) .. ' | ' .. LVM_scrub(tostring(msg)):gsub('\n', ' / ')
    local E = LVM_ERR
    local key = m:sub(1, 120)
    E.seen[key] = (E.seen[key] or 0) + 1
    if E.seen[key] > 3 then return end   -- ข้อความเดิมซ้ำเกิน 3 ครั้งไม่บันทึกซ้ำ
    local line = os.date('%H:%M:%S ') .. m
    E.buf[#E.buf + 1] = line
    if #E.buf > 300 then table.remove(E.buf, 1) end
    pcall(function()
        local p = LOGD .. '\\lavka_err.log'
        local f = io.open(p, 'a'); if not f then return end
        if f:seek('end') >= 60000 then f:close(); os.remove(p .. '.old'); os.rename(p, p .. '.old'); f = io.open(p, 'a'); if not f then return end end
        f:write(line, '\n'); f:close()
    end)
end
LVM_WR = {}   -- ช่วงบรรทัดของตัวห่อเอง (ตัดออกจาก traceback)
function LVM_inWrap(i)
    for _, r in ipairs(LVM_WR) do if i.source == r[3] and i.linedefined >= r[1] and i.linedefined <= r[2] then return true end end
    return false
end
function LVM_here(i) return ((i.short_src or '?'):match('[^\\/]+$') or '?') .. ':' .. tostring(i.currentline or 0) end
-- ตัวจัดการ error: ข้อความ + เฟรมโค้ดจริง 3 เฟรม (ข้ามเฟรม C และเฟรมของตัวห่อ) ; แต่ละบรรทัดเป็น "ไฟล์:บรรทัด in ฟังก์ชัน"
function LVM_errHandler(e)
    local out = { (tostring(e):match('^[^\n]*') or '') }
    local lvl, k = 2, 0
    while k < 3 do
        local i = debug.getinfo(lvl, 'Sln')
        if not i then break end
        if i.what ~= 'C' and not LVM_inWrap(i) then k = k + 1; out[#out + 1] = LVM_here(i) .. ' in ' .. tostring(i.name or '?') end
        lvl = lvl + 1
    end
    return table.concat(out, '\n')
end
function LVM_ours(level)   -- ผู้เรียกเป็นโค้ดของ LavkaMarket เองไหม (กันกระทบสคริปต์อื่นถ้า MoonLoader ใช้ _G ร่วมกัน)
    local i = debug.getinfo(level + 1, 'S')
    return i and i.source and i.source:find('LavkaMarket.lua', 1, true) ~= nil
end
-- ทับ pcall ส่วนกลาง: ทำงานเหมือนเดิม (คืน ok, ...) แต่บันทึกเมื่อเกิดข้อผิดพลาด พร้อม "ไฟล์:บรรทัด" ของผู้เรียก
LVM_pcall0 = LVM_pcall0 or pcall
function LVM_pcallW(f, ...)
    local ci = debug.getinfo(2, 'Sl')
    if not (ci and ci.source and ci.source:find('LavkaMarket.lua', 1, true)) then return LVM_pcall0(f, ...) end   -- ไม่ใช่โค้ดเรา: ทำงานเดิมเป๊ะ
    if type(f) == 'userdata' then return LVM_pcall0(f, ...) end   -- userdata ที่เรียกได้ (เช่น thisScript บน NeomLoader): ส่งให้ pcall เดิมตัดสิน ไม่ตีว่าเรียกไม่ได้
    if type(f) ~= 'function' then
        local mt = type(f) == 'table' and getmetatable(f)
        if not (mt and mt.__call) then   -- pcall(nil) ฯลฯ: คืน false เหมือน pcall เดิม ไม่เรียก xpcall ; จดเป็น info ครั้งแรกของแต่ละจุดเรียก
            local at = LVM_here(ci)
            LVM_ERR.info = LVM_ERR.info + 1
            LVM_ERR.nilAt = LVM_ERR.nilAt or {}
            LVM_ERR.nilAt[at] = (LVM_ERR.nilAt[at] or 0) + 1
            if LVM_ERR.nilAt[at] == 1 then LVM_errLog('info pcall(' .. type(f) .. ')', 'called at ' .. at) end
            return false, 'attempt to call a ' .. type(f) .. ' value'
        end
    end
    if LVM_quiet[f] then
        local qr = { LVM_pcall0(f, ...) }
        if not qr[1] then LVM_ERR.info = LVM_ERR.info + 1 end
        return unpack(qr, 1, table.maxn(qr))
    end
    local n, args = select('#', ...), { ... }
    local r = { xpcall(function() return f(unpack(args, 1, n)) end, LVM_errHandler) }
    if r[1] then return unpack(r, 1, table.maxn(r)) end
    local tb = tostring(r[2])
    if tb:find('No such file', 1, true) or tb:find('module .- not found') or tb:find('cannot open', 1, true) then LVM_ERR.info = LVM_ERR.info + 1; return false, (tb:match('^[^\n]*') or '') end   -- ล้มตามปกติ: นับรวม
    LVM_errLog('pcall@' .. LVM_here(ci), (tb:gsub('\n', ' <- ')))
    return false, (tb:match('^[^\n]*') or '')
end
LVM_quiet[decodeJson] = true; LVM_quiet[readJson] = true; LVM_quiet[require] = true
-- ห่อ handler ที่ MoonLoader/SAMP เรียกตรง (ไม่ผ่าน pcall): ผลที่คืนเหมือนเดิมทุกค่า (เช่น return false บล็อกแพ็กเก็ต/ตารางที่แก้ค่า) ; พังแล้วบันทึก (ซ้ำนับรวม) แล้วคืน nil = ปล่อยผ่าน
function LVM_guard(fn, name)
    if type(fn) ~= 'function' then return fn end
    return function(...)
        local n, args = select('#', ...), { ... }
        local r = { xpcall(function() return fn(unpack(args, 1, n)) end, LVM_errHandler) }
        if r[1] then return unpack(r, 2, table.maxn(r)) end
        LVM_errLog(name or 'handler', (tostring(r[2]):gsub('\n', ' <- ')))
        return nil
    end
end
-- ห่อ main(): error ในลูปหลักเข้า lavka_err.log แล้วโยนต่อเหมือนเดิม (ไม่กลืน : สคริปต์ยังจบแบบเดิม MoonLoader ยังบันทึกเอง)
function LVM_guardMain(fn)
    if type(fn) ~= 'function' then return fn end
    return function(...)
        local n, args = select('#', ...), { ... }
        local r = { xpcall(function() return fn(unpack(args, 1, n)) end, LVM_errHandler) }
        if r[1] then return unpack(r, 2, table.maxn(r)) end
        LVM_errLog('main', (tostring(r[2]):gsub('\n', ' <- ')))
        error(tostring(r[2]):match('^[^\n]*') or 'main error', 0)
    end
end
-- บังคับอัปเดต: เซิร์ฟเวอร์ตอบ 426 {err:'update_required', min, latest} (ตั้ง min_version) -> แจ้งผู้ใช้ 3 ภาษา + ปุ่มอัปเดตในหน้าต่าง (ใช้ระบบอัปเดตเดิม lvm|update : ตรวจ hash/HTTPS ไม่แทนไฟล์เงียบ ๆ)
-- ไม่เรียก httpCall/wait ใน callback : แค่จดสถานะ + ส่งข้อความ ; รุ่น static ไม่มีตัวอัปเดต ปุ่มจะเปิดหน้าดาวน์โหลดเดิม
LVM_UPDMSG = {
    th = 'LavkaMarket: รุ่นนี้เก่าเกินไป ส่งข้อมูลร้านขึ้นตลาดกลางไม่ได้ กรุณาอัปเดตเป็นรุ่น %s ขึ้นไป (พิมพ์ /lm แล้วกดปุ่มอัปเดต)',
    ru = 'LavkaMarket: эта версия устарела, данные лавок не отправляются. Обновитесь до %s или новее (/lm и кнопка обновления)',
    en = 'LavkaMarket: this version is too old, shop data is not uploaded. Please update to %s or newer (type /lm and press Update)',
}
-- ข้อความต้อนรับในแชท 1 บรรทัด : ครั้งเดียวหลังติดตั้ง/อัปเดตเป็นรุ่นที่มีข้อความต้อนรับใหม่ (cfg.main.wel = 2) ; ไม่ใช่ข้อความแชทของผู้เล่น ไม่ส่งออกที่ไหน
LVM_WELMSG = {
    th = '[LavkaMarket] พร้อมใช้ · เปิดด้วย /lm · อ่านวิธีใช้ที่กระดิ่ง',
    ru = '[LavkaMarket] Готово · откройте командой /lm · инструкция в колокольчике',
    en = '[LavkaMarket] Ready · open with /lm · read how it works at the bell',
}
function LVM_welcomeChat()
    if tonumber(cfg.main.wel) == 2 then return end
    if not (isSampAvailable() and sampIsLocalPlayerSpawned()) then return end
    cfg.main.wel = 2; saveCfg()
    pcall(sampAddChatMessage, LVM_WELMSG[lang] or LVM_WELMSG.en, 0xFF88CCFF)
end
-- u = {min, deadline, upload_blocked, read_blocked, links={github=,blast=,wiki=,discord=}} จากเซิร์ฟเวอร์ (426 หรือแนบมากับ /pool 200)
function LVM_updReqSet(u)
    if type(u) ~= 'table' then return false end
    local mn = tostring(u.min or ''):match('^[%d%.]+$') or '?'
    local clean = { min = mn, deadline = tonumber(u.deadline) or 0, ub = u.upload_blocked and 1 or 0, rb = u.read_blocked and 1 or 0, now = os.time(), links = {} }
    LVMQ = LVMQ or {}
    LVMQ.updLinks = {}
    if type(u.links) == 'table' then
        for _, k in ipairs({ 'github', 'blast', 'wiki', 'discord' }) do
            local l = u.links[k]
            if type(l) == 'string' and l:find('^https://') and #l < 200 then LVMQ.updLinks[k] = l; clean.links[#clean.links + 1] = k end
        end
    end
    local js = jsText(encodeJson({ updreq = clean }))
    LVMQ.updReq = mn
    LVMQ.updJs = js
    if panelOpen then cefEval("if(window.LVM&&LVM.cfg)LVM.cfg('" .. js .. "')") end
    if not LVMQ.updReqChatAt or os.time() - LVMQ.updReqChatAt > 1800 then
        LVMQ.updReqChatAt = os.time()
        pcall(sampAddChatMessage, string.format(LVM_UPDMSG[lang] or LVM_UPDMSG.en, mn), 0xFFFFAA55)
    end
    return true
end
function LVM_updReq(text)   -- เนื้อ 426 {err:'update_required', min, updreq={...}}
    local ok, d = pcall(decodeJson, tostring(text or ''))
    if not ok or type(d) ~= 'table' or d.err ~= 'update_required' then return false end
    return LVM_updReqSet(type(d.updreq) == 'table' and d.updreq or { min = d.min, upload_blocked = true })
end
function LVM_mvLink(key)   -- ปุ่มไอคอนในหน้าต่างอัปเดต : เปิดเฉพาะลิงก์ https ที่เซิร์ฟเวอร์ส่งมาและเป็นชื่อที่รู้จัก
    key = tostring(key or '')
    local u = LVMQ and LVMQ.updLinks and LVMQ.updLinks[key]
    if type(u) == 'string' and u:find('^https://') then openUrl(u) end
end
-- ห่อทุกฟังก์ชัน on* ในตาราง (ครั้งเดียวหลังลงทะเบียนครบ) : sampev, sev ฯลฯ
function LVM_guardTable(t, prefix)
    if type(t) ~= 'table' then return end
    for k, v in pairs(t) do
        if type(k) == 'string' and k:find('^on') and type(v) == 'function' then t[k] = LVM_guard(v, prefix .. k) end
    end
end
do
    local rng = {}
    for _, f in ipairs({ LVM_errHandler, LVM_pcallW, LVM_guard }) do
        local i = debug.getinfo(f, 'S')
        LVM_WR[#LVM_WR + 1] = { i.linedefined, i.lastlinedefined, i.source }
    end
end
-- ห่อ sampRegisterChatCommand / lua_thread.create เฉพาะเมื่อผู้เรียกเป็นโค้ดของเรา (สคริปต์อื่นไม่ถูกแตะ)
if not LVM_regInstalled then
    LVM_regInstalled = true
    if type(sampRegisterChatCommand) == 'function' then
        local orig = sampRegisterChatCommand
        sampRegisterChatCommand = function(name, fn)
            if LVM_ours(1) then fn = LVM_guard(fn, '/' .. tostring(name)) end
            return orig(name, fn)
        end
    end
    if type(lua_thread) == 'table' and type(lua_thread.create) == 'function' then
        local origT = lua_thread
        lua_thread = setmetatable({ create = function(fn, ...) if LVM_ours(1) then fn = LVM_guard(fn, 'thread') end return origT.create(fn, ...) end }, { __index = origT })
    end
end
if not LVM_pcallInstalled then LVM_pcallInstalled = true; pcall = LVM_pcallW end
-- ตรวจตัวเอง: หลังส่งแผงตัวเองแล้วดึงกองกลางรอบถัดไป เทียบแผงของเรา (local) กับที่กองกลางแสดง ; อ่านอย่างเดียว ไม่แก้ /submit
LVM_SC = { at = -1 }
function LVM_selfCheck()
    local S = LVM_SC
    if viewSrv or lastPullAt == 0 or lastPullAt == S.at then return end
    local me = myNick()
    if not me or me == '' or me:match('^Player_%x+$') then return end
    local mine, srv = myShops()
    local sh = mine[me]
    if type(sh) ~= 'table' or sh.closed or not (next(sh.sell or {}) or next(sh.buy or {})) then S.at = lastPullAt; return end
    local sent = lastUp[srv] or 0
    if sent < (tonumber(sh.t) or 0) or lastPullAt < sent + 3 then return end   -- ยังไม่ได้ส่ง / ยังไม่ได้ดึงหลังส่ง : รอรอบหน้า
    S.at = lastPullAt
    local ps = type(POOL) == 'table' and POOL[me] or nil
    local miss, diff, extra = {}, {}, {}
    local function cmp(side)
        local a, b = sh[side] or {}, (type(ps) == 'table' and ps[side]) or {}
        for id, p in pairs(a) do
            local q = b[id]
            if q == nil then miss[#miss + 1] = side .. ':' .. id elseif tonumber(q) ~= tonumber(p) then diff[#diff + 1] = side .. ':' .. id end
        end
        for id in pairs(b) do if a[id] == nil then extra[#extra + 1] = side .. ':' .. id end end
    end
    cmp('sell'); cmp('buy')
    local function head(t) local o = {}; for i = 1, math.min(5, #t) do o[i] = t[i] end; return table.concat(o, ',') end
    if type(ps) ~= 'table' then
        LVM_errLog('selfcheck', 'MISMATCH own shop missing in pool (sent ' .. (os.time() - sent) .. 's ago, local items sell=' .. (function() local c = 0; for _ in pairs(sh.sell or {}) do c = c + 1 end; return c end)() .. ')')
    elseif #miss + #diff + #extra > 0 then
        local why = ((tonumber(ps.t) or 0) > (tonumber(sh.t) or 0)) and 'pool-newer' or (((tonumber(ps.t) or 0) < (tonumber(sh.t) or 0)) and 'pool-older(not-yet-replaced?)' or 'same-time')
        LVM_errLog('selfcheck', 'MISMATCH missing=' .. #miss .. ' [' .. head(miss) .. '] price-diff=' .. #diff .. ' [' .. head(diff) .. '] extra-in-pool=' .. #extra .. ' [' .. head(extra) .. '] ' .. why)
    else
        LVM_ERR.okAt = os.time()
    end
end
-- ===== report: ปุ่ม "ส่งรายงานปัญหา" (เดฟ) : ผู้ใช้เห็นเนื้อหาทั้งหมดก่อน และกดส่งเองเท่านั้น =====
-- เนื้อหา = buffer ของ errlog + เวอร์ชัน/แพลตฟอร์ม/เซิร์ฟ + สถานะระบบ + บรรทัดของ LavkaMarket ท้าย moonloader.log (ทุกบรรทัดผ่าน LVM_scrub) ; ไม่มีแชท/ชื่อผู้เล่น/พิกัด/คีย์
-- ส่งผ่าน POST /report (คีย์ผู้ใช้แบบ endpoint อื่น) ได้รหัสสั้นกลับ ; ไม่เรียก httpCall ใน callback (ขั้นส่งทำใน main loop)
LVM_RP = { body = nil, send = nil }
function LVM_reportBuild()
    local L = {}
    local function add(t) L[#L + 1] = LVM_scrub(t) end
    add('version=' .. tostring(thisScript().version) .. ' build=' .. tostring(BUILD_STAMP))
    add('platform=' .. (MOB and (MOB.neom and 'and-neom' or 'and') or 'pc') .. ' server=' .. tostring(serverKey()) .. ' lang=' .. tostring(lang))
    local np = 0; for _ in pairs(POOL or {}) do np = np + 1 end
    add(('state: share=%s panelOpen=%s pool_shops=%d last_pull_age=%ss errors_quiet=%d selfcheck_ok_age=%s'):format(tostring(cfg.main.share), tostring(panelOpen), np,
        lastPullAt > 0 and tostring(os.time() - lastPullAt) or 'never', LVM_ERR.info or 0, LVM_ERR.okAt and tostring(os.time() - LVM_ERR.okAt) or 'never'))
    add('--- errlog buffer (' .. #LVM_ERR.buf .. ') ---')
    for _, l in ipairs(LVM_ERR.buf) do L[#L + 1] = l end   -- ผ่าน scrub ตอนบันทึกแล้ว
    add('--- moonloader.log (LavkaMarket lines only) ---')
    pcall(function()
        local f = io.open(DIR .. '\\moonloader.log', 'rb'); if not f then return end
        local sz = f:seek('end'); f:seek('set', math.max(0, sz - 80000))
        local tail = f:read('*a') or ''; f:close()
        local keep = {}
        for ln in tail:gmatch('[^\n]+') do if ln:find('LavkaMarket', 1, true) then keep[#keep + 1] = ln end end
        for i = math.max(1, #keep - 39), #keep do add(keep[i]) end
    end)
    return table.concat(L, '\n')
end
function LVM_reportPrep()
    LVM_RP.body = LVM_reportBuild()
    LVM_ERR.ack = LVM_errCount(); pcall(LVM_errTick, true)
    sendBig('__lvmRp', 'if(window.LVM&&LVM.reportData)LVM.reportData(__s)', LVM_RP.body)
end
function LVM_reportReq(noteEnc)
    local note = tostring(noteEnc or ''):gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)
    LVM_RP.send = LVM_scrub(note):sub(1, 1000)
    if not LVM_RP.body then LVM_RP.body = LVM_reportBuild() end
end
function LVM_reportStep()
    if not LVM_RP.send or netBusy then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    local note, body = LVM_RP.send, LVM_RP.body or ''
    LVM_RP.send = nil
    local function res(t) if panelOpen then cefEval("if(window.LVM&&LVM.reportResult)LVM.reportResult('" .. jsText(encodeJson(t)) .. "')") end end
    if url == '' or code == '' then return res({ ok = false, err = 'no server/key' }) end
    httpCall('POST', url .. '/report', encodeJson({ note = note, body = body, ver = tostring(BUILD_STAMP or thisScript().version), platform = (MOB and (MOB.neom and 'and-neom' or 'and') or 'pc'), server = serverKey() }), function(ok, codeN, text)
        local okj, d = pcall(decodeJson, text or '')
        if ok and codeN == 200 and okj and type(d) == 'table' and d.ok then res({ ok = true, id = tostring(d.id) }) else res({ ok = false, err = (okj and type(d) == 'table' and tostring(d.err)) or ('HTTP ' .. tostring(codeN)) }) end
    end)
end
-- จุดแดงข้อผิดพลาด + สถานะการเชื่อมต่อ (ส่งเฉพาะตัวเลขเข้าหน้าเว็บ ไม่ส่งข้อความ error ; ไม่ส่งรายงานเอง ผู้เล่นกดส่งเองเท่านั้น)
function LVM_errCount()
    local n = 0
    for _, l in ipairs(LVM_ERR.buf) do if not l:find('^%d+:%d+:%d+ info') then n = n + 1 end end   -- ไม่นับ info ; MISMATCH ของ selfCheck เข้า buf เป็นข้อผิดพลาดอยู่แล้ว
    return n
end
function LVM_errTick(force)
    if not panelOpen then return end
    if not force and os.clock() < (LVM_ERRNEXT or 0) then return end
    LVM_ERRNEXT = os.clock() + 5
    local n = LVM_errCount()
    if n < (LVM_ERR.ack or 0) then LVM_ERR.ack = n end
    local q = type(LVMQ) == 'table' and LVMQ or {}
    local js = ('{"n":%d,"u":%d,"off":%d,"pf":%d}'):format(n, n - (LVM_ERR.ack or 0), q.offline and 1 or 0, q.pullFail or 0)
    if js == LVM_ERRJS and not force then return end
    LVM_ERRJS = js
    cefEval('if(window.LVM&&LVM.errn)LVM.errn(' .. js .. ')')
end
-- ===== gameavg: ราคาเฉลี่ย 30 วันของเกม (ไดอะล็อก "СРЕДНЯЯ ЦЕНА ТОВАРОВ ПРИ ПРОДАЖЕ") =====
-- แกะตอนผู้เล่นเปิดดูเอง (แยกจากไดอะล็อกอื่นด้วยหัวข้อ เพราะ ID 3082 ซ้ำ) ; จับคู่ชื่อ (ไม่สนตัวพิมพ์) กับ id ของเรา : ต้องตรงกับ "id เดียวเท่านั้น" ไม่ชัวร์ = ไม่บันทึก ; ไม่เดา
-- ส่งผ่าน POST /gameavg (ไม่ใช่ /submit) ; ข้อมูลตลาดล้วน ไม่มีข้อมูลส่วนตัว ; ขอค่าไปแสดงผ่าน GET /gameavg (หน้ารายละเอียดไอเทม)
LVM_GA = { idx = nil, pend = nil, wantGet = nil, cache = {}, lastPost = -1e9, nlog = 0 }
function LVM_ruLower(str)
    str = str:gsub('\208([\144-\175])', function(c)
        local b = c:byte()
        if b <= 159 then return '\208' .. string.char(b + 32) end
        return '\209' .. string.char(b - 32)
    end)
    str = str:gsub('\208\129', '\209\145')
    return (str:lower())
end
function LVM_gaIndex()
    if LVM_GA.idx then return LVM_GA.idx end
    local idx = {}
    for id, nm in pairs(ITEMNAME) do
        if type(nm) == 'string' and not tostring(id):find('~', 1, true) then
            local k = LVM_ruLower(nm):gsub('%s+', ' ')
            local e = idx[k]
            if e == nil then idx[k] = tostring(id) elseif e ~= tostring(id) then idx[k] = false end   -- ชื่อซ้ำหลาย id = ไม่ชัวร์
        end
    end
    LVM_GA.idx = idx
    return idx
end
function LVM_gameAvgDialog(title, text)
    local t = LVM_ruLower((cp2u(title or ''):gsub('{%x%x%x%x%x%x}', '')))   -- หัวข้อจริงมีรหัสสี {BFBBBA} + ตัวเล็ก (เกมแปลงเป็นตัวใหญ่ด้วย CSS)
    if not t:find('средняя цена товаров', 1, true) then return end
    local idx = LVM_gaIndex()
    local got, n, skipped = {}, 0, 0
    for line in (cp2u(text or '') .. '\n'):gmatch('(.-)\n') do
        local u = line:gsub('{%x%x%x%x%x%x}', ''):gsub(':CASH:', '$ '):gsub('^%s+', ''):gsub('%s+$', '')   -- ราคาจริงมาเป็นรหัสอิโมจิ :CASH: (เกมวาดเป็นไอคอน $)
        local price = u:match('%$%s*([%d%.,]+)%s*$')
        if price then
            local nm = u:sub(1, #u - #(u:match('%$%s*[%d%.,]+%s*$'))):gsub('[%s]+$', ''):gsub('^[%s]+', '')
            local avg = tonumber((price:gsub('[%.,]', '')))
            local id = idx[LVM_ruLower(nm):gsub('%s+', ' ')]
            if id and avg and avg > 0 then got[id] = avg; n = n + 1 else skipped = skipped + 1 end
        end
    end
    if n > 0 then
        LVM_GA.pend = LVM_GA.pend or {}
        for id, v in pairs(got) do LVM_GA.pend[id] = v; LVM_GA.cache[id] = { v = v, t = os.time() } end
    end
end
-- ขอค่าไปแสดง (หน้าเว็บส่ง lvm|gavg:<id>) / ส่งค่าที่แกะได้ขึ้นเซิร์ฟเวอร์ : ทำใน main loop ไม่เรียก httpCall ใน callback
function LVM_gaReq(id) if tostring(id):match('^%d+$') then LVM_GA.wantGet = tostring(id) end end
function LVM_gaAllReq() LVM_GA.wantAll = true end   -- หน้าค้นหาขอรายการทั้งหมด (ของที่มีแค่ราคาเฉลี่ยเกม) : แคช 6 ชม.
function LVM_gaStep()
    local G = LVM_GA
    if netBusy then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then G.pend = nil; return end
    if G.pend and tonumber(cfg.main.share) == 1 and os.clock() - G.lastPost > 5 then
        local items, k = G.pend, 0
        G.pend = nil; G.lastPost = os.clock()
        httpCall('POST', url .. '/gameavg', encodeJson({ server = serverKey(), items = items }), function(ok, codeN)
        end)
        return
    end
    if G.wantAll and panelOpen then
        G.wantAll = nil
        if G.allJson and os.time() - (G.allAt or 0) < 21600 then sendBig('__lvmGaAll', 'if(window.LVM&&LVM.gameavgAll)LVM.gameavgAll(__s)', G.allJson); return end
        httpCall('GET', url .. '/gameavg?server=' .. viewKey() .. '&all=1', nil, function(ok, codeN, text)
            if not (ok and codeN == 200 and text) then return end
            local okj, d = pcall(decodeJson, text)
            if not (okj and type(d) == 'table' and type(d.items) == 'table') then return end
            local arr = {}
            for id, e in pairs(d.items) do
                if ITEMNAME[id] and type(e) == 'table' and #arr < 4000 then arr[#arr + 1] = { i = tostring(id), v = tonumber(e[1]), t = tonumber(e[2]), n = nameOf(id), y = ITEMTYPE[tostring(id)] } end
            end
            G.allJson, G.allAt = encodeJson(arr), os.time()
            if panelOpen then sendBig('__lvmGaAll', 'if(window.LVM&&LVM.gameavgAll)LVM.gameavgAll(__s)', G.allJson) end
        end)
        return
    end
    if G.wantGet and panelOpen then
        local id = G.wantGet; G.wantGet = nil
        local c = G.cache[id]
        if c and os.time() - c.t < 300 then sendBig('__lvmGa', 'if(window.LVM&&LVM.gameavg)LVM.gameavg(__s)', '{"id":"' .. id .. '","v":' .. c.v .. ',"t":' .. c.t .. '}'); return end
        httpCall('GET', url .. '/gameavg?server=' .. viewKey() .. '&ids=' .. id, nil, function(ok, codeN, text)
            if not (ok and codeN == 200 and text) then return end
            local okj, d = pcall(decodeJson, text)
            local e = okj and type(d) == 'table' and type(d.items) == 'table' and d.items[id] or nil
            local v, tt = e and tonumber(e[1]), e and tonumber(e[2])
            if v then G.cache[id] = { v = v, t = tt or os.time() }; if panelOpen then sendBig('__lvmGa', 'if(window.LVM&&LVM.gameavg)LVM.gameavg(__s)', '{"id":"' .. id .. '","v":' .. v .. ',"t":' .. (tt or 0) .. '}') end end
        end)
    end
end
-- แท่งเทียน/กราฟรายนาที (itempage): หน้าเว็บขอ lvm|candles:<id>|<tf>|<ฝั่ง>|<ชั่วโมง> -> main loop ยิง GET /candles (เซิร์ฟเวอร์ ข้อมูลรายนาที hist_m) -> ส่งผลกลับเป็น {"q":คำขอ,"r":ผลหรือ null}
-- ไม่ส่งอะไรขึ้นเซิร์ฟเวอร์เพิ่ม (อ่านอย่างเดียว) ; ไม่เรียก httpCall ใน callback
LVM_CD = { want = nil }
function LVM_candleReq(arg)
    local vid, tf, side, span, res = tostring(arg):match('^(%d+)|(%d+)|(%a+)|(%d+)|?(%a?)$')
    tf, span = tonumber(tf), tonumber(span)
    if res == '' then res = 'm' end
    if not vid or #vid > 7 or (side ~= 'sell' and side ~= 'buy') or not span or span < 1 then return end
    if res ~= 'm' and res ~= 'h' and res ~= 'd' then return end
    if span > (res == 'm' and 72 or 8760) then return end
    if tf ~= 1 and tf ~= 5 and tf ~= 15 and tf ~= 60 and tf ~= 240 and tf ~= 1440 then return end
    LVM_CD.want = { vid = vid, tf = tf, side = side, span = span, res = res }
end
function LVM_candleStep()
    local w = LVM_CD.want
    if not w or netBusy or not panelOpen then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then LVM_CD.want = nil; return end
    LVM_CD.want = nil
    local q = w.vid .. '|' .. w.tf .. '|' .. w.side .. '|' .. w.span .. (w.res ~= 'm' and ('|' .. w.res) or '')
    httpCall('GET', url .. '/candles?server=' .. viewKey() .. '&vid=' .. w.vid .. '&tf=' .. w.tf .. '&side=' .. w.side .. '&span=' .. w.span .. '&res=' .. w.res .. '&all=1', nil, function(ok, codeN, text)
        if not panelOpen then return end
        local body = (ok and codeN == 200 and text and text:sub(1, 1) == '{') and text or 'null'
        sendBig('__lvmCd', 'if(window.LVM&&LVM.candles)LVM.candles(__s)', '{"q":"' .. q .. '","r":' .. body .. '}')
    end)
end
-- ===== ข้อมูลไอเทมจากหน้าต่าง "ИНФОРМАЦИЯ О ПРЕДМЕТЕ" ของเกม (อ่านอย่างเดียว ไม่กดอะไรแทน) =====
-- หน้าเกมส่งข้อความกลับมาเป็น lvm|inf:k/N:<urlencoded> ; ตัดบรรทัดของผู้เล่นทิ้งตั้งแต่ในหน้า แล้วตัดซ้ำที่นี่และที่ server
local INFO_JS = [[(function(){if(window.__lvmInf6)return;window.__lvmInf6=1;
var cId='',cT=0,hId='',cC='',hC='',tile=null,last='',tm=0,K='на сервере';
function cols(el){var o=[],q=[el],d=0;while(q.length&&o.length<8&&d<40){var e=q.shift();d++;try{var s=getComputedStyle(e),t=(s.backgroundColor||'')+' '+(s.backgroundImage||''),m,re=/rgba?\((\d+),\s*(\d+),\s*(\d+)(?:,\s*([\d.]+))?\)/g;while(m=re.exec(t)){if(m[4]===undefined||+m[4]>0.3)o.push(m[1]+'.'+m[2]+'.'+m[3]);}}catch(x){}for(var i=0;i<e.children.length&&i<6;i++)if(e.children[i].tagName!=='IMG')q.push(e.children[i]);}return o.join(',');}
var DROP=/^(Покупка предмета|Продажа предмета|Введите|В наличии|У вас|Стоимость|Осталось|Уровень улучшения|Улучшение|Установлен|Принадлежн|Верность|Класс качества|Владел|Срок|Прочност|Характеристики|Цена|Ваш|Вы |Арендодатель|Средняя стоимость|Итого|Состояние надетого)/i;
var HEAD={'ИНФОРМАЦИЯ О ПРЕДМЕТЕ':1,'ВЫХОД':1,'ЗАКРЫТЬ':1};
function idAt(t){tile=null;var n=t;for(var i=0;i<6&&n&&n.querySelectorAll;i++,n=n.parentElement){if(n.id==='lvmRoot')return '';var a=n.getAttribute&&n.getAttribute('alt'),m=a&&/ID:(\d+)/.exec(a);if(m){tile=n.parentElement;return m[1];}var im=n.querySelectorAll('img[alt*="ID:"]');if(im.length===1){m=/ID:(\d+)/.exec(im[0].getAttribute('alt')||'');tile=n;return m?m[1]:'';}if(im.length>1)return '';}return '';}
document.addEventListener('mousedown',function(e){var v=idAt(e.target);if(v){cId=v;cT=Date.now();cC=tile?cols(tile):'';}},true);
document.addEventListener('mouseover',function(e){var v=idAt(e.target);if(v!==hId){hId=v;hC=v&&tile?cols(tile):'';}},true);
function scan(){var w=document.createTreeWalker(document.body,4),n,hit=null;
while(n=w.nextNode()){if(n.nodeValue&&n.nodeValue.indexOf(K)>=0){var p=n.parentElement;if(p&&p.tagName!=='SCRIPT'&&p.tagName!=='STYLE'&&p.getClientRects().length&&!(p.closest&&p.closest('#lvmRoot'))){hit=p;break;}}}
if(!hit)return;var box=hit;
for(var i=0;i<12&&box.parentElement&&box.parentElement!==document.body;i++){var q=box.parentElement;if(q.querySelectorAll('img').length>2||(q.innerText||'').length>6000)break;box=q;}
var t=box.innerText||'';if(t===last)return;last=t;
if(/Мои Т\/С|Тех\.паспорт|Загружать при входе|Заспавнить/.test(t)||/ОСНОВНАЯ СТАТИСТИКА|Номер телефона|Деньги в банке/.test(t))return;
var L=t.split('\n'),out=[],w=0;
for(var j=0;j<L.length;j++){var s=L[j].replace(/\s+/g,' ').trim(),b=s.replace(/^[-–—•\s]+/,'');if(HEAD[s.toUpperCase()])continue;if(/^Состояние надетого/.test(b)){w=1;continue;}if(w&&(/^\d+\.\s/.test(b)||/^[^A-Za-z0-9Ѐ-ӿ]/.test(b)))continue;w=0;var um=/^Улучшение:\s*\d+\s*\/\s*(\d+)/.exec(b);if(um){out.push('#upmax:'+um[1]);continue;}var ul=/Уровень улучшения:\s*\+?(\d+)\s*\/\s*(\d+)/.exec(b);if(ul){out.push('#lvl:'+ul[1]);out.push('#upmax:'+ul[2]);continue;}if(b&&(DROP.test(b)||/^\d+\.\s/.test(b)))continue;out.push(s);}
var fresh=Date.now()-cT<15000,c=fresh?cId:'';
var msg=encodeURIComponent(c+'\u0001'+hId+'\u0001'+(fresh?cC:'')+'\u0001'+hC+'\u0001'+out.join('\n')),N=Math.ceil(msg.length/3000);
for(var k=0;k<N;k++){try{window.cef.SendMessage('lvm|inf:'+(k+1)+'/'+N+':'+msg.substr(k*3000,3000),0);}catch(e){}}}
new MutationObserver(function(){clearTimeout(tm);tm=setTimeout(scan,300);}).observe(document.body,{childList:true,subtree:true,characterData:true});})();]]
local function asciiJs(str)   -- เฉพาะตัวอักษร non-ASCII -> \uXXXX (ตัวโค้ดเหมือนเดิม)
    return (str:gsub('[\192-\247][\128-\191]*', function(ch)
        local c, n = ch:byte(1), #ch
        local cp = n == 2 and (c % 0x20) * 0x40 + ch:byte(2) % 0x40
            or n == 3 and (c % 0x10) * 0x1000 + ch:byte(2) % 0x40 * 0x40 + ch:byte(3) % 0x40 or 0x3F
        return string.format('\\u%04X', cp)
    end):gsub('\n', ''))
end
local INFO_JS_A = asciiJs(INFO_JS)
local infBuf, wantInfo, infoSent = {}, nil, {}
local function urlDecode(s) return (s:gsub('%%(%x%x)', function(h) return string.char(tonumber(h, 16)) end)) end
local INFO_DROP = { 'ПОКУПКА ПРЕДМЕТА', 'ПРОДАЖА ПРЕДМЕТА', 'Покупка предмета', 'Продажа предмета', 'Введите','В наличии', 'У вас', 'Стоимость', 'Осталось', 'Уровень улучшения', 'Улучшение', 'Установлен', 'Принадлежн', 'Верность', 'Класс качества', 'Владел', 'Срок', 'Прочност', 'Характеристики', 'Цена', 'Ваш', 'Арендодатель', 'Средняя стоимость', 'Итого', 'Состояние надетого' }
local function doInfo(raw)
    if tonumber(cfg.main.share) ~= 1 then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    local cId, hId, cC, hC, text = raw:match('^(%d*)\1(%d*)\1([%d.,]*)\1([%d.,]*)\1(.*)$')
    if not text or LVM_isProfile(text) then return end
    text = LVM_wornDropText(text)
    local nick = myNick() or ''
    local lines, name, en = {}, nil, nil
    for ln in (text .. '\n'):gmatch('(.-)\n') do
        local el = ln:match('^#lvl:(%d+)$')
        if el then en = tonumber(el)   -- ระดับตีบวกของชิ้นนี้: ใช้แยกเกรด ไม่เก็บเป็นคำอธิบาย
        else
            local bare = ln:gsub('^[%s%-–—•]+', '')
            local drop = (nick ~= '' and ln:find(nick, 1, true)) or bare:match('^%d+%.%s')
            if not drop then for _, p in ipairs(INFO_DROP) do if bare:sub(1, #p) == p then drop = true; break end end end
            if not drop then
                lines[#lines + 1] = ln
                -- ชื่อ = บรรทัดแรกที่มีตัวหนังสือ: "Одежда: Cash" -> Cash, หรือ "Shawn Blue" ทั้งบรรทัด
                if not name and ln:match('%S') and ln:sub(1, 1) ~= '#' then name = ln:match(':%s*(.-)%s*$') or ln:match('^%s*(.-)%s*$') end
            end
        end
    end
    -- หาว่าเป็นไอเทมไหน: ชื่อในบรรทัดแรก ("Одежда: Cash" / "Предмет: Ларец") เทียบรายชื่อไอเทม + ช่องที่คลิก/ชี้อยู่
    local cand = {}
    if name and name ~= '' then for id, nm in pairs(ITEMNAME) do if nm == name then cand[#cand + 1] = tostring(id) end end end
    local base
    for _, id in ipairs(cand) do if id == cId or id == hId then base = id end end
    if not base and #cand == 1 then base = cand[1] end
    if not base and #cand == 0 and cId ~= '' and (hId == '' or hId == cId) then base = cId end
    if not base then return end
    -- สกินหลายระดับ (★): ข้อมูลต่างกันตามระดับ แต่ ID เดียวกัน -> ดูสีพื้นช่องที่คลิก/ชี้ เทียบกับสีที่เรียนจากกระเป๋า
    local vid = base
    local tiers = {}
    for _, T in ipairs({ MKDB.bg or {}, ITEMBG }) do
        for k, hex in pairs(T) do
            local b, t = tostring(k):match('^(%d+)~t(%d+)$')
            if b == base and type(hex) == 'string' then tiers[k] = hex end
        end
    end
    if next(tiers) then
        local colStr = (base == cId and cC ~= '' and cC) or (base == hId and hC) or ''
        local plainHex = (MKDB.bg or {})[base] or ITEMBG[base]
        local best, bestD, second = nil, 1e9, 1e9
        local function consider(k, hex)
            local hr, hg, hb = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
            if not hb then return end
            for r, g, b in colStr:gmatch('(%d+)%.(%d+)%.(%d+)') do
                local d = math.abs(r - hr) + math.abs(g - hg) + math.abs(b - hb)
                if d < bestD then if best ~= k then second = bestD end; best, bestD = k, d
                elseif d < second and best ~= k then second = d end
            end
        end
        for k, hex in pairs(tiers) do consider(k, hex) end
        if plainHex then consider(base, plainHex) end
        local f = io.open(LOGD .. '\\infodiag.txt', 'a')   -- บันทึกไว้ตรวจว่าจับระดับถูกไหม (มีแค่ id/สี)
        if f then f:write(os.date('%m-%d %H:%M:%S '), base, ' cols=', colStr, ' best=', tostring(best), ' d=', tostring(bestD), ' 2nd=', tostring(second), '\n'); f:close() end
        -- ต้องใกล้พอ และชนะอันดับสองชัดเจน ไม่งั้นไม่เก็บ (กันข้อมูลไปติดผิดระดับ)
        if not best or bestD > 45 or second - bestD < 20 then return end
        vid = best
    end
    -- ตีบวก (+N): แยกคำอธิบายตามระดับ -> ต่อ ~eN เข้ากับ vid (ดาว+ตีบวก = base~tTeN, ตีบวกล้วน = base~eN)
    if en and en > 0 then
        if vid:find('~t', 1, true) then vid = vid .. 'e' .. en else vid = base .. '~e' .. en end
    end
    local key = table.concat(lines, '\n')
    local prev = infoSent[vid]
    if prev and prev.k == key and os.clock() - prev.t < 1800 then return end   -- ส่งไปแล้ว ไม่ยิงซ้ำ
    infoSent[vid] = { k = key, t = os.clock() }
    httpCall('POST', url .. '/info', encodeJson({ server = serverKey(), base = base, vid = vid, lines = lines }), function() end)
end

-- คำอธิบายไอเทมจาก "หน้าต่างซื้อ/ขาย" ที่ผู้เล่นคลิกเอง (ข้อความ dialog เดียวกับที่สแกนเนอร์อ่าน) -> /info
-- ก่อนหน้านี้เก็บเฉพาะจากหน้าต่างข้อมูลไอเทม ซึ่งข้อความตกหล่นง่าย ตอนนี้ได้ฉบับเต็มจากหน้าต่างที่คลิกอยู่แล้ว
-- ตัดเฉพาะบรรทัดของผู้เล่น ("У вас ...") ; เซิร์ฟเวอร์กรองบรรทัดราคา/ปุ่ม และไม่ให้ฉบับที่สั้นกว่าทับฉบับที่ครบกว่า
function LVM_dlgInfo(shopName, slot, side, rawText)
    LVMQ = LVMQ or {}; LVMQ.dinfo = LVMQ.dinfo or {}
    if #LVMQ.dinfo >= 20 then return end
    LVMQ.dinfo[#LVMQ.dinfo + 1] = { shop = shopName, slot = slot, side = side, text = tostring(rawText or '') }
end
-- หน้าต่างสถิติ/โปรไฟล์ผู้เล่น (เบอร์โทร/เงินในบัญชี ฯลฯ) ห้ามอ่าน/ส่งเด็ดขาด : นับป้ายที่ต่างกัน >= 3 = ทิ้งทั้งชุด
LVM_PROFILE_LAB = { 'ОСНОВНАЯ СТАТИСТИКА', 'Номер телефона', 'Деньги в банке', 'Деньги на депозите', 'Банковская карта', 'ЗП во фракции', 'Проведено времени в игре',
    'Гражданство', 'Текущее состояние счета', 'Законопослушность', 'Уровень розыска', 'Организация', 'Семья', 'Наличные деньги', 'Предупреждения', 'Зависимость от укропа' }
-- สถานะชุดที่ "ผู้ส่ง" สวมอยู่ ("Состояние надетого легендарного сэта (7/8):" + รายการใต้มัน) = ข้อมูลของผู้ส่ง ไม่ใช่ของไอเทม : ตัดทิ้งเสมอ ทุกรุ่น (หัวข้อ + รายการจนบรรทัดว่าง/ไม่ใช่รายการ)
function LVM_wornDropText(s)
    local W, out, under = 'Состояние надетого', {}, false
    for ln in (tostring(s):gsub('\r', '') .. '\n'):gmatch('([^\n]*)\n') do
        local q = (ln:gsub('{%x%x%x%x%x%x}', ''))
        q = (q:gsub('^[%s%-%*]+', ''))
        local p = (q:gsub('^:[%w_+%-]+:%s*', ''))
        if q == '' then under = false; out[#out + 1] = ln
        elseif p:sub(1, #W) == W then under = true
        elseif under and (p ~= q or q:match('^%d+%.%s') or (q:byte(1) or 0) >= 0xE1) then -- รายการใต้หัวข้อ (เลขข้อ/จุด/อีโมจิ) : ข้าม
        else under = false; out[#out + 1] = ln end
    end
    return table.concat(out, '\n')
end
function LVM_isProfile(u)
    local n = 0
    for _, k in ipairs(LVM_PROFILE_LAB) do if tostring(u):find(k, 1, true) then n = n + 1 end end
    return n >= 3
end
function LVM_pumpDlgInfo()
    if netBusy or not LVMQ or not LVMQ.dinfo or #LVMQ.dinfo == 0 then return end
    local job = table.remove(LVMQ.dinfo, 1)
    local url = srvUrl()
    if url == '' or tostring(cfg.main.code or '') == '' or tonumber(cfg.main.share) ~= 1 then return end
    local shop = (myShops())[job.shop]
    if type(shop) ~= 'table' then return end
    local rec = (job.side == 'buy' and shop._bsl or shop._sl)
    rec = type(rec) == 'table' and rec[tostring(job.slot)] or nil
    if type(rec) ~= 'table' or not rec[1] then return end
    local vid = tostring(rec[1])
    local base = vid:match('^(%d+)'); if not base then return end
    local tier = vid:match('~t(%d+)')
    local key = tier and (base .. '~t' .. tier) or base       -- ตีบวก (~eN) ใช้คำอธิบายของ id/ดาวเดียวกัน
    local lines = {}
    if LVM_isProfile(cp2u(job.text)) then return end
    for ln in (LVM_wornDropText(cp2u(job.text)):gsub('{%x%x%x%x%x%x}', '') .. '\n'):gmatch('([^\n]*)\n') do
        local bare = ln:gsub('^[%s%-–—•]+', '')
        if not ln:find('У вас', 1, true) and bare:find('Арендодатель', 1, true) ~= 1 and bare:find('Средняя стоимость', 1, true) ~= 1 and bare:find('Итого', 1, true) ~= 1 then lines[#lines + 1] = ln end
        if #lines >= 90 then break end
    end
    while lines[1] and lines[1]:match('^%s*$') do table.remove(lines, 1) end
    if #lines < 2 or (lines[1] or ''):match('^%s*%[%d%]') then return end    -- เมนู/กล่องข้อความสั้น ไม่ใช่คำอธิบาย
    local k = table.concat(lines, '\n')
    local prev = infoSent[key]
    if prev and prev.k == k and os.clock() - prev.t < 1800 then return end
    infoSent[key] = { k = k, t = os.clock() }
    httpCall('POST', url .. '/info', encodeJson({ server = serverKey(), base = base, vid = key, lines = lines }), function() end)
end


-- ร้านของเราถูกลบ / หมดสัญญาเช่าแผง: เซิร์ฟเวอร์ส่งข้อความแจ้งในแชต -> แจ้งกองกลางให้ซ่อนร้านเราทันที (ไม่รอ 24 ชม.)
-- ตรวจแค่วลีสั้น ๆ ในข้อความเดียว ไม่เก็บ ไม่บันทึก และไม่ส่งข้อความแชตของใครเลย ส่งเฉพาะ "ชื่อร้านของเราเอง"
local CLOSE_PHRASES = { 'удалил вашу лавку', 'Лавка была удалена', 'лавка была удалена', 'время аренды аксессуара вышло' }
-- วลีปิดร้านเพิ่ม: ถอดแผงเอง / ออกจากแผง (รวมหลุด) / หมดเวลาตั้งของ / ไม่เช่าต่อ
for _, ph in ipairs({ 'Вы сняли лавку', 'Ваша лавка была закрыта', 'закончилось время для настройки товаров', 'Вы отказались от аренды лавки' }) do CLOSE_PHRASES[#CLOSE_PHRASES + 1] = ph end
-- วลีเปิดร้าน: เช่า/ตั้งแผงสำเร็จ -> เลิกซ่อนร้านเรา
local OPEN_PHRASES = { 'Вы успешно арендовали лавку', 'Вы успешно выставили лавку', 'Вы успешно установили или арендовали лавку' }
function LVM_chatShopOpened(text)
    if type(text) ~= 'string' or #text > 600 then return end
    local u = cp2u(text)
    for _, ph in ipairs(OPEN_PHRASES) do
        if u:find(ph, 1, true) then
            local mine = myNick(); local shop = mine and (myShops())[mine]
            if type(shop) == 'table' and shop.closed then shop.closed = nil; shop.t = os.time(); dbDirty = true; buildMarket() end
            return
        end
    end
end
function LVM_chatShopClosed(text)
    if type(text) ~= 'string' or #text > 600 then return end
    local u = cp2u(text)
    for _, ph in ipairs(CLOSE_PHRASES) do
        if u:find(ph, 1, true) then
            LVMQ = LVMQ or {}
            if not LVMQ.closedAt or os.clock() - LVMQ.closedAt > 60 then LVMQ.closed = true; LVMQ.closedAt = os.clock() end
            pcall(LVM_ownWipeSlots)   -- แผงปิด/ถูกลบ/หมดเช่า = ล้างรายการที่จำไว้ (เปิดใหม่แล้วไม่เอาของเก่ากลับมา)
            return
        end
    end
end
-- ===== เจ้าของร้านออฟไลน์ (หลุด/ออกเกม) = ซ่อนร้านนั้น : ดูจากรายชื่อผู้เล่นที่ออนไลน์ในเซิร์ฟเวอร์ (เกมมีให้อยู่แล้ว) =====
-- แต่ละเครื่องตัดสินเอง ไม่ต้องเชื่อรายงานจากเครื่องอื่น ; ใช้เมื่อรายชื่อ "พร้อม" เท่านั้น (มีคน >= 5 และมีชื่อเราเอง) กันซ่อนผิดตอนเพิ่งเข้าเกม
function LVM_onlineScan()
    LVMQ = LVMQ or {}
    if os.clock() < (LVMQ.onlAt or 0) then return end
    LVMQ.onlAt = os.clock() + 15
    local t0 = os.clock()
    local okm, mx = pcall(sampGetMaxPlayerId, false)
    if not okm or type(mx) ~= 'number' then LVMQ.onl = nil; return end
    local set, n, sum = {}, 0, 0
    for id = 0, math.min(mx, 1003) do
        local okc, c = pcall(sampIsPlayerConnected, id)
        if okc and c then
            local okn, nm = pcall(sampGetPlayerNickname, id)
            if okn and type(nm) == 'string' and nm ~= '' then
                local l = nm:lower(); set[l] = true; n = n + 1
                sum = (sum + #l * 31 + l:byte(1) * 7 + l:byte(#l) * 13 + (l:byte(math.ceil(#l / 2)) or 0)) % 2147483647
            end
        end
    end
    local me = myNick()
    if me and me ~= '' and not me:match('^Player_%x+$') then LVMQ.lastNick = me; LVMQ.lastSrv = serverKey() end   -- จำชื่อ/เซิร์ฟตอนออนไลน์ปกติ ไว้ใช้ตอนหลุด (LVM_ownDisconnect)
    -- เปิดสคริปต์ใหม่ = ร้านตัวเองเริ่มว่าง (แครช/ไฟดับ = ต้องตั้งแผงใหม่) ไม่เอารายการเก่าในไฟล์มาใช้ ; ทำครั้งเดียวตอนรู้ชื่อตัวละครจริง
    if LVMQ.lastNick == me and not LVMQ.startWiped then LVMQ.startWiped = true; pcall(LVM_ownStartWipe) end   --@@MOB@@
    if me and me ~= '' and not set[me:lower()] then set[me:lower()] = true; n = n + 1 end   -- sampIsPlayerConnected ไม่นับตัวเราเอง (ตัวละครของเรา "ออนไลน์" อยู่แล้ว)
    local ready = n >= 5 and me ~= nil and me ~= ''
    local eff = ready and set or nil   -- รายชื่อไม่พร้อม = ไม่ซ่อนอะไร
    LVMQ.onl = eff
    -- รายชื่อร้านที่ "ซ่อนเพราะเจ้าของไม่อยู่ / เจ้าของกลับมาแต่ยังไม่มีข้อมูลใหม่" (เฉพาะร้านที่ยังสด : ร้านเก่าเกิน maxAge ถูกซ่อนด้วยอายุอยู่แล้ว)
    local hid, seen = {}, {}
    if eff and not viewSrv then
        LVMQ.offAt = LVMQ.offAt or {}
        local ma = 24   -- (แยกจากอายุร้านที่แสดง: ใช้ตัดสินว่าร้านที่เจ้าของไม่อยู่ "สดพอ" ให้ซ่อน ; คงเดิม 24 ชม.)
        local fresh = os.time() - (ma * 3600)
        local function chk(t)
            for name, sh in pairs(t or {}) do
                local k = tostring(name):lower()
                if type(sh) == 'table' and not seen[k] then
                    local st = tonumber(sh.t) or 0
                    if not eff[k] then
                        if not LVMQ.offAt[k] then LVMQ.offAt[k] = os.time() end   -- เจ้าของหายไปตอนนี้
                    elseif LVMQ.offAt[k] and st > LVMQ.offAt[k] then
                        LVMQ.offAt[k] = nil   -- มีข้อมูลร้านใหม่กว่าตอนที่เขาหายไปแล้ว -> แสดงได้
                    end
                    if st >= fresh and LVM_shopHidden(name, sh, eff) then seen[k] = true; hid[#hid + 1] = tostring(name) end
                end
            end
        end
        pcall(chk, POOL); pcall(chk, (myShops()))
        table.sort(hid)
    end
    -- จับเวลาการสแกน (ไว้ดูว่ากินเครื่องแค่ไหน) : จดสรุปทุก 40 รอบ (~10 นาที)
    local dt = (os.clock() - t0) * 1000
    LVMQ.onlMs = (LVMQ.onlMs or 0) + dt; LVMQ.onlMax = math.max(LVMQ.onlMax or 0, dt); LVMQ.onlCnt = (LVMQ.onlCnt or 0) + 1
    if LVMQ.onlCnt >= 40 then
        LVMQ.onlMs, LVMQ.onlMax, LVMQ.onlCnt = 0, 0, 0
    end
    -- สร้างตลาดใหม่เฉพาะเมื่อ "ชุดร้านที่ซ่อน" เปลี่ยนจริง (คนเข้า/ออกเกมทั่วไปไม่ทำให้สร้างใหม่ทุก 15 วิ)
    local sig = (eff and 'r' or 'x') .. ':' .. table.concat(hid, ',')
    if sig ~= LVMQ.onlSig then
        local was = LVMQ.onlSig; LVMQ.onlSig = sig
        pcall(buildMarket); uiDirty = true
        if was == nil or was:sub(1, 1) ~= sig:sub(1, 1) then   -- จดเฉพาะตอนสถานะ พร้อม/ไม่พร้อม เปลี่ยน
            local f = io.open(LOGD .. '\\online.log', 'a')
            if f then f:write(os.date('%H:%M:%S '), 'ready=', tostring(ready), ' n=', tostring(n), ' max=', tostring(mx), ' me=', tostring(me), '\n'); f:close() end
        end
    end
end
function LVM_pumpClosed()
    if netBusy then return end
    LVMQ.closed = nil
    local name = LVMQ.closedName or myNick()   -- closedName/closedSrv = ตอนตัวละครหลุด (ชื่อ/เซิร์ฟตอนนั้น ตอนหลุด myNick() อาจว่าง)
    local sk = LVMQ.closedSrv or serverKey()
    LVMQ.closedName, LVMQ.closedSrv = nil, nil
    if not name or name == '' then return end
    local shop = ((MKDB.srv or {})[sk] or {})[name]
    if type(shop) == 'table' then shop.closed = os.time(); dbDirty = true end     -- ซ่อนในเครื่องเรา (ข้อมูลเดิมยังอยู่ในไฟล์)
    buildMarket()
    local url = srvUrl()
    if url == '' or tostring(cfg.main.code or '') == '' or tonumber(cfg.main.share) ~= 1 then return end
    httpCall('POST', url .. '/shop/closed', encodeJson({ server = sk, name = name }), function() end)
end
-- ตัวละครหลุด/ถูกตัด (แพ็กเก็ต RakNet 32 เซิร์ฟเวอร์ปิดการเชื่อมต่อ, 33 การเชื่อมต่อขาด, 34 เชื่อมต่อใหม่) : ล้างร้านตัวเองออกจากตลาดทันที
-- แผงในเกมยังอยู่ (เกมบอกตอนล็อกอินกลับว่า "лавка осталась на прежнем месте") แต่เราไม่รู้ว่าของเปลี่ยนไปไหมตอนไม่อยู่ -> เปิดเมนูแผง [1] ให้สคริปต์อ่านรายการจริงใหม่ ร้านจึงกลับมา
function LVM_ownDisconnect(pid)
    LVMQ = LVMQ or {}
    if os.clock() < (LVMQ.dcAt or 0) then return end
    LVMQ.dcAt = os.clock() + 5   -- 32/33/34 มักมาติดกัน ทำครั้งเดียว
    local nick, sk = LVMQ.lastNick, LVMQ.lastSrv   -- จดไว้ตอนออนไลน์ปกติ (ตอนหลุด/เข้าใหม่ชื่ออาจเป็น Player_xxxx หรือว่าง)
    if not nick or not sk or sk == '?' then return end
    local shop = ((MKDB.srv or {})[sk] or {})[nick]
    if type(shop) ~= 'table' then return end
    if not next(shop.sell or {}) and not next(shop.buy or {}) then return end   -- ไม่มีร้านให้ล้าง
    shop._sl, shop._q, shop._bsl, shop._qb, shop._ob = {}, {}, {}, {}, nil
    shop.sell, shop.sq, shop.sl, shop.buy, shop.bq, shop.bl = {}, {}, {}, {}, {}, {}
    shop.t = os.time(); shop.closed = os.time(); dbDirty = true
    LVMQ.ownPA = nil
    LVMQ.closed = true; LVMQ.closedAt = os.clock(); LVMQ.closedName, LVMQ.closedSrv = nick, sk
end
-- ส่งสถิติซื้อขายที่เจ้าของแผงเห็นขึ้นเซิร์ฟเวอร์ (/stats/trade) : เฉพาะเมื่อเปิดแชร์ + ล็อกอินแล้ว ; ข้อมูล = ชื่อของ/ไอดี ราคาต่อชิ้น จำนวน ชนิด (sold/bought) ไม่มีชื่อผู้เล่น
function LVM_statFlush()
    local q = LVMQ and LVMQ.statQ
    if type(q) ~= 'table' or #q == 0 or os.clock() < (LVMQ.statAt or 0) then return end
    if netBusy or not okEffil then return end   -- เน็ตกำลังใช้อยู่ (เช่น /shop/closed): httpCall จะทิ้งคำขอเงียบ ๆ รอรอบหน้าโดยยังไม่ดึงรายการออกจากคิว
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if tonumber(cfg.main.share) ~= 1 or url == '' or code == '' then LVMQ.statQ = {}; return end   -- ไม่ได้แชร์: ไม่ส่งและไม่เก็บค้าง
    local sk = serverKey()
    if sk == '?' then return end
    LVMQ.statAt = os.clock() + 8
    local batch, rest = {}, {}
    for i = 1, #q do if i <= 30 then batch[#batch + 1] = q[i] else rest[#rest + 1] = q[i] end end
    LVMQ.statQ = rest
    httpCall('POST', url .. '/stats/trade', encodeJson({ server = sk, events = batch }), function(ok, codeN)
        if ok and (codeN == 200 or codeN == 400 or codeN == 403) then return end
        for _, ev in ipairs(batch) do   -- ส่งไม่สำเร็จ (เน็ต/429): คืนเข้าคิว ส่งรอบหน้า
            if #LVMQ.statQ < 60 then LVMQ.statQ[#LVMQ.statQ + 1] = ev end
        end
    end)
end

-- @@DUPGUARD_BEGIN@@  (ตัวหมายสำหรับชุดทดสอบ tools/tests/test_dupguard.py: ไม่ใช่บล็อกที่ถูกตัดจากรุ่นปล่อย)
-- กันสคริปต์ซ้ำ: ผู้ใช้วางไฟล์ใหม่ไว้ข้างไฟล์เก่า (เช่น LavkaMarket.lua + LavkaMarket_static (1).lua) แล้วสคริปต์ตัวเดียวกันรันสองตัว
-- กติกา: รุ่นใหม่กว่าชนะ ; รุ่นเท่ากัน -> ชื่อไฟล์ที่เรียงก่อนชนะ (ทุกสำเนาคิดตรงกัน ไม่ปิดทั้งคู่) ; ตัวแพ้ปิดตัวเอง ตัวชนะปิดตัวแพ้ (รวมรุ่นเก่าที่ไม่มีตัวกันนี้)
function LVM_dupGuard(force)
    LVMQ = LVMQ or {}
    if not force and (LVMQ.dupAt or 0) > os.clock() then return false end
    LVMQ.dupAt = os.clock() + 10          -- เช็กซ้ำทุก 10 วินาที (กรณีสำเนาเก่าโหลดทีหลัง)
    local okm, me = pcall(thisScript)
    if not okm or not me then return false end
    local ok, list = pcall(function() return script.list() end)
    if not ok or type(list) ~= 'table' then return false end
    local function base(p) return (tostring(p):match('[^\\/]+$')) or tostring(p) end
    local mypath = tostring(me.path or ''):lower()
    local mv = tostring(me.version or '')
    for _, s in ipairs(list) do
        local okp, sp, sname, sver, sdead = pcall(function() return tostring(s.path or ''):lower(), s.name, tostring(s.version or ''), s.dead end)
        if okp and sp ~= '' and sp ~= mypath and sname == me.name and not sdead then
            local iLose
            if sver ~= mv then iLose = verNewer(sver, mv) else iLose = sp < mypath end
            LVMQ.dupSeen = LVMQ.dupSeen or {}
            if iLose then
                if not LVMQ.dupSeen.self then LVMQ.dupSeen.self = true; msg('dup_self', base(mypath)) end
                pcall(function() me:unload() end)
                return true
            else
                if not LVMQ.dupSeen[sp] then LVMQ.dupSeen[sp] = true; msg('dup_other', base(sp)) end
                pcall(function() s:unload() end)
            end
        end
    end
    return false
end
-- @@DUPGUARD_END@@

-- ===== รุ่น static (blast.hk / arz-wiki): ไม่มีตัวอัปเดตในตัว -> เช็กเวอร์ชันผ่าน API ทางการของ arz-wiki แล้ว "แจ้งเตือนพร้อมลิงก์" เท่านั้น =====
-- อ่านอย่างเดียว: ไม่ดาวน์โหลด ไม่เขียนทับไฟล์ ไม่ส่งรหัส/ข้อมูลผู้ใช้ (ส่งแค่เลขสคริปต์กับเลขเวอร์ชันที่ใช้อยู่ ตามที่ API กำหนด) รุ่นอัปเดตเองไม่ทำงานส่วนนี้
local ARZ_SCRIPT_ID = 104462
function LVM_arzCheck()
    if not STATIC or netBusy or not okEffil then return end
    LVMQ = LVMQ or {}
    if (LVMQ.arzAt or 0) > os.clock() then return end
    LVMQ.arzAt = os.clock() + 3600              -- เช็กทุก 1 ชม. + ทุกครั้งที่เปิดหน้าต่าง (จำกัดนาทีละครั้ง) ; ตอนเปิดเกมเช็กครั้งแรก
    local cur = tostring(thisScript().version or ''):match('^[%d%.]+')
    if not cur then return end
    httpCall('GET', 'https://arz-wiki.com/api/arz/v1/scripts/' .. ARZ_SCRIPT_ID .. '/check?format=text&version=' .. cur, nil, function(ok, codeN, text)
        if not (ok and codeN == 200 and type(text) == 'string') then LVMQ.arzAt = os.clock() + 1800; return end
        local flag, latest, url = text:match('^%s*(%d)%s*\r?\n%s*([%d%.]+)%s*\r?\n%s*(%S+)')
        -- แสดงเฉพาะลิงก์ในโดเมน arz-wiki ของเราเท่านั้น (ไม่แสดงลิงก์แปลกที่ไม่คาดคิด) และแจ้งครั้งเดียวต่อเวอร์ชัน
        if flag == '0' then LVMQ.newVer = nil end
        if flag == '1' and latest and url and url:find('^https://arz%-wiki%.com/') then
            LVMQ.newVer = { v = latest, url = url }
            if panelOpen then cefEval("if(window.LVM&&LVM.newver)LVM.newver('" .. jsText(encodeJson(LVMQ.newVer)) .. "')") end
        end
        if flag == '1' and latest and url and url:find('^https://arz%-wiki%.com/') and LVMQ.arzNotified ~= latest then
            LVMQ.arzNotified = latest
            local line = ct('arznew')
            local okf, r = pcall(string.format, line, latest, url)
            sampAddChatMessage('[LavkaMarket] ' .. (okf and r or line), 0x88CCFF)
        end
    end)
end

-- ===== อัปเดตสคริปต์ในตัว (ไฟล์จากเซิร์ฟเวอร์เราเท่านั้น: LavkaMarket.lua + LavkaMarket/web/*) =====
function verNewer(a, b)   -- "0.5" > "0.4.9" ?
    local pa, pb = {}, {}
    for n in tostring(a or ''):gmatch('%d+') do pa[#pa + 1] = tonumber(n) end
    for n in tostring(b or ''):gmatch('%d+') do pb[#pb + 1] = tonumber(n) end
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x > y end
    end
    return false
end
updServer = false
local function adler32(str)
    local a, b = 1, 0
    for i = 1, #str, 2048 do
        local t = { str:byte(i, math.min(i + 2047, #str)) }
        for j = 1, #t do a = (a + t[j]) % 65521; b = (b + a) % 65521 end
    end
    return b * 65536 + a
end
local function updTarget(path)   -- path จาก manifest -> ไฟล์ในเครื่อง (รับเฉพาะที่อนุญาต)
    path = tostring(path or '')
    if path == 'LavkaMarket.lua' then return DIR .. '\\LavkaMarket.lua' end
    local fn = path:match('^LavkaMarket/web/([%w_%-]+%.%w+)$')
    if fn then return BASE .. '\\web\\' .. fn end
    return nil
end
local upd = nil   -- { stage = 'manifest'|'file'|'apply', ver, files, i, data }
local function updLog(line)   -- LavkaMarket/logs/update.log (ในเครื่องเท่านั้น)
    local f = io.open(LOGD .. '\\update.log', 'a')
    if f then f:write(os.date('%Y-%m-%d %H:%M:%S '), tostring(line), '\n'); f:close() end
end
local updMeta = nil   -- { ver, notes, files = {{path,size}} } จาก manifest (ไว้แสดงในหน้าต่างอัปเดต)
local function updUi(state, a, b)
    pcall(updLog, ('state=%s %s %s'):format(tostring(state), tostring(a), tostring(b)))
    local o = { s = state, a = a, b = b, cur = tostring(thisScript().version or '') }
    if updMeta then o.ver, o.notes, o.files = updMeta.ver, updMeta.notes, updMeta.files end
    if panelOpen then cefEval("if(window.LVM&&LVM.upd)LVM.upd('" .. jsText(encodeJson(o)) .. "')") end
end
local function updFail(why)
    upd = nil; updUi('err', why); msg('upderr', why)
end
local function updStep()
    if STATIC then upd = nil; msg('upd_static'); return end   -- เวอร์ชัน static: ไม่มีตัวอัปเดตในตัว (อัปเดตผ่าน Discord/GitHub)
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if not upd or url == '' or code == '' then return end
    if upd.stage == 'manifest' then
        upd.stage = 'wait'
        upd.msrc = upd.msrc or 1   -- แหล่ง manifest: 1 = GitHub (หลัก), 2 = เซิร์ฟกองกลาง (สำรอง)
        local murl = (upd.msrc == 1) and (GH_RAW .. '/manifest.json')
            or (url .. '/update/manifest?v=' .. tostring(thisScript().version or '0'))
        httpCall('GET', murl, nil, function(ok, codeN, text)
            if not upd then return end   -- ผู้ใช้กดยกเลิกระหว่างรอ
            local okj, d = false, nil
            if ok and codeN == 200 and text then okj, d = pcall(decodeJson, text) end
            if not okj or type(d) ~= 'table' or type(d.files) ~= 'table' then
                if upd.msrc == 1 then   -- GitHub ไม่ได้ -> ลองเซิร์ฟกองกลางแทน
                    upd.msrc = 2; upd.stage = 'manifest'; pcall(updLog, 'manifest: github พลาด -> ลองเซิร์ฟสำรอง'); return
                end
                return updFail('manifest')
            end
            if not verNewer(d.version, thisScript().version) then upd = nil; updUi('latest'); msg('updnone'); return end
            for _, f in ipairs(d.files) do
                if not updTarget(f.path) or not tonumber(f.size) or not tonumber(f.adler) then return updFail('bad file ' .. tostring(f.path)) end
            end
            local fl = {}
            for _, f in ipairs(d.files) do fl[#fl + 1] = { path = tostring(f.path), size = tonumber(f.size) } end
            local cur, nn = thisScript().version, {}   -- หน้าต่างอัปเดต: โชว์เฉพาะเวอร์ชันที่ใหม่กว่าของที่มีอยู่ (ไม่ยาว)
            if type(d.notes) == 'table' then for _, e in ipairs(d.notes) do if type(e) == 'table' and e.v and verNewer(tostring(e.v), cur) then nn[#nn + 1] = e end end end
            updMeta = { ver = tostring(d.version), notes = nn, files = fl }
            upd.ver, upd.files, upd.i, upd.data = tostring(d.version), d.files, 1, {}
            if upd.ask then upd.stage = 'ask'; updUi('ask')   -- รอผู้ใช้กด "อัปเดตเลย" ในหน้าต่าง
            else upd.stage = 'file'; updUi('dl', 1, #d.files) end
        end)
    elseif upd.stage == 'file' then
        local f = upd.files[upd.i]
        if not f then upd.stage = 'apply'; updUi('apply', #upd.files, #upd.files); return end
        upd.stage = 'wait'
        -- โหลดไฟล์จาก url ใน manifest ถ้ามี (GitHub) ไม่งั้นจากเซิร์ฟกองกลาง
        local furl = (type(f.url) == 'string' and f.url ~= '') and f.url or (url .. '/update/file?path=' .. f.path)
        httpCall('GET', furl, nil, function(ok, codeN, text)
            if not (ok and codeN == 200 and text) then return updFail('download ' .. f.path) end
            if #text ~= tonumber(f.size) or adler32(text) ~= tonumber(f.adler) then return updFail('checksum ' .. f.path) end
            upd.data[f.path] = text; upd.i = upd.i + 1; upd.stage = 'file'
            updUi('dl', upd.i, #upd.files)   -- a = ไฟล์ที่กำลังโหลด (เกินจำนวน = โหลดครบแล้ว)
        end)
    elseif upd.stage == 'apply' then
        -- เขียนเป็น .new ให้ครบก่อน แล้วค่อยสลับ (ถ้าเขียนไม่ได้ = ไฟล์เดิมไม่เสีย)
        for _, f in ipairs(upd.files) do
            local fo = io.open(updTarget(f.path) .. '.new', 'wb')
            if not fo then return updFail('write ' .. f.path) end
            fo:write(upd.data[f.path]); fo:close()
        end
        if dbDirty then pcall(saveDB) end
        for _, f in ipairs(upd.files) do
            local t = updTarget(f.path)
            os.remove(t .. '.old'); os.rename(t, t .. '.old')
            if not os.rename(t .. '.new', t) then os.rename(t .. '.old', t); return updFail('replace ' .. f.path) end
            os.remove(t .. '.old')
        end
        local v = upd.ver; upd = nil
        msg('upddone', v); updUi('done', #updMeta.files, #updMeta.files)
        lua_thread.create(function() wait(1600); thisScript():reload() end)   -- ให้เห็นหน้าต่าง "เสร็จแล้ว" ครู่หนึ่ง
    end
end --@@UPDSTEP_END@@
-- ตารางไอเทม (web/items.json) ไม่ฝังในสคริปต์: โหลดผ่าน GitHub เป็นหลัก (เหมือนตัวสคริปต์) เซิร์ฟ /items เป็นสำรอง
-- ทริกเกอร์: ไม่มีไฟล์ หรือ /config บอกว่ามีรุ่นใหม่ (adler ไม่ตรง) · ไฟล์บน GitHub = ไฟล์เดียวกับที่เซิร์ฟแจก adler จึงตรงกัน
local wantItems, itemsReload, lastItemsTry, itemsAdler, itemsSrc = false, false, -1e9, nil, 1   -- itemsSrc: 1=GitHub, 2=เซิร์ฟสำรอง
local function readAll(p) local f = io.open(p, 'rb'); if not f then return nil end; local s = f:read('*a'); f:close(); return s end
-- ===== itembadge: ตารางป้ายไอเทม (effect/เซ็ต/active/ซ่อนไอคอน) จากเซิร์ฟเวอร์เรา + ฟอนต์/effect จากไฟล์เกมในเครื่อง =====
-- ตาราง: GET <server>/itembadge (ข้อมูลเกมล้วน ไม่ส่งอะไรขึ้นไป) แคชไว้ที่ LavkaMarket\web\itembadge.json ; /config มีฟิลด์ ib = hash
-- ดึงใหม่เมื่อไม่มีแคชหรือ hash ไม่ตรง (ทำใน main loop ผ่าน LVM_ibStep ไม่เรียก httpCall ซ้อนใน callback)
-- ฟอนต์ไอคอน/ภาพ effect: อ่านจาก frontend.zip / arizona\items.zip ของเกมด้วย seek (ไฟล์ในซิปไม่บีบอัด) ส่งให้หน้าเว็บเฉพาะที่หน้าขอ ; ไม่เก็บ/ไม่ฝัง/ไม่ส่งขึ้นเซิร์ฟเวอร์
LVM_IB = { text = nil, hash = '', tried = -1e9, push = false, fetching = false, inited = false, zips = {} }
function LVM_ibLoadCache()
    local raw = readAll(BASE .. '\\web\\itembadge.json')
    if not raw then return end
    local ok, d = pcall(decodeJson, raw)
    if ok and type(d) == 'table' and type(d.hash) == 'string' and type(d.i) == 'table' then LVM_IB.text, LVM_IB.hash = raw, d.hash end
end
function LVM_ibPush()
    local I = LVM_IB
    if not I.text then pcall(LVM_ibLoadCache) end
    if I.text then sendBig('__lvmIb', 'if(window.LVM&&LVM.ib)LVM.ib(__s)', I.text) end
end
function LVM_ibStep()
    local I = LVM_IB
    if not I.inited then I.inited = true; pcall(LVM_ibLoadCache) end
    if I.push and panelOpen then I.push = false; pcall(LVM_ibPush) end
    if I.fetching and os.clock() - I.tried > 60 then I.fetching = false end
    if I.fetching or netBusy or os.clock() - I.tried < 300 then return end
    local url = srvUrl()
    if url == '' then return end
    local want = type(cfgJs) == 'string' and cfgJs:match('"ib"%s*:%s*"([0-9a-f]+)"') or nil
    if I.hash ~= '' and (not want or want == I.hash) then return end
    I.tried = os.clock(); I.fetching = true
    httpCall('GET', url .. '/itembadge', nil, function(ok, codeN, text)
        I.fetching = false
        if not (ok and codeN == 200 and text and #text < 300000 and text:sub(1, 1) == '{') then return end
        local okj, d = pcall(decodeJson, text)
        if not okj or type(d) ~= 'table' or type(d.i) ~= 'table' or type(d.hash) ~= 'string' or not d.hash:find('^[0-9a-f]+$') then return end
        mkdir(BASE); mkdir(BASE .. '\\web')
        local p = BASE .. '\\web\\itembadge.json'
        local fo = io.open(p .. '.new', 'wb'); if not fo then return end
        fo:write(text); fo:close(); os.remove(p); os.rename(p .. '.new', p)
        I.text, I.hash, I.push = text, d.hash, true
    end)
end
-- อ่านสารบัญกลางของซิป (ไม่รองรับ zip64) แล้วเก็บในหน่วยความจำ: ชื่อไฟล์ -> {m=วิธีบีบอัด, s=ขนาด, o=ตำแหน่ง local header}
function LVM_zipDir(path)
    local I = LVM_IB
    local z = I.zips[path]
    if z ~= nil then return z or nil end
    I.zips[path] = false
    local f = io.open(path, 'rb'); if not f then return nil end
    local dir
    pcall(function()
        local size = f:seek('end'); local n = math.min(size, 65600)
        f:seek('set', size - n)
        local tail = f:read(n)
        local p
        for i = #tail - 21, 1, -1 do if tail:sub(i, i + 3) == 'PK\5\6' then p = i; break end end
        if not p then return end
        local cnt, csz, cof = LVM_emU16(tail, p + 10), LVM_emU32(tail, p + 12), LVM_emU32(tail, p + 16)
        if cnt == 0xFFFF or cof == 0xFFFFFFFF or csz > 33554432 then return end
        f:seek('set', cof)
        local cd = f:read(csz)
        if not cd or #cd ~= csz then return end
        local d, q = {}, 1
        while q + 46 <= #cd and cd:sub(q, q + 3) == 'PK\1\2' do
            local nl, xl, cl = LVM_emU16(cd, q + 28), LVM_emU16(cd, q + 30), LVM_emU16(cd, q + 32)
            d[cd:sub(q + 46, q + 45 + nl)] = { m = LVM_emU16(cd, q + 10), s = LVM_emU32(cd, q + 24), o = LVM_emU32(cd, q + 42) }
            q = q + 46 + nl + xl + cl
        end
        dir = d
    end)
    f:close()
    I.zips[path] = dir or false
    return dir
end
-- อ่านไฟล์ที่ "ไม่บีบอัด" (STORED) จากซิป ; ใหญ่เกิน maxsz / บีบอัด / ไม่มี = nil
function LVM_zipRead(path, name, maxsz)
    local d = LVM_zipDir(path)
    local e = d and d[name]
    if not e or e.m ~= 0 or e.s > (maxsz or 1048576) then return nil end
    local f = io.open(path, 'rb'); if not f then return nil end
    local out
    pcall(function()
        f:seek('set', e.o)
        local h = f:read(30)
        if not h or h:sub(1, 4) ~= 'PK\3\4' then return end
        f:seek('set', e.o + 30 + LVM_emU16(h, 27) + LVM_emU16(h, 29))
        local s = f:read(e.s)
        if s and #s == e.s then out = s end
    end)
    f:close()
    return out
end
-- หน้าเว็บขอฟอนต์ไอคอน (k = icon | ci) : ชื่อไฟล์ในซิปมาจากตาราง (ตรวจรูปแบบก่อนอ่าน)
function LVM_ibFont(k)
    if k ~= 'icon' and k ~= 'ci' and k ~= 'hn' then return end
    local I = LVM_IB
    if not I.text then pcall(LVM_ibLoadCache) end
    local ok, d = pcall(decodeJson, I.text or '{}')
    local name = ok and type(d) == 'table' and type(d.fonts) == 'table' and d.fonts[k] or nil
    if type(name) ~= 'string' or not name:find('^frontend/svelte_js/[%w%./_%-]+%.[ot]tf$') then return end
    local okg, gd = pcall(getGameDirectory)
    if not okg or not gd then return end
    local data = LVM_zipRead(gd .. '\\frontend.zip', name, 700000)
    if data then sendBig('__lvmIbf', 'if(window.LVM&&LVM.ibfont)LVM.ibfont(__s)', '{"k":"' .. k .. '","b64":"' .. b64(data) .. '"}') end
end
-- หน้าเว็บขอภาพ effect (ชื่อไฟล์ในโฟลเดอร์ effects ของ items.zip) -> data URL
function LVM_ibFx(name)
    if type(name) ~= 'string' or #name > 40 or not name:find('^[%w_%-]+%.%a+$') then return end
    local okg, gd = pcall(getGameDirectory)
    if not okg or not gd then return end
    local data = LVM_zipRead(gd .. '\\arizona\\items.zip', 'effects/' .. name, 700000)
    if not data then return end
    local ext = name:match('%.(%a+)$'):lower()
    local mime = (ext == 'webp' and 'image/webp') or (ext == 'gif' and 'image/gif') or (ext == 'png' and 'image/png') or nil
    if mime then sendBig('__lvmIbx', 'if(window.LVM&&LVM.ibfx)LVM.ibfx(__s)', '{"n":"' .. name .. '","u":"data:' .. mime .. ';base64,' .. b64(data) .. '"}') end
end
-- C1 (3 ธ.ค.): บิลด์ dev ใช้ items.json จากซอร์ส (build_dev --install คัดลอกให้) ; ถ้าไฟล์ที่โหลดมามี id น้อยกว่าไฟล์ในเครื่อง = เก่ากว่า -> ไม่ทับ และไม่โหลดซ้ำตลอดรอบนี้
function LVM_itemsKeepLocal(t)
    local nl, nn = 0, 0
    local cur = readJson(ITEMS_RES)
    if type(cur) ~= 'table' then return false end
    for _ in pairs(cur) do nl = nl + 1 end
    for _ in pairs(t) do nn = nn + 1 end
    if nl > nn then
        LVM_ITEMS_KEEP = true
        return true
    end
    return false
end
local function doItems()
    if STATIC then return end   -- เวอร์ชัน static: items.json ฝังในไฟล์แล้ว ไม่ต้องโหลด
    local url = srvUrl()
    local src = itemsSrc
    if src == 2 and url == '' then itemsSrc = 1; return end         -- ไม่มีเซิร์ฟสำรอง: กลับไปใช้ GitHub
    local iurl = (src == 1) and (GH_RAW .. '/items.json') or (url .. '/items')
    local expect = wantItems
    httpCall('GET', iurl, nil, function(ok, codeN, text)
        local bad = not (ok and codeN == 200 and text and #text > 1000 and text:sub(1, 1) == '{')
        if not bad and type(expect) == 'number' and adler32(text) ~= expect then bad = true end   -- โหลดมาไม่ครบ/เพี้ยน
        if bad then
            if src == 1 then itemsSrc = 2; lastItemsTry = -1e9 else itemsSrc = 1 end   -- GitHub พลาด -> ลองเซิร์ฟทันที
            return
        end
        local okj, t = pcall(decodeJson, text)
        if not okj or type(t) ~= 'table' then return end
        if LVM_itemsKeepLocal and LVM_itemsKeepLocal(t) then wantItems = false; return end -- 
        mkdir(BASE); mkdir(BASE .. '\\web')
        local fo = io.open(ITEMS_RES .. '.new', 'wb'); if not fo then return end
        fo:write(text); fo:close(); os.remove(ITEMS_RES); os.rename(ITEMS_RES .. '.new', ITEMS_RES)
        wantItems = false; itemsReload = true; itemsSrc = 1
    end)
end
local function doConfig()
    -- เวอร์ชัน static: ดึง /config เฉพาะ "ประกาศ" (กระดิ่ง) ; ไม่เตือนอัปเดตเอง ไม่โหลด items ไม่ทับประวัติเวอร์ชันที่ฝังไว้ (อัปเดตแจ้งผ่าน arz-wiki ตามเดิม)
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    httpCall('GET', url .. '/config?platform=pc', nil, function(ok, codeN, text)
        if ok and codeN == 200 and text and text:sub(1, 1) == '{' then
            local okj, d = pcall(decodeJson, text)
            if STATIC and okj and type(d) == 'table' then d = { notices = type(d.notices) == 'table' and d.notices or {} }; text = encodeJson(d) end   -- static: เก็บเฉพาะประกาศ
            local dl = okj and type(d) == 'table' and tostring(d.dl or '') or ''
            -- เปิดได้เฉพาะลิงก์ของเราเอง (Discord เชิญ / โดเมนเรา)
            cfgDl = (dl:find('^https://discord%.gg/') or dl:find('^https://arz%.lavkamarket%.shop/')) and dl or nil
            updServer = okj and type(d) == 'table' and tonumber(d.upd) == 1
            -- (0.5.9: ตัดข้อความแจ้งเวอร์ชันใหม่ในแชทออก ใช้การ์ดอัปเดตในกระดิ่งแทน)
            local it = okj and type(d) == 'table' and type(d.items) == 'table' and tonumber(d.items.adler)
            if it then
                if not itemsAdler then local raw = readAll(ITEMS_RES); itemsAdler = raw and adler32(raw) or -1 end
                if itemsAdler ~= it then wantItems = it end
                if LVM_ITEMS_KEEP then wantItems = false end -- 
            end
            local js = text
            if js ~= cfgJs then cfgJs = js; if panelOpen then pushCfg() end end
        elseif codeN ~= 403 then
            lastCfg = os.clock() - 1800 + 90   -- ดึงไม่สำเร็จ (เน็ตสะดุด/เซิร์ฟเวอร์รีสตาร์ท) -> ลองใหม่ใน ~90 วิ แทนรอ 30 นาที (ประกาศในกระดิ่งไม่หายไปครึ่งชั่วโมง) ; 403 = คีย์ใช้ไม่ได้ รอรอบปกติ
        end
    end)
end
local function doServers()
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    httpCall('GET', url .. '/servers', nil, function(ok, codeN, text)
        local list = '[]'
        if ok and codeN == 200 and text then
            local okj, d = pcall(decodeJson, text)
            if okj and type(d) == 'table' and type(d.servers) == 'table' then list = encodeJson(d.servers) end
        end
        if panelOpen then cefEval("if(window.LVM&&LVM.srvList)LVM.srvList('" .. jsText(list) .. "')") end
    end)
end
local wantServers = false
-- เก็บข้อมูลกองกลางล่าสุด + เวลาที่ดึงลงไฟล์: รีโหลดสคริปต์แล้วไม่ต้องดึงใหม่ วงนับถอยหลังนับต่อจากเดิม
local POOLC = BASE .. '\\pool_cache.json'
local poolMem = {}   -- [key] = { shops, t }: สลับเซิร์ฟไป-กลับภายใน 10 นาทีไม่ต้องดึงใหม่ วงนับไม่เริ่มใหม่
local function savePoolCache(key)
    local f = io.open(POOLC, 'w'); if not f then return end
    f:write(encodeJson({ key = key, t = lastPullAt, shops = POOL })); f:close()
end
local function loadPoolCache(key)
    local c = readJson(POOLC)
    if type(c) ~= 'table' or c.key ~= key or type(c.shops) ~= 'table' then return false end
    local t = tonumber(c.t) or 0
    if os.time() - t >= PULL_EVERY and os.time() - t < 86400 and t <= os.time() + 60 then POOL = c.shops; lastPullAt = t; pcall(buildMarket); uiDirty = true; return true end -- 
    if os.time() - t >= PULL_EVERY or t > os.time() + 60 then return false end
    POOL = c.shops; lastPullAt = t; pcall(buildMarket); uiDirty = true
    return true
end
-- ขอ /gone ของเซิร์ฟ k (ตั้งธงอย่างเดียว ไม่เรียก httpCall : เรียกจากใน callback ได้) ; กันขอซ้ำเซิร์ฟเดิมภายใน 120 วิ (กรณี /gone ล้มเหลว)
function LVM_goneAsk(k)
    if type(k) ~= 'string' or k == '' or k == '?' then return end
    LVMQ = LVMQ or {}; LVMQ.goneAt = LVMQ.goneAt or {}
    local now = os.clock()
    if LVMQ.goneAt[k] and now - LVMQ.goneAt[k] < 120 then return end
    LVMQ.goneAt[k] = now; LVMQ.wantGone = k
end
-- ประวัติ "เคยเห็น": ดึงจากกองกลาง (/gone) ตอนดึง pool เสร็จ ; ขับจาก main loop ไม่เรียก httpCall ซ้อนใน callback
function LVM_pumpGone()
    if netBusy or not okEffil or type(LVMQ) ~= 'table' or not LVMQ.wantGone then return end
    local want = LVMQ.wantGone; LVMQ.wantGone = nil
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    httpCall('GET', url .. '/gone?server=' .. want, nil, function(ok, codeN, text)
        if not (ok and codeN == 200 and text) then return end
        local okj, d = pcall(decodeJson, text)
        if not (okj and type(d) == 'table' and type(d.items) == 'table') or want ~= viewKey() then return end
        local g = {}
        for _, it in ipairs(d.items) do
            if type(it) == 'table' and it.v then g[tostring(it.v)] = { d = it.d, s = tonumber(it.s), b = tonumber(it.b) } end
        end
        LVMQ.gone = g
        LVMQ.goneKey = want -- 
        pcall(buildMarket)
        if panelOpen then pcall(pushRows) end
    end)
end
-- เลขแผงของ "แผงตัวเอง": ชื่อกล่องเมนูแผงบอกเลขอยู่แล้ว ("Лавка №56") ไม่ต้องเดินไปใกล้ป้าย -> บันทึกเป็นเลขแผงของตัวละครเรา แล้วส่งขึ้นกองกลางพร้อมกับร้าน
-- เพื่อให้คนอื่นกดปุ่ม "ไปที่ร้าน" ที่ร้านเราได้ (ส่งแค่ ชื่อร้าน+เลขแผง ; ส่งซ้ำทุก 30 นาทีไม่ให้เลขเก่าเกินอายุข้อมูลบนเซิร์ฟเวอร์)
function LVM_ownStallUid(title)
    local n = tonumber(cp2u(title):match('Лавка%s*№%s*(%d+)'))
    local me, sk = myNick(), serverKey()
    if not n or n < 1 or n > 9999 or not me or me == '' or me:match('^Player_%x+$') or sk == '?' then return end
    local ST = LVM_ST
    ST.map[sk] = ST.map[sk] or {}
    local cur = ST.map[sk][me]
    if not cur or cur.n ~= n then
        ST.map[sk][me] = { n = n, t = os.time() }; ST.pend[me] = n
    else cur.t = os.time() end
    ST.myUid, ST.myUidSk = n, sk
end
-- แจ้งกองกลางว่าร้านไหนอยู่แผงเลขอะไร (เฉพาะที่เรียนรู้ใหม่/เปลี่ยน; ทุก 30 วินาทีสูงสุด; เฉพาะตอนเปิดแชร์ข้อมูล)
function LVM_stallNet()
    local ST = LVM_ST
    local idle = next(ST.pend) == nil
    if os.clock() < ST.nextNet or netBusy or not okEffil or idle then return end
    if tonumber(cfg.main.share) ~= 1 then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    local sk = serverKey(); if sk == '?' then return end
    ST.nextNet = os.clock() + 30
    local batch, n = {}, 0
    for nick, uid in pairs(ST.pend) do batch[nick] = uid; n = n + 1; if n >= 100 then break end end
    local payload = { server = sk, nick = myNick() or '', stalls = batch }
    httpCall('POST', url .. '/stalls/submit', encodeJson(payload), function(ok, codeN)
        if ok and codeN == 200 then
            for nick, uid in pairs(batch) do if ST.pend[nick] == uid then ST.pend[nick] = nil end end
        end
    end)
end
-- @@RESTART_BEGIN@@
-- ประกาศของเกม "...через N минут пройдет тех.рестарт" -> เวลารีสตาร์ท = ตอนนี้ + N นาที (ตลาดรีเซ็ตตอนนั้น)
function LVM_rstParse(u)
    if type(u) ~= 'string' or #u > 600 then return nil end
    local n = u:match('[Чч]ерез%s+(%d+)%s+мин.-тех%.%s*рестарт')
    n = tonumber(n)
    if n and n >= 0 and n <= 120 then return n end
    return nil
end
-- @@RESTART_END@@
function LVM_chatRestart(text)
    if type(text) ~= 'string' then return end
    local n = LVM_rstParse(cp2u(text))
    if not n then return end
    local at = os.time() + n * 60
    LVM_ST.rst = { at = at, sent = false }
    local sk = serverKey()
    if sk ~= '?' and type(MKDB) == 'table' then MKDB.rst = MKDB.rst or {}; MKDB.rst[sk] = at; dbDirty = true end   -- จำข้ามการรีโหลดสคริปต์ (เก็บแค่เวลา ไม่เก็บข้อความแชท)
end
-- แจ้งกองกลางเวลารีสตาร์ทที่อ่านได้ (เฉพาะตอนเปิดแชร์ข้อมูล ; ส่งแค่เวลา) เพื่อให้เซิร์ฟเวอร์ตัดข้อมูลร้านก่อนรีสตาร์ท เมื่อมีผู้เล่น >= 2 คนยืนยัน
function LVM_rstNet()
    local r = LVM_ST.rst
    if not r or r.sent or netBusy or not okEffil or tonumber(cfg.main.share) ~= 1 then return end
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    local sk = serverKey()
    if url == '' or code == '' or sk == '?' then return end
    if os.time() - r.at > 600 then LVM_ST.rst = nil; return end
    r.sent = true
    httpCall('POST', url .. '/stalls/submit', encodeJson({ server = sk, nick = myNick() or '', reset_at = r.at }), function(ok, codeN)
        if not (ok and codeN == 200) then r.sent = false end
    end)
end
-- ถึงเวลารีสตาร์ท: วาดตลาดใหม่ครั้งเดียว (ร้านก่อนรีสตาร์ทหายทันที) ; ส่งเวลา+จำนวนร้านที่เปิดแล้วให้แถบแจ้งบนหน้าเว็บ
function LVM_rstTick()
    local r = LVM_ST.rst
    if r and not r.applied and r.at <= os.time() then r.applied = true; dbDirty = true; pcall(buildMarket); uiDirty = true end
end
function LVM_pushRst()
    local at = LVM_rstCut()
    local n = 0
    if at > 0 then for _ in pairs(mergedShops()) do n = n + 1 end end
    local js = ('{"at":%d,"n":%d}'):format(at, n)
    if js == LVM_RSTJS then return end
    LVM_RSTJS = js
    cefEval('if(window.LVM&&LVM.rst)LVM.rst(' .. js .. ')')
end
-- เรียกจาก main loop: อ่านตารางป้าย -> จับคู่ -> เรียนรู้ตำแหน่งแผง -> ส่งขึ้นกองกลาง ; และดูแลเครื่องหมายบนแผนที่
function LVM_stallTick()
    local ST = LVM_ST
    pcall(LVM_stSeed)
    if ST.dirty and os.clock() >= ST.nextPair then
        ST.nextPair = os.clock() + 2; ST.dirty = false
        local sk = serverKey()
        if sk ~= '?' then
            ST.map[sk] = ST.map[sk] or {}
            for nick, n in pairs(LVM_stPair(ST.lbl, 4)) do
                local cur = ST.map[sk][nick]
                if not cur or cur.n ~= n then ST.map[sk][nick] = { n = n, t = os.time() }; ST.pend[nick] = n end
                if cur then cur.t = os.time() end
            end
        end
    end
    LVM_stallNet()   --@@MOB@@
    pcall(LVM_welcomeChat)
    LVM_rstNet()
    LVM_rstTick()
end
local function doPull()
    local url, code = srvUrl(), tostring(cfg.main.code or '')
    if url == '' or code == '' then return end
    if netBusy or not okEffil then wantPull = true; return end   -- เน็ตยังไม่ว่าง: รอรอบหน้า (ไม่ค้างสถานะ "กำลังดึง")
    local want = viewKey()
    if want == '?' then return end   -- ไม่รู้ว่าอยู่เซิร์ฟไหน (หลุด/กำลังเชื่อมต่อ): ไม่ดึง ไม่งั้นได้ pool ว่างของเซิร์ฟ '?' มาทับราคาที่แสดงอยู่ แล้วเซฟเป็นแคชว่าง
    pushPull('run')
    httpCall('GET', url .. '/pool?server=' .. want, nil, function(ok, codeN, text)
        if codeN == 426 then LVM_updReq(text) end
        if ok and codeN == 200 and text then
            local okj, d = pcall(decodeJson, text)
            if okj and type(d) == 'table' and type(d.shops) == 'table' and want == viewKey() then
                POOL = d.shops; LVMQ = LVMQ or {}
                if LVMQ.reconn or not LVMQ.offline then LVMQ.offline = nil; LVMQ.reconn = nil end   -- เลิกโหมดหลุดเฉพาะเมื่อเชื่อมต่อใหม่แล้ว (packet 34) และดึงสำเร็จ ; ดึงสำเร็จระหว่างยังหลุดอยู่ไม่ปลดโหมด
                if type(d.closed) == 'table' and not viewSrv then   -- ร้านที่เจ้าของแจ้งปิดแล้ว: ซ่อนสำเนาที่เครื่องเราจดไว้เอง (เช่น เปิดดูก่อนซื้อของชิ้นสุดท้าย) ถ้าเก่ากว่าเวลาปิด ; ร้านที่เปิดใหม่ (t ใหม่กว่า) ไม่โดน
                    local mine = myShops()
                    for nm, ct in pairs(d.closed) do
                        local sh, ctn = mine[nm], tonumber(ct)
                        if type(sh) == 'table' and ctn and (tonumber(sh.t) or 0) <= ctn and (tonumber(sh.closed) or 0) < ctn then sh.closed = ctn; dbDirty = true end
                    end
                end
                LVMQ.poolRst = LVMQ.poolRst or {}; LVMQ.poolRst[want] = tonumber(d.rst) or nil   -- เวลารีสตาร์ทล่าสุดที่กองกลางยืนยัน (ถ้ามี)
                buildMarket(); lastPullAt = os.time()
                if type(d.updreq) == 'table' then LVM_updReqSet(d.updreq) end   -- ต้องอัปเดต (ยังใช้ได้จนถึงเส้นตาย)
                if not STATIC and type(d.latest) == 'string' and d.latest:match('^[%d%.]+$') then   -- รุ่นอัปเดตเอง: เลขรุ่นล่าสุดมากับข้อมูลตลาด (รุ่น static ใช้ arz-wiki แทน)
                    LVMQ = LVMQ or {}
                    if LVMQ.latestSeen ~= d.latest then
                        LVMQ.latestSeen = d.latest
                        if panelOpen then cefEval("if(window.LVM&&LVM.cfg)LVM.cfg('{\"latest\":\"" .. d.latest .. "\"}')") end
                    end
                end
                LVMQ = LVMQ or {}; LVMQ.wantGone = want
                poolMem[want] = { shops = POOL, t = lastPullAt }
                if not viewSrv then pcall(savePoolCache, want) end   -- ไฟล์เก็บเฉพาะเซิร์ฟตัวเอง (รีโหลดแล้วกลับมาที่เซิร์ฟตัวเองเสมอ)
                local c = 0; for _ in pairs(mergedShops()) do c = c + 1 end
                if panelOpen then pushRows(); pushStatus(('pool %d shops'):format(c)); pushServer() end
                pushPull('ok', c)
                LVMQ.pullFail = 0
                return
            end
        end
        pushPull('err')
        LVMQ = LVMQ or {}; LVMQ.pullFail = (LVMQ.pullFail or 0) + 1
    end)
end

-- ตัวละครหลุด/ถูกตัด (แพ็กเก็ต 32/33): ไม่แสดงราคา/ร้านเก่า (ข้อมูลตลาดเปลี่ยนตลอด ค้างไว้แล้วหลอกตา) จนกว่าจะกลับเข้าเกมแล้วดึงข้อมูลใหม่สำเร็จ
function LVM_marketOffline()
    LVMQ = LVMQ or {}
    if LVMQ.offline then return end
    LVMQ.offline = true; LVMQ.reconn = nil; lastPullAt = 0
    pcall(buildMarket); uiDirty = true
    if panelOpen then pcall(pushRows) end
end
-- ===== Discord OAuth (ล็อกอินด้วย Discord ตัวเอง -> ได้คีย์อัตโนมัติ) =====
-- สำคัญ: poll ขับจาก main loop (ไม่สร้าง lua_thread ซ้อนใน callback ของ httpCall
--        ไม่งั้น MoonLoader เออเรอร์ "cannot resume non-suspended coroutine" แล้วสคริปต์ตาย)
local oauthState, oauthUrl, oauthN, oauthNextAt, oauthJoinOpened
-- จดเหตุผลสั้น ๆ ที่ล็อกอิน/คีย์มีปัญหา (ไม่จดคีย์/โทเคน) ลง logs\lavka_login.log เพื่อไล่หาสาเหตุ "ต้องใส่คีย์ใหม่/หมุนค้าง" ; ไฟล์เล็ก ตัดเมื่อเกิน ~20 KB
function LVM_loginLog(why)
    pcall(function()
        local p = LOGD .. '\\lavka_login.log'
        local f = io.open(p, 'rb'); local n = 0
        if f then n = f:seek('end') or 0; f:close() end
        f = io.open(p, n > 20000 and 'wb' or 'ab')
        if f then f:write(os.date('%Y-%m-%d %H:%M:%S'), ' ', (tostring(why):sub(1, 120):gsub('[%c]', ' ')), '\n'); f:close() end
    end)
end
function LVM_oauthFail(k, why)
    oauthState = nil; LVM_oauthT0 = nil
    pcall(LVM_oauthDrop)
    LVM_loginLog('oauth ' .. tostring(why))
    cefEval("if(window.LVM)LVM.loginError('" .. k .. "')")
end
local function oauthPollOnce()
    if not oauthState then return end
    httpCall('GET', oauthUrl .. '/oauth/poll?state=' .. oauthState, nil, function(ok, codeN, text)
        if not oauthState then return end
        local d
        if ok and text then local okj; okj, d = pcall(decodeJson, text); if not okj then d = nil end end
        if type(d) == 'table' and d.connected == true and d.code then
            oauthState = nil; LVM_oauthT0 = nil
            pcall(LVM_oauthDrop)
            cfg.main.code = d.code
            profile = { connected = true, name = d.name, avatar = d.avatar }
            saveCfg()
            -- ขั้นตอนหลังสำเร็จห่อ pcall: พังตรงไหนก็ไม่ทำให้ค้างที่หน้าหมุน (คีย์ถูกเซฟแล้ว หน้าจะได้โปรไฟล์ตอนเปิดแผง)
            pcall(function() if panelOpen then lastRowsJson, lastSrvJs = nil, nil; pushProfile(); pushCfg(); pushRows(); pushServer() end end)   -- ล้างแคชกันซ้ำ: ออก->เข้าใหม่แล้วหน้าว่าง (หน้าล้างข้อมูลตอนออก แต่ฝั่งเกมคิดว่าส่งไปแล้ว)
            wantPull = true            -- ให้ main loop ดึง pool (ไม่เรียกซ้อนใน callback)
        elseif type(d) == 'table' and d.connected == false then
            if d.reason == 'banned' then LVM_oauthFail('err_bad', 'banned')
            elseif d.reason == 'timeout' then LVM_oauthFail('err_member', 'timeout')
            elseif d.reason == 'denied' then LVM_oauthFail('err_denied', 'denied')   -- กดยกเลิกที่หน้า Discord
            else LVM_oauthFail('err_oauth', 'fail:' .. tostring(d.reason)) end
        elseif type(d) == 'table' and d.status == 'unknown' then
            LVM_oauthFail('err_oauth', 'unknown state (server lost it)')   -- เซิร์ฟเวอร์ไม่รู้จัก state แล้ว (รีสตาร์ท/หมดอายุ) : รอต่อไม่มีประโยชน์ ให้กดใหม่
        elseif type(d) == 'table' and d.status == 'join' then
            if not oauthJoinOpened then oauthJoinOpened = true; openUrl(DISCORD_INVITE) end   -- เปิดลิงก์เชิญครั้งเดียว
            cefEval("if(window.LVM)LVM.loginWait('err_join')")    -- โชว์ "เข้าร่วมแล้วรอ" (คง spinner ไว้)
            oauthN = 0                                           -- ไม่นับรอบ (server คุม deadline เอง) แต่มีเพดานเวลารวมฝั่ง client
            if LVM_oauthT0 and os.clock() - LVM_oauthT0 > 720 then LVM_oauthFail('err_member', 'join timeout') else oauthNextAt = os.clock() + 3 end
        else
            oauthN = (oauthN or 0) + 1
            if oauthN > 150 or (LVM_oauthT0 and os.clock() - LVM_oauthT0 > 600) then LVM_oauthFail('err_oauth', 'poll timeout')   -- ครบ ~10 นาที (นับเวลาจริง กันเกมย่อ/ค้างแล้วนับรอบไม่ขึ้น)
            else oauthNextAt = os.clock() + 2 end
        end
    end)
end
local function doOAuth()
    if oauthState then return end          -- กำลังล็อกอินอยู่แล้ว ไม่เริ่มซ้ำ (กัน state ชนตอนเปลี่ยนภาษา/กดซ้ำ)
    local url = srvUrl()
    if url == '' then cefEval("if(window.LVM)LVM.loginError('err_server')"); return end
    httpCall('GET', url .. '/oauth/start?lang=' .. tostring(lang), nil, function(ok, codeN, text)
        local d
        if ok and codeN == 200 and text then local okj; okj, d = pcall(decodeJson, text); if not okj then d = nil end end
        if type(d) == 'table' and d.url and d.state then
            oauthUrl = url; oauthState = d.state; oauthN = 0; oauthNextAt = os.clock() + 1; oauthJoinOpened = false; LVM_oauthT0 = os.clock()
            pcall(LVM_oauthSave, url, d.state)
            LVM_openAuth(d.url)     -- PC: ลองแอป Discord ก่อนแล้วค่อยเบราว์เซอร์ ; main loop จะ poll เองหลังจากนี้
        else
            LVM_loginLog('oauth start failed http=' .. tostring(codeN))
            cefEval("if(window.LVM)LVM.loginError('err_oauth_off')")   -- เซิร์ฟเวอร์ยังไม่ตั้ง OAuth
        end
    end)
end

-- ===== ล็อกอินต่อหลังเกมถูกปิดระหว่างล็อกอิน (0.5.9) =====
-- ล็อกอินค้างเพราะเกมถูกปิดระหว่างอยู่ในเบราว์เซอร์ (มือถือ RAM น้อย Android ปิดเกมทิ้ง) :
-- จด state ของคำขอ OAuth ลงไฟล์ในเครื่อง ; เปิดเกมใหม่ภายใน 10 นาที = ถามผลต่อเอง (เซิร์ฟเวอร์เก็บผลไว้ 10 นาที)
-- ไฟล์อยู่ในเครื่องเท่านั้น ลบทิ้งทันทีเมื่อได้คีย์/ล้มเหลว/ยกเลิก/หมดอายุ ; ไม่เขียน state ลง log
LVM_OAUTH_WAIT = BASE .. '\\oauth_wait.txt'
function LVM_oauthSave(url, st)
    local f = io.open(LVM_OAUTH_WAIT, 'wb')
    if f then f:write(tostring(st), '\n', tostring(url), '\n', tostring(os.time()), '\n'); f:close() end
end
function LVM_oauthDrop()
    os.remove(LVM_OAUTH_WAIT)
end
function LVM_oauthResumeStep()
    if LVM_oauthResumeDone then return end
    LVM_oauthResumeDone = true
    local f = io.open(LVM_OAUTH_WAIT, 'rb'); if not f then return end
    local txt = f:read('*a') or ''; f:close()
    local st, url, t = txt:match('^(%x+)\r?\n([^\r\n]+)\r?\n(%d+)')
    t = tonumber(t)
    if not st or not t or os.time() - t > 590 or os.time() < t or not url:match('^https?://') then LVM_oauthDrop(); return end
    if oauthState then return end
    oauthUrl = url; oauthState = st; oauthN = 0; oauthNextAt = os.clock() + 1; oauthJoinOpened = true
    LVM_oauthT0 = os.clock() - (os.time() - t)   -- นับเวลารวมต่อจากรอบก่อน (หมดเวลา 10 นาทีเหมือนเดิม)
    LVM_loginLog('oauth resume after restart')
end
-- ===== page -> script (cef.SendMessage('lvm|...')) =====
function onSendPacket(id, bs)
    if id ~= 220 then return end
    local ok, str = pcall(function()
        local n = raknetBitStreamGetNumberOfBytesUsed(bs)
        if n <= 2 or n > 8000 then return nil end
        local raw = raknetBitStreamReadString(bs, n)
        -- คลิกช่องในร้าน: เกมส่ง clickOnBlock {"slot":N,"type":T} (อ่านอย่างเดียว ไม่ได้ส่งอะไรแทน)
        if raw:find('clickOnBlock', 1, true) then
            click = { slot = tonumber(raw:match('"slot"%s*:%s*(%d+)')), type = tonumber(raw:match('"type"%s*:%s*(%d+)')), t = os.clock() }
        end
        local at = raw:find('lvm|', 1, true)
        return at and (raw:sub(at):gsub('%z.*$', '')) or nil
    end)
    pcall(raknetBitStreamResetReadPointer, bs)
    if not ok or not str then return end
    return LVM_FROMPAGE(str)
end
-- ข้อความจากหน้าเว็บ (lvm|...) : แยกเป็นฟังก์ชันของตัวเอง เพื่อให้ทั้ง PC (แพ็กเก็ต CEF) และมือถือ (webviews) เรียกใช้ร่วมกัน
function LVM_FROMPAGE(str)
    if str:sub(1, 12) == 'lvm|connect:' then
        -- บังคับต้องมีคีย์ถูกต้องจากบอทเราเท่านั้น: ตรวจกับเซิร์ฟเวอร์ /me ก่อน ผ่านถึงเข้าได้
        local code = str:sub(13):gsub('%s+$', '')
        local url = srvUrl()
        if url == '' or code == '' then
            cefEval("if(window.LVM)LVM.loginError('" .. (url == '' and 'err_server' or 'err_bad') .. "')")
            return false
        end
        httpCall('GET', meUrl(url, code), nil, function(ok, codeN, text)
            local good = false
            if ok and codeN == 200 and text then
                local okj, d = pcall(decodeJson, text)
                if okj and type(d) == 'table' and d.connected then
                    good = true
                    cfg.main.code = code
                    profile = { connected = true, name = d.name, avatar = d.avatar }
                    saveCfg()
                    lastRowsJson, lastSrvJs = nil, nil
                    pushProfile(); pushCfg(); pushRows(); pushServer(); wantPull = true
                end
            end
            if not good then
                local ek = 'err_bad'
                if text then local okj, d = pcall(decodeJson, text); if okj and type(d) == 'table' and d.err == 'full' then ek = 'err_full' end end
                cefEval("if(window.LVM)LVM.loginError('" .. ek .. "')")
            end
        end, code)
        return false
    elseif str == 'lvm|oauthcancel' then
        pcall(LVM_oauthDrop)
        oauthState = nil; LVM_oauthT0 = nil           -- ผู้ใช้ย้อนกลับ/เปลี่ยนไปใช้โค้ด: เลิกคำขอเก่า ปุ่ม Discord กดใหม่ได้ทันที
        return false
    elseif str == 'lvm|oauthweb' then
        pcall(LVM_openWeb); return false
    elseif str == 'lvm|oauth' then
        doOAuth()                      -- ล็อกอินด้วย Discord (OAuth) -> ได้คีย์อัตโนมัติ
        return false
    elseif str:sub(1, 10) == 'lvm|findi:' then   --@@MOB@@
        pcall(LVM_markStall, str:sub(11)); return false   --@@MOB@@
    elseif str == 'lvm|ib' then pcall(LVM_ibPush); return false -- 
    elseif str:sub(1, 11) == 'lvm|ibfont:' then pcall(LVM_ibFont, str:sub(12)); return false -- 
    elseif str:sub(1, 9) == 'lvm|ibfx:' then pcall(LVM_ibFx, str:sub(10)); return false -- 
    elseif str == 'lvm|opendl' then   -- ปุ่ม "ดาวน์โหลด" ของรุ่น static: เปิดเฉพาะหน้าของเราบน arz-wiki
        local nv = LVMQ and LVMQ.newVer
        if nv and type(nv.url) == 'string' and nv.url:find('^https://arz%-wiki%.com/') then openUrl(nv.url) end
        return false
    elseif str:sub(1, 12) == 'lvm|openurl:' then   -- ลิงก์ในประกาศ: เปิดหลังผู้ใช้กดยืนยันในหน้าเว็บ ; รับเฉพาะ https ตัวอักษรปลอดภัย
        local url = str:sub(13)
        if #url <= 400 and url:find('^https://[%w%-%._~:/%?#%[%]@!%$&%*%+,;=%%]+$') then openUrl(url) end
        return false
    elseif str == 'lvm|discord' then
        openUrl(DISCORD_INVITE)
        return false
    elseif str == 'lvm|logout' then
        lastRowsJson, lastSrvJs = nil, nil   -- หน้าจะล้างข้อมูลตอนออก: ล็อกอินใหม่ต้องส่งข้อมูลซ้ำ
        LVM_loginLog('key cleared by logout button')
        cfg.main.code = ''; profile = { connected = false }
        saveCfg()
        return false
    elseif str == 'lvm|close' then panelOpen = false; setCursor(false); return false
    elseif str:sub(1, 10) == 'lvm|share:' then   -- เมนู: เปิด/ปิดแชร์ข้อมูลตลาด
        cfg.main.share = str:sub(11) == '1' and 1 or 0; cfg.main.shareSet = 1
        saveCfg()
        return false
    elseif str == 'lvm|update' then
        if updServer then
            if not upd then upd = { stage = 'manifest', ask = true }; updMeta = nil; updUi('check')
            elseif upd.stage == 'ask' then updUi('ask') end
        else openUrl(cfgDl or DISCORD_INVITE) end
        return false
    elseif str:sub(1, 11) == 'lvm|mvlink:' then pcall(LVM_mvLink, str:sub(12)); return false
    elseif str == 'lvm|updgo' then
        if upd and upd.stage == 'ask' then upd.stage = 'file'; updUi('dl', 1, #upd.files) end
        return false
    elseif str == 'lvm|updno' then
        if upd and (upd.stage == 'ask' or upd.stage == 'manifest') then upd = nil end
        return false
    elseif str:sub(1, 9) == 'lvm|lang:' then
        local c = str:sub(10); if CL[c] then lang = c; cfg.main.lang = c; saveCfg(); renameMarket(); lastRowsJson = nil; pcall(pushRows) end   -- ชื่อไอเทมในการ์ด/หน้ารายละเอียดต้องเปลี่ยนตามภาษา (ส่งแถวใหม่)
        return false
    elseif str == 'lvm|sync' then
        if not pullOk() then cfg.main.pulled = 1; saveCfg() end
        doPull(); doSubmit(); return false
    elseif str == 'lvm|pull' then   -- ปุ่ม "เริ่มดึงข้อมูล" (หน้าแรก) / กดวงนับถอยหลัง = ดึงตอนนี้
        if not pullOk() then cfg.main.pulled = 1; saveCfg(); lastSrvJs = nil end
        if lastPullAt == 0 or os.clock() - lastManualPull > 10 then lastManualPull = os.clock(); wantPull = true
        else local c = 0; for _ in pairs(mergedShops()) do c = c + 1 end; pushPull('ok', c) end   -- กดรัว: ไม่ยิงซ้ำ
        return false
    elseif str == 'lvm|srvlist' then wantServers = true; return false
    elseif str == 'lvm|cfgcheck' then lastCfg = -1e9; return false   -- เปิดเมนู: บังคับเช็กเวอร์ชันรอบถัดไปทันที (ไม่เพิ่ม upvalue ให้ main)

    elseif str:sub(1, 8) == 'lvm|srv:' then
        local k = str:sub(9):gsub('[^%w%.:%-]', ''):sub(1, 32)
        local own = serverKey()
        if k == '' or k == own or k == own:sub(1, 16) then k = nil end
        if k ~= viewSrv then
            if lastPullAt > 0 then poolMem[viewKey()] = { shops = POOL, t = lastPullAt } end
            viewSrv = k
            local m = poolMem[viewKey()]
            if m and os.time() - m.t < PULL_EVERY then POOL = m.shops; lastPullAt = m.t   -- ยังสด: ใช้ของเดิม
            else POOL = {}; lastPullAt = 0; wantPull = true end
            pcall(buildMarket); uiDirty = true
            lastSrvJs = nil; pcall(pushServer)
        end
        return false
    elseif str == 'lvm|reportprep' then pcall(LVM_reportPrep); return false
    elseif str:sub(1, 14) == 'lvm|reportsend' then pcall(LVM_reportReq, str:sub(16)); return false
    elseif str == 'lvm|gavgall' then pcall(LVM_gaAllReq); return false -- 
    elseif str:sub(1, 9) == 'lvm|gavg:' then pcall(LVM_gaReq, str:sub(10)); return false -- 
    elseif str:sub(1, 10) == 'lvm|jserr:' then pcall(LVM_errLog, 'js', str:sub(11, 300)); return false
    elseif str:sub(1, 12) == 'lvm|candles:' then pcall(LVM_candleReq, str:sub(13)); return false -- 
    elseif str:sub(1, 9) == 'lvm|item:' then wantItem = str:sub(10); wantHist = str:sub(10); return false
    elseif str:sub(1, 8) == 'lvm|inf:' then
        local k, n, part = str:match('^lvm|inf:(%d+)/(%d+):(.*)$')
        k, n = tonumber(k), tonumber(n)
        if k and n and n <= 12 then
            if k == 1 then infBuf = {} end
            infBuf[k] = part
            if k == n and #infBuf == n then wantInfo = urlDecode(table.concat(infBuf)); infBuf = {} end
        end
        return false
    elseif str:sub(1, 8) == 'lvm|err:' then print('[LavkaMarket] page: ' .. str:sub(9)); return false
    end
end

-- หน้าต่าง "Покупка предмета ЗА ..." ตอนคลิกของในร้านคนอื่น: "В наличии: N шт." = จำนวนที่ร้านมีในช่องนั้น
-- (ข้อความ SAMP dialog เป็น cp1251; รูปแบบเดียวกับที่ LavkaPrices ใช้)
local CP_POKUPKA = '\207\238\234\243\239\234\224'                        -- "Покупка"
local CP_NALICH  = '\194 \237\224\235\232\247\232\232:%s*(%d+)'          -- "В наличии: N"
local CP_PRODAET = '\207\240\238\228\224\229\242:[^%d\n]-(%d+)%s*\248\242' -- "Продает: N шт"
local CP_KOLVO   = '\202\238\235\232\247\229\241\242\226\238:[^%d\n]-(%d+)%s*\248\242' -- "Количество: N шт"
local function stockOf(text)
    local t = tostring(text or ''):gsub('(%d)[%.,](%d%d%d)', '%1%2'):gsub('(%d)[%.,](%d%d%d)', '%1%2')
    return tonumber(t:match(CP_NALICH)) or tonumber(t:match(CP_PRODAET)) or tonumber(t:match(CP_KOLVO))
end
local dlgSamples = 0
local okEv, sampev = pcall(require, 'samp.events')
if okEv and sampev then
    local OWNLOG = LOGD .. '\\own.log'
    local function ownLog(line)
        if not ownOpenAt or os.clock() - ownOpenAt > 600 then return end   -- เฉพาะ 10 นาทีหลังเปิดแผงตัวเอง
        local f = io.open(OWNLOG, 'a'); if not f then return end
        if f:seek('end') < 300000 then f:write(os.date('%H:%M:%S '), line, '\n') end
        f:close()
    end
    local ownAsk = nil   -- กล่องตั้งราคา/จำนวนที่กำลังเปิดอยู่ { name, single, id, t }
    ownMode = 'sell'     -- (ค่าเริ่ม) เมนูแผง: "Добавить товар на покупку" = ตั้งรับซื้อ / อย่างอื่น = ตั้งขาย
    local function ownAnswer(input)
        local a = ownAsk; ownAsk = nil
        local s2 = tostring(input or ''):gsub('%s', '')
        if a.single and s2:find(',', 1, true) then pcall(ownLog, 'SKIP price-only dialog got "' .. s2 .. '" (เกมจะปฏิเสธ)'); return end   -- กล่อง "Введите цену за товар" ใส่ได้แต่ราคา ไม่มีจำนวน
        local n, pr = s2:match('^(%d+),([%d%.]+)$')
        if not n and a.single then n, pr = 1, s2:match('^([%d%.]+)$') end
        n, pr = tonumber(n), tonumber((tostring(pr or ''):gsub('%.', '')))
        if not n or not pr or n < 1 or n > 100000 then return end
        do   -- คีย์ = ราคา|ชื่อไอเทม : ไอเทมหลายอย่างราคาเท่ากันจำจำนวนแยกกันได้ (เดิมคีย์ราคาอย่างเดียว ตัวหลังทับตัวก่อน -> เปิดเมนู [1] แล้วจำนวนของตัวก่อนหายเป็น 1)
            local qt = ownQtyT(); qt[tostring(pr)] = nil   -- ล้างรายการแบบเก่า (คีย์ราคาอย่างเดียว) ของราคานี้
            qt[tostring(pr) .. '|' .. tostring(a.name)] = { n = n, name = a.name, t = os.time(), p = pr }
        end
        dbDirty = true
        pcall(ownLog, ('QTY %s x%d @ %d'):format(tostring(a.name), n, pr))
        local mine = myNick(); local shop = mine and (myShops())[mine]
        if ownMode == 'buy' then
            local id = idByName(a.name)
            pcall(ownLog, ('BUYORDER %s -> id %s'):format(tostring(a.name), tostring(id)))
            if not id or not mine or serverKey() == '?' then return end
            if LVM_ownBuyPend then pcall(LVM_ownBuyPend, a.name, id, pr, n); return end -- O4: รอข้อความยืนยันก่อนเพิ่ม
            if not shop then
                shop = { t = os.time(), ot = os.time(), buy = {}, sell = {}, sq = {}, bq = {}, sl = {}, bl = {}, _sl = {}, _q = {} }
                local ms = myShops(); ms[mine] = shop
            end
            shop._ob = shop._ob or {}
            shop._ob[id] = { p = pr, n = n, t = os.time() }
            for sk, e in pairs(shop._bsl or {}) do
                if tostring(e[1]):match('^(%d+)') == id then shop._bsl[sk] = nil; if shop._qb then shop._qb[sk] = nil end end
            end
            ownRecalc(shop)
            return
        end
        local added = false
        if LVM_ownSellAdd then added = LVM_ownSellAdd(a.name, n, pr) end
        if shop and not added then ownFill(shop, true, pr); ownRecalc(shop) end   -- ใส่ให้ช่องที่มีอยู่แล้วทันที (ช่องใหม่ได้ตอนเปิดแผงรอบหน้า)
    end
    ownNote = ownLog
    local ownCancel = nil   -- กล่องยืนยันยกเลิกรับซื้อที่เปิดอยู่ { id, name, price, t }
    local function ownBuySlots(shop, name, price)   -- ช่องรับซื้อของไอเทมนี้ (ชื่อ + ราคา)
        local out = {}
        for _, sk in ipairs(ownSlotsFor(shop._bsl, price, name)) do out[#out + 1] = sk end
        return out
    end
    local function ownCancelShow(id, text)
        local u = cp2u(text):gsub('{%x%x%x%x%x%x}', '')
        local name = u:match('Предмет:%s*([^\n]-)%s*\n')
        local n = tonumber(u:match('Игрок покупает:%s*(%d+)'))
        local pr = tonumber(((u:match('Стоимость:%s*:CASH:([%d%.]+)') or ''):gsub('%.', '')))
        if not name or not pr then return end
        ownCancel = { id = id, name = name, price = pr, t = os.clock() }
        pcall(ownLog, ('CANCEL? %s x%s @ %d'):format(name, tostring(n), pr))
        local mine = myNick(); local shop = mine and (myShops())[mine]
        if not shop or not n then return end
        local hit = ownBuySlots(shop, name, pr)
        if #hit == 0 then return end
        shop._qb = shop._qb or {}
        for _, sk in ipairs(hit) do shop._qb[sk] = n end   -- จำนวนรับซื้อจริงจากกล่องนี้
        ownRecalc(shop)
    end
    local function ownCancelDo()
        local c = ownCancel; ownCancel = nil
        local mine = myNick(); local shop = mine and (myShops())[mine]
        if not shop then return end
        for _, sk in ipairs(ownBuySlots(shop, c.name, c.price)) do shop._bsl[sk] = nil; if shop._qb then shop._qb[sk] = nil end end
        local id = idByName(c.name)
        if id and shop._ob then shop._ob[id] = nil end
        pcall(ownLog, ('CANCELLED %s @ %d'):format(c.name, c.price))
        ownRecalc(shop)
    end
    sampev.onSendDialogResponse = function(id, button, list, input)
        if LVM_ownSellResp then pcall(LVM_ownSellResp, id, button) end
        if LVM_ownMenuResp then pcall(LVM_ownMenuResp, id, button, input) end
        if ownCancel and ownCancel.id == id then
            if button == 1 and os.clock() - ownCancel.t < 300 then pcall(ownCancelDo) else ownCancel = nil end
        end
        if button == 1 then
            local u = cp2u(input)
            if u:find('Добавить товар на покупку', 1, true) then ownMode = 'buy'
            elseif u:find('Управление продажей', 1, true) then ownMode = 'sell' end
        end
        if ownAsk and ownAsk.id == id and button == 1 and os.clock() - ownAsk.t < 300 then pcall(ownAnswer, input)
        elseif ownAsk and ownAsk.id == id then ownAsk = nil end
    end
    sampev.onShowDialog = function(id, style, title, b1, b2, text)
        pcall(LVM_gameAvgDialog, title, text) -- 
        if LVM_carsDialog then pcall(LVM_carsDialog, title, text) end
        if cp2u(text):find('Управление продажей товаров', 1, true) then ownOpenAt = os.clock(); if LVM_ownStallUid then pcall(LVM_ownStallUid, title) end end   --@@MOB@@
        if cp2u(title):find('Снятие со скупки', 1, true) then pcall(ownCancelShow, id, text) end
        if LVM_ownSellDlg then pcall(LVM_ownSellDlg, id, title, text) end
        if ownOpenAt and os.clock() - ownOpenAt < 600 then
            local u = cp2u(text):gsub('{%x%x%x%x%x%x}', '')
            -- ชื่อไอเทมอยู่ระหว่างสี {57FF6B}...{FFFFFF} : ใช้ตัวนี้ก่อน เพราะชื่อที่มีวงเล็บ เช่น "Ларец испытателя (Mobile 2.1)" จะถูกตัดที่วงเล็บปิดตัวแรกถ้าใช้แพทเทิร์นวงเล็บ
            local nm = cp2u(text):match('{57FF6B}(.-){%x%x%x%x%x%x}') or u:match('%(%s*(.-)%s*%)')
            if u:find('Введите количество и цену', 1, true) then ownAsk = { name = nm, id = id, t = os.clock() }
            elseif u:find('Введите цену за товар', 1, true) then ownAsk = { name = nm, id = id, single = true, t = os.clock() } end
        end
        if click and openShop and click.type == BUY_T and os.clock() - click.t < 3 and cp2u(title):find('Продажа предмета', 1, true) then
            local u = cp2u(text):gsub('{%x%x%x%x%x%x}', ''):gsub('(%d)[%.,](%d%d%d)', '%1%2'):gsub('(%d)[%.,](%d%d%d)', '%1%2')
            local n = tonumber(u:match('купает:[^%d\n]-(%d+)'))   -- "Игрок покупает:" / "Скупает:"
            -- เก็บหน้าตากล่องไว้ดูในเครื่อง 5 อันแรก (ข้อความไอเทม/จำนวน/ราคาเท่านั้น)
            if n then pcall(applyBuyStock, openShop.name, click.slot, n) end
            pcall(LVM_dlgInfo, openShop.name, click.slot, 'buy', text)
            return
        end
        if not (click and openShop and click.type == SELL_T and os.clock() - click.t < 3) then return end
        if not tostring(title):find(CP_POKUPKA, 1, true) then return end
        local n = stockOf(text)
        if not n and style == 0 then n = 1 end   -- กล่องข้อความไม่มีช่องใส่จำนวน = มีชิ้นเดียว
        if n then pcall(applyStock, openShop.name, click.slot, n) end
        pcall(LVM_dlgInfo, openShop.name, click.slot, 'sell', text)
    end
    sampev.onServerMessage = function(color, text)   -- ดูเฉพาะวลี 'ร้านถูกลบ/หมดสัญญา' ; ไม่แก้และไม่บล็อกข้อความ
        pcall(LVM_chatShopClosed, text)
        local raw = text
        if LVM_rawOf then local okr, r = pcall(LVM_rawOf, color, text); if okr and type(r) == 'string' then raw = r end end
        if raw ~= text then pcall(LVM_chatShopClosed, raw) end
        if LVM_chatShopOpened then pcall(LVM_chatShopOpened, raw) end
        if LVM_ownConfirmMsg then pcall(LVM_ownConfirmMsg, color, raw) end
        if LVM_chatTrade then pcall(LVM_chatTrade, color, raw) end
        pcall(LVM_chatRestart, text)
    end
end

function onReceivePacket(id, bs)
    if (id == 32 or id == 33 or id == 34) and LVM_ownDisconnect then pcall(LVM_ownDisconnect, id) end --@@MOB@@
    if (id == 32 or id == 33) and LVM_marketOffline then pcall(LVM_marketOffline) end --@@MOB@@
    if id == 34 and LVMQ and LVMQ.offline then LVMQ.reconn = true end   -- เชื่อมต่อใหม่สำเร็จ: ปลดโหมดหลุดได้เมื่อดึงตลาดใหม่ได้
    local ok, str = pcall(readCefIn, bs)
    pcall(raknetBitStreamResetReadPointer, bs)
    if not ok or not str then return end
    local js = str:match("event%.inventory%.playerInventory'%s*,%s*`(.-)`%s*%)")
    if js then pcall(feedInventory, js) end
end

-- ฟังเหตุการณ์ป้าย 3 มิติที่เกมสร้าง/ลบ (ต่อท้ายตัวจัดการเดิม ไม่ไล่อ่านป้ายเองเพื่อกันเกมเด้ง)
if okEv and sampev then
    local pC, pR = sampev.onCreate3DText, sampev.onRemove3DTextLabel
    sampev.onCreate3DText = function(id, color, pos, dist, los, pid, vid, text)
        pcall(LVM_stallLabel, id, pos, text)
        if pC then return pC(id, color, pos, dist, los, pid, vid, text) end
    end
    sampev.onRemove3DTextLabel = function(id)
        pcall(LVM_stallLabelDel, id)
        if pR then return pR(id) end
    end
end

-- ===== main =====
function main()
    while not isSampAvailable() do wait(100) end
    if LVM_dupGuard(true) then wait(-1) end      -- มีสำเนาที่ใหม่กว่า/เรียงก่อนอยู่แล้ว: ตัวนี้ปิดตัวเอง
    loadItems(); loadDB(); pcall(LVM_ownLogPurge); buildMarket()
    if LVM_reorderRewriters then lua_thread.create(LVM_reorderRewriters) end
    if not fileExists(ITEMS_RES) then wantItems = true end   -- ติดตั้งใหม่: โหลดตารางไอเทมจากเซิร์ฟ

    local function lmCmd(arg)
        arg = tostring(arg or ''):gsub('^%s+', ''):gsub('%s+$', '')
        local cmd, rest = arg:match('^(%S+)%s*(.*)$')
        if cmd == 'reload' then loadItems(); loadDB(); buildMarket(); if panelOpen then pushRows() end; msg('reload', #MARKET)
        elseif cmd == 'key' and rest ~= '' then cfg.main.code = rest; profile.connected = true
            saveCfg(); doMe(); if panelOpen then pushProfile() end; msg('keysaved')
        elseif cmd == 'url' and rest ~= '' then cfg.main.url = rest:gsub('/+$', '')
            saveCfg(); msg('urlset', cfg.main.url)
        elseif cmd == 'share' then cfg.main.share = (rest == 'off' or rest == '0') and 0 or 1; cfg.main.shareSet = 1
            saveCfg(); msg('shareset', tonumber(cfg.main.share) == 1 and ct('on') or ct('off'))
        elseif cmd == 'lang' and CL[rest] then lang = rest; cfg.main.lang = rest; renameMarket()
            saveCfg(); if panelOpen then cefEval("if(window.LVM)LVM.lang('" .. rest .. "')") end; msg('langset', rest)
        elseif cmd == 'sync' then doPull(); doSubmit()
        elseif cmd == 'update' then if not upd then upd = { stage = 'manifest' } end
        elseif cmd == 'clear' then LVMQ = LVMQ or {}; LVMQ.closed = true; LVMQ.closedAt = os.clock(); sampAddChatMessage('[LavkaMarket] ล้างร้านของคุณออกจากตลาดแล้ว (ลงของใหม่แล้วจะกลับมา)', 0xFFFFFF)
        else panelToggle() end
    end
    sampRegisterChatCommand('lm', lmCmd)       -- คำสั่งหลัก (สั้น ไม่ชนสคริปต์ตลาดเจ้าอื่น)
    -- /lavka = คำสั่งของเกม (ตั้งแผงพกพา) : ห้ามลงทะเบียนทับ (เคยเป็น alias ของ /lm จนตั้งแผงด้วยคำสั่งไม่ได้)

    msg('ready')

    local lastSave, lastPull, lastSub, lastInj = os.clock(), 0, 0, -100
    local lastSrvPush = 0
    while true do
        wait(200)
        -- ตัวอ่านหน้าต่างข้อมูลไอเทม: ฝังซ้ำทุก 20 วิ (หน้าเกมโหลดใหม่ได้; ตัว JS กันฝังซ้อนเอง)
        if os.clock() - lastInj > 20 then lastInj = os.clock(); pcall(cefEval, INFO_JS_A) end
        if os.clock() - (LVM_aliveAt or -100) > 5 then LVM_aliveAt = os.clock(); pcall(LVM_aliveTouch) end   -- --@@MOB@@ บอกว่าสคริปต์ยังทำงานอยู่ (ไว้แยก "โหลดซ้ำ" จาก "เปิดเกมใหม่")
        -- ย้ายเซิร์ฟ: ล้างราคาของเซิร์ฟเก่าออกจากจอ แล้วดึง pool ของเซิร์ฟใหม่
        local sk = serverKey()
        if sk ~= '?' and sk ~= curSrv then
            if curSrv then viewSrv = nil; POOL = {}; lastPullAt = 0; pcall(buildMarket); uiDirty = true; wantPull = true
            elseif tonumber(cfg.main.pulled) == 1 then pcall(loadPoolCache, sk) end   -- เพิ่งโหลดสคริปต์: ใช้ข้อมูลที่ดึงไว้ถ้ายังไม่ครบรอบ
            curSrv = sk
        end
        if wantInfo and not netBusy then local v = wantInfo; wantInfo = nil; pcall(doInfo, v) end
        if pending and os.clock() - pending.t > 0.8 then pcall(commit) end
        if dbDirty and os.clock() - lastSave > 10 then pcall(saveDB); lastSave = os.clock() end
        if panelOpen and uiDirty then pcall(pushRows) end
        if wantItem then local v = wantItem; wantItem = nil; if panelOpen then pcall(pushItem, v) end end
        if LVMQ and LVMQ.closed then pcall(LVM_pumpClosed) end
        if LVM_onlineScan then pcall(LVM_onlineScan) end
        if LVM_statFlush then pcall(LVM_statFlush) end --@@MOB@@
        if LVM_ownConfirmTick then pcall(LVM_ownConfirmTick) end
        if LVMQ and LVMQ.dinfo and #LVMQ.dinfo > 0 then pcall(LVM_pumpDlgInfo) end
        if LVMQ and LVMQ.wantGone then pcall(LVM_pumpGone) end
        pcall(LVM_reportStep)   -- รายงานปัญหาได้คิวเน็ตก่อนงานเบื้องหลัง (ผู้ใช้รออยู่หน้าจอ)
        pcall(LVM_candleStep) -- 
        pcall(LVM_selfCheck)
        pcall(LVM_errTick)
        pcall(LVM_gaStep) -- 
        if wantHist and not netBusy then local v = wantHist; wantHist = nil; if panelOpen and v:match('^[%d~et]+$') then pcall(doHist, v) end end
        pcall(LVM_oauthResumeStep)
        if oauthState and oauthNextAt and os.clock() >= oauthNextAt and not netBusy then
            oauthNextAt = os.clock() + 3      -- กันยิงซ้ำระหว่างรอผล
            pcall(oauthPollOnce)
        end
        if wantPull and not netBusy and tonumber(cfg.main.pulled) == 1 then wantPull = false; lastPull = os.clock(); pcall(doPull) end
        if wantServers and not netBusy then wantServers = false; pcall(doServers) end
        pcall(LVM_dupGuard)    -- เช็กสำเนาซ้ำทุก 10 วินาที (ข้างในจำกัดเอง)
        pcall(LVM_stallTick)   --@@MOB@@
        pcall(LVM_mobTick)     --@@MOB@@
        pcall(LVM_arzCheck)    -- รุ่น static เท่านั้นที่ทำงาน (ข้างในเช็ก STATIC เอง: กัน upvalue ของ main เกิน 60)
        pcall(LVM_ibStep) -- 
        if wantItems and not netBusy and os.clock() - lastItemsTry > 120 then lastItemsTry = os.clock(); pcall(doItems) end
        if itemsReload then itemsReload = false; itemsAdler = nil; pcall(loadItems); pcall(buildMarket); uiDirty = true end
        if upd and upd.stage ~= 'wait' and not netBusy then local okU, e = pcall(updStep); if not okU then updFail(tostring(e)) end end
        if srvUrl() ~= '' and tostring(cfg.main.code or '') ~= '' then
            if tonumber(cfg.main.pulled) == 1 and os.time() - lastPullAt >= PULL_EVERY and os.clock() - lastPull > 30 then lastPull = os.clock(); pcall(doPull) end
            if not netBusy and os.clock() - lastCfg > 1800 then lastCfg = os.clock(); pcall(doConfig) end
            if panelOpen and os.clock() - (lastSrvPush or 0) > 5 then lastSrvPush = os.clock(); pcall(pushServer) end   -- การ์ดเซิร์ฟ (หน้าเพิ่งโหลดก็ได้ข้อมูล)
            if os.clock() - lastSub > 90 or (LVMQ and LVMQ.subAt and os.clock() >= LVMQ.subAt and os.clock() - lastSub >= 21) then LVMQ = LVMQ or {}; LVMQ.subAt = nil; lastSub = os.clock(); pcall(doSubmit) end
        end
    end
end

function onScriptTerminate(s)
    if s == thisScript() then
        if panelOpen then pcall(panelHide) end
        if MOB then pcall(MOB.close) end --@@MOB@@
        if dbDirty then pcall(saveDB) end
    end
end
main = LVM_guardMain(main)
LVM_guardTable(sampev, 'sampev.')
LVM_guardTable(LVM_SEV, 'sev.')
onSendPacket = LVM_guard(onSendPacket, 'onSendPacket')
onReceivePacket = LVM_guard(onReceivePacket, 'onReceivePacket')
onScriptTerminate = LVM_guard(onScriptTerminate, 'onScriptTerminate')
if onWindowMessage then onWindowMessage = LVM_guard(onWindowMessage, 'onWindowMessage') end
