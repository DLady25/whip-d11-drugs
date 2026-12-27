-- Lab da Bala Gato, processo quimico v2 (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §19): conta-gotas na balanca, medidor e bequer no
-- kit de quimica, chapa so com a forma ao lado, despejar na forma. Aqui: config, itens e contas puras (iguais no servidor, que
-- vale, no cliente, que mostra na hora, e nos testes). As receitas ideais ficam SO no servidor, sorteadas (server/lab_receita.lua).
-- Numeros provisorios: P6 a P14 da spec ainda sem resposta do D11.
local C, L = Drogas.Config, Drogas.L

local Z = {
    mesa = 0.60,           -- m do centro da maleta: ate onde o jogador pode por as pecas na mesa
    kitPerto = 3.0,        -- m: o conta-gotas e do kit, entao ele precisa estar perto da balanca
    -- conta-gotas: a gota incha e o circulo branco fecha no anel rosa em k = 1. Dentro de `janela` = 1 gota; antes = meia;
    -- sem apertar ate `cai` = cai sozinha, gorda (1,5); tecla errada = 2. `gotas` = quantas cada frasquinho rende.
    gota = { teclas = { 'E', 'Q', 'S' }, ms = { 1200, 1900 }, janela = { 0.82, 1.14 }, cai = 1.25, gotas = 20, max = 20,
        vale = { ok = 1.0, cedo = 0.5, tarde = 1.5, errada = 2.0 }, contamina = 0.04 },
    medidor = 50, bequer = 200, resto = 0.3, lavar = 5,   -- ml: cabem no medidor e no bequer, o que fica no vidro, solvente para lavar
    fluxo = { rosa = 3, azul = 3, ambar = 3, neon = 3, k7 = 4, solvente = 14, medidor = 22 },   -- ml/s com a garrafa toda virada
    acelera = 1.6,         -- s ate virar tudo (comeca devagar)
    mexer = 5,             -- voltas do bastao
    tempo = 10 * 60,       -- s para terminar a mistura
    acoes = { 'gota', 'gotaR', 'fechar', 'po', 'verter', 'passar', 'lavar', 'mexer', 'pronto', 'virou', 'sair', 'mesa', 'guardar', 'papel' },   -- o que o cliente manda na cena
    -- pontos da pureza (soma 100). pesar e cozinhar vem dos jogos (20 e 50) e sao reduzidos para ca
    pontos = { pesar = 15, aditivos = 15, cores = 14, volume = 8, k7 = 8, mexer = 5, cozinhar = 30, despejar = 5 },
    tolera = { gota = 3, cor = 3, volume = 15, k7 = 4 },   -- erro (gotas ou ml) que zera cada parte
}
C.Lab.quim = Z
C.Lab.aditivos = { 'fixador', 'realce', 'calmante' }
C.Lab.pigmentos = { 'rosa', 'azul', 'ambar', 'neon' }
C.Lab.liquidos = { 'rosa', 'azul', 'ambar', 'neon', 'solvente', 'k7' }
-- de quais itens sai cada liquido (na ordem em que gasta) e quantos ml vem num novo
local FONTES = { solvente = { { 'd11_drogas_lab_solvente', 400 } }, k7 = { { 'd11_drogas_lab_cat_k7', 60 } } }
for _, c in ipairs(C.Lab.pigmentos) do FONTES[c] = { { 'd11_drogas_lab_ampola_' .. c, 10 }, { 'd11_drogas_lab_frasco_' .. c, 50 } } end
C.Lab.fontes = FONTES
C.Lab.nomes = { rosa = _T('Cloreto de cobalto'), azul = _T('Sulfato de cobre'), ambar = _T('Cloreto férrico'), neon = _T('Fluoresceína'), solvente = _T('Solvente de limpeza'), k7 = 'K-7',
    fixador = _T('Fixador'), realce = _T('Realce'), calmante = _T('Calmante') }

