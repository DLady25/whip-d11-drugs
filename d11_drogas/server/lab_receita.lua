-- d11_drogas (servidor): as receitas ideais da Bala Gato (spec §26). SEGREDO: nada daqui vai para shared/ nem para o cliente.
-- O codigo e publico, entao ele so sabe SORTEAR: cada servidor ganha as suas na primeira vez que liga e guarda em `d11_drogas_receitas`.
-- Uma por tom, a mesma para todo mundo. /drogasreceitas (admin) mostra ou sorteia de novo.
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K, Z = C.Lab, C.Lab.quim
local DZ = K.destila

local TONS = { 'rosa', 'azul', 'lilas', 'dourado', 'neon' }
local VENDE = { rosa = { _T('Bala rosa'), 'rosa' }, azul = { _T('Bala azul'), 'azul' }, dourado = { _T('Bala dourada'), 'ambar' } }   -- as que o Velho Cardoso vende
-- faixas do sorteio (PROVISORIAS): ml do pigmento principal e do segundo (um dos listados), volume = solvente + K-7, gotas. A temperatura e os
-- minutos da destilacao: C.Lab.destila (spec §28). `tempo` (segundos na chapa antiga) continua no banco so para poder voltar de versao.
local COR = {
    rosa    = { 'rosa', { 3, 5 }, { 'azul', 'ambar' }, { 0.5, 1.5 } },
    azul    = { 'azul', { 3, 5 }, { 'rosa', 'ambar' }, { 0.5, 1.5 } },
    lilas   = { 'rosa', { 3, 4 }, { 'azul' }, { 3, 4 } },
    dourado = { 'ambar', { 4, 6 }, { 'rosa', 'azul' }, { 0.5, 1.5 } },
    neon    = { 'neon', { 3, 4 }, { 'azul', 'rosa' }, { 1, 2 } },
}
local VOLUME, K7, GOTAS, TEMPO = { 24, 48 }, { 2, 7 }, { 1, 6 }, { 12, 56 }



