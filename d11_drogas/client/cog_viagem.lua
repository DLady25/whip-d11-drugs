-- d11_drogas (cliente): cogumelos, FATIA 5 (spec docs/SPEC-DROGAS-COGUMELOS.md §14): A VIAGEM. So na tela e no fone de quem usou;
-- nada aqui vai para a rede. O servidor (server/cog_viagem.lua) manda { var, forma, em = s que ja passaram (negativo = o doce
-- ainda nao subiu), dur, mau, caido = s no chao, zumbis } e decide o mau barato; aqui e a cor (filtros do GTA que se revezam, com
-- a forca respirando), a camera, o andar, o som (NUI) e as alucinacoes: cogumelos que nascem atras de quem usou e somem quando
-- ele olha direto, NPCs que viram o rosto, o Vulto (so no mau barato) e os zumbis do Mortis (correm atras, somem em fumaca ao
-- encostar, nao dao dano). Fase e forca saem da mesma conta do servidor (L.cogViagemFase).
local C, L = Drogas.Config, Drogas.L
local K = C.Cog
local V = K.viagem

local eu = nil   -- a viagem de agora: { var, forma, t0 (ms em que comecou a subir), dur, mau, caidoAte, zumbis }
function Drogas.cliViagem() return eu ~= nil end   -- client/lab_vapor.lua: nao mexe na tela durante a viagem
local mata, zumbis, vulto = {}, {}, nil
local estado = { cor = nil, treme = false }   -- o andar: Drogas.Pose.andar

local function carregar(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local ate = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end
local function sorte(a, b) return a + (b - a) * math.random() end
local function chao(x, y, z)
    local ok, gz = GetGroundZFor_3dCoord(x, y, z + 2.0, false)
    if ok then return gz end
end
-- Para onde a camera aponta (vetor de tamanho 1).
local function mira()
    local r = GetGameplayCamRot(2)
    local rx, rz = math.rad(r.x), math.rad(r.z)
    return vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx))
end
-- Esta olhando direto para o ponto p? (perto do meio da tela)
local function olhando(cam, dir, p)
    local d = p - cam
    local n = #d
    if n < 0.5 or n > V.olhar.longe then return false end
    return (d.x * dir.x + d.y * dir.y + d.z * dir.z) / n >= math.cos(math.rad(V.olhar.graus))
end

