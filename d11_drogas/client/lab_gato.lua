-- d11_drogas (cliente): o efeito da Bala Gato (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §7 e §25). So na tela e no fone de quem usou; nada aqui
-- vai para a rede. O servidor (server/lab_gato.lua) manda { est = estagio 1..4, falta = abstinencia 0..3, em, dur = efeito de agora (nil =
-- sem efeito), caido = s no chao }. Aqui: filtro rosa e roxo, folego e corrida (D11_OMNI_MOVIMENT manda nisso: export SetSubstance),
-- apatia na descida, tremor na abstinencia, passos, sussurros e celular falsos, e o GATO: um gato comum, parado olhando, que some quando
-- ele chega perto ou mira. A viagem do cogumelo tem prioridade na tela (Drogas.cliViagem).
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose
local K = C.Lab.gato
local B = K.bicho

local eu = nil   -- { est, falta, t0, dur, caidoAte }
local gatos = {}
local tela = { cor = false, treme = nil }
function Drogas.cliGato() return tela.cor or tela.treme ~= nil end   -- client/lab_vapor.lua: a tela e nossa agora

local function sorte(a, b) return a + (b - a) * math.random() end
local function carregar(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local ate = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end
local function raio(a, b, tipo, menos)   -- bateu?, onde, normal, em que
    local _, bateu, c, n, e = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, tipo, menos or 0, 7))
    return bateu == 1 or bateu == true, c, n, e
end
local function mira()
    local r = GetGameplayCamRot(2)
    local rx, rz = math.rad(r.x), math.rad(r.z)
    return vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx)), r.z
