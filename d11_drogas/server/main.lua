-- d11_drogas (servidor): plantas e varais no mundo, salvos no banco; o estado e calculado pelo tempo
-- (shared/logic.lua), entao a planta cresce e o galho seca com o dono offline. D1: so no mundo aberto (bucket 0);
-- casas instanciadas entram na D2. Itens e usos ficam em server/itens.lua.
local W = exports.whip_core
local C, L = Drogas.Config, Drogas.L
Drogas.S = Drogas.S or {}
local S = Drogas.S

local plantas, varais, equips = {}, {}, {}   -- id -> registro
local sujos = {}                 -- 'p<id>' / 'v<id>' / 'e<id>' -> true: salvar no proximo tick
local pronto = false
local publicado = { e = {}, p = {}, v = {} }   -- [tipo][id] = { d (o que os clientes sabem), s (o mesmo em texto, para comparar) }

local function agora() return os.time() end
local function rng(a, b) if a then return math.random(a, b) end return math.random() end
S.rng, S.agora = rng, agora

local function notify(src, txt, kind, ms)
    if ms then W:NotifyPlayer(src, txt, kind or 'info', ms) else W:NotifyPlayer(src, txt, kind or 'info') end
end
S.notify = notify

local function posDe(src)
    local ped = GetPlayerPed(src)
    if ped == 0 then return nil end
    return GetEntityCoords(ped)
end
S.posDe = posDe

--- Caido, algemado (bloqueio total das maos no WHIP), escoltado ou carregado: nao mexe em nada. Devolve o motivo, ou nil = livre.
--- Vale para todas as estacoes: quem comeca passa por aqui (plantaPerto e irmas, S.barra, sozinho); quem ja esta nela e solto pelo laco dela.
function S.impedido(src)
    if W:IsPlayerDead(src) then return _T('Você está caído.') end
    local preso, label = W:AreHandsBlocked(src)
    if preso then return (type(label) == 'string' and label or _T('Suas mãos estão presas')) .. '.' end
    local st = Player(src).state
    if st.whipEscorted == true or (tonumber(st.d11Carried) or 0) > 0 then return _T('Tem alguém segurando você.') end
end

-- A barra e o teste de habilidade do WHIP nao param com a algema: enquanto rodam, confere aqui e solta pela etiqueta.
-- Uma etiqueta por jogador, trocada so depois de usada para soltar (o WHIP guarda as fechadas). O numero nunca volta atras.
local soltura = 0
local etiqueta = {}
function S.vigiar(src, tag, roda)
    CreateThread(function()
        while roda() do
            Wait(200)
            if roda() and S.impedido(src) then
                soltura = soltura + 1
                etiqueta[src] = soltura
                W:ReleaseTag(tag)
                return
            end
        end
    end)
end
local function vigiado(src, fn)
    local por = S.impedido(src)
    if por then notify(src, por, 'error') return false, 'cancelled' end
    local tag = ('d11_drogas:%d:%d'):format(src, etiqueta[src] or 0)
    local roda = true
    S.vigiar(src, tag, function() return roda end)
    local certo, ok, why = pcall(fn, tag)
    roda = false
    if not certo then error(ok, 0) end
    if S.impedido(src) then return false, 'cancelled' end   -- foi algemado no ultimo instante
    return ok, why
end
function S.barra(src, o) return vigiado(src, function(tag) o.tag = tag return W:Progress(src, o) end) end
function S.teste(src, nivel) return vigiado(src, function(tag) return W:SkillCheck(src, nivel, { tag = tag }) end) end

local function perto(src, c, r)
    local p = posDe(src)
    return p and GetPlayerRoutingBucket(src) == 0 and #(p - c) <= (r or 3.0)
end
S.perto = perto

local function corDe(cepa) return (C.Cepas[cepa] or C.Cepas.og_kush).cor end

-- ------------------------------------------------------------------ banco
local function criarTabelas()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_plantas` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `char_id` INT NULL,
        `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL,
        `dados` LONGTEXT NOT NULL, `criado` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_varais` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `char_id` INT NULL,
        `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL, `h` DOUBLE NOT NULL DEFAULT 0,
        `coberto` TINYINT NOT NULL DEFAULT 0, `desum` TINYINT NOT NULL DEFAULT 0,
        `ganchos` LONGTEXT NOT NULL, `criado` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_equip` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `char_id` INT NULL, `tipo` VARCHAR(32) NOT NULL,
        `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL, `h` DOUBLE NOT NULL DEFAULT 0,
        `ligado` TINYINT NOT NULL DEFAULT 1, `litros` DOUBLE NOT NULL DEFAULT 0,
        `criado` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]])
    MySQL.query.await('ALTER TABLE `d11_drogas_equip` MODIFY COLUMN `tipo` VARCHAR(32) NOT NULL')   -- era 16: bandeja_psicodelica tem 19
    -- colunas que vieram depois. MySQL 8 nao aceita ADD COLUMN IF NOT EXISTS (so o MariaDB): olha as que ja existem e cria as que faltam
    local tem = {}
    for _, r in ipairs(MySQL.query.await("SELECT `COLUMN_NAME` AS `coluna` FROM `information_schema`.`COLUMNS` WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = 'd11_drogas_equip'") or {}) do
        if r.coluna then tem[tostring(r.coluna):lower()] = true end
    end
    for _, c in ipairs({
        { 'coberto', 'TINYINT NOT NULL DEFAULT 0' },
        { 'tanque', 'INT NULL' },
        { 'irrigador', 'TINYINT NOT NULL DEFAULT 0' },
        { 'fechada', 'TINYINT NOT NULL DEFAULT 0' },
        { 'giro', 'SMALLINT NULL' },
        { 'inclina', 'SMALLINT NULL' },
        { 'estufa', 'INT NULL' },   -- vaso dentro de estufa (spec §23.1)
        { 'vaga', 'TINYINT NULL' },
        { 'bandeja', 'TEXT NULL' },   -- buds no separador (spec §23.11)
        { 'lab', 'TEXT NULL' },   -- calda assentando na forma do lab (SPEC-DROGAS-NIVEL2-LAB §5.5)
        { 'forma', 'VARCHAR(800) NULL' },   -- como a mangueira congelou (spec §17)
        { 'cog', 'MEDIUMTEXT NULL' },   -- cogumelos: o que esta nas vagas da prateleira (SPEC-DROGAS-COGUMELOS §8)
    }) do
        if not tem[c[1]] then MySQL.query.await(('ALTER TABLE `d11_drogas_equip` ADD COLUMN `%s` %s'):format(c[1], c[2])) end
    end
end

-- para onde a cabeca da lampada olha; sem mira salva = a de fabrica
local function miraDe(tipo, g, i)
    local X = C.Equip[tipo]
    return X.mira and { g = tonumber(g) or X.mira.g, i = math.min(X.maxInclina, tonumber(i) or X.mira.i) } or nil
end

local function carregar()
    -- droga desligada (C.Drogas): o que e dela fica no banco, sem carregar
    for _, r in ipairs(C.Drogas.weed and MySQL.query.await('SELECT * FROM `d11_drogas_plantas`') or {}) do
        local ok, p = pcall(json.decode, r.dados)
        if ok and type(p) == 'table' then
            plantas[r.id] = { id = r.id, char = r.char_id, coords = vector3(r.x, r.y, r.z), p = p }
        end
    end
    for _, r in ipairs(C.Drogas.weed and MySQL.query.await('SELECT * FROM `d11_drogas_varais`') or {}) do
        local ok, g = pcall(json.decode, r.ganchos)
        varais[r.id] = { id = r.id, char = r.char_id, coords = vector3(r.x, r.y, r.z), h = r.h,
            coberto = r.coberto == 1, desum = r.desum == 1, g = (ok and type(g) == 'table') and g or {} }
    end
    MySQL.update.await("UPDATE `d11_drogas_equip` SET `tipo` = 'bandeja_preta' WHERE `tipo` = 'mesa'")   -- mesa de enrolar colocada (0.26) vira bandeja
    MySQL.update.await("DELETE FROM `d11_drogas_equip` WHERE `tipo` = 'lab_gotas'")   -- suporte com bureta eliminado (0.42)
    MySQL.update.await("DELETE FROM `d11_drogas_equip` WHERE `tipo` = 'cog_caixa'")   -- caixa de cultivo eliminada (0.60): a prateleira de canteiros ficou no lugar
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `d11_drogas_equip`') or {}) do
        if type(C.Equip[r.tipo]) == 'table' and C.Itens[C.Equip[r.tipo].item] then
            local okB, bandeja = pcall(json.decode, r.bandeja or '[]')
            local okL, lab = pcall(json.decode, r.lab or 'null')
            local okC, cog = pcall(json.decode, r.cog or 'null')
            equips[r.id] = { id = r.id, char = r.char_id, tipo = r.tipo, coords = vector3(r.x, r.y, r.z), h = r.h,
                ligado = r.ligado == 1 or r.ligado == true, litros = (tonumber(r.litros) or 0) + 0.0,
                coberto = r.coberto == 1 or r.coberto == true, tanque = tonumber(r.tanque),
                irr = r.irrigador == 1 or r.irrigador == true, fechada = r.fechada == 1 or r.fechada == true,
                mira = miraDe(r.tipo, r.giro, r.inclina), estufa = tonumber(r.estufa), vaga = tonumber(r.vaga), forma = r.forma,
                bandeja = r.tipo == 'separador' and (okB and type(bandeja) == 'table' and bandeja or {}) or nil,
                lab = C.Equip[r.tipo].lab and okL and type(lab) == 'table' and lab or nil,
                cog = C.Equip[r.tipo].cog and okC and type(cog) == 'table' and cog or nil }
        end
    end
end

local function gravar(k)
    local tipo, id = k:sub(1, 1), tonumber(k:sub(2))
    if tipo == 'p' and plantas[id] then
        MySQL.update.await('UPDATE `d11_drogas_plantas` SET `dados` = ? WHERE `id` = ?', { json.encode(plantas[id].p), id })
    elseif tipo == 'v' and varais[id] then
        local v = varais[id]
        MySQL.update.await('UPDATE `d11_drogas_varais` SET `ganchos` = ?, `desum` = ? WHERE `id` = ?',
            { json.encode(v.g), v.desum and 1 or 0, id })
    elseif tipo == 'e' and equips[id] then
        local e = equips[id]
        MySQL.update.await('UPDATE `d11_drogas_equip` SET `ligado` = ?, `litros` = ?, `tanque` = NULLIF(?, 0), `irrigador` = ?, `fechada` = ?, `giro` = ?, `inclina` = ?, `forma` = NULLIF(?, \'\'), `bandeja` = NULLIF(?, \'\'), `lab` = NULLIF(?, \'\'), `cog` = NULLIF(?, \'\') WHERE `id` = ?',
            { e.ligado and 1 or 0, e.litros, e.tanque or 0, e.irr and 1 or 0, e.fechada and 1 or 0, e.mira and e.mira.g or 0, e.mira and e.mira.i or 0, e.forma or '',
                e.bandeja and #e.bandeja > 0 and json.encode(e.bandeja) or '', type(e.lab) == 'table' and json.encode(e.lab) or '',
                C.Equip[e.tipo].cog and type(e.cog) == 'table' and json.encode(e.cog) or '', id })
    end
end
local function salvar()
    local fila, falhou = sujos, nil   -- o que mudar durante a gravacao fica para a proxima
    sujos = {}
    for k in pairs(fila) do
        local ok, err = pcall(gravar, k)
        if not ok then sujos[k], falhou = true, err end   -- o banco falhou: tenta de novo no proximo minuto
    end
    if falhou then error(falhou, 0) end
end

-- ------------------------------------------------------------------ o que os clientes desenham
local function ganchoArray(v)   -- cor do galho; '_seco' quando secou
    local t, ts, agora = {}, L.tempoVaral(v.coberto and 'casa' or 'rua', v.desum or v.seco), os.time()
    for i = 1, C.Varal.ganchos do
        local g = v.g[tostring(i)]
        t[i] = g and corDe(g.cepa) .. (agora - g.em >= ts and '_seco' or '') or false
    end
    return t
end

-- ------------------------------------------------------------------ lampada UV e irrigacao (spec §15)
local function noAlcance(a, b, raio, altura)
    local d = a - b
    return d.x * d.x + d.y * d.y <= raio * raio and math.abs(d.z) <= altura
end

-- reservatorio ligado pela mangueira neste equipamento (aspersor ou estufa)
local function tanqueDe(e) return e.tanque and equips[e.tanque] or nil end

-- Quem pode ser ligado na irrigacao: 'p<id>' (vaso fora de estufa) e 'e<id>' (estufa, aspersor). Devolve o dono da ligacao
-- (a tabela que guarda o campo), o nome do campo, as coordenadas e o tipo.
local function alvoMang(k)
    local id = tonumber(k:sub(2))
    if k:sub(1, 1) == 'p' then
        local r = plantas[id]
        if r and r.p.terreno == 'vaso' and not r.p.estufa then return r.p, 'mang', r.coords, 'vaso' end
    else
        local e = equips[id]
        if e and C.Equip[e.tipo].estufa then return e, 'tanque', e.coords, 'estufa', e end
        if e and e.tipo == 'aspersor' then return e, 'tanque', e.coords, 'aspersor', e end
        if e and e.tipo == 'vaso' and not e.estufa then return e, 'tanque', e.coords, 'vaso', e end   -- na estufa quem recebe e ela
    end
