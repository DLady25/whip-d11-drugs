-- d11_drogas (cliente): quimica v2 com as maos no mundo (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §19.4b). A camera chega perto e o
-- cursor pega as pecas 3D, como na bandeja de bolar:
--   aditivo  (balanca)  arrasta o conta-gotas ate o frasco (enche), depois ate o po: a gota incha e o anel rosa pede a tecla
--   misturar (kit)      po no bequer; garrafa solta em cima do medidor fica parada ali e SEGURAR o clique vira ela; o medidor vai
--                       do mesmo jeito para o bequer; segurar o bastao e girar mexe
--   virar    (forma)    o bequer com o destilado ate a forma do lado, segurar vira
-- O liquido e do client/lab_liquido.lua (spec §27), com a cor e a altura exatas. Quem gasta e soma e o servidor (server/lab_quimica.lua).
local W = exports.whip_core
local C, L = Drogas.Config, Drogas.L
local K = C.Lab
local Z, Q = K.quim, K.pecasQ
local Lab = DrogasLab
local VM, VB, FO = Q.vMedidor, Q.vBequer, Q.forma
local function m(nome) return 'd11_drogas_lab_' .. nome end
local COR_AD = { fixador = 'gelo', realce = 'coral', calmante = 'lilas' }
local RGB_AD = { fixador = { 206, 216, 216 }, realce = { 204, 150, 84 }, calmante = { 168, 158, 190 } }
local TECLAS = { E = 38, Q = 44, S = 33 }
local GOTA_R = 0.0042

local Liq = Drogas.Liq   -- client/lab_liquido.lua: bocas medidas nos modelos, liquido, fio e gota
local BOCA = Liq.BOCAS

local B = nil   -- a cena: { id, e, tipo, p[nome] = peca, mao, posto, alvo, med, beq, est, ... }

function Lab.cena(id) return B ~= nil and tostring(B.id) == tostring(id) and B or nil end

-- ------------------------------------------------------------------ contas de espaco (equipamento em pe: so gira em volta de z)
local function base(e)
    local c = GetEntityCoords(e.obj)
    local h = math.rad(e.h or 0.0)
    return { x = c.x, y = c.y, z = c.z, c = math.cos(h), s = math.sin(h) }
