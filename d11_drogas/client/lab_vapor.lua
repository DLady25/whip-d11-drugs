-- d11_drogas (cliente): respirar o vapor do lab sem mascara (D11, 2026-12-23; spec docs/SPEC-DROGAS-NIVEL2-LAB.md §24).
-- O servidor diz de onde o vapor sai e quanto (GlobalState.d11DrogasCheiro: v = 1 fraco, 2 forte; g = quanto sobra depois do exaustor e do
-- Calmante). Com o duto, ele sai na ponta: quem passa mal e quem esta la. Aqui a "dose" 0..100 de quem esta perto sobe, e fora dali desce:
-- tosse, depois tontura, depois perde vida ate um piso (nunca mata). Qualquer mascara de rosto protege, como na nuvem do d11_borrifador.
local W = exports.whip_core
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose
local K = C.Lab
local Q = K.vapor
local Lab = DrogasLab

local dose, prox, avisou = 0.0, { tosse = 0, vida = 0 }, 0
local nosso = { cor = false }   -- so desfaz o que este arquivo pos (o andar: Pose.andar)

local function protegido(ped)
    if IsPedInAnyVehicle(ped, false) then return true end
    local m = GetEntityModel(ped)
    return (m == joaat('mp_m_freemode_01') or m == joaat('mp_f_freemode_01')) and GetPedDrawableVariation(ped, Q.mascara) > 0
end
local function livre(a, b)   -- sem parede no meio (1 = mapa e interiores)
    local _, bateu = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, 1, 0, 7))
    return not (bateu == 1 or bateu == true)
end
local function respira(ped)   -- dose por segundo agora
    local pos, d = GetEntityCoords(ped), 0.0
    for _, f in pairs(Lab.cheiro()) do
        if f.v then
            local de = vector3(f.x, f.y, f.z + 0.25)
            local q = L.labRespira(#(pos - de), f.r, f.v, f.g)
            if q > d and q >= Q.leve and livre(de, pos + vector3(0.0, 0.0, 0.6)) then d = q end
        end
    end
    return d
end

local function ocupada() return Drogas.cliViagem() or Drogas.cliGato() end   -- a viagem do cogumelo ou a Bala Gato estao na tela
local function limpar()
    local viagem = ocupada()   -- usam o mesmo filtro e a mesma camera: nao apaga o dela
    if nosso.cor and not viagem then ClearTimecycleModifier() StopGameplayCamShaking(true) end
    Pose.andar('vapor', nil)
    nosso.cor = false
end
local function mostrar()
    if ocupada() then return limpar() end
    local f = L.labTontura(dose)
    if f <= 0 then return nosso.cor and limpar() end
    SetTimecycleModifier(Q.cor)
    SetTimecycleModifierStrength(f * Q.forca)
    if not nosso.cor or not IsGameplayCamShaking() then ShakeGameplayCam('DRUNK_SHAKE', f * Q.camera) end
    SetGameplayCamShakeAmplitude(f * Q.camera)
    nosso.cor = true
    Pose.andar('vapor', Q.andar)
end
local function tossir(ped)
    PlayPain(ped, 33, 0)
    if Lab.camCena then ShakeCam(Lab.camCena, 'SMALL_EXPLOSION_SHAKE', 0.03) end
    if not Lab.eu and not IsPedRagdoll(ped) and not IsPedSwimming(ped) and not IsPlayerFreeAiming(PlayerId()) then CreateThread(function() Lab.anim(K.anim.tosse, 48) end) end
end

function Lab.vaporPasso(dt)   -- devolve a dose (testes)
    local ped, t = PlayerPedId(), GetGameTimer()
    if IsEntityDead(ped) then dose = 0.0 limpar() return dose end
    local q = next(Lab.cheiro()) and Pose.instancia() == 0 and not protegido(ped) and respira(ped) or 0.0
    if q <= 0 and dose <= 0 then return dose end
    dose = q > 0 and math.min(100.0, dose + q * dt) or math.max(0.0, dose - Q.sai * dt)
    if q > 0 and dose >= Q.tosse and avisou < 1 then
        avisou = 1
        W:Notify(_T('O vapor queima a garganta. Saia de perto ou ponha uma máscara.'), 'warning')
    elseif q > 0 and dose >= Q.mal and avisou < 2 then
        avisou = 2
        W:Notify(_T('Você está passando mal com o vapor. Saia daí!'), 'error')
    end
    if dose <= 0 then avisou = 0 end
    if dose >= Q.tosse and t >= prox.tosse then
        prox.tosse = t + math.floor((Q.cada[1] + (Q.cada[2] - Q.cada[1]) * dose / 100) * 1000)
        tossir(ped)
    end
    if q > 0 and dose >= Q.mal and t >= prox.vida then
        prox.vida = t + Q.vida.cada * 1000
        local hp, piso = GetEntityHealth(ped), 100 + (GetEntityMaxHealth(ped) - 100) * Q.vida.piso
        if hp - Q.vida.tira >= piso then SetEntityHealth(ped, hp - Q.vida.tira) end
    end
    mostrar()
    return dose
end
CreateThread(function()
    while true do
        local ok, err = pcall(Lab.vaporPasso, 0.5)
        if not ok then print('[d11_drogas] vapor: ' .. tostring(err)) end
        Wait(500)
    end
end)
local function zerar() dose, avisou = 0.0, 0 limpar() end
AddEventHandler('whip_core:player:died', zerar)
AddEventHandler('whip_core:player:logout', zerar)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then zerar() end end)
