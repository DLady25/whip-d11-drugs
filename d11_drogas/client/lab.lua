-- d11_drogas (cliente): lab da Bala Gato (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §5.9 e §13). Prompts das 4 estacoes, as pecas
-- que aparecem e mudam (po na balanca, cor do liquido, botoes, placa) e os minigames. Quem conta e o servidor
-- (server/lab.lua); aqui so joga e mostra. client/main.lua chama DrogasLab.opcoes (prompt) e DrogasLab.pecas (cada volta do desenho).
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose
local K = C.Lab
local P = K.pecas

DrogasLab = { est = {}, eu = nil }   -- est[id] = o que o servidor diz (GlobalState.d11DrogasLab); eu = { id, jogo, gota, ... }
local Lab = DrogasLab

local function carregar(model)
    local h = joaat(model)
    if not IsModelInCdimage(h) then return nil end
    RequestModel(h)
    local ate = GetGameTimer() + 5000
    while not HasModelLoaded(h) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(h) and h or nil
end

-- Uma peca presa ao equipamento, no ponto `off` dele (cabecalho do lab.py), com giro proprio (pitch, roll, yaw extra).
-- Fica em e.pecas[nome] = { obj, m }, como as do main.lua: o tirarEquip apaga tudo junto.
local function peca(e, nome, model, off, rot)
    e.pecas = e.pecas or {}
    local p = e.pecas[nome]
    if p and (p.m ~= model or not DoesEntityExist(p.obj)) then
        if DoesEntityExist(p.obj) then DeleteEntity(p.obj) end
        e.pecas[nome], p = nil, nil
    end
    if not model or not e.obj or not DoesEntityExist(e.obj) then return nil end
    if not p then
        if e.carregando and e.carregando[nome] then return nil end
        e.carregando = e.carregando or {}
        e.carregando[nome] = true
        local h = carregar(model)
        e.carregando[nome] = nil
        if not h or not DoesEntityExist(e.obj) or (e.pecas[nome] and e.pecas[nome].m == model) then return nil end
        local c = GetOffsetFromEntityInWorldCoords(e.obj, off[1], off[2], off[3])
        local o = CreateObjectNoOffset(h, c.x, c.y, c.z, false, false, false)
        SetModelAsNoLongerNeeded(h)
        SetEntityCollision(o, false, false)
        FreezeEntityPosition(o, true)
        local int = GetInteriorFromEntity(e.obj)   -- prop de script em MLO nasce "na rua": mesma sala do equipamento
        if int ~= 0 then ForceRoomForEntity(o, int, GetRoomKeyFromEntity(e.obj)) end
        p = { obj = o, m = model, off = { off[1], off[2], off[3] } }   -- copia: quem chama pode mexer na mesma tabela
        e.pecas[nome] = p
    end
    if p.off[1] ~= off[1] or p.off[2] ~= off[2] or p.off[3] ~= off[3] then   -- mudou de lugar (frasco levantando)
        local c = GetOffsetFromEntityInWorldCoords(e.obj, off[1], off[2], off[3])
        SetEntityCoordsNoOffset(p.obj, c.x, c.y, c.z, false, false, false)
        p.off = { off[1], off[2], off[3] }
    end
    local r = rot or { 0.0, 0.0, 0.0 }
    SetEntityRotation(p.obj, r[1] + 0.0, r[2] + 0.0, (e.h or 0.0) + r[3], 2, false)
    return p.obj
end
Lab.peca = peca   -- client/lab_destila.lua: a mangueira do vapor anda a cada quadro
local function lab(nome) return 'd11_drogas_lab_' .. nome end

