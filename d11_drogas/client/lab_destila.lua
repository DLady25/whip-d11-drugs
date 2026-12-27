-- d11_drogas (cliente): fogareiro de destilacao da Bala Gato (spec §28). As pecas e os liquidos que todos veem, encher o balao com as maos e o
-- painel do fogo. Quem conta o tempo, o gas e a nota e o servidor (server/lab_destila.lua); a temperatura ideal nunca chega aqui.
local W = exports.whip_core
local C, L = Drogas.Config, Drogas.L
local K = C.Lab
local D, VB = K.destila, K.pecasQ.vBequer
local P, V = D.pecas, D.vidro
local Lab, Liq, Tris = DrogasLab, Drogas.Liq, Drogas.Tris
local function dz(n) return 'd11_drogas_destila_' .. n end

local N = nil   -- a cena aberta: { id, e, tipo = 'encher' | 'fogo', cam, ... }
local function minha(id) return N ~= nil and tostring(N.id) == tostring(id) and N or nil end

-- ------------------------------------------------------------------ espaco do fogareiro
local function base(e)
    local c, h = GetEntityCoords(e.obj), math.rad(e.h or 0.0)
    return { x = c.x, y = c.y, z = c.z, c = math.cos(h), s = math.sin(h) }
end
local function mundo(b, x, y, z) return b.x + x * b.c - y * b.s, b.y + x * b.s + y * b.c, b.z + z end
local function mundoV(b, p) return vector3(mundo(b, p[1], p[2], p[3])) end
local function existe(e) return e and e.obj and DoesEntityExist(e.obj) end
local function equipObj(id) for k, e in pairs(Lab.equips()) do if tonumber(k) == tonumber(id) then return e end end end
local function som(n) PlaySoundFrontend(-1, n or 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end

-- ------------------------------------------------------------------ pecas (client/lab.lua chama a cada volta do desenho; aqui, a cada quadro enquanto algo anda)
local function tempDe(id, k) local n = minha(id) return n and n.temp or k.tp or D.comeca end
function Lab.pecasDestila(id, e, v, peca)
    local k, n = e.k or {}, minha(id)
    local trincou = v and v.fim == 'trincou'
    local temp, dt = tempDe(id, k), math.min(0.1, GetFrameTime())
    local giro = -P.giro + 2 * P.giro * (temp - D.temp[1]) / (D.temp[2] - D.temp[1])
    e.dzGiro = e.dzGiro and e.dzGiro + (giro - e.dzGiro) * math.min(1.0, dt * 12.0) or giro
    peca(e, 'dzBotao', dz('botao'), P.botao, { P.botaoRot, e.dzGiro, 0.0 })
    peca(e, 'dzVisor', (k.on or n and n.tipo == 'fogo') and dz('visor') or nil, { 0.0, 0.0, 0.0 })
    peca(e, 'dzChama', k.on and dz(temp < 80 and 'chama1' or temp < 120 and 'chama2' or 'chama3') or nil, { 0.0, 0.0, 0.0 })
    peca(e, 'dzBalao', k.bal and not trincou and dz('balao') or nil, P.balao)
    peca(e, 'dzBequer', k.beq and K.modeloBequer or nil, P.bequer)
    peca(e, 'dzBotijao', k.bot and dz('botijao') or nil, P.botijao)
    peca(e, 'dzMangGas', k.bot and dz('mang_gas') or nil, { 0.0, 0.0, 0.0 })
    -- a mangueira do vapor so fica encaixada com mistura no balao; tirar: sobe e depois gira para o lado (por: o contrario)
    local fora = k.b and not (n and n.tipo == 'encher') and 0.0 or 1.0
    e.dzFora = e.dzFora or fora
    e.dzFora = e.dzFora < fora and math.min(fora, e.dzFora + dt / 0.9) or math.max(fora, e.dzFora - dt / 0.9)
    local function suave(x) x = math.max(0.0, math.min(1.0, x)) return x * x * (3 - 2 * x) end
    peca(e, 'dzVapor', dz('vapor'), { P.vapor[1], P.vapor[2], P.vapor[3] + P.vaporSobe * suave(e.dzFora * 2) }, { 0.0, 0.0, P.vaporGira * suave(e.dzFora * 2 - 1) })
    e.dzAnda = e.dzFora ~= fora or math.abs(giro - e.dzGiro) > 0.5
    if n and n.tipo == 'encher' then peca(e, 'dzVira', K.modeloBequer, n.off, { 0.0, n.rol, 180.0 }) else peca(e, 'dzVira', nil) end
end
K.modeloBequer = 'd11_drogas_lab_bequer'

-- ------------------------------------------------------------------ visor: 3 digitos de 7 segmentos na tela inclinada
local SEG = { [0] = 'abcdef', 'bc', 'abged', 'abgcd', 'fgbc', 'afgcd', 'afgedc', 'abc', 'abcdefg', 'abcdfg' }
local function digitos(b, temp)
    local w, h, passo, g = P.digito[1], P.digito[2], P.digito[3], 0.0026
    local U, F, T = P.telaU, P.telaN, P.tela
    local function pt(x, y) return vector3(mundo(b, T[1] + x + F[1] * 0.0008, T[2] + U[2] * y + F[2] * 0.0008, T[3] + U[3] * y + F[3] * 0.0008)) end
    local function barra(x0, y0, x1, y1)   -- de frente para quem olha a tela: anti-horario
        local a, q, c, d = pt(x0, y0), pt(x1, y0), pt(x1, y1), pt(x0, y1)
        if Tris.cabe() then DrawPoly(a.x, a.y, a.z, q.x, q.y, q.z, c.x, c.y, c.z, 255, 168, 44, 255) end
        if Tris.cabe() then DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, d.x, d.y, d.z, 255, 168, 44, 255) end
    end
    local txt = ('%3d'):format(math.floor(temp + 0.5))
    local mw, mh, f = w / 2, h / 2, 0.0005   -- f = fresta entre os segmentos
    for i = 1, 3 do
        local n = tonumber(txt:sub(i, i))
        if n then
            local x = (i - 2) * passo
            local s = {}
            for c in SEG[n]:gmatch('%a') do s[c] = true end
            if s.a then barra(x - mw + g, mh - g, x + mw - g, mh) end
            if s.g then barra(x - mw + g, -g / 2, x + mw - g, g / 2) end
            if s.d then barra(x - mw + g, -mh, x + mw - g, -mh + g) end
            if s.f then barra(x - mw, f, x - mw + g, mh - f) end
            if s.b then barra(x + mw - g, f, x + mw, mh - f) end
            if s.e then barra(x - mw, -mh + f, x - mw + g, -f) end
            if s.c then barra(x + mw - g, -mh + f, x + mw, -f) end
        end
    end