end
local function mundo(b, x, y, z) return b.x + x * b.c - y * b.s, b.y + x * b.s + y * b.c, b.z + z end
local function mundoV(x, y, z) return vector3(mundo(B.b, x, y, z)) end
local function som(n) PlaySoundFrontend(-1, n or 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end
local function mandar(acao, a, v) TriggerServerEvent('d11_drogas:labQ', tonumber(B.id), acao, a or '-', math.floor((v or 0) + 0.5)) end
local function chega(a, b, k) for i = 1, 3 do a[i] = a[i] + (b[i] - a[i]) * k end end
local function c3(t) return { t[1], t[2], t[3] } end
local function equipObj(id) for k, e in pairs(Lab.equips()) do if tonumber(k) == tonumber(id) then return e end end end

-- ------------------------------------------------------------------ liquido
local PO_COR, ALTO_PO = { 138, 138, 142 }, 0.006
local function vasoBequer() return Liq.vaso(0.0422, VB.z, VB.boca - VB.z - 0.006) end
local function vasoMedidor() return Liq.vaso(0.0114, VM.z, VM.boca - VM.z - 0.004) end
local function eixos(b, h, off, rol) local x, y, z = mundo(b, off[1], off[2], off[3]) return Liq.eixos(x, y, z, h or 0.0, rol or 0.0) end
local function opaco(t)   -- so solvente e quase agua; o pigmento fecha a cor
    local s = L.qTotal(t)
    return s <= 0 and 0.20 or 0.20 + 0.72 * math.min(1.0, (1.0 - (t.solvente or 0) / s) * 2.2)
end

-- ------------------------------------------------------------------ painel (so teclas e o nome do que esta na mao; numero, so nos riscos)
local function nui(t) t.action = 'labq' SendNUIMessage(t) end
local function naMesa(nome) local s = B.p[nome] return s ~= nil and not s.guardada end   -- ja saiu da maleta?
local function guia()
    if not B then return end
    local t, g = B.tipo, nil
    if t == 'aditivo' then
        if B.posto then g = { { 'clique', _T('Pingar') }, { 'direito', _T('Tirar') }, { 'F', _T('Fechar a dosagem') } }
        else g = { { 'clique', B.cheio and _T('Leve ao pó') or _T('Leve ao aditivo') }, { B.pingou and 'F' or 'Esc', B.pingou and _T('Fechar a dosagem') or _T('Sair') } } end
    elseif t == 'misturar' then
        if B.posto then g = { { 'segura', _T('Verter') }, { 'direito', _T('Tirar') } }
        else
            local falta = not naMesa('bequer') and _T('Tire o béquer da maleta e ponha na mesa') or not naMesa('medidor') and _T('Tire o medidor da maleta e ponha na mesa')
            g = { { 'clique', falta or B.po and _T('Pegar ou mudar de lugar') or _T('Ponha o pó no béquer') } }
            if L.qTotal(B.med) > 0 then g[#g + 1] = { 'R', _T('Lavar o medidor') } end
            if B.po and L.qTotal(B.beq) >= 1 and B.pap > 0 then g[#g + 1] = { 'G', _T('Papel de teste (%d)'):format(B.pap) } end
            if B.po and L.qTotal(B.beq) >= 1 then g[#g + 1] = { 'F', B.mex and _T('Pronto') or _T('Pronto (sem mexer)') } end
            g[#g + 1] = { 'Esc', B.largar and _T('De novo: perde a mistura') or _T('Sair') }
        end
    else g = { { B.posto and 'segura' or 'clique', B.posto and _T('Verter') or _T('Leve à forma') } } if B.caiu <= 0 then g[2] = { 'Esc', _T('Sair') } end end
    local chave = json.encode(g)
    if chave ~= B.guiaVelha then B.guiaVelha = chave nui({ on = true, guia = g }) end
end
local function etiqueta(nome, ruim)
    local chave = (nome or '') .. (ruim or '')
    if chave == B.etq then return end
    B.etq = chave
    if ruim then return nui({ nome = ruim }) end   -- por que nao da para por ali
    local ml = nome and B.est and B.est[nome]
    local txt = nome and (K.nomes[nome] or ({ medidor = _T('Medidor'), po = _T('Pó pesado'), cg = _T('Conta-gotas'), bastao = _T('Bastão'), bequer = _T('Béquer') })[nome]) or false
    if txt and ml then txt = _T('%s (você tem %d %s)'):format(txt, math.floor(ml + 0.5), B.tipo == 'aditivo' and _T('gotas') or 'ml') end
    nui({ nome = txt })
end

-- ------------------------------------------------------------------ camera e raio do cursor
local function mirar(plano)
    if B.plano == plano then return end
    B.plano = plano
    local v = B.planos[plano]
    B.camQuer, B.olhaQuer, B.fovQuer = vector3(mundo(B.b, table.unpack(v[1]))), vector3(mundo(B.b, table.unpack(v[2]))), v[3]
end
local function camera(dt)
    local k = math.min(1.0, dt * 5.0)
    B.camPos, B.olha = B.camPos + (B.camQuer - B.camPos) * k, B.olha + (B.olhaQuer - B.olha) * k
    B.fov = B.fov + (B.fovQuer - B.fov) * k
    SetCamCoord(B.cam, B.camPos.x, B.camPos.y, B.camPos.z)
    PointCamAtCoord(B.cam, B.olha.x, B.olha.y, B.olha.z)
    SetCamFov(B.cam, B.fov)
end
local function unit(v) return v / #v end
-- ponto do cursor no plano virado para a camera que passa por `p` (mundo) -> espaco do equipamento
local function raioDe(cx, cy)
    local f = unit(B.olha - B.camPos)
    local r = unit(vector3(f.y, -f.x, 0.0))
    local u = vector3(r.y * f.z - r.z * f.y, r.z * f.x - r.x * f.z, r.x * f.y - r.y * f.x)
    local ty = math.tan(math.rad(B.fov) / 2)
    return f + r * ((cx * 2 - 1) * ty * GetAspectRatio(false)) + u * ((1 - cy * 2) * ty), f
end
local function noPlano(cx, cy, p)
    local d, f = raioDe(cx, cy)
    local v = p - B.camPos
    local prof = v.x * f.x + v.y * f.y + v.z * f.z
    local w = B.camPos + d * prof
    local x, y = w.x - B.b.x, w.y - B.b.y
    return x * B.b.c + y * B.b.s, -x * B.b.s + y * B.b.c, w.z - B.b.z
end
-- ponto do cursor no plano deitado, a `alto` da mesa; preso no raio permitido da maleta
local function naAltura(cx, cy, alto)
    local d = raioDe(cx, cy)
    local z = B.b.z + alto
    local t = d.z < -0.05 and (z - B.camPos.z) / d.z or 3.0   -- cursor no horizonte: longe, o raio segura
    local w = B.camPos + d * t
    local x, y = w.x - B.b.x, w.y - B.b.y
    x, y = x * B.b.c + y * B.b.s, -x * B.b.s + y * B.b.c
    local n = math.sqrt(x * x + y * y)
    if n > Z.mesa then x, y = x * Z.mesa / n, y * Z.mesa / n end
    return x, y
end
local function tela(x, y, z)
    local wx, wy, wz = mundo(B.b, x, y, z)
    local ok, sx, sy = GetScreenCoordFromWorldCoord(wx, wy, wz)
    if ok then return sx, sy end
end
local function longe(cx, cy, x, y, z)   -- distancia na tela (altura da tela = 1)
    local sx, sy = tela(x, y, z)
    if not sx then return 9.0 end
    return math.sqrt(((sx - cx) * GetAspectRatio(false)) ^ 2 + (sy - cy) ^ 2)
end

-- ------------------------------------------------------------------ pecas
-- { model, casa, crot, off, rot, meio = altura de pegar, boca = { r, h } }
local function por(nome, model, casa, meio, boca, crot)
    B.p[nome] = { model = m(model), casa = c3(casa), crot = c3(crot or { 0.0, 0.0, 0.0 }), off = c3(casa), rot = c3(crot or { 0.0, 0.0, 0.0 }), meio = meio, boca = boca }
end
-- client/lab.lua desenha: as pecas da cena seguem a mao
function Lab.pecasCena(e, peca)
    local usa, lista = {}, {}
    for nome, s in pairs(B.p) do lista[#lista + 1] = { nome, s } end   -- copia: carregar modelo cede a vez
    for _, x in ipairs(lista) do
        local nome, s = x[1], x[2]
        if not s.some then usa['q_' .. nome] = true peca(e, 'q_' .. nome, s.model, s.off, s.rot) end
    end
    e.daCena = e.daCena or {}
    for n in pairs(e.daCena) do if not usa[n] then peca(e, n, nil) end end
    e.daCena = usa
end
function Lab.limparCena(e, peca)
    for n in pairs(e.daCena or {}) do peca(e, n, nil) end
    e.daCena = nil
end
local function objDe(nome) local p = B.e.pecas and B.e.pecas['q_' .. nome] return p and DoesEntityExist(p.obj) and p.obj or nil end
local function acender(nome, ruim)
    local o = nome and objDe(nome) or nil
    if B.luz == o and B.luzRuim == ruim then return end
    B.luzRuim = ruim
    if B.luz and DoesEntityExist(B.luz) then SetEntityDrawOutline(B.luz, false) end
    B.luz = o
    if o then
        if ruim then SetEntityDrawOutlineColor(255, 60, 50, 255) else SetEntityDrawOutlineColor(255, 105, 180, 255) end
        SetEntityDrawOutline(o, true)
    end
end

-- ------------------------------------------------------------------ por as pecas na mesa, onde o jogador quiser
local function equipamento(ent)   -- o raio bateu numa estacao nossa (balanca, chapa...)?
    for _, o in pairs(Lab.equips()) do if ent and ent ~= 0 and o.obj == ent then return true end end
    return false
end
local function descer(x, y, de)
    local wx, wy, wz = mundo(B.b, x, y, 0.0)
    local _, bateu, p, _, ent = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(wx, wy, wz + de, wx, wy, wz - 0.12, 1 + 16, B.e.obj, 7))
    if bateu and bateu ~= 0 then return p.z - B.b.z, ent end
end
-- altura da superficie ali, no espaco do kit; nil e ocupado = tem estacao nossa. A mesa pode ser torta: a folga cresce com a
-- distancia. O que so cruza o caminho por cima (coisa presa no jogador, galho) nao conta: desce de novo, de perto da mesa.
local function chao(x, y)
    local folga = 0.03 + 0.15 * math.sqrt(x * x + y * y)
    local z, ent = descer(x, y, 0.25)
    if z and equipamento(ent) then return nil, true end
    if not z or z > folga then z = descer(x, y, folga) end
    if z and math.abs(z) <= folga then return z end
    return nil, false, z
end
-- cabe ali? -> altura, ou nil e o porque
local function cabe(nome, x, y)
    local why = L.qMesa(nome, x, y)
    if why then return nil, why end
    local r = K.raioPeca[nome]
    for o, s in pairs(B.p) do
        local ro = o ~= nome and not s.some and not s.guardada and K.raioPeca[o]
        if ro and (s.casa[1] - x) ^ 2 + (s.casa[2] - y) ^ 2 < (r + ro) ^ 2 then return nil, _T('Já tem coisa aí') end
    end
    local z, ocupado, bruto = chao(x, y)
    if not z then
        B.dbg = ('%.3f %.3f altura %s'):format(x, y, bruto and ('%.3f'):format(bruto) or 'nada')
        return nil, ocupado and _T('Já tem coisa aí') or _T('Fora da mesa')
    end
    local soltos = 0   -- pontos da beirada sem apoio: um so passa
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do   -- a beirada tambem apoiada
        local zb = chao(x + d[1] * r * 0.8, y + d[2] * r * 0.8)
        if not zb or math.abs(zb - z) > 0.02 then soltos = soltos + 1 end
    end
    if soltos > 1 then B.dbg = ('%.3f %.3f altura %.3f, beirada %d'):format(x, y, z, soltos) return nil, _T('Fora da mesa') end
    return z
end
local function sobreMaleta(x, y) return math.abs(x) < K.maleta.x + 0.03 and y > -K.maleta.y - 0.03 end
local function podeGuardar(nome)
    return K.daMaleta[nome] and L.qTotal(nome == 'bequer' and B.beq or B.med) <= 0 and not (nome == 'bequer' and B.po)
end
local function guardar(s, nome)
    s.guardada, s.casa = true, c3(nome == 'bequer' and Q.bequer or Q.medidorDeitado)
    s.crot = nome == 'medidor' and c3(Q.deita) or { 0.0, 0.0, 0.0 }
end
-- lugar de saida: o guardado no kit; se nao da mais, o padrao; se nem ele, o primeiro lugar livre em volta (da frente para tras)
local function lugar(nome, salvo, padrao)
    local s = B.p[nome]
    s.some = true
    local function vai(x, y)
        local z = cabe(nome, x, y)
        if z then s.casa = { x, y, z } s.off = c3(s.casa) end
        return z
    end
    local achou = salvo and vai(salvo[1], salvo[2]) or padrao and vai(padrao[1], padrao[2])
    if not achou and padrao then
        for _, r in ipairs({ 0.30, 0.36, 0.42, 0.48, 0.54, 0.60 }) do
            for i = 0, 10 do
                local a = math.rad(-90 + (i % 2 == 0 and 1 or -1) * ((i + 1) // 2) * 18)
                achou = achou or vai(r * math.cos(a), r * math.sin(a))
            end
        end
    end
    s.some = nil
    return achou
end
-- camera de perto no medidor e no bequer: do lado em que nenhuma outra peca tampa
local function planoDe(nome, dist, alto, olha)
    local s = B.p[nome]
    local melhor, md
    for i, g in ipairs({ 0, 20, -20, 38, -38 }) do
        local a = math.rad(-90 + g)
        local dx, dy, livre = math.cos(a), math.sin(a), 0.10
        for o, t in pairs(B.p) do
            if o ~= nome and K.raioPeca[o] and not t.some then
                local vx, vy = t.casa[1] - s.casa[1], t.casa[2] - s.casa[2]
                local f = vx * dx + vy * dy
                if f > 0 and f < dist then livre = math.min(livre, math.abs(vx * dy - vy * dx) - K.raioPeca[o]) end
            end
        end
        local nota = livre - i * 0.002
        if not md or nota > md then melhor, md = { dx, dy }, nota end
    end
    local x, y, z = s.casa[1], s.casa[2], s.casa[3]
    return { { x + melhor[1] * dist - 0.02, y + melhor[2] * dist, z + alto }, { x - 0.014, y, z + olha }, 40.0 }
end

-- onde a boca fica para verter em cada alvo (espaco do equipamento), e o ponto do alvo que o cursor procura
local function alvos()
    local t = {}
    if B.tipo == 'misturar' then
        local M, Bq = B.p.medidor.casa, B.p.bequer.casa
        if naMesa('medidor') then t.medidor = { no = { r = 0.0232, h = M[3] + VM.boca, chao = M[3] + 0.004 }, boca = { M[1], M[2], M[3] + VM.boca + 0.024 }, ver = { M[1], M[2], M[3] + 0.12 }, plano = 'medidor' } end
        if naMesa('bequer') then t.bequer = { no = { r = 0.0480, h = Bq[3] + VB.boca, chao = Bq[3] + 0.004 }, boca = { Bq[1], Bq[2], Bq[3] + VB.boca + 0.022 }, ver = { Bq[1], Bq[2], Bq[3] + 0.09 }, plano = 'bequer' } end
    elseif B.tipo == 'aditivo' then
        t.po = { boca = { K.pecas.prato[1] + 0.004, K.pecas.prato[2], K.pecas.prato[3] + 0.042 }, ver = { K.pecas.prato[1], K.pecas.prato[2], K.pecas.prato[3] + 0.03 }, plano = 'po' }
        for _, a in ipairs(K.aditivos) do
            if B.p[a] then local c = Q[a] t[a] = { boca = { c[1], c[2], c[3] + 0.070 }, ver = { c[1], c[2], c[3] + 0.05 }, plano = 'geral' } end
        end
    else
        local f = B.fo
        t.forma = { no = { sobe = true, h = f[3] + 0.030 }, boca = { f[1], f[2], f[3] + 0.105 }, ver = { f[1], f[2], f[3] + 0.02 }, plano = 'forma' }
    end
    return t
end
local function alvosDe(nome)
    if nome == 'cg' then
        if B.cheio then return { 'po', 'fixador', 'realce', 'calmante' } end
        return { 'fixador', 'realce', 'calmante' }
    end
    if nome == 'medidor' and L.qTotal(B.med) <= Z.resto then return {} end   -- vazio: so muda de lugar
    if nome == 'po' or nome == 'medidor' then return { 'bequer' } end
    if nome == 'bequer' then return { 'forma' } end
    return { 'medidor' }
end
-- a origem da peca, inclinada `a` graus para +x, para o fio dela cair no ponto do alvo. Em pe espera ao lado, sem encostar, e chega
-- conforme inclina; o 4o retorno e quanto falta chegar (m)
local function comBoca(s, alvo, a)
    local p = alvo.boca
    if not s.boca then return p[1], p[2], p[3], 0.0 end
    local x, z, falta = Liq.pousar(s.boca, a, s.boca.g, p[3], alvo.no, 0.008)
    return p[1] + x, p[2], z, falta
end
-- leva a peca ate `quer` passando por cima do que esta no caminho: sobe ate `alto`, anda, desce
local function voar(s, quer, alto, k)
    local d = math.sqrt((quer[1] - s.off[1]) ^ 2 + (quer[2] - s.off[2]) ^ 2)
    if d < 0.02 then chega(s.off, quer, k) return true end
    local z = math.max(quer[3], alto)
    if s.off[3] < alto - 0.015 then s.off[3] = s.off[3] + (z - s.off[3]) * k else chega(s.off, { quer[1], quer[2], z }, k) end
    return false
end
local function pegaveis()
    if B.tipo == 'aditivo' then return { 'cg' } end
    if B.tipo == 'virar' then return { 'bequer' } end
    local t = { 'medidor', 'bequer' }
    if not B.po then t[#t + 1] = 'po' end
    for _, i in ipairs(K.liquidos) do if B.p[i] and (B.est[i] or 0) > 0.05 then t[#t + 1] = i end end
    if B.po and L.qTotal(B.beq) > 0 then t[#t + 1] = 'bastao' end
    return t
end
local function centro(s)   -- onde o cursor pega a peca
    if s.guardada and s.crot[2] ~= 0.0 then return s.off[1] + 0.07, s.off[2], s.off[3] end   -- medidor deitado na espuma
    return s.off[1], s.off[2], s.off[3] + s.meio
end
local function sob(cx, cy)
    local bq = B.p.bequer and B.p.bequer.casa
    local melhor, md
    for _, nome in ipairs(pegaveis()) do
        local s = B.p[nome]
        if s and not s.some then
            local d = nome == 'bastao' and longe(cx, cy, bq[1] + 0.035, bq[2] - 0.022, bq[3] + 0.155) or longe(cx, cy, centro(s))
            if d < 0.075 and (not md or d < md) then melhor, md = nome, d end
        end
    end
    return melhor
end

-- ------------------------------------------------------------------ verter (segurar)
local function espera(on) B.espera = on and GetGameTimer() + 2500 or nil end
local function esperando() return B.espera ~= nil and GetGameTimer() < B.espera end

local function corDe(nome)
    if nome == 'medidor' then return { L.qMix(B.med) } end
    if nome == 'bequer' then return B.cor end
    return K.tinta[nome]
end
local function quanto(nome)   -- quanto ainda sai: ml e a fracao cheia (inclina mais quando esta no fim)
    if nome == 'medidor' then local t = L.qTotal(B.med) return math.min(t - Z.resto, Z.bequer - L.qTotal(B.beq)), t / Z.medidor end
    if nome == 'bequer' then return B.ml - B.caiu, (B.ml - B.caiu) / Z.bequer end
    local f = K.fontes[nome]
    local cheio = nome == 'solvente' and f[1][2] or B.vem[nome] == 1 and f[1][2] or (f[2] or f[1])[2]
    return B.est[nome] or 0, math.min(1.0, (B.est[nome] or 0) / cheio)
end
local function parar(nome)   -- soltou: manda o que verteu
    local v = B.verte
    B.verte = nil
    if not v or v.ml < 0.02 then return end
    if nome == 'medidor' then mandar('passar', '-', v.ml * 100) espera(true)
    elseif nome ~= 'bequer' then mandar('verter', nome, v.ml * 100) espera(true) end
end
local function verter(dt, nome, aperta)
    local s = B.p[nome]
    local tem, cheia = quanto(nome)
    local v = B.verte
    if aperta and tem > 0.02 and not (v == nil and esperando()) then
        if not v then v = { ml = 0.0, f = 0.0 } B.verte = v end
        v.f = math.min(1.0, v.f + dt / Z.acelera)
    elseif v then
        v.f = v.f - dt * 5.0   -- soltou: escorre um tiquinho e para
        if v.f <= 0 or tem <= 0.02 then parar(nome) v = nil end
    end
    local alvo, ang = B.alvos[B.posto.alvo], 14.0
    if v then
        ang = math.max(58.0 + 48.0 * (1.0 - cheia), s.boca.min or 0.0)   -- quando comeca a sair
        B.angV = ang
    elseif B.fio.frente or B.fio.gota then ang = B.angV or 14.0 end   -- espera a ultima gota cair
    s.rot[2] = s.rot[2] + (ang + (v and 10.0 * v.f or 0.0) - s.rot[2]) * math.min(1.0, dt * 9.0)
    local x, y, z, falta = comBoca(s, alvo, s.rot[2])
    local noLugar = voar(s, { x, y, z }, alvo.no.h + 0.015, s.rot[2] > 20.0 and 1.0 or math.min(1.0, dt * 14.0))
    if not v then return end
    -- so sai quando a boca ja esta em cima e inclinada
    if not noLugar or falta > 0.006 or s.rot[2] < ang - 6.0 or math.abs(s.off[1] - x) + math.abs(s.off[3] - z) > 0.006 then v.f = math.min(v.f, 0.099) return end
    if v.f >= 0.10 then
        local q = math.min(tem, (nome == 'bequer' and 26.0 or Z.fluxo[nome]) * v.f * v.f * dt)
        v.ml = v.ml + q
        local sai = { nome = nome, alvo = B.posto.alvo, f = math.max(0.2, v.f), cor = corDe(nome), op = nome == 'medidor' and opaco(B.med) or nome == 'solvente' and 0.45 or 0.95 }
        if nome == 'bequer' then B.caiu = B.caiu + q
        elseif nome == 'medidor' then
            L.qPassar(B.med, B.beq, q)
            B.mex = nil
        else
            B.est[nome] = B.est[nome] - q
            if L.qVerter(B.med, nome, q) and not B.vazou then B.vazou = true som('ERROR') end
        end
        B.vaz = sai   -- o desenho do quadro faz o fio
    end
    if nome == 'bequer' and B.ml - B.caiu <= 0.05 and not B.acabou then
        B.acabou, B.verte = true, nil
        mandar('virou')
    end
end

-- ------------------------------------------------------------------ conta-gotas
local function pingar()
    if B.pinga or B.cai or esperando() then return end
    espera(true)
    mandar('gota', B.cheio)
end
local function anelNaTela()
    local a = B.alvos.po.boca
    local sx, sy = tela(a[1] + 0.034, a[2], a[3] - 0.004)
    return sx or 0.5, sy or 0.5
end
local function responder(tecla, k)
    local p = B.pinga
    B.pinga, B.cai = nil, { t0 = GetGameTimer() }
    local s, cor = B.p.cg, RGB_AD[B.cheio] or RGB_AD.fixador
    local x, y, z = mundo(B.b, s.off[1], s.off[2], s.off[3])
    local chao, r = B.b.z + K.pecas.prato[3] + 0.0115, math.max(0.0018, GOTA_R * math.min(1.0, k))
    local function bate(q) Liq.respingo(B.gotas, q.p[1], q.p[2], chao, 6, 0.42, cor, r * 0.26) end
    Liq.pingo(B.gotas, { x, y, z - r * 2.0 }, { 0.0, 0.0, -0.05 }, r, cor, chao, bate)
    if tecla ~= '-' and tecla ~= p.tecla then Liq.pingo(B.gotas, { x + 0.003, y, z - r * 0.5 }, { 0.0, 0.0, 0.0 }, r, cor, chao, bate) end   -- tecla errada: caem duas
    mandar('gotaR', tecla, k * 1000)
end
local function gotaQuadro(t)
    local cor = B.cheio and RGB_AD[B.cheio]
    if B.pinga then
        local p = B.pinga
        local k = (t - p.t0) / p.ms
        B.gota = { k = k, cor = cor or RGB_AD.fixador }   -- o desenho do quadro faz a gota
        if k >= Z.gota.cai then return responder('-', k) end
        for nome, ctl in pairs(TECLAS) do
            if IsDisabledControlJustPressed(0, ctl) then return responder(nome, k) end
        end
    elseif B.cai then
        if t - B.cai.t0 > 260 then B.cai = nil end
    end
end
local function encher(ad)   -- desce no frasco, aperta o bulbo e sobe cheio
    B.enche = { ad = ad, t0 = GetGameTimer() }
    som('SELECT')
end
local function encherQuadro(t)
    local q, s = B.enche, B.p.cg
    local k = (t - q.t0) / 900
    local a = B.alvos[q.ad].boca
    local fundo = Q[q.ad][3] + 0.012
    local d = k < 0.4 and k / 0.4 or k < 0.6 and 1.0 or math.max(0.0, (1.0 - k) / 0.4)
    s.off[1], s.off[2], s.off[3] = a[1], a[2], a[3] + (fundo - a[3]) * d
    if k > 0.5 and B.cheio ~= q.ad then
        B.cheio = q.ad
        por('cgl', 'cg_' .. COR_AD[q.ad], Q.cg, 0.03)
    end
    if k >= 1.0 then B.enche = nil end
end

-- ------------------------------------------------------------------ mexer: segurar o bastao e girar em volta do bequer
local function mexerQuadro(cx, cy, aperta)
    local x = B.mexe
    local s = B.p.bastao
    if not aperta then
        B.mexe = nil
        return
    end
    local bq = B.p.bequer.casa
    local sx, sy = tela(bq[1], bq[2], bq[3] + 0.10)
    if not sx then return end
    local dx, dy = (cx - sx) * GetAspectRatio(false), cy - sy
    if dx * dx + dy * dy > 0.0004 then
        local a = math.deg(math.atan(dy, dx))
        if x.a then
            local d = (a - x.a + 180.0) % 360.0 - 180.0
            if math.abs(d) < 120.0 then x.soma = x.soma + math.abs(d) x.passo = x.passo - d s.rot[3] = s.rot[3] - d end
        end
        x.a = a
    end
    if x.soma >= Z.mexer * 360.0 then
        B.mexe = nil
        B.mex = true
        som('SELECT')
        mandar('mexer') espera(true)
    end
end

-- ------------------------------------------------------------------ cada quadro
local function soltar(nome, cx, cy)
    local melhor, md
    for _, a in ipairs(alvosDe(nome)) do
        local t = B.alvos[a]
        if t then
            local s = B.p[nome]
            local d = math.min(longe(cx, cy, t.ver[1], t.ver[2], t.ver[3]), longe(cx, cy, t.boca[1], t.boca[2], t.boca[3] + 0.02))
            if d < 0.10 and s and (not md or d < md) then melhor, md = a, d end
        end
    end
    return melhor
end
local function tirarPosto()
    if not B.posto then return end
    if B.verte then parar(B.posto.nome) end
    if B.alvos[B.posto.alvo] and B.alvos[B.posto.alvo].no then B.p[B.posto.nome].alto = B.alvos[B.posto.alvo].no.h + 0.015 end   -- volta por cima
    B.fio.gota, B.posto = nil, nil
    mirar('geral')
end
local function sair()
    if B.saindo or (B.tipo == 'virar' and B.caiu > 0) then return end
    if B.tipo == 'misturar' and B.po and not B.largar then B.largar = GetGameTimer() som('ERROR') return end
    B.saindo = true
    mandar(B.tipo == 'aditivo' and B.pingou and 'fechar' or 'sair')
end
local JP = function(c) return IsDisabledControlJustPressed(0, c) end

local function nivel(nome, ml, dt)   -- o que se ve sobe quando o fio chega, nao quando sai
    B.nv[nome] = (B.nv[nome] or ml) + (ml - (B.nv[nome] or ml)) * math.min(1.0, dt * 7.0)
    return B.nv[nome]
end
local function desenharLiquidos(dt)
    if not Liq.quadro(B.camPos) then return end
    local h = B.e.h
    local q = B.vaz or B.fio.frente and B.ult or B.fio.gota and B.ult or nil   -- o fio de agora, ou o resto do ultimo
    B.ult = B.vaz or B.ult
    local cai = B.bate and q or nil   -- bateu no quadro passado
    local function dentro(nome, M, ml, cor, o)
        if cai and cai.alvo == nome then o.onde = { 0.003, 0.0 } if cai.op > 0.5 then o.entra = cai.cor end end
        Liq.passo(B.v[nome], M, ml, cor, dt, o)
        Liq.desenhar(B.v[nome])
    end
    local chao = nil
    if B.tipo == 'misturar' then
        local s, bq = B.p.medidor, B.p.bequer
        local t, u = nivel('medidor', L.qTotal(B.med), dt), nivel('bequer', L.qTotal(B.beq), dt)
        if u > 0.05 then
            local po = B.po and not B.mex
            local x = B.mexe
            local vel = x and dt > 0 and math.rad(x.passo) / dt or 0.0
            if x then x.passo = 0.0 x.vel = (x.vel or 0.0) + (vel - (x.vel or 0.0)) * math.min(1.0, dt * 6.0) end
            local v = B.v.bequer
            v.po = po and 1.0 - math.min(1.0, (x and x.soma or 0.0) / (Z.mexer * 360.0)) or 0.0
            dentro('bequer', eixos(B.b, h, bq.off, bq.rot[2]), u * VB.ml, { L.qMix(B.beq, po) },
                { op = B.po and math.max(0.5, opaco(B.beq)) or opaco(B.beq), giro = x and math.min(11.0, math.abs(x.vel)) or 0.0, sent = x and x.vel < 0 and -1 or 1, entra = x and po and PO_COR or nil })
        elseif B.po then   -- so o po no fundo
            Liq.passo(B.v.po, eixos(B.b, h, bq.off, 0.0), ALTO_PO, PO_COR, dt, { op = 1.0 })
            Liq.desenhar(B.v.po, true)
        end
        if t > 0.05 then dentro('medidor', eixos(B.b, h, s.off, s.rot[2]), t * VM.ml, { L.qMix(B.med) }, { op = opaco(B.med) })
        else B.v.medidor = vasoMedidor() end
        if q then
            local a = B.p[q.alvo]
            local v = B.v[q.alvo]
            chao = a.off[3] + (q.alvo == 'medidor' and VM.z or VB.z) + ((q.alvo == 'medidor' and t or u) > 0.05 and v.nivel or q.alvo == 'bequer' and B.po and ALTO_PO or 0.0)
        end
    elseif B.tipo == 'virar' then
        local s = B.p.bequer
        local resta = B.ml - B.caiu
        if resta > 0.05 then dentro('bequer', eixos(B.b, h, s.off, s.rot[2]), resta * VB.ml, B.cor, { op = 0.92 }) end
        if cai then B.pegou = true end
        B.poca = (B.poca or 0.0) + ((B.pegou and B.caiu or 0.0) - (B.poca or 0.0)) * math.min(1.0, dt * 7.0)
        if B.foE and B.foE.obj and DoesEntityExist(B.foE.obj) then
            Liq.pocaDesenhar(B.v.forma, eixos(base(B.foE), B.foE.h, { 0.0, 0.0, 0.0 }), FO.z0, B.poca / B.ml, B.cor, dt, cai ~= nil, 0.0)
        end
        if q then chao = B.fo[3] + FO.z0 + (FO.z1 - FO.z0) * math.min(1.0, B.poca / B.ml) end
    elseif B.gota then
        local s = B.p.cg
        local x, y, z = mundo(B.b, s.off[1], s.off[2], s.off[3])
        local k = B.gota.k
        Liq.gota(x, y, z, GOTA_R * math.min(1.25, 0.25 + k), math.min(1.0, k), B.gota.cor, 0.9)
    end
    if q then
        local s = B.p[q.nome]
        B.bate = Liq.jorro(B.fio, eixos(B.b, h, s.off, s.rot[2]), s.boca, B.b.z + chao, B.vaz and q.f or 0.0, s.boca.g, q.cor, q.op, dt, q.nome == 'bequer' and { visc = 0.8 } or nil)
        if B.bate and B.vaz and q.alvo == 'bequer' and math.random() < dt * 12 then
            local x, y, z = mundo(B.b, B.p.bequer.off[1] + 0.003, B.p.bequer.off[2], chao)
            Liq.respingo(B.fio, x, y, z, 1, 0.42, q.cor, 0.0012)
        end
    else B.bate = nil end
    Liq.pingos(B.fio, dt, 0.95)
    Liq.pingos(B.gotas, dt, 0.95)
end

local function quadro(dt)
    local e = B.e
    if not e or not e.obj or not DoesEntityExist(e.obj) then
        if not B.saindo then B.saindo = true mandar('sair') end
        return
    end
    B.b, B.vaz, B.gota = base(e), nil, nil
    DisableAllControlActions(0)
    SetEntityLocallyInvisible(PlayerPedId())
    camera(dt)
    local t = GetGameTimer()
    if B.largar and t - B.largar > 3000 then B.largar = nil end
    if not B.saindo and not B.acabou then
        SetMouseCursorActiveThisFrame()
        local cx, cy = GetDisabledControlNormal(0, 239), GetDisabledControlNormal(0, 240)
        local aperta, clicou = IsDisabledControlPressed(0, 24), JP(24)
        local dica, cursor = nil, 1
        if B.enche then encherQuadro(t)
        elseif B.cai or B.pinga then gotaQuadro(t)
        elseif B.derrama then   -- o po da barquinha
            local s = B.p.po
            local k = (t - B.derrama) / 900
            s.rot[2] = 105.0 * math.min(1.0, k * 1.6)
            if k >= 1.0 then
                B.derrama, B.po, s.some, B.p.pof.some = nil, true, true, true
                mandar('po') espera(true)
                som('SELECT')
                mirar('geral')
            end
        elseif B.mexe then mexerQuadro(cx, cy, aperta) cursor = 4 if not B.mexe then mirar('geral') end
        elseif B.mao then   -- arrastando: segue o cursor; perto do alvo encaixa
            local nome, s = B.mao, B.p[B.mao]
            local alvo = soltar(nome, cx, cy)
            local ruim, zMesa, volta = nil, nil, false
            dica, cursor = nome, 4
            if alvo then
                local a = nome == 'cg' and 0.0 or 14.0
                local x, y, z = comBoca(s, B.alvos[alvo], a)
                if nome == 'po' then local bq = B.p.bequer.casa x, y, z = bq[1] - 0.045, bq[2], bq[3] + VB.boca + 0.030 end
                if s.boca then voar(s, { x, y, z }, B.alvos[alvo].no.h + 0.015, math.min(1.0, dt * 14)) else chega(s.off, { x, y, z }, math.min(1.0, dt * 12)) end
                s.rot[2] = s.rot[2] + (a - s.rot[2]) * math.min(1.0, dt * 12)
            elseif B.tipo == 'misturar' then   -- anda por cima da mesa; soltou, fica ali
                local x, y = naAltura(cx, cy, s.meio)
                local alto = 0.015
                if sobreMaleta(x, y) then
                    alto = Q.bequer[3] + 0.060
                    volta = podeGuardar(nome) == true
                    if not volta then ruim = _T('A maleta está aí') end
                else
                    zMesa, ruim = cabe(nome, x, y)
                    alto = alto + (zMesa or 0.0)
                end
                chega(s.off, { x, y, alto }, math.min(1.0, dt * 18))
                chega(s.rot, { 0.0, 0.0, 0.0 }, math.min(1.0, dt * 10))
                s.vai = { x, y, zMesa }
            else
                local x, y, z = noPlano(cx, cy, mundoV(s.off[1], s.off[2], s.off[3] + s.meio))
                chega(s.off, { x, y, math.max(0.004, z - s.meio) }, math.min(1.0, dt * 18))
                s.rot[2] = s.rot[2] * math.max(0.0, 1.0 - dt * 10)
            end
            B.ruim = ruim
            acender(alvo and (B.p[alvo] and alvo or nil) or nome, ruim ~= nil)
            if not aperta then
                B.mao, B.ruim = nil, nil
                if not alvo and zMesa then   -- ficou na mesa
                    s.casa, s.crot, s.guardada = { s.vai[1], s.vai[2], zMesa }, { 0.0, 0.0, 0.0 }, nil
                    mandar('mesa', ('%s:%d'):format(nome, math.floor(zMesa * 1000 + 0.5)), L.qPonto(s.vai[1], s.vai[2]))
                    som()
                    B.arrumar()
                elseif not alvo and volta then
                    if not s.guardada then mandar('guardar', nome) end
                    guardar(s, nome)
                    som()
                    B.arrumar()
                elseif not alvo then
                    som(ruim and 'ERROR' or 'CANCEL')
                    if ruim then print(('[d11_drogas] mesa: %s nao ficou: %s (%s)'):format(nome, ruim, B.dbg or '-')) B.dbg = nil end   -- F8: por que nao deu
                elseif nome == 'po' then B.derrama = t
                elseif nome == 'cg' and alvo ~= 'po' then encher(alvo)
                else
                    B.posto = { nome = nome, alvo = alvo }
                    mirar(B.alvos[alvo].plano)
                    som()
                    if nome == 'cg' then B.pingarEm = t + 700 end   -- chegou no po: a primeira gota ja comeca
                end
            end
        elseif B.posto then   -- parada em cima do alvo
            local nome = B.posto.nome
            local s, a = B.p[nome], B.alvos[B.posto.alvo]
            local perto = math.min(longe(cx, cy, a.ver[1], a.ver[2], a.ver[3]), longe(cx, cy, s.off[1], s.off[2], s.off[3] + s.meio)) < 0.30
            dica = nome
            if nome == 'cg' then
                chega(s.off, a.boca, math.min(1.0, dt * 12))
                if (B.pingarEm and t >= B.pingarEm) or (clicou and perto and not B.pingarEm) then B.pingarEm = nil pingar() end
            else
                if clicou and perto then B.segura = true end
                if not aperta then B.segura = nil end
                verter(dt, nome, B.segura == true)
            end
            if JP(25) or (clicou and not perto) then
                if not (nome == 'cg' and (B.pinga or esperando())) then B.segura = nil B.pingarEm = nil tirarPosto() end
            end
        else
            local nome = not esperando() and sob(cx, cy) or nil
            dica, cursor = nome, nome and 3 or 1
            acender(nome)
            if nome and clicou then
                som()
                if nome == 'bastao' then B.mexe = { soma = 0.0, passo = 0.0 } mirar('bequer') else B.mao = nome end
            end
        end
        if not (B.mao or B.mexe or B.derrama or B.enche or B.pinga or B.cai or B.verte) then
            if JP(200) or JP(322) or JP(177) and not JP(25) then sair()
            elseif JP(23) and B.tipo == 'aditivo' and B.pingou and not esperando() then B.saindo = true mandar('fechar')
            elseif JP(23) and B.tipo == 'misturar' and B.po and L.qTotal(B.beq) >= 1 and not esperando() then B.saindo = true mandar('pronto')
            elseif JP(45) and B.tipo == 'misturar' and L.qTotal(B.med) > 0 and not esperando() then mandar('lavar') espera(true) som('SELECT')
            elseif JP(47) and B.tipo == 'misturar' and B.po and B.pap > 0 and L.qTotal(B.beq) >= 1 and not esperando() then mandar('papel') espera(true) som('SELECT') end
        end
        etiqueta(dica, B.ruim)
        if SetMouseCursorStyle then SetMouseCursorStyle(cursor) end
        if B then guia() end
    end
    -- o que ninguem segura volta para o lugar
    for nome, s in pairs(B.p) do
        if nome ~= B.mao and not (B.posto and B.posto.nome == nome) and nome ~= 'bastao' and not (nome == 'cg' and B.enche) and not (nome == 'po' and B.derrama) and nome ~= 'cgl' and nome ~= 'pof' then
            if s.alto then if voar(s, s.casa, s.alto, math.min(1.0, dt * 9)) then s.alto = nil end else chega(s.off, s.casa, math.min(1.0, dt * 8)) end
            chega(s.rot, s.crot, math.min(1.0, dt * 8))
        end
    end
    if B.p.cgl then B.p.cgl.off, B.p.cgl.rot = c3(B.p.cg.off), c3(B.p.cg.rot) end   -- liquido dentro do conta-gotas
    if B.p.pof then B.p.pof.off, B.p.pof.rot = c3(B.p.po.off), c3(B.p.po.rot) end   -- monte de po na barquinha
    if B.p.bastao then B.p.bastao.off = c3(B.p.bequer.off) B.p.bastao.some = B.p.bequer.guardada end   -- o bastao anda com o bequer
    if B.acabou and B.p.bequer then B.p.bequer.rot[2] = B.p.bequer.rot[2] * math.max(0.0, 1.0 - dt * 4) end
    desenharLiquidos(dt)
end

-- ------------------------------------------------------------------ montar cada cena
local MONTA = {}
function MONTA.aditivo()
    local PR = K.pecas.prato
    B.planos = { geral = { { 0.10, -0.62, 0.42 }, { 0.10, 0.02, 0.06 }, 40.0 }, po = { { 0.05, -0.30, 0.235 }, { PR[1] + 0.014, PR[2], PR[3] + 0.040 }, 34.0 } }
    por('sup', 'ad_suporte', Q.sup, 0.0)
    por('cg', 'contagotas', Q.cg, 0.080)
    for _, a in ipairs(K.aditivos) do if (B.est[a] or 0) > 0 then por(a, 'ad_' .. a, Q[a], 0.03) end end
    por('barq', 'barquinha', PR, 0.0)
    por('monte', 'po4', PR, 0.0)
end
function MONTA.misturar()
    local salvo = B.e.k and B.e.k.pos or {}
    B.med, B.beq = {}, {}
    por('medidor', 'proveta', Q.medidorDeitado, 0.075, BOCA.medidor, Q.deita)
    por('bequer', 'bequer', Q.bequer, 0.06)
    for _, nome in ipairs({ 'bequer', 'medidor' }) do   -- moram na maleta ate o jogador tirar
        local s = B.p[nome]
        s.guardada = true
        if salvo[nome] and lugar(nome, salvo[nome]) then s.guardada, s.crot, s.rot = nil, { 0.0, 0.0, 0.0 }, { 0.0, 0.0, 0.0 } end
    end
    por('bastao', 'bastao', B.p.bequer.casa, 0.0)
    B.p.bastao.some = B.p.bequer.guardada
    por('po', 'barquinha', Q.po, 0.010)
    lugar('po', salvo.po, Q.po)
    por('pof', 'po4', B.p.po.casa, 0.0)
    for _, i in ipairs(K.liquidos) do
        if (B.est[i] or 0) > 0 then
            local amp = B.vem[i] == 1 and i ~= 'solvente' and i ~= 'k7'
            local mod = i == 'solvente' and 'galao_ab' or i == 'k7' and 'k7_ab' or (amp and 'ampola_' or 'reag_') .. i .. '_ab'
            por(i, mod, Q[i], amp and 0.03 or i == 'solvente' and 0.09 or 0.05, BOCA[i] or (amp and BOCA.ampola or BOCA.reag))
            lugar(i, salvo[i], Q[i])
        end
    end
    function B.arrumar()   -- mudou alguma peca de lugar: refaz os alvos e as cameras
        B.planos = { geral = { { 0.0, -1.02, 0.80 }, { 0.0, -0.10, 0.04 }, 48.0 }, medidor = planoDe('medidor', 0.38, 0.150, 0.082), bequer = planoDe('bequer', 0.42, 0.235, 0.085) }
        B.alvos = alvos()
    end
    B.arrumar()
end
function MONTA.virar(d)
    B.foE = equipObj(d.forma)
    if not B.foE or not DoesEntityExist(B.foE.obj) then return false end
    local fc = GetEntityCoords(B.foE.obj)
    local x, y = fc.x - B.b.x, fc.y - B.b.y
    B.fo = { x * B.b.c + y * B.b.s, -x * B.b.s + y * B.b.c, fc.z - B.b.z }
    B.cor, B.ml, B.caiu = d.cor, math.max(1.0, tonumber(d.ml) or 40.0), 0.0
    local BQ = { -0.270, -0.020, 0.0 }   -- comeca ao lado da forma
    -- camera do lado de quem joga
    local ped = GetEntityCoords(PlayerPedId())
    local px, py = ped.x - B.b.x, ped.y - B.b.y
    local lx, ly = px * B.b.c + py * B.b.s, -px * B.b.s + py * B.b.c
    local mx, my = B.fo[1] / 2, B.fo[2] / 2
    local dx, dy = lx - mx, ly - my
    local n = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    local lado = math.sqrt(B.fo[1] ^ 2 + B.fo[2] ^ 2)
    local r = 0.55 + lado * 0.6
    B.planos = { geral = { { mx + dx / n * r, my + dy / n * r, 0.45 + lado * 0.25 }, { mx, my, 0.08 }, 46.0 },
        forma = { { B.fo[1] + dx / n * 0.48, B.fo[2] + dy / n * 0.48, B.fo[3] + 0.40 }, { B.fo[1], B.fo[2], B.fo[3] + 0.07 }, 44.0 } }
    por('bequer', 'bequer', BQ, 0.06, BOCA.bequer)
    return true
end

local function comecar(id, d)
    local e = equipObj(id)
    if Lab.eu or not e or not e.obj or not DoesEntityExist(e.obj) then TriggerServerEvent('d11_drogas:labQ', tonumber(id), 'sair', '-', 0) return end
    B = { id = id, e = e, tipo = d.cena, p = {}, est = d.est or {}, vem = d.vem or {}, pap = d.pap or 0, b = base(e),
        v = { medidor = vasoMedidor(), bequer = vasoBequer(), po = vasoBequer(), forma = Liq.poca(FO.x, FO.y, FO.z1 - FO.z0, 0.0, 0.0) }, nv = {}, fio = {}, gotas = {} }   -- v = estado de cada liquido; nv = nivel que se ve
    if MONTA[d.cena](d) == false then
        TriggerServerEvent('d11_drogas:labQ', tonumber(id), 'sair', '-', 0)
        B = nil
        return
    end
    Lab.eu = { id = id, jogo = 'quimica' }
    W:BlockControls('labq', { mode = true, controls = { 199, 200 } })   -- o Esc e nosso: sem isso abre o menu do WHIP
    B.alvos = B.alvos or alvos()
    mirar('geral')
    B.camPos, B.olha, B.fov = B.camQuer, B.olhaQuer, B.fovQuer
    B.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', B.camPos.x, B.camPos.y, B.camPos.z, 0.0, 0.0, 0.0, B.fov, false, 2)
    PointCamAtCoord(B.cam, B.olha.x, B.olha.y, B.olha.z)
    SetCamActive(B.cam, true)
    RenderScriptCams(true, true, 700, true, true)
    local eu = B
    Lab.mexer(e, K.anim.dosar)
    CreateThread(function()
        local antes = GetGameTimer()
        while B == eu do
            local agora = GetGameTimer()
            local ok, err = pcall(quadro, math.min(0.1, (agora - antes) / 1000))
            if not ok then print('[d11_drogas] quimica: ' .. tostring(err)) end
            antes = agora
            Wait(0)
        end
    end)
end
function Lab.quimicaFim(id)
    if not B or (id and tostring(B.id) ~= tostring(id)) then return end
    acender(nil)
    RenderScriptCams(false, true, 600, true, true)
    DestroyCam(B.cam, false)
    B = nil
    nui({ on = false })
    SetTimeout(350, function() if not B then W:UnblockControls('labq') end end)
end

-- o servidor: abre a cena, sorteia a tecla, confirma cada gesto
RegisterNetEvent('d11_drogas:labQ', function(id, d)
    if type(d) ~= 'table' then return end
    if d.cena then if not B then comecar(id, d) end return end
    if not B or tostring(B.id) ~= tostring(id) then return end
    if d.tecla then
        B.espera = nil
        B.pinga = { tecla = d.tecla, ms = d.ms, t0 = GetGameTimer() }
        local x, y = anelNaTela()
        nui({ anel = { tecla = d.tecla, ms = d.ms, x = x, y = y } })
    elseif d.caiu then
        B.pingou = true
        nui({ caiu = d.caiu, gotas = d.n })
        som(d.caiu == 'ok' and 'SELECT' or 'ERROR')
    elseif d.seca then B.espera = nil som('ERROR') tirarPosto() B.cheio = nil B.p.cgl = nil
    elseif d.semPo then B.po = nil B.p.po.some, B.p.pof.some = nil, nil
    elseif d.med then
        B.espera = nil
        if not B.verte then B.med, B.beq, B.mex = d.med, d.beq, d.mex end
        B.po, B.vazou, B.pap = d.po, nil, d.pap or 0
        if d.papel then nui({ papel = d.papel, tinta = d.tinta }) end
        for k, v in pairs(d.est or {}) do B.est[k] = v end
    end
end)

-- ------------------------------------------------------------------ o que todos veem: liquido no kit e na forma (no fogareiro: client/lab_destila.lua)
-- Parado, o liquido e refeito poucas vezes por segundo e redesenhado a cada quadro com os mesmos triangulos.
local vistos = {}
local function visto(id, cada, novo, f) return Liq.visto(vistos, id, cada, novo, f) end
CreateThread(function()
    local perto, prox = {}, 0
    while true do
        local t = GetGameTimer()
        if t >= prox then
            prox, perto = t + 500, {}
            local ped, ficam = GetEntityCoords(PlayerPedId()), {}
            for id, e in pairs(Lab.equips()) do
                if (e.t == 'lab_kit' or e.t == 'lab_forma') and e.obj and DoesEntityExist(e.obj) then
                    local d = #(ped - GetEntityCoords(e.obj))
                    if d < 12.0 then perto[#perto + 1] = { id = id, e = e, longe = d > 4.0 or B ~= nil } ficam[id] = true end
                end
            end
            for id in pairs(vistos) do if not ficam[id] then vistos[id] = nil end end
        end
        if #perto > 0 and Liq.quadro(GetFinalRenderedCamCoord()) then
            for _, x in ipairs(perto) do
                local e, v = x.e, Lab.est[tonumber(x.id)]
                local tem = false
                if e.obj and DoesEntityExist(e.obj) and not Lab.cena(x.id) then
                    local cor, ml, off
                    if e.t == 'lab_kit' then
                        if v and v.cor and (v.ml or 0) > 0 then cor, ml, off = v.cor, v.ml, e.k and e.k.pos and e.k.pos.bequer or Q.bequer end
                    end
                    if cor and ml then
                        tem = true
                        visto(x.id, x.longe and 250 or 100, vasoBequer, function(s, dt)
                            Liq.passo(s, eixos(base(e), e.h, off), ml * VB.ml, cor, dt, { op = 0.92 })
                            Liq.desenhar(s, x.longe)
                        end)
                    elseif e.t == 'lab_forma' and e.k and e.k.rgb and not e.k.c then
                        tem = true
                        visto(x.id, x.longe and 400 or 120, function() return Liq.poca(FO.x, FO.y, FO.z1 - FO.z0, 0.0, 0.0) end, function(s, dt)
                            Liq.pocaDesenhar(s, eixos(base(e), e.h, { 0.0, 0.0, 0.0 }), FO.z0, 1.0, e.k.rgb, dt, false, 0.3, x.longe)
                        end)
                    end
                end
                if not tem then vistos[x.id] = nil end
            end
        end
        Wait(#perto > 0 and 0 or 500)
    end
end)

AddEventHandler('onResourceStop', function(r)
    if r == GetCurrentResourceName() and B then RenderScriptCams(false, false, 0, true, true) DestroyCam(B.cam, false) end
end)
