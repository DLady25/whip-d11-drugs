-- d11_drogas (servidor): lab da Bala Gato (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §5 e §13). O servidor faz as contas e da os
-- itens; o cliente joga os minigames (d11_lockgames: medida) e manda so o resultado, que o
-- servidor confere (tempo minimo, CorteCheck), como a prensa e a resina.
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K = C.Lab
local LK = function() return exports.d11_lockgames end

-- O que os clientes desenham durante o uso: [id] = { s = quem, n = etapa, p = colheradas,
-- fim = 'trincou' }. A forma parada vai pelo publicar (e.lab, S.labVista).
local vendo = {}
local function mostrar(id, v)
    vendo[tostring(id)] = v
    GlobalState.d11DrogasLab = vendo
end
GlobalState.d11DrogasLab = vendo
function S.labVendo() return vendo end   -- server/lab_ar.lua (cheiro)

local ocupado, esperando = {}, {}   -- esperando[src] = { id, ini, res, sair }

local function copia(m) local t = {} for k, v in pairs(m or {}) do t[k] = v end return t end
local function slot(src, item) return (W:FindAllItems(src, item) or {})[1] end
-- tira 1 do slot certo (o mesmo que foi lido), nao qualquer um com o mesmo nome
local function tirar(src, f, item, motivo)
    if f and f.addr then return W:StoreTake(f.addr, 1, { item = item, reason = motivo }) and true or false end
    return W:RemoveItem(src, item, 1, false, motivo)
end
-- gasta `gasto` usos do item (metadata campo; sem campo = novo, `total`); acabou, some. Devolve ok, quanto sobrou.
local function gastar(src, item, campo, total, gasto, motivo, nome)
    local f = slot(src, item)
    if not f then return false end
    local m = copia(f.metadata)
    local resta = (tonumber(m[campo]) or total) - gasto
    if resta <= 0.5 then return tirar(src, f, item, motivo), 0 end
    m[campo] = resta
    if nome then m[nome[1]] = nome[2]:format(resta) end
    W:SetItemMetadata(f.addr, m, { replace = true })
    return true, resta
end

-- Uma etapa por jogador e uma pessoa por equipamento.
local function etapa(src, e, fn)
    if ocupado[src] then return S.notify(src, _T('Termine o que está fazendo.'), 'error') end
    if e.usando then return S.notify(src, _T('Tem alguém usando.'), 'error') end
    local por = S.impedido(src)
    if por then return S.notify(src, por, 'error') end
    ocupado[src], e.usando = true, true
    local o = { id = e.id, ini = GetGameTimer() }
    esperando[src] = o
    CreateThread(function()
        local ok, err = pcall(fn, o)
        ocupado[src], esperando[src], e.usando = nil, nil, nil
        if not (vendo[tostring(e.id)] and vendo[tostring(e.id)].fim) then mostrar(e.id, nil) end
        TriggerClientEvent('d11_drogas:labFim', src, e.id)
        if not ok then print('[d11_drogas] lab: ' .. tostring(err)) end
    end)
end

-- Espera o campo `campo` do jogador (res). Larga se morreu, foi algemado ou agarrado, saiu de perto, saiu do jogo ou passou do tempo.
local function aguardar(src, o, e, campo, ms)
    local ate = GetGameTimer() + ms
    while o[campo] == nil do
        Wait(100)
        local pos = S.posDe(src)
        if not pos or o.sair then return nil end
        if S.impedido(src) or #(pos - e.coords) > 3.5 then return nil, 'longe' end
        if GetGameTimer() > ate then return nil, 'tempo' end
    end
    return o[campo]
end

local function mudou(e) S.sujar(e) S.publicar() end
S.labT = { etapa = etapa, mostrar = mostrar, copia = copia, tirar = tirar, mudou = mudou, esperando = esperando, ocupado = function(src) return ocupado[src] ~= nil end }   -- server/lab_quimica.lua