end

-- ------------------------------------------------------------------ o que todos veem: balao esvaziando, bequer enchendo, gota a gota
local FERVE = { under = 0.05, ['in'] = 0.50, over = 1.0 }
local vistos = {}
local function novoBequer() return Liq.vaso(0.0422, VB.z, VB.boca - VB.z - 0.006) end
local function anda(e, campo, quer, dt)   -- o servidor manda de 1 em 1 ml: o nivel desce liso
    local v = e[campo]
    if not v or math.abs(v - quer) > 6.0 then v = quer end
    e[campo] = v + (quer - v) * math.min(1.0, dt * 0.8)
    return e[campo]
end
local function liquidos(x, dt)
    local e, k, n, b = x.e, x.e.k or {}, minha(x.id), base(x.e)
    local v = Lab.est[tonumber(x.id)]
    local rgb, ml = k.b and k.b.rgb, k.b and anda(e, 'dzMlB', k.b.ml, dt) or 0.0
    if n and n.tipo == 'encher' then rgb, ml = n.cor, n.dentro end
    if not k.b then e.dzMlB = nil end
    if rgb and rgb[1] and ml > 0.3 and not (v and v.fim) then
        local cx, cy, cz = mundo(b, P.balao[1], P.balao[2], P.balao[3] + V.meio)
        local ferve = k.on and FERVE[k.z] or 0.0
        Liq.visto(vistos, x.id .. 'b', n and 0 or x.longe and 250 or k.on and 33 or 100, function() return {} end, function(s, d)
            Liq.bola(s, cx, cy, cz, V.r, L.dzNivel(ml), rgb, d, { op = 0.92, ferve = ferve }, x.longe)
        end)
    else vistos[x.id .. 'b'] = nil end
    local mq = k.rgb and anda(e, 'dzMlQ', k.ml or 0, dt) or 0.0
    if not k.rgb then e.dzMlQ = nil end
    local beq
    if mq > 0.3 then
        beq = Liq.visto(vistos, x.id .. 'q', x.longe and 250 or k.on and 50 or 120, novoBequer, function(s, d)
            local bx, by, bz = mundo(b, P.bequer[1], P.bequer[2], P.bequer[3])
            Liq.passo(s, Liq.eixos(bx, by, bz, e.h or 0.0, 0.0), mq * VB.ml, k.rgb, d, { op = 0.80 })
            Liq.desenhar(s, x.longe)
        end)
    else vistos[x.id .. 'q'] = nil end
    if x.longe then return end
    -- o destilado pinga do bico
    if k.on and k.rgb and k.z and k.z ~= 'under' then
        local gx, gy, gz = mundo(b, P.bico[1], P.bico[2], P.bico[3])
        local g = e.dzGota or { t = 0.0, pingos = {} }
        e.dzGota = g
        g.t = g.t + dt / (k.z == 'over' and 0.5 or 1.3)
        if g.t >= 1.0 then
            g.t = 0.0
            local chao = b.z + VB.z + math.max(0.0005, mq * VB.ml)
            Liq.pingo(g, { gx, gy, gz - 0.005 }, { 0.0, 0.0, -0.05 }, 0.0022, k.rgb, chao, beq and function() Liq.onda(beq, 0.012, 0.0, 0.0016) end or nil)
        else Liq.gota(gx, gy, gz, 0.0024 * math.min(1.0, 0.25 + g.t), g.t, k.rgb, 0.85) end
    end
    if e.dzGota then Liq.pingos(e.dzGota, dt, 0.85) end