-- pecas (medidas do cabecalho de tools/drogas/lab.py), no espaco do equipamento: frente = -y
local KE, SUP = 0.070, { 0.205, 0.0, 0.0 }   -- topo da espuma da maleta; suporte dos aditivos, ao lado da balanca
local function sup(x, y, z) return { SUP[1] + x, SUP[2] + y, SUP[3] + z } end
C.Lab.pecasQ = {
    sup = SUP, cg = sup(-0.058, 0.004, 0.020), fixador = sup(-0.012, 0.004, 0.0125), realce = sup(0.026, 0.004, 0.0125), calmante = sup(0.064, 0.004, 0.0125),
    bequer = { 0.115, 0.066, KE - 0.032 }, medidor = { 0.030, 0.060, KE }, po = { 0.200, -0.220, 0.0 }, funil = { 0.036, -0.052, KE - 0.012 },
    medidorDeitado = { -0.176, 0.085, KE - 0.0155 }, cgDeitado = { -0.168, -0.080, KE - 0.0072 }, espatula = { -0.116, -0.106, KE - 0.0055 },
    deita = { -90.0, 90.0, 0.0 },   -- peca deitada na espuma: o alto dela vira +x, a frente vira para cima
    rosa = { -0.300, 0.055, 0.0 }, azul = { -0.238, 0.055, 0.0 }, ambar = { -0.300, -0.035, 0.0 }, neon = { -0.238, -0.035, 0.0 },
    solvente = { 0.275, 0.050, 0.0 }, k7 = { 0.250, -0.050, 0.0 },
    -- vidros por dentro: raio, fundo e metros por ml
    vMedidor = { r = 0.0122, z = 0.0121, ml = 0.00204, boca = 0.138 }, vBequer = { r = 0.0428, z = 0.0032, ml = 0.00045, boca = 0.112 },
    forma = { x = 0.1460, y = 0.0960, z0 = 0.0034, z1 = 0.0160 },   -- metade da largura e do fundo da forma por dentro; calda de z0 a z1
}

C.Equip.lab_kit = { item = 'd11_drogas_lab_kit', nome = _T('Kit de química'), manual = true, lab = 'misturar',
    prop = 'd11_drogas_lab_kit', base = 'd11_drogas_lab_kit_corpo' }
table.insert(C.LabTipos, 'lab_kit')

-- ------------------------------------------------------------------ itens
local function ml(n) return { { key = 'usosNome', label = _T('Tem'), value = ('%d ml'):format(n) } } end
local function item(nome, t) t.stack, t.maxStack = false, 1 C.Itens['d11_drogas_lab_' .. nome] = t end
item('kit', { name = _T('Kit de química'), desc = _T('Usar: coloca a maleta aberta numa mesa. Tem o medidor, o béquer, o conta-gotas e o bastão.'), weight = 4.0, usable = true, prop = 'd11_drogas_lab_kit_fechado',
    metaFields = { { key = 'usosNome', label = _T('Rende'), value = _T('%d levas'):format(C.Lab.usos.kit) } } })
local FORMULA = { rosa = _T('CoCl2, pigmento rosa.'), azul = _T('CuSO4, pigmento azul.'), ambar = _T('FeCl3, pigmento âmbar.'), neon = _T('C20H12O5, pigmento que brilha verde.') }
for _, c in ipairs(C.Lab.pigmentos) do
    local nome = C.Lab.nomes[c]
    item('ampola_' .. c, { name = _T('Ampola de ') .. nome:lower(), desc = FORMULA[c] .. _T(' Ampola de 10 ml. Vai no medidor do Kit de química.'), weight = 0.05, metaFields = ml(10), prop = 'd11_drogas_lab_ampola_' .. c })
    -- os 3 frascos antigos (azul, ambar, rosa) sao estes: mesmo item, entao container, craft e Cardoso seguem valendo
    item('frasco_' .. c, { name = nome, desc = FORMULA[c] .. _T(' Frasco de 50 ml. Vai no medidor do Kit de química.'), weight = 0.4, metaFields = ml(50), prop = 'd11_drogas_lab_reag_' .. c })
