-- d11_drogas (cliente): desenha plantas e varais (objetos locais, so perto), poe os prompts nelas e mostra o
-- cartao claro (estilo B aprimorado) quando o jogador chega perto. O estado vem do servidor (evento d11_drogas:mundo +
-- callback do cartao); aqui nada decide nada.
local W = exports.whip_core
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose   -- Pose = client/pose.lua: maos livres e a animacao que os outros veem

local VER = 60.0          -- m: ate onde os objetos existem
local plantas, varais, equips = {}, {}, {}   -- id (string) -> { obj (planta ou nil), cova, sig, s (escala), ... }
local doServidor = { e = {}, p = {}, v = {} }   -- equipamentos, plantas e varais do servidor: [id (string)] = dados; ok = ja recebi a lista
RegisterNetEvent('d11_drogas:mundo', function(m, limpa)   -- so o que mudou; limpa = lista inteira comecando
    if limpa then doServidor.e, doServidor.p, doServidor.v, doServidor.ok = {}, {}, {}, true end
    for tipo, l in pairs(m) do for id, d in pairs(l) do doServidor[tipo][id] = d or nil end end
end)
CreateThread(function() while not doServidor.ok do TriggerServerEvent('d11_drogas:mundo') Wait(3000) end end)
local PREF = { planta = 'p', varal = 'v', equip = 'e' }
local cartaoAtual, ultimoCartao = nil, 0
local infos = {}          -- 'p<id>' / 'v<id>' / 'e<id>' -> ultimo cartao (para canInteract)
local insp = nil          -- modo inspecionar aberto (spec §14.3): { id, ferramenta, yaw, pitch, dist, cam, pts, ... }
local mirando = nil       -- mirando a lampada: { id, m = { g, i } }
local forca = nil         -- puxando a alavanca da prensa: { id, x }
local Sep = { est = {} }   -- separador de galhos: est[id] = estado do servidor; Sep.eu = girando a manivela { id, z = zona do minigame, fim }
local Band = { est = {}, des = {} }  -- bandeja de bolar: est[k] = estado do servidor, des[k] = objetos das cenas dos outros; Band.eu = eu usando
-- Comum a todas as telas (spec §23.8.2): o Esc e o controle. eu.pad = o controle esta na mao; eu.a = segurando o A; eu.aJa = apertou agora.
local Pad = { n = 0 }
-- Uma tela so do WHIP para as listas (bandeja, maquinas, cavalete): ela cuida do foco e do mouse; a pagina recebe { action = 'pad', cmd } e 'padDevice'.
Pad.tela = Whip.padScreen({ buttons = { 'up', 'down', 'a', 'b', 'x', 'y', 'lb', 'rb' }, keepInput = 'always', block = false })
-- O menu do WHIP (client/pause.lua) le o Esc mesmo desligado; so este bloqueio diz que a tecla e nossa.
function Pad.abre(eu)
    if eu.esc then return end
    eu.esc, Pad.n = true, Pad.n + 1
    if Pad.n == 1 then W:BlockControls('tela', { mode = true, controls = { 199, 200 } }) end
end
function Pad.fecha(eu, ja)   -- segura mais um instante: o botao que fechou nao abre o menu nem vira soco
    if not eu.esc then return end
    eu.esc = nil
    local function solta() Pad.n = Pad.n - 1 if Pad.n == 0 then W:UnblockControls('tela') end end
    if ja then return solta() end
    CreateThread(function()
        local ate = GetGameTimer() + 350
        while GetGameTimer() < ate do
            for _, c in ipairs({ 22, 23, 24, 25, 45, 140, 141, 142, 200, 257, 263 }) do DisableControlAction(0, c, true) end
            Wait(0)
        end
        solta()
    end)
end
function Pad.aparelho(eu, t)   -- so troca depois de 150 ms igual, como as telas do WHIP
    local pad = not IsUsingKeyboard(0)
    if pad ~= eu.padVi then eu.padVi, eu.padEm = pad, t end
    if eu.pad == nil or (pad ~= eu.pad and t - eu.padEm >= 150) then eu.pad, eu.a = pad, nil end
end
function Pad.ler(eu, t)   -- um quadro. LB + A e do WHIP (falar), e o A que ja vinha apertado (abriu a tela) nao conta: so depois de soltar
    Pad.aparelho(eu, t)
    local a = eu.pad and IsDisabledControlPressed(0, 201) and true or false
    if IsDisabledControlPressed(0, 205) or eu.a == nil then eu.combo = true elseif not a then eu.combo = nil end
    a = a and not eu.combo
    eu.aJa, eu.a = a and not eu.a, a
end
function Pad.segura(eu) return eu.a or IsDisabledControlPressed(0, 24) or Pad.e(IsDisabledControlPressed) end
function Pad.aperta(eu) return eu.aJa or Pad.e(IsDisabledControlJustPressed) end
function Pad.e(le) return le(0, 38) and not IsDisabledControlPressed(0, 205) end   -- o 38 tambem e o LB
function Pad.voltar(le) return le(0, 177) and not IsDisabledControlPressed(0, 25) and not IsDisabledControlPressed(0, 205) end   -- Backspace, Esc ou B; o 177 tambem e o botao direito
function Pad.vibra(eu, tempo, forca)
    local f = eu.pad and (SetControlShake or SetPadShake)
    if f then f(0, tempo, forca) end
end
function Pad.eixo(c)   -- analogico, com folga no meio
    local v = GetDisabledControlNormal(0, c)
    local n = math.max(0.0, math.abs(v) - 0.15) / 0.85
    return v < 0 and -n or n
end
function Pad.camera(dt, lim)   -- analogico direito gira, LT e RT afastam e aproximam. lim = { campo = { min, max } }
    local K = C.Controle
    local function soma(campo, v) local l = lim[campo] if l then insp[campo] = math.max(l[1], math.min(l[2], insp[campo] + v * dt)) end end
    soma('yaw', -Pad.eixo(1) * K.gira) soma('pitch', Pad.eixo(2) * K.gira * 0.6)
    if not lim.pitch then soma('foco', -Pad.eixo(2) * K.sobe) end
    soma('dist', ((IsDisabledControlPressed(0, 25) and 1 or 0) - (IsDisabledControlPressed(0, 24) and 1 or 0)) * K.zoom)
end
local calor = nil         -- operando a maquina de resina: { id, x (L.calor), z = zona do minigame, fim }
local abrirInsp, abrirCav, abrirMaq, mirarLampada -- definidas la embaixo (prompts chamam)

local function carregar(model)
    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local ate = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end

local function objeto(model, x, y, z, h)
    local hash = carregar(model)
    if not hash then print('[d11_drogas] modelo nao carregou: ' .. tostring(model)) return nil end
    local o = CreateObjectNoOffset(hash, x, y, z, false, false, false)
    SetModelAsNoLongerNeeded(hash)
    SetEntityHeading(o, h or 0.0)
    FreezeEntityPosition(o, true)
    return o
end

local function apagar(o) if o and DoesEntityExist(o) then DeleteEntity(o) end end
function Drogas.cliMirar(id) return mirarLampada(id) end   -- client/cog.lua: "Ajustar a direção" do ventilador usa o mesmo passo de mirar da lampada
function Drogas.cliMirando(id) return mirando ~= nil and mirando.id == id and mirando.m or nil end
function Drogas.cliMirandoAlgo() return mirando ~= nil end
function Drogas.cliMaq(id) return abrirMaq(id) end   -- client/cog.lua: o triturador abre o mesmo painel da prensa e do separador
function Drogas.cliEquips() return equips end   -- client/lab.lua (lab da Bala Gato) acha o objeto de cada equipamento

-- mangueira da irrigacao: a que estou levando ('p<id>' / 'e<id>' de onde ela sai) e se ha reservatorio que alcanca o objeto
local naMao = nil
RegisterNetEvent('d11_drogas:mangueira', function(on, k) naMao = on == true and k or nil end)
local function tanquePerto(obj)
    if not obj or not DoesEntityExist(obj) then return false end
    local c, T = GetEntityCoords(obj), C.Equip.tanque
    for _, e in pairs(equips) do
        if e.t == 'tanque' and DoesEntityExist(e.obj) then
            local d = GetEntityCoords(e.obj) - c
            if d.x * d.x + d.y * d.y <= T.raio * T.raio and math.abs(d.z) <= T.altura then return true end
        end
    end
    return false
end
local acao
-- frente da estufa: estou dentro dela? o objeto (planta) esta numa estufa fechada e eu do lado de fora?
local function dentroDe(e, o)
    if not e or not DoesEntityExist(e.obj) then return false end
    local X, c = C.Equip[e.t], GetEntityCoords(o)
    local p = GetOffsetFromEntityGivenWorldCoords(e.obj, c.x, c.y, c.z)
    return math.abs(p.x) < X.larg / 2 and math.abs(p.y) < X.prof / 2 and p.z > -0.6 and p.z < X.alto + 0.3
end
local function tapada(obj)
    for _, e in pairs(equips) do
        if e.f and dentroDe(e, obj) then return not dentroDe(e, PlayerPedId()) end
    end
    return false
end
-- as tres opcoes da mangueira num prompt de vaso, estufa ou aspersor. ent() = a entrada em plantas/equips
local function opcoesMang(tipo, id, ent, pode)
    local k = tipo .. id
    local function vai() acao(tipo, id, 'mangueira') end
    return { id = 'mang_por', label = _T('Conectar irrigação'), icon = 'rope', holdMs = 0, onSelect = vai,
            canInteract = function() local e = ent() return e ~= nil and not e.q and naMao == nil and (not pode or pode()) and tanquePerto(e.obj) end },
        { id = 'mang_tirar', label = _T('Desconectar irrigação'), icon = 'rope', holdMs = 800, onSelect = vai,
            canInteract = function() local e = ent() return e ~= nil and e.q == true and naMao == nil end },
        { id = 'mang_guardar', label = _T('Guardar a mangueira'), icon = 'rope', holdMs = 0, onSelect = vai,
            canInteract = function() return naMao == k end }
end

acao = function(tipo, id, nome)
    if tipo == 'p' then TriggerServerEvent('d11_drogas:planta', tonumber(id), nome)
    elseif tipo == 'e' then TriggerServerEvent('d11_drogas:equip', tonumber(id), nome)
    else TriggerServerEvent('d11_drogas:varal', tonumber(id), nome) end
    SetTimeout(1500, function() ultimoCartao = 0 end)   -- atualiza o cartao logo depois
end

-- ------------------------------------------------------------------ prompts
local function promptPlanta(id, obj, naEstufa, vaso, vs)
    local key = 'p' .. id
    local function info() return infos[key] or {} end
    local at = D11Anchor.at(obj) or { entity = obj }
    if naEstufa then   -- so se chega pela porta (-y): a placa olha sempre para la, nunca para a lona
        local min = GetModelDimensions(GetEntityModel(obj))
        at = { entity = obj, offset = vector3(0.0, min.y - 0.03, at.offset and at.offset.z or 0.5), heading = 180.0 }
    end
    local m1, m2, m3
    -- vaso: a mangueira liga no vaso (e<vs>), so a partir da muda (spec §23.2). Na estufa quem recebe e ela.
    if vaso and vs and not naEstufa then m1, m2, m3 = opcoesMang('e', vs, function() return plantas[id] end, function() return (info().estagio or 0) >= 2 end)
    elseif vaso and not naEstufa then m1, m2, m3 = opcoesMang('p', id, function() return plantas[id] end) end
    local def = D11Anchor.look({
        id = 'd11_drogas_' .. key, at = at, label = _T('Planta'), icon = 'search', reach = C.Planta.alcance,
        group = 'd11_drogas',
        canInteract = function() return insp == nil and not (naEstufa and tapada(obj)) end,   -- inspecionando: o prompt some
        options = {
            -- tudo que mexe na planta abre o modo inspecionar ja com a ferramenta (spec §14.3)
            { id = 'inspecionar', label = _T('Inspecionar'), icon = 'search', holdMs = 0,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'olhar') end) end },
            { id = 'regar', label = _T('Regar'), icon = 'hands', holdMs = 0,
                canInteract = function() return info().estado ~= 'morta' and not info().agua2 and (info().crescendo == true or info().pronta == true) end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'regar') end) end },   -- irrigada: a agua vem do reservatorio (spec §23.2)
            { id = 'adubar', label = _T('Fertilizar'), icon = 'hands', holdMs = 0,
                canInteract = function() return info().crescendo == true and info().estado ~= 'morta' end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'adubar') end) end },
            { id = 'podar', label = _T('Podar'), icon = 'work', holdMs = 0,
                canInteract = function() return info().podavel == true end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'podar') end) end },
            { id = 'topar', label = _T('Cortar a ponta'), icon = 'work', holdMs = 0,
                canInteract = function() return info().topavel == true end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'topar') end) end },
            { id = 'desfolhar', label = _T('Desfolhar'), icon = 'work', holdMs = 0,
                canInteract = function() return info().desfolhavel == true end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'desfolhar') end) end },
            { id = 'tratar', label = _T('Aplicar fungicida'), icon = 'warning', holdMs = 0,
                canInteract = function() return info().praga == true end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'tratar') end) end },
            { id = 'colher', label = _T('Colher'), icon = 'pickup', holdMs = 0,
                canInteract = function() return info().pronta == true end,
                onSelect = function() Drogas.comVez('planta', id, function() abrirInsp(id, 'colher') end) end },
            { id = 'polen', label = _T('Recolher pólen (macho)'), icon = 'pickup', holdMs = 800,
                canInteract = function() return info().polen == true end,
                onSelect = function() acao('p', id, 'colher') end },
            { id = 'polinizar', label = _T('Polinizar'), icon = 'hands', holdMs = 800,
                canInteract = function() return info().polinizavel == true end,
                onSelect = function() acao('p', id, 'polinizar') end },
            { id = 'arrancar', label = _T('Arrancar'), icon = 'fail', holdMs = 1500,
                onSelect = function() acao('p', id, 'arrancar') end },
        },
    })
    if m1 then for i, o in ipairs({ m1, m2, m3 }) do table.insert(def.options, 2 + i, o) end end
    W:AddAction(def)
end

local function promptVaral(id, obj)
    local key = 'v' .. id
    local function info() return infos[key] or {} end
    local at = D11Anchor.at(obj) or { entity = obj }
    W:AddAction(D11Anchor.look({
        id = 'd11_drogas_' .. key, at = at, label = _T('Varal'), icon = 'search', reach = C.Varal.alcance,
        group = 'd11_drogas',
        canInteract = function() return insp == nil end,
        options = {
            { id = 'galhos', label = _T('Mexer nos galhos'), icon = 'hands', holdMs = 0,
                onSelect = function() Drogas.comVez('varal', id, abrirCav) end },
            { id = 'recolher', label = _T('Recolher varal'), icon = 'object', holdMs = 1200,
                canInteract = function()
                    if not info().minha then return false end
                    for _, g in ipairs(info().ganchos or {}) do if g then return false end end
                    return true
                end,
                onSelect = function() acao('v', id, 'recolher') end },
        },
    }))
end

