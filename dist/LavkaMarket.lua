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
local EMBED = { stamp = "0.5.12-c8ebc0b3", files = {
  ["app.js"] = [=[
/* LavkaMarket CEF UI  (window.LVM)
   หน้าเว็บที่ฝังเข้า CEF ของเกม: หน้าล็อกอิน Discord + หน้าราคา
   Lua -> page:  LVM.show(lang) / LVM.hide() / LVM.lang(c) / LVM.profile(json) / LVM.chunk(s)+LVM.recv() / LVM.status(t)
   page -> Lua:  cef.SendMessage('lvm|connect:<code>' | 'lvm|close' | 'lvm|lang:<c>' | 'lvm|sync')               */
(function () {
  var ICON = 'https://cdn.azresources.cloud/projects/arizona-rp/assets/images/donate/128/';
  var S = { rows: [], lang: 'th', profile: null, query: '', buf: '', status: '', fav: {}, page: 0 };
  var LOGO = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAFAAAABQCAYAAACOEfKtAAAbHUlEQVR42s2daawk13Xff+dWdffrftvsu2bImeEmihQlSoqkJKIlMqJjJIaDWDacIAniL5ERIF+MKEHgQIoRQzAQxIgjBRLgBYgCBhIdKwsYKbFELYFFShZJWSRlkiNqhrNwhhRneTNv6aXuPflQ2723qvrN5FMe0NPVtde//me5Z7kjzP8TeCiBb2UAR468fzgZ2A+p8LBi/pIKdyCyU0QGiAgiKAIiIMXhIsWZOr4p9w0vq8WmfKHeRfMrlD/qHXTOt2q+n4JUy6qqOkH1qiinRNzT4nhyMEm+ff7801v5wQ+l8C1bX6QVoM4/AziAnccfPGow/0hFf1EkuVOMASnPmgOgIjVgPnjbAKgNACVcbL11DQCUWwCwXJZqPUhxIbUOVfuKqP6RE/nc1Ve/fy7G4iYB/FgCj1t4sLfrdvmnYuQTYpJVVHGoiogrGCdaMI8KQGj89pionUyk/q0td6Y+oB6qHlBCiVMBEETguTYQ1fsYREQQ1GZrqu63r5yWfwPPzGpMtgUw33HXsXfdI8b8viTpB1QtQKZijIiYEiAVicAKWac5xh5wPqDe5dtAbGNdzMYSpGpb/S3V7xYG1mJcMVHrZYc6B5KKGNRmT+Emv3r5tRdeagNRWsE7+sAjkpgviUl2OnWZiEl8pkkHeFrsoi1g0gKgUu9f6bj8/YfrCq2oSMWsap0WGrMArP7dFGEpCFcB5wPsrS/AVFVnjZhUnb2q1v3SlbM/+FoMojTBu+8RMb0nMNJXVSsmSbQSSxMCExiNCFiI9qEh0uKLdLF/m9prrCvEVTt1XwsDK2ZqBWJ+niaI+cfl385ZEUlwOsXpz10++9zXfRBNftVPmlJsjaT/BZG+qjqMSWpDIR7kUrz/CEzxDELxu1oXAd9QAbeyzrSvaxyDvx+1sYsJUH38xXIfk6iqQ6Qvhj/edexd9+TgfdKUAArAyZMnB6L6GIlZUZxFxISWtL6gdjxoxVL/AfGYa+rtjYc2EbtNdExwzY5zRL/VSPQiTeeLDO6XWK8boziLMSui+tjJkycHJU2SnI7/wbF05F+YtPcrzrkMY9IAkE6wIuBgPrDE5zTt+8dgUgBD08JLw6pH2klarKbMdXyb7lK+xahzmUnSQ5uzZLK19sVvwccSAWTP0QcPOLGnEBmW7knImjkPGxmRedt90W53pqXbudKWh2q4MO0+X8NQADjXui03JK7+7QKdqLlx0S1xcuflc89dNICqZL9mknQRKP27UBeUI4P4Nd4KeF26qyHKEWv99SaWCNMUQyPovJct5SjH038iwVsL9GK1mNNdweVYuY8DKkeOvH+4abZeIEluz+E3pmKc8S1riwUW03RpKnemVuQSGBhpdWma7JM5o4/Y92sffUjk83W7LM73AyvGVdudZ5VVnYCotadHbviOdCPZfMhIclxVlcJJLh9W8K0UleUV3+drAy1SxtriE5ZiLCUjvCGdxIz314k2xseI5A/aIfXVCCUaNfr+ZXOkI/Uq0XrAp2pQVTHm+IbbfChFeRRjUHVORGq3BUEbpp/KAa7cGPIbq1wGYvchdi1Kf69cV0MhLUyUFtUn+VPlD6ZC4T3nD9wGlAeOluetHPL6Qlqcp7oftMBTqmXJX5YTMQnG/WwqwvsULeU7lHvqUYL6FtDTC1qAoZ7/1+nzecGGZtQGNA4klKxTzR0uDR6LOWGG1uF0jaDWEtAYbPuOejEakpqlOVbFGtH3porcXkuOBIajXBWMLjwdpv5oIvgQim7Dr6LVOuMN50IcS5FWpG1sUr/hWjdKJMJBUCU8i6gGAbPyehLTt8SmuEFFbk+BHTmqJrxrIRCv2hKFD6ltY90AJAofLgIYaXdppNsTK3Wdrxd9wEIWFfLcYGPNMo3G354s19cub1f94KRIcR87UkQWwhichP6KzxYf3Xh41jbMy/3PZqQmFuNGsCHgR+zQVr/Vv02VZshOu8J4Gj2npxz9beqZGQnBLe55IQ1fjmd5YvcCL3oSu/MSRWMa4uzrTJoi3OZYV8wgfLggbqje8wfaujG20JalGgwpjo9AEgn1ZmFEPBAlbbV60gTPF1+fgZUepDQmxTZjbm4YGAddI+MVC3MQrooiLhqGozzfzoGzhVR7yYHyBXkMzNnmqYac3kEorX55Quq7IaFf5qkEz2KpJ35+DC8UdYHZFHWaq9YWZ9xnqUQhr9Bw1G5HKbjqARcCVYeqtHB81TnEGDRJPYtaXKU6pyBSnrdyWCqfU9p0cIFxWt63RoTzg52xfqyEJbLO1RDJOTh8G7L/YP6QIiQeq2PDYQO2SaAKE5HOUYgrACiZUQZJc69HMao4EdwbF5HXz5L7uyHTtHo5OYhCIKEFsNLqPIlAqoGhl0AxNyygr8alRdUYQZ2F5VV49G9hF0YwmzBVYea6fbfFRFrSHzkQN5x25sQWkvzFRE4IIrBhwakj6Q9YnG2hX/pDWF9DjCkCBDUkKqXBLtZJaIn9d+izTdFchJs2qtZrbdtC/RiyUBS010dFWLp2CZaWePsw4SM7+ky1iuCiQCrwxtTx5csTkshvs8DQCB87sMCweOYgZSjw5csTLk0dPe9YA4yd8jd39rl/scf3Ll3hCTdi1O8X55CIBaG4dvmWWg0mQ0OVtgbCWtjXGlCTcPCvKKQprF2D73ydvX/n77O57zAf3pXwG28btbLo9Ay++cJV+iZk+EyVXanhX79jlaSDuadOrbN5Y8ZSIpWzkghcmTn+wYllfnZHj1cuXOIb//J3sWvXMGmKqquttURxicod0qa71MpC2hnYGWEU6djoKS1jcOMthtNNkj37mK6vs7E4InPK2GkOhuSMGhjhytaM6WQKJry/TGFqhbcmlp2pIVPFN459I4wnE2aTGVMfQGCWKdcnMzKXcOLQfj68kPHftrZYXRphMxeRKAKsA6h5yfNuz3/eNt/gxCEodYw++BAuSXE2dx9SIxgJP/m6XFc5p8HHOsWpVmHA+FgjgisMiVPvWFWcc0jBjkSEX/75v567Mp7INMfd22Pgry+f2cw9SNqWpWO3wj3JMtLde+nffR/Z1hZWwbmcH07zcYErAr0U3846rHO44lMuW6uUNsT5x5fLzmGtw9n62GpZFYxhy8EjH3wPdxw5yNZ0iimNjnSDFLjtLRh4o0TMXIZqG7ganMj/YASdjOnf+05kdRd2MsnZVVg0h1auhytsoFOtAQvAK4CgjKrX+2teIREAHn9KozOeZexZWebnH3o/k62t3Ar799xBHm2lXbioJQM1HlvGwBAOAenyLJxCv8/ggfdiZzOsKtY6rKtHEUqdZmhlkvXAc64+pjyuWFYF67Te12OitfVLo7Dof/vRD7O4MCBzrvY6hVa3bS4O2+nATkGVbYyNEXQ6IX3bbZijx8m2tnKdVDxUJa5ai6IWOqwEIWSgLZik4XHe8c5ja8W+CsgySmNYnzkeuOdOPnDf3WxubWGMtCIlc7CQmzMi1WAp4qRXOjFPyWYzeu98Dy7tY7Os1meqkbhrwaxcHMsHrz4eMNUxWt9XlTBzWoNnQyD9a1prGSSGX3z0Z3DZrFUBamOkod4WvK3ht2EbWb85kwxkGbK6g+Se+7HjrUK3lfpNK7YFDFKpjIhzoSGojIo2jU9pSHKwbHis08qIlDoTMaw75aMf+sscO7CX8XTWLVCqt/TsprXCqa3mJFB80dsQQScTkjveDjv3YCeT3A3xrSL1g5cPVhoVX3Qr1nrW1BVMrfVfYUhiy+s8HVq+rOL+xhPLkX27ePSD72O8uYkxZs5zebT3lXcLRuamUNfukjItw0lGMPc9WOgzrXVTocusFmKrnmtSGALfeJQ6zDpHVhgg3+DkFpjaQLWIsLO2ArHKjaNkwC88+hH6qamNjHakTG/yz/g7a4CwBmCptjCPPBOq0wkcOw7H78JurNeMyjKsgun16SXCzNaMygr9Nhj0sWJyoCsw8mURw0K/R1aoA0Wxmh876CeQprmayGxtQLKMDKE3GGBMcc08ZcG1zRkfePCd/NV338/6xibG14VVIqnWz52E8dabmq3a6qPU4a+wFk81PE5nM+zGBm4wrEYDs/4Cg9mYb3z+szz70qvsXeyBGJzCaNhDEuE//d4fMH7+GXS4iENw1qFJyixJWXn5eb7zzf/DcJDQ76f5yzApe0c9vvqN7/D844/RTxJs2qvEPRsuYl5/jcf//e9yeX2LHYu9ivErox431teZTKckpoKLNjLSiolW60vDkgxWD3wqSAC1ph1pJIPErypIe8jaFdypF3GrO3CLq7mFPHOK5Ikv8tMXn+erTz/L3tVljh46QJoIPzn9Gp/4nc/zH//Xt1l4/Qx2MkZXd6FJgq5dZevJJ7j76kX++KlnefXMWe697QijhQVu3LjO73/5K/z6577AxtnXMG+cx63uzF/cdIp9/s/o/cl/5UfP/4innvshJw4fZN+e3TjnePqZH/Brv/FpvvviKywOFyr3SojKgSPpa+5TV8HKyrH7tS4XM1V1VJ7fMKhfKeWF6fOyD4OWxyQJZLP88nv2gTHI1csgBjMcMZnOyLIZd77tIMujIacuvMm18ZSlleX8QSZjdHEZRiPMxjpbG+t89L3v48XzFzh3/gIHdq9ydO9O3rx6nTNvXmZhOCJNDG5zI7+vlR0wnSDXrkDaI0lTbqyvMzTCXUcP4azj5TNnmVnH4sIAl9mqkEjVFeUbZfjf1eUdLii29PYptq8cvV/Duj0v7G6SPGprwpK0cj8N6vcMJMW3zfLtvX7+cJBbPWPYmmV5JGahTy9JydQV50zAFQ+Vpkyd8tH738Gf/fhV1sdjrFMmsxm9xLCQFkGKMjTlHMymRTgmyX87SyKCtY7JeAyqDPs9RBVnM9+Z9PIm7WCJ/zsCMa2LRursk5/W07Jqvlof7VeFfoqTC5CkOSjlTYkpAgrKsJdWuQVrs6JUoripkv1OSVGMCJPpFLWO1Ai9fi+3wllWV+KXxyZplTwqlZ51FlFlNOiDagV6WGweuSltrlunS1dFpGNQ/ChtMxNVhSKqbRpVBrhoEFTH2ZxzYSozjndrHtvrpymoMptOc5Cd1kp9TpF4+CndJr+6KgIq1ntdvl+HQUkDEMpMVZmp13C9D1YZ4tYgT6otvRyFiFbWrYzLmTqaXqUNCwPmHP3BAHWOzFr6vV49pLIuSGtqAKar42SF2x2UrMWAl4moBkA+qPVwrq1cLq0LSbSFWVIfIF4dibTQXfw2g45K0oBsLkiD1gY+t3cL/R7ZbMZsawszneCyDDEJ6XChUeMXPBTdbGxnm3rqoJlrDq1ymAXMRdjTb+oV0uRqMWeGVm0DxbITMOrV14E6QYx6SSmPjeryMgsTVVIIGDE5V2yGZha1lsl0Sm9pRKaO0Z497L3tdhb37+fG66/z5g9/QJKmtY6OQXReE43zk+wuzCNXLQ9enYyfXy6AKvfx9/VFPM1Flm4x9HKlUgCrXhamKPfyHG3IxxqmktZc6h04k/8oXaTMMRmvY3o9+kvLDA/uZengIZYOHWbf8eOsHD7CI8MRg8UlJMmt+Et/9Dgvfekx0uFCnTzX4gX7tc0xQ5sdSUUS3gW9I3EjjraIrXqtYpUVFvH4VCafJWzIU4mUsPguvEMKipUgVpX7VUWZq0p+3WxGsrDAib/xy+y55+2M9u5nsGMn/dGIZJSSWbCbE3Q8Zrq5iTpH0utx+8OPcPbJ/834yhVMmsw1IurrxhYwq+Ca380UtIQR7kOkN3MRVgSHqukARj0w41i/i0KKBfP8CLVoBaSvE10244F/+E+47aOPMFsfYzOLuowba9f50Wf/kM2zZ7jrVz/O3mPHmNkMJ8LWZEqW9unt28/WG5cgHXrV9nR3G7Wwjw7jonE3Z6xD1VURwpyBldrTFj+oBlNUg7BD6+CxUT9aUs/LiInBTsYs7j/Avnc9yOZbVysHtre8wqvf/J+c+3efJp1s8eJkwp2/9TtMNmfMEDLrYHGA7DuIZN8HXWh0YM5jpLSA2rkfLcbH+y2VDoyqkOKyr0A3RqCWohuzcE6moGAMuOmU6eYmMlpkai0T68g2JqwPl+mt7kCuWXT/Ia5MMsgKi+0cxjl6B4/UowIXPdx2vW9d6+hi5px9ShGuHlxNFChVrwDUb/CLQQorQQUX9aAVRYWFA21MwuTqZU6fu0B64i5mW7Nc+0zW6d/7ALt/6zPM3rzE8l/5CDLeqiykVcVNpyT7DiL9fj5k7GIfnV2Y7QA717EfLefF8wMbPl/Tx/P9utpga8Q6qYxII6kfV3wb0PGYG+fOsnzibtS6PPigoJMxy+9+H2IS3OYGNsuY5E1C9CVnruzcjVlaxq1dQ8ohXGuHemiJZR4bCftG2kcpTV8yVTp0nFAoTFM8u2cgtP4d1o6WKcMW5sW/nWV27kwVwi8vPnOO8bXrTF1uxQdGODRIGBjDhXGGWAvDRZJde7Bv/RRJkjl6MJcGohbXZqO1i2oLuxjb9CXTuozLgy+yuDWBwmFZLaqmNbPfYF45NHS5Hzg9/xrZZII6BcnD/rt6hpMrQ96+1Oe+pT4nFnucHPX4/rUxf/cHl0jUIQtDkv2H4Ed/Djro1IOynbX1wMsJVIMUF2r6ltl/GWlDbMUfqkRJd2kOy0qfLx97mLCxJe52KZnoLJIYsjcukl1fIx2OuDqe8feOLPPpu3azninXZpZXNqY88cY6L96Y8Bc3pmiROMI6zIHDXpjJtQzBaLBunqjqtta7qVe1FUBtYV3JMAeYwth4xKtGKuKarV7q10Nr/dsY3LUrzH76Jhw7Th/Hd69s8SvPXuTPr094Yzxj6vIawp7kxZSpCFYVZjPYeyDXf0UMsRlJ6XZrqrGvX6CD8zozW/rlOtyfDgBz0LTNNXGAFKLsInXXWqmjEZiljk3QrQ2y188ht50kUcep9QlXpwnvWelz16El7l0esJ45/tXLPyUrqq9UFSaTHMClFXT9eh1EpcVn2zbkNd831G2OTeuLuiBJJ/GoIobHxdGUqH1eozbSoJGt8DmtZXb+DGmRURsYwz87sYv9g4SfbEx57uoWL9yYMMlqK6vOQm+EPX8WXV8rXqSNjEhLRMX5eoxtHGo3dzyNpxfTciYgVRpV6e2jCrN9WVj8IxDrYmNxOnvhHNksQ63FKvzmX7zJpnVcn1msKonAKDEVG1QENjeYffkL6HSKDBYi9tEp0tJiSOQmHe467uhqNVCUKdfl5VqDpAULm4D5cmuqIi8pX4CYUGz9ppYSyJIFSYo9fwZ79TLs2IWu3+BqlrcrL5rirhSszQFSa2FxGfffH0NfexVZWs6d6daZirqGd1QjDNmWiS29xIWeLAPqSX+441MSdzA1/qWr95GohbeGTbdvkpYkQTfXcS88CwcOw8G3IdMJah0WqgoHLfMZgwXc6ZfRL/0e9PqI37bPvHb/dtdGWybgaTMgFZjl9bz69KQ/XP1Uo9pamvCFoEm0IqpeVzomCItLQlwO4tpV3Pe+jVqLnrwHZxJ0OsEhRQ1MLjJOgS98Fi6/ifTSvB+lMVMRDeDa3RBClnUCGeu9UGkl/eHqJ8P0WqzQJO4ErQBq1M3pnPKtKP0v3kQRkvbyO3jhGTj9CnrsJG7nXnQ8ziXGWtxoCXnyf2D+9GvIaBGsLcxWpNuY587QGOJJ1yQ8rtZ3+C5PNEhN+gsr/7xs+ersl9e4+b7tVNpdI6vMmVmt1kMyWICLF+CZP4XhIva2O9BshktSuHSe9D9/Ls8zN0SVzhmMtgs2SDFdVqc+9NMETYzGSX+4+o8RWW5v8tbO2kyZV8yk2hTxrm//YZ1Cr4dkU+TZp5C3LmFP3ItbXKb3hc8gF89Cf1A7z2iHDuxIMkEHiNv4iR0eLuhbqSqnReRgPiBFiCqWQvdFa6tcppDFG6J1jTqqXqqIu+rHIKvEcX7McBHz1JP0Lp7HnrgH8/IPob8AWdYd1G2r49vGKkursx0xMc5hqypiRFVPpyL6PeCDGrWexBVK4kWXVaWaOKLq9Q5yyJ6zXIHo9SNHE+6oN+NALfW5y2IunCE5+2N0YZg70ZGF120nYWwbkdARttemMSkxqHqX66yRiHxPRjuPPGrEfBXVNqwjuS3GwNW3P+lEyySMbR3vba39nR1QXle850K0q4p5ZRlz3Bna8x7zak3z4jURhz4qcGxhcad9UcTcnmNYe86t/d8tcweKP31Jy/R386b+rCYYkZY5Yho6V6Oqeq9j3c+YzTMmLXMJxr3Hc6feAycioup+snE1eUcCa1l/sLxbTPIzuXYWIx0zFcRz9gnz/L2QIRpZ3jixXdXbaRiGEv/BvJL9+Fg/FSmNZBANy9vmznQ+b8hBK2ISnPvMbHLuawLIaHRsv/TdKYRR3l0sMt8S+962aZ83tWMOVZ9tEk1wMa8FKxbdcLjtz+yrHVa/IzoTFFbKNoKrWnRgb+o0uWNz87U3EiCZzdZu9BZWEmPMw+QTpppo/s2baHXQqIRa290Yv2SCMJ0qbB8+ClnWEhDomCt1rksjbM+XoulJjElE+c2NG2e/UnTXlmw92VvcMX4akQdycydJ6zC4zcGeN2e0SDyjRXPyimiGpMYUBNqmUnQb1THPoaZt8N+dhihEFzEJqs9tXFv4APx45jeqGsAt7T54t7PJdwVWivIpw63+zZuVSLaZn2Zub5nOb4rZblLuQLRv9S/HQoU1Y+z71y9ffKnEzL/LBLCLq4ceRsxXgJ6iViCJpyDx5r1o5E4kmvelnAUumAtLwkkmtDHvooRzGfizkEQzmQfX9f22qAxNteX+Op/Dn0FYreTSOEXdz22svf71Equ215yDuHLwr6mYx8WYVVWXFbIurdPK3cy6wIBIOD9NsF9DQNtfUoN46s3/UlePSZT0v6V7LhpCRUyqzq2Juo9tXL/4Jz54JWCxnKSzyfqP+6PVJ1DeLWKOFnPMZRWXoitLy91Iq3R3tQ/4uqm9ElR8N6ZiYjP5HejG7e6vfZ3L9Z0kIsao6nfFyC9srL3+dNEEb2+mibVEuTdaOfzrGD4hmJ15Mp0iWSr1NGPxbEk0C11b1wWzrHmzYrTNvBYEbbWlEahZzrP9vVTjz7K2zZQKRtGrKL+9uXbh3wKzmHm39J8RDHcdPoLl44L+EiJ31CMFbQmqxgHW7dbNi/NIay66u7v5Vq5br6umq89ZfEqRL5Lw+a0rF87/P/5nBMH2BChCIAdHoxX9kJjkYXX6HuA2hd0iLN3Euf5/+1OUdeAycEaMfl9d8vXN6/bbcHGTelaTuf8dxv8FzfhFD4EeA0oAAAAASUVORK5CYII=';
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
    blast: '<img alt="blast.hk" src="data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAGAAAABgCAYAAADimHc4AAAXiElEQVR42u19e3BkV3nn951z7qNvd+s13T2WXzAYD9nFHuzyFN44JJFsYwOJISQlLbAk7CZ4bDPlLFmwWfJArVDJxpjw2BATAwEMyyZIm5ithJCkEiQn4WFnXHGCx+AxjpPxjKW+tx/q532dc778oXudZqLRSCPNIMV9qlQlVbXuvX1+3/l97+8inKdFRIiI9Mwzz9j5fP51RPR6IroaABgAPImIDzYajT/av39/K/0sDNb2bT4AwNLS0r56vf7HnU6H2u021et1qtfr1Gw2yfd9qlarC8vLy1cCAMzMzLAXwt7g+dr8SqVS4pz/+cjIyIFGoyETyU/vT4ioRkZGjGaz+aTW+pZSqfQUETFE1P+eATgfUoaISJzz9+fz+QONRiNGRIGIDP91MQAwms1mMDo6+jIieh8RGS+EE8DOsfQzRNTLy8svAYBbgiAgAOCn+7zW2mo0Gso0zZ9qNBr/ARH13NwcHwCwxetzzv8TY6wURdG6tIeIqJSCXC6X0VpfBQAwNTVFAwC2qGMQccxxHAYAGhHxDHwFUkoCgIvTgzQAYItLa83OsO//BgettRjogMEaADAAYLAGAAwAGKwBAAMABmsAwACAwRoAMABgsAYADAAYrAEAAwAGawDAAIDBGgAwAGCwXpgAEBESESMivrCwIIhIEBFPfvr/Zmlx2E5cYpdtOgMAQESd1I7SVq4xAGBz5Y0cEWX6t+u6eznnP0REVxLR5YyxvUTkEBEyxgIiqhHRPwHAk0T0SKlU+g4ihunGE5GA1TIZPQDgDDSJiAoA5IkTJy6xbfsGz/PegojXAUDWMAwwDAM45ylYgIigtQYpJcRxDAAgPc9bcl33TxDxy1LKhxHRTT7Pk+sPADhl6YQqVLVaHSKiOxhjh3K53EuiKII4jkEpBVEUURRFa9ERJsV2iIjCMIxLLMu6DRFv63Q6/+B53oNa688j4tP9ZZQveAAQEYgIAGAEAKBSqdxERPdms9kDcRxDs9mUSTFvyuV4pipvIoI4jimOYwIAymQyByzLOtDtdn/W87wHtNb3IGKHiHhCS/RCtoJ4EAQAAP+tWq0+yBj7kuM4B7rdrgzDUCOiOJvnTquwEZH7vq9WVlYkY+wSx3F+mXP+9aWlpetTKjqfVtOONEOVUsA5H7Ms6ycQMdPtdjUAiETyt+OUcUQUYRjqbrerLcu60rbtr3ie9x5EJESk89UgIlJFlPLuTmkN0lqD7/s6kVp2juiOAQD4vq+FEIbjOL/hed5lhULhDkRU56NVKuVRlfzQwsKCmJub4zvBeTlXG7/WfeI4hm63q3O53K2u6z5ARFa5XMZzvQ948uRJh3N+MxE12+321/bv3x+exg7H/nLxjUhG0uUiq9XqXaOjo/fU6/UYEY1z5CvQWrx/FtfQuVyOt9vt3yyVSnclQnrOmIE1Gg2JiM9wzl89Njb2Dc/z/tTzvPcsLy//YGL+sYQXdZ8HikRkJCEAto7zRIhIRPQDyf5stzRpIpJEJBERhRBoGAYKIRBXbyyJSKYm7UYUNQAw3/el4zi/UK1W/wsiqnK5jOe8SY+ImOd5PwwAv8wYuz6bzbJ2u10HgL8DgEeEEA8T0XeFEMvDw8O1Uzab952OVFIEIsa1Wu0KxtiC1nqPUoq2g1ZSSRVC8Hw+DwAAjUZDI2IHAFTi5WZHR0cZAEC73QYppUqcOtyA/iHTNFEpVSei64rF4pPnyk8QAKstocnFHwKAhyqVymt8378zm82+zjCMG6SUN3DOodVq9cIwfLxWq31LKXWUc/6E1vpbiPjcGteOl5aWXqy1/qRlWYVer6e3uvkpzQghMJfL8WazWWk2m39BRI8R0TMA4HHOY6WUyRjbs7KychkivoKIbhwZGdnb7XYh8QXWpSfGGEZRpPP5/Fi73f4AEb3xvLSpEhHOz8+z6elpRURGpVJ5rWEY7wWAaznnGEURWZaFuVwOpJTQbDYDxthzAPAsEf09EX3dMIynpJSjAHA9Eb0pm82+pNvt0mb5eC2pZIxhJpOBXq93gjF2jxDiT0dGRr57pv+tVCovNQzjZinlXY7jvCgIAtBarysQREScc0JELaV8Q6lU+pNzEbbA09xcpIGvhYUFceWVV75Na/1Ox3GuiOMY4jgOAEBwzoVpmiCEACklhGEICe8yy7IYAEAURWq9zsiNbr5lWQgASkr5O6ZploeGhqqp0BwFMI5/5Sl8qu9/LgcAeCnAay+/PEoV6MrKyphS6leEEIe11kYURcQYw3VAkMPDw6LZbH7p+PHj09dcc43cqAGy5Ubt1PJJea9SqeQ4529HxDvy+fz+drsNWmuV0AKm/JoKutaaEiW8VdrRhmEwRGzFcXy4WCz+HwCAubk5XixO4eTkqqCstxYWFoQ3MUHTifQuLS29yXGc+7TWo3Ecn/YkEBExxrRpmnEURT9aKBQe2W5dINaxCJ5XqMlNOwDwkWq1Ot9sNn+aiN7tOM4eKSVEUST74y4bjdFshPOFEIyIukEQvGV8fPzLRMTLZaDpadAAqx5rdfjmq0jjTUT0MkQYImAREP4jcHrIJv3Xk5PX+augEZ+aAkDE369UKnUhxB8YhpGL43hNikRE1FqDZVl2GIZvAIBHtlsR49nG5KvV6kVKqbtM03xzNpsttVotUEppxhjbLrueMaZt29atVuvWCy+88AGiBVEuL+rZ2VkNAHDbPd94HRP8PYh4HQIIxo3VYB4AkJKgtSRN9DQSfVh1jM9+YvZgb2aG2C23PMoPHjwYu677nzOZzOeiKOJKqTUtJCIiwzAgiqInn3jiiSsnJyfl93VWxKkZpUql8grG2GEAeFs2mzW73S4QkU7jX1vgfTUyMsKbzeZni8XizwIAm56eh/n5aX3o/iMZbEUfMAzrMCIDGYerjwZAqRWMBAiIyLgAISyIo+AvCOm2j/+PV/7j3BzxYnERJycn5fLy8m8PDw+/o9VqnVZ4kvyCYoxdWSgUvj0zM8NSIfi+DesgIlxcXOSpRHied5BzfrdS6qds22a+79PZeKMp71uWhVLKk4yxHxkdHX1m1QIBfedHnzJlVPu85eSnAr+jAQgQ1tMzRACozExOxH73CQJ8zcff/cpnU4um3W7vDYLgm5ZlvTgIgtPqA8YYAcChPXv2fGo79QDbQvyEJicnZZr4LhaLR8bGxqaVUjf5vv9Vy7KQc46JMj6r6LFS6vPp5pfLZQJAikPvfxl2dioMOhKJcP3NX70UAIio14oNy/mPWsnPvvXex7Llcpnuv/+Ikc/nK0T06TNYhaljdvV2T5lh2xDIUillAwBccMEFf1kqlW6IouhuRIwMw1gzTrNuQoBzDIIgUEp9koiwvAg4OzurD9/7txPcsG5XcahIE4dNnS5mRGFX2tn89XkMDs/OzurnnmtTkkP+dBiGHc756a6nhRCAiJfvOADS09CX7GYzMzOsWCzeG4bhHem4mk2anQAA3xwfH38GEWl2AtTMzIJQEN9umJmMUnLzjt3qp1EpSQRw66EPPTQ+OzspsVzGQqFwEgD+yjTNVH/9Gx2QrD0AAOVyWW9XlJSdg9CuLpfLRER8fHz800qpT+Xzeaa13mhAjAzDAER8iIhwam6OAyItO/Y+RHFjFHQJzt634CoMtGXnXirAeiUAwAxMpHVDiwnwtJa+U0oBANhElN8uBXzOMmKpxCcJjQ+FYdjYKBUlIQAgom8jIr2jOIWrDgt7mZXJ7SHSCrfy3AyBSIFW9KpVaZ5II7ZPJJUVdLq8MgCYlUrFSU4B7vSUpAYA2LNnz7EwDL+azWYZAGwojpJYg0vfczGOlxGpVaNnK/4FAJLWgAiX9+c3GGPVOI5Pa7URERCRME3TSgDY2Tnh5BSIJNP2REIreoOjaiCJ4wPAYmLXq/x2TQ4iIgDCXH/el4ik7/uQlDKe7k4sDEO+q5LyCQ3VkwKpjdyPOOdgmqa5+udEepxa22V7ICIQ6mY/lyOiyGQycIahUoxzLnYVAMlJyG7CHEWlFEgpL/neoBV/CpAB4NbOARIQMk5I4hgAwHxiHzHGCqdTwmmRACIaQggbAGB+fn5n64DEL1BEZGitXxMEAZwufXnqklICIr581cOeJwCAiKJjod/2kHG+Wb/ie3UAAQJDBfLrAABHy4sIABDH8RWJpYNr4raqA6xer5cHAJiamtqxJwAT2tGIqF3XnXEc51XtdpsYYxvhT4zjGLTW1wMATE9Pq6mpOT7ejf8ZiL5i2g5uVJmvEZRQhmmz0G99BzrhNwAAZmcnVHICJtajyUQvOaZpjux0CiJEpFqtdonrug+YpvlLQRDo9RIfa5WIIOJVzz777CuICEdvfAmbnZ2UTMEnY7/XYVwgbTDR/r3PBZpxjsj4fZ+YnazOzCyImZky1uv1S4noR9azgpRSZJqmiYh7AAAeffRRtuMAICJcWVkZq1ar71RKPVUsFn9GSik3Sj39GTDbtg3Lsm5FRLr/0DVqam6O3/c/f/BvpI4/bJg2R0C9Gmjb6LNpbdl5Iwp6X6m2s/cDEE5MAMzOzmql1Ntt23aSaY2nq5ZQuVwOtNbjAADXXHPNzjoBaRWZ1jqvtV5ijL27Xq8vZDIZcRaUTUopQMQ3e573A4io31GcQiLC+iMnZoOg/RnTzookRqBOdxqIiAhIE2mynWEe9pqPatS3zs9eES0sLPKJiQlVrVYvVkr9HJx5RCZxzoExdgkAwOLiIu0oAFLvd2xs7J9LpdIXC4XCx1zXfYPv+7+bzWZho6GIlIaiKFK5XG6MMfarRIQTE0Dlchnn5qZ0vX3i9sjv/AYRaMO0Oec8dfIiIIqBKCYAyRhHw7CZMG2MQ/8PCel197/rupMzMzNsYuJ5D3hmeHj4wiAI1HrpU0TEhKIuISIjiQTjjhveneYJLrroIr5///5wZWVlVEr5VcuyrgqCYLMJeuU4Dm82m++68MILP5TU+6gU7MP3/u2ERnU3IB4UhlU0TAeIFCAy0EpC4Le6BPQdzvnH7vuFaz+7WoJDrFwGhoiyUqkctm37Y3Ec6w3QpLIsiwdB8G1EvLFYLD63HXkBPMdOmIGIcaVS+bVisfiLtVotBgBjMx4rIpIQQgVBcGh8fPwzAKtJ9smJCQUJELd/8GtXI4lrQdOLQFBeEwYM8Dkieux33n3tQvq5hYUFMTExoRCRXNedEkJ8QWstEhsfNxKnMk0zDsPw2r179z62HWUq5xyApD3ozuHh4Y82m02FiHyzuWHOOXDOpZTy7kKh8JG0dGYRAO6bnqf5+Wm1nvFz/5FHxTUAcPDgwTjJ3h02DOODUkprtTwIN/osanR0lK+srLy1WCx+YTtOgDgfnrDrunC2vlOSGSOttZHJZD5crVav1VrPIOKxtCxyfv5xcylnYr0T0UTx5XrRO8rGciYCABzILKrJg5Nx+gIJwzDeaxjGrVJK0FrTZkcqJwPIfxQAvrAdacld0SWZFNpSr9eDXC73pm63+2rXdT+ltf4SIn6z3zGbXeP/6/X6Aa31TxDRoWw2e1G73T6rfHXqoxDRDY8//rh5xRVXRC+YPuF0s9rttjZNc4/jOO9ptVqHXNf9NiI+rLX+BwB4DgB6nPOMUuoCxtjVRHStUuqlQ0NDJd/3od1ub5oGTw2TAMC+YrF4kIi+US6XcSsJmvOihF3X/fmhoaGPtlqtLX35/rQlAGjDMIRt25CUS4JSKi0mQ845pi2sYRhCHMcy4eytmt7aNE0WhuEHS6XSXVtVxLtyRHzaJRnHMUkpdbKxmIQ7MI3dBEFAYRjqxEkUW6wPfh5/IQSEYXjj0tJSFgD8rbQysR3QBa/WSoRvgpZ4Sk9JxPLU8ki+na1ORMR83wdEfLllWROJIua7skuSiHQ2m+WGYbCzrB/6fhkE8ejoqCGlvCVx4PSuAoCIFGMMHMdhvV7va1LKJcdxkIgU7I7ZFaLVahHn/Cdd1923lZcNsfP/7CQdx+Faa9/3/bs7nc6PE9GbpZRL2WyWE1G8lYTL2ZzCpKdBbfS+iIhSSp3P54uc82kAgKmpKb2jAUi/Wz6fF71e7zGt9U3FYvHeffv2rZRKpYeCIHhjr9c7OjIyYjwfyDwPm2/bNhsZGRG5XI4nRbgbvS/rdruklLrz+PHjYzuagpIYCnDORbfbvS8Ighv27t37N+kwJSJi4+PjD/u+f/PKysoDlmWxTCZzLk1kAgCwbZuFYXi02Wx+sdPpLAIAOo6DWmt9JgFIo6OO44zbtn048RX5jgSAMWa1Wq22Umq6UCgcvvTSS+tpHCUtayQidumll54slUr/NYqi10dRdCSpSN62vuH+02hZFgRB8LFMJnNjoVB4S61We73W+uYwDL+Vz+cZY2wjOomSE3Nro9HYBwCb1gV4Pt6kV6/XX9Xr9ToXX3zxY0TEyuUyrOU99ge3iIhXq9W3A8BvIaLR1wq1ISctMQ1Tx6y/+UJnMhkWBMHvFwqFN/cnkwAAkt7o9wshbhdCmL7vr+s8EpEcGhoSjUbjwxdccMG7+uYb7YyXea5RKUHrOS39nTjVavUiInpYCHHRer1cqcQjImYyGbAsCzqdDgghwDRN6PV60NeGJEdHR0Wj0ZgsFouLaY4BACDtEE0Cdz+WyWR+3bKsA51OB4hozfun3ZSGYbTDMLyxWCwe2UyUVJzP19lu5KESLtV9Hm/vTF1P6eZzzsH3/d8LguDTRNQIgkAYhvFKAPjvtm1fljRgYBRFgIh+fxFB8rtKqjoYIn756aefPjI2NvZLjLE7DcNgYRjKJPSAp0ZrM5nMsO/79xDRTZuZZSfOk/NyVlxuGEYQBEGPMXbaaxARcM6JMYZSyruLxeK9p3zkYdd1/18QBA84jvNq3/fTEkSZSP1aVR0qadWtAMDPe573l2EYfmBoaGh/q9XSSaKoHwTW6XS04zjXe553Z6lU+shGT8FOHVtJSeQxQsQOY2zNfEIi+WQYBoui6BeLxeK9RIRzc3M8mfjCFxYWRKlUWspkMj/d7Xb/LpPJCKVUxDmXZxAaOTMzw4gIi8Xi/yeiiXa7/QkhBLNtG0/1GxARlFLaNM2ZRqNxVWJY8B2lAzZbYXHy5EnHMIwv5fP5V3c6Hdl/YtPNt22bBUHw/mKx+L5Tc8anKnfXdfdzzh/SWo8BwIGNzoCYm5vjqW6oVqtvBIDfdBxnX7fbpaSDnyUBQJ3L5VgQBA9zzl87PDzcPBP17ujBrceOHYsAwO+bI9dv2qpMJsPCMLwn2XyOiHItqkqlsVQqHYvj+K1EVGWMbZh+k9ENjIhYoVB4UCl1XbfbfUAIAZlMhqXmKmOMdbtd5TjOtUEQ/NqufRt4f7mH67pfiOOYXNeNPc8j13W167rK931aWlpK88Mbmo6bVj7UarWbG43Gizc7Hy51Gvue7U3NZvO7vu+T67rkuq7yPI88z1OdToc8zzt0yjSZXbOe/6Ke531CKUWe50We51G1Wo2SL/zxdHTxZjdxu8YmAwCcOHHiklqt9rlms0nNZpNc141d11X1el3XarWO67o/vB4IO1kJpxvVSymIiFQulzN6vd7vlkqlO5IjvqlpVomZu6Xv3ee9i4svvvjZPXv2/Ewcx2+L4/jZ4eFhgYgUx7G2LCtrmub/XlpaKqUz6HaNDjh69ChPFFs3AUANDQ3xVqv1f8fGxu5IpPCsMlHbxc2IKFP6KxQKn1NKXd9qtb5o2za3LIv3er3Itu2rOOf3zczMsHM5eWvb1+OPP24CAFQqlfdKKWWn06FqtfrFY8eOWf18vtMGixMRVqvVt3met9zr9ch13bjdbtPy8vL74F9nVu8KRWwkABwmIqrVan9w/PjxzE7c/H4QUpqpVCqXeZ73h6luqNfrveXl5dfvGqV85MgRI7E03lmpVBar1erQTt7801lKy8vLt9VqteeUUlSr1f6pXq+/aDd8j+cfsNls7m+1WsXzPVJ4m4DARIgud133QSKiarX618nLJXaPPthtm3+KOZ1yPnqe9452u91wXfczu4aK+iUJdu/rVlhqVp84ceJqz/P+zPO823dsLOjf60qr6JL5e9MA8Of/AtqItrXEqCtkAAAAAElFTkSuQmCC">',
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
  
/*!
 * @license
 * TradingView Lightweight Charts™ v4.2.3
 * Copyright (c) 2025 TradingView, Inc.
 * Licensed under Apache License 2.0 https://www.apache.org/licenses/LICENSE-2.0
 */
!function(){"use strict";const t={upColor:"#26a69a",downColor:"#ef5350",wickVisible:!0,borderVisible:!0,borderColor:"#378658",borderUpColor:"#26a69a",borderDownColor:"#ef5350",wickColor:"#737375",wickUpColor:"#26a69a",wickDownColor:"#ef5350"},i={upColor:"#26a69a",downColor:"#ef5350",openVisible:!0,thinBars:!0},n={color:"#2196f3",lineStyle:0,lineWidth:3,lineType:0,lineVisible:!0,crosshairMarkerVisible:!0,crosshairMarkerRadius:4,crosshairMarkerBorderColor:"",crosshairMarkerBorderWidth:2,crosshairMarkerBackgroundColor:"",lastPriceAnimation:0,pointMarkersVisible:!1},s={topColor:"rgba( 46, 220, 135, 0.4)",bottomColor:"rgba( 40, 221, 100, 0)",invertFilledArea:!1,lineColor:"#33D778",lineStyle:0,lineWidth:3,lineType:0,lineVisible:!0,crosshairMarkerVisible:!0,crosshairMarkerRadius:4,crosshairMarkerBorderColor:"",crosshairMarkerBorderWidth:2,crosshairMarkerBackgroundColor:"",lastPriceAnimation:0,pointMarkersVisible:!1},e={baseValue:{type:"price",price:0},topFillColor1:"rgba(38, 166, 154, 0.28)",topFillColor2:"rgba(38, 166, 154, 0.05)",topLineColor:"rgba(38, 166, 154, 1)",bottomFillColor1:"rgba(239, 83, 80, 0.05)",bottomFillColor2:"rgba(239, 83, 80, 0.28)",bottomLineColor:"rgba(239, 83, 80, 1)",lineWidth:3,lineStyle:0,lineType:0,lineVisible:!0,crosshairMarkerVisible:!0,crosshairMarkerRadius:4,crosshairMarkerBorderColor:"",crosshairMarkerBorderWidth:2,crosshairMarkerBackgroundColor:"",lastPriceAnimation:0,pointMarkersVisible:!1},r={color:"#26a69a",base:0},h={color:"#2196f3"},l={title:"",visible:!0,lastValueVisible:!0,priceLineVisible:!0,priceLineSource:0,priceLineWidth:1,priceLineColor:"",priceLineStyle:2,baseLineVisible:!0,baseLineWidth:1,baseLineColor:"#B2B5BE",baseLineStyle:0,priceFormat:{type:"price",precision:2,minMove:.01}};var a,o;function _(t,i){const n={0:[],1:[t.lineWidth,t.lineWidth],2:[2*t.lineWidth,2*t.lineWidth],3:[6*t.lineWidth,6*t.lineWidth],4:[t.lineWidth,4*t.lineWidth]}[i];t.setLineDash(n)}function u(t,i,n,s){t.beginPath();const e=t.lineWidth%2?.5:0;t.moveTo(n,i+e),t.lineTo(s,i+e),t.stroke()}function c(t,i){if(!t)throw new Error("Assertion failed"+(i?": "+i:""))}function d(t){if(void 0===t)throw new Error("Value is undefined");return t}function f(t){if(null===t)throw new Error("Value is null");return t}function v(t){return f(d(t))}!function(t){t[t.Simple=0]="Simple",t[t.WithSteps=1]="WithSteps",t[t.Curved=2]="Curved"}(a||(a={})),function(t){t[t.Solid=0]="Solid",t[t.Dotted=1]="Dotted",t[t.Dashed=2]="Dashed",t[t.LargeDashed=3]="LargeDashed",t[t.SparseDotted=4]="SparseDotted"}(o||(o={}));const p={khaki:"#f0e68c",azure:"#f0ffff",aliceblue:"#f0f8ff",ghostwhite:"#f8f8ff",gold:"#ffd700",goldenrod:"#daa520",gainsboro:"#dcdcdc",gray:"#808080",green:"#008000",honeydew:"#f0fff0",floralwhite:"#fffaf0",lightblue:"#add8e6",lightcoral:"#f08080",lemonchiffon:"#fffacd",hotpink:"#ff69b4",lightyellow:"#ffffe0",greenyellow:"#adff2f",lightgoldenrodyellow:"#fafad2",limegreen:"#32cd32",linen:"#faf0e6",lightcyan:"#e0ffff",magenta:"#f0f",maroon:"#800000",olive:"#808000",orange:"#ffa500",oldlace:"#fdf5e6",mediumblue:"#0000cd",transparent:"#0000",lime:"#0f0",lightpink:"#ffb6c1",mistyrose:"#ffe4e1",moccasin:"#ffe4b5",midnightblue:"#191970",orchid:"#da70d6",mediumorchid:"#ba55d3",mediumturquoise:"#48d1cc",orangered:"#ff4500",royalblue:"#4169e1",powderblue:"#b0e0e6",red:"#f00",coral:"#ff7f50",turquoise:"#40e0d0",white:"#fff",whitesmoke:"#f5f5f5",wheat:"#f5deb3",teal:"#008080",steelblue:"#4682b4",bisque:"#ffe4c4",aquamarine:"#7fffd4",aqua:"#0ff",sienna:"#a0522d",silver:"#c0c0c0",springgreen:"#00ff7f",antiquewhite:"#faebd7",burlywood:"#deb887",brown:"#a52a2a",beige:"#f5f5dc",chocolate:"#d2691e",chartreuse:"#7fff00",cornflowerblue:"#6495ed",cornsilk:"#fff8dc",crimson:"#dc143c",cadetblue:"#5f9ea0",tomato:"#ff6347",fuchsia:"#f0f",blue:"#00f",salmon:"#fa8072",blanchedalmond:"#ffebcd",slateblue:"#6a5acd",slategray:"#708090",thistle:"#d8bfd8",tan:"#d2b48c",cyan:"#0ff",darkblue:"#00008b",darkcyan:"#008b8b",darkgoldenrod:"#b8860b",darkgray:"#a9a9a9",blueviolet:"#8a2be2",black:"#000",darkmagenta:"#8b008b",darkslateblue:"#483d8b",darkkhaki:"#bdb76b",darkorchid:"#9932cc",darkorange:"#ff8c00",darkgreen:"#006400",darkred:"#8b0000",dodgerblue:"#1e90ff",darkslategray:"#2f4f4f",dimgray:"#696969",deepskyblue:"#00bfff",firebrick:"#b22222",forestgreen:"#228b22",indigo:"#4b0082",ivory:"#fffff0",lavenderblush:"#fff0f5",feldspar:"#d19275",indianred:"#cd5c5c",lightgreen:"#90ee90",lightgrey:"#d3d3d3",lightskyblue:"#87cefa",lightslategray:"#789",lightslateblue:"#8470ff",snow:"#fffafa",lightseagreen:"#20b2aa",lightsalmon:"#ffa07a",darksalmon:"#e9967a",darkviolet:"#9400d3",mediumpurple:"#9370d8",mediumaquamarine:"#66cdaa",skyblue:"#87ceeb",lavender:"#e6e6fa",lightsteelblue:"#b0c4de",mediumvioletred:"#c71585",mintcream:"#f5fffa",navajowhite:"#ffdead",navy:"#000080",olivedrab:"#6b8e23",palevioletred:"#d87093",violetred:"#d02090",yellow:"#ff0",yellowgreen:"#9acd32",lawngreen:"#7cfc00",pink:"#ffc0cb",paleturquoise:"#afeeee",palegoldenrod:"#eee8aa",darkolivegreen:"#556b2f",darkseagreen:"#8fbc8f",darkturquoise:"#00ced1",peachpuff:"#ffdab9",deeppink:"#ff1493",violet:"#ee82ee",palegreen:"#98fb98",mediumseagreen:"#3cb371",peru:"#cd853f",saddlebrown:"#8b4513",sandybrown:"#f4a460",rosybrown:"#bc8f8f",purple:"#800080",seagreen:"#2e8b57",seashell:"#fff5ee",papayawhip:"#ffefd5",mediumslateblue:"#7b68ee",plum:"#dda0dd",mediumspringgreen:"#00fa9a"};function m(t){return t<0?0:t>255?255:Math.round(t)||0}function b(t){return t<=0||t>1?Math.min(Math.max(t,0),1):Math.round(1e4*t)/1e4}const w=/^#([0-9a-f])([0-9a-f])([0-9a-f])([0-9a-f])?$/i,g=/^#([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})([0-9a-f]{2})?$/i,M=/^rgb\(\s*(-?\d{1,10})\s*,\s*(-?\d{1,10})\s*,\s*(-?\d{1,10})\s*\)$/,x=/^rgba\(\s*(-?\d{1,10})\s*,\s*(-?\d{1,10})\s*,\s*(-?\d{1,10})\s*,\s*(-?\d*\.?\d+)\s*\)$/;function S(t){(t=t.toLowerCase())in p&&(t=p[t]);{const i=x.exec(t)||M.exec(t);if(i)return[m(parseInt(i[1],10)),m(parseInt(i[2],10)),m(parseInt(i[3],10)),b(i.length<5?1:parseFloat(i[4]))]}{const i=g.exec(t);if(i)return[m(parseInt(i[1],16)),m(parseInt(i[2],16)),m(parseInt(i[3],16)),1]}{const i=w.exec(t);if(i)return[m(17*parseInt(i[1],16)),m(17*parseInt(i[2],16)),m(17*parseInt(i[3],16)),1]}throw new Error(`Cannot parse color: ${t}`)}function k(t){return.199*t[0]+.687*t[1]+.114*t[2]}function y(t){const i=S(t);return{t:`rgb(${i[0]}, ${i[1]}, ${i[2]})`,i:k(i)>160?"black":"white"}}class C{constructor(){this.h=[]}l(t,i,n){const s={o:t,_:i,u:!0===n};this.h.push(s)}v(t){const i=this.h.findIndex((i=>t===i.o));i>-1&&this.h.splice(i,1)}p(t){this.h=this.h.filter((i=>i._!==t))}m(t,i,n){const s=[...this.h];this.h=this.h.filter((t=>!t.u)),s.forEach((s=>s.o(t,i,n)))}M(){return this.h.length>0}S(){this.h=[]}}function T(t,...i){for(const n of i)for(const i in n)void 0!==n[i]&&Object.prototype.hasOwnProperty.call(n,i)&&!["__proto__","constructor","prototype"].includes(i)&&("object"!=typeof n[i]||void 0===t[i]||Array.isArray(n[i])?t[i]=n[i]:T(t[i],n[i]));return t}function P(t){return"number"==typeof t&&isFinite(t)}function R(t){return"number"==typeof t&&t%1==0}function D(t){return"string"==typeof t}function O(t){return"boolean"==typeof t}function B(t){const i=t;if(!i||"object"!=typeof i)return i;let n,s,e;for(s in n=Array.isArray(i)?[]:{},i)i.hasOwnProperty(s)&&(e=i[s],n[s]=e&&"object"==typeof e?B(e):e);return n}function V(t){return null!==t}function A(t){return null===t?void 0:t}const z="-apple-system, BlinkMacSystemFont, 'Trebuchet MS', Roboto, Ubuntu, sans-serif";function E(t,i,n){return void 0===i&&(i=z),`${n=void 0!==n?`${n} `:""}${t}px ${i}`}class I{constructor(t){this.k={C:1,T:5,P:NaN,R:"",D:"",O:"",B:"",V:0,A:0,I:0,L:0,N:0},this.F=t}W(){const t=this.k,i=this.j(),n=this.H();return t.P===i&&t.D===n||(t.P=i,t.D=n,t.R=E(i,n),t.L=2.5/12*i,t.V=t.L,t.A=i/12*t.T,t.I=i/12*t.T,t.N=0),t.O=this.$(),t.B=this.U(),this.k}$(){return this.F.W().layout.textColor}U(){return this.F.q()}j(){return this.F.W().layout.fontSize}H(){return this.F.W().layout.fontFamily}}class L{constructor(){this.Y=[]}Z(t){this.Y=t}X(t,i,n){this.Y.forEach((s=>{s.X(t,i,n)}))}}class N{X(t,i,n){t.useBitmapCoordinateSpace((t=>this.K(t,i,n)))}}class F extends N{constructor(){super(...arguments),this.G=null}J(t){this.G=t}K({context:t,horizontalPixelRatio:i,verticalPixelRatio:n}){if(null===this.G||null===this.G.tt)return;const s=this.G.tt,e=this.G,r=Math.max(1,Math.floor(i))%2/2,h=h=>{t.beginPath();for(let l=s.to-1;l>=s.from;--l){const s=e.it[l],a=Math.round(s.nt*i)+r,o=s.st*n,_=h*n+r;t.moveTo(a,o),t.arc(a,o,_,0,2*Math.PI)}t.fill()};e.et>0&&(t.fillStyle=e.rt,h(e.ht+e.et)),t.fillStyle=e.lt,h(e.ht)}}function W(){return{it:[{nt:0,st:0,ot:0,_t:0}],lt:"",rt:"",ht:0,et:0,tt:null}}const j={from:0,to:1};class H{constructor(t,i){this.ut=new L,this.ct=[],this.dt=[],this.ft=!0,this.F=t,this.vt=i,this.ut.Z(this.ct)}bt(t){const i=this.F.wt();i.length!==this.ct.length&&(this.dt=i.map(W),this.ct=this.dt.map((t=>{const i=new F;return i.J(t),i})),this.ut.Z(this.ct)),this.ft=!0}gt(){return this.ft&&(this.Mt(),this.ft=!1),this.ut}Mt(){const t=2===this.vt.W().mode,i=this.F.wt(),n=this.vt.xt(),s=this.F.St();i.forEach(((i,e)=>{var r;const h=this.dt[e],l=i.kt(n);if(t||null===l||!i.yt())return void(h.tt=null);const a=f(i.Ct());h.lt=l.Tt,h.ht=l.ht,h.et=l.Pt,h.it[0]._t=l._t,h.it[0].st=i.Dt().Rt(l._t,a.Ot),h.rt=null!==(r=l.Bt)&&void 0!==r?r:this.F.Vt(h.it[0].st/i.Dt().At()),h.it[0].ot=n,h.it[0].nt=s.zt(n),h.tt=j}))}}class $ extends N{constructor(t){super(),this.Et=t}K({context:t,bitmapSize:i,horizontalPixelRatio:n,verticalPixelRatio:s}){if(null===this.Et)return;const e=this.Et.It.yt,r=this.Et.Lt.yt;if(!e&&!r)return;const h=Math.round(this.Et.nt*n),l=Math.round(this.Et.st*s);t.lineCap="butt",e&&h>=0&&(t.lineWidth=Math.floor(this.Et.It.et*n),t.strokeStyle=this.Et.It.O,t.fillStyle=this.Et.It.O,_(t,this.Et.It.Nt),function(t,i,n,s){t.beginPath();const e=t.lineWidth%2?.5:0;t.moveTo(i+e,n),t.lineTo(i+e,s),t.stroke()}(t,h,0,i.height)),r&&l>=0&&(t.lineWidth=Math.floor(this.Et.Lt.et*s),t.strokeStyle=this.Et.Lt.O,t.fillStyle=this.Et.Lt.O,_(t,this.Et.Lt.Nt),u(t,l,0,i.width))}}class U{constructor(t){this.ft=!0,this.Ft={It:{et:1,Nt:0,O:"",yt:!1},Lt:{et:1,Nt:0,O:"",yt:!1},nt:0,st:0},this.Wt=new $(this.Ft),this.jt=t}bt(){this.ft=!0}gt(){return this.ft&&(this.Mt(),this.ft=!1),this.Wt}Mt(){const t=this.jt.yt(),i=f(this.jt.Ht()),n=i.$t().W().crosshair,s=this.Ft;if(2===n.mode)return s.Lt.yt=!1,void(s.It.yt=!1);s.Lt.yt=t&&this.jt.Ut(i),s.It.yt=t&&this.jt.qt(),s.Lt.et=n.horzLine.width,s.Lt.Nt=n.horzLine.style,s.Lt.O=n.horzLine.color,s.It.et=n.vertLine.width,s.It.Nt=n.vertLine.style,s.It.O=n.vertLine.color,s.nt=this.jt.Yt(),s.st=this.jt.Zt()}}function q(t,i,n,s,e,r){t.fillRect(i+r,n,s-2*r,r),t.fillRect(i+r,n+e-r,s-2*r,r),t.fillRect(i,n,r,e),t.fillRect(i+s-r,n,r,e)}function Y(t,i,n,s,e,r){t.save(),t.globalCompositeOperation="copy",t.fillStyle=r,t.fillRect(i,n,s,e),t.restore()}function Z(t,i,n,s,e,r){t.beginPath(),t.roundRect?t.roundRect(i,n,s,e,r):(t.lineTo(i+s-r[1],n),0!==r[1]&&t.arcTo(i+s,n,i+s,n+r[1],r[1]),t.lineTo(i+s,n+e-r[2]),0!==r[2]&&t.arcTo(i+s,n+e,i+s-r[2],n+e,r[2]),t.lineTo(i+r[3],n+e),0!==r[3]&&t.arcTo(i,n+e,i,n+e-r[3],r[3]),t.lineTo(i,n+r[0]),0!==r[0]&&t.arcTo(i,n,i+r[0],n,r[0]))}function X(t,i,n,s,e,r,h=0,l=[0,0,0,0],a=""){if(t.save(),!h||!a||a===r)return Z(t,i,n,s,e,l),t.fillStyle=r,t.fill(),void t.restore();const o=h/2;var _;Z(t,i+o,n+o,s-h,e-h,(_=-o,l.map((t=>0===t?t:t+_)))),"transparent"!==r&&(t.fillStyle=r,t.fill()),"transparent"!==a&&(t.lineWidth=h,t.strokeStyle=a,t.closePath(),t.stroke()),t.restore()}function K(t,i,n,s,e,r,h){t.save(),t.globalCompositeOperation="copy";const l=t.createLinearGradient(0,0,0,e);l.addColorStop(0,r),l.addColorStop(1,h),t.fillStyle=l,t.fillRect(i,n,s,e),t.restore()}class G{constructor(t,i){this.J(t,i)}J(t,i){this.Et=t,this.Xt=i}At(t,i){return this.Et.yt?t.P+t.L+t.V:0}X(t,i,n,s){if(!this.Et.yt||0===this.Et.Kt.length)return;const e=this.Et.O,r=this.Xt.t,h=t.useBitmapCoordinateSpace((t=>{const h=t.context;h.font=i.R;const l=this.Gt(t,i,n,s),a=l.Jt;return l.Qt?X(h,a.ti,a.ii,a.ni,a.si,r,a.ei,[a.ht,0,0,a.ht],r):X(h,a.ri,a.ii,a.ni,a.si,r,a.ei,[0,a.ht,a.ht,0],r),this.Et.hi&&(h.fillStyle=e,h.fillRect(a.ri,a.li,a.ai-a.ri,a.oi)),this.Et._i&&(h.fillStyle=i.B,h.fillRect(l.Qt?a.ui-a.ei:0,a.ii,a.ei,a.ci-a.ii)),l}));t.useMediaCoordinateSpace((({context:t})=>{const n=h.di;t.font=i.R,t.textAlign=h.Qt?"right":"left",t.textBaseline="middle",t.fillStyle=e,t.fillText(this.Et.Kt,n.fi,(n.ii+n.ci)/2+n.pi)}))}Gt(t,i,n,s){var e;const{context:r,bitmapSize:h,mediaSize:l,horizontalPixelRatio:a,verticalPixelRatio:o}=t,_=this.Et.hi||!this.Et.mi?i.T:0,u=this.Et.bi?i.C:0,c=i.L+this.Xt.wi,d=i.V+this.Xt.gi,f=i.A,v=i.I,p=this.Et.Kt,m=i.P,b=n.Mi(r,p),w=Math.ceil(n.xi(r,p)),g=m+c+d,M=i.C+f+v+w+_,x=Math.max(1,Math.floor(o));let S=Math.round(g*o);S%2!=x%2&&(S+=1);const k=u>0?Math.max(1,Math.floor(u*a)):0,y=Math.round(M*a),C=Math.round(_*a),T=null!==(e=this.Xt.Si)&&void 0!==e?e:this.Xt.ki,P=Math.round(T*o)-Math.floor(.5*o),R=Math.floor(P+x/2-S/2),D=R+S,O="right"===s,B=O?l.width-u:u,V=O?h.width-k:k;let A,z,E;return O?(A=V-y,z=V-C,E=B-_-f-u):(A=V+y,z=V+C,E=B+_+f),{Qt:O,Jt:{ii:R,li:P,ci:D,ni:y,si:S,ht:2*a,ei:k,ti:A,ri:V,ai:z,oi:x,ui:h.width},di:{ii:R/o,ci:D/o,fi:E,pi:b}}}}class J{constructor(t){this.yi={ki:0,t:"#000",gi:0,wi:0},this.Ci={Kt:"",yt:!1,hi:!0,mi:!1,Bt:"",O:"#FFF",_i:!1,bi:!1},this.Ti={Kt:"",yt:!1,hi:!1,mi:!0,Bt:"",O:"#FFF",_i:!0,bi:!0},this.ft=!0,this.Pi=new(t||G)(this.Ci,this.yi),this.Ri=new(t||G)(this.Ti,this.yi)}Kt(){return this.Di(),this.Ci.Kt}ki(){return this.Di(),this.yi.ki}bt(){this.ft=!0}At(t,i=!1){return Math.max(this.Pi.At(t,i),this.Ri.At(t,i))}Oi(){return this.yi.Si||0}Bi(t){this.yi.Si=t}Vi(){return this.Di(),this.Ci.yt||this.Ti.yt}Ai(){return this.Di(),this.Ci.yt}gt(t){return this.Di(),this.Ci.hi=this.Ci.hi&&t.W().ticksVisible,this.Ti.hi=this.Ti.hi&&t.W().ticksVisible,this.Pi.J(this.Ci,this.yi),this.Ri.J(this.Ti,this.yi),this.Pi}zi(){return this.Di(),this.Pi.J(this.Ci,this.yi),this.Ri.J(this.Ti,this.yi),this.Ri}Di(){this.ft&&(this.Ci.hi=!0,this.Ti.hi=!1,this.Ei(this.Ci,this.Ti,this.yi))}}class Q extends J{constructor(t,i,n){super(),this.jt=t,this.Ii=i,this.Li=n}Ei(t,i,n){if(t.yt=!1,2===this.jt.W().mode)return;const s=this.jt.W().horzLine;if(!s.labelVisible)return;const e=this.Ii.Ct();if(!this.jt.yt()||this.Ii.Ni()||null===e)return;const r=y(s.labelBackgroundColor);n.t=r.t,t.O=r.i;const h=2/12*this.Ii.P();n.wi=h,n.gi=h;const l=this.Li(this.Ii);n.ki=l.ki,t.Kt=this.Ii.Fi(l._t,e),t.yt=!0}}const tt=/[1-9]/g;class it{constructor(){this.Et=null}J(t){this.Et=t}X(t,i){if(null===this.Et||!1===this.Et.yt||0===this.Et.Kt.length)return;const n=t.useMediaCoordinateSpace((({context:t})=>(t.font=i.R,Math.round(i.Wi.xi(t,f(this.Et).Kt,tt)))));if(n<=0)return;const s=i.ji,e=n+2*s,r=e/2,h=this.Et.Hi;let l=this.Et.ki,a=Math.floor(l-r)+.5;a<0?(l+=Math.abs(0-a),a=Math.floor(l-r)+.5):a+e>h&&(l-=Math.abs(h-(a+e)),a=Math.floor(l-r)+.5);const o=a+e,_=Math.ceil(0+i.C+i.T+i.L+i.P+i.V);t.useBitmapCoordinateSpace((({context:t,horizontalPixelRatio:n,verticalPixelRatio:s})=>{const e=f(this.Et);t.fillStyle=e.t;const r=Math.round(a*n),h=Math.round(0*s),l=Math.round(o*n),u=Math.round(_*s),c=Math.round(2*n);if(t.beginPath(),t.moveTo(r,h),t.lineTo(r,u-c),t.arcTo(r,u,r+c,u,c),t.lineTo(l-c,u),t.arcTo(l,u,l,u-c,c),t.lineTo(l,h),t.fill(),e.hi){const r=Math.round(e.ki*n),l=h,a=Math.round((l+i.T)*s);t.fillStyle=e.O;const o=Math.max(1,Math.floor(n)),_=Math.floor(.5*n);t.fillRect(r-_,l,o,a-l)}})),t.useMediaCoordinateSpace((({context:t})=>{const n=f(this.Et),e=0+i.C+i.T+i.L+i.P/2;t.font=i.R,t.textAlign="left",t.textBaseline="middle",t.fillStyle=n.O;const r=i.Wi.Mi(t,"Apr0");t.translate(a+s,e+r),t.fillText(n.Kt,0,0)}))}}class nt{constructor(t,i,n){this.ft=!0,this.Wt=new it,this.Ft={yt:!1,t:"#4c525e",O:"white",Kt:"",Hi:0,ki:NaN,hi:!0},this.vt=t,this.$i=i,this.Li=n}bt(){this.ft=!0}gt(){return this.ft&&(this.Mt(),this.ft=!1),this.Wt.J(this.Ft),this.Wt}Mt(){const t=this.Ft;if(t.yt=!1,2===this.vt.W().mode)return;const i=this.vt.W().vertLine;if(!i.labelVisible)return;const n=this.$i.St();if(n.Ni())return;t.Hi=n.Hi();const s=this.Li();if(null===s)return;t.ki=s.ki;const e=n.Ui(this.vt.xt());t.Kt=n.qi(f(e)),t.yt=!0;const r=y(i.labelBackgroundColor);t.t=r.t,t.O=r.i,t.hi=n.W().ticksVisible}}class st{constructor(){this.Yi=null,this.Zi=0}Xi(){return this.Zi}Ki(t){this.Zi=t}Dt(){return this.Yi}Gi(t){this.Yi=t}Ji(t){return[]}Qi(){return[]}yt(){return!0}}var et;!function(t){t[t.Normal=0]="Normal",t[t.Magnet=1]="Magnet",t[t.Hidden=2]="Hidden"}(et||(et={}));class rt extends st{constructor(t,i){super(),this.tn=null,this.nn=NaN,this.sn=0,this.en=!0,this.rn=new Map,this.hn=!1,this.ln=NaN,this.an=NaN,this._n=NaN,this.un=NaN,this.$i=t,this.cn=i,this.dn=new H(t,this);this.fn=((t,i)=>n=>{const s=i(),e=t();if(n===f(this.tn).vn())return{_t:e,ki:s};{const t=f(n.Ct());return{_t:n.pn(s,t),ki:s}}})((()=>this.nn),(()=>this.an));const n=((t,i)=>()=>{const n=this.$i.St().mn(t()),s=i();return n&&Number.isFinite(s)?{ot:n,ki:s}:null})((()=>this.sn),(()=>this.Yt()));this.bn=new nt(this,t,n),this.wn=new U(this)}W(){return this.cn}gn(t,i){this._n=t,this.un=i}Mn(){this._n=NaN,this.un=NaN}xn(){return this._n}Sn(){return this.un}kn(t,i,n){this.hn||(this.hn=!0),this.en=!0,this.yn(t,i,n)}xt(){return this.sn}Yt(){return this.ln}Zt(){return this.an}yt(){return this.en}Cn(){this.en=!1,this.Tn(),this.nn=NaN,this.ln=NaN,this.an=NaN,this.tn=null,this.Mn()}Pn(t){return null!==this.tn?[this.wn,this.dn]:[]}Ut(t){return t===this.tn&&this.cn.horzLine.visible}qt(){return this.cn.vertLine.visible}Rn(t,i){this.en&&this.tn===t||this.rn.clear();const n=[];return this.tn===t&&n.push(this.Dn(this.rn,i,this.fn)),n}Qi(){return this.en?[this.bn]:[]}Ht(){return this.tn}On(){this.wn.bt(),this.rn.forEach((t=>t.bt())),this.bn.bt(),this.dn.bt()}Bn(t){return t&&!t.vn().Ni()?t.vn():null}yn(t,i,n){this.Vn(t,i,n)&&this.On()}Vn(t,i,n){const s=this.ln,e=this.an,r=this.nn,h=this.sn,l=this.tn,a=this.Bn(n);this.sn=t,this.ln=isNaN(t)?NaN:this.$i.St().zt(t),this.tn=n;const o=null!==a?a.Ct():null;return null!==a&&null!==o?(this.nn=i,this.an=a.Rt(i,o)):(this.nn=NaN,this.an=NaN),s!==this.ln||e!==this.an||h!==this.sn||r!==this.nn||l!==this.tn}Tn(){const t=this.$i.wt().map((t=>t.zn().An())).filter(V),i=0===t.length?null:Math.max(...t);this.sn=null!==i?i:NaN}Dn(t,i,n){let s=t.get(i);return void 0===s&&(s=new Q(this,i,n),t.set(i,s)),s}}function ht(t){return"left"===t||"right"===t}class lt{constructor(t){this.En=new Map,this.In=[],this.Ln=t}Nn(t,i){const n=function(t,i){return void 0===t?i:{Fn:Math.max(t.Fn,i.Fn),Wn:t.Wn||i.Wn}}(this.En.get(t),i);this.En.set(t,n)}jn(){return this.Ln}Hn(t){const i=this.En.get(t);return void 0===i?{Fn:this.Ln}:{Fn:Math.max(this.Ln,i.Fn),Wn:i.Wn}}$n(){this.Un(),this.In=[{qn:0}]}Yn(t){this.Un(),this.In=[{qn:1,Ot:t}]}Zn(t){this.Xn(),this.In.push({qn:5,Ot:t})}Un(){this.Xn(),this.In.push({qn:6})}Kn(){this.Un(),this.In=[{qn:4}]}Gn(t){this.Un(),this.In.push({qn:2,Ot:t})}Jn(t){this.Un(),this.In.push({qn:3,Ot:t})}Qn(){return this.In}ts(t){for(const i of t.In)this.ns(i);this.Ln=Math.max(this.Ln,t.Ln),t.En.forEach(((t,i)=>{this.Nn(i,t)}))}static ss(){return new lt(2)}static es(){return new lt(3)}ns(t){switch(t.qn){case 0:this.$n();break;case 1:this.Yn(t.Ot);break;case 2:this.Gn(t.Ot);break;case 3:this.Jn(t.Ot);break;case 4:this.Kn();break;case 5:this.Zn(t.Ot);break;case 6:this.Xn()}}Xn(){const t=this.In.findIndex((t=>5===t.qn));-1!==t&&this.In.splice(t,1)}}const at=".";function ot(t,i){if(!P(t))return"n/a";if(!R(i))throw new TypeError("invalid length");if(i<0||i>16)throw new TypeError("invalid length");if(0===i)return t.toString();return("0000000000000000"+t.toString()).slice(-i)}class _t{constructor(t,i){if(i||(i=1),P(t)&&R(t)||(t=100),t<0)throw new TypeError("invalid base");this.Ii=t,this.rs=i,this.hs()}format(t){const i=t<0?"−":"";return t=Math.abs(t),i+this.ls(t)}hs(){if(this._s=0,this.Ii>0&&this.rs>0){let t=this.Ii;for(;t>1;)t/=10,this._s++}}ls(t){const i=this.Ii/this.rs;let n=Math.floor(t),s="";const e=void 0!==this._s?this._s:NaN;if(i>1){let r=+(Math.round(t*i)-n*i).toFixed(this._s);r>=i&&(r-=i,n+=1),s=at+ot(+r.toFixed(this._s)*this.rs,e)}else n=Math.round(n*i)/i,e>0&&(s=at+ot(0,e));return n.toFixed(0)+s}}class ut extends _t{constructor(t=100){super(t)}format(t){return`${super.format(t)}%`}}class ct{constructor(t){this.us=t}format(t){let i="";return t<0&&(i="-",t=-t),t<995?i+this.cs(t):t<999995?i+this.cs(t/1e3)+"K":t<999999995?(t=1e3*Math.round(t/1e3),i+this.cs(t/1e6)+"M"):(t=1e6*Math.round(t/1e6),i+this.cs(t/1e9)+"B")}cs(t){let i;const n=Math.pow(10,this.us);return i=(t=Math.round(t*n)/n)>=1e-15&&t<1?t.toFixed(this.us).replace(/\.?0+$/,""):String(t),i.replace(/(\.[1-9]*)0+$/,((t,i)=>i))}}function dt(t,i,n,s,e,r,h){if(0===i.length||s.from>=i.length||s.to<=0)return;const{context:l,horizontalPixelRatio:a,verticalPixelRatio:o}=t,_=i[s.from];let u=r(t,_),c=_;if(s.to-s.from<2){const i=e/2;l.beginPath();const n={nt:_.nt-i,st:_.st},s={nt:_.nt+i,st:_.st};l.moveTo(n.nt*a,n.st*o),l.lineTo(s.nt*a,s.st*o),h(t,u,n,s)}else{const e=(i,n)=>{h(t,u,c,n),l.beginPath(),u=i,c=n};let d=c;l.beginPath(),l.moveTo(_.nt*a,_.st*o);for(let h=s.from+1;h<s.to;++h){d=i[h];const s=r(t,d);switch(n){case 0:l.lineTo(d.nt*a,d.st*o);break;case 1:l.lineTo(d.nt*a,i[h-1].st*o),s!==u&&(e(s,d),l.lineTo(d.nt*a,i[h-1].st*o)),l.lineTo(d.nt*a,d.st*o);break;case 2:{const[t,n]=mt(i,h-1,h);l.bezierCurveTo(t.nt*a,t.st*o,n.nt*a,n.st*o,d.nt*a,d.st*o);break}}1!==n&&s!==u&&(e(s,d),l.moveTo(d.nt*a,d.st*o))}(c!==d||c===d&&1===n)&&h(t,u,c,d)}}const ft=6;function vt(t,i){return{nt:t.nt-i.nt,st:t.st-i.st}}function pt(t,i){return{nt:t.nt/i,st:t.st/i}}function mt(t,i,n){const s=Math.max(0,i-1),e=Math.min(t.length-1,n+1);var r,h;return[(r=t[i],h=pt(vt(t[n],t[s]),ft),{nt:r.nt+h.nt,st:r.st+h.st}),vt(t[n],pt(vt(t[e],t[i]),ft))]}function bt(t,i,n,s,e){const{context:r,horizontalPixelRatio:h,verticalPixelRatio:l}=i;r.lineTo(e.nt*h,t*l),r.lineTo(s.nt*h,t*l),r.closePath(),r.fillStyle=n,r.fill()}class wt extends N{constructor(){super(...arguments),this.G=null}J(t){this.G=t}K(t){var i;if(null===this.G)return;const{it:n,tt:s,ds:e,et:r,Nt:h,fs:l}=this.G,a=null!==(i=this.G.vs)&&void 0!==i?i:this.G.ps?0:t.mediaSize.height;if(null===s)return;const o=t.context;o.lineCap="butt",o.lineJoin="round",o.lineWidth=r,_(o,h),o.lineWidth=1,dt(t,n,l,s,e,this.bs.bind(this),bt.bind(null,a))}}function gt(t,i,n){return Math.min(Math.max(t,i),n)}function Mt(t,i,n){return i-t<=n}function xt(t){const i=Math.ceil(t);return i%2==0?i-1:i}class St{ws(t,i){const n=this.gs,{Ms:s,xs:e,Ss:r,ks:h,ys:l,vs:a}=i;if(void 0===this.Cs||void 0===n||n.Ms!==s||n.xs!==e||n.Ss!==r||n.ks!==h||n.vs!==a||n.ys!==l){const n=t.context.createLinearGradient(0,0,0,l);if(n.addColorStop(0,s),null!=a){const i=gt(a*t.verticalPixelRatio/l,0,1);n.addColorStop(i,e),n.addColorStop(i,r)}n.addColorStop(1,h),this.Cs=n,this.gs=i}return this.Cs}}class kt extends wt{constructor(){super(...arguments),this.Ts=new St}bs(t,i){return this.Ts.ws(t,{Ms:i.Ps,xs:"",Ss:"",ks:i.Rs,ys:t.bitmapSize.height})}}function yt(t,i){const n=t.context;n.strokeStyle=i,n.stroke()}class Ct extends N{constructor(){super(...arguments),this.G=null}J(t){this.G=t}K(t){if(null===this.G)return;const{it:i,tt:n,ds:s,fs:e,et:r,Nt:h,Ds:l}=this.G;if(null===n)return;const a=t.context;a.lineCap="butt",a.lineWidth=r*t.verticalPixelRatio,_(a,h),a.lineJoin="round";const o=this.Os.bind(this);void 0!==e&&dt(t,i,e,n,s,o,yt),l&&function(t,i,n,s,e){const{horizontalPixelRatio:r,verticalPixelRatio:h,context:l}=t;let a=null;const o=Math.max(1,Math.floor(r))%2/2,_=n*h+o;for(let n=s.to-1;n>=s.from;--n){const s=i[n];if(s){const i=e(t,s);i!==a&&(l.beginPath(),null!==a&&l.fill(),l.fillStyle=i,a=i);const n=Math.round(s.nt*r)+o,u=s.st*h;l.moveTo(n,u),l.arc(n,u,_,0,2*Math.PI)}}l.fill()}(t,i,l,n,o)}}class Tt extends Ct{Os(t,i){return i.lt}}function Pt(t,i,n,s,e=0,r=i.length){let h=r-e;for(;0<h;){const r=h>>1,l=e+r;s(i[l],n)===t?(e=l+1,h-=r+1):h=r}return e}const Rt=Pt.bind(null,!0),Dt=Pt.bind(null,!1);function Ot(t,i){return t.ot<i}function Bt(t,i){return i<t.ot}function Vt(t,i,n){const s=i.Bs(),e=i.ui(),r=Rt(t,s,Ot),h=Dt(t,e,Bt);if(!n)return{from:r,to:h};let l=r,a=h;return r>0&&r<t.length&&t[r].ot>=s&&(l=r-1),h>0&&h<t.length&&t[h-1].ot<=e&&(a=h+1),{from:l,to:a}}class At{constructor(t,i,n){this.Vs=!0,this.As=!0,this.zs=!0,this.Es=[],this.Is=null,this.Ls=t,this.Ns=i,this.Fs=n}bt(t){this.Vs=!0,"data"===t&&(this.As=!0),"options"===t&&(this.zs=!0)}gt(){return this.Ls.yt()?(this.Ws(),null===this.Is?null:this.js):null}Hs(){this.Es=this.Es.map((t=>Object.assign(Object.assign({},t),this.Ls.Us().$s(t.ot))))}qs(){this.Is=null}Ws(){this.As&&(this.Ys(),this.As=!1),this.zs&&(this.Hs(),this.zs=!1),this.Vs&&(this.Zs(),this.Vs=!1)}Zs(){const t=this.Ls.Dt(),i=this.Ns.St();if(this.qs(),i.Ni()||t.Ni())return;const n=i.Xs();if(null===n)return;if(0===this.Ls.zn().Ks())return;const s=this.Ls.Ct();null!==s&&(this.Is=Vt(this.Es,n,this.Fs),this.Gs(t,i,s.Ot),this.Js())}}class zt extends At{constructor(t,i){super(t,i,!0)}Gs(t,i,n){i.Qs(this.Es,A(this.Is)),t.te(this.Es,n,A(this.Is))}ie(t,i){return{ot:t,_t:i,nt:NaN,st:NaN}}Ys(){const t=this.Ls.Us();this.Es=this.Ls.zn().ne().map((i=>{const n=i.Ot[3];return this.se(i.ee,n,t)}))}}class Et extends zt{constructor(t,i){super(t,i),this.js=new L,this.re=new kt,this.he=new Tt,this.js.Z([this.re,this.he])}se(t,i,n){return Object.assign(Object.assign({},this.ie(t,i)),n.$s(t))}Js(){const t=this.Ls.W();this.re.J({fs:t.lineType,it:this.Es,Nt:t.lineStyle,et:t.lineWidth,vs:null,ps:t.invertFilledArea,tt:this.Is,ds:this.Ns.St().le()}),this.he.J({fs:t.lineVisible?t.lineType:void 0,it:this.Es,Nt:t.lineStyle,et:t.lineWidth,tt:this.Is,ds:this.Ns.St().le(),Ds:t.pointMarkersVisible?t.pointMarkersRadius||t.lineWidth/2+2:void 0})}}class It extends N{constructor(){super(...arguments),this.Et=null,this.ae=0,this.oe=0}J(t){this.Et=t}K({context:t,horizontalPixelRatio:i,verticalPixelRatio:n}){if(null===this.Et||0===this.Et.zn.length||null===this.Et.tt)return;if(this.ae=this._e(i),this.ae>=2){Math.max(1,Math.floor(i))%2!=this.ae%2&&this.ae--}this.oe=this.Et.ue?Math.min(this.ae,Math.floor(i)):this.ae;let s=null;const e=this.oe<=this.ae&&this.Et.le>=Math.floor(1.5*i);for(let r=this.Et.tt.from;r<this.Et.tt.to;++r){const h=this.Et.zn[r];s!==h.ce&&(t.fillStyle=h.ce,s=h.ce);const l=Math.floor(.5*this.oe),a=Math.round(h.nt*i),o=a-l,_=this.oe,u=o+_-1,c=Math.min(h.de,h.fe),d=Math.max(h.de,h.fe),f=Math.round(c*n)-l,v=Math.round(d*n)+l,p=Math.max(v-f,this.oe);t.fillRect(o,f,_,p);const m=Math.ceil(1.5*this.ae);if(e){if(this.Et.ve){const i=a-m;let s=Math.max(f,Math.round(h.pe*n)-l),e=s+_-1;e>f+p-1&&(e=f+p-1,s=e-_+1),t.fillRect(i,s,o-i,e-s+1)}const i=a+m;let s=Math.max(f,Math.round(h.me*n)-l),e=s+_-1;e>f+p-1&&(e=f+p-1,s=e-_+1),t.fillRect(u+1,s,i-u,e-s+1)}}}_e(t){const i=Math.floor(t);return Math.max(i,Math.floor(function(t,i){return Math.floor(.3*t*i)}(f(this.Et).le,t)))}}class Lt extends At{constructor(t,i){super(t,i,!1)}Gs(t,i,n){i.Qs(this.Es,A(this.Is)),t.be(this.Es,n,A(this.Is))}we(t,i,n){return{ot:t,ge:i.Ot[0],Me:i.Ot[1],xe:i.Ot[2],Se:i.Ot[3],nt:NaN,pe:NaN,de:NaN,fe:NaN,me:NaN}}Ys(){const t=this.Ls.Us();this.Es=this.Ls.zn().ne().map((i=>this.se(i.ee,i,t)))}}class Nt extends Lt{constructor(){super(...arguments),this.js=new It}se(t,i,n){return Object.assign(Object.assign({},this.we(t,i,n)),n.$s(t))}Js(){const t=this.Ls.W();this.js.J({zn:this.Es,le:this.Ns.St().le(),ve:t.openVisible,ue:t.thinBars,tt:this.Is})}}class Ft extends wt{constructor(){super(...arguments),this.Ts=new St}bs(t,i){const n=this.G;return this.Ts.ws(t,{Ms:i.ke,xs:i.ye,Ss:i.Ce,ks:i.Te,ys:t.bitmapSize.height,vs:n.vs})}}class Wt extends Ct{constructor(){super(...arguments),this.Pe=new St}Os(t,i){const n=this.G;return this.Pe.ws(t,{Ms:i.Re,xs:i.Re,Ss:i.De,ks:i.De,ys:t.bitmapSize.height,vs:n.vs})}}class jt extends zt{constructor(t,i){super(t,i),this.js=new L,this.Oe=new Ft,this.Be=new Wt,this.js.Z([this.Oe,this.Be])}se(t,i,n){return Object.assign(Object.assign({},this.ie(t,i)),n.$s(t))}Js(){const t=this.Ls.Ct();if(null===t)return;const i=this.Ls.W(),n=this.Ls.Dt().Rt(i.baseValue.price,t.Ot),s=this.Ns.St().le();this.Oe.J({it:this.Es,et:i.lineWidth,Nt:i.lineStyle,fs:i.lineType,vs:n,ps:!1,tt:this.Is,ds:s}),this.Be.J({it:this.Es,et:i.lineWidth,Nt:i.lineStyle,fs:i.lineVisible?i.lineType:void 0,Ds:i.pointMarkersVisible?i.pointMarkersRadius||i.lineWidth/2+2:void 0,vs:n,tt:this.Is,ds:s})}}class Ht extends N{constructor(){super(...arguments),this.Et=null,this.ae=0}J(t){this.Et=t}K(t){if(null===this.Et||0===this.Et.zn.length||null===this.Et.tt)return;const{horizontalPixelRatio:i}=t;if(this.ae=function(t,i){if(t>=2.5&&t<=4)return Math.floor(3*i);const n=1-.2*Math.atan(Math.max(4,t)-4)/(.5*Math.PI),s=Math.floor(t*n*i),e=Math.floor(t*i),r=Math.min(s,e);return Math.max(Math.floor(i),r)}(this.Et.le,i),this.ae>=2){Math.floor(i)%2!=this.ae%2&&this.ae--}const n=this.Et.zn;this.Et.Ve&&this.Ae(t,n,this.Et.tt),this.Et._i&&this.ze(t,n,this.Et.tt);const s=this.Ee(i);(!this.Et._i||this.ae>2*s)&&this.Ie(t,n,this.Et.tt)}Ae(t,i,n){if(null===this.Et)return;const{context:s,horizontalPixelRatio:e,verticalPixelRatio:r}=t;let h="",l=Math.min(Math.floor(e),Math.floor(this.Et.le*e));l=Math.max(Math.floor(e),Math.min(l,this.ae));const a=Math.floor(.5*l);let o=null;for(let t=n.from;t<n.to;t++){const n=i[t];n.Le!==h&&(s.fillStyle=n.Le,h=n.Le);const _=Math.round(Math.min(n.pe,n.me)*r),u=Math.round(Math.max(n.pe,n.me)*r),c=Math.round(n.de*r),d=Math.round(n.fe*r);let f=Math.round(e*n.nt)-a;const v=f+l-1;null!==o&&(f=Math.max(o+1,f),f=Math.min(f,v));const p=v-f+1;s.fillRect(f,c,p,_-c),s.fillRect(f,u+1,p,d-u),o=v}}Ee(t){let i=Math.floor(1*t);this.ae<=2*i&&(i=Math.floor(.5*(this.ae-1)));const n=Math.max(Math.floor(t),i);return this.ae<=2*n?Math.max(Math.floor(t),Math.floor(1*t)):n}ze(t,i,n){if(null===this.Et)return;const{context:s,horizontalPixelRatio:e,verticalPixelRatio:r}=t;let h="";const l=this.Ee(e);let a=null;for(let t=n.from;t<n.to;t++){const n=i[t];n.Ne!==h&&(s.fillStyle=n.Ne,h=n.Ne);let o=Math.round(n.nt*e)-Math.floor(.5*this.ae);const _=o+this.ae-1,u=Math.round(Math.min(n.pe,n.me)*r),c=Math.round(Math.max(n.pe,n.me)*r);if(null!==a&&(o=Math.max(a+1,o),o=Math.min(o,_)),this.Et.le*e>2*l)q(s,o,u,_-o+1,c-u+1,l);else{const t=_-o+1;s.fillRect(o,u,t,c-u+1)}a=_}}Ie(t,i,n){if(null===this.Et)return;const{context:s,horizontalPixelRatio:e,verticalPixelRatio:r}=t;let h="";const l=this.Ee(e);for(let t=n.from;t<n.to;t++){const n=i[t];let a=Math.round(Math.min(n.pe,n.me)*r),o=Math.round(Math.max(n.pe,n.me)*r),_=Math.round(n.nt*e)-Math.floor(.5*this.ae),u=_+this.ae-1;if(n.ce!==h){const t=n.ce;s.fillStyle=t,h=t}this.Et._i&&(_+=l,a+=l,u-=l,o-=l),a>o||s.fillRect(_,a,u-_+1,o-a+1)}}}class $t extends Lt{constructor(){super(...arguments),this.js=new Ht}se(t,i,n){return Object.assign(Object.assign({},this.we(t,i,n)),n.$s(t))}Js(){const t=this.Ls.W();this.js.J({zn:this.Es,le:this.Ns.St().le(),Ve:t.wickVisible,_i:t.borderVisible,tt:this.Is})}}class Ut{constructor(t,i){this.Fe=t,this.Ii=i}X(t,i,n){this.Fe.draw(t,this.Ii,i,n)}}class qt extends At{constructor(t,i,n){super(t,i,!1),this.wn=n,this.js=new Ut(this.wn.renderer(),(i=>{const n=t.Ct();return null===n?null:t.Dt().Rt(i,n.Ot)}))}We(t){return this.wn.priceValueBuilder(t)}je(t){return this.wn.isWhitespace(t)}Ys(){const t=this.Ls.Us();this.Es=this.Ls.zn().ne().map((i=>Object.assign(Object.assign({ot:i.ee,nt:NaN},t.$s(i.ee)),{He:i.$e})))}Gs(t,i){i.Qs(this.Es,A(this.Is))}Js(){this.wn.update({bars:this.Es.map(Yt),barSpacing:this.Ns.St().le(),visibleRange:this.Is},this.Ls.W())}}function Yt(t){return{x:t.nt,time:t.ot,originalData:t.He,barColor:t.ce}}class Zt extends N{constructor(){super(...arguments),this.Et=null,this.Ue=[]}J(t){this.Et=t,this.Ue=[]}K({context:t,horizontalPixelRatio:i,verticalPixelRatio:n}){if(null===this.Et||0===this.Et.it.length||null===this.Et.tt)return;this.Ue.length||this.qe(i);const s=Math.max(1,Math.floor(n)),e=Math.round(this.Et.Ye*n)-Math.floor(s/2),r=e+s;for(let i=this.Et.tt.from;i<this.Et.tt.to;i++){const h=this.Et.it[i],l=this.Ue[i-this.Et.tt.from],a=Math.round(h.st*n);let o,_;t.fillStyle=h.ce,a<=e?(o=a,_=r):(o=e,_=a-Math.floor(s/2)+s),t.fillRect(l.Bs,o,l.ui-l.Bs+1,_-o)}}qe(t){if(null===this.Et||0===this.Et.it.length||null===this.Et.tt)return void(this.Ue=[]);const i=Math.ceil(this.Et.le*t)<=1?0:Math.max(1,Math.floor(t)),n=Math.round(this.Et.le*t)-i;this.Ue=new Array(this.Et.tt.to-this.Et.tt.from);for(let i=this.Et.tt.from;i<this.Et.tt.to;i++){const s=this.Et.it[i],e=Math.round(s.nt*t);let r,h;if(n%2){const t=(n-1)/2;r=e-t,h=e+t}else{const t=n/2;r=e-t,h=e+t-1}this.Ue[i-this.Et.tt.from]={Bs:r,ui:h,Ze:e,Xe:s.nt*t,ot:s.ot}}for(let t=this.Et.tt.from+1;t<this.Et.tt.to;t++){const n=this.Ue[t-this.Et.tt.from],s=this.Ue[t-this.Et.tt.from-1];n.ot===s.ot+1&&(n.Bs-s.ui!==i+1&&(s.Ze>s.Xe?s.ui=n.Bs-i-1:n.Bs=s.ui+i+1))}let s=Math.ceil(this.Et.le*t);for(let t=this.Et.tt.from;t<this.Et.tt.to;t++){const i=this.Ue[t-this.Et.tt.from];i.ui<i.Bs&&(i.ui=i.Bs);const n=i.ui-i.Bs+1;s=Math.min(n,s)}if(i>0&&s<4)for(let t=this.Et.tt.from;t<this.Et.tt.to;t++){const i=this.Ue[t-this.Et.tt.from];i.ui-i.Bs+1>s&&(i.Ze>i.Xe?i.ui-=1:i.Bs+=1)}}}class Xt extends zt{constructor(){super(...arguments),this.js=new Zt}se(t,i,n){return Object.assign(Object.assign({},this.ie(t,i)),n.$s(t))}Js(){const t={it:this.Es,le:this.Ns.St().le(),tt:this.Is,Ye:this.Ls.Dt().Rt(this.Ls.W().base,f(this.Ls.Ct()).Ot)};this.js.J(t)}}class Kt extends zt{constructor(){super(...arguments),this.js=new Tt}se(t,i,n){return Object.assign(Object.assign({},this.ie(t,i)),n.$s(t))}Js(){const t=this.Ls.W(),i={it:this.Es,Nt:t.lineStyle,fs:t.lineVisible?t.lineType:void 0,et:t.lineWidth,Ds:t.pointMarkersVisible?t.pointMarkersRadius||t.lineWidth/2+2:void 0,tt:this.Is,ds:this.Ns.St().le()};this.js.J(i)}}const Gt=/[2-9]/g;class Jt{constructor(t=50){this.Ke=0,this.Ge=1,this.Je=1,this.Qe={},this.tr=new Map,this.ir=t}nr(){this.Ke=0,this.tr.clear(),this.Ge=1,this.Je=1,this.Qe={}}xi(t,i,n){return this.sr(t,i,n).width}Mi(t,i,n){const s=this.sr(t,i,n);return((s.actualBoundingBoxAscent||0)-(s.actualBoundingBoxDescent||0))/2}sr(t,i,n){const s=n||Gt,e=String(i).replace(s,"0");if(this.tr.has(e))return d(this.tr.get(e)).er;if(this.Ke===this.ir){const t=this.Qe[this.Je];delete this.Qe[this.Je],this.tr.delete(t),this.Je++,this.Ke--}t.save(),t.textBaseline="middle";const r=t.measureText(e);return t.restore(),0===r.width&&i.length||(this.tr.set(e,{er:r,rr:this.Ge}),this.Qe[this.Ge]=e,this.Ke++,this.Ge++),r}}class Qt{constructor(t){this.hr=null,this.k=null,this.lr="right",this.ar=t}_r(t,i,n){this.hr=t,this.k=i,this.lr=n}X(t){null!==this.k&&null!==this.hr&&this.hr.X(t,this.k,this.ar,this.lr)}}class ti{constructor(t,i,n){this.ur=t,this.ar=new Jt(50),this.cr=i,this.F=n,this.j=-1,this.Wt=new Qt(this.ar)}gt(){const t=this.F.dr(this.cr);if(null===t)return null;const i=t.vr(this.cr)?t.pr():this.cr.Dt();if(null===i)return null;const n=t.mr(i);if("overlay"===n)return null;const s=this.F.br();return s.P!==this.j&&(this.j=s.P,this.ar.nr()),this.Wt._r(this.ur.zi(),s,n),this.Wt}}class ii extends N{constructor(){super(...arguments),this.Et=null}J(t){this.Et=t}wr(t,i){var n;if(!(null===(n=this.Et)||void 0===n?void 0:n.yt))return null;const{st:s,et:e,gr:r}=this.Et;return i>=s-e-7&&i<=s+e+7?{Mr:this.Et,gr:r}:null}K({context:t,bitmapSize:i,horizontalPixelRatio:n,verticalPixelRatio:s}){if(null===this.Et)return;if(!1===this.Et.yt)return;const e=Math.round(this.Et.st*s);e<0||e>i.height||(t.lineCap="butt",t.strokeStyle=this.Et.O,t.lineWidth=Math.floor(this.Et.et*n),_(t,this.Et.Nt),u(t,e,0,i.width))}}class ni{constructor(t){this.Sr={st:0,O:"rgba(0, 0, 0, 0)",et:1,Nt:0,yt:!1},this.kr=new ii,this.ft=!0,this.Ls=t,this.Ns=t.$t(),this.kr.J(this.Sr)}bt(){this.ft=!0}gt(){return this.Ls.yt()?(this.ft&&(this.yr(),this.ft=!1),this.kr):null}}class si extends ni{constructor(t){super(t)}yr(){this.Sr.yt=!1;const t=this.Ls.Dt(),i=t.Cr().Cr;if(2!==i&&3!==i)return;const n=this.Ls.W();if(!n.baseLineVisible||!this.Ls.yt())return;const s=this.Ls.Ct();null!==s&&(this.Sr.yt=!0,this.Sr.st=t.Rt(s.Ot,s.Ot),this.Sr.O=n.baseLineColor,this.Sr.et=n.baseLineWidth,this.Sr.Nt=n.baseLineStyle)}}class ei extends N{constructor(){super(...arguments),this.Et=null}J(t){this.Et=t}$e(){return this.Et}K({context:t,horizontalPixelRatio:i,verticalPixelRatio:n}){const s=this.Et;if(null===s)return;const e=Math.max(1,Math.floor(i)),r=e%2/2,h=Math.round(s.Xe.x*i)+r,l=s.Xe.y*n;t.fillStyle=s.Tr,t.beginPath();const a=Math.max(2,1.5*s.Pr)*i;t.arc(h,l,a,0,2*Math.PI,!1),t.fill(),t.fillStyle=s.Rr,t.beginPath(),t.arc(h,l,s.ht*i,0,2*Math.PI,!1),t.fill(),t.lineWidth=e,t.strokeStyle=s.Dr,t.beginPath(),t.arc(h,l,s.ht*i+e/2,0,2*Math.PI,!1),t.stroke()}}const ri=[{Or:0,Br:.25,Vr:4,Ar:10,zr:.25,Er:0,Ir:.4,Lr:.8},{Or:.25,Br:.525,Vr:10,Ar:14,zr:0,Er:0,Ir:.8,Lr:0},{Or:.525,Br:1,Vr:14,Ar:14,zr:0,Er:0,Ir:0,Lr:0}];function hi(t,i,n,s){return function(t,i){if("transparent"===t)return t;const n=S(t),s=n[3];return`rgba(${n[0]}, ${n[1]}, ${n[2]}, ${i*s})`}(t,n+(s-n)*i)}function li(t,i){const n=t%2600/2600;let s;for(const t of ri)if(n>=t.Or&&n<=t.Br){s=t;break}c(void 0!==s,"Last price animation internal logic error");const e=(n-s.Or)/(s.Br-s.Or);return{Rr:hi(i,e,s.zr,s.Er),Dr:hi(i,e,s.Ir,s.Lr),ht:(r=e,h=s.Vr,l=s.Ar,h+(l-h)*r)};var r,h,l}class ai{constructor(t){this.Wt=new ei,this.ft=!0,this.Nr=!0,this.Fr=performance.now(),this.Wr=this.Fr-1,this.jr=t}Hr(){this.Wr=this.Fr-1,this.bt()}$r(){if(this.bt(),2===this.jr.W().lastPriceAnimation){const t=performance.now(),i=this.Wr-t;if(i>0)return void(i<650&&(this.Wr+=2600));this.Fr=t,this.Wr=t+2600}}bt(){this.ft=!0}Ur(){this.Nr=!0}yt(){return 0!==this.jr.W().lastPriceAnimation}qr(){switch(this.jr.W().lastPriceAnimation){case 0:return!1;case 1:return!0;case 2:return performance.now()<=this.Wr}}gt(){return this.ft?(this.Mt(),this.ft=!1,this.Nr=!1):this.Nr&&(this.Yr(),this.Nr=!1),this.Wt}Mt(){this.Wt.J(null);const t=this.jr.$t().St(),i=t.Xs(),n=this.jr.Ct();if(null===i||null===n)return;const s=this.jr.Zr(!0);if(s.Xr||!i.Kr(s.ee))return;const e={x:t.zt(s.ee),y:this.jr.Dt().Rt(s._t,n.Ot)},r=s.O,h=this.jr.W().lineWidth,l=li(this.Gr(),r);this.Wt.J({Tr:r,Pr:h,Rr:l.Rr,Dr:l.Dr,ht:l.ht,Xe:e})}Yr(){const t=this.Wt.$e();if(null!==t){const i=li(this.Gr(),t.Tr);t.Rr=i.Rr,t.Dr=i.Dr,t.ht=i.ht}}Gr(){return this.qr()?performance.now()-this.Fr:2599}}function oi(t,i){return xt(Math.min(Math.max(t,12),30)*i)}function _i(t,i){switch(t){case"arrowDown":case"arrowUp":return oi(i,1);case"circle":return oi(i,.8);case"square":return oi(i,.7)}}function ui(t){return function(t){const i=Math.ceil(t);return i%2!=0?i-1:i}(oi(t,1))}function ci(t){return Math.max(oi(t,.1),3)}function di(t,i,n){return i?t:n?Math.ceil(t/2):0}function fi(t,i,n,s,e){const r=_i("square",n),h=(r-1)/2,l=t-h,a=i-h;return s>=l&&s<=l+r&&e>=a&&e<=a+r}function vi(t,i,n,s){const e=(_i("arrowUp",s)-1)/2*n.Jr,r=(xt(s/2)-1)/2*n.Jr;i.beginPath(),t?(i.moveTo(n.nt-e,n.st),i.lineTo(n.nt,n.st-e),i.lineTo(n.nt+e,n.st),i.lineTo(n.nt+r,n.st),i.lineTo(n.nt+r,n.st+e),i.lineTo(n.nt-r,n.st+e),i.lineTo(n.nt-r,n.st)):(i.moveTo(n.nt-e,n.st),i.lineTo(n.nt,n.st+e),i.lineTo(n.nt+e,n.st),i.lineTo(n.nt+r,n.st),i.lineTo(n.nt+r,n.st-e),i.lineTo(n.nt-r,n.st-e),i.lineTo(n.nt-r,n.st)),i.fill()}function pi(t,i,n,s,e,r){return fi(i,n,s,e,r)}class mi extends N{constructor(){super(...arguments),this.Et=null,this.ar=new Jt,this.j=-1,this.H="",this.Qr=""}J(t){this.Et=t}_r(t,i){this.j===t&&this.H===i||(this.j=t,this.H=i,this.Qr=E(t,i),this.ar.nr())}wr(t,i){if(null===this.Et||null===this.Et.tt)return null;for(let n=this.Et.tt.from;n<this.Et.tt.to;n++){const s=this.Et.it[n];if(wi(s,t,i))return{Mr:s.th,gr:s.gr}}return null}K({context:t,horizontalPixelRatio:i,verticalPixelRatio:n},s,e){if(null!==this.Et&&null!==this.Et.tt){t.textBaseline="middle",t.font=this.Qr;for(let s=this.Et.tt.from;s<this.Et.tt.to;s++){const e=this.Et.it[s];void 0!==e.Kt&&(e.Kt.Hi=this.ar.xi(t,e.Kt.ih),e.Kt.At=this.j,e.Kt.nt=e.nt-e.Kt.Hi/2),bi(e,t,i,n)}}}}function bi(t,i,n,s){i.fillStyle=t.O,void 0!==t.Kt&&function(t,i,n,s,e,r){t.save(),t.scale(e,r),t.fillText(i,n,s),t.restore()}(i,t.Kt.ih,t.Kt.nt,t.Kt.st,n,s),function(t,i,n){if(0===t.Ks)return;switch(t.nh){case"arrowDown":return void vi(!1,i,n,t.Ks);case"arrowUp":return void vi(!0,i,n,t.Ks);case"circle":return void function(t,i,n){const s=(_i("circle",n)-1)/2;t.beginPath(),t.arc(i.nt,i.st,s*i.Jr,0,2*Math.PI,!1),t.fill()}(i,n,t.Ks);case"square":return void function(t,i,n){const s=_i("square",n),e=(s-1)*i.Jr/2,r=i.nt-e,h=i.st-e;t.fillRect(r,h,s*i.Jr,s*i.Jr)}(i,n,t.Ks)}t.nh}(t,i,function(t,i,n){const s=Math.max(1,Math.floor(i))%2/2;return{nt:Math.round(t.nt*i)+s,st:t.st*n,Jr:i}}(t,n,s))}function wi(t,i,n){return!(void 0===t.Kt||!function(t,i,n,s,e,r){const h=s/2;return e>=t&&e<=t+n&&r>=i-h&&r<=i+h}(t.Kt.nt,t.Kt.st,t.Kt.Hi,t.Kt.At,i,n))||function(t,i,n){if(0===t.Ks)return!1;switch(t.nh){case"arrowDown":case"arrowUp":return pi(0,t.nt,t.st,t.Ks,i,n);case"circle":return function(t,i,n,s,e){const r=2+_i("circle",n)/2,h=t-s,l=i-e;return Math.sqrt(h*h+l*l)<=r}(t.nt,t.st,t.Ks,i,n);case"square":return fi(t.nt,t.st,t.Ks,i,n)}}(t,i,n)}function gi(t,i,n,s,e,r,h,l,a){const o=P(n)?n:n.Se,_=P(n)?n:n.Me,u=P(n)?n:n.xe,c=P(i.size)?Math.max(i.size,0):1,d=ui(l.le())*c,f=d/2;switch(t.Ks=d,i.position){case"inBar":return t.st=h.Rt(o,a),void(void 0!==t.Kt&&(t.Kt.st=t.st+f+r+.6*e));case"aboveBar":return t.st=h.Rt(_,a)-f-s.sh,void 0!==t.Kt&&(t.Kt.st=t.st-f-.6*e,s.sh+=1.2*e),void(s.sh+=d+r);case"belowBar":return t.st=h.Rt(u,a)+f+s.eh,void 0!==t.Kt&&(t.Kt.st=t.st+f+r+.6*e,s.eh+=1.2*e),void(s.eh+=d+r)}i.position}class Mi{constructor(t,i){this.ft=!0,this.rh=!0,this.hh=!0,this.ah=null,this.oh=null,this.Wt=new mi,this.jr=t,this.$i=i,this.Et={it:[],tt:null}}bt(t){this.ft=!0,this.hh=!0,"data"===t&&(this.rh=!0,this.oh=null)}gt(t){if(!this.jr.yt())return null;this.ft&&this._h();const i=this.$i.W().layout;return this.Wt._r(i.fontSize,i.fontFamily),this.Wt.J(this.Et),this.Wt}uh(){if(this.hh){if(this.jr.dh().length>0){const t=this.$i.St().le(),i=ci(t),n=1.5*ui(t)+2*i,s=this.fh();this.ah={above:di(n,s.aboveBar,s.inBar),below:di(n,s.belowBar,s.inBar)}}else this.ah=null;this.hh=!1}return this.ah}fh(){return null===this.oh&&(this.oh=this.jr.dh().reduce(((t,i)=>(t[i.position]||(t[i.position]=!0),t)),{inBar:!1,aboveBar:!1,belowBar:!1})),this.oh}_h(){const t=this.jr.Dt(),i=this.$i.St(),n=this.jr.dh();this.rh&&(this.Et.it=n.map((t=>({ot:t.time,nt:0,st:0,Ks:0,nh:t.shape,O:t.color,th:t.th,gr:t.id,Kt:void 0}))),this.rh=!1);const s=this.$i.W().layout;this.Et.tt=null;const e=i.Xs();if(null===e)return;const r=this.jr.Ct();if(null===r)return;if(0===this.Et.it.length)return;let h=NaN;const l=ci(i.le()),a={sh:l,eh:l};this.Et.tt=Vt(this.Et.it,e,!0);for(let e=this.Et.tt.from;e<this.Et.tt.to;e++){const o=n[e];o.time!==h&&(a.sh=l,a.eh=l,h=o.time);const _=this.Et.it[e];_.nt=i.zt(o.time),void 0!==o.text&&o.text.length>0&&(_.Kt={ih:o.text,nt:0,st:0,Hi:0,At:0});const u=this.jr.ph(o.time);null!==u&&gi(_,o,u,a,s.fontSize,l,t,i,r.Ot)}this.ft=!1}}class xi extends ni{constructor(t){super(t)}yr(){const t=this.Sr;t.yt=!1;const i=this.Ls.W();if(!i.priceLineVisible||!this.Ls.yt())return;const n=this.Ls.Zr(0===i.priceLineSource);n.Xr||(t.yt=!0,t.st=n.ki,t.O=this.Ls.mh(n.O),t.et=i.priceLineWidth,t.Nt=i.priceLineStyle)}}class Si extends J{constructor(t){super(),this.jt=t}Ei(t,i,n){t.yt=!1,i.yt=!1;const s=this.jt;if(!s.yt())return;const e=s.W(),r=e.lastValueVisible,h=""!==s.bh(),l=0===e.seriesLastValueMode,a=s.Zr(!1);if(a.Xr)return;r&&(t.Kt=this.wh(a,r,l),t.yt=0!==t.Kt.length),(h||l)&&(i.Kt=this.gh(a,r,h,l),i.yt=i.Kt.length>0);const o=s.mh(a.O),_=y(o);n.t=_.t,n.ki=a.ki,i.Bt=s.$t().Vt(a.ki/s.Dt().At()),t.Bt=o,t.O=_.i,i.O=_.i}gh(t,i,n,s){let e="";const r=this.jt.bh();return n&&0!==r.length&&(e+=`${r} `),i&&s&&(e+=this.jt.Dt().Mh()?t.xh:t.Sh),e.trim()}wh(t,i,n){return i?n?this.jt.Dt().Mh()?t.Sh:t.xh:t.Kt:""}}function ki(t,i,n,s){const e=Number.isFinite(i),r=Number.isFinite(n);return e&&r?t(i,n):e||r?e?i:n:s}class yi{constructor(t,i){this.kh=t,this.yh=i}Ch(t){return null!==t&&(this.kh===t.kh&&this.yh===t.yh)}Th(){return new yi(this.kh,this.yh)}Ph(){return this.kh}Rh(){return this.yh}Dh(){return this.yh-this.kh}Ni(){return this.yh===this.kh||Number.isNaN(this.yh)||Number.isNaN(this.kh)}ts(t){return null===t?this:new yi(ki(Math.min,this.Ph(),t.Ph(),-1/0),ki(Math.max,this.Rh(),t.Rh(),1/0))}Oh(t){if(!P(t))return;if(0===this.yh-this.kh)return;const i=.5*(this.yh+this.kh);let n=this.yh-i,s=this.kh-i;n*=t,s*=t,this.yh=i+n,this.kh=i+s}Bh(t){P(t)&&(this.yh+=t,this.kh+=t)}Vh(){return{minValue:this.kh,maxValue:this.yh}}static Ah(t){return null===t?null:new yi(t.minValue,t.maxValue)}}class Ci{constructor(t,i){this.zh=t,this.Eh=i||null}Ih(){return this.zh}Lh(){return this.Eh}Vh(){return null===this.zh?null:{priceRange:this.zh.Vh(),margins:this.Eh||void 0}}static Ah(t){return null===t?null:new Ci(yi.Ah(t.priceRange),t.margins)}}class Ti extends ni{constructor(t,i){super(t),this.Nh=i}yr(){const t=this.Sr;t.yt=!1;const i=this.Nh.W();if(!this.Ls.yt()||!i.lineVisible)return;const n=this.Nh.Fh();null!==n&&(t.yt=!0,t.st=n,t.O=i.color,t.et=i.lineWidth,t.Nt=i.lineStyle,t.gr=this.Nh.W().id)}}class Pi extends J{constructor(t,i){super(),this.jr=t,this.Nh=i}Ei(t,i,n){t.yt=!1,i.yt=!1;const s=this.Nh.W(),e=s.axisLabelVisible,r=""!==s.title,h=this.jr;if(!e||!h.yt())return;const l=this.Nh.Fh();if(null===l)return;r&&(i.Kt=s.title,i.yt=!0),i.Bt=h.$t().Vt(l/h.Dt().At()),t.Kt=this.Wh(s.price),t.yt=!0;const a=y(s.axisLabelColor||s.color);n.t=a.t;const o=s.axisLabelTextColor||a.i;t.O=o,i.O=o,n.ki=l}Wh(t){const i=this.jr.Ct();return null===i?"":this.jr.Dt().Fi(t,i.Ot)}}class Ri{constructor(t,i){this.jr=t,this.cn=i,this.jh=new Ti(t,this),this.ur=new Pi(t,this),this.Hh=new ti(this.ur,t,t.$t())}$h(t){T(this.cn,t),this.bt(),this.jr.$t().Uh()}W(){return this.cn}qh(){return this.jh}Yh(){return this.Hh}Zh(){return this.ur}bt(){this.jh.bt(),this.ur.bt()}Fh(){const t=this.jr,i=t.Dt();if(t.$t().St().Ni()||i.Ni())return null;const n=t.Ct();return null===n?null:i.Rt(this.cn.price,n.Ot)}}class Di extends st{constructor(t){super(),this.$i=t}$t(){return this.$i}}const Oi={Bar:(t,i,n,s)=>{var e;const r=i.upColor,h=i.downColor,l=f(t(n,s)),a=v(l.Ot[0])<=v(l.Ot[3]);return{ce:null!==(e=l.O)&&void 0!==e?e:a?r:h}},Candlestick:(t,i,n,s)=>{var e,r,h;const l=i.upColor,a=i.downColor,o=i.borderUpColor,_=i.borderDownColor,u=i.wickUpColor,c=i.wickDownColor,d=f(t(n,s)),p=v(d.Ot[0])<=v(d.Ot[3]);return{ce:null!==(e=d.O)&&void 0!==e?e:p?l:a,Ne:null!==(r=d.Bt)&&void 0!==r?r:p?o:_,Le:null!==(h=d.Xh)&&void 0!==h?h:p?u:c}},Custom:(t,i,n,s)=>{var e;return{ce:null!==(e=f(t(n,s)).O)&&void 0!==e?e:i.color}},Area:(t,i,n,s)=>{var e,r,h,l;const a=f(t(n,s));return{ce:null!==(e=a.lt)&&void 0!==e?e:i.lineColor,lt:null!==(r=a.lt)&&void 0!==r?r:i.lineColor,Ps:null!==(h=a.Ps)&&void 0!==h?h:i.topColor,Rs:null!==(l=a.Rs)&&void 0!==l?l:i.bottomColor}},Baseline:(t,i,n,s)=>{var e,r,h,l,a,o;const _=f(t(n,s));return{ce:_.Ot[3]>=i.baseValue.price?i.topLineColor:i.bottomLineColor,Re:null!==(e=_.Re)&&void 0!==e?e:i.topLineColor,De:null!==(r=_.De)&&void 0!==r?r:i.bottomLineColor,ke:null!==(h=_.ke)&&void 0!==h?h:i.topFillColor1,ye:null!==(l=_.ye)&&void 0!==l?l:i.topFillColor2,Ce:null!==(a=_.Ce)&&void 0!==a?a:i.bottomFillColor1,Te:null!==(o=_.Te)&&void 0!==o?o:i.bottomFillColor2}},Line:(t,i,n,s)=>{var e,r;const h=f(t(n,s));return{ce:null!==(e=h.O)&&void 0!==e?e:i.color,lt:null!==(r=h.O)&&void 0!==r?r:i.color}},Histogram:(t,i,n,s)=>{var e;return{ce:null!==(e=f(t(n,s)).O)&&void 0!==e?e:i.color}}};class Bi{constructor(t){this.Kh=(t,i)=>void 0!==i?i.Ot:this.jr.zn().Gh(t),this.jr=t,this.Jh=Oi[t.Qh()]}$s(t,i){return this.Jh(this.Kh,this.jr.W(),t,i)}}var Vi;!function(t){t[t.NearestLeft=-1]="NearestLeft",t[t.None=0]="None",t[t.NearestRight=1]="NearestRight"}(Vi||(Vi={}));const Ai=30;class zi{constructor(){this.tl=[],this.il=new Map,this.nl=new Map}sl(){return this.Ks()>0?this.tl[this.tl.length-1]:null}el(){return this.Ks()>0?this.rl(0):null}An(){return this.Ks()>0?this.rl(this.tl.length-1):null}Ks(){return this.tl.length}Ni(){return 0===this.Ks()}Kr(t){return null!==this.hl(t,0)}Gh(t){return this.ll(t)}ll(t,i=0){const n=this.hl(t,i);return null===n?null:Object.assign(Object.assign({},this.al(n)),{ee:this.rl(n)})}ne(){return this.tl}ol(t,i,n){if(this.Ni())return null;let s=null;for(const e of n){s=Ei(s,this._l(t,i,e))}return s}J(t){this.nl.clear(),this.il.clear(),this.tl=t}rl(t){return this.tl[t].ee}al(t){return this.tl[t]}hl(t,i){const n=this.ul(t);if(null===n&&0!==i)switch(i){case-1:return this.cl(t);case 1:return this.dl(t);default:throw new TypeError("Unknown search mode")}return n}cl(t){let i=this.fl(t);return i>0&&(i-=1),i!==this.tl.length&&this.rl(i)<t?i:null}dl(t){const i=this.vl(t);return i!==this.tl.length&&t<this.rl(i)?i:null}ul(t){const i=this.fl(t);return i===this.tl.length||t<this.tl[i].ee?null:i}fl(t){return Rt(this.tl,t,((t,i)=>t.ee<i))}vl(t){return Dt(this.tl,t,((t,i)=>t.ee>i))}pl(t,i,n){let s=null;for(let e=t;e<i;e++){const t=this.tl[e].Ot[n];Number.isNaN(t)||(null===s?s={ml:t,bl:t}:(t<s.ml&&(s.ml=t),t>s.bl&&(s.bl=t)))}return s}_l(t,i,n){if(this.Ni())return null;let s=null;const e=f(this.el()),r=f(this.An()),h=Math.max(t,e),l=Math.min(i,r),a=Math.ceil(h/Ai)*Ai,o=Math.max(a,Math.floor(l/Ai)*Ai);{const t=this.fl(h),e=this.vl(Math.min(l,a,i));s=Ei(s,this.pl(t,e,n))}let _=this.il.get(n);void 0===_&&(_=new Map,this.il.set(n,_));for(let t=Math.max(a+1,h);t<o;t+=Ai){const i=Math.floor(t/Ai);let e=_.get(i);if(void 0===e){const t=this.fl(i*Ai),s=this.vl((i+1)*Ai-1);e=this.pl(t,s,n),_.set(i,e)}s=Ei(s,e)}{const t=this.fl(o),i=this.vl(l);s=Ei(s,this.pl(t,i,n))}return s}}function Ei(t,i){if(null===t)return i;if(null===i)return t;return{ml:Math.min(t.ml,i.ml),bl:Math.max(t.bl,i.bl)}}class Ii{constructor(t){this.wl=t}X(t,i,n){this.wl.draw(t)}gl(t,i,n){var s,e;null===(e=(s=this.wl).drawBackground)||void 0===e||e.call(s,t)}}class Li{constructor(t){this.tr=null,this.wn=t}gt(){var t;const i=this.wn.renderer();if(null===i)return null;if((null===(t=this.tr)||void 0===t?void 0:t.Ml)===i)return this.tr.xl;const n=new Ii(i);return this.tr={Ml:i,xl:n},n}Sl(){var t,i,n;return null!==(n=null===(i=(t=this.wn).zOrder)||void 0===i?void 0:i.call(t))&&void 0!==n?n:"normal"}}function Ni(t){var i,n,s,e,r;return{Kt:t.text(),ki:t.coordinate(),Si:null===(i=t.fixedCoordinate)||void 0===i?void 0:i.call(t),O:t.textColor(),t:t.backColor(),yt:null===(s=null===(n=t.visible)||void 0===n?void 0:n.call(t))||void 0===s||s,hi:null===(r=null===(e=t.tickVisible)||void 0===e?void 0:e.call(t))||void 0===r||r}}class Fi{constructor(t,i){this.Wt=new it,this.kl=t,this.yl=i}gt(){return this.Wt.J(Object.assign({Hi:this.yl.Hi()},Ni(this.kl))),this.Wt}}class Wi extends J{constructor(t,i){super(),this.kl=t,this.Ii=i}Ei(t,i,n){const s=Ni(this.kl);n.t=s.t,t.O=s.O;const e=2/12*this.Ii.P();n.wi=e,n.gi=e,n.ki=s.ki,n.Si=s.Si,t.Kt=s.Kt,t.yt=s.yt,t.hi=s.hi}}class ji{constructor(t,i){this.Cl=null,this.Tl=null,this.Pl=null,this.Rl=null,this.Dl=null,this.Ol=t,this.jr=i}Bl(){return this.Ol}On(){var t,i;null===(i=(t=this.Ol).updateAllViews)||void 0===i||i.call(t)}Pn(){var t,i,n,s;const e=null!==(n=null===(i=(t=this.Ol).paneViews)||void 0===i?void 0:i.call(t))&&void 0!==n?n:[];if((null===(s=this.Cl)||void 0===s?void 0:s.Ml)===e)return this.Cl.xl;const r=e.map((t=>new Li(t)));return this.Cl={Ml:e,xl:r},r}Qi(){var t,i,n,s;const e=null!==(n=null===(i=(t=this.Ol).timeAxisViews)||void 0===i?void 0:i.call(t))&&void 0!==n?n:[];if((null===(s=this.Tl)||void 0===s?void 0:s.Ml)===e)return this.Tl.xl;const r=this.jr.$t().St(),h=e.map((t=>new Fi(t,r)));return this.Tl={Ml:e,xl:h},h}Rn(){var t,i,n,s;const e=null!==(n=null===(i=(t=this.Ol).priceAxisViews)||void 0===i?void 0:i.call(t))&&void 0!==n?n:[];if((null===(s=this.Pl)||void 0===s?void 0:s.Ml)===e)return this.Pl.xl;const r=this.jr.Dt(),h=e.map((t=>new Wi(t,r)));return this.Pl={Ml:e,xl:h},h}Vl(){var t,i,n,s;const e=null!==(n=null===(i=(t=this.Ol).priceAxisPaneViews)||void 0===i?void 0:i.call(t))&&void 0!==n?n:[];if((null===(s=this.Rl)||void 0===s?void 0:s.Ml)===e)return this.Rl.xl;const r=e.map((t=>new Li(t)));return this.Rl={Ml:e,xl:r},r}Al(){var t,i,n,s;const e=null!==(n=null===(i=(t=this.Ol).timeAxisPaneViews)||void 0===i?void 0:i.call(t))&&void 0!==n?n:[];if((null===(s=this.Dl)||void 0===s?void 0:s.Ml)===e)return this.Dl.xl;const r=e.map((t=>new Li(t)));return this.Dl={Ml:e,xl:r},r}zl(t,i){var n,s,e;return null!==(e=null===(s=(n=this.Ol).autoscaleInfo)||void 0===s?void 0:s.call(n,t,i))&&void 0!==e?e:null}wr(t,i){var n,s,e;return null!==(e=null===(s=(n=this.Ol).hitTest)||void 0===s?void 0:s.call(n,t,i))&&void 0!==e?e:null}}function Hi(t,i,n,s){t.forEach((t=>{i(t).forEach((t=>{t.Sl()===n&&s.push(t)}))}))}function $i(t){return t.Pn()}function Ui(t){return t.Vl()}function qi(t){return t.Al()}class Yi extends Di{constructor(t,i,n,s,e){super(t),this.Et=new zi,this.jh=new xi(this),this.El=[],this.Il=new si(this),this.Ll=null,this.Nl=null,this.Fl=[],this.Wl=[],this.jl=null,this.Hl=[],this.cn=i,this.$l=n;const r=new Si(this);this.rn=[r],this.Hh=new ti(r,this,t),"Area"!==n&&"Line"!==n&&"Baseline"!==n||(this.Ll=new ai(this)),this.Ul(),this.ql(e)}S(){null!==this.jl&&clearTimeout(this.jl)}mh(t){return this.cn.priceLineColor||t}Zr(t){const i={Xr:!0},n=this.Dt();if(this.$t().St().Ni()||n.Ni()||this.Et.Ni())return i;const s=this.$t().St().Xs(),e=this.Ct();if(null===s||null===e)return i;let r,h;if(t){const t=this.Et.sl();if(null===t)return i;r=t,h=t.ee}else{const t=this.Et.ll(s.ui(),-1);if(null===t)return i;if(r=this.Et.Gh(t.ee),null===r)return i;h=t.ee}const l=r.Ot[3],a=this.Us().$s(h,{Ot:r}),o=n.Rt(l,e.Ot);return{Xr:!1,_t:l,Kt:n.Fi(l,e.Ot),xh:n.Yl(l),Sh:n.Zl(l,e.Ot),O:a.ce,ki:o,ee:h}}Us(){return null!==this.Nl||(this.Nl=new Bi(this)),this.Nl}W(){return this.cn}$h(t){const i=t.priceScaleId;void 0!==i&&i!==this.cn.priceScaleId&&this.$t().Xl(this,i),T(this.cn,t),void 0!==t.priceFormat&&(this.Ul(),this.$t().Kl()),this.$t().Gl(this),this.$t().Jl(),this.wn.bt("options")}J(t,i){this.Et.J(t),this.Ql(),this.wn.bt("data"),this.dn.bt("data"),null!==this.Ll&&(i&&i.ta?this.Ll.$r():0===t.length&&this.Ll.Hr());const n=this.$t().dr(this);this.$t().ia(n),this.$t().Gl(this),this.$t().Jl(),this.$t().Uh()}na(t){this.Fl=t,this.Ql();const i=this.$t().dr(this);this.dn.bt("data"),this.$t().ia(i),this.$t().Gl(this),this.$t().Jl(),this.$t().Uh()}sa(){return this.Fl}dh(){return this.Wl}ea(t){const i=new Ri(this,t);return this.El.push(i),this.$t().Gl(this),i}ra(t){const i=this.El.indexOf(t);-1!==i&&this.El.splice(i,1),this.$t().Gl(this)}Qh(){return this.$l}Ct(){const t=this.ha();return null===t?null:{Ot:t.Ot[3],la:t.ot}}ha(){const t=this.$t().St().Xs();if(null===t)return null;const i=t.Bs();return this.Et.ll(i,1)}zn(){return this.Et}ph(t){const i=this.Et.Gh(t);return null===i?null:"Bar"===this.$l||"Candlestick"===this.$l||"Custom"===this.$l?{ge:i.Ot[0],Me:i.Ot[1],xe:i.Ot[2],Se:i.Ot[3]}:i.Ot[3]}aa(t){const i=[];Hi(this.Hl,$i,"top",i);const n=this.Ll;return null!==n&&n.yt()?(null===this.jl&&n.qr()&&(this.jl=setTimeout((()=>{this.jl=null,this.$t().oa()}),0)),n.Ur(),i.unshift(n),i):i}Pn(){const t=[];this._a()||t.push(this.Il),t.push(this.wn,this.jh,this.dn);const i=this.El.map((t=>t.qh()));return t.push(...i),Hi(this.Hl,$i,"normal",t),t}ua(){return this.ca($i,"bottom")}da(t){return this.ca(Ui,t)}fa(t){return this.ca(qi,t)}va(t,i){return this.Hl.map((n=>n.wr(t,i))).filter((t=>null!==t))}Ji(t){return[this.Hh,...this.El.map((t=>t.Yh()))]}Rn(t,i){if(i!==this.Yi&&!this._a())return[];const n=[...this.rn];for(const t of this.El)n.push(t.Zh());return this.Hl.forEach((t=>{n.push(...t.Rn())})),n}Qi(){const t=[];return this.Hl.forEach((i=>{t.push(...i.Qi())})),t}zl(t,i){if(void 0!==this.cn.autoscaleInfoProvider){const n=this.cn.autoscaleInfoProvider((()=>{const n=this.pa(t,i);return null===n?null:n.Vh()}));return Ci.Ah(n)}return this.pa(t,i)}ma(){return this.cn.priceFormat.minMove}ba(){return this.wa}On(){var t;this.wn.bt(),this.dn.bt();for(const t of this.rn)t.bt();for(const t of this.El)t.bt();this.jh.bt(),this.Il.bt(),null===(t=this.Ll)||void 0===t||t.bt(),this.Hl.forEach((t=>t.On()))}Dt(){return f(super.Dt())}kt(t){if(!(("Line"===this.$l||"Area"===this.$l||"Baseline"===this.$l)&&this.cn.crosshairMarkerVisible))return null;const i=this.Et.Gh(t);if(null===i)return null;return{_t:i.Ot[3],ht:this.ga(),Bt:this.Ma(),Pt:this.xa(),Tt:this.Sa(t)}}bh(){return this.cn.title}yt(){return this.cn.visible}ka(t){this.Hl.push(new ji(t,this))}ya(t){this.Hl=this.Hl.filter((i=>i.Bl()!==t))}Ca(){if(this.wn instanceof qt!=!1)return t=>this.wn.We(t)}Ta(){if(this.wn instanceof qt!=!1)return t=>this.wn.je(t)}_a(){return!ht(this.Dt().Pa())}pa(t,i){if(!R(t)||!R(i)||this.Et.Ni())return null;const n="Line"===this.$l||"Area"===this.$l||"Baseline"===this.$l||"Histogram"===this.$l?[3]:[2,1],s=this.Et.ol(t,i,n);let e=null!==s?new yi(s.ml,s.bl):null;if("Histogram"===this.Qh()){const t=this.cn.base,i=new yi(t,t);e=null!==e?e.ts(i):i}let r=this.dn.uh();return this.Hl.forEach((n=>{const s=n.zl(t,i);if(null==s?void 0:s.priceRange){const t=new yi(s.priceRange.minValue,s.priceRange.maxValue);e=null!==e?e.ts(t):t}var h,l,a,o;(null==s?void 0:s.margins)&&(h=r,l=s.margins,r={above:Math.max(null!==(a=null==h?void 0:h.above)&&void 0!==a?a:0,l.above),below:Math.max(null!==(o=null==h?void 0:h.below)&&void 0!==o?o:0,l.below)})})),new Ci(e,r)}ga(){switch(this.$l){case"Line":case"Area":case"Baseline":return this.cn.crosshairMarkerRadius}return 0}Ma(){switch(this.$l){case"Line":case"Area":case"Baseline":{const t=this.cn.crosshairMarkerBorderColor;if(0!==t.length)return t}}return null}xa(){switch(this.$l){case"Line":case"Area":case"Baseline":return this.cn.crosshairMarkerBorderWidth}return 0}Sa(t){switch(this.$l){case"Line":case"Area":case"Baseline":{const t=this.cn.crosshairMarkerBackgroundColor;if(0!==t.length)return t}}return this.Us().$s(t).ce}Ul(){switch(this.cn.priceFormat.type){case"custom":this.wa={format:this.cn.priceFormat.formatter};break;case"volume":this.wa=new ct(this.cn.priceFormat.precision);break;case"percent":this.wa=new ut(this.cn.priceFormat.precision);break;default:{const t=Math.pow(10,this.cn.priceFormat.precision);this.wa=new _t(t,this.cn.priceFormat.minMove*t)}}null!==this.Yi&&this.Yi.Ra()}Ql(){const t=this.$t().St();if(!t.Da()||this.Et.Ni())return void(this.Wl=[]);const i=f(this.Et.el());this.Wl=this.Fl.map(((n,s)=>{const e=f(t.Oa(n.time,!0)),r=e<i?1:-1;return{time:f(this.Et.ll(e,r)).ee,position:n.position,shape:n.shape,color:n.color,id:n.id,th:s,text:n.text,size:n.size,originalTime:n.originalTime}}))}ql(t){switch(this.dn=new Mi(this,this.$t()),this.$l){case"Bar":this.wn=new Nt(this,this.$t());break;case"Candlestick":this.wn=new $t(this,this.$t());break;case"Line":this.wn=new Kt(this,this.$t());break;case"Custom":this.wn=new qt(this,this.$t(),d(t));break;case"Area":this.wn=new Et(this,this.$t());break;case"Baseline":this.wn=new jt(this,this.$t());break;case"Histogram":this.wn=new Xt(this,this.$t());break;default:throw Error("Unknown chart style assigned: "+this.$l)}}ca(t,i){const n=[];return Hi(this.Hl,t,i,n),n}}class Zi{constructor(t){this.cn=t}Ba(t,i,n){let s=t;if(0===this.cn.mode)return s;const e=n.vn(),r=e.Ct();if(null===r)return s;const h=e.Rt(t,r),l=n.Va().filter((t=>t instanceof Yi)).reduce(((t,s)=>{if(n.vr(s)||!s.yt())return t;const e=s.Dt(),r=s.zn();if(e.Ni()||!r.Kr(i))return t;const h=r.Gh(i);if(null===h)return t;const l=v(s.Ct());return t.concat([e.Rt(h.Ot[3],l.Ot)])}),[]);if(0===l.length)return s;l.sort(((t,i)=>Math.abs(t-h)-Math.abs(i-h)));const a=l[0];return s=e.pn(a,r),s}}class Xi extends N{constructor(){super(...arguments),this.Et=null}J(t){this.Et=t}K({context:t,bitmapSize:i,horizontalPixelRatio:n,verticalPixelRatio:s}){if(null===this.Et)return;const e=Math.max(1,Math.floor(n));t.lineWidth=e,function(t,i){t.save(),t.lineWidth%2&&t.translate(.5,.5),i(),t.restore()}(t,(()=>{const r=f(this.Et);if(r.Aa){t.strokeStyle=r.za,_(t,r.Ea),t.beginPath();for(const s of r.Ia){const r=Math.round(s.La*n);t.moveTo(r,-e),t.lineTo(r,i.height+e)}t.stroke()}if(r.Na){t.strokeStyle=r.Fa,_(t,r.Wa),t.beginPath();for(const n of r.ja){const r=Math.round(n.La*s);t.moveTo(-e,r),t.lineTo(i.width+e,r)}t.stroke()}}))}}class Ki{constructor(t){this.Wt=new Xi,this.ft=!0,this.tn=t}bt(){this.ft=!0}gt(){if(this.ft){const t=this.tn.$t().W().grid,i={Na:t.horzLines.visible,Aa:t.vertLines.visible,Fa:t.horzLines.color,za:t.vertLines.color,Wa:t.horzLines.style,Ea:t.vertLines.style,ja:this.tn.vn().Ha(),Ia:(this.tn.$t().St().Ha()||[]).map((t=>({La:t.coord})))};this.Wt.J(i),this.ft=!1}return this.Wt}}class Gi{constructor(t){this.wn=new Ki(t)}qh(){return this.wn}}const Ji={$a:4,Ua:1e-4};function Qi(t,i){const n=100*(t-i)/i;return i<0?-n:n}function tn(t,i){const n=Qi(t.Ph(),i),s=Qi(t.Rh(),i);return new yi(n,s)}function nn(t,i){const n=100*(t-i)/i+100;return i<0?-n:n}function sn(t,i){const n=nn(t.Ph(),i),s=nn(t.Rh(),i);return new yi(n,s)}function en(t,i){const n=Math.abs(t);if(n<1e-15)return 0;const s=Math.log10(n+i.Ua)+i.$a;return t<0?-s:s}function rn(t,i){const n=Math.abs(t);if(n<1e-15)return 0;const s=Math.pow(10,n-i.$a)-i.Ua;return t<0?-s:s}function hn(t,i){if(null===t)return null;const n=en(t.Ph(),i),s=en(t.Rh(),i);return new yi(n,s)}function ln(t,i){if(null===t)return null;const n=rn(t.Ph(),i),s=rn(t.Rh(),i);return new yi(n,s)}function an(t){if(null===t)return Ji;const i=Math.abs(t.Rh()-t.Ph());if(i>=1||i<1e-15)return Ji;const n=Math.ceil(Math.abs(Math.log10(i))),s=Ji.$a+n;return{$a:s,Ua:1/Math.pow(10,s)}}class on{constructor(t,i){if(this.qa=t,this.Ya=i,function(t){if(t<0)return!1;for(let i=t;i>1;i/=10)if(i%10!=0)return!1;return!0}(this.qa))this.Za=[2,2.5,2];else{this.Za=[];for(let t=this.qa;1!==t;){if(t%2==0)this.Za.push(2),t/=2;else{if(t%5!=0)throw new Error("unexpected base");this.Za.push(2,2.5),t/=5}if(this.Za.length>100)throw new Error("something wrong with base")}}}Xa(t,i,n){const s=0===this.qa?0:1/this.qa;let e=Math.pow(10,Math.max(0,Math.ceil(Math.log10(t-i)))),r=0,h=this.Ya[0];for(;;){const t=Mt(e,s,1e-14)&&e>s+1e-14,i=Mt(e,n*h,1e-14),l=Mt(e,1,1e-14);if(!(t&&i&&l))break;e/=h,h=this.Ya[++r%this.Ya.length]}if(e<=s+1e-14&&(e=s),e=Math.max(1,e),this.Za.length>0&&(l=e,a=1,o=1e-14,Math.abs(l-a)<o))for(r=0,h=this.Za[0];Mt(e,n*h,1e-14)&&e>s+1e-14;)e/=h,h=this.Za[++r%this.Za.length];var l,a,o;return e}}class _n{constructor(t,i,n,s){this.Ka=[],this.Ii=t,this.qa=i,this.Ga=n,this.Ja=s}Xa(t,i){if(t<i)throw new Error("high < low");const n=this.Ii.At(),s=(t-i)*this.Qa()/n,e=new on(this.qa,[2,2.5,2]),r=new on(this.qa,[2,2,2.5]),h=new on(this.qa,[2.5,2,2]),l=[];return l.push(e.Xa(t,i,s),r.Xa(t,i,s),h.Xa(t,i,s)),function(t){if(t.length<1)throw Error("array is empty");let i=t[0];for(let n=1;n<t.length;++n)t[n]<i&&(i=t[n]);return i}(l)}io(){const t=this.Ii,i=t.Ct();if(null===i)return void(this.Ka=[]);const n=t.At(),s=this.Ga(n-1,i),e=this.Ga(0,i),r=this.Ii.W().entireTextOnly?this.no()/2:0,h=r,l=n-1-r,a=Math.max(s,e),o=Math.min(s,e);if(a===o)return void(this.Ka=[]);let _=this.Xa(a,o),u=a%_;u+=u<0?_:0;const c=a>=o?1:-1;let d=null,f=0;for(let n=a-u;n>o;n-=_){const s=this.Ja(n,i,!0);null!==d&&Math.abs(s-d)<this.Qa()||(s<h||s>l||(f<this.Ka.length?(this.Ka[f].La=s,this.Ka[f].so=t.eo(n)):this.Ka.push({La:s,so:t.eo(n)}),f++,d=s,t.ro()&&(_=this.Xa(n*c,o))))}this.Ka.length=f}Ha(){return this.Ka}no(){return this.Ii.P()}Qa(){return Math.ceil(2.5*this.no())}}function un(t){return t.slice().sort(((t,i)=>f(t.Xi())-f(i.Xi())))}var cn;!function(t){t[t.Normal=0]="Normal",t[t.Logarithmic=1]="Logarithmic",t[t.Percentage=2]="Percentage",t[t.IndexedTo100=3]="IndexedTo100"}(cn||(cn={}));const dn=new ut,fn=new _t(100,1);class vn{constructor(t,i,n,s){this.ho=0,this.lo=null,this.zh=null,this.ao=null,this.oo={_o:!1,uo:null},this.co=0,this.do=0,this.fo=new C,this.vo=new C,this.po=[],this.mo=null,this.bo=null,this.wo=null,this.Mo=null,this.wa=fn,this.xo=an(null),this.So=t,this.cn=i,this.ko=n,this.yo=s,this.Co=new _n(this,100,this.To.bind(this),this.Po.bind(this))}Pa(){return this.So}W(){return this.cn}$h(t){if(T(this.cn,t),this.Ra(),void 0!==t.mode&&this.Ro({Cr:t.mode}),void 0!==t.scaleMargins){const i=d(t.scaleMargins.top),n=d(t.scaleMargins.bottom);if(i<0||i>1)throw new Error(`Invalid top margin - expect value between 0 and 1, given=${i}`);if(n<0||n>1)throw new Error(`Invalid bottom margin - expect value between 0 and 1, given=${n}`);if(i+n>1)throw new Error(`Invalid margins - sum of margins must be less than 1, given=${i+n}`);this.Do(),this.bo=null}}Oo(){return this.cn.autoScale}ro(){return 1===this.cn.mode}Mh(){return 2===this.cn.mode}Bo(){return 3===this.cn.mode}Cr(){return{Wn:this.cn.autoScale,Vo:this.cn.invertScale,Cr:this.cn.mode}}Ro(t){const i=this.Cr();let n=null;void 0!==t.Wn&&(this.cn.autoScale=t.Wn),void 0!==t.Cr&&(this.cn.mode=t.Cr,2!==t.Cr&&3!==t.Cr||(this.cn.autoScale=!0),this.oo._o=!1),1===i.Cr&&t.Cr!==i.Cr&&(!function(t,i){if(null===t)return!1;const n=rn(t.Ph(),i),s=rn(t.Rh(),i);return isFinite(n)&&isFinite(s)}(this.zh,this.xo)?this.cn.autoScale=!0:(n=ln(this.zh,this.xo),null!==n&&this.Ao(n))),1===t.Cr&&t.Cr!==i.Cr&&(n=hn(this.zh,this.xo),null!==n&&this.Ao(n));const s=i.Cr!==this.cn.mode;s&&(2===i.Cr||this.Mh())&&this.Ra(),s&&(3===i.Cr||this.Bo())&&this.Ra(),void 0!==t.Vo&&i.Vo!==t.Vo&&(this.cn.invertScale=t.Vo,this.zo()),this.vo.m(i,this.Cr())}Eo(){return this.vo}P(){return this.ko.fontSize}At(){return this.ho}Io(t){this.ho!==t&&(this.ho=t,this.Do(),this.bo=null)}Lo(){if(this.lo)return this.lo;const t=this.At()-this.No()-this.Fo();return this.lo=t,t}Ih(){return this.Wo(),this.zh}Ao(t,i){const n=this.zh;(i||null===n&&null!==t||null!==n&&!n.Ch(t))&&(this.bo=null,this.zh=t)}Ni(){return this.Wo(),0===this.ho||!this.zh||this.zh.Ni()}jo(t){return this.Vo()?t:this.At()-1-t}Rt(t,i){return this.Mh()?t=Qi(t,i):this.Bo()&&(t=nn(t,i)),this.Po(t,i)}te(t,i,n){this.Wo();const s=this.Fo(),e=f(this.Ih()),r=e.Ph(),h=e.Rh(),l=this.Lo()-1,a=this.Vo(),o=l/(h-r),_=void 0===n?0:n.from,u=void 0===n?t.length:n.to,c=this.Ho();for(let n=_;n<u;n++){const e=t[n],h=e._t;if(isNaN(h))continue;let l=h;null!==c&&(l=c(e._t,i));const _=s+o*(l-r),u=a?_:this.ho-1-_;e.st=u}}be(t,i,n){this.Wo();const s=this.Fo(),e=f(this.Ih()),r=e.Ph(),h=e.Rh(),l=this.Lo()-1,a=this.Vo(),o=l/(h-r),_=void 0===n?0:n.from,u=void 0===n?t.length:n.to,c=this.Ho();for(let n=_;n<u;n++){const e=t[n];let h=e.ge,l=e.Me,_=e.xe,u=e.Se;null!==c&&(h=c(e.ge,i),l=c(e.Me,i),_=c(e.xe,i),u=c(e.Se,i));let d=s+o*(h-r),f=a?d:this.ho-1-d;e.pe=f,d=s+o*(l-r),f=a?d:this.ho-1-d,e.de=f,d=s+o*(_-r),f=a?d:this.ho-1-d,e.fe=f,d=s+o*(u-r),f=a?d:this.ho-1-d,e.me=f}}pn(t,i){const n=this.To(t,i);return this.$o(n,i)}$o(t,i){let n=t;return this.Mh()?n=function(t,i){return i<0&&(t=-t),t/100*i+i}(n,i):this.Bo()&&(n=function(t,i){return t-=100,i<0&&(t=-t),t/100*i+i}(n,i)),n}Va(){return this.po}Uo(){if(this.mo)return this.mo;let t=[];for(let i=0;i<this.po.length;i++){const n=this.po[i];null===n.Xi()&&n.Ki(i+1),t.push(n)}return t=un(t),this.mo=t,this.mo}qo(t){-1===this.po.indexOf(t)&&(this.po.push(t),this.Ra(),this.Yo())}Zo(t){const i=this.po.indexOf(t);if(-1===i)throw new Error("source is not attached to scale");this.po.splice(i,1),0===this.po.length&&(this.Ro({Wn:!0}),this.Ao(null)),this.Ra(),this.Yo()}Ct(){let t=null;for(const i of this.po){const n=i.Ct();null!==n&&((null===t||n.la<t.la)&&(t=n))}return null===t?null:t.Ot}Vo(){return this.cn.invertScale}Ha(){const t=null===this.Ct();if(null!==this.bo&&(t||this.bo.Xo===t))return this.bo.Ha;this.Co.io();const i=this.Co.Ha();return this.bo={Ha:i,Xo:t},this.fo.m(),i}Ko(){return this.fo}Go(t){this.Mh()||this.Bo()||null===this.wo&&null===this.ao&&(this.Ni()||(this.wo=this.ho-t,this.ao=f(this.Ih()).Th()))}Jo(t){if(this.Mh()||this.Bo())return;if(null===this.wo)return;this.Ro({Wn:!1}),(t=this.ho-t)<0&&(t=0);let i=(this.wo+.2*(this.ho-1))/(t+.2*(this.ho-1));const n=f(this.ao).Th();i=Math.max(i,.1),n.Oh(i),this.Ao(n)}Qo(){this.Mh()||this.Bo()||(this.wo=null,this.ao=null)}t_(t){this.Oo()||null===this.Mo&&null===this.ao&&(this.Ni()||(this.Mo=t,this.ao=f(this.Ih()).Th()))}i_(t){if(this.Oo())return;if(null===this.Mo)return;const i=f(this.Ih()).Dh()/(this.Lo()-1);let n=t-this.Mo;this.Vo()&&(n*=-1);const s=n*i,e=f(this.ao).Th();e.Bh(s),this.Ao(e,!0),this.bo=null}n_(){this.Oo()||null!==this.Mo&&(this.Mo=null,this.ao=null)}ba(){return this.wa||this.Ra(),this.wa}Fi(t,i){switch(this.cn.mode){case 2:return this.s_(Qi(t,i));case 3:return this.ba().format(nn(t,i));default:return this.Wh(t)}}eo(t){switch(this.cn.mode){case 2:return this.s_(t);case 3:return this.ba().format(t);default:return this.Wh(t)}}Yl(t){return this.Wh(t,f(this.e_()).ba())}Zl(t,i){return t=Qi(t,i),this.s_(t,dn)}r_(){return this.po}h_(t){this.oo={uo:t,_o:!1}}On(){this.po.forEach((t=>t.On()))}Ra(){this.bo=null;const t=this.e_();let i=100;null!==t&&(i=Math.round(1/t.ma())),this.wa=fn,this.Mh()?(this.wa=dn,i=100):this.Bo()?(this.wa=new _t(100,1),i=100):null!==t&&(this.wa=t.ba()),this.Co=new _n(this,i,this.To.bind(this),this.Po.bind(this)),this.Co.io()}Yo(){this.mo=null}e_(){return this.po[0]||null}No(){return this.Vo()?this.cn.scaleMargins.bottom*this.At()+this.do:this.cn.scaleMargins.top*this.At()+this.co}Fo(){return this.Vo()?this.cn.scaleMargins.top*this.At()+this.co:this.cn.scaleMargins.bottom*this.At()+this.do}Wo(){this.oo._o||(this.oo._o=!0,this.l_())}Do(){this.lo=null}Po(t,i){if(this.Wo(),this.Ni())return 0;t=this.ro()&&t?en(t,this.xo):t;const n=f(this.Ih()),s=this.Fo()+(this.Lo()-1)*(t-n.Ph())/n.Dh();return this.jo(s)}To(t,i){if(this.Wo(),this.Ni())return 0;const n=this.jo(t),s=f(this.Ih()),e=s.Ph()+s.Dh()*((n-this.Fo())/(this.Lo()-1));return this.ro()?rn(e,this.xo):e}zo(){this.bo=null,this.Co.io()}l_(){const t=this.oo.uo;if(null===t)return;let i=null;const n=this.r_();let s=0,e=0;for(const r of n){if(!r.yt())continue;const n=r.Ct();if(null===n)continue;const h=r.zl(t.Bs(),t.ui());let l=h&&h.Ih();if(null!==l){switch(this.cn.mode){case 1:l=hn(l,this.xo);break;case 2:l=tn(l,n.Ot);break;case 3:l=sn(l,n.Ot)}if(i=null===i?l:i.ts(f(l)),null!==h){const t=h.Lh();null!==t&&(s=Math.max(s,t.above),e=Math.max(e,t.below))}}}if(s===this.co&&e===this.do||(this.co=s,this.do=e,this.bo=null,this.Do()),null!==i){if(i.Ph()===i.Rh()){const t=this.e_(),n=5*(null===t||this.Mh()||this.Bo()?1:t.ma());this.ro()&&(i=ln(i,this.xo)),i=new yi(i.Ph()-n,i.Rh()+n),this.ro()&&(i=hn(i,this.xo))}if(this.ro()){const t=ln(i,this.xo),n=an(t);if(r=n,h=this.xo,r.$a!==h.$a||r.Ua!==h.Ua){const s=null!==this.ao?ln(this.ao,this.xo):null;this.xo=n,i=hn(t,n),null!==s&&(this.ao=hn(s,n))}}this.Ao(i)}else null===this.zh&&(this.Ao(new yi(-.5,.5)),this.xo=an(null));var r,h;this.oo._o=!0}Ho(){return this.Mh()?Qi:this.Bo()?nn:this.ro()?t=>en(t,this.xo):null}a_(t,i,n){return void 0===i?(void 0===n&&(n=this.ba()),n.format(t)):i(t)}Wh(t,i){return this.a_(t,this.yo.priceFormatter,i)}s_(t,i){return this.a_(t,this.yo.percentageFormatter,i)}}class pn{constructor(t,i){this.po=[],this.o_=new Map,this.ho=0,this.__=0,this.u_=1e3,this.mo=null,this.c_=new C,this.yl=t,this.$i=i,this.d_=new Gi(this);const n=i.W();this.f_=this.v_("left",n.leftPriceScale),this.p_=this.v_("right",n.rightPriceScale),this.f_.Eo().l(this.m_.bind(this,this.f_),this),this.p_.Eo().l(this.m_.bind(this,this.p_),this),this.b_(n)}b_(t){if(t.leftPriceScale&&this.f_.$h(t.leftPriceScale),t.rightPriceScale&&this.p_.$h(t.rightPriceScale),t.localization&&(this.f_.Ra(),this.p_.Ra()),t.overlayPriceScales){const i=Array.from(this.o_.values());for(const n of i){const i=f(n[0].Dt());i.$h(t.overlayPriceScales),t.localization&&i.Ra()}}}w_(t){switch(t){case"left":return this.f_;case"right":return this.p_}return this.o_.has(t)?d(this.o_.get(t))[0].Dt():null}S(){this.$t().g_().p(this),this.f_.Eo().p(this),this.p_.Eo().p(this),this.po.forEach((t=>{t.S&&t.S()})),this.c_.m()}M_(){return this.u_}x_(t){this.u_=t}$t(){return this.$i}Hi(){return this.__}At(){return this.ho}S_(t){this.__=t,this.k_()}Io(t){this.ho=t,this.f_.Io(t),this.p_.Io(t),this.po.forEach((i=>{if(this.vr(i)){const n=i.Dt();null!==n&&n.Io(t)}})),this.k_()}Va(){return this.po}vr(t){const i=t.Dt();return null===i||this.f_!==i&&this.p_!==i}qo(t,i,n){const s=void 0!==n?n:this.C_().y_+1;this.T_(t,i,s)}Zo(t){const i=this.po.indexOf(t);c(-1!==i,"removeDataSource: invalid data source"),this.po.splice(i,1);const n=f(t.Dt()).Pa();if(this.o_.has(n)){const i=d(this.o_.get(n)),s=i.indexOf(t);-1!==s&&(i.splice(s,1),0===i.length&&this.o_.delete(n))}const s=t.Dt();s&&s.Va().indexOf(t)>=0&&s.Zo(t),null!==s&&(s.Yo(),this.P_(s)),this.mo=null}mr(t){return t===this.f_?"left":t===this.p_?"right":"overlay"}R_(){return this.f_}D_(){return this.p_}O_(t,i){t.Go(i)}B_(t,i){t.Jo(i),this.k_()}V_(t){t.Qo()}A_(t,i){t.t_(i)}z_(t,i){t.i_(i),this.k_()}E_(t){t.n_()}k_(){this.po.forEach((t=>{t.On()}))}vn(){let t=null;return this.$i.W().rightPriceScale.visible&&0!==this.p_.Va().length?t=this.p_:this.$i.W().leftPriceScale.visible&&0!==this.f_.Va().length?t=this.f_:0!==this.po.length&&(t=this.po[0].Dt()),null===t&&(t=this.p_),t}pr(){let t=null;return this.$i.W().rightPriceScale.visible?t=this.p_:this.$i.W().leftPriceScale.visible&&(t=this.f_),t}P_(t){null!==t&&t.Oo()&&this.I_(t)}L_(t){const i=this.yl.Xs();t.Ro({Wn:!0}),null!==i&&t.h_(i),this.k_()}N_(){this.I_(this.f_),this.I_(this.p_)}F_(){this.P_(this.f_),this.P_(this.p_),this.po.forEach((t=>{this.vr(t)&&this.P_(t.Dt())})),this.k_(),this.$i.Uh()}Uo(){return null===this.mo&&(this.mo=un(this.po)),this.mo}W_(){return this.c_}j_(){return this.d_}I_(t){const i=t.r_();if(i&&i.length>0&&!this.yl.Ni()){const i=this.yl.Xs();null!==i&&t.h_(i)}t.On()}C_(){const t=this.Uo();if(0===t.length)return{H_:0,y_:0};let i=0,n=0;for(let s=0;s<t.length;s++){const e=t[s].Xi();null!==e&&(e<i&&(i=e),e>n&&(n=e))}return{H_:i,y_:n}}T_(t,i,n){let s=this.w_(i);if(null===s&&(s=this.v_(i,this.$i.W().overlayPriceScales)),this.po.push(t),!ht(i)){const n=this.o_.get(i)||[];n.push(t),this.o_.set(i,n)}s.qo(t),t.Gi(s),t.Ki(n),this.P_(s),this.mo=null}m_(t,i,n){i.Cr!==n.Cr&&this.I_(t)}v_(t,i){const n=Object.assign({visible:!0,autoScale:!0},B(i)),s=new vn(t,n,this.$i.W().layout,this.$i.W().localization);return s.Io(this.At()),s}}class mn{constructor(t,i,n=50){this.Ke=0,this.Ge=1,this.Je=1,this.tr=new Map,this.Qe=new Map,this.U_=t,this.q_=i,this.ir=n}Y_(t){const i=t.time,n=this.q_.cacheKey(i),s=this.tr.get(n);if(void 0!==s)return s.Z_;if(this.Ke===this.ir){const t=this.Qe.get(this.Je);this.Qe.delete(this.Je),this.tr.delete(d(t)),this.Je++,this.Ke--}const e=this.U_(t);return this.tr.set(n,{Z_:e,rr:this.Ge}),this.Qe.set(this.Ge,n),this.Ke++,this.Ge++,e}}class bn{constructor(t,i){c(t<=i,"right should be >= left"),this.X_=t,this.K_=i}Bs(){return this.X_}ui(){return this.K_}G_(){return this.K_-this.X_+1}Kr(t){return this.X_<=t&&t<=this.K_}Ch(t){return this.X_===t.Bs()&&this.K_===t.ui()}}function wn(t,i){return null===t||null===i?t===i:t.Ch(i)}class gn{constructor(){this.J_=new Map,this.tr=null,this.Q_=!1}tu(t){this.Q_=t,this.tr=null}iu(t,i){this.nu(i),this.tr=null;for(let n=i;n<t.length;++n){const i=t[n];let s=this.J_.get(i.timeWeight);void 0===s&&(s=[],this.J_.set(i.timeWeight,s)),s.push({index:n,time:i.time,weight:i.timeWeight,originalTime:i.originalTime})}}su(t,i){const n=Math.ceil(i/t);return null!==this.tr&&this.tr.eu===n||(this.tr={Ha:this.ru(n),eu:n}),this.tr.Ha}nu(t){if(0===t)return void this.J_.clear();const i=[];this.J_.forEach(((n,s)=>{t<=n[0].index?i.push(s):n.splice(Rt(n,t,(i=>i.index<t)),1/0)}));for(const t of i)this.J_.delete(t)}ru(t){let i=[];for(const n of Array.from(this.J_.keys()).sort(((t,i)=>i-t))){if(!this.J_.get(n))continue;const s=i;i=[];const e=s.length;let r=0;const h=d(this.J_.get(n)),l=h.length;let a=1/0,o=-1/0;for(let n=0;n<l;n++){const l=h[n],_=l.index;for(;r<e;){const t=s[r],n=t.index;if(!(n<_)){a=n;break}r++,i.push(t),o=n,a=1/0}if(a-_>=t&&_-o>=t)i.push(l),o=_;else if(this.Q_)return s}for(;r<e;r++)i.push(s[r])}return i}}class Mn{constructor(t){this.hu=t}lu(){return null===this.hu?null:new bn(Math.floor(this.hu.Bs()),Math.ceil(this.hu.ui()))}au(){return this.hu}static ou(){return new Mn(null)}}function xn(t,i){return t.weight>i.weight?t:i}class Sn{constructor(t,i,n,s){this.__=0,this._u=null,this.uu=[],this.Mo=null,this.wo=null,this.cu=new gn,this.du=new Map,this.fu=Mn.ou(),this.vu=!0,this.pu=new C,this.mu=new C,this.bu=new C,this.wu=null,this.gu=null,this.Mu=[],this.cn=i,this.yo=n,this.xu=i.rightOffset,this.Su=i.barSpacing,this.$i=t,this.q_=s,this.ku(),this.cu.tu(i.uniformDistribution)}W(){return this.cn}yu(t){T(this.yo,t),this.Cu(),this.ku()}$h(t,i){var n;T(this.cn,t),this.cn.fixLeftEdge&&this.Tu(),this.cn.fixRightEdge&&this.Pu(),void 0!==t.barSpacing&&this.$i.Gn(t.barSpacing),void 0!==t.rightOffset&&this.$i.Jn(t.rightOffset),void 0!==t.minBarSpacing&&this.$i.Gn(null!==(n=t.barSpacing)&&void 0!==n?n:this.Su),this.Cu(),this.ku(),this.bu.m()}mn(t){var i,n;return null!==(n=null===(i=this.uu[t])||void 0===i?void 0:i.time)&&void 0!==n?n:null}Ui(t){var i;return null!==(i=this.uu[t])&&void 0!==i?i:null}Oa(t,i){if(this.uu.length<1)return null;if(this.q_.key(t)>this.q_.key(this.uu[this.uu.length-1].time))return i?this.uu.length-1:null;const n=Rt(this.uu,this.q_.key(t),((t,i)=>this.q_.key(t.time)<i));return this.q_.key(t)<this.q_.key(this.uu[n].time)?i?n:null:n}Ni(){return 0===this.__||0===this.uu.length||null===this._u}Da(){return this.uu.length>0}Xs(){return this.Ru(),this.fu.lu()}Du(){return this.Ru(),this.fu.au()}Ou(){const t=this.Xs();if(null===t)return null;const i={from:t.Bs(),to:t.ui()};return this.Bu(i)}Bu(t){const i=Math.round(t.from),n=Math.round(t.to),s=f(this.Vu()),e=f(this.Au());return{from:f(this.Ui(Math.max(s,i))),to:f(this.Ui(Math.min(e,n)))}}zu(t){return{from:f(this.Oa(t.from,!0)),to:f(this.Oa(t.to,!0))}}Hi(){return this.__}S_(t){if(!isFinite(t)||t<=0)return;if(this.__===t)return;const i=this.Du(),n=this.__;if(this.__=t,this.vu=!0,this.cn.lockVisibleTimeRangeOnResize&&0!==n){const i=this.Su*t/n;this.Su=i}if(this.cn.fixLeftEdge&&null!==i&&i.Bs()<=0){const i=n-t;this.xu-=Math.round(i/this.Su)+1,this.vu=!0}this.Eu(),this.Iu()}zt(t){if(this.Ni()||!R(t))return 0;const i=this.Lu()+this.xu-t;return this.__-(i+.5)*this.Su-1}Qs(t,i){const n=this.Lu(),s=void 0===i?0:i.from,e=void 0===i?t.length:i.to;for(let i=s;i<e;i++){const s=t[i].ot,e=n+this.xu-s,r=this.__-(e+.5)*this.Su-1;t[i].nt=r}}Nu(t){return Math.ceil(this.Fu(t))}Jn(t){this.vu=!0,this.xu=t,this.Iu(),this.$i.Wu(),this.$i.Uh()}le(){return this.Su}Gn(t){this.ju(t),this.Iu(),this.$i.Wu(),this.$i.Uh()}Hu(){return this.xu}Ha(){if(this.Ni())return null;if(null!==this.gu)return this.gu;const t=this.Su,i=5*(this.$i.W().layout.fontSize+4)/8*(this.cn.tickMarkMaxCharacterLength||8),n=Math.round(i/t),s=f(this.Xs()),e=Math.max(s.Bs(),s.Bs()-n),r=Math.max(s.ui(),s.ui()-n),h=this.cu.su(t,i),l=this.Vu()+n,a=this.Au()-n,o=this.$u(),_=this.cn.fixLeftEdge||o,u=this.cn.fixRightEdge||o;let c=0;for(const t of h){if(!(e<=t.index&&t.index<=r))continue;let n;c<this.Mu.length?(n=this.Mu[c],n.coord=this.zt(t.index),n.label=this.Uu(t),n.weight=t.weight):(n={needAlignCoordinate:!1,coord:this.zt(t.index),label:this.Uu(t),weight:t.weight},this.Mu.push(n)),this.Su>i/2&&!o?n.needAlignCoordinate=!1:n.needAlignCoordinate=_&&t.index<=l||u&&t.index>=a,c++}return this.Mu.length=c,this.gu=this.Mu,this.Mu}qu(){this.vu=!0,this.Gn(this.cn.barSpacing),this.Jn(this.cn.rightOffset)}Yu(t){this.vu=!0,this._u=t,this.Iu(),this.Tu()}Zu(t,i){const n=this.Fu(t),s=this.le(),e=s+i*(s/10);this.Gn(e),this.cn.rightBarStaysOnScroll||this.Jn(this.Hu()+(n-this.Fu(t)))}Go(t){this.Mo&&this.n_(),null===this.wo&&null===this.wu&&(this.Ni()||(this.wo=t,this.Xu()))}Jo(t){if(null===this.wu)return;const i=gt(this.__-t,0,this.__),n=gt(this.__-f(this.wo),0,this.__);0!==i&&0!==n&&this.Gn(this.wu.le*i/n)}Qo(){null!==this.wo&&(this.wo=null,this.Ku())}t_(t){null===this.Mo&&null===this.wu&&(this.Ni()||(this.Mo=t,this.Xu()))}i_(t){if(null===this.Mo)return;const i=(this.Mo-t)/this.le();this.xu=f(this.wu).Hu+i,this.vu=!0,this.Iu()}n_(){null!==this.Mo&&(this.Mo=null,this.Ku())}Gu(){this.Ju(this.cn.rightOffset)}Ju(t,i=400){if(!isFinite(t))throw new RangeError("offset is required and must be finite number");if(!isFinite(i)||i<=0)throw new RangeError("animationDuration (optional) must be finite positive number");const n=this.xu,s=performance.now();this.$i.Zn({Qu:t=>(t-s)/i>=1,tc:e=>{const r=(e-s)/i;return r>=1?t:n+(t-n)*r}})}bt(t,i){this.vu=!0,this.uu=t,this.cu.iu(t,i),this.Iu()}nc(){return this.pu}sc(){return this.mu}ec(){return this.bu}Lu(){return this._u||0}rc(t){const i=t.G_();this.ju(this.__/i),this.xu=t.ui()-this.Lu(),this.Iu(),this.vu=!0,this.$i.Wu(),this.$i.Uh()}hc(){const t=this.Vu(),i=this.Au();null!==t&&null!==i&&this.rc(new bn(t,i+this.cn.rightOffset))}lc(t){const i=new bn(t.from,t.to);this.rc(i)}qi(t){return void 0!==this.yo.timeFormatter?this.yo.timeFormatter(t.originalTime):this.q_.formatHorzItem(t.time)}$u(){const{handleScroll:t,handleScale:i}=this.$i.W();return!(t.horzTouchDrag||t.mouseWheel||t.pressedMouseMove||t.vertTouchDrag||i.axisDoubleClickReset.time||i.axisPressedMouseMove.time||i.mouseWheel||i.pinch)}Vu(){return 0===this.uu.length?null:0}Au(){return 0===this.uu.length?null:this.uu.length-1}ac(t){return(this.__-1-t)/this.Su}Fu(t){const i=this.ac(t),n=this.Lu()+this.xu-i;return Math.round(1e6*n)/1e6}ju(t){const i=this.Su;this.Su=t,this.Eu(),i!==this.Su&&(this.vu=!0,this.oc())}Ru(){if(!this.vu)return;if(this.vu=!1,this.Ni())return void this._c(Mn.ou());const t=this.Lu(),i=this.__/this.Su,n=this.xu+t,s=new bn(n-i+1,n);this._c(new Mn(s))}Eu(){const t=this.uc();if(this.Su<t&&(this.Su=t,this.vu=!0),0!==this.__){const t=.5*this.__;this.Su>t&&(this.Su=t,this.vu=!0)}}uc(){return this.cn.fixLeftEdge&&this.cn.fixRightEdge&&0!==this.uu.length?this.__/this.uu.length:this.cn.minBarSpacing}Iu(){const t=this.cc();null!==t&&this.xu<t&&(this.xu=t,this.vu=!0);const i=this.dc();this.xu>i&&(this.xu=i,this.vu=!0)}cc(){const t=this.Vu(),i=this._u;if(null===t||null===i)return null;return t-i-1+(this.cn.fixLeftEdge?this.__/this.Su:Math.min(2,this.uu.length))}dc(){return this.cn.fixRightEdge?0:this.__/this.Su-Math.min(2,this.uu.length)}Xu(){this.wu={le:this.le(),Hu:this.Hu()}}Ku(){this.wu=null}Uu(t){let i=this.du.get(t.weight);return void 0===i&&(i=new mn((t=>this.fc(t)),this.q_),this.du.set(t.weight,i)),i.Y_(t)}fc(t){return this.q_.formatTickmark(t,this.yo)}_c(t){const i=this.fu;this.fu=t,wn(i.lu(),this.fu.lu())||this.pu.m(),wn(i.au(),this.fu.au())||this.mu.m(),this.oc()}oc(){this.gu=null}Cu(){this.oc(),this.du.clear()}ku(){this.q_.updateFormatter(this.yo)}Tu(){if(!this.cn.fixLeftEdge)return;const t=this.Vu();if(null===t)return;const i=this.Xs();if(null===i)return;const n=i.Bs()-t;if(n<0){const t=this.xu-n-1;this.Jn(t)}this.Eu()}Pu(){this.Iu(),this.Eu()}}class kn{X(t,i,n){t.useMediaCoordinateSpace((t=>this.K(t,i,n)))}gl(t,i,n){t.useMediaCoordinateSpace((t=>this.vc(t,i,n)))}vc(t,i,n){}}class yn extends kn{constructor(t){super(),this.mc=new Map,this.Et=t}K(t){}vc(t){if(!this.Et.yt)return;const{context:i,mediaSize:n}=t;let s=0;for(const t of this.Et.bc){if(0===t.Kt.length)continue;i.font=t.R;const e=this.wc(i,t.Kt);e>n.width?t.Zu=n.width/e:t.Zu=1,s+=t.gc*t.Zu}let e=0;switch(this.Et.Mc){case"top":e=0;break;case"center":e=Math.max((n.height-s)/2,0);break;case"bottom":e=Math.max(n.height-s,0)}i.fillStyle=this.Et.O;for(const t of this.Et.bc){i.save();let s=0;switch(this.Et.xc){case"left":i.textAlign="left",s=t.gc/2;break;case"center":i.textAlign="center",s=n.width/2;break;case"right":i.textAlign="right",s=n.width-1-t.gc/2}i.translate(s,e),i.textBaseline="top",i.font=t.R,i.scale(t.Zu,t.Zu),i.fillText(t.Kt,0,t.Sc),i.restore(),e+=t.gc*t.Zu}}wc(t,i){const n=this.kc(t.font);let s=n.get(i);return void 0===s&&(s=t.measureText(i).width,n.set(i,s)),s}kc(t){let i=this.mc.get(t);return void 0===i&&(i=new Map,this.mc.set(t,i)),i}}class Cn{constructor(t){this.ft=!0,this.Ft={yt:!1,O:"",bc:[],Mc:"center",xc:"center"},this.Wt=new yn(this.Ft),this.jt=t}bt(){this.ft=!0}gt(){return this.ft&&(this.Mt(),this.ft=!1),this.Wt}Mt(){const t=this.jt.W(),i=this.Ft;i.yt=t.visible,i.yt&&(i.O=t.color,i.xc=t.horzAlign,i.Mc=t.vertAlign,i.bc=[{Kt:t.text,R:E(t.fontSize,t.fontFamily,t.fontStyle),gc:1.2*t.fontSize,Sc:0,Zu:0}])}}class Tn extends st{constructor(t,i){super(),this.cn=i,this.wn=new Cn(this)}Rn(){return[]}Pn(){return[this.wn]}W(){return this.cn}On(){this.wn.bt()}}var Pn,Rn,Dn,On,Bn;!function(t){t[t.OnTouchEnd=0]="OnTouchEnd",t[t.OnNextTap=1]="OnNextTap"}(Pn||(Pn={}));class Vn{constructor(t,i,n){this.yc=[],this.Cc=[],this.__=0,this.Tc=null,this.Pc=new C,this.Rc=new C,this.Dc=null,this.Oc=t,this.cn=i,this.q_=n,this.Bc=new I(this),this.yl=new Sn(this,i.timeScale,this.cn.localization,n),this.vt=new rt(this,i.crosshair),this.Vc=new Zi(i.crosshair),this.Ac=new Tn(this,i.watermark),this.zc(),this.yc[0].x_(2e3),this.Ec=this.Ic(0),this.Lc=this.Ic(1)}Kl(){this.Nc(lt.es())}Uh(){this.Nc(lt.ss())}oa(){this.Nc(new lt(1))}Gl(t){const i=this.Fc(t);this.Nc(i)}Wc(){return this.Tc}jc(t){const i=this.Tc;this.Tc=t,null!==i&&this.Gl(i.Hc),null!==t&&this.Gl(t.Hc)}W(){return this.cn}$h(t){T(this.cn,t),this.yc.forEach((i=>i.b_(t))),void 0!==t.timeScale&&this.yl.$h(t.timeScale),void 0!==t.localization&&this.yl.yu(t.localization),(t.leftPriceScale||t.rightPriceScale)&&this.Pc.m(),this.Ec=this.Ic(0),this.Lc=this.Ic(1),this.Kl()}$c(t,i){if("left"===t)return void this.$h({leftPriceScale:i});if("right"===t)return void this.$h({rightPriceScale:i});const n=this.Uc(t);null!==n&&(n.Dt.$h(i),this.Pc.m())}Uc(t){for(const i of this.yc){const n=i.w_(t);if(null!==n)return{Ht:i,Dt:n}}return null}St(){return this.yl}qc(){return this.yc}Yc(){return this.Ac}Zc(){return this.vt}Xc(){return this.Rc}Kc(t,i){t.Io(i),this.Wu()}S_(t){this.__=t,this.yl.S_(this.__),this.yc.forEach((i=>i.S_(t))),this.Wu()}zc(t){const i=new pn(this.yl,this);void 0!==t?this.yc.splice(t,0,i):this.yc.push(i);const n=void 0===t?this.yc.length-1:t,s=lt.es();return s.Nn(n,{Fn:0,Wn:!0}),this.Nc(s),i}O_(t,i,n){t.O_(i,n)}B_(t,i,n){t.B_(i,n),this.Jl(),this.Nc(this.Gc(t,2))}V_(t,i){t.V_(i),this.Nc(this.Gc(t,2))}A_(t,i,n){i.Oo()||t.A_(i,n)}z_(t,i,n){i.Oo()||(t.z_(i,n),this.Jl(),this.Nc(this.Gc(t,2)))}E_(t,i){i.Oo()||(t.E_(i),this.Nc(this.Gc(t,2)))}L_(t,i){t.L_(i),this.Nc(this.Gc(t,2))}Jc(t){this.yl.Go(t)}Qc(t,i){const n=this.St();if(n.Ni()||0===i)return;const s=n.Hi();t=Math.max(1,Math.min(t,s)),n.Zu(t,i),this.Wu()}td(t){this.nd(0),this.sd(t),this.ed()}rd(t){this.yl.Jo(t),this.Wu()}hd(){this.yl.Qo(),this.Uh()}nd(t){this.yl.t_(t)}sd(t){this.yl.i_(t),this.Wu()}ed(){this.yl.n_(),this.Uh()}wt(){return this.Cc}ld(t,i,n,s,e){this.vt.gn(t,i);let r=NaN,h=this.yl.Nu(t);const l=this.yl.Xs();null!==l&&(h=Math.min(Math.max(l.Bs(),h),l.ui()));const a=s.vn(),o=a.Ct();null!==o&&(r=a.pn(i,o)),r=this.Vc.Ba(r,h,s),this.vt.kn(h,r,s),this.oa(),e||this.Rc.m(this.vt.xt(),{x:t,y:i},n)}ad(t,i,n){const s=n.vn(),e=s.Ct(),r=s.Rt(t,f(e)),h=this.yl.Oa(i,!0),l=this.yl.zt(f(h));this.ld(l,r,null,n,!0)}od(t){this.Zc().Cn(),this.oa(),t||this.Rc.m(null,null,null)}Jl(){const t=this.vt.Ht();if(null!==t){const i=this.vt.xn(),n=this.vt.Sn();this.ld(i,n,null,t)}this.vt.On()}_d(t,i,n){const s=this.yl.mn(0);void 0!==i&&void 0!==n&&this.yl.bt(i,n);const e=this.yl.mn(0),r=this.yl.Lu(),h=this.yl.Xs();if(null!==h&&null!==s&&null!==e){const i=h.Kr(r),l=this.q_.key(s)>this.q_.key(e),a=null!==t&&t>r&&!l,o=this.yl.W().allowShiftVisibleRangeOnWhitespaceReplacement,_=i&&(!(void 0===n)||o)&&this.yl.W().shiftVisibleRangeOnNewBar;if(a&&!_){const i=t-r;this.yl.Jn(this.yl.Hu()-i)}}this.yl.Yu(t)}ia(t){null!==t&&t.F_()}dr(t){const i=this.yc.find((i=>i.Uo().includes(t)));return void 0===i?null:i}Wu(){this.Ac.On(),this.yc.forEach((t=>t.F_())),this.Jl()}S(){this.yc.forEach((t=>t.S())),this.yc.length=0,this.cn.localization.priceFormatter=void 0,this.cn.localization.percentageFormatter=void 0,this.cn.localization.timeFormatter=void 0}ud(){return this.Bc}br(){return this.Bc.W()}g_(){return this.Pc}dd(t,i,n){const s=this.yc[0],e=this.fd(i,t,s,n);return this.Cc.push(e),1===this.Cc.length?this.Kl():this.Uh(),e}vd(t){const i=this.dr(t),n=this.Cc.indexOf(t);c(-1!==n,"Series not found"),this.Cc.splice(n,1),f(i).Zo(t),t.S&&t.S()}Xl(t,i){const n=f(this.dr(t));n.Zo(t);const s=this.Uc(i);if(null===s){const s=t.Xi();n.qo(t,i,s)}else{const e=s.Ht===n?t.Xi():void 0;s.Ht.qo(t,i,e)}}hc(){const t=lt.ss();t.$n(),this.Nc(t)}pd(t){const i=lt.ss();i.Yn(t),this.Nc(i)}Kn(){const t=lt.ss();t.Kn(),this.Nc(t)}Gn(t){const i=lt.ss();i.Gn(t),this.Nc(i)}Jn(t){const i=lt.ss();i.Jn(t),this.Nc(i)}Zn(t){const i=lt.ss();i.Zn(t),this.Nc(i)}Un(){const t=lt.ss();t.Un(),this.Nc(t)}md(){return this.cn.rightPriceScale.visible?"right":"left"}bd(){return this.Lc}q(){return this.Ec}Vt(t){const i=this.Lc,n=this.Ec;if(i===n)return i;if(t=Math.max(0,Math.min(100,Math.round(100*t))),null===this.Dc||this.Dc.Ps!==n||this.Dc.Rs!==i)this.Dc={Ps:n,Rs:i,wd:new Map};else{const i=this.Dc.wd.get(t);if(void 0!==i)return i}const s=function(t,i,n){const[s,e,r,h]=S(t),[l,a,o,_]=S(i),u=[m(s+n*(l-s)),m(e+n*(a-e)),m(r+n*(o-r)),b(h+n*(_-h))];return`rgba(${u[0]}, ${u[1]}, ${u[2]}, ${u[3]})`}(n,i,t/100);return this.Dc.wd.set(t,s),s}Gc(t,i){const n=new lt(i);if(null!==t){const s=this.yc.indexOf(t);n.Nn(s,{Fn:i})}return n}Fc(t,i){return void 0===i&&(i=2),this.Gc(this.dr(t),i)}Nc(t){this.Oc&&this.Oc(t),this.yc.forEach((t=>t.j_().qh().bt()))}fd(t,i,n,s){const e=new Yi(this,t,i,n,s),r=void 0!==t.priceScaleId?t.priceScaleId:this.md();return n.qo(e,r),ht(r)||e.$h(t),e}Ic(t){const i=this.cn.layout;return"gradient"===i.background.type?0===t?i.background.topColor:i.background.bottomColor:i.background.color}}function An(t){return!P(t)&&!D(t)}function zn(t){return P(t)}!function(t){t[t.Disabled=0]="Disabled",t[t.Continuous=1]="Continuous",t[t.OnDataUpdate=2]="OnDataUpdate"}(Rn||(Rn={})),function(t){t[t.LastBar=0]="LastBar",t[t.LastVisible=1]="LastVisible"}(Dn||(Dn={})),function(t){t.Solid="solid",t.VerticalGradient="gradient"}(On||(On={})),function(t){t[t.Year=0]="Year",t[t.Month=1]="Month",t[t.DayOfMonth=2]="DayOfMonth",t[t.Time=3]="Time",t[t.TimeWithSeconds=4]="TimeWithSeconds"}(Bn||(Bn={}));const En=t=>t.getUTCFullYear();function In(t,i,n){return i.replace(/yyyy/g,(t=>ot(En(t),4))(t)).replace(/yy/g,(t=>ot(En(t)%100,2))(t)).replace(/MMMM/g,((t,i)=>new Date(t.getUTCFullYear(),t.getUTCMonth(),1).toLocaleString(i,{month:"long"}))(t,n)).replace(/MMM/g,((t,i)=>new Date(t.getUTCFullYear(),t.getUTCMonth(),1).toLocaleString(i,{month:"short"}))(t,n)).replace(/MM/g,(t=>ot((t=>t.getUTCMonth()+1)(t),2))(t)).replace(/dd/g,(t=>ot((t=>t.getUTCDate())(t),2))(t))}class Ln{constructor(t="yyyy-MM-dd",i="default"){this.gd=t,this.Md=i}Y_(t){return In(t,this.gd,this.Md)}}class Nn{constructor(t){this.xd=t||"%h:%m:%s"}Y_(t){return this.xd.replace("%h",ot(t.getUTCHours(),2)).replace("%m",ot(t.getUTCMinutes(),2)).replace("%s",ot(t.getUTCSeconds(),2))}}const Fn={Sd:"yyyy-MM-dd",kd:"%h:%m:%s",yd:" ",Cd:"default"};class Wn{constructor(t={}){const i=Object.assign(Object.assign({},Fn),t);this.Td=new Ln(i.Sd,i.Cd),this.Pd=new Nn(i.kd),this.Rd=i.yd}Y_(t){return`${this.Td.Y_(t)}${this.Rd}${this.Pd.Y_(t)}`}}function jn(t){return 60*t*60*1e3}function Hn(t){return 60*t*1e3}const $n=[{Dd:(Un=1,1e3*Un),Od:10},{Dd:Hn(1),Od:20},{Dd:Hn(5),Od:21},{Dd:Hn(30),Od:22},{Dd:jn(1),Od:30},{Dd:jn(3),Od:31},{Dd:jn(6),Od:32},{Dd:jn(12),Od:33}];var Un;function qn(t,i){if(t.getUTCFullYear()!==i.getUTCFullYear())return 70;if(t.getUTCMonth()!==i.getUTCMonth())return 60;if(t.getUTCDate()!==i.getUTCDate())return 50;for(let n=$n.length-1;n>=0;--n)if(Math.floor(i.getTime()/$n[n].Dd)!==Math.floor(t.getTime()/$n[n].Dd))return $n[n].Od;return 0}function Yn(t){let i=t;if(D(t)&&(i=Xn(t)),!An(i))throw new Error("time must be of type BusinessDay");const n=new Date(Date.UTC(i.year,i.month-1,i.day,0,0,0,0));return{Bd:Math.round(n.getTime()/1e3),Vd:i}}function Zn(t){if(!zn(t))throw new Error("time must be of type isUTCTimestamp");return{Bd:t}}function Xn(t){const i=new Date(t);if(isNaN(i.getTime()))throw new Error(`Invalid date string=${t}, expected format=yyyy-mm-dd`);return{day:i.getUTCDate(),month:i.getUTCMonth()+1,year:i.getUTCFullYear()}}function Kn(t){D(t.time)&&(t.time=Xn(t.time))}class Gn{options(){return this.cn}setOptions(t){this.cn=t,this.updateFormatter(t.localization)}preprocessData(t){Array.isArray(t)?function(t){t.forEach(Kn)}(t):Kn(t)}createConverterToInternalObj(t){return f(function(t){return 0===t.length?null:An(t[0].time)||D(t[0].time)?Yn:Zn}(t))}key(t){return"object"==typeof t&&"Bd"in t?t.Bd:this.key(this.convertHorzItemToInternal(t))}cacheKey(t){const i=t;return void 0===i.Vd?new Date(1e3*i.Bd).getTime():new Date(Date.UTC(i.Vd.year,i.Vd.month-1,i.Vd.day)).getTime()}convertHorzItemToInternal(t){return zn(i=t)?Zn(i):An(i)?Yn(i):Yn(Xn(i));var i}updateFormatter(t){if(!this.cn)return;const i=t.dateFormat;this.cn.timeScale.timeVisible?this.Ad=new Wn({Sd:i,kd:this.cn.timeScale.secondsVisible?"%h:%m:%s":"%h:%m",yd:"   ",Cd:t.locale}):this.Ad=new Ln(i,t.locale)}formatHorzItem(t){const i=t;return this.Ad.Y_(new Date(1e3*i.Bd))}formatTickmark(t,i){const n=function(t,i,n){switch(t){case 0:case 10:return i?n?4:3:2;case 20:case 21:case 22:case 30:case 31:case 32:case 33:return i?3:2;case 50:return 2;case 60:return 1;case 70:return 0}}(t.weight,this.cn.timeScale.timeVisible,this.cn.timeScale.secondsVisible),s=this.cn.timeScale;if(void 0!==s.tickMarkFormatter){const e=s.tickMarkFormatter(t.originalTime,n,i.locale);if(null!==e)return e}return function(t,i,n){const s={};switch(i){case 0:s.year="numeric";break;case 1:s.month="short";break;case 2:s.day="numeric";break;case 3:s.hour12=!1,s.hour="2-digit",s.minute="2-digit";break;case 4:s.hour12=!1,s.hour="2-digit",s.minute="2-digit",s.second="2-digit"}const e=void 0===t.Vd?new Date(1e3*t.Bd):new Date(Date.UTC(t.Vd.year,t.Vd.month-1,t.Vd.day));return new Date(e.getUTCFullYear(),e.getUTCMonth(),e.getUTCDate(),e.getUTCHours(),e.getUTCMinutes(),e.getUTCSeconds(),e.getUTCMilliseconds()).toLocaleString(n,s)}(t.time,n,i.locale)}maxTickMarkWeight(t){let i=t.reduce(xn,t[0]).weight;return i>30&&i<50&&(i=30),i}fillWeightsForPoints(t,i){!function(t,i=0){if(0===t.length)return;let n=0===i?null:t[i-1].time.Bd,s=null!==n?new Date(1e3*n):null,e=0;for(let r=i;r<t.length;++r){const i=t[r],h=new Date(1e3*i.time.Bd);null!==s&&(i.timeWeight=qn(h,s)),e+=i.time.Bd-(n||i.time.Bd),n=i.time.Bd,s=h}if(0===i&&t.length>1){const i=Math.ceil(e/(t.length-1)),n=new Date(1e3*(t[0].time.Bd-i));t[0].timeWeight=qn(new Date(1e3*t[0].time.Bd),n)}}(t,i)}static zd(t){return T({localization:{dateFormat:"dd MMM 'yy"}},null!=t?t:{})}}function Jn(t){var i=t.width,n=t.height;if(i<0)throw new Error("Negative width is not allowed for Size");if(n<0)throw new Error("Negative height is not allowed for Size");return{width:i,height:n}}function Qn(t,i){return t.width===i.width&&t.height===i.height}var ts=function(){function t(t){var i=this;this._resolutionListener=function(){return i._onResolutionChanged()},this._resolutionMediaQueryList=null,this._observers=[],this._window=t,this._installResolutionListener()}return t.prototype.dispose=function(){this._uninstallResolutionListener(),this._window=null},Object.defineProperty(t.prototype,"value",{get:function(){return this._window.devicePixelRatio},enumerable:!1,configurable:!0}),t.prototype.subscribe=function(t){var i=this,n={next:t};return this._observers.push(n),{unsubscribe:function(){i._observers=i._observers.filter((function(t){return t!==n}))}}},t.prototype._installResolutionListener=function(){if(null!==this._resolutionMediaQueryList)throw new Error("Resolution listener is already installed");var t=this._window.devicePixelRatio;this._resolutionMediaQueryList=this._window.matchMedia("all and (resolution: ".concat(t,"dppx)")),this._resolutionMediaQueryList.addListener(this._resolutionListener)},t.prototype._uninstallResolutionListener=function(){null!==this._resolutionMediaQueryList&&(this._resolutionMediaQueryList.removeListener(this._resolutionListener),this._resolutionMediaQueryList=null)},t.prototype._reinstallResolutionListener=function(){this._uninstallResolutionListener(),this._installResolutionListener()},t.prototype._onResolutionChanged=function(){var t=this;this._observers.forEach((function(i){return i.next(t._window.devicePixelRatio)})),this._reinstallResolutionListener()},t}();var is=function(){function t(t,i,n){var s;this._canvasElement=null,this._bitmapSizeChangedListeners=[],this._suggestedBitmapSize=null,this._suggestedBitmapSizeChangedListeners=[],this._devicePixelRatioObservable=null,this._canvasElementResizeObserver=null,this._canvasElement=t,this._canvasElementClientSize=Jn({width:this._canvasElement.clientWidth,height:this._canvasElement.clientHeight}),this._transformBitmapSize=null!=i?i:function(t){return t},this._allowResizeObserver=null===(s=null==n?void 0:n.allowResizeObserver)||void 0===s||s,this._chooseAndInitObserver()}return t.prototype.dispose=function(){var t,i;if(null===this._canvasElement)throw new Error("Object is disposed");null===(t=this._canvasElementResizeObserver)||void 0===t||t.disconnect(),this._canvasElementResizeObserver=null,null===(i=this._devicePixelRatioObservable)||void 0===i||i.dispose(),this._devicePixelRatioObservable=null,this._suggestedBitmapSizeChangedListeners.length=0,this._bitmapSizeChangedListeners.length=0,this._canvasElement=null},Object.defineProperty(t.prototype,"canvasElement",{get:function(){if(null===this._canvasElement)throw new Error("Object is disposed");return this._canvasElement},enumerable:!1,configurable:!0}),Object.defineProperty(t.prototype,"canvasElementClientSize",{get:function(){return this._canvasElementClientSize},enumerable:!1,configurable:!0}),Object.defineProperty(t.prototype,"bitmapSize",{get:function(){return Jn({width:this.canvasElement.width,height:this.canvasElement.height})},enumerable:!1,configurable:!0}),t.prototype.resizeCanvasElement=function(t){this._canvasElementClientSize=Jn(t),this.canvasElement.style.width="".concat(this._canvasElementClientSize.width,"px"),this.canvasElement.style.height="".concat(this._canvasElementClientSize.height,"px"),this._invalidateBitmapSize()},t.prototype.subscribeBitmapSizeChanged=function(t){this._bitmapSizeChangedListeners.push(t)},t.prototype.unsubscribeBitmapSizeChanged=function(t){this._bitmapSizeChangedListeners=this._bitmapSizeChangedListeners.filter((function(i){return i!==t}))},Object.defineProperty(t.prototype,"suggestedBitmapSize",{get:function(){return this._suggestedBitmapSize},enumerable:!1,configurable:!0}),t.prototype.subscribeSuggestedBitmapSizeChanged=function(t){this._suggestedBitmapSizeChangedListeners.push(t)},t.prototype.unsubscribeSuggestedBitmapSizeChanged=function(t){this._suggestedBitmapSizeChangedListeners=this._suggestedBitmapSizeChangedListeners.filter((function(i){return i!==t}))},t.prototype.applySuggestedBitmapSize=function(){if(null!==this._suggestedBitmapSize){var t=this._suggestedBitmapSize;this._suggestedBitmapSize=null,this._resizeBitmap(t),this._emitSuggestedBitmapSizeChanged(t,this._suggestedBitmapSize)}},t.prototype._resizeBitmap=function(t){var i=this.bitmapSize;Qn(i,t)||(this.canvasElement.width=t.width,this.canvasElement.height=t.height,this._emitBitmapSizeChanged(i,t))},t.prototype._emitBitmapSizeChanged=function(t,i){var n=this;this._bitmapSizeChangedListeners.forEach((function(s){return s.call(n,t,i)}))},t.prototype._suggestNewBitmapSize=function(t){var i=this._suggestedBitmapSize,n=Jn(this._transformBitmapSize(t,this._canvasElementClientSize)),s=Qn(this.bitmapSize,n)?null:n;null===i&&null===s||null!==i&&null!==s&&Qn(i,s)||(this._suggestedBitmapSize=s,this._emitSuggestedBitmapSizeChanged(i,s))},t.prototype._emitSuggestedBitmapSizeChanged=function(t,i){var n=this;this._suggestedBitmapSizeChangedListeners.forEach((function(s){return s.call(n,t,i)}))},t.prototype._chooseAndInitObserver=function(){var t=this;this._allowResizeObserver?new Promise((function(t){var i=new ResizeObserver((function(n){t(n.every((function(t){return"devicePixelContentBoxSize"in t}))),i.disconnect()}));i.observe(document.body,{box:"device-pixel-content-box"})})).catch((function(){return!1})).then((function(i){return i?t._initResizeObserver():t._initDevicePixelRatioObservable()})):this._initDevicePixelRatioObservable()},t.prototype._initDevicePixelRatioObservable=function(){var t=this;if(null!==this._canvasElement){var i=ns(this._canvasElement);if(null===i)throw new Error("No window is associated with the canvas");this._devicePixelRatioObservable=function(t){return new ts(t)}(i),this._devicePixelRatioObservable.subscribe((function(){return t._invalidateBitmapSize()})),this._invalidateBitmapSize()}},t.prototype._invalidateBitmapSize=function(){var t,i;if(null!==this._canvasElement){var n=ns(this._canvasElement);if(null!==n){var s=null!==(i=null===(t=this._devicePixelRatioObservable)||void 0===t?void 0:t.value)&&void 0!==i?i:n.devicePixelRatio,e=this._canvasElement.getClientRects(),r=void 0!==e[0]?function(t,i){return Jn({width:Math.round(t.left*i+t.width*i)-Math.round(t.left*i),height:Math.round(t.top*i+t.height*i)-Math.round(t.top*i)})}(e[0],s):Jn({width:this._canvasElementClientSize.width*s,height:this._canvasElementClientSize.height*s});this._suggestNewBitmapSize(r)}}},t.prototype._initResizeObserver=function(){var t=this;null!==this._canvasElement&&(this._canvasElementResizeObserver=new ResizeObserver((function(i){var n=i.find((function(i){return i.target===t._canvasElement}));if(n&&n.devicePixelContentBoxSize&&n.devicePixelContentBoxSize[0]){var s=n.devicePixelContentBoxSize[0],e=Jn({width:s.inlineSize,height:s.blockSize});t._suggestNewBitmapSize(e)}})),this._canvasElementResizeObserver.observe(this._canvasElement,{box:"device-pixel-content-box"}))},t}();function ns(t){return t.ownerDocument.defaultView}var ss=function(){function t(t,i,n){if(0===i.width||0===i.height)throw new TypeError("Rendering target could only be created on a media with positive width and height");if(this._mediaSize=i,0===n.width||0===n.height)throw new TypeError("Rendering target could only be created using a bitmap with positive integer width and height");this._bitmapSize=n,this._context=t}return t.prototype.useMediaCoordinateSpace=function(t){try{return this._context.save(),this._context.setTransform(1,0,0,1,0,0),this._context.scale(this._horizontalPixelRatio,this._verticalPixelRatio),t({context:this._context,mediaSize:this._mediaSize})}finally{this._context.restore()}},t.prototype.useBitmapCoordinateSpace=function(t){try{return this._context.save(),this._context.setTransform(1,0,0,1,0,0),t({context:this._context,mediaSize:this._mediaSize,bitmapSize:this._bitmapSize,horizontalPixelRatio:this._horizontalPixelRatio,verticalPixelRatio:this._verticalPixelRatio})}finally{this._context.restore()}},Object.defineProperty(t.prototype,"_horizontalPixelRatio",{get:function(){return this._bitmapSize.width/this._mediaSize.width},enumerable:!1,configurable:!0}),Object.defineProperty(t.prototype,"_verticalPixelRatio",{get:function(){return this._bitmapSize.height/this._mediaSize.height},enumerable:!1,configurable:!0}),t}();function es(t,i){var n=t.canvasElementClientSize;if(0===n.width||0===n.height)return null;var s=t.bitmapSize;if(0===s.width||0===s.height)return null;var e=t.canvasElement.getContext("2d",i);return null===e?null:new ss(e,n,s)}const rs="undefined"!=typeof window;function hs(){return!!rs&&window.navigator.userAgent.toLowerCase().indexOf("firefox")>-1}function ls(){return!!rs&&/iPhone|iPad|iPod/.test(window.navigator.platform)}function as(t){return t+t%2}function os(t,i){return t.Ed-i.Ed}function _s(t,i,n){const s=(t.Ed-i.Ed)/(t.ot-i.ot);return Math.sign(s)*Math.min(Math.abs(s),n)}class us{constructor(t,i,n,s){this.Id=null,this.Ld=null,this.Nd=null,this.Fd=null,this.Wd=null,this.jd=0,this.Hd=0,this.$d=t,this.Ud=i,this.qd=n,this.rs=s}Yd(t,i){if(null!==this.Id){if(this.Id.ot===i)return void(this.Id.Ed=t);if(Math.abs(this.Id.Ed-t)<this.rs)return}this.Fd=this.Nd,this.Nd=this.Ld,this.Ld=this.Id,this.Id={ot:i,Ed:t}}Or(t,i){if(null===this.Id||null===this.Ld)return;if(i-this.Id.ot>50)return;let n=0;const s=_s(this.Id,this.Ld,this.Ud),e=os(this.Id,this.Ld),r=[s],h=[e];if(n+=e,null!==this.Nd){const t=_s(this.Ld,this.Nd,this.Ud);if(Math.sign(t)===Math.sign(s)){const i=os(this.Ld,this.Nd);if(r.push(t),h.push(i),n+=i,null!==this.Fd){const t=_s(this.Nd,this.Fd,this.Ud);if(Math.sign(t)===Math.sign(s)){const i=os(this.Nd,this.Fd);r.push(t),h.push(i),n+=i}}}}let l=0;for(let t=0;t<r.length;++t)l+=h[t]/n*r[t];Math.abs(l)<this.$d||(this.Wd={Ed:t,ot:i},this.Hd=l,this.jd=function(t,i){const n=Math.log(i);return Math.log(1*n/-t)/n}(Math.abs(l),this.qd))}tc(t){const i=f(this.Wd),n=t-i.ot;return i.Ed+this.Hd*(Math.pow(this.qd,n)-1)/Math.log(this.qd)}Qu(t){return null===this.Wd||this.Zd(t)===this.jd}Zd(t){const i=t-f(this.Wd).ot;return Math.min(i,this.jd)}}class cs{constructor(t,i){this.Xd=void 0,this.Kd=void 0,this.Gd=void 0,this.en=!1,this.Jd=t,this.Qd=i,this.tf()}bt(){this.tf()}if(){this.Xd&&this.Jd.removeChild(this.Xd),this.Kd&&this.Jd.removeChild(this.Kd),this.Xd=void 0,this.Kd=void 0}nf(){return this.en!==this.sf()||this.Gd!==this.ef()}ef(){return k(S(this.Qd.W().layout.textColor))>160?"dark":"light"}sf(){return this.Qd.W().layout.attributionLogo}rf(){const t=new URL(location.href);return t.hostname?"&utm_source="+t.hostname+t.pathname:""}tf(){this.nf()&&(this.if(),this.en=this.sf(),this.en&&(this.Gd=this.ef(),this.Kd=document.createElement("style"),this.Kd.innerText="a#tv-attr-logo{--fill:#131722;--stroke:#fff;position:absolute;left:10px;bottom:10px;height:19px;width:35px;margin:0;padding:0;border:0;z-index:3;}a#tv-attr-logo[data-dark]{--fill:#D1D4DC;--stroke:#131722;}",this.Xd=document.createElement("a"),this.Xd.href=`https://www.tradingview.com/?utm_medium=lwc-link&utm_campaign=lwc-chart${this.rf()}`,this.Xd.title="Charting by TradingView",this.Xd.id="tv-attr-logo",this.Xd.target="_blank",this.Xd.innerHTML='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 35 19" width="35" height="19" fill="none"><g fill-rule="evenodd" clip-path="url(#a)" clip-rule="evenodd"><path fill="var(--stroke)" d="M2 0H0v10h6v9h21.4l.5-1.3 6-15 1-2.7H23.7l-.5 1.3-.2.6a5 5 0 0 0-7-.9V0H2Zm20 17h4l5.2-13 .8-2h-7l-1 2.5-.2.5-1.5 3.8-.3.7V17Zm-.8-10a3 3 0 0 0 .7-2.7A3 3 0 1 0 16.8 7h4.4ZM14 7V2H2v6h6v9h4V7h2Z"/><path fill="var(--fill)" d="M14 2H2v6h6v9h6V2Zm12 15h-7l6-15h7l-6 15Zm-7-9a3 3 0 1 0 0-6 3 3 0 0 0 0 6Z"/></g><defs><clipPath id="a"><path fill="var(--stroke)" d="M0 0h35v19H0z"/></clipPath></defs></svg>',this.Xd.toggleAttribute("data-dark","dark"===this.Gd),this.Jd.appendChild(this.Kd),this.Jd.appendChild(this.Xd)))}}function ds(t,i){const n=f(t.ownerDocument).createElement("canvas");t.appendChild(n);const s=function(t,i){if("device-pixel-content-box"===i.type)return new is(t,i.transform,i.options);throw new Error("Unsupported binding target")}(n,{type:"device-pixel-content-box",options:{allowResizeObserver:!1},transform:(t,i)=>({width:Math.max(t.width,i.width),height:Math.max(t.height,i.height)})});return s.resizeCanvasElement(i),s}function fs(t){var i;t.width=1,t.height=1,null===(i=t.getContext("2d"))||void 0===i||i.clearRect(0,0,1,1)}function vs(t,i,n,s){t.gl&&t.gl(i,n,s)}function ps(t,i,n,s){t.X(i,n,s)}function ms(t,i,n,s){const e=t(n,s);for(const t of e){const n=t.gt();null!==n&&i(n)}}function bs(t){rs&&void 0!==window.chrome&&t.addEventListener("mousedown",(t=>{if(1===t.button)return t.preventDefault(),!1}))}class ws{constructor(t,i,n){this.hf=0,this.lf=null,this.af={nt:Number.NEGATIVE_INFINITY,st:Number.POSITIVE_INFINITY},this._f=0,this.uf=null,this.cf={nt:Number.NEGATIVE_INFINITY,st:Number.POSITIVE_INFINITY},this.df=null,this.ff=!1,this.vf=null,this.pf=null,this.mf=!1,this.bf=!1,this.wf=!1,this.gf=null,this.Mf=null,this.xf=null,this.Sf=null,this.kf=null,this.yf=null,this.Cf=null,this.Tf=0,this.Pf=!1,this.Rf=!1,this.Df=!1,this.Of=0,this.Bf=null,this.Vf=!ls(),this.Af=t=>{this.zf(t)},this.Ef=t=>{if(this.If(t)){const i=this.Lf(t);if(++this._f,this.uf&&this._f>1){const{Nf:n}=this.Ff(xs(t),this.cf);n<30&&!this.wf&&this.Wf(i,this.Hf.jf),this.$f()}}else{const i=this.Lf(t);if(++this.hf,this.lf&&this.hf>1){const{Nf:n}=this.Ff(xs(t),this.af);n<5&&!this.bf&&this.Uf(i,this.Hf.qf),this.Yf()}}},this.Zf=t,this.Hf=i,this.cn=n,this.Xf()}S(){null!==this.gf&&(this.gf(),this.gf=null),null!==this.Mf&&(this.Mf(),this.Mf=null),null!==this.Sf&&(this.Sf(),this.Sf=null),null!==this.kf&&(this.kf(),this.kf=null),null!==this.yf&&(this.yf(),this.yf=null),null!==this.xf&&(this.xf(),this.xf=null),this.Kf(),this.Yf()}Gf(t){this.Sf&&this.Sf();const i=this.Jf.bind(this);if(this.Sf=()=>{this.Zf.removeEventListener("mousemove",i)},this.Zf.addEventListener("mousemove",i),this.If(t))return;const n=this.Lf(t);this.Uf(n,this.Hf.Qf),this.Vf=!0}Yf(){null!==this.lf&&clearTimeout(this.lf),this.hf=0,this.lf=null,this.af={nt:Number.NEGATIVE_INFINITY,st:Number.POSITIVE_INFINITY}}$f(){null!==this.uf&&clearTimeout(this.uf),this._f=0,this.uf=null,this.cf={nt:Number.NEGATIVE_INFINITY,st:Number.POSITIVE_INFINITY}}Jf(t){if(this.Df||null!==this.pf)return;if(this.If(t))return;const i=this.Lf(t);this.Uf(i,this.Hf.tv),this.Vf=!0}iv(t){const i=ks(t.changedTouches,f(this.Bf));if(null===i)return;if(this.Of=Ss(t),null!==this.Cf)return;if(this.Rf)return;this.Pf=!0;const n=this.Ff(xs(i),f(this.pf)),{nv:s,sv:e,Nf:r}=n;if(this.mf||!(r<5)){if(!this.mf){const t=.5*s,i=e>=t&&!this.cn.ev(),n=t>e&&!this.cn.rv();i||n||(this.Rf=!0),this.mf=!0,this.wf=!0,this.Kf(),this.$f()}if(!this.Rf){const n=this.Lf(t,i);this.Wf(n,this.Hf.hv),Ms(t)}}}lv(t){if(0!==t.button)return;const i=this.Ff(xs(t),f(this.vf)),{Nf:n}=i;if(n>=5&&(this.bf=!0,this.Yf()),this.bf){const i=this.Lf(t);this.Uf(i,this.Hf.av)}}Ff(t,i){const n=Math.abs(i.nt-t.nt),s=Math.abs(i.st-t.st);return{nv:n,sv:s,Nf:n+s}}ov(t){let i=ks(t.changedTouches,f(this.Bf));if(null===i&&0===t.touches.length&&(i=t.changedTouches[0]),null===i)return;this.Bf=null,this.Of=Ss(t),this.Kf(),this.pf=null,this.yf&&(this.yf(),this.yf=null);const n=this.Lf(t,i);if(this.Wf(n,this.Hf._v),++this._f,this.uf&&this._f>1){const{Nf:t}=this.Ff(xs(i),this.cf);t<30&&!this.wf&&this.Wf(n,this.Hf.jf),this.$f()}else this.wf||(this.Wf(n,this.Hf.uv),this.Hf.uv&&Ms(t));0===this._f&&Ms(t),0===t.touches.length&&this.ff&&(this.ff=!1,Ms(t))}zf(t){if(0!==t.button)return;const i=this.Lf(t);if(this.vf=null,this.Df=!1,this.kf&&(this.kf(),this.kf=null),hs()){this.Zf.ownerDocument.documentElement.removeEventListener("mouseleave",this.Af)}if(!this.If(t))if(this.Uf(i,this.Hf.cv),++this.hf,this.lf&&this.hf>1){const{Nf:n}=this.Ff(xs(t),this.af);n<5&&!this.bf&&this.Uf(i,this.Hf.qf),this.Yf()}else this.bf||this.Uf(i,this.Hf.dv)}Kf(){null!==this.df&&(clearTimeout(this.df),this.df=null)}fv(t){if(null!==this.Bf)return;const i=t.changedTouches[0];this.Bf=i.identifier,this.Of=Ss(t);const n=this.Zf.ownerDocument.documentElement;this.wf=!1,this.mf=!1,this.Rf=!1,this.pf=xs(i),this.yf&&(this.yf(),this.yf=null);{const i=this.iv.bind(this),s=this.ov.bind(this);this.yf=()=>{n.removeEventListener("touchmove",i),n.removeEventListener("touchend",s)},n.addEventListener("touchmove",i,{passive:!1}),n.addEventListener("touchend",s,{passive:!1}),this.Kf(),this.df=setTimeout(this.vv.bind(this,t),240)}const s=this.Lf(t,i);this.Wf(s,this.Hf.pv),this.uf||(this._f=0,this.uf=setTimeout(this.$f.bind(this),500),this.cf=xs(i))}mv(t){if(0!==t.button)return;const i=this.Zf.ownerDocument.documentElement;hs()&&i.addEventListener("mouseleave",this.Af),this.bf=!1,this.vf=xs(t),this.kf&&(this.kf(),this.kf=null);{const t=this.lv.bind(this),n=this.zf.bind(this);this.kf=()=>{i.removeEventListener("mousemove",t),i.removeEventListener("mouseup",n)},i.addEventListener("mousemove",t),i.addEventListener("mouseup",n)}if(this.Df=!0,this.If(t))return;const n=this.Lf(t);this.Uf(n,this.Hf.bv),this.lf||(this.hf=0,this.lf=setTimeout(this.Yf.bind(this),500),this.af=xs(t))}Xf(){this.Zf.addEventListener("mouseenter",this.Gf.bind(this)),this.Zf.addEventListener("touchcancel",this.Kf.bind(this));{const t=this.Zf.ownerDocument,i=t=>{this.Hf.wv&&(t.composed&&this.Zf.contains(t.composedPath()[0])||t.target&&this.Zf.contains(t.target)||this.Hf.wv())};this.Mf=()=>{t.removeEventListener("touchstart",i)},this.gf=()=>{t.removeEventListener("mousedown",i)},t.addEventListener("mousedown",i),t.addEventListener("touchstart",i,{passive:!0})}ls()&&(this.xf=()=>{this.Zf.removeEventListener("dblclick",this.Ef)},this.Zf.addEventListener("dblclick",this.Ef)),this.Zf.addEventListener("mouseleave",this.gv.bind(this)),this.Zf.addEventListener("touchstart",this.fv.bind(this),{passive:!0}),bs(this.Zf),this.Zf.addEventListener("mousedown",this.mv.bind(this)),this.Mv(),this.Zf.addEventListener("touchmove",(()=>{}),{passive:!1})}Mv(){void 0===this.Hf.xv&&void 0===this.Hf.Sv&&void 0===this.Hf.kv||(this.Zf.addEventListener("touchstart",(t=>this.yv(t.touches)),{passive:!0}),this.Zf.addEventListener("touchmove",(t=>{if(2===t.touches.length&&null!==this.Cf&&void 0!==this.Hf.Sv){const i=gs(t.touches[0],t.touches[1])/this.Tf;this.Hf.Sv(this.Cf,i),Ms(t)}}),{passive:!1}),this.Zf.addEventListener("touchend",(t=>{this.yv(t.touches)})))}yv(t){1===t.length&&(this.Pf=!1),2!==t.length||this.Pf||this.ff?this.Cv():this.Tv(t)}Tv(t){const i=this.Zf.getBoundingClientRect()||{left:0,top:0};this.Cf={nt:(t[0].clientX-i.left+(t[1].clientX-i.left))/2,st:(t[0].clientY-i.top+(t[1].clientY-i.top))/2},this.Tf=gs(t[0],t[1]),void 0!==this.Hf.xv&&this.Hf.xv(),this.Kf()}Cv(){null!==this.Cf&&(this.Cf=null,void 0!==this.Hf.kv&&this.Hf.kv())}gv(t){if(this.Sf&&this.Sf(),this.If(t))return;if(!this.Vf)return;const i=this.Lf(t);this.Uf(i,this.Hf.Pv),this.Vf=!ls()}vv(t){const i=ks(t.touches,f(this.Bf));if(null===i)return;const n=this.Lf(t,i);this.Wf(n,this.Hf.Rv),this.wf=!0,this.ff=!0}If(t){return t.sourceCapabilities&&void 0!==t.sourceCapabilities.firesTouchEvents?t.sourceCapabilities.firesTouchEvents:Ss(t)<this.Of+500}Wf(t,i){i&&i.call(this.Hf,t)}Uf(t,i){i&&i.call(this.Hf,t)}Lf(t,i){const n=i||t,s=this.Zf.getBoundingClientRect()||{left:0,top:0};return{clientX:n.clientX,clientY:n.clientY,pageX:n.pageX,pageY:n.pageY,screenX:n.screenX,screenY:n.screenY,localX:n.clientX-s.left,localY:n.clientY-s.top,ctrlKey:t.ctrlKey,altKey:t.altKey,shiftKey:t.shiftKey,metaKey:t.metaKey,Dv:!t.type.startsWith("mouse")&&"contextmenu"!==t.type&&"click"!==t.type,Ov:t.type,Bv:n.target,Vv:t.view,Av:()=>{"touchstart"!==t.type&&Ms(t)}}}}function gs(t,i){const n=t.clientX-i.clientX,s=t.clientY-i.clientY;return Math.sqrt(n*n+s*s)}function Ms(t){t.cancelable&&t.preventDefault()}function xs(t){return{nt:t.pageX,st:t.pageY}}function Ss(t){return t.timeStamp||performance.now()}function ks(t,i){for(let n=0;n<t.length;++n)if(t[n].identifier===i)return t[n];return null}function ys(t){return{Hc:t.Hc,zv:{gr:t.Ev.externalId},Iv:t.Ev.cursorStyle}}function Cs(t,i,n){for(const s of t){const t=s.gt();if(null!==t&&t.wr){const e=t.wr(i,n);if(null!==e)return{Vv:s,zv:e}}}return null}function Ts(t,i){return n=>{var s,e,r,h;return(null!==(e=null===(s=n.Dt())||void 0===s?void 0:s.Pa())&&void 0!==e?e:"")!==i?[]:null!==(h=null===(r=n.da)||void 0===r?void 0:r.call(n,t))&&void 0!==h?h:[]}}function Ps(t,i,n,s){if(!t.length)return;let e=0;const r=n/2,h=t[0].At(s,!0);let l=1===i?r-(t[0].Oi()-h/2):t[0].Oi()-h/2-r;l=Math.max(0,l);for(let r=1;r<t.length;r++){const h=t[r],a=t[r-1],o=a.At(s,!1),_=h.Oi(),u=a.Oi();if(1===i?_>u-o:_<u+o){const s=u-o*i;h.Bi(s);const r=s-i*o/2;if((1===i?r<0:r>n)&&l>0){const s=1===i?-1-r:r-n,h=Math.min(s,l);for(let n=e;n<t.length;n++)t[n].Bi(t[n].Oi()+i*h);l-=h}}else e=r,l=1===i?u-o-_:_-(u+o)}}class Rs{constructor(t,i,n,s){this.Ii=null,this.Lv=null,this.Nv=!1,this.Fv=new Jt(200),this.Qr=null,this.Wv=0,this.jv=!1,this.Hv=()=>{this.jv||this.tn.$v().$t().Uh()},this.Uv=()=>{this.jv||this.tn.$v().$t().Uh()},this.tn=t,this.cn=i,this.ko=i.layout,this.Bc=n,this.qv="left"===s,this.Yv=Ts("normal",s),this.Zv=Ts("top",s),this.Xv=Ts("bottom",s),this.Kv=document.createElement("div"),this.Kv.style.height="100%",this.Kv.style.overflow="hidden",this.Kv.style.width="25px",this.Kv.style.left="0",this.Kv.style.position="relative",this.Gv=ds(this.Kv,Jn({width:16,height:16})),this.Gv.subscribeSuggestedBitmapSizeChanged(this.Hv);const e=this.Gv.canvasElement;e.style.position="absolute",e.style.zIndex="1",e.style.left="0",e.style.top="0",this.Jv=ds(this.Kv,Jn({width:16,height:16})),this.Jv.subscribeSuggestedBitmapSizeChanged(this.Uv);const r=this.Jv.canvasElement;r.style.position="absolute",r.style.zIndex="2",r.style.left="0",r.style.top="0";const h={bv:this.Qv.bind(this),pv:this.Qv.bind(this),av:this.tp.bind(this),hv:this.tp.bind(this),wv:this.ip.bind(this),cv:this.np.bind(this),_v:this.np.bind(this),qf:this.sp.bind(this),jf:this.sp.bind(this),Qf:this.ep.bind(this),Pv:this.rp.bind(this)};this.hp=new ws(this.Jv.canvasElement,h,{ev:()=>!this.cn.handleScroll.vertTouchDrag,rv:()=>!0})}S(){this.hp.S(),this.Jv.unsubscribeSuggestedBitmapSizeChanged(this.Uv),fs(this.Jv.canvasElement),this.Jv.dispose(),this.Gv.unsubscribeSuggestedBitmapSizeChanged(this.Hv),fs(this.Gv.canvasElement),this.Gv.dispose(),null!==this.Ii&&this.Ii.Ko().p(this),this.Ii=null}lp(){return this.Kv}P(){return this.ko.fontSize}ap(){const t=this.Bc.W();return this.Qr!==t.R&&(this.Fv.nr(),this.Qr=t.R),t}op(){if(null===this.Ii)return 0;let t=0;const i=this.ap(),n=f(this.Gv.canvasElement.getContext("2d"));n.save();const s=this.Ii.Ha();n.font=this._p(),s.length>0&&(t=Math.max(this.Fv.xi(n,s[0].so),this.Fv.xi(n,s[s.length-1].so)));const e=this.up();for(let i=e.length;i--;){const s=this.Fv.xi(n,e[i].Kt());s>t&&(t=s)}const r=this.Ii.Ct();if(null!==r&&null!==this.Lv&&(2!==(h=this.cn.crosshair).mode&&h.horzLine.visible&&h.horzLine.labelVisible)){const i=this.Ii.pn(1,r),s=this.Ii.pn(this.Lv.height-2,r);t=Math.max(t,this.Fv.xi(n,this.Ii.Fi(Math.floor(Math.min(i,s))+.11111111111111,r)),this.Fv.xi(n,this.Ii.Fi(Math.ceil(Math.max(i,s))-.11111111111111,r)))}var h;n.restore();const l=t||34;return as(Math.ceil(i.C+i.T+i.A+i.I+5+l))}cp(t){null!==this.Lv&&Qn(this.Lv,t)||(this.Lv=t,this.jv=!0,this.Gv.resizeCanvasElement(t),this.Jv.resizeCanvasElement(t),this.jv=!1,this.Kv.style.width=`${t.width}px`,this.Kv.style.height=`${t.height}px`)}dp(){return f(this.Lv).width}Gi(t){this.Ii!==t&&(null!==this.Ii&&this.Ii.Ko().p(this),this.Ii=t,t.Ko().l(this.fo.bind(this),this))}Dt(){return this.Ii}nr(){const t=this.tn.fp();this.tn.$v().$t().L_(t,f(this.Dt()))}vp(t){if(null===this.Lv)return;if(1!==t){this.pp(),this.Gv.applySuggestedBitmapSize();const t=es(this.Gv);null!==t&&(t.useBitmapCoordinateSpace((t=>{this.mp(t),this.ze(t)})),this.tn.bp(t,this.Xv),this.wp(t),this.tn.bp(t,this.Yv),this.gp(t))}this.Jv.applySuggestedBitmapSize();const i=es(this.Jv);null!==i&&(i.useBitmapCoordinateSpace((({context:t,bitmapSize:i})=>{t.clearRect(0,0,i.width,i.height)})),this.Mp(i),this.tn.bp(i,this.Zv))}xp(){return this.Gv.bitmapSize}Sp(t,i,n){const s=this.xp();s.width>0&&s.height>0&&t.drawImage(this.Gv.canvasElement,i,n)}bt(){var t;null===(t=this.Ii)||void 0===t||t.Ha()}Qv(t){if(null===this.Ii||this.Ii.Ni()||!this.cn.handleScale.axisPressedMouseMove.price)return;const i=this.tn.$v().$t(),n=this.tn.fp();this.Nv=!0,i.O_(n,this.Ii,t.localY)}tp(t){if(null===this.Ii||!this.cn.handleScale.axisPressedMouseMove.price)return;const i=this.tn.$v().$t(),n=this.tn.fp(),s=this.Ii;i.B_(n,s,t.localY)}ip(){if(null===this.Ii||!this.cn.handleScale.axisPressedMouseMove.price)return;const t=this.tn.$v().$t(),i=this.tn.fp(),n=this.Ii;this.Nv&&(this.Nv=!1,t.V_(i,n))}np(t){if(null===this.Ii||!this.cn.handleScale.axisPressedMouseMove.price)return;const i=this.tn.$v().$t(),n=this.tn.fp();this.Nv=!1,i.V_(n,this.Ii)}sp(t){this.cn.handleScale.axisDoubleClickReset.price&&this.nr()}ep(t){if(null===this.Ii)return;!this.tn.$v().$t().W().handleScale.axisPressedMouseMove.price||this.Ii.Mh()||this.Ii.Bo()||this.kp(1)}rp(t){this.kp(0)}up(){const t=[],i=null===this.Ii?void 0:this.Ii;return(n=>{for(let s=0;s<n.length;++s){const e=n[s].Rn(this.tn.fp(),i);for(let i=0;i<e.length;i++)t.push(e[i])}})(this.tn.fp().Uo()),t}mp({context:t,bitmapSize:i}){const{width:n,height:s}=i,e=this.tn.fp().$t(),r=e.q(),h=e.bd();r===h?Y(t,0,0,n,s,r):K(t,0,0,n,s,r,h)}ze({context:t,bitmapSize:i,horizontalPixelRatio:n}){if(null===this.Lv||null===this.Ii||!this.Ii.W().borderVisible)return;t.fillStyle=this.Ii.W().borderColor;const s=Math.max(1,Math.floor(this.ap().C*n));let e;e=this.qv?i.width-s:0,t.fillRect(e,0,s,i.height)}wp(t){if(null===this.Lv||null===this.Ii)return;const i=this.Ii.Ha(),n=this.Ii.W(),s=this.ap(),e=this.qv?this.Lv.width-s.T:0;n.borderVisible&&n.ticksVisible&&t.useBitmapCoordinateSpace((({context:t,horizontalPixelRatio:r,verticalPixelRatio:h})=>{t.fillStyle=n.borderColor;const l=Math.max(1,Math.floor(h)),a=Math.floor(.5*h),o=Math.round(s.T*r);t.beginPath();for(const n of i)t.rect(Math.floor(e*r),Math.round(n.La*h)-a,o,l);t.fill()})),t.useMediaCoordinateSpace((({context:t})=>{var r;t.font=this._p(),t.fillStyle=null!==(r=n.textColor)&&void 0!==r?r:this.ko.textColor,t.textAlign=this.qv?"right":"left",t.textBaseline="middle";const h=this.qv?Math.round(e-s.A):Math.round(e+s.T+s.A),l=i.map((i=>this.Fv.Mi(t,i.so)));for(let n=i.length;n--;){const s=i[n];t.fillText(s.so,h,s.La+l[n])}}))}pp(){if(null===this.Lv||null===this.Ii)return;const t=[],i=this.Ii.Uo().slice(),n=this.tn.fp(),s=this.ap();this.Ii===n.pr()&&this.tn.fp().Uo().forEach((t=>{n.vr(t)&&i.push(t)}));const e=this.Ii;i.forEach((i=>{i.Rn(n,e).forEach((i=>{i.Bi(null),i.Vi()&&t.push(i)}))})),t.forEach((t=>t.Bi(t.ki())));this.Ii.W().alignLabels&&this.yp(t,s)}yp(t,i){if(null===this.Lv)return;const n=this.Lv.height/2,s=t.filter((t=>t.ki()<=n)),e=t.filter((t=>t.ki()>n));s.sort(((t,i)=>i.ki()-t.ki())),e.sort(((t,i)=>t.ki()-i.ki()));for(const n of t){const t=Math.floor(n.At(i)/2),s=n.ki();s>-t&&s<t&&n.Bi(t),s>this.Lv.height-t&&s<this.Lv.height+t&&n.Bi(this.Lv.height-t)}Ps(s,1,this.Lv.height,i),Ps(e,-1,this.Lv.height,i)}gp(t){if(null===this.Lv)return;const i=this.up(),n=this.ap(),s=this.qv?"right":"left";i.forEach((i=>{if(i.Ai()){i.gt(f(this.Ii)).X(t,n,this.Fv,s)}}))}Mp(t){if(null===this.Lv||null===this.Ii)return;const i=this.tn.$v().$t(),n=[],s=this.tn.fp(),e=i.Zc().Rn(s,this.Ii);e.length&&n.push(e);const r=this.ap(),h=this.qv?"right":"left";n.forEach((i=>{i.forEach((i=>{i.gt(f(this.Ii)).X(t,r,this.Fv,h)}))}))}kp(t){this.Kv.style.cursor=1===t?"ns-resize":"default"}fo(){const t=this.op();this.Wv<t&&this.tn.$v().$t().Kl(),this.Wv=t}_p(){return E(this.ko.fontSize,this.ko.fontFamily)}}function Ds(t,i){var n,s;return null!==(s=null===(n=t.ua)||void 0===n?void 0:n.call(t,i))&&void 0!==s?s:[]}function Os(t,i){var n,s;return null!==(s=null===(n=t.Pn)||void 0===n?void 0:n.call(t,i))&&void 0!==s?s:[]}function Bs(t,i){var n,s;return null!==(s=null===(n=t.Ji)||void 0===n?void 0:n.call(t,i))&&void 0!==s?s:[]}function Vs(t,i){var n,s;return null!==(s=null===(n=t.aa)||void 0===n?void 0:n.call(t,i))&&void 0!==s?s:[]}class As{constructor(t,i){this.Lv=Jn({width:0,height:0}),this.Cp=null,this.Tp=null,this.Pp=null,this.Rp=null,this.Dp=!1,this.Op=new C,this.Bp=new C,this.Vp=0,this.Ap=!1,this.zp=null,this.Ep=!1,this.Ip=null,this.Lp=null,this.jv=!1,this.Hv=()=>{this.jv||null===this.Np||this.$i().Uh()},this.Uv=()=>{this.jv||null===this.Np||this.$i().Uh()},this.Qd=t,this.Np=i,this.Np.W_().l(this.Fp.bind(this),this,!0),this.Wp=document.createElement("td"),this.Wp.style.padding="0",this.Wp.style.position="relative";const n=document.createElement("div");n.style.width="100%",n.style.height="100%",n.style.position="relative",n.style.overflow="hidden",this.jp=document.createElement("td"),this.jp.style.padding="0",this.Hp=document.createElement("td"),this.Hp.style.padding="0",this.Wp.appendChild(n),this.Gv=ds(n,Jn({width:16,height:16})),this.Gv.subscribeSuggestedBitmapSizeChanged(this.Hv);const s=this.Gv.canvasElement;s.style.position="absolute",s.style.zIndex="1",s.style.left="0",s.style.top="0",this.Jv=ds(n,Jn({width:16,height:16})),this.Jv.subscribeSuggestedBitmapSizeChanged(this.Uv);const e=this.Jv.canvasElement;e.style.position="absolute",e.style.zIndex="2",e.style.left="0",e.style.top="0",this.$p=document.createElement("tr"),this.$p.appendChild(this.jp),this.$p.appendChild(this.Wp),this.$p.appendChild(this.Hp),this.Up(),this.hp=new ws(this.Jv.canvasElement,this,{ev:()=>null===this.zp&&!this.Qd.W().handleScroll.vertTouchDrag,rv:()=>null===this.zp&&!this.Qd.W().handleScroll.horzTouchDrag})}S(){null!==this.Cp&&this.Cp.S(),null!==this.Tp&&this.Tp.S(),this.Pp=null,this.Jv.unsubscribeSuggestedBitmapSizeChanged(this.Uv),fs(this.Jv.canvasElement),this.Jv.dispose(),this.Gv.unsubscribeSuggestedBitmapSizeChanged(this.Hv),fs(this.Gv.canvasElement),this.Gv.dispose(),null!==this.Np&&this.Np.W_().p(this),this.hp.S()}fp(){return f(this.Np)}qp(t){var i,n;null!==this.Np&&this.Np.W_().p(this),this.Np=t,null!==this.Np&&this.Np.W_().l(As.prototype.Fp.bind(this),this,!0),this.Up(),this.Qd.Yp().indexOf(this)===this.Qd.Yp().length-1?(this.Pp=null!==(i=this.Pp)&&void 0!==i?i:new cs(this.Wp,this.Qd),this.Pp.bt()):(null===(n=this.Pp)||void 0===n||n.if(),this.Pp=null)}$v(){return this.Qd}lp(){return this.$p}Up(){if(null!==this.Np&&(this.Zp(),0!==this.$i().wt().length)){if(null!==this.Cp){const t=this.Np.R_();this.Cp.Gi(f(t))}if(null!==this.Tp){const t=this.Np.D_();this.Tp.Gi(f(t))}}}Xp(){null!==this.Cp&&this.Cp.bt(),null!==this.Tp&&this.Tp.bt()}M_(){return null!==this.Np?this.Np.M_():0}x_(t){this.Np&&this.Np.x_(t)}Qf(t){if(!this.Np)return;this.Kp();const i=t.localX,n=t.localY;this.Gp(i,n,t)}bv(t){this.Kp(),this.Jp(),this.Gp(t.localX,t.localY,t)}tv(t){var i;if(!this.Np)return;this.Kp();const n=t.localX,s=t.localY;this.Gp(n,s,t);const e=this.wr(n,s);this.Qd.Qp(null!==(i=null==e?void 0:e.Iv)&&void 0!==i?i:null),this.$i().jc(e&&{Hc:e.Hc,zv:e.zv})}dv(t){null!==this.Np&&(this.Kp(),this.tm(t))}qf(t){null!==this.Np&&this.im(this.Bp,t)}jf(t){this.qf(t)}av(t){this.Kp(),this.nm(t),this.Gp(t.localX,t.localY,t)}cv(t){null!==this.Np&&(this.Kp(),this.Ap=!1,this.sm(t))}uv(t){null!==this.Np&&this.tm(t)}Rv(t){if(this.Ap=!0,null===this.zp){const i={x:t.localX,y:t.localY};this.rm(i,i,t)}}Pv(t){null!==this.Np&&(this.Kp(),this.Np.$t().jc(null),this.hm())}lm(){return this.Op}am(){return this.Bp}xv(){this.Vp=1,this.$i().Un()}Sv(t,i){if(!this.Qd.W().handleScale.pinch)return;const n=5*(i-this.Vp);this.Vp=i,this.$i().Qc(t.nt,n)}pv(t){this.Ap=!1,this.Ep=null!==this.zp,this.Jp();const i=this.$i().Zc();null!==this.zp&&i.yt()&&(this.Ip={x:i.Yt(),y:i.Zt()},this.zp={x:t.localX,y:t.localY})}hv(t){if(null===this.Np)return;const i=t.localX,n=t.localY;if(null===this.zp)this.nm(t);else{this.Ep=!1;const s=f(this.Ip),e=s.x+(i-this.zp.x),r=s.y+(n-this.zp.y);this.Gp(e,r,t)}}_v(t){0===this.$v().W().trackingMode.exitMode&&(this.Ep=!0),this.om(),this.sm(t)}wr(t,i){const n=this.Np;return null===n?null:function(t,i,n){const s=t.Uo(),e=function(t,i,n){var s,e;let r,h;for(const o of t){const t=null!==(e=null===(s=o.va)||void 0===s?void 0:s.call(o,i,n))&&void 0!==e?e:[];for(const i of t)l=i.zOrder,(!(a=null==r?void 0:r.zOrder)||"top"===l&&"top"!==a||"normal"===l&&"bottom"===a)&&(r=i,h=o)}var l,a;return r&&h?{Ev:r,Hc:h}:null}(s,i,n);if("top"===(null==e?void 0:e.Ev.zOrder))return ys(e);for(const r of s){if(e&&e.Hc===r&&"bottom"!==e.Ev.zOrder&&!e.Ev.isBackground)return ys(e);const s=Cs(r.Pn(t),i,n);if(null!==s)return{Hc:r,Vv:s.Vv,zv:s.zv};if(e&&e.Hc===r&&"bottom"!==e.Ev.zOrder&&e.Ev.isBackground)return ys(e)}return(null==e?void 0:e.Ev)?ys(e):null}(n,t,i)}_m(t,i){f("left"===i?this.Cp:this.Tp).cp(Jn({width:t,height:this.Lv.height}))}um(){return this.Lv}cp(t){Qn(this.Lv,t)||(this.Lv=t,this.jv=!0,this.Gv.resizeCanvasElement(t),this.Jv.resizeCanvasElement(t),this.jv=!1,this.Wp.style.width=t.width+"px",this.Wp.style.height=t.height+"px")}dm(){const t=f(this.Np);t.P_(t.R_()),t.P_(t.D_());for(const i of t.Va())if(t.vr(i)){const n=i.Dt();null!==n&&t.P_(n),i.On()}}xp(){return this.Gv.bitmapSize}Sp(t,i,n){const s=this.xp();s.width>0&&s.height>0&&t.drawImage(this.Gv.canvasElement,i,n)}vp(t){if(0===t)return;if(null===this.Np)return;if(t>1&&this.dm(),null!==this.Cp&&this.Cp.vp(t),null!==this.Tp&&this.Tp.vp(t),1!==t){this.Gv.applySuggestedBitmapSize();const t=es(this.Gv);null!==t&&(t.useBitmapCoordinateSpace((t=>{this.mp(t)})),this.Np&&(this.fm(t,Ds),this.vm(t),this.pm(t),this.fm(t,Os),this.fm(t,Bs)))}this.Jv.applySuggestedBitmapSize();const i=es(this.Jv);null!==i&&(i.useBitmapCoordinateSpace((({context:t,bitmapSize:i})=>{t.clearRect(0,0,i.width,i.height)})),this.bm(i),this.fm(i,Vs))}wm(){return this.Cp}gm(){return this.Tp}bp(t,i){this.fm(t,i)}Fp(){null!==this.Np&&this.Np.W_().p(this),this.Np=null}tm(t){this.im(this.Op,t)}im(t,i){const n=i.localX,s=i.localY;t.M()&&t.m(this.$i().St().Nu(n),{x:n,y:s},i)}mp({context:t,bitmapSize:i}){const{width:n,height:s}=i,e=this.$i(),r=e.q(),h=e.bd();r===h?Y(t,0,0,n,s,h):K(t,0,0,n,s,r,h)}vm(t){const i=f(this.Np).j_().qh().gt();null!==i&&i.X(t,!1)}pm(t){const i=this.$i().Yc();this.Mm(t,Os,vs,i),this.Mm(t,Os,ps,i)}bm(t){this.Mm(t,Os,ps,this.$i().Zc())}fm(t,i){const n=f(this.Np).Uo();for(const s of n)this.Mm(t,i,vs,s);for(const s of n)this.Mm(t,i,ps,s)}Mm(t,i,n,s){const e=f(this.Np),r=e.$t().Wc(),h=null!==r&&r.Hc===s,l=null!==r&&h&&void 0!==r.zv?r.zv.Mr:void 0;ms(i,(i=>n(i,t,h,l)),s,e)}Zp(){if(null===this.Np)return;const t=this.Qd,i=this.Np.R_().W().visible,n=this.Np.D_().W().visible;i||null===this.Cp||(this.jp.removeChild(this.Cp.lp()),this.Cp.S(),this.Cp=null),n||null===this.Tp||(this.Hp.removeChild(this.Tp.lp()),this.Tp.S(),this.Tp=null);const s=t.$t().ud();i&&null===this.Cp&&(this.Cp=new Rs(this,t.W(),s,"left"),this.jp.appendChild(this.Cp.lp())),n&&null===this.Tp&&(this.Tp=new Rs(this,t.W(),s,"right"),this.Hp.appendChild(this.Tp.lp()))}xm(t){return t.Dv&&this.Ap||null!==this.zp}Sm(t){return Math.max(0,Math.min(t,this.Lv.width-1))}km(t){return Math.max(0,Math.min(t,this.Lv.height-1))}Gp(t,i,n){this.$i().ld(this.Sm(t),this.km(i),n,f(this.Np))}hm(){this.$i().od()}om(){this.Ep&&(this.zp=null,this.hm())}rm(t,i,n){this.zp=t,this.Ep=!1,this.Gp(i.x,i.y,n);const s=this.$i().Zc();this.Ip={x:s.Yt(),y:s.Zt()}}$i(){return this.Qd.$t()}sm(t){if(!this.Dp)return;const i=this.$i(),n=this.fp();if(i.E_(n,n.vn()),this.Rp=null,this.Dp=!1,i.ed(),null!==this.Lp){const t=performance.now(),n=i.St();this.Lp.Or(n.Hu(),t),this.Lp.Qu(t)||i.Zn(this.Lp)}}Kp(){this.zp=null}Jp(){if(!this.Np)return;if(this.$i().Un(),document.activeElement!==document.body&&document.activeElement!==document.documentElement)f(document.activeElement).blur();else{const t=document.getSelection();null!==t&&t.removeAllRanges()}!this.Np.vn().Ni()&&this.$i().St().Ni()}nm(t){if(null===this.Np)return;const i=this.$i(),n=i.St();if(n.Ni())return;const s=this.Qd.W(),e=s.handleScroll,r=s.kineticScroll;if((!e.pressedMouseMove||t.Dv)&&(!e.horzTouchDrag&&!e.vertTouchDrag||!t.Dv))return;const h=this.Np.vn(),l=performance.now();if(null!==this.Rp||this.xm(t)||(this.Rp={x:t.clientX,y:t.clientY,Bd:l,ym:t.localX,Cm:t.localY}),null!==this.Rp&&!this.Dp&&(this.Rp.x!==t.clientX||this.Rp.y!==t.clientY)){if(t.Dv&&r.touch||!t.Dv&&r.mouse){const t=n.le();this.Lp=new us(.2/t,7/t,.997,15/t),this.Lp.Yd(n.Hu(),this.Rp.Bd)}else this.Lp=null;h.Ni()||i.A_(this.Np,h,t.localY),i.nd(t.localX),this.Dp=!0}this.Dp&&(h.Ni()||i.z_(this.Np,h,t.localY),i.sd(t.localX),null!==this.Lp&&this.Lp.Yd(n.Hu(),l))}}class zs{constructor(t,i,n,s,e){this.ft=!0,this.Lv=Jn({width:0,height:0}),this.Hv=()=>this.vp(3),this.qv="left"===t,this.Bc=n.ud,this.cn=i,this.Tm=s,this.Pm=e,this.Kv=document.createElement("div"),this.Kv.style.width="25px",this.Kv.style.height="100%",this.Kv.style.overflow="hidden",this.Gv=ds(this.Kv,Jn({width:16,height:16})),this.Gv.subscribeSuggestedBitmapSizeChanged(this.Hv)}S(){this.Gv.unsubscribeSuggestedBitmapSizeChanged(this.Hv),fs(this.Gv.canvasElement),this.Gv.dispose()}lp(){return this.Kv}um(){return this.Lv}cp(t){Qn(this.Lv,t)||(this.Lv=t,this.Gv.resizeCanvasElement(t),this.Kv.style.width=`${t.width}px`,this.Kv.style.height=`${t.height}px`,this.ft=!0)}vp(t){if(t<3&&!this.ft)return;if(0===this.Lv.width||0===this.Lv.height)return;this.ft=!1,this.Gv.applySuggestedBitmapSize();const i=es(this.Gv);null!==i&&i.useBitmapCoordinateSpace((t=>{this.mp(t),this.ze(t)}))}xp(){return this.Gv.bitmapSize}Sp(t,i,n){const s=this.xp();s.width>0&&s.height>0&&t.drawImage(this.Gv.canvasElement,i,n)}ze({context:t,bitmapSize:i,horizontalPixelRatio:n,verticalPixelRatio:s}){if(!this.Tm())return;t.fillStyle=this.cn.timeScale.borderColor;const e=Math.floor(this.Bc.W().C*n),r=Math.floor(this.Bc.W().C*s),h=this.qv?i.width-e:0;t.fillRect(h,0,e,r)}mp({context:t,bitmapSize:i}){Y(t,0,0,i.width,i.height,this.Pm())}}function Es(t){return i=>{var n,s;return null!==(s=null===(n=i.fa)||void 0===n?void 0:n.call(i,t))&&void 0!==s?s:[]}}const Is=Es("normal"),Ls=Es("top"),Ns=Es("bottom");class Fs{constructor(t,i){this.Rm=null,this.Dm=null,this.k=null,this.Om=!1,this.Lv=Jn({width:0,height:0}),this.Bm=new C,this.Fv=new Jt(5),this.jv=!1,this.Hv=()=>{this.jv||this.Qd.$t().Uh()},this.Uv=()=>{this.jv||this.Qd.$t().Uh()},this.Qd=t,this.q_=i,this.cn=t.W().layout,this.Xd=document.createElement("tr"),this.Vm=document.createElement("td"),this.Vm.style.padding="0",this.Am=document.createElement("td"),this.Am.style.padding="0",this.Kv=document.createElement("td"),this.Kv.style.height="25px",this.Kv.style.padding="0",this.zm=document.createElement("div"),this.zm.style.width="100%",this.zm.style.height="100%",this.zm.style.position="relative",this.zm.style.overflow="hidden",this.Kv.appendChild(this.zm),this.Gv=ds(this.zm,Jn({width:16,height:16})),this.Gv.subscribeSuggestedBitmapSizeChanged(this.Hv);const n=this.Gv.canvasElement;n.style.position="absolute",n.style.zIndex="1",n.style.left="0",n.style.top="0",this.Jv=ds(this.zm,Jn({width:16,height:16})),this.Jv.subscribeSuggestedBitmapSizeChanged(this.Uv);const s=this.Jv.canvasElement;s.style.position="absolute",s.style.zIndex="2",s.style.left="0",s.style.top="0",this.Xd.appendChild(this.Vm),this.Xd.appendChild(this.Kv),this.Xd.appendChild(this.Am),this.Em(),this.Qd.$t().g_().l(this.Em.bind(this),this),this.hp=new ws(this.Jv.canvasElement,this,{ev:()=>!0,rv:()=>!this.Qd.W().handleScroll.horzTouchDrag})}S(){this.hp.S(),null!==this.Rm&&this.Rm.S(),null!==this.Dm&&this.Dm.S(),this.Jv.unsubscribeSuggestedBitmapSizeChanged(this.Uv),fs(this.Jv.canvasElement),this.Jv.dispose(),this.Gv.unsubscribeSuggestedBitmapSizeChanged(this.Hv),fs(this.Gv.canvasElement),this.Gv.dispose()}lp(){return this.Xd}Im(){return this.Rm}Lm(){return this.Dm}bv(t){if(this.Om)return;this.Om=!0;const i=this.Qd.$t();!i.St().Ni()&&this.Qd.W().handleScale.axisPressedMouseMove.time&&i.Jc(t.localX)}pv(t){this.bv(t)}wv(){const t=this.Qd.$t();!t.St().Ni()&&this.Om&&(this.Om=!1,this.Qd.W().handleScale.axisPressedMouseMove.time&&t.hd())}av(t){const i=this.Qd.$t();!i.St().Ni()&&this.Qd.W().handleScale.axisPressedMouseMove.time&&i.rd(t.localX)}hv(t){this.av(t)}cv(){this.Om=!1;const t=this.Qd.$t();t.St().Ni()&&!this.Qd.W().handleScale.axisPressedMouseMove.time||t.hd()}_v(){this.cv()}qf(){this.Qd.W().handleScale.axisDoubleClickReset.time&&this.Qd.$t().Kn()}jf(){this.qf()}Qf(){this.Qd.$t().W().handleScale.axisPressedMouseMove.time&&this.kp(1)}Pv(){this.kp(0)}um(){return this.Lv}Nm(){return this.Bm}Fm(t,i,n){Qn(this.Lv,t)||(this.Lv=t,this.jv=!0,this.Gv.resizeCanvasElement(t),this.Jv.resizeCanvasElement(t),this.jv=!1,this.Kv.style.width=`${t.width}px`,this.Kv.style.height=`${t.height}px`,this.Bm.m(t)),null!==this.Rm&&this.Rm.cp(Jn({width:i,height:t.height})),null!==this.Dm&&this.Dm.cp(Jn({width:n,height:t.height}))}Wm(){const t=this.jm();return Math.ceil(t.C+t.T+t.P+t.L+t.V+t.Hm)}bt(){this.Qd.$t().St().Ha()}xp(){return this.Gv.bitmapSize}Sp(t,i,n){const s=this.xp();s.width>0&&s.height>0&&t.drawImage(this.Gv.canvasElement,i,n)}vp(t){if(0===t)return;if(1!==t){this.Gv.applySuggestedBitmapSize();const i=es(this.Gv);null!==i&&(i.useBitmapCoordinateSpace((t=>{this.mp(t),this.ze(t),this.$m(i,Ns)})),this.wp(i),this.$m(i,Is)),null!==this.Rm&&this.Rm.vp(t),null!==this.Dm&&this.Dm.vp(t)}this.Jv.applySuggestedBitmapSize();const i=es(this.Jv);null!==i&&(i.useBitmapCoordinateSpace((({context:t,bitmapSize:i})=>{t.clearRect(0,0,i.width,i.height)})),this.Um([...this.Qd.$t().wt(),this.Qd.$t().Zc()],i),this.$m(i,Ls))}$m(t,i){const n=this.Qd.$t().wt();for(const s of n)ms(i,(i=>vs(i,t,!1,void 0)),s,void 0);for(const s of n)ms(i,(i=>ps(i,t,!1,void 0)),s,void 0)}mp({context:t,bitmapSize:i}){Y(t,0,0,i.width,i.height,this.Qd.$t().bd())}ze({context:t,bitmapSize:i,verticalPixelRatio:n}){if(this.Qd.W().timeScale.borderVisible){t.fillStyle=this.qm();const s=Math.max(1,Math.floor(this.jm().C*n));t.fillRect(0,0,i.width,s)}}wp(t){const i=this.Qd.$t().St(),n=i.Ha();if(!n||0===n.length)return;const s=this.q_.maxTickMarkWeight(n),e=this.jm(),r=i.W();r.borderVisible&&r.ticksVisible&&t.useBitmapCoordinateSpace((({context:t,horizontalPixelRatio:i,verticalPixelRatio:s})=>{t.strokeStyle=this.qm(),t.fillStyle=this.qm();const r=Math.max(1,Math.floor(i)),h=Math.floor(.5*i);t.beginPath();const l=Math.round(e.T*s);for(let s=n.length;s--;){const e=Math.round(n[s].coord*i);t.rect(e-h,0,r,l)}t.fill()})),t.useMediaCoordinateSpace((({context:t})=>{const i=e.C+e.T+e.L+e.P/2;t.textAlign="center",t.textBaseline="middle",t.fillStyle=this.$(),t.font=this._p();for(const e of n)if(e.weight<s){const n=e.needAlignCoordinate?this.Ym(t,e.coord,e.label):e.coord;t.fillText(e.label,n,i)}this.Qd.W().timeScale.allowBoldLabels&&(t.font=this.Zm());for(const e of n)if(e.weight>=s){const n=e.needAlignCoordinate?this.Ym(t,e.coord,e.label):e.coord;t.fillText(e.label,n,i)}}))}Ym(t,i,n){const s=this.Fv.xi(t,n),e=s/2,r=Math.floor(i-e)+.5;return r<0?i+=Math.abs(0-r):r+s>this.Lv.width&&(i-=Math.abs(this.Lv.width-(r+s))),i}Um(t,i){const n=this.jm();for(const s of t)for(const t of s.Qi())t.gt().X(i,n)}qm(){return this.Qd.W().timeScale.borderColor}$(){return this.cn.textColor}j(){return this.cn.fontSize}_p(){return E(this.j(),this.cn.fontFamily)}Zm(){return E(this.j(),this.cn.fontFamily,"bold")}jm(){null===this.k&&(this.k={C:1,N:NaN,L:NaN,V:NaN,ji:NaN,T:5,P:NaN,R:"",Wi:new Jt,Hm:0});const t=this.k,i=this._p();if(t.R!==i){const n=this.j();t.P=n,t.R=i,t.L=3*n/12,t.V=3*n/12,t.ji=9*n/12,t.N=0,t.Hm=4*n/12,t.Wi.nr()}return this.k}kp(t){this.Kv.style.cursor=1===t?"ew-resize":"default"}Em(){const t=this.Qd.$t(),i=t.W();i.leftPriceScale.visible||null===this.Rm||(this.Vm.removeChild(this.Rm.lp()),this.Rm.S(),this.Rm=null),i.rightPriceScale.visible||null===this.Dm||(this.Am.removeChild(this.Dm.lp()),this.Dm.S(),this.Dm=null);const n={ud:this.Qd.$t().ud()},s=()=>i.leftPriceScale.borderVisible&&t.St().W().borderVisible,e=()=>t.bd();i.leftPriceScale.visible&&null===this.Rm&&(this.Rm=new zs("left",i,n,s,e),this.Vm.appendChild(this.Rm.lp())),i.rightPriceScale.visible&&null===this.Dm&&(this.Dm=new zs("right",i,n,s,e),this.Am.appendChild(this.Dm.lp()))}}const Ws=!!rs&&!!navigator.userAgentData&&navigator.userAgentData.brands.some((t=>t.brand.includes("Chromium")))&&!!rs&&((null===(js=null===navigator||void 0===navigator?void 0:navigator.userAgentData)||void 0===js?void 0:js.platform)?"Windows"===navigator.userAgentData.platform:navigator.userAgent.toLowerCase().indexOf("win")>=0);var js;class Hs{constructor(t,i,n){var s;this.Xm=[],this.Km=0,this.ho=0,this.__=0,this.Gm=0,this.Jm=0,this.Qm=null,this.tb=!1,this.Op=new C,this.Bp=new C,this.Rc=new C,this.ib=null,this.nb=null,this.Jd=t,this.cn=i,this.q_=n,this.Xd=document.createElement("div"),this.Xd.classList.add("tv-lightweight-charts"),this.Xd.style.overflow="hidden",this.Xd.style.direction="ltr",this.Xd.style.width="100%",this.Xd.style.height="100%",(s=this.Xd).style.userSelect="none",s.style.webkitUserSelect="none",s.style.msUserSelect="none",s.style.MozUserSelect="none",s.style.webkitTapHighlightColor="transparent",this.sb=document.createElement("table"),this.sb.setAttribute("cellspacing","0"),this.Xd.appendChild(this.sb),this.eb=this.rb.bind(this),$s(this.cn)&&this.hb(!0),this.$i=new Vn(this.Oc.bind(this),this.cn,n),this.$t().Xc().l(this.lb.bind(this),this),this.ab=new Fs(this,this.q_),this.sb.appendChild(this.ab.lp());const e=i.autoSize&&this.ob();let r=this.cn.width,h=this.cn.height;if(e||0===r||0===h){const i=t.getBoundingClientRect();r=r||i.width,h=h||i.height}this._b(r,h),this.ub(),t.appendChild(this.Xd),this.cb(),this.$i.St().ec().l(this.$i.Kl.bind(this.$i),this),this.$i.g_().l(this.$i.Kl.bind(this.$i),this)}$t(){return this.$i}W(){return this.cn}Yp(){return this.Xm}fb(){return this.ab}S(){this.hb(!1),0!==this.Km&&window.cancelAnimationFrame(this.Km),this.$i.Xc().p(this),this.$i.St().ec().p(this),this.$i.g_().p(this),this.$i.S();for(const t of this.Xm)this.sb.removeChild(t.lp()),t.lm().p(this),t.am().p(this),t.S();this.Xm=[],f(this.ab).S(),null!==this.Xd.parentElement&&this.Xd.parentElement.removeChild(this.Xd),this.Rc.S(),this.Op.S(),this.Bp.S(),this.pb()}_b(t,i,n=!1){if(this.ho===i&&this.__===t)return;const s=function(t){const i=Math.floor(t.width),n=Math.floor(t.height);return Jn({width:i-i%2,height:n-n%2})}(Jn({width:t,height:i}));this.ho=s.height,this.__=s.width;const e=this.ho+"px",r=this.__+"px";f(this.Xd).style.height=e,f(this.Xd).style.width=r,this.sb.style.height=e,this.sb.style.width=r,n?this.mb(lt.es(),performance.now()):this.$i.Kl()}vp(t){void 0===t&&(t=lt.es());for(let i=0;i<this.Xm.length;i++)this.Xm[i].vp(t.Hn(i).Fn);this.cn.timeScale.visible&&this.ab.vp(t.jn())}$h(t){const i=$s(this.cn);this.$i.$h(t);const n=$s(this.cn);n!==i&&this.hb(n),this.cb(),this.bb(t)}lm(){return this.Op}am(){return this.Bp}Xc(){return this.Rc}wb(){null!==this.Qm&&(this.mb(this.Qm,performance.now()),this.Qm=null);const t=this.gb(null),i=document.createElement("canvas");i.width=t.width,i.height=t.height;const n=f(i.getContext("2d"));return this.gb(n),i}Mb(t){if("left"===t&&!this.xb())return 0;if("right"===t&&!this.Sb())return 0;if(0===this.Xm.length)return 0;return f("left"===t?this.Xm[0].wm():this.Xm[0].gm()).dp()}kb(){return this.cn.autoSize&&null!==this.ib}yb(){return this.Xd}Qp(t){this.nb=t,this.nb?this.yb().style.setProperty("cursor",t):this.yb().style.removeProperty("cursor")}Cb(){return this.nb}Tb(){return d(this.Xm[0]).um()}bb(t){(void 0!==t.autoSize||!this.ib||void 0===t.width&&void 0===t.height)&&(t.autoSize&&!this.ib&&this.ob(),!1===t.autoSize&&null!==this.ib&&this.pb(),t.autoSize||void 0===t.width&&void 0===t.height||this._b(t.width||this.__,t.height||this.ho))}gb(t){let i=0,n=0;const s=this.Xm[0],e=(i,n)=>{let s=0;for(let e=0;e<this.Xm.length;e++){const r=this.Xm[e],h=f("left"===i?r.wm():r.gm()),l=h.xp();null!==t&&h.Sp(t,n,s),s+=l.height}};if(this.xb()){e("left",0);i+=f(s.wm()).xp().width}for(let s=0;s<this.Xm.length;s++){const e=this.Xm[s],r=e.xp();null!==t&&e.Sp(t,i,n),n+=r.height}if(i+=s.xp().width,this.Sb()){e("right",i);i+=f(s.gm()).xp().width}const r=(i,n,s)=>{f("left"===i?this.ab.Im():this.ab.Lm()).Sp(f(t),n,s)};if(this.cn.timeScale.visible){const i=this.ab.xp();if(null!==t){let e=0;this.xb()&&(r("left",e,n),e=f(s.wm()).xp().width),this.ab.Sp(t,e,n),e+=i.width,this.Sb()&&r("right",e,n)}n+=i.height}return Jn({width:i,height:n})}Pb(){let t=0,i=0,n=0;for(const s of this.Xm)this.xb()&&(i=Math.max(i,f(s.wm()).op(),this.cn.leftPriceScale.minimumWidth)),this.Sb()&&(n=Math.max(n,f(s.gm()).op(),this.cn.rightPriceScale.minimumWidth)),t+=s.M_();i=as(i),n=as(n);const s=this.__,e=this.ho,r=Math.max(s-i-n,0),h=this.cn.timeScale.visible;let l=h?Math.max(this.ab.Wm(),this.cn.timeScale.minimumHeight):0;var a;l=(a=l)+a%2;const o=0+l,_=e<o?0:e-o,u=_/t;let c=0;for(let t=0;t<this.Xm.length;++t){const s=this.Xm[t];s.qp(this.$i.qc()[t]);let e=0,h=0;h=t===this.Xm.length-1?_-c:Math.round(s.M_()*u),e=Math.max(h,2),c+=e,s.cp(Jn({width:r,height:e})),this.xb()&&s._m(i,"left"),this.Sb()&&s._m(n,"right"),s.fp()&&this.$i.Kc(s.fp(),e)}this.ab.Fm(Jn({width:h?r:0,height:l}),h?i:0,h?n:0),this.$i.S_(r),this.Gm!==i&&(this.Gm=i),this.Jm!==n&&(this.Jm=n)}hb(t){t?this.Xd.addEventListener("wheel",this.eb,{passive:!1}):this.Xd.removeEventListener("wheel",this.eb)}Rb(t){switch(t.deltaMode){case t.DOM_DELTA_PAGE:return 120;case t.DOM_DELTA_LINE:return 32}return Ws?1/window.devicePixelRatio:1}rb(t){if(!(0!==t.deltaX&&this.cn.handleScroll.mouseWheel||0!==t.deltaY&&this.cn.handleScale.mouseWheel))return;const i=this.Rb(t),n=i*t.deltaX/100,s=-i*t.deltaY/100;if(t.cancelable&&t.preventDefault(),0!==s&&this.cn.handleScale.mouseWheel){const i=Math.sign(s)*Math.min(1,Math.abs(s)),n=t.clientX-this.Xd.getBoundingClientRect().left;this.$t().Qc(n,i)}0!==n&&this.cn.handleScroll.mouseWheel&&this.$t().td(-80*n)}mb(t,i){var n;const s=t.jn();3===s&&this.Db(),3!==s&&2!==s||(this.Ob(t),this.Bb(t,i),this.ab.bt(),this.Xm.forEach((t=>{t.Xp()})),3===(null===(n=this.Qm)||void 0===n?void 0:n.jn())&&(this.Qm.ts(t),this.Db(),this.Ob(this.Qm),this.Bb(this.Qm,i),t=this.Qm,this.Qm=null)),this.vp(t)}Bb(t,i){for(const n of t.Qn())this.ns(n,i)}Ob(t){const i=this.$i.qc();for(let n=0;n<i.length;n++)t.Hn(n).Wn&&i[n].N_()}ns(t,i){const n=this.$i.St();switch(t.qn){case 0:n.hc();break;case 1:n.lc(t.Ot);break;case 2:n.Gn(t.Ot);break;case 3:n.Jn(t.Ot);break;case 4:n.qu();break;case 5:t.Ot.Qu(i)||n.Jn(t.Ot.tc(i))}}Oc(t){null!==this.Qm?this.Qm.ts(t):this.Qm=t,this.tb||(this.tb=!0,this.Km=window.requestAnimationFrame((t=>{if(this.tb=!1,this.Km=0,null!==this.Qm){const i=this.Qm;this.Qm=null,this.mb(i,t);for(const n of i.Qn())if(5===n.qn&&!n.Ot.Qu(t)){this.$t().Zn(n.Ot);break}}})))}Db(){this.ub()}ub(){const t=this.$i.qc(),i=t.length,n=this.Xm.length;for(let t=i;t<n;t++){const t=d(this.Xm.pop());this.sb.removeChild(t.lp()),t.lm().p(this),t.am().p(this),t.S()}for(let s=n;s<i;s++){const i=new As(this,t[s]);i.lm().l(this.Vb.bind(this),this),i.am().l(this.Ab.bind(this),this),this.Xm.push(i),this.sb.insertBefore(i.lp(),this.ab.lp())}for(let n=0;n<i;n++){const i=t[n],s=this.Xm[n];s.fp()!==i?s.qp(i):s.Up()}this.cb(),this.Pb()}zb(t,i,n){var s;const e=new Map;if(null!==t){this.$i.wt().forEach((i=>{const n=i.zn().ll(t);null!==n&&e.set(i,n)}))}let r;if(null!==t){const i=null===(s=this.$i.St().Ui(t))||void 0===s?void 0:s.originalTime;void 0!==i&&(r=i)}const h=this.$t().Wc(),l=null!==h&&h.Hc instanceof Yi?h.Hc:void 0,a=null!==h&&void 0!==h.zv?h.zv.gr:void 0;return{Eb:r,ee:null!=t?t:void 0,Ib:null!=i?i:void 0,Lb:l,Nb:e,Fb:a,Wb:null!=n?n:void 0}}Vb(t,i,n){this.Op.m((()=>this.zb(t,i,n)))}Ab(t,i,n){this.Bp.m((()=>this.zb(t,i,n)))}lb(t,i,n){this.Rc.m((()=>this.zb(t,i,n)))}cb(){const t=this.cn.timeScale.visible?"":"none";this.ab.lp().style.display=t}xb(){return this.Xm[0].fp().R_().W().visible}Sb(){return this.Xm[0].fp().D_().W().visible}ob(){return"ResizeObserver"in window&&(this.ib=new ResizeObserver((t=>{const i=t.find((t=>t.target===this.Jd));i&&this._b(i.contentRect.width,i.contentRect.height)})),this.ib.observe(this.Jd,{box:"border-box"}),!0)}pb(){null!==this.ib&&this.ib.disconnect(),this.ib=null}}function $s(t){return Boolean(t.handleScroll.mouseWheel||t.handleScale.mouseWheel)}function Us(t){return function(t){return void 0!==t.open}(t)||function(t){return void 0!==t.value}(t)}function qs(t,i){var n={};for(var s in t)Object.prototype.hasOwnProperty.call(t,s)&&i.indexOf(s)<0&&(n[s]=t[s]);if(null!=t&&"function"==typeof Object.getOwnPropertySymbols){var e=0;for(s=Object.getOwnPropertySymbols(t);e<s.length;e++)i.indexOf(s[e])<0&&Object.prototype.propertyIsEnumerable.call(t,s[e])&&(n[s[e]]=t[s[e]])}return n}function Ys(t,i,n,s){const e=n.value,r={ee:i,ot:t,Ot:[e,e,e,e],Eb:s};return void 0!==n.color&&(r.O=n.color),r}function Zs(t,i,n,s){const e=n.value,r={ee:i,ot:t,Ot:[e,e,e,e],Eb:s};return void 0!==n.lineColor&&(r.lt=n.lineColor),void 0!==n.topColor&&(r.Ps=n.topColor),void 0!==n.bottomColor&&(r.Rs=n.bottomColor),r}function Xs(t,i,n,s){const e=n.value,r={ee:i,ot:t,Ot:[e,e,e,e],Eb:s};return void 0!==n.topLineColor&&(r.Re=n.topLineColor),void 0!==n.bottomLineColor&&(r.De=n.bottomLineColor),void 0!==n.topFillColor1&&(r.ke=n.topFillColor1),void 0!==n.topFillColor2&&(r.ye=n.topFillColor2),void 0!==n.bottomFillColor1&&(r.Ce=n.bottomFillColor1),void 0!==n.bottomFillColor2&&(r.Te=n.bottomFillColor2),r}function Ks(t,i,n,s){const e={ee:i,ot:t,Ot:[n.open,n.high,n.low,n.close],Eb:s};return void 0!==n.color&&(e.O=n.color),e}function Gs(t,i,n,s){const e={ee:i,ot:t,Ot:[n.open,n.high,n.low,n.close],Eb:s};return void 0!==n.color&&(e.O=n.color),void 0!==n.borderColor&&(e.Bt=n.borderColor),void 0!==n.wickColor&&(e.Xh=n.wickColor),e}function Js(t,i,n,s,e){const r=d(e)(n),h=Math.max(...r),l=Math.min(...r),a=r[r.length-1],o=[a,h,l,a],_=n,{time:u,color:c}=_;return{ee:i,ot:t,Ot:o,Eb:s,$e:qs(_,["time","color"]),O:c}}function Qs(t){return void 0!==t.Ot}function te(t,i){return void 0!==i.customValues&&(t.jb=i.customValues),t}function ie(t){return(i,n,s,e,r,h)=>function(t,i){return i?i(t):void 0===(n=t).open&&void 0===n.value;var n}(s,h)?te({ot:i,ee:n,Eb:e},s):te(t(i,n,s,e,r),s)}function ne(t){return{Candlestick:ie(Gs),Bar:ie(Ks),Area:ie(Zs),Baseline:ie(Xs),Histogram:ie(Ys),Line:ie(Ys),Custom:ie(Js)}[t]}function se(t){return{ee:0,Hb:new Map,la:t}}function ee(t,i){if(void 0!==t&&0!==t.length)return{$b:i.key(t[0].ot),Ub:i.key(t[t.length-1].ot)}}function re(t){let i;return t.forEach((t=>{void 0===i&&(i=t.Eb)})),d(i)}class he{constructor(t){this.qb=new Map,this.Yb=new Map,this.Zb=new Map,this.Xb=[],this.q_=t}S(){this.qb.clear(),this.Yb.clear(),this.Zb.clear(),this.Xb=[]}Kb(t,i){let n=0!==this.qb.size,s=!1;const e=this.Yb.get(t);if(void 0!==e)if(1===this.Yb.size)n=!1,s=!0,this.qb.clear();else for(const i of this.Xb)i.pointData.Hb.delete(t)&&(s=!0);let r=[];if(0!==i.length){const n=i.map((t=>t.time)),e=this.q_.createConverterToInternalObj(i),h=ne(t.Qh()),l=t.Ca(),a=t.Ta();r=i.map(((i,r)=>{const o=e(i.time),_=this.q_.key(o);let u=this.qb.get(_);void 0===u&&(u=se(o),this.qb.set(_,u),s=!0);const c=h(o,u.ee,i,n[r],l,a);return u.Hb.set(t,c),c}))}n&&this.Gb(),this.Jb(t,r);let h=-1;if(s){const t=[];this.qb.forEach((i=>{t.push({timeWeight:0,time:i.la,pointData:i,originalTime:re(i.Hb)})})),t.sort(((t,i)=>this.q_.key(t.time)-this.q_.key(i.time))),h=this.Qb(t)}return this.tw(t,h,function(t,i,n){const s=ee(t,n),e=ee(i,n);if(void 0!==s&&void 0!==e)return{ta:s.Ub>=e.Ub&&s.$b>=e.$b}}(this.Yb.get(t),e,this.q_))}vd(t){return this.Kb(t,[])}iw(t,i){const n=i;!function(t){void 0===t.Eb&&(t.Eb=t.time)}(n),this.q_.preprocessData(i);const s=this.q_.createConverterToInternalObj([i])(i.time),e=this.Zb.get(t);if(void 0!==e&&this.q_.key(s)<this.q_.key(e))throw new Error(`Cannot update oldest data, last time=${e}, new time=${s}`);let r=this.qb.get(this.q_.key(s));const h=void 0===r;void 0===r&&(r=se(s),this.qb.set(this.q_.key(s),r));const l=ne(t.Qh()),a=t.Ca(),o=t.Ta(),_=l(s,r.ee,i,n.Eb,a,o);r.Hb.set(t,_),this.nw(t,_);const u={ta:Qs(_)};if(!h)return this.tw(t,-1,u);const c={timeWeight:0,time:r.la,pointData:r,originalTime:re(r.Hb)},d=Rt(this.Xb,this.q_.key(c.time),((t,i)=>this.q_.key(t.time)<i));this.Xb.splice(d,0,c);for(let t=d;t<this.Xb.length;++t)le(this.Xb[t].pointData,t);return this.q_.fillWeightsForPoints(this.Xb,d),this.tw(t,d,u)}nw(t,i){let n=this.Yb.get(t);void 0===n&&(n=[],this.Yb.set(t,n));const s=0!==n.length?n[n.length-1]:null;null===s||this.q_.key(i.ot)>this.q_.key(s.ot)?Qs(i)&&n.push(i):Qs(i)?n[n.length-1]=i:n.splice(-1,1),this.Zb.set(t,i.ot)}Jb(t,i){0!==i.length?(this.Yb.set(t,i.filter(Qs)),this.Zb.set(t,i[i.length-1].ot)):(this.Yb.delete(t),this.Zb.delete(t))}Gb(){for(const t of this.Xb)0===t.pointData.Hb.size&&this.qb.delete(this.q_.key(t.time))}Qb(t){let i=-1;for(let n=0;n<this.Xb.length&&n<t.length;++n){const s=this.Xb[n],e=t[n];if(this.q_.key(s.time)!==this.q_.key(e.time)){i=n;break}e.timeWeight=s.timeWeight,le(e.pointData,n)}if(-1===i&&this.Xb.length!==t.length&&(i=Math.min(this.Xb.length,t.length)),-1===i)return-1;for(let n=i;n<t.length;++n)le(t[n].pointData,n);return this.q_.fillWeightsForPoints(t,i),this.Xb=t,i}sw(){if(0===this.Yb.size)return null;let t=0;return this.Yb.forEach((i=>{0!==i.length&&(t=Math.max(t,i[i.length-1].ee))})),t}tw(t,i,n){const s={ew:new Map,St:{Lu:this.sw()}};if(-1!==i)this.Yb.forEach(((i,e)=>{s.ew.set(e,{$e:i,rw:e===t?n:void 0})})),this.Yb.has(t)||s.ew.set(t,{$e:[],rw:n}),s.St.hw=this.Xb,s.St.lw=i;else{const i=this.Yb.get(t);s.ew.set(t,{$e:i||[],rw:n})}return s}}function le(t,i){t.ee=i,t.Hb.forEach((t=>{t.ee=i}))}function ae(t){const i={value:t.Ot[3],time:t.Eb};return void 0!==t.jb&&(i.customValues=t.jb),i}function oe(t){const i=ae(t);return void 0!==t.O&&(i.color=t.O),i}function _e(t){const i=ae(t);return void 0!==t.lt&&(i.lineColor=t.lt),void 0!==t.Ps&&(i.topColor=t.Ps),void 0!==t.Rs&&(i.bottomColor=t.Rs),i}function ue(t){const i=ae(t);return void 0!==t.Re&&(i.topLineColor=t.Re),void 0!==t.De&&(i.bottomLineColor=t.De),void 0!==t.ke&&(i.topFillColor1=t.ke),void 0!==t.ye&&(i.topFillColor2=t.ye),void 0!==t.Ce&&(i.bottomFillColor1=t.Ce),void 0!==t.Te&&(i.bottomFillColor2=t.Te),i}function ce(t){const i={open:t.Ot[0],high:t.Ot[1],low:t.Ot[2],close:t.Ot[3],time:t.Eb};return void 0!==t.jb&&(i.customValues=t.jb),i}function de(t){const i=ce(t);return void 0!==t.O&&(i.color=t.O),i}function fe(t){const i=ce(t),{O:n,Bt:s,Xh:e}=t;return void 0!==n&&(i.color=n),void 0!==s&&(i.borderColor=s),void 0!==e&&(i.wickColor=e),i}function ve(t){return{Area:_e,Line:oe,Baseline:ue,Histogram:oe,Bar:de,Candlestick:fe,Custom:pe}[t]}function pe(t){const i=t.Eb;return Object.assign(Object.assign({},t.$e),{time:i})}const me={vertLine:{color:"#9598A1",width:1,style:3,visible:!0,labelVisible:!0,labelBackgroundColor:"#131722"},horzLine:{color:"#9598A1",width:1,style:3,visible:!0,labelVisible:!0,labelBackgroundColor:"#131722"},mode:1},be={vertLines:{color:"#D6DCDE",style:0,visible:!0},horzLines:{color:"#D6DCDE",style:0,visible:!0}},we={background:{type:"solid",color:"#FFFFFF"},textColor:"#191919",fontSize:12,fontFamily:z,attributionLogo:!0},ge={autoScale:!0,mode:0,invertScale:!1,alignLabels:!0,borderVisible:!0,borderColor:"#2B2B43",entireTextOnly:!1,visible:!1,ticksVisible:!1,scaleMargins:{bottom:.1,top:.2},minimumWidth:0},Me={rightOffset:0,barSpacing:6,minBarSpacing:.5,fixLeftEdge:!1,fixRightEdge:!1,lockVisibleTimeRangeOnResize:!1,rightBarStaysOnScroll:!1,borderVisible:!0,borderColor:"#2B2B43",visible:!0,timeVisible:!1,secondsVisible:!0,shiftVisibleRangeOnNewBar:!0,allowShiftVisibleRangeOnWhitespaceReplacement:!1,ticksVisible:!1,uniformDistribution:!1,minimumHeight:0,allowBoldLabels:!0},xe={color:"rgba(0, 0, 0, 0)",visible:!1,fontSize:48,fontFamily:z,fontStyle:"",text:"",horzAlign:"center",vertAlign:"center"};function Se(){return{width:0,height:0,autoSize:!1,layout:we,crosshair:me,grid:be,overlayPriceScales:Object.assign({},ge),leftPriceScale:Object.assign(Object.assign({},ge),{visible:!1}),rightPriceScale:Object.assign(Object.assign({},ge),{visible:!0}),timeScale:Me,watermark:xe,localization:{locale:rs?navigator.language:"",dateFormat:"dd MMM 'yy"},handleScroll:{mouseWheel:!0,pressedMouseMove:!0,horzTouchDrag:!0,vertTouchDrag:!0},handleScale:{axisPressedMouseMove:{time:!0,price:!0},axisDoubleClickReset:{time:!0,price:!0},mouseWheel:!0,pinch:!0},kineticScroll:{mouse:!1,touch:!0},trackingMode:{exitMode:1}}}class ke{constructor(t,i){this.aw=t,this.ow=i}applyOptions(t){this.aw.$t().$c(this.ow,t)}options(){return this.Ii().W()}width(){return ht(this.ow)?this.aw.Mb(this.ow):0}Ii(){return f(this.aw.$t().Uc(this.ow)).Dt}}function ye(t,i,n){const s=qs(t,["time","originalTime"]),e=Object.assign({time:i},s);return void 0!==n&&(e.originalTime=n),e}const Ce={color:"#FF0000",price:0,lineStyle:2,lineWidth:1,lineVisible:!0,axisLabelVisible:!0,title:"",axisLabelColor:"",axisLabelTextColor:""};class Te{constructor(t){this.Nh=t}applyOptions(t){this.Nh.$h(t)}options(){return this.Nh.W()}_w(){return this.Nh}}class Pe{constructor(t,i,n,s,e){this.uw=new C,this.Ls=t,this.cw=i,this.dw=n,this.q_=e,this.fw=s}S(){this.uw.S()}priceFormatter(){return this.Ls.ba()}priceToCoordinate(t){const i=this.Ls.Ct();return null===i?null:this.Ls.Dt().Rt(t,i.Ot)}coordinateToPrice(t){const i=this.Ls.Ct();return null===i?null:this.Ls.Dt().pn(t,i.Ot)}barsInLogicalRange(t){if(null===t)return null;const i=new Mn(new bn(t.from,t.to)).lu(),n=this.Ls.zn();if(n.Ni())return null;const s=n.ll(i.Bs(),1),e=n.ll(i.ui(),-1),r=f(n.el()),h=f(n.An());if(null!==s&&null!==e&&s.ee>e.ee)return{barsBefore:t.from-r,barsAfter:h-t.to};const l={barsBefore:null===s||s.ee===r?t.from-r:s.ee-r,barsAfter:null===e||e.ee===h?h-t.to:h-e.ee};return null!==s&&null!==e&&(l.from=s.Eb,l.to=e.Eb),l}setData(t){this.q_,this.Ls.Qh(),this.cw.pw(this.Ls,t),this.mw("full")}update(t){this.Ls.Qh(),this.cw.bw(this.Ls,t),this.mw("update")}dataByIndex(t,i){const n=this.Ls.zn().ll(t,i);if(null===n)return null;return ve(this.seriesType())(n)}data(){const t=ve(this.seriesType());return this.Ls.zn().ne().map((i=>t(i)))}subscribeDataChanged(t){this.uw.l(t)}unsubscribeDataChanged(t){this.uw.v(t)}setMarkers(t){this.q_;const i=t.map((t=>ye(t,this.q_.convertHorzItemToInternal(t.time),t.time)));this.Ls.na(i)}markers(){return this.Ls.sa().map((t=>ye(t,t.originalTime,void 0)))}applyOptions(t){this.Ls.$h(t)}options(){return B(this.Ls.W())}priceScale(){return this.dw.priceScale(this.Ls.Dt().Pa())}createPriceLine(t){const i=T(B(Ce),t),n=this.Ls.ea(i);return new Te(n)}removePriceLine(t){this.Ls.ra(t._w())}seriesType(){return this.Ls.Qh()}attachPrimitive(t){this.Ls.ka(t),t.attached&&t.attached({chart:this.fw,series:this,requestUpdate:()=>this.Ls.$t().Kl()})}detachPrimitive(t){this.Ls.ya(t),t.detached&&t.detached()}mw(t){this.uw.M()&&this.uw.m(t)}}class Re{constructor(t,i,n){this.ww=new C,this.mu=new C,this.Bm=new C,this.$i=t,this.yl=t.St(),this.ab=i,this.yl.nc().l(this.gw.bind(this)),this.yl.sc().l(this.Mw.bind(this)),this.ab.Nm().l(this.xw.bind(this)),this.q_=n}S(){this.yl.nc().p(this),this.yl.sc().p(this),this.ab.Nm().p(this),this.ww.S(),this.mu.S(),this.Bm.S()}scrollPosition(){return this.yl.Hu()}scrollToPosition(t,i){i?this.yl.Ju(t,1e3):this.$i.Jn(t)}scrollToRealTime(){this.yl.Gu()}getVisibleRange(){const t=this.yl.Ou();return null===t?null:{from:t.from.originalTime,to:t.to.originalTime}}setVisibleRange(t){const i={from:this.q_.convertHorzItemToInternal(t.from),to:this.q_.convertHorzItemToInternal(t.to)},n=this.yl.zu(i);this.$i.pd(n)}getVisibleLogicalRange(){const t=this.yl.Du();return null===t?null:{from:t.Bs(),to:t.ui()}}setVisibleLogicalRange(t){c(t.from<=t.to,"The from index cannot be after the to index."),this.$i.pd(t)}resetTimeScale(){this.$i.Kn()}fitContent(){this.$i.hc()}logicalToCoordinate(t){const i=this.$i.St();return i.Ni()?null:i.zt(t)}coordinateToLogical(t){return this.yl.Ni()?null:this.yl.Nu(t)}timeToCoordinate(t){const i=this.q_.convertHorzItemToInternal(t),n=this.yl.Oa(i,!1);return null===n?null:this.yl.zt(n)}coordinateToTime(t){const i=this.$i.St(),n=i.Nu(t),s=i.Ui(n);return null===s?null:s.originalTime}width(){return this.ab.um().width}height(){return this.ab.um().height}subscribeVisibleTimeRangeChange(t){this.ww.l(t)}unsubscribeVisibleTimeRangeChange(t){this.ww.v(t)}subscribeVisibleLogicalRangeChange(t){this.mu.l(t)}unsubscribeVisibleLogicalRangeChange(t){this.mu.v(t)}subscribeSizeChange(t){this.Bm.l(t)}unsubscribeSizeChange(t){this.Bm.v(t)}applyOptions(t){this.yl.$h(t)}options(){return Object.assign(Object.assign({},B(this.yl.W())),{barSpacing:this.yl.le()})}gw(){this.ww.M()&&this.ww.m(this.getVisibleRange())}Mw(){this.mu.M()&&this.mu.m(this.getVisibleLogicalRange())}xw(t){this.Bm.m(t.width,t.height)}}function De(t){if(void 0===t||"custom"===t.type)return;const i=t;void 0!==i.minMove&&void 0===i.precision&&(i.precision=function(t){if(t>=1)return 0;let i=0;for(;i<8;i++){const n=Math.round(t);if(Math.abs(n-t)<1e-8)return i;t*=10}return i}(i.minMove))}function Oe(t){return function(t){if(O(t.handleScale)){const i=t.handleScale;t.handleScale={axisDoubleClickReset:{time:i,price:i},axisPressedMouseMove:{time:i,price:i},mouseWheel:i,pinch:i}}else if(void 0!==t.handleScale){const{axisPressedMouseMove:i,axisDoubleClickReset:n}=t.handleScale;O(i)&&(t.handleScale.axisPressedMouseMove={time:i,price:i}),O(n)&&(t.handleScale.axisDoubleClickReset={time:n,price:n})}const i=t.handleScroll;O(i)&&(t.handleScroll={horzTouchDrag:i,vertTouchDrag:i,mouseWheel:i,pressedMouseMove:i})}(t),t}class Be{constructor(t,i,n){this.Sw=new Map,this.kw=new Map,this.yw=new C,this.Cw=new C,this.Tw=new C,this.Pw=new he(i);const s=void 0===n?B(Se()):T(B(Se()),Oe(n));this.q_=i,this.aw=new Hs(t,s,i),this.aw.lm().l((t=>{this.yw.M()&&this.yw.m(this.Rw(t()))}),this),this.aw.am().l((t=>{this.Cw.M()&&this.Cw.m(this.Rw(t()))}),this),this.aw.Xc().l((t=>{this.Tw.M()&&this.Tw.m(this.Rw(t()))}),this);const e=this.aw.$t();this.Dw=new Re(e,this.aw.fb(),this.q_)}remove(){this.aw.lm().p(this),this.aw.am().p(this),this.aw.Xc().p(this),this.Dw.S(),this.aw.S(),this.Sw.clear(),this.kw.clear(),this.yw.S(),this.Cw.S(),this.Tw.S(),this.Pw.S()}resize(t,i,n){this.autoSizeActive()||this.aw._b(t,i,n)}addCustomSeries(t,i){const n=v(t),s=Object.assign(Object.assign({},h),n.defaultOptions());return this.Ow("Custom",s,i,n)}addAreaSeries(t){return this.Ow("Area",s,t)}addBaselineSeries(t){return this.Ow("Baseline",e,t)}addBarSeries(t){return this.Ow("Bar",i,t)}addCandlestickSeries(i={}){return function(t){void 0!==t.borderColor&&(t.borderUpColor=t.borderColor,t.borderDownColor=t.borderColor),void 0!==t.wickColor&&(t.wickUpColor=t.wickColor,t.wickDownColor=t.wickColor)}(i),this.Ow("Candlestick",t,i)}addHistogramSeries(t){return this.Ow("Histogram",r,t)}addLineSeries(t){return this.Ow("Line",n,t)}removeSeries(t){const i=d(this.Sw.get(t)),n=this.Pw.vd(i);this.aw.$t().vd(i),this.Bw(n),this.Sw.delete(t),this.kw.delete(i)}pw(t,i){this.Bw(this.Pw.Kb(t,i))}bw(t,i){this.Bw(this.Pw.iw(t,i))}subscribeClick(t){this.yw.l(t)}unsubscribeClick(t){this.yw.v(t)}subscribeCrosshairMove(t){this.Tw.l(t)}unsubscribeCrosshairMove(t){this.Tw.v(t)}subscribeDblClick(t){this.Cw.l(t)}unsubscribeDblClick(t){this.Cw.v(t)}priceScale(t){return new ke(this.aw,t)}timeScale(){return this.Dw}applyOptions(t){this.aw.$h(Oe(t))}options(){return this.aw.W()}takeScreenshot(){return this.aw.wb()}autoSizeActive(){return this.aw.kb()}chartElement(){return this.aw.yb()}paneSize(){const t=this.aw.Tb();return{height:t.height,width:t.width}}setCrosshairPosition(t,i,n){const s=this.Sw.get(n);if(void 0===s)return;const e=this.aw.$t().dr(s);null!==e&&this.aw.$t().ad(t,i,e)}clearCrosshairPosition(){this.aw.$t().od(!0)}Ow(t,i,n={},s){De(n.priceFormat);const e=T(B(l),B(i),n),r=this.aw.$t().dd(t,e,s),h=new Pe(r,this,this,this,this.q_);return this.Sw.set(h,r),this.kw.set(r,h),h}Bw(t){const i=this.aw.$t();i._d(t.St.Lu,t.St.hw,t.St.lw),t.ew.forEach(((t,i)=>i.J(t.$e,t.rw))),i.Wu()}Vw(t){return d(this.kw.get(t))}Rw(t){const i=new Map;t.Nb.forEach(((t,n)=>{const s=n.Qh(),e=ve(s)(t);if("Custom"!==s)c(Us(e));else{const t=n.Ta();c(!t||!1===t(e))}i.set(this.Vw(n),e)}));const n=void 0!==t.Lb&&this.kw.has(t.Lb)?this.Vw(t.Lb):void 0;return{time:t.Eb,logical:t.ee,point:t.Ib,hoveredSeries:n,hoveredObjectId:t.Fb,seriesData:i,sourceEvent:t.Wb}}}function Ve(t,i,n){let s;if(D(t)){const i=document.getElementById(t);c(null!==i,`Cannot find element in DOM with id=${t}`),s=i}else s=t;const e=new Be(s,i,n);return i.setOptions(e.options()),e}const Ae=Object.assign(Object.assign({},l),h);var ze=Object.freeze({__proto__:null,get ColorType(){return On},get CrosshairMode(){return et},get LastPriceAnimationMode(){return Rn},get LineStyle(){return o},get LineType(){return a},get MismatchDirection(){return Vi},get PriceLineSource(){return Dn},get PriceScaleMode(){return cn},get TickMarkType(){return Bn},get TrackingModeExitMode(){return Pn},createChart:function(t,i){return Ve(t,new Gn,Gn.zd(i))},createChartEx:Ve,customSeriesDefaultOptions:Ae,defaultHorzScaleBehavior:function(){return Gn},isBusinessDay:An,isUTCTimestamp:zn,version:function(){return"4.2.3"}});window.LightweightCharts=ze}();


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

]=]
} }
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
