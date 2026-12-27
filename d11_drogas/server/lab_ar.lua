-- d11_drogas (servidor): o ar do lab da Bala Gato (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §3.1, §6.1, §6.2 e §14).
-- Cheiro: uma area por fonte (fogareiro destilando, forma com calda), que cresce, some aos poucos e pode virar denuncia.
-- Exaustor: com filtro encolhe o cheiro; com o duto (corda do whip_rope) passado por uma janela das casas do d11_casas, o cheiro
-- e o vapor saem do lado de fora. A ponta tambem pode ficar em qualquer lugar (D11, 2026-12-23): o cheiro sai onde ela esta.
-- e.lab do exaustor (no banco): { on, filtro = levas, janela = '<casa>:<id>' ou ponta = { x, y, z, coberto } }.
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K, Q, D = C.Lab, C.Lab.cheiro, C.Lab.duto

-- ------------------------------------------------------------------ janelas (bloco "cortinas" de d11_casas/casas/<casa>_casa.json)
local janelas = {}   -- [id] = { px, py, pz (prompt, dentro), fx, fy, fz (ponta, fora), h }
local function lerJanelas()
    janelas = {}
    local n = 0
    local ok, lista = pcall(json.decode, LoadResourceFile('d11_casas', 'casas/lista.json') or '[]')
    for _, nome in ipairs(ok and type(lista) == 'table' and lista or {}) do
        local okC, c = pcall(json.decode, LoadResourceFile('d11_casas', ('casas/%s_casa.json'):format(nome)) or 'null')
        if okC and type(c) == 'table' and type(c.cortinas) == 'table' then
            for _, j in ipairs(c.cortinas) do
                if type(j.origem) == 'table' then
                    local px, py, pz, fx, fy, fz, h = L.labJanela(j)
                    janelas[c.casa .. ':' .. tostring(j.id)] = { p = vector3(px, py, pz), f = vector3(fx, fy, fz), h = h }
                    n = n + 1
                end
            end
        end
    end
    for casa, js in pairs(C.Lab.janelasWhip or {}) do   -- casas do WHIP (shared/lab_janelas.lua)
        for i, w in ipairs(js) do
            local px, py, pz, fx, fy, fz, h = L.labJanelaWhip(w)
            janelas[casa .. ':' .. i] = { p = vector3(px, py, pz), f = vector3(fx, fy, fz), h = h }
            n = n + 1
        end
    end
    return n
end
S.labJanelas = function() return janelas end

-- ------------------------------------------------------------------ duto (whip_rope)
local dutos, mao = {}, {}   -- dutos[id do exaustor] = id da corda; mao[src] = { id, corda }
local function corda(nome, ...)
    if GetResourceState('whip_rope') ~= 'started' then return nil end
    local a = table.pack(...)
    local ok, r, why = pcall(function() local R = exports.whip_rope return R[nome](R, table.unpack(a, 1, a.n)) end)
    if not ok or r == false then
        if nome == 'CreateRope' then print('[d11_drogas] duto: ' .. tostring(ok and why or r)) end
        return nil
    end
    return r
end
local function saida(e)   -- boca do bocal no mundo
    local r = math.rad(e.h or 0.0)
    local c, s = math.cos(r), math.sin(r)
    local x, y = D.saida[1], D.saida[2]
    return vector3(e.coords.x + c * x - s * y, e.coords.y + s * x + c * y, e.coords.z + D.saida[3])
end
local function novoDuto(e, ponta, comp, src)
    return corda('CreateRope', { kind = 'd11_drogas_duto', player = src, locked = true, prompts = false, hang = false,
        origin = { type = 'fixed', pos = saida(e) }, tail = ponta, length = comp, link = 0.3,
        collide = { spacing = 2, vehicles = false, props = false },
        look = { model = joaat(D.look.model), modelNoShadow = joaat(D.look.modelNoShadow), thickness = D.look.thickness } })
end
local function tirarDuto(id) if dutos[id] then corda('RemoveRope', dutos[id]) end dutos[id] = nil end
-- onde a ponta do duto esta: { f = vector3, coberto } ou nil (na janela = lado de fora)
local function pontaDe(e)
    local l = e and type(e.lab) == 'table' and e.lab or {}
    if l.janela then return janelas[l.janela] end
    if type(l.ponta) == 'table' then return { f = vector3(l.ponta[1], l.ponta[2], l.ponta[3]), coberto = l.ponta[4] == true } end