local function meio(rng, f) return rng(math.floor(f[1] * 2), math.floor(f[2] * 2)) / 2 end   -- de meio em meio
local function sorteia(rng, tom)
    local X = COR[tom]
    local r = { cor = {}, volume = rng(VOLUME[1], VOLUME[2]), k7 = meio(rng, K7), ad = {}, tempo = rng(TEMPO[1], TEMPO[2]) }
    r.cor[X[1]] = meio(rng, X[2])
    r.cor[X[3][rng(1, #X[3])]] = meio(rng, X[4])
    for _, a in ipairs(K.aditivos) do r.ad[a] = rng(GOTAS[1], GOTAS[2]) end
    r.temp, r.min = rng(DZ.ideal[1], DZ.ideal[2]), rng(DZ.minutos[1], DZ.minutos[2])
    return r
end
local function pureza(r, m)   -- a melhor nota que da para tirar seguindo `m` com a mao perfeita
    return L.qPureza({ pesar = K.pesar.pontos, adp = L.qAditivos(m.ad, r), med = L.qMedir(m.ml, r), mex = true, desp = true, coz = L.dzNota(m.temp, r.temp) })
end
S.labPurezaDe = pureza
-- receita do Cardoso: a cor certa, so que apagada. Sem K-7, falta um aditivo e o resto perto; nota maxima entre 62 e 76.
local function mediana(rng, tom, r)
    local m
    -- fogo errado de proposito, com os minutos que ele leva ali
    local function fogo(erro) m.temp = r.temp + erro m.min = math.floor(r.min / (L.dzTrecho(m.temp, r.temp)) + 0.5) return pureza(r, m) end
    if type(r.papel) == 'table' then   -- papel de antes da destilacao: so troca o tempo de fervura pela temperatura
        m = r.papel
        local melhor, md
        for d = 3, 20 do for _, e in ipairs({ -d, d }) do
            local q = fogo(e)
            local longe = math.abs(q - 69)
            if not md or longe < md then melhor, md = e, longe end
        end end
        fogo(melhor)
        return m
    end
    for _ = 1, 400 do
        m = { ml = {}, ad = {} }
        for c, v in pairs(r.cor) do m.ml[c] = math.max(1, math.floor(v + 0.5) + rng(-1, 1)) end
        m.ml.solvente = math.max(15, math.floor((r.volume + rng(-9, 9)) / 5 + 0.5) * 5)
        local fora = K.aditivos[rng(1, #K.aditivos)]
        for _, a in ipairs(K.aditivos) do if a ~= fora then m.ad[a] = math.max(1, r.ad[a] + rng(-1, 1)) end end
        local q = fogo(rng(4, 9) * (rng(1, 2) == 1 and -1 or 1))
        if q >= 62 and q <= 76 and L.qTom(m.ml) == tom then return m end
    end
    return m
end
--- Sorteia o que falta em `R` (nil = tudo) -> { [tom] = { cor, volume, k7, ad, tempo, papel } }, sorteou algo?
function S.labSortear(rng, R)
    R = type(R) == 'table' and R or {}
    local novo = false
    for _, tom in ipairs(TONS) do
        local r = R[tom]
        if type(r) ~= 'table' or type(r.cor) ~= 'table' or type(r.ad) ~= 'table' or not (tonumber(r.volume) and tonumber(r.k7) and tonumber(r.tempo)) then
            r = sorteia(rng, tom)
            R[tom], novo = r, true
        elseif not (tonumber(r.temp) and tonumber(r.min)) then   -- guardada antes da destilacao: ganha o fogo, o resto fica igual
            r.temp, r.min, novo = rng(DZ.ideal[1], DZ.ideal[2]), rng(DZ.minutos[1], DZ.minutos[2]), true
        end
        if VENDE[tom] and (type(r.papel) ~= 'table' or not tonumber(r.papel.temp)) then r.papel, novo = mediana(rng, tom, r), true end
    end
    return R, novo
end

-- ------------------------------------------------------------------ escrita de receita: o mesmo papel para Cardoso, caderno e pagina
local CURTO = { rosa = _T('Cobalto'), azul = _T('Cobre'), ambar = _T('Férrico'), neon = _T('Fluoresceína'), solvente = _T('Solvente'), k7 = 'K-7' }
local function num(v) return (('%.1f'):format(v):gsub('%.0$', ''):gsub('%.', _T(','))) end
--- m = { ml = {}, ad = {}, temp, min, res } (nota de antes da destilacao: ferv = segundos) -> o que a tela desenha (so texto pronto)
function S.labEscrever(titulo, m)
    local r = { titulo = titulo, cor = 'solvente', gotas = {}, ml = {}, ferve = m.temp and _T('%d °C, uns %d min'):format(math.floor(m.temp + 0.5), math.floor((m.min or 30) + 0.5)) or m.ferv and _T('uns %d s'):format(math.floor(m.ferv + 0.5)) or '?', res = m.res }
    local maior = 0
    for _, a in ipairs(K.aditivos) do local v = tonumber((m.ad or {})[a]) or 0 if v > 0 then r.gotas[#r.gotas + 1] = { K.nomes[a], num(v) } end end
    for _, i in ipairs(K.liquidos) do
        local v = tonumber((m.ml or {})[i]) or 0
        if v >= 0.05 then
            r.ml[#r.ml + 1] = { i, CURTO[i], num(v) }
            if i ~= 'solvente' and i ~= 'k7' and v > maior then maior, r.cor = v, i end
        end
    end
    return r
end

-- ------------------------------------------------------------------ em uso
function S.labFogoDe(tom) return S.labReceitas and S.labReceitas[tom] or DZ.semTom end   -- { temp, min }: NUNCA vai para o cliente
function S.labPronto(src)
    if S.labReceitas then return true end
    S.notify(src, _T('O laboratório ainda está carregando. Tente de novo em instantes.'), 'error')
    return false
end
function S.labPostit(src, qual, r, item) TriggerClientEvent('d11_drogas:postit', src, qual, r, item or false) end
-- papel do Cardoso; usar de novo guarda (o cliente alterna) e nunca se gasta
function S.labLerReceita(tom)
    return function(src)
        if S.labPronto(src) then S.labPostit(src, 'cardoso:' .. tom, S.labEscrever(VENDE[tom][1], S.labReceitas[tom].papel), 'd11_drogas_lab_receita_' .. tom) end
        return false
    end
end

--- Nota da mistura: tom pelo que entrou, pontos contra a receita daquele tom
function S.labAvaliar(beq, ad)
    local tom = L.qTom(beq)
    if not tom then return 'nada', 0, 0 end
    local R = S.labReceitas[tom]
    return tom, L.qMedir(beq, R), L.qAditivos(ad, R)
end

-- ------------------------------------------------------------------ papel de teste: o que esta mais longe da receita, em palavras
local NOME_TOM = { rosa = _T('rosa'), azul = _T('azul'), lilas = _T('lilás'), dourado = _T('dourado'), neon = _T('verde') }
--- -> lista do pior para o menor: { qual, texto }, e o tom. Erro pequeno (menos de 1 ponto) nao entra.
function S.labErrosDe(beq, ad)
    local tom = L.qTom(beq)
    if not tom then return {}, nil end
    local R, P, T, t = S.labReceitas[tom], Z.pontos, Z.tolera, {}
    local function erro(qual, d, tolera, vale, falta, sobra)
        local k = math.min(1, math.abs(d) / tolera)
        if k * vale < 1.0 then return end
        t[#t + 1] = { qual, (d < 0 and falta or sobra):format(k >= 0.6 and _T('muito ') or ''), k * vale }
    end
    for _, c in ipairs(K.pigmentos) do
        local n, quer = CURTO[c], R.cor[c] or 0
        erro(c, (beq[c] or 0) - quer, T.cor, P.cores, _T('Falta %s') .. n .. '.', quer == 0 and n .. _T(' não combina com essa cor.%.0s') or _T('Passou %sde ') .. n .. '.')
    end
    local k7 = beq.k7 or 0
    erro('volume', (beq.solvente or 0) + k7 - R.volume, T.volume, P.volume, _T('Está %sgrossa: falta solvente.'), _T('Está %saguada: solvente demais.'))
    if k7 <= 0 then t[#t + 1] = { 'k7', _T('Sem K-7 a cor não pega.'), P.k7 }
    else erro('k7', k7 - R.k7, T.k7, P.k7, _T('Falta %sK-7.'), _T('Passou %sde K-7.')) end
    for _, a in ipairs(K.aditivos) do
        erro('ad_' .. a, ((ad or {})[a] or 0) - R.ad[a], T.gota, P.aditivos / #K.aditivos, _T('O pó levou %spouco ') .. K.nomes[a] .. '.', _T('O pó passou %sde ') .. K.nomes[a] .. '.')
    end
    table.sort(t, function(x, y) if x[3] ~= y[3] then return x[3] > y[3] end return x[1] < y[1] end)
    return t, tom
end
local PAPEL = 'd11_drogas_lab_papel'
function S.labPapeis(src) local n = 0 for _, s in ipairs(W:FindAllItems(src, PAPEL) or {}) do n = n + (tonumber(s.amount) or 1) end return n end
--- Gasta uma tira e fala. `dito` = { [qual] = true } do que ja foi falado e nao da mais para mudar. -> texto ou nil
function S.labTestar(src, beq, ad, dito, todos)
    if not S.labPronto(src) then return nil end
    local t, tom = S.labErrosDe(beq, ad)
    if not tom then S.notify(src, _T('Sem pigmento o papel não mostra nada.'), 'error') return nil end
    if not W:RemoveItem(src, PAPEL, 1, false, _T('testou (lab)')) then S.notify(src, _T('Você não tem papel de teste.'), 'error') return nil end
    local fala
    for _, x in ipairs(t) do
        if not dito[x[1]] then
            if todos or x[1]:sub(1, 3) == 'ad_' then dito[x[1]] = true end   -- aditivo nao muda mais: fala uma vez so
            fala = x[2]
            break
        end
    end
    return _T('Puxa para o %s. %s'):format(NOME_TOM[tom], fala or (#t > 0 and _T('O papel não mostra mais nada.') or _T('Está no ponto: agora é com o fogo.')))
end
--- usar a tira do inventario: testa a mistura ja pronta, um defeito por tira
function S.labUsarPapel(src)
    local s
    for _, x in ipairs(W:FindAllItems(src, 'd11_drogas_lab_mistura') or {}) do if (x.metadata or {}).ing then s = x break end end
    if not s then S.notify(src, _T('Pingue o papel numa mistura: no béquer, durante a mistura (G), ou numa pronta no bolso.'), 'error') return false end
    local m = S.labT.copia(s.metadata)
    local ing = json.decode(m.ing) or {}
    local dito = {}
    for q in tostring(m.dito or ''):gmatch('[%w_]+') do dito[q] = true end
    local txt = S.labTestar(src, ing.ml or {}, ing.ad or {}, dito, true)
    if not txt then return false end
    local l = {} for q in pairs(dito) do l[#l + 1] = q end
    table.sort(l)
    m.dito = table.concat(l, ' ')
    W:SetItemMetadata(s.addr, m, { replace = true })
    S.notify(src, txt, 'info')
    S.labNota(src, m.lote, { papel = txt })
    return false
end

-- ------------------------------------------------------------------ banco e admin
local function gravar(R) MySQL.query.await('INSERT INTO `d11_drogas_receitas` (`id`, `dados`) VALUES (1, ?) ON DUPLICATE KEY UPDATE `dados` = VALUES(`dados`)', { json.encode(R) }) end
function S.labCarregarReceitas()
    MySQL.query.await('CREATE TABLE IF NOT EXISTS `d11_drogas_receitas` (`id` TINYINT NOT NULL PRIMARY KEY, `dados` TEXT NOT NULL)')
    local l = (MySQL.query.await('SELECT `dados` FROM `d11_drogas_receitas` WHERE `id` = 1') or {})[1]
    local R, novo = S.labSortear(S.rng, l and json.decode(l.dados) or nil)
    if novo then gravar(R) print(_T('[d11_drogas] lab: receitas deste servidor sorteadas e guardadas')) end
    S.labReceitas = R
end
Whip.register(function()
    local ok, err = pcall(S.labCarregarReceitas)
    if not ok then print(_T('[d11_drogas] lab: receitas nao carregaram, o lab fica fechado: ') .. tostring(err)) end
end)
RegisterCommand('drogasreceitas', function(src, args)
    if src ~= 0 and not IsPlayerAceAllowed(src, C.Admin) then return end
    local function diz(t, k) if src == 0 then print('[d11_drogas] ' .. t) else S.notify(src, t, k) end end
    if args[1] == 'sortear' then
        if args[2] ~= 'confirmo' then return diz(_T('Isso troca as 5 receitas: o que os jogadores anotaram deixa de valer. Para fazer: /drogasreceitas sortear confirmo'), 'error') end
        local R = S.labSortear(S.rng)
        gravar(R)
        S.labReceitas = R
        return diz(_T('Receitas novas sorteadas.'), 'success')
    end
    local r = src ~= 0 and args[1] == 'ver' and S.labReceitas and S.labReceitas[args[2] or '']
    if not r then return diz(_T('Use: /drogasreceitas ver rosa (azul, lilas, dourado, neon) ou /drogasreceitas sortear'), 'error') end
    local ml = { solvente = r.volume - r.k7, k7 = r.k7 }
    for c, v in pairs(r.cor) do ml[c] = v end
    S.labPostit(src, 'admin:' .. args[2], S.labEscrever('Ideal: ' .. NOME_TOM[args[2]], { ml = ml, ad = r.ad, temp = r.temp, min = r.min }))
end, false)
