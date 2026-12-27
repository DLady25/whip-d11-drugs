-- Lab da Bala Gato (nivel 2; spec docs/SPEC-DROGAS-NIVEL2-LAB.md, plano de codigo §13). Config, itens e as contas puras
-- (mesma conta no servidor, que vale, e nos testes). Os equipamentos entram no C.Equip de sempre: colocar, recolher e
-- banco vem de graca (server/itens.lua usarEquip, server/main.lua criarEquip). Numeros com (?) sao sugestao da spec (§11).
local C, L = Drogas.Config, Drogas.L

-- Onde cada peca cai no equipamento (cabecalho de tools/drogas/lab.py): x, y, z no espaco do equipamento (frente = -y).
local PRATO = { 0.0, 0.018, 0.0698 }

C.Lab = {
    pecas = { prato = PRATO },
    -- Pesar (§5.2): jogo medida do d11_lockgames. pontos = 20 * (1 - erro medio / tolera), erro em fracao da escala.
    pesar = { jogo = 'medida', nivel = 'medida', pontos = 20, tolera = 0.25, minimoPorHit = 350 },
    -- Pontos de cozinhar: 50 com a destilacao inteira na temperatura ideal (shared/lab_destila.lua; spec §28)
    cozinhar = { pontos = 50 },
    -- Assentar (§5.5): min de espera (?) 15. Sem tampa (D11, 2026-12-23).
    assentar = { segundos = 15 * 60 },
    -- Entre as estacoes (§5.9, N17 (?)): mistura e calda esfriam depois de `segundos` na mao: -`pontos` na nota.
    esfria = { segundos = 5 * 60, pontos = 5 },
    leva = 10,                 -- sacheis por leva (?) 10: a placa quebra em `leva` cristais
    usos = { po = 2, bequer = 100, filtro = 2, kit = 15 },   -- kit: misturas ate os vidros riscarem (?)
      -- saco de po: levas; bequer: % de vida; filtro: levas
    -- o que cada etapa poe na mao (item com modelo do patch whip_core-item-prop-meta-d11, ver C.NoChao)
    anim = {
        mesa = { 'mini@repair', 'fixing_a_ped' },
        dosar = { 'amb@prop_human_parking_meter@male@idle_a', 'idle_a' },   -- em pe, maos na frente (a antiga era agachada)
        tosse = { 'timetable@gardener@smoking_joint', 'idle_cough' },
        pegar = { 'pickup_object', 'pickup_low' },
        quebrar = { 'mini@repair', 'fixing_a_ped' },
    },
}

-- Os 4 equipamentos (spec §3). lab = a estacao; prop = fantasma ao colocar; base = o que fica parado no mundo.
C.Equip.lab_balanca = { item = 'd11_drogas_lab_balanca', nome = _T('Balança de precisão'), manual = true, lab = 'pesar',
    prop = 'd11_drogas_lab_balanca', visor = 'd11_drogas_lab_balanca_visor', tela = { -0.030, -0.105, 0.062 } }
C.Equip.lab_chapa = { item = 'd11_drogas_lab_chapa', nome = _T('Fogareiro de destilação'), manual = true, lab = 'destilar',
    prop = 'd11_drogas_destila_fogareiro', base = 'd11_drogas_destila_fogareiro_corpo' }   -- shared/lab_destila.lua
C.Equip.lab_forma = { item = 'd11_drogas_lab_forma', nome = _T('Forma de assentar'), manual = true, lab = 'assentar',
    prop = 'd11_drogas_lab_forma', base = 'd11_drogas_lab_forma_corpo' }
C.Equip.lab_exaustor = { item = 'd11_drogas_lab_exaustor', nome = _T('Exaustor portátil'), manual = true, lab = 'exaustor',
    prop = 'd11_drogas_lab_exaustor', base = 'd11_drogas_lab_exaustor_corpo', filtro = 'd11_drogas_lab_filtro' }
C.LabTipos = { 'lab_balanca', 'lab_chapa', 'lab_forma', 'lab_exaustor' }

