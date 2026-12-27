-- d11_drogas (servidor): itens da weed e o que cada um faz ao usar.
-- Semente e varal: o cliente escolhe o ponto (PlaceObject do WHIP) e o servidor confere e salva.
-- Aparar e pote (bau de buds): so inventario (metadata carrega cepa, genetica e qualidade).
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S

local ocupado, pendente = {}, {}

-- cor da cepa: escolhe a imagem do item (html/img/items/<item>_<cor>.webp)
local function corDe(cepa) return (C.Cepas[cepa] or C.Cepas.og_kush).cor end
local function cepaNome(cepa) return (C.Cepas[cepa] or C.Cepas.og_kush).label end

-- Itens com uma foto por cor (tools/drogas/pecas_build.sh): '{cor}' vem do metadata; sem cor usa a do valor aqui ('' = pote vazio).
local POR_COR = {
    d11_drogas_bud = '_natur', d11_drogas_galho = '_natur', d11_drogas_galho_seco = '_natur',
    d11_drogas_saco_1g = '_natur', d11_drogas_saco_35g = '_natur', d11_drogas_pote = '',
    d11_drogas_sache = '', d11_drogas_lab_cristais = '',   -- lab: cor da leva (tools/drogas/lab_build.sh foto)
}

local metaSemente = L.metaSemente

local function metaProduto(m, q, extra)
    local t = { cepa = m.cepa, cepaNome = cepaNome(m.cepa), q = q, qNome = L.faixa(q), cor = corDe(m.cepa) }
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end
Drogas.metaProduto = metaProduto

local function sozinho(src, fn)
    if ocupado[src] then return S.notify(src, _T('Termine o que está fazendo.'), 'error') end
    local por = S.impedido(src)
    if por then return S.notify(src, por, 'error') end
    ocupado[src] = true
    CreateThread(function()
        local ok, err = pcall(fn)
        ocupado[src] = nil
        if not ok then print('[d11_drogas] ' .. tostring(err)) end
    end)
end

-- ------------------------------------------------------------------ plantar
-- Semente direto no chao (fantasma). O vaso e outra coisa (spec §23.1): e posto como equipamento e a semente vai nele
-- pelo prompt; colher tira so a planta.
local function comecarPlantio(src, m)
    if GetPlayerRoutingBucket(src) ~= 0 then S.notify(src, _T('Por enquanto só dá para plantar na rua.'), 'error') return false end
    pendente[src] = { tipo = 'semente', m = m, ate = os.time() + 120 }
    TriggerClientEvent('d11_drogas:plantar', src)
    return false
end

local function usarSemente(src, _, slot)
    return comecarPlantio(src, slot and slot.metadata or {})
end

-- terreno: a chave de C.Solo que o cliente leu no chao. adubar: 1 = aceitou gastar uma Terra adubada (spec §23.5)
local function plantar(src, x, y, z, h, terreno, coberto, adubar)
    local pend = pendente[src]
    pendente[src] = nil
    if not pend or pend.tipo ~= 'semente' or pend.ate < os.time() then return end
    local c, pos = vector3(x, y, z), S.posDe(src)
    if not pos or #(pos - c) > 5.0 or GetPlayerRoutingBucket(src) ~= 0 then return S.notify(src, _T('Longe demais.'), 'error') end
    if S.estufaEm(c) then return S.notify(src, _T('Na estufa a planta vai num vaso: ponha um Vaso pelo prompt da estufa e plante nele.'), 'error') end
    local terra = adubar == 1 and C.Solo[terreno].k < C.Solo.terra.k
    if terra and not W:HasItem(src, C.SoloAdubo, 1) then return S.notify(src, _T('Cadê a Terra adubada?'), 'error') end
    if not S.podePlantarAqui(c) then return S.notify(src, _T('Muito perto de outra planta ou vaso.'), 'error') end
    local ok = S.barra(src, { label = terra and _T('Misturando a terra e plantando...') or _T('Plantando...'), duration = terra and 8000 or 5000,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = c, range = 4.0 } })
    if not ok then return end
    if not S.podePlantarAqui(c) then return S.notify(src, _T('Muito perto de outra planta ou vaso.'), 'error') end
    if terra and not W:RemoveItem(src, C.SoloAdubo, 1, false, _T('adubou a cova')) then return S.notify(src, _T('Cadê a Terra adubada?'), 'error') end
    local function devolverTerra() if terra then W:AddItem(src, C.SoloAdubo, 1, false, 'devolvida') end end
    if not W:RemoveItem(src, Drogas.item('semente', pend.m.cepa), 1, L.filtroSemente(pend.m), 'plantou') then
        devolverTerra()
        return S.notify(src, _T('Cadê a semente?'), 'error')
    end
    local luz = coberto == 1 and 'sombra' or 'sol'
    local id = S.criarPlanta(src, L.nascer(S.rng, pend.m), c, h, terreno, luz, nil, nil, terra)
    if not id then
        devolverTerra()
        W:AddItem(src, Drogas.item('semente', pend.m.cepa), 1, metaSemente(pend.m), 'devolvida')
        return S.notify(src, _T('Não deu para plantar.'), 'error')
    end
    local dica = luz == 'sombra' and _T(' Aqui não bate sol: ela só cresce com uma Lâmpada UV ligada a até 2 m.') or ''
    S.notify(src, _T('Plantado. Regue a cova (a terra escurece quando está molhada). Fertilize só a partir do vegetativo.') .. dica,
        'success', 8000)
end

-- vaso: o jogador escolhe a semente numa lista (spec §23.1)
local function donoDoVaso(id)   -- quem fica ocupado enquanto se planta: o vaso, ou a estufa onde ele esta
    local e = S.equipsTodos()[id]
    return e and (e.estufa and S.equipsTodos()[e.estufa] or e)
end
local plantarNele
local function plantarNoVaso(src, i)
    local pend = pendente[src]
    pendente[src] = nil
    if not pend or pend.tipo ~= 'vasoSemente' or pend.ate < os.time() then return S.soltarUso(src) end
    local e = donoDoVaso(pend.vaso)
    if not e then return S.notify(src, _T('O vaso não existe mais.'), 'error') end
    local ok, err = pcall(S.comUso, src, e, function() plantarNele(src, pend, i) end)
    S.soltarUso(src)
    if not ok then error(err, 0) end
end
plantarNele = function(src, pend, i)
    local m = pend.lista[i]
    if not m then return end
    local v, why = S.vasoParaPlantar(pend.vaso)
    if not v then return S.notify(src, why, 'error') end
    local pos = S.posDe(src)
    if not pos or #(pos - v.coords) > 4.0 then return S.notify(src, _T('Chegue mais perto do vaso.'), 'error') end
    local ok = S.barra(src, { label = _T('Plantando no vaso...'), duration = 4000,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = v.coords, range = 4.0 } })
    if not ok then return end
    v, why = S.vasoParaPlantar(pend.vaso)   -- alguem pode ter plantado nele ou recolhido enquanto isso
    if not v then return S.notify(src, why, 'error') end
    if not W:RemoveItem(src, Drogas.item('semente', m.cepa), 1, L.filtroSemente(m), _T('plantou em vaso')) then return S.notify(src, _T('Cadê a semente?'), 'error') end
    local id = S.criarPlanta(src, L.nascer(S.rng, m), v.coords, v.h, 'vaso', v.luz, v.vaga, pend.vaso)
    if not id then
        W:AddItem(src, Drogas.item('semente', m.cepa), 1, metaSemente(m), 'devolvida')
        return S.notify(src, _T('Não deu para plantar.'), 'error')
    end
    local dica = v.vaga and _T(' A luz da estufa precisa ficar ligada.') or v.luz == 'sombra' and _T(' Aqui não bate sol: ela só cresce com uma Lâmpada UV ligada a até 2 m.') or ''
    S.notify(src, _T('Plantado no vaso. Regue até a muda; depois dá para ligar a irrigação.') .. dica, 'success', 8000)
end