-- ------------------------------------------------------------------ a mata: cogumelos que nascem atras dele
local TUFO = 1.5   -- o tufo do canteiro e 1,5x o tamanho para o qual a escala da mata foi feita (GK em tools/drogas/cog.py)
local function nascer(ped, var)
    local pos, f = GetEntityCoords(ped), GetEntityForwardVector(ped)
    local tras, lado = sorte(V.mata.tras[1], V.mata.tras[2]), sorte(-V.mata.lado, V.mata.lado)
    local x, y = pos.x - f.x * tras + f.y * lado, pos.y - f.y * tras - f.x * lado
    local z = chao(x, y, pos.z)
    if not z or math.abs(z - pos.z) > 3.0 then return end
    local hash = carregar(('d11_drogas_cog_cant_%s_3'):format(var))   -- o tufo plantado do canteiro (o _3 sem 'cant' e o arrancado)
    if not hash then return end
    local obj = CreateObjectNoOffset(hash, x, y, z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    if obj == 0 then return end
    SetEntityCollision(obj, false, false)
    SetEntityHeading(obj, sorte(0.0, 360.0))
    FreezeEntityPosition(obj, true)
    local a, b, c = GetEntityMatrix(obj)   -- os eixos dela em escala 1: a escala multiplica estes, na mesma ordem (ver escalarProp no main.lua)
    mata[#mata + 1] = { obj = obj, x = x, y = y, z = z, e = { a / TUFO, b / TUFO, c / TUFO }, s = sorte(V.mata.escala[1], V.mata.escala[2]), t0 = GetGameTimer(), visto = 0.0 }
end
-- Cada quadro: cresce do chao, brilha na cor da variedade e some se ele olhar direto (ou com o tempo).
local function cuidarMata(t, dt, cam, dir, f, luz)
    for i = #mata, 1, -1 do
        local m = mata[i]
        local vivo = (t - m.t0) / 1000.0
        if olhando(cam, dir, vector3(m.x, m.y, m.z + 0.06 * m.s)) then m.visto = m.visto + dt else m.visto = 0.0 end
        if m.visto >= V.olhar.tempo or vivo > V.mata.vive or not DoesEntityExist(m.obj) then
            if DoesEntityExist(m.obj) then DeleteEntity(m.obj) end
            table.remove(mata, i)
        else
            local s = m.s * math.min(1.0, vivo / V.mata.cresce) * (0.92 + 0.08 * math.sin(t / 700.0 + i))
            local a, b, c = m.e[1] * s, m.e[2] * s, m.e[3] * s
            SetEntityMatrix(m.obj, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, m.x, m.y, m.z)
            DrawLightWithRange(m.x, m.y, m.z + 0.08 * s, luz[1], luz[2], luz[3], 0.5 * s, 2.0 * f)
        end
    end
end

-- ------------------------------------------------------------------ os que olham: NPCs que viram o rosto para ele
local function olham(ped, mau)
    local pos, n = GetEntityCoords(ped), 0
    for _, p in ipairs(GetGamePool('CPed')) do
        if n >= V.olham.max then break end
        if p ~= ped and not IsPedAPlayer(p) and IsPedHuman(p) and not IsPedInAnyVehicle(p, false) and not IsEntityDead(p) and not IsEntityAMissionEntity(p)
            and #(GetEntityCoords(p) - pos) <= V.olham.raio then
            n = n + 1
            TaskLookAtEntity(p, ped, V.olham.cada * 1000 + 1500, 2048, 3)
            if mau and IsPedStill(p) then TaskTurnPedToFaceEntity(p, ped, 2500) end
        end
    end
end

-- ------------------------------------------------------------------ o Vulto (mau barato): parado ao longe, sempre na mesma distancia
local function tirarVulto()
    if vulto and DoesEntityExist(vulto.ped) then DeleteEntity(vulto.ped) end
    vulto = nil
end
local function cuidarVulto(ped, t, dt, cam, dir, mau)
    if not mau then return tirarVulto() end
    if vulto and vulto.volta then
        if t < vulto.volta then return end
        vulto = nil
    end
    local pos = GetEntityCoords(ped)
    if not vulto then
        local hash = carregar(V.vulto.ped)
        if not hash then return end
        local a = math.rad(sorte(0.0, 360.0))
        local x, y = pos.x + math.cos(a) * V.vulto.dist, pos.y + math.sin(a) * V.vulto.dist
        local z = chao(x, y, pos.z) or pos.z
        local p = CreatePed(4, hash, x, y, z, 0.0, false, false)
        SetModelAsNoLongerNeeded(hash)
        if p == 0 then return end
        SetEntityInvincible(p, true) SetBlockingOfNonTemporaryEvents(p, true) FreezeEntityPosition(p, true) SetEntityCollision(p, false, false)
        SetEntityAlpha(p, V.vulto.alfa, false)
        vulto = { ped = p, a = a, visto = 0.0, prox = 0 }
    end
    if not DoesEntityExist(vulto.ped) then vulto = nil return end
    if t >= vulto.prox then   -- ele anda, o Vulto continua na mesma distancia e de frente
        vulto.prox = t + 500
        local x, y = pos.x + math.cos(vulto.a) * V.vulto.dist, pos.y + math.sin(vulto.a) * V.vulto.dist
        SetEntityCoordsNoOffset(vulto.ped, x, y, (chao(x, y, pos.z) or pos.z) + 1.0, false, false, false)
        SetEntityHeading(vulto.ped, GetHeadingFromVector_2d(pos.x - x, pos.y - y))
    end
    if olhando(cam, dir, GetEntityCoords(vulto.ped)) then vulto.visto = vulto.visto + dt else vulto.visto = 0.0 end
    if vulto.visto >= V.olhar.tempo then   -- olhou direto: some e volta em outro lugar
        DeleteEntity(vulto.ped)
        vulto = { volta = t + V.vulto.volta * 1000 }
    end
end

-- ------------------------------------------------------------------ zumbis do Mortis: so ele ve, correm atras, somem em fumaca ao encostar
local function fumaca(p)
    if not HasNamedPtfxAssetLoaded('scr_rcbarry2') then RequestNamedPtfxAsset('scr_rcbarry2') return end
    UseParticleFxAssetNextCall('scr_rcbarry2')
    StartParticleFxNonLoopedAtCoord('scr_clown_appears', p.x, p.y, p.z, 0.0, 0.0, 0.0, 1.0, false, false, false)
end
local function tirarZumbis()
    for _, z in ipairs(zumbis) do if DoesEntityExist(z.ped) then DeleteEntity(z.ped) end end
    zumbis = {}
end
local function novoZumbi(ped)
    local Z, pos = V.zumbis, GetEntityCoords(ped)
    local a, d = math.rad(sorte(0.0, 360.0)), sorte(V.zumbis.perto, V.zumbis.longe)
    local x, y = pos.x + math.cos(a) * d, pos.y + math.sin(a) * d
    local z = chao(x, y, pos.z)
    if not z or math.abs(z - pos.z) > 4.0 then return end
    local hash = carregar(Z.ped)
    if not hash then return end
    local p = CreatePed(4, hash, x, y, z, GetHeadingFromVector_2d(pos.x - x, pos.y - y), false, false)
    SetModelAsNoLongerNeeded(hash)
    if p == 0 then return end
    SetEntityInvincible(p, true) SetBlockingOfNonTemporaryEvents(p, true) SetPedCanRagdoll(p, false) SetPedFleeAttributes(p, 0, false)
    SetPedRelationshipGroupHash(p, GetPedRelationshipGroupHash(ped))
    SetEntityNoCollisionEntity(p, ped, false)
    SetEntityAlpha(p, Z.alfa, false)
    RequestAnimSet('move_m@drunk@verydrunk')
    if HasAnimSetLoaded('move_m@drunk@verydrunk') then SetPedMovementClipset(p, 'move_m@drunk@verydrunk', 0.0) end
    zumbis[#zumbis + 1] = { ped = p, prox = 0 }
end
local function cuidarZumbis(meu, ped, t, quer)
    if quer == 0 and #zumbis == 0 then return end
    local pos = GetEntityCoords(ped)
    for i = #zumbis, 1, -1 do
        local z = zumbis[i]
        local zp = DoesEntityExist(z.ped) and GetEntityCoords(z.ped)
        local d = zp and #(zp - pos)
        if not zp or quer == 0 or d > V.zumbis.some then
            if zp then DeleteEntity(z.ped) end
            table.remove(zumbis, i)
        elseif d <= V.zumbis.toca then   -- encostou: fumaca, e outro nasce longe
            fumaca(zp)
            DeleteEntity(z.ped)
            table.remove(zumbis, i)
        elseif t >= z.prox then
            z.prox = t + 2000
            TaskGoToEntity(z.ped, ped, -1, 0.5, 2.0, 1073741824, 0)
        end
    end
    if #zumbis < quer and t >= (meu.zProx or 0) then
        meu.zProx = t + 2000
        novoZumbi(ped)
    end
end

-- ------------------------------------------------------------------ a viagem
local function limpar()
    if estado.cor then ClearTimecycleModifier() estado.cor = nil end
    if estado.treme then StopGameplayCamShaking(true) estado.treme = false end
    Drogas.Pose.andar('viagem', nil)
    for _, m in ipairs(mata) do if DoesEntityExist(m.obj) then DeleteEntity(m.obj) end end
    mata = {}
    tirarZumbis()
    tirarVulto()
    SendNUIMessage({ action = 'viagem', on = false })
end

local function viagem(meu)
    local antes = GetGameTimer()
    local prox = { tick = 0, mata = 0, olham = 0, nui = 0, cai = 0 }
    local nZ = meu.zumbis and math.random(V.zumbis.min, V.zumbis.max) or 0
    while eu == meu do
        Wait(0)
        local t = GetGameTimer()
        local dt = (t - antes) / 1000.0
        antes = t
        local s = (t - meu.t0) / 1000.0
        local fase, f = L.cogViagemFase({ ini = 0, dur = meu.dur }, s)
        if not fase then break end
        local ped = PlayerPedId()
        local mau = meu.mau and (fase == 'pico' or fase == 'descida')
        local caido = meu.caidoAte and t < meu.caidoAte

        -- cor: um filtro por vez; a forca sobe e desce em cada troca (zero na hora de trocar) e ainda respira
        local lista = V.cor[meu.var] or V.cor.lua
        local i = math.floor(s / V.troca) % #lista + 1
        local onda = math.sin((s % V.troca) / V.troca * math.pi)
        local nome, forca = lista[i], f * onda * (0.8 + 0.2 * math.sin(s * 0.9)) * V.forcaCor
        if mau then nome, forca = V.corMau, 0.55 + 0.30 * math.sin(s * 1.7) end
        if forca > 0.01 then
            if estado.cor ~= nome then SetTimecycleModifier(nome) estado.cor = nome end
            SetTimecycleModifierStrength(forca)
        elseif estado.cor then ClearTimecycleModifier() estado.cor = nil end

        -- camera: balanco no ritmo da forca
        local treme = (mau and 1.6 or 1.0) * f * V.camera
        if treme > 0.02 then
            if not estado.treme or not IsGameplayCamShaking() then ShakeGameplayCam('DRUNK_SHAKE', treme) estado.treme = true end
            SetGameplayCamShakeAmplitude(treme)
        elseif estado.treme then StopGameplayCamShaking(true) estado.treme = false end

        -- andar: embola no mau barato, mole na descida e um tempo depois do fim
        Drogas.Pose.andar('viagem', mau and 'move_m@drunk@moderatedrunk' or (fase == 'descida' or fase == 'mole') and 'move_m@drunk@slightlydrunk' or nil)

        -- caido de panico: no chao ate passar ou ate o calmante
        if caido and t >= prox.cai then
            prox.cai = t + 1000
            SetPedToRagdoll(ped, 1600, 1600, 0, false, false, false)
        end

        -- alucinacoes
        local cam, dir = GetGameplayCamCoord(), mira()
        if f > 0.5 and not mau and t >= prox.mata and #mata < V.mata.max and not IsPedInAnyVehicle(ped, false) then
            prox.mata = t + V.mata.cada * 1000
            nascer(ped, meu.var)
        end
        cuidarMata(t, dt, cam, dir, math.max(f, 0.3), V.luz[meu.var] or V.luz.lua)
        if (f > 0.6 or mau) and t >= prox.olham then
            prox.olham = t + V.olham.cada * 1000
            olham(ped, mau)
        end
        cuidarVulto(ped, t, dt, cam, dir, mau)
        local pico = meu.dur * V.fases.subida
        cuidarZumbis(meu, ped, t, (fase == 'pico' and s - pico >= V.zumbis.apos or fase == 'descida' and f > 0.4) and nZ or 0)

        -- o servidor confere o mau barato no pico
        if fase == 'pico' and t >= prox.tick then
            prox.tick = t + V.mau.cada * 1000
            local h = GetClockHours()
            TriggerServerEvent('d11_drogas:cogTick', GetInteriorFromEntity(ped) ~= 0 and 1 or 0, (h >= 21 or h < 5) and 1 or 0)
        end
        if t >= prox.nui then
            prox.nui = t + 250
            SendNUIMessage({ action = 'viagem', on = true, f = f, mau = mau or false, caido = caido and math.ceil((meu.caidoAte - t) / 1000) or 0 })
        end
    end
    if eu == meu then eu = nil end
    if not eu then limpar() end
end

RegisterNetEvent('d11_drogas:cogViagem', function(d)
    if type(d) ~= 'table' then
        eu = nil   -- o fio da viagem ve e limpa
        return limpar()
    end
    local t = GetGameTimer()
    local novo = eu == nil
    eu = eu or {}
    eu.var, eu.forma, eu.dur, eu.t0, eu.mau, eu.zumbis = d.var, d.forma, d.dur, t - math.floor(d.em * 1000), d.mau == true, d.zumbis == true
    eu.caidoAte = d.caido and d.caido > 0 and t + d.caido * 1000 or nil
    if novo then
        local meu = eu
        CreateThread(function() viagem(meu) end)
    end
end)

AddEventHandler('whip_core:player:died', function() eu = nil limpar() end)
AddEventHandler('whip_core:player:logout', function() eu = nil limpar() end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then eu = nil limpar() end end)