-- Cheiro e vapor (spec §6.1, §6.2 e §14). O servidor guarda uma area por fonte (chapa cozinhando, forma com calda) e manda para
-- os clientes (GlobalState.d11DrogasCheiro). O raio cresce cozinhando (muito acima da faixa) e some aos poucos depois.
C.Lab.cheiro = {
    chapa = { inicio = 4.0, cresce = 0.012, acima = 0.06, max = 22.0 },   -- a destilacao dura 20 a 40 min (spec §28)
          -- m ao ligar; m/s na faixa (ou abaixo); m/s acima da faixa ou trincado
    forma = 4.0,                            -- raio fixo enquanto assenta
    some = 0.15,          -- m/s que o raio encolhe quando a fonte para
    ligado = 0.7,         -- exaustor ligado perto, sem filtro: o raio vezes isso
    filtro = 0.4,         -- exaustor ligado perto e com filtro: o raio vezes isso
    mostra = 6.0,         -- m: area de uma leva comum, para mostrar no exaustor enquanto nada cheira
    exaustor = 3.0,       -- m: a chapa ou a forma ate essa distancia do exaustor usa ele
    -- denuncia (§6.2): a cada `cada` s com cheiro, a chance (%) pelo lugar; outro jogador dentro da area dobra. Chamado com o local
    -- errado em ate `erro` m, um por fonte (ref), pelo d11_police:AlertPolice.
    denuncia = { cada = 60, destila = 0.1, rua = 15, coberto = 5, filtro = 2, gente = 2.0, erro = 60.0 },
    roupa = 600,          -- s de cheiro na roupa de quem cozinhou (state bag d11Cheiro)
    fareja = 2.5, farejaCada = 600,   -- policial em servico a pe ate `fareja` m sente; avisa de novo da mesma pessoa so depois de `farejaCada` s
}
-- Respirar o vapor sem mascara (§24; numeros provisorios). So com vapor saindo: mistura fervendo (fraco) ou passando do ponto e trincada
-- (forte), onde ele sair (na chapa ou na ponta do duto). Dose de 0 a 100 por jogador; efeitos em client/lab_vapor.lua.
C.Lab.vapor = {
    area = 0.6, minimo = 3.0,            -- ate onde pega: parte do raio do cheiro, no minimo 3 m
    fraco = 0.25, forte = 4.0, leve = 0.12, sai = 2.0,   -- leve: abaixo disso (exaustor com filtro) o corpo aguenta sem piorar
        -- dose por s colado na fonte (metade na borda); quanto desce por s fora dali
    mascara = 1,                         -- componente de roupa: qualquer mascara de rosto protege (igual ao d11_borrifador)
    tosse = 15, tonto = 45, mal = 80,    -- dose em que comeca cada coisa
    cada = { 9.0, 3.5 },                 -- s entre tosses, com pouca e com muita dose
    vida = { cada = 3, tira = 2, piso = 0.4 },   -- passando mal: perde `tira` a cada `cada` s, nunca abaixo desta parte da vida
    cor = 'drug_wobbly', forca = 0.8, camera = 0.6, andar = 'move_m@drunk@slightlydrunk',
    -- a fumaca que se ve (client/lab_fumaca.lua), da cor do liquido: coluna em cima do balao e nevoa na area que faz mal. Tamanhos em metros (meia largura)
    fumaca = { nuvens = 20, poucas = 12, longe = 70.0, reserva = 60, cor = { 236, 120, 172 },   -- reserva: triangulos do teto que ela nunca usa
        fraca = { vida = 4.5, alto = 2.2, abre = 1.5, nasce = 0.07, cresce = 0.62, alfa = 0.62 },
        forte = { vida = 3.2, alto = 2.8, abre = 2.2, nasce = 0.10, cresce = 0.85, alfa = 0.80 },
        nevoa = { n = 10, vida = 7.0, max = 4.5, tamanho = 0.95, alfa = 0.13 } },
    calmante = 0.12, calmaMin = 0.5,     -- cada gota do aditivo Calmante na mistura corta 12% do vapor e do cheiro, ate a metade
}
-- Duto do exaustor (§3.1): corda do whip_rope saindo do bocal. Na janela de uma casa (as do d11_casas, pelas cortinas), o cheiro e o
-- vapor saem do lado de fora. comp = metros de duto; solta = longe disso a ponta escapa da mao.
C.Lab.duto = { comp = 8.0, solta = 9.0, saida = { 0.0, 0.04, 0.32 }, alcance = 2.0, largar = 2.5,   -- largar = m do jogador ate onde ele pode deixar a ponta
    look = { model = 'd11_drogas_lab_duto_seg', modelNoShadow = 'd11_drogas_lab_duto_seg_ns', thickness = 1.0 },
    filtroPeca = { 0.0, -0.086, 0.03 }, fora = 0.45, altura = 1.2 }   -- janela: a ponta fica `fora` m para fora da face, `altura` m do piso