-- ------------------------------------------------------------------ 1. Pesar (balanca, jogo medida)
function S.labPesar(src, e)
    if not W:HasItem(src, 'd11_drogas_lab_po', 1) then return S.notify(src, _T('Cadê o pó cinza?'), 'error') end
    etapa(src, e, function(o)
        local P = K.pesar
        local lv = LK():MedidaLevel(P.nivel)
        mostrar(e.id, { s = src, n = 'pesar', p = 0 })
        TriggerClientEvent('d11_drogas:labJogo', src, e.id, P.jogo, P.nivel)
        local res, porque = aguardar(src, o, e, 'res', lv.timeLimitMs + 20000)
        if type(res) ~= 'table' or res.cancel then
            return S.notify(src, porque == 'longe' and _T('Você largou a balança. O pó continua com você.') or _T('Você parou. O pó continua com você.'), 'info')
        end
        local errs = L.labErros(res.e, lv.hits)
        if #errs < lv.hits or GetGameTimer() - o.ini < lv.hits * P.minimoPorHit then
            return S.notify(src, _T('A pesagem não fechou. O pó continua com você.'), 'error')
        end
        local pts = L.labPesar(P, errs, lv.hits)
        if not gastar(src, 'd11_drogas_lab_po', 'usos', K.usos.po, 1, _T('pesou (lab)'), { 'usosNome', _T('%d leva(s)') }) then
            return S.notify(src, _T('Cadê o pó cinza?'), 'error')
        end
        local lote = L.labLote(S.rng)
        if not W:AddItem(src, 'd11_drogas_lab_pesado', 1, { lote = lote, pesar = pts }, _T('pesou (lab)')) then
            return S.notify(src, _T('Sem espaço no inventário: o pó pesado caiu fora.'), 'error')
        end
        S.notify(src, _T('Pó pesado, lote %s. Pesagem: %d de %d.'):format(lote, pts, P.pontos), pts >= P.pontos * 0.75 and 'success' or 'warning')
    end)
end

-- 3. Destilar: server/lab_destila.lua
function S.labPasso(src, id, k)   -- colheradas da balanca: so para os outros verem
    local o = esperando[src]
    if not o or o.id ~= id then return end
    local v = vendo[tostring(id)]
    if not v or v.s ~= src or v.n ~= 'pesar' then return end
    v.p = math.min(k, 4)
    mostrar(id, v)
end
function S.labRes(src, id, txt)
    local o = esperando[src]
    if not o or o.id ~= id or o.res then return end
    local ok, r = pcall(json.decode, txt)
    o.res = ok and type(r) == 'table' and r or { cancel = true }
end
function S.labSair(src, id) local o = esperando[src] if o and o.id == id then o.sair = true end end

-- ------------------------------------------------------------------ 4. Assentar e quebrar (forma). e.lab fica no banco.
function S.labVista(e)   -- o que todos veem na forma: passo da placa, cor quando pronta (exaustor: filtro e janela)
    if e.tipo == 'lab_exaustor' then return S.labVistaExaustor(e) end
    if e.tipo == 'lab_chapa' then return S.labVistaChapa(e) end
    if type(e.lab) ~= 'table' then return nil end
    local m = e.lab.m or {}
    local rgb = m.r and { m.r, m.g, m.b } or nil
    if e.tipo == 'lab_kit' then return { pos = e.lab.pos } end   -- onde o jogador pos cada peca na mesa
    if e.tipo ~= 'lab_forma' then return nil end
    local est, falta = L.labForma(e.lab, os.time())
    local cor = nil
    if est == 'pronta' then _, cor = S.labCorForma(e.lab) end
    return { f = falta, c = cor, rgb = rgb, r = e.lab.cr, b = e.lab.bat and table.concat(e.lab.bat) or nil }   -- r = cristais na bandeja, b = marteladas por pedaco
end
function S.labCartao(e, d)
    d.usando = e.usando == true
    if e.tipo == 'lab_exaustor' then return S.labCartaoExaustor(e, d) end
    if e.tipo == 'lab_chapa' then return S.labCartaoChapa(e, d) end
    if e.tipo == 'lab_forma' then
        local est, falta = L.labForma(e.lab, os.time())
        d.forma, d.falta, d.lote = type(e.lab) == 'table' and e.lab.cr and 'cristais' or est or 'vazia', falta, type(e.lab) == 'table' and e.lab.lote or nil
    end
end
function S.labOcupado(e, perde)   -- o que impede recolher (mensagem) ou nil; perde = aceitou perder a calda ou a placa da forma
    if e.tipo == 'lab_exaustor' then return S.labExaustorOcupado(e) end
    if e.tipo == 'lab_chapa' then return S.labChapaOcupada(e) end
    if e.tipo == 'lab_forma' and type(e.lab) == 'table' and not (perde and not e.lab.cr) then return e.lab.cr and _T('A forma tem cristais: embale ou pegue antes.') or _T('A forma tem destilado ou placa: mude de lugar, ou recolha perdendo o que tem dentro.') end
end

