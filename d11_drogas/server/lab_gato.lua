-- d11_drogas (servidor): usar a Bala Gato, dependencia e passar mal (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §7 e §25). O servidor guarda a
-- dependencia no banco (d11_drogas_vicio: nivel na hora do ultimo uso; o que caiu depois e conta), o efeito de agora na memoria, e manda
-- para o cliente de quem usou so o estagio e os sinais (client/lab_gato.lua). O numero nunca vai para a tela.
local W = exports.whip_core
local S, L, C = Drogas.S, Drogas.L, Drogas.Config
local K = C.Lab.gato

local quem = {}   -- [src] = { cid, nivel, ultimo, ef = { ini, dur, cor }, cai = hora de passar mal, caido = ate quando, chamado, visto }
S.gatoQuem = quem

local function ler(src)
    if not K.ligado then return nil end   -- Bala Gato desligada: ninguem sente falta
    local cid = W:GetCharId(src)
    if not cid then quem[src] = nil return nil end
    local v = quem[src]
    if v and v.cid == cid then return v end
    local r = (MySQL.query.await('SELECT `nivel`, `ultimo` FROM `d11_drogas_vicio` WHERE `char_id` = ?', { cid }) or {})[1]
    if W:GetCharId(src) ~= cid then return nil end   -- trocou de personagem enquanto lia
    if quem[src] and quem[src].cid == cid then return quem[src] end   -- outro fio leu antes
    v = { cid = cid, nivel = tonumber(r and r.nivel) or 0.0, ultimo = tonumber(r and r.ultimo) or 0 }
    quem[src] = v
    return v
end
local function guardar(v)
    MySQL.query.await('INSERT INTO `d11_drogas_vicio` (`char_id`, `nivel`, `ultimo`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `nivel` = VALUES(`nivel`), `ultimo` = VALUES(`ultimo`)',
        { v.cid, v.nivel, v.ultimo })
end

-- manda so quando muda alguma coisa que o cliente mostra
local function mandar(src, v, forca)
    local t = S.agora()
    local n = L.gatoNivel(v.nivel, v.ultimo, t)
    local est, falta = L.gatoEstagio(n), v.ef and 0 or L.gatoFalta(n, v.ultimo, t)
    local chave = ('%d %d %s %s'):format(est, falta, v.ef and v.ef.ini or '-', v.caido or '-')
    if chave == v.visto and not forca then return end
    v.visto = chave
    if not v.ef and falta == 0 and not v.caido then return TriggerClientEvent('d11_drogas:gato', src, false) end
    TriggerClientEvent('d11_drogas:gato', src, { est = est, falta = falta, em = v.ef and t - v.ef.ini or nil, dur = v.ef and v.ef.dur or nil,
        caido = v.caido and math.max(0, v.caido - t) or 0 })
end

local function fecharChamado(v, como)
    local id = v.chamado
    v.chamado = nil
    if id and GetResourceState('d11_ems_calls') == 'started' then pcall(function() exports.d11_ems_calls:CloseCall(id, como) end) end
end
local function cair(src, v)
    v.cai, v.caido = nil, S.agora() + K.mal.caido
    local pos = S.posDe(src)
    if pos and GetResourceState('d11_ems_calls') == 'started' then
        local ok, call = pcall(function()
            return exports.d11_ems_calls:CreateCall({ code = 'overdose', title = 'Overdose', priority = 1,
                description = _T('Pessoa caída depois de usar droga. Respira, mas não responde direito. O Calmante ajuda.'),
                coords = { x = pos.x, y = pos.y, z = pos.z }, callerCharId = v.cid, callerName = _T('Chamado automático'), patientCharId = v.cid })
        end)
        if ok and type(call) == 'table' then v.chamado = call.id end
    end
    mandar(src, v)
    S.notify(src, _T('Você passou mal e caiu. Passa sozinho em uns minutos, ou com ajuda.'), 'error', 8000)
end
local function levantar(src, v, como)
    v.caido = nil
    fecharChamado(v, como)
    mandar(src, v)
end

--- Usou um sache: m = metadata { cor, cont, lote }
function S.gatoUsou(src, m)
    local v, t = ler(src), S.agora()
    if not v then return false end
    local repetiu = v.ultimo > 0 and t - v.ultimo <= K.janela
    v.nivel = math.min(100.0, L.gatoNivel(v.nivel, v.ultimo, t) + L.gatoSobe(m.cont == true, repetiu))
    v.ultimo = t
    local est = L.gatoEstagio(v.nivel)
    v.ef = { ini = t, dur = L.gatoDura(m.cor, est), cor = m.cor }
    if not v.cai and S.rng() < L.gatoMal(est, m.cont == true) then v.cai = t + S.rng(K.mal.depois[1], K.mal.depois[2]) end
    W:AddStat(src, 'stress', K.estresse.usar, 'Bala Gato')
    mandar(src, v)
    if repetiu then S.notify(src, _T('Uma em cima da outra. O coração dispara.'), 'warning') end
    guardar(v)
    return true
end