end
CreateThread(function()
    local perto, prox, antes = {}, 0, GetGameTimer()
    while true do
        local t = GetGameTimer()
        local dt = math.min(0.1, (t - antes) / 1000)
        antes = t
        if t >= prox then
            prox, perto = t + 500, {}
            local eu, todos = GetEntityCoords(PlayerPedId()), Lab.equips()
            for id, e in pairs(todos) do
                if e.t == 'lab_chapa' and existe(e) then
                    local d = #(eu - GetEntityCoords(e.obj))
                    if d < 12.0 then perto[#perto + 1] = { id = id, e = e, longe = d > 4.0 or Lab.eu ~= nil and minha(id) == nil } end
                end
            end
            local ficam = {}
            for _, x in ipairs(perto) do ficam[x.id .. 'b'], ficam[x.id .. 'q'] = true, true end
            for id in pairs(vistos) do if not ficam[id] then vistos[id] = nil end end
        end
        if #perto > 0 then
            local tem = Liq.quadro(GetFinalRenderedCamCoord())
            for _, x in ipairs(perto) do
                if existe(x.e) then
                    if x.e.dzAnda and x.e.d and Lab.est[tonumber(x.id)] == nil then
                        local ok, err = pcall(Lab.pecas, tostring(x.id), x.e, x.e.d)
                        if not ok then print('[d11_drogas] destila pecas: ' .. tostring(err)) x.e.dzAnda = false end
                    end
                    if tem then
                        local ok, err = pcall(liquidos, x, dt)
                        if not ok then print('[d11_drogas] destila: ' .. tostring(err)) end
                    end
                    local k, n = x.e.k or {}, minha(x.id)
                    if not x.longe and (k.on or n and n.tipo == 'fogo') then digitos(base(x.e), tempDe(x.id, k)) end
                end
            end
        end
        Wait(#perto > 0 and 0 or 500)
    end
end)

-- ------------------------------------------------------------------ prompts
function Lab.opcoesDestila(id, equipDe, livre, mandar)
    local function k() local e = equipDe() return e and e.k or {} end
    local function op(acao, label, icone, quando, hold)
        return { id = acao[1], label = label, icon = icone, holdMs = hold or 0, canInteract = function() return livre() and quando(k()) == true end, onSelect = function() mandar(id, acao[2] or acao[1]) end }
    end
    return {
        op({ 'coletar' }, _T('Recolher o destilado'), 'pickup', function(x) return x.m == true end),
        op({ 'fogo' }, _T('Fogo e temperatura'), 'hands', function(x) return x.b ~= nil end),
        op({ 'encher' }, _T('Encher o balão'), 'hands', function(x) return x.bal == true and x.beq == true and not x.b and not x.m end),
        op({ 'montar' }, _T('Pôr o balão e o béquer'), 'hands', function(x) return not x.on and not x.b and not x.m and not (x.bal and x.beq) end),
        op({ 'gas' }, _T('Ligar o botijão de gás'), 'hands', function(x) return not x.on and not x.bot end),
        op({ 'trocar', 'gas' }, _T('Trocar o botijão de gás'), 'hands', function(x) return not x.on and x.bot == true and (x.gas or 0) < 90 end),
        op({ 'desmontar' }, _T('Desmontar'), 'object', function(x) return not x.on and not x.b and not x.m and (x.bot or x.bal or x.beq) == true end, 600),
    }
end

-- ------------------------------------------------------------------ cena: camera de perto, tela e teclas
local function nui(t) t.action = 'labq' SendNUIMessage(t) end
local function mandarQ(acao, v) TriggerServerEvent('d11_drogas:labQ', tonumber(N.id), acao, '-', math.floor((v or 0) + 0.5)) end
local function guia(g) local chave = json.encode(g) if chave ~= N.guia then N.guia = chave nui({ on = true, guia = g }) end end
local function nome(txt) if txt ~= N.nome then N.nome = txt nui({ nome = txt }) end end
local JP = function(c) return IsDisabledControlJustPressed(0, c) end
local function esc() return JP(200) or JP(322) or (JP(177) and not JP(25)) end
local QUADRO = {}
local function abrir(id, tipo, d, cam, olha, fov)
    local e = equipObj(id)
    if N or Lab.eu or not existe(e) then return TriggerServerEvent('d11_drogas:labQ', tonumber(id), 'sair', '-', 0) end
    local n = { id = id, e = e, tipo = tipo, b = base(e), fov = fov, fio = {} }
    for k, v in pairs(d) do n[k] = v end
    n.camPos, n.olha = mundoV(n.b, cam), mundoV(n.b, olha)
    N = n
    Lab.eu = { id = id, jogo = 'destila' }
    W:BlockControls('labq', { mode = true, controls = { 199, 200 } })   -- o Esc e nosso
    n.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', n.camPos.x, n.camPos.y, n.camPos.z, 0.0, 0.0, 0.0, fov, false, 2)
    PointCamAtCoord(n.cam, n.olha.x, n.olha.y, n.olha.z)
    SetCamActive(n.cam, true)
    RenderScriptCams(true, true, 700, true, true)
    Lab.camCena = n.cam
    Lab.mexer(e, K.anim.dosar)
    CreateThread(function()
        local antes = GetGameTimer()
        while N == n do
            local t = GetGameTimer()
            local dt = math.min(0.1, (t - antes) / 1000)
            antes = t
            DisableAllControlActions(0)
            SetEntityLocallyInvisible(PlayerPedId())
            if not existe(e) then
                if not n.saindo then n.saindo = true mandarQ('sair') end
            else
                local ok, err = pcall(QUADRO[tipo], dt, t)
                if not ok then print('[d11_drogas] destila cena: ' .. tostring(err)) end
            end
            Wait(0)
        end
    end)
end
function Lab.destilaFim(id)
    local n = minha(id)
    if not n then return end
    RenderScriptCams(false, true, 600, true, true)
    DestroyCam(n.cam, false)
    N, Lab.camCena = nil, nil
    nui({ on = false })
    if n.e.d and existe(n.e) then pcall(Lab.pecas, tostring(id), n.e, n.e.d) end   -- tira o bequer da mao na hora
    SetTimeout(350, function() if not N and not (Lab.eu and Lab.eu.jogo == 'quimica') then W:UnblockControls('labq') end end)
end

-- ------------------------------------------------------------------ encher o balao: mirar na boca e virar o bequer aos poucos
local BQ = Liq.BOCAS.bequer
local BOCAZ = P.balao[3] + V.boca
RegisterNetEvent('d11_drogas:labBalao', function(id, d)
    if type(d) ~= 'table' or type(d.cor) ~= 'table' then return end
    abrir(id, 'encher', { cor = d.cor, ml = d.ml, resta = d.ml, dentro = 0.0, fora = 0.0, f = 0.0, x = 0.04, rol = 14.0, off = { 0.25, P.balao[2], BOCAZ + 0.03 }, v = novoBequer() },
        { 0.075, -0.60, 0.475 }, { 0.055, 0.010, 0.300 }, 38.0)
end)
function QUADRO.encher(dt, t)
    local n = N
    local cx, aperta = GetDisabledControlNormal(0, 239), false
    if not n.saindo and not n.acabou then
        SetMouseCursorActiveThisFrame()
        aperta = IsDisabledControlPressed(0, 24) and n.resta > 0.05
        guia(n.saiu and { { 'segura', _T('Verter aos poucos') } } or { { 'segura', _T('Verter aos poucos') }, { 'Esc', _T('Sair') } })
        if esc() and not n.saiu then n.saindo = true mandarQ('sair') return end
        -- o cursor leva o fio: mira na boca do balao
        local bx, by, bz = mundo(n.b, P.balao[1], P.balao[2], BOCAZ)
        local ok, sx = GetScreenCoordFromWorldCoord(bx, by, bz)
        if ok then
            local larg = 2 * math.tan(math.rad(n.fov) / 2) * #(vector3(bx, by, bz) - n.camPos) * GetAspectRatio(false)
            local quer = math.max(-0.05, math.min(0.09, (cx - sx) * larg))
            if math.abs(quer) < 0.011 then quer = quer * 0.35 end   -- perto do meio ele ajuda
            n.x = n.x + (quer - n.x) * math.min(1.0, dt * 9.0)
        end
    end
    -- inclina: quanto mais tempo segurando, mais sai
    if aperta then n.f = math.min(1.0, n.f + dt / 1.8) else n.f = math.max(0.0, n.f - dt * 4.0) end
    local cheia = n.resta / K.quim.bequer
    local virado = n.f > 0 or n.fio.frente ~= nil
    local ang = virado and 58.0 + 48.0 * (1.0 - cheia) or 14.0
    n.rol = n.rol + (ang + 10.0 * n.f - n.rol) * math.min(1.0, dt * (virado and 8.0 or 5.0))
    local ox, oz, falta = Liq.pousar(BQ, n.rol, BQ.g, BOCAZ + 0.022, { r = V.fora, h = BOCAZ, chao = 0.02 }, 0.008)
    local quer = { P.balao[1] + n.x - ox, P.balao[2], oz }   -- ox e para a frente dele; ele olha para -x (giro de 180)
    for i = 1, 3 do n.off[i] = n.off[i] + (quer[i] - n.off[i]) * math.min(1.0, dt * 14.0) end
    local d = math.abs(n.x)
    local sai, dentro = 0.0, d < V.gargalo + 0.0035
    if n.f >= 0.10 and falta < 0.006 and n.rol >= ang - 6.0 and math.abs(n.off[1] - quer[1]) + math.abs(n.off[3] - oz) < 0.012 then
        local ml = math.min(n.resta, D.fluxo * n.f * n.f * dt)
        local cabe = dentro and math.min(ml, 11.0 * dt) or 0.0   -- o gargalo e estreito: muito de uma vez, transborda
        n.resta, n.dentro, n.fora, n.saiu = n.resta - ml, n.dentro + cabe, n.fora + ml - cabe, true
        sai = math.max(0.2, n.f)
        n.molha = ml - cabe > 0.0
    else n.molha = false end
    -- desenho: bequer, fio e respingo (o liquido do balao sai na volta de todos)
    if Liq.quadro(n.camPos) then
        local x, y, z = mundo(n.b, n.off[1], n.off[2], n.off[3])
        local M = Liq.eixos(x, y, z, (n.e.h or 0.0) + 180.0, n.rol)
        if n.resta > 0.05 then Liq.passo(n.v, M, n.resta * VB.ml, n.cor, dt, { op = 0.92 }) Liq.desenhar(n.v) end
        local chao   -- onde o fio bate: no liquido la dentro, no vidro ou na mesa
        if dentro then chao = P.balao[3] + V.fundo + L.dzNivel(n.dentro)
        elseif d < V.r then chao = P.balao[3] + V.meio + math.sqrt(V.r * V.r - d * d) else chao = 0.002 end
        local bate = Liq.jorro(n.fio, M, BQ, n.b.z + chao, sai, BQ.g * 0.7, n.cor, 0.95, dt, { visc = 0.5 })
        if n.molha and math.random() < dt * 40 then
            local rx, ry, rz = mundo(n.b, P.balao[1] + n.x, P.balao[2], dentro and BOCAZ or chao)
            if dentro or bate then Liq.respingo(n.fio, rx, ry, rz, 2, 0.45, n.cor, 0.0016) end
        end
        Liq.pingos(n.fio, dt, 0.95)
    end
    nome(_T('No balão: %d ml. Fora: %d ml'):format(math.floor(n.dentro + 0.5), math.floor(n.fora + 0.5)))
    if n.resta <= 0.05 and not n.acabou then n.acabou = t end
    if n.acabou and not n.saindo and t - n.acabou > 900 then
        n.saindo = true
        som('SELECT')
        mandarQ('encheu', math.min(1000, 1000 * n.dentro / n.ml))
    end
end

-- ------------------------------------------------------------------ painel do fogo: girar o botao, acender e apagar
RegisterNetEvent('d11_drogas:labPainel', function(id, d)
    if type(d) ~= 'table' then return end
    local temp = tonumber(d.temp) or D.comeca
    abrir(id, 'fogo', { temp = temp, tf = temp + 0.0, dita = temp }, { -0.03, -0.66, 0.36 }, { 0.010, -0.020, 0.135 }, 40.0)
end)
local ESTADO = { under = _T('não evapora'), ['in'] = _T('evaporando'), over = _T('subindo! Baixe o fogo') }
function QUADRO.fogo(dt, t)
    local n, k = N, N.e.k or {}
    if n.saindo then return end
    SetMouseCursorActiveThisFrame()
    local cx = GetDisabledControlNormal(0, 239)
    if IsDisabledControlPressed(0, 24) then   -- arrastar para o lado gira
        if n.cx then n.tf = n.tf + (cx - n.cx) * 220.0 end
        n.cx = cx
    else n.cx = nil end
    if JP(241) or JP(15) then n.tf = n.tf + 1 elseif JP(242) or JP(14) then n.tf = n.tf - 1 end
    for ctl, s in pairs({ [34] = -1, [35] = 1 }) do   -- A e D: um toque = 1 °C; segurando, anda
        if JP(ctl) then n.tf, n.repete = math.floor(n.tf + 0.5) + s, t + 350
        elseif IsDisabledControlPressed(0, ctl) and n.repete and t >= n.repete then n.tf, n.repete = n.tf + s, t + 55 end
    end
    n.tf = math.max(D.temp[1], math.min(D.temp[2], n.tf))
    n.temp = math.floor(n.tf + 0.5)
    local function dizer() if n.dita ~= n.temp then n.dita = n.temp n.diz = t mandarQ('temp', n.temp) end end
    if n.dita ~= n.temp and t - (n.diz or 0) >= 350 then dizer() end
    if JP(23) and t - (n.f or 0) > 600 then
        n.f = t
        dizer()
        som('SELECT')
        mandarQ(k.on and 'apaga' or 'acende')
    elseif esc() or not k.b then   -- acabou ou trincou: nao tem mais o que regular
        n.saindo = true
        dizer()
        return mandarQ('sair')
    end
    guia({ { 'segura', _T('Girar o botão') }, { 'A D', _T('1 °C por toque') }, { 'F', k.on and _T('Apagar') or _T('Acender') }, { 'Esc', _T('Sair') } })
    nome(_T('%d °C, %s. Gás: %d%%'):format(n.temp, k.on and (ESTADO[k.z] or '') or _T('fogo apagado'), k.gas or 0))
end

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    if N then RenderScriptCams(false, false, 0, true, true) DestroyCam(N.cam, false) W:UnblockControls('labq') end
end)
