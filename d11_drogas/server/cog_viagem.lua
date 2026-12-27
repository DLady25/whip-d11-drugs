-- d11_drogas (servidor): cogumelos, FATIA 5 (spec docs/SPEC-DROGAS-COGUMELOS.md §14 e §16): USAR os produtos e a VIAGEM.
-- Comer o seco ou o pacote, tomar a capsula, comer o doce: o servidor guarda a viagem (variedade, forma, nota, quando comeca e
-- quanto dura), manda para o cliente de quem usou (client/cog_viagem.lua, que faz a tela e as alucinacoes so para ele) e decide
-- o MAU BARATO: a cada conferida do pico rola a chance (L.cogMauChance: nota, forma, variedade, dose em cima, sozinho, escuro,
-- dentro de casa). No mau barato pode CAIR: fica no chao K.viagem.mau.caido s e abre um chamado no d11_ems_calls. Sai com outro
-- jogador perto, com o CALMANTE (item) ou esperando. Nunca mata, nao tira item, nao leva ao hospital.
local W = exports.whip_core
local S, L, C = Drogas.S, Drogas.L, Drogas.Config
local K = C.Cog
local V = K.viagem

local viajando = {}   -- [src] = viagem (L.cogViagemNova) + { cid, lote, conf = ultima conferida, chamado = id no EMS }
S.cogViajando = viajando

local function mandar(src)
    local v = viajando[src]
    if not v then return TriggerClientEvent('d11_drogas:cogViagem', src, false) end
    local t = S.agora()
    TriggerClientEvent('d11_drogas:cogViagem', src, { var = v.var, forma = v.forma, em = t - v.ini, dur = v.dur, mau = v.mau == true,
        caido = v.caido and math.max(0, v.caido - t) or 0, zumbis = K.variedades[v.var].zumbis == true })
end

local function fecharChamado(v, como)
    if not v.chamado then return end
    local id = v.chamado
    v.chamado = nil
    if GetResourceState('d11_ems_calls') ~= 'started' then return end
    pcall(function() exports.d11_ems_calls:CloseCall(id, como) end)
end

local function acabar(src, avisa)
    local v = viajando[src]
    if not v then return end
    fecharChamado(v, 'acabou')
    viajando[src] = nil
    if avisa then mandar(src) end
end

--- Comeca (ou recomeca, com uma dose em cima da outra) a viagem de quem usou.
function S.cogViagemComeca(src, tipo, var, q, lote)
    local t = S.agora()
    local nova = L.cogViagemNova(tipo, var, q, t)
    if not nova then return false end
    local v = viajando[src]
    local fase = v and L.cogViagemFase(v, t)
    if fase and fase ~= 'mole' then   -- ja estava viajando (ou esperando o doce subir): pesa
        nova.doses, nova.mau, nova.caido, nova.chamado, nova.conf = v.doses + 1, v.mau, v.caido, v.chamado, v.conf
    elseif v then fecharChamado(v, 'acabou') end
    nova.lote, nova.cid = lote, W:GetCharId(src)
    viajando[src] = nova
    mandar(src)
    if nova.doses > 1 then S.notify(src, _T('Uma dose em cima da outra. Vai pesar.'), 'warning')
    elseif tipo == 'comestivel' then S.notify(src, _T('Demora uns minutos para subir. Não coma outro.'), 'info')
    else S.notify(src, _T('Agora é esperar subir.'), 'info') end
    return true
end

--- Tem outro jogador vivo a ate K.viagem.mau.perto m?
function S.cogAlguemPerto(src)
    local pos = S.posDe(src)
    if not pos then return false end
    for _, o in ipairs(GetPlayers()) do
        local outro = tonumber(o)
        if outro ~= src and not W:IsPlayerDead(outro) then
            local p = S.posDe(outro)
            if p and #(p - pos) <= V.mau.perto then return true end
        end
    end
    return false
end

local function cair(src, v)
    v.caido = S.agora() + V.mau.caido
    local pos = S.posDe(src)
    if pos and GetResourceState('d11_ems_calls') == 'started' then
        local ok, call = pcall(function()
            return exports.d11_ems_calls:CreateCall({ code = 'surto', title = _T('Surto por alucinógeno'), priority = 2,
                description = _T('Pessoa em pânico, caída no chão. Não está ferida: precisa de calma e de um calmante.'),
                coords = { x = pos.x, y = pos.y, z = pos.z }, callerCharId = v.cid, callerName = _T('Chamado automático'), patientCharId = v.cid })
        end)
        if ok and type(call) == 'table' then v.chamado = call.id end
    end
    mandar(src)
    S.notify(src, _T('Você entrou em pânico e caiu. Passa sozinho em uns minutos, ou com um calmante.'), 'error', 8000)
end

--- Conferida do pico, pedida pelo cliente de quem usou a cada K.viagem.mau.cada s (ele diz se esta dentro de casa e se e noite).
function S.cogViagemTick(src, dentro, escuro)
    local v, t = viajando[src], S.agora()
    if not v or v.caido or L.cogViagemFase(v, t) ~= 'pico' then return end
    if t - (v.conf or 0) < V.mau.cada - 5 then return end
    v.conf = t
    local sozinho = not S.cogAlguemPerto(src)
    if v.mau then
        if not sozinho and S.rng() < V.mau.passa then
            v.mau = nil
            mandar(src)
            S.notify(src, _T('Ter alguém por perto ajudou. Está passando.'), 'success')
        elseif S.rng() < V.mau.cair then cair(src, v) end
    elseif S.rng() < L.cogMauChance(v, { sozinho = sozinho, dentro = dentro, escuro = escuro }) then
        v.mau = true
        mandar(src)
    end
end