--- De 5 em 5 s: efeito que acabou, quem vai passar mal, quem levanta, abstinencia que comecou
local minuto = 0
function S.gatoRelogio()
    local t = S.agora()
    local aperta = t - minuto >= 60
    if aperta then minuto = t end
    local lista = {}   -- copia: quem entra no meio (o banco e os chamados esperam) nao atrapalha a volta
    for src, v in pairs(quem) do lista[#lista + 1] = { src, v } end
    for _, par in ipairs(lista) do
        local src, v = par[1], par[2]
        if quem[src] ~= v then goto segue end
        if W:IsPlayerDead(src) then
            v.ef, v.cai = nil, nil
            if v.caido then v.caido = nil fecharChamado(v, 'acabou') end
            v.visto = nil   -- o cliente limpou tudo ao morrer: quando voltar, manda de novo
            goto segue
        else
            if v.ef and t >= v.ef.ini + v.ef.dur then v.ef = nil end
            if v.cai and t >= v.cai then cair(src, v)
            elseif v.caido and t >= v.caido then
                levantar(src, v, _T('passou sozinho'))
                S.notify(src, _T('Passou. Você consegue levantar.'), 'success')
            end
        end
        mandar(src, v)
        if aperta and not v.ef and L.gatoFalta(L.gatoNivel(v.nivel, v.ultimo, t), v.ultimo, t) >= 2 then W:AddStat(src, 'stress', K.estresse.falta, _T('abstinência')) end
        ::segue::
    end
end

--- Calmante do EMS (server/cog_viagem.lua): quem esta caido por causa da Bala Gato, o mais perto de src
function S.gatoCaido(src, alcance)
    local pos, melhor, d0 = S.posDe(src), nil, alcance
    for outro, v in pairs(quem) do
        local p = pos and v.caido and outro ~= src and S.posDe(outro)
        if p and #(p - pos) <= d0 then melhor, d0 = outro, #(p - pos) end
    end
    return melhor
end
function S.gatoAcudir(src)
    local v = quem[src]
    if not v or not v.caido then return false end
    levantar(src, v, 'calmante')
    S.notify(src, _T('O calmante fez efeito. Está passando.'), 'success')
    return true
end

local uso = { label = _T('Usando a Bala Gato...'), duration = 2500, anim = { dict = 'mp_suicide', clip = 'pill', flag = 49 }, disable = { car = true, combat = true },
    notWhile = { 'swimming', 'falling' }, reason = _T('usou Bala Gato'),
    canUse = function(src)
        if not K.ligado or W:IsPlayerDead(src) then return false, _T('Você não pode usar isso agora.') end
        if quem[src] and quem[src].caido then return false, _T('Você não consegue.') end
        return true
    end,
    onComplete = function(src, _, item) return S.gatoUsou(src, type(item) == 'table' and item.metadata or {}) end }

--- Teste (admin): dependencia de agora e ha quantas horas foi o ultimo uso
function S.gatoTeste(src, nivel, horas)
    local v = ler(src)
    if not v then return end
    v.ef, v.cai = nil, nil
    v.ultimo = S.agora() - math.floor(horas * 3600)
    v.nivel = nivel + horas * K.porHora
    guardar(v)
    mandar(src, v, true)
    S.notify(src, _T('Dependência em %d (%s), último uso há %s h.'):format(nivel, K.estagios[L.gatoEstagio(nivel)].nome, horas), 'success')
end
function S.gatoKit(src)   -- 5 saches de cada cor, um lote por cor
    for i, x in ipairs({ { 'choque', _T('Rosa vivo'), 90 }, { 'azul', _T('Azul claro'), 90 }, { 'neon', _T('Verde fluorescente'), 85 }, { 'roxo', _T('Lilás'), 70 }, { 'dourado', _T('Dourado'), 70 }, { 'claro', _T('Rosa claro'), 50 }, { 'sujo', _T('Rosa sujo'), 20 } }) do
        W:AddItem(src, 'd11_drogas_sache', 5, { lote = 'GT-TST' .. i, q = x[3], cor = x[1], corNome = x[2] }, 'drogaskit (teste)')
    end
    S.notify(src, _T('Balas de teste entregues (se couberem no bolso).'), 'success')
end
RegisterCommand('drogasvicio', function(src, args)
    if src == 0 or not IsPlayerAceAllowed(src, C.Admin) then return end
    if not K.ligado then return S.notify(src, _T('Essa droga está desligada em shared/config.lua (C.Drogas).'), 'error') end
    local n = tonumber(args[1])
    if not n then return S.notify(src, _T('Use: /drogasvicio 0 a 100, e quantas horas sem usar. Ex.: /drogasvicio 60 4'), 'error') end
    S.gatoTeste(src, math.max(0, math.min(100, math.floor(n))), math.max(0, math.min(48, tonumber(args[2]) or 0)))
end, false)

local rodando = false
Whip.register(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_vicio` (`char_id` INT NOT NULL PRIMARY KEY, `nivel` FLOAT NOT NULL DEFAULT 0, `ultimo` INT UNSIGNED NOT NULL DEFAULT 0)]])
    Whip.core:RegisterUseHandler('d11_drogas_sache', uso)
    Whip.core:SecureEvent('d11_drogas:gatoEu', { rateLimit = 5000 }, function(src) local v = ler(src) if v then mandar(src, v, true) end end)   -- o cliente acabou de ligar
    if rodando then return end
    rodando = true
    CreateThread(function()
        for _, p in ipairs(GetPlayers()) do pcall(ler, tonumber(p)) end   -- resource reiniciado com gente dentro
        while true do
            Wait(5000)
            local ok, err = pcall(S.gatoRelogio)
            if not ok then print('[d11_drogas] gato: ' .. tostring(err)) end
        end
    end)
end)

local function sair(src)
    local v = quem[src]
    if v then fecharChamado(v, 'acabou') quem[src] = nil end
end
AddEventHandler('whip_core:player:loaded', function(e) if GetInvokingResource() == 'whip_core' and type(e) == 'table' and e.source then ler(e.source) end end)
AddEventHandler('whip_core:player:logout', function(e) if type(e) == 'table' and e.source then sair(e.source) TriggerClientEvent('d11_drogas:gato', e.source, false) end end)
AddEventHandler('playerDropped', function() sair(source) end)
AddEventHandler('onResourceStop', function(r) if r == GetCurrentResourceName() then for _, v in pairs(quem) do fecharChamado(v, 'acabou') end end end)
