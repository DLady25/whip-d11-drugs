-- d11_drogas (cliente): agua (spec §25). Pontos onde o regador enche e a mangueira liga, a cena de despejar (vista por todos),
-- as opcoes do reservatorio e o painel de admin dos pontos. O servidor confere tudo (server/agua.lua).
local W = exports.whip_core
local C, A, Pose = Drogas.Config, Drogas.Agua, Drogas.Pose
local G = C.Agua
local T = C.Equip.tanque

-- ------------------------------------------------------------------ o que eu tenho
local abast                 -- id do reservatorio cuja mangueira esta na minha mao
local temBorr = false   -- borrifador dos cogumelos
local temRegador = false    -- conferido de tempos em tempos: os prompts perguntam a cada quadro
RegisterNetEvent('d11_drogas:abast', function(id) abast = id or nil end)
CreateThread(function()
    while true do
        local ok, n = pcall(function() return W:GetItemCount(G.item) end)
        temRegador = ok and (tonumber(n) or 0) > 0
        ok, n = pcall(function() return W:GetItemCount(G.borr.item) end)
        temBorr = ok and (tonumber(n) or 0) > 0
        Wait(1500)
    end
end)
local function livre() return not Drogas.cliTela.eu() and not Drogas.cliMirandoAlgo() end

-- ------------------------------------------------------------------ reservatorio: opcoes do prompt
function Drogas.aguaTanque(id, info, ent, vai, irriga)
    local n = tonumber(id)
    local function aq() local e = ent() return e and e.aq end
    local function cabe() return (info().litros or 0) < T.litros end
    return {
        { id = 'encher', label = _T('Encher com o regador'), icon = 'hands', holdMs = 0,
            canInteract = function() return temRegador and cabe() end, onSelect = function() vai('encher') end },
        { id = 'encherreg', label = _T('Encher o regador aqui'), icon = 'hands', holdMs = 0,
            canInteract = function() return temRegador and (info().litros or 0) > 0 end, onSelect = function() vai('encherreg') end },
        { id = 'encherborr', label = _T('Encher o borrifador aqui'), icon = 'hands', holdMs = 0,
            canInteract = function() return temBorr and (info().litros or 0) > 0 end, onSelect = function() vai('encherborr') end },
        { id = 'abast', label = _T('Puxar mangueira de abastecimento'), icon = 'rope', holdMs = 0,
            canInteract = function() return not aq() and not abast and not irriga() and cabe() end, onSelect = function() vai('abast') end },
        { id = 'abast_guardar', label = _T('Guardar a mangueira de abastecimento'), icon = 'rope', holdMs = 0,
            canInteract = function() return abast == n end, onSelect = function() vai('abast') end },
        { id = 'abast_fim', label = _T('Desligar o abastecimento'), icon = 'rope', holdMs = 0,
            canInteract = function() return aq() == 2 end, onSelect = function() vai('abast') end },
    }
end

-- ------------------------------------------------------------------ pontos de agua
local function manda(acao, p, c) TriggerServerEvent('d11_drogas:agua', acao, p, c.x + 0.0, c.y + 0.0, c.z + 0.0) end
local function opcoes(p, onde)   -- onde(ctx) = o ponto
    return {
        { id = 'mangueira', label = _T('Conectar a mangueira'), icon = 'rope', holdMs = 0, canInteract = function() return abast ~= nil end,
            onSelect = function(ctx) local c = onde(ctx) if c then manda('conectar', p, c) end end },
        { id = 'encher', label = _T('Encher o regador'), icon = 'hands', holdMs = 0, canInteract = function() return temRegador end,
            onSelect = function(ctx) local c = onde(ctx) if c then manda('encher', p, c) end end },
        { id = 'borrifador', label = _T('Encher o borrifador'), icon = 'hands', holdMs = 0, canInteract = function() return temBorr end,
            onSelect = function(ctx) local c = onde(ctx) if c then manda('borrifador', p, c) end end },
    }