local function promptEquip(id, obj, tipo)
    local key = 'e' .. id
    local function info() return infos[key] or {} end
    local X = C.Equip[tipo]
    local at = D11Anchor.at(obj) or { entity = obj }
    -- estufa: no pe direito da porta, do lado de fora (nunca no centro: ali e a planta)
    if X.estufa then at = { entity = obj, offset = vector3(X.larg / 2 - 0.05, -X.prof / 2 - 0.03, 1.15), heading = 180.0 } end
    local op = {}
    local function ligado() return equips[id] ~= nil and equips[id].l == true end
    if tipo == 'tanque' then
        op = Drogas.aguaTanque(id, info, function() return equips[id] end, function(nome) acao('e', id, nome) end, function() return naMao ~= nil end)   -- client/agua.lua
        table.insert(op, 1, { id = 'conectar', label = _T('Conectar a mangueira'), icon = 'rope', holdMs = 0,
            canInteract = function() return naMao ~= nil end, onSelect = function() acao('e', id, 'conectar') end })
    elseif tipo == 'resina' then
        op[1] = { id = 'extrair', label = _T('Usar a máquina'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, abrirMaq) end }
    elseif tipo == 'separador' then   -- spec §23.11
        op[1] = { id = 'separar', label = _T('Usar o separador'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, abrirMaq) end }
        op[2] = { id = 'esvaziar', label = _T('Pegar os buds'), icon = 'pickup', holdMs = 800,
            canInteract = function() return equips[id] ~= nil and equips[id].b ~= nil and not (Sep.est[id] and Sep.est[id].s) end,
            onSelect = function() acao('e', id, 'esvaziar') end }
    elseif X.bandeja then   -- spec §23.8.0
        op[1] = { id = 'enrolar', label = _T('Usar a bandeja'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, function() Band.abrir(id) end) end }
    elseif tipo == 'vaso' then   -- spec §23.1: so existe vazio (com planta quem aparece e ela)
        op[1] = { id = 'plantar', label = _T('Plantar semente'), icon = 'hands', holdMs = 0, onSelect = function() acao('e', id, 'plantar') end }
    elseif X.lab then   -- lab da Bala Gato (client/lab.lua)
        op = DrogasLab.opcoes(id, tipo, function() return equips[id] end)
    elseif X.cog then   -- cogumelos (client/cog.lua)
        op = DrogasCog.opcoes(id, tipo, function() return equips[id] end)
    elseif tipo == 'prensa' then
        op[1] = { id = 'prensar', label = _T('Usar a prensa'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, abrirMaq) end }
    else
        op[1] = { id = 'ligar', label = X.estufa and _T('Ligar a luz') or _T('Ligar'), icon = 'power', holdMs = 0,
            canInteract = function() return not ligado() end, onSelect = function() acao('e', id, 'ligar') end }
        op[2] = { id = 'desligar', label = X.estufa and _T('Desligar a luz') or _T('Desligar'), icon = 'power', holdMs = 0,
            canInteract = ligado, onSelect = function() acao('e', id, 'ligar') end }
    end
    if tipo == 'lampada' then
        op[3] = { id = 'mirar', label = _T('Mirar a lâmpada'), icon = 'hands', holdMs = 0, onSelect = function() Drogas.comVez('equip', id, mirarLampada) end }
    end
    local function vagas() return equips[id] and equips[id].v or 0 end
    if X.estufa then
        -- spec §23.1: primeiro o vaso, depois a semente nele
        local function vazios() return equips[id] and equips[id].vz or 0 end
        table.insert(op, 1, { id = 'vaso_tirar', label = _T('Tirar um vaso vazio'), icon = 'object', holdMs = 800,
            canInteract = function() return vazios() > 0 and not equips[id].f end, onSelect = function() acao('e', id, 'tirarvaso') end })
        table.insert(op, 1, { id = 'vaso_por', label = _T('Pôr um vaso'), icon = 'hands', holdMs = 0,
            canInteract = function() return vagas() > 0 and not equips[id].f end, onSelect = function() acao('e', id, 'vaso') end })
        table.insert(op, 1, { id = 'plantar', label = _T('Plantar semente'), icon = 'hands', holdMs = 0,
            canInteract = function() return vazios() > 0 and not equips[id].f end, onSelect = function() acao('e', id, 'plantar') end })
        local function fechada() return equips[id] ~= nil and equips[id].f == true end
        local function porta() acao('e', id, 'porta') end
        local function frente()
            return { id = 'fechar', label = _T('Fechar a frente'), icon = 'hands', holdMs = 0, canInteract = function() return not fechada() end, onSelect = porta },
                { id = 'abrir', label = _T('Abrir a frente'), icon = 'hands', holdMs = 0, canInteract = fechada, onSelect = porta }
        end
        local f1, f2 = frente()
        table.insert(op, 1, f2) table.insert(op, 3, f1)
        local d1, d2 = frente()   -- quem ficou dentro: placa do lado de dentro do mesmo pe direito
        W:AddAction(D11Anchor.look({
            id = 'd11_drogas_' .. key .. '_dentro', at = { entity = obj, offset = vector3(X.larg / 2 - 0.05, -X.prof / 2 + 0.06, 1.15), heading = 0.0 },
            label = X.nome, icon = 'search', reach = C.Equip.alcance, group = 'd11_drogas',
            canInteract = function() return insp == nil and fechada() and dentroDe(equips[id], PlayerPedId()) end, options = { d1, d2 },
        }))
    end
    if X.estufa or tipo == 'aspersor' then
        local function tem() return equips[id] ~= nil and equips[id].i == true end
        for _, o in ipairs({ opcoesMang('e', id, function() return equips[id] end, X.irrigador and tem or nil) }) do op[#op + 1] = o end
        if X.irrigador then
            op[#op + 1] = { id = 'irr_por', label = _T('Instalar irrigador'), icon = 'hands', holdMs = 0,
                canInteract = function() return not tem() and not (equips[id] and equips[id].f) end, onSelect = function() acao('e', id, 'irrigador') end }
            op[#op + 1] = { id = 'irr_tirar', label = _T('Retirar irrigador'), icon = 'object', holdMs = 1200,
                canInteract = function() return tem() and not equips[id].f end, onSelect = function() acao('e', id, 'irrigador') end }
        end
    end
    op[#op + 1] = { id = 'recolher', label = tipo == 'tanque' and _T('Recolher (perde a água)') or _T('Recolher'), icon = 'object', holdMs = 1200,
        canInteract = function()
            local e = equips[id]
            if tipo == 'lab_forma' and e and e.k then return false end   -- com calda, placa ou cristais: ver as opcoes da forma
            return not X.estufa or (vagas() == #X.vagas and not (e and e.i))
        end,
        onSelect = function() acao('e', id, 'recolher') end }
    if tipo == 'lab_forma' then
        op[#op + 1] = { id = 'descartar', label = _T('Recolher (perde o que tem dentro)'), icon = 'object', holdMs = 2500,
            canInteract = function() local e = equips[id] return e ~= nil and e.k ~= nil and not e.k.r end, onSelect = function() acao('e', id, 'descartar') end }
    end
    W:AddAction(D11Anchor.look({
        id = 'd11_drogas_' .. key, at = at, label = C.Equip[tipo].nome, icon = 'search', reach = C.Equip.alcance, group = 'd11_drogas',
        canInteract = function() local e = equips[id] return insp == nil and mirando == nil and calor == nil and forca == nil and Sep.eu == nil and Band.eu == nil and DrogasLab.eu == nil and not (e and e.f and dentroDe(e, PlayerPedId())) end, options = op,
    }))
end

-- ------------------------------------------------------------------ sala da MLO
-- No Enhanced um objeto criado por script dentro de MLO pode nascer "na rua" e ficar invisivel (com colisao). Acha o
-- comodo pela caixa que contem o objeto e prende nele; repete se o interior recarregar.
local function salaDe(int, c)
    local ok, sala = pcall(function()
        local ox, oy, oz = GetInteriorPosition(int)
        local qx, qy, qz, qw = GetInteriorRotation(int)
        local vx, vy, vz = c.x - ox, c.y - oy, c.z - oz
        qx, qy, qz = -qx, -qy, -qz   -- giro inverso: mundo -> interior
        local tx, ty, tz = 2 * (qy * vz - qz * vy), 2 * (qz * vx - qx * vz), 2 * (qx * vy - qy * vx)
        local x = vx + qw * tx + qy * tz - qz * ty
        local y = vy + qw * ty + qz * tx - qx * tz
        local z = vz + qw * tz + qx * ty - qy * tx
        local best, bv
        for i = 1, GetInteriorRoomCount(int) - 1 do   -- 0 = limbo
            local ax, ay, az, bx, by, bz = GetInteriorRoomExtents(int, i)
            if x >= ax and x <= bx and y >= ay and y <= by and z >= az and z <= bz then
                local v = (bx - ax) * (by - ay) * (bz - az)
                if not bv or v < bv then best, bv = GetInteriorRoomName(int, i), v end
            end
        end
        return best and joaat(best) or nil
    end)
    if ok and sala then return sala end
    local ped = PlayerPedId()   -- sem a caixa: a sala do jogador, se for o mesmo interior
    return GetInteriorFromEntity(ped) == int and GetRoomKeyFromEntity(ped) or nil
end
local function prenderSala(o)
    if not o or not DoesEntityExist(o) then return end
    local c = GetEntityCoords(o)
    local int = GetInteriorAtCoords(c.x, c.y, c.z + 0.3)
    if int == 0 or not IsInteriorReady(int) or GetInteriorFromEntity(o) == int then return end
    local sala = salaDe(int, vector3(c.x, c.y, c.z + 0.3))
    if sala and sala ~= 0 then ForceRoomForEntity(o, int, sala) end
end

-- ------------------------------------------------------------------ desenhar
-- Planta no chao = cova (terra, a cor mostra a agua) + a planta nossa por cima, que cresce em ESCALA ate o proximo
-- tamanho (L.visual no servidor manda o indice e a escala). No vaso = o vaso + a mesma planta, menor, na terra dele.
local function modelosPlanta(d)
    local planta
    if d.m then planta = (C.Props.morta[d.i] or C.Props.morta[1])[1]
    elseif (d.i or 0) > 0 then planta = Drogas.modeloPlanta(d.c or 'natur', d.i, d.o, d.n == 2 and d.w or nil) end
    return planta, d.v and C.Props.vaso or C.Props.cova[d.a or 2] or C.Props.cova[2]
end

-- a cova entra so como "tem ou nao tem": a cor da agua troca so a terra (trocarTerra), sem recriar a planta
local function sigDe(planta, cova) return tostring(planta) .. '|' .. (cova == C.Props.vaso and 'vaso' or 'cova') end

local function tirarFolhas(e)
    for _, f in ipairs(e.folhas or {}) do apagar(f.obj) end
    e.folhas, e.folhasSig = nil, nil
end
local function tirarMoscas(e)
    if e.moscas then StopParticleFxLooped(e.moscas, false) e.moscas = nil end
end

local function tirarPlanta(id)
    local e = plantas[id]
    if not e then return end
    W:RemoveAction('d11_drogas_p' .. id)
    tirarFolhas(e); tirarMoscas(e)
    for _, o in pairs(e.cam) do apagar(o) end
    apagar(e.obj); apagar(e.cova); apagar(e.pote); apagar(e.terra); apagar(e.terraVelha)
    plantas[id], infos['p' .. id] = nil, nil
end

-- Escala: os eixos da propria entidade (GetEntityMatrix, guardados em escala 1 ao criar) multiplicados e devolvidos
-- NA MESMA ORDEM ao SetEntityMatrix. Montar os eixos a mao trocou dois deles (matriz espelhada: o modelo fica do
-- avesso e some). O jogo volta a escala 1 ao redesenhar, entao reaplica a cada frame (so perto e com escala < 1).
local function eixos(o)
    local a, b, c, pos = GetEntityMatrix(o)
    return { a, b, c, pos }
end
local function escalarProp(o, m, sc)
    local a, b, c, p = m[1] * sc, m[2] * sc, m[3] * sc, m[4]
    SetEntityMatrix(o, a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, p.x, p.y, p.z)
end

-- Camadas da planta (Drogas.camadas): folhas de baixo, folhas grandes, ponta e galhos, props na mesma origem do corpo.
-- Cortou, a camada some aqui sem recriar o resto. No modo planta, a que esta sendo cortada folha a folha fica escondida.
local function visivel(id, c) return not (insp and insp.id == id and insp.some and insp.some[c]) end
local function trocarCamadas(id, e, d)
    if not e.obj then return end
    local planta = modelosPlanta(d)
    local suf, quais = Drogas.camadas(d)
    local sig = suf .. ' ' .. table.concat(quais, ' ')
    if sig == e.camSig then return end
    local p, quer, tudo = GetEntityCoords(e.obj), {}, true
    for _, c in ipairs(quais) do
        quer[c] = true
        if not e.cam[c] then
            local o = objeto(planta .. '_k' .. c, p.x, p.y, p.z, e.h)
            if o then
                SetEntityCollision(o, false, false)
                if not visivel(id, c) then SetEntityVisible(o, false, false) end
                e.cam[c] = o
            else tudo = false end
        end
    end
    if suf ~= e.suf then   -- comecou a colheita: o corpo passa a ser o sem galhos (os galhos ja entraram acima)
        local o = objeto(planta .. suf, p.x, p.y, p.z, e.h)
        if o then
            SetEntityCollision(o, false, false)
            local velha = e.obj
            e.obj, e.m, e.suf = o, eixos(o), suf
            W:RemoveAction('d11_drogas_p' .. id)
            promptPlanta(id, o, d.e, d.v and not d.m, d.vs)
            apagar(velha)
        else tudo = false end
    end
    for c, o in pairs(e.cam) do if not quer[c] then apagar(o) e.cam[c] = nil end end
    if tudo then e.camSig = sig end
end

-- A covinha tem a origem no nivel do chao (a beira ja desce 2 cm para enterrar): vai no chao de verdade, inclinada
-- como ele.
local COVA_ALTO, COVA_PLANO = 0.0, 0.0
local function assentarCova(o, x, y, z, h)
    local ray = StartExpensiveSynchronousShapeTestLosProbe(x, y, z + 1.0, x, y, z - 1.5, 1, 0, 7)
    local _, hit, chao, n = GetShapeTestResult(ray)
    if hit ~= 1 then
        SetEntityCoordsNoOffset(o, x, y, z + COVA_ALTO, false, false, false)
        return
    end
    local r = math.rad(h or 0.0)
    local sinH, cosH = math.sin(r), math.cos(r)
    local nF = -n.x * sinH + n.y * cosH
    local nR = math.max(-1.0, math.min(1.0, n.x * cosH + n.y * sinH))
    SetEntityCoordsNoOffset(o, x, y, chao.z - COVA_PLANO + COVA_ALTO, false, false, false)
    SetEntityRotation(o, -math.deg(math.atan(nF, n.z)), math.deg(math.asin(nR)), h or 0.0, 2, true)
end

-- Objeto em cima da terra da planta (terra molhada, graos): na covinha usa a mesma posicao/inclinacao dela; no vaso,
-- a altura da terra. dz = um tico acima, para nao brigar com a terra de baixo.
local function sobreTerra(e, model, dz)
    local o = objeto(model, 0.0, 0.0, 0.0, e.h or 0.0)
    if not o then return nil end
    SetEntityCollision(o, false, false)
    if e.cova then
        local p, r = GetEntityCoords(e.cova), GetEntityRotation(e.cova, 2)
        SetEntityCoordsNoOffset(o, p.x, p.y, p.z + dz, false, false, false)
        SetEntityRotation(o, r.x, r.y, r.z, 2, true)
    else
        local p = GetEntityCoords(e.pote)
        SetEntityCoordsNoOffset(o, p.x, p.y, p.z + C.Props.terraVasoZ + dz, false, false, false)
    end
    return o
end

-- medidas da planta desenhada agora (modelo x escala), sem o vaso
local function medidas(e)
    local o = e.obj or e.cova or e.pote
    local min, max = GetModelDimensions(GetEntityModel(o))
    local s = e.obj and (e.s or 1.0) or 1.0
    local alto, w = max.z - (e.obj and 0.0 or min.z), math.max(max.x - min.x, max.y - min.y)
    for _, x in pairs(e.cam) do   -- a ponta e as folhas de baixo sao pecas a parte
        local a, b = GetModelDimensions(GetEntityModel(x))
        alto, w = math.max(alto, b.z), math.max(w, b.x - a.x, b.y - a.y)
    end
    return math.max(0.25, alto * s), math.max(0.25, w * s)
end

-- de onde a planta sai (no vaso, a terra), contando do chao, e a altura dela dali para cima
local function corpo(e)
    return e.pote and C.Props.terraVasoZ or 0.0, math.max(0.2, (medidas(e)))
end

-- Planta doente (spec §13.9): sinais = folhas doentes por cima da sadia. Grave = o modelo inteiro ja e o doente (modelosPlanta),
-- mais tombado e com folhas caidas no pe. As folhas sao feitas para uma planta de 1 m: esticam pela altura.
local function adoecer(e, d, pos)
    local D = C.Props.doente
    local tipo = e.obj and not d.m and d.w or nil
    local h = 0.0
    if e.obj then h = select(2, corpo(e)) end
    local sig = tipo and ('%s|%d|%s'):format(tipo, d.n or 1, h >= D.grande and 'g' or 'p') or nil
    if sig ~= e.folhasSig then
        tirarFolhas(e)
        if tipo then
            local model, p = D.base .. tipo .. (h >= D.grande and '_g' or '_p'), GetEntityCoords(e.obj)
            e.folhas = {}
            for k = 1, d.n == 2 and 0 or 1 do
                local o = objeto(model, p.x, p.y, p.z, (e.h or 0.0) + (k - 1) * 137.0)
                if not o then break end   -- modelo ainda nao veio: tenta de novo na proxima volta
                SetEntityCollision(o, false, false)
                e.folhas[k] = { obj = o, m = eixos(o), k = 1.03 }
            end
            local quantas = d.n == 2 and (e.cova and 1 or 0) or 1
            if d.n == 2 and e.cova then
                local o = sobreTerra(e, D.chao, 0.01)
                if o then e.folhas[1] = { obj = o, m = eixos(o), chao = true } end
            end
            if #e.folhas >= quantas then e.folhasSig = sig else tirarFolhas(e) end
        end
    end
    e.alturaFolhas, e.largo = h, 1.0
    e.peFolhas = (d.k or ''):find('s', 1, true) and 0.22 or 0.0   -- podada: nada de folha doente solta no ar, la embaixo
    if tipo then   -- copa mais larga que o molde (0,64 da altura): abre as folhas junto
        local _, w = medidas(e)
        e.largo = math.max(1.0, math.min(1.4, w / h / 0.64))
    end
    e.tombaAlvo = tipo and e.cova and D.tomba[d.n or 1] or 0.0   -- vaso nao tomba
    -- moscas enquanto tiver praga, mesmo que outro problema apareca nas folhas
    local quer = d.b and e.obj and #(pos - GetEntityCoords(e.obj)) < D.moscaPerto
    if e.moscas and (not quer or math.abs((e.moscasH or 0.0) - h) > 0.3) then tirarMoscas(e) end
    if quer and not e.moscas then
        RequestNamedPtfxAsset('core')
        if HasNamedPtfxAssetLoaded('core') then
            local p = GetEntityCoords(e.obj)
            UseParticleFxAsset('core')
            e.moscas, e.moscasH = StartParticleFxLoopedAtCoord(D.mosca, p.x, p.y, p.z + h * 0.6, 0.0, 0.0, 0.0,
                math.max(0.35, math.min(1.0, h * 0.6)), false, false, false, false), h
        end
    end
end

-- Gira os eixos `m` em volta de um eixo deitado (a = graus), para a planta tombar a partir do pe.
local function tombar(m, a, h)
    if a < 0.05 then return m end
    local r, c, s = math.rad(h or 0.0), math.cos(math.rad(a)), math.sin(math.rad(a))
    local kx, ky = math.cos(r), math.sin(r)
    local t = { m[1], m[2], m[3], m[4] }
    for i = 1, 3 do
        local v = m[i]
        local d = (kx * v.x + ky * v.y) * (1.0 - c)
        t[i] = vector3(v.x * c + ky * v.z * s + kx * d, v.y * c - kx * v.z * s + ky * d, v.z * c + (kx * v.y - ky * v.x) * s)
    end
    return t
end

-- A terra nova aparece aos poucos por cima da velha (z = altura final dela).
local function surgir(e, nova, velha, z)
    apagar(e.terraVelha)
    e.terraVelha = velha
    SetEntityAlpha(nova, 0, false)
    CreateThread(function()
        local t0 = GetGameTimer()
        while DoesEntityExist(nova) and GetGameTimer() - t0 < 4000 do
            SetEntityAlpha(nova, math.floor((GetGameTimer() - t0) / 4000 * 255), false)
            Wait(0)
        end
        if DoesEntityExist(nova) then
            local p = GetEntityCoords(nova)
            ResetEntityAlpha(nova)
            SetEntityCoordsNoOffset(nova, p.x, p.y, z, false, false, false)
        end
        apagar(velha)
        if e.terraVelha == velha then e.terraVelha = nil end
    end)
end

-- Cor da terra pelo nivel da agua (1 seca, 2 umida, 3 molhada). So a terra troca; a planta fica.
local function trocarTerra(id, e, d)
    local nivel = d.a or 2
    if e.nivel == nivel then return end
    local aos = e.nivel ~= nil and not (insp and insp.id == id)   -- regando na mao quem escurece a terra e o molhar()
    e.nivel = nivel
    if e.cova then
        local nova = sobreTerra(e, C.Props.cova[nivel] or C.Props.cova[2], aos and 0.003 or 0.0)
        if not nova then return end
        local velha = e.cova
        e.covaZ = e.covaZ or GetEntityCoords(velha).z
        e.cova = nova
        if not e.obj then   -- so a cova (germinacao): o prompt mora nela
            W:RemoveAction('d11_drogas_p' .. id)
            promptPlanta(id, nova)
        end
        if aos then surgir(e, nova, velha, e.covaZ) else apagar(velha) end
    elseif e.pote then
        local velha = e.terra
        e.terra = C.Props.terraVaso[nivel] and sobreTerra(e, C.Props.terraVaso[nivel], aos and 0.003 or 0.0) or nil
        if aos and e.terra then surgir(e, e.terra, velha, GetEntityCoords(e.pote).z + C.Props.terraVasoZ) else apagar(velha) end
    end
end

-- Galho pendurado no gancho i: a origem dele e o alto da corda, que encosta na barra. Cada gancho num giro, para nao repetir.
local function posGancho(e, i)
    local min, max = GetModelDimensions(GetEntityModel(e.obj))
    local largura = (max.x - min.x) * 0.85
    local haste, col, n = L.gancho(i, C.Varal.ganchos)
    return GetOffsetFromEntityInWorldCoords(e.obj, -largura / 2 + largura * (col - 0.5) / n, haste * C.Varal.haste, max.z - 0.06)
end
local function giroGalho(e, i) return (e.h or 0.0) + (i * 83.0) % 360.0 end
local function porGalho(e, i, cor)   -- cor = false tira
    apagar(e.galhos[i])
    e.galhos[i], e.cores[i] = nil, cor or false
    if not cor then return end
    local p = posGancho(e, i)
    local o = objeto(Drogas.modeloGalho(cor), p.x, p.y, p.z, giroGalho(e, i))
    if o then SetEntityCollision(o, false, false); e.galhos[i] = o end
end
-- So o gancho que mudou e refeito. `segura`: ganchos que o jogador acabou de mexer esperam a resposta do servidor.
local function galhosDoVaral(e, d)
    for i, cor in ipairs(d.g) do
        if (e.cores[i] or false) ~= cor and GetGameTimer() > (e.segura[i] or 0) then porGalho(e, i, cor) end
    end
end

local function tirarVaral(id)
    local e = varais[id]
    if not e then return end
    W:RemoveAction('d11_drogas_v' .. id)
    for _, o in pairs(e.galhos) do apagar(o) end
    apagar(e.obj)
    varais[id], infos['v' .. id] = nil, nil
end

local function pararJatos(e)
    for _, f in ipairs(e.fx or {}) do StopParticleFxLooped(f, false) end
    e.fx = nil
end

local limparPrensa, limparResina   -- definidas junto de cada maquina, mais abaixo
local function tirarEquip(id)
    local e = equips[id]
    if not e then return end
    W:RemoveAction('d11_drogas_e' .. id)
    if C.Equip[e.t].porta then W:RemoveAction('d11_drogas_e' .. id .. '_dentro') end
    if C.Equip[e.t].cog then DrogasCog.limpar(id, e) end   -- painel da prateleira aberto: fecha
    pararJatos(e)
    if e.pr then limparPrensa(e) end
    if C.Equip[e.t].manivela then Sep.limpar(e) elseif C.Equip[e.t].bandeja then Band.limparId(id) else limparResina(e) end
    apagar(e.obj); apagar(e.led)
    for _, p in pairs(e.pecas or {}) do apagar(p.obj) end
    equips[id], infos['e' .. id] = nil, nil
end

-- pecas da irrigacao presas ao equipamento: { [nome] = { obj, m } }. quer = modelo ou nil
local function peca(e, nome, quer, d, h, solido)
    local p = e.pecas[nome]
    if p and p.m ~= quer then apagar(p.obj) e.pecas[nome], p = nil, nil end
    if quer and not p then
        local o = objeto(quer, d.x, d.y, d.z, h)
        if o then
            if not solido then SetEntityCollision(o, false, false) end
            e.pecas[nome] = { obj = o, m = quer }
        end
    end
end
local function pecasDe(e, d)
    e.pecas = e.pecas or {}
    local A, X, r = C.Equip.aspersor, C.Equip[d.t], d.r or 0
    if d.t == 'tanque' then   -- descida da mangueira, uma por rosca em uso
        peca(e, 'tampa1', (r & 1) ~= 0 and X.saida.prop or nil, d, d.h)
        peca(e, 'tampa2', (r & 2) ~= 0 and X.saida.prop or nil, d, d.h + 180.0)
    elseif d.t == 'aspersor' then
        peca(e, 'cabeca', A.cabeca, d, d.h)
        peca(e, 'braco', A.braco, d, d.h)
    elseif X.irrigador then
        local c = { x = d.x, y = d.y, z = d.z + (X.piso or 0.0) }
        peca(e, 'torre', d.i and A.base or nil, c, d.h, true)
        peca(e, 'cabeca', d.i and A.cabeca or nil, c, d.h)
        peca(e, 'braco', d.i and A.braco or nil, c, d.h)
        peca(e, 'mang', d.i and d.g and (d.g > 0 and X.irrigador.d or X.irrigador.e) or nil, d, d.h)
    end
    if d.t == 'resina' then   -- quem mexe e o moverResina
        peca(e, 'placa', X.placa, d, d.h)
        peca(e, 'alavanca', X.alavanca, d, d.h)
    end
    if X.manivela then   -- separador e triturador de cogumelos: quem mexe e o Sep.mover
        peca(e, 'manivela', X.manivela, d, d.h)
        e.b = d.b
    end
    if d.t == 'lampada' then   -- quem gira e inclina e o mirarCabeca, na mesma hora da luz
        peca(e, 'braco', X.braco, d, d.h)
        peca(e, 'cabeca', X.cabeca, d, d.h)
        peca(e, 'aceso', d.a and X.aceso or nil, d, d.h)
        if GetGameTimer() > (e.segura or 0) then e.mira = d.m or X.mira end
    end
    if X.porta then   -- frente da estufa: enrolada ou fechada (so a fechada tem colisao)
        peca(e, 'frente', d.f and X.porta or X.rolo, d, d.h, d.f == true)
    end
    -- jorra se o reservatorio dele tem agua
    e.jorra = d.t == 'aspersor' and d.a == true or (d.i == true and d.w == true)
end

-- Lampada: braco e cabeca vao ate a mira aos poucos. Devolve true enquanto mexe, e a dobradica e a direcao do feixe.
local function mirarCabeca(id, e)
    local X, p = C.Equip.lampada, e.pecas or {}
    local cab = p.cabeca and p.cabeca.obj
    if not cab or not e.mira or not DoesEntityExist(cab) then return false end
    local quer = mirando and mirando.id == id and mirando.m or e.mira
    local g, i = e.mg or quer.g + 0.0, e.mi or quer.i + 0.0
    local dg = (quer.g - g + 180.0) % 360.0 - 180.0   -- pelo lado mais curto
    local k = math.min(1.0, GetFrameTime() * 9.0)
    local mexe = math.abs(dg) > 0.2 or math.abs(quer.i - i) > 0.2
    if mexe then g, i = (g + dg * k) % 360.0, i + (quer.i - i) * k else g, i = quer.g + 0.0, quer.i + 0.0 end
    e.mg, e.mi = g, i
    local h = (e.h or 0.0) + g
    local b = GetEntityCoords(e.obj)
    local fx, fy = L.girar(0.0, -1.0, h)
    local eixo = vector3(b.x + fx * X.eixo.frente, b.y + fy * X.eixo.frente, b.z + X.eixo.z)
    local s = math.sin(math.rad(i))
    local dir = vector3(fx * s, fy * s, -math.cos(math.rad(i)))
    local ace = p.aceso and p.aceso.obj
    local sig = ('%.2f|%.2f|%s|%s'):format(g, i, cab, ace)
    if sig ~= e.pose then
        e.pose = sig
        if p.braco then SetEntityHeading(p.braco.obj, h) end
        for _, o in ipairs({ cab, ace }) do
            SetEntityCoordsNoOffset(o, eixo.x, eixo.y, eixo.z, false, false, false)
            SetEntityRotation(o, -i, 0.0, h, 2, true)
        end
    end
    return mexe, eixo, dir
end

-- ------------------------------------------------------------------ prensa trabalhando (spec §22)
-- O servidor diz quem puxa e qual a puxada (GlobalState.d11DrogasPrensa); cada cliente anima a sua copia da prensa e poe a forma, os
-- buds e o tijolo. So quem puxa anima o proprio jogador (essa animacao o jogo ja manda para todos).
local prensas = {}   -- id -> { v = estado, t0 = quando a etapa comecou aqui, x = 0..1 da alavanca (so para quem aperta o E) }

limparPrensa = function(e)   -- tira forma, buds e tijolo e volta a alavanca para cima
    local pr = e.pr
    if not pr then return end
    e.pr = nil
    apagar(pr.forma); apagar(pr.tijolo)
    for _, b in ipairs(pr.buds) do apagar(b.obj) end
    local A = C.Equip.prensa.anim
    if pr.toca and DoesEntityExist(e.obj) then StopEntityAnim(e.obj, A.prensa, A.dict, 1000.0) end
end

local function dicionario(d)
    RequestAnimDict(d)
    local ate = GetGameTimer() + 3000
    while not HasAnimDictLoaded(d) and GetGameTimer() < ate do Wait(0) end
    return HasAnimDictLoaded(d)
end

-- Cria o que falta para o estado p. Pode esperar o modelo: confere depois se ainda vale. false = mudou no meio.
local function montarPrensa(id, e, p)
    local X, h = C.Equip.prensa, e.h or 0.0
    local pr = e.pr
    if pr and (pr.fim ~= (p.v.fim == true) or pr.c ~= p.v.c and not pr.fim) then limparPrensa(e) pr = nil end
    if pr then return true end
    pr = { buds = {}, fim = p.v.fim == true, c = p.v.c }
    e.pr = pr
    local function por(model, x, y, z)   -- no espaco da prensa
        local c = GetOffsetFromEntityInWorldCoords(e.obj, x, y, X.mesa + z)
        local o = objeto(model, c.x, c.y, c.z, h)
        if o and (e.pr ~= pr or equips[id] ~= e) then apagar(o) return nil end   -- recolheram ou cancelaram enquanto carregava
        if o then SetEntityCollision(o, false, false) prenderSala(o) end
        return o, c
    end
    if pr.fim then pr.tijolo = por(X.tijolo.prop, X.forma.x, 0.0, X.tijolo.z) return e.pr == pr end
    pr.forma = por(X.forma.prop, X.forma.x, 0.0, 0.0)
    for i = 0, 11 do   -- 4 x 3 em pe, meio tortos, enchendo a forma ate a borda
        if e.pr ~= pr then return false end
        local o, c = por('d11_drogas_bud_' .. p.v.c, X.forma.x + (i % 4 - 1.5) * 0.05, 0.024 + (i // 4 - 1) * 0.036, 0.082 + (i * 7 % 3) * 0.008)
        if o then
            SetEntityRotation(o, (i * 37 % 30) - 15.0, (i * 53 % 30) - 15.0, h + i * 77.0, 2, true)
            pr.buds[#pr.buds + 1] = { obj = o, x = c.x, y = c.y, z = c.z }
        end
    end
    return e.pr == pr
end

-- O jogador que puxa, visto por outro: a velocidade da animacao nao viaja na rede, entao o braco dele segue a alavanca daqui.
local function bracoDoOutro(p, s)
    local pl, A = GetPlayerFromServerId(p.v.s), C.Equip.prensa.anim
    local ped = pl and pl ~= -1 and GetPlayerPed(pl) or 0
    if ped == 0 or not IsEntityPlayingAnim(ped, A.dict, A.jogador, 3) then return end
    local dur = GetAnimDuration(A.dict, A.jogador)
    if dur <= 0.0 then return end
    SetEntityAnimSpeed(ped, A.dict, A.jogador, 0.0)
    SetEntityAnimCurrentTime(ped, A.dict, A.jogador, s / dur)
end

-- Um quadro: a alavanca e o prato no segundo certo do clipe; o prato empurra os buds, que ficam amassados.
local function moverPrensa(e, p)
    local X, pr = C.Equip.prensa, e.pr
    local A = X.anim
    if pr.fim then return end
    if not pr.toca then
        if not dicionario(A.dict) or e.pr ~= pr or not DoesEntityExist(e.obj) then return end
        PlayEntityAnim(e.obj, A.prensa, A.dict, 1000.0, false, true, false, 0.0, 0)
        SetEntityAnimSpeed(e.obj, A.dict, A.prensa, 0.0)
        pr.toca, pr.dur = true, GetAnimDuration(A.dict, A.prensa)
        return
    end
    local outro = p.v.n == 1 and p.v.r and p.v.s ~= GetPlayerServerId(PlayerId())
    if outro then p.x = L.prensaVista(X.aperto, p.v.r, GetGameTimer() - (p.rt or p.t0)) end
    local s = L.prensaEm(A, GetGameTimer() - p.t0, p.v.n, p.x)
    if outro then bracoDoOutro(p, s) end
    if pr.dur > 0.0 then SetEntityAnimCurrentTime(e.obj, A.dict, A.prensa, s / pr.dur) end
    local osso = GetEntityBoneIndexByName(e.obj, X.placa)
    if osso == -1 then return end
    local prato = GetWorldPositionOfEntityBone(e.obj, osso).z
    for _, b in ipairs(pr.buds) do
        if b.z + 0.06 > prato then
            b.z = prato - 0.06
            SetEntityCoordsNoOffset(b.obj, b.x, b.y, b.z, false, false, false)
        end
    end
end

local function nuiForca(m) m.action = 'forca' SendNUIMessage(m) end

-- Apertar o E ate a alavanca encostar embaixo. Quem confere o tempo e entrega o tijolo e o servidor.
local function quadroForca(id, p, f)
    local P, t = C.Equip.prensa.aperto, GetGameTimer()
    DisableAllControlActions(0)
    Pad.ler(f, t)
    for _, k in ipairs({ 1, 2, 249 }) do EnableControlAction(0, k, true) end   -- olhar em volta e falar
    if f.res then return end
    local tocou, n = false, #P.fundo
    if f.volta then   -- entre as rodadas: a alavanca sobe sozinha e os toques nao contam
        local k = math.min(1.0, (t - f.volta) / P.volta)
        f.x = 1.0 - k * k * (3.0 - 2.0 * k)
        p.x = P.fundo[f.rod] * f.x
        if k >= 1.0 then f.volta, f.rod, f.x, f.t0 = nil, f.rod + 1, 0.0, t end
    else
        tocou = Pad.aperta(f)
        if tocou then Pad.vibra(f, 40, 70) end
        f.x = L.apertar(P, f.rod, f.x, GetFrameTime(), tocou)
        p.x = P.fundo[f.rod] * f.x
        if f.x >= 1.0 then Pad.vibra(f, 160, 160) if f.rod >= n then f.res = 'ok' else f.volta = t TriggerServerEvent('d11_drogas:forca', tonumber(id), 'r' .. f.rod + 1) end end
    end
    if f.res then   -- acabou neste quadro
    elseif t - f.t0 > P.limite * 1000 then f.res = 'tempo'
    elseif Pad.voltar(IsDisabledControlJustPressed) then f.res = 'sair' end
    nuiForca({ on = true, pad = f.pad, x = f.x, toque = tocou, res = f.res, rod = f.rod, de = n, volta = f.volta ~= nil, falta = f.volta and 1.0 or 1.0 - (t - f.t0) / (P.limite * 1000) })
    if f.res then TriggerServerEvent('d11_drogas:forca', tonumber(id), f.res) end
end

-- Quem puxa: anda ate o lugar do operador e toca o clipe no mesmo segundo da prensa (o jogo copia para os outros).
-- Chegou na forma: comeca o aperto do E, e a alavanca e o braco descem juntos conforme ele enche.
local function operarPrensa(id, p)
    local A = C.Equip.prensa.anim
    local function vale() return prensas[id] == p and p.v.s == GetPlayerServerId(PlayerId()) end
    CreateThread(function()
        local eu = { id = id, x = 0.0, rod = 1 }
        forca = eu
        Pad.abre(eu)
        local function fim()
            if forca == eu then forca = nil end
            nuiForca({ on = false })
            Pad.fecha(eu)
        end
        local ate = GetGameTimer() + 3000
        while vale() and not (equips[id] and DoesEntityExist(equips[id].obj)) and GetGameTimer() < ate do Wait(50) end
        local e = equips[id]
        if not vale() or not e or not dicionario(A.dict) then
            if vale() then TriggerServerEvent('d11_drogas:forca', tonumber(id), 'sair') end
            return fim()
        end
        local h = (e.h or 0.0) + A.giro
        local alvo = GetOffsetFromEntityInWorldCoords(e.obj, A.onde[1], A.onde[2], A.onde[3])
        local function longe() local d = GetEntityCoords(PlayerPedId()) - alvo return math.sqrt(d.x * d.x + d.y * d.y) end
        if longe() > 0.15 then
            TaskGoStraightToCoord(PlayerPedId(), alvo.x, alvo.y, alvo.z, 1.0, 2500, h, 0.1)
            ate = GetGameTimer() + 2500
            while vale() and longe() > 0.15 and GetGameTimer() < ate do Wait(50) end
        end
        if not vale() then Pose.limpar() return fim() end
        if longe() > 0.6 then   -- parede ou algo no lugar do operador: puxa de onde esta, virado para a prensa (nada de atravessar)
            local c, o = GetEntityCoords(PlayerPedId()), GetEntityCoords(e.obj)
            alvo, h = c, GetHeadingFromVector_2d(o.x - c.x, o.y - c.y)
        end
        if p.v.n == 1 then p.t0 = GetGameTimer() end   -- a caminhada nao conta
        local dur, desde, feito = GetAnimDuration(A.dict, A.jogador), nil, nil
        while vale() do
            local ped = PlayerPedId()
            if p.v.n == 1 and not eu.t0 and GetGameTimer() - p.t0 > (A.chega[2] - A.chega[1]) * 1000 then eu.t0 = GetGameTimer() TriggerServerEvent('d11_drogas:forca', tonumber(id), 'r1') end   -- r1..r3: os outros veem a alavanca
            if p.v.n == 1 and not eu.res and Pose.impedido() then   -- caiu ou foi algemado: larga (os buds continuam com ele)
                eu.res = 'sair'
                TriggerServerEvent('d11_drogas:forca', tonumber(id), 'sair')
            end
            if eu.t0 and p.v.n == 1 then quadroForca(id, p, eu) end
            local s, k = L.prensaEm(A, GetGameTimer() - p.t0, p.v.n, p.x)
            if Pose.impedido() then feito = nil
            elseif dur > 0.0 then
                if k ~= feito or GetGameTimer() - desde > 700 and not IsEntityPlayingAnim(ped, A.dict, A.jogador, 3) then
                    feito, desde = k, GetGameTimer()
                    TaskPlayAnimAdvanced(ped, A.dict, A.jogador, alvo.x, alvo.y, alvo.z, 0.0, 0.0, h, 4.0, 4.0, -1, 2, s / dur, 2, 0)
                elseif k == 'aperta' and IsEntityPlayingAnim(ped, A.dict, A.jogador, 3) then   -- o braco para onde a alavanca esta
                    SetEntityAnimSpeed(ped, A.dict, A.jogador, 0.0)
                    SetEntityAnimCurrentTime(ped, A.dict, A.jogador, s / dur)
                end
            end
            Wait(0)
        end
        if desde then StopAnimTask(PlayerPedId(), A.dict, A.jogador, 2.0) end
        fim()
    end)
end

local prensaRoda = false
local function rodarPrensas()   -- um laco so, enquanto houver prensa em uso
    if prensaRoda then return end
    prensaRoda = true
    CreateThread(function()
        while next(prensas) do
            local perto, ids = false, {}
            for id in pairs(prensas) do ids[#ids + 1] = id end   -- montar espera modelo: a tabela pode mudar no meio
            for _, id in ipairs(ids) do
                local p, e = prensas[id], equips[id]
                if p and e and DoesEntityExist(e.obj) then
                    perto = true
                    if montarPrensa(id, e, p) and prensas[id] == p then moverPrensa(e, p) end
                end
            end
            Wait(perto and 0 or 500)
        end
        RemoveAnimDict(C.Equip.prensa.anim.dict)
        prensaRoda = false
    end)
end

local function estadoPrensas(t)
    t = type(t) == 'table' and t or {}
    for id in pairs(prensas) do
        if not t[id] then
            prensas[id] = nil
            if equips[id] then limparPrensa(equips[id]) end
        end
    end
    for id, v in pairs(t) do
        local p = prensas[id]
        if not p or p.v.s ~= v.s or p.v.n ~= v.n or p.v.fim ~= v.fim then
            local mesmo = p and not v.fim and p.v.s == v.s
            if mesmo then p.v, p.t0 = v, GetGameTimer()   -- prensou: a alavanca volta, sem recriar nada
            else
                p = { v = v, t0 = GetGameTimer(), rt = GetGameTimer() }
                prensas[id] = p
                if v.s == GetPlayerServerId(PlayerId()) then operarPrensa(id, p) end
            end
        elseif p.v.r ~= v.r then p.v, p.rt = v, GetGameTimer() end   -- so mudou a rodada
    end
    if next(prensas) then rodarPrensas() end
end
AddStateBagChangeHandler('d11DrogasPrensa', 'global', function(_, _, v) estadoPrensas(v) end)
CreateThread(function() Wait(1000) estadoPrensas(GlobalState.d11DrogasPrensa) end)   -- entrei com alguem prensando

-- ------------------------------------------------------------------ maquina de resina
-- GlobalState.d11DrogasResina diz quem opera; cada cliente fecha a placa, acende o visor e mostra buds e resina na copia dele.
local resinas = {}   -- id -> estado do servidor
limparResina = function(e)   -- solta o que esta em cima da placa
    for _, o in ipairs(e.carga or {}) do apagar(o) end
    e.carga, e.cargaSig = nil, nil
end
local function moverResina(id, e)
    local X, v, p = C.Equip.resina, resinas[id], e.pecas or {}
    local d = { x = e.x, y = e.y, z = e.z }
    peca(e, 'visor', v and v.s and X.visor or nil, d, e.h)
    local quer = v and v.s and 1.0 or 0.0
    local f = e.fecha or 0.0
    if f ~= quer then
        local passo = GetFrameTime() / 1.4
        f = f < quer and math.min(quer, f + passo) or math.max(quer, f - passo)
        e.fecha = f
    end
    local placa, alav = p.placa and p.placa.obj, p.alavanca and p.alavanca.obj
    local sig = ('%.3f|%s|%s'):format(f, placa, alav)
    if sig ~= e.poseR and placa and alav then
        e.poseR = sig
        local s = f * f * (3.0 - 2.0 * f)
        local a = GetOffsetFromEntityInWorldCoords(e.obj, 0.0, 0.0, -X.desceZ * s)
        SetEntityCoordsNoOffset(placa, a.x, a.y, a.z, false, false, false)
        a = GetOffsetFromEntityInWorldCoords(e.obj, X.eixo[1], X.eixo[2], X.eixo[3])
        SetEntityCoordsNoOffset(alav, a.x, a.y, a.z, false, false, false)
        SetEntityRotation(alav, X.giro * s, 0.0, e.h or 0.0, 2, true)
    end
    -- em cima da placa: os buds ate ela fechar; no fim, a resina
    local carga = v and ((v.s or v.previa) and f < 0.6 and v.c or v.fim and v.fim ~= 'queimou' and 'resina') or nil
    local quantos = carga and (carga == 'resina' and 1 or v.previa or 3) or 0
    local csig = carga and carga .. quantos
    if csig ~= e.cargaSig then
        limparResina(e)
        e.cargaSig = csig
        for i = 1, quantos do
            local c = GetOffsetFromEntityInWorldCoords(e.obj, X.mesa[1] + (carga == 'resina' and 0.0 or (i - 2) * 0.026), X.mesa[2], X.mesa[3])
            local o = objeto(carga == 'resina' and 'd11_drogas_resina' or 'd11_drogas_bud_' .. carga, c.x, c.y, c.z, (e.h or 0.0) + i * 40.0)
            if o and (e.cargaSig ~= csig or equips[id] ~= e) then apagar(o) return end   -- mudou enquanto carregava
            if o then
                SetEntityCollision(o, false, false) prenderSala(o)
                e.carga = e.carga or {}
                e.carga[#e.carga + 1] = o
            end
        end
    end
    if v and v.fim == 'queimou' and not v.fumou then
        v.fumou = true
        RequestNamedPtfxAsset('core')
        if HasNamedPtfxAssetLoaded('core') then
            local c = GetOffsetFromEntityInWorldCoords(e.obj, X.mesa[1], X.mesa[2], X.mesa[3])
            UseParticleFxAsset('core')
            local fx = StartParticleFxLoopedAtCoord('ent_amb_steam', c.x, c.y, c.z, 0.0, 0.0, 0.0, 0.4, false, false, false, false)
            SetTimeout(X.fica - 1000, function() StopParticleFxLooped(fx, false) end)
        end
    end
    if v and v.s and #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(e.obj)) < 4.0 then   -- numero no visor
        local c = GetOffsetFromEntityInWorldCoords(e.obj, X.tela[1], X.tela[2], X.tela[3])
        local ok, sx, sy = GetScreenCoordFromWorldCoord(c.x, c.y, c.z)
        if ok then
            SetTextFont(4) SetTextScale(0.0, 0.24) SetTextCentre(true) SetTextColour(93, 255, 143, 255)
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(tostring(math.floor(calor and calor.id == id and calor.x.T or v.T or 0)))
            EndTextCommandDisplayText(sx, sy - 0.009)
        end
    end
    return v ~= nil or f > 0.0
end
CreateThread(function()
    while true do
        local vivo, ids = false, {}
        for id, e in pairs(equips) do if e.t == 'resina' then ids[#ids + 1] = id end end   -- moverResina pode esperar modelo
        for _, id in ipairs(ids) do
            local e = equips[id]
            if e and DoesEntityExist(e.obj) then
                local ok, r = pcall(moverResina, id, e)
                if not ok then print('[d11_drogas] resina: ' .. tostring(r)) elseif r then vivo = true end
            end
        end
        Wait(vivo and 0 or 400)
    end
end)

-- Eu na maquina: o jogo e o Corte do d11_lockgames com calor, ao lado dela. Manda a zona e o fim; quem conta o tempo e da a resina e o servidor.
local function operarResina(id)
    if calor then return end
    local e, X = equips[id], C.Equip.resina
    local eu = { id = id, x = L.calorNovo(X), z = 'off' }
    calor = eu   -- o cartao some sozinho enquanto eu opero
    Pad.abre(eu)
    if e then eu.pose = Pose.comecar(GetEntityCoords(e.obj), { pe = { 'amb@prop_human_bbq@male@idle_a', 'idle_b' }, chao = Pose.MEXER.chao }) end
    CreateThread(function()
        local ult, manda = GetGameTimer(), 0
        while calor == eu do
            local t = GetGameTimer()
            if not eu.fim and Pose.impedido() then eu.fim = 'sair' end
            local diz = eu.fim or eu.z
            if diz ~= eu.disse or t >= manda then   -- repete a cada meio segundo: se um aviso se perder, o seguinte acerta
                eu.disse, manda = diz, t + 500
                TriggerServerEvent('d11_drogas:calor', tonumber(id), diz)
            end
            L.calor(X, eu.x, eu.z, (t - ult) / 1000)   -- so o numero do visor
            ult = t
            Wait(0)
        end
        if not eu.acabou then exports.d11_lockgames:Stop('corte') end   -- o servidor encerrou com o jogo ainda na tela
        Pose.fim(eu.pose)
        Pad.fecha(eu)
    end)
    CreateThread(function()
        local onde = e and GetOffsetFromEntityInWorldCoords(e.obj, X.mesa[1], X.mesa[2], X.mesa[3])
        local ok, passou, por, x = pcall(function() return exports.d11_lockgames:Play(X.jogo, 'corte', { coords = onde }) end)
        eu.acabou = true
        if not ok then print('[d11_drogas] resina: ' .. tostring(passou)) end
        eu.fim = eu.fim or ok and (passou == true and 'pronto' or type(x) == 'table' and x.broke and 'queimou' or por == 'timeout' and 'tempo') or 'sair'
    end)
end
AddEventHandler('d11_lockgames:state', function(s)
    if type(s) ~= 'table' or s.game ~= 'corte' or not C.Equip.resina.graus[s.zone] then return end
    if calor then calor.z = s.zone elseif Sep.eu then Sep.eu.z = s.zone end
end)
local function estadoResinas(t)
    t = type(t) == 'table' and t or {}
    for id, v in pairs(t) do
        local velho = resinas[id]
        if velho and velho.fumou and velho.fim == v.fim then v.fumou = true end
        resinas[id] = v
        if v.s == GetPlayerServerId(PlayerId()) and not (velho and velho.s == v.s) then operarResina(id) end
    end
    for id in pairs(resinas) do if not t[id] then resinas[id] = nil end end
    if calor and not (resinas[calor.id] and resinas[calor.id].s) then calor = nil end   -- acabou
end
AddStateBagChangeHandler('d11DrogasResina', 'global', function(_, _, v) estadoResinas(v) end)
CreateThread(function() Wait(1000) estadoResinas(GlobalState.d11DrogasResina) end)

-- ------------------------------------------------------------------ separador de galhos (spec §23.11)
-- GlobalState.d11DrogasSeparador diz quem gira; cada cliente roda a manivela, puxa o galho e enche a bandeja na copia dele.
Sep.ritmo = { under = 0.5, ['in'] = 1.0, over = 1.6 }
function Sep.mover(id, e)
    local X, v = C.Equip[e.t], Sep.est[id]
    local eu = Sep.eu and Sep.eu.id == id and Sep.eu or nil
    local ritmo = eu and Sep.ritmo[eu.z] or not eu and v and v.g and 1.0 or 0.0   -- a manivela anda com a forca de quem gira
    if ritmo > 0.0 then e.volta, e.galhoT = (e.volta or 0.0) + GetFrameTime() * X.giro * ritmo, (e.galhoT or 0.0) + GetFrameTime() * ritmo end
    local man = e.pecas and e.pecas.manivela and e.pecas.manivela.obj
    local volta = e.volta or 0.0
    if man and (volta ~= e.voltaFeita or man ~= e.voltaObj) then
        local p = GetOffsetFromEntityInWorldCoords(e.obj, X.eixo[1], X.eixo[2], X.eixo[3])
        SetEntityCoordsNoOffset(man, p.x, p.y, p.z, false, false, false)
        SetEntityRotation(man, (volta + 180.0) % 360.0 - 180.0, 0.0, e.h or 0.0, 2, true)
        e.voltaFeita, e.voltaObj = volta, man
    end
    if v and v.s then Sep.mao(e, v, eu, volta) end
    -- galho entrando pelo furo (ou, no painel, o que esta escolhido)
    local quer = v and v.c and (X.entraProp and X.entraProp:format(v.c) or 'd11_drogas_galho_' .. v.c .. '_seco') or nil
    if e.galho and e.galhoM ~= quer then apagar(e.galho) e.galho, e.galhoM, e.galhoT = nil, nil, nil end
    if quer and not e.galho then
        local o = objeto(quer, e.x, e.y, e.z, e.h or 0.0)
        if o and (equips[id] ~= e or not Sep.est[id] or e.galho) then apagar(o) return true end   -- mudou enquanto carregava
        if o then SetEntityCollision(o, false, false) prenderSala(o)
            SetEntityRotation(o, X.desce and 0.0 or -90.0, 0.0, e.h or 0.0, 2, true)   -- o galho pendurado aponta para baixo; aqui, para a frente
            e.galho, e.galhoM, e.galhoT, e.galhoE = o, quer, 0.0, eixos(o)
        end
    end
    local perto = #(GetEntityCoords(PlayerPedId()) - vector3(e.x, e.y, e.z)) < X.ver   -- o jogo desfaz a escala: reaplica a cada frame, so de perto
    if e.galho then
        local s = ((e.galhoT or 0.0) % X.porGalho) / X.porGalho * X.entra
        local p = GetOffsetFromEntityInWorldCoords(e.obj, X.furo[1], X.furo[2] + (X.desce and 0.0 or s), X.furo[3] + (X.desce and X.entra - s or 0.0))   -- desce = cai de cima (triturador)
        e.galhoE[4] = p
        SetEntityVisible(e.galho, perto, false)
        escalarProp(e.galho, e.galhoE, X.escala)
    end
    -- bandeja
    local b = v and v.b or e.b or {}
    local sig = table.concat(b, ',')
    if sig ~= (e.cargaSig or '') then
        e.carga = e.carga or {}
        for i = #e.carga, 1, -1 do   -- so troca o que mudou: a bandeja nao pisca a cada galho
            if not b[i] or e.carga[i].cor ~= b[i] then apagar(e.carga[i].obj) table.remove(e.carga, i) end
        end
        for i = #e.carga + 1, #b do
            local cx, cy = (i - 1) % 6 - 2.5, (i - 1) // 6 % 3 - 1
            local p = GetOffsetFromEntityInWorldCoords(e.obj, X.fundo[1] + cx * X.passo[1], X.fundo[2] + cy * X.passo[2], X.fundo[3])
            local o = objeto('d11_drogas_bud_' .. b[i], p.x, p.y, p.z, (e.h or 0.0) + i * 67.0)
            if o and equips[id] ~= e then apagar(o) return true end
            if not o then break end
            SetEntityCollision(o, false, false) prenderSala(o)
            e.carga[#e.carga + 1] = { obj = o, cor = b[i], m = eixos(o) }
        end
        e.cargaSig = sig
    end
    for _, c in ipairs(e.carga or {}) do
        if c.ve ~= perto then c.ve = perto SetEntityVisible(c.obj, perto, false) end
        if perto then escalarProp(c.obj, c.m, X.escala) end
    end
    return v ~= nil or perto and #b > 0
end
-- A mao direita de quem gira segue o cabo da manivela (SET_IK_TARGET dura um quadro; mesmas opcoes do interact_press do whip_core).
function Sep.mao(e, v, eu, volta)
    local X, ped = C.Equip[e.t], nil
    if eu then ped = eu.pronto and PlayerPedId()
    else
        local pl = GetPlayerFromServerId(v.s)
        ped = pl and pl ~= -1 and GetPlayerPed(pl)
        if ped and (ped == 0 or GetEntitySpeed(ped) > 0.3) then ped = nil end   -- ainda andando ate a maquina
    end
    if not ped or IsEntityDead(ped) or IsPedRagdoll(ped) then return end
    local a = math.rad(volta + (X.fase or 0.0))
    local p = GetOffsetFromEntityInWorldCoords(e.obj, X.eixo[1] + X.punho[1], X.eixo[2] - math.sin(a) * X.punho[2], X.eixo[3] + math.cos(a) * X.punho[2])
    local pp = GetEntityCoords(ped)
    if #(pp - p) > 1.4 then return end
    if X.recua and pp.z - e.z <= 0.6 then   -- maquina na altura da mesa, eu em pe (no chao fica como era)
        local f = GetEntityForwardVector(ped)
        p = vector3(p.x - f.x * X.recua, p.y - f.y * X.recua, p.z + 0.02)
        local F = X.firma
        local m = GetOffsetFromEntityInWorldCoords(e.obj, F[1], F[2], F[3])
        SetIkTarget(ped, 3, 0, -1, m.x + (-f.x * 0.6 - f.y * 0.8) * F[4], m.y + (-f.y * 0.6 + f.x * 0.8) * F[4], m.z, 0, 100, 100)
    end
    SetIkTarget(ped, 4, 0, -1, p.x, p.y, p.z, 0, 100, 100)
end
-- Lugar livre para girar: do lado da manivela; com mesa ou parede ali, na frente. nil = os dois ocupados.
function Sep.lugar(e, ped)
    local z = GetEntityCoords(ped).z
    for _, l in ipairs(C.Equip[e.t].lugares) do
        local p = GetOffsetFromEntityInWorldCoords(e.obj, l[1], l[2], 0.0)
        local raio = StartShapeTestCapsule(p.x, p.y, z - 0.45, p.x, p.y, z + 0.45, 0.2, 1 + 16, ped, 7)
        local st, bateu = GetShapeTestResult(raio)
        while st == 1 do Wait(0) st, bateu = GetShapeTestResult(raio) end
        if not bateu or bateu == 0 then return vector3(p.x, p.y, z), (e.h or 0.0) + l[3] end
    end
end
function Sep.limpar(e)
    apagar(e.galho)
    for _, c in ipairs(e.carga or {}) do apagar(c.obj) end
    e.galho, e.galhoM, e.carga, e.cargaSig = nil, nil, nil, nil
end
CreateThread(function()
    while true do
        local vivo, ids = false, {}
        for id, e in pairs(equips) do if C.Equip[e.t] and C.Equip[e.t].manivela then ids[#ids + 1] = id end end   -- Sep.mover pode esperar modelo
        for _, id in ipairs(ids) do
            local e = equips[id]
            if e and DoesEntityExist(e.obj) then
                local ok, r = pcall(Sep.mover, id, e)
                if not ok then print('[d11_drogas] maquina: ' .. tostring(r)) elseif r then vivo = true end
            end
        end
        Wait(vivo and 0 or 400)
    end
end)

-- Eu na manivela: o jogo e o Corte do d11_lockgames como forca de girar, ao lado dela. Manda a zona e o fim; o servidor conta o tempo.
function Sep.operar(id)
    if Sep.eu then return end
    local eu = { id = id, z = 'off' }
    local function XX() local e = equips[id] return e and C.Equip[e.t].manivela and C.Equip[e.t] or C.Equip.separador end   -- separador ou triturador
    Sep.eu = eu
    Pad.abre(eu)
    CreateThread(function()
        local e, ped, lim = equips[id], PlayerPedId(), GetGameTimer() + 3000
        while Sep.eu == eu and not (e and DoesEntityExist(e.obj)) and GetGameTimer() < lim do Wait(50) e = equips[id] end
        if not e or not DoesEntityExist(e.obj) then eu.fim = 'sair' return end
        local c = GetEntityCoords(e.obj)
        local alvo, h = Sep.lugar(e, ped)
        local function longe() local d = GetEntityCoords(ped) - alvo return math.sqrt(d.x * d.x + d.y * d.y) end
        if alvo and Sep.eu == eu then
            TaskGoStraightToCoord(ped, alvo.x, alvo.y, alvo.z, 1.0, 2500, h, 0.1)
            local ate = GetGameTimer() + 2500
            while Sep.eu == eu and longe() > 0.12 and GetGameTimer() < ate do Wait(50) end
            if Sep.eu == eu and longe() < 0.3 then TaskAchieveHeading(ped, h, 500) Wait(500) else alvo = nil end
        end
        if not alvo and Sep.eu == eu then TaskTurnPedToFaceCoord(ped, c.x, c.y, c.z, 700) Wait(700) end   -- sem lugar: gira de onde esta
        local A = XX().anim
        local a = GetEntityCoords(ped).z - c.z > 0.6 and A.chao or A.mesa
        if Sep.eu == eu then eu.pose = Pose.comecar(nil, a) end   -- ja esta virado
        eu.pronto = true
        local v, X = Sep.est[id], XX()
        if Sep.eu ~= eu or eu.fim or not v then return end
        local n = v.n or 1
        local onde = GetOffsetFromEntityInWorldCoords(e.obj, X.eixo[1], X.eixo[2], X.eixo[3])
        eu.joga = true
        local ok, passou, por, x = pcall(function() return exports.d11_lockgames:Play(X.jogo, 'corte', { coords = onde, cutMs = n * X.porGalho * 1000, pecas = n }) end)
        eu.acabou = true
        if not ok then print('[d11_drogas] manivela: ' .. tostring(passou)) end
        eu.fim = eu.fim or ok and (passou == true and 'pronto' or type(x) == 'table' and x.broke and 'travou' or por == 'timeout' and 'tempo') or 'sair'
    end)
    CreateThread(function()
        local manda = 0
        while Sep.eu == eu do
            local t = GetGameTimer()
            if not eu.joga then   -- andando ate a maquina: o Play ainda nao segura os controles
                DisableAllControlActions(0)
                for _, k in ipairs({ 1, 2, 249 }) do EnableControlAction(0, k, true) end
                if not eu.fim and Pad.voltar(IsDisabledControlJustPressed) then eu.fim = 'sair' end
            end
            if not eu.fim and Pose.impedido() then eu.fim = 'sair' end
            local diz = eu.fim or eu.z
            if diz ~= eu.disse or t >= manda then   -- repete a cada meio segundo: se um aviso se perder, o seguinte acerta
                eu.disse, manda = diz, t + 500
                TriggerServerEvent('d11_drogas:girar', tonumber(id), diz)
            end
            Wait(0)
        end
        if eu.joga and not eu.acabou then exports.d11_lockgames:Stop('corte') end   -- o servidor encerrou com o jogo ainda na tela
        Pose.fim(eu.pose)
        Pad.fecha(eu)
    end)
end
function Sep.estado(t)
    t = type(t) == 'table' and t or {}
    for id, v in pairs(t) do
        local velho = Sep.est[id]
        Sep.est[id] = v
        if v.s == GetPlayerServerId(PlayerId()) and not (velho and velho.s == v.s) then
            Sep.operar(id)
        end
    end
    for id in pairs(Sep.est) do if not t[id] then Sep.est[id] = nil end end
    if Sep.eu and not (Sep.est[Sep.eu.id] and Sep.est[Sep.eu.id].s) then Sep.eu = nil end   -- acabou
end
AddStateBagChangeHandler('d11DrogasSeparador', 'global', function(_, _, v) Sep.estado(v) end)
CreateThread(function() Wait(1000) Sep.estado(GlobalState.d11DrogasSeparador) end)

local function desenharEquip(pos)
    local ee = doServidor.e
    for id in pairs(equips) do
        local d = ee[id]
        -- vaso com planta: quem desenha o vaso e a planta (spec §23.1)
        if not d or d.o or #(pos - vector3(d.x, d.y, d.z)) > VER + 10.0 then tirarEquip(id)
        else local e = equips[id] if e.x ~= d.x or e.y ~= d.y or e.z ~= d.z or e.h ~= d.h then tirarEquip(id) end end   -- mudou de lugar (forma do lab): refaz la
    end
    for id, d in pairs(ee) do
        local e = equips[id]
        if not e and C.Equip[d.t] and not d.o and #(pos - vector3(d.x, d.y, d.z)) <= VER then
            local o = objeto(C.Equip[d.t].base or C.Equip[d.t].prop, d.x, d.y, d.z, d.h)
            if o then
                e = { obj = o, t = d.t, h = d.h, x = d.x, y = d.y, z = d.z }
                equips[id] = e
                if not (d.t == 'vaso' and d.e) then promptEquip(id, o, d.t) end   -- vaso na estufa: pelo prompt dela
            end
        end
        if e then
            e.a, e.l, e.v, e.q, e.i, e.f, e.vz, e.aq = d.a, d.l, d.v, d.q, d.i, d.f, d.vz, d.aq
            pecasDe(e, d)
            if C.Equip[d.t].lab then DrogasLab.pecas(id, e, d) end
            if C.Equip[d.t].cog then DrogasCog.pecas(id, e, d) end
            local led = C.Equip[d.t].led   -- painel aceso da estufa: prop por cima do apagado
            if led and d.a and not e.led then
                e.led = objeto(led, d.x, d.y, d.z, d.h)
                if e.led then SetEntityCollision(e.led, false, false) end
            elseif e.led and not d.a then apagar(e.led); e.led = nil end
        end
    end
end

local function desenhar()
    local pos = GetEntityCoords(PlayerPedId())
    if Pose.instancia() ~= 0 then pos = vector3(pos.x, pos.y, pos.z - 10000.0) end   -- garagem ou guarda-volumes: o que esta na rua conta como longe
    local pp, vv = doServidor.p, doServidor.v
    for id in pairs(plantas) do
        local d = pp[id]
        local sig = d and sigDe(modelosPlanta(d))
        -- planta aberta no modo planta nao troca de modelo na hora (sarou, cresceu): fecharia a tela no meio; troca ao sair
        local presa = d and not d.m and insp and insp.id == id
        if not d or #(pos - vector3(d.x, d.y, d.z)) > VER + 10.0 or (sig ~= plantas[id].sig and not presa) then tirarPlanta(id) end
    end
    for id, d in pairs(pp) do
        local e = plantas[id]
        if not e and #(pos - vector3(d.x, d.y, d.z)) <= VER then
            local mp, mc = modelosPlanta(d)
            local base = objeto(mc, d.x, d.y, d.z, d.h)   -- a cova ou o vaso
            local cova, pote = not d.v and base or nil, d.v and base or nil
            if cova then SetEntityCollision(cova, false, false); assentarCova(cova, d.x, d.y, d.z, d.h) end
            local suf, quais = Drogas.camadas(d)
            for _, c in ipairs(mp and quais or {}) do carregar(mp .. '_k' .. c) end   -- tudo na memoria antes: aparece inteira
            local o = mp and base and objeto(mp .. suf, d.x, d.y, d.z + (pote and C.Props.terraVasoZ or 0.0), d.h)
            if o then SetEntityCollision(o, false, false) end
            if base then
                e = { obj = o, cam = {}, suf = suf, cova = cova, pote = pote, sig = sigDe(mp, mc), h = d.h, m = o and eixos(o) or nil,
                    nivel = cova and (d.a or 2) or nil }
                plantas[id] = e
                promptPlanta(id, o or base, d.e, d.v and not d.m, d.vs)
            end
        end
        if e then
            e.q = d.q
            local s = (e.obj and (d.s or 1.0) < 0.999) and d.s or nil
            e.s = s
            trocarTerra(id, e, d)
            if e.sig == sigDe(modelosPlanta(d)) then trocarCamadas(id, e, d) end   -- modelo segurado: as camadas esperam junto
            adoecer(e, d, pos)
        end
    end
    for id in pairs(varais) do
        local d = vv[id]
        if not d or #(pos - vector3(d.x, d.y, d.z)) > VER + 10.0 then tirarVaral(id) end
    end
    for id, d in pairs(vv) do
        local e = varais[id]
        if not e and #(pos - vector3(d.x, d.y, d.z)) <= VER then
            local o = objeto(C.Props.varal, d.x, d.y, d.z, d.h)
            if o then
                e = { obj = o, h = d.h, galhos = {}, cores = {}, segura = {} }
                varais[id] = e
                promptVaral(id, o)
            end
        end
        if e then galhosDoVaral(e, d) end
    end
    desenharEquip(pos)
    for _, e in pairs(plantas) do
        prenderSala(e.obj); prenderSala(e.cova); prenderSala(e.pote); prenderSala(e.terra)
        for _, f in ipairs(e.folhas or {}) do prenderSala(f.obj) end
        for _, o in pairs(e.cam) do prenderSala(o) end
    end
    for _, e in pairs(varais) do prenderSala(e.obj); for _, o in pairs(e.galhos) do prenderSala(o) end end
    for _, e in pairs(equips) do
        prenderSala(e.obj); prenderSala(e.led)
        for _, p in pairs(e.pecas or {}) do prenderSala(p.obj) end
    end
    -- as pecas da mangueira sao do whip_rope, que nao cuida de sala de MLO: sem isto somem dentro de casa
    if GetInteriorFromEntity(PlayerPedId()) ~= 0 then
        local tem = naMao ~= nil
        for _, e in pairs(equips) do tem = tem or e.t == 'tanque' or e.t == 'lab_exaustor' end
        if tem then
            local M = C.Equip.mangueira.look
            local U = C.Lab.duto.look   -- o duto do exaustor tem o mesmo problema
            local m1, m2, m3, m4 = joaat(M.model), joaat(M.modelNoShadow), joaat(U.model), joaat(U.modelNoShadow)
            for _, o in ipairs(GetGamePool('CObject')) do
                local m = GetEntityModel(o)
                if m == m1 or m == m2 or m == m3 or m == m4 then prenderSala(o) end
            end
        end
    end
end

-- Area do equipamento: grade colada no chao (L.grade). As alturas sao medidas uma vez, quando ela aparece; depois so desenha.
-- Mudou de lugar (feixe da lampada): a de antes fica na tela ate a nova ficar pronta.
local function medirGrade(e, raio, centro, k)
    local velha = e.grade and e.grade.d and e.grade or nil
    local g = { desde = velha and velha.desde or GetGameTimer(), raio = raio, k = k }
    if not velha then e.grade = g end
    e.medindo = true
    CreateThread(function()
        local n = 0
        local pronta = L.grade(raio, function(x, y, ref)
            n = n + 1
            if n % 40 == 0 then Wait(0) end   -- 40 medidas por quadro: a maior area fica pronta em uns 10 quadros
            local px, py, pz = centro.x + x, centro.y + y, centro.z + ref
            local ray = StartExpensiveSynchronousShapeTestLosProbe(px, py, pz + 1.0, px, py, pz - 2.5, 1, e.obj, 7)
            local _, hit, onde = GetShapeTestResult(ray)
            return hit == 1 and onde.z - centro.z or ref
        end)
        local function mundo(p) return vector3(centro.x + p.x, centro.y + p.y, centro.z + p.z + 0.04) end
        for _, l in ipairs(pronta.linhas) do l[1], l[2] = mundo(l[1]), mundo(l[2]) end
        for _, q in ipairs(pronta.cheios) do for k = 1, 4 do q[k] = mundo(q[k]) end end
        for _, a in ipairs(pronta.aro) do a[1], a[2] = mundo(a[1]), mundo(a[2]) end
        g.d = pronta
        if not velha then g.desde = GetGameTimer() end
        e.grade, e.medindo = g, nil
    end)
end
function Drogas.cliCartao() return cartaoAtual end   -- client/lab_ar.lua: olhando um equipamento do lab mostra o cheiro
local function desenharGrade(g, r, gg, b)
    if not g.d then return end
    local f = math.min(1.0, (GetGameTimer() - g.desde) / 250)   -- aparece aos poucos
    local fundo, aro = math.floor(26 * f), math.floor(190 * f)
    for _, q in ipairs(g.d.cheios) do   -- so se ve o lado em que os pontos giram contra o relogio: o de cima
        local p1, p2, p3, p4 = q[1], q[2], q[3], q[4]
        DrawPoly(p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, p3.x, p3.y, p3.z, r, gg, b, fundo)
        DrawPoly(p1.x, p1.y, p1.z, p3.x, p3.y, p3.z, p4.x, p4.y, p4.z, r, gg, b, fundo)
    end
    for _, l in ipairs(g.d.linhas) do   -- mais forte perto da borda
        local p1, p2 = l[1], l[2]
        DrawLine(p1.x, p1.y, p1.z, p2.x, p2.y, p2.z, r, gg, b, math.floor((70 + 90 * l[3]) * f))
    end
    local n = #g.d.aro
    for k = 1, n do
        local a, c = g.d.aro[k], g.d.aro[k % n + 1]
        local f1, d1, f2, d2 = a[1], a[2], c[1], c[2]
        if math.abs(f1.z - f2.z) < 1.0 then
            DrawPoly(d1.x, d1.y, d1.z, f1.x, f1.y, f1.z, f2.x, f2.y, f2.z, r, gg, b, aro)
            DrawPoly(d1.x, d1.y, d1.z, f2.x, f2.y, f2.z, d2.x, d2.y, d2.z, r, gg, b, aro)
        end
    end
end

Drogas.cliGrade = { medir = medirGrade, desenhar = desenharGrade }   -- a mesma grade para o cheiro do lab

-- luz roxa das lampadas e estufas ligadas, a cada frame (so perto), e a grade no chao com o alcance do equipamento olhado
CreateThread(function()
    local L1 = C.Equip.lampada
    while true do
        local pos, algum = GetEntityCoords(PlayerPedId()), false
        for id, e in pairs(equips) do
            local X = C.Equip[e.t]
            if X.luzes and e.led and DoesEntityExist(e.led) and #(pos - GetEntityCoords(e.led)) < 40.0
                and not (e.f and not dentroDe(e, PlayerPedId())) then   -- fechada: a luz do jogo atravessa a lona, entao so quem esta dentro ve
                for _, p in ipairs(X.luzes) do
                    local c = GetOffsetFromEntityInWorldCoords(e.led, p[1], p[2], 1.95)
                    DrawLightWithRange(c.x, c.y, c.z, L1.cor[1], L1.cor[2], L1.cor[3], 2.2, 4.0)
                end
                algum = true
            end
            local mexe, eixo, dir
            if e.t == 'lampada' and DoesEntityExist(e.obj) and #(pos - GetEntityCoords(e.obj)) < VER + 10.0 then
                mexe, eixo, dir = mirarCabeca(id, e)
                algum = algum or mexe
            end
            if X.raio and (cartaoAtual == 'equip' .. id or (naMao and e.t == 'tanque') or (mirando and mirando.id == id)) and DoesEntityExist(e.obj) and #(pos - GetEntityCoords(e.obj)) < 20.0 then
                local c = GetEntityCoords(e.obj)
                local base = GetModelDimensions(GetEntityModel(e.obj)).z   -- nem todo prop tem a origem no chao (o tambor e no meio)
                local r, g, b = 90, 190, 240
                if e.t == 'lampada' then r, g, b = L1.cor[1], L1.cor[2], L1.cor[3] end
                local k, dx, dy = 0, 0.0, 0.0
                if e.t == 'lampada' and e.mira then   -- a area e onde o feixe cai
                    local m = mirando and mirando.id == id and mirando.m or e.mira
                    k, dx, dy = m.g * 100 + m.i, L.feixe(X, e.h, m)
                end
                if (not e.grade or e.grade.k ~= k) and not e.medindo then medirGrade(e, X.raio, vector3(c.x + dx, c.y + dy, c.z + base), k) end
                desenharGrade(e.grade, r, g, b)
                algum = true
            else e.grade = nil end
            if eixo and e.a and #(pos - eixo) < 40.0 then   -- feixe na direcao da cabeca + um claro em volta do painel
                local c, p = L1.cor, eixo + dir * 0.12
                DrawSpotLight(p.x, p.y, p.z, dir.x, dir.y, dir.z, c[1], c[2], c[3], 5.0, 6.0, 0.0, 50.0, 1.5)
                p = eixo + dir * 0.75
                DrawLightWithRange(p.x, p.y, p.z, c[1], c[2], c[3], 2.6, 1.6)
                algum = true
            end
        end
        Wait(algum and 0 or 500)
    end
end)

-- irrigador com agua (so visual; quem rega e o servidor): a cada batida o braco abre, volta na mola e empurra a cabeca um passo
CreateThread(function()
    local R = C.Equip.aspersor.rega
    local OUVE = 12.0   -- m
    while true do
        local t, pos, algum = GetGameTimer(), GetEntityCoords(PlayerPedId()), false
        local som, somD
        for id, e in pairs(equips) do
            local cab, bra = e.pecas and e.pecas.cabeca and e.pecas.cabeca.obj, e.pecas and e.pecas.braco and e.pecas.braco.obj
            local d = cab and DoesEntityExist(cab) and #(pos - GetEntityCoords(cab)) or 999.0
            local tt = t + (tonumber(id) or 0) * 137   -- cada um no seu tempo
            local quer = e.jorra and d < 30.0 and tt % R.ciclo < R.liga
            if e.fx and (not quer or e.fxCab ~= cab) then pararJatos(e) end
            if quer then
                algum = true
                local n, u = tt // R.batida, (tt % R.batida) / R.batida
                -- comeco da batida: empurra a cabeca; depois o braco abre depressa e volta devagar
                local empurra = math.min(u / 0.15, 1.0)
                local cabH = ((n + empurra) * R.passo) % 360.0
                local abre = u < 0.35 and math.sin(u / 0.35 * math.pi / 2) or math.cos((u - 0.35) / 0.65 * math.pi / 2)
                SetEntityHeading(cab, cabH)
                if bra and DoesEntityExist(bra) then SetEntityHeading(bra, (cabH - abre * R.abre) % 360.0) end
                if e.batida ~= n then
                    if e.batida and d < OUVE and (not somD or d < somD) then som, somD = true, d end
                    e.batida = n
                end
                if not e.fx then
                    RequestNamedPtfxAsset('core')
                    if HasNamedPtfxAssetLoaded('core') then
                        e.fx, e.fxCab = {}, cab
                        for _, j in ipairs(R.jatos) do   -- presos na cabeca: giram junto
                            UseParticleFxAsset('core')
                            e.fx[#e.fx + 1] = StartParticleFxLoopedOnEntity(j.fx, cab, j.off[1], j.off[2], j.off[3], j.rot[1], j.rot[2], j.rot[3],
                                e.t == 'aspersor' and j.escala or j.estufa, false, false, false)
                        end
                    end
                end
            end
        end
        if som then SendNUIMessage({ action = 'som', som = 'irriga', vol = (1.0 - somD / OUVE) ^ 2 }) end
        Wait(algum and 0 or 500)
    end
end)

-- ------------------------------------------------------------------ cartao (NUI, sem foco)
local function maisPerto()
    local ped = PlayerPedId()
    local pos, fw = GetEntityCoords(ped), GetEntityForwardVector(ped)
    local best, bd
    local function olhar(tipo, id, obj, alcance)
        if not DoesEntityExist(obj) then return end
        local c = GetEntityCoords(obj)
        local d = #(pos - c)
        if d > alcance + 0.6 then return end
        local dir = c - pos
        local len = math.sqrt(dir.x * dir.x + dir.y * dir.y)
        if len > 0.4 and (fw.x * dir.x + fw.y * dir.y) / len < 0.25 then return end
        if not bd or d < bd then best, bd = { tipo = tipo, id = id }, d end
    end
    for id, e in pairs(plantas) do olhar('planta', id, e.obj or e.cova or e.pote, C.Planta.alcance) end
    for id, e in pairs(varais) do olhar('varal', id, e.obj, C.Varal.alcance) end
    for id, e in pairs(equips) do olhar('equip', id, e.obj, C.Equip.alcance) end
    return best
end

local function esconder()
    if cartaoAtual then SendNUIMessage({ action = 'hide' }) end
    cartaoAtual = nil
end

CreateThread(function()
    while true do
        local alvo = not (insp and insp.maq) and insp and { tipo = insp.cog and 'equip' or insp.cav and 'varal' or 'planta', id = insp.id }   -- cog = painel da prateleira (client/cog.lua)
            or ((not calor and not forca and not Sep.eu and not Band.eu and not (insp and insp.fecundar) and not IsPauseMenuActive() and not IsPedInAnyVehicle(PlayerPedId(), false)) and maisPerto() or nil)
        if not alvo then
            esconder()
            Wait(300)
        else
            local chave = alvo.tipo .. alvo.id
            local mexendo = insp and insp.cav and (#insp.fila > 0 or insp.sujo)   -- o painel ja mostra a acao; nao troca por um velho
            if not mexendo and (chave ~= cartaoAtual or GetGameTimer() - ultimoCartao > 2000) then
                ultimoCartao = GetGameTimer()
                local data = W:Callback('d11_drogas:cartao', alvo.tipo, tonumber(alvo.id))
                if data and insp and insp.cav and (#insp.fila > 0 or insp.sujo) then data = infos[PREF[alvo.tipo] .. alvo.id] end
                if data then
                    infos[PREF[alvo.tipo] .. alvo.id] = data
                    cartaoAtual = chave
                    SendNUIMessage({ action = 'show', data = data, tema = C.Tema })
                else
                    esconder()
                end
            end
            Wait(250)
        end
    end
end)

-- escala, tombo e folhas doentes das plantas perto, a cada frame
CreateThread(function()
    while true do
        local pos, algum = GetEntityCoords(PlayerPedId()), false
        for id, e in pairs(plantas) do
            local alvo = insp and insp.id == id and 0.0 or e.tombaAlvo or 0.0   -- inspecionando fica reta: os alvos estao na planta reta
            local tomba = e.tomba or 0.0
            if e.m and (e.s or e.folhas or tomba > 0.0 or alvo > 0.0) and e.obj and DoesEntityExist(e.obj) and #(pos - GetEntityCoords(e.obj)) < VER + 10.0 then
                algum = true
                if tomba ~= alvo then   -- tomba/levanta devagar
                    local passo = 6.0 * GetFrameTime()
                    tomba = tomba < alvo and math.min(alvo, tomba + passo) or math.max(alvo, tomba - passo)
                    e.tomba = tomba
                end
                local eixo = tombar(e.m, tomba, e.h)
                escalarProp(e.obj, eixo, e.s or 1.0)
                for _, o in pairs(e.cam) do escalarProp(o, eixo, e.s or 1.0) end
                for _, f in ipairs(e.folhas or {}) do
                    if DoesEntityExist(f.obj) then
                        if f.chao then escalarProp(f.obj, f.m, math.max(0.5, math.min(1.4, e.alturaFolhas)))
                        else
                            local m, p = tombar(f.m, tomba, e.h), e.m[4]
                            local pe = e.peFolhas or 0.0
                            escalarProp(f.obj, { m[1] * e.largo, m[2] * e.largo, m[3] * (1.0 - pe), p + m[3] * (pe * e.alturaFolhas) }, e.alturaFolhas * f.k)
                        end
                    end
                end
            end
        end
        Wait(algum and 0 or 500)
    end
end)

CreateThread(function()
    while true do
        local ok, err = pcall(desenhar)
        if not ok then print('[d11_drogas] desenhar: ' .. tostring(err)) end
        Wait(1000)
    end
end)

-- ------------------------------------------------------------------ plantar / montar varal (PlaceObject do WHIP)
local CHAO = {}   -- hash do material -> chave de C.Solo
for terreno, lista in pairs(C.Chao) do
    for _, n in ipairs(lista) do CHAO[n & 0xFFFFFFFF] = terreno end
end

--- O chao no ponto c: chave de C.Solo ou nil, mais o material (0 = o raio nao achou chao)
local function chaoEm(c)
    local h = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, c.z + 0.6, c.x, c.y, c.z - 0.6, 1, PlayerPedId(), 7)
    local _, hit, _, _, mat = GetShapeTestResultIncludingMaterial(h)
    mat = hit == 1 and math.tointeger(mat) or 0
    return CHAO[mat & 0xFFFFFFFF], mat & 0xFFFFFFFF
end

--- Enquanto o fantasma da semente esta na mao: mostra a nota do solo onde ele esta (o mesmo raio do PlaceObject).
local function mostrarSolo(alcance, ativo)
    local antes
    while ativo() do
        local p, r = GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2)
        local rx, rz = math.rad(r.x), math.rad(r.z)
        local f = p + vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx)) * alcance
        local _, hit, c = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(p.x, p.y, p.z, f.x, f.y, f.z, 115, PlayerPedId(), 0))
        local t = hit == 1 and chaoEm(c)
        local nota = hit == 1 and (t and C.Solo[t].nota or 'nenhum') or nil
        if nota ~= antes then
            antes = nota
            SendNUIMessage({ action = 'solo', nota = nota or false, k = t and C.Solo[t].k or 0, tema = C.Tema })
        end
        Wait(100)
    end
    SendNUIMessage({ action = 'solo', nota = false })
end

local function cobertoEm(c)
    if GetInteriorAtCoords(c.x, c.y, c.z + 0.5) ~= 0 then return true end
    local h = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, c.z + 0.5, c.x, c.y, c.z + 30.0, 1 + 16, PlayerPedId(), 7)
    local _, hit = GetShapeTestResult(h)
    return hit == 1
end

Drogas.cliCoberto = cobertoEm   -- ponta do duto do exaustor (client/lab_ar.lua)

local colocando = false
local PORQUE = { model = _T('O modelo do fantasma não carregou.'), busy = _T('Termine o que está fazendo.'), dead = _T('Agora não.') }
-- O alcance do PlaceObject conta da CAMERA (em 3a pessoa ela fica 3-4 m atras): 8 m para alcancar o chao a frente.
-- O servidor confere a distancia do personagem (5 m).
-- O PlaceObject do WHIP nao fecha o inventario: com ele aberto o fantasma fica escondido atras da tela.
local function fecharInventario()
    if not W:IsInventoryOpen() then return end
    W:CloseInventory()
    local ate = GetGameTimer() + 1500
    while W:IsInventoryOpen() and GetGameTimer() < ate do Wait(50) end
    Wait(150)   -- o foco da NUI solta no frame seguinte
end

local function colocar(model, label, evento, comTerreno, aoFim)   -- aoFim(pos): chamado quando o fantasma some, tenha posto ou nao
    if colocando then if aoFim then aoFim(false) end return end
    colocando = true
    CreateThread(function()
        fecharInventario()
        if comTerreno then CreateThread(function() mostrarSolo(8.0, function() return colocando end) end) end
        local spot, why = W:PlaceObject(model, { label = label, reach = 8.0 })
        colocando = false
        if aoFim then aoFim(spot ~= nil and spot ~= false) end
        if not spot then
            if why and why ~= 'cancelled' then W:Notify(PORQUE[why] or (_T('Não deu para colocar: ') .. tostring(why)), 'error') end
            return
        end
        local c = spot.coords
        local h = (spot.rot and spot.rot.z or GetEntityHeading(PlayerPedId())) + 0.0
        local coberto = cobertoEm(c) and 1 or 0
        if comTerreno then
            local terreno, mat = chaoEm(c)
            if not terreno then
                TriggerServerEvent('d11_drogas:chao', mat)   -- vai para o log do servidor, para somar em C.Chao
                W:Notify(_T('Aqui não tem terra (grama ou terra). Plante na terra ou coloque um Vaso.'), 'error', 7000)
                return
            end
            print(('[d11_drogas] solo: %s (material %d)'):format(terreno, mat))
            local adubar = 0
            local tem = tonumber((W:GetItemCount(C.SoloAdubo))) or 0
            if C.Solo[terreno].k < C.Solo.terra.k and tem > 0 then   -- solo ruim e tem o saco: oferece
                local sim, motivo = W:Confirm({ title = C.Solo[terreno].nota == 'fraco' and _T('Solo fraco') or _T('Solo médio'),
                    message = _T('Misturar 1 Terra adubada na cova? O solo passa a contar como bom. Você tem %d.'):format(tem),
                    yes = _T('Misturar'), no = _T('Plantar sem') })
                if not sim and motivo ~= 'cancelled' then return end   -- a tela nao abriu ou venceu: nao planta por conta propria
                adubar = sim and 1 or 0
            end
            TriggerServerEvent(evento, c.x + 0.0, c.y + 0.0, c.z + 0.0, h, terreno, coberto, adubar)
        else
            TriggerServerEvent(evento, c.x + 0.0, c.y + 0.0, c.z + 0.0, h, coberto)
        end
    end)
end

RegisterNetEvent('d11_drogas:plantar', function()   -- semente no chao: o fantasma e a cova
    colocar(C.Props.cova[2], 'semente', 'd11_drogas:plantar', true)
end)

RegisterNetEvent('d11_drogas:colocarVaral', function()
    colocar(C.Props.varal, 'varal', 'd11_drogas:colocarVaral', false)
end)

RegisterNetEvent('d11_drogas:colocarEquip', function(tipo)
    local X = C.Equip[tipo]
    if type(X) == 'table' then colocar(X.prop, X.nome, 'd11_drogas:colocarEquip', false) end
end)

-- a forma do lab muda de lugar com a calda dentro (server/lab_forma.lua). Enquanto o fantasma esta na mao ela fica transparente e sem
-- colisao, senao o fantasma sobe em cima dela.
RegisterNetEvent('d11_drogas:moverEquip', function(id, tipo)
    local X, e = C.Equip[tipo], equips[tostring(id)]
    if type(X) ~= 'table' or not e then return TriggerServerEvent('d11_drogas:soltar') end
    local function some(sim)
        if equips[tostring(id)] ~= e or not DoesEntityExist(e.obj) then return end
        SetEntityCollision(e.obj, not sim, not sim)
        local alfa = {}
        for _, p in pairs(e.pecas or {}) do alfa[#alfa + 1] = p.obj end
        alfa[#alfa + 1] = e.obj
        for _, o in ipairs(alfa) do if DoesEntityExist(o) then if sim then SetEntityAlpha(o, 110, false) else ResetEntityAlpha(o) end end end
    end
    some(true)
    colocar(X.prop, X.nome, 'd11_drogas:labMoveu', false, function(pos)
        some(false)
        if not pos then TriggerServerEvent('d11_drogas:soltar') end   -- desistiu: a forma volta a ser de quem chegar
    end)
end)

RegisterNetEvent('d11_drogas:escolherSemente', function(opcoes)   -- vaso: qual semente plantar (spec §23.1)
    CreateThread(function()
        if type(opcoes) ~= 'table' or not opcoes[1] then return end
        local v = W:Input(_T('Plantar no vaso'), { { label = _T('Semente'), type = 'select', options = opcoes, default = opcoes[1].value, required = true } })
        if v and v[1] then TriggerServerEvent('d11_drogas:plantarVaso', tonumber(v[1])) else TriggerServerEvent('d11_drogas:soltar') end
    end)
end)

RegisterNetEvent('d11_drogas:escolherPolen', function(opcoes)   -- cruzamento: qual macho (spec §23.6)
    CreateThread(function()
        if type(opcoes) ~= 'table' or not opcoes[1] then return end
        local v = W:Input(_T('Polinizar'), { { label = _T('Pólen'), type = 'select', options = opcoes, default = opcoes[1].value, required = true } })
        if v and v[1] then TriggerServerEvent('d11_drogas:polinizar', tonumber(v[1])) else TriggerServerEvent('d11_drogas:soltar') end
    end)
end)

-- ------------------------------------------------------------------ modo inspecionar (spec §14.3, 3D desde 0.3.1)
-- Camera propria em volta da planta e o CURSOR DO JOGO (sem foco de NUI). Tudo e prop 3D: a ferramenta na mao segue o
-- mouse, os galhos/buds sao props na planta com contorno verde quando o mouse passa. A NUI so mostra o texto de ajuda
-- e a barra de "segurando". Cada acao vai para o servidor (d11_drogas:insp), que confere tudo como no prompt.
-- A ferramenta vem do prompt (cada acao e uma opcao do prompt); para trocar, sai e escolhe outra.
-- Ferramenta na mao: o BICO (ponto do modelo, em fracao da caixa do modelo: -1..1 em cada eixo) fica em cima do
-- ponto do cursor, a `acima` m; o corpo fica para o lado, com o eixo X do modelo apontando para o cursor (o regador
-- tem o bico em +X). `inclina` gira em Y (o +X desce = derrama). A particula sai do bico em coordenada do mundo, com
-- `fxRot` fixo: o jato do GTA sai em +Z do efeito, entao (180,0,0) = para baixo (antes ia para a camera/o jogador).
local TOOL = {   -- props nativos do GTA
    regar  = { model = 'prop_wateringcan',        segurar = C.Segurar.regar * 1000, bico = { 1.0, 0.0, 0.55 }, acima = 0.22, inclina = 40.0,
        foco = 0.15, item = 'd11_drogas_regador', falta = _T('Você precisa de um regador.'), anda = 0.03,
        fx = { 'core', 'ent_sht_water' }, fxRot = { 180.0, 0.0, 0.0 }, fxEsc = 0.35 },
    adubar = { model = 'd11_drogas_adubo_pote',   segurar = C.Segurar.adubar * 1000, bico = { 0.0, 0.0, 1.0 }, acima = 0.18, inclina = 125.0,
        foco = 0.15, item = 'd11_drogas_adubo', falta = _T('Você precisa de fertilizante.'), anda = 0.09, sacode = 380,
        fx = { 'core', 'ent_anim_dusty_hands' }, fxRot = { 180.0, 0.0, 0.0 }, fxEsc = 0.8 },
    tratar = { model = 'bkr_prop_weed_spray_01a', segurar = C.Segurar.tratar * 1000, bico = { 0.0, 0.0, 1.0 }, acima = 0.10, inclina = 70.0,
        item = 'd11_drogas_fungicida', falta = _T('Você precisa de spray fungicida.'),
        fx = { 'core', 'ent_amb_steam' }, fxRot = { 180.0, 0.0, 0.0 }, fxEsc = 0.25, longe = 0.25 },
    colher = { model = 'prop_cs_scissors', segurar = 450, bico = { 0.0, 0.0, 0.0 }, acima = 0.0, corta = true, foco = 0.62, longeMax = 2.4 },
}
-- As tres podas usam a mesma tesoura; muda a altura da camera (foco = fracao da planta) e a distancia dela.
for nome, x in pairs({ podar = { 0.30, 500, 1.6 }, topar = { 0.90, 900, 1.3 }, desfolhar = { 0.60, 500, 2.2 } }) do
    TOOL[nome] = { model = 'prop_cs_scissors', segurar = x[2], bico = { 0.0, 0.0, 0.0 }, acima = 0.0, corta = true,
        foco = x[1], longeMax = x[3], item = 'd11_drogas_tesoura', falta = _T('Você precisa de uma tesoura de poda.') }
end
local AJUDA = {
    olhar  = { _T('Segure o clique e arraste para <b>girar</b>'), _T('Roda do mouse aproxima') },
    regar  = { _T('<b>Segure o clique</b> para despejar a água'), _T('Solte na <b>faixa verde</b>') },
    adubar = { _T('Segure o <b>clique</b> na terra para salpicar o fertilizante') },
    tratar = { _T('Segure o <b>clique</b> com o spray em cima da planta') },
    podar  = { _T('Corte só as <b>folhas de baixo</b>') },
    topar  = { _T('Corte a <b>ponta</b> da planta') },
    desfolhar = { _T('Corte as <b>folhas grandes</b> sem acertar os buds') },
    colher = { _T('Segure o <b>clique</b> em cada galho para cortar') },
}

AJUDA.pad = {   -- com o controle na mao; a pagina troca {a}, {ls}... pelo desenho do botao
    olhar  = { _T('{rs} gira a planta') },
    regar  = { _T('<b>Segure {a}</b> para despejar a água'), _T('Solte na <b>faixa verde</b>') },
    adubar = { _T('Segure {a} na terra para salpicar o fertilizante') },
    tratar = { _T('Segure {a} com o spray em cima da planta') },
    podar  = { _T('Segure {a}: só as <b>folhas de baixo</b>') },
    topar  = { _T('Segure {a} na <b>ponta</b> da planta') },
    desfolhar = { _T('Segure {a} nas <b>folhas grandes</b> sem acertar os buds') },
    colher = { _T('Segure {a} em cada galho para cortar') },
}
local function ajudaNui(segura)
    local aj = insp.pad and AJUDA.pad or AJUDA
    SendNUIMessage({ action = 'insp', on = true, tema = C.Tema, pad = insp.pad, corta = TOOL[insp.ferramenta] and TOOL[insp.ferramenta].corta, ajuda = aj[insp.ferramenta] or aj.olhar, segura = segura or 0,
        agua = insp.agua and { v = insp.agua, lo = 30, hi = C.Planta.encharcaAcima, tem = insp.tem and Drogas.Agua.num(insp.tem / C.Agua.porLitro), seco = insp.tem == 0 or nil } or nil,
        feitos = insp.cortes or 0, total = insp.total or 0, erros = insp.erros or 0 })
end

local function mundo(e, x, y, z)   -- offset local da planta (girado pelo heading) -> mundo
    local base = GetEntityCoords(e.pote or e.obj or e.cova)
    local r = math.rad(e.h or 0.0)
    local c, s = math.cos(r), math.sin(r)
    return vector3(base.x + x * c - y * s, base.y + x * s + y * c, base.z + z)
end

-- Folhas de uma camada (pontos do gerador) viram props soltos no mesmo lugar, em `quantos` cortes: cada corte leva as
-- folhas mais perto dele junto. pts = { x, y, z, giro, tamanho, 1 = raminho }; s = escala da planta.
local function cortesDe(pts, quantos, cor, s)
    local t, usado = {}, {}
    local function peca(f)
        return { x = f[1] * s, y = f[2] * s, z = f[3] * s, giro = f[4], esc = f[5] / 0.20 * s,
            model = (f[6] == 1 and 'd11_drogas_ramo_' or 'd11_drogas_folha_') .. cor }
    end
    quantos = math.min(quantos, #pts)
    for k = 1, quantos do
        local i = math.floor((k - 1) * #pts / quantos) + 1
        local a, g = peca(pts[i]), math.rad(pts[i][4])
        local meio = pts[i][5] * s * 0.5   -- mira no meio da folha, nao no cabo
        a.px, a.py, a.pz, a.raio, a.junto = a.x, a.y, a.z, 0.12, {}
        a.x, a.y = a.x + math.cos(g) * meio, a.y + math.sin(g) * meio
        t[k], usado[i] = a, true
    end
    for i, f in ipairs(pts) do
        if not usado[i] then
            local p, melhor, md = peca(f), nil, nil
            for _, a in ipairs(t) do
                local dd = (a.px - p.x) ^ 2 + (a.py - p.y) ^ 2 + (a.pz - p.z) ^ 2
                if not md or dd < md then melhor, md = a, dd end
            end
            melhor.junto[#melhor.junto + 1] = p
        end
    end
    return t
end

-- alvos de cada ferramenta: { x, y, z (local), raio, model (prop 3D no lugar), px/py/pz (onde o prop fica, se nao no alvo), junto,
-- esc (escala), alto (cortar e erro), cams (camadas da planta que caem com ele), vaga, outros (mais pontos que valem para o mouse) }. v = pedacos da colheita. d = planta publicada.
local function alvosDe(ferr, e, v, d)
    local _, w = medidas(e)
    local z0, h = corpo(e)
    local cor, s, P = d.c or 'natur', e.s or 1.0, Drogas.Pecas[Drogas.chavePeca(d)]
    local folha, bud = 'd11_drogas_folha_' .. cor, 'd11_drogas_flor_' .. cor
    local p = {}
    if ferr == 'regar' or ferr == 'adubar' then
        return { { x = 0.0, y = 0.0, z = e.pote and C.Props.terraVasoZ or 0.04, raio = 0.28, contorno = e.cova or e.pote } }
    elseif ferr == 'tratar' then
        local tudo = { e.obj }
        for _, o in pairs(e.cam) do tudo[#tudo + 1] = o end
        p[1] = { x = 0.0, y = 0.0, z = h * 0.55, raio = math.max(0.25, w * 0.35), contorno = tudo }
    elseif not P then return p
    elseif ferr == 'podar' and P.s then
        p = cortesDe(P.s, C.Planta.cortesPoda, cor, s)
        for k = 0, 2 do   -- folhas de cima: cortar e erro
            local g = k * 120 + 60
            local a = math.rad(g)
            p[#p + 1] = { x = math.cos(a) * w * 0.18, y = math.sin(a) * w * 0.18, z = h * 0.78, raio = 0.09, model = folha, esc = math.max(0.45, s), alto = true, giro = g }
        end
        p.some = 's'
    elseif ferr == 'topar' and P.t then
        local t = P.t[1]
        p[1] = { x = t[1] * s, y = t[2] * s, z = t[3] * s, raio = 0.13, cams = { 't' } }
    elseif ferr == 'desfolhar' and P.f then
        p = cortesDe(P.f, C.Planta.cortesDesfolha, cor, s)
        for k = 0, 3 do   -- buds de verdade no meio das folhas: cortar e erro
            local m = P.m[math.floor((k + 0.5) * #P.m / 4) + 1]
            p[#p + 1] = { x = m[1] * s, y = m[2] * s, z = m[3] * s, raio = 0.08, model = bud, esc = 2.0 * s, alto = true, giro = k * 90 }
        end
        p.some = 'f'
    elseif ferr == 'colher' and P.g then
        for vaga, falta in ipairs(v or {}) do   -- 1 = a ponta; o resto = pares de galhos (P.g[4] = o par)
            local a
            for _, g in ipairs(falta > 0 and (vaga == 1 and { P.t[1] } or P.g) or {}) do
                if vaga == 1 or g[4] == vaga - 1 then
                    local q = { x = g[1] * s, y = g[2] * s, z = g[3] * s }
                    if a then a.outros[#a.outros + 1] = q
                    else a = q a.outros, a.raio, a.vaga, a.cams = {}, 0.14, vaga, vaga == 1 and { 't', 'u' } or { ('g%x'):format(vaga - 1) } end
                end
            end
            p[#p + 1] = a
        end
    end
    for _, x in ipairs(p) do
        x.z = z0 + x.z
        if x.pz then x.pz = z0 + x.pz end
        for _, j in ipairs(x.junto or {}) do j.z = z0 + j.z end
        for _, j in ipairs(x.outros or {}) do j.z = z0 + j.z end
    end
    return p
end


local function contorno(o, on)
    if not o or not DoesEntityExist(o) then return end
    -- so em objeto (em ped crasha, ver whip_core/client/highlight.lua); pcall como o WHIP faz
    if on then pcall(SetEntityDrawOutlineColor, 93, 255, 143, 255) end
    pcall(SetEntityDrawOutline, o, on)
end

-- acende/apaga o alvo: o prop dele, um objeto que ja existe (ou varios) ou as camadas da planta que caem com ele
local function realce(a, on)
    if a.obj then
        contorno(a.obj, on)
        for _, j in ipairs(a.junto or {}) do contorno(j.obj, on) end
    elseif type(a.contorno) == 'table' then for _, o in ipairs(a.contorno) do contorno(o, on) end
    elseif a.contorno then contorno(a.contorno, on) end
    local e = a.cams and plantas[insp.id]
    if e then for _, c in ipairs(a.cams) do if e.cam[c] and visivel(insp.id, c) then contorno(e.cam[c], on) end end end
end

local function limparAlvos()
    for _, a in ipairs(insp.alvos or {}) do
        realce(a, false)
        if a.obj then apagar(a.obj) end
        for _, j in ipairs(a.junto or {}) do apagar(j.obj) end
    end
    insp.alvos, insp.mira = {}, nil
end

local function criarPeca(e, a, model)
    local w = mundo(e, a.px or a.x, a.py or a.y, a.pz or a.z)
    a.obj = objeto(model, w.x, w.y, w.z, (e.h or 0.0) + (a.giro or 0))
    if a.obj then
        SetEntityCollision(a.obj, false, false)
        a.m = eixos(a.obj)
        escalarProp(a.obj, a.m, a.esc or 1.0)
    end
end

local function esconderCamada(e, c)
    insp.some = insp.some or {}
    insp.some[c] = true
    if e.cam[c] then SetEntityVisible(e.cam[c], false, false) end
end

local function criarAlvos(lista)
    local e = plantas[insp.id]
    insp.alvos = lista
    if not e then return end
    for _, a in ipairs(lista) do
        if a.bud then carregar(a.bud) end
        if a.model then criarPeca(e, a, a.model) end
        for _, j in ipairs(a.junto or {}) do criarPeca(e, j, j.model) end
    end
    if lista.some and insp then esconderCamada(e, lista.some) end   -- agora sao as folhas soltas, no mesmo lugar
end

local function ferramentaNaMao(f)
    if insp.tool then apagar(insp.tool) insp.tool = nil end
    local t = TOOL[f]
    if C.NaMao[f] then insp.naMao = C.NaMao[f].prop.model TriggerServerEvent('d11_drogas:namao', f) end   -- a dos outros verem, na mao de verdade
    if t and t.model then
        insp.tool = objeto(t.model, 0.0, 0.0, 0.0, 0.0)
        if insp.tool then
            SetEntityCollision(insp.tool, false, false) FreezeEntityPosition(insp.tool, true)
            local mn, mx = GetModelDimensions(GetEntityModel(insp.tool))
            local function eixo(f, a, b) return (a + b) / 2 + f * (b - a) / 2 end
            insp.bico = vector3(eixo(t.bico[1], mn.x, mx.x), eixo(t.bico[2], mn.y, mx.y), eixo(t.bico[3], mn.z, mx.z))
        end
    end
end

local function alvoCam(e)
    local z0, h = corpo(e)
    return mundo(e, 0.0, 0.0, z0 + h * (insp.foco or 0.55))
end

local function moverCam()
    local e = plantas[insp.id]
    if not e then return end
    local t = alvoCam(e)
    local cp = math.cos(math.rad(insp.pitch))
    local pos = t + vector3(cp * math.cos(math.rad(insp.yaw)) * insp.dist, cp * math.sin(math.rad(insp.yaw)) * insp.dist,
        math.sin(math.rad(insp.pitch)) * insp.dist)
    SetCamCoord(insp.cam, pos.x, pos.y, pos.z)
    PointCamAtCoord(insp.cam, t.x, t.y, t.z)
    insp.camPos, insp.camAlvo = pos, t
    -- estufa na frente da camera: some so nesta tela, a nao ser que a camera olhe pela porta
    for _, x in pairs(equips) do
        local X = C.Equip[x.t]
        if X.estufa and DoesEntityExist(x.obj) and #(GetEntityCoords(x.obj) - t) < 4.0 then
            local c = GetOffsetFromEntityGivenWorldCoords(x.obj, pos.x, pos.y, pos.z)
            local a = GetOffsetFromEntityGivenWorldCoords(x.obj, t.x, t.y, t.z)
            local frente = -X.prof / 2
            local function dentro(p) return math.abs(p.x) < X.larg / 2 - 0.05 and p.y > frente and p.y < -frente - 0.05 and p.z < 2.0 end
            local ve = dentro(c)
            if not ve and not x.f and dentro(a) and c.y <= frente then   -- onde o olhar cruza a porta
                local k = (frente - c.y) / (a.y - c.y)
                ve = math.abs(c.x + (a.x - c.x) * k) < X.larg / 2 - 0.12 and c.z + (a.z - c.z) * k < 1.90
            end
            if not ve then
                SetEntityLocallyInvisible(x.obj)
                if x.led then SetEntityLocallyInvisible(x.led) end
                local fr = x.pecas and x.pecas.frente
                if fr then SetEntityLocallyInvisible(fr.obj) end
            end
        end
    end
end

-- raio da camera passando pelo cursor (cx, cy em 0..1); FOV da camera e vertical
local function raioCursor(cx, cy)
    local o, t = insp.camPos, insp.camAlvo
    local f = t - o
    local fl = math.sqrt(f.x * f.x + f.y * f.y + f.z * f.z)
    f = f / fl
    local r = vector3(f.y, -f.x, 0.0)
    local rl = math.sqrt(r.x * r.x + r.y * r.y)
    r = r / (rl > 0.0001 and rl or 1.0)
    insp.dirR = r
    local u = vector3(r.y * f.z - r.z * f.y, r.z * f.x - r.x * f.z, r.x * f.y - r.y * f.x)
    local ty = math.tan(math.rad(GetCamFov(insp.cam)) / 2)
    local tx = ty * GetAspectRatio(false)
    local d = f + r * ((cx * 2 - 1) * tx) + u * ((1 - cy * 2) * ty)
    local dl = math.sqrt(d.x * d.x + d.y * d.y + d.z * d.z)
    return o, d / dl
end

local function alvoNoCursor(o, d)
    local e = plantas[insp.id]
    local best, bt, bp
    for i, a in ipairs(insp.alvos or {}) do
        if not a.feito then
            for k = 0, a.outros and #a.outros or 0 do
                local c = k == 0 and a or a.outros[k]
                local p = mundo(e, c.x, c.y, c.z)
                local v = p - o
                local t = v.x * d.x + v.y * d.y + v.z * d.z
                if t > 0 and #(p - (o + d * t)) < a.raio and (not bt or t < bt) then best, bt, bp = i, t, p end
            end
        end
    end
    return best, bt, bp   -- alvo, distancia e o meio dele
end

local function mandarAcao(a)
    TriggerServerEvent('d11_drogas:insp', tonumber(insp.id), a)
    SetTimeout(700, function() ultimoCartao = 0 end)
end

-- bud/folha saindo: bud voa ate a mao, folha cai no chao (so visual, o objeto e o proprio alvo)
local function soltar(a, voa)
    local o, m = a.obj, a.m
    a.obj = nil
    if not o then return end
    pcall(SetEntityDrawOutline, o, false)
    CreateThread(function()
        local ini = GetEntityCoords(o)
        local t0 = GetGameTimer()
        local dur = voa and 600 or 1300
        local gira = math.random() < 0.5 and -1 or 1
        while GetGameTimer() - t0 < dur and DoesEntityExist(o) do
            local f = (GetGameTimer() - t0) / dur
            local fim = voa and GetPedBoneCoords(PlayerPedId(), 57005, 0.0, 0.0, 0.0) or vector3(ini.x, ini.y, ini.z - 1.5)
            local x = ini + (fim - ini) * f
            local pos = vector3(x.x, x.y, x.z + (voa and math.sin(f * math.pi) * 0.25 or 0.0))
            if not voa then   -- folha: cai balancando
                local b = math.sin(f * math.pi * 4) * 0.07 * gira
                pos = vector3(pos.x + b, pos.y - b * 0.6, pos.z)
            end
            if m then
                local g = voa and 0.0 or f * (a.gira or 4.0) * gira
                local cg, sg = math.cos(g), math.sin(g)
                escalarProp(o, { m[1] * cg + m[2] * sg, m[2] * cg - m[1] * sg, m[3], pos }, a.esc or 1.0)
            else SetEntityCoordsNoOffset(o, pos.x, pos.y, pos.z, false, false, false) end
            Wait(0)
        end
        apagar(o)
    end)
end

-- a camada cortada cai inteira: uma copia cai e a da planta some (o servidor confirma e ela sai de vez)
local function cairCamada(e, c)
    local o = e and e.cam[c]
    if not o or not visivel(insp.id, c) then return end
    contorno(o, false)
    local p = GetEntityCoords(o)
    local x = objeto(GetEntityModel(o), p.x, p.y, p.z, e.h)
    esconderCamada(e, c)
    if x then
        SetEntityCollision(x, false, false)
        soltar({ obj = x, m = eixos(x), esc = e.s or 1.0, gira = 0.35 }, false)
    end
end

local function soltarFolhas(a)
    soltar(a, false)
    for _, j in ipairs(a.junto or {}) do soltar(j, false) end
end

local function feito(i)
    local a = insp.alvos[i]
    if not a or a.feito then return end
    local e = plantas[insp.id]
    local f = insp.ferramenta
    a.feito = true
    if f == 'adubar' or f == 'tratar' then
        mandarAcao(f)
        insp.acabou, insp.espera = true, 1800   -- da tempo de ver a terra molhada / os graos
    elseif f == 'podar' then
        soltarFolhas(a)
        if a.alto then mandarAcao('poda_erro') insp.acabou = true
        else
            insp.cortes = (insp.cortes or 0) + 1
            if insp.cortes >= insp.total then mandarAcao('poda_ok') insp.acabou = true end
        end
        if insp.acabou then cairCamada(e, 'l') end   -- os galhinhos de baixo, ja sem folha
    elseif f == 'topar' then
        cairCamada(e, 't')
        insp.cortes = 1
        mandarAcao('topo')
        insp.acabou = true
    elseif f == 'desfolhar' then
        soltarFolhas(a)
        if a.alto then insp.erros = (insp.erros or 0) + 1 else insp.cortes = (insp.cortes or 0) + 1 end
        local max = C.Planta.desfolhaMaxErros
        if (insp.cortes or 0) >= insp.total or (insp.erros or 0) >= max then
            mandarAcao('desf_' .. math.min(max, insp.erros or 0))
            insp.acabou = true
        end
    elseif f == 'colher' then
        insp.cortes = (insp.cortes or 0) + 1
        mandarAcao('galho_' .. a.vaga)
        for _, c in ipairs(a.cams) do cairCamada(e, c) end   -- so este pedaco cai
    end
    insp.barraMandada = nil   -- atualiza o contador na tela
end

-- Rega gradual: junta o que caiu e manda em goles de ~1 s (e na hora que solta). Servidor aceita 1 a cada 350 ms.
local function mandarAgua(tudo)
    local n, t = math.floor((insp.caiu or 0.0) + (tudo and 0.5 or 0.0)), GetGameTimer()
    local espera = (insp.goleEm or 0) + (tudo and 400 or 1000) - t
    if n < 1 or (espera > 0 and tudo ~= 'fim') then return end
    insp.caiu, insp.goleEm = tudo and 0.0 or insp.caiu - n, t
    local id = tonumber(insp.id)
    SetTimeout(math.max(0, espera), function() TriggerServerEvent('d11_drogas:regar', id, math.min(100, n)) end)
    SetTimeout(math.max(0, espera) + 300, function() ultimoCartao = 0 end)
end

local function fecharInsp(ja)
    if not insp then return end
    if insp.agua then mandarAgua('fim') end
    -- cortou bud e saiu no meio: vale como esta (senao era so sair e tentar de novo)
    if insp.ferramenta == 'desfolhar' and not insp.acabou and (insp.erros or 0) > 0 and not ja then
        mandarAcao('desf_' .. math.min(C.Planta.desfolhaMaxErros, insp.erros))
    end
    limparAlvos()
    -- a camada cortada volta a aparecer se largou no meio, ou se o servidor nao aceitou o corte (senao ela ja saiu)
    local id, some = insp.id, insp.some or {}
    local function mostrar()
        local e = plantas[id]
        for c in pairs(some) do if e and e.cam[c] and visivel(id, c) then SetEntityVisible(e.cam[c], true, false) end end
    end
    insp.some = nil
    if insp.acabou or insp.ferramenta == 'colher' or (insp.erros or 0) > 0 then SetTimeout(3000, mostrar) else mostrar() end
    if insp.tool then apagar(insp.tool) end
    apagar(insp.graosObj)
    -- a terra molhada e os graos ficam mais um pouco: ate a cor de verdade chegar do servidor
    local sobra = insp.graos or {}
    sobra[#sobra + 1] = insp.molha
    local function limpar() for _, o in pairs(sobra) do apagar(o) end end
    if (insp.acabou or insp.goleEm) and not ja then SetTimeout(1500, limpar) else limpar() end
    if insp.fx then StopParticleFxLooped(insp.fx, false) end
    local cam = insp.cam
    if insp.cav or insp.maq then Pad.tela:close() end
    if insp.maoOn then SendNUIMessage({ action = 'bandMao', on = false }) end
    Pad.fecha(insp, ja)
    if insp.naMao then TriggerServerEvent('d11_drogas:namao', 'nada') end
    if insp.agua and not ja then   -- o ultimo gole ainda vai sair (mandarAgua): a planta e minha ate ele chegar
        local v = Drogas.vez
        SetTimeout(600, function() if v and Drogas.vez == v then Drogas.largarVez() end end)
    elseif not insp.maq then Drogas.largarVez() end   -- a maquina e a bandeja largam depois de mandar a carga
    local passa, pose = insp.passa, insp.pose   -- passa: a camera e da bandeja de bolar
    insp = nil
    SendNUIMessage({ action = 'insp', on = false })
    if not passa then RenderScriptCams(false, true, 500, true, true) end
    if cam then DestroyCam(cam, false) end
    if not passa then Pose.fim(pose) end   -- bandeja: a pose segue ate acabar de bolar
    ultimoCartao = 0
end

local function fx(liga)
    local t = TOOL[insp.ferramenta]
    if liga and t and t.fx and insp.tool and insp.ponta then
        -- o efeito fica parado onde nasceu: mudou o bico de lugar, recomeca ali
        if insp.fx and #(insp.fxPos - insp.ponta) > 0.08 then StopParticleFxLooped(insp.fx, false) insp.fx = nil end
        if insp.fx then return end
        RequestNamedPtfxAsset(t.fx[1])
        if HasNamedPtfxAssetLoaded(t.fx[1]) then
            local p, r = insp.ponta, t.fxRot
            UseParticleFxAssetNextCall(t.fx[1])
            insp.fx = StartParticleFxLoopedAtCoord(t.fx[2], p.x, p.y, p.z, r[1], r[2], r[3], t.fxEsc or 0.5, false, false, false, false)
            insp.fxPos = p
        end
    elseif not liga and insp.fx then
        StopParticleFxLooped(insp.fx, false)
        insp.fx = nil
    end
end

-- Enquanto rega: a terra molhada aparece aos poucos por cima da de agora (f = 0..1; 1 = agua em que ela fica molhada).
local function molhar(e, f)
    if (e.nivel or 1) >= 3 then return end   -- ja esta molhada
    if insp.molha == nil then
        insp.molha = sobreTerra(e, e.cova and C.Props.cova[3] or C.Props.terraVaso[3], 0.003) or false
        if insp.molha then insp.sobre[#insp.sobre + 1] = { insp.molha, eixos(insp.molha) } end
    end
    if insp.molha then SetEntityAlpha(insp.molha, math.floor(math.min(1.0, f) * 255), false) end
end

-- Enquanto aduba: a cada sacudida um punhado cai do bico; os graos vao ficando na terra (3 camadas).
local function salpicar(e, f, bate)
    insp.graos = insp.graos or {}
    local camada = f > 0.75 and 3 or (f > 0.45 and 2 or (f > 0.12 and 1 or 0))
    if camada > #insp.graos then
        local o = sobreTerra(e, ('d11_drogas_graos_%s_%d'):format(e.cova and 'chao' or 'vaso', #insp.graos + 1), 0.004)
        if o then insp.graos[#insp.graos + 1] = o; insp.sobre[#insp.sobre + 1] = { o, eixos(o) } end
    end
    if insp.graosObj == nil then
        insp.graosObj = objeto('d11_drogas_graos_caindo', 0.0, 0.0, 0.0, 0.0) or false
        if insp.graosObj then SetEntityCollision(insp.graosObj, false, false) end
    end
    if insp.graosObj and insp.ponta then
        if bate < (insp.bateAnt or 0) then   -- comecou outra sacudida: solta do bico, noutro giro
            insp.cai = insp.ponta
            SetEntityHeading(insp.graosObj, math.random(0, 359) + 0.0)
        end
        insp.bateAnt = bate
        local c = insp.cai
        SetEntityVisible(insp.graosObj, c ~= nil and bate < 0.65, false)
        if c then
            local q = bate / 0.65
            SetEntityCoordsNoOffset(insp.graosObj, c.x, c.y, c.z - (TOOL.adubar.acima + 0.02) * q * q, false, false, false)
        end
    end
end

-- Comum aos dois modos (planta e cavalete): trava os controles, liga o cursor; false = pediu para sair.
local function controles()
    if Pose.impedido() then return false end   -- caiu, foi algemado, agarrado: a tela fecha
    HideHudAndRadarThisFrame()
    DisableAllControlActions(0)
    EnableControlAction(0, 249, true)   -- push to talk
    Pad.ler(insp, GetGameTimer())
    if insp.cav or insp.maq then return not insp.sair end   -- cavalete e maquinas: o cursor e o Esc sao da NUI
    if insp.pad then return not (IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202) and not IsDisabledControlPressed(0, 205)) end
    SetMouseCursorActiveThisFrame()
    -- sair: Esc / Backspace / segurar Espaco
    -- (o 177 tambem responde ao botao direito, que aqui gira a camera: fica de fora; clique nunca e "sair")
    local mouse = IsDisabledControlPressed(0, 24) or IsDisabledControlPressed(0, 25)
    if not mouse and (IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202)) then return false end
    if IsDisabledControlPressed(0, 22) then
        insp.espaco = insp.espaco or GetGameTimer()
        if GetGameTimer() - insp.espaco > 800 then return false end
    else insp.espaco = nil end
    return true
end

-- Tesoura (prop do GTA: laminas para +y, aberta e parada). O corte fica ENTRE as laminas e o que se corta atravessa a tesoura:
-- o cabo da folha, ou o caule na ponta e nos buds. Ela vem sempre da direita, de baixo e da frente, como na mao de alguem.
-- Fechar e abrir = apertar a largura do modelo; as duas laminas se encontram em cima do corte.
local MEIO = { x = 0.0165, y = 0.165 }   -- meio das laminas abertas, no modelo (m)
local function dot(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function cruz(a, b) return vector3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) end
local function unir(v) local n = #v return n > 0.0001 and v / n or v end
local function moverTesoura(e, a, alvoP, d, segurando)
    local r = insp.dirR
    local vem = d * 0.55 - r * 0.60 + vector3(0.0, 0.0, 0.45)   -- do cabo para a ponta
    local k, n = alvoP, d * -1.0   -- solta: de frente para a camera, seguindo o cursor
    if a then
        if a.px then   -- folha: no cabo, um dedo para fora do caule
            local g = math.rad((a.giro or 0) + (e.h or 0.0))
            n = vector3(math.cos(g), math.sin(g), 0.0)
            k = mundo(e, a.px, a.py, a.pz) + n * (0.03 * (e.s or 1.0))
        elseif a.model and a.giro and not a.bud and insp.ferramenta == 'podar' then
            local g = math.rad(a.giro + (e.h or 0.0))
            n = vector3(math.cos(g), math.sin(g), 0.0)
            k = mundo(e, a.x, a.y, a.z) + n * 0.02
        else   -- ponta e buds: o caule passa em pe entre as laminas, logo abaixo
            n = vector3(0.0, 0.0, 1.0)
            k = mundo(e, a.x, a.y, a.z - (insp.ferramenta == 'topar' and 0.06 or 0.02) * (e.s or 1.0))
        end
    end
    local b = vem - n * dot(vem, n)
    if #b < 0.25 then b = r * -1.0 - n * dot(r * -1.0, n) end
    b = unir(b)
    if a and not segurando then k = k - b * 0.03 end   -- encostando; ao segurar entra no corte
    local p = insp.tesoura
    if p then   -- chega macio, sem pular de uma folha para outra
        if dot(n, p.n) < 0.0 then n = n * -1.0 end
        local f = 1.0 - math.exp(-GetFrameTime() * 16.0)
        k, n = p.k + (k - p.k) * f, unir(p.n + (n - p.n) * f)
        b = p.b + (b - p.b) * f
        b = unir(b - n * dot(b, n))
    end
    insp.tesoura = { k = k, n = n, b = b }
    local abre = 1.0
    if segurando then
        local fase = (insp.feitoMs or 0) / 230
        abre = 0.66 + 0.34 * math.cos(fase * math.pi * 2)   -- 1 = aberta, 0,32 = fechada
        if math.floor(fase) ~= insp.tesourada then   -- som em cada fechada
            insp.tesourada = math.floor(fase)
            SendNUIMessage({ action = 'som', som = 'corte' })
            Pad.vibra(insp, 40, 60)
        end
    else insp.tesourada = nil end
    local x = cruz(b, n) * abre
    local q = k - x * MEIO.x - b * MEIO.y
    SetEntityMatrix(insp.tool, b.x, b.y, b.z, x.x, x.y, x.z, n.x, n.y, n.z, q.x, q.y, q.z)
    return k
end

-- A ferramenta 3D segue o cursor, um pouco antes da planta; inclina quando esta segurando. i, t = alvo e distancia; o, d = raio.
local function moverFerramenta(e, i, t, o, d)
    local tt = TOOL[insp.ferramenta]
    local alvoP = o + d * ((t or #(insp.camAlvo - o)) - (tt.longe or 0.0))
    local agora, segurando = GetGameTimer(), insp.segura == true
    -- derrama aos poucos (0..1) e volta quando solta
    insp.vira = math.max(0.0, math.min(1.0, (insp.vira or 0.0) + GetFrameTime() * (segurando and 2.2 or -3.0)))
    local suave = insp.vira * insp.vira * (3.0 - 2.0 * insp.vira)
    local a = i and insp.alvos[i]
    if a and tt.anda and segurando then   -- derramando: passeia em volta do caule, por cima da terra
        local g = agora / 1000 * 1.3
        alvoP = mundo(e, a.x + math.cos(g) * tt.anda, a.y + math.sin(g) * tt.anda, a.z)
    end
    local r = insp.dirR
    local h = math.deg(math.atan(-r.y, -r.x))   -- +X do modelo aponta para o cursor; o corpo fica a direita
    local incl = (tt.inclina or 0.0) * suave
    local sobe = 0.0
    if tt.sacode and segurando then   -- salpicar: pulso rapido para baixo e volta
        local b = (agora % tt.sacode) / tt.sacode
        local pulso = math.sin(b * math.pi * 2) * suave
        incl, sobe = incl + pulso * 16.0, pulso * -0.018
    elseif tt.anda then incl = incl + math.sin(agora / 420) * 2.5 * suave end   -- mao de gente, nao de robo
    if tt.corta then insp.ponta = moverTesoura(e, a, alvoP, d, segurando) return end
    SetEntityRotation(insp.tool, 0.0, incl, h, 2, true)
    local cur = GetEntityCoords(insp.tool)
    local b = insp.bico
    local ponta = GetOffsetFromEntityInWorldCoords(insp.tool, b.x, b.y, b.z)
    local quer = alvoP + vector3(0.0, 0.0, (tt.acima or 0.0) + sobe)
    local np = cur + (quer - ponta)
    SetEntityCoordsNoOffset(insp.tool, np.x, np.y, np.z, false, false, false)
    insp.ponta = quer
end

-- Controle na planta: uma mira no lugar do cursor. Analogico esquerdo anda, o direcional pula de alvo em alvo, e parada em cima de um ela gruda.
function Pad.naTela(p)   -- ponto do mundo -> tela (0 a 1), a conta ao contrario do raioCursor
    local f, v = unir(insp.camAlvo - insp.camPos), p - insp.camPos
    local r = unir(vector3(f.y, -f.x, 0.0))
    local ty, d = math.tan(math.rad(GetCamFov(insp.cam)) / 2), dot(v, f)
    if d < 0.05 then return end
    return (dot(v, r) / d / (ty * GetAspectRatio(false)) + 1.0) / 2, (1.0 - dot(v, cruz(r, f)) / d / ty) / 2
end
function Pad.pular(e, ux, uy)
    local asp, melhor, mx, my = GetAspectRatio(false), nil, nil, nil
    for i, a in ipairs(insp.alvos) do
        local x, y
        if not a.feito and i ~= insp.mira then x, y = Pad.naTela(mundo(e, a.x, a.y, a.z)) end
        if x and x > 0.04 and x < 0.96 and y > 0.06 and y < 0.84 then
            local dx, dy = (x - insp.px) * asp, y - insp.py
            local frente, lado = dx * ux + dy * uy, math.abs(dx * uy - dy * ux)
            local custo = frente + lado * 1.5
            if frente > 0.012 and lado <= frente * 2.0 and (not melhor or custo < melhor) then melhor, mx, my = custo, x, y end
        end
    end
    if melhor then insp.px, insp.py = mx, my end
end
function Pad.mira(e, dt)   -- devolve onde a mira esta (0 a 1)
    local K, asp = C.Controle, GetAspectRatio(false)
    local tool = TOOL[insp.ferramenta]
    local sx, sy = Pad.eixo(30), Pad.eixo(31)
    if not tool then   -- so olhando: o esquerdo tambem gira, e sobe e desce
        insp.yaw = insp.yaw - sx * K.gira * dt
        insp.foco = math.max(0.12, math.min(0.95, insp.foco - sy * K.sobe * dt))
        return 0.5, 0.5
    end
    if not insp.px then   -- comeca em cima do primeiro alvo
        local a = insp.alvos[1]
        if a then insp.px, insp.py = Pad.naTela(mundo(e, a.x, a.y, a.z)) end
        insp.px, insp.py = insp.px or 0.5, insp.py or 0.5
    end
    if not insp.segura and not IsDisabledControlPressed(0, 205) then
        for c, d in pairs(K.pulo) do if IsDisabledControlJustPressed(0, c) then Pad.pular(e, d[1], d[2]) end end
    end
    local n = math.min(1.0, math.sqrt(sx * sx + sy * sy))
    if n > 0.0 then
        local v = K.vel * n * (insp.mira and K.lento or 1.0) * (insp.segura and tool.corta and 0.25 or 1.0) * dt
        insp.px, insp.py = insp.px + sx * v / asp, insp.py + sy * v
        if insp.py < 0.10 and sy < 0 then insp.foco = math.min(0.95, insp.foco + K.sobe * dt)   -- chegou na borda: a camera acompanha
        elseif insp.py > 0.80 and sy > 0 then insp.foco = math.max(0.12, insp.foco - K.sobe * dt) end
    elseif not insp.acabou then
        local _, _, p = alvoNoCursor(raioCursor(insp.px, insp.py))
        local x, y
        if p then x, y = Pad.naTela(p) end
        if x then
            local f = 1.0 - math.exp(-dt * K.gruda)
            insp.px, insp.py = insp.px + (x - insp.px) * f, insp.py + (y - insp.py) * f
        end
    end
    insp.px, insp.py = math.max(0.04, math.min(0.96, insp.px)), math.max(0.08, math.min(0.82, insp.py))
    return insp.px, insp.py
end
function Pad.mostrar()   -- a mira na tela, so nas ferramentas de cortar (as outras ja aparecem em 3D na mao)
    local tool = TOOL[insp.ferramenta]
    local on = insp.pad and tool and tool.corta and not insp.acabou or false
    if not on and not insp.maoOn then return end
    local sig = on and ('%.4f %.4f %s'):format(insp.px, insp.py, insp.segura) or nil
    if sig == insp.maoOn then return end
    insp.maoOn = sig
    SendNUIMessage({ action = 'bandMao', on = on, x = insp.px, y = insp.py, pega = insp.segura == true })
end

-- Outra pessoa mexeu na mesma planta: o galho que ela levou deixa de ser alvo; se ja fez o que eu ia fazer, a tela fecha (false).
local LETRA = { podar = 's', topar = 't', desfolhar = 'f' }
local function confereAlvos(d)
    local k = d.k or ''
    local l = LETRA[insp.ferramenta]
    if l and not insp.acabou and k:find(l, 1, true) then
        W:Notify(_T('Outra pessoa já fez isso nesta planta.'), 'info')
        return false
    end
    local levados = insp.ferramenta == 'colher' and k:match('n(.*)$')   -- L.cortes: depois do n, os galhos que ja sairam
    if levados and levados ~= '' then
        for i, a in ipairs(insp.alvos) do
            if not a.feito and a.vaga and levados:find(('%x'):format(a.vaga - 1), 1, true) then
                if insp.mira == i then realce(a, false) insp.mira = nil end
                a.feito, insp.total, insp.barraMandada = true, insp.total - 1, nil
            end
        end
    end
    return true
end
-- A ferramenta que os outros veem na minha mao: na minha tela so aparece a 3D que segue o mouse.
local function esconderMinha(t)
    if not insp.naMao then return end
    if t >= (insp.minhaEm or 0) then insp.minha, insp.minhaEm = W:GetOwnHeldProp(insp.naMao, 'ferramenta'), t + 100 end
    if insp.minha and DoesEntityExist(insp.minha) then SetEntityLocallyInvisible(insp.minha) end
end

local function frame()
    local e = plantas[insp.id]
    local ped = PlayerPedId()
    if not e or IsEntityDead(ped) or #(GetEntityCoords(ped) - GetEntityCoords(e.obj or e.cova or e.pote)) > C.Planta.alcance + 2.5 then
        return false
    end
    if not controles() then return false end
    local d0, agora = doServidor.p[insp.id], GetGameTimer()
    if d0 and d0 ~= insp.visto then
        insp.visto = d0
        if not confereAlvos(d0) then return false end
    end
    if agora >= (insp.tapaEm or 0) then   -- fecharam a frente da estufa comigo do lado de fora
        insp.tapaEm = agora + 300
        if tapada(e.obj or e.cova or e.pote) then return false end
    end
    esconderMinha(agora)
    local dt, pad = GetFrameTime(), insp.pad
    local cx, cy = GetDisabledControlNormal(0, 239), GetDisabledControlNormal(0, 240)
    if pad ~= insp.padAntes then insp.padAntes, insp.barraMandada = pad, nil end   -- trocou de aparelho: os textos mudam
    local agir = pad and insp.a or not pad and IsDisabledControlPressed(0, 24)
    if pad then Pad.camera(dt, { yaw = { -1e9, 1e9 }, pitch = { -8.0, 70.0 }, dist = { 0.5, 4.0 } }) else

    -- girar (botao direito arrastando) e aproximar (roda)
    if IsDisabledControlPressed(0, 25) or (insp.ferramenta == 'olhar' and IsDisabledControlPressed(0, 24)) then
        insp.yaw = insp.yaw - GetDisabledControlNormal(0, 1) * 6.0
        insp.pitch = math.max(-8.0, math.min(70.0, insp.pitch + GetDisabledControlNormal(0, 2) * 4.0))
    end
    -- W/S sobe e desce a camera pela planta; A/D gira
    if IsDisabledControlPressed(0, 32) then insp.foco = math.min(0.95, insp.foco + dt * 0.5) end
    if IsDisabledControlPressed(0, 33) then insp.foco = math.max(0.12, insp.foco - dt * 0.5) end
    if IsDisabledControlPressed(0, 34) then insp.yaw = insp.yaw - dt * 90.0 end
    if IsDisabledControlPressed(0, 35) then insp.yaw = insp.yaw + dt * 90.0 end
    if IsDisabledControlJustPressed(0, 14) then insp.dist = math.min(4.0, insp.dist + 0.15) end
    if IsDisabledControlJustPressed(0, 15) then insp.dist = math.max(0.5, insp.dist - 0.15) end
    end
    moverCam()
    if pad then cx, cy = Pad.mira(e, dt) end

    -- escala dos alvos (buds/folhas) a cada frame
    for _, a in ipairs(insp.alvos) do
        if a.obj and a.m then escalarProp(a.obj, a.m, a.esc or 1.0) end
        for _, j in ipairs(a.junto or {}) do if j.obj and j.m then escalarProp(j.obj, j.m, j.esc) end end
    end

    local o, d = raioCursor(cx, cy)
    local i, t = nil, nil
    if insp.ferramenta ~= 'olhar' and not insp.acabou then i, t = alvoNoCursor(o, d) end
    if insp.agua and not i and insp.alvos[1] then i = 1 end   -- regar: o alvo e so a terra, entao o clique vale em qualquer ponto da tela
    if i ~= insp.mira then
        local velho = insp.mira and insp.alvos[insp.mira]
        if velho then realce(velho, false) end
        local novo = i and insp.alvos[i]
        if novo then realce(novo, true) end
        insp.mira = i
        local f = insp.ferramenta
        if TOOL[f] and TOOL[f].corta then insp.feitoMs = 0 end   -- outro alvo; adubar/tratar continuam de onde parou
    end
    if SetMouseCursorStyle and not pad then SetMouseCursorStyle(i and (IsDisabledControlPressed(0, 24) and 4 or 3) or 1) end

    if insp.tool and insp.bico then moverFerramenta(e, i, t, o, d) end

    -- segurar o clique em cima do alvo
    local tool = TOOL[insp.ferramenta]
    if insp.agua then   -- regar: sem fim marcado, a agua sobe enquanto segura e fica onde soltar
        -- so cai enquanto segura (qualquer ponto da tela); 120 ms de folga para um quadro perdido nao cortar a agua
        if agir or not pad and (IsDisabledControlPressed(0, 257) or IsDisabledControlPressed(0, 237)) then insp.cliqueEm = GetGameTimer() end
        local segurando = i ~= nil and insp.cliqueEm ~= nil and GetGameTimer() - insp.cliqueEm < 120
        insp.segura = segurando or nil
        local caindo = segurando and insp.tem > 0 and (insp.vira or 0.0) > 0.25   -- comeca a cair logo que o regador inclina
        fx(caindo)
        if caindo then
            local mais = math.min(100.0 - insp.agua, insp.tem, GetFrameTime() * 100.0 / C.Segurar.regar)
            insp.tem = insp.tem - mais
            if insp.tem < C.Agua.seco * C.Agua.porLitro then insp.tem, insp.barraMandada = 0, nil W:Notify(_T('Regador vazio. Encha numa torneira, hidrante, rio ou mar.'), 'warning') end
            insp.agua, insp.caiu = insp.agua + mais, (insp.caiu or 0.0) + mais
            molhar(e, (insp.agua - insp.aguaIni) / math.max(1.0, 70.0 - insp.aguaIni))
        elseif (insp.caiu or 0.0) < 0.5 and GetGameTimer() - (insp.goleEm or 0) > 1500 then   -- parado: vale o numero do servidor
            local d = infos['p' .. insp.id]
            if d and d.agua then insp.agua = d.agua + 0.0 end
        end
        mandarAgua(not caindo)
        insp.barra = insp.agua / 100.0
    elseif i and tool and agir then
        insp.segura = true
        local caindo = not tool.inclina or (insp.vira or 0.0) > 0.7   -- so conta depois de virar
        if caindo then insp.feitoMs = (insp.feitoMs or 0) + GetFrameTime() * 1000 end
        local f = insp.feitoMs / tool.segurar
        fx(caindo)
        if insp.ferramenta == 'adubar' and caindo then salpicar(e, f, (GetGameTimer() % tool.sacode) / tool.sacode) end
        if f >= 1 then
            insp.segura, insp.feitoMs = nil, 0
            if insp.graosObj then SetEntityVisible(insp.graosObj, false, false) end
            fx(false)
            realce(insp.alvos[i], false)
            insp.mira = nil
            Pad.vibra(insp, 120, 120)
            feito(i)
        end
        insp.barra = math.min(1, f)
    else
        if insp.segura then
            fx(false)
            if insp.graosObj then SetEntityVisible(insp.graosObj, false, false) end
        end
        insp.segura = nil
        insp.barra = (tool and tool.item and tool.inclina) and math.min(1, (insp.feitoMs or 0) / tool.segurar) or 0   -- soltou: pausa
    end
    Pad.mostrar()
    local passo = math.floor((insp.barra or 0) * (insp.agua and 100 or 20))
    if (insp.barraMandada or -1) ~= passo then
        insp.barraMandada = passo
        ajudaNui(insp.barra)
    end

    -- acabou a acao (fertilizou, podou...): volta a so olhar depois de um instante
    if insp.acabou and not insp.saindo then
        insp.saindo = GetGameTimer()
    elseif insp.saindo and GetGameTimer() - insp.saindo > (insp.espera or 900) then
        return false
    end
    -- colheu tudo: o servidor apaga a planta e o "not e" la em cima fecha
    return true
end

abrirInsp = function(id, ferr)
    if insp or mirando or not Pose.livre() then return end
    local e = plantas[id]
    if not e then return end
    local t = TOOL[ferr]
    if t and t.item and (tonumber((W:GetItemCount(t.item))) or 0) < 1 then return W:Notify(t.falta, 'error') end
    local ped = PlayerPedId()
    local base = GetEntityCoords(e.obj or e.cova or e.pote)
    local pp = GetEntityCoords(ped)
    local h = medidas(e)
    local d = doServidor.p[id] or {}
    insp = { id = id, ferramenta = ferr or 'olhar', feitoMs = 0, foco = t and t.foco or 0.55, alvos = {}, sobre = {}, yaw = math.deg(math.atan(pp.y - base.y, pp.x - base.x)), pitch = 18.0,
        dist = math.max(0.9, math.min(t and t.longeMax or 3.4, h * 1.15 + 0.45)) }
    if ferr == 'regar' then insp.agua = ((infos['p' .. id] or {}).agua or 0) + 0.0 insp.aguaIni = insp.agua end
    CreateThread(function()
        local lista
        if insp.ferramenta == 'regar' then   -- quanto tem nos regadores; vazio nem abre (spec §25)
            local tem = tonumber((W:Callback('d11_drogas:regador'))) or 0
            if not insp then return end
            if tem < C.Agua.seco then W:Notify(_T('Regador vazio. Encha numa torneira, hidrante, rio ou mar.'), 'error') insp = nil Drogas.largarVez() return end
            insp.tem = tem * C.Agua.porLitro
        end
        if insp.ferramenta == 'colher' then
            local n = W:Callback('d11_drogas:colheita', tonumber(id))
            if type(n) ~= 'table' then W:Notify(_T('Não dá para colher agora.'), 'error') insp = nil Drogas.largarVez() return end
            lista = alvosDe('colher', e, n, d)
        elseif insp.ferramenta ~= 'olhar' then
            lista = alvosDe(insp.ferramenta, e, nil, d)
        else lista = {} end
        if not insp then return end
        if insp.ferramenta ~= 'olhar' and #lista == 0 then W:Notify(_T('Não há o que cortar aqui agora.'), 'error') insp = nil Drogas.largarVez() return end
        insp.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamFov(insp.cam, 50.0)
        moverCam()
        RenderScriptCams(true, true, 600, true, true)
        criarAlvos(lista)
        insp.total = 0
        for _, x in ipairs(lista) do if t and t.corta and not x.alto then insp.total = insp.total + 1 end end
        ferramentaNaMao(insp.ferramenta)
        local par = Pose.MEXER.chao
        if insp.ferramenta == 'regar' then par = { C.Agua.poses.planta.dict, C.Agua.poses.planta.clip } Drogas.regadorNaMao('planta')
        elseif insp.ferramenta == 'tratar' then par = { 'anim@amb@business@weed@weed_inspecting_lo_med_hi@', 'weed_spraybottle_crouch_spraying_01_inspector' } end
        insp.pose = Pose.comecar(base, par)
    end)
    ultimoCartao = 0
    CreateThread(function()
        while insp and not insp.cam do Wait(0) end
        if not insp then return end
        Pad.abre(insp)
        Pad.aparelho(insp, GetGameTimer())
        ajudaNui(0)
        while insp do
            local ok, vivo = pcall(frame)
            if not ok then print('[d11_drogas] inspecionar: ' .. tostring(vivo)) end
            if not ok or not vivo then fecharInsp() break end
            Wait(0)
        end
    end)
end

-- client/cog.lua (painel da prateleira de cogumelos) usa a mesma tela do cavalete: a trava de controles, o cursor, o contorno e o fechar.
-- abrir(t): t vira a tela aberta (precisa de id, cav = true, cog = true, fila, alvos, sobre); eu(): a tela aberta agora.
-- Um por vez em cada equipamento (server/main.lua, S.usar): pede a vez e so entao abre a tela. Ocupado: avisa e nao abre.
-- Drogas.vez = a vez e minha; largarVez devolve (as telas chamam quando fecham).
function Drogas.largarVez() if Drogas.vez then Drogas.vez = nil TriggerServerEvent('d11_drogas:soltar') end end
function Drogas.comVez(tipo, id, abrir)
    if Drogas.pedindo or insp or mirando then return end
    Drogas.pedindo = true
    CreateThread(function()
        local ok, r = pcall(function() return W:Callback('d11_drogas:usar', tipo, tonumber(id)) end)
        Drogas.pedindo = nil
        if not ok or r ~= true then return W:Notify(ok and type(r) == 'string' and r or _T('Não deu agora. Tente de novo.'), 'error') end
        Drogas.vez = {}   -- uma por vez pedida: quem larga atrasado nao larga a de outra tela
        abrir(id)
        if not insp and not mirando then Drogas.largarVez() end   -- nao chegou a abrir
    end)
end

Drogas.cliTela = { controles = controles, fechar = fecharInsp, raio = raioCursor, contorno = contorno, pad = Pad,
    abrir = function(t) if insp or mirando then return false end insp = t return true end,
    eu = function() return insp end, cartao = function() ultimoCartao = 0 end, info = function(id) return infos['e' .. id] end }

-- ------------------------------------------------------------------ cavalete, galho a galho (spec §14.8)
-- Camera de frente e o painel com o mouse (foco da NUI, o jogo continua lendo W/S/A/D). Cada linha do painel e um
-- gancho; passar o mouse na linha OU no galho em 3D destaca os dois. Gancho vazio abre a lista de galhos do jogador;
-- cada galho clicado vai para o gancho e a lista pula para o proximo vazio. O jogador some so na propria tela.
local function cavNui(extra)
    extra.action = 'cav'
    SendNUIMessage(extra)
end

local function mandarLista()
    local t = {}
    for i, x in ipairs(insp.lista) do
        if x.qtd > 0 then t[#t + 1] = { qual = i, cepa = x.cepa, cor = x.cor, q = x.q, qNome = x.qNome, qtd = x.qtd, sem = x.sem } end
    end
    cavNui({ on = true, lista = t })
end

-- A lista vem numerada pelo servidor; enquanto a nova nao chega, nenhuma acao sai (o numero mudaria no meio).
local function buscarGalhos()
    insp.buscando = true
    CreateThread(function()
        local l = W:Callback('d11_drogas:galhos')
        if not insp or not insp.cav then return end
        insp.lista, insp.buscando = type(l) == 'table' and l or {}, false
        mandarLista()
    end)
end

local function camCav(e)
    local _, max = GetModelDimensions(GetEntityModel(e.obj))
    local t = GetEntityCoords(e.obj) + vector3(0.0, 0.0, max.z * insp.foco)
    local a, p = math.rad(insp.yaw0 + insp.yaw), math.rad(insp.pitch)
    local pos = t + vector3(math.cos(p) * math.cos(a) * insp.dist, math.cos(p) * math.sin(a) * insp.dist, math.sin(p) * insp.dist)
    local lado = vector3(-math.sin(a), math.cos(a), 0.0) * 0.45   -- o painel ocupa a direita da tela: o cavalete vai para a esquerda
    pos, t = pos + lado, t + lado
    SetCamCoord(insp.cam, pos.x, pos.y, pos.z)
    PointCamAtCoord(insp.cam, t.x, t.y, t.z)
    insp.camPos, insp.camAlvo = pos, t
end

-- gancho debaixo do cursor: onde o raio cruza o plano de cada haste, a de perto primeiro. Gancho vazio so vale perto da
-- haste (por baixo dele se ve a haste de tras); sem mais nada ali, vale o vazio de perto.
local function ganchoNoCursor(e, o, d)
    local base, n = GetEntityCoords(e.obj), GetEntityForwardVector(e.obj)
    local den = d.x * n.x + d.y * n.y
    if math.abs(den) < 0.05 then return nil end
    local min, max = GetModelDimensions(GetEntityModel(e.obj))
    local perto, sobra = den > 0 and -1 or 1, nil
    for _, haste in ipairs({ perto, -perto }) do
        local t = ((base.x - o.x) * n.x + (base.y - o.y) * n.y + haste * C.Varal.haste) / den
        local q = o + d * t
        local alt = max.z - (q.z - base.z)   -- m abaixo do alto do cavalete
        local colunas = C.Varal.ganchos // 2
        local passo = (max.x - min.x) * 0.85 / colunas
        local col = math.floor(((q.x - base.x) * n.y - (q.y - base.y) * n.x) / passo + colunas / 2) + 1
        if t > 0 and col >= 1 and col <= colunas and alt > -0.1 and alt < 1.5 then
            local i = col + (haste > 0 and colunas or 0)
            if e.galhos[i] or alt < 0.35 then return i end
            sobra = sobra or i
        end
    end
    return sobra
end

-- previa: o galho da lista sob o mouse, transparente, no gancho vazio escolhido
local function previa(e)
    local x = insp.prova and insp.lista[insp.prova]
    local i = insp.alvo
    local cor = x and i and x.qtd > 0 and not e.galhos[i] and x.cor or nil
    if insp.toolCor ~= cor then
        apagar(insp.tool)
        insp.tool, insp.toolCor = nil, cor
        if cor then
            insp.tool = objeto(Drogas.modeloGalho(cor), 0.0, 0.0, -50.0, giroGalho(e, i))
            if insp.tool then SetEntityCollision(insp.tool, false, false) SetEntityAlpha(insp.tool, 160, false) end
        end
    end
    if insp.tool then
        local p = posGancho(e, i)
        SetEntityCoordsNoOffset(insp.tool, p.x, p.y, p.z, false, false, false)
    end
end

-- Uma acao da fila: mostra ja (3D e painel) e manda; se o servidor recusar, o proximo cartao corrige.
local function mexer(e, a)
    local info = infos['v' .. insp.id]
    local x = a.acao == 'pendurar' and insp.lista[a.qual]
    if a.acao == 'pendurar' and (not x or x.qtd <= 0 or e.galhos[a.n]) then return end
    if a.acao ~= 'pendurar' and not e.galhos[a.n] then return end
    TriggerServerEvent('d11_drogas:gancho', tonumber(insp.id), a.n, a.acao, a.qual or 0)
    e.segura[a.n] = GetGameTimer() + 2500
    Pad.vibra(insp, 60, 90)
    insp.espera, insp.sujo = GetGameTimer() + 420, GetGameTimer() + 600
    local g = info and info.ganchos and info.ganchos[a.n]
    local novo = g or false
    if a.acao == 'pendurar' then
        x.qtd = x.qtd - 1
        porGalho(e, a.n, x.cor)
        novo = { cepa = x.cepa, cor = x.cor, estado = 'secando', nome = _T('Secando'), falta = info and info.tempo or false, q = x.qNome, qn = x.q,
            pct = 0, virado = false, sem = x.sem }
    elseif a.acao == 'tirar' then
        local o = e.galhos[a.n]
        e.galhos[a.n], e.cores[a.n] = nil, false
        contorno(o, false)
        soltar({ obj = o, m = eixos(o) }, true)
        novo = false
    else
        insp.giro = { o = e.galhos[a.n], h = giroGalho(e, a.n), t0 = GetGameTimer() }
        if g then g.virado, g.estado, g.nome = true, 'secando', _T('Virado') end
    end
    if info and info.ganchos then
        info.ganchos[a.n] = novo
        -- com mais cliques na fila o painel ja esta na frente: mandar agora apagaria o que ele mostra
        if #insp.fila == 0 then SendNUIMessage({ action = 'show', data = info, tema = C.Tema }) end
    end
end

local function frameCav()
    local e = varais[insp.id]
    local ped = PlayerPedId()
    if not e or IsEntityDead(ped) or #(GetEntityCoords(ped) - GetEntityCoords(e.obj)) > C.Varal.alcance + 1.0 then return false end
    if not controles() then return false end
    SetEntityLocallyInvisible(ped)
    local dt = GetFrameTime()
    if insp.pad then Pad.camera(dt, { yaw = { -50.0, 50.0 }, foco = { 0.30, 0.95 }, dist = { 1.0, 3.7 } }) else
    if IsDisabledControlPressed(0, 32) then insp.foco = math.min(0.95, insp.foco + dt * 0.5) end
    if IsDisabledControlPressed(0, 33) then insp.foco = math.max(0.30, insp.foco - dt * 0.5) end
    if IsDisabledControlPressed(0, 34) then insp.yaw = math.max(-50.0, insp.yaw - dt * 60.0) end
    if IsDisabledControlPressed(0, 35) then insp.yaw = math.min(50.0, insp.yaw + dt * 60.0) end
    if not insp.noPainel then
        if IsDisabledControlJustPressed(0, 14) then insp.dist = math.min(3.7, insp.dist + 0.15) end
        if IsDisabledControlJustPressed(0, 15) then insp.dist = math.max(1.0, insp.dist - 0.15) end
    end
    end
    camCav(e)

    -- gancho destacado: a linha do painel sob o mouse (ou escolhida no controle), ou o galho em 3D sob o mouse
    local i = insp.linha
    if not insp.noPainel and not insp.pad then
        local mx, my = GetNuiCursorPosition()
        local rx, ry = GetActiveScreenResolution()
        i = ganchoNoCursor(e, raioCursor(mx / rx, my / ry))
    end
    i = i or insp.alvo
    if i ~= insp.mira then
        insp.mira = i
        cavNui({ on = true, sel = i or 0 })
    end
    local o = i and e.galhos[i] or nil
    if o ~= insp.marcado then
        contorno(insp.marcado, false)
        contorno(o, true)
        insp.marcado = o
    end
    previa(e)

    local v = insp.giro
    if v then
        local f = math.min(1.0, (GetGameTimer() - v.t0) / 700)
        if v.o and DoesEntityExist(v.o) then SetEntityHeading(v.o, v.h + 180.0 * f * f * (3.0 - 2.0 * f)) end
        if f >= 1.0 then insp.giro = nil end
    end

    -- fila de cliques (o servidor aceita um a cada 350 ms); parou de mexer: busca a lista e o cartao de novo
    if not insp.buscando and GetGameTimer() > (insp.espera or 0) then
        local a = table.remove(insp.fila, 1)
        if a then mexer(e, a)
        elseif insp.sujo and GetGameTimer() > insp.sujo then
            insp.sujo = nil
            ultimoCartao = 0
            buscarGalhos()
        end
    end
    return true
end

RegisterNUICallback('cav', function(m, cb)
    cb({})
    if not insp or not insp.cav or type(m) ~= 'table' then return end
    if m.sair then insp.sair = true
    elseif m.acao then insp.fila[#insp.fila + 1] = { n = math.tointeger(m.n), acao = m.acao, qual = math.tointeger(m.qual or 0) }
    else   -- onde o mouse esta
        insp.noPainel, insp.linha, insp.alvo, insp.prova = m.painel == true, math.tointeger(m.linha), math.tointeger(m.alvo), math.tointeger(m.prova)
    end
end)

abrirCav = function(id)
    if insp or mirando or not Pose.livre() then return end
    local e = varais[id]
    if not e then return end
    local base, n = GetEntityCoords(e.obj), GetEntityForwardVector(e.obj)
    local v = GetEntityCoords(PlayerPedId()) - base
    local lado = (v.x * n.x + v.y * n.y) >= 0 and 1 or -1   -- a camera fica do lado do jogador
    insp = { id = id, cav = true, ferramenta = 'cavalete', alvos = {}, sobre = {}, foco = 0.68, yaw = 0.0, pitch = 6.0, dist = 2.95,
        yaw0 = math.deg(math.atan(n.y * lado, n.x * lado)), lista = {}, fila = {} }
    insp.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(insp.cam, 50.0)
    camCav(e)
    RenderScriptCams(true, true, 600, true, true)
    insp.pose = Pose.comecar(base, Pose.MEXER.pe)
    Pad.abre(insp)
    cavNui({ on = true, pad = Pad.tela:open(), tema = C.Tema, abriu = true, perto = lado > 0 and 2 or 1 })   -- haste do lado do jogador
    local info = infos['v' .. id]
    if info then SendNUIMessage({ action = 'show', data = info, tema = C.Tema }) end
    ultimoCartao = 0
    buscarGalhos()
    CreateThread(function()
        while insp do
            local ok, vivo = pcall(frameCav)
            if not ok then print('[d11_drogas] cavalete: ' .. tostring(vivo)) end
            if not ok or not vivo then
                contorno(insp.marcado, false)
                cavNui({ on = false })
                fecharInsp()
                break
            end
            Wait(0)
        end
    end)
end

-- ------------------------------------------------------------------ mirar a lampada
-- O jogador anda e olha normal: a cabeca segue o ponto do chao para onde ele olha, com o feixe na tela. Clique deixa assim.
local function desenharFeixe(b, m)
    local X, c = C.Equip.lampada, C.Equip.lampada.cor
    local fx, fy = L.girar(0.0, -X.eixo.frente, equips[mirando.id].h + m.g)
    local dx, dy = L.feixe(X, equips[mirando.id].h, m)
    local a, z, n = vector3(b.x + fx, b.y + fy, b.z + X.eixo.z - 0.1), b.z + 0.05, 28
    local function p(k) local r = k / n * math.pi * 2 return b.x + dx + math.cos(r) * X.raio, b.y + dy + math.sin(r) * X.raio end
    for k = 0, n - 1 do
        local x1, y1 = p(k)
        local x2, y2 = p(k + 1)
        DrawPoly(a.x, a.y, a.z, x1, y1, z, x2, y2, z, c[1], c[2], c[3], 22)
        DrawPoly(a.x, a.y, a.z, x2, y2, z, x1, y1, z, c[1], c[2], c[3], 22)
    end
end

-- ------------------------------------------------------------------ prensa e maquina de resina: escolher os buds (0.20.0)
-- Igual ao cavalete: camera na maquina, painel com o mouse e a lista de buds do jogador. O que esta escolhido aparece na
-- forma ou na placa, so nesta tela; o servidor confere a carga e so gasta no fim.
local function previaMaq(id, e)
    local X, n = C.Equip[e.t], insp.n or 0
    if e.t == 'resina' then
        local v = resinas[id]
        if v and not v.previa then return end   -- ja tem gente usando
        resinas[id] = n > 0 and { previa = math.ceil(3 * n / X.buds), c = insp.cor } or nil
        return
    end
    if X.manivela then
        if Sep.est[id] and Sep.est[id].s then return end
        Sep.est[id] = n > 0 and { c = insp.cor } or nil
        return
    end
    if prensas[id] then return end
    if n == 0 then return limparPrensa(e) end
    if montarPrensa(id, e, { v = { c = insp.cor } }) and insp and e.pr then
        for i, b in ipairs(e.pr.buds) do SetEntityVisible(b.obj, i <= math.ceil(12 * n / X.buds), false) end
    end
end
local function soltarPrevia(id)
    local e = equips[id]
    if resinas[id] and resinas[id].previa then resinas[id] = nil end
    if Sep.est[id] and not Sep.est[id].s then Sep.est[id] = nil end
    if e and e.t == 'prensa' and not prensas[id] then limparPrensa(e) end
end

local function camMaq(e)
    local K = C.Equip[e.t].cam
    local t = GetEntityCoords(e.obj) + vector3(0.0, 0.0, K.z + insp.alto)
    local a, p = math.rad(insp.yaw0 + insp.yaw), math.rad(insp.pitch)
    local lado = vector3(-math.sin(a), math.cos(a), 0.0) * (0.24 * insp.dist)   -- o painel ocupa a direita da tela
    local pos = t + vector3(math.cos(p) * math.cos(a), math.cos(p) * math.sin(a), math.sin(p)) * insp.dist + lado
    t = t + lado
    SetCamCoord(insp.cam, pos.x, pos.y, pos.z)
    PointCamAtCoord(insp.cam, t.x, t.y, t.z)
end

local function frameMaq()
    local id = insp.id
    local e, ped = equips[id], PlayerPedId()
    if not e or IsEntityDead(ped) or #(GetEntityCoords(ped) - GetEntityCoords(e.obj)) > C.Equip.alcance + 1.5 then return false end
    if not controles() then return false end
    if prensas[id] or resinas[id] and not resinas[id].previa or Sep.est[id] and Sep.est[id].s then return false end   -- outra pessoa comecou
    SetEntityLocallyInvisible(ped)
    local dt, K = GetFrameTime(), C.Equip[e.t].cam
    local function anda(c, campo, v, lo, hi) if IsDisabledControlPressed(0, c) then insp[campo] = math.max(lo, math.min(hi, insp[campo] + v * dt)) end end
    if insp.pad then Pad.camera(dt, { yaw = { -60.0, 60.0 }, pitch = { 5.0, 70.0 }, dist = { K.dist * 0.6, K.dist * 1.6 } })
    else
        anda(32, 'pitch', 40.0, 5.0, 70.0) anda(33, 'pitch', -40.0, 5.0, 70.0)
        anda(34, 'yaw', -60.0, -60.0, 60.0) anda(35, 'yaw', 60.0, -60.0, 60.0)
    end
    if not insp.noPainel and not insp.pad then
        if IsDisabledControlJustPressed(0, 14) then insp.dist = math.min(K.dist * 1.6, insp.dist + 0.1) end
        if IsDisabledControlJustPressed(0, 15) then insp.dist = math.max(K.dist * 0.6, insp.dist - 0.1) end
    end
    camMaq(e)
    local sig = (insp.cor or '') .. (insp.n or 0) .. (insp.prod or '')
    if sig ~= insp.sig or e.t == 'resina' and not resinas[id] and (insp.n or 0) > 0 or C.Equip[e.t].manivela and not Sep.est[id] and (insp.n or 0) > 0 then insp.sig = sig previaMaq(id, e) end
    return true
end

RegisterNUICallback('maq', function(m, cb)
    local r = {}
    if insp and insp.maq and type(m) == 'table' then
        insp.noPainel = m.painel == true
        if m.sair then insp.sair = true
        elseif type(m.carga) == 'table' then   -- mudou a escolha: { { qual, quantos }, ... }
            local X, n, soma, cor, t = C.Equip[insp.tipo] or {}, 0, 0, nil, {}
            local P = insp.band and L.produto(tostring(m.prod)) or nil
            local pecas, grupos, ng = {}, {}, 0   -- cada peca com a cor e o numero da cepa ou variedade, na mesma ordem do servidor
            insp.prod = P and P.id
            for _, c in ipairs(m.carga) do
                local x, q = insp.lista[math.tointeger(c[1]) or 0], math.tointeger(c[2]) or 0
                if x and q > 0 then n, soma, cor, t[#t + 1] = n + q, soma + (P and not P.cog and L.notaBud(x.q, x.curado) or x.q) * q, cor or x.cor, c[1] .. ':' .. q
                    if P then
                        if not grupos[x.cepa] then ng = ng + 1 grupos[x.cepa] = ng end
                        for _ = 1, q do pecas[#pecas + 1] = { cor = x.cor, g = grupos[x.cepa] } end
                    end
                end
            end
            table.sort(pecas, function(a, b) return a.g < b.g end)   -- junta as da mesma: as que esperam entram uma variedade por vez
            insp.n, insp.cor, insp.carga, insp.pecas = n, cor, table.concat(t, ','), pecas
            if n > 0 then
                local q = math.min(X.teto or 100, math.floor(soma / n + 0.5))
                r = { q = q, qNome = ((X.cog or P and P.cog) and L.cogFaixa or L.faixa)(q) }
            end
            local max, min = X.buds, X.min or X.buds
            if P then max, min = insp.limite * P.buds, P.buds end
            if m.ir and n <= max and n >= min and n % (P and P.buds or 1) == 0 then insp.ir, insp.sair = insp.carga, true end
        end
    end
    cb(r)
end)

abrirMaq = function(id)
    if insp or mirando or calor or forca or Sep.eu or Band.eu or not Pose.livre() then return end
    local e = equips[id]
    if not e then return end
    local X = C.Equip[e.t]
    if prensas[id] or resinas[id] or Sep.est[id] then return W:Notify(_T('Ainda está em uso. Espere um instante.'), 'error') end
    local n = GetEntityForwardVector(e.obj)
    local eu = { id = id, maq = true, tipo = e.t, ferramenta = 'maquina', alvos = {}, sobre = {}, lista = {}, alto = 0.0, yaw = -18.0, pitch = 22.0,
        dist = X.cam.dist, yaw0 = math.deg(math.atan(-n.y, -n.x)) }   -- a frente das duas e -y
    insp = eu
    eu.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamFov(eu.cam, 50.0)
    camMaq(e)
    RenderScriptCams(true, true, 600, true, true)
    local c = GetEntityCoords(e.obj)
    eu.pose = Pose.comecar(c, e.t == 'prensa' and Pose.MEXER.pe or Pose.MEXER)   -- a prensa tem mesa propria: sempre em pe
    Pad.abre(eu)
    SendNUIMessage({ action = 'maq', on = true, pad = Pad.tela:open(), tema = C.Tema, tipo = e.t, nome = X.nome, quer = X.buds, min = X.min })
    CreateThread(function()
        local l = W:Callback('d11_drogas:buds', tonumber(id))
        if insp ~= eu then return end
        eu.lista = type(l) == 'table' and l or {}
        SendNUIMessage({ action = 'maq', on = true, lista = eu.lista })
    end)
    CreateThread(function()
        while insp == eu do
            local ok, vivo = pcall(frameMaq)
            if not ok then print('[d11_drogas] maquina: ' .. tostring(vivo)) end
            if not ok or not vivo then break end
            Wait(0)
        end
        if insp ~= eu then Drogas.largarVez() return soltarPrevia(id) end
        SendNUIMessage({ action = 'maq', on = false })
        fecharInsp()
        if not eu.ir then Drogas.largarVez() return soltarPrevia(id) end
        TriggerServerEvent('d11_drogas:prensar', tonumber(id), eu.ir)   -- os buds da previa ficam ate o estado de verdade chegar
        Drogas.largarVez()   -- daqui em diante a maquina rodando e que segura
        Wait(2500)
        if not (insp and insp.id == id) then soltarPrevia(id) end
    end)
end

-- ------------------------------------------------------------------ bandeja de bolar (spec §23.8.0)
-- GlobalState.d11DrogasBandeja diz quem usa e quanto ja fez; cada cliente monta a cena na copia dele. Quem usa ve de perto, com o cursor:
-- cada coisa e uma peca que se pega, arrasta e solta. Band.eu = usando { k = chave no estado, b = base, st = cena, P, mao = peca na mao, ... }.
-- st = { cor, P, pos = { dich, tampa, pilha, ... = { x, y, giro } }, m = na pilha, mo = moidos ainda no dichavador, n = prontos, de, usados = punhados,
--        buds = { { x, y, giro, em = 'dich' ou o saquinho, foi } }, aberto = sem tampa, giro = volta da tampa, moi = quanto ja girou, desp = despejando { t, x, y },
--        papeis = { { x, y, giro, id, pit, ch = punhados, k = enrolando } }, soltas = piteiras fora da caixa, sacos = { { x, y, giro, id, fecha } } }. Nada tem ordem.
local BX = C.Bandeja
-- pecas = { { cor, g } }: cada uma com a sua cepa ou variedade (g); sem isso, tudo da mesma cor. O que nao cabe na bandeja espera em st.fila.
function Band.nova(cor, P, nb, de, pecas)
    local st = { cor = cor or 'natur', P = P, pos = {}, buds = {}, papeis = {}, soltas = {}, sacos = {}, m = 0, mo = 0, n = 0, de = de or 0, usados = 0, giro = 0.0, moi = 0.0, id = 0, prontos = {}, fila = {} }
    for k, p in pairs(BX.lugar) do if type(p[1]) == 'number' then st.pos[k] = { p[1], p[2], p[3] } end end
    for i = 1, nb do
        local o = pecas and pecas[i] or {}
        local b = { 0.0, 0.0, i * 67.0 % 360.0, resta = o.resta or P.pitadas, cor = o.cor or st.cor, g = o.g or 1 }   -- resta = pitadas que o monte ainda tem
        if i <= #BX.buds then b[1], b[2], st.buds[i] = BX.buds[i][1], BX.buds[i][2], b else st.fila[#st.fila + 1] = b end
    end
    return st
end
function Band.repor(st)   -- usou uma peca: a proxima da fila aparece no lugar mais vazio
    while st.fila[1] do
        local soltas, lugar, longe = {}, nil, -1.0
        for _, b in ipairs(st.buds) do if not b.foi and not b.em then soltas[#soltas + 1] = b end end
        if #soltas >= #BX.buds then return end
        for _, l in ipairs(BX.buds) do
            local d = 1.0
            for _, b in ipairs(soltas) do d = math.min(d, (b[1] - l[1]) ^ 2 + (b[2] - l[2]) ^ 2) end
            if d > longe then lugar, longe = l, d end
        end
        local b = table.remove(st.fila, 1)
        b[1], b[2] = lugar[1], lugar[2]
        st.buds[#st.buds + 1] = b
    end
end
function Band.serve(st, s, b)   -- cada saquinho leva uma cepa ou variedade so
    local a = Band.em(st, s)[1]
    return not a or a.g == b.g
end
function Band.vaso(P) return P.mini and 'mini' or P.buds > 1 and not P.pequeno and 'saco35' or 'saco' end   -- que medidas o recipiente usa (BX.meias e BX.lugar)
function Band.precisaPit(st) return BX.piteira[st.cor] == true end
function Band.erva(st) return math.max(0, st.m * BX.punhados - st.usados) end   -- punhados na pilha
function Band.pronto(st, p) return p.ch >= BX.punhados and (p.pit or not Band.precisaPit(st)) end   -- a seda ja pode enrolar
function Band.em(st, onde)   -- os buds que estao no dichavador ou num saquinho
    local t = {}
    for _, b in ipairs(st.buds) do if not b.foi and b.em == onde then t[#t + 1] = b end end
    return t
end
-- Onde o bud aparece: x, y, z, escala, achatado. No dichavador e no saquinho cada um tem o seu canto.
function Band.onde(st, b)
    if not b.em then return b[1], b[2], (st.P.peca and 0.0010 or 0.0125) + (b.z or 0.0), b.monte and 0.18 or 0.44, b.monte and 0.24 or 0.44 end   -- o bud tem a origem no meio; as pecas de cogumelo, embaixo
    local i, irmaos = 1, Band.em(st, b.em)
    for k, o in ipairs(irmaos) do if o == b then i = k end end
    if b.em == 'dich' then
        local d, a = st.pos.dich, math.rad(i * 120.0 + (st.aberto and 0.0 or st.giro))
        local r = #irmaos > 1 and 0.0125 or 0.0
        if i > 3 then a, r = a + 1.0, 0.007 end
        return d[1] + r * math.cos(a), d[2] + r * math.sin(a), (st.aberto and (i > 3 and 0.026 or 0.015) or 0.012) + (d.z or 0.0), 0.29, st.aberto and 0.27 or 0.16
    end
    local s, grande = b.em, Band.vaso(st.P) == 'saco35'
    if st.P.mini then   -- o po fica dentro: no vao entre as metades da capsula
        local n, g = st.P.buds, math.rad(s[3] or 0.0)
        local r = 0.0045 * (i - (n + 1) / 2)
        return s[1] + r * math.cos(g), s[2] + r * math.sin(g), (s.z or 0.0) + 0.0015, 0.14, 0.24
    end
    if st.P.pequeno then return s[1] + ((i - 1) % 2 - 0.5) * 0.028, s[2] - 0.012 + (1 - (i - 1) // 2) * 0.019, (s.z or 0.0) + 0.006, 0.40, 0.24 end
    return s[1] + (grande and ((i - 1) % 2 - 0.5) * 0.036 or 0.0), s[2] - 0.012 + (grande and ((i - 1) // 2 - 0.5) * -0.034 or 0.0), (s.z or 0.0) + 0.007, 0.40, 0.24
end

-- O que aparece: { chave, modelo, x, y, z, inclina, gira, escala x, y, z, alfa, peca, tomba, nasce }. eu = quem usa (nil = os outros ou a previa), t = agora.
-- nasce = { x, y }: de onde a peca vem quando aparece; 0 = nao suaviza.
local SOBRA = { natur = 0.0095, maroon = 0.0055, romance = 0.0095 }   -- a ponta torcida passa da seda
local DESP = { sobe = 300, cai = 1150, fim = 1500 }   -- despejar (ms)
function Band.cena(st, base, t0)
    local t, cor, P, pos = {}, st.cor, st.P, st.pos
    local function por(...) t[#t + 1] = { ... } end
    if base then por('base', base, 0.0, 0.0, -BX.fundo, 0.0, 0.0) end
    for i, b in ipairs(st.buds) do
        if not b.foi then
            local x, y, z, s, a = Band.onde(st, b)
            local ke = P.pecaEsc or 1.0   -- cogumelo seco e po: modelos no tamanho real e ja deitados
            local fe = P.mini and t0 and type(b.em) == 'table' and b.em.fecha
            if fe then ke = ke * math.max(0.05, math.min(1.0, (fe - t0) / 450)) end   -- fechando: o po some la dentro
            if b.resta then ke = ke * (0.55 + 0.45 * b.resta / P.pitadas) end   -- o monte diminui a cada pitada
            por('bud' .. i, P.peca and P.peca:format(b.cor or cor) or 'd11_drogas_bud_' .. (b.cor or cor), x, y, z, P.peca and 0.0 or 88.0, b[3], s * ke, s * ke, a * ke, 255, b, nil, b.monte)
        end
    end
    if P.dichavar then
        local d, tp, erva = pos.dich, pos.tampa, 'd11_drogas_erva_' .. cor
        local x, y, z, inc, sobra = d[1], d[2], d.z or 0.0, 0.0, 1.0   -- sobra = quanto do moido ainda esta dentro
        local dp = st.desp and t0 and st.desp
        if dp then
            local q = t0 - dp.t
            if q < DESP.cai then x, y, z, inc = dp.x, dp.y + 0.010, 0.088, q < DESP.sobe and 25.0 or 112.0 + 7.0 * math.sin(q / 45.0) end   -- vira e sacode
            sobra = 1.0 - math.max(0.0, math.min(1.0, (q - DESP.sobe) / (DESP.cai - DESP.sobe)))
            if q > DESP.sobe and q < DESP.cai + 150 then
                for i = 1, 7 do   -- o po caindo
                    local f = ((q - DESP.sobe) / 260.0 + i / 7.0) % 1.0
                    por('gr' .. i, erva, dp.x + 0.016 * math.sin(i * 2.4), dp.y + 0.010 * math.cos(i * 1.7), 0.052 * (1.0 - f * f), 0.0, i * 50.0, 0.18, 0.18, 0.7, 255, nil, nil, 0)
                end
            end
        elseif d.z and st.mo > 0 then inc = 18.0 end   -- na mao, cheio: ja vai inclinado
        por('dich', 'd11_drogas_dichavador_base', x, y, z, inc, d[3], nil, nil, nil, 255, 'dich')
        if st.mo > 0 and sobra > 0.05 and st.aberto and inc < 90.0 then por('moido', erva, x, y, z + 0.010, inc, 0.0, 0.62, 0.70, 0.5 + 0.12 * st.mo, 255, 'dich') end
        if st.aberto then por('tampa', 'd11_drogas_dichavador_tampa', tp[1], tp[2], tp.z or 0.0, 0.0, tp[3], nil, nil, nil, 255, 'tampa')
        else por('tampa', 'd11_drogas_dichavador_tampa', d[1], d[2], 0.0195 + (d.z or 0.0), 0.0, st.giro, nil, nil, nil, 255, 'dich') end
        por('cseda', 'd11_drogas_caixaseda', pos.seda[1], pos.seda[2], pos.seda.z or 0.0, 0.0, pos.seda[3], nil, nil, nil, 255, 'seda')
        if Band.precisaPit(st) then por('cpit', 'd11_drogas_caixapiteira', pos.pit[1], pos.pit[2], pos.pit.z or 0.0, 0.0, pos.pit[3], nil, nil, nil, 255, 'pit') end
        local h = Band.erva(st) + (dp and st.mo * BX.punhados * (1.0 - sobra) or 0.0)
        if h > 0 then
            local s = 0.30 + 0.75 * math.sqrt(h / math.max(1, math.max(5, st.de) * BX.punhados))
            por('pilha', erva, pos.pilha[1], pos.pilha[2], pos.pilha.z or 0.0, 0.0, 0.0, s, s, s * 1.25, 255, 'pilha')
        end
        for _, p in ipairs(st.papeis) do
            local px, py, pz, k = p[1], p[2], p.z or 0.0, p.k or 0.0
            local id, caixa = p.id, { pos.seda[1], pos.seda[2] }
            if Band.pronto(st, p) then
                py = py + 0.022 * k
                local q = (k - 0.5) * 2.0
                if k < 0.8 then por('sedac' .. id, 'd11_drogas_seda_' .. cor, px, py, pz, 0.0, 0.0, 1.0, 1.0 - 0.75 * k, 1.0 + 0.5 * k, 255, p) end   -- a seda fecha
                if q > 0.0 then por('bas' .. id, 'd11_drogas_baseado_' .. cor, px + (SOBRA[cor] or 0.0), py, pz + 0.0085 + 0.003 * q, 0.0, 180.0, 1.0, 0.6 + 0.4 * q, 0.6 + 0.4 * q, 255, p) end   -- boca do lado da piteira
            else
                por('papel' .. id, 'd11_drogas_papel', px, py, pz, 0.0, p[3], nil, nil, nil, 255, p, nil, caixa)
                if p.pit then por('pitp' .. id, 'd11_drogas_piteira', px - 0.0455, py, pz + 0.001, 0.0, 0.0, nil, nil, nil, 255, p) end
                if p.ch > 0 then por('ervap' .. id, erva, px + 0.010, py, pz + 0.001, 0.0, 0.0, 0.30 + 0.28 * p.ch, 0.17, 0.35 + 0.12 * p.ch, 255, p) end
            end
        end
        for _, p in ipairs(st.soltas) do por('solta' .. p.id, 'd11_drogas_piteira', p[1], p[2], (p.z or 0.0) + 0.001, 0.0, p[3], nil, nil, nil, 255, p, nil, { pos.pit[1], pos.pit[2] }) end
        local g = st.punhado
        if g then por('punhado', erva, g[1], g[2], 0.028, 0.0, 0.0, 0.34, 0.34, 0.80, 255, g, nil, { pos.pilha[1], pos.pilha[2] }) end
        for i = 1, math.min(12, st.n * P.rende) do
            por('ok' .. i, 'd11_drogas_baseado_' .. cor, pos.pronto[1] - 0.031 + 0.0205 * ((i - 1) % 4), pos.pronto[2], 0.0085 + 0.0150 * ((i - 1) // 4), 0.0, 90.0 + i * 3.0 % 7.0 - 3.0, nil, nil, nil, 255, nil, nil, st.saiu)
        end
    else
        local grande, esc, chao = Band.vaso(P) == 'saco35', P.esc, P.reto and 0.0005 or nil   -- chao: o modelo ja nasce apoiado (o saquinho tem a origem no meio)
        local nome = grande and 'd11_drogas_saco35_' or 'd11_drogas_saco1_'
        local vazio, deita = P.vazio or nome .. 'vazio', P.reto and 0.0 or -90.0   -- produtos de cogumelo trazem os modelos
        local function cheio(i) local c = st.prontos[i] or cor return P.cheio and P.cheio:format(c) or nome .. c end   -- cada um na cor do que tem dentro
        por('csaco', P.fonte or 'd11_drogas_caixasaco', pos.saqs[1], pos.saqs[2], pos.saqs.z or 0.0, 0.0, pos.saqs[3], nil, nil, nil, 255, 'saqs')
        for _, s in ipairs(st.sacos) do
            if P.abre then   -- capsula: as metades abertas; cheia, elas correm uma para a outra e fecham
                local v = P.abre[3] * (s.fecha and t0 and math.max(0.0, math.min(1.0, (s.fecha - t0) / 450)) or 1.0)
                local cx, cy = v * math.cos(math.rad(s[3])), v * math.sin(math.rad(s[3]))
                for k = 1, 2 do local d = k == 1 and 1.0 or -1.0 por('saco' .. s.id .. '_' .. k, P.abre[k], s[1] + cx * d, s[2] + cy * d, (s.z or 0.0) + chao, 0.0, s[3], esc, esc, esc, 255, s, nil, { pos.saqs[1], pos.saqs[2] }) end
            else por('saco' .. s.id, vazio, s[1], s[2], (s.z or 0.0) + 0.008, deita, s[3], 1.0, not P.reto and #Band.em(st, s) > 0 and 2.2 or 1.0, 1.0, 255, s, nil, { pos.saqs[1], pos.saqs[2] }) end
        end
        for i = 1, P.mini and math.min(10, st.n) or 0 do   -- capsulas prontas: lado a lado
            por('ok' .. i, cheio(i), pos.pronto[1] + ((i - 1) % 2 - 0.5) * 0.042, pos.pronto[2] + 0.048 - 0.024 * ((i - 1) // 2), chao, 0.0, i * 37.0 % 24.0 - 12.0, esc, esc, esc, 255, nil, nil, st.saiu)
        end
        for i = 1, P.mini and 0 or math.min(5, st.n) do
            por('ok' .. i, cheio(i), pos.pronto[1] - 0.004 * (i % 2), pos.pronto[2] + ({ 0.0, 0.008, -0.006, 0.004, -0.002 })[i], 0.006 + 0.007 * (i - 1), deita, ({ 6.0, -7.0, 2.0, -3.0, 5.0 })[i], nil, nil, nil, 255, nil, nil, st.saiu)
        end
    end
    return t
end
-- Peso nas pecas: cada uma vai atras do lugar dela em vez de pular, e a que esta na mao balanca com o movimento.
function Band.suave(vis, cena, naMao, dt)
    local vivo, f = {}, 1.0 - math.exp(-math.min(dt, 0.1) * 17.0)
    for _, c in ipairs(cena) do
        local k, v = c[1], vis[c[1]]
        vivo[k] = true
        if c[14] ~= 0 and k ~= 'base' then
            for i = 8, 10 do c[i] = c[i] or 1.0 end
            if not v then
                local n = c[14]
                v = { n and n[1] or c[3], n and n[2] or c[4], n and 0.030 or c[5], c[6], c[7], c[8], c[9], c[10], tx = 0.0, ty = 0.0 }
                vis[k] = v
            end
            local vx, vy = v[1], v[2]
            for i = 1, 8 do
                local d = c[i + 2] - v[i]
                if i == 5 then d = (d + 180.0) % 360.0 - 180.0 end
                v[i] = math.abs(d) < 0.00002 and v[i] + d or v[i] + d * f
            end
            local solto = naMao ~= nil and c[12] == naMao
            local function vai(a, q) q = solto and math.max(-24.0, math.min(24.0, q)) or 0.0 a = a + (q - a) * f return math.abs(a) < 0.02 and 0.0 or a end
            v.tx, v.ty = vai(v.tx, (v[1] - vx) / math.max(dt, 0.004) * 45.0), vai(v.ty, (v[2] - vy) / math.max(dt, 0.004) * -45.0)
            for i = 1, 8 do c[i + 2] = v[i] end
            c[6], c[13] = c[6] + v.ty, v.tx
        end
    end
    for k in pairs(vis) do if not vivo[k] then vis[k] = nil end end
    return cena
end

-- Poe os objetos da cena no lugar, so mexendo no que mudou. d = { obj = {} } (guarda), b = base { x, y, z, h }. Pode esperar modelo.
function Band.montar(d, b, cena, aceso, aceso2)
    local vivo = {}
    for _, c in ipairs(cena) do
        local k = c[1]
        vivo[k] = true
        local o = d.obj[k]
        if o and o.m ~= c[2] then apagar(o.obj) o = nil d.obj[k] = nil end
        local x, y = L.daBandeja(b, c[3], c[4])
        local z = b.z + BX.fundo + c[5]
        if not o then
            local novo = objeto(c[2], x, y, z, b.h)
            if d.fim then apagar(novo) return end   -- fechou enquanto o modelo carregava
            o = { m = c[2], obj = novo }
            d.obj[k] = o
            if novo then SetEntityCollision(novo, false, false) prenderSala(novo) end
        end
        if o.obj then
            local s = o.s
            local mudou = not s or b ~= o.b
            if not mudou then for i = 3, 13 do if i ~= 11 and i ~= 12 and s[i] ~= c[i] then mudou = true break end end end
            if mudou then
                SetEntityCoordsNoOffset(o.obj, x, y, z, false, false, false)
                SetEntityRotation(o.obj, c[6], c[13] or 0.0, b.h + c[7], 2, true)
                if c[8] then
                    local f, r, u = GetEntityMatrix(o.obj)   -- frente (y), direita (x), cima
                    f, r, u = f * c[9], r * c[8], u * c[10]
                    SetEntityMatrix(o.obj, f.x, f.y, f.z, r.x, r.y, r.z, u.x, u.y, u.z, x, y, z)
                end
                o.s, o.b = c, b
            end
            local luz = c[12] ~= nil and (c[12] == aceso or c[12] == aceso2)
            if luz ~= (o.luz == true) then o.luz = luz contorno(o.obj, luz) end
        end
    end
    for k, o in pairs(d.obj) do if not vivo[k] then apagar(o.obj) d.obj[k] = nil end end
end
function Band.apagarCena(d)
    if not d then return end
    d.fim = true
    for _, o in pairs(d.obj) do apagar(o.obj) end
    d.obj = {}
end
function Band.baseDe(k, v)   -- colocada: o objeto dela; do bolso: onde o jogador abriu
    if v and v.a then return { x = v.x, y = v.y, z = v.z, h = v.h } end
    local e = equips[k]
    if not e or not DoesEntityExist(e.obj) then return nil end
    local c = GetEntityCoords(e.obj)
    return { x = c.x, y = c.y, z = c.z, h = ((e.h or 0.0) + (v and v.l and 180.0 or 0.0)) % 360.0 }
end
function Band.limparId(k)
    Band.apagarCena(Band.des[k])
    Band.des[k] = nil
end
-- As dos outros: a cena so muda quando o servidor avisa.
function Band.outros()
    local eu, perto = GetPlayerServerId(PlayerId()), GetEntityCoords(PlayerPedId())
    for k in pairs(Band.des) do if not Band.est[k] then Band.limparId(k) end end
    for k, v in pairs(Band.est) do
        local b = v.s ~= eu and (v.i or 0) == Pose.instancia() and Band.baseDe(k, v) or nil
        if not b or #(perto - vector3(b.x, b.y, b.z)) > BX.ver then Band.limparId(k)
        elseif not Band.des[k] or Band.des[k].v ~= v then
            local P = L.produto(v.p)
            local pecas, prontos = nil, {}
            if P and v.g then   -- varias de uma vez: o que falta e o que ja saiu de cada uma
                pecas = {}
                for i, g in ipairs(v.g) do
                    local n = P.pitadas and math.ceil((g.de - g.n) / P.pitadas) or (g.de - g.n) * v.b
                    for j = 1, n do pecas[#pecas + 1] = { cor = g.c, g = i, resta = j == 1 and P.pitadas and g.n % P.pitadas > 0 and P.pitadas - g.n % P.pitadas or nil } end
                    for _ = 1, g.n do prontos[#prontos + 1] = g.c end
                end
            end
            local st = P and Band.nova(v.c, P, pecas and #pecas or P.pitadas and math.ceil((v.de - v.n) / P.pitadas) or (v.de * v.b) - (P.dichavar and v.m or v.n * v.b), v.de, pecas)
            if P and P.pitadas and not pecas and st.buds[1] and v.n % P.pitadas > 0 then st.buds[1].resta = P.pitadas - v.n % P.pitadas end   -- o monte ja aberto
            if st then
                st.m, st.n, st.usados, st.prontos = v.m, v.n, v.n * BX.punhados, prontos
                local lp, ls = BX.lugar.papel[1], BX.lugar[Band.vaso(P)][1]
                if P.dichavar and v.m > v.n then st.papeis[1], st.usados = { lp[1], lp[2], 0.0, id = 1, pit = true, ch = BX.punhados }, st.usados + BX.punhados
                elseif not P.dichavar and v.n < v.de then st.sacos[1] = { ls[1], ls[2], 0.0, id = 1 } end
                local d = Band.des[k] or { obj = {} }
                d.v, Band.des[k] = v, d
                Band.montar(d, d.b or b, Band.cena(st, v.a and 'd11_drogas_bandeja_' .. v.a or nil))
                d.b = d.b or b
            end
        end
    end
end
CreateThread(function()
    while true do
        if next(Band.est) or next(Band.des) then
            local ok, err = pcall(Band.outros)
            if not ok then print('[d11_drogas] maquina: ' .. tostring(err)) end
        end
        Wait(300)
    end
end)

-- ---- camera: do painel (as duas caixas na tela) para perto, sem corte
function Band.olhar(b, K)
    local a = math.rad(K.sobe)
    local tx, ty = L.daBandeja(b, K.lado, K.y)
    local cx, cy = L.daBandeja(b, K.lado, K.y - math.cos(a) * K.dist)
    local z = b.z + BX.fundo
    return { c = vector3(cx, cy, z + math.sin(a) * K.dist), a = vector3(tx, ty, z), fov = K.fov }
end
function Band.camera(eu, dt)
    eu.j = math.max(0.0, math.min(1.0, (eu.j or 0.0) + (eu.trabalha and dt or -dt) / 0.6))   -- terminou: volta para o painel
    local j, p, q = eu.j * eu.j * (3.0 - 2.0 * eu.j), eu.longe, eu.perto
    local v = { c = p.c + (q.c - p.c) * j, a = p.a + (q.a - p.a) * j, fov = p.fov + (q.fov - p.fov) * j }
    eu.ve = v
    SetCamCoord(eu.cam, v.c.x, v.c.y, v.c.z)
    PointCamAtCoord(eu.cam, v.a.x, v.a.y, v.a.z)
    SetCamFov(eu.cam, v.fov)
end

-- ---- pegar, arrastar e soltar
local MEIA = BX.meias
function Band.meia(st, t) return MEIA[t == 'saco' and Band.vaso(st.P) or t] end
local function dentro(st, t, p, x, y, folga)
    local m = Band.meia(st, t)
    return p ~= nil and math.abs(x - p[1]) <= m[1] + (folga or 0.0) and math.abs(y - p[2]) <= m[2] + (folga or 0.0)
end
local function prende(st, t, x, y)   -- sem sair da bandeja
    local m = Band.meia(st, t)
    return math.max(-BX.meia[1] + m[1], math.min(BX.meia[1] - m[1], x)), math.max(-BX.meia[2] + m[2], math.min(BX.meia[2] - m[2], y))
end
local function tira(lista, p) for i, o in ipairs(lista) do if o == p then table.remove(lista, i) return end end end
local function som() PlaySoundFrontend(-1, 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end
function Band.solidas(st)   -- pecas que ocupam lugar agora: { tipo, posicao, quem acende }
    local t, p = {}, st.pos
    local function add(tipo, onde, quem) t[#t + 1] = { tipo, onde, quem or tipo } end
    for _, o in ipairs(st.soltas) do add('solta', o, o) end
    for _, o in ipairs(st.papeis) do add('papel', o, o) end
    for _, o in ipairs(st.sacos) do add('saco', o, o) end
    if st.P.dichavar then
        add('dich', p.dich) add('seda', p.seda)
        if st.aberto then add('tampa', p.tampa) end
        if Band.precisaPit(st) then add('pit', p.pit) end
        if Band.erva(st) > 0 or st.desp then add('pilha', p.pilha) end
    else add('saqs', p.saqs) end
    add('pronto', p.pronto)
    return t
end
function Band.livre(st, t, x, y, eu)   -- a peca t cabe aqui sem cair em cima de outra? eu = a propria
    local m = Band.meia(st, t)
    for _, o in ipairs(Band.solidas(st)) do
        local n, p = Band.meia(st, o[1]), o[2]
        if p ~= eu and math.abs(x - p[1]) < m[1] + n[1] and math.abs(y - p[2]) < m[2] + n[2] then return false end
    end
    return true
end
function Band.vaga(st, t, x, y, eu, lugares)   -- onde a peca fica: ali mesmo, ou o primeiro lugar livre da lista
    x, y = prende(st, t, x, y)
    if Band.livre(st, t, x, y, eu) then return x, y end
    for _, l in ipairs(lugares or {}) do if Band.livre(st, t, l[1], l[2], eu) then return l[1], l[2] end end
end
-- O que o cursor pega em x, y: gesto, peca (tabela da posicao), o que acende. direito = so mudar de lugar.
function Band.sob(st, x, y, direito)
    local melhor, md
    for _, b in ipairs(st.buds) do
        if not b.foi and not (b.em == 'dich' and (direito or not st.aberto or st.desp)) and not (b.em and b.em ~= 'dich' and (direito or b.em.fecha or st.P.mini)) then
            local bx, by = Band.onde(st, b)
            local d, r = (bx - x) ^ 2 + (by - y) ^ 2, b.em and 0.014 or 0.024
            if d < r * r and (not md or d < md) then melhor, md = b, d end
        end
    end
    if melhor then return 'bud', melhor, melhor end
    for _, o in ipairs(Band.solidas(st)) do
        local t, p, quem = o[1], o[2], o[3]
        if t ~= 'pronto' and dentro(st, t, p, x, y, t == 'solta' and 0.006 or 0.002) then
            if t == 'dich' and st.desp or t == 'pilha' and st.desp or p.fecha then return nil end
            if direito then return 'mover', p, quem, t end
            if t == 'papel' and Band.pronto(st, p) then return 'enrolar', p, quem end
            if t == 'dich' then return not st.aberto and 'girar' or st.mo > 0 and #Band.em(st, 'dich') == 0 and 'despejar' or 'mover', p, quem, t end
            if t == 'pilha' then return 'punhado', nil, quem end
            if t == 'seda' then return #st.papeis < math.min(BX.abertos, st.de - st.n) and 'papel' or nil, nil, quem end
            if t == 'saqs' then return #st.sacos < math.min(BX.abertos, st.de - st.n) and 'saco' or nil, nil, quem end
            if t == 'pit' then
                local falta = st.de - st.n - #st.soltas
                for _, s in ipairs(st.papeis) do if s.pit then falta = falta - 1 end end
                return falta > 0 and #st.soltas < BX.abertos and 'solta' or nil, nil, quem
            end
            return 'mover', p, quem, t
        end
    end
end
function Band.pegar(eu, x, y, direito)
    local st = eu.st
    local g, p, luz, que = Band.sob(st, x, y, direito)
    if not g then
        local s = st.pos.saqs
        if not direito and not st.P.dichavar and dentro(st, 'saqs', s, x, y, 0.002) and #st.sacos + st.n >= st.de then   -- ja puxou todos os que escolheu
            eu.aviso = { GetGameTimer() + 2500, _T('Você escolheu material para %d %s'):format(st.de, st.de == 1 and st.P.um or st.P.varios) }
        end
        return
    end
    local m = { t = g, p = p, luz = luz, que = que or g, direito = direito }
    if g == 'papel' or g == 'solta' or g == 'saco' then   -- sai da caixa
        st.id = st.id + 1
        p = { x, y, ({ -6.0, 4.0, -2.0, 7.0 })[st.id % 4 + 1], id = st.id, ch = 0, z = 0.030 }
        local lista = g == 'papel' and st.papeis or g == 'solta' and st.soltas or st.sacos
        lista[#lista + 1] = p
        m.p, m.luz, m.novo, m.t = p, p, true, 'mover'
    elseif g == 'punhado' then
        st.punhado, st.usados = { x, y }, st.usados + 1
        m.p, m.luz = st.punhado, st.punhado
    elseif g == 'enrolar' then m.y0, m.hist = y, {}
    elseif g == 'bud' and p.resta and not direito then   -- tira uma pitada do monte
        local b = { x, y, p[3], monte = p, cor = p.cor, g = p.g }
        p.resta = p.resta - 1
        p.foi = p.resta == 0
        st.buds[#st.buds + 1] = b
        m.p, m.luz = b, b
    elseif g == 'bud' and p.em then p[1], p[2], p.em, m.era = x, y, nil, p.em end   -- tirou de dentro
    m.de, m.dx, m.dy = { m.p[1], m.p[2] }, m.p[1] - x, m.p[2] - y
    eu.mao = m
end
-- Dois cliques rapidos no dichavador (ou na tampa solta) tiram e poem a tampa. Clique = apertar e soltar logo, quase sem mexer.
function Band.tampa(eu, t)
    local st, tp, d = eu.st, eu.st.pos.tampa, eu.st.pos.dich
    if st.aberto then st.aberto, st.giro = false, tp[3] som() return end
    local perto = { BX.lugar.tampa }
    for i = 0, 7 do local a = i * math.pi / 4 local x, y = prende(st, 'tampa', d[1] + 0.100 * math.cos(a), d[2] + 0.100 * math.sin(a)) perto[i + 2] = { x, y } end
    local x, y = Band.vaga(st, 'tampa', tp[1], tp[2], tp, perto)
    if not x then eu.aviso = { t + 1500, _T('Abra espaço para a tampa') } return end
    st.aberto, tp[1], tp[2], tp[3] = true, x, y, st.giro % 360.0
    som()
end
function Band.duplo(eu, x, y, t)   -- apertou: e o segundo clique?
    local st, c = eu.st, eu.clique
    local em = st.P.dichavar and not st.desp and (dentro(st, 'dich', st.pos.dich, x, y, 0.002) or st.aberto and dentro(st, 'tampa', st.pos.tampa, x, y, 0.002))
    local foi = em and c and c.vale and t - c.t <= BX.duplo and (x - c.x) ^ 2 + (y - c.y) ^ 2 < 0.015 ^ 2
    eu.clique = em and not foi and { t = t, x = x, y = y } or nil
    if foi then Band.tampa(eu, t) end
    return foi
end
local function voltas(st) return (BX.voltas + BX.voltaMais * math.max(0, #Band.em(st, 'dich') - 1)) * 360.0 end   -- mais buds, mais voltas
function Band.mexer(eu, x, y, t)   -- arrastando
    local m, st = eu.mao, eu.st
    if m.t == 'girar' then
        local dx, dy = x - m.p[1], y - m.p[2]
        local r2 = dx * dx + dy * dy
        if r2 < 0.008 ^ 2 then m.ang = nil return end   -- no meio da tampa o angulo pula
        local a = math.deg(math.atan(dy, dx))
        if m.ang then
            local d = math.max(-40.0, math.min(40.0, (a - m.ang + 180.0) % 360.0 - 180.0))
            st.giro = st.giro + d
            local buds = Band.em(st, 'dich')
            if #buds > 0 then
                st.moi = st.moi + d
                if math.abs(st.moi) >= voltas(st) then   -- moeu tudo o que estava dentro
                    for _, b in ipairs(buds) do b.foi, st.mo = true, st.mo + 1 TriggerServerEvent('d11_drogas:bolar', 'moer', 1) end
                    st.moi = 0.0
                    som()
                    Pad.vibra(eu, 160, 160)
                end
            end
        end
        m.ang = a
    elseif m.t == 'enrolar' then
        local pp = m.p
        pp.k = math.max(0.0, math.min(1.0, (y - m.y0) / BX.curso))
        local hi = m.hist
        hi[#hi + 1] = { t, pp.k }
        while #hi > 1 and t - hi[1][1] > 150 do table.remove(hi, 1) end
        -- velocidade nos ultimos 150 ms (conta pelo menos 60 ms, para um tranco do mouse sozinho nao entortar)
        if (pp.k - hi[1][2]) / math.max(0.06, (t - hi[1][1]) / 1000) > BX.rapido then m.torto = true end
        if pp.k >= 1.0 then
            tira(st.papeis, pp)
            st.saiu, st.n, eu.mao, eu.solto = { pp[1], pp[2] + 0.022 }, st.n + 1, nil, true
            eu.aviso = m.torto and { t + 1500, _T('Rápido demais: saiu torto') } or nil
            TriggerServerEvent('d11_drogas:bolar', m.torto and 'torto' or 'feito', 1)
            som()
            Pad.vibra(eu, m.torto and 260 or 120, m.torto and 200 or 120)
        end
    else
        m.p[1], m.p[2] = prende(st, m.t == 'bud' and 'bud' or m.que == 'punhado' and 'bud' or m.que == 'despejar' and 'dich' or m.que, x + m.dx, y + m.dy)
        m.p.z = 0.030
    end
end
-- Quem vai receber o que esta na mao: tipo e peca (acende enquanto passa por cima).
function Band.alvo(eu)
    local m, st = eu.mao, eu.st
    if not m or m.direito or not m.p then return nil end
    local x, y = m.p[1], m.p[2]
    if m.t == 'bud' then
        if st.P.dichavar then return dentro(st, 'dich', st.pos.dich, x, y, 0.010) and 'dich' or nil, 'dich' end
        for _, s in ipairs(st.sacos) do if not s.fecha and #Band.em(st, s) < st.P.buds and Band.serve(st, s, m.p) and dentro(st, 'saco', s, x, y, st.P.mini and 0.014 or 0.008) then return 'saco', s end end
    elseif m.que == 'tampa' then return dentro(st, 'dich', st.pos.dich, x, y, 0.008) and 'dich' or nil, 'dich'
    elseif m.que == 'solta' or m.t == 'punhado' then
        for _, p in ipairs(st.papeis) do
            if dentro(st, 'papel', p, x, y, 0.012) and (m.t == 'punhado' and p.ch < BX.punhados or m.que == 'solta' and not p.pit) then return 'papel', p end
        end
    end
end
function Band.soltar(eu, t)
    local m, st = eu.mao, eu.st
    local p, tipo, quem = m.p, Band.alvo(eu)
    eu.mao = nil
    if m.t == 'enrolar' then p.k = 0.0 return end   -- largou no meio: a seda abre de novo
    if m.t == 'girar' then return end
    p.z = nil
    if m.t == 'punhado' then
        st.punhado = nil
        if tipo then quem.ch = quem.ch + 1 else st.usados = st.usados - 1 end   -- fora da seda: volta para a pilha
    elseif m.t == 'bud' then
        if tipo == 'dich' and (not st.aberto or st.desp or #Band.em(st, 'dich') + st.mo >= BX.cabe) then
            eu.aviso = { t + 1500, st.aberto and _T('Cheio: dichave e despeje') or eu.pad and _T('Abra a tampa: {y}') or _T('Abra a tampa: dois cliques') }
            tipo = nil
            p[1], p[2] = m.de[1], m.de[2]
            if m.era then p.em = m.era end
        elseif tipo then
            p.em = tipo == 'dich' and 'dich' or quem
            if tipo == 'saco' and #Band.em(st, quem) >= st.P.buds then quem.fecha = t + 450 end   -- cheio: fecha sozinho
        elseif p.monte then   -- fora da capsula: a pitada volta para o monte
            p.monte.resta, p.monte.foi = p.monte.resta + 1, false
            tira(st.buds, p)
        elseif not Band.livre(st, 'bud', p[1], p[2]) then
            for _, s in ipairs(st.sacos) do if not s.fecha and dentro(st, 'saco', s, p[1], p[2], 0.008) and not Band.serve(st, s, p) then eu.aviso = { t + 2000, _T('Este já tem outra variedade dentro') } end end
            if m.era then p.em = m.era else p[1], p[2] = m.de[1], m.de[2] end
        end
    elseif m.que == 'solta' and tipo then quem.pit = true tira(st.soltas, p)
    elseif m.que == 'tampa' and tipo then st.aberto, st.giro = false, p[3]   -- fechou
    elseif m.t == 'despejar' then
        local x, y = p[1], p[2]
        p[1], p[2] = m.de[1], m.de[2]
        if (x - p[1]) ^ 2 + (y - p[2]) ^ 2 < 0.025 ^ 2 then return end   -- mal saiu do lugar: desistiu
        if Band.erva(st) == 0 then   -- a pilha nasce onde despejou
            local px, py = Band.vaga(st, 'pilha', x, y, st.pos.pilha, { BX.lugar.pilha })
            if not px then eu.aviso = { t + 1500, _T('Despeje num lugar livre') } return end
            st.pos.pilha[1], st.pos.pilha[2] = px, py
        end
        st.desp = { t = t, x = st.pos.pilha[1], y = st.pos.pilha[2] }
    else
        local lista, caixa, lugares = nil, nil, nil
        if m.que == 'papel' then lista, caixa, lugares = st.papeis, 'seda', BX.lugar.papel
        elseif m.que == 'solta' then lista, caixa, lugares = st.soltas, 'pit', BX.lugar.solta
        elseif m.que == 'saco' then lista, caixa, lugares = st.sacos, 'saqs', BX.lugar[Band.vaso(st.P)]
        end
        if caixa and dentro(st, caixa, st.pos[caixa], p[1], p[2]) and p.ch == 0 and not p.pit and #Band.em(st, p) == 0 then return tira(lista, p) end   -- guardou na caixa
        local x, y = Band.vaga(st, m.que, p[1], p[2], p, m.novo and lugares or nil)
        if x then p[1], p[2] = x, y return end
        if m.novo then tira(lista, p) else p[1], p[2] = m.de[1], m.de[2] end
        eu.aviso = { t + 1500, _T('Solte num lugar livre') }
    end
end
-- Para que serve o que esta na mao ou embaixo do cursor. So informa: nada obriga a uma ordem.
function Band.dica(eu)
    local st, m, C1 = eu.st, eu.mao, eu.pad   -- no controle a pagina troca {a}, {y}... pelo desenho do botao
    local dich = st.P.dichavar
    local g, p, que = nil, nil, nil
    if m then g, p, que = m.t, m.p, m.que else local _ g, p, _, que = eu.g, eu.gp, nil, eu.gq end
    if m and m.direito then return _T('Solte onde quiser') end
    if g == 'bud' then return dich and (m and _T('Solte no dichavador aberto') or _T('Bud: arraste para o dichavador')) or (m and _T('Solte em ') .. (st.P.onde or _T('um saquinho')) or (st.P.um1 or 'Bud') .. _T(': arraste para ') .. (st.P.onde or _T('um saquinho'))) end
    if g == 'girar' then
        if C1 then
            if #Band.em(st, 'dich') > 0 then return m and _T('Rode {ls} em círculos') or _T('Segure {a} e rode {ls} · {y} abre') end
            return st.mo > 0 and _T('Moído: {y} abre') or _T('{y} abre o dichavador')
        end
        if #Band.em(st, 'dich') > 0 then return m and _T('Gire em círculos') or _T('Segure e gire para dichavar · dois cliques abrem') end
        return st.mo > 0 and _T('Moído: dois cliques para abrir') or _T('Dois cliques para abrir')
    end
    if g == 'despejar' then return m and _T('Solte onde quer a pilha') or _T('Arraste o dichavador para despejar') end
    if g == 'enrolar' and C1 then return m and _T('Empurre {ls} para cima, devagar') or _T('Pronta: segure {a} e empurre {ls} para cima') end
    if g == 'enrolar' then return m and _T('Puxe para cima, devagar') or _T('Pronta: segure e puxe para cima para bolar') end
    if g == 'punhado' then return m and _T('Solte em uma seda') or _T('Pilha: arraste para uma seda') end
    if g == 'papel' then return _T('Puxe uma seda') elseif g == 'solta' then return _T('Puxe uma piteira') elseif g == 'saco' then return _T('Puxe ') .. (st.P.onde or _T('um saquinho')) end
    if que == 'tampa' then return m and _T('Solte no dichavador para fechar') or C1 and _T('Tampa: {y} fecha') or _T('Tampa: dois cliques para fechar') end
    if que == 'solta' then return m and _T('Solte na seda') or _T('Piteira: arraste para uma seda') end
    if que == 'papel' and p then
        local f = BX.punhados - p.ch
        local a = f > 0 and (f == 1 and _T('falta 1 punhado') or _T('faltam %d punhados'):format(f)) or nil
        local b = Band.precisaPit(st) and not p.pit and (a and _T('a piteira') or _T('falta a piteira')) or nil
        return _T('Seda: ') .. (a and b and a .. _T(' e ') .. b or a or b or _T('pronta'))
    end
    if que == 'saco' and p then return _T('%s: %d de %d'):format(st.P.ondeNome or _T('Saquinho'), #Band.em(st, p), st.P.buds) end
    if que == 'dich' then return _T('Dichavador: %d de %d buds'):format(#Band.em(st, 'dich') + st.mo, BX.cabe) end
    return dich and _T('Dichave, separe as sedas e bole do seu jeito') or st.P.dica or _T('Puxe os saquinhos e encha do seu jeito')
end
function Band.tela(b, x, y, z)   -- ponto da bandeja -> tela (0 a 1)
    x, y = L.daBandeja(b, x, y)
    local _, sx, sy = GetScreenCoordFromWorldCoord(x, y, b.z + BX.fundo + z)
    return { x = sx, y = sy }
end
-- ---- controle (spec §23.8.1): a mao anda no espaco da bandeja, no lugar do cursor. Botoes: A 201, B 202, X 203, Y 204, LB 205 (combo do WHIP).
function Band.centro(st, g, p, luz)   -- meio da peca que Band.sob achou
    if g == 'bud' then return Band.onde(st, p) end
    local o = p or type(luz) == 'table' and luz or st.pos[luz]
    return o[1], o[2]
end
function Band.pular(eu, ux, uy)   -- direcional: a mao vai para a peca mais perto naquela direcao
    local st, m, melhor, mx, my = eu.st, eu.mao, nil, nil, nil
    local function ve(x, y)
        local dx, dy = x - eu.hx, y - eu.hy
        local frente, lado = dx * ux + dy * uy, math.abs(dx * uy - dy * ux)
        local custo = frente + lado * 1.5
        if frente > 0.012 and lado <= frente * 2.0 and (not melhor or custo < melhor) then melhor, mx, my = custo, x, y end
    end
    for _, o in ipairs(Band.solidas(st)) do if o[1] ~= 'pronto' and not (m and m.p == o[2]) then ve(o[2][1], o[2][2]) end end
    if not m then for _, b in ipairs(st.buds) do if not b.foi and not b.em then ve(b[1], b[2]) end end end
    if melhor then eu.hx, eu.hy = mx, my end
end
function Band.mao(eu, t)   -- um quadro do controle: x, y, segurando A, segurando X
    local st, m, K = eu.st, eu.mao, BX.controle
    local dt = math.min(0.1, (t - (eu.ut or t)) / 1000)
    eu.ut = t
    local function P(c) return IsDisabledControlPressed(0, c) and true or false end
    local a, x, lb = P(201), P(203), P(205)
    if lb then eu.combo = true elseif not a and not x then eu.combo = nil end   -- LB + botao e do WHIP (falar): so vale depois de soltar
    if eu.combo and not m then a, x = false, false end
    if not lb and IsDisabledControlJustPressed(0, 204) and st.P.dichavar and not st.desp and not (m and (m.que == 'tampa' or m.que == 'dich' and m.t ~= 'girar')) then
        if m and m.t == 'girar' then eu.mao, m = nil, nil end
        Band.tampa(eu, t)
    end
    local sx, sy = GetDisabledControlNormal(0, 30), -GetDisabledControlNormal(0, 31)
    local forca = math.sqrt(sx * sx + sy * sy)
    local n = math.max(0.0, math.min(1.0, (forca - 0.15) / 0.85))
    if m and m.t == 'girar' then   -- a direcao do analogico e a volta da tampa
        eu.hx, eu.hy = m.p[1], m.p[2]
        if n < 0.4 then return m.p[1], m.p[2], a, x end
        return m.p[1] + 0.030 * sx / forca, m.p[2] + 0.030 * sy / forca, a, x
    end
    local rola = m and m.t == 'enrolar'
    if not lb and not rola then
        for c, d in pairs(K.pulo) do if IsDisabledControlJustPressed(0, c) then Band.pular(eu, d[1], d[2]) end end
    end
    if n > 0 then
        local v = K.vel * n * n
        if not rola and (m and Band.alvo(eu) or not m and Band.sob(st, eu.hx, eu.hy, false)) then v = v * K.lento end
        if not rola then eu.hx = eu.hx + sx / forca * v * dt end
        eu.hy = eu.hy + sy / forca * v * dt
        if m then local f = math.exp(-dt * K.gruda) m.dx, m.dy = m.dx * f, m.dy * f end   -- a peca vem para o meio da mao
    elseif not m then   -- parou em cima de uma peca: gruda no meio dela
        local g, p, luz = Band.sob(st, eu.hx, eu.hy, false)
        if g then
            local cx, cy = Band.centro(st, g, p, luz)
            local f = 1.0 - math.exp(-dt * K.gruda)
            eu.hx, eu.hy = eu.hx + (cx - eu.hx) * f, eu.hy + (cy - eu.hy) * f
        end
    end
    local sobra = rola and BX.curso + 0.01 or 0.0
    eu.hx, eu.hy = math.max(-BX.meia[1], math.min(BX.meia[1], eu.hx)), math.max(-BX.meia[2], math.min(BX.meia[2] + sobra, eu.hy))
    return eu.hx, eu.hy, a, x
end
function Band.mostrarMao(eu)   -- a mao na tela, a cada quadro que ela anda
    local on = eu.pad and not eu.saiu and eu.vx ~= nil
    if not on and not eu.maoNaTela then return end
    local p = on and Band.tela(eu.b, eu.vx, eu.vy, 0.010) or {}
    local sig = on and ('%.4f %.4f %s'):format(p.x, p.y, eu.mao ~= nil) or nil
    if sig == eu.maoNaTela then return end
    eu.maoNaTela = sig
    SendNUIMessage({ action = 'bandMao', on = on, x = p.x, y = p.y, pega = eu.mao ~= nil })
end
function Band.painel(eu, t)
    local st, b, g = eu.st, eu.b, nil
    local function tela(x, y, z) return Band.tela(b, x, y, z) end
    local d = st.pos.dich
    if st.P.dichavar and not st.aberto and #Band.em(st, 'dich') > 0 then g = { a = tela(d[1], d[2], 0.033), r = tela(d[1] + 0.045, d[2], 0.033), k = math.abs(st.moi) / voltas(st) } end
    local _, por1 = L.recipientes(st.P, 0)
    SendNUIMessage({ action = 'bandeja', on = not eu.saiu, tema = C.Tema, fazer = Band.dica(eu), pad = eu.pad, guia = g, n = st.n * por1, de = st.de * por1, varios = st.P.varios,
        aviso = eu.aviso and t < eu.aviso[1] and eu.aviso[2] or nil })
end
function Band.agir(eu, t)   -- um quadro de quem usa
    local st, v = eu.st, eu.ve
    Pad.aparelho(eu, t)
    if not eu.saiu and (IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202) and not IsDisabledControlPressed(0, eu.pad and 205 or 25)) then
        eu.saiu = true
        TriggerServerEvent('d11_drogas:bolar', 'sair', 1)
    end
    for i = #st.sacos, 1, -1 do   -- saquinho cheio: fecha e vai para os prontos
        local s = st.sacos[i]
        if s.fecha and t >= s.fecha then
            local g = 1
            for _, b in ipairs(Band.em(st, s)) do b.foi, g, st.prontos[st.n + 1] = true, b.g, b.cor end
            table.remove(st.sacos, i)
            st.saiu, st.n = { s[1], s[2] }, st.n + 1
            TriggerServerEvent('d11_drogas:bolar', 'feito', g)
            som()
            Pad.vibra(eu, 120, 120)
        end
    end
    Band.repor(st)
    if st.desp and t - st.desp.t >= DESP.fim then st.m, st.mo, st.desp = st.m + st.mo, 0, nil end   -- despejou
    local esq, dir = IsDisabledControlPressed(0, 24), IsDisabledControlPressed(0, 25)
    if SetMouseCursorStyle and not eu.pad then SetMouseCursorStyle(eu.mao and 4 or 3) end
    if eu.saiu or eu.j < 1.0 then return end
    local x, y
    if eu.pad then
        if not eu.hx then eu.hx, eu.hy = 0.0, -0.030 end
        x, y, esq, dir = Band.mao(eu, t)
    else
        local wx, wy = L.cursorNoPlano(v.c, v.a, v.fov, GetAspectRatio(false), GetDisabledControlNormal(0, 239), GetDisabledControlNormal(0, 240), eu.b.z + BX.fundo + 0.010)
        if not wx then return end
        x, y = L.naBandeja(eu.b, wx, wy)
        eu.hx, eu.hy, eu.ut = math.max(-BX.meia[1], math.min(BX.meia[1], x)), math.max(-BX.meia[2], math.min(BX.meia[2], y)), nil   -- pegou o controle: a mao comeca aqui
    end
    eu.vx, eu.vy = x, y
    if eu.mao then
        local c = eu.clique
        if c and not c.vale then   -- soltou logo e quase no mesmo lugar: valeu como clique
            if t - c.t > 250 or (x - c.x) ^ 2 + (y - c.y) ^ 2 > 0.010 ^ 2 then eu.clique = nil elseif not esq then c.vale = true end
        end
        if (eu.mao.direito and dir) or (not eu.mao.direito and esq) then Band.mexer(eu, x, y, t) else Band.soltar(eu, t) end
    else
        if not esq and not dir then eu.solto = nil end   -- terminou um gesto apertado: so pega de novo soltando antes
        if not eu.solto and (esq or dir) then
            if not esq or not Band.duplo(eu, x, y, t) then Band.pegar(eu, x, y, not esq) end
            eu.solto = true
        end
    end
    local g, p, luz, que = Band.sob(st, x, y, false)
    eu.g, eu.gp, eu.gq = g, p, que
    local _, quem = Band.alvo(eu)
    eu.luz, eu.luz2 = eu.mao and eu.mao.luz or g and luz or nil, _ and quem or nil
end

function Band.fechar(eu)
    if Band.eu == eu then Band.eu = nil end
    Band.apagarCena(eu.des)
    if eu.cam then
        RenderScriptCams(false, true, 500, true, true)
        DestroyCam(eu.cam, false)
        eu.cam = nil
    end
end
-- Trabalhando: roda ate o servidor dizer que acabou (o estado some).
function Band.trabalhar(eu)
    local ult, tela = GetGameTimer(), 0
    eu.trabalha = true
    local dono, vis = GetPlayerServerId(PlayerId()), {}
    local function minha() local v = Band.est[eu.k] return v ~= nil and v.s == dono end
    while Band.eu == eu and (minha() or GetGameTimer() < eu.espera) do
        local t = GetGameTimer()
        if minha() then eu.espera = 0 end
        if not eu.saiu and Pose.impedido() then eu.saiu = true TriggerServerEvent('d11_drogas:bolar', 'sair', 1) end
        HideHudAndRadarThisFrame()
        DisableAllControlActions(0)
        EnableControlAction(0, 249, true)
        if not eu.pad then SetMouseCursorActiveThisFrame() end
        SetEntityLocallyInvisible(PlayerPedId())
        local dt = (t - ult) / 1000
        Band.camera(eu, dt)
        ult = t
        if eu.espera == 0 then
            Band.agir(eu, t)
            Band.mostrarMao(eu)
            if t >= tela then tela = t + 33 Band.painel(eu, t) end
        end
        Band.montar(eu.des, eu.b, Band.suave(vis, Band.cena(eu.st, eu.arte, t), eu.mao and eu.mao.luz, dt), eu.luz, eu.luz2)
        Wait(0)
    end
end

function Band.produtos(limite)   -- para o painel: o que da para fazer e quanto material eu tenho
    local t = {}
    for i, P in ipairs(BX.produtos) do
        t[i] = { id = P.id, nome = P.nome, um = P.um, varios = P.varios, buds = P.buds, rende = P.rende, leva = limite, varias = not P.dichavar, extra = P.extra,   -- leva = quantos de uma vez; varias = pode misturar cepas ou variedades
            de = P.de, oque = P.oque, extraNome = P.extraNome,   -- produtos de cogumelo (shared/cog.lua): o que entra e o nome do recipiente
            tem = tonumber((W:GetItemCount(P.extra))) or 0 }
    end
    return t
end
-- Acabou o trabalho: da para voltar para a escolha? So se fez tudo o que escolheu e nao saiu (Esc, algema, morte, tempo parado fecham).
-- id = bandeja colocada: pede a vez de novo, porque ela foi largada quando o trabalho comecou.
function Band.voltar(eu, id)
    if Band.eu ~= eu or eu.saiu or insp or eu.st.n < eu.st.de or IsEntityDead(PlayerPedId()) or Pose.impedido() then return false end
    if id then
        local ok, r = pcall(function() return W:Callback('d11_drogas:usar', 'equip', tonumber(id)) end)
        if not ok or r ~= true then W:Notify(ok and type(r) == 'string' and r or _T('Não deu agora. Tente de novo.'), 'error') return false end
        Drogas.vez = {}
        if Band.eu ~= eu or insp then return false end
    end
    eu.trabalha, eu.sig, eu.mao, eu.aviso, eu.clique, eu.solto, eu.luz, eu.luz2 = nil, nil, nil, nil, nil, nil, nil, nil
    eu.hx, eu.hy, eu.ut, eu.vx, eu.vy, eu.maoNaTela, eu.g, eu.gp, eu.gq = nil, nil, nil, nil, nil, nil, nil, nil, nil
    return true
end
-- Abre: k = '40' (colocada) ou 'b5' (do bolso, com a base e a lista de buds ja prontas). Um fio so, do painel ate acabar.
function Band.abrir(k, arte, base, lista)
    if insp or mirando or calor or forca or Sep.eu or Band.eu or not Pose.livre() then return end
    if Band.est[k] then return W:Notify(_T('Ainda está em uso. Espere um instante.'), 'error') end
    local ped, e = PlayerPedId(), equips[k]
    if not base then
        if not e then return end
        local d = GetEntityCoords(ped) - GetEntityCoords(e.obj)
        base = Band.baseDe(k, { l = L.ladoMesa(e.h, d.x, d.y) })
    end
    local eu = { k = k, b = base, arte = arte and 'd11_drogas_bandeja_' .. arte or nil, des = { obj = {} }, longe = Band.olhar(base, BX.painel), perto = Band.olhar(base, BX.perto) }
    local limite, pn = arte and BX.bolso or BX.leva, nil
    local function painel(l)   -- a tela de escolher; l = lista pronta, ou nil para pedir ao servidor
        pn = { id = k, maq = true, mao = true, band = true, limite = limite, ferramenta = 'maquina', alvos = {}, sobre = {}, lista = l or {}, passa = true }
        insp = pn
        local este, pad = pn, Pad.tela:open()
        SendNUIMessage({ action = 'maq', on = true, pad = pad, tema = C.Tema, tipo = 'bandeja', nome = _T('Bandeja de bolar'), mao = true, produtos = Band.produtos(limite), lista = l })
        if l then return end
        CreateThread(function()
            local r
            if arte then r = W:Callback('d11_drogas:budsBolso') else r = W:Callback('d11_drogas:buds', tonumber(k)) end
            if insp ~= este then return end
            este.lista = type(r) == 'table' and r or {}
            SendNUIMessage({ action = 'maq', on = true, lista = este.lista })
        end)
    end
    local function rodada()   -- escolhe e trabalha. true = terminou tudo o que escolheu: volta para a escolha
        local ult = GetGameTimer()
        while insp == pn and not pn.sair do   -- escolhendo
            ped = PlayerPedId()
            if IsEntityDead(ped) or #(GetEntityCoords(ped) - vector3(base.x, base.y, base.z)) > (arte and 1.8 or C.Equip.alcance + 1.5) then break end
            if not arte and (not equips[k] or Band.est[k]) then break end   -- recolheram, ou outro comecou
            if not controles() then break end
            HideHudAndRadarThisFrame()
            SetEntityLocallyInvisible(ped)
            local t = GetGameTimer()
            if (eu.j or 0.0) > 0.0 then Band.camera(eu, (t - ult) / 1000) end   -- voltando do trabalho
            ult = t
            local sig = (pn.prod or 'baseado') .. (pn.carga or '')
            if sig ~= eu.sig then eu.sig, eu.st = sig, Band.nova(pn.cor, L.produto(pn.prod or 'baseado'), pn.n or 0, 0, pn.pecas) end
            Band.montar(eu.des, base, Band.cena(eu.st, eu.arte))
            Wait(0)
        end
        local P = pn.ir and L.produto(pn.prod)
        Pad.tela:close()
        SendNUIMessage({ action = 'maq', on = false })
        if insp == pn then fecharInsp() else pn.ir = nil end
        if not pn.ir or not P then return false end
        eu.st = Band.nova(pn.cor, P, pn.n, (L.recipientes(P, pn.n)), pn.pecas)
        eu.espera = GetGameTimer() + 3000   -- ate o servidor confirmar
        TriggerServerEvent('d11_drogas:enrolar', tonumber(k) or 0, pn.prod, pn.ir, base.x, base.y, base.z, base.h)
        Drogas.largarVez()
        Band.trabalhar(eu)
        SendNUIMessage({ action = 'bandeja', on = false })
        SendNUIMessage({ action = 'bandMao', on = false })
        return Band.voltar(eu, not arte and k or nil)
    end
    Band.eu = eu
    eu.pose = Pose.comecar(not arte and base or nil, BX.anim)   -- do painel ate sair da bandeja
    eu.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    Band.camera(eu, 0.0)
    RenderScriptCams(true, true, 600, true, true)
    painel(lista)
    Pad.abre(eu)
    CreateThread(function()
        local ok, err = pcall(function() while rodada() do painel(nil) end end)
        if not ok then
            print('[d11_drogas] maquina: ' .. tostring(err))
            Pad.tela:close()
            SendNUIMessage({ action = 'maq', on = false })
            if insp == pn then fecharInsp() end
            TriggerServerEvent('d11_drogas:bolar', 'sair', 1)
        end
        SendNUIMessage({ action = 'bandeja', on = false })
        SendNUIMessage({ action = 'bandMao', on = false })
        Drogas.largarVez()
        Band.fechar(eu)
        Pose.parar(eu.pose)
        Pad.fecha(eu)
    end)
end
-- Usou o item: abre na frente do jogador, se tiver espaco.
RegisterNetEvent('d11_drogas:abrirBandeja', function(arte, lista)
    CreateThread(function()
        fecharInventario()
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedSwimming(ped) then return W:Notify(_T('Agora não. Fique parado e fora do veículo.'), 'error') end
        if not Pose.livre() then return end
        ClearPedTasks(ped)
        local c, f = GetEntityCoords(ped), GetEntityForwardVector(ped)
        local z = c.z + BX.alto
        local raio = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, z, c.x + f.x * 0.75, c.y + f.y * 0.75, z, 17, ped, 4)   -- 17 = mapa e objetos
        local _, bateu = GetShapeTestResult(raio)
        if bateu == 1 or bateu == true then return W:Notify(_T('Sem espaço na sua frente. Vire para um lugar livre.'), 'error') end
        Band.abrir('b' .. GetPlayerServerId(PlayerId()), tostring(arte), { x = c.x + f.x * BX.frente, y = c.y + f.y * BX.frente, z = z, h = GetEntityHeading(ped) + 0.0 }, type(lista) == 'table' and lista or {})
    end)
end)
AddStateBagChangeHandler('d11DrogasBandeja', 'global', function(_, _, v) Band.est = type(v) == 'table' and v or {} end)
CreateThread(function() Wait(1000) local v = GlobalState.d11DrogasBandeja Band.est = type(v) == 'table' and v or {} end)

mirarLampada = function(id)
    local e = equips[id]
    local X = e and C.Equip[e.t]   -- lampada, ou o ventilador dos cogumelos (X.cog: so gira; o desenho e do client/cog.lua)
    if mirando or insp or not e or not e.mira or not Pose.livre() then return end
    local eu = { id = id, m = { g = e.mira.g, i = e.mira.i } }
    mirando = eu
    Pad.abre(eu)
    CreateThread(function()
        local desde = GetGameTimer()
        while true do
            local ped = PlayerPedId()
            if equips[id] ~= e or not DoesEntityExist(e.obj) or Pose.impedido() then break end
            local b = GetEntityCoords(e.obj)
            if #(GetEntityCoords(ped) - b) > X.alcanceMira then break end
            Pad.ler(eu, GetGameTimer())
            if eu.pad ~= eu.avisou then   -- abriu, ou trocou de aparelho
                eu.avisou = eu.pad
                SendNUIMessage({ action = 'insp', on = true, pad = eu.pad, tema = C.Tema, ajuda = { X.cog and _T('Olhe para onde o vento deve ir') or _T('Olhe para onde a luz deve cair') },
                    fim = eu.pad and _T('{a} deixa assim · {b} cancela') or _T('<kbd>Clique</kbd> deixa assim · <kbd>Botão direito</kbd> cancela') })
            end
            if eu.pad then for _, k in ipairs({ 21, 22, 23, 45 }) do DisableControlAction(0, k, true) end end   -- A, X, Y e B sao da tela; andar continua
            for _, k in ipairs({ 24, 25, 37, 69, 92, 114, 140, 141, 142, 257, 263, 264 }) do DisableControlAction(0, k, true) end
            local o, r = GetGameplayCamCoord(), GetGameplayCamRot(2)
            local ch, cv = math.rad(r.z), math.rad(r.x)
            local d = vector3(-math.sin(ch) * math.cos(cv), math.cos(ch) * math.cos(cv), math.sin(cv))
            local t = d.z < -0.05 and (b.z - o.z) / d.z or 40.0   -- olhando para cima ou para o horizonte: longe, para no limite
            if X.cog then eu.m = { g = L.cogVentoMira(e.h, o.x + d.x * t - b.x, o.y + d.y * t - b.y, eu.m.g), i = 0 }
            else
                eu.m = L.mirarEm(X, e.h, o.x + d.x * t - b.x, o.y + d.y * t - b.y, eu.m.g)
                desenharFeixe(b, eu.m)
            end
            if GetGameTimer() - desde > 250 then
                if eu.aJa or IsDisabledControlJustPressed(0, 24) then
                    e.mira, e.segura = eu.m, GetGameTimer() + 2500
                    TriggerServerEvent('d11_drogas:mirar', tonumber(id), eu.m.g, eu.m.i)
                    SetTimeout(700, function() ultimoCartao = 0 end)
                    break
                elseif IsDisabledControlJustPressed(0, 25) or Pad.voltar(IsDisabledControlJustPressed) then break end
            end
            Wait(0)
        end
        mirando = nil
        Drogas.largarVez()
        SendNUIMessage({ action = 'insp', on = false })
        Pad.fecha(eu)
    end)
end

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    if mirando then SendNUIMessage({ action = 'insp', on = false }) end
    fecharInsp(true)
    for id in pairs(plantas) do tirarPlanta(id) end
    for id in pairs(varais) do tirarVaral(id) end
    local dono = GetPlayerServerId(PlayerId())
    if calor or Sep.eu or Band.eu then Pose.limpar() end
    if Band.eu then Band.fechar(Band.eu) end
    for k in pairs(Band.des) do Band.limparId(k) end
    for _, p in pairs(prensas) do if p.v.s == dono then Pose.limpar() end end
    for id in pairs(equips) do tirarEquip(id) end
end)