-- ------------------------------------------------------------------ pecas de cada estacao (a cada volta do desenho)
function Lab.pecas(id, e, d)
    local v = Lab.est[tonumber(id)]
    e.k, e.d = d.k, d   -- forma: { f = s que faltam, c = cor da placa pronta }
    local X = C.Equip[d.t]
    local cena = Lab.cena(id)   -- eu com as maos aqui (client/lab_quimica.lua): as pecas da cena seguem o cursor
    if cena then Lab.pecasCena(e, peca) elseif e.daCena then Lab.limparCena(e, peca) end
    if d.t == 'lab_balanca' then
        peca(e, 'visor', X.visor, { 0.0, 0.0, 0.0 })
        local p = v and v.n == 'pesar' and (v.p or 0) or nil
        local ad = not cena and v and v.n == 'aditivo' and v.ad or nil   -- outro pingando: suporte, conta-gotas e os frascos dele
        if ad then p = 4 end
        peca(e, 'barquinha', p and lab('barquinha') or nil, P.prato)
        peca(e, 'po', p and p > 0 and lab('po' .. math.min(4, p)) or nil, P.prato)
        peca(e, 'adSup', ad and lab('ad_suporte') or nil, K.pecasQ.sup)
        peca(e, 'adCg', ad and lab('contagotas') or nil, K.pecasQ.cg)
        local tem = {}
        for _, a in ipairs(ad or {}) do tem[a] = true end
        for _, a in ipairs(K.aditivos) do peca(e, 'ad_' .. a, tem[a] and lab('ad_' .. a) or nil, K.pecasQ[a]) end
    elseif d.t == 'lab_kit' then
        local Q, mex = K.pecasQ, v and v.n == 'misturar'   -- outro mexendo: medidor em pe, bastao no bequer
        peca(e, 'funil', lab('funil'), Q.funil)
        peca(e, 'espatula', lab('espatula'), Q.espatula)
        peca(e, 'cg', lab('contagotas'), Q.cgDeitado, Q.deita)
        local pos = e.k and e.k.pos or {}   -- o que o jogador tirou da maleta e pos na mesa
        local bq, md = pos.bequer, pos.medidor
        peca(e, 'bequer', not cena and lab('bequer') or nil, bq or Q.bequer)
        peca(e, 'bastao', not cena and mex and bq and lab('bastao') or nil, bq or Q.bequer)
        peca(e, 'medidor', not cena and lab('proveta') or nil, md or Q.medidorDeitado, not md and Q.deita or nil)
    elseif d.t == 'lab_chapa' then
        Lab.pecasDestila(id, e, v, peca)   -- client/lab_destila.lua
    elseif d.t == 'lab_exaustor' then
        Lab.pecasExaustor(e, d, peca)
    elseif d.t == 'lab_forma' then
        local f = e.k
        local quebrada = Lab.pecasForma(id, e, f, peca)   -- client/lab_forma.lua: pedacos, cristais e saches
        peca(e, 'calda', not quebrada and f and (f.c and lab('forma_placa_' .. f.c) or not f.rgb and lab('forma_calda')) or nil, { 0.0, 0.0, 0.0 })
    end
end

-- O desenho do main.lua passa a cada 1 s; a estacao em uso (bastao girando, po, cor) anda a cada quadro aqui.
CreateThread(function()
    while true do
        local algum = false
        local quais = {}
        for id, x in pairs(Lab.est) do quais[id] = true if x.forma then quais[x.forma] = true end end
        for id in pairs(quais) do
            local e = Lab.equips()[tostring(id)]
            if e and e.d and e.obj and DoesEntityExist(e.obj) then
                algum = true
                local ok, err = pcall(Lab.pecas, tostring(id), e, e.d)
                if not ok then print('[d11_drogas] lab pecas: ' .. tostring(err)) end
            end
        end
        Wait(algum and 0 or 500)
    end
end)

