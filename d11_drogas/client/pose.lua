-- d11_drogas (cliente): o que o corpo do jogador faz enquanto ele mexe numa estacao, igual para todas elas.
-- A animacao do proprio jogador o jogo ja manda para os outros; por isso ela fica em laco e volta sozinha se algo a tirar.
-- Carrega antes do main.lua. Tabela, e nao locals: o main.lua esta perto do limite de 200.
local W = exports.whip_core
local Pose = { eu = nil }
Drogas.Pose = Pose

-- Em pe ou agachado conforme a altura do que se mexe (chao = as coisas estao no chao).
Pose.MEXER = { pe = { 'mini@repair', 'fixing_a_ped' }, chao = { 'amb@world_human_gardener_plant@male@base', 'base' } }

local visto, veEm
--- Caido, algemado (ou outro bloqueio total das maos), escoltado, carregado, derrubado ou dentro de um carro: nao mexe em nada.
--- As telas chamam isto a cada quadro; a conta mesmo e feita a cada 100 ms.
function Pose.impedido()
    local t = GetGameTimer()
    if veEm and t - veEm < 100 then return visto end
    veEm = t
    local ped, st = PlayerPedId(), LocalPlayer.state
    visto = IsEntityDead(ped) or st.whipDead == true or IsPedRagdoll(ped) or IsPedInAnyVehicle(ped, false) or IsPedSwimming(ped)
        or st.whipEscorted == true or (tonumber(st.d11Carried) or 0) > 0 or W:AreHandsBlocked() == true
    return visto
end
--- Para abrir uma tela: avisa e devolve false se nao der agora.
function Pose.livre()
    veEm = nil
    if not Pose.impedido() then return true end
    W:Notify(_T('Agora não: suas mãos precisam estar livres.'), 'error')
    return false
end

--- Instancia (garagem, guarda-volumes): o mundo de la nao e o da rua, onde ficam as plantas e as maquinas.
function Pose.instancia() return math.tointeger(tonumber(LocalPlayer.state.d11Bucket) or 0) or 0 end

-- Tira a animacao daqui. Algemado ou caido quem manda no corpo e outro script: so solta a nossa, sem limpar a dele.
function Pose.limpar(a)
    veEm = nil
    local ped = PlayerPedId()
    if a then StopAnimTask(ped, a[1], a[2], 2.0) end
    if not Pose.impedido() then ClearPedTasks(ped) end
end

--- Vira para `c` (vector3; nil = nao vira) e toca em laco. par = { dict, clip } ou { pe = ..., chao = ... }. Devolve a pose, para Pose.parar.
function Pose.comecar(c, par, flag)
    local eu, ped = {}, PlayerPedId()
    Pose.eu = eu
    if c then TaskTurnPedToFaceCoord(ped, c.x, c.y, c.z, 700) end
    CreateThread(function()
        if c then Wait(700) end
        while Pose.eu == eu do
            ped = PlayerPedId()
            if not eu.a then eu.a = par.pe and (c and GetEntityCoords(ped).z - c.z > 0.6 and par.chao or par.pe) or par end
            local a = eu.a
            if not Pose.impedido() and not IsEntityPlayingAnim(ped, a[1], a[2], 3) then
                RequestAnimDict(a[1])
                local ate = GetGameTimer() + 3000
                while Pose.eu == eu and not HasAnimDictLoaded(a[1]) and GetGameTimer() < ate do Wait(0) end
                if Pose.eu ~= eu then break end
                if HasAnimDictLoaded(a[1]) and not Pose.impedido() then
                    TaskPlayAnim(ped, a[1], a[2], 4.0, 4.0, -1, flag or 1, 0, false, false, false)
                end
            end
            Wait(800)
        end
        if eu.a then RemoveAnimDict(eu.a[1]) end
    end)
    return eu
end
--- Para a pose `eu` (nil = a que estiver tocando). Se outra ja comecou, nao mexe nela.
function Pose.parar(eu)
    eu = eu or Pose.eu
    if not eu or Pose.eu ~= eu then return end
    Pose.eu = nil
    Pose.limpar(eu.a)
end

--- Fim da tela: para a pose dela, ou so solta o corpo se ela nem chegou a comecar.
function Pose.fim(eu) if eu then Pose.parar(eu) else Pose.limpar() end end

-- O jeito de andar (mole, bebado) que a viagem, a Bala Gato e o vapor do lab pedem. So um vale por vez, nesta ordem; quando ele
-- larga, volta o do proximo, ou o normal. Assim ninguem apaga o do outro nem deixa o dele preso.
local ORDEM, pedidos, posto = { 'viagem', 'gato', 'vapor' }, {}, nil
--- quem = um de ORDEM; set = clipset, ou nil para largar. Pode chamar a cada quadro (o clipset pode demorar a carregar).
function Pose.andar(quem, set)
    pedidos[quem] = set
    local quer
    for _, q in ipairs(ORDEM) do quer = quer or pedidos[q] end
    if quer == posto then return end
    if not quer then posto = nil return ResetPedMovementClipset(PlayerPedId(), 1.0) end
    RequestAnimSet(quer)
    if not HasAnimSetLoaded(quer) then return end
    SetPedMovementClipset(PlayerPedId(), quer, 1.0)
    posto = quer
end

-- Aparar o galho seco com a tesoura: os testes de habilidade nao tem animacao propria; o servidor diz quando comeca e acaba.
local aparando
RegisterNetEvent('d11_drogas:aparar', function(on)
    if aparando then Pose.parar(aparando) aparando = nil end
    if on == true then aparando = Pose.comecar(nil, { 'anim@amb@business@weed@weed_sorting_seated@', 'sorter_right_sort_v3_sorter02' }, 49) end
end)

AddEventHandler('onResourceStop', function(name) if name == GetCurrentResourceName() then Pose.parar() end end)
