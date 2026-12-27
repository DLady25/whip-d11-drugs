-- d11_drogas: regras puras (sem natives, sem whip): crescimento da planta, varal e pote calculados pelo TEMPO.
-- Testaveis fora do jogo: lua tests/logic_spec.lua. Tudo em segundos (os.time()).
Drogas = Drogas or {}
local L = {}
Drogas.L = L

local function clamp(v, a, b) if v < a then return a elseif v > b then return b end return v end
L.clamp = clamp

function L.faixa(q)
    for _, f in ipairs(Drogas.Config.Faixas) do if q >= f[1] then return f[2] end end
    return _T('Prensado')
end

-- Genetica: 6 letras de G/Y/H/W/X. O que cada uma faz: C.Genes (spec §23.6).
local LETRAS = { 'G', 'Y', 'H', 'W', 'X' }
function L.genetica(rng)
    local t = {}
    for i = 1, 6 do t[i] = LETRAS[rng(1, #LETRAS)] end
    return table.concat(t)
end

--- So o que as letras somam: { vel, buds, agua, praga (fracao), q (pontos) }
function L.efeitoGen(gen)
    local t = { vel = 0, buds = 0, agua = 0, praga = 0, q = 0 }
    for x in tostring(gen or ''):gmatch('.') do
        for k, v in pairs(Drogas.Config.Genes[x] or {}) do t[k] = t[k] + v end
    end
    return t
end
--- Cepa + letras: multiplicadores vel, buds, agua, praga e a qualidade somada q.
function L.jeito(cepa, gen)
    local X, t = Drogas.Config.Cepas[cepa] or Drogas.Config.Cepas.og_kush, L.efeitoGen(gen)
    for _, k in ipairs({ 'vel', 'buds', 'agua', 'praga' }) do t[k] = X[k] * (1 + t[k]) end
    return t
end
--- Buds de um galho: n sorteado vezes o jeito; a fracao que sobra vira chance de mais 1.
--- gen: as letras, ou o numero que o galho guarda (L.rende, em %).
function L.budsGalho(n, cepa, gen, rng)
    local mais = type(gen) == 'number' and gen / 100 or L.efeitoGen(gen).buds
    local x = n * (Drogas.Config.Cepas[cepa] or Drogas.Config.Cepas.og_kush).buds * (1 + mais) + 1e-9
    local i = math.floor(x)
    return math.max(1, i + (rng() < x - i - 1e-6 and 1 or 0))
end

-- Sexo: regular 50/50 (escondido ate a pre-floracao); feminizada e sempre femea.
function L.sortearSexo(rng, fem) if fem then return 'F' end return rng() < 0.5 and 'F' or 'M' end

--- Semente nova. fem: true/false forca o tipo; nil sorteia (C.Planta.feminizada). Letras e sexo so sao sorteados ao plantar
--- (L.nascer): a semente guarda so de onde veio, e as iguais empilham (spec §23.10). mae + pai = cruzamento; sem eles, comum.
function L.novaSemente(rng, cepa, fem, mae, pai)
    local C = Drogas.Config
    cepa = cepa and C.Cepas[cepa] and cepa or C.CepaOrdem[rng(1, #C.CepaOrdem)]
    if fem == nil then fem = rng() < C.Planta.feminizada end
    return L.metaSemente({ cepa = cepa, fem = fem, mae = mae, pai = pai })
end

--- Metadata da semente. A de antes da 0.23 ja vinha com letras sorteadas: continuam valendo e aparecem no item.
function L.metaSemente(s)
    local C, cruzada = Drogas.Config, s.mae and s.pai and true or false
    local cepa = C.Cepas[s.cepa] and s.cepa or 'og_kush'
    local gen = not cruzada and s.gen or nil
    return { cepa = cepa, cepaNome = C.Cepas[cepa].label, fem = s.fem == true, tipoNome = s.fem and _T('Feminizada') or 'Regular',
        mae = cruzada and s.mae or nil, pai = cruzada and s.pai or nil, gen = gen, comum = not cruzada and not gen or nil,
        genNome = cruzada and s.mae .. ' x ' .. s.pai or gen or _T('Comum') }
end

--- O que tirar do inventario para gastar exatamente esta semente.
function L.filtroSemente(m)
    if m.mae and m.pai then return { fem = m.fem == true, mae = m.mae, pai = m.pai } end
    if m.gen then return { gen = m.gen } end
    return { fem = m.fem == true, comum = true }
end

--- Plantou: agora sorteia as letras e o sexo.
function L.nascer(rng, m)
    return { cepa = Drogas.Config.Cepas[m.cepa] and m.cepa or 'og_kush', fem = m.fem == true, sexo = L.sortearSexo(rng, m.fem),
        gen = m.mae and m.pai and L.cruzar(m.mae, m.pai, rng) or m.gen or L.genetica(rng) }
end

--- Quanto as letras da planta somam nos buds do galho, em %. O galho guarda so isto: galhos de plantas diferentes empilham.
function L.rende(gen) return math.floor(L.efeitoGen(gen).buds * 100 + 0.5) end

-- Empilhar (spec §23.10): galhos, buds, saquinhos, baseados, tijolos e resina que o jogador ve como iguais (cepa, faixa de qualidade, cura) viram uma pilha so,
-- com a media das notas. Devolve a chave do grupo e a metadata limpa.
function L.pilha(tipo, m)
    local q = tonumber(m.q) or 50
    local t = { cepa = m.cepa, cepaNome = m.cepaNome, cor = m.cor, q = q, qNome = L.faixa(q) }
    if tipo == 'bud' then
        t.curado, t.cura = m.curado == true, m.curado ~= true and m.cura or nil
        t.curaNome = t.curado and _T('Curado') or L.textoCura(Drogas.item('bud', m.cepa), t.cura or 0)
        return ('%s|%s|%s'):format(t.qNome, tostring(t.curado), tostring(t.cura)), t
    end
    if tipo == 'saco_35g' then t.pesoNome = _T('3,5 g') end
    if tipo == 'galho' or tipo == 'galho_seco' then t.rende = tonumber(m.rende) or L.rende(m.gen) end
    return t.qNome, t
end

--- lista: { { m = metadata limpa, n } } de um grupo -> a metadata de todos
function L.mediaPilha(lista)
    local t, n, q, r = {}, 0, 0, 0
    for k, v in pairs(lista[1].m) do t[k] = v end
    for _, x in ipairs(lista) do n, q, r = n + x.n, q + x.m.q * x.n, r + (x.m.rende or 0) * x.n end
    t.q = math.floor(q / n + 0.5)
    if t.rende then t.rende = math.floor(r / n + 0.5) end
    return t
end

--- Bandeja do separador (spec §23.11): { { cepa, q, n }, ... }. Poe n buds; mesma cepa e faixa junta com a media.
function L.bandejaPor(b, cepa, q, n)
    if n <= 0 then return b end
    for _, x in ipairs(b) do
        if x.cepa == cepa and L.faixa(x.q) == L.faixa(q) then
            x.q, x.n = math.floor((x.q * x.n + q * n) / (x.n + n) + 0.5), x.n + n
            return b
        end
    end
    b[#b + 1] = { cepa = cepa, q = q, n = n }
    return b
end
function L.bandejaTotal(b) local n = 0 for _, x in ipairs(b or {}) do n = n + x.n end return n end
--- O que aparece nela: ate `lugares` buds, na cor de cada cepa.
function L.bandejaCores(b, cabe, lugares)
    local t, soma = {}, 0
    for _, x in ipairs(b or {}) do
        soma = soma + x.n
        while #t < math.min(lugares, math.ceil(lugares * soma / cabe)) do t[#t + 1] = Drogas.Config.Cepas[x.cepa].cor end
    end
    return t
end

--- Cruzamento: cada letra vem da mae ou do pai (sorteio).
function L.cruzar(mae, pai, rng)
    mae, pai = tostring(mae or ''), tostring(pai or '')
    local t = {}
    for i = 1, 6 do
        local a, b = mae:sub(i, i), pai:sub(i, i)
        if a == '' then a = b end
        if b == '' then b = a end
        t[i] = (a == '' and 'G') or (rng() < 0.5 and a or b)
    end
    return table.concat(t)
end

-- ------------------------------------------------------------------ planta
-- luz: 'sol' (ar livre) | 'sombra' (lugar coberto: precisa de lampada UV, p.uv = tem uma ligada perto) | 'lampada'
-- (plantas de antes da 0.4, com lampada propria). escuro = desde quando esta sem luz; semluz = comecou a murchar.
-- p: { cepa, gen, terreno = 'terra'|'grama'|'seca'|'vaso' (C.Solo), adubada = usou Terra adubada, luz, plantada, atual, prog (0..1),
--      estufa (id do equip) e vaga, aberto = estufa montada na rua (nao abafa), desum = tem desumidificador perto,
--      agua, adubo, qsum, qn, seca, encharcado, praga (inicio de cada problema ou nil), morta (instante) }
-- Cultivo 2.0 (spec §13): sexo ('F'|'M'), fem, poda (nil = nao podou, 1 = acertou, 0 = errou), penal (q perdida em
-- poda/queima), pol (instante da polinizacao) + polGen (genetica do macho), prontaEm (instante em que ficou pronta).
function L.novaPlanta(semente, terreno, luz, agora)
    return { cepa = semente.cepa, gen = semente.gen, sexo = semente.sexo == 'M' and 'M' or 'F', fem = semente.fem == true,
        terreno = terreno, luz = luz, plantada = agora, atual = agora,
        prog = 0.0, agua = 60.0, adubo = 50.0, qsum = 0.0, qn = 0.0, penal = 0 }
end

--- Fase pela progressao: indice (1..5) e a definicao de C.Fases.
function L.fase(p)
    local F = Drogas.Config.Fases
    for i, f in ipairs(F) do if p.prog < f.ate then return i, f end end
    return #F, F[#F]
end
local function faseInicio(id)
    local F, ini = Drogas.Config.Fases, 0
    for _, f in ipairs(F) do if f.id == id then return ini end ini = f.ate end
    return 1
end
L.faseInicio = faseInicio

function L.sexoVisivel(p) return p.fem or p.prog >= faseInicio('prefloracao') end
function L.emFloracao(p) return not p.morta and p.prog >= faseInicio('floracao') end
function L.temPolen(p) return p.sexo == 'M' and L.emFloracao(p) end
local function naJanela(p, k)
    local J = Drogas.Config.Planta.corte
    return p.prog >= J[k] and p.prog < J.ate
end
function L.podavel(p) return not p.morta and p.poda == nil and naJanela(p, 'podar') end
-- Cortes: um de cada vez conforme ela cresce (C.Planta.corte): podar, depois a ponta, e a desfolha na floracao.
function L.topavel(p) return not p.morta and not p.topo and naJanela(p, 'topar') end
function L.desfolhavel(p) return p.sexo ~= 'M' and p.desf == nil and not p.morta and p.prog >= Drogas.Config.Planta.corte.desfolhar end
function L.aduboServe(p) return L.fase(p) >= 3 end

--- Femea em floracao + macho em floracao perto: fica polinizada (guarda a genetica do pai). true se mudou.
function L.polinizar(p, macho, agora)
    if p.sexo == 'M' or p.pol or not L.emFloracao(p) or not L.temPolen(macho) then return false end
    p.pol, p.polGen = agora, macho.gen
    return true
end

--- Polen na mao (spec §23.6): o jogador escolhe o pai. So antes de ficar pronta.
function L.polinizavel(p) return p.sexo ~= 'M' and not p.pol and L.emFloracao(p) and p.prog < 1 end
function L.polinizarCom(p, gen, agora)
    if not L.polinizavel(p) then return false end
    p.pol, p.polGen = agora, gen
    return true
end

--- Altura no chao (m) pelo progresso, sem saltos; 0 = so a cova. O macho para na altura dele.
function L.altura(p)
    local C = Drogas.Config
    local A, pr = C.Altura, p.prog
    if pr < A[1][1] then return 0 end
    local h = A[#A][2]
    for i = 2, #A do
        if pr <= A[i][1] then
            local a, b = A[i - 1], A[i]
            h = a[2] + (b[2] - a[2]) * (pr - a[1]) / (b[1] - a[1])
            break
        end
    end
    local veg = C.Props.alt[4]
    if p.sexo == 'M' and h > veg then   -- depois que o sexo aparece o macho cresce mais devagar, ate a altura dele
        h = veg + (h - veg) * (C.Props.macho[6] - veg) / (A[#A][2] - veg)
    end
    return h
end

--- O que o cliente desenha: i = indice do modelo (0 = so a terra; morta: 1 pequena, 2 grande), s = escala (0..1), macho a mostra.
function L.visual(p)
    local P = Drogas.Config.Props
    local h = L.altura(p)
    local f = 1.0   -- vaso: a mesma planta, menor
    if p.terreno == 'vaso' then
        f = P.escalaVaso
        if p.estufa and h > 0 then f = math.min(f, P.tetoEstufa / h) end
    end
    if p.morta then
        local k = h > P.morta[1][2] and 2 or 1
        return k, clamp(h / P.morta[k][2] * f, 0.15, 1.0), false
    end
    if h <= 0 then return 0, 1.0, false end
    if p.sexo == 'M' and L.sexoVisivel(p) and h > P.alt[4] - 0.001 then
        local k = L.emFloracao(p) and 6 or 5
        return k, clamp(h / P.macho[k] * f, 0.15, 1.0), true
    end
    for i, a in ipairs(P.alt) do
        if h <= a + 0.001 then return i, clamp(h / a * f, 0.15, 1.0), false end
    end
    return #P.alt, f, false
end

--- Agua na cova: 1 seca, 2 umida, 3 molhada.
--- Problema que aparece na planta: nil | 'seca'|'encharcado'|'praga'|'semluz', 1 (sinais) ou 2 (grave)
function L.doente(p, agora)
    local e, tipo = L.estadoPlanta(p, agora)
    if e == 'sinais' then return tipo, 1 elseif e == 'grave' then return tipo, 2 end
end
function L.covaNivel(p) if p.agua < 30 then return 1 elseif p.agua < 70 then return 2 end return 3 end

function L.temLuz(p) return p.luz ~= 'sombra' or p.uv == true end

function L.problema(p)
    local ini, tipo
    for _, k in ipairs({ 'seca', 'encharcado', 'praga', 'semluz' }) do
        if p[k] and (not ini or p[k] < ini) then ini, tipo = p[k], k end
    end
    return ini, tipo
end

-- 'ok' | 'sinais' | 'grave' | 'morta'
function L.estadoPlanta(p, agora)
    if p.morta then return 'morta' end
    local ini, tipo = L.problema(p)
    if not ini then return 'ok' end
    local T = Drogas.Config.Tempo
    local idade = agora - ini
    if idade < T.sinais then return 'sinais', tipo end
    if idade < T.sinais + T.grave then return 'grave', tipo end
    return 'morta', tipo
end

-- A terra molhou: a planta seca melhora por partes (grave -> sinais -> boa).
local function curaSeca(p, agora)
    local C, T = Drogas.Config.Planta, Drogas.Config.Tempo
    if not p.seca or p.agua < C.secaMeio then return end
    if p.agua >= C.secaSai then p.seca = nil elseif agora - p.seca >= T.sinais then p.seca = agora - T.sinais // 2 end
end

local function qualidadePasso(p, nivel)
    local q = 60
    if p.agua >= 30 and p.agua <= 90 then q = q + 12 end
    if p.adubo >= 30 or not L.aduboServe(p) then q = q + 12 end   -- adubo so conta no vegetativo e na floracao
    if nivel == 'sinais' then q = q - 15 elseif nivel == 'grave' then q = q - 35 end
    return clamp(q, 0, 100)
end

--- Avanca a planta ate `agora`, em passos de 60 s. rng() -> 0..1. Devolve a propria planta.
function L.simular(p, agora, rng)
    local C, T = Drogas.Config.Planta, Drogas.Config.Tempo
    if p.morta then return p end
    local J = L.jeito(p.cepa, p.gen)
    if agora - p.atual > 7 * 86400 then p.atual = agora - 7 * 86400 end
    if p.prog >= 1 and not p.prontaEm then p.prontaEm = p.atual end   -- plantas de antes do Cultivo 2.0
    while p.atual < agora do
        local dt = math.min(60, agora - p.atual)
        p.agua = math.max(0, p.agua - 100 * dt / T.aguaAcaba * J.agua)
        p.adubo = math.max(0, p.adubo - 100 * dt / T.aduboAcaba)
        if p.agua <= 0 then p.seca = p.seca or p.atual else curaSeca(p, p.atual) end
        if p.encharcado and p.agua < 60 then p.encharcado = nil end
        local luz = L.temLuz(p) or p.prog >= 1   -- pronta nao precisa mais de luz
        if luz then p.escuro, p.semluz = nil, nil
        else
            p.escuro = p.escuro or p.atual
            if not p.semluz and p.atual - p.escuro >= T.escuro then p.semluz = p.atual end
        end
        if not p.praga and p.prog >= 0.2 then
            local ar = p.luz == 'sombra' and (p.desum and C.pragaSeco or (not p.aberto and C.pragaUmido)) or 1
            local ch = C.pragaPorMin * J.praga * dt / 60 * math.max(ar, luz and 0 or C.pragaSombra)
            if rng() < ch then p.praga = p.atual end
        end
        p.atual = p.atual + dt
        local nivel = L.estadoPlanta(p, p.atual)
        if nivel == 'morta' then p.morta = p.atual break end
        if p.prog < 1 and luz then
            local f = 1
            if p.agua < 15 or (p.adubo < 10 and L.aduboServe(p)) then f = f * 0.5 end
            if nivel ~= 'ok' then f = f * 0.5 end
            p.prog = math.min(1, p.prog + dt / T.crescer * J.vel * f)
            p.qsum, p.qn = p.qsum + qualidadePasso(p, nivel) * dt, p.qn + dt
            if p.prog >= 1 then p.prontaEm = p.prontaEm or p.atual end
        end
    end
    return p
end

--- Plantas regadas pelo mesmo reservatorio: andam juntas, de 60 em 60 s, porque dividem a agua. tq = { litros }.
--- A terra enche aos poucos (I.vazao % por segundo): p.enche = enchendo; os litros saem no comeco.
function L.simularGrupo(ps, tq, agora, rng)
    local I = Drogas.Config.Irriga
    local t = agora
    for _, p in ipairs(ps) do if not p.morta then t = math.min(t, math.max(p.atual, agora - 7 * 86400)) end end
    while t < agora do
        t = math.min(agora, t + 60)
        for _, p in ipairs(ps) do
            local antes = p.atual
            L.simular(p, t, rng)
            if p.enche and not p.morta then
                p.agua = math.max(p.agua, math.min(I.ate + 0.0, p.agua + I.vazao * math.max(0, math.min(60, t - antes))))
                curaSeca(p, t)
                if p.agua >= I.ate then p.enche = nil end
            elseif not p.morta and p.agua < I.abaixo and tq.litros >= I.litros then
                p.enche = true
                tq.litros = tq.litros - I.litros
            end
        end
    end
end

function L.estagio(p) return (L.fase(p)) end
--- Solo da planta (C.Solo). Terra adubada na cova = solo bom.
function L.solo(p) return not p.adubada and Drogas.Config.Solo[p.terreno] or Drogas.Config.Solo.terra end
function L.qualidade(p) return math.max(0, math.floor((p.qn > 0 and p.qsum / p.qn or 50) * L.solo(p).k + L.efeitoGen(p.gen).q + 0.5)) end
--- Pronta para colher buds (so femea). O macho da polen (L.temPolen).
function L.pronta(p) return not p.morta and p.prog >= 1 and p.sexo ~= 'M' end

--- Ponto de colheita: 'cedo' | 'ponto' | 'passou', mais segundos (falta para sair do ponto) ou q perdida.
function L.ponto(p, agora)
    local T = Drogas.Config.Tempo
    if not L.pronta(p) or not p.prontaEm then return 'cedo', 0 end
    local t = agora - p.prontaEm
    if t < T.pontoColheita then return 'ponto', T.pontoColheita - t end
    return 'passou', math.min(T.passouMax, math.floor((t - T.pontoColheita) / T.passouPasso) + 1)
end

--- Nota na colheita: media do cultivo - poda/queima - polinizada - passou do ponto.
function L.qualidadeColheita(p, agora)
    local C = Drogas.Config.Planta
    local q = L.qualidade(p) - (p.penal or 0) + (p.desf or 0)
    if p.pol then q = q - C.polQ end
    local e, n = L.ponto(p, agora)
    if e == 'passou' then q = q - n end
    return clamp(math.floor(q), 0, 100)
end

--- Poda (so no vegetativo, uma vez). acertou: +1 galho na colheita; errou: -q.
function L.podar(p, acertou)
    if not L.podavel(p) then return false end
    p.poda = acertou and 1 or 0
    if not acertou then p.penal = (p.penal or 0) + Drogas.Config.Planta.podaErro end
    return true
end
--- Cortar a ponta: +galho na colheita, atrasa o crescimento (sem voltar de fase).
function L.topar(p)
    if not L.topavel(p) then return false end
    p.topo = true
    p.prog = math.max(faseInicio(({ L.fase(p) })[2].id), p.prog - Drogas.Config.Planta.topoAtraso)
    return true
end
--- Desfolha: erros = buds cortados por engano. p.desf guarda a nota que ela soma (pode ser negativa).
function L.desfolhar(p, erros)
    if not L.desfolhavel(p) then return false end
    local C = Drogas.Config.Planta
    p.desf = C.desfolhaQ - C.desfolhaErro * clamp(erros, 0, C.desfolhaMaxErros)
    return true
end
--- Maquina de resina. s = { T = graus no visor, t, bom, quente, seg = s seguidos quente }. zona = a do minigame Corte: off, under, in, over.
function L.calorNovo(X) return { T = X.ambiente, t = 0.0, bom = 0.0, quente = 0.0, seg = 0.0 } end
function L.calor(X, s, zona, dt)
    s.t = s.t + dt
    s.T = s.T + ((X.graus[zona] or X.ambiente) - s.T) * (1.0 - math.exp(-dt / X.demora))
    if s.T >= X.morna then s.morna = true end
    if zona == 'in' then s.bom = s.bom + dt end
    if zona == 'over' then s.quente, s.seg = s.quente + dt, s.seg + dt else s.seg = 0.0 end
    return s
end
--- Resultado: gramas (0 = queimou), qualidade perdida, e como foi ('certa', 'fria', 'quente', 'queimou'). fim = 'pronto', 'tempo' ou 'queimou'; corte = ms do jogo.
function L.calorFim(X, s, fim, corte)
    if fim == 'queimou' then return 0, 0, 'queimou' end
    if fim ~= 'pronto' or s.bom * 1000 < corte * X.minimo then return 1, 0, 'fria' end
    if s.quente > X.quente * (s.bom + s.quente) then return 2, X.penal, 'quente' end
    return 2, 0, 'certa'
end

-- Colheita (spec §23.12): a planta tem C.Planta.ramos pedacos para cortar (1 = a ponta, 2..13 = pares de galhos do modelo) e da n itens Galho,
-- espalhados pelos cortes. v[i] = 1 ainda na planta, 0 cortado.
function L.ramosColheita()
    local v = {}
    for i = 1, Drogas.Config.Planta.ramos do v[i] = 1 end
    return v
end
-- Itens que ja sairam depois de `cortes` cortes: o ultimo corte sempre completa n.
function L.galhosAte(cortes, n) return math.floor(cortes * n / Drogas.Config.Planta.ramos) end
-- O que ja foi cortado, para desenhar (Drogas.camadas). v = pedacos da colheita, ou nil.
function L.cortes(p, v)
    local k = (p.poda ~= nil and 's' or '') .. (p.topo and 't' or '') .. (p.desf ~= nil and 'f' or '')
    if v then
        k = k .. 'n'
        for i, falta in ipairs(v) do if falta <= 0 then k = k .. ('%x'):format(i - 1) end end
    end
    return k ~= '' and k or nil
end
function L.faltaCrescer(p)
    return math.max(0, math.ceil((1 - p.prog) * Drogas.Config.Tempo.crescer / L.jeito(p.cepa, p.gen).vel))
end

-- Regar `pct` de agua (gradual). Passar de encharcaAcima encharca (sinal); tira a seca. true = encharcou agora.
function L.regar(p, agora, pct)
    local C, antes = Drogas.Config.Planta, p.encharcado
    p.agua = clamp(p.agua + pct, 0.0, 100.0)
    if p.agua > C.encharcaAcima then p.encharcado = antes or agora end
    curaSeca(p, agora)
    return p.encharcado ~= nil and antes == nil
end
--- Adubar. Na germinacao/muda queima as pontas (-q, sinal no cartao); devolve true se queimou.
function L.adubar(p, agora)
    p.adubo = 100.0
    if L.aduboServe(p) then return false end
    p.penal, p.queimou = (p.penal or 0) + Drogas.Config.Planta.queima, agora or p.atual
    return true
end
function L.tratar(p) p.praga = nil end

--- Galhos na colheita. pronta: base sorteada (+ grama); antes do fim: proporcional, metade.
function L.galhosColheita(p, rng)
    local C = Drogas.Config.Planta
    if p.sexo == 'M' then return 0 end
    local n = rng(C.galhos[1], C.galhos[2])
    if p.terreno == 'grama' and rng() < C.gramaBonus * n then n = n + 1 end
    if p.poda == 1 then n = n + C.poda end
    if p.topo then n = n + C.topo end
    if not L.pronta(p) then n = math.floor(n * p.prog * 0.5) end
    if p.pol then n = math.max(1, math.ceil(n * C.polGalhos)) end
    return n
end

-- ------------------------------------------------------------------ varal (um gancho)
-- g: { cepa, gen, q, origem, em (pendurado), virado (instante ou nil), mofoPenal }
function L.tempoVaral(localVaral, desum)
    local V = Drogas.Config.Tempo.varal
    if localVaral == 'casa' then return desum and V.seco or V.casa end
    return V.rua
end

--- O tempo do varal mudou no meio (ligou/desligou desumidificador): mexe no `em` para o galho continuar de onde estava.
--- Secando: mesma porcentagem. Passou da hora de virar, ou ja seco: o tempo passado continua o mesmo.
function L.trocarTempo(g, agora, velho, novo)
    local T = Drogas.Config.Tempo
    local t, fim = agora - g.em, T.virar[2] * velho
    local n
    if not g.virado and t > fim then n = T.virar[2] * novo + (t - fim)
    elseif t >= velho then n = novo + (t - velho)
    else n = t * novo / velho end
    g.em = agora - math.floor(n + 0.5)
end

-- ------------------------------------------------------------------ estufa: do prop para o mundo e de volta
function L.girar(x, y, h)
    local r = math.rad(h or 0.0)
    local c, s = math.cos(r), math.sin(r)
    return x * c - y * s, x * s + y * c
end
--- Bandeja de bolar (spec §23.8.0): o produto pedido, a nota de um bud nele e de que lado dela esta o jogador
--- (dx, dy = jogador - bandeja, no mundo; true = do lado de tras, +y).
--- Recipientes que saem de n pecas, e quantos itens cada um vale: com pitadas, 1 peca enche varios.
function L.recipientes(P, n) return n // P.buds * (P.pitadas or 1), P.pitadas and 1 or P.rende end
function L.produto(id) for _, p in ipairs(Drogas.Config.Bandeja.produtos) do if p.id == id then return p end end end
function L.notaBud(q, curado) return math.max(0, (tonumber(q) or 50) - (curado and 0 or Drogas.Config.Bandeja.semCura)) end
function L.ladoMesa(h, dx, dy) local _, y = L.girar(dx, dy, -(h or 0.0)) return y > 0 end
--- Onde o cursor (0..1 na tela) toca o plano da altura z. c = camera, a = para onde ela olha, fov vertical em graus, asp = largura / altura.
function L.cursorNoPlano(c, a, fov, asp, mx, my, z)
    local fx, fy, fz = a.x - c.x, a.y - c.y, a.z - c.z
    local n = math.sqrt(fx * fx + fy * fy + fz * fz) fx, fy, fz = fx / n, fy / n, fz / n
    local rx, ry = fy, -fx   -- direita = frente x cima
    n = math.sqrt(rx * rx + ry * ry) rx, ry = rx / n, ry / n
    local ux, uy, uz = ry * fz, -rx * fz, rx * fy - ry * fx   -- cima da camera = direita x frente
    local t = math.tan(math.rad(fov) / 2)
    local h, v = (mx * 2.0 - 1.0) * t * asp, (1.0 - my * 2.0) * t
    local dx, dy, dz = fx + rx * h + ux * v, fy + ry * h + uy * v, fz + uz * v
    if dz > -0.01 then return nil end
    local k = (z - c.z) / dz
    return c.x + dx * k, c.y + dy * k
end
--- Mundo <-> bandeja. b = { x, y, z, h } (h ja com o lado do jogador).
function L.naBandeja(b, x, y) return L.girar(x - b.x, y - b.y, -b.h) end
function L.daBandeja(b, x, y) local gx, gy = L.girar(x, y, b.h) return b.x + gx, b.y + gy end
--- Lampada: onde o meio do feixe toca o chao, a partir do pe do tripe. h = giro do tripe, m = { g, i } em graus.
function L.feixe(X, h, m)
    local d = X.eixo.frente + X.eixo.z * math.tan(math.rad(m.i))
    return L.girar(0.0, -d, h + m.g)
end
--- O contrario: a mira { g, i } que leva o feixe ao ponto (dx, dy). Longe demais: para no limite. Em cima do tripe: fica o giro `g`.
function L.mirarEm(X, h, dx, dy, g)
    local d = math.sqrt(dx * dx + dy * dy)
    if d > 0.10 then g = math.floor(math.deg(math.atan(dx, -dy)) - h + 0.5) % 360 end
    local i = math.deg(math.atan(math.max(0.0, d - X.eixo.frente), X.eixo.z))
    return { g = g, i = math.floor(math.min(X.maxInclina, i) + 0.5) }
end

--- Varal: gancho i -> haste (-1 frente, 1 tras) e coluna de 1 a n (n = ganchos por haste).
function L.gancho(i, total)
    local n = total // 2
    return i <= n and -1 or 1, (i - 1) % n + 1, n
end

--- O ponto (dx, dy, dz a partir do centro da estufa) esta dentro dela? folga = m a mais em volta.
function L.dentroEstufa(X, h, dx, dy, dz, folga)
    local x, y = L.girar(dx, dy, -(h or 0.0))
    return math.abs(x) <= X.larg / 2 + folga and math.abs(y) <= X.prof / 2 + folga and dz >= -0.6 and dz <= X.alto + 0.3
end

-- ------------------------------------------------------------------ area no chao: grade quadrada recortada no circulo
--- chao(x, y, ref) devolve a altura do chao ali (ref = altura do vizinho ja medido). Tudo em metros, a partir do centro.
--- Volta linhas { a, b, borda 0..1 }, cheios { a, b, c, d } (a volta vista de cima, contra o relogio) e aro { fora, dentro }.
function L.grade(raio, chao)
    local cel = math.max(0.25, math.min(0.9, raio / 8))
    local n, pts, ordem = math.floor(raio / cel), {}, {}
    local function key(i, j) return i * 1000 + j end
    for i = -n, n do for j = -n, n do
        if (i * i + j * j) * cel * cel < raio * raio then ordem[#ordem + 1] = { i, j, i * i + j * j } end
    end end
    table.sort(ordem, function(a, b) return a[3] < b[3] or (a[3] == b[3] and key(a[1], a[2]) < key(b[1], b[2])) end)
    for _, o in ipairs(ordem) do   -- do centro para fora: cada ponto parte da altura do vizinho de dentro (acompanha ladeira)
        local i, j = o[1], o[2]
        local v
        if math.abs(i) >= math.abs(j) then v = pts[key(i - (i > 0 and 1 or i < 0 and -1 or 0), j)] else v = pts[key(i, j - (j > 0 and 1 or -1))] end
        local x, y = i * cel, j * cel
        pts[key(i, j)] = { x = x, y = y, z = chao(x, y, v and v.z or 0.0) }
    end
    local function perto(x, y)   -- altura do ponto da grade mais perto, para o lado de dentro
        local function dentro(q) q = q * 0.999 / cel return q >= 0 and math.floor(q) or math.ceil(q) end   -- 0,999: em cima do circulo nao ha ponto
        local p = pts[key(dentro(x), dentro(y))]
        return p.z
    end
    local function medir(x, y) return { x = x, y = y, z = chao(x, y, perto(x, y)) } end
    local linhas, cheios, aro = {}, {}, {}
    local function linha(a, b)
        if math.abs(a.z - b.z) > 1.0 then return end   -- degrau alto (beira de muro): nao risca no ar
        linhas[#linhas + 1] = { a, b, math.min(1.0, math.sqrt(((a.x + b.x) / 2) ^ 2 + ((a.y + b.y) / 2) ^ 2) / raio) }
    end
    for _, o in ipairs(ordem) do
        local i, j = o[1], o[2]
        local a = pts[key(i, j)]
        for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
            local b = pts[key(i + d[1], j + d[2])]
            if b then
                if d[1] + d[2] > 0 then linha(a, b) end
            else   -- a linha termina em cima do circulo
                local x = d[1] ~= 0 and d[1] * math.sqrt(raio * raio - a.y * a.y) or a.x
                local y = d[2] ~= 0 and d[2] * math.sqrt(raio * raio - a.x * a.x) or a.y
                linha(a, medir(x, y))
            end
        end
    end
    local borda = {}   -- cantos de fora puxados para o circulo, para o fundo fechar redondo
    local function canto(i, j)
        local k = key(i, j)
        if pts[k] then return pts[k], true end
        if not borda[k] then
            local x, y = i * cel, j * cel
            local f = raio / math.sqrt(x * x + y * y)
            borda[k] = medir(x * f, y * f)
        end
        return borda[k], false
    end
    for i = -n - 1, n do for j = -n - 1, n do
        if pts[key(i, j)] or pts[key(i + 1, j)] or pts[key(i + 1, j + 1)] or pts[key(i, j + 1)] then
            local q = { (canto(i, j)), (canto(i + 1, j)), (canto(i + 1, j + 1)), (canto(i, j + 1)) }
            local alto, baixo = math.max(q[1].z, q[2].z, q[3].z, q[4].z), math.min(q[1].z, q[2].z, q[3].z, q[4].z)
            if alto - baixo <= 1.0 then cheios[#cheios + 1] = q end
        end
    end end
    local m = math.max(32, math.min(72, math.floor(raio * 9)))
    for k = 0, m - 1 do
        local a = 2 * math.pi * k / m
        local f = medir(math.cos(a) * raio, math.sin(a) * raio)
        aro[k + 1] = { f, { x = f.x * (1 - 0.05 / raio), y = f.y * (1 - 0.05 / raio), z = f.z } }
    end
    return { linhas = linhas, cheios = cheios, aro = aro }
end

-- ------------------------------------------------------------------ mangueira: onde cada ponta encosta (x, y, z somados a origem)
--- Vaso: na beirada, do lado do reservatorio. Irrigador: na entrada do pe. Estufa: no respiro lateral mais perto (ver tools/drogas/estufa.py).
function L.pontaAlvo(tipo, X, h, dx, dy)   -- dx, dy: do alvo ate o reservatorio
    if tipo == 'estufa' then
        local lx = L.girar(dx, dy, -(h or 0.0))
        local lado = lx >= 0 and 1 or -1
        local x, y = L.girar(lado * (X.larg / 2 + 0.02), X.prof / 2 - 0.11, h)
        return x, y, 0.36, lado
    elseif tipo == 'aspersor' then
        local x, y = L.girar(0.0, 0.085, h or 0.0)   -- entrada no pe da torrinha
        return x, y, 0.055
    end
    local d = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    return dx / d * 0.21, dy / d * 0.21, 0.48
end

-- 'secando' | 'virar' | 'sinais' | 'grave' | 'mofado' | 'seco' | 'ressecando', mais info
function L.estadoGancho(g, agora, tseca)
    local T = Drogas.Config.Tempo
    local t = agora - g.em
    local ini, fim = T.virar[1] * tseca, T.virar[2] * tseca
    if not g.virado and t > fim then
        local idade = t - fim
        if idade < T.sinais then return 'sinais' end
        if idade < T.sinais + T.grave then return 'grave' end
        return 'mofado'
    end
    if t < tseca then
        if not g.virado and t >= ini then return 'virar' end
        return 'secando', (tseca - t)
    end
    if t < tseca + T.ponto then return 'seco' end
    return 'ressecando', math.floor((t - tseca - T.ponto) / T.resseca)
end

--- Virar o galho: na janela +5 q; com sinal de mofo salva; grave salva com -10.
function L.virar(g, agora, tseca, acertou)
    local e = L.estadoGancho(g, agora, tseca)
    if e == 'virar' then g.q = clamp(g.q + (acertou and 5 or 0), 0, 100)
    elseif e == 'sinais' then g.q = clamp(g.q - (acertou and 0 or 5), 0, 100)
    elseif e == 'grave' then g.q = clamp(g.q - (acertou and 10 or 15), 0, 100)
    else return false end
    g.virado = agora
    return true
end

--- Qualidade do galho ao tirar do varal (nil = mofado, perdido; false = ainda nao secou).
function L.tirarGancho(g, agora, tseca)
    local e, n = L.estadoGancho(g, agora, tseca)
    if e == 'mofado' then return nil end
    if e == 'seco' then return g.q end
    if e == 'ressecando' then return clamp(g.q - math.min(30, n), 0, 100) end
    return false
end

-- ------------------------------------------------------------------ pote (spec §23.7)
-- O pote e um bau: metadata.dentro = lista de { s = slot, i = item, n = quantos, m = metadata do bud, em = quando comecou a
-- curar (nil = ja curado) }. O relogio fica no pote e nao no bud: o bud so mostra quanto ja andou (`cura`, em %), entao pode
-- sair no meio e continuar depois de onde parou, e buds iguais empilham.
local function tempoCura(item)
    local _, cepa = Drogas.itemCepa(item)
    return (Drogas.Config.Cepas[cepa] or Drogas.Config.Cepas.og_kush).cura
end

function L.duracao(seg)   -- 5400 -> '1 h 30 min'
    local min = math.max(1, math.ceil(seg / 60))
    local h, r = min // 60, min % 60
    if h == 0 then return r .. ' min' end
    return r == 0 and h .. ' h' or ('%d h %d min'):format(h, r)
end

function L.textoCura(item, pct)
    local falta = L.duracao(tempoCura(item) * (100 - pct) / 100)
    return pct > 0 and _T('%d%%, faltam %s'):format(pct, falta) or _T('Sem cura: %s no pote'):format(falta)
end

-- o bud como ele esta agora
local function budAgora(e, agora)
    local P, m = Drogas.Config.Pote, {}
    for k, v in pairs(e.m or {}) do m[k] = v end
    if m.curado == true then return m end
    local pct = tonumber(m.cura) or 0
    if e.em then pct = clamp(math.floor((agora - e.em) * 100 / tempoCura(e.i) / P.passo) * P.passo, 0, 100) end
    if pct >= 100 then
        m.q = clamp((tonumber(m.q) or 50) + P.ganho, 0, 100)
        m.qNome, m.curado, m.curaNome, m.cura = L.faixa(m.q), true, _T('Curado'), nil
    else
        m.curado, m.cura, m.curaNome = false, pct > 0 and pct or nil, L.textoCura(e.i, pct)
    end
    return m
end

-- pote de antes da 0.22.0 (uma cepa so, abrir a cada 30 min): vira uma pilha que comecou a curar quando ele foi fechado
local function dentroDe(meta)
    if type(meta.dentro) == 'table' then return meta.dentro end
    if not meta.desde or (tonumber(meta.buds) or 0) < 1 then return {} end
    return { { s = 1, i = Drogas.item('bud', meta.cepa), n = meta.buds, em = meta.desde, m = { cepa = meta.cepa, cepaNome = meta.cepaNome,
        gen = meta.gen, q = meta.q, qNome = L.faixa(tonumber(meta.q) or 50), cor = meta.cor, curado = false } } }
end

-- o que o painel mostra: { [slot] = { item, amount, metadata } }
function L.poteLer(meta, agora)
    local t = {}
    for _, e in pairs(dentroDe(meta or {})) do t[e.s] = { item = e.i, amount = e.n, metadata = budAgora(e, agora) } end
    return t
end

-- o que fica guardado no item depois de mexer. Bud que ja estava no pote mantem o relogio, mesmo se trocou de slot.
function L.poteGravar(meta, itens, agora)
    local C, velhos, novo = Drogas.Config, {}, {}
    for _, e in pairs(dentroDe(meta or {})) do velhos[#velhos + 1] = { e = e, m = budAgora(e, agora) } end
    for k, v in pairs(meta or {}) do novo[k] = v end
    for _, k in ipairs({ 'cepa', 'cepaNome', 'cor', 'gen', 'q', 'buds', 'desde', 'ult', 'arrotos', 'estadoNome', 'conteudo' }) do novo[k] = nil end
    local dentro, total, porCepa = {}, 0, {}
    for s = 1, C.Pote.slots do
        local x = itens[s] or itens[tostring(s)]
        if type(x) == 'table' and x.item then
            local m, n, em = x.metadata or {}, x.amount or 1, nil
            if m.curado ~= true then
                local pct = tonumber(m.cura) or 0
                for _, v in ipairs(velhos) do
                    if v.e.i == x.item and v.m.curado ~= true and v.m.gen == m.gen and v.m.q == m.q and (v.m.cura or 0) == pct
                        and (not em or v.e.s == s) then em = v.e.em end
                end
                em = em or math.floor(agora - tempoCura(x.item) * pct / 100)
            end
            dentro[#dentro + 1] = { s = s, i = x.item, n = n, m = m, em = em }
            total = total + n
            local _, cepa = Drogas.itemCepa(x.item)
            if cepa then porCepa[cepa] = (porCepa[cepa] or 0) + n end
        end
    end
    novo.dentro = dentro
    if total > 0 then
        local nomes, maior = {}, nil
        for _, cepa in ipairs(C.CepaOrdem) do
            if porCepa[cepa] then
                nomes[#nomes + 1] = C.Cepas[cepa].label
                if not maior or porCepa[cepa] > porCepa[maior] then maior = cepa end
            end
        end
        novo.cor = maior and C.Cepas[maior].cor or nil   -- a foto do pote e a da cepa que tem mais
        novo.conteudo = ('%d bud%s: %s'):format(total, total == 1 and '' or 's', table.concat(nomes, ', '))
    end
    return novo
end

function L.poteTotal(meta)
    local n = 0
    for _, e in pairs(dentroDe(meta or {})) do n = n + (e.n or 1) end
    return n
end

-- titulo do painel
function L.poteTitulo(meta, agora)
    local curando, prontos, falta = 0, 0, nil
    for _, e in pairs(dentroDe(meta or {})) do
        if budAgora(e, agora).curado then prontos = prontos + e.n
        else
            curando = curando + e.n
            local f = tempoCura(e.i) - (agora - (e.em or agora))
            if not falta or f < falta then falta = f end
        end
    end
    if curando == 0 then return prontos == 0 and _T('Pote de cura') or _T('Pote de cura: %d prontos'):format(prontos) end
    return _T('Pote de cura: %s em %s'):format(prontos > 0 and prontos .. _T(' prontos, mais') or 'pronto', L.duracao(falta))
end

L.NOMES = {
    ok = _T('Saudável'), sinais = _T('Sinais'), grave = _T('Grave'), morta = _T('Morta'),
    seca = _T('Folhas murchas: falta água'), encharcado = _T('Folhas amarelas: água demais (pare de regar)'),
    praga = _T('Manchas brancas e mosquinhas: praga (use fungicida)'),
    semluz = _T('Folhas caídas: falta luz (use uma lâmpada UV)'),
    secando = _T('Secando'), virar = _T('Virar agora'), mofado = _T('Mofado'), seco = _T('Seco: tirar'), ressecando = _T('Ressecando'),
    cedo = _T('Crescendo'), ponto = _T('No ponto: colha agora'), passou = _T('Passou do ponto'),
}

-- Prensa: em que segundo do clipe ela esta, `ms` depois de comecar a etapa n (1 = trabalhando, 2 = prensou, a alavanca volta).
-- x = 0..1, so para quem aperta o E: o quanto a alavanca ja desceu. Devolve: segundo, nome do trecho (mudou = toca de novo).
function L.prensaEm(A, ms, n, x)
    local s = math.max(0, ms) / 1000
    if n == 2 then return math.min(A.solta, (x and A.desce[2] or A.desce[1]) + s), 'solta' end
    if x then return A.desce[1] + (A.desce[2] - A.desce[1]) * x, 'aperta' end
    local chega, volta = A.chega[2] - A.chega[1], A.ajeita[2] - A.ajeita[1]
    if s < chega then return A.chega[1] + s, 'chega' end
    s = s - chega
    return A.ajeita[1] + s % volta, 'ajeita' .. math.floor(s / volta)
end
-- A alavanca de OUTRO jogador (0..1 do curso), `ms` depois de comecar a rodada rod: na 2 e na 3 ela primeiro sobe do fundo da
-- anterior; depois desce aos poucos, com o tranco de cada aperto. So visual: quem aperta e o servidor nao usam isto.
function L.prensaVista(P, rod, ms)
    local antes, t = P.fundo[rod - 1], math.max(0, ms)
    if antes then
        if t < P.volta then
            local k = t / P.volta
            return antes * (1.0 - k * k * (3.0 - 2.0 * k))
        end
        t = t - P.volta
    end
    local s = t / 1000
    return (P.fundo[rod] or 1.0) * (1.0 - math.exp(-s / 2.0)) * (0.93 - 0.05 * (s * 5.0 % 1.0))
end
-- Um quadro do aperto: rod = rodada (1, 2, 3...), x agora, dt em segundos, tocou = apertou o E neste quadro (perto do fim rende menos).
function L.apertar(P, rod, x, dt, tocou)
    if tocou then x = x + P.toque * (1.0 - 0.35 * x) end
    if x >= 1.0 then return 1.0 end
    return math.max(0.0, x - P.cai * P.mais ^ (rod - 1) * dt)
end
