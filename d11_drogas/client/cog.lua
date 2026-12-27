-- d11_drogas (cliente): cogumelos, nivel 3 (spec docs/SPEC-DROGAS-COGUMELOS.md). O que esta nas 9 vagas da PRATELEIRA DE ACO (o saco com
-- a cara do descanso), a PRATELEIRA DE CANTEIROS (§23: 3 andares, cada um um canteiro aberto num trilho; quem mexe puxa o andar e todos
-- veem ele sair), a SECADORA (um cogumelo por lugar), e o painel delas, igual ao do cavalete da weed: camera de frente, mouse, um quadro
-- por vaga, e a lista do que o jogador tem para por. No canteiro a mao mexe no mundo (client/cog_cena.lua) com a camera em volta do
-- andar puxado. Tudo vale no servidor (server/cog.lua); aqui so mostra. client/main.lua chama DrogasCog.opcoes (prompt do equipamento),
-- DrogasCog.pecas (cada volta do desenho) e DrogasCog.limpar (o equipamento saiu de perto). A camera, o cursor e a trava de controles
-- sao os do cavalete (Drogas.cliTela, no main.lua).
local W = exports.whip_core
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose   -- Pose = client/pose.lua: maos livres e a animacao que os outros veem
local K = C.Cog
DrogasCog = {}
local Cog = DrogasCog