--- De 5 em 5 s: quem morreu ou cuja viagem acabou sai da lista; quem estava caido e o tempo passou, levanta.
function S.cogViagemRelogio()
    local t = S.agora()
    for src, v in pairs(viajando) do
        if W:IsPlayerDead(src) then acabar(src, true)
        elseif not L.cogViagemFase(v, t) then acabar(src, false)
        elseif v.caido and t >= v.caido then
            v.caido, v.mau, v.calmo = nil, nil, true
            fecharChamado(v, _T('passou sozinho'))
            mandar(src)
            S.notify(src, _T('Passou. Você consegue levantar.'), 'success')
        end
    end
end

-- ------------------------------------------------------------------ usar
local COMER = { label = _T('Comendo...'), duration = 4000, anim = { dict = 'mp_player_inteat@burger', clip = 'mp_player_int_eat_burger', flag = 49 } }
local USO = { seco = COMER, pacote1 = COMER, pacote35 = COMER, comestivel = COMER,
    capsula = { label = _T('Tomando a cápsula...'), duration = 2500, anim = { dict = 'mp_suicide', clip = 'pill', flag = 49 } } }

local function usar(tipo, var)
    local u = USO[tipo]
    return { label = u.label, duration = u.duration, anim = u.anim, disable = { car = true, combat = true }, notWhile = { 'swimming', 'falling' }, reason = _T('usou cogumelo'),
        canUse = function(src)
            if not K.ligado or W:IsPlayerDead(src) then return false, _T('Você não pode usar isso agora.') end
            if viajando[src] and viajando[src].caido then return false, _T('Você não consegue.') end
            return true
        end,
        onComplete = function(src, _, item)
            local m = type(item) == 'table' and item.metadata or {}
            return S.cogViagemComeca(src, tipo, var, tonumber(m.q) or 50, m.lote)
        end }
end

-- Saquinho de Balas de Lua: abre e devolve as capsulas, com a nota e o lote.
local function abrirSaquinho(var)
    return { label = _T('Abrindo o saquinho...'), duration = 1500, disable = { combat = true }, reason = _T('abriu o saquinho'),
        onComplete = function(src, _, item)
            local m = type(item) == 'table' and item.metadata or {}
            if not W:AddItem(src, Drogas.cogItem('capsula', var), K.rende.saquinho, L.cogMeta(var, tostring(m.lote or '?'), tonumber(m.q) or 0), _T('abriu o saquinho')) then return false, _T('Sem espaço no inventário.') end
            return true
        end }
end

-- Calmante: em quem esta surtando ao lado (o mais perto); sem ninguem, em quem usou.
local function alvoCalmante(src)
    local pos, melhor, d0 = S.posDe(src), nil, V.calmante.alcance
    if pos then
        for outro, v in pairs(viajando) do
            local p = outro ~= src and (v.mau or v.caido) and S.posDe(outro)
            if p and #(p - pos) <= d0 then melhor, d0 = outro, #(p - pos) end
        end
    end
    return melhor or (S.gatoCaido and S.gatoCaido(src, V.calmante.alcance)) or (viajando[src] and src) or nil   -- gatoCaido: Bala Gato (server/lab_gato.lua)
end
local calmante = { label = _T('Aplicando o calmante...'), duration = 3000, anim = USO.capsula.anim, disable = { car = true, combat = true }, reason = 'calmante',
    canUse = function(src)
        if W:IsPlayerDead(src) then return false, _T('Você não pode usar isso agora.') end
        if not alvoCalmante(src) then return false, _T('Ninguém aqui precisa de calmante.') end
        return true
    end,
    onComplete = function(src)
        local alvo = alvoCalmante(src)
        if alvo and alvo ~= src and S.gatoAcudir and S.gatoAcudir(alvo) then S.notify(src, _T('Calmante aplicado.'), 'success') return true end
        local v = alvo and viajando[alvo]
        if not v then return false, _T('Ninguém aqui precisa de calmante.') end
        L.cogViagemCalmante(v, S.agora())
        fecharChamado(v, 'calmante')
        mandar(alvo)
        S.notify(alvo, _T('O calmante fez efeito. Está passando.'), 'success')
        if alvo ~= src then S.notify(src, _T('Calmante aplicado.'), 'success') end
        return true
    end }

local rodando = false
Whip.register(function()
    for tipo in pairs(USO) do
        for _, var in ipairs(tipo ~= 'comestivel' and K.ordem or K.doce and K.ordem or {}) do Whip.core:RegisterUseHandler(Drogas.cogItem(tipo, var), usar(tipo, var)) end
    end
    for _, var in ipairs(K.ordem) do Whip.core:RegisterUseHandler(Drogas.cogItem('pacotecap', var), abrirSaquinho(var)) end
    Whip.core:RegisterUseHandler('d11_drogas_cog_calmante', calmante)
    Whip.core:SecureEvent('d11_drogas:cogTick', { rateLimit = 5000, params = { { 'dentro', 'int', 0, 1 }, { 'escuro', 'int', 0, 1 } } },
        function(src, _, dentro, escuro) S.cogViagemTick(src, dentro == 1, escuro == 1) end)
    if rodando then return end
    rodando = true
    CreateThread(function()
        while true do
            Wait(5000)
            local ok, err = pcall(S.cogViagemRelogio)
            if not ok then print('[d11_drogas] cog viagem: ' .. tostring(err)) end
        end
    end)
end)

AddEventHandler('playerDropped', function() acabar(source, false) end)
AddEventHandler('whip_core:player:died', function(e) if type(e) == 'table' and e.source then acabar(e.source, true) end end)
AddEventHandler('whip_core:player:logout', function(e) if type(e) == 'table' and e.source then acabar(e.source, true) end end)
AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for _, v in pairs(viajando) do fecharChamado(v, 'acabou') end
end)