function S.labDespejar(src, e)
    if e.lab then return S.notify(src, _T('A forma já está cheia.'), 'error') end
    local f = slot(src, 'd11_drogas_lab_calda')
    if not f then return S.notify(src, _T('Traga o destilado do fogareiro.'), 'error') end
    etapa(src, e, function(o)   -- cena 3D com o bequer ao lado da forma
        local m = copia(f.metadata)
        local cor, ml = m.r and { m.r, m.g, m.b } or { 236, 120, 172 }, tonumber(m.ml) or 60   -- sem cor = de antes da quimica v2
        o.q = { t = 'virar' }
        mostrar(e.id, { s = src, n = 'virar', forma = e.id })
        S.labT.manda(src, e, { cena = 'virar', forma = e.id, solta = true, cor = cor, ml = ml })
        if not S.labT.cena(src, o, e, 120) then return S.notify(src, _T('O destilado continua com você, esfriando.'), 'info') end
        if e.lab then return end
        local s   -- o endereco pode ter mudado durante a cena: acha o mesmo pelo lote
        for _, x in ipairs(W:FindAllItems(src, 'd11_drogas_lab_calda') or {}) do if not s and (x.metadata or {}).lote == m.lote then s = x end end
        if not s or not tirar(src, s, 'd11_drogas_lab_calda', _T('despejou (lab)')) then return S.notify(src, _T('Cadê o destilado?'), 'error') end
        local frio, beq = L.labEsfriou(K.esfria, m.t, os.time()), tonumber(m.beq)
        m.frio, m.desp = (tonumber(m.frio) or 0) + frio, frio == 0 or nil
        m.t, m.beq = nil, nil
        e.lab = { lote = m.lote, m = m, ini = os.time() }
        mudou(e)
        if beq then W:AddItem(src, 'd11_drogas_lab_bequer', 1, { vida = beq, vidaNome = ('%d%%'):format(beq) }, _T('esvaziou o béquer (lab)')) end
        S.notify(src, _T('Destilado na forma. Espere %d min até virar placa. Dá para mudar a forma de lugar.'):format(math.ceil(K.assentar.segundos / 60)), 'success')
    end)
end
function S.labVer(src, e)
    local est, falta = L.labForma(e.lab, os.time())
    if not est then return S.notify(src, _T('A forma está vazia.'), 'info') end
    if est == 'pronta' then return S.notify(src, _T('A placa está pronta para quebrar.'), 'success') end
    S.notify(src, _T('Assentando: faltam %d min %02d s.'):format(math.floor(falta / 60), falta % 60), 'info')
end

-- quebrar, embalar e pegar os cristais: server/lab_forma.lua

-- ------------------------------------------------------------------ registro
Whip.register(function()
    pcall(MySQL.query.await, [[CREATE TABLE IF NOT EXISTS `d11_drogas_lotes` (
        `id` VARCHAR(16) NOT NULL PRIMARY KEY, `char_id` VARCHAR(64) NULL, `x` FLOAT, `y` FLOAT, `z` FLOAT,
        `q` TINYINT NOT NULL DEFAULT 0, `contaminado` TINYINT NOT NULL DEFAULT 0, `saches` SMALLINT NOT NULL DEFAULT 0,
        `feito_em` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]])
end)
AddEventHandler('playerDropped', function() local o = esperando[source] if o then o.sair = true end end)

-- /drogaskit lab (server/itens.lua): o lab inteiro para testar
function S.labKit(src)
    for _, t in ipairs(C.LabTipos) do W:AddItem(src, C.Equip[t].item, 1, false, 'drogaslab (teste)') end
    local lista = { { 'po', 2 }, { 'bequer', 2 }, { 'balao', 1 }, { 'botijao', 1 }, { 'filtro', 1 }, { 'solvente', 1 }, { 'cat_k7', 1 }, { 'receita_rosa', 1 }, { 'caderno', 1 } }
    for _, c in ipairs(K.pigmentos) do lista[#lista + 1] = { 'frasco_' .. c, 1 } end
    for _, a in ipairs(K.aditivos) do lista[#lista + 1] = { 'ad_' .. a, 1 } end
    W:AddItem(src, 'd11_drogas_lab_ampola_rosa', 1, false, 'drogaslab (teste)')
    W:AddItem(src, 'd11_drogas_sache_vazio', 40, false, 'drogaslab (teste)')
    W:AddItem(src, 'd11_drogas_lab_papel', 20, false, 'drogaslab (teste)')
    for _, k in ipairs(lista) do
        k[1] = 'd11_drogas_lab_' .. k[1]
        for _ = 1, k[2] do W:AddItem(src, k[1], 1, false, 'drogaslab (teste)') end
    end
    S.notify(src, _T('Kit do lab entregue.'), 'success')
end