local function carregar(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local ate = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end

-- Uma peca presa ao equipamento, no ponto `off` dele, com giro proprio. Fica em e.pecas[nome] = { obj, m }, como as do main.lua:
-- o tirarEquip apaga tudo junto. model = nil tira a peca.
local function peca(e, nome, model, off, giro)
    e.pecas = e.pecas or {}
    local p = e.pecas[nome]
    if p and (p.m ~= model or not DoesEntityExist(p.obj)) then
        if DoesEntityExist(p.obj) then DeleteEntity(p.obj) end
        e.pecas[nome], p = nil, nil
    end
    if p or not model or not e.obj or not DoesEntityExist(e.obj) then return end
    e.carregando = e.carregando or {}
    if e.carregando[nome] then return end
    e.carregando[nome] = true
    local h = carregar(model)
    e.carregando[nome] = nil
    if not h then return print('[d11_drogas] modelo nao carregou: ' .. tostring(model)) end
    if not DoesEntityExist(e.obj) or e.pecas[nome] then return end
    local c = GetOffsetFromEntityInWorldCoords(e.obj, off[1], off[2], off[3])
    local o = CreateObjectNoOffset(h, c.x, c.y, c.z, false, false, false)
    SetModelAsNoLongerNeeded(h)
    SetEntityCollision(o, false, false)
    FreezeEntityPosition(o, true)
    local int = GetInteriorFromEntity(e.obj)   -- prop de script em MLO nasce "na rua": mesma sala do equipamento
    if int ~= 0 then ForceRoomForEntity(o, int, GetRoomKeyFromEntity(e.obj)) end
    SetEntityRotation(o, 0.0, 0.0, (e.h or 0.0) + (giro or 0.0), 2, false)
    e.pecas[nome] = { obj = o, m = model }
end

local function cog(nome) return 'd11_drogas_cog_' .. nome end
local SACO = { s0 = cog('saco_0'), s1 = cog('saco_1'), s2 = cog('saco_2'), sr = cog('saco_ruim') }
local BLOCO_Z = 0.060   -- o modelo cog_substrato nasceu para a caixa antiga: o pe do bloco fica 5,8 cm acima da origem dele (aqui ele afunda 2 mm na terra)
local TELA_Z = 0.002    -- o cogumelo em cima da tela da secadora (conferir em jogo)

-- ------------------------------------------------------------------ prateleira de canteiros (§23): as pecas de cada andar andam com ele
-- A peca em pe no giro dela, e depois tombada tx graus para o x e ty para o y do equipamento (h = giro dele). ex, ez = esticada de lado e para cima.
function Drogas.cogTomba(o, h, giro, tx, ty, ex, ez, onde)
    local a, g = math.rad(h), math.rad(h + giro)
    local lx, ly = math.rad(tx), math.rad(ty)
    local t = math.sqrt(lx * lx + ly * ly)
    local ux, uy = t > 1e-6 and lx / t or 1.0, t > 1e-6 and ly / t or 0.0
    ux, uy = ux * math.cos(a) - uy * math.sin(a), ux * math.sin(a) + uy * math.cos(a)   -- para que lado cai, no mundo
    local st, ct = math.sin(t), math.cos(t)
    local function vira(x, y) local d = x * ux + y * uy return x + ux * d * (ct - 1.0), y + uy * d * (ct - 1.0), -d * st end
    local fx, fy, fz = vira(-math.sin(g), math.cos(g))
    local rx, ry, rz = vira(math.cos(g), math.sin(g))
    ex, ez = ex or 1.0, ez or 1.0
    local p = onde or GetEntityCoords(o)
    SetEntityMatrix(o, fx * ex, fy * ex, fz * ex, rx * ex, ry * ex, rz * ex, ux * st * ez, uy * st * ez, ct * ez, p.x, p.y, p.z)
end

-- Cada andar e uma bandeja num trilho. Puxado (o servidor diz: o 'p' de L.cogAndarVista), ele sai X.puxa metros para a frente em X.desliza
-- segundos, levando a terra, o bloco, a teia, os cogumelos e o medidor; o trilho do meio anda metade. e.sl[i] = quanto o andar i esta para
-- fora agora; e.alvo[i] = para onde ele vai. Cada peca do andar guarda de onde e: p.a = andar, p.o = lugar com o andar guardado, p.f = quanto
-- do caminho ela anda (1 = tudo, 0,5 = o trilho).
local function ondeAndar(e, p)
    return GetOffsetFromEntityInWorldCoords(e.obj, p.o[1], p.o[2] - (e.sl[p.a] or 0.0) * p.f, p.o[3])
end
local function pecaAndar(e, i, nome, model, x, y, z, giro, fator, tx, ty)   -- tx, ty = o quanto ela nasce tombada, em graus
    local k = 'a' .. i .. nome
    peca(e, k, model, { x, y - (e.sl[i] or 0.0) * fator, z }, giro)
    local p = e.pecas and e.pecas[k]
    if p and not p.a then   -- acabou de nascer: guarda de onde ela e, e acerta se o andar andou enquanto o modelo carregava
        p.a, p.o, p.f = i, { x, y, z }, fator
        local c = ondeAndar(e, p)
        SetEntityCoordsNoOffset(p.obj, c.x, c.y, c.z, false, false, false)
        if tx then Drogas.cogTomba(p.obj, e.h or 0.0, giro, tx, ty) end
    end
end
local function moverAndar(e, i)   -- todas as pecas do andar i para onde ele esta agora
    for _, p in pairs(e.pecas or {}) do
        if p.a == i and DoesEntityExist(p.obj) then
            local c = ondeAndar(e, p)
            SetEntityCoordsNoOffset(p.obj, c.x, c.y, c.z, false, false, false)
        end
    end
end
DrogasCog.acertarAndar = moverAndar   -- a cena (client/cog_cena.lua) devolve assim o cogumelo que o jogador soltou sem colher
local function deslizar(e)
    if e.deslizando then return end
    local X, falta = C.Equip.cog_cant, false
    for i = 1, L.cogAndares() do if e.sl[i] ~= e.alvo[i] then falta = true end end
    if not falta then return end
    e.deslizando = true
    CreateThread(function()
        while e.obj and DoesEntityExist(e.obj) do
            local passo, algum = X.puxa / X.desliza * GetFrameTime(), false
            for i = 1, L.cogAndares() do
                local tem, quer = e.sl[i], e.alvo[i]
                if tem ~= quer then
                    e.sl[i] = tem < quer and math.min(quer, tem + passo) or math.max(quer, tem - passo)
                    moverAndar(e, i)
                    algum = true
                end
            end
            if not algum then break end
            Wait(0)
        end
        e.deslizando = nil
    end)
end

-- A terra mudou de tom: a nova entra por baixo e a velha se desfaz em cima dela, em TROCA ms. e.tomFixo[i] = o tom que a cena da mao segura enquanto
-- alguem borrifa (quem escurece a terra ali e client/cog_solo.lua, ponto a ponto). So vale para cima: se o servidor diz que secou, seca.
local TROCA = 1400
local function terraDoAndar(e, i, c, z)
    local k = 'a' .. i .. 'terra'
    local fixo = e.tomFixo and e.tomFixo[i]
    local tom = c and (fixo and fixo < c.tom and fixo or c.tom)
    local model, p = c and cog('cant_terra_' .. tom) or nil, e.pecas and e.pecas[k]
    local velha = model and p and p.m ~= model and DoesEntityExist(p.obj)
    if velha then
        peca(e, k .. 'V', nil)
        e.pecas[k .. 'V'], e.pecas[k] = p, nil
        if p.o then p.o[3] = z + 0.0015 moverAndar(e, i) end
    elseif not model then peca(e, k .. 'V', nil) end
    pecaAndar(e, i, 'terra', model, 0.0, 0.0, z, 0.0, 1.0)
    if not velha then return end
    CreateThread(function()
        local t0 = GetGameTimer()
        while e.pecas and e.pecas[k .. 'V'] == p and DoesEntityExist(p.obj) do
            local f = (GetGameTimer() - t0) / TROCA
            if f >= 1.0 then return peca(e, k .. 'V', nil) end
            SetEntityAlpha(p.obj, math.floor(255 * (1.0 - f)), false)
            Wait(0)
        end
    end)
end

-- O que vai em cada andar: a bandeja e o trilho sempre; com terra, a terra na cor da umidade; antes de comecar, o bloco do saco por cima;
-- depois, a teia e os cogumelos do estagio, ate 12, espalhados em grupos (L.cogTufoPos: as mesmas posicoes da previa, tools/drogas/cog.py); e o medidor
-- espetado no canto. a = L.cogAndarLer do que o servidor manda.
local function dentroDoCanteiro(e, i, a)
    local X = C.Equip.cog_cant
    local z, c, k = X.andares[i], a.c, 'a' .. i
    pecaAndar(e, i, 'band', cog('cant_bandeja'), 0.0, 0.0, z, 0.0, 1.0)
    pecaAndar(e, i, 'tril', cog('cant_trilho'), 0.0, 0.0, z, 0.0, 0.5)
    terraDoAndar(e, i, c, z)
    pecaAndar(e, i, 'bloco', c and c.var and c.aberta and cog('substrato') or nil, 0.0, 0.0, z + X.terra - BLOCO_Z, 0.0, 1.0)
    pecaAndar(e, i, 'teia', c and c.var and not c.aberta and cog('cant_teia') or nil, 0.0, 0.0, z, 0.0, 1.0)
    pecaAndar(e, i, 'med', c and a.med and cog('medidor') or nil, X.medidor[1], X.medidor[2], z + X.medidor[3], 0.0, 1.0)
    local n, modelo = c and c.var and c.est >= 1 and c.n or 0, c and c.var and 'cant_' .. c.var .. '_'
    -- colhidos a mao (client/cog_cena.lua): somem os que o jogador puxou, nao os ultimos. O servidor so sabe quantos sobram (n).
    -- fora = { de = quantos havia no primeiro puxao, n = quantos puxei, j = quais, t = quando foi o ultimo }. Vale enquanto n estiver
    -- entre de - fora.n (tudo confirmado) e de (nada ainda); 5 s sem o servidor confirmar, ou n fora disso, e a conta recomeca.
    e.nVisto = e.nVisto or {}
    local fora = e.fora and e.fora[k .. 'm']
    if fora and (n > fora.de or n < fora.de - fora.n or (n > fora.de - fora.n and GetGameTimer() - fora.t > 5000)) then fora, e.fora[k .. 'm'] = nil, nil end
    e.nVisto[k .. 'm'] = fora and fora.de or n
    for j = 1, K.colheita.mostra do
        local x, y, g, novo, tx, ty = L.cogTufoPos(j, i)
        local mostra
        if fora then mostra = j <= fora.de and not fora.j[j] else mostra = j <= n end
        pecaAndar(e, i, 'm' .. j, mostra and cog(modelo .. math.max(1, c.est - novo)) or nil, x, y, z + X.terra, g, 1.0, tx, ty)
    end
end

-- ------------------------------------------------------------------ painel da prateleira (como o cavalete, spec §8)
local function nui(m) m.action = 'prat' SendNUIMessage(m) end
local function meu() local eu = Drogas.cliTela.eu() return eu and eu.cog and eu or nil end

local function buscarLista(eu)
    eu.buscando = true
    CreateThread(function()
        local l = W:Callback('d11_drogas:cogLista')
        if meu() ~= eu then return end
        local b = W:Callback('d11_drogas:cogBolso')   -- as pecas que aparecem na frente do andar puxado (client/cog_cena.lua)
        if meu() ~= eu then return end
        eu.bolso = type(b) == 'table' and b or {}
        eu.bolso.sacos = {}
        for _, x in ipairs(type(l) == 'table' and l or {}) do if x.t == 'saco' then eu.bolso.sacos[#eu.bolso.sacos + 1] = x end end
        eu.buscando = false
        nui({ on = true, lista = type(l) == 'table' and l or {} })
    end)
end

-- onde a camera quer estar: o equipamento inteiro; de perto no saco inspecionado; ou em volta do andar puxado (eu.bv: o jogador gira,
-- inclina e aproxima), olhando para a terra dele
local TETO = 2.35   -- a camera nao sobe mais que isto acima do pe da prateleira: nao atravessa o teto de uma casa
local function camera(e, eu, dt)
    local alvo, dist, pitch, lado
    local noAndar = eu.cant and eu.det > 0
    if noAndar then
        local v, X = eu.bv, C.Equip.cog_cant
        local x, y, z = L.cogAndarPos(eu.det, e.sl and e.sl[eu.det] or 0.0)
        alvo, pitch = GetOffsetFromEntityInWorldCoords(e.obj, x, y, z + X.terra + 0.03), v.pitch
        dist = math.min(v.dist, (TETO - z - X.terra) / math.max(0.25, math.sin(math.rad(v.pitch))))
        lado = 0.15 * dist
    elseif eu.sec then alvo, dist, pitch, lado = GetOffsetFromEntityInWorldCoords(e.obj, 0.0, 0.0, eu.foco), eu.dist, 22.0, 0.30   -- secadora: um pouco de cima, para ver as telas
    elseif eu.det > 0 then   -- um saco de perto, na prateleira de aco
        local x, y, z = L.cogVagaPos(eu.det)
        alvo, dist, pitch, lado = GetOffsetFromEntityInWorldCoords(e.obj, x, y, z + 0.12), 1.05, 24.0, 0.22
    else
        alvo, dist, pitch, lado = GetOffsetFromEntityInWorldCoords(e.obj, 0.0, 0.0, eu.foco), eu.dist, eu.cant and 14.0 or 6.0, 0.45
    end
    local k = eu.c and math.min(1.0, dt * 7.0) or 1.0   -- vai aos poucos
    eu.c = eu.c or { t = alvo, dist = dist, pitch = pitch, lado = lado, yaw = 0.0 }
    local c = eu.c
    local yaw = noAndar and eu.bv.yaw or eu.det > 0 and 0.0 or eu.yaw
    c.t, c.dist, c.pitch, c.lado, c.yaw = c.t + (alvo - c.t) * k, c.dist + (dist - c.dist) * k, c.pitch + (pitch - c.pitch) * k, c.lado + (lado - c.lado) * k, c.yaw + (yaw - c.yaw) * k
    local a, p = math.rad(eu.yaw0 + c.yaw), math.rad(c.pitch)
    local pos = c.t + vector3(math.cos(p) * math.cos(a) * c.dist, math.cos(p) * math.sin(a) * c.dist, math.sin(p) * c.dist)
    local desvio = vector3(-math.sin(a), math.cos(a), 0.0) * c.lado   -- o painel ocupa a direita da tela: a prateleira vai para a esquerda
    pos = pos + desvio
    local t = c.t + desvio
    SetCamCoord(eu.cam, pos.x, pos.y, pos.z)
    PointCamAtCoord(eu.cam, t.x, t.y, t.z)
    eu.camPos, eu.camAlvo = pos, t
end

-- vaga debaixo do cursor: onde o raio cruza a frente da prateleira
local function vagaNoCursor(e, o, d)
    local X = C.Equip.cog_prat
    local base, n = GetEntityCoords(e.obj), GetEntityForwardVector(e.obj)
    local den = d.x * n.x + d.y * n.y
    if math.abs(den) < 0.05 then return nil end
    local t = ((base.x - o.x) * n.x + (base.y - o.y) * n.y + X.frente) / den
    if t <= 0 then return nil end
    local q = o + d * t
    local p = GetOffsetFromEntityGivenWorldCoords(e.obj, q.x, q.y, q.z)
    local meio = (X.colunas[2] - X.colunas[1]) / 2
    if math.abs(p.x) > X.colunas[3] + meio + 0.04 or p.z < X.niveis[1] - 0.05 or p.z > X.niveis[3] + 0.52 then return nil end
    local col = p.x < X.colunas[1] + meio and 1 or p.x < X.colunas[2] + meio and 2 or 3
    local niv = p.z < X.niveis[2] - 0.03 and 1 or p.z < X.niveis[3] - 0.03 and 2 or 3
    return (niv - 1) * K.prateleira.vagas + col
end

-- andar debaixo do cursor: onde o raio cruza a frente da prateleira de canteiros
local function andarNoCursor(e, o, d)
    local X = C.Equip.cog_cant
    local base, n = GetEntityCoords(e.obj), GetEntityForwardVector(e.obj)
    local den = d.x * n.x + d.y * n.y
    if math.abs(den) < 0.05 then return nil end
    local t = ((base.x - o.x) * n.x + (base.y - o.y) * n.y - X.meia[2] - 0.05) / den
    if t <= 0 then return nil end
    local q = o + d * t
    local p = GetOffsetFromEntityGivenWorldCoords(e.obj, q.x, q.y, q.z)
    if math.abs(p.x) > X.meia[1] + 0.10 then return nil end
    for i = L.cogAndares(), 1, -1 do
        if p.z >= X.andares[i] - 0.10 and p.z <= X.andares[i] + 0.34 then return i end
    end
end

-- lugar da secadora debaixo do cursor: onde o raio cruza cada tela (de cima para baixo)
local function lugarNoCursor(e, o, d)
    local X = C.Equip.cog_sec
    if math.abs(d.z) < 0.02 then return nil end
    local base = GetEntityCoords(e.obj)
    for niv = #X.niveis, 1, -1 do
        local t = (base.z + X.niveis[niv] - o.z) / d.z
        if t > 0 then
            local q = o + d * t
            local p = GetOffsetFromEntityGivenWorldCoords(e.obj, q.x, q.y, q.z)
            local passo = X.colunas[2] - X.colunas[1]
            if math.abs(p.y) <= -X.frente - 0.03 and math.abs(p.x) <= X.colunas[#X.colunas] + passo / 2 then
                local col = math.max(1, math.min(#X.colunas, math.floor((p.x - X.colunas[1]) / passo + 1.5)))
                return ((niv - 1) * #X.filas + (p.y > 0.0 and 1 or 0)) * #X.colunas + col
            end
        end
    end
end

-- Um andar puxado e de um jogador por vez (server/cog.lua, S.cogTravar). eu.tem = o andar que o servidor ja deu para mim: ate ele
-- responder, a mao nao mexe e nenhum clique sai. Ocupado: avisa e volta para a prateleira. Guardar (eu.det = 0) solta: o andar volta
-- para o lugar e, se o canteiro esta pronto, comeca a crescer.
local function guardar(eu)   -- o meu andar volta para o lugar: ja na minha tela, e o servidor confirma em seguida
    local e = Drogas.cliEquips()[eu.id]
    if e and e.alvo and eu.tem > 0 then
        e.voltando, e.alvo[eu.tem] = { i = eu.tem, ate = GetGameTimer() + 2000 }, 0.0
        deslizar(e)
    end
    eu.tem = 0
    TriggerServerEvent('d11_drogas:cogSolta')
end
local function travar(eu)
    if not eu.cant or eu.pedindo or eu.tem == eu.det then return end
    local quer = eu.det
    if quer == 0 then return guardar(eu) end
    eu.pedindo = true
    CreateThread(function()
        local r = W:Callback('d11_drogas:cogTravar', tonumber(eu.id), quer)
        if r == true and meu() ~= eu then TriggerServerEvent('d11_drogas:cogSolta')   -- fechou o painel enquanto pedia: devolve
        elseif r == true then
            eu.tem, eu.temDesde = quer, GetGameTimer()
            local e = Drogas.cliEquips()[eu.id]
            if e and e.alvo then   -- ja vai saindo na minha tela
                e.voltando, e.alvo[quer] = nil, C.Equip.cog_cant.puxa
                deslizar(e)
            end
        elseif type(r) ~= 'string' then Wait(400)   -- sem resposta: pede de novo
        elseif meu() == eu and eu.det == quer then
            W:Notify(r, 'error')
            eu.fila = {}
            eu.det = 0
            nui({ on = true, volta = true })
        end
        eu.pedindo = nil
    end)
end

local function frame(eu)
    local T = Drogas.cliTela
    local e = Drogas.cliEquips()[eu.id]
    local ped = PlayerPedId()
    if not e or not DoesEntityExist(e.obj) or IsEntityDead(ped) or #(GetEntityCoords(ped) - GetEntityCoords(e.obj)) > C.Equip.alcance + 1.5 then return false end
    if not T.controles() then return false end
    travar(eu)
    SetEntityLocallyInvisible(ped)
    local dt = GetFrameTime()
    local noAndar = eu.cant and eu.det > 0
    if noAndar then   -- angulo movel: A/D giram em volta do andar (sem passar para tras da prateleira), W/S inclinam, a rolagem aproxima
        local v = eu.bv
        if IsDisabledControlPressed(0, 34) then v.yaw = math.max(-70.0, v.yaw - dt * 90.0) end
        if IsDisabledControlPressed(0, 35) then v.yaw = math.min(70.0, v.yaw + dt * 90.0) end
        if IsDisabledControlPressed(0, 32) then v.pitch = math.min(80.0, v.pitch + dt * 55.0) end
        if IsDisabledControlPressed(0, 33) then v.pitch = math.max(15.0, v.pitch - dt * 55.0) end
        if not eu.noPainel then
            if IsDisabledControlJustPressed(0, 14) then v.dist = math.min(2.2, v.dist + 0.15) end
            if IsDisabledControlJustPressed(0, 15) then v.dist = math.max(0.75, v.dist - 0.15) end
        end
    elseif eu.det == 0 then
        if IsDisabledControlPressed(0, 32) then eu.foco = math.min(eu.sec and 0.85 or eu.cant and 1.25 or 1.55, eu.foco + dt * 0.6) end
        if IsDisabledControlPressed(0, 33) then eu.foco = math.max(eu.sec and 0.20 or 0.35, eu.foco - dt * 0.6) end
        if IsDisabledControlPressed(0, 34) then eu.yaw = math.max(-45.0, eu.yaw - dt * 60.0) end
        if IsDisabledControlPressed(0, 35) then eu.yaw = math.min(45.0, eu.yaw + dt * 60.0) end
        if not eu.noPainel then
            if IsDisabledControlJustPressed(0, 14) then eu.dist = math.min(3.4, eu.dist + 0.15) end
            if IsDisabledControlJustPressed(0, 15) then eu.dist = math.max(eu.sec and 0.9 or 1.3, eu.dist - 0.15) end
        end
    end
    camera(e, eu, dt)
    if eu.cant then   -- os numeros dos medidores espetados; e, com o andar todo para fora e ja meu, a mao mexe no mundo
        local mx, my = GetNuiCursorPosition()
        local rx, ry = GetActiveScreenResolution()
        local o, d = T.raio(mx / rx, my / ry)
        local pronto = noAndar and eu.tem == eu.det and e.sl ~= nil and (e.sl[eu.det] or 0.0) >= C.Equip.cog_cant.puxa - 0.002
        DrogasCena.cantQuadro(e, eu, o, d, dt, pronto)
    end

    -- vaga destacada: a linha do painel sob o mouse (ou escolhida no controle), ou a vaga em 3D sob o mouse
    local i = eu.linha
    if eu.det > 0 then i = eu.det
    elseif not eu.noPainel and not eu.pad then
        local mx, my = GetNuiCursorPosition()
        local rx, ry = GetActiveScreenResolution()
        if eu.sec then i = lugarNoCursor(e, T.raio(mx / rx, my / ry)) elseif eu.cant then i = andarNoCursor(e, T.raio(mx / rx, my / ry)) else i = vagaNoCursor(e, T.raio(mx / rx, my / ry)) end
    end
    if i ~= eu.mira then
        eu.mira = i
        nui({ on = true, sel = i or 0 })
    end
    local nome = i and (eu.sec and 'sec' .. i or eu.cant and 'a' .. i .. 'band' or 'vaga' .. i)
    local o = i and eu.det == 0 and e.pecas and e.pecas[nome] and e.pecas[nome].obj or nil
    if o ~= eu.marcado then
        T.contorno(eu.marcado, false)
        T.contorno(o, true)
        eu.marcado = o
    end

    -- fila de cliques (o servidor aceita um a cada 600 ms); parou de mexer: busca a lista e o cartao de novo
    if not eu.buscando and (not eu.cant or eu.det == 0 or eu.tem == eu.det) and GetGameTimer() > (eu.espera or 0) then
        local a = table.remove(eu.fila, 1)
        if a then
            TriggerServerEvent('d11_drogas:cog', tonumber(eu.id), a.acao, a.n, a.qual or 0)
            eu.espera, eu.sujo = GetGameTimer() + 650, GetGameTimer() + 500
        elseif eu.sujo and GetGameTimer() > eu.sujo then
            eu.sujo = nil
            T.cartao()
            buscarLista(eu)
        end
    end
    return true
end

-- Borrifou: o servidor ja devolve o andar como ficou, e o medidor e o painel mudam a cada jato (o cartao inteiro so vem quando a mao para)
RegisterNetEvent('d11_drogas:cogTerra', function(id, n, x)
    local eu = meu()
    if not eu or not eu.cant or tonumber(eu.id) ~= id or type(x) ~= 'table' then return end
    local d = Drogas.cliTela.info(eu.id)
    if d and d.itens then d.itens[n] = x end
    nui({ on = true, andar = { n = n, x = x } })
end)

local ACOES = { por = true, encher = true, pegar = true, todos = true, jogar = true, saco = true, tirar = true, terra = true, subst = true, acomodar = true, borrifar = true, limpar = true, colher = true, esvaziar = true,
    medidor = true, tirarmed = true }
RegisterNUICallback('prat', function(m, cb)
    cb({})
    local eu = meu()
    if not eu or type(m) ~= 'table' then return end
    local cabe = eu.sec and L.cogSecLugares() or eu.cant and L.cogAndares() or L.cogVagas()
    if m.sair then eu.sair = true
    elseif m.mouse ~= nil then DrogasCena.cantMouse(eu, m.mouse == 1)
    elseif type(m.cx) == 'table' then eu.cx = { passo = tostring(m.cx.passo or ''), vazia = m.cx.vazia == true, acom = m.cx.acom == true, molhou = m.cx.molhou == true, med = m.cx.med == true }   -- o que o canteiro aberto pede agora
    elseif type(m.ms) == 'table' then   -- o numero de cada medidor espetado (so o painel sabe: vem no cartao)
        eu.ms = {}
        for i = 1, L.cogAndares() do
            local x = m.ms[i]
            eu.ms[i] = type(x) == 'table' and tonumber(x.u) and { u = math.floor(tonumber(x.u)), nome = tostring(x.nome or ''):sub(1, 40), boa = x.boa == true } or false
        end
    elseif m.acao then
        local n = math.tointeger(m.n)
        if ACOES[m.acao] and n and n >= 1 and n <= cabe and #eu.fila < 12 then eu.fila[#eu.fila + 1] = { n = n, acao = m.acao, qual = math.tointeger(m.qual or 0) or 0 } end
    elseif m.det ~= nil then
        if eu.sec then return end
        local n = math.tointeger(m.det) or 0
        eu.det = n >= 1 and n <= cabe and n or 0
    else   -- onde o mouse esta
        eu.noPainel, eu.linha = m.painel == true, math.tointeger(m.linha)
    end
end)

function Cog.abrir(id)
    local T = Drogas.cliTela
    local e = Drogas.cliEquips()[id]
    if not e or not DoesEntityExist(e.obj) or not Pose.livre() then return end
    local n, cant, sec = GetEntityForwardVector(e.obj), C.Equip[e.t].cog == 'cant', C.Equip[e.t].cog == 'sec'
    local eu = { id = id, cav = true, cog = true, ferramenta = 'prateleira', alvos = {}, sobre = {}, fila = {}, lista = {}, det = 0, tem = 0, ped0 = GetEntityCoords(PlayerPedId()), cant = cant, sec = sec,
        foco = sec and 0.50 or cant and 0.72 or 0.95, yaw = 0.0, dist = sec and 1.5 or cant and 2.3 or 2.6, yaw0 = math.deg(math.atan(-n.y, -n.x)),   -- a camera fica na frente (-y do modelo)
        bv = { yaw = 0.0, pitch = 48.0, dist = 1.5 } }   -- a camera em volta do andar puxado
    if not T.abrir(eu) then return end
    W:SetScreenOpen(true, 'cogumelos')   -- tela aberta para o WHIP: some o HUD (vida, mapa, logo) enquanto mexe
    eu.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(eu.cam, 50.0)
    camera(e, eu, 0.0)
    RenderScriptCams(true, true, 600, true, true)
    local base = GetEntityCoords(e.obj)
    eu.pose = Pose.comecar(base, Pose.MEXER.pe)   -- quem para e o T.fechar
    T.pad.abre(eu)
    nui({ on = true, pad = T.pad.tela:open(), tema = C.Tema, abriu = true, cant = cant, sec = sec })
    T.cartao()
    buscarLista(eu)
    CreateThread(function()
        while meu() == eu do
            local ok, vivo = pcall(frame, eu)
            if not ok then print('[d11_drogas] prateleira: ' .. tostring(vivo)) end
            if not ok or not vivo then
                DrogasCena.cantFim(eu)
                W:SetScreenOpen(false, 'cogumelos')
                T.contorno(eu.marcado, false)
                nui({ on = false })
                if eu.cant then   -- o andar que ficou puxado volta para o lugar (e comeca a crescer, se estava pronto)
                    eu.det = 0
                    guardar(eu)
                end
                T.fechar()
                T.cartao()
                break
            end
            Wait(0)
        end
    end)
end

-- ------------------------------------------------------------------ ventilador: para onde sopra e o que ele pega
-- Faixa cheia no chao saindo da grade: verde ate `perto` (seca rapido, mas resseca se esquecer), amarela ate `longe`; riscos de ar
-- correndo na altura da grade; e uma seta em cima de cada secadora que pega vento (verde = forte, amarela = fraco).
-- So aparece enquanto o jogador ajusta a direcao dele. A conta que vale e a do servidor (a mesma L.cogVento).
local vents, secs = {}, {}
local VERDE, AMARELO = { 60, 220, 140 }, { 240, 190, 50 }
local function girarPara(v, g)   -- o ventilador inteiro gira no pe
    local quer = ((v.h or 0.0) + g) % 360.0
    if math.abs((GetEntityHeading(v.obj) - quer + 180.0) % 360.0 - 180.0) > 0.5 then SetEntityHeading(v.obj, quer) end
end
CreateThread(function()
    local Co, X = K.secar.cone, C.Equip.cog_vent
    local function faixa(o, yaw, de, ate, c, alfa)   -- pedaco do leque, cheio (dos dois lados) e com a borda
        local n, ant1, ant2 = 8, nil, nil
        for k = 0, n do
            local t = math.rad(yaw - Co.abre + 2 * Co.abre * k / n)
            local dir = vector3(math.cos(t), math.sin(t), 0.0)
            local p1, p2 = o + dir * de, o + dir * ate
            if ant1 then
                DrawPoly(ant1.x, ant1.y, ant1.z, p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, c[1], c[2], c[3], alfa)
                DrawPoly(ant1.x, ant1.y, ant1.z, p2.x, p2.y, p2.z, ant2.x, ant2.y, ant2.z, c[1], c[2], c[3], alfa)
                DrawPoly(ant1.x, ant1.y, ant1.z, p2.x, p2.y, p2.z, p1.x, p1.y, p1.z, c[1], c[2], c[3], alfa)
                DrawPoly(ant1.x, ant1.y, ant1.z, ant2.x, ant2.y, ant2.z, p2.x, p2.y, p2.z, c[1], c[2], c[3], alfa)
                DrawLine(ant2.x, ant2.y, ant2.z, p2.x, p2.y, p2.z, c[1], c[2], c[3], 255)
            end
            if k == 0 or k == n then DrawLine(p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, c[1], c[2], c[3], 255) end
            ant1, ant2 = p1, p2
        end
    end
    while true do
        local espera, eu = 1000, GetEntityCoords(PlayerPedId())
        for id, v in pairs(vents) do
            if v.obj and DoesEntityExist(v.obj) then
                local mira = Drogas.cliMirando(id)
                local g = mira and mira.g or v.g
                if mira or GetGameTimer() > (v.segura or 0) then girarPara(v, g) end
                if mira then v.segura, v.g = GetGameTimer() + 2500, g end   -- ate o servidor confirmar, fica como o jogador deixou
                local o = GetEntityCoords(v.obj)
                if #(eu - o) < 4.0 then espera = math.min(espera, 150) end   -- perto: comecar a ajustar responde na hora
                if mira then
                    espera = 0
                    local fx, fy = L.cogVentoDir(v.h, g)
                    local yaw, chao = math.deg(math.atan(fy, fx)), vector3(o.x, o.y, o.z + 0.05)
                    faixa(chao, yaw, 0.25, Co.perto, VERDE, 70)
                    faixa(chao, yaw, Co.perto, Co.longe, AMARELO, 55)
                    -- o ar saindo da grade: riscos que correm ate o fim do alcance
                    local cx, cy = L.girar(X.cabeca[1], X.cabeca[2], v.h + g)
                    local boca, dir, t0 = vector3(o.x + cx, o.y + cy, o.z + X.cabeca[3]), vector3(fx, fy, 0.0), GetGameTimer() / 900.0
                    for k = 0, 8 do
                        local lado = vector3(-fy, fx, 0.0) * (((k % 3) - 1) * 0.16) + vector3(0.0, 0.0, ((k // 3) - 1) * 0.16)
                        local t = (t0 + k / 9) % 1.0
                        local a, b2 = boca + dir * (0.2 + t * (Co.longe - 0.6)) + lado * (1.0 + t * 2.0), nil
                        b2 = a + dir * 0.35
                        local c = t * Co.longe < Co.perto and VERDE or AMARELO
                        DrawLine(a.x, a.y, a.z, b2.x, b2.y, b2.z, c[1], c[2], c[3], math.floor(230 * (1.0 - t * 0.6)))
                    end
                    -- o que ele pega
                    for _, s in pairs(secs) do
                        if s.obj and DoesEntityExist(s.obj) then
                            local sp = GetEntityCoords(s.obj)
                            local m = L.cogVento({ x = o.x, y = o.y, z = o.z, h = v.h, g = g }, { x = sp.x, y = sp.y, z = sp.z + C.Equip.cog_sec.meio })
                            if m ~= 'fora' then
                                local c = m == 'perto' and VERDE or AMARELO
                                local topo = sp.z + C.Equip.cog_sec.meio * 2 + 0.45 + 0.05 * math.sin(GetGameTimer() / 300.0)
                                DrawMarker(0, sp.x, sp.y, topo, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.22, 0.22, 0.22, c[1], c[2], c[3], 220, false, false, 2, false, nil, nil, false)
                            end
                        end
                    end
                end
            end
        end
        Wait(espera)
    end
end)

-- ------------------------------------------------------------------ o que o main.lua chama
--- Opcoes do prompt do equipamento (o Recolher o main.lua poe depois).
function Cog.opcoes(id, tipo, equipDe)
    local k = C.Equip[tipo].cog
    if k == 'prat' then return { { id = 'mexer', label = _T('Mexer na prateleira'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, Cog.abrir) end } } end
    if k == 'sec' then return { { id = 'mexer', label = _T('Mexer na secadora'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, Cog.abrir) end } } end
    if k == 'cant' then return { { id = 'mexer', label = _T('Mexer nos canteiros'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, Cog.abrir) end } } end
    if k == 'trit' then return { { id = 'triturar', label = _T('Usar o triturador'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, Drogas.cliMaq) end } } end
    if k ~= 'vent' then return {} end
    local function ligado() local e = equipDe() return e ~= nil and e.l == true end
    local function troca() TriggerServerEvent('d11_drogas:equip', tonumber(id), 'ligar') end
    return {
        { id = 'ligar', label = _T('Ligar'), icon = 'power', holdMs = 0, canInteract = function() return not ligado() end, onSelect = troca },
        { id = 'desligar', label = _T('Desligar'), icon = 'power', holdMs = 0, canInteract = ligado, onSelect = troca },
        { id = 'mirar', label = _T('Ajustar a direção'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, Drogas.cliMirar) end },
    }
end

--- A cada volta do desenho: e = o equipamento aqui (obj, pecas), d = o que o servidor manda (d.c = as 9 vagas, os 3 andares, ou os 24 lugares da secadora).
function Cog.pecas(id, e, d)
    local tipo = C.Equip[d.t].cog
    if tipo == 'vent' then   -- e.mira: o passo de mirar do main.lua parte dela
        local v = vents[id] or {}
        vents[id] = v
        v.obj, v.on, v.h = e.obj, d.l == true, d.h or 0.0
        if GetGameTimer() > (v.segura or 0) then v.g = d.m and d.m.g or 0 end
        if GetGameTimer() > (e.segura or 0) then e.mira = { g = v.g, i = 0 } end
        return
    end
    if tipo == 'cant' then
        local X, eu = C.Equip.cog_cant, meu()
        local meuAndar = eu and eu.cant and eu.id == id and eu.tem or 0   -- o que eu puxei ja conta, antes de o servidor publicar
        e.ca, e.sl, e.alvo = e.ca or {}, e.sl or {}, e.alvo or {}
        if e.voltando and GetGameTimer() > e.voltando.ate then e.voltando = nil end
        for i = 1, L.cogAndares() do
            local a = L.cogAndarLer(type(d.c) == 'table' and d.c[i] or '0|0|')
            e.ca[i] = a
            local fora = meuAndar == i or (a.puxado and not (e.voltando and e.voltando.i == i))
            e.alvo[i] = fora and X.puxa or 0.0
            e.sl[i] = e.sl[i] or e.alvo[i]   -- chegando perto agora: ja aparece onde esta
            -- o servidor soltou o meu andar (fiquei longe, algemado): peco de novo
            if meuAndar == i and not a.puxado and GetGameTimer() > (eu.temDesde or 0) + 2500 then eu.tem = 0 end
            dentroDoCanteiro(e, i, a)
        end
        return deslizar(e)
    end
    if tipo == 'sec' then secs[id] = { obj = e.obj } end
    if tipo == 'sec' then   -- 'var:passo' em cada lugar: fresco no comeco, seco (menor e escuro) da metade em diante
        local i = 0
        for campo in (tostring(d.c or '') .. ','):gmatch('([^,]*),') do
            i = i + 1
            if i > L.cogSecLugares() then break end
            local var, passo = campo:match('^(%a+):(%d)$')
            local x, y, z = L.cogSecPos(i)
            peca(e, 'sec' .. i, var and (tonumber(passo) >= 1 and cog('seco_' .. var) or cog(var .. '_3')) or nil, { x, y, z + TELA_Z }, i * 61.0 % 360.0)   -- <var>_3 = o fresco arrancado, ja deitado
        end
        return
    end
    if tipo ~= 'prat' then return end
    e.cv = type(d.c) == 'table' and d.c or {}
    for i = 1, L.cogVagas() do
        local v = e.cv[i] or ''
        local x, y, z = L.cogVagaPos(i)
        local off, k = { x, y, z + 0.004 }, 'vaga' .. i
        local letra = v:sub(1, 1)
        peca(e, k, letra == 's' and (SACO[v] or SACO.s0) or nil, off, (i * 37) % 31 - 15.0)   -- o saco fica um pouco torto, cada um do seu jeito
    end
end

--- O equipamento saiu de perto (ou foi recolhido): se o painel dele esta aberto, fecha.
function Cog.limpar(id)
    vents[id], secs[id] = nil, nil
    local eu = meu()
    if eu and eu.id == id then eu.sair = true end
end