-- Itens. Nomes das etapas sao provisorios (P5). lote/q ficam no metadata; contaminado fica escondido (`cont`, sem campo).
local lote = { { key = 'lote', label = _T('Lote') } }
local function itens(t) for k, v in pairs(t) do C.Itens[k] = v end end
itens({
    d11_drogas_lab_balanca = { name = _T('Balança de precisão'), desc = _T('Usar: coloca numa mesa. Primeira etapa do lab: pesar o pó cinza.'), weight = 2.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_lab_chapa = { name = _T('Fogareiro de destilação'), desc = _T('Usar: coloca numa mesa. Precisa de balão, béquer e botijão de gás. Evapora a mistura na temperatura que você escolher. Faz cheiro.'), weight = 4.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_lab_forma = { name = _T('Forma de assentar'), desc = _T('Usar: coloca numa mesa. O destilado assenta, vira placa e é quebrado e embalado ali mesmo. Qualquer um pode levar.'), weight = 2.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_lab_po = { name = _T('Pó cinza'), desc = _T('Saco de pó sem rótulo. Pese na Balança de precisão.'), weight = 1.0, stack = false, maxStack = 1,
        metaFields = { { key = 'usosNome', label = _T('Rende'), value = _T('%d levas'):format(C.Lab.usos.po) } } },
    d11_drogas_lab_bequer = { name = _T('Béquer'), desc = _T('Recebe o destilado no fogareiro. Gasta um pouco a cada leva.'), weight = 0.3, stack = false, maxStack = 1,
        metaFields = { { key = 'vidaNome', label = _T('Estado'), value = '100%' } } },
    d11_drogas_lab_exaustor = { name = _T('Exaustor portátil'), desc = _T('Usar: coloca no chão perto do fogareiro (até 3 m) e liga. Ligado, a área do cheiro diminui, mais ainda com filtro; com o duto, o cheiro sai onde a ponta estiver (janela, porta, outro cômodo).'), weight = 5.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_lab_filtro = { name = _T('Filtro de carvão'), desc = _T('Vai no Exaustor portátil (prompt Pôr filtro). Gasta a cada leva destilada perto dele.'), weight = 0.5, stack = false, maxStack = 1,
        metaFields = { { key = 'usosNome', label = _T('Rende'), value = _T('%d levas'):format(C.Lab.usos.filtro) } } },
    d11_drogas_sache_vazio = { name = _T('Sachê vazio'), desc = _T('Saquinho zip pequeno. Usar os cristais enche um por cristal.'), weight = 0.01, stack = true, maxStack = 100 },
    -- etapas (P5: nomes provisorios)
    d11_drogas_lab_pesado = { name = _T('Pó pesado'), desc = _T('Na barquinha. Pingue os aditivos na balança e leve ao Kit de química.'), weight = 0.1, stack = false, maxStack = 1, metaFields = lote },
    d11_drogas_lab_mistura = { name = _T('Mistura'), desc = _T('No béquer. Encha o balão do fogareiro com ela. Esfria se demorar.'), weight = 0.3, stack = false, maxStack = 1, metaFields = lote },
    d11_drogas_lab_calda = { name = _T('Destilado'), desc = _T('No béquer, quente. Despeje na Forma de assentar. Esfria se demorar.'), weight = 0.3, stack = false, maxStack = 1, metaFields = lote },
    d11_drogas_lab_cristais = { name = _T('Cristais rosa'), desc = _T('A placa quebrada. Usar (com sachês vazios): ensaca um por cristal.'), weight = 0.01, stack = true, maxStack = 50, usable = true,
        metaFields = { { key = 'lote', label = _T('Lote') }, { key = 'corNome', label = _T('Cor') } } },
    d11_drogas_sache = { name = 'Bala Gato', desc = _T('Sachê com o gato. Pronto para vender.'), weight = 0.01, stack = true, maxStack = 50,
        metaFields = { { key = 'lote', label = _T('Lote') }, { key = 'corNome', label = _T('Cor') } } },
})
-- modelo no chao / na mao (como C.NoChao): os grandes vao na caixa
for item, prop in pairs({ lab_exaustor = 'prop_cs_cardbox_01', lab_filtro = 'd11_drogas_lab_filtro', lab_balanca = 'prop_cs_cardbox_01', lab_chapa = 'prop_cs_cardbox_01', lab_forma = 'prop_cs_cardbox_01',
    lab_po = 'd11_drogas_lab_saco_po',
    lab_bequer = 'd11_drogas_lab_bequer', sache_vazio = 'd11_drogas_lab_sache_vazio',
    lab_pesado = 'd11_drogas_lab_barquinha', lab_mistura = 'd11_drogas_lab_bequer_rosa', lab_calda = 'd11_drogas_lab_bequer_rosa',
    lab_cristais = 'd11_drogas_lab_cristal_a', sache = 'd11_drogas_lab_sache' }) do C.Itens['d11_drogas_' .. item].prop = prop end

-- ------------------------------------------------------------------ contas
local function clamp(v, a, b) return math.max(a, math.min(b, v)) end

-- Faixas de cor (§5.7): contaminado sempre "sujo", mesmo com nota alta (quem compra nao sabe).
L.LabCores = { { 85, 'roxo', _T('Roxo') }, { 65, 'choque', _T('Rosa choque') }, { 40, 'claro', _T('Rosa claro') }, { 0, 'sujo', _T('Rosa sujo') } }
function L.labCor(q, cont)
    if cont then return 'sujo', _T('Rosa sujo') end
    for _, f in ipairs(L.LabCores) do if q >= f[1] then return f[2], f[3] end end
    return 'sujo', _T('Rosa sujo')
end

--- Lote: 'GT-' + 4 letras/numeros sem os que confundem (0/O, 1/I). rng(a, b) inteiro.
local ABC = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
function L.labLote(rng)
    local t = {}
    for i = 1, 4 do local k = rng(1, #ABC) t[i] = ABC:sub(k, k) end
    return 'GT-' .. table.concat(t)
end

--- Pesar: erros por colherada (fracao da escala, + ou -) -> pontos 0..P.pontos. Faltou colherada = erro maximo.
function L.labPesar(P, errs, hits)
    -- cada colherada vale pontos/hits e perde so pela propria distancia (uma ruim nao zera as boas)
    local soma = 0
    for i = 1, hits do soma = soma + clamp(1 - math.abs(tonumber(errs[i]) or 1) / P.tolera, 0, 1) end
    return math.floor(P.pontos * soma / math.max(1, hits) + 0.5)
end
--- "e1,e2,..." (milesimos com sinal, o que o cliente manda) -> lista de erros em fracao
function L.labErros(txt, max)
    local t = {}
    for n in tostring(txt or ''):gmatch('-?%d+') do
        if #t >= max then break end
        t[#t + 1] = clamp(tonumber(n) / 1000, -1, 1)
    end
    return t
end

--- Esfriou na mao? t = quando saiu da estacao (os.time) -> pontos perdidos
function L.labEsfriou(E, t, agora)
    return (tonumber(t) and agora - t > E.segundos) and E.pontos or 0
end

--- Nota final (§5.7): q = pesar + dosar + cozinhar - esfriou, 0..100
function L.labQ(m)
    local q = (tonumber(m.pesar) or 0) + (tonumber(m.dosar) or 0) + (tonumber(m.coz) or 0) - (tonumber(m.frio) or 0)
    return clamp(math.floor(q + 0.5), 0, 100)
end

--- Forma: { lote, m (metadata da calda), ini } -> 'calda' | 'pronta' e segundos que faltam
function L.labForma(f, agora)
    if not f then return nil, 0 end
    local falta = math.max(0, (f.ini or agora) + C.Lab.assentar.segundos - agora)
    return falta > 0 and 'calda' or 'pronta', falta
end
--- 3 passos da calda ate a placa (so visual): 0 = liquida, 1, 2 = quase, 3 = pronta
function L.labPasso(f, agora)
    local _, falta = L.labForma(f, agora)
    return math.min(3, math.floor((1 - falta / C.Lab.assentar.segundos) * 3 + 1e-6))
end

--- Cheiro: anda o raio de uma fonte `dt` s. estado: 'in'|'under' (cozinhando), 'over'|'trincou' (forte), 'forma', nil (parou)
function L.labCheiro(r, estado, dt)
    local Q = C.Lab.cheiro
    r = tonumber(r) or 0
    if estado == 'forma' then return Q.forma end
    if estado == 'over' or estado == 'trincou' then return math.min(Q.chapa.max, math.max(r, Q.chapa.inicio) + Q.chapa.acima * dt) end
    if estado == 'in' or estado == 'under' or estado == 'off' then return math.min(Q.chapa.max, math.max(r, Q.chapa.inicio) + Q.chapa.cresce * dt) end
    return math.max(0, r - Q.some * dt)
end
--- Quanto o exaustor encolhe a area (desligado nao faz nada)
function L.labExaustor(ligado, filtro) local Q = C.Lab.cheiro return not ligado and 1.0 or filtro and Q.filtro or Q.ligado end
--- Vapor que sobra com `gotas` de Calmante na mistura (1 = tudo)
function L.labCalma(gotas) local V = C.Lab.vapor return math.max(V.calmaMin, 1 - V.calmante * (tonumber(gotas) or 0)) end
--- Dose por segundo de quem respira a `d` m de uma fonte: r = raio do cheiro, v = 1 fraco | 2 forte, g = parte que sobra (exaustor, Calmante)
function L.labRespira(d, r, v, g)
    local V = C.Lab.vapor
    local ate = math.max(V.minimo, r * V.area)
    if d > ate then return 0.0 end
    return (v == 2 and V.forte or V.fraco) * (1 - 0.5 * d / ate) * (tonumber(g) or 1.0)
end
function L.labTontura(dose) local V = C.Lab.vapor return clamp((dose - V.tonto) / (100 - V.tonto) + (dose >= V.tonto and 0.25 or 0), 0, 1) end   -- 0..1
--- Chance (%) de denuncia de uma fonte: coberto sem janela = coberto; na rua ou saindo pela janela = rua; com filtro = filtro
function L.labDenuncia(coberto, janela, filtro, gente)
    local D = C.Lab.cheiro.denuncia
    local c = filtro and D.filtro or ((coberto and not janela) and D.coberto or D.rua)
    return math.min(100, c * (gente and D.gente or 1))
end
--- Janela de casa (bloco "cortinas" do d11_casas: origem na ponta x = 0 do vao, 10 cm para dentro; +y = para dentro): onde fica o
--- prompt (do lado de dentro) e onde a ponta do duto sai (do lado de fora). Devolve px, py, pz, fx, fy, fz, heading.
--- Janela de casa do WHIP { x, y, z do vidro, h }: a mesma resposta de L.labJanela. O prompt fica no vao, do lado de dentro.
function L.labJanelaWhip(w)
    local r = math.rad(w[4])
    local nx, ny = math.sin(r), -math.cos(r)   -- para a rua
    local d = C.Lab.duto.fora + 0.10
    return w[1] - nx * 0.15, w[2] - ny * 0.15, w[3], w[1] + nx * d, w[2] + ny * d, w[3], w[4]
end
function L.labJanela(j)
    local r = math.rad(tonumber(j.h) or 0)
    local c, s = math.cos(r), math.sin(r)
    local o = j.origem
    local lx = (tonumber(j.largura_vao) or 0.8) / 2
    local barra = o[3] - (tonumber(j.comprimento) or 1.0)
    local z = (tonumber(j.piso_z) or barra) + C.Lab.duto.altura
    if z > o[3] - 0.2 or z < barra + 0.12 then z = (o[3] + barra) / 2 end
    local function p(ly) return o[1] + c * lx - s * ly, o[2] + s * lx + c * ly end
    local px, py = p(0.02)
    local fx, fy = p(-0.10 - C.Lab.duto.fora)
    return px, py, z, fx, fy, z, (tonumber(j.h) or 0) % 360.0
end