-- ------------------------------------------------------------------ prompts (chamado pelo promptEquip do main.lua)
local function mandar(id, acao) TriggerServerEvent('d11_drogas:lab', tonumber(id), acao) end
function Lab.opcoes(id, tipo, equipDe)
    local function livre() local v = Lab.est[tonumber(id)] return not (v and v.s) and Lab.eu == nil end
    if tipo == 'lab_balanca' then
        return { { id = 'pesar', label = _T('Pesar'), icon = 'hands', holdMs = 0, canInteract = livre, onSelect = function() mandar(id, 'pesar') end },
            { id = 'aditivar', label = _T('Pingar aditivos'), icon = 'hands', holdMs = 0, canInteract = livre, onSelect = function() mandar(id, 'aditivar') end } }
    elseif tipo == 'lab_kit' then
        return { { id = 'misturar', label = _T('Preparar a mistura'), icon = 'hands', holdMs = 0, canInteract = livre, onSelect = function() mandar(id, 'misturar') end } }
    elseif tipo == 'lab_chapa' then
        return Lab.opcoesDestila(id, equipDe, livre, mandar)
    end
    if tipo == 'lab_exaustor' then return Lab.opcoesExaustor(id, equipDe) end
    local function forma() local e = equipDe() return e and e.k end
    return {
        { id = 'despejar', label = _T('Despejar o destilado'), icon = 'hands', holdMs = 0, canInteract = function() return livre() and not forma() end, onSelect = function() mandar(id, 'despejar') end },
        { id = 'ver', label = _T('Ver quanto falta'), icon = 'search', holdMs = 0, canInteract = function() local f = forma() return f ~= nil and not f.c end, onSelect = function() mandar(id, 'ver') end },
        { id = 'quebrar', label = _T('Quebrar a placa'), icon = 'hands', holdMs = 0, canInteract = function() local f = forma() return livre() and f ~= nil and f.c ~= nil and not f.r end, onSelect = function() mandar(id, 'quebrar') end },
        { id = 'embalar', label = _T('Embalar os cristais'), icon = 'hands', holdMs = 0, canInteract = function() local f = forma() return livre() and f ~= nil and f.r ~= nil end, onSelect = function() mandar(id, 'embalar') end },
        { id = 'mover', label = _T('Mudar de lugar'), icon = 'object', holdMs = 0, canInteract = function() return livre() and forma() ~= nil end, onSelect = function() mandar(id, 'mover') end },
        { id = 'pegar', label = _T('Pegar os cristais'), icon = 'hands', holdMs = 0, canInteract = function() local f = forma() return livre() and f ~= nil and f.r ~= nil end, onSelect = function() mandar(id, 'pegar') end },
    }
end

-- ------------------------------------------------------------------ jogar (o servidor pede; o resultado volta para ele)
local function anim(par, flag)
    local ped = PlayerPedId()
    RequestAnimDict(par[1])
    local ate = GetGameTimer() + 3000
    while not HasAnimDictLoaded(par[1]) and GetGameTimer() < ate do Wait(0) end
    if HasAnimDictLoaded(par[1]) then TaskPlayAnim(ped, par[1], par[2], 4.0, -4.0, -1, flag or 1, 0.0, false, false, false) end
end
function Lab.equips() return Drogas.cliEquips() end
--- Comecou uma etapa (Lab.eu ja posto): vira para a estacao e fica na animacao ate Lab.soltar. Caiu, foi algemado ou agarrado:
--- pede para o servidor encerrar, e a tela fecha no labFim, como em qualquer outro fim.
function Lab.mexer(e, par)
    local eu = Lab.eu
    eu.pose = Pose.comecar(e and e.obj and DoesEntityExist(e.obj) and GetEntityCoords(e.obj) or nil, par)
    CreateThread(function()
        while Lab.eu == eu do
            if Pose.impedido() then return TriggerServerEvent('d11_drogas:labSair', tonumber(eu.id)) end
            Wait(100)
        end
    end)
end
local function equipObj(id)
    for k, e in pairs(Lab.equips()) do if tonumber(k) == tonumber(id) then return e end end
end

