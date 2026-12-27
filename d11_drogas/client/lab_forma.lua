-- d11_drogas (cliente): quebrar a placa e embalar, com as maos na bandeja (spec §22; pedido do D11, 2026-12-23).
--   QUEBRAR  o martelinho segue o cursor; cada clique e uma martelada no pedaco debaixo dele: racha, depois vira cristal.
--   EMBALAR  como o saquinho da weed: puxa um sache da pilha, arrasta o cristal para dentro, ele fecha e vai para os prontos.
-- Quem conta e o servidor (server/lab_forma.lua).
local W = exports.whip_core
local C, L = Drogas.Config, Drogas.L
local K = C.Lab
local Q, E = K.quebra, K.embala
local Lab = DrogasLab
local function lab(n) return 'd11_drogas_lab_' .. n end
local DEITA = -90.0
local MART = { x = -0.026, z = 0.0675 }   -- centro da face que bate, no espaco do martelinho (lab.py)

local F = nil   -- a cena: { id, e, fase, cor, golpes, bat, tem[i], lado, p[nome] = { model, off, rot, vai, gira }, saq, abertos, prontos, mao }
local function nui(t) t.action = 'labq' SendNUIMessage(t) end
local function som(n) PlaySoundFrontend(-1, n or 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end
local function mandar(acao, i) TriggerServerEvent('d11_drogas:labQ', tonumber(F.id), acao, '-', i or 0) end
local function giroDe(i) return i > 5 and 180.0 or 0.0 end
-- pedaco rachado: fica um pouco solto, cada um do seu jeito
local function tortoDe(i) return { 1.6 * ((i * 7) % 5 - 2) / 2, 1.6 * ((i * 3) % 5 - 2) / 2, giroDe(i) + 1.5 * ((i * 5) % 3 - 1) } end
-- visto por quem embala -> espaco do equipamento (lado = -1: esta atras da forma)
local function daqui(x, y) return x * F.lado, y * F.lado end

-- ------------------------------------------------------------------ o que aparece (client/lab.lua chama a cada volta, para todos)
local function parada(f)   -- sem ninguem mexendo daqui: pedacos ou cristais no lugar
    local t = {}
    if f.r then
        for i = 1, #Q.pedacos do
            if (tonumber(f.r:sub(i, i)) or 0) > 0 then local x, y = E.cristal(i) t['mt' .. i] = { model = lab('cristais_' .. f.c), off = { x, y, Q.fundo }, rot = { 0.0, 0.0, i * 77.0 % 360.0 } } end
        end
    elseif f.b then
        local max = Q.golpes
        for i, p in ipairs(Q.pedacos) do
            local n = tonumber(f.b:sub(i, i)) or 0
            if n >= max then t['mt' .. i] = { model = lab('cristais_' .. f.c), off = { p[1], p[2], Q.fundo }, rot = { 0.0, 0.0, i * 77.0 % 360.0 } }
            else t['pd' .. i] = { model = lab(('caco%d_%s'):format((i - 1) % 5 + 1, f.c)), off = { p[1], p[2], Q.fundo + (n > 0 and 0.0016 or 0.0) }, rot = n > 0 and tortoDe(i) or { 0.0, 0.0, giroDe(i) } } end
        end
    end
    return t
end
--- Pecas da placa quebrada. Devolve true quando elas estao no lugar da placa inteira.
function Lab.pecasForma(id, e, f, peca)
    local minha = F ~= nil and tostring(F.id) == tostring(id)
    local quer = minha and F.p or f and f.c and parada(f) or {}
    local lista, usa = {}, {}
    for nome, s in pairs(quer) do lista[#lista + 1] = { nome, s } end   -- copia: carregar modelo cede a vez
    for _, x in ipairs(lista) do usa[x[1]] = true peca(e, x[1], x[2].model, x[2].off, x[2].rot) end
    for n in pairs(e.daForma or {}) do if not usa[n] then peca(e, n, nil) end end
    e.daForma = usa
    return minha and F.quebrou == true or not minha and next(quer) ~= nil
end

-- ------------------------------------------------------------------ camera e cursor
local function base()
    local c, h = GetEntityCoords(F.e.obj), math.rad(F.e.h or 0.0)
    F.b = { x = c.x, y = c.y, z = c.z, c = math.cos(h), s = math.sin(h) }
end
local function mundo(x, y, z) local b = F.b return vector3(b.x + x * b.c - y * b.s, b.y + x * b.s + y * b.c, b.z + z) end
local function olhar(fase)
    local v = Q.camera[fase]
    local cx, cy = daqui(v[1][1], v[1][2])
    local ax, ay = daqui(v[2][1], v[2][2])
    F.quer = { pos = mundo(cx, cy, v[1][3]), olha = mundo(ax, ay, v[2][3]), fov = v[3] }
end
local function camera(dt)
    local v, k = F.ve, math.min(1.0, dt * 4.0)
    v.pos, v.olha, v.fov = v.pos + (F.quer.pos - v.pos) * k, v.olha + (F.quer.olha - v.olha) * k, v.fov + (F.quer.fov - v.fov) * k
    SetCamCoord(F.cam, v.pos.x, v.pos.y, v.pos.z)
    PointCamAtCoord(F.cam, v.olha.x, v.olha.y, v.olha.z)
    SetCamFov(F.cam, v.fov)
end
local function noCursor(alto)   -- onde o cursor aponta, no plano deitado a `alto` do fundo (espaco do equipamento)
    local cx, cy = GetDisabledControlNormal(0, 239), GetDisabledControlNormal(0, 240)
    local v = F.ve
    local f = v.olha - v.pos
    f = f / #f
    local r = vector3(f.y, -f.x, 0.0)
    r = r / #r
    local u = vector3(r.y * f.z - r.z * f.y, r.z * f.x - r.x * f.z, r.x * f.y - r.y * f.x)
    local ty = math.tan(math.rad(v.fov) / 2)
    local d = f + r * ((cx * 2 - 1) * ty * GetAspectRatio(false)) + u * ((1 - cy * 2) * ty)
    local z = F.b.z + alto
    local w = v.pos + d * (d.z < -0.05 and (z - v.pos.z) / d.z or 2.0)
    local x, y = w.x - F.b.x, w.y - F.b.y
    return math.max(-0.30, math.min(0.30, x * F.b.c + y * F.b.s)), math.max(-0.24, math.min(0.24, -x * F.b.s + y * F.b.c))
end
local function acender(nome)
    local p = nome and F.e.pecas and F.e.pecas[nome]
    local o = p and DoesEntityExist(p.obj) and p.obj or nil
    if F.luz == o then return end
    if F.luz and DoesEntityExist(F.luz) then SetEntityDrawOutline(F.luz, false) end
    F.luz = o
    if o then SetEntityDrawOutlineColor(255, 105, 180, 255) SetEntityDrawOutline(o, true) end
end
local function dizer(guia, nome)
    local chave = json.encode(guia) .. (nome or '')
    if chave == F.dito then return end
    F.dito = chave
    nui({ on = true, guia = guia, nome = nome or false })
end

-- ------------------------------------------------------------------ lascas voando
local function lascar(x, y, n)
    local c = mundo(x, y, Q.fundo + 0.016)
    for _ = 1, n do
        local a, v = math.random() * 6.283, 0.15 + math.random() * 0.35
        F.lascas[#F.lascas + 1] = { p = c, v = vector3(math.cos(a) * v, math.sin(a) * v, 0.35 + math.random() * 0.45), s = 0.0015 + math.random() * 0.003, a = a, t = 0.0 }
    end
end
local function voar(dt)
    local cor = K.placaRGB[F.cor] or { 246, 70, 160 }
    for i = #F.lascas, 1, -1 do
        local q = F.lascas[i]
        q.t, q.v = q.t + dt, q.v - vector3(0.0, 0.0, 3.2 * dt)
        q.p = q.p + q.v * dt
        if q.t > 0.6 or q.p.z < F.b.z then table.remove(F.lascas, i)
        else
            local g = q.a + q.t * 14.0
            local a = q.p + vector3(math.cos(g) * q.s, math.sin(g) * q.s, q.s * 0.5)
            local b = q.p + vector3(math.cos(g + 2.2) * q.s, math.sin(g + 2.2) * q.s, -q.s * 0.5)
            local c = q.p + vector3(math.cos(g + 4.3) * q.s, math.sin(g + 4.3) * q.s, q.s * 0.3)
            DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, cor[1], cor[2], cor[3], 255)
            DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, b.x, b.y, b.z, cor[1], cor[2], cor[3], 255)
        end
    end
end

-- ------------------------------------------------------------------ quebrar
local function porPedaco(i)   -- o pedaco i conforme os golpes que ja levou
    local n, p = F.bat[i], Q.pedacos[i]
    if n >= F.golpes then
        F.p['pd' .. i] = nil
        F.p['mt' .. i] = { model = lab('cristais_' .. F.cor), off = { p[1], p[2], Q.fundo }, rot = { 0.0, 0.0, i * 77.0 % 360.0 } }
    else
        F.p['pd' .. i] = { model = lab(('caco%d_%s'):format((i - 1) % 5 + 1, F.cor)), off = { p[1], p[2], Q.fundo + (n > 0 and 0.0016 or 0.0) }, rot = n > 0 and tortoDe(i) or { 0.0, 0.0, giroDe(i) } }
    end
end
local function porPlaca()
    F.quebrou = false
    for _, n in ipairs(F.bat) do if n > 0 then F.quebrou = true end end
    if F.quebrou then for i = 1, #Q.pedacos do porPedaco(i) end end
end
local function impacto(x, y)
    local i, d = L.labPedaco(x, y, function(k) return F.bat[k] < F.golpes end)
    local c = mundo(x, y, 0.03)
    if not i or d > Q.alcance then return som('CANCEL') end
    PlaySoundFromCoord(-1, 'Drill_Pin_Break', c.x, c.y, c.z, 'DLC_HEIST_FLEECA_SOUNDSET', false, 8, false)
    F.bat[i] = F.bat[i] + 1
    if not F.quebrou then porPlaca() else porPedaco(i) end   -- a 1a martelada ja racha a placa toda
    lascar(x, y, F.bat[i] >= F.golpes and 16 or 7)
    ShakeCam(F.cam, 'SMALL_EXPLOSION_SHAKE', 0.012)
    mandar('bate', i)
    F.ultimo = GetGameTimer()
end
local function quebrar(t)
    local x, y = noCursor(Q.fundo + 0.016)
    local g = F.golpe
    if not g and IsDisabledControlJustPressed(0, 24) and t - (F.bateu or 0) >= Q.entre then
        g = { t0 = t, x = x, y = y }
        F.golpe, F.bateu = g, t
    end
    local k = 0.0   -- 0 = no alto, 1 = na placa
    if g then
        local q = t - g.t0
        k = q < 90 and (q / 90) ^ 2 or math.max(0.0, 1.0 - (q - 90) / 170)
        x, y = g.x, g.y
        if q >= 90 and not g.foi then g.foi, k = true, 1.0 impacto(x, y) end
        if q >= 260 then F.golpe = nil end
    end
    local rol, yaw = -90.0 + 38.0 * (1.0 - k), -35.0 + (F.lado < 0 and 180.0 or 0.0)
    local r, w = math.rad(rol), math.rad(yaw)
    local ox, oz = MART.x * math.cos(r) + MART.z * math.sin(r), -MART.x * math.sin(r) + MART.z * math.cos(r)
    local alvo = Q.fundo + 0.017 + 0.045 * (1.0 - k)
    F.p.mart = { model = lab('martelinho'), off = { x - ox * math.cos(w), y - ox * math.sin(w), alvo - oz }, rot = { 0.0, rol, yaw } }
    local falta = 0
    for _, n in ipairs(F.bat) do if n < F.golpes then falta = falta + 1 end end
    if falta == 0 and t - (F.ultimo or t) > 1500 then   -- o servidor perdeu alguma martelada: volta ao que ele tem
        local b = F.e.k and F.e.k.b
        if b then for i = 1, #Q.pedacos do F.bat[i] = tonumber(b:sub(i, i)) or 0 end F.p = {} porPlaca() end
        F.ultimo = t
    end
    dizer({ { 'clique', _T('Bater na placa') }, { 'Esc', _T('Sair') } })
end

-- ------------------------------------------------------------------ embalar
local function lugarSache(q, i) local x, y = daqui(q[1] + 0.0015 * (i % 2), q[2]) return { x, y, 0.0085 + 0.0095 * (i - 1) } end
local function virado(g) return (g or 0.0) + (F.lado < 0 and 180.0 or 0.0) end
local function arrumarSaches()   -- a pilha de vazios e a dos prontos
    local livres = math.max(0, F.saq - #F.abertos - (F.mao and F.mao.novo and 1 or 0))
    for i = 1, 3 do
        local x, y = daqui(E.pilha[1] - 0.002 * (i % 2), E.pilha[2] - 0.002 * i)
        F.p['sv' .. i] = i <= math.min(3, livres) and { model = lab('sache_vazio'), off = { x, y, 0.0050 + 0.0025 * i }, rot = { DEITA, 0.0, virado(i * 3.0 - 6.0) } } or nil
    end
    while #F.prontos > 4 do F.p[table.remove(F.prontos, 1)] = nil end
    for i, nome in ipairs(F.prontos) do F.p[nome].vai = lugarSache(E.pronto, i) end
end
local function comecarEmbalar(d)
    local tem, velho = {}, F.p
    for i = 1, #Q.pedacos do tem[i] = tonumber(d.cr:sub(i, i)) or 0 end   -- quantos cristais cada montinho ainda tem
    F.fase, F.cor, F.tem, F.saq, F.abertos, F.prontos, F.mao, F.golpe, F.p, F.quebrou, F.n = 'embalar', d.cor, tem, d.saq or 0, {}, {}, nil, nil, {}, true, 0
    for i = 1, #Q.pedacos do
        if tem[i] > 0 then   -- acabou de quebrar: os montinhos deslizam para o lado e abrem espaco para os saches
            local x, y = daqui(E.cristal(i))
            local era = velho['mt' .. i]
            F.p['mt' .. i] = { model = lab('cristais_' .. F.cor), off = era and era.off or { x, y, Q.fundo }, rot = { 0.0, 0.0, i * 77.0 % 360.0 }, vai = { x, y, Q.fundo }, casa = { x, y, Q.fundo } }
        end
    end
    arrumarSaches()
    olhar('embalar')
end
local function dentro(nome, x, y, folga)   -- x, y em cima do sache deitado?
    local o = F.p[nome].vai or F.p[nome].off
    return math.abs(x - o[1]) < E.meia[1] + folga and math.abs(y - (o[2] + E.meia[2] * F.lado)) < E.meia[2] + folga
end
local function sob(x, y)
    local melhor, md = nil, 0.027
    for i, tem in ipairs(F.tem) do
        local s = tem > 0 and F.p['mt' .. i]
        if s and not s.preso then
            local d = math.sqrt((s.off[1] - x) ^ 2 + (s.off[2] - y) ^ 2)
            if d < md then melhor, md = i, d end
        end
    end
    if melhor then return 'mt' .. melhor, melhor end
    if F.p.sv1 and dentro('sv1', x, y, 0.004) then return 'sv1' end
end
local function vagaLivre()
    for k, v in ipairs(E.vaga) do
        local usada = false
        for _, a in ipairs(F.abertos) do if a.vaga == k then usada = true end end
        if not usada then return k, v end
    end
end
local function sacheEm(x, y)   -- sache aberto que recebe o cristal
    for _, a in ipairs(F.abertos) do if not a.espera and dentro(a.nome, x, y, 0.010) then return a end end
end
local function embalar(t)
    local alto = F.mao and 0.036 or 0.012
    local x, y = noCursor(alto)
    local aperta = IsDisabledControlPressed(0, 24)
    local nome, dica = nil, nil
    if F.mao then
        local m = F.mao
        local s = F.p[m.nome]
        s.vai = { x + m.dx, y + m.dy, alto }
        local alvo = m.i and sacheEm(x, y) or nil
        nome = alvo and alvo.nome or m.nome
        dica = m.i and (alvo and _T('Solte no sachê') or #F.abertos == 0 and _T('Puxe um sachê primeiro') or _T('Cristal')) or _T('Sachê')
        if not aperta then
            F.mao = nil
            if alvo then   -- cai dentro; o servidor confirma
                alvo.espera, s.preso = { i = m.i, t = t }, true
                local o = F.p[alvo.nome].vai
                s.vai = { o[1], o[2] + 0.024 * F.lado, o[3] - 0.004 }
                mandar('ensaca', m.i)
                som()
            elseif m.i then s.vai = s.casa som('CANCEL')
            else
                local k, v = vagaLivre()
                local px, py = daqui(E.pilha[1], E.pilha[2] + E.meia[2])
                if k and (x - px) ^ 2 + (y - py) ^ 2 > 0.022 ^ 2 then   -- saiu da pilha: abre na vaga da frente
                    local vx, vy = daqui(v[1], v[2])
                    s.vai = { vx, vy, 0.0100 }
                    F.abertos[#F.abertos + 1] = { nome = m.nome, vaga = k }
                    som()
                else F.p[m.nome] = nil som('CANCEL') end
                arrumarSaches()
            end
        end
    else
        local i
        nome, i = sob(x, y)
        if i then dica = _T('Cristal') elseif nome then dica = _T('Sachê vazio (você tem %d)'):format(F.saq) end
        if nome and IsDisabledControlJustPressed(0, 24) then
            if i then
                local s = F.p[nome]
                F.mao = { nome = nome, i = i, dx = (s.off[1] - x) * 0.5, dy = (s.off[2] - y) * 0.5 }
                som()
            elseif #F.abertos >= math.min(E.abertos, F.saq) then dica = _T('Encha os sachês abertos primeiro') som('ERROR')
            else
                F.n = F.n + 1
                local novo = 'sa' .. F.n
                F.p[novo] = { model = lab('sache_aberto'), off = { F.p.sv1.off[1], F.p.sv1.off[2], 0.016 }, rot = { DEITA, 0.0, virado(({ -4.0, 3.0, 6.0 })[F.n % 3 + 1]) } }
                F.mao = { nome = novo, novo = true, dx = 0.0, dy = -E.meia[2] * F.lado }
                nome = novo
                arrumarSaches()
                som()
            end
        end
    end
    for _, a in ipairs(F.abertos) do   -- resposta que nao veio: solta de novo
        if a.espera and t - a.espera.t > 3000 then
            local s = F.p['mt' .. a.espera.i]
            if s then s.preso, s.vai = nil, s.casa end
            a.espera = nil
        end
    end
    acender(nome)
    if SetMouseCursorStyle then SetMouseCursorStyle(F.mao and 4 or nome and 3 or 1) end
    dizer({ { 'segura', #F.abertos == 0 and not F.mao and _T('Puxe um sachê') or _T('Arraste o cristal para o sachê') }, { 'Esc', _T('Sair') } }, dica)
end
local function resposta(d)
    if F.fase ~= 'embalar' then return end
    local i = d.ok or d.nao
    F.saq = d.saq or F.saq
    for k, a in ipairs(F.abertos) do
        if a.espera and a.espera.i == i then
            local s = F.p['mt' .. i]
            if d.ok then   -- fechou: agora e um sache cheio, com o cristal da cor da leva
                F.tem[i] = math.max(0, F.tem[i] - 1)
                if F.tem[i] <= 0 then F.p['mt' .. i] = nil
                elseif s and s.casa then s.preso, s.vai = nil, { s.casa[1], s.casa[2], s.casa[3] } end   -- ainda tem mais: o montinho volta para o lugar
                local v = F.p[a.nome]
                F.p[a.nome] = nil
                local novo = 'sp' .. a.nome
                F.p[novo] = { model = lab('sache_' .. F.cor), off = { v.off[1], v.off[2], v.off[3] }, rot = { DEITA, 0.0, v.rot[3] } }
                F.prontos[#F.prontos + 1] = novo
                table.remove(F.abertos, k)
                som('SELECT')
            else a.espera = nil if s then s.preso, s.vai = nil, s.casa end som('ERROR') end
            break
        end
    end
    arrumarSaches()
end

-- ------------------------------------------------------------------ cada quadro
local function quadro(dt)
    if not F.e.obj or not DoesEntityExist(F.e.obj) then if not F.saindo then F.saindo = true mandar('sair') end return end
    base()
    DisableAllControlActions(0)
    SetEntityLocallyInvisible(PlayerPedId())
    SetMouseCursorActiveThisFrame()
    camera(dt)
    local t = GetGameTimer()
    if not F.saindo then
        if F.fase == 'quebrar' then quebrar(t) else embalar(t) end
        if not F.mao and not F.golpe and (IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 322)) then F.saindo = true mandar('sair') end
    end
    local k = 1.0 - math.exp(-dt * 16.0)
    for _, s in pairs(F.p) do   -- cada peca vai atras do lugar dela
        if s.vai then s.off = { s.off[1] + (s.vai[1] - s.off[1]) * k, s.off[2] + (s.vai[2] - s.off[2]) * k, s.off[3] + (s.vai[3] - s.off[3]) * k } end
    end
    voar(dt)
end

local function comecar(id, d)
    local e
    for k, o in pairs(Lab.equips()) do if tonumber(k) == tonumber(id) then e = o end end
    if Lab.eu or not e or not e.obj or not DoesEntityExist(e.obj) then return TriggerServerEvent('d11_drogas:labQ', tonumber(id), 'sair', '-', 0) end
    local f = { id = id, e = e, fase = d.fase, cor = d.cor, golpes = Q.golpes, bat = d.bat or { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, p = {}, lascas = {}, lado = 1 }
    F, Lab.eu = f, { id = id, jogo = 'forma' }
    if W:IsInventoryOpen() then W:CloseInventory() end   -- usou os cristais pela mochila
    base()
    local ped = GetEntityCoords(PlayerPedId())
    if -(ped.x - F.b.x) * F.b.s + (ped.y - F.b.y) * F.b.c > 0 then F.lado = -1 end   -- esta do lado de tras: a cena vira para ele
    for i = 1, 5 do RequestModel(joaat(lab(('caco%d_%s'):format(i, F.cor)))) end   -- ja carrega: a placa nao pisca na 1a martelada
    for _, n in ipairs({ 'cristais_' .. F.cor, 'sache_' .. F.cor, 'sache_aberto', 'sache_vazio' }) do RequestModel(joaat(lab(n))) end
    if d.fase == 'embalar' then comecarEmbalar(d) else porPlaca() olhar('quebrar') end
    F.ve = { pos = F.quer.pos, olha = F.quer.olha, fov = F.quer.fov }
    F.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', F.ve.pos.x, F.ve.pos.y, F.ve.pos.z, 0.0, 0.0, 0.0, F.ve.fov, false, 2)
    PointCamAtCoord(F.cam, F.ve.olha.x, F.ve.olha.y, F.ve.olha.z)
    SetCamActive(F.cam, true)
    RenderScriptCams(true, true, 700, true, true)
    W:BlockControls('labq', { mode = true, controls = { 199, 200 } })
    Lab.mexer(e, K.anim.quebrar)
    CreateThread(function()
        local antes = GetGameTimer()
        while F == f do
            local agora = GetGameTimer()
            local ok, err = pcall(quadro, math.min(0.1, (agora - antes) / 1000))
            if not ok then print('[d11_drogas] forma: ' .. tostring(err)) end
            antes = agora
            Wait(0)
        end
    end)
end
function Lab.formaFim(id)
    if not F or (id and tostring(F.id) ~= tostring(id)) then return end
    -- o desenho geral so passa a cada 1 s: ate la, a forma fica como a cena deixou (senao a placa inteira pisca de volta)
    local e, k = F.e, nil
    if e.d and F.fase == 'embalar' then
        local r = {}
        for i = 1, #Q.pedacos do r[i] = F.tem[i] end
        r = table.concat(r)
        k = L.labResta(r) > 0 and { f = 0, c = F.cor, r = r } or nil
    elseif e.d and L.labPedaco(0, 0, function(i) return F.bat[i] < F.golpes end) == nil then k = { f = 0, c = F.cor, r = ('1'):rep(#Q.pedacos) }
    elseif e.d then k = { f = 0, c = F.cor, b = F.quebrou and table.concat(F.bat) or nil } end
    if e.d then local d = {} for n, v in pairs(e.d) do d[n] = v end d.k = k e.d = d end
    acender(nil)
    RenderScriptCams(false, true, 600, true, true)
    DestroyCam(F.cam, false)
    for _, n in ipairs({ 'cristais_' .. F.cor, 'sache_' .. F.cor, 'sache_aberto', 'sache_vazio', 'caco1_' .. F.cor, 'caco2_' .. F.cor, 'caco3_' .. F.cor, 'caco4_' .. F.cor, 'caco5_' .. F.cor }) do SetModelAsNoLongerNeeded(joaat(lab(n))) end
    F = nil
    nui({ on = false })
    SetTimeout(350, function() if not F and not Lab.eu then W:UnblockControls('labq') end end)
end
function Lab.formaCena() return F end   -- testes

RegisterNetEvent('d11_drogas:labForma', function(id, d)
    if type(d) ~= 'table' then return end
    if not F then if d.fase then comecar(id, d) end return end
    if tostring(F.id) ~= tostring(id) then return end
    if d.fase == 'embalar' then SetTimeout(450, function() if F and tostring(F.id) == tostring(id) and F.fase == 'quebrar' then comecarEmbalar(d) end end)   -- ve o ultimo pedaco cair
    elseif d.ok or d.nao then resposta(d) end
end)
AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and F then RenderScriptCams(false, false, 0, true, true) DestroyCam(F.cam, false) W:UnblockControls('labq') end
end)