end
local function som(nome, p)   -- p = de onde vem (nil = dentro da cabeca)
    local pan, vol = sorte(-0.8, 0.8), 0.8
    if p then
        local d, _, rz = p - GetGameplayCamCoord(), mira()
        local n, a = math.max(0.1, #d), math.rad(rz)
        pan, vol = (d.x * math.cos(a) + d.y * math.sin(a)) / n * 0.9, math.max(0.12, 1.0 - n / 32.0)
    end
    SendNUIMessage({ action = 'gato', som = nome, pan = pan, vol = vol })
end

-- ------------------------------------------------------------------ o gato
local function lugar(ped, est)   -- um ponto na beira da vista, com o caminho livre ate a camera -> ponto dos pes, carro embaixo
    local pos, cam, _, rz = GetEntityCoords(ped), GetGameplayCamCoord(), mira()
    local casa = GetInteriorFromEntity(ped) ~= 0
    local faixa = casa and B.dentro or B.dist[est]
    local function ve(c) return not raio(cam, c + vector3(0.0, 0.0, 0.25), 1 + 16, ped) end
    if not casa and math.random() < B.carro then
        for _, v in ipairs(GetGamePool('CVehicle')) do
            local p = GetEntityCoords(v)
            local d = #(p - pos)
            if d >= faixa[1] and d <= faixa[2] and GetEntitySpeed(v) < 0.1 and IsVehicleSeatFree(v, -1) and IsThisModelACar(GetEntityModel(v)) then
                local bateu, c, _, e = raio(p + vector3(0.0, 0.0, 4.0), p, 2, ped)
                if bateu and e == v and ve(c) then return c, v end
            end
        end
    end
    for _ = 1, 8 do
        local a = math.rad(rz + (math.random() < 0.5 and -1 or 1) * sorte(15.0, 65.0))
        local d = sorte(faixa[1], faixa[2])
        local x, y = pos.x - math.sin(a) * d, pos.y + math.cos(a) * d
        local bateu, c, n = raio(vector3(x, y, pos.z + (casa and 1.2 or 6.0)), vector3(x, y, pos.z - 4.0), 1 + 16, ped)
        if bateu and n.z > 0.85 and c.z - pos.z < B.alto and not IsPointOnRoad(c.x, c.y, c.z, 0) and ve(c) then return c end
    end
end
local function novo(meu, ped, t, segue)
    local c, carro = lugar(ped, meu.est)
    if not c then return end
    local hash = carregar(B.ped)
    if not hash or eu ~= meu then return end
    local pos = GetEntityCoords(ped)
    local p = CreatePed(28, hash, c.x, c.y, c.z, GetHeadingFromVector_2d(pos.x - c.x, pos.y - c.y), false, false)
    SetModelAsNoLongerNeeded(hash)
    if p == 0 then return end
    SetEntityAlpha(p, 0, false)
    SetEntityInvincible(p, true) SetBlockingOfNonTemporaryEvents(p, true) SetPedCanRagdoll(p, false) SetPedFleeAttributes(p, 0, false)
    SetEntityNoCollisionEntity(p, ped, false)
    if not segue then
        SetEntityCoords(p, c.x, c.y, c.z, false, false, false, false)
        FreezeEntityPosition(p, true)
        SetEntityCollision(p, false, false)
    end
    TaskLookAtEntity(p, ped, -1, 2048, 3)
    gatos[#gatos + 1] = { ped = p, carro = carro, segue = segue, t0 = t, ate = t + sorte(B.vive[1], B.vive[2]) * 1000, mia = t + sorte(1.0, 5.0) * 1000, anda = 0 }
end
local function cuidarGatos(meu, ped, t)
    local pos, cam, dir = GetEntityCoords(ped), GetGameplayCamCoord(), mira()
    local mirando = IsPlayerFreeAiming(PlayerId())
    for i = #gatos, 1, -1 do
        local g = gatos[i]
        local p = DoesEntityExist(g.ped) and GetEntityCoords(g.ped)
        if not p or g.sai and t >= g.sai + 350 then
            if p then DeleteEntity(g.ped) end
            table.remove(gatos, i)
        elseif g.sai then SetEntityAlpha(g.ped, math.max(0, 255 - (t - g.sai) * 255 // 350), false)
        else
            if t - g.t0 < 900 then SetEntityAlpha(g.ped, math.min(255, (t - g.t0) * 255 // 800), false) end
            local d = p - cam
            local n = #(p - pos)
            local naMira = mirando and (d.x * dir.x + d.y * dir.y + d.z * dir.z) / math.max(0.1, #d) >= math.cos(math.rad(B.mira))
            if n < B.some[meu.est] or n > B.longe or naMira or t > g.ate and not g.segue or g.carro and (not DoesEntityExist(g.carro) or GetEntitySpeed(g.carro) > 0.5) then
                g.sai = t
            elseif t >= g.anda then
                g.anda = t + 1500
                if g.segue then TaskGoToEntity(g.ped, ped, -1, B.segue, 1.2, 1073741824, 0)
                else SetEntityHeading(g.ped, GetHeadingFromVector_2d(pos.x - p.x, pos.y - p.y)) end
            end
            if t >= g.mia and not g.sai then
                g.mia = t + sorte(B.mia[1], B.mia[2]) * 1000
                som('miado', p)
            end
        end
    end
end
local function tirarGatos()
    for _, g in ipairs(gatos) do if DoesEntityExist(g.ped) then DeleteEntity(g.ped) end end
    gatos = {}
end

-- ------------------------------------------------------------------ tela, camera, andar e folego
local function soltarTela()   -- so desfaz o que este arquivo pos; a viagem do cogumelo ja pos o dela por cima
    local viagem = Drogas.cliViagem()
    if tela.cor and not viagem then ClearTimecycleModifier() end
    if tela.treme and not viagem then StopGameplayCamShaking(true) end
    Pose.andar('gato', nil)
    tela.cor, tela.treme = false, nil
end
local function folego(corre, livre, gasta)
    if GetResourceState('D11_OMNI_MOVIMENT') == 'started' then pcall(function() exports.D11_OMNI_MOVIMENT:SetSubstance(corre, livre, gasta) end) end
end
local function tremer(nome, forca)
    if forca <= 0.02 then
        if tela.treme then StopGameplayCamShaking(true) tela.treme = nil end
        return
    end
    if tela.treme ~= nome or not IsGameplayCamShaking() then
        if tela.treme then StopGameplayCamShaking(true) end
        ShakeGameplayCam(nome, forca)
        tela.treme = nome
    end
    SetGameplayCamShakeAmplitude(forca)
end
local function mostrar(meu, ped, t, s, fase, f)
    if Drogas.cliViagem() then return soltarTela() end
    if f > 0.01 then
        local onda = math.sin((s % K.troca) / K.troca * math.pi)
        SetTimecycleModifier(K.cor[math.floor(s / K.troca) % #K.cor + 1])
        SetTimecycleModifierStrength(f * K.forcaCor * (0.45 + 0.55 * onda))
        tela.cor = true
    elseif tela.cor then ClearTimecycleModifier() tela.cor = false end
    if fase then tremer('DRUNK_SHAKE', f * K.camera)
    else tremer('HAND_SHAKE', (K.treme[meu.falta] or 0.0) * (IsPlayerFreeAiming(PlayerId()) and K.mirando or 1.0)) end
    local arrasta = fase == 'queda' or not fase and meu.falta >= 3
    Pose.andar('gato', arrasta and K.andar or nil)
end

local function limpar()
    soltarTela()
    tirarGatos()
    folego(1.0, false, 1.0)
    SendNUIMessage({ action = 'gato', caido = 0 })
end

--- Um passo do efeito; devolve fase e forca (testes)
local prox = {}
function Drogas.gatoPasso(meu)
    local t, ped = GetGameTimer(), PlayerPedId()
    local s, fase, f = 0.0, nil, 0.0
    if meu.dur then
        s = (t - meu.t0) / 1000.0
        fase, f = L.gatoFase(s, meu.dur)
        f = f * K.estagios[meu.est].forca
    end
    mostrar(meu, ped, t, s, fase, f)
    if t >= (prox.folego or 0) then
        prox.folego = t + 500
        if fase == 'alto' then folego(1.0 + (K.corre - 1.0) * K.estagios[meu.est].forca, true, 1.0)
        elseif fase == 'queda' or meu.falta > 0 then folego(1.0, false, K.cansa)
        else folego(1.0, false, 1.0) end
    end
    local caido = meu.caidoAte and t < meu.caidoAte
    if caido and t >= (prox.cai or 0) then
        prox.cai = t + 1000
        SetPedToRagdoll(ped, 1600, 1600, 0, false, false, false)
    end
    if t >= (prox.nui or 0) then
        prox.nui = t + 500
        SendNUIMessage({ action = 'gato', caido = caido and math.ceil((meu.caidoAte - t) / 1000) or 0 })
    end
    -- o gato: durante o efeito, e sem ter usado do Dependente em diante
    cuidarGatos(meu, ped, t)
    if (fase or meu.falta >= 2) and not IsPedInAnyVehicle(ped, false) and not caido then
        prox.gato = prox.gato or t + sorte(12.0, 30.0) * 1000
        local n, segue = 0, false
        for _, g in ipairs(gatos) do n = n + 1 segue = segue or g.segue end
        if t >= prox.gato then
            prox.gato = t + B.cada[meu.est] * sorte(0.7, 1.3) * 1000
            if n < B.max[meu.est] then novo(meu, ped, t, meu.est >= 4 and not segue) end
        end
    end
    if meu.est >= 2 and (fase or meu.falta > 0) then
        prox.medo = prox.medo or t + sorte(K.paranoia[1], K.paranoia[2]) * 1000
        if t >= prox.medo then
            prox.medo = t + sorte(K.paranoia[1], K.paranoia[2]) * 1000
            som(({ 'passos', 'sussurro', 'vibra' })[math.random(3)])
        end
    end
    return fase, f
end

RegisterNetEvent('d11_drogas:gato', function(d)
    if type(d) ~= 'table' then
        eu = nil
        return limpar()
    end
    local t, nasce = GetGameTimer(), eu == nil
    eu = eu or {}
    eu.est, eu.falta, eu.dur = d.est, d.falta or 0, d.dur
    eu.t0 = d.em and t - math.floor(d.em * 1000) or nil
    eu.caidoAte = d.caido and d.caido > 0 and t + d.caido * 1000 or nil
    if not nasce then return end
    local meu = eu
    prox = {}
    CreateThread(function()
        while eu == meu do
            local ok, err = pcall(Drogas.gatoPasso, meu)
            if not ok then print('[d11_drogas] gato: ' .. tostring(err)) Wait(1000) end
            Wait(0)
        end
    end)
end)
CreateThread(function() Wait(3000) TriggerServerEvent('d11_drogas:gatoEu') end)   -- resource reiniciado: pede o estado de novo
local function acabou() if eu then eu = nil limpar() end end
AddEventHandler('whip_core:player:died', acabou)
AddEventHandler('whip_core:player:logout', acabou)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then acabou() end end)