end
-- refaz os dutos que ja tem lugar (resource ou whip_rope reiniciou)
local function refazer()
    local feito = false
    for id, e in pairs(S.equipsTodos()) do
        local j = e.tipo == 'lab_exaustor' and pontaDe(e)
        if j and (not dutos[id] or not corda('GetRope', dutos[id])) then
            dutos[id] = novoDuto(e, { type = 'fixed', pos = j.f }, math.min(D.comp, #(saida(e) - j.f) * 1.15 + 0.5))
            feito = true
        end
    end
    if feito then S.publicar() end   -- a corda nova tem outro id: o cliente precisa dele para por o bocal na ponta
end

local function largar(src, msg)
    local m = mao[src]
    if not m then return end
    mao[src] = nil
    if m.corda then corda('RemoveRope', m.corda) end
    TriggerClientEvent('d11_drogas:duto', src, false)
    S.publicar()   -- o bocal da ponta some para todos
    if msg then S.notify(src, msg, 'info') end
end
local vigiando = false
local function vigiar()
    if vigiando then return end
    vigiando = true
    CreateThread(function()
        while next(mao) do
            Wait(500)
            for src, m in pairs(mao) do
                local e, p = S.equipsTodos()[m.id], S.posDe(src)
                if not e or not p or S.impedido(src) or GetPlayerRoutingBucket(src) ~= 0 then largar(src)
                elseif #(p - saida(e)) > D.solta then largar(src, _T('O duto não chega até aí e escapou da mão.')) end
            end
        end
        vigiando = false
    end)
end

local function mudou(e) S.sujar(e) S.publicar() end

function S.labDutoDe(e) for s, m in pairs(mao) do if m.id == e.id then return s end end end   -- quem esta com a ponta na mao

-- prompt do exaustor: pegar a ponta, guardar, ou tirar da janela
function S.labDuto(src, e)
    local m = mao[src]
    if m then
        if m.id == e.id then return largar(src, _T('Duto guardado.')) end
        return S.notify(src, _T('Você já está levando um duto.'), 'error')
    end
    e.lab = type(e.lab) == 'table' and e.lab or {}
    if e.lab.janela then
        e.lab.janela = nil
        tirarDuto(e.id)
        mudou(e)
        return S.notify(src, _T('Duto tirado da janela. O cheiro fica aqui dentro.'), 'info')
    end
    for _, o in pairs(mao) do if o.id == e.id then return S.notify(src, _T('Outra pessoa já está com esse duto.'), 'error') end end
    if e.lab.ponta then e.lab.ponta = nil tirarDuto(e.id) mudou(e) end   -- estava largada: volta para a mao
    mao[src] = { id = e.id, corda = novoDuto(e, { type = 'held', heldBy = src }, D.comp, src) }
    TriggerClientEvent('d11_drogas:duto', src, true, e.id)
    S.publicar()   -- a corda na mao tambem ganha o bocal (k.c)
    vigiar()
    S.notify(src, _T('Leve a ponta até uma janela ou aperte G para deixar em qualquer lugar.'), 'info')
end
-- a ponta sai da mao e fica presa em `onde`
local function fixar(src, m, e, onde)
    mao[src] = nil
    TriggerClientEvent('d11_drogas:duto', src, false)
    local comp = math.min(D.comp, #(saida(e) - onde) * 1.15 + 0.5)
    if m.corda and corda('SetRopeEnd', m.corda, 'tail', { type = 'fixed', pos = onde }) then
        corda('SetRopeLength', m.corda, comp, 1.5)
        tirarDuto(e.id)
        dutos[e.id] = m.corda
    else
        if m.corda then corda('RemoveRope', m.corda) end
        dutos[e.id] = novoDuto(e, { type = 'fixed', pos = onde }, comp)
    end
    e.lab = type(e.lab) == 'table' and e.lab or {}
end
-- G com a ponta na mao: deixa onde o jogador esta mirando (chao, parede, mesa)
function S.labPonta(src, x, y, z, coberto)
    local m = mao[src]
    if not m then return end
    local e, p = S.equipsTodos()[m.id], S.posDe(src)
    if not e or not p then return largar(src) end
    local onde = vector3(x + 0.0, y + 0.0, z + 0.0)
    if #(p - onde) > D.largar + 1.5 then return S.notify(src, _T('Longe demais.'), 'error') end
    if #(saida(e) - onde) > D.comp then return S.notify(src, _T('O duto não chega até aí.'), 'error') end
    fixar(src, m, e, onde)
    e.lab.ponta = { math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000, math.floor(z * 1000 + 0.5) / 1000, coberto == true }
    mudou(e)
    S.notify(src, e.lab.on and _T('Duto no lugar: o cheiro e o vapor saem pela ponta.') or _T('Duto no lugar. Ligue o exaustor para o cheiro sair pela ponta.'), 'success')
end
-- prompt da janela, com a ponta na mao
function S.labJanela(src, jid)
    local m, j = mao[src], janelas[jid]
    if not m or not j then return end
    local e, p = S.equipsTodos()[m.id], S.posDe(src)
    if not e or not p then return largar(src) end
    if #(p - j.p) > D.alcance + 1.0 then return S.notify(src, _T('Chegue mais perto da janela.'), 'error') end
    if #(saida(e) - j.f) > D.comp then return S.notify(src, _T('O duto não chega até essa janela.'), 'error') end
    for id, o in pairs(S.equipsTodos()) do
        if id ~= e.id and o.tipo == 'lab_exaustor' and type(o.lab) == 'table' and o.lab.janela == jid then return S.notify(src, _T('Já tem um duto nessa janela.'), 'error') end
    end
    fixar(src, m, e, j.f)
    e.lab.janela = jid
    mudou(e)
    S.notify(src, e.lab.on and _T('Duto na janela: o cheiro e o vapor saem do lado de fora.') or _T('Duto na janela. Ligue o exaustor para o cheiro sair.'), 'success')
end

function S.labVentilar(src, e)   -- liga e desliga
    e.lab = type(e.lab) == 'table' and e.lab or {}
    e.lab.on = not e.lab.on or nil
    mudou(e)
    S.notify(src, e.lab.on and _T('Exaustor ligado: a área do cheiro diminui.') or _T('Exaustor desligado.'), 'info')
end
function S.labFiltro(src, e)
    e.lab = type(e.lab) == 'table' and e.lab or {}
    if (tonumber(e.lab.filtro) or 0) > 0 then return S.notify(src, _T('O filtro ainda aguenta %d leva(s).'):format(e.lab.filtro), 'info') end
    local f = (W:FindAllItems(src, 'd11_drogas_lab_filtro') or {})[1]
    if not f then return S.notify(src, _T('Precisa de um Filtro de carvão.'), 'error') end
    local usos = tonumber((f.metadata or {}).usos) or K.usos.filtro
    if not (f.addr and W:StoreTake(f.addr, 1, { item = 'd11_drogas_lab_filtro', reason = _T('pôs no exaustor') })) then return end
    e.lab.filtro = usos
    mudou(e)
    S.notify(src, _T('Filtro no exaustor: aguenta %d leva(s).'):format(usos), 'success')
end

-- ------------------------------------------------------------------ cheiro
-- fontes[id da chapa ou forma] = { r, pos, x (exaustor), est }; o que os clientes desenham: GlobalState.d11DrogasCheiro
local fontes = {}
local function exaustorDe(e)
    local melhor, d0
    for _, o in pairs(S.equipsTodos()) do
        if o.tipo == 'lab_exaustor' then
            local d = #(o.coords - e.coords)
            if d <= Q.exaustor and (not d0 or d < d0) then melhor, d0 = o, d end
        end
    end
    return melhor
end
-- leva cozida perto de um exaustor com filtro: gasta 1
function S.labGastarFiltro(e)
    local x = exaustorDe(e)
    if not x or type(x.lab) ~= 'table' or not x.lab.on or (tonumber(x.lab.filtro) or 0) <= 0 then return end
    x.lab.filtro = x.lab.filtro - 1
    if x.lab.filtro <= 0 then x.lab.filtro = nil end
    mudou(x)
end
local roupa, sentiu = {}, {}   -- roupa[src] = ate quando cheira; sentiu['policial:pessoa'] = quando avisou
function S.labCheiroRoupa(src)
    roupa[src] = os.time() + Q.roupa
    Player(src).state:set('d11Cheiro', roupa[src], true)
end
--- Policial em servico, a pe e perto de quem cheira, sente uma vez a cada Q.farejaCada s (a revista do d11_police tambem conta)
function S.labFarejar()
    local t = os.time()
    for src, ate in pairs(roupa) do if t >= ate or not GetPlayerName(src) then roupa[src] = nil end end
    if not next(roupa) or GetResourceState('d11_police') ~= 'started' then return end
    for _, o in ipairs(GetPlayers()) do
        local pol = tonumber(o)
        local ped, pos = GetPlayerPed(pol), S.posDe(pol)
        if pos and not W:IsPlayerDead(pol) and GetVehiclePedIsIn(ped, false) == 0 then
            for src in pairs(roupa) do
                local p, k = src ~= pol and S.posDe(src), pol .. ':' .. src
                if p and #(p - pos) <= Q.fareja and GetPlayerRoutingBucket(pol) == GetPlayerRoutingBucket(src) and GetVehiclePedIsIn(GetPlayerPed(src), false) == 0
                    and t - (sentiu[k] or 0) >= Q.farejaCada and exports.d11_police:IsOnDuty(pol) then
                    sentiu[k] = t
                    S.notify(pol, _T('Tem alguém bem perto com cheiro químico forte na roupa.'), 'warning', 7000)
                end
            end
        end
    end
end
AddEventHandler('playerDropped', function()
    local src = tostring(source)
    roupa[source] = nil
    for k in pairs(sentiu) do if k:match('^(%d+):') == src or k:match(':(%d+)$') == src then sentiu[k] = nil end end
end)

local ultimo = ''
local function publicarCheiro()
    local t = {}
    for id, f in pairs(fontes) do
        if f.r > 0.2 then
            t[tostring(id)] = { x = math.floor(f.pos.x * 10) / 10, y = math.floor(f.pos.y * 10) / 10, z = math.floor(f.pos.z * 10) / 10,
                r = math.floor(f.r * 2 + 0.5) / 2, v = f.vapor, g = f.g, c = f.vapor and f.cor or nil, fora = f.ponta or nil, ex = f.ex }
        end
    end
    local sig = json.encode(t)
    if sig ~= ultimo then ultimo = sig GlobalState.d11DrogasCheiro = t end
end

local function passo(dt)
    local vendo = S.labVendo()
    local vistos = {}
    for id, e in pairs(S.equipsTodos()) do
        local est
        if e.tipo == 'lab_chapa' then
            local v = vendo[tostring(id)]
            est = v and v.fim == 'trincou' and 'trincou' or S.labEvapora(e)   -- destilando (server/lab_destila.lua)
        elseif e.tipo == 'lab_forma' and type(e.lab) == 'table' and L.labForma(e.lab, os.time()) == 'calda' then
            est = 'forma'
        end
        local f = fontes[id]
        if est or f then
            f = f or { r = 0.0 }
            fontes[id] = f
            vistos[id] = true
            if type(e.lab) == 'table' and e.lab.b then f.cor = { e.lab.b.r, e.lab.b.g, e.lab.b.b } end   -- a fumaca tem a cor da mistura, tambem depois de trincar
            local cru = f.cru or 0.0   -- o raio sem o exaustor
            cru = L.labCheiro(cru, est, dt)
            f.cru, f.est = cru, est
            local x = exaustorDe(e)
            local ligado = x and type(x.lab) == 'table' and x.lab.on == true   -- desligado: nem filtro nem duto
            local filtro = ligado and (tonumber(x.lab.filtro) or 0) > 0
            local j = ligado and pontaDe(x) or nil
            if est then f.calma = L.labCalma(e.tipo == 'lab_chapa' and type(e.lab) == 'table' and e.lab.b and e.lab.b.calma) end   -- gotas de Calmante
            local sobra = L.labExaustor(ligado, filtro) * (f.calma or 1.0)
            f.r, f.ex = cru * sobra, x and x.id
            f.pos, f.ponta, f.filtro = j and j.f or e.coords, j and true or nil, filtro
            f.fora = j and not j.coberto or nil   -- ponta em lugar coberto (outro comodo) nao conta como rua
            f.coberto = e.coberto
            if j and j.coberto then f.coberto = true end
            f.vapor = (est == 'over' or est == 'trincou') and 2 or (est == 'in' and 1) or nil
            f.g = f.vapor and math.floor(sobra * 100 + 0.5) / 100 or nil   -- quanto do vapor se respira (client/lab_vapor.lua)
            if f.r <= 0.05 and not est then fontes[id] = nil end
        end
    end
    for id in pairs(fontes) do if not vistos[id] then fontes[id] = nil end end
    publicarCheiro()
end

S.labCheiroPasso, S.labLerJanelas = passo, lerJanelas   -- testes (tests/lab_ar_spec.lua)

-- denuncia: a cada Q.denuncia.cada s por fonte com cheiro
local function denunciar()
    if GetResourceState('d11_police') ~= 'started' then return end
    local vendo = S.labVendo()
    for id, f in pairs(fontes) do
        if f.r > 0.5 then
            local gente = false
            local quem = vendo[tostring(id)] and vendo[tostring(id)].s
            for _, p in ipairs(GetPlayers()) do
                local sp = tonumber(p)
                local pos = sp ~= quem and S.posDe(sp)
                if pos and #(pos - f.pos) <= f.r then gente = true break end
            end
            local chance = L.labDenuncia(f.coberto, f.fora, f.filtro, gente)
            if f.est ~= 'forma' then chance = chance * Q.denuncia.destila end   -- a destilacao dura muito mais que a chapa antiga
            if S.rng(1, 1000) <= chance * 10 then
                local a = S.rng() * math.pi * 2
                local d = S.rng() * Q.denuncia.erro
                pcall(function()
                    exports.d11_police:AlertPolice({ kind = 'crime', title = _T('Cheiro químico forte'),
                        description = _T('Denúncia anônima: cheiro forte de produto químico na vizinhança.'),
                        coords = vector3(f.pos.x + math.cos(a) * d, f.pos.y + math.sin(a) * d, f.pos.z), chance = 100,
                        ref = 'd11_drogas_lab:' .. id, src = quem })
                end)
            end
        end
    end
end

-- ------------------------------------------------------------------ o que o resto do lab pergunta
function S.labVistaExaustor(e)
    local l = type(e.lab) == 'table' and e.lab or {}
    local c = dutos[e.id]   -- id da corda do duto (whip_rope): o cliente poe o bocal no ultimo no dela (client/lab_ar.lua)
    if not c then for _, o in pairs(mao) do if o.id == e.id then c = o.corda end end end
    return { on = l.on == true or nil, fi = (tonumber(l.filtro) or 0) > 0 or nil, j = l.janela, p = l.ponta, c = tonumber(c) }
end
function S.labCartaoExaustor(e, d)
    local l = type(e.lab) == 'table' and e.lab or {}
    d.filtro, d.janela, d.on, d.ponta = tonumber(l.filtro) or 0, l.janela ~= nil, l.on == true, l.ponta ~= nil
    for _, o in pairs(mao) do if o.id == e.id then d.levando = true end end
end
function S.labExaustorOcupado(e)
    if type(e.lab) == 'table' and e.lab.janela then return _T('Tire o duto da janela antes.') end
    for _, o in pairs(mao) do if o.id == e.id then return _T('Alguém está com o duto na mão.') end end
end
-- recolheu: o filtro que sobrou volta junto
function S.labRecolheuExaustor(src, e)
    local l = type(e.lab) == 'table' and e.lab or {}
    if (tonumber(l.filtro) or 0) > 0 then
        W:AddItem(src, 'd11_drogas_lab_filtro', 1, { usos = l.filtro, usosNome = _T('%d leva(s)'):format(l.filtro) }, _T('filtro do exaustor'))
    end
    tirarDuto(e.id)
end

Whip.register(function()
    if not C.Drogas.lab then return end
    print(_T('[d11_drogas] lab: %d janelas de casa para o duto'):format(lerJanelas()))
    CreateThread(function()
        Wait(5000)
        pcall(refazer)
        local prox, volta = GetGameTimer() + Q.denuncia.cada * 1000, 0
        while true do
            Wait(1000)
            local ok, err = pcall(passo, 1.0)
            if not ok then print('[d11_drogas] cheiro: ' .. tostring(err)) end
            volta = (volta + 1) % 3
            if volta == 0 then
                local okF, errF = pcall(S.labFarejar)
                if not okF then print('[d11_drogas] farejar: ' .. tostring(errF)) end
            end
            if GetGameTimer() >= prox then
                prox = GetGameTimer() + Q.denuncia.cada * 1000
                pcall(denunciar)
            end
        end
    end)
end)
AddEventHandler('onResourceStart', function(name)
    if name == 'whip_rope' then SetTimeout(3000, function() pcall(refazer) end) end
    if name == 'd11_casas' then lerJanelas() end
end)
AddEventHandler('playerDropped', function() if mao[source] then largar(source) end end)
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for src in pairs(mao) do largar(src) end
    for id in pairs(dutos) do tirarDuto(id) end
end)
