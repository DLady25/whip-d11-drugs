-- Lab da Bala Gato: destilacao no lugar da chapa (D11, 2026-12-26; spec docs/SPEC-DROGAS-NIVEL2-LAB.md §28). Config, itens e contas puras.
-- A mistura vai para o balao, o fogareiro a gas evapora ela numa temperatura e o destilado pinga no bequer. O relogio e a hora real do servidor.
-- e.lab do fogareiro: { bot = % de gas, bal = { vida }, beq = { vida }, b = mistura no balao (metadata + cheio), d = andamento, on, temp, t0, m = destilado
-- pronto }. A temperatura ideal e os minutos de cada receita ficam SO no servidor (server/lab_receita.lua). Numeros provisorios.
local C, L = Drogas.Config, Drogas.L
local K = C.Lab

local D = {
    temp = { 40, 160 }, comeca = 90,         -- °C do botao; onde ele esta num fogareiro novo
    ideal = { 70, 120 }, minutos = { 20, 40 },   -- faixas do sorteio
    semTom = { temp = 90, min = 30 },        -- mistura sem receita (sem pigmento, ou de antes da quimica v2)
    folga = 2.0,                             -- °C de erro que nao custam nada
    abaixo = { ate = 25.0, lento = 0.5, nota = 0.35, rend = 0.15 },   -- `ate` °C abaixo da ideal: leva 1,5 vez o tempo e perde isto; mais frio nao evapora
    acima = { ate = 30.0, rapido = 1.0, nota = 1.0, rend = 0.70 },    -- `ate` °C acima: metade do tempo e perde isto; mais quente ferve e sobe
    sobe = { perde = 0.10, vida = 9.0 },     -- fervendo e subindo: parte da mistura que transborda e % do balao, por minuto
    gas = 1.0, gasExp = 1.5,                 -- % do botijao por minuto a 90 °C; quanto o fogo alto pesa
    cristais = { 6, 20 },                    -- por leva: o minimo e o maximo
    uso = { balao = 4.0, bequer = 5.0 },     -- % de vida por leva
    clareia = 0.35,                          -- o destilado sai mais claro que a mistura
    passo = 5,                               -- s entre as contas do servidor
    fluxo = 16.0, minEnche = 1200,           -- ml/s com o bequer todo virado; ms minimos da cena
    -- pecas (medidas do tools/drogas/destila.py), no espaco do fogareiro: frente = -y
    pecas = {
        botao = { 0.0560, -0.1018, 0.0352 }, botaoRot = -51.0, giro = 135.0,
        tela = { -0.0566, -0.1068, 0.0350 }, telaN = { 0.0, -0.629, 0.777 }, telaU = { 0.0, 0.777, 0.629 }, digito = { 0.0128, 0.0190, 0.0184 },
        balao = { 0.030, 0.010, 0.126 }, vapor = { -0.078, 0.052, 0.389 }, vaporSobe = 0.060, vaporGira = 28.0,
        fumaca = { 0.030, 0.010, 0.413 }, bico = { -0.173, -0.005, 0.098 }, bequer = { -0.185, -0.005, 0.0 }, botijao = { 0.250, 0.050, 0.0 },
    },
    -- balao por dentro, a partir do fundo dele: bola (raio e altura do meio), gargalo e boca
    vidro = { r = 0.0442, meio = 0.0438, fundo = 0.0018, boca = 0.215, gargalo = 0.0107, fora = 0.0130 },
}
K.destila = D
for _, a in ipairs({ 'encheu', 'temp', 'acende', 'apaga' }) do table.insert(K.quim.acoes, a) end

-- ------------------------------------------------------------------ itens
-- o fogareiro e o equipamento `lab_chapa` de antes (mesmo item, shared/lab.lua): quem ja tinha a chapa agora tem ele
local I = C.Itens
I.d11_drogas_lab_balao = { name = _T('Balão de destilação'), desc = _T('Vidro redondo de gargalo comprido. Vai no fogareiro e recebe a mistura. Fogo alto demais trinca.'), weight = 0.4, stack = false, maxStack = 1,
    metaFields = { { key = 'vidaNome', label = _T('Estado'), value = '100%' } }, prop = 'd11_drogas_destila_balao' }
I.d11_drogas_lab_botijao = { name = _T('Mini botijão de gás'), desc = _T('Liga no fogareiro de destilação. Rende umas 3 levas; fogo alto gasta mais.'), weight = 3.0, stack = false, maxStack = 1,
    metaFields = { { key = 'gasNome', label = _T('Gás'), value = '100%' } }, prop = 'd11_drogas_destila_botijao' }

-- ------------------------------------------------------------------ contas
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