end
item('solvente', { name = _T('Solvente de limpeza'), desc = _T('Lata de 400 ml. Dá volume à mistura e lava o medidor.'), weight = 0.8, metaFields = ml(400), prop = 'd11_drogas_lab_galao' })
item('cat_k7', { name = _T('Catalisador K-7'), desc = _T('Pote de 60 ml, uso restrito. Um pouco na mistura deixa a cor viva.'), weight = 0.3, metaFields = ml(60), prop = 'd11_drogas_lab_k7' })
for _, a in ipairs(C.Lab.aditivos) do
    item('ad_' .. a, { name = C.Lab.nomes[a], desc = _T('Aditivo para pingar no pó pesado, com o conta-gotas.'), weight = 0.1, prop = 'd11_drogas_lab_ad_' .. a,
        metaFields = { { key = 'usosNome', label = _T('Rende'), value = _T('%d gotas'):format(Z.gota.gotas) } } })
end
for _, r in ipairs({ { 'rosa', _T('rosa') }, { 'azul', _T('azul') }, { 'dourado', _T('dourada') } }) do
    item('receita_' .. r[1], { name = _T('Receita ') .. r[2], desc = _T('Papel dobrado, letra feia. Usar: lê a receita.'), weight = 0.01, usable = true, prop = 'prop_cd_paper_pile1' })
end
item('papel', { name = _T('Papel de teste'), desc = _T('Uma tira por gota. No béquer, durante a mistura, ou usando com uma mistura pronta no bolso: mostra o que está mais longe do certo.'), weight = 0.01, usable = true, prop = 'prop_cd_paper_pile1' })
C.Itens.d11_drogas_lab_papel.stack, C.Itens.d11_drogas_lab_papel.maxStack = true, 50
-- caderno do cozinheiro (server/lab_caderno.lua): quantas levas cabem, folhas soltas para copiar, letras do nome; texto livre: folhas livres, linhas
-- escritas e letras por folha. Provisorio.
C.Lab.caderno = { notas = 40, folhas = 20, letras = 24, livres = 10, linhas = 18, texto = 700,
    -- na mao, para os outros (HoldProps): bloco do proprio jogo e a pose de quem le e anota
    prop = { model = 'prop_notepad_01', bone = 18905, offset = { 0.1, 0.02, 0.05 }, rot = { 10.0, 0.0, 0.0 } },
    anim = { 'missheistdockssetup1clipboard@base', 'base' },
    -- na frente de quem le: onde fica o meio da lombada (a frente e acima do centro do corpo), inclinacao, e a camera a partir dele (atras, acima)
    cena = { frente = 0.20, alto = 0.42, inclina = 52.0, cam = { 0.004, -0.385, 0.236 }, olha = { 0.004, 0.004, -0.0125 }, fov = 36.0, luz = 0.7 } }
item('caderno', { name = _T('Caderno do cozinheiro'), desc = _T('No bolso, anota sozinho cada leva que você faz. Usar: abre. Quem levar o caderno leva as receitas.'), weight = 0.3, usable = true, prop = 'prop_notepad_01',
    metaFields = { { key = 'folhasNome', label = _T('Folhas soltas'), value = tostring(C.Lab.caderno.folhas) } } })
item('pagina', { name = _T('Página de receita'), desc = _T('Folha arrancada de um caderno. Usar: lê a receita.'), weight = 0.01, usable = true, prop = 'prop_cd_paper_pile1',
    metaFields = { { key = 'titulo', label = _T('Receita') } } })
C.Itens.d11_drogas_lab_balanca.desc = _T('Usar: coloca numa mesa. Pesa o pó cinza e, com o conta-gotas do kit, recebe os aditivos.')

-- ------------------------------------------------------------------ pecas do kit na mesa: o jogador escolhe o lugar
-- maleta: metade da largura e do fundo (a tampa aberta ocupa tudo atras). RAIO = espaco de cada peca. FIXA = mora na maleta
C.Lab.maleta = { x = 0.200, y = 0.140 }
C.Lab.raioPeca = { medidor = 0.034, bequer = 0.050, po = 0.052, rosa = 0.028, azul = 0.028, ambar = 0.028, neon = 0.028, solvente = 0.058, k7 = 0.032 }
C.Lab.daMaleta = { medidor = true, bequer = true }
--- Pode por a peca em x, y? (espaco do kit) -> nil ou o porque. A superficie e as outras pecas quem ve e o cliente.
function L.qMesa(nome, x, y)
    local r, M = C.Lab.raioPeca[nome], C.Lab.maleta
    if not r then return _T('Essa peça não sai daqui.') end
    if x * x + y * y > (C.Lab.quim.mesa + 0.001) ^ 2 then return _T('Longe demais da maleta') end
    if math.abs(x) < M.x + r * 0.8 and y > -M.y - r * 0.8 then return _T('A maleta está aí') end