end
local function ligados(tq)   -- chaves ligadas neste reservatorio
    local t = {}
    for id, r in pairs(plantas) do if r.p.mang == tq then t[#t + 1] = 'p' .. id end end
    for id, e in pairs(equips) do if e.tanque == tq then t[#t + 1] = 'e' .. id end end
    return t
end
-- quanto do reservatorio esta ocupado, e se ainda cabe mais este alvo
local function pesoDe(k)
    local _, _, _, tipo, e = alvoMang(k)
    return C.Equip.tanque.pesa[e and e.tipo or tipo] or 0
end
local function cargaDe(tq)
    local n = 0
    for _, k in ipairs(ligados(tq)) do n = n + pesoDe(k) end
    return n
end
local function cabeNo(tq, k) return cargaDe(tq) + pesoDe(k) <= C.Equip.tanque.carga end
local CHEIO = _T('O reservatório não aguenta mais essa ligação (até 12 vasos, 8 estufas pequenas ou 2 grandes).')

local function semIrrigador(e) return C.Equip[e.tipo].irrigador ~= nil and not e.irr end   -- estufa grande sem a torrinha

-- a mangueira sai da rosca do lado do alvo: +1 ou -1 no eixo y do tambor
local function ladoTanque(tq, c)
    local x, y = L.girar(0.0, 1.0, tq.h)
    return x * (c.x - tq.coords.x) + y * (c.y - tq.coords.y) >= 0 and 1 or -1
end

local function alcanca(e, c)   -- equipamento de area (lampada, aspersor, desumidificador) pega o ponto c?
    local X = C.Equip[e.tipo]
    local o = e.coords
    if e.mira and X.eixo then   -- lampada: a area e onde o feixe cai (o ventilador dos cogumelos tambem tem mira, mas nao e de area)
        local dx, dy = L.feixe(X, e.h, e.mira)
        o = vector3(o.x + dx, o.y + dy, o.z)
    end
    return X.raio ~= nil and noAlcance(o, c, X.raio, X.altura)
end

-- O que cada planta recebe agora: p.uv (luz da estufa dela ou lampada ligada perto), p.desum (ar seco) e r.tanque
-- (aspersor ligado perto -> reservatorio).
local function ambiente(r)
    local uv, desum, tanque = false, false, r.p.mang
    if r.p.vaso and equips[r.p.vaso] then tanque = equips[r.p.vaso].tanque or tanque end
    if r.p.estufa and equips[r.p.estufa] then tanque = equips[r.p.estufa].tanque end
    for _, e in pairs(equips) do
        if e.ligado then
            if C.Equip[e.tipo].estufa then uv = uv or r.p.estufa == e.id
            elseif e.tipo ~= 'tanque' and alcanca(e, r.coords) then
                if e.tipo == 'lampada' then uv = uv or not r.p.estufa   -- a lona nao deixa passar
                elseif e.tipo == 'desum' then desum = true
                elseif not tanque then local t = tanqueDe(e); tanque = t and t.id or nil end
            end
        end
    end
    r.p.uv, r.p.desum, r.tanque = uv or nil, desum or nil, tanque
end

-- Varal coberto com desumidificador ligado perto seca mais rapido (v.desum = o de antes da 0.5, instalado no varal).
local function ambienteVaral(v)
    v.seco = false
    if not v.coberto then return end
    for _, e in pairs(equips) do
        if e.tipo == 'desum' and e.ligado and alcanca(e, v.coords) then v.seco = true return end
    end
end
local function tempoDe(v) return L.tempoVaral(v.coberto and 'casa' or 'rua', v.desum or v.seco) end

local function naVaga(e, i)   -- planta ou vaso que ocupa a vaga i da estufa
    for _, r in pairs(plantas) do if r.p.estufa == e.id and r.p.vaga == i then return r end end
    for _, o in pairs(equips) do if o.tipo == 'vaso' and o.estufa == e.id and o.vaga == i then return o end end
end
local function plantaNoVaso(e)   -- planta que esta neste vaso (spec §23.1)
    for _, r in pairs(plantas) do if r.p.vaso == e.id then return r end end
end
local function vasosVazios(e)   -- vasos vazios dentro desta estufa
    local t = {}
    for _, o in pairs(equips) do if o.tipo == 'vaso' and o.estufa == e.id and not plantaNoVaso(o) then t[#t + 1] = o end end
    return t
end
S.plantaNoVaso = plantaNoVaso
local function vagasLivres(e)
    local n = 0
    for i in ipairs(C.Equip[e.tipo].vagas) do if not naVaga(e, i) then n = n + 1 end end
    return n
end

local function equipAtivo(e)
    if not e.ligado then return false end
    if e.tipo ~= 'aspersor' then return true end
    local t = tanqueDe(e)
    return t ~= nil and t.litros >= C.Irriga.litros
end

local function descidas(tq)   -- roscas em uso: 1 = +y, 2 = -y, 3 = as duas
    local n = 0
    for _, k in ipairs(ligados(tq.id)) do
        local _, _, c = alvoMang(k)
        n = n | (ladoTanque(tq, c) == 1 and 1 or 2)
    end
    if tq.ab then n = n | (tq.ab.lado == 1 and 1 or 2) end   -- mangueira de abastecimento (server/agua.lua)
    return n > 0 and n or nil
end
local function ladoTenda(e, tq)   -- respiro por onde a mangueira entra: +1 direita, -1 esquerda
    local _, _, _, lado = L.pontaAlvo('estufa', C.Equip[e.tipo], e.h, tq.coords.x - e.coords.x, tq.coords.y - e.coords.y)
    return lado
end

local function saidaTanque(tq, c)   -- ponta da peca rigida, no pe do tambor, do lado de c
    local S1, lado = C.Equip.tanque.saida, ladoTanque(tq, c)
    local rx, ry = L.girar(0.0, S1.y * lado, tq.h)
    return vector3(tq.coords.x + rx, tq.coords.y + ry, tq.coords.z + S1.z), lado
end
S.saidaTanque = saidaTanque

local function pontas(k, tq)   -- onde a mangueira encosta no alvo e no reservatorio
    local _, _, c, tipo, e = alvoMang(k)
    local x, y, z = L.pontaAlvo(tipo, e and C.Equip[e.tipo], e and e.h, tq.coords.x - c.x, tq.coords.y - c.y)
    local a = vector3(c.x + x, c.y + y, c.z + z)
    return a, (saidaTanque(tq, c))
end

-- O mundo (equipamentos, plantas, varais) vai em pedacos de ate LOTE entradas: { e|p|v = { [id] = dados | false (sumiu) } }.
-- Para todos so o que mudou; quem entra pede e recebe tudo, com limpa = true no primeiro pedaco. Antes era uma lista inteira em
-- GlobalState, que passava dos 1000 bytes do jogo e ia de novo para todos a cada mudanca.
local LOTE = 60
local function mandarMundo(alvo, tudo, limpa)   -- tudo = { { tipo, id, dados }, ... }
    for i = 1, math.max(limpa and 1 or 0, #tudo), LOTE do
        local m = {}
        for j = i, math.min(#tudo, i + LOTE - 1) do
            local x = tudo[j]
            m[x[1]] = m[x[1]] or {}
            m[x[1]][x[2]] = x[3]
        end
        TriggerClientEvent('d11_drogas:mundo', alvo, m, limpa and i == 1)
    end
end
local function mudou(tipo, agora, tudo)
    local antes = publicado[tipo]
    for id, d in pairs(agora) do
        local s = json.encode(d)
        if not antes[id] or antes[id].s ~= s then antes[id] = { d = d, s = s } tudo[#tudo + 1] = { tipo, id, d } end
    end
    for id in pairs(antes) do if agora[id] == nil then antes[id] = nil tudo[#tudo + 1] = { tipo, id, false } end end
end
local pediuMundo = {}
RegisterNetEvent('d11_drogas:mundo', function()   -- so leitura do que todos ja veem
    local src, t = source, GetGameTimer()
    if pediuMundo[src] and t - pediuMundo[src] < 2000 then return end
    pediuMundo[src] = t
    local tudo = {}
    for tipo, l in pairs(publicado) do for id, x in pairs(l) do tudo[#tudo + 1] = { tipo, id, x.d } end end
    mandarMundo(src, tudo, true)
end)
AddEventHandler('playerDropped', function() pediuMundo[source] = nil end)

local function publicar()
    local pp, vv, ee = {}, {}, {}
    for id, e in pairs(equips) do
        ee[tostring(id)] = { t = e.tipo, x = e.coords.x, y = e.coords.y, z = e.coords.z, h = e.h, a = equipAtivo(e), l = e.ligado,
            q = e.tanque ~= nil or nil, i = e.irr or nil, f = e.fechada or nil, r = e.tipo == 'tanque' and descidas(e) or nil,
            aq = e.ab and S.abVista(e) or nil,
            w = e.irr and e.tanque and equips[e.tanque] and equips[e.tanque].litros >= C.Irriga.litros or nil,
            g = e.irr and e.tanque and equips[e.tanque] and ladoTenda(e, equips[e.tanque]) or nil,
            v = C.Equip[e.tipo].estufa and vagasLivres(e) or nil, m = e.mira,
            o = e.tipo == 'vaso' and plantaNoVaso(e) ~= nil or nil, vz = C.Equip[e.tipo].estufa and #vasosVazios(e) or nil, e = e.estufa,
            b = e.bandeja and #e.bandeja > 0 and L.bandejaCores(e.bandeja, C.Equip.separador.cabe, 18) or nil,
            k = C.Equip[e.tipo].lab and S.labVista(e) or nil,
            c = C.Equip[e.tipo].cog and S.cogVista and S.cogVista(e) or nil }
    end
    for id, r in pairs(plantas) do
        local i, sc, macho = L.visual(r.p)
        local dt, dn = L.doente(r.p, r.p.atual)
        if r.ver and r.ver.ate > os.time() and not r.p.morta then dt, dn = r.ver.t, r.ver.n end   -- /drogasver (teste)
        pp[tostring(id)] = { x = r.coords.x, y = r.coords.y, z = r.coords.z, h = r.p.h or 0.0, c = corDe(r.p.cepa),
            v = r.p.terreno == 'vaso', i = i, s = math.floor(sc * 50 + 0.5) / 50, a = L.covaNivel(r.p),
            m = r.p.morta and true or false, o = macho or nil, e = r.p.estufa and true or nil, q = (r.p.mang ~= nil or (r.p.vaso and equips[r.p.vaso] and equips[r.p.vaso].tanque ~= nil)) or nil, vs = r.p.vaso,
            k = not r.p.morta and L.cortes(r.p, r.colheita and r.colheita.v) or nil,
            w = dt, n = dn, b = (r.p.praga ~= nil or dt == 'praga') and not r.p.morta or nil }
    end
    for id, v in pairs(varais) do
        vv[tostring(id)] = { x = v.coords.x, y = v.coords.y, z = v.coords.z, h = v.h, g = ganchoArray(v) }
    end
    local tudo = {}
    mudou('e', ee, tudo) mudou('p', pp, tudo) mudou('v', vv, tudo)
    mandarMundo(-1, tudo)
end
S.publicar = publicar
function S.sujar(e) sujos['e' .. e.id] = true end
function S.salvar() return pcall(salvar) end   -- server/cog.lua grava logo depois de mexer na prateleira
function S.equipsTodos() return equips end   -- server/lab_ar.lua (exaustor perto da chapa)

--- Teste: a planta mais perto mostra o problema por 1 min, sem mudar nada nela.
function S.verDoente(src, tipo, nivel)
    local pos, best, bd = GetEntityCoords(GetPlayerPed(src)), nil, 10.0
    for _, r in pairs(plantas) do
        local d = #(pos - r.coords)
        if d < bd then best, bd = r, d end
    end
    if not best then return false end
    best.ver = { t = tipo, n = nivel, ate = os.time() + 60 }
    publicar()
    return true
end

-- ------------------------------------------------------------------ plantas
local function atualizar(r)
    local t, tq = agora(), r.tanque and equips[r.tanque]
    if not tq then
        local antes = r.p.atual
        r.p.enche = nil
        L.simular(r.p, t, rng)
        if r.p.atual ~= antes then sujos['p' .. r.id] = true end
        return r
    end
    if r.p.morta or r.p.atual >= t then return r end
    local ps = {}   -- quem divide o mesmo reservatorio anda junto
    for id, o in pairs(plantas) do
        if o.tanque == r.tanque then ps[#ps + 1] = o.p; sujos['p' .. id] = true end
    end
    L.simularGrupo(ps, tq, t, rng)
    sujos['e' .. tq.id] = true
    return r
end

-- Qualquer mudanca nos equipamentos: as plantas andam ate agora com o que tinham, muda, e recalcula o ambiente delas.
local function mudarEquip(fn)
    for _, r in pairs(plantas) do atualizar(r) end
    fn()
    for id, r in pairs(plantas) do
        ambiente(r)
        sujos['p' .. id] = true
    end
    for id, v in pairs(varais) do
        local velho = tempoDe(v)
        ambienteVaral(v)
        local novo = tempoDe(v)
        if novo ~= velho then
            for _, g in pairs(v.g) do L.trocarTempo(g, agora(), velho, novo) end
            sujos['v' .. id] = true
        end
    end
    publicar()
end

S.mudarEquip = mudarEquip

-- ------------------------------------------------------------------ mangueiras (whip_rope, spec §17)
-- Uma ligacao = quem recebe guarda o id do reservatorio (planta.mang ou equip.tanque, no banco). A corda e so o desenho:
-- sem whip_rope tudo continua funcionando. Conectou, e a mesma corda: assenta com a fisica e congela (freeze, patch nosso).
local cordas, mao = {}, {}   -- cordas[k] = id da corda ligada; mao[src] = a que o jogador esta levando
local vigiando = false

local function corda(nome, ...)
    if GetResourceState('whip_rope') ~= 'started' then return nil end
    local a = table.pack(...)
    local ok, r, why = pcall(function() local R = exports.whip_rope return R[nome](R, table.unpack(a, 1, a.n)) end)
    if not ok or r == false then
        if nome == 'CreateRope' then print('[d11_drogas] mangueira: ' .. tostring(ok and why or r)) end
        return nil
    end
    return r
end

S.corda = corda

local function novaCorda(a, ponta, comp, src, forma, elo)
    local M = C.Equip.mangueira
    return corda('CreateRope', { kind = 'd11_drogas', player = src, locked = true, freeze = true, shape = forma, prompts = false, hang = false,
        origin = { type = 'fixed', pos = a }, tail = ponta, length = comp, link = elo or 0.3,
        collide = { spacing = 2, vehicles = false, props = false },
        look = GetResourceState('whip_fuel') == 'started'
            and { model = joaat(M.look.model), modelNoShadow = joaat(M.look.modelNoShadow), thickness = M.look.thickness } or nil })
end

S.novaCorda = novaCorda
function S.levaMang(src) return mao[src] ~= nil end

local function tirarCorda(k)
    if cordas[k] then corda('RemoveRope', cordas[k]) end
    cordas[k] = nil
    local dono = alvoMang(k)
    if dono and dono.forma then dono.forma, sujos[k] = nil, true end
end

-- sobra de proposito: e o que faz ela serpentear e embolar no chao
local function comprimento(a, b) return math.min(C.Equip.mangueira.naMao, #(a - b) * 1.25 + 0.8) end

-- faz as ligacoes que estao sem corda (resource ou whip_rope reiniciou, /clearropes)
local function refazerCordas()
    if GetResourceState('whip_rope') ~= 'started' then return end
    for id, tq in pairs(equips) do
        if tq.tipo == 'tanque' then
            for _, k in ipairs(ligados(id)) do
                if not cordas[k] or not corda('GetRope', cordas[k]) then
                    local a, b = pontas(k, tq)
                    cordas[k] = novaCorda(a, { type = 'fixed', pos = b }, comprimento(a, b), nil, (alvoMang(k)).forma)   -- ja congelou antes: nasce congelada igual
                end
            end
        end
    end
    if S.abRefaz then S.abRefaz() end   -- as de abastecimento (server/agua.lua carrega depois)
end

-- A corda que estava na mao vira a definitiva, do jeito que caiu: prende a ponta na tampa e recolhe o excesso.
local function prenderCorda(m, tq)
    if not m.corda then return end
    local a, b = pontas(m.k, tq)
    if corda('SetRopeEnd', m.corda, 'origin', { type = 'fixed', pos = a }) and corda('SetRopeEnd', m.corda, 'tail', { type = 'fixed', pos = b }) then
        corda('SetRopeLength', m.corda, comprimento(a, b), 1.5)
        cordas[m.k] = m.corda
    else corda('RemoveRope', m.corda) end
end

local function largar(src, msg)   -- a que esta na mao volta para o lugar
    local m = mao[src]
    if not m then return end
    mao[src] = nil
    if m.corda then corda('RemoveRope', m.corda) end
    TriggerClientEvent('d11_drogas:mangueira', src, false)
    if msg then notify(src, msg, 'info') end
end

local function vigiar()
    if vigiando then return end
    vigiando = true
    CreateThread(function()
        while next(mao) do
            Wait(500)
            for src, m in pairs(mao) do
                local p = posDe(src)
                if not p or S.impedido(src) or GetPlayerRoutingBucket(src) ~= 0 or not alvoMang(m.k) then largar(src)
                elseif #(p - m.a) > C.Equip.mangueira.solta then largar(src, _T('A mangueira não chega até aí e escapou da mão.')) end
            end
        end
        vigiando = false
    end)
end

local function noTanque(c, tq) return noAlcance(c, tq.coords, C.Equip.tanque.raio, C.Equip.tanque.altura) end

local function desligar(k)
    local dono, campo = alvoMang(k)
    if dono then mudarEquip(function() dono[campo] = nil end) sujos[k] = true end
    tirarCorda(k)
end

-- no vaso, na estufa ou no aspersor: desconecta, guarda ou pega a mangueira
local function mangueira(src, k)
    local m = mao[src]
    if m then
        if m.k == k then return largar(src, _T('Mangueira guardada.')) end
        return notify(src, _T('Você já está levando uma mangueira.'), 'error')
    end
    if S.abLeva(src) then return notify(src, _T('Você já está levando uma mangueira.'), 'error') end
    local dono, campo, c = alvoMang(k)
    if not dono then return notify(src, _T('Aqui não dá para ligar a irrigação.'), 'error') end
    if dono[campo] then
        desligar(k)
        return notify(src, _T('Irrigação desconectada.'), 'info')
    end
    local _, _, _, tipoA, eq = alvoMang(k)
    if eq and semIrrigador(eq) then return notify(src, _T('Instale um irrigador na estufa antes.'), 'error') end
    if tipoA == 'vaso' then   -- spec §23.2: so depois da germinacao
        local r = eq and plantaNoVaso(eq) or plantas[tonumber(k:sub(2))]
        if not r or r.p.morta then return notify(src, _T('Plante uma semente no vaso antes.'), 'error') end
        if L.fase(r.p) < 2 then return notify(src, _T('A planta ainda é muito nova: ligue a irrigação quando ela virar muda.'), 'error') end
    end
    local perto1, livre = nil, nil
    for id, tq in pairs(equips) do
        if tq.tipo == 'tanque' and noTanque(c, tq) then
            local d = #(tq.coords - c)
            if not perto1 or d < perto1.d then perto1 = { tq = tq, d = d } end
            if cabeNo(id, k) and (not livre or d < livre.d) then livre = { tq = tq, d = d } end
        end
    end
    if not perto1 then return notify(src, _T('Nenhum reservatório a até %d m.'):format(C.Equip.tanque.raio // 1), 'error') end
    if not livre then return notify(src, CHEIO, 'error') end
    local function ocupada() for _, o in pairs(mao) do if o.k == k then return true end end return false end
    if ocupada() then return notify(src, _T('Outra pessoa já está ligando essa.'), 'error') end
    if not S.barra(src, { label = _T('Conectando a mangueira...'), duration = 1800,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = c, range = 3.5 } }) then return end
    dono, campo = alvoMang(k)
    if not dono or dono[campo] or ocupada() or mao[src] or not equips[livre.tq.id] then return end
    local a = pontas(k, livre.tq)
    mao[src] = { k = k, a = a, corda = novaCorda(a, { type = 'held', heldBy = src }, C.Equip.mangueira.naMao, src) }
    TriggerClientEvent('d11_drogas:mangueira', src, true, k)
    vigiar()
    notify(src, _T('Leve a outra ponta até o reservatório e conecte.'), 'info')
end

-- no reservatorio, com a mangueira na mao
local function conectar(src, tq)
    local m = mao[src]
    if not m then return notify(src, _T('Pegue a mangueira num vaso, estufa ou irrigador.'), 'error') end
    local function pode()
        local dono, campo, c = alvoMang(m.k)
        if mao[src] ~= m or not dono or equips[tq.id] ~= tq or tq.saindo then return false end
        if dono[campo] then return false, _T('Essa já está ligada.') end
        local _, _, _, _, eq = alvoMang(m.k)
        if eq and semIrrigador(eq) then return false, _T('Instale um irrigador na estufa antes.') end
        if not noTanque(c, tq) then return false, _T('Longe demais: este reservatório alcança %d m.'):format(C.Equip.tanque.raio // 1) end
        if not cabeNo(tq.id, m.k) then return false, CHEIO end
        return true, nil, dono, campo
    end
    local sim, why = pode()
    if not sim then return why and notify(src, why, 'error') end
    if not S.barra(src, { label = _T('Conectando no reservatório...'), duration = 1800,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = tq.coords, range = 3.5 } }) then return end
    local dono, campo
    sim, why, dono, campo = pode()
    if not sim then return why and notify(src, why, 'error') end
    mao[src] = nil
    TriggerClientEvent('d11_drogas:mangueira', src, false)
    mudarEquip(function() dono[campo] = tq.id end)
    sujos[m.k] = true
    prenderCorda(m, tq)
    refazerCordas()
    notify(src, tq.litros >= C.Irriga.litros and _T('Irrigação ligada: rega sozinha.') or _T('Irrigação ligada, mas o reservatório está sem água.'),
        tq.litros >= C.Irriga.litros and 'success' or 'warning')
end

-- Apaga do banco. Falhou: guarda o numero e o relogio tenta de novo, senao a planta voltaria no proximo reinicio.
local apagar = {}
local function apagarDoBanco(id)
    local ok, err = pcall(MySQL.update.await, 'DELETE FROM `d11_drogas_plantas` WHERE `id` = ?', { id })
    apagar[id] = not ok or nil
    if not ok then print('[d11_drogas] apagar planta ' .. id .. ': ' .. tostring(err)) end
end
-- tira so a planta: o vaso fica no lugar, vazio, e solta a mangueira (a proxima liga de novo depois da muda)
local function apagarPlanta(id)
    local r = plantas[id]
    local vaso = r and r.p.vaso and equips[r.p.vaso]
    tirarCorda('p' .. id)
    plantas[id], sujos['p' .. id] = nil, nil
    apagarDoBanco(id)
    if vaso and vaso.tanque then desligar('e' .. vaso.id) end
end

function S.podePlantarAqui(c)
    for _, r in pairs(plantas) do
        if #(r.coords - c) < C.Planta.distanciaMin then return false end
    end
    for _, e in pairs(equips) do
        if e.tipo == 'vaso' and #(e.coords - c) < C.Planta.distanciaMin then return false end
    end
    return true
end

--- Vaga livre da estufa e mais perto do ponto c: { x, y, z, h da planta }. nil = cheia ou recolhida.
function S.vagaDe(id, c)
    local e = equips[id]
    if not e or e.saindo then return nil end
    local X, best, bd = C.Equip[e.tipo], nil, nil
    for i, s in ipairs(X.vagas) do
        if not naVaga(e, i) then
            local dx, dy = L.girar(s[1], s[2], e.h)
            local v = vector3(e.coords.x + dx, e.coords.y + dy, e.coords.z + X.piso)
            local d = #(v - c)
            if not bd or d < bd then best, bd = { coords = v, h = e.h, vaga = i, estufa = id, aberto = not e.coberto }, d end
        end
    end
    return best
end

--- Vaso vazio pronto para a semente: { coords, h, luz, vaga } ou nil, motivo (spec §23.1)
function S.vasoParaPlantar(id)
    local e = equips[id]
    if not e or e.tipo ~= 'vaso' or e.saindo then return nil, _T('O vaso não existe mais.') end
    if plantaNoVaso(e) then return nil, _T('Esse vaso já tem planta.') end
    local est = e.estufa and equips[e.estufa]
    if e.estufa and not est then return nil, _T('A estufa desse vaso não existe mais.') end
    local vaga = est and { estufa = est.id, vaga = e.vaga, aberto = not est.coberto } or nil
    return { coords = e.coords, h = e.h, luz = (est or e.coberto) and 'sombra' or 'sol', vaga = vaga }
end

--- Estufa em cima do ponto c (mirou o chao dela, a lona ou o teto) -> id
function S.estufaEm(c)
    for id, e in pairs(equips) do
        local X = C.Equip[e.tipo]
        local d = c - e.coords
        if X.estufa and L.dentroEstufa(X, e.h, d.x, d.y, d.z, 0.15) then return id end
    end
end

--- Cabe uma estufa aqui? Nao pode cair em cima de planta nem de outra estufa.
function S.cabeEstufa(tipo, c, h)
    local X = C.Equip[tipo]
    for _, r in pairs(plantas) do
        local d = r.coords - c
        if L.dentroEstufa(X, h, d.x, d.y, d.z, 0.25) then return false, _T('Tem planta no lugar da estufa.') end
    end
    local function invade(A, ca, ha, B, cb, hb)   -- pontos de A (grade de 5 x 5 no piso) dentro de B
        for i = -2, 2 do for j = -2, 2 do
            local x, y = L.girar(A.larg * i / 4, A.prof * j / 4, ha)
            if L.dentroEstufa(B, hb, ca.x + x - cb.x, ca.y + y - cb.y, ca.z - cb.z, -0.02) then return true end
        end end
        return false
    end
    for _, e in pairs(equips) do
        local Y = C.Equip[e.tipo]
        if Y.estufa and (invade(X, c, h, Y, e.coords, e.h) or invade(Y, e.coords, e.h, X, c, h)) then return false, _T('Já tem outra estufa aí.') end
    end
    return true
end

function S.criarPlanta(src, semente, c, h, terreno, luz, vaga, vaso, adubada)
    local p = L.novaPlanta(semente, terreno, luz, agora())
    p.h, p.vaso, p.adubada = h, vaso, adubada or nil
    if vaga then p.estufa, p.vaga, p.aberto = vaga.estufa, vaga.vaga, vaga.aberto or nil end
    local id = MySQL.insert.await('INSERT INTO `d11_drogas_plantas` (`char_id`, `x`, `y`, `z`, `dados`) VALUES (?, ?, ?, ?, ?)',
        { W:GetCharId(src), c.x, c.y, c.z, json.encode(p) })
    if not id then return false end
    plantas[id] = { id = id, char = W:GetCharId(src), coords = c, p = p }
    ambiente(plantas[id])
    sujos['p' .. id] = true
    publicar()
    return id
end

-- estufa com a frente fechada e o jogador do lado de fora: nao alcanca o que esta dentro (o cliente tambem esconde o prompt)
function S.foraDaEstufa(src, e)
    if not e or not e.fechada then return false end
    local d = posDe(src) - e.coords
    return not L.dentroEstufa(C.Equip[e.tipo], e.h, d.x, d.y, d.z - 1.0, 0.15)   -- a posicao do jogador e a do quadril
end

local function plantaPerto(src, id)
    local r = plantas[id]
    if not r then return nil, _T('A planta não existe mais.') end
    local por = S.impedido(src)
    if por then return nil, por end
    if not perto(src, r.coords, C.Planta.alcance + 1.0) then return nil, _T('Chegue mais perto da planta.') end
    if r.p.estufa and S.foraDaEstufa(src, equips[r.p.estufa]) then return nil, _T('A estufa está fechada.') end
    return atualizar(r)
end

-- letras da genetica no cartao: so depois da pre-floracao (spec §23.6)
local function cartaoGen(p)
    if p.prog < L.faseInicio('prefloracao') then return false end
    local t, e = {}, L.efeitoGen(p.gen)
    for k, v in pairs(e) do t[k] = k == 'q' and v or math.floor(v * 100 + 0.5) end
    return { letras = p.gen or '', soma = t }
end

local function cartaoPlanta(src, r)
    local p, t = r.p, agora()
    local estado, tipo = L.estadoPlanta(p, t)
    local fi, f = L.fase(p)
    local ponto, pn = L.ponto(p, t)
    local q = L.pronta(p) and L.qualidadeColheita(p, t) or math.max(0, L.qualidade(p) - (p.penal or 0) + (p.desf or 0) - (p.pol and C.Planta.polQ or 0))
    return {
        tipo = 'planta', id = r.id, cepa = (C.Cepas[p.cepa] or C.Cepas.og_kush).label, gen = cartaoGen(p),
        polinizavel = L.polinizavel(p) and not r.colheita and W:HasItem(src, 'd11_drogas_polen', 1) == true,
        estagio = fi, fase = f.id, faseNome = f.nome, prog = math.floor(p.prog * 100),
        falta = p.prog >= 1 and 0 or L.faltaCrescer(p),
        agua = math.floor(p.agua), adubo = math.floor(p.adubo), estado = estado, estadoNome = L.NOMES[estado],
        sinal = tipo or false, q = q, qNome = L.faixa(q),
        terreno = p.terreno, solo = L.solo(p).nota, adubada = p.adubada == true, luz = p.luz == 'sombra' and (p.uv and 'lampada' or 'escuro') or p.luz,
        parada = p.prog < 1 and not L.temLuz(p), estufa = p.estufa ~= nil, ar = p.luz == 'sombra' and (p.desum and 'seco' or (not p.aberto and 'umido')) or false, irrigada = r.tanque ~= nil and equips[r.tanque] ~= nil and equips[r.tanque].litros >= C.Irriga.litros, praga = p.praga and true or false, pronta = L.pronta(p),
        agua2 = r.tanque ~= nil and equips[r.tanque] ~= nil and (equips[r.tanque].litros >= C.Irriga.litros and 'ok' or 'vazio') or false,
        sexo = L.sexoVisivel(p) and (p.sexo or 'F') or '?', fem = p.fem == true, pol = p.pol and true or false,
        polen = L.temPolen(p), podavel = L.podavel(p), poda = p.poda,
        topavel = L.topavel(p), topo = p.topo == true, desfolhavel = L.desfolhavel(p), desf = p.desf or false, queimou = p.queimou and true or false,
        ponto = ponto, pontoN = pn, crescendo = p.prog < 1,
        minha = r.char ~= nil and r.char == W:GetCharId(src),
        -- spec §14.1: cor da cepa, faixa ideal, quando acaba
        cor = corDe(p.cepa), cepaId = p.cepa, aduboServe = L.aduboServe(p), encharca = C.Planta.encharcaAcima,
        aguaFim = math.floor(p.agua / 100 * C.Tempo.aguaAcaba / L.jeito(p.cepa, p.gen).agua), aduboFim = math.floor(p.adubo / 100 * C.Tempo.aduboAcaba),
        faseProg = math.floor(((p.prog - (fi > 1 and C.Fases[fi - 1].ate or 0)) / (C.Fases[fi].ate - (fi > 1 and C.Fases[fi - 1].ate or 0))) * 100),
        galhosFaltam = r.colheita and r.colheita.n or false,
    }
end

local acoesPlanta = {}
function acoesPlanta.mangueira(src, r) mangueira(src, 'p' .. r.id) end

-- rapido = veio do modo inspecionar (spec §14.3): o "segurar" na tela ja foi o tempo, sem barra de progresso.
-- Regar: a agua chega em goles enquanto o jogador segura o clique (evento d11_drogas:regar); para onde ele soltar.
local function regar(src, r, pct)
    if r.p.morta then return end
    local tem, n = S.aguaTem(src)
    if n == 0 then return notify(src, _T('Você precisa de um regador.'), 'error') end
    if tem <= 0 then return notify(src, _T('Regador vazio. Encha numa torneira, hidrante, rio ou mar.'), 'error') end
    pct = math.min(pct, math.ceil(100.0 - r.p.agua))   -- so gasta o que a terra recebe (spec §25)
    if pct <= 0 then return end
    pct = S.aguaTirar(src, pct / C.Agua.porLitro) * C.Agua.porLitro
    if pct <= 0 then return end
    if L.regar(r.p, agora(), pct) then notify(src, _T('Água demais: a terra encharcou e a planta vai amarelar. Pare de regar.'), 'warning') end
    sujos['p' .. r.id] = true
end

function acoesPlanta.adubar(src, r, rapido)
    if not W:HasItem(src, 'd11_drogas_adubo', 1) then return notify(src, _T('Você precisa de fertilizante.'), 'error') end
    local ok = rapido or S.barra(src, { label = _T('Fertilizando...'), duration = 3500, anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 },
        near = { coords = r.coords, range = 3.0 } })
    if not ok or not plantas[r.id] then return end
    if not W:RemoveItem(src, 'd11_drogas_adubo', 1, false, _T('adubou planta')) then return end
    local queimou = L.adubar(r.p, agora())
    sujos['p' .. r.id] = true
    if queimou then
        notify(src, _T('Cedo demais: fertilizante na muda queima as pontas das folhas. Fertilize a partir do vegetativo.'), 'warning', 7000)
    else
        notify(src, _T('Planta fertilizada.'), 'success')
    end
end

-- Poda pelo modo inspecionar: o cliente mostra 3 galhos de baixo e 2 de cima; cortou os de baixo = certo.
local function podar(src, r, passou)
    if not L.podavel(r.p) then return notify(src, r.p.poda ~= nil and _T('Essa planta já foi podada.') or _T('Agora não dá para podar: ou ela ainda é pequena, ou já floresceu.'), 'info') end
    if not W:HasItem(src, 'd11_drogas_tesoura', 1) then return notify(src, _T('Você precisa de uma tesoura de poda.'), 'error') end
    L.podar(r.p, passou)
    sujos['p' .. r.id] = true
    notify(src, passou and _T('Poda certa: a planta vai dar mais um galho.') or _T('Cortou errado e machucou a planta (perdeu um pouco de qualidade).'),
        passou and 'success' or 'warning')
end

local function temTesoura(src)
    if W:HasItem(src, 'd11_drogas_tesoura', 1) then return true end
    notify(src, _T('Você precisa de uma tesoura de poda.'), 'error')
    return false
end

local function topar(src, r)
    if not L.topavel(r.p) then return notify(src, r.p.topo and _T('A ponta já foi cortada.') or _T('Agora não dá para cortar a ponta: ou ela ainda é pequena, ou já floresceu.'), 'info') end
    if not temTesoura(src) then return end
    L.topar(r.p)
    notify(src, _T('Ponta cortada: demora um pouco mais, mas dá mais um galho.'), 'success')
end

-- erros = buds cortados junto (0..desfolhaMaxErros)
local function desfolhar(src, r, erros)
    if not L.desfolhavel(r.p) then return notify(src, _T('Só dá para desfolhar uma vez, com a floração avançada.'), 'info') end
    if not temTesoura(src) then return end
    L.desfolhar(r.p, erros)
    if r.colheita then r.colheita.q = L.qualidadeColheita(r.p, agora()) end
    notify(src, erros == 0 and _T('Desfolha limpa: a luz chega nos buds e a nota sobe.') or _T('Você cortou %d bud(s) junto e perdeu nota.'):format(erros),
        erros == 0 and 'success' or 'warning')
end

function acoesPlanta.tratar(src, r, rapido)
    if not r.p.praga then return notify(src, _T('Essa planta não tem praga.'), 'info') end
    if not W:HasItem(src, 'd11_drogas_fungicida', 1) then return notify(src, _T('Você precisa de spray fungicida.'), 'error') end
    local ok = rapido or S.barra(src, { label = _T('Aplicando fungicida...'), duration = 4000,
        anim = { dict = 'anim@amb@business@weed@weed_inspecting_lo_med_hi@', clip = 'weed_spraybottle_crouch_spraying_01_inspector', flag = 1 },
        near = { coords = r.coords, range = 3.0 } })
    if not ok or not plantas[r.id] then return end
    if not W:RemoveItem(src, 'd11_drogas_fungicida', 1, false, _T('tratou planta')) then return end
    L.tratar(r.p)
    -- a praga espalha: trata as vizinhas tambem (3 m), o mesmo spray
    for _, o in pairs(plantas) do
        if o ~= r and o.p.praga and #(o.coords - r.coords) <= 3.0 then L.tratar(atualizar(o).p); sujos['p' .. o.id] = true end
    end
    sujos['p' .. r.id] = true
    notify(src, _T('Praga tratada.'), 'success')
end

-- cor: imagem do item (html/img/items/<item>_<cor>.webp). rende: o que as letras da planta somam nos buds (L.rende).
-- sem/polGen: so em galho pendurado antes da 0.23; as sementes dele caem quando entra no inventario (S.empilhar).
local function metaGalho(p, q)
    local m = { cepa = p.cepa, cepaNome = (C.Cepas[p.cepa] or C.Cepas.og_kush).label, q = q, qNome = L.faixa(q),
        rende = p.rende or L.rende(p.gen), cor = corDe(p.cepa) }
    if p.sem then m.sem, m.gen, m.polGen, m.sementesNome = true, p.gen, p.polGen, _T('Tem sementes') end
    return m
end

function acoesPlanta.colher(src, r)
    if r.p.morta then return notify(src, _T('A planta morreu. Arranque.'), 'error') end
    if r.p.sexo == 'M' then
        if not L.temPolen(r.p) then return notify(src, _T('É macho: não dá buds. O pólen aparece na floração.'), 'info') end
        local ok = S.barra(src, { label = _T('Recolhendo o pólen...'), duration = 4000,
            anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = r.coords, range = 3.0 } })
        if not ok or not plantas[r.id] then return end
        local p = r.p
        apagarPlanta(r.id)
        publicar()
        W:AddItem(src, 'd11_drogas_polen', 1, { cepa = p.cepa, cepaNome = (C.Cepas[p.cepa] or C.Cepas.og_kush).label, gen = p.gen },
            _T('polen do macho'))
        return notify(src, _T('Pólen recolhido e o macho arrancado.'), 'success')
    end
    notify(src, _T('A colheita é galho a galho: inspecione a planta.'), 'info')
end

-- Colheita galho a galho (spec §14.3): ao comecar, o servidor sorteia os galhos e fixa a nota; cada corte tira um
-- pedaco da planta e os itens Galho caem espalhados pelos cortes (L.galhosAte). Saiu no meio: os que faltam ficam na planta (so na memoria; reiniciar o servidor sorteia de novo).
local function comecarColheita(r)
    if not r.colheita then
        r.colheita = { n = L.galhosColheita(r.p, rng), q = L.qualidadeColheita(r.p, agora()) }
        r.colheita.total, r.colheita.cortes = r.colheita.n, 0
        r.colheita.v = L.ramosColheita()
    end
    return r.colheita
end

-- Um corte por vez em cada planta: dar o item pode esperar (bolso cheio poe no chao), e nesse meio tempo outro pedido leria a
-- conta velha e sairia galho a mais. Quem chega junto espera a vez e e conferido de novo; se a entrega falhar, nada mudou.
local cortar
local function tirarGalho(src, r, vaga)
    local ate = r.cortando and GetGameTimer() + 5000
    while r.cortando do
        if GetGameTimer() > ate then return notify(src, _T('Tem outro corte em andamento. Tente de novo.'), 'error') end
        Wait(0)
    end
    if plantas[r.id] ~= r then return end   -- o corte anterior era o ultimo
    r.cortando = true
    local ok, err = pcall(cortar, src, r, vaga)
    r.cortando = nil
    if not ok then error(err, 0) end
end
cortar = function(src, r, vaga)
    if r.p.morta or not L.pronta(r.p) then return notify(src, _T('Ainda não está pronta.'), 'error') end
    local c = comecarColheita(r)
    if (c.v[vaga] or 0) <= 0 then return end   -- outro jogador ja tirou esse
    if L.galhosAte(c.cortes + 1, c.total) <= c.total - c.n then   -- este corte ainda nao fecha um galho
        c.cortes, c.v[vaga] = c.cortes + 1, 0
        return
    end
    local m = metaGalho(r.p, c.q)
    -- polinizada: 1 ou 2 sementes por galho, na hora (spec §23.10). `dadas` evita dar duas vezes se o galho nao couber.
    -- Sem espaco para elas: ficam no galho e caem quando couber (S.empilhar).
    if r.p.pol and (c.dadas or 0) <= c.total - c.n then
        if S.darSementes(src, r.p.cepa, r.p.gen, r.p.polGen, 1) then c.dadas = (c.dadas or 0) + 1
        else m.sem, m.gen, m.polGen, m.sementesNome = true, r.p.gen, r.p.polGen, _T('Tem sementes') end
    end
    if not W:AddItem(src, Drogas.item('galho', r.p.cepa), 1, m, _T('colheu galho')) then
        return notify(src, _T('Sem espaço no inventário.'), 'error')
    end
    if m.sem then c.dadas = (c.dadas or 0) + 1 end
    c.n, c.cortes, c.v[vaga] = c.n - 1, c.cortes + 1, 0
    if c.n <= 0 then   -- os itens acabam sempre no ultimo corte
        apagarPlanta(r.id)
        publicar()
        notify(src, _T('Colheita feita: %d galho(s). Pendure no varal para secar.'):format(c.total), 'success')
    end
end

-- Cruzar com o polen guardado (spec §23.6). Um tipo de polen: usa direto; mais de um: o jogador escolhe na lista.
local escolhaPolen = {}   -- src -> { planta, lista }
AddEventHandler('playerDropped', function() escolhaPolen[source] = nil end)
local function podePolinizar(src, r)
    if r.p.sexo == 'M' then notify(src, _T('É macho.'), 'info') return false end
    if r.p.pol then notify(src, _T('Ela já foi polinizada.'), 'info') return false end
    if r.colheita or not L.polinizavel(r.p) then notify(src, _T('Só dá para polinizar durante a floração, antes de ficar pronta.'), 'info') return false end
    return true
end
local function usarPolen(src, r, m)
    if not podePolinizar(src, r) then return end
    local ok = S.barra(src, { label = _T('Polinizando...'), duration = 4000,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = r.coords, range = 3.0 } })
    if not ok or not plantas[r.id] or not podePolinizar(src, atualizar(r)) then return end
    if not W:RemoveItem(src, 'd11_drogas_polen', 1, { cepa = m.cepa, gen = m.gen }, 'polinizou') then return notify(src, _T('Cadê o pólen?'), 'error') end
    L.polinizarCom(r.p, m.gen, agora())
    sujos['p' .. r.id] = true
    notify(src, _T('Fêmea polinizada: menos buds, mas na colheita caem sementes com a genética dos dois.'), 'success', 7000)
end
function acoesPlanta.polinizar(src, r)
    if not podePolinizar(src, r) then return end
    local lista, op = {}, {}
    for _, f in ipairs(W:FindAllItems(src, 'd11_drogas_polen') or {}) do
        local m = f.metadata or {}
        lista[#lista + 1] = m
        op[#op + 1] = { value = #lista, label = ('%s · %s (%d)'):format((C.Cepas[m.cepa] or C.Cepas.og_kush).label, m.gen or '?', f.amount or 1) }
        if #lista >= 50 then break end
    end
    if #lista == 0 then return notify(src, _T('Você não tem pólen. Ele sai de um macho em floração.'), 'error') end
    if #lista == 1 then return usarPolen(src, r, lista[1]) end
    escolhaPolen[src] = { planta = r.id, lista = lista }
    S.usar(src, S.alvoPlanta(r))   -- escolhendo na lista: a planta e dele
    TriggerClientEvent('d11_drogas:escolherPolen', src, op)
end
local function polenEscolhido(src, i)
    local e = escolhaPolen[src]
    escolhaPolen[src] = nil
    if not e or not e.lista[i] then return end
    local r, why = plantaPerto(src, e.planta)
    if not r then return notify(src, why, 'error') end
    S.comUso(src, S.alvoPlanta(r), function() usarPolen(src, r, e.lista[i]) end)
end

function acoesPlanta.arrancar(src, r)
    local ok = S.barra(src, { label = _T('Arrancando...'), duration = 3000,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = r.coords, range = 3.0 } })
    if not ok or not plantas[r.id] then return end
    local vaso = r.p.terreno == 'vaso' and not r.p.vaso   -- planta antiga sem vaso no mundo: devolve o item
    apagarPlanta(r.id)
    publicar()
    if vaso then W:AddItem(src, 'd11_drogas_vaso', 1, false, _T('arrancou planta')) end
    notify(src, _T('Planta arrancada.'), 'info')
end

-- Polinizacao: macho em floracao poliniza femeas em floracao ate C.Planta.polenRaio (spec §13.4).
local function polinizar()
    local t, machos = agora(), {}
    for _, r in pairs(plantas) do if L.temPolen(r.p) then machos[#machos + 1] = r end end
    if #machos == 0 then return end
    for _, r in pairs(plantas) do
        if r.p.sexo ~= 'M' and not r.p.pol and L.emFloracao(r.p) then
            for _, m in ipairs(machos) do
                if #(m.coords - r.coords) <= C.Planta.polenRaio and L.polinizar(r.p, m.p, t) then
                    sujos['p' .. r.id] = true
                    break
                end
            end
        end
    end
end
S.polinizar = polinizar

-- ------------------------------------------------------------------ um por vez em cada equipamento, varal e planta (D11, 2026-12-26)
-- Quem abre a tela, aponta a lampada, leva a mangueira ou o duto, ou faz qualquer acao e o dono ate acabar; o outro recebe OCUPADO.
-- uso[o] = { s = quem, n = acoes dele em andamento, tela = com a tela aberta }. A tela so vale perto, em pe e com as maos livres.
-- Maquina rodando (prensa, lab...) continua com o `usando` dela. A planta de um vaso e o vaso (S.alvoPlanta): a mangueira dele conta junto.
local uso, telaDe = setmetatable({}, { __mode = 'k' }), {}   -- telaDe[src] = o equipamento da tela que ele abriu
S.OCUPADO = _T('Já tem alguém mexendo aqui. Espere terminar.')
function S.alvoPlanta(r) return r.p.vaso and equips[r.p.vaso] or r end
function S.usoDono(o)   -- quem esta mexendo, ou nil
    local u = uso[o]
    if u then
        if u.n > 0 then return u.s end
        local X = C.Equip[o.tipo or 0] or {}
        if perto(u.s, o.coords, math.max(C.Equip.alcance + 3.0, u.raio or 0, (X.alcanceMira or 0) + 1.5)) and not S.impedido(u.s) then return u.s end
        uso[o] = nil
        if telaDe[u.s] == o then telaDe[u.s] = nil end
    end
    if o.tipo or o.p then   -- varal nao tem mangueira
        for s, m in pairs(mao) do if m.k == (o.tipo and 'e' or 'p') .. o.id then return s end end
        if o.ab then return S.abDono(o) end
        return o.tipo == 'lab_exaustor' and S.labDutoDe and S.labDutoDe(o) or nil
    end
end
function S.soltarUso(src)
    local o = telaDe[src]
    telaDe[src] = nil
    local u = o and uso[o]
    if not u or u.s ~= src then return end
    u.tela, u.raio = nil, nil
    if u.n == 0 then uso[o] = nil end
end
--- Abriu a tela: fica com o equipamento ate S.soltarUso. true, ou o texto de por que nao. raio = ate onde ele pode se afastar.
function S.usar(src, o, raio)
    local dono = S.usoDono(o)
    if o.usando or o.saindo or (dono and dono ~= src) then return S.OCUPADO end
    if telaDe[src] ~= o then S.soltarUso(src) end
    local u = uso[o] or { s = src, n = 0 }
    uso[o], telaDe[src] = u, o
    u.tela, u.raio = true, raio
    return true
end
--- Roda uma acao com o equipamento so para ele. Outro mexendo: avisa e devolve false.
function S.comUso(src, o, fn)
    local dono = S.usoDono(o)
    if dono and dono ~= src then notify(src, S.OCUPADO, 'error') return false end
    local u = uso[o] or { s = src, n = 0 }
    uso[o] = u
    u.n = u.n + 1
    local ok, err = pcall(fn)
    u.n = u.n - 1
    if u.n == 0 and not u.tela and uso[o] == u then uso[o] = nil end
    if not ok then error(err, 0) end
    return true
end
AddEventHandler('playerDropped', function() S.soltarUso(source) end)

-- ------------------------------------------------------------------ varais
local function varalPerto(src, id)
    local v = varais[id]
    if not v then return nil, _T('O varal não existe mais.') end
    local por = S.impedido(src)
    if por then return nil, por end
    if not perto(src, v.coords, C.Varal.alcance + 1.0) then return nil, _T('Chegue mais perto do varal.') end
    return v
end

local function cartaoVaral(src, v)
    local t, ts = agora(), tempoDe(v)
    local g = {}
    for i = 1, C.Varal.ganchos do
        local x = v.g[tostring(i)]
        if x then
            local e, n = L.estadoGancho(x, t, ts)
            g[i] = { cepa = (C.Cepas[x.cepa] or C.Cepas.og_kush).label, estado = e, nome = L.NOMES[e] or e,
                falta = e == 'secando' and n or false, q = L.faixa(x.q), qn = math.floor(x.q), virado = x.virado and true or false,
                cor = corDe(x.cepa), pct = math.min(100, math.floor((t - x.em) / ts * 100)), sem = x.sem == true }
        else
            g[i] = false
        end
    end
    return { tipo = 'varal', id = v.id, coberto = v.coberto, desum = v.desum or v.seco, tempo = ts, ganchos = g,
        minha = v.char ~= nil and v.char == W:GetCharId(src) }
end

function S.criarVaral(src, c, h, coberto)
    local id = MySQL.insert.await('INSERT INTO `d11_drogas_varais` (`char_id`, `x`, `y`, `z`, `h`, `coberto`, `ganchos`) VALUES (?, ?, ?, ?, ?, ?, ?)',
        { W:GetCharId(src), c.x, c.y, c.z, h, coberto and 1 or 0, '{}' })
    if not id then return false end
    varais[id] = { id = id, char = W:GetCharId(src), coords = c, h = h, coberto = coberto, desum = false, g = {} }
    ambienteVaral(varais[id])
    publicar()
    return id
end

local acoesVaral = {}

-- Um gancho por vez (spec §14.8). Os galhos frescos do jogador, juntos por cepa/genetica/nota: o cliente escolhe pelo
-- numero da lista e o servidor guarda a lista que mandou.
local listaGalhos = {}   -- src -> { { meta, qtd }, ... }

local function galhosDe(src)
    local lista, por = {}, {}
    for _, cepa in ipairs(C.CepaOrdem) do   -- um item por cepa (spec §23.4)
        local item = Drogas.item('galho', cepa)
        for _, f in ipairs(W:FindAllItems(src, item) or {}) do
            local m = f.metadata or {}
            local k = ('%s|%s|%s|%s'):format(cepa, tostring(m.qNome), tostring(m.q), tostring(m.sem == true))
            if por[k] then por[k].qtd = por[k].qtd + (f.amount or 1)
            else por[k] = { meta = m, qtd = f.amount or 1, item = item, cepa = cepa }; lista[#lista + 1] = por[k] end
        end
    end
    listaGalhos[src] = lista
    local t = {}
    for i, x in ipairs(lista) do
        local q = tonumber(x.meta.q) or 50
        t[i] = { cepa = C.Cepas[x.cepa].label, cor = corDe(x.cepa), q = math.floor(q), qNome = L.faixa(q),
            qtd = x.qtd, sem = x.meta.sem == true }
    end
    return t
end
AddEventHandler('playerDropped', function() listaGalhos[source] = nil end)

local acoesGancho = {}

-- O gancho fica reservado enquanto o item entra ou sai do inventario (pode esperar): ninguem mais mexe nele ate acabar.
-- Ele so muda depois da entrega; se ela falhar, o galho continua no lugar.
local reservas = {}   -- [varal] = { [gancho] = quem }
local function reservado(src, v, k, fn)
    local t = reservas[v] or {}
    if t[k] then
        if t[k] ~= src then notify(src, _T('Outra pessoa está mexendo nesse gancho.'), 'error') end
        return
    end
    reservas[v], t[k] = t, src
    local ok, err = pcall(fn)
    t[k] = nil
    if not next(t) then reservas[v] = nil end
    if not ok then error(err, 0) end
end

local function pendurar(src, v, k, qual)
    if v.g[k] then return notify(src, _T('Esse gancho já tem galho.'), 'error') end
    local x = (listaGalhos[src] or {})[qual]
    if not x then return notify(src, _T('Você não tem galhos frescos.'), 'error') end
    local m = x.meta
    if not W:RemoveItem(src, x.item, 1, { qNome = m.qNome, sem = m.sem }, _T('pendurou no varal')) then
        return notify(src, _T('Você não tem mais esse galho.'), 'error')
    end
    v.g[k] = { cepa = x.cepa, gen = m.gen, rende = tonumber(m.rende) or L.rende(m.gen), q = tonumber(m.q) or 50, em = agora(),
        sem = m.sem == true or nil, polGen = m.polGen }
end

function acoesGancho.virar(src, v, k)
    if (reservas[v] or {})[k] then return end   -- estao tirando esse galho agora
    if not v.g[k] or not L.virar(v.g[k], agora(), tempoDe(v), true) then return notify(src, _T('Esse galho não precisa virar agora.'), 'info') end
end

-- Tira um galho. Seco: vira galho seco. Ainda verde: volta fresco e perde o tempo de secagem (com mofo comecando, -10 q).
local function tirar(src, v, k)
    local g = v.g[k]
    if not g then return end
    local t, ts = agora(), tempoDe(v)
    local e, q = L.estadoGancho(g, t, ts), L.tirarGancho(g, t, ts)
    if q == nil then
        v.g[k] = nil
        return notify(src, _T('Esse galho mofou e foi para o lixo.'), 'error')
    end
    local item = Drogas.item('galho_seco', g.cepa)
    if not q then
        item, q = Drogas.item('galho', g.cepa), (e == 'sinais' or e == 'grave') and math.max(0, g.q - 10) or g.q
    end
    local m = metaGalho({ cepa = g.cepa, gen = g.gen, rende = g.rende, sem = g.sem, polGen = g.polGen }, q)
    if not W:AddItem(src, item, 1, m, _T('tirou do varal')) then return notify(src, _T('Sem espaço no inventário.'), 'error') end
    v.g[k] = nil
end

function acoesGancho.pendurar(src, v, k, qual) reservado(src, v, k, function() pendurar(src, v, k, qual) end) end
function acoesGancho.tirar(src, v, k) reservado(src, v, k, function() tirar(src, v, k) end) end

function acoesVaral.recolher(src, v)
    if reservas[v] then return notify(src, _T('Alguém está mexendo nesse varal.'), 'error') end
    if next(v.g) then return notify(src, _T('Tire os galhos antes.'), 'error') end
    if v.char ~= W:GetCharId(src) then return notify(src, _T('Esse varal não é seu.'), 'error') end
    varais[v.id], sujos['v' .. v.id] = nil, nil
    MySQL.update.await('DELETE FROM `d11_drogas_varais` WHERE `id` = ?', { v.id })
    publicar()
    W:AddItem(src, 'd11_drogas_varal', 1, false, _T('recolheu varal'))
    if v.desum then W:AddItem(src, 'd11_drogas_desumidificador', 1, false, _T('recolheu varal')) end
    notify(src, _T('Varal recolhido.'), 'success')
end

-- ------------------------------------------------------------------ equipamentos (qualquer um mexe: decisao do D11)
local function plantasDo(e)   -- quantas plantas ele alcanca
    local n = 0
    for _, r in pairs(plantas) do
        if e.tipo == 'tanque' then if r.tanque == e.id then n = n + 1 end
        elseif C.Equip[e.tipo].estufa then if r.p.estufa == e.id then n = n + 1 end
        elseif alcanca(e, r.coords) and (e.tipo ~= 'lampada' or not r.p.estufa) and (e.tipo ~= 'desum' or r.p.luz == 'sombra') then n = n + 1 end
    end
    return n
end

local function cartaoEquip(e, src)   -- src = quem olha (cogumelos: o medidor no bolso mostra o numero da umidade)
    local X = C.Equip[e.tipo]
    local d = { tipo = 'equip', id = e.id, eq = e.tipo, nome = X.nome, ligado = e.ligado, ativo = equipAtivo(e), plantas = plantasDo(e), raio = X.raio or false }
    if e.tipo == 'tanque' then
        d.enche = e.ab and S.abVista(e) or false
        d.litros, d.cap, d.mangs, d.uso = math.floor(e.litros + 0.05), X.litros, #ligados(e.id), math.floor(cargaDe(e.id) / X.carga * 100 + 0.5)
    elseif e.tipo == 'aspersor' or X.estufa then
        local t = tanqueDe(e)
        d.vagas = X.vagas and #X.vagas
        d.semIrr = semIrrigador(e)
        d.tanque, d.litros, d.cap = t ~= nil, t and math.floor(t.litros) or 0, C.Equip.tanque.litros
    elseif e.tipo == 'prensa' or e.tipo == 'resina' then d.buds, d.usando = X.buds, e.usando == true
    elseif X.bandeja then d.usando, d.leva = e.usando == true, C.Bandeja.leva
    elseif e.tipo == 'separador' then d.buds, d.usando, d.tem, d.cabe = X.buds, e.usando == true, L.bandejaTotal(e.bandeja), X.cabe
    elseif X.lab then S.labCartao(e, d)
    elseif X.cog then S.cogCartao(e, d, src)
    elseif e.tipo == 'vaso' then
        local t = tanqueDe(e)
        d.ocupado, d.naEstufa, d.tanque = plantaNoVaso(e) ~= nil, e.estufa ~= nil, t ~= nil
    elseif e.tipo == 'desum' then
        d.varais = 0
        for _, v in pairs(varais) do if v.coberto and alcanca(e, v.coords) then d.varais = d.varais + 1 end end
    end
    return d
end

local function equipPerto(src, id)
    local e = equips[id]
    if not e then return nil, _T('O equipamento não existe mais.') end
    local por = S.impedido(src)
    if por then return nil, por end
    if not perto(src, e.coords, C.Equip.alcance + 1.5) then return nil, _T('Chegue mais perto.') end
    return e
end

function S.criarEquip(src, tipo, c, h, coberto, vaga)   -- vaga: vaso posto numa estufa (S.vagaDe)
    local id = MySQL.insert.await('INSERT INTO `d11_drogas_equip` (`char_id`, `tipo`, `x`, `y`, `z`, `h`, `coberto`, `estufa`, `vaga`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { W:GetCharId(src), tipo, c.x, c.y, c.z, h, coberto and 1 or 0, vaga and vaga.estufa, vaga and vaga.vaga })
    if not id then return false end
    local e = { id = id, char = W:GetCharId(src), tipo = tipo, coords = c, h = h, ligado = true, litros = 0.0, coberto = coberto == true, mira = miraDe(tipo),
        estufa = vaga and vaga.estufa, vaga = vaga and vaga.vaga }
    mudarEquip(function() equips[id] = e end)
    return cartaoEquip(e)
end

-- buds na bandeja do separador: guarda e mostra para todos
function S.bandeja(e, b)
    e.bandeja = b
    if equips[e.id] ~= e then return end
    sujos['e' .. e.id] = true
    publicar()
end

local acoesEquip = {}
function acoesEquip.esvaziar(src, e) if e.tipo == 'separador' then S.esvaziar(src, e) end end
function acoesEquip.mangueira(src, e) mangueira(src, 'e' .. e.id) end
function acoesEquip.conectar(src, e) if e.tipo == 'tanque' then conectar(src, e) end end

-- frente da estufa: so visual e colisao (nao muda luz, ar nem crescimento)
function acoesEquip.porta(src, e)
    if not C.Equip[e.tipo].porta then return end
    local fechar = not e.fechada
    if not S.barra(src, { label = fechar and _T('Fechando a frente...') or _T('Abrindo a frente...'), duration = 1800,
        anim = { dict = 'mp_common', clip = 'givetake1_a', flag = 49 }, near = { coords = e.coords, range = 4.0 } }) then return end
    if equips[e.id] ~= e or (e.fechada == true) == fechar then return end   -- recolheram, ou outro jogador mexeu antes
    e.fechada = fechar
    publicar()
end

-- estufa grande: instala ou retira a torrinha do centro (gasta e devolve o item)
function acoesEquip.irrigador(src, e)
    if not C.Equip[e.tipo].irrigador or e.saindo then return end
    if e.fechada then return notify(src, _T('Abra a frente da estufa antes.'), 'error') end
    local item = C.Equip.aspersor.item
    if e.irr then
        for _, o in pairs(mao) do if o.k == 'e' .. e.id then return notify(src, _T('Guarde a mangueira antes.'), 'error') end end
        e.saindo = true
        local ok = W:AddItem(src, item, 1, false, _T('retirou irrigador'))
        e.saindo = nil
        if not ok then return notify(src, _T('Sem espaço no inventário.'), 'error') end
        e.irr = false
        desligar('e' .. e.id)
        return notify(src, _T('Irrigador retirado.'), 'info')
    end
    if not W:HasItem(src, item, 1) then return notify(src, _T('Você precisa de um irrigador.'), 'error') end
    if not S.barra(src, { label = _T('Instalando o irrigador...'), duration = 4000,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = e.coords, range = 4.0 } }) then return end
    if equips[e.id] ~= e or e.irr or e.saindo or not W:RemoveItem(src, item, 1, false, _T('instalou irrigador')) then return end
    e.irr = true
    publicar()
    notify(src, _T('Irrigador instalado. Agora conecte a irrigação num reservatório.'), 'success')
end

function acoesEquip.ligar(_, e)
    if e.tipo == 'tanque' or C.Equip[e.tipo].manual then return end
    mudarEquip(function() e.ligado = not e.ligado end)
end

-- lampada: aponta a cabeca (g, i ja conferidos no evento). As plantas andam ate agora com a luz de antes.
local function mirar(src, e, g, i)
    if not e.mira then return end
    if C.Equip[e.tipo].cog then return S.cogMirar(src, e, g) end   -- ventilador dos cogumelos (server/cog.lua)
    if e.mira.g == g and e.mira.i == i then return end
    mudarEquip(function() e.mira = { g = g, i = i } end)
    local n = plantasDo(e)
    notify(src, n > 0 and _T('Lâmpada mirada: o feixe pega %d planta(s).'):format(n) or _T('Lâmpada mirada. Nenhuma planta no feixe.'), n > 0 and 'success' or 'info')
end

-- spec §23.1: o vaso e posto antes; a semente vai nele pelo prompt (no vaso, ou na estufa: o vaso vazio mais perto)
function acoesEquip.plantar(src, e)
    if e.tipo == 'vaso' then
        if e.estufa then return end
        if plantaNoVaso(e) then return notify(src, _T('Esse vaso já tem planta.'), 'error') end
        return S.escolherSemente(src, e.id)
    end
    if not C.Equip[e.tipo].estufa then return end
    if e.fechada then return notify(src, _T('Abra a frente da estufa antes.'), 'error') end
    local pos, best, bd = S.posDe(src) or e.coords, nil, nil
    for _, o in ipairs(vasosVazios(e)) do
        local d = #(o.coords - pos)
        if not bd or d < bd then best, bd = o, d end
    end
    if not best then return notify(src, _T('Ponha um vaso na estufa antes.'), 'error') end
    S.escolherSemente(src, best.id)
end

-- estufa: vaso do inventario na vaga livre mais perto de quem poe
function acoesEquip.vaso(src, e)
    local X = C.Equip[e.tipo]
    if not X.estufa then return end
    if e.fechada then return notify(src, _T('Abra a frente da estufa antes.'), 'error') end
    local vaga = S.vagaDe(e.id, S.posDe(src) or e.coords)
    if not vaga then return notify(src, _T('Essa estufa está cheia.'), 'error') end
    if not W:HasItem(src, C.Equip.vaso.item, 1) then return notify(src, _T('Você precisa de um Vaso.'), 'error') end
    if not S.barra(src, { label = _T('Pondo o vaso...'), duration = 2500,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = vaga.coords, range = 4.0 } }) then return end
    vaga = S.vagaDe(e.id, vaga.coords)   -- alguem pode ter ocupado ou recolhido a estufa enquanto isso
    if not vaga then return notify(src, _T('Não tem mais vaga na estufa.'), 'error') end
    if not W:RemoveItem(src, C.Equip.vaso.item, 1, false, _T('pos vaso na estufa')) then return end
    if not S.criarEquip(src, 'vaso', vaga.coords, vaga.h, true, vaga) then
        W:AddItem(src, C.Equip.vaso.item, 1, false, _T('vaso devolvido'))
        return notify(src, _T('Não deu para pôr o vaso.'), 'error')
    end
    notify(src, _T('Vaso na estufa. Plante pelo prompt da estufa.'), 'success')
end

-- estufa: tira o vaso vazio mais perto de quem tira
function acoesEquip.tirarvaso(src, e)
    if not C.Equip[e.tipo].estufa then return end
    if e.fechada then return notify(src, _T('Abra a frente da estufa antes.'), 'error') end
    local pos, best, bd = S.posDe(src) or e.coords, nil, nil
    for _, o in ipairs(vasosVazios(e)) do
        local d = #(o.coords - pos)
        if not bd or d < bd then best, bd = o, d end
    end
    if not best then return notify(src, _T('Não tem vaso vazio na estufa.'), 'error') end
    acoesEquip.recolher(src, best)
end


-- agua do reservatorio (server/agua.lua, spec §25)
function acoesEquip.encher(src, e) if e.tipo == 'tanque' then S.tanqueEncher(src, e) end end
function acoesEquip.encherborr(src, e) if e.tipo == 'tanque' then S.tanqueBorr(src, e) end end
function acoesEquip.encherreg(src, e) if e.tipo == 'tanque' then S.tanqueTirar(src, e) end end
function acoesEquip.abast(src, e) if e.tipo == 'tanque' then S.abPuxar(src, e) end end

function acoesEquip.descartar(src, e) if e.tipo == 'lab_forma' then acoesEquip.recolher(src, e, true) end end   -- forma do lab com calda: perde
function acoesEquip.recolher(src, e, perde)
    local X = C.Equip[e.tipo]
    if e.usando then return notify(src, _T('Tem alguém usando.'), 'error') end
    if e.saindo then return end   -- dois jogadores ao mesmo tempo: so um leva
    if X.estufa and vagasLivres(e) < #X.vagas then return notify(src, _T('Tire as plantas e os vasos da estufa antes.'), 'error') end
    if e.tipo == 'vaso' and plantaNoVaso(e) then return notify(src, _T('Tire a planta do vaso antes.'), 'error') end
    if e.irr then return notify(src, _T('Retire o irrigador antes.'), 'error') end
    if e.bandeja and #e.bandeja > 0 then return notify(src, _T('Pegue os buds da bandeja antes.'), 'error') end
    local ocupado = S.labOcupado(e, perde) or (X.cog and S.cogOcupado(e))   -- lab: forma com calda, exaustor com o duto fora; cogumelos: prateleira com coisa
    if ocupado then return notify(src, ocupado, 'error') end
    if S.abDono(e) and S.abDono(e) ~= src then return notify(src, S.OCUPADO, 'error') end
    e.saindo = true
    local meta = false
    if e.tipo == 'lab_kit' then meta = S.labKitMeta(e) end   -- o gasto do kit vai junto; nil = acabou, vai para o lixo
    if meta ~= nil and not W:AddItem(src, X.item, 1, meta, _T('recolheu equipamento')) then
        e.saindo = nil
        return notify(src, _T('Sem espaço no inventário.'), 'error')
    end
    if e.tipo == 'lab_exaustor' then S.labRecolheuExaustor(src, e) end   -- filtro que sobrou volta, duto sai
    S.abSolta(e)   -- a de abastecimento se recolhe junto
    local presas = e.tipo == 'tanque' and ligados(e.id) or {}
    if e.tanque and C.Equip[e.tipo].vaso then presas = { 'e' .. e.id } end   -- vaso ligado: solta a mangueira dele
    mudarEquip(function()
        for _, k in ipairs(presas) do   -- levou o reservatorio: solta quem estava ligado nele
            local dono, campo = alvoMang(k)
            dono[campo], sujos[k] = nil, true
        end
        equips[e.id] = nil
    end)
    tirarCorda('e' .. e.id)
    for _, k in ipairs(presas) do tirarCorda(k) end
    sujos['e' .. e.id] = nil
    MySQL.update.await('DELETE FROM `d11_drogas_equip` WHERE `id` = ?', { e.id })
    if meta == nil then return notify(src, _T('Esse kit já não presta: foi para o lixo.'), 'info') end
    notify(src, X.nome .. (perde and type(e.lab) == 'table' and _T(': recolhida. O que estava dentro se perdeu.') or ': recolhido.'), perde and type(e.lab) == 'table' and 'warning' or 'success')
end

-- ------------------------------------------------------------------ teste (admin): adianta o relogio perto de voce
function S.adiantar(src, seg)
    local c = posDe(src)
    if not c then return end
    local np, nv = 0, 0
    for _, r in pairs(plantas) do
        if #(r.coords - c) <= 30.0 then
            local p = r.p
            for _, k in ipairs({ 'plantada', 'atual', 'seca', 'encharcado', 'praga', 'morta', 'prontaEm', 'pol', 'queimou', 'escuro', 'semluz' }) do
                if p[k] then p[k] = p[k] - seg end
            end
            atualizar(r); sujos['p' .. r.id] = true; np = np + 1
        end
    end
    polinizar()
    for _, v in pairs(varais) do
        if #(v.coords - c) <= 30.0 then
            for _, g in pairs(v.g) do g.em = g.em - seg; if g.virado then g.virado = g.virado - seg end end
            sujos['v' .. v.id] = true; nv = nv + 1
        end
    end
    local npote = 0
    for _, f in ipairs(W:FindAllItems(src, 'd11_drogas_pote') or {}) do
        local m = f.metadata
        if m and L.poteTotal(m) > 0 then
            local novo = L.poteGravar(m, L.poteLer(m, os.time()), os.time())
            for _, e in ipairs(novo.dentro) do if e.em then e.em = e.em - seg end end
            W:SetItemMetadata(f.addr, novo, { replace = true })
            npote = npote + 1
        end
    end
    local ncog, nlab = S.cogAdiantar and S.cogAdiantar(c, seg) or 0, S.labAdiantar and S.labAdiantar(c, seg) or 0
    publicar()
    notify(src, _T('Adiantou %d min: %d planta(s), %d varal(is), %d pote(s), %d de cogumelo, %d do laboratório.'):format(seg // 60, np, nv, npote, ncog, nlab), 'success')
end

-- spec §23.1: planta de antes em vaso ganha o vaso dela no mundo (que fica quando ela sai); a mangueira passa para ele
local function migrarVasos()
    local n = 0
    for _, r in pairs(plantas) do
        local p = r.p
        if p.terreno == 'vaso' and not (p.vaso and equips[p.vaso]) then
            local vaga = p.estufa and { estufa = p.estufa, vaga = p.vaga } or nil
            local id = MySQL.insert.await('INSERT INTO `d11_drogas_equip` (`char_id`, `tipo`, `x`, `y`, `z`, `h`, `coberto`, `estufa`, `vaga`, `tanque`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
                { r.char, 'vaso', r.coords.x, r.coords.y, r.coords.z, p.h or 0.0, (p.luz == 'sombra') and 1 or 0, p.estufa, p.vaga, not p.estufa and p.mang or nil })
            if id then
                equips[id] = { id = id, char = r.char, tipo = 'vaso', coords = r.coords, h = p.h or 0.0, ligado = true, litros = 0.0,
                    coberto = p.luz == 'sombra', tanque = not p.estufa and p.mang or nil, estufa = p.estufa, vaga = p.vaga }
                p.vaso, p.mang = id, nil
                sujos['p' .. r.id] = true
                n = n + 1
            end
        end
    end
    if n > 0 then print(_T('[d11_drogas] %d planta(s) em vaso ganharam o vaso no mundo (spec §23.1)'):format(n)) end
end

-- ------------------------------------------------------------------ registro
Whip.register(function()
    pronto = false
    criarTabelas()
    plantas, varais, equips = {}, {}, {}
    carregar()
    migrarVasos()
    for _, r in pairs(plantas) do   -- ligacao com reservatorio que nao existe mais
        if r.p.mang and not (equips[r.p.mang] and equips[r.p.mang].tipo == 'tanque') then r.p.mang = nil end
    end
    for _, e in pairs(equips) do if e.tanque and not (equips[e.tanque] and equips[e.tanque].tipo == 'tanque' and not semIrrigador(e)) then e.tanque = nil end end
    cordas, mao = {}, {}
    for _, r in pairs(plantas) do ambiente(r) end
    for _, v in pairs(varais) do ambienteVaral(v) end
    for _, r in pairs(plantas) do atualizar(r) end
    polinizar()
    publicar()
    pronto = true
    refazerCordas()

    Whip.core:SecureEvent('d11_drogas:planta', {
        rateLimit = 800,
        params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'adubar', 'tratar', 'colher', 'arrancar', 'mangueira', 'polinizar' } } },
    }, function(src, _, id, acao)
        if not pronto then return end
        local r, why = plantaPerto(src, id)
        if not r then return notify(src, why, 'error') end
        local ok, err = pcall(S.comUso, src, S.alvoPlanta(r), function() acoesPlanta[acao](src, r) end)
        if not ok then print('[d11_drogas] planta ' .. acao .. ': ' .. tostring(err)) end
        publicar()
        pcall(salvar)
    end)

    Whip.core:SecureEvent('d11_drogas:regar', { rateLimit = 350, params = { { 'id', 'id', 1, 2147483647 }, { 'pct', 'int', 1, 100 } } }, function(src, _, id, pct)
        if not pronto then return end
        local r, why = plantaPerto(src, id)
        if not r then return notify(src, why, 'error') end
        if not S.comUso(src, S.alvoPlanta(r), function() regar(src, r, pct) end) then return end
        publicar()   -- o relogio salva
    end)

    Whip.core:SecureEvent('d11_drogas:polinizar', { rateLimit = 800, params = { { 'i', 'int', 1, 50 } } }, function(src, _, i)
        if not pronto then return end
        local ok, err = pcall(polenEscolhido, src, i)
        S.soltarUso(src)
        if not ok then print('[d11_drogas] polinizar: ' .. tostring(err)) end
        publicar()
        pcall(salvar)
    end)

    -- modo inspecionar (spec §14.3): as acoes chegam sem barra de progresso; o servidor confere tudo igual
    Whip.core:SecureEvent('d11_drogas:insp', {
        rateLimit = 350,
        params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'adubar', 'tratar', 'poda_ok', 'poda_erro', 'galho_1', 'galho_2', 'galho_3', 'galho_4',
            'galho_5', 'galho_6', 'galho_7', 'galho_8', 'galho_9', 'galho_10', 'galho_11', 'galho_12', 'galho_13',
            'topo', 'desf_0', 'desf_1', 'desf_2', 'desf_3' } } },
    }, function(src, _, id, acao)
        if not pronto then return end
        local r, why = plantaPerto(src, id)
        if not r then return notify(src, why, 'error') end
        local ok, err = pcall(S.comUso, src, S.alvoPlanta(r), function()
            if acao:sub(1, 6) == 'galho_' then tirarGalho(src, r, tonumber(acao:sub(7)))
            elseif acao == 'topo' then topar(src, r)
            elseif acao:sub(1, 5) == 'desf_' then desfolhar(src, r, tonumber(acao:sub(6)))
            elseif acao == 'poda_ok' or acao == 'poda_erro' then podar(src, r, acao == 'poda_ok')
            else acoesPlanta[acao](src, r, true) end
        end)
        if not ok then print('[d11_drogas] insp ' .. acao .. ': ' .. tostring(err)) end
        sujos['p' .. id] = true
        publicar()
        pcall(salvar)
    end)

    -- a ferramenta do modo planta na mao do jogador, para os outros verem (so enfeite: nao muda nada na planta)
    local ferr = { 'nada' }
    for k in pairs(C.NaMao) do ferr[#ferr + 1] = k end
    Whip.core:SecureEvent('d11_drogas:namao', { rateLimit = 100, burst = 6, whileDead = true, params = { { 'ferr', 'enum', ferr } } }, function(src, _, f)
        local X = C.NaMao[f]
        if not X then return W:DropHeldProps(src, 'ferramenta') end
        if S.impedido(src) or (X.item and not W:HasItem(src, X.item, 1)) then return end
        W:HoldProps(src, { X.prop }, 'ferramenta')
    end)

    -- quantos galhos faltam em cada lugar da planta (comeca a colheita); false = nao da
    Whip.core:SecureCallback('d11_drogas:colheita', {
        rateLimit = 500, burst = 3, params = { { 'id', 'id', 1, 2147483647 } },
    }, function(src, _, id)
        local r = plantaPerto(src, id)
        if not r or r.p.morta or not L.pronta(r.p) then return false end
        local dono = S.usoDono(S.alvoPlanta(r))
        if dono and dono ~= src then return false end
        local c = comecarColheita(r)
        publicar()   -- os galhos viram pecas separadas
        return c.v
    end)

    -- lab da Bala Gato (server/lab.lua; SPEC-DROGAS-NIVEL2-LAB §13): uma acao por estacao, e o que o cliente manda do minigame
    local LAB = { pesar = 'labPesar', gas = 'labGas', montar = 'labMontar', encher = 'labEncher', fogo = 'labFogo', coletar = 'labColetar', desmontar = 'labDesmontar', despejar = 'labDespejar', ver = 'labVer', quebrar = 'labQuebrar', embalar = 'labEmbalar', pegar = 'labPegar', mover = 'labMover',
        filtro = 'labFiltro', duto = 'labDuto', ventilar = 'labVentilar', aditivar = 'labAditivar', misturar = 'labMisturar' }
    local LAB_TIPO = { pesar = 'lab_balanca', gas = 'lab_chapa', montar = 'lab_chapa', encher = 'lab_chapa', fogo = 'lab_chapa', coletar = 'lab_chapa', desmontar = 'lab_chapa', despejar = 'lab_forma', ver = 'lab_forma', quebrar = 'lab_forma', embalar = 'lab_forma', pegar = 'lab_forma', mover = 'lab_forma',
        filtro = 'lab_exaustor', duto = 'lab_exaustor', ventilar = 'lab_exaustor', aditivar = 'lab_balanca', misturar = 'lab_kit' }
    Whip.core:SecureEvent('d11_drogas:lab', {
        rateLimit = 600, params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'pesar', 'gas', 'montar', 'encher', 'fogo', 'coletar', 'desmontar', 'despejar', 'ver', 'quebrar', 'embalar', 'pegar', 'mover', 'filtro', 'duto', 'aditivar', 'misturar', 'ventilar' } } },
    }, function(src, _, id, acao)
        if not pronto then return end
        local e, why = equipPerto(src, id)
        if not e then return notify(src, why, 'error') end
        if e.tipo ~= LAB_TIPO[acao] then return end
        local ok, err = pcall(S.comUso, src, e, function() S[LAB[acao]](src, e) end)
        if not ok then print('[d11_drogas] lab ' .. acao .. ': ' .. tostring(err)) end
        pcall(salvar)
    end)
    Whip.core:SecureEvent('d11_drogas:labRes', { rateLimit = 300, params = { { 'id', 'id', 1, 2147483647 }, { 'res', 'string', 600 } } },
        function(src, _, id, res) S.labRes(src, id, res) end)
    Whip.core:SecureEvent('d11_drogas:labQ', { rateLimit = 60, burst = 12,   -- quimica v2 (server/lab_quimica.lua): cada gesto na cena
        params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', C.Lab.quim.acoes }, { 'a', 'string', 16 }, { 'v', 'int', 0, 1962800 } } },
        function(src, _, id, acao, a, v) if pronto then S.labQ(src, id, acao, a, v) end end)
    Whip.core:SecureEvent('d11_drogas:labPasso', { rateLimit = 100, burst = 10,
        params = { { 'id', 'id', 1, 2147483647 }, { 'k', 'int', 0, 20 }, { 'z', 'enum', { 'off', 'under', 'in', 'over' } } } },
        function(src, _, id, k) S.labPasso(src, id, k) end)
    Whip.core:SecureEvent('d11_drogas:labJanela', { rateLimit = 600, params = { { 'janela', 'string', 64 } } },   -- duto do exaustor numa janela
        function(src, _, jid) if pronto then S.labJanela(src, jid) pcall(salvar) end end)
    Whip.core:SecureEvent('d11_drogas:labPonta', { rateLimit = 500, params = { { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 }, { 'coberto', 'int', 0, 1 } } },   -- duto largado em qualquer lugar
        function(src, _, x, y, z, cob) if pronto then S.labPonta(src, x, y, z, cob == 1) pcall(salvar) end end)
    Whip.core:SecureEvent('d11_drogas:labMoveu', { rateLimit = 800, params = { { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 }, { 'h', 'number', -720, 720 }, { 'coberto', 'int', 0, 1 } } },   -- forma mudou de lugar
        function(src, _, x, y, z, h, cob) if pronto then S.labMoveu(src, x, y, z, h, cob) pcall(salvar) end end)
    Whip.core:SecureEvent('d11_drogas:labSair', { rateLimit = 300, params = { { 'id', 'id', 1, 2147483647 } } },
        function(src, _, id) S.labSair(src, id) end)

    Whip.core:SecureEvent('d11_drogas:varal', {
        rateLimit = 800,
        params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'recolher' } } },
    }, function(src, _, id, acao)
        if not pronto then return end
        local v, why = varalPerto(src, id)
        if not v then return notify(src, why, 'error') end
        local ok, err = pcall(S.comUso, src, v, function() acoesVaral[acao](src, v) end)
        if not ok then print('[d11_drogas] varal ' .. acao .. ': ' .. tostring(err)) end
        pcall(salvar)
    end)

    Whip.core:SecureEvent('d11_drogas:equip', {
        rateLimit = 800,
        params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'ligar', 'encher', 'encherreg', 'encherborr', 'abast', 'plantar', 'mangueira', 'conectar', 'irrigador', 'porta', 'recolher', 'descartar', 'vaso', 'tirarvaso', 'esvaziar' } } },
    }, function(src, _, id, acao)
        if not pronto then return end
        local e, why = equipPerto(src, id)
        if not e then return notify(src, why, 'error') end
        local ok, err = pcall(S.comUso, src, e, function() acoesEquip[acao](src, e) end)
        if not ok then print('[d11_drogas] equip ' .. acao .. ': ' .. tostring(err)) end
        sujos['e' .. id] = equips[id] and true or nil
        pcall(salvar)
    end)

    -- prensa e maquina de resina: o painel pede a lista e manda a carga escolhida ("numero:quantos,...")
    Whip.core:SecureCallback('d11_drogas:buds', { rateLimit = 300, burst = 4, params = { { 'id', 'id', 1, 2147483647 } } }, function(src, _, id)
        local e = pronto and equipPerto(src, id)
        if not e or not C.Equip[e.tipo].cam then return false end
        return S.buds(src, e)
    end)
    Whip.core:SecureCallback('d11_drogas:budsBolso', { rateLimit = 300, burst = 4 }, function(src) return pronto and S.budsBolso(src) or false end)
    Whip.core:SecureEvent('d11_drogas:prensar', {
        rateLimit = 800, params = { { 'id', 'id', 1, 2147483647 }, { 'carga', 'string', 300 } },
    }, function(src, _, id, carga)
        if not pronto then return end
        local e, why = equipPerto(src, id)
        if not e then return notify(src, why, 'error') end
        local fn = ({ prensa = S.prensar, resina = S.extrair, separador = S.separar, cog_trit = S.triturar })[e.tipo]   -- triturador: spec dos cogumelos §12.2
        if fn then S.comUso(src, e, function() fn(src, e, carga) end) end
    end)
    local prods = {}
    for _, p in ipairs(C.Bandeja.produtos) do prods[#prods + 1] = p.id end
    Whip.core:SecureEvent('d11_drogas:enrolar', {   -- bandeja de bolar (spec §23.8.0); id 0 = do bolso, aberta em x, y, z, h
        rateLimit = 800, params = { { 'id', 'int', 0, 2147483647 }, { 'prod', 'enum', prods }, { 'carga', 'string', 300 },
            { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 }, { 'h', 'number', -720, 720 } },
    }, function(src, _, id, prod, carga, x, y, z, h)
        if not pronto then return end
        if id == 0 then return S.enrolar(src, nil, prod, carga, x, y, z, h % 360.0) end
        local e, why = equipPerto(src, id)
        if not e then return notify(src, why, 'error') end
        if C.Equip[e.tipo].bandeja then S.comUso(src, e, function() S.enrolar(src, e, prod, carga) end) end
    end)
    Whip.core:SecureEvent('d11_drogas:bolar', { rateLimit = 100, burst = 8, params = { { 'acao', 'enum', { 'moer', 'feito', 'torto', 'sair' } }, { 'grupo', 'int', 1, 100 } } },
        function(src, _, acao, grupo) S.bolar(src, acao, grupo) end)
    Whip.core:SecureEvent('d11_drogas:girar', {   -- separador e triturador: a zona do minigame, ou como ele acabou
        rateLimit = 100, burst = 8, params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'off', 'under', 'in', 'over', 'pronto', 'tempo', 'travou', 'sair' } } },
    }, function(src, _, id, acao) S.girar(src, id, acao) end)
    Whip.core:SecureEvent('d11_drogas:forca', {   -- prensa: a alavanca chegou embaixo, escapou ou o jogador largou
        rateLimit = 300, burst = 4, params = { { 'id', 'id', 1, 2147483647 }, { 'res', 'enum', { 'ok', 'tempo', 'sair', 'r1', 'r2', 'r3' } } },   -- r1..r3 = comecou a rodada
    }, function(src, _, id, res) S.forca(src, id, res) end)

    Whip.core:SecureEvent('d11_drogas:calor', {   -- maquina de resina: a zona do minigame, ou como ele acabou
        rateLimit = 100, burst = 8, params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'off', 'under', 'in', 'over', 'pronto', 'tempo', 'queimou', 'sair' } } },
    }, function(src, _, id, acao) S.calor(src, id, acao) end)

    Whip.core:SecureEvent('d11_drogas:mirar', {
        rateLimit = 500,
        params = { { 'id', 'id', 1, 2147483647 }, { 'g', 'int', 0, 359 }, { 'i', 'int', 0, C.Equip.lampada.maxInclina } },
    }, function(src, _, id, g, i)
        if not pronto then return end
        local e = equips[id]
        if S.impedido(src) then return end
        if not e or not perto(src, e.coords, (C.Equip[e.tipo].alcanceMira or C.Equip.lampada.alcanceMira) + 1.5) then return notify(src, _T('Longe demais.'), 'error') end
        if not S.comUso(src, e, function() mirar(src, e, g, i) end) then return end
        sujos['e' .. id] = true
        pcall(salvar)
    end)

    -- a tela do equipamento abriu (true = e dele) e fechou
    Whip.core:SecureCallback('d11_drogas:usar', { rateLimit = 200, burst = 5, params = { { 'tipo', 'enum', { 'varal', 'equip', 'planta' } }, { 'id', 'id', 1, 2147483647 } } },
        function(src, _, tipo, id)
            if not pronto then return false end
            local o, why
            if tipo == 'varal' then o, why = varalPerto(src, id)
            elseif tipo == 'planta' then
                o, why = plantaPerto(src, id)
                o = o and S.alvoPlanta(o)
            else o, why = equipPerto(src, id) end
            return o and S.usar(src, o) or why
        end)
    Whip.core:SecureEvent('d11_drogas:soltar', { rateLimit = 50, burst = 6, whileDead = true }, function(src) S.soltarUso(src) end)

    -- um gancho por vez (spec §14.8); qual = numero do galho na lista de d11_drogas:galhos (0 = nao usa)
    Whip.core:SecureEvent('d11_drogas:gancho', {
        rateLimit = 350,
        params = { { 'id', 'id', 1, 2147483647 }, { 'n', 'int', 1, C.Varal.ganchos }, { 'acao', 'enum', { 'pendurar', 'virar', 'tirar' } },
            { 'qual', 'int', 0, 500 } },
    }, function(src, _, id, n, acao, qual)
        if not pronto then return end
        local v, why = varalPerto(src, id)
        if not v then return notify(src, why, 'error') end
        local ok, err = pcall(S.comUso, src, v, function() acoesGancho[acao](src, v, tostring(n), qual) end)
        if not ok then print('[d11_drogas] gancho ' .. acao .. ': ' .. tostring(err)) end
        sujos['v' .. v.id] = true
        publicar()
        pcall(salvar)
    end)

    Whip.core:SecureCallback('d11_drogas:galhos', { rateLimit = 300, burst = 4 }, function(src)
        if not pronto then return {} end
        return galhosDe(src)
    end)

    Whip.core:SecureCallback('d11_drogas:cartao', {
        rateLimit = 400, burst = 4,
        params = { { 'tipo', 'enum', { 'planta', 'varal', 'equip' } }, { 'id', 'id', 1, 2147483647 } },
    }, function(src, _, tipo, id)
        if tipo == 'planta' then
            local r = plantaPerto(src, id)
            return r and cartaoPlanta(src, r) or false
        elseif tipo == 'equip' then
            local e = equipPerto(src, id)
            return e and cartaoEquip(e, src) or false
        end
        local v = varalPerto(src, id)
        return v and cartaoVaral(src, v) or false
    end)

    -- irrigacao enchendo: a terra molha aos poucos, com contas curtas so enquanto alguma planta precisa
    CreateThread(function()
        while true do
            Wait(C.Irriga.passo)
            local algum = false
            for _, r in pairs(plantas) do
                local tq = r.tanque and equips[r.tanque]
                if tq and not r.p.morta and (r.p.enche or (r.p.agua < C.Irriga.abaixo and tq.litros >= C.Irriga.litros)) then
                    atualizar(r)
                    algum = true
                end
            end
            if algum then publicar() end
        end
    end)

    -- relogio: sinais, morte e o que os clientes desenham; salva o que mudou. Um erro do banco nunca para o laco.
    local function relogio()
        local t, somem, restos = agora(), {}, {}
        for id, r in pairs(plantas) do
            atualizar(r)
            if r.p.morta and t - r.p.morta >= C.Tempo.mortaSome then somem[#somem + 1] = id end
        end
        for id in pairs(apagar) do restos[#restos + 1] = id end
        for _, id in ipairs(restos) do apagarDoBanco(id) end
        for _, id in ipairs(somem) do if plantas[id] then apagarPlanta(id) end end   -- depois do laco: apagar espera o banco, e a lista muda nesse tempo
        polinizar()
        publicar()
    end
    CreateThread(function()
        while true do
            Wait(60000)
            local ok, err = pcall(relogio)
            if not ok then print('[d11_drogas] relogio: ' .. tostring(err)) end
            pcall(refazerCordas)
            ok, err = pcall(salvar)
            if not ok then print('[d11_drogas] salvar: ' .. tostring(err)) end
        end
    end)
end)

AddEventHandler('playerDropped', function() largar(source) end)
-- a mangueira congelou perto de alguem: o whip_rope ja conferiu o formato e passou para todos; aqui so guarda no banco
AddEventHandler('whip_rope:ropeFrozen', function(id, dono, forma)
    if dono ~= GetCurrentResourceName() then return end
    for k, c in pairs(cordas) do
        local r = c == id and alvoMang(k)
        if r then r.forma, sujos[k] = forma, true end
    end
end)
AddEventHandler('onResourceStart', function(name)
    if name == 'whip_rope' and pronto then SetTimeout(3000, function() pcall(refazerCordas) end) end
end)
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    pcall(salvar)
end)