RegisterNetEvent('d11_drogas:labJogo', function(id, jogo, nivel, opts)
    if Lab.eu then return end
    local e = equipObj(id)
    local eu = { id = id, jogo = jogo, g = 0.0 }
    Lab.eu = eu
    Lab.mexer(e, K.anim.mesa)
    CreateThread(function()
        local o = opts or {}
        if e and e.obj and DoesEntityExist(e.obj) then
            o.coords = GetOffsetFromEntityInWorldCoords(e.obj, P.prato[1], P.prato[2], P.prato[3] + 0.05)
        end
        local passed, _, extra = exports.d11_lockgames:Play(nivel, jogo, o)
        if Lab.eu ~= eu then return end   -- o servidor encerrou antes (morreu, algemado): o corpo ja nao e nosso
        local res
        if jogo == 'medida' then
            if passed == true and type(extra) == 'table' and type(extra.hits) == 'table' then
                local t = {}
                for i, x in ipairs(extra.hits) do t[i] = tostring(math.floor((tonumber(x) or 1) * 1000 + 0.5)) end
                res = { e = table.concat(t, ',') }
            end
        end
        TriggerServerEvent('d11_drogas:labRes', tonumber(id), json.encode(res or { cancel = true }))
        Pose.fim(eu.pose)
    end)
end)

-- estado do minigame (d11_lockgames:state): colheradas na balanca
AddEventHandler('d11_lockgames:state', function(s)
    local eu = Lab.eu
    if not eu or type(s) ~= 'table' then return end
    if s.game == 'medida' and s.hit then
        eu.g = eu.g + 1.25 * (1 + (tonumber(s.err) or 0) * 2)
        TriggerServerEvent('d11_drogas:labPasso', tonumber(eu.id), math.min(20, tonumber(s.hit) or 0))
    end
end)

Lab.anim = anim
RegisterNetEvent('d11_drogas:labFim', function(id)
    if Lab.eu and Lab.eu.id == id then
        if Lab.eu.jogo == 'quimica' then
            Lab.quimicaFim(id)
            local e = equipObj(id)
            if e and e.d then pcall(Lab.pecas, tostring(id), e, e.d) end   -- tira as pecas da cena na hora
        end
        if Lab.eu.jogo == 'forma' then
            Lab.formaFim(id)
            local e = equipObj(id)
            if e and e.d then pcall(Lab.pecas, tostring(id), e, e.d) end
        end
        if Lab.eu.jogo == 'destila' then Lab.destilaFim(id) end   -- client/lab_destila.lua
        local eu = Lab.eu
        Lab.eu = nil
        if eu.jogo == 'medida' then exports.d11_lockgames:Stop('medida') end   -- encerrou com a balanca ainda na tela
        Pose.fim(eu.pose)
    end
end)
RegisterNetEvent('d11_drogas:labTosse', function()
    anim(K.anim.tosse, 48)
end)

local function texto(txt, x, y, s, r, g, b)
    SetTextFont(4) SetTextScale(0.0, s or 0.38) SetTextCentre(true) SetTextColour(r or 255, g or 255, b or 255, 255) SetTextOutline()
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(txt)
    EndTextCommandDisplayText(x, y)
end
-- visor da balanca: o numero na tela, para quem esta perto (como a maquina de resina)
CreateThread(function()
    while true do
        local perto = false
        local ped = GetEntityCoords(PlayerPedId())
        for id, v in pairs(Lab.est) do
            if v.n == 'pesar' then
                local e = equipObj(id)
                if e and e.obj and DoesEntityExist(e.obj) and #(ped - GetEntityCoords(e.obj)) < 4.0 then
                    perto = true
                    local X = C.Equip.lab_balanca
                    local c = GetOffsetFromEntityInWorldCoords(e.obj, X.tela[1], X.tela[2], X.tela[3])
                    local ok, sx, sy = GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
                    if ok then
                        local g = (Lab.eu and Lab.eu.id == tonumber(id) and Lab.eu.g) or (v.p or 0) * 1.25
                        texto((('%.2f'):format(g):gsub('%.', _T(','))), sx, sy - 0.009, 0.24, 93, 255, 143)
                    end
                end
            end
        end
        Wait(perto and 0 or 500)
    end
end)

AddStateBagChangeHandler('d11DrogasLab', 'global', function(_, _, v)
    local t = {}
    for k, x in pairs(type(v) == 'table' and v or {}) do t[tonumber(k) or k] = x end
    Lab.est = t
end)
CreateThread(function() Wait(1000) local v = GlobalState.d11DrogasLab or {} local t = {} for k, x in pairs(v) do t[tonumber(k) or k] = x end Lab.est = t end)