end
local function pode() return (temRegador or temBorr or abast ~= nil) and livre() end
local function prompt(id, at, p, nome, onde)
    W:AddAction(D11Anchor.look({ id = 'd11_drogas_agua_' .. id, at = at, label = nome, icon = 'hands', reach = 2.0, group = 'd11_drogas', canInteract = pode, options = opcoes(p, onde) }))
end

-- torneiras, pias e hidrantes do mapa: pelo modelo, com a placa na frente deles
CreateThread(function()
    local nomes, onde = {}, {}
    for m, o in pairs(G.modelos) do
        if IsModelInCdimage(joaat(m)) then
            nomes[#nomes + 1] = m
            onde[m] = { offset = vector3(o[1], o[2], o[3]), heading = o[4] }
        end
    end
    if #nomes == 0 then return end
    prompt('prop', { model = nomes, perModel = onde }, 0, _T('Água'), function(ctx) return ctx and ctx.coords end)
end)

-- os marcados por admin
local marcados = {}
local function porPontos(l)
    for _, id in ipairs(marcados) do W:RemoveAction('d11_drogas_agua_p' .. id) end
    marcados = {}
    for _, p in ipairs(type(l) == 'table' and l or {}) do
        local c = vector3(p.x, p.y, p.z)
        marcados[#marcados + 1] = p.id
        prompt('p' .. p.id, { coords = c, heading = p.h }, p.id, p.nome, function() return c end)
    end
end
RegisterNetEvent('d11_drogas:aguaPontos', porPontos)
CreateThread(function()
    Wait(2000)
    local l = W:Callback('d11_drogas:aguaPontos')
    if type(l) == 'table' then porPontos(l) end
end)

-- Mar, rio e lago: olha a agua 1,1 m a frente do jogador. Agua com chao por cima (o mar passa por baixo da cidade) nao vale.
function Drogas.aguaNaFrente()
    local ped = PlayerPedId()
    if IsPedInAnyVehicle(ped, false) or IsPedSwimming(ped) then return nil end
    local p, f = GetEntityCoords(ped), GetEntityForwardVector(ped)
    local x, y = p.x + f.x * 1.1, p.y + f.y * 1.1
    local ok, h = GetWaterHeight(x, y, p.z)
    if not ok or h > p.z + 0.4 or h < p.z - 2.2 then return nil end   -- p.z = cintura: ate 1,2 m abaixo do pe
    local raio = StartExpensiveSynchronousShapeTestLosProbe(x, y, p.z + 0.4, x, y, h + 0.03, 1 + 16, ped, 7)
    local _, bateu = GetShapeTestResult(raio)
    if bateu == 1 or bateu == true then return nil end
    return vector3(x, y, h)
end
local natural
CreateThread(function()
    while true do
        local perto = pode() and not Pose.impedido() and Drogas.aguaNaFrente() or nil
        if perto and (not natural or #(natural - perto) > 0.7) then
            if natural then W:RemoveAction('d11_drogas_agua_natural') end
            natural = perto
            prompt('natural', { coords = perto + vector3(0.0, 0.0, 0.25) }, 0, _T('Água'), function() return natural end)
        elseif not perto and natural then
            natural = nil
            W:RemoveAction('d11_drogas_agua_natural')
        end
        Wait((temRegador or temBorr or abast) and 500 or 1500)
    end
end)

-- ------------------------------------------------------------------ o regador na mao e a cena de despejar
local REGADOR = joaat('prop_wateringcan')
local function regadorDe(ped, modelo)
    for _, o in ipairs(GetGamePool('CObject')) do
        if GetEntityModel(o) == (modelo or REGADOR) and GetEntityAttachedTo(o) == ped then return o end
    end
end
--- O WHIP prende o objeto com outra ordem de giro; aqui ele fica como foi medido (poses, ordem 2). So na mao do proprio jogador.
function Drogas.regadorNaMao(pose)
    local P = G.poses[pose].prop
    CreateThread(function()
        local ate = GetGameTimer() + 3000
        while GetGameTimer() < ate do
            local ped = PlayerPedId()
            local o = regadorDe(ped, joaat(P.model))
            if o and NetworkHasControlOfEntity(o) then
                AttachEntityToEntity(o, ped, GetPedBoneIndex(ped, P.bone), P.offset[1], P.offset[2], P.offset[3], P.rot[1], P.rot[2], P.rot[3], true, true, false, true, 2, true)
                return
            end
            Wait(50)
        end
    end)
end

local cenas = {}   -- [server id] = cena de agora
local function meuCorpo(k, P)   -- so quem esta usando: vai para o lugar, vira e toca a animacao
    local ped, c = PlayerPedId(), vector3(k.x, k.y, k.z)
    if P.frente then   -- de frente para o tambor, com a boca dele debaixo do bico
        local p = GetEntityCoords(ped)
        local dx, dy = c.x - p.x, c.y - p.y
        local d = math.max(0.01, math.sqrt(dx * dx + dy * dy))
        local fx, fy = dx / d, dy / d
        local x, y = c.x - fx * P.frente + fy * P.lado, c.y - fy * P.frente - fx * P.lado
        local h = math.deg(math.atan(-fx, fy)) % 360.0
        TaskGoStraightToCoord(ped, x, y, p.z, 1.0, 900, h, 0.05)
        local ate = GetGameTimer() + 800
        while cenas[k.src] == k and GetGameTimer() < ate and #(GetEntityCoords(ped).xy - vector2(x, y)) > 0.08 do Wait(0) end
        SetEntityHeading(ped, h)
    else
        TaskTurnPedToFaceCoord(ped, c.x, c.y, c.z, 600)
        Wait(500)
    end
    RequestAnimDict(P.dict)
    local ate = GetGameTimer() + 2000
    while not HasAnimDictLoaded(P.dict) and GetGameTimer() < ate do Wait(0) end
    if cenas[k.src] ~= k or not HasAnimDictLoaded(P.dict) or Pose.impedido() then return end
    TaskPlayAnim(ped, P.dict, P.clip, 4.0, 4.0, -1, P.flag, P.de or 0.0, false, false, false)
    k.tocou = true
end

local function acabar(k)
    if cenas[k.src] == k then cenas[k.src] = nil end
    if k.fx then StopParticleFxLooped(k.fx, false) k.fx = nil end
    if k.tocou then Pose.limpar({ G.poses[k.t].dict, G.poses[k.t].clip }) end
end

RegisterNetEvent('d11_drogas:aguaCena', function(src, k)
    local antes = cenas[src]
    if antes then acabar(antes) end
    if type(k) ~= 'table' or not G.poses[k.t] then return end
    local eu = src == GetPlayerServerId(PlayerId())
    if not eu and #(GetEntityCoords(PlayerPedId()) - vector3(k.x, k.y, k.z)) > 60.0 then return end
    k.src = src
    cenas[src] = k
    local P = G.poses[k.t]
    if eu then
        Drogas.regadorNaMao(k.t)
        CreateThread(function() meuCorpo(k, P) end)
    end
    if not P.derrama then return end
    -- todos: a animacao anda devagar enquanto a agua cai, e o jato sai do bico
    CreateThread(function()
        local fim = GetGameTimer() + k.ms + 1500
        local vel = math.min(1.0, (P.ate - P.de) * P.dura / math.max(300.0, k.ms - G.prepara))
        RequestNamedPtfxAsset('core')
        while cenas[src] == k and GetGameTimer() < fim do
            local pl = GetPlayerFromServerId(src)
            local ped = pl ~= -1 and GetPlayerPed(pl) or 0
            if ped ~= 0 and IsEntityPlayingAnim(ped, P.dict, P.clip, 3) then
                SetEntityAnimSpeed(ped, P.dict, P.clip, vel)
                k.obj = k.obj and DoesEntityExist(k.obj) and k.obj or regadorDe(ped)
                if k.obj and HasNamedPtfxAssetLoaded('core') then
                    k.desde = k.desde or GetGameTimer()
                    local c = GetOffsetFromEntityInWorldCoords(k.obj, G.bico[1], G.bico[2], G.bico[3])
                    if k.fx and #(k.fxPos - c) > 0.05 then StopParticleFxLooped(k.fx, false) k.fx = nil end
                    if not k.fx and GetGameTimer() - k.desde > 250 then
                        UseParticleFxAssetNextCall('core')
                        k.fx, k.fxPos = StartParticleFxLoopedAtCoord('ent_sht_water', c.x, c.y, c.z, 180.0, 0.0, 0.0, 0.35, false, false, false, false), c
                    end
                end
            end
            Wait(50)
        end
        acabar(k)
    end)
end)

-- ------------------------------------------------------------------ painel de admin (/drogasagua)
local painel = false
local function mostrar(on, lista, why)
    painel = on
    SetNuiFocus(on, on)
    SendNUIMessage({ action = 'aguaAdm', on = on, tema = C.Tema, lista = lista, why = why })
end
local function pede(acao, d)
    local r = W:Callback('d11_drogas:aguaAdmin', acao, d.id or 0, d.nome or '', (d.x or 0) + 0.0, (d.y or 0) + 0.0, (d.z or 0) + 0.0, (d.h or 0) + 0.0)
    return type(r) == 'table' and r or { ok = false, why = _T('Sem resposta do servidor.') }
end
local pontosAdm = {}
RegisterNetEvent('d11_drogas:aguaAdmin', function(l) pontosAdm = l or {} mostrar(true, pontosAdm) end)
RegisterNUICallback('aguaAdm', function(m, cb)
    if not painel or type(m) ~= 'table' then return cb({}) end
    local id, alvo = math.tointeger(m.id) or 0, nil
    for _, p in ipairs(pontosAdm) do if p.id == id then alvo = p end end
    if m.acao == 'fechar' then mostrar(false) return cb({}) end
    if m.acao == 'apagar' then
        CreateThread(function()
            local r = pede('apagar', { id = id })
            pontosAdm = r.lista or pontosAdm
            cb(r)
        end)
        return
    end
    cb({})
    if m.acao == 'ir' and alvo then
        mostrar(false)
        local r, ped = math.rad(alvo.h), PlayerPedId()
        local x, y = alvo.x - math.sin(r) * 1.0, alvo.y + math.cos(r) * 1.0
        RequestCollisionAtCoord(x, y, alvo.z)
        SetEntityCoords(ped, x, y, alvo.z - 0.6, false, false, false, false)
        SetEntityHeading(ped, (alvo.h + 180.0) % 360.0)
    elseif m.acao == 'novo' or m.acao == 'mover' and alvo then
        mostrar(false)
        CreateThread(function()   -- gizmo do WHIP: o ponto vai na torneira, nunca no meio do movel
            local p, why = W:PlacePoint({ at = alvo and { x = alvo.x, y = alvo.y, z = alvo.z, w = alvo.h } or nil, label = _T('Ponto de água: na torneira, seta para quem usa') })
            local r = { ok = false, why = why == 'cancelled' and _T('Cancelado.') or _T('Não deu para posicionar.') }
            if p then r = pede(m.acao, { id = id, nome = tostring(m.nome or ''), x = p.x, y = p.y, z = p.z, h = p.w }) end
            pontosAdm = r.lista or pontosAdm
            mostrar(true, pontosAdm, r.why)
        end)
    end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if painel then SetNuiFocus(false, false) end
    for _, k in pairs(cenas) do acabar(k) end
end)