--- O que acontece a `temp` °C numa receita de `ideal` °C -> velocidade (1 = o tempo da receita), nota 0..1, rendimento 0..1, 'under' | 'in' | 'over'
function L.dzTrecho(temp, ideal)
    local d = temp - ideal
    if math.abs(d) <= D.folga then return 1.0, 1.0, 1.0, 'in' end
    if d < 0 then
        local X1 = D.abaixo
        if -d > X1.ate then return 0.0, 1.0, 1.0, 'under' end
        local k = (-d - D.folga) / (X1.ate - D.folga)
        return 1.0 / (1.0 + X1.lento * k), 1.0 - X1.nota * k, 1.0 - X1.rend * k, 'in'
    end
    local X2 = D.acima
    local k = math.min(1.0, (d - D.folga) / (X2.ate - D.folga))
    return 1.0 + X2.rapido * k, 1.0 - X2.nota * k, 1.0 - X2.rend * k, d > X2.ate and 'over' or 'in'
end
function L.dzGas(temp) return D.gas * (temp / 90.0) ^ D.gasExp end   -- % do botijao por minuto
--- Nota de cozinhar (0..50, o mesmo campo `coz` de antes) de quem fica o tempo todo em `temp`
function L.dzNota(temp, ideal)
    local vel, nota = L.dzTrecho(temp, ideal)
    return vel > 0 and K.cozinhar.pontos * nota or 0
end
--- Anda `seg` s com o fogo aceso. l = e.lab (muda bot, bal.vida e d). A conta e fechada: vale para 5 s ou para 5 h com o servidor desligado.
--- -> 'fim' (balao vazio) | 'gas' (acabou) | 'trincou' | nil, e quantos minutos andou
function L.dzAnda(l, seg, ideal, minutos)
    local d = l.d
    local vel, nota, rend, est = L.dzTrecho(l.temp, ideal)
    local evapora = vel / minutos   -- parte da mistura por minuto
    local perde = est == 'over' and D.sobe.perde or 0.0
    local gas, some, vida = L.dzGas(l.temp), evapora + perde, est == 'over' and D.sobe.vida or 0.0
    local m, como = math.max(0.0, seg / 60.0), nil
    local function corta(ate, qual) if ate <= m then m, como = math.max(0.0, ate), qual end end
    corta(l.bot / gas, 'gas')
    if vida > 0 then corta(l.bal.vida / vida, 'trincou') end
    if some > 0 then corta((1.0 - d.f) / some, 'fim') end
    local e = evapora * m
    l.bot = math.max(0.0, l.bot - gas * m)
    l.bal.vida = math.max(0.0, l.bal.vida - vida * m)
    d.f, d.c = d.f + some * m, d.c + e
    d.n, d.r, d.t, d.m = d.n + nota * e, d.r + rend * e, d.t + l.temp * e, d.m + m
    if como == 'fim' then d.f = 1.0 elseif como == 'gas' then l.bot = 0.0 elseif como == 'trincou' then l.bal.vida = 0.0 end
    return como, m
end
function L.dzNovo() return { f = 0.0, c = 0.0, n = 0.0, r = 0.0, t = 0.0, m = 0.0 } end
--- Cristais da leva: rend = 0..1 (ja com o que transbordou e o que caiu fora na hora de encher)
function L.dzCristais(rend) local Q = D.cristais return math.floor(Q[1] + (Q[2] - Q[1]) * clamp(rend, 0, 1) + 0.5) end
--- Fim: a metadata do destilado, a partir da mistura do balao
function L.dzFim(b, d)
    local m = {}
    for k, v in pairs(b) do m[k] = v end
    local cheio = clamp(tonumber(b.cheio) or 1.0, 0, 1)
    m.coz = math.floor(K.cozinhar.pontos * clamp(d.n, 0, 1) * 10 + 0.5) / 10
    m.rend = L.dzCristais(d.r * cheio)
    m.ml = math.max(1, math.floor((tonumber(b.ml) or 40) * d.c + 0.5))
    m.r, m.g, m.b = L.dzCor(b.r, b.g, b.b)
    m.temp, m.min = d.c > 0 and math.floor(d.t / d.c + 0.5) or nil, math.max(1, math.floor(d.m + 0.5))
    m.cheio, m.t = nil, nil
    return m
end
function L.dzCor(r, g, b)   -- cor do destilado
    local function f(v) return math.floor(v + (255 - v) * D.clareia + 0.5) end
    return f(tonumber(r) or 236), f(tonumber(g) or 120), f(tonumber(b) or 172)
end
--- Altura do liquido no balao (m, a partir do fundo da bola) com `ml` dentro: a tampa da esfera com esse volume
function L.dzNivel(ml)
    local R, v = D.vidro.r, math.max(0.0, ml) * 1e-6
    local a, b = 0.0, 2 * R
    for _ = 1, 24 do
        local h = (a + b) / 2
        if math.pi * h * h * (3 * R - h) / 3 < v then a = h else b = h end
    end
    return (a + b) / 2
end
--- O que falta para acender -> lista de nomes
function L.dzFalta(l)
    local t = {}
    if not l.bal then t[#t + 1] = _T('balão') end
    if not l.beq then t[#t + 1] = _T('béquer') end
    if (tonumber(l.bot) or 0) <= 0 then t[#t + 1] = _T('botijão com gás') end
    if not l.b then t[#t + 1] = _T('mistura no balão') end
    return t
end