function S.escolherSemente(src, vasoId)
    local lista, op = {}, {}
    for _, f in ipairs(S.sementes(src)) do
        local m = f.metadata
        lista[#lista + 1] = m
        op[#op + 1] = { value = #lista, label = ('%s · %s · %s (%d)'):format(cepaNome(m.cepa), m.fem and _T('Feminizada') or 'Regular', m.genNome or m.gen or _T('Comum'), f.amount or 1) }
        if #lista >= 50 then break end
    end
    if #lista == 0 then return S.notify(src, _T('Você não tem semente.'), 'error') end
    pendente[src] = { tipo = 'vasoSemente', vaso = vasoId, lista = lista, ate = os.time() + 120 }
    if #lista == 1 then return plantarNoVaso(src, 1) end
    local e = donoDoVaso(vasoId)   -- escolhendo na lista: ja e dele
    if e then S.usar(src, e) end
    TriggerClientEvent('d11_drogas:escolherSemente', src, op)
end

-- ------------------------------------------------------------------ varal
local function usarVaral(src)
    if GetPlayerRoutingBucket(src) ~= 0 then S.notify(src, _T('Por enquanto o varal só monta na rua.'), 'error') return false end
    pendente[src] = { tipo = 'varal', ate = os.time() + 120 }
    TriggerClientEvent('d11_drogas:colocarVaral', src)
    return false
end

local function colocarVaral(src, x, y, z, h, coberto)
    local pend = pendente[src]
    pendente[src] = nil
    if not pend or pend.tipo ~= 'varal' or pend.ate < os.time() then return end
    local c, pos = vector3(x, y, z), S.posDe(src)
    if not pos or #(pos - c) > 5.0 or GetPlayerRoutingBucket(src) ~= 0 then return S.notify(src, _T('Longe demais.'), 'error') end
    if not W:RemoveItem(src, 'd11_drogas_varal', 1, false, _T('montou varal')) then return end
    if not S.criarVaral(src, c, h, coberto == 1) then
        W:AddItem(src, 'd11_drogas_varal', 1, false, _T('varal devolvido'))
        return S.notify(src, _T('Não deu para montar.'), 'error')
    end
    S.notify(src, coberto == 1 and _T('Varal montado num lugar coberto: seca em 50 min (40 com um desumidificador ligado a até 4 m).')
        or _T('Varal montado ao ar livre: seca em 60 min.'), 'success')
end

-- ------------------------------------------------------------------ lampada, aspersor e reservatorio (spec §15)
local function usarEquip(tipo)
    return function(src, _, s)
        if GetPlayerRoutingBucket(src) ~= 0 then S.notify(src, _T('Aqui ainda não dá para montar.'), 'error') return false end
        pendente[src] = { tipo = 'equip', eq = tipo, ate = os.time() + 120, usos = tipo == 'lab_kit' and s and tonumber((s.metadata or {}).usos) or nil }
        TriggerClientEvent('d11_drogas:colocarEquip', src, tipo)
        return false
    end
end

local function colocarEquip(src, x, y, z, h, coberto)
    local pend = pendente[src]
    pendente[src] = nil
    if not pend or pend.tipo ~= 'equip' or pend.ate < os.time() then return end
    local c, pos, X = vector3(x, y, z), S.posDe(src), C.Equip[pend.eq]
    if not pos or #(pos - c) > 5.0 or GetPlayerRoutingBucket(src) ~= 0 then return S.notify(src, _T('Longe demais.'), 'error') end
    if X.coberto and coberto ~= 1 then return S.notify(src, X.nome .. _T(' só funciona em lugar coberto.'), 'error') end
    local vaga
    if X.vaso then   -- mirou numa estufa: encaixa na vaga livre mais perto (spec §23.1)
        local est = S.estufaEm(c)
        if est then
            vaga = S.vagaDe(est, c)
            if not vaga then return S.notify(src, _T('Essa estufa está cheia.'), 'error') end
            c, h, coberto = vaga.coords, vaga.h, 1
        elseif not S.podePlantarAqui(c) then return S.notify(src, _T('Muito perto de outra planta ou vaso.'), 'error') end
    end
    if X.cog then   -- cogumelos: limite por personagem (server/cog.lua)
        local pode, why = S.cogPodeColocar(src, pend.eq)
        if not pode then return S.notify(src, why, 'error') end
    end
    if X.estufa then
        local cabe, why = S.cabeEstufa(pend.eq, c, h)
        if not cabe then return S.notify(src, why, 'error') end
    end
    if pend.eq == 'lab_kit' then   -- kit gasto continua gasto (server/lab_quimica.lua)
        if not S.labTirarKit(src, pend.usos) then return end
    elseif not W:RemoveItem(src, X.item, 1, false, _T('montou equipamento')) then return end
    local d = S.criarEquip(src, pend.eq, c, h, coberto == 1, vaga)
    if d and pend.usos then
        local e = S.equipsTodos()[d.id]
        e.lab = { usos = pend.usos }
        S.labT.mudou(e)
    end
    if not d then
        W:AddItem(src, X.item, 1, pend.usos and { usos = pend.usos, usosNome = _T('%d leva(s)'):format(pend.usos) } or false, _T('equipamento devolvido'))
        return S.notify(src, _T('Não deu para montar.'), 'error')
    end
    if pend.eq == 'lampada' then S.notify(src, _T('Lâmpada UV ligada: ilumina %d planta(s). Mire o feixe pelo prompt.'):format(d.plantas), 'success')
    elseif X.estufa then S.notify(src, X.nome .. _T(' montada, com a luz ligada. Olhe para o canto da porta para plantar.'), 'success')
    elseif pend.eq == 'desum' then S.notify(src, _T('Desumidificador ligado: pega %d planta(s) e %d varal(is) a até 4 m.'):format(d.plantas, d.varais), 'success')
    elseif pend.eq == 'prensa' then S.notify(src, _T('Prensa montada. Leve %d buds da mesma cepa.'):format(X.buds), 'success')
    elseif pend.eq == 'separador' then S.notify(src, _T('Separador montado. Leve galhos secos da mesma cepa.'), 'success')
    elseif X.bandeja then S.notify(src, _T('Bandeja colocada. Quem chegar perto pode usar.'), 'success')
    elseif X.lab then S.notify(src, X.nome .. _T(' na mesa. Olhe para a frente dele para usar.'), 'success')   -- lab da Bala Gato
    elseif X.cog then S.notify(src, S.cogColocou(pend.eq), 'success')   -- cogumelos
    elseif X.vaso then S.notify(src, vaga and _T('Vaso na estufa. Plante pelo prompt da estufa.') or _T('Vaso colocado. Plante uma semente nele pelo prompt.'), 'success')
    elseif pend.eq == 'tanque' then S.notify(src, _T('Reservatório montado e vazio. Encha com o regador ou puxe a mangueira até a água, e conecte vasos, estufas e irrigadores a até 8 m.'), 'success')
    else S.notify(src, _T('Irrigador montado. Conecte a irrigação dele num reservatório a até 8 m.'), 'success') end
end

-- Sementes do cruzamento (spec §23.10): caem na colheita, `galhos` de uma vez. mae e pai = letras das duas plantas.
function S.darSementes(src, cepa, mae, pai, galhos)
    local n = 0
    for _ = 1, galhos do n = n + S.rng(C.Planta.polSementes[1], C.Planta.polSementes[2]) end
    return W:AddItem(src, Drogas.item('semente', cepa), n, L.novaSemente(S.rng, cepa, false, mae, pai or mae), _T('semente do cruzamento')) and n or false
end

-- ------------------------------------------------------------------ aparar (galho seco -> buds)
local function usarGalhoSeco(src, _, slot)
    if not W:HasItem(src, 'd11_drogas_tesoura', 1) then S.notify(src, _T('Você precisa de uma tesoura de poda.'), 'error') return false end
    local m = slot and slot.metadata or {}
    sozinho(src, function()
        local ok = S.barra(src, { label = _T('Aparando o galho...'), duration = 4000,
            anim = { dict = 'anim@amb@business@weed@weed_sorting_seated@', clip = 'sorter_right_sort_v3_sorter02', flag = 49 } })
        if not ok then return end
        local n, q = L.budsGalho(S.rng(C.Buds.porGalho[1], C.Buds.porGalho[2]), m.cepa, tonumber(m.rende) or m.gen, S.rng), tonumber(m.q) or 50
        local certos = 0
        TriggerClientEvent('d11_drogas:aparar', src, true)   -- os testes nao tem animacao: o cliente segura a da tesoura
        local parou = false
        for _ = 1, C.Buds.cortes do
            local passou, why = S.teste(src, 'easy')
            if why == 'cancelled' or why == 'dead' then parou = true break end
            if passou then q, certos = math.min(100, q + 1), certos + 1 else n = n - 1 end
        end
        TriggerClientEvent('d11_drogas:aparar', src, false)
        if parou then return end
        if certos == C.Buds.cortes then n = n + C.Buds.perfeito end
        if not W:RemoveItem(src, Drogas.item('galho_seco', m.cepa), 1, { qNome = m.qNome, sem = m.sem }, 'aparou') then return end
        if m.sem and not S.darSementes(src, m.cepa, m.gen, m.polGen, 1) then S.notify(src, _T('Sem espaço: as sementes deste galho se perderam.'), 'warning') end
        if n <= 0 then return S.notify(src, _T('Cortou tudo errado: sobrou só folha.'), 'error') end
        W:AddItem(src, Drogas.item('bud', m.cepa), n, metaProduto(m, q, { curado = false, curaNome = L.textoCura(Drogas.item('bud', m.cepa), 0) }), _T('aparou galho'))
        S.notify(src, _T('%d bud(s) de %s. Deixe no pote para curar.'):format(n, cepaNome(m.cepa)), 'success')
    end)
    return false
end

-- ------------------------------------------------------------------ pote de cura (spec §23.7)
-- Um bau de buds pelo painel do whip_core, igual as bolsas: o conteudo mora no proprio item (L.poteGravar) e vai junto
-- quando ele e largado, guardado ou entregue. read tambem e chamado para pesar o item: so conta, nao muda nada.
local ABRIR_POTE = 'd11_drogas:abrirPote'
local PAINEL_POTE = {
    action = ABRIR_POTE, slots = C.Pote.slots,
    label = function(host) return L.poteTitulo(host.metadata, os.time()) end,
    read = function(host) return L.poteLer(host.metadata, os.time()) end,
    write = function(host, itens) return L.poteGravar(host.metadata, itens, os.time()) end,
    onValidate = function(ctx)
        if ctx.direction ~= 'in' or not ctx.item then return true end
        local tipo, cepa = Drogas.itemCepa(ctx.item)
        if tipo ~= 'bud' or not cepa then return false, _T('No pote só entra bud.') end
        local meta = ctx.host and ctx.host.metadata or {}
        local sai = ctx.replacing
        if ctx.swap and not sai then sai = L.poteLer(meta, os.time())[ctx.slot] end   -- metade de volta de uma troca
        if L.poteTotal(meta) + (ctx.amount or 1) - (type(sai) == 'table' and sai.amount or 0) > C.Pote.maxBuds then
            return false, _T('Não cabe: o pote leva %d buds.'):format(C.Pote.maxBuds)
        end
        return true
    end,
}

-- ------------------------------------------------------------------ prensa (buds -> tijolo)
local function curadoBom(m) local f = L.faixa(tonumber(m.q) or 0) return m.curado == true and (f == _T('Boa') or f == 'Top') end

-- Buds do jogador (no separador, galhos secos) para o painel das maquinas (0.20.0), juntos por cepa, qualidade e cura. O cliente escolhe pelo
-- numero da lista e o servidor guarda a que mandou. `nao` = por que nao serve nesta maquina.
local listaBuds = {}   -- src -> { id do equipamento, { cepa, n, serve, partes = { { m, n } } }, ... }
function S.buds(src, e)
    local lista, por = {}, {}
    local X = C.Equip[e.tipo]   -- nil = bandeja do bolso
    -- de onde vem cada linha: { chave da "cepa", item, tipo de cogumelo ou nil }. Triturador: os secos, por variedade. Bandeja de
    -- bolar: os buds e, para os produtos de cogumelo, os secos, o po e as capsulas prontas (a chave leva o tipo: 'seco:roxo', 'po:roxo').
    local fontes = {}
    if X and X.cog then
        for _, var in ipairs(C.Cog.ordem) do fontes[#fontes + 1] = { var, Drogas.cogItem('seco', var), 'seco', var } end
    else
        for _, cepa in ipairs(C.CepaOrdem) do fontes[#fontes + 1] = { cepa, Drogas.item(e.tipo == 'separador' and 'galho_seco' or 'bud', cepa) } end
        if not X or X.bandeja then
            for _, de in ipairs({ 'seco', 'po', 'capsula' }) do
                for _, var in ipairs(C.Cog.ordem) do fontes[#fontes + 1] = { de .. ':' .. var, Drogas.cogItem(de, var), de, var } end
            end
        end
    end
    for _, fo in ipairs(fontes) do
        local cepa, cog = fo[1], fo[3]
        for _, f in ipairs(W:FindAllItems(src, fo[2]) or {}) do
            local m, n = f.metadata or {}, f.amount or 1
            if not cog then m.cepa = cepa end
            local q = math.floor(tonumber(m.q) or (cog and 0 or 50))
            local k = ('%s|%d|%s|%s'):format(cepa, q, tostring(m.curado == true), cog and tostring(m.lote) or '')
            local x = por[k]
            if not x then
                local nao = e.tipo == 'resina' and not curadoBom(m) and (m.curado == true and _T('Precisa ser Boa ou Top') or _T('Precisa curar no pote')) or nil
                x = { cepa = cepa, q = q, curado = m.curado == true, n = 0, nao = nao, partes = {}, de = cog, var = fo[4] }
                por[k] = x
                lista[#lista + 1] = x
            end
            x.n = x.n + n
            x.partes[#x.partes + 1] = { m = m, n = n }
        end
    end
    listaBuds[src] = { id = e.id, lista = lista }
    local t = {}
    for i, x in ipairs(lista) do
        if x.de then t[i] = { cepa = C.Cog.variedades[x.var].nome, cor = x.var, q = x.q, qNome = L.cogFaixa(x.q), lote = tostring(x.partes[1].m.lote or '?'), de = x.de, curado = false, qtd = x.n, nao = false }
        else t[i] = { cepa = cepaNome(x.cepa), cor = corDe(x.cepa), q = x.q, qNome = L.faixa(x.q), curado = x.curado, qtd = x.n, nao = x.nao or false } end
    end
    return t
end
AddEventHandler('playerDropped', function() listaBuds[source] = nil end)

-- "3:20,5:5" (numero da lista : quantos) -> { { m, n } }, cepa; tudo da mesma cepa e exatamente a conta da maquina
-- quer/min/multiplo: so a bandeja passa (dependem do produto)
-- varias: pode misturar cepas ou variedades, cada uma fechando a sua conta; o terceiro retorno separa { cepa, partes, n } na ordem do texto
local function escolhidos(src, e, texto, quer, min, multiplo, varias)
    local L1, partes, cepa, soma, ja, grupos, por = listaBuds[src], {}, nil, 0, {}, {}, {}
    quer = quer or C.Equip[e.tipo].buds
    if not L1 or L1.id ~= e.id then return nil end
    for a, b in tostring(texto):gmatch('(%d+):(%d+)') do
        local qual, n = math.tointeger(tonumber(a)), math.tointeger(tonumber(b))
        local x = L1.lista[qual]
        if not x or not n or n < 1 or ja[qual] or n > x.n or x.nao or (not varias and cepa and x.cepa ~= cepa) then return nil end
        ja[qual], cepa, soma = true, cepa or x.cepa, soma + n
        local g = por[x.cepa]
        if not g then g = { cepa = x.cepa, partes = {}, n = 0 } por[x.cepa], grupos[#grupos + 1] = g, g end
        g.n = g.n + n
        for _, p in ipairs(x.partes) do
            local k = math.min(n, p.n)
            if k > 0 then partes[#partes + 1] = { m = p.m, n = k } g.partes[#g.partes + 1] = partes[#partes] n = n - k end
        end
    end
    if soma > quer or soma < (min or C.Equip[e.tipo].min or quer) or soma % (multiplo or 1) ~= 0 then return nil end
    for _, g in ipairs(grupos) do if g.n % (multiplo or 1) ~= 0 then return nil end end
    return partes, cepa, grupos
end

local function devolverBuds(src, cepa, partes)
    for _, x in ipairs(partes) do W:AddItem(src, Drogas.item('bud', cepa), x.n, x.m, 'devolvido') end
end
local function gastarBuds(src, cepa, partes, motivo)   -- tudo ou nada; devolve a soma das qualidades
    local soma, tirou = 0, {}
    for _, p in ipairs(partes) do
        if not W:RemoveItem(src, Drogas.item('bud', cepa), p.n, { qNome = p.m.qNome, curado = p.m.curado }, motivo) then
            devolverBuds(src, cepa, tirou)
            return false
        end
        tirou[#tirou + 1] = p
        soma = soma + (tonumber(p.m.q) or 50) * p.n
    end
    return soma
end

-- O que os clientes desenham (spec §22): [id] = { s = quem puxa, n = 1 trabalhando / 2 prensou, c = cor } ou { fim = true }
-- (o tijolo aparece na mesa por `fica` ms). Sem entrada = parada e vazia.
local prensando = {}
local function mostrarPrensa(id, v)
    prensando[tostring(id)] = v
    GlobalState.d11DrogasPrensa = prensando
end
GlobalState.d11DrogasPrensa = prensando

local puxando = {}   -- src -> { id, res }: o jogo de apertar o E roda no cliente, que manda so o resultado
function S.forca(src, id, res)
    local o = puxando[src]
    if not o or o.id ~= id or o.res then return end
    local rod = tonumber(res:match('^r(%d)$'))
    if not rod then o.res = res
    elseif rod == (o.rod or 0) + 1 and o.rodada then o.rod = rod o.rodada(rod) end   -- so para os outros verem a alavanca
end

function S.prensar(src, e, texto)
    local X = C.Equip.prensa
    if e.usando then return S.notify(src, _T('Tem alguém usando a prensa.'), 'error') end
    local partes, cepa = escolhidos(src, e, texto)
    if not partes then return S.notify(src, _T('Escolha %d buds da mesma cepa.'):format(X.buds), 'error') end
    sozinho(src, function()
        if e.usando or e.saindo then return end
        e.usando = true
        local o, ini = { id = e.id }, GetGameTimer()
        puxando[src] = o
        local fim
        local ok, err = pcall(function()
            mostrarPrensa(e.id, { s = src, n = 1, c = corDe(cepa) })   -- quem anima o jogador e a prensa e o cliente
            o.rodada = function(rod) mostrarPrensa(e.id, { s = src, n = 1, c = corDe(cepa), r = rod }) end
            local ate = ini + (X.aperto.limite * #X.aperto.fundo + 15) * 1000   -- 15 s: andar ate a prensa e carregar a animacao
            while not o.res do
                Wait(100)
                local pos = S.posDe(src)
                if not pos then return end   -- saiu do jogo
                if S.impedido(src) or #(pos - e.coords) > 3.5 then return S.notify(src, _T('Você largou a prensa. Os buds continuam com você.'), 'error') end
                if GetGameTimer() > ate then o.res = 'tempo' end
            end
            if o.res == 'sair' then return S.notify(src, _T('Você parou. Os buds continuam com você.'), 'info') end
            if o.res ~= 'ok' or GetGameTimer() - ini < X.aperto.minimo then return S.notify(src, _T('A alavanca escapou. Os buds continuam com você, tente de novo.'), 'error') end
            mostrarPrensa(e.id, { s = src, n = 2, c = corDe(cepa) })
            Wait(math.floor((X.anim.solta - X.anim.desce[2]) * 1000))
            if not S.posDe(src) then return end
            local soma = gastarBuds(src, cepa, partes, 'prensou')
            if not soma then return S.notify(src, _T('Faltam buds.'), 'error') end
            local q = math.min(X.teto, math.floor(soma / X.buds + 0.5))
            if not W:AddItem(src, Drogas.item('tijolo', cepa), 1, metaProduto({ cepa = cepa }, q), 'prensou') then
                devolverBuds(src, cepa, partes)
                return S.notify(src, _T('Sem espaço no inventário.'), 'error')
            end
            fim = { fim = true }
            S.notify(src, _T('1 tijolo de %s (%s).'):format(cepaNome(cepa), L.faixa(q)), 'success')
        end)
        puxando[src], e.usando = nil, nil
        mostrarPrensa(e.id, fim)   -- cancelou, saiu do jogo ou deu erro: fim = nil limpa tudo
        if fim then SetTimeout(X.tijolo.fica, function() if prensando[tostring(e.id)] == fim then mostrarPrensa(e.id, nil) end end) end
        if not ok then error(err, 0) end
    end)
end

-- ------------------------------------------------------------------ maquina de resina (spec, numeros aprovados em 2026-12-21)
-- [id] = { s = quem opera, c = cor, T = graus } enquanto trabalha; { fim = 'certa'|'fria'|'quente'|'queimou' } por `fica` ms. Sem entrada = aberta.
local resinando, operando = {}, {}   -- operando[src] = { id, x = calor, z = zona do minigame, ult, fim }
local function mostrarResina(id, v)
    resinando[tostring(id)] = v
    GlobalState.d11DrogasResina = resinando
end
GlobalState.d11DrogasResina = resinando

local function esquentar(o)   -- anda a conta ate agora
    local t = GetGameTimer()
    L.calor(C.Equip.resina, o.x, o.z, (t - o.ult) / 1000)
    o.ult = t
end
-- o minigame mudou de zona, ou acabou (pronto, tempo, queimou) ou o jogador desistiu (sair)
function S.calor(src, id, acao)
    local o, X = operando[src], C.Equip.resina
    if not o or o.id ~= id or o.fim then return end
    esquentar(o)
    if X.graus[acao] then o.z = acao else o.fim = acao end
end

function S.extrair(src, e, texto)
    local X = C.Equip.resina
    if e.usando then return S.notify(src, _T('Tem alguém usando a máquina.'), 'error') end
    local partes, cepa = escolhidos(src, e, texto)
    if not partes then return S.notify(src, _T('Escolha %d buds curados, Boa ou Top, da mesma cepa.'):format(X.buds), 'error') end
    sozinho(src, function()
        if e.usando or e.saindo then return end
        e.usando = true
        local o = { id = e.id, x = L.calorNovo(X), z = 'off', ult = GetGameTimer() }
        operando[src] = o
        local fim, soma
        local ok, err = pcall(function()
            local jogo = exports.d11_lockgames:CorteLevel(X.jogo)
            local v, prox = { s = src, c = corDe(cepa), T = X.ambiente }, 0
            mostrarResina(e.id, v)
            local function parar(m) return S.notify(src, m .. (soma and _T(' Os buds esquentados se perderam.') or ''), 'error') end
            while not o.fim do
                Wait(100)
                esquentar(o)
                local pos = S.posDe(src)
                if not pos then return end   -- saiu do jogo
                if o.x.morna and not soma then   -- esquentou: os buds vao
                    soma = gastarBuds(src, cepa, partes, _T('extraiu resina'))
                    if not soma then soma = nil return S.notify(src, _T('Faltam buds.'), 'error') end
                end
                if o.fim == 'sair' then return parar(_T('Você parou a máquina.')) end
                if S.impedido(src) or #(pos - e.coords) > 3.5 then return parar(_T('Você largou a máquina.')) end
                -- o jogo acaba sozinho; isto e se a resposta dele nao chegar
                if not o.fim and o.x.seg * 1000 > jogo.overBreakMs + 1500 then o.fim = 'queimou' end
                if not o.fim and o.x.t * 1000 > jogo.timeLimitMs + X.folga * 1000 then o.fim = 'tempo' end
                if GetGameTimer() >= prox then
                    prox = GetGameTimer() + 1000
                    v.T = math.floor(o.x.T)
                    mostrarResina(e.id, v)
                end
            end
            if not soma then return S.notify(src, _T('A máquina nem esquentou: os buds continuam com você.'), 'info') end
            local g, penal, como = L.calorFim(X, o.x, o.fim, jogo.cutMs)
            fim = { fim = como }
            if g == 0 then return S.notify(src, _T('Queimou! Ficou quente demais e perdeu tudo.'), 'error') end
            local q = math.max(0, math.floor(soma / X.buds + 0.5) - penal)
            if not W:AddItem(src, Drogas.item('resina', cepa), g, metaProduto({ cepa = cepa }, q), _T('extraiu resina')) then
                fim = nil
                devolverBuds(src, cepa, partes)
                return S.notify(src, _T('Sem espaço no inventário.'), 'error')
            end
            S.notify(src, _T('%d g de resina de %s (%s).%s'):format(g, cepaNome(cepa), L.faixa(q),
                como == 'fria' and _T(' O tempo acabou: saiu só metade.') or como == 'quente' and _T(' Passou do ponto e perdeu qualidade.') or ''), como == 'certa' and 'success' or 'warning')
        end)
        operando[src], e.usando = nil, nil
        mostrarResina(e.id, fim)
        if fim then SetTimeout(X.fica, function() if resinando[tostring(e.id)] == fim then mostrarResina(e.id, nil) end end) end
        if not ok then error(err, 0) end
    end)
end

-- ------------------------------------------------------------------ separador de galhos (spec §23.11)
-- [id] = { s = quem gira, c = cor, n = quantas pecas, g = girando, b = cores na bandeja } enquanto trabalha. Sem entrada = parado.
local separando, girando = {}, {}   -- girando[src] = { id, t = s de manivela na faixa, z = zona do minigame, seg, real, ult, feitos, certos, erros, fim }
local function mostrarSep(id, v)
    separando[tostring(id)] = v
    GlobalState.d11DrogasSeparador = separando
end
GlobalState.d11DrogasSeparador = separando

local function rodar(o)   -- anda a conta ate agora
    local t = GetGameTimer()
    local dt = (t - o.ult) / 1000
    o.ult, o.real = t, o.real + dt
    if o.z == 'in' then o.t = o.t + dt end
    o.seg = o.z == 'over' and o.seg + dt or 0.0   -- s seguidos forcando
end
-- o minigame mudou de zona, ou acabou (pronto, tempo, travou) ou o jogador desistiu (sair)
function S.girar(src, id, acao)
    local o = girando[src]
    if not o or o.id ~= id or o.fim then return end
    rodar(o)
    if acao == 'off' or acao == 'under' or acao == 'in' or acao == 'over' then o.z = acao else o.fim = acao end
end
-- O giro de `de` pecas (separador e triturador): o jogo e o Corte do d11_lockgames, no cliente; aqui conta o tempo na faixa. A leva tem
-- X.travas trechos: trecho sem forcar = o.certos + 1, trecho forcado = o.erros + 1. passar(i) entrega a peca i e devolve o motivo se nao deu.
-- Devolve por que parou antes do fim (nil = passou tudo, false = saiu do jogo).
local function girar(src, e, X, o, v, de, largou, mostrar, passar)
    local total = de * X.porGalho
    local jogo = exports.d11_lockgames:CorteLevel(X.jogo, { cutMs = total * 1000, pecas = de })
    local trecho, mal = 1, false
    while o.feitos < de do
        Wait(100)
        rodar(o)
        local pos = S.posDe(src)
        if not pos then return false end   -- o que ja passou fica
        if S.impedido(src) or #(pos - e.coords) > 3.5 then return largou end
        -- o jogo acaba sozinho; isto e se a resposta dele nao chegar
        if not o.fim and o.seg * 1000 > jogo.overBreakMs + 1500 then o.fim = 'travou' end
        if not o.fim and o.real * 1000 > jogo.timeLimitMs + X.folga * 1000 then o.fim = 'tempo' end
        if o.fim == 'sair' then return _T('Você parou.') end
        if o.fim == 'pronto' and o.t >= total * X.minimo then o.t = total end
        if not mal and o.seg > X.susto then mal, o.erros = true, o.erros + 1 end
        while trecho <= X.travas and o.t >= total * trecho / X.travas - 0.001 do
            if not mal then o.certos = o.certos + 1 end
            trecho, mal = trecho + 1, false
        end
        while o.feitos < de and o.t >= (o.feitos + 1) * X.porGalho - 0.001 do
            local por = passar(o.feitos + 1)
            if por then return por end
        end
        if o.fim and o.feitos < de then return o.fim == 'travou' and _T('A manivela travou.') or _T('O tempo acabou.') end
        if v.g ~= (o.z ~= 'off') then v.g = o.z ~= 'off' mostrar() end
    end
    local ate = o.real + 1.0   -- a tela termina um instante depois
    while not o.fim and o.real < ate and S.posDe(src) do Wait(100) rodar(o) end
end
local function novoGiro(id) return { id = id, t = 0.0, z = 'off', seg = 0.0, real = 0.0, ult = GetGameTimer(), feitos = 0, certos = 0, erros = 0 } end

function S.separar(src, e, texto)
    local X = C.Equip.separador
    if e.usando then return S.notify(src, _T('Tem alguém usando o separador.'), 'error') end
    if L.bandejaTotal(e.bandeja) >= X.cabe then return S.notify(src, _T('A bandeja está cheia. Pegue os buds antes.'), 'error') end
    local partes, cepa = escolhidos(src, e, texto)
    if not partes then return S.notify(src, _T('Escolha até %d galhos secos da mesma cepa.'):format(X.buds), 'error') end
    sozinho(src, function()
        if e.usando or e.saindo then return end
        e.usando = true
        local fila = {}
        for _, p in ipairs(partes) do for _ = 1, p.n do fila[#fila + 1] = p.m end end
        local o = novoGiro(e.id)
        girando[src] = o
        -- os buds da leva: a nota so fecha no fim (cada acerto vale para todos), mas a bandeja ja mostra
        local leva, sairam, porque = {}, 0, nil
        local v = { s = src, c = corDe(cepa), n = #fila, g = false }
        local function mostrar()
            local b = {}
            for _, x in ipairs(e.bandeja or {}) do b[#b + 1] = { cepa = x.cepa, q = x.q, n = x.n } end
            v.b = L.bandejaCores(L.bandejaPor(b, cepa, 0, sairam), X.cabe, 18)
            mostrarSep(e.id, v)
        end
        local ok, err = pcall(function()
            mostrar()
            porque = girar(src, e, X, o, v, #fila, _T('Você largou o separador.'), mostrar, function(i)
                local m = fila[i]
                if not W:RemoveItem(src, Drogas.item('galho_seco', cepa), 1, { qNome = m.qNome, sem = m.sem }, 'separou') then return _T('Os galhos não estão mais com você.') end
                if m.sem and not S.darSementes(src, cepa, m.gen, m.polGen, 1) then S.notify(src, _T('Sem espaço: as sementes deste galho se perderam.'), 'warning') end
                local n = L.budsGalho(S.rng(C.Buds.porGalho[1], C.Buds.porGalho[2]), cepa, tonumber(m.rende) or m.gen, S.rng)
                local perde = math.min(n, o.erros)
                n, o.erros = n - perde, o.erros - perde
                o.feitos, sairam, leva[#leva + 1] = i, sairam + n, { q = tonumber(m.q) or 50, n = n }
                mostrar()
                if i < #fila and L.bandejaTotal(e.bandeja) + sairam >= X.cabe then return _T('A bandeja encheu.') end
            end)
        end)
        if sairam > 0 then
            local b = e.bandeja or {}
            for _, x in ipairs(leva) do L.bandejaPor(b, cepa, math.min(100, x.q + o.certos), x.n) end
            S.bandeja(e, b)
        end
        girando[src], e.usando = nil, nil
        mostrarSep(e.id, nil)
        if not ok then error(err, 0) end
        if not S.posDe(src) then return end
        if o.feitos == 0 then return S.notify(src, (porque or _T('Você parou.')) .. _T(' Os galhos continuam com você.'), 'info') end
        S.notify(src, _T('%s%d bud(s) de %s na bandeja (%d de %d).%s'):format(porque and porque .. ' ' or '', sairam, cepaNome(cepa), L.bandejaTotal(e.bandeja), X.cabe,
            o.feitos < #fila and _T(' O resto dos galhos continua com você.') or ''), porque and 'warning' or 'success')
    end)
end

-- Triturador de cogumelos (SPEC-DROGAS-COGUMELOS §12.2): a mesma manivela do separador. Cada cogumelo seco que passa sai do
-- inventario; no fim vem o po (1 por cogumelo), com a nota media da leva. Cada trecho sem forcar: +1 de nota. Forcou: perde 1.
function S.triturar(src, e, texto)
    local X = C.Equip.cog_trit
    if e.usando then return S.notify(src, _T('Tem alguém usando o triturador.'), 'error') end
    local partes, var = escolhidos(src, e, texto)
    if not partes then return S.notify(src, _T('Escolha até %d cogumelos secos da mesma variedade.'):format(X.buds), 'error') end
    sozinho(src, function()
        if e.usando or e.saindo then return end
        e.usando = true
        local fila = {}
        for _, p in ipairs(partes) do for _ = 1, p.n do fila[#fila + 1] = p.m end end
        local o = novoGiro(e.id)
        girando[src] = o
        local soma, porque = 0, nil
        local v = { s = src, c = var, n = #fila, g = false }
        local function mostrar() mostrarSep(e.id, v) end
        local ok, err = pcall(function()
            mostrar()
            porque = girar(src, e, X, o, v, #fila, _T('Você largou o triturador.'), mostrar, function(i)
                local m = fila[i]
                if not W:RemoveItem(src, Drogas.cogItem('seco', var), 1, { qNome = m.qNome, lote = m.lote }, 'triturou') then return _T('Os cogumelos não estão mais com você.') end
                o.feitos, soma = i, soma + (tonumber(m.q) or 0)
            end)
        end)
        local feitos, erros, certos = o.feitos, o.erros, o.certos
        girando[src], e.usando = nil, nil
        mostrarSep(e.id, nil)
        local sai, q, cheio = math.max(0, feitos - erros * X.perde), 0, false
        if sai > 0 then
            q = math.min(100, math.floor(soma / feitos + 0.5) + certos)
            if not W:AddItem(src, Drogas.cogItem('po', var), sai, L.cogMeta(var, tostring(fila[1].lote or '?'), q), 'triturou') then
                cheio = true   -- sem espaco para o po: os cogumelos voltam
                for i = 1, feitos do W:AddItem(src, Drogas.cogItem('seco', var), 1, L.cogMeta(var, tostring(fila[i].lote or '?'), tonumber(fila[i].q) or 0), _T('triturador devolveu')) end
            end
        end
        if not ok then error(err, 0) end
        if not S.posDe(src) then return end
        if cheio then return S.notify(src, _T('Sem espaço para o pó: os cogumelos voltaram.'), 'error') end
        if feitos == 0 then return S.notify(src, (porque or _T('Você parou.')) .. _T(' Os cogumelos continuam com você.'), 'info') end
        S.notify(src, _T('%s%d de pó de %s (%s).%s%s'):format(porque and porque .. ' ' or '', sai, C.Cog.variedades[var].nome, L.cogFaixa(q),
            erros > 0 and _T(' Travou e perdeu %d.'):format(math.min(feitos, erros * X.perde)) or '',
            feitos < #fila and _T(' O resto continua com você.') or ''), (porque or erros > 0) and 'warning' or 'success')
    end)
end

-- Tira os buds da bandeja: o que couber no inventario.
function S.esvaziar(src, e)
    local b, tirou = e.bandeja or {}, 0
    if e.usando then return S.notify(src, _T('Tem alguém usando o separador.'), 'error') end
    if #b == 0 then return S.notify(src, _T('A bandeja está vazia.'), 'info') end
    local fica = {}
    e.bandeja = {}   -- dois jogadores ao mesmo tempo: so um leva
    for _, x in ipairs(b) do
        local item, k = Drogas.item('bud', x.cepa), x.n
        while x.n > 0 and k > 0 do
            k = math.min(k, x.n)
            if W:AddItem(src, item, k, metaProduto({ cepa = x.cepa }, x.q, { curado = false, curaNome = L.textoCura(item, 0) }), _T('tirou da bandeja')) then
                x.n, tirou = x.n - k, tirou + k
            else k = k // 2 end
        end
        if x.n > 0 then fica[#fica + 1] = x end
    end
    S.bandeja(e, fica)
    if tirou == 0 then return S.notify(src, _T('Sem espaço no inventário.'), 'error') end
    S.notify(src, _T('Você pegou %d bud(s).%s Deixe no pote para curar.'):format(tirou, #fica > 0 and _T(' Ficaram %d na bandeja: sem espaço.'):format(L.bandejaTotal(fica)) or ''),
        #fica > 0 and 'warning' or 'success')
end

-- ------------------------------------------------------------------ bandeja de bolar (spec §23.8.0)
-- [id ou 'b<jogador>'] = { s = quem usa, p = produto, c = cor, n = feitas, de = quantas, b = buds por unidade, r = itens por unidade,
-- m = buds ja dichavados, l = do lado de tras } enquanto trabalha; do bolso leva junto { a = estampa, x, y, z, h } e i = a
-- instancia (0 = rua; so quem esta na mesma ve). Sem entrada = livre. Quem pega e arrasta e o cliente; aqui cada bud dichavado e cada unidade pronta e conferida e contada.
local bandejas, bolando, noBolso = {}, {}, {}   -- bolando[src] = { fila = { 'moer' | 'feito' | 'torto' }, saiu }; noBolso[src] = estampa aberta
local function mostrarBandeja(k, v)
    bandejas[k] = v
    GlobalState.d11DrogasBandeja = bandejas
end
GlobalState.d11DrogasBandeja = bandejas

function S.bolar(src, acao, g)   -- g = qual cepa ou variedade da rodada (1 = a primeira)
    local o = bolando[src]
    if not o then return end
    if acao == 'sair' then o.saiu = true elseif #o.fila < 30 then o.fila[#o.fila + 1] = { a = acao, g = g or 1 } end
end

-- As partes escolhidas viram uma fila de buds, um por um, e a nota media deles.
local function filaBuds(partes, cru)   -- cru = cogumelo: a nota e a do item, sem a conta da cura
    local fila, soma = {}, 0
    for _, p in ipairs(partes) do for _ = 1, p.n do
        fila[#fila + 1] = { m = p.m, n = 1 }
        soma = soma + (cru and (tonumber(p.m.q) or 0) or L.notaBud(p.m.q, p.m.curado == true))
    end end
    return fila, math.floor(soma / #fila + 0.5)
end
-- Uma unidade pronta: so aqui o material e os buds saem do inventario. false, motivo = nada foi gasto.
local function fazerUnidade(src, P, cepa, fila, k, q)
    local usa = {}
    for i = (k - 1) * P.buds + 1, k * P.buds do usa[#usa + 1] = fila[i] end
    if not W:RemoveItem(src, P.extra, P.rende, false, 'bolou') then return false, P.id == 'baseado' and _T('Acabou a seda.') or _T('Acabaram os saquinhos.') end
    if not gastarBuds(src, cepa, usa, 'bolou') then
        W:AddItem(src, P.extra, P.rende, false, 'devolvido')
        return false, _T('Os buds não estão mais com você.')
    end
    if not W:AddItem(src, Drogas.item(P.id, cepa), P.rende, metaProduto({ cepa = cepa }, q, P.peso and { pesoNome = P.peso } or nil), 'bolou') then
        devolverBuds(src, cepa, usa)
        W:AddItem(src, P.extra, P.rende, false, 'devolvido')
        return false, _T('Sem espaço no inventário.')
    end
    return true
end
-- O mesmo para os produtos de cogumelo (SPEC-DROGAS-COGUMELOS §12.3): o recipiente (saquinho, capsula vazia) e os
-- secos ou o po saem do inventario so quando a unidade fecha. A nota e a media do que entrou; o lote, o do primeiro.
local function cogUnidade(src, P, var, fila, k, q)
    local item, tirou, N = Drogas.cogItem(P.de, var), {}, P.pitadas and 1 or P.rende   -- pitadas: cada recipiente e uma unidade, e a peca so sai do inventario na primeira pitada dela
    local function devolve()
        for _, m in ipairs(tirou) do W:AddItem(src, item, 1, L.cogMeta(var, tostring(m.lote or '?'), tonumber(m.q) or 0), 'devolvido') end
        W:AddItem(src, P.extra, N, false, 'devolvido')
    end
    if not W:RemoveItem(src, P.extra, N, false, 'embalou') then return false, _T('Acabou: %s.'):format(P.extraNome) end
    local p = P.pitadas and (k - 1) // P.pitadas + 1 or k   -- qual leva de pecas esta sendo usada
    local m1 = fila[(p - 1) * P.buds + 1].m
    for i = (p - 1) * P.buds + 1, P.pitadas and (k - 1) % P.pitadas > 0 and 0 or p * P.buds do
        local m = fila[i].m
        if not W:RemoveItem(src, item, 1, { qNome = m.qNome, lote = m.lote }, 'embalou') then
            devolve()
            return false, _T('O material não está mais com você.')
        end
        tirou[#tirou + 1] = m
    end
    if not W:AddItem(src, Drogas.cogItem(P.cog, var), N, L.cogMeta(var, tostring(m1.lote or '?'), q), 'embalou') then
        devolve()
        return false, _T('Sem espaço no inventário.')
    end
    return true
end
local function contarBolados(src, P, cepa, q, feitos, de, porque, tortos, grupos)
    if feitos == 0 then return S.notify(src, (porque or _T('Você parou.')) .. _T(' Nada foi gasto.'), 'info') end
    if #grupos > 1 then   -- varias de uma vez: quantos de cada
        local t, por, aberto = {}, P.cog and select(2, L.recipientes(P, 0)) or P.rende, false
        for _, g in ipairs(grupos) do
            if g.feitos > 0 then
                local nq = math.floor(g.somaQ / g.feitos + 0.5)
                t[#t + 1] = ('%d × %s (%s)'):format(g.feitos * por, P.cog and C.Cog.variedades[g.cepa].nome or cepaNome(g.cepa), P.cog and L.cogFaixa(nq) or L.faixa(nq))
            end
            aberto = aberto or P.pitadas ~= nil and g.feitos % P.pitadas > 0
        end
        local n = feitos * por
        return S.notify(src, ('%s%d %s: %s.%s'):format(porque and porque .. ' ' or '', n, n == 1 and P.um or P.varios, table.concat(t, ', '),
            aberto and _T(' O pó já aberto se perdeu.') or feitos < de and _T(' O resto continua com você.') or ''), porque and 'warning' or 'success')
    end
    if P.cog then
        local _, N = L.recipientes(P, 0)
        local n = feitos * N
        return S.notify(src, _T('%s%d %s de %s (%s).%s'):format(porque and porque .. ' ' or '', n, n == 1 and P.um or P.varios, C.Cog.variedades[cepa].nome, L.cogFaixa(q),
            P.pitadas and feitos % P.pitadas > 0 and _T(' O pó já aberto se perdeu.') or feitos < de and _T(' O resto continua com você.') or ''), porque and 'warning' or 'success')
    end
    local n = feitos * P.rende
    S.notify(src, _T('%s%d %s de %s (%s).%s%s'):format(porque and porque .. ' ' or '', n, n == 1 and P.um or P.varios, cepaNome(cepa), L.faixa(q),
        tortos > 0 and _T(' %d saíram tortos.'):format(tortos * P.rende) or '', feitos < de and _T(' O resto dos buds continua com você.') or ''), porque and 'warning' or 'success')
end

-- Usar o item: abre na frente do jogador (o cliente escolhe o lugar e devolve em d11_drogas:enrolar com id 0).
local function usarBandeja(arte)
    return function(src)
        noBolso[src] = arte
        TriggerClientEvent('d11_drogas:abrirBandeja', src, arte, S.buds(src, { id = 0, tipo = 'bolso' }))
        return false
    end
end
--- Terminou com a bandeja do bolso e voltou para a escolha: a lista de novo, do que sobrou.
function S.budsBolso(src)
    local arte = noBolso[src]
    if not arte or not W:HasItem(src, 'd11_drogas_bandeja_' .. arte, 1) then return false end
    return S.buds(src, { id = 0, tipo = 'bolso' })
end
-- e = bandeja colocada; nil = do bolso, em x, y, z, h
function S.enrolar(src, e, prod, texto, x, y, z, h)
    local X, P, arte = C.Bandeja, L.produto(prod), nil
    if not P then return end
    if not e then
        arte = noBolso[src]
        if not arte or not W:HasItem(src, 'd11_drogas_bandeja_' .. arte, 1) then return S.notify(src, _T('Cadê a bandeja?'), 'error') end
        e = { id = 0, tipo = 'bolso', coords = vector3(x, y, z), h = h }
        local pos = S.posDe(src)
        if not pos or #(pos - e.coords) > 1.5 then return end
    end
    if e.usando then return S.notify(src, _T('Tem alguém usando a bandeja.'), 'error') end
    local partes, cepa, grupos = escolhidos(src, e, texto, (arte and X.bolso or X.leva) * P.buds, P.buds, P.buds, not P.dichavar)   -- baseado: uma cepa so, porque o dichavador mistura
    if not partes then return S.notify(src, P.dichavar and _T('Escolha buds da mesma cepa.') or _T('Falta material para fechar tudo. Escolha de novo.'), 'error') end
    for i, g in ipairs(grupos) do
        local de, var = tostring(g.cepa):match('^(%a+):(%a+)$')   -- 'seco:roxo' | 'po:roxo' | 'capsula:roxo' = cogumelo; sem isso = bud
        if (de or 'bud') ~= (P.de or 'bud') then return S.notify(src, _T('Isso não serve para fazer ') .. P.nome .. '.', 'error') end
        if var then g.cepa = var end
        g.fila, g.q = filaBuds(g.partes, P.cog ~= nil)
        g.i, g.de, g.feitos, g.somaQ = i, (L.recipientes(P, g.n)), 0, 0
    end
    cepa = grupos[1].cepa
    sozinho(src, function()
        local onde = S.posDe(src)
        if not onde or e.usando or e.saindo then return end
        e.usando = true
        local de, feitos, tortos, porque = 0, 0, 0, nil
        for _, g in ipairs(grupos) do de = de + g.de end
        local o, k = { fila = {} }, arte and 'b' .. src or tostring(e.id)
        bolando[src] = o
        local v = { s = src, p = P.id, c = P.cog and cepa or corDe(cepa), n = 0, de = de, b = P.buds, r = P.rende, m = 0, l = not arte and L.ladoMesa(e.h, onde.x - e.coords.x, onde.y - e.coords.y) }
        if #grupos > 1 then v.g = {} for i, g in ipairs(grupos) do v.g[i] = { c = P.cog and g.cepa or corDe(g.cepa), de = g.de, n = 0 } end end   -- os outros veem a cor de cada uma
        if arte then v.a, v.x, v.y, v.z, v.h, v.i = arte, e.coords.x, e.coords.y, e.coords.z, h, GetPlayerRoutingBucket(src) end
        local ok, err = pcall(function()
            mostrarBandeja(k, v)
            local agora = GetGameTimer()
            local moeu, fez, mexeu = agora, agora, agora
            while feitos < de do
                Wait(100)
                local pos, t = S.posDe(src), GetGameTimer()
                if not pos then return end   -- saiu do jogo: o que falta continua com ele
                if S.impedido(src) or #(pos - e.coords) > (arte and 2.0 or 3.5) then porque = _T('Você largou a bandeja.') return end
                if o.saiu then porque = _T('Você parou.') return end
                if t - mexeu > X.parado * 1000 then porque = _T('Você ficou parado.') return end
                local a, g = nil, nil
                if o.fila[1] then a, g = o.fila[1].a, grupos[o.fila[1].g] end   -- qual cepa ou variedade ficou pronta
                if a == 'moer' then
                    if not P.dichavar or v.m >= de then table.remove(o.fila, 1)
                    elseif t - moeu >= X.moer then
                        table.remove(o.fila, 1)
                        v.m, moeu, mexeu = v.m + 1, t, t
                        mostrarBandeja(k, v)
                    end
                elseif a then
                    if not g or g.feitos >= g.de or P.dichavar and v.m <= feitos then table.remove(o.fila, 1)   -- sem erva dichavada nao tem baseado
                    elseif t - fez >= (P.dichavar and X.minimo or X.ensaca * P.buds) then
                        table.remove(o.fila, 1)
                        if arte and not W:HasItem(src, 'd11_drogas_bandeja_' .. arte, 1) then porque = _T('Você ficou sem a bandeja.') return end
                        local torto = a == 'torto' and P.dichavar == true
                        local nota = math.max(0, g.q - (torto and X.torto or 0))
                        local deu, why = (P.cog and cogUnidade or fazerUnidade)(src, P, g.cepa, g.fila, g.feitos + 1, nota)
                        if not deu then porque = why return end
                        feitos, tortos, g.feitos, g.somaQ = feitos + 1, tortos + (torto and 1 or 0), g.feitos + 1, g.somaQ + nota
                        if v.g then v.g[g.i].n = g.feitos end
                        v.n, fez, mexeu = feitos, t, t
                        mostrarBandeja(k, v)
                    end
                end
            end
            Wait(500)   -- o ultimo aparece pronto antes de fechar
        end)
        bolando[src], e.usando = nil, nil
        mostrarBandeja(k, nil)
        if not ok then error(err, 0) end
        if S.posDe(src) then contarBolados(src, P, cepa, feitos > 0 and math.floor(grupos[1].somaQ / math.max(1, grupos[1].feitos) + 0.5) or 0, feitos, de, porque, tortos, grupos) end
    end)
end

-- ------------------------------------------------------------------ itens por cepa (spec §23.4)
-- Todas as sementes do jogador, de todas as cepas: { item, metadata (com a cepa do item), amount }.
function S.sementes(src)
    local t = {}
    for _, cepa in ipairs(C.CepaOrdem) do
        local item = Drogas.item('semente', cepa)
        for _, f in ipairs(W:FindAllItems(src, item) or {}) do
            local m = f.metadata or {}
            m.cepa = cepa
            t[#t + 1] = { item = item, metadata = m, amount = f.amount or 1 }
        end
    end
    return t
end

-- Conversao: o item sem cepa (de antes da F2, ou a semente do drop) vira o da cepa da metadata, com a mesma metadata e
-- quantidade. Roda ao entrar no jogo, ao ligar o resource e sempre que um deles entra no inventario (bau, porta-malas,
-- chao, drop). Sem espaco: devolve o antigo e espera 1 min para tentar de novo.
local ANTIGOS = {}
for tipo in pairs(C.PorCepa) do ANTIGOS['d11_drogas_' .. tipo] = tipo end
local travado = {}
function S.converter(src, so)
    if (travado[src] or 0) > os.time() then return 0 end
    local n = 0
    for velho, tipo in pairs(ANTIGOS) do
        if not so or so == velho then
            for _, f in ipairs(W:FindAllItems(src, velho) or {}) do
                local m, qtd = f.metadata or {}, f.amount or 1
                local cepa = C.Cepas[m.cepa] and m.cepa or 'og_kush'
                local novo = {}
                for k, v in pairs(m) do novo[k] = v end
                novo.cepa, novo.cepaNome = cepa, C.Cepas[cepa].label
                if W:RemoveItem(src, velho, qtd, m, _T('virou o item da cepa')) then
                    if W:AddItem(src, Drogas.item(tipo, cepa), qtd, novo, _T('item da cepa (era ') .. velho .. ')') then
                        n = n + qtd
                    else
                        W:AddItem(src, velho, qtd, m, _T('devolvido: sem espaço para converter'))
                        travado[src] = os.time() + 60
                        return n
                    end
                end
            end
        end
    end
    return n
end

-- Empilhar (spec §23.10). O core so junta pilhas com a metadata igualzinha; aqui as que o jogador ve como iguais ganham a
-- mesma metadata (a media, L.mediaPilha) e entram uma na outra. Pilhas que ja sao iguais ficam como o jogador deixou.
-- Nada disto espera (yield): entre ler e gravar ninguem mexe no inventario.
local JUNTA = { semente = true, galho = true, galho_seco = true, bud = true, saco_1g = true, saco_35g = true, baseado = true, tijolo = true, resina = true }
function S.empilhar(src, item)
    local tipo, cepa = Drogas.itemCepa(item)
    if not cepa or not JUNTA[tipo] then return end
    local grupos = {}
    for _, f in ipairs(W:FindAllItems(src, item) or {}) do
        local m, n = f.metadata or {}, f.amount or 1
        m.uid, m.cepa, m.cepaNome, m.cor = nil, cepa, cepaNome(cepa), tipo ~= 'semente' and corDe(cepa) or nil
        -- galho de antes da 0.23 com as sementes dentro: elas caem agora. Sem espaco, ele espera como esta.
        if f.addr and (not m.sem or S.darSementes(src, cepa, m.gen, m.polGen, n)) then
            local k, limpa
            if tipo == 'semente' then
                limpa = L.metaSemente(m)
                k = limpa.tipoNome .. limpa.genNome
            else k, limpa = L.pilha(tipo, m) end
            local g = grupos[k] or { sig = {}, tipos = 0 }
            grupos[k] = g
            g[#g + 1] = { addr = f.addr, n = n, m = limpa }
            local t = {}
            for c, v in pairs(m) do t[#t + 1] = c .. '=' .. tostring(v) end
            table.sort(t)
            local sig = table.concat(t, '|')
            if not g.sig[sig] then g.sig[sig], g.tipos = true, g.tipos + 1 end
            local suja = false
            for c, v in pairs(m) do if limpa[c] ~= v then suja = true end end
            for c, v in pairs(limpa) do if m[c] ~= v then suja = true end end
            g.suja = g.suja or suja
        end
    end
    local max = C.Itens[item].maxStack or 1
    for _, g in pairs(grupos) do
        if g.tipos > 1 or g.suja then
            local meta = tipo == 'semente' and g[1].m or L.mediaPilha(g)
            local certo = true
            for _, x in ipairs(g) do certo = W:SetItemMetadata(x.addr, meta, { replace = true }) and certo end
            table.sort(g, function(a, b) return a.n > b.n end)
            local i, j = 1, #g
            while certo and i < j do
                local cabe = math.min(max - g[i].n, g[j].n)
                if cabe <= 0 then i = i + 1
                elseif not W:StoreMove(g[j].addr, g[i].addr, { amount = cabe, reason = 'empilhou' }) then break
                else
                    g[i].n, g[j].n = g[i].n + cabe, g[j].n - cabe
                    if g[j].n <= 0 then j = j - 1 end
                end
            end
        end
    end
end
local function arrumar(src)
    if not C.Drogas.weed then return end
    S.converter(src)
    for tipo in pairs(JUNTA) do for _, cepa in ipairs(C.CepaOrdem) do S.empilhar(src, Drogas.item(tipo, cepa)) end end
end

AddEventHandler('whip_core:item:added', function(e)
    if GetInvokingResource() ~= 'whip_core' or type(e) ~= 'table' or not e.source then return end
    local tipo = Drogas.itemCepa(e.item)
    if not ANTIGOS[e.item] and not JUNTA[tipo] then return end
    local src, item = e.source, e.item
    CreateThread(function()
        if ANTIGOS[item] then return S.converter(src, item) end   -- o novo dispara o evento de novo e empilha
        Wait(0)   -- o core termina a jogada que trouxe o item
        S.empilhar(src, item)
    end)
end)
AddEventHandler('whip_core:player:loaded', function(e)
    if GetInvokingResource() ~= 'whip_core' or type(e) ~= 'table' or not e.source then return end
    local src = e.source
    CreateThread(function() Wait(2000) arrumar(src) end)
end)

-- ------------------------------------------------------------------ registro
Whip.register(function()
    CreateThread(function()   -- resource religado com gente dentro
        for _, p in ipairs(GetPlayers and GetPlayers() or {}) do arrumar(tonumber(p)) end
    end)
    for key, def in pairs(C.Itens) do
        local item = {}
        for k, v in pairs(def) do item[k] = v end
        item.type = item.type or 'misc'
        item.image = item.image or ('html/img/items/%s%s.webp'):format(key, POR_COR[key] or '')
        if POR_COR[key] then item.images = { { when = { cor = { empty = false } }, image = ('html/img/items/%s_{cor}.webp'):format(key) } } end
        if key == 'd11_drogas_pote' then
            item.usable, item.cooldown = false, 0
            item.defaultAction, item.contextOptions = ABRIR_POTE, { { action = ABRIR_POTE, label = _T('Abrir') } }
        end
        if Drogas.itemCepa(key) == 'baseado' and key ~= 'd11_drogas_baseado' then item.usable = true end   -- o uso e do d11_drug_effects
        local ok, why = W:RegisterItem(key, item)
        if not ok then print(('[d11_drogas] item %s nao registrado: %s'):format(key, tostring(why))) end
    end
    local okPote, whyPote = true, nil
    if C.Drogas.weed then okPote, whyPote = W:RegisterPanelItem('d11_drogas_pote', PAINEL_POTE) end
    if not okPote then print('[d11_drogas] pote de cura nao abre: ' .. tostring(whyPote)) end

    W:RegisterItemDefaultMetadata(C.Agua.item, function() return Drogas.Agua.meta(0) end)   -- regador novo vem vazio (spec §25)
    -- semente sem cepa (drop do d11_vehrob/d11_trunkrob): nasce com cepa sorteada e vira o item dela no inventario
    W:RegisterItemDefaultMetadata('d11_drogas_semente', function()
        return metaSemente(L.novaSemente(S.rng))
    end)
    for _, cepa in ipairs(C.CepaOrdem) do   -- itens por cepa (spec §23.4): a cepa vem do item
        local cepaFixa = function(fn)
            return function(src, a, slot, addr)
                local m = {}
                for k, v in pairs(slot and slot.metadata or {}) do m[k] = v end
                m.cepa = cepa
                return fn(src, a, { metadata = m, amount = slot and slot.amount }, addr)
            end
        end
        W:RegisterItemDefaultMetadata(Drogas.item('semente', cepa), function() return metaSemente(L.novaSemente(S.rng, cepa)) end)
        W:RegisterUseHandler(Drogas.item('semente', cepa), cepaFixa(usarSemente))
        W:RegisterUseHandler(Drogas.item('galho_seco', cepa), cepaFixa(usarGalhoSeco))
    end
    W:RegisterUseHandler('d11_drogas_varal', usarVaral)
    for _, tipo in ipairs({ 'lampada', 'aspersor', 'tanque', 'desum', 'prensa', 'resina', 'separador', 'estufa1', 'estufa6', 'vaso' }) do W:RegisterUseHandler(C.Equip[tipo].item, usarEquip(tipo)) end
    for _, tipo in ipairs(C.LabTipos) do W:RegisterUseHandler(C.Equip[tipo].item, usarEquip(tipo)) end   -- lab da Bala Gato
    for _, tipo in ipairs(C.Cog.equips) do W:RegisterUseHandler(C.Equip[tipo].item, usarEquip(tipo)) end   -- cogumelos: prateleira de aco, prateleira de canteiros, secadora, ventilador, triturador
    for _, r in ipairs({ 'rosa', 'azul', 'dourado' }) do W:RegisterUseHandler('d11_drogas_lab_receita_' .. r, function(...) return S.labLerReceita(r)(...) end) end
    W:RegisterUseHandler('d11_drogas_lab_cristais', function(...) return S.labUsarCristais(...) end)   -- ensacar (server/lab.lua, carrega depois)
    for _, e in ipairs(C.Estampas) do
        local arte = e[1]
        W:RegisterUseHandler('d11_drogas_bandeja_' .. arte, usarBandeja(arte))
        local por, okPor, whyPor = usarEquip('bandeja_' .. arte), nil, nil
        okPor, whyPor = W:RegisterContextAction('d11_drogas:por_' .. arte, function(src) por(src) end)
        if not okPor then print('[d11_drogas] bandeja sem Colocar: ' .. tostring(whyPor)) end
    end
    -- balanca de bolso e mesa de enrolar: a bandeja ficou no lugar. Somem de todos os inventarios, sem reembolso (decisoes do D11, 2026-12-22)
    for _, item in ipairs({ 'd11_drogas_balanca', 'd11_drogas_mesa' }) do
        local okSai, whySai = W:RetireItem(item, _T('a Bandeja de bolar ficou no lugar'))
        if not okSai then print('[d11_drogas] ' .. item .. ' nao saiu: ' .. tostring(whySai)) end
    end
    do   -- caixa de cultivo dos cogumelos: a Prateleira de canteiros ficou no lugar (0.60.0, 2026-12-24). Some dos inventarios, como os de cima
        local okSai, whySai = W:RetireItem('d11_drogas_cog_caixa', _T('a Prateleira de canteiros ficou no lugar'))
        if not okSai then print('[d11_drogas] d11_drogas_cog_caixa nao saiu: ' .. tostring(whySai)) end
    end

    local XYZ = { { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 },
        { 'h', 'number', -720, 720 } }
    local function params(...)
        local t = {}
        for _, p in ipairs(XYZ) do t[#t + 1] = p end
        for _, p in ipairs({ ... }) do t[#t + 1] = p end
        return t
    end

    Whip.core:SecureEvent('d11_drogas:plantar', {
        rateLimit = 1500,
        params = params({ 'terreno', 'enum', { 'terra', 'grama', 'seca' } }, { 'coberto', 'int', 0, 1, 0 }, { 'adubar', 'int', 0, 1, 0 }),
    }, function(src, _, x, y, z, h, terreno, coberto, adubar)
        sozinho(src, function() plantar(src, x, y, z, h % 360.0, terreno, coberto, adubar) end)
    end)

    Whip.core:SecureEvent('d11_drogas:plantarVaso', { rateLimit = 1500, params = { { 'i', 'int', 1, 50 } } }, function(src, _, i)
        sozinho(src, function() plantarNoVaso(src, i) end)
    end)

    Whip.core:SecureEvent('d11_drogas:colocarVaral', {
        rateLimit = 1500, params = params({ 'coberto', 'int', 0, 1, 0 }),
    }, function(src, _, x, y, z, h, coberto)
        sozinho(src, function() colocarVaral(src, x, y, z, h % 360.0, coberto) end)
    end)

    Whip.core:SecureEvent('d11_drogas:colocarEquip', { rateLimit = 1500, params = params({ 'coberto', 'int', 0, 1, 0 }) }, function(src, _, x, y, z, h, coberto)
        sozinho(src, function() colocarEquip(src, x, y, z, h % 360.0, coberto) end)
    end)

    -- chao que o cliente nao reconheceu como grama/terra: so registra no log (para somar em C.Chao)
    Whip.core:SecureEvent('d11_drogas:chao', { rateLimit = 3000, params = { { 'mat', 'number', 0, 4294967295 } } },
        function(src, _, mat)
            local pos = S.posDe(src)
            print(('[d11_drogas] chao desconhecido: material %d (%d com sinal) em %s'):format(mat,
                mat >= 2147483648 and mat - 4294967296 or mat, pos and ('%.1f, %.1f, %.1f'):format(pos.x, pos.y, pos.z) or '?'))
        end)
end)

-- ------------------------------------------------------------------ comandos de teste (admin)
local function admin(src) return src ~= 0 and IsPlayerAceAllowed(src, C.Admin) end

RegisterCommand('drogaskit', function(src, args)
    if not admin(src) then return end
    local de = (args[1] == 'lab' or args[1] == 'bala') and { 'lab' } or args[1] == 'cog' and { 'cogumelos' } or args[1] == 'bandejas' and { 'weed', 'cogumelos' } or { 'weed' }
    if not (C.Drogas[de[1]] or C.Drogas[de[2] or de[1]]) then return S.notify(src, _T('Essa droga está desligada em shared/config.lua (C.Drogas).'), 'error') end
    if args[1] == 'lab' then return S.labKit(src) end   -- /drogaskit lab: so o lab da Bala Gato
    if args[1] == 'bala' and S.gatoKit then return S.gatoKit(src) end   -- /drogaskit bala: saches de cada cor (server/lab_gato.lua)
    if args[1] == 'cog' and S.cogKit then return S.cogKit(src) end   -- /drogaskit cog: so os cogumelos (server/cog.lua)
    if args[1] == 'bandejas' then   -- /drogaskit bandejas: uma de cada estampa
        for _, e in ipairs(C.Estampas) do W:AddItem(src, 'd11_drogas_bandeja_' .. e[1], 1, false, 'drogaskit (teste)') end
        return S.notify(src, _T('Bandejas entregues (se couberem no bolso).'), 'success')
    end
    -- sementes: 3 feminizadas + 5 regulares (metade nasce macho) para testar polinizacao
    for _, x in ipairs({ { true, 3 }, { false, 5 } }) do
        W:AddItem(src, Drogas.item('semente', 'og_kush'), x[2], L.novaSemente(S.rng, 'og_kush', x[1]), 'drogaskit (teste)')
    end
    for _, g in ipairs({ 'GGGYYY', 'HHHGGG' }) do   -- dois polens bons, para testar o cruzamento
        W:AddItem(src, 'd11_drogas_polen', 1, { cepa = 'og_kush', cepaNome = cepaNome('og_kush'), gen = g }, 'drogaskit (teste)')
    end
    local kit = { { 'd11_drogas_vaso', 4 }, { 'd11_drogas_estufa_1', 1 }, { 'd11_drogas_estufa_6', 1 }, { 'd11_drogas_lampada', 2 }, { 'd11_drogas_aspersor', 2 },
        { 'd11_drogas_reservatorio', 1 }, { 'd11_drogas_regador', 1 },
        { 'd11_drogas_adubo', 3 }, { C.SoloAdubo, 2 }, { 'd11_drogas_fungicida', 2 }, { 'd11_drogas_varal', 1 }, { 'd11_drogas_desumidificador', 1 }, { 'd11_drogas_prensa', 1 }, { 'd11_drogas_resina_maquina', 1 }, { 'd11_drogas_separador', 1 },
        { 'd11_drogas_tesoura', 1 }, { 'd11_drogas_pote', 1 }, { 'd11_drogas_bandeja_praia', 1 }, { 'd11_drogas_saquinho', 20 },
        { 'd11_drogas_seda', 60 } }
    for _, k in ipairs(kit) do W:AddItem(src, k[1], k[2], false, 'drogaskit (teste)') end
    W:AddItem(src, Drogas.item('bud', 'og_kush'), C.Equip.prensa.buds + 5, metaProduto({ cepa = 'og_kush', gen = L.genetica(S.rng) }, 45,
        { curado = false, curaNome = L.textoCura(Drogas.item('bud', 'og_kush'), 0) }), 'drogaskit (teste)')
    W:AddItem(src, Drogas.item('bud', 'orange_bud'), 12, metaProduto({ cepa = 'orange_bud', gen = L.genetica(S.rng) }, 70,
        { curado = false, curaNome = L.textoCura(Drogas.item('bud', 'orange_bud'), 0) }), 'drogaskit (teste)')
    W:AddItem(src, Drogas.item('bud', 'blue_dream'), C.Equip.resina.buds * 2, metaProduto({ cepa = 'blue_dream', gen = L.genetica(S.rng) }, 88,
        { curado = true, curaNome = _T('Curado') }), 'drogaskit (teste)')
    W:AddItem(src, Drogas.item('galho_seco', 'og_kush'), 20, { cepa = 'og_kush', cepaNome = cepaNome('og_kush'), cor = corDe('og_kush'), q = 70, qNome = L.faixa(70), rende = 0 }, 'drogaskit (teste)')
    S.notify(src, _T('Kit de teste da weed entregue.'), 'success')
end, false)

RegisterCommand('drogasadiantar', function(src, args)
    if not admin(src) then return end
    local min = math.max(1, math.min(600, math.floor(tonumber(args[1]) or 10)))
    S.adiantar(src, min * 60)
end, false)

RegisterCommand('drogasmofo', function(src)
    if not admin(src) then return end
    local n = S.cogMofo(S.posDe(src))
    S.notify(src, n > 0 and _T('Mofo de teste em %d canteiro(s).'):format(n) or _T('Nenhum canteiro crescendo a menos de 10 m.'), n > 0 and 'success' or 'error')
end, false)

local PROBLEMAS = { seca = true, encharcado = true, praga = true, semluz = true }
RegisterCommand('drogasver', function(src, args)
    if not admin(src) then return end
    local t, n = args[1], args[2] == '2' and 2 or 1
    if not PROBLEMAS[t] then S.notify(src, _T('Use: /drogasver seca, encharcado, praga ou semluz, e 2 para grave.'), 'error') return end
    if not S.verDoente(src, t, n) then S.notify(src, _T('Nenhuma planta a menos de 10 m.'), 'error') return end
    S.notify(src, _T('Por 1 minuto a planta mais perto mostra: ') .. t .. (n == 2 and _T(' (grave)') or '') .. _T('. Nada muda nela.'), 'success')
end, false)

AddEventHandler('playerDropped', function() noBolso[source] = nil ocupado[source], pendente[source], travado[source] = nil, nil, nil end)