end
-- x e y em mm num numero so (evento 'mesa'); 0..1400 cada
function L.qPonto(x, y) return math.floor(x * 1000 + 700.5) * 1401 + math.floor(y * 1000 + 700.5) end
function L.qDoPonto(v) return (v // 1401 - 700) / 1000, (v % 1401 - 700) / 1000 end

-- ------------------------------------------------------------------ contas
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end
local function n2(v) return math.floor(v * 100 + 0.5) / 100 end

--- quanto um item ainda tem, em ml. Frasco antigo guardava gotas (12 = cheio): converte.
function L.qMl(m, novo)
    if m and tonumber(m.ml) then return tonumber(m.ml) end
    if m and tonumber(m.usos) then return novo * math.min(1, tonumber(m.usos) / 12) end
    return novo
end
function L.qTotal(t) local s = 0 for _, k in ipairs(C.Lab.liquidos) do s = s + (t[k] or 0) end return s end

--- Verter `ml` de `ing` no medidor. Passou do que cabe: transborda ja misturado. -> transbordou?
function L.qVerter(med, ing, ml)
    med[ing] = (med[ing] or 0) + math.max(0, ml)
    local t = L.qTotal(med)
    if t <= C.Lab.quim.medidor then return false end
    for k, v in pairs(med) do med[k] = v * C.Lab.quim.medidor / t end
    return true
end
--- Passar ate `ml` do medidor para o bequer; o resto fica no vidro. -> quanto passou
function L.qPassar(med, beq, ml)
    local t = L.qTotal(med)
    local q = clamp(ml, 0, math.max(0, math.min(t - C.Lab.quim.resto, C.Lab.quim.bequer - L.qTotal(beq))))
    if q <= 0 then return 0 end
    for k, v in pairs(med) do
        local p = v * q / t
        med[k], beq[k] = v - p, (beq[k] or 0) + p
    end
    return q
end
function L.qLimpo(t) local r = {} for k, v in pairs(t or {}) do if v > 0.004 then r[k] = n2(v) end end return r end

--- Cor do liquido (r, g, b 0..255): cada pigmento pesa pelos ml; solvente e K-7 so clareiam. po = ja tem o po cinza dentro
local TINTA = { rosa = { 226, 74, 138 }, azul = { 48, 122, 222 }, ambar = { 206, 124, 26 }, neon = { 88, 240, 44 }, solvente = { 222, 230, 230 }, k7 = { 236, 236, 230 } }
C.Lab.tinta = TINTA
function L.qMix(t, po)
    local r, g, b, s = 0, 0, 0, 0
    local function soma(c, w) r, g, b, s = r + c[1] * w, g + c[2] * w, b + c[3] * w, s + w end
    for k, c in pairs(TINTA) do if (t[k] or 0) > 0 then soma(c, t[k] * ((k == 'solvente' or k == 'k7') and 0.05 or 1)) end end
    if po then soma({ 140, 140, 144 }, 0.8) end
    if s <= 0 then return 222, 230, 230 end
    return math.floor(r / s + 0.5), math.floor(g / s + 0.5), math.floor(b / s + 0.5)
end

--- Gota: certa = apertou a tecla pedida? (nil = nao apertou); k = quando (1 = o circulo no anel) -> tipo, quantas gotas caem
function L.qGota(certa, k)
    local G = C.Lab.quim.gota
    local tipo = certa == nil and 'tarde' or not certa and 'errada' or k < G.janela[1] and 'cedo' or k > G.janela[2] and 'tarde' or 'ok'
    return tipo, G.vale[tipo]
end

--- Tom pela proporcao entre os pigmentos (nada de cor = nil)
function L.qTom(t)
    local s = 0
    for _, c in ipairs(C.Lab.pigmentos) do s = s + (t[c] or 0) end
    if s < 0.5 then return nil end
    local function f(c) return (t[c] or 0) / s end
    if f('neon') >= 0.5 then return 'neon' end
    if f('ambar') >= 0.5 then return 'dourado' end
    if f('rosa') >= 0.35 and f('azul') >= 0.35 then return 'lilas' end
    return f('azul') > f('rosa') and 'azul' or 'rosa'
end

local function parte(max, erro, tolera) return max * clamp(1 - erro / tolera, 0, 1) end
--- Aditivos: gotas pingadas contra a receita -> pontos
function L.qAditivos(ad, R)
    local P, s = C.Lab.quim.pontos.aditivos / #C.Lab.aditivos, 0
    for _, a in ipairs(C.Lab.aditivos) do s = s + parte(P, math.abs((ad and ad[a] or 0) - R.ad[a]), C.Lab.quim.tolera.gota) end
    return n2(s)
end
--- Medir: ml no bequer contra a receita -> pontos (cores + volume + K-7)
function L.qMedir(t, R)
    local P, T = C.Lab.quim.pontos, C.Lab.quim.tolera
    local erro = 0
    for _, c in ipairs(C.Lab.pigmentos) do erro = erro + math.abs((t[c] or 0) - (R.cor[c] or 0)) end
    local k7 = t.k7 or 0
    return n2(parte(P.cores, erro, T.cor) + parte(P.volume, math.abs((t.solvente or 0) + k7 - R.volume), T.volume)
        + (k7 > 0 and parte(P.k7, math.abs(k7 - R.k7), T.k7) or 0))
end

--- Pureza (0..100) da leva v2: m = metadata { tom, pesar, adp, med, mex, coz, frio, desp }
function L.qPureza(m)
    local P = C.Lab.quim.pontos
    local q = (tonumber(m.pesar) or 0) * P.pesar / C.Lab.pesar.pontos + (tonumber(m.adp) or 0) + (tonumber(m.med) or 0) + (m.mex and P.mexer or 0)
        + (tonumber(m.coz) or 0) * P.cozinhar / C.Lab.cozinhar.pontos + (m.desp and P.despejar or 0) - (tonumber(m.frio) or 0)
    return clamp(math.floor(q + 0.5), 0, 100)
end
-- Cor final (§19.5): por tom, { pureza minima, modelo da placa, nome, faixa }
C.Lab.finais = {
    rosa = { { 80, 'choque', _T('Rosa vivo') }, { 40, 'claro', _T('Rosa claro') }, { 0, 'sujo', _T('Rosa sujo') } },
    azul = { { 80, 'azul', _T('Azul claro') }, { 40, 'azulp', _T('Azul pálido') }, { 0, 'sujo', _T('Rosa sujo') } },
    lilas = { { 60, 'roxo', _T('Lilás') }, { 40, 'claro', _T('Rosa claro') }, { 0, 'sujo', _T('Rosa sujo') } },
    dourado = { { 60, 'dourado', _T('Dourado') }, { 0, 'marrom', _T('Marrom') } },
    neon = { { 70, 'neon', _T('Verde fluorescente') }, { 40, 'azulp', _T('Azul pálido') }, { 0, 'marrom', _T('Marrom') } },
    nada = { { 0, 'marrom', _T('Marrom') } },
}
--- Fim da leva, antiga ou v2 -> nota, modelo da placa, nome da cor. Contaminada nunca sai bonita.
function L.labFinal(m)
    if not m.tom then
        local q = L.labQ(m)
        return q, L.labCor(q, m.cont)
    end
    local q, F = L.qPureza(m), C.Lab.finais[m.tom] or C.Lab.finais.nada
    if m.cont then return q, F[#F][2], F[#F][3] end
    for _, f in ipairs(F) do if q >= f[1] then return q, f[2], f[3] end end
    return q, F[#F][2], F[#F][3]
end
