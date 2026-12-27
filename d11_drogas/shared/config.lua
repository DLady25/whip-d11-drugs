-- d11_drogas: numeros da weed. Tudo PROVISORIO (SPEC-DROGAS-D11.md §4); o D11 decide balanceamento.
-- Tempos em SEGUNDOS de relogio real do servidor (o servidor calcula pelo tempo: cresce com o dono offline).
Drogas = Drogas or {}
local C = {}
Drogas.Config = C

-- Liga e desliga cada droga. false = sem itens, sem loja e sem equipamentos dela (shared/ligar.lua). Nada e apagado do banco.
-- Mudou aqui: reinicie o servidor.
C.Drogas = {
    weed = true,        -- cannabis: plantio, secagem, cura, prensa, resina e bolar
    lab = true,         -- Bala Gato: o laboratorio, o efeito e a dependencia
    cogumelos = true,   -- cogumelos "Lua": cultivo, secagem, capsulas e a viagem
}

-- Cepas: as 5 de sempre. cor = nome da cor nos nossos modelos (tools/drogas/planta_tex.py) e nas imagens dos itens.
-- Cepa nova = cor nova no planta_bud.py e no planta_tex.py, e rodar planta_build.sh tudo.
-- Jeito de cada uma (spec §23.6): multiplicadores. vel = crescimento, buds = buds por galho, agua = quanto bebe, praga = chance
-- de praga, preco = venda na rua (o d11_street_dealing tem a mesma tabela no config dele: mudar nos dois).
C.Cepas = {
    og_kush     = { label = 'OG Kush',     cor = 'natur',   preco = 1.00, vel = 1.00, buds = 1.00, agua = 1.0, praga = 1.0, cura = 7200, jeito = _T('Equilibrada.') },
    purple_haze = { label = 'Purple Haze', cor = 'maroon',  preco = 1.10, vel = 0.80, buds = 1.00, agua = 1.0, praga = 1.0, cura = 9000, jeito = _T('Vale mais, cresce devagar.') },
    orange_bud  = { label = 'Orange Bud',  cor = 'sunny',   preco = 1.00, vel = 1.25, buds = 0.80, agua = 1.0, praga = 1.0, cura = 5400, jeito = _T('Cresce rápido, dá menos buds.') },
    blue_dream  = { label = 'Blue Dream',  cor = 'blue',    preco = 0.95, vel = 1.00, buds = 1.20, agua = 1.0, praga = 0.5, cura = 7200, jeito = _T('Dá mais buds e aguenta praga; vale um pouco menos.') },
    dark_cookie = { label = 'Dark Cookie', cor = 'romance', preco = 1.20, vel = 1.00, buds = 1.00, agua = 1.4, praga = 1.6, cura = 9000, jeito = _T('A mais cara. Bebe muito e pega praga fácil.') },
}
-- Genetica: o que CADA uma das 6 letras soma (vel, buds, agua, praga em fracao; q em pontos de qualidade).
C.Genes = {
    G = { vel = 0.04 },
    Y = { buds = 0.05 },
    H = { agua = -0.06, praga = -0.08 },
    W = { agua = 0.08 },
    X = { q = -2 },
}
C.CepaOrdem = { 'og_kush', 'purple_haze', 'orange_bud', 'blue_dream', 'dark_cookie' }

-- Planta nossa (tools/drogas/planta.py, spec §13.11). Alturas reais dos modelos, em metros.
C.Props = {
    -- d11_drogas_pe_f<i>_<cor>: broto, muda, vegetativo novo, vegetativo, pre-flor, floracao, madura (cresce em escala ate o proximo)
    alt = { 0.13, 0.36, 0.67, 1.09, 1.55, 1.93, 2.27 },
    macho = { [5] = 1.48, [6] = 1.61 },                      -- d11_drogas_pe_m<i>_<cor>: polen fechado / aberto (antes e igual a femea)
    morta = { { 'd11_drogas_pe_morta_p', 1.08 }, { 'd11_drogas_pe_morta_g', 1.89 } },
    vaso = 'd11_drogas_vaso', terraVasoZ = 0.435,            -- a planta nasce na terra dele
    escalaVaso = 0.78, tetoEstufa = 1.20,                    -- no vaso a planta e menor; na estufa nao passa disso (o teto tem 2,3 com o vaso)
    -- covinha nossa (stream_enhanced/, tools/drogas/cova_build.sh): montinho com o buraco no meio, origem no chao
    cova = { 'd11_drogas_cova_seca', 'd11_drogas_cova_umida', 'd11_drogas_cova_molhada' },
    terraVaso = { false, 'd11_drogas_terra_umida', 'd11_drogas_terra_molhada' },   -- disco por cima da terra seca do vaso
    -- Problema (spec §13.9): sinais = folhas doentes por cima da planta sadia (tools/drogas/folhas.py, d11_drogas_folhas_<problema>_p/_g,
    -- feitas para 1 m de altura); grave = a planta inteira doente + folhas caidas no chao
    doente = { base = 'd11_drogas_folhas_', grande = 0.8, tomba = { 3.0, 7.0 },   -- m: a partir dai usa a _g; graus em sinais / grave (so no chao)
        chao = 'd11_drogas_folhas_chao', mosca = 'ent_amb_fly_swarm', moscaPerto = 25.0 },
    varal = 'd11_drogas_cavalete',                           -- cavalete de madeira nosso, 2,9 m, duas hastes, 16 ganchos (tools/drogas/pecas.py)
}
-- cor, tamanho (indice de alt), macho a mostra, problema grave (nil = nao). Pequena e macho doentes so existem numa cor.
function Drogas.modeloPlanta(cor, i, macho, prob)
    if prob and (macho or i <= 4) then cor = 'natur' end
    return ('d11_drogas_pe_%s%d_%s%s'):format(macho and 'm' or 'f', i, cor, prob and '_' .. prob or '')
end
-- A planta e o corpo + camadas que o jogador corta (tools/drogas/planta.py; pontos em shared/planta_pecas.lua).
-- d = o que o servidor publica; d.k: 's' podada, 't' ponta cortada, 'f' desfolhada, 'n' colhendo (e entao '0' topo ja
-- tirado, '1'..'9' 'a'..'c' pares de galhos ja tirados). Devolve o sufixo do modelo do corpo e as camadas presentes (modelo .. '_k' .. camada).
function Drogas.chavePeca(d) return (d.o and 'm' or 'f') .. (d.i or 0) end
function Drogas.camadas(d)
    local P, k, corpo, t = not d.m and Drogas.Pecas[Drogas.chavePeca(d)], d.k or '', '', {}
    local function tem(x) return k:find(x, 1, true) ~= nil end
    for _, c in ipairs(P and P.cam or {}) do
        local g, fica = c:match('^g(%x)$'), nil
        if c == 'n' then if tem('n') then corpo = '_kn' end
        elseif g then fica = tem('n') and not tem(g)       -- antes da colheita os galhos ja vem no corpo
        elseif c == 't' then fica = not tem('t') and not tem('0')
        elseif c == 'u' then fica = tem('t') and not tem('0')
        elseif c == 'f' then fica = not tem('f')
        else fica = not tem('s') end
        if fica then t[#t + 1] = c end
    end
    return corpo, t
end
-- cor = 'blue' (fresco) ou 'blue_seco'
function Drogas.modeloGalho(cor) return 'd11_drogas_galho_' .. (cor:find('_seco', 1, true) and cor or cor .. '_fresco') end

-- Fases da planta pelo progresso (0..1 em C.Tempo.crescer). Spec §13.3.
C.Fases = {
    { id = 'germinacao',  ate = 0.10,  nome = _T('Germinação') },
    { id = 'muda',        ate = 0.267, nome = _T('Muda') },
    { id = 'vegetativo',  ate = 0.567, nome = _T('Vegetativo') },
    { id = 'prefloracao', ate = 0.667, nome = _T('Pré-floração') },
    { id = 'floracao',    ate = 1.0,   nome = _T('Floração') },
}
-- Altura da planta no chao (m) por progresso: sobe sem saltos. O macho para em 1,61 m. As viradas batem com C.Props.alt.
C.Altura = { { 0.10, 0.05 }, { 0.267, 0.36 }, { 0.567, 1.09 }, { 0.667, 1.55 }, { 1.0, 2.27 } }

C.Tempo = {
    crescer = 1800,          -- 30 min (5 fases, C.Fases)
    aguaAcaba = 1200,        -- agua de 100 a 0
    aduboAcaba = 1800,       -- adubo de 100 a 0
    sinais = 600,            -- Sinais -> Grave
    grave = 600,             -- Grave -> Perdido
    escuro = 1800,           -- lugar coberto sem lampada: para na hora; depois desse tempo comeca a murchar (Sinais)
    mortaSome = 600,         -- planta morta fica no chao esse tempo e some
    pontoColheita = 600,     -- pronta: 10 min no ponto (melhor nota)
    passouPasso = 120,       -- depois do ponto: -1 q a cada 2 min ...
    passouMax = 20,          -- ... ate -20 (nao morre por isso)
    varal = { rua = 3600, casa = 3000, seco = 2400 },   -- secar o galho (seco = casa/galpao com desumidificador)
    virar = { 0.4, 0.6 },    -- janela de virar: fracao do tempo do varal (no varal de 50 min: min 20-30)
    ponto = 1200,            -- depois de seco: janela para tirar sem ressecar
    resseca = 300,           -- depois do ponto: -1 de qualidade a cada isso
}

C.Planta = {
    pragaPorMin = 0.004,     -- chance por minuto de praga/fungo (so do estagio 2 em diante)
    pragaSombra = 2.0,       -- parada no escuro, praga x2
    pragaUmido = 2.0,        -- lugar coberto e abafado (sem desumidificador perto): praga x2 ...
    pragaSeco = 0.5,         -- ... e com desumidificador ligado perto: metade
    encharcaAcima = 90,      -- regar e passar disso encharca (o fim da faixa boa do cartao; a boa comeca em 30)
    secaMeio = 15,           -- planta seca com essa agua: de grave volta para sinais (um pingo nao salva) ...
    secaSai = 30,            -- ... e so fica boa com a terra umida (o comeco da faixa boa)
    galhos = { 3, 5 },       -- galhos (itens) por planta pronta
    ramos = 13,              -- cortes da colheita: a ponta + 12 pares de galhos do modelo; os itens caem espalhados por eles
    gramaBonus = 0.15,       -- grama: +15% de rendimento
    distanciaMin = 1.0,      -- m entre plantas (sem limite por pessoa, so para nao encavalar)
    alcance = 2.2,           -- m para mexer na planta
    feminizada = 0.10,       -- chance da semente do drop ja ser feminizada (sempre femea)
    polenRaio = 15.0,        -- m: macho em floracao poliniza femeas em floracao ate essa distancia
    polGalhos = 0.6,         -- polinizada: 60% dos galhos ...
    polQ = 15,               -- ... e -15 de qualidade, mas cada galho seco aparado da sementes
    polSementes = { 1, 2 },
    -- cada corte abre quando a planta tem corpo para ele (progresso 0..1) e fecha em `ate`; a desfolha vai ate a colheita
    corte = { podar = 0.35, topar = 0.47, ate = 0.667, desfolhar = 0.80 },
    poda = 1,                -- poda certa: +1 galho
    podaErro = 3,            -- poda errada: -3 q
    topo = 1,                -- cortar a ponta : +1 galho ...
    cortesPoda = 6, cortesDesfolha = 9,   -- quantas tesouradas; cada uma leva as folhas em volta
    topoAtraso = 0.05,       -- ... mas perde 5% do crescimento (~1,5 min)
    desfolhaQ = 6,           -- desfolha na floracao (planta grande): +6 q ...
    desfolhaErro = 3,        -- ... e cada bud cortado por engano tira 3 q
    desfolhaMaxErros = 3,    -- com 3 buds cortados a desfolha acaba
    queima = 5,              -- adubar na germinacao/muda: -5 q (pontas queimadas)
}

-- Cultivo indoor (spec §15): lampada UV e irrigacao, em qualquer lugar. Distancias em metros, no plano do chao.
C.Equip = {
    alcance = 2.2,           -- m para mexer
    lampada = { item = 'd11_drogas_lampada', nome = _T('Lâmpada UV'), raio = 2.0, altura = 3.0, cor = { 170, 70, 255 },
        -- modelo nosso (tools/drogas/pecas.py): prop = inteira (fantasma ao colocar); no mundo, tripe + braco que gira + cabeca que inclina
        prop = 'd11_drogas_lampada', base = 'd11_drogas_lampada_base', braco = 'd11_drogas_lampada_braco', cabeca = 'd11_drogas_lampada_cabeca', aceso = 'd11_drogas_lampada_led',
        eixo = { frente = 0.30, z = 1.80 },   -- dobradica da cabeca: m a frente do mastro, m do chao
        -- mira: g = giro em graus (0 = frente do tripe), i = inclinacao (0 = reto para baixo). O feixe cai onde a cabeca aponta: a area de `raio` m anda junto
        mira = { g = 0, i = 32 }, maxInclina = 48, alcanceMira = 6.0 },
    aspersor = { item = 'd11_drogas_aspersor', nome = _T('Irrigador'), raio = 1.5, altura = 1.5,
        -- torrinha nossa (tools/drogas/irrigador.py): prop = inteira (fantasma ao colocar); no mundo, base + cabeca que gira + braco que bate
        prop = 'd11_drogas_irrigador', base = 'd11_drogas_irrigador_base', cabeca = 'd11_drogas_irrigador_cabeca', braco = 'd11_drogas_irrigador_braco',
        rega = { liga = 14000, ciclo = 22000,   -- ms jorrando em cada ciclo (so visual)
            batida = 400, passo = 7.0, abre = 42.0,   -- ms por batida (o ritmo dos pulsos do efeito), graus que a cabeca anda, graus que o braco abre
            -- jatos na cabeca: bico grande em +x, pequeno em -x. off = ponta do bico; rot.y > 0 inclina para baixo; menor = dentro da estufa
            jatos = {
                { fx = 'ent_amb_sprinkler_crop', off = { 0.079, 0.0, 0.923 }, rot = { 0.0, 0.0, 0.0 }, escala = 0.12, estufa = 0.07 },
                { fx = 'ent_sht_water', off = { 0.079, 0.0, 0.923 }, rot = { 0.0, 67.0, 0.0 }, escala = 0.25, estufa = 0.18 },
                { fx = 'ent_amb_sprinkler_crop', off = { -0.062, 0.0, 0.916 }, rot = { 0.0, 0.0, 180.0 }, escala = 0.08, estufa = 0.05 },
            } } },
    tanque = { item = 'd11_drogas_reservatorio', nome = _T('Reservatório'), prop = 'prop_barrel_02b', litros = 120,
        raio = 8.0, altura = 3.0,   -- area onde vaso, estufa e aspersor podem ser ligados
        -- quanto cada um ocupa: cheio = 12 vasos, ou 2 estufas grandes, ou 8 pequenas, ou misturado ate `carga`
        carga = 24, pesa = { vaso = 2, aspersor = 2, estufa1 = 3, estufa6 = 12 },
        -- a mangueira sai da rosca da tampa (y +-0,122) e desce por fora numa peca rigida; a corda comeca na ponta dela, no chao
        saida = { prop = 'd11_drogas_mang_tampa', y = 0.315, z = -0.386 } },
    -- mangueira (whip_rope): a mesma preta e fina do d11_borrifador (o modelo vem do whip_fuel)
    mangueira = { look = { model = 'whip_hose_seg', modelNoShadow = 'whip_hose_seg_ns', thickness = 0.6 }, naMao = 9.5, solta = 9.5 },
    -- desumidificador: so em lugar coberto. Seca o ar ate `raio` m (atravessa parede): lugar maior precisa de mais de um.
    -- vaso (spec §23.1): posto antes, vazio; a semente vai nele pelo prompt e colher tira so a planta. manual = nao liga.
    vaso = { item = 'd11_drogas_vaso', nome = _T('Vaso'), prop = 'd11_drogas_vaso', manual = true, vaso = true },
    desum = { item = 'd11_drogas_desumidificador', nome = _T('Desumidificador'), prop = 'v_corp_humidifier', raio = 4.0, altura = 3.0, coberto = true },
    -- prensa (prop do GTA): `buds` da mesma cepa viram 1 tijolo. manual = nao liga na tomada. Cada puxada da alavanca leva `tempo` ms e
    -- termina num acerto; errar perde 1 bud e repete a puxada. teto = qualidade maxima do tijolo (64 = Comum).
    prensa = { item = 'd11_drogas_prensa', nome = _T('Prensa'), prop = 'bkr_prop_coke_press_01b', manual = true,
        buds = 25, teto = 64,
        -- 3 rodadas seguidas (0.20.1): cada toque no E baixa a alavanca, parado ela sobe. toque/cai = fracao por toque / por segundo.
        -- Cada rodada cai `mais` vezes mais rapido que a anterior e a alavanca vai ate `fundo` do curso; `volta` = ms subindo entre elas.
        -- Sem perda: passou do limite (s, por rodada), a alavanca escapa e os buds continuam com o jogador. minimo = ms que o servidor aceita.
        aperto = { toque = 0.12, cai = 0.20, mais = 1.05, fundo = { 0.6, 0.8, 1.0 }, volta = 900, limite = 20, minimo = 5000 },
        cam = { z = 1.22, dist = 1.75 },   -- painel de escolher os buds: altura do alvo e distancia da camera (m)
        -- so visual, tudo do GTA (spec §22): o jogador e a prensa tocam trechos do mesmo clipe, no mesmo relogio.
        anim = { dict = 'anim@amb@business@coc@coc_packing_hi@', jogador = 'full_cycle_v1_pressoperator', prensa = 'full_cycle_v1_cokepress',
            onde = { 0.32, -0.85, 1.0 }, giro = -2.0,   -- onde o clipe poe o jogador, no espaco da prensa (z = altura do quadril)
            -- segundos do clipe: chega na forma / ajeita a carga (repete) / a alavanca desce (o E escolhe o ponto) / sobe de volta
            chega = { 33.6, 35.0 }, ajeita = { 35.0, 36.0 }, desce = { 36.6, 38.9 }, solta = 41.0 },
        placa = 'Ram001', mesa = 1.113,   -- osso do prato (a origem dele e a face de baixo) e altura da mesa (m)
        forma = { prop = 'bkr_prop_coke_mold_02a', x = 0.02 }, tijolo = { prop = 'prop_weed_block_01', z = 0.041, fica = 5000 } },
    -- maquina de resina (modelo nosso, tools/drogas/resina.py; medidas na spec): `buds` curados Boa/Top da mesma cepa viram ate 2 g.
    -- O jogo e o Corte do d11_lockgames com calor (nivel `jogo`: tempo, faixa e quanto aguenta queimando ficam la). O servidor conta o tempo em cada zona (L.calor*).
    resina = { item = 'd11_drogas_resina_maquina', nome = _T('Máquina de resina'), manual = true,
        prop = 'd11_drogas_resina_maquina', base = 'd11_drogas_resina_corpo', placa = 'd11_drogas_resina_placa', alavanca = 'd11_drogas_resina_alavanca', visor = 'd11_drogas_resina_visor',
        cam = { z = 0.17, dist = 0.95 },
        buds = 10, jogo = 'resina',
        minimo = 0.8,            -- fracao do tempo do jogo que o servidor precisa ter visto na faixa para aceitar "pronto"
        quente = 0.30,           -- mais que essa fracao do tempo acima da faixa: passou do ponto ...
        penal = 15,              -- ... e perde isso de qualidade
        folga = 5.0,             -- s que o servidor espera depois do tempo do jogo
        ambiente = 25.0, morna = 40.0,   -- graus do visor; acima de `morna` os buds ja foram: cancelar perde
        graus = { off = 25.0, under = 65.0, ['in'] = 90.0, over = 130.0 }, demora = 1.0,   -- para onde o visor vai em cada zona, e s que ele demora
        desceZ = 0.052, giro = 92.0, eixo = { 0.045, 0.012, 0.328 },   -- fechar: a placa desce, a alavanca gira
        mesa = { 0.045, -0.025, 0.100 }, tela = { -0.0925, -0.0975, 0.1155 }, fica = 6000 },
    -- separador de galhos (modelo nosso, tools/drogas/separador.py; spec §23.11): 1 a `buds` galhos secos da mesma cepa por vez. Segurar o
    -- clique gira a manivela, `porGalho` s cada; minigame da serra (`jogo`) como forca: a leva tem `travas` trechos; sem forcar +1 q na leva, forcou perde 1 bud, forcou 2 s seguidos trava e para. Os buds ficam na
    -- bandeja, ate `cabe`, e valem varias levas.
    separador = { item = 'd11_drogas_separador', nome = _T('Separador de galhos'), manual = true,
        prop = 'd11_drogas_separador', base = 'd11_drogas_separador_corpo', manivela = 'd11_drogas_separador_manivela',
        cam = { z = 0.15, dist = 0.95 }, buds = 10, min = 1, porGalho = 3.0, travas = 3, cabe = 200,
        jogo = 'manivela', susto = 1.0, minimo = 0.8, folga = 10.0,   -- nivel do d11_lockgames; s seguidos forcando que ja contam como erro no trecho (sao `travas` trechos); fracao do tempo que o servidor exige; s de folga no relogio
        -- quem gira: onde fica (x, y no espaco da maquina, giro) do lado da manivela ou na frente; a mao direita segue o cabo dela (punho = x, raio)
        lugares = { { 0.70, -0.08, 90.0 }, { 0.10, -0.54, 0.0 } }, punho = { 0.045, 0.125 },
        anim = { mesa = { 'mini@repair', 'fixing_a_ped' }, chao = { 'amb@world_human_gardener_plant@male@base', 'base' } },
        eixo = { 0.162, 0.070, 0.190 }, giro = 300.0,                -- manivela: eixo e graus por segundo
        fundo = { 0.0, -0.109, 0.055 }, passo = { 0.040, 0.036 },     -- bandeja: meio do fundo e espaco entre os buds (6 x 3)
        furo = { 0.055, -0.026, 0.222 }, entra = 0.10, escala = 0.42, ver = 12.0 },   -- o galho entra por aqui, `entra` metros; galho e buds em `escala`, so a `ver` m
    -- estufas (modelo nosso, tools/drogas/estufa.py: medidas e vagas saem de la). A luz UV ja vem no teto e so pega quem esta
    -- dentro. vagas = centro de cada vaso { x, y } no espaco do prop (a porta olha para -y); luzes = paineis do teto.
    estufa1 = { item = 'd11_drogas_estufa_1', nome = _T('Estufa individual'), prop = 'd11_drogas_estufa_1', led = 'd11_drogas_estufa_led_1', estufa = true,
        rolo = 'd11_drogas_estufa_rolo_1', porta = 'd11_drogas_estufa_porta_1',   -- frente aberta (enrolada) e fechada
        larg = 1.20, prof = 1.20, alto = 2.30, piso = 0.02, vagas = { { 0.0, 0.0 } }, luzes = { { 0.0, 0.0 } } },
    estufa6 = { irrigador = { d = 'd11_drogas_mang_tenda_d', e = 'd11_drogas_mang_tenda_e' },   -- so liga na agua com um irrigador instalado no centro
        item = 'd11_drogas_estufa_6', nome = _T('Estufa para 6 vasos'), prop = 'd11_drogas_estufa_6', led = 'd11_drogas_estufa_led_6', estufa = true,
        rolo = 'd11_drogas_estufa_rolo_6', porta = 'd11_drogas_estufa_porta_6',
        larg = 3.30, prof = 2.25, alto = 2.30, piso = 0.02, luzes = { { -1.05, 0.0 }, { 0.0, 0.0 }, { 1.05, 0.0 } },
        vagas = { { -1.05, -0.53 }, { 0.0, -0.53 }, { 1.05, -0.53 }, { -1.05, 0.53 }, { 0.0, 0.53 }, { 1.05, 0.53 } } },
}
C.Irriga = { abaixo = 40, ate = 75, litros = 2, vazao = 2.5, passo = 2000 }   -- agua < 40%: enche ate 75% (nao encharca) e gasta 2 L; vazao = % por segundo (seca a 75% = 30 s), passo = ms entre as contas

C.Buds = { porGalho = { 3, 5 }, cortes = 3, perfeito = 1 }   -- aparar: 3 skill checks; acerto +1 q, erro perde 1 bud; acertou todos: +`perfeito` bud (so na mao)
-- Pote de cura (spec §23.7): um bau so de buds. Cada pilha cura no tempo da cepa dela (C.Cepas.cura, segundos) e ganha `ganho`
-- de qualidade. `passo` = de quantos em quantos % o andamento aparece no bud.
C.Pote = { slots = 10, maxBuds = 100, ganho = 8, passo = 5 }
-- Ferramenta do modo planta na mao do jogador, para os OUTROS verem (quem usa ve a 3D que segue o mouse). 28422 = mao direita.
C.NaMao = {
    regar = { item = 'd11_drogas_regador', prop = { model = 'prop_wateringcan', bone = 28422, offset = { -0.082, 0.354, -0.04 }, rot = { -59.871, -77.918, 113.9 } } },   -- medido em shared/agua.lua (poses.planta)
    adubar = { item = 'd11_drogas_adubo', prop = { model = 'd11_drogas_adubo_pote', bone = 28422, offset = { 0.0, 0.0, 0.0 }, rot = { 0.0, 0.0, 0.0 } } },
    tratar = { item = 'd11_drogas_fungicida', prop = { model = 'bkr_prop_weed_spray_01a', bone = 28422, offset = { 0.0, 0.0, 0.0 }, rot = { 0.0, 0.0, 0.0 } } },
    colher = { prop = { model = 'prop_cs_scissors', bone = 28422, offset = { 0.0, 0.0, 0.0 }, rot = { 0.0, 0.0, 0.0 } } },
}
for _, k in ipairs({ 'podar', 'topar', 'desfolhar' }) do C.NaMao[k] = { item = 'd11_drogas_tesoura', prop = C.NaMao.colher.prop } end
C.Tema = 'escuro'   -- cartoes e modo inspecionar: 'escuro' ou 'claro'
-- Modo inspecionar: segundos segurando o clique (soltar pausa, nao perde o que ja fez).
-- regar: segundos para ir de 0 a 100% de agua; sobe aos poucos e fica onde o jogador soltar.
-- Controle nas telas de camera: mira (alturas da tela por segundo, quanto anda em cima de um alvo, forca do ima), giro (graus/s), subir, zoom (m/s) e o direcional.
C.Controle = { vel = 0.75, lento = 0.45, gruda = 10.0, gira = 110.0, sobe = 0.5, zoom = 1.2, pulo = { [188] = { 0, -1 }, [187] = { 0, 1 }, [189] = { -1, 0 }, [190] = { 1, 0 } } }
C.Segurar = { regar = 8.0, adubar = 7.0, tratar = 5.0 }   -- regar = segundos segurando para ir de 0 a 100%
C.Varal = { ganchos = 16, haste = 0.27, alcance = 2.5 }   -- 2 hastes a +-0,27 m do meio: ganchos 1-8 na da frente (-y), 9-16 na de tras

-- Solo (spec §23.5): multiplica a nota da planta. nota: 'bom' | 'medio' | 'fraco' (cor e nome no fantasma e no cartao).
C.Solo = {
    vaso  = { k = 1.00, nota = 'bom' },
    terra = { k = 1.00, nota = 'bom' },
    grama = { k = 0.85, nota = 'medio' },
    seca  = { k = 0.65, nota = 'fraco' },
}
C.SoloAdubo = 'd11_drogas_terra_adubada'   -- 1 saco na cova ao plantar: grama e terra seca contam como solo bom

-- Chao que aceita planta sem vaso: hash do material, como o jogo devolve (o joaat do nome nao bate).
-- Chao desconhecido vai para o log do servidor ("[d11_drogas] chao desconhecido"): somar o numero aqui.
C.Chao = {
    terra = { -1942898710, -700658213, 1635937914, 1109728704 },            -- terra arada (fazenda), terra solta, barro mole, barro fundo
    grama = { 1333033863, -1286696947, -461750719, -1833527165,              -- grama, curta, alta, feno
        581794674, -913351839, -2041329971 },                                -- arbusto, gravetos, folhas
    seca = { -1885547121, 1144315879, 560985072, 951832588, 2128369009,      -- estrada de terra, argila dura e mole, cascalho fino e grosso
        -1595148316, 510490462, -1907520769, 509508168, 909950165 },         -- areia: solta, batida, trilha, funda, molhada
}

-- Qualidade: faixas (nome que aparece no item).
C.Faixas = { { 85, 'Top' }, { 65, _T('Boa') }, { 40, _T('Comum') }, { 0, _T('Prensado') } }

-- Itens. Imagens: html/img/items/<key>.webp (com cor: <key>_<cor>.webp).
local fields = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'qNome', label = _T('Qualidade') } }
local fieldsGalho = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'qNome', label = _T('Qualidade') }, { key = 'sementesNome', label = _T('Sementes') } }
-- Bandeja de bolar (spec §23.8.0; modelo nosso, tools/drogas/bandeja_pecas.py). Usa do bolso (ate `bolso` buds por vez) ou colocada (ate `leva`).
-- Cada produto gasta `buds` buds e `rende` do material `extra` e faz `rende` itens. Baseado: um bud por vez no dichavador (`voltas` da tampa),
-- seda, piteira (so nas cores de `piteira`: o baseado delas tem), `punhados` da pilha e puxar para cima `curso` metros; mais rapido que `rapido`
-- (cursos por segundo) sai torto. Medidas em metros no espaco da bandeja, com o jogador do lado -y. minimo/moer = ms que o servidor exige.
C.Bandeja = {
    leva = 10, bolso = 5, semCura = 10, torto = 5, rapido = 2.2, minimo = 900, moer = 700, ensaca = 250, parado = 180,
    voltas = 2.0, voltaMais = 0.5, cabe = 5, duplo = 400, abertos = 3,   -- dichavador: voltas de 1 bud e a mais por bud, quantos cabem, ms entre os dois cliques que abrem e fecham a tampa; sedas (ou saquinhos) fora da caixa
    -- controle: velocidade da mao com o analogico todo empurrado (m/s), quanto ela anda em cima de uma peca, forca do ima, e o direcional
    controle = { vel = 0.30, lento = 0.5, gruda = 10.0, pulo = { [188] = { 0, 1 }, [187] = { 0, -1 }, [189] = { -1, 0 }, [190] = { 1, 0 } } },
    punhados = 3, curso = 0.055, piteira = { natur = true, maroon = true, romance = true },
    produtos = {
        { id = 'baseado', nome = _T('Baseado'), um = _T('baseado'), varios = _T('baseados'), buds = 1, rende = 4, extra = 'd11_drogas_seda', dichavar = true },
        { id = 'saco_1g', nome = _T('Saco 1 g'), um = _T('saquinho'), varios = _T('saquinhos'), buds = 1, rende = 1, extra = 'd11_drogas_saquinho' },
        { id = 'saco_35g', nome = _T('Saco 3,5 g'), um = _T('saquinho'), varios = _T('saquinhos'), buds = 4, rende = 1, extra = 'd11_drogas_saquinho', peso = _T('3,5 g') },
    },
    fundo = 0.0036, meia = { 0.222, 0.144 },                       -- fundo da bandeja e ate onde uma peca pode ir (x, y)
    painel = { y = -0.02, dist = 1.00, sobe = 52.0, fov = 40.0, lado = 0.26 }, perto = { y = -0.030, dist = 0.62, sobe = 58.0, fov = 35.0, lado = 0.0 },
    frente = 0.44, alto = -0.02,                                   -- do bolso: quanto a frente do jogador e acima do meio do corpo
    anim = { pe = { 'mini@repair', 'fixing_a_ped' }, chao = { 'amb@world_human_gardener_plant@male@base', 'base' } }, ver = 12.0,
    -- onde cada coisa comeca { x, y, giro } e a meia medida dela { x, y }, para pegar e para nao cair em cima de outra
    lugar = { dich = { -0.080, 0.045, 0.0 }, tampa = { -0.002, 0.100, -20.0 }, pilha = { -0.115, -0.088, 0.0 }, seda = { 0.075, 0.108, 4.0 }, pit = { 0.150, 0.110, -6.0 },
        saqs = { 0.100, 0.105, 3.0 }, pronto = { 0.160, -0.068, 0.0 },
        papel = { { 0.010, -0.070 }, { 0.010, -0.112 }, { 0.010, -0.028 } }, solta = { { 0.150, 0.060 }, { 0.110, 0.060 }, { 0.070, 0.060 } },   -- se soltou em cima de algo
        saco = { { -0.012, -0.060 }, { 0.061, -0.060 }, { -0.085, -0.060 } }, saco35 = { { 0.030, -0.055 }, { -0.072, -0.055 } },
        mini = { { -0.020, -0.055 }, { 0.035, -0.055 }, { 0.090, -0.055 }, { -0.020, -0.010 }, { 0.035, -0.010 }, { 0.090, -0.010 }, { -0.075, -0.055 } } },   -- capsula
    meias = { bud = { 0.018, 0.018 }, dich = { 0.034, 0.034 }, tampa = { 0.034, 0.034 }, pilha = { 0.032, 0.028 }, solta = { 0.015, 0.006 }, seda = { 0.040, 0.028 }, pit = { 0.022, 0.026 },
        saqs = { 0.039, 0.036 }, papel = { 0.061, 0.018 }, saco = { 0.033, 0.045 }, saco35 = { 0.048, 0.061 }, mini = { 0.024, 0.021 }, pronto = { 0.044, 0.062 } },
    buds = { { -0.185, 0.085 }, { -0.150, 0.100 }, { -0.190, 0.040 }, { -0.150, 0.056 }, { -0.180, 0.000 }, { -0.142, 0.012 }, { -0.195, -0.045 }, { -0.112, 0.112 }, { -0.200, 0.118 }, { -0.196, -0.090 } },
}
-- Estampas da bandeja { id, nome }: cada uma e um item, um modelo (d11_drogas_bandeja_<id>) e uma foto. Artes em tools/drogas/estampas.
C.Estampas = { { 'folhas', _T('folhas') }, { 'praia', _T('pôr do sol') }, { 'preta', _T('preta') }, { 'carros', _T('rolê na contramão') }, { 'anime', _T('olhar de fim de tarde') },
    { 'psicodelica', _T('terceiro olho') }, { 'cogumelo', _T('clareira acesa') }, { 'balagato', 'Bala Gato' }, { 'polvo', _T('cédula do polvo') } }
for _, e in ipairs(C.Estampas) do
    local arte, nome = e[1], e[2]
    C.Equip['bandeja_' .. arte] = { item = 'd11_drogas_bandeja_' .. arte, nome = _T('Bandeja de bolar'), prop = 'd11_drogas_bandeja_' .. arte, manual = true, bandeja = true, estampa = nome, cam = C.Bandeja.painel }
end

C.Itens = {
    d11_drogas_semente = { name = _T('Semente de cannabis'), desc = _T('Usar: planta no chão (grama ou terra). No vaso, plante pelo prompt do vaso. Regular: pode nascer macho (sem buds).'),
        weight = 0.01, stack = true, maxStack = 50, usable = true,
        metaFields = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'tipoNome', label = _T('Tipo') },
            { key = 'genNome', label = _T('Genética'), value = _T('Comum') } } },
    d11_drogas_polen = { name = _T('Pólen de cannabis'), desc = _T('De uma planta macho. Olhe para uma fêmea em floração e escolha Polinizar: as sementes misturam a genética dos dois.'),
        weight = 0.01, stack = true, maxStack = 20, metaFields = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'gen', label = _T('Genética') } } },
    d11_drogas_vaso = { name = _T('Vaso'), desc = _T('Usar: coloca o vaso em qualquer chão (calçada, laje, garagem) ou numa estufa. Depois plante a semente pelo prompt dele; colher deixa o vaso.'),
        weight = 1.5, stack = true, maxStack = 10, usable = true },
    d11_drogas_lampada = { name = _T('Lâmpada UV'), desc = _T('Usar: coloca no lugar. Em lugar coberto a planta só cresce debaixo da luz. Escolha Mirar a lâmpada para levar o feixe até as plantas.'), weight = 1.0, stack = true, maxStack = 10, usable = true },
    d11_drogas_aspersor = { name = _T('Irrigador'), desc = _T('Usar: coloca no lugar. Rega sozinho as plantas a até 1,5 m. Também se instala na estufa grande. Ligue num Reservatório pela mangueira.'), weight = 0.5, stack = true, maxStack = 10, usable = true },
    d11_drogas_reservatorio = { name = _T('Reservatório de água'), desc = _T('Usar: coloca no lugar. Guarda 120 L. Ligue por mangueira, a até 8 m: 12 vasos, 8 estufas pequenas ou 2 grandes. Enche com o Regador ou puxando a mangueira até a água.'), weight = 6.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_regador = { name = _T('Regador'), desc = _T('Olhe para a planta e escolha Regar no prompt. Cabem 20 L: encha numa torneira, hidrante, rio, mar ou no Reservatório.'), weight = 1.0,
        stack = false, maxStack = 1, metaFields = { { key = 'aguaNome', label = _T('Água'), value = _T('vazio') } } },
    d11_drogas_adubo = { name = _T('Fertilizante'), desc = _T('Olhe para a planta e escolha Fertilizar no prompt.'), weight = 0.5, stack = true, maxStack = 20 },
    d11_drogas_terra_adubada = { name = _T('Terra adubada'), desc = _T('Tenha no inventário ao plantar no chão: 1 saco deixa a grama ou a terra seca tão boa quanto a de fazenda.'), weight = 1.0, stack = true, maxStack = 10 },
    d11_drogas_fungicida = { name = _T('Spray fungicida'), desc = _T('Quando a planta tiver praga: olhe para ela e escolha Aplicar fungicida.'), weight = 0.4, stack = true, maxStack = 10 },
    d11_drogas_varal = { name = _T('Varal de secagem'), desc = _T('Cavalete de madeira com duas hastes: seca 16 galhos. Monta em qualquer lugar.'),
        weight = 4.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_desumidificador = { name = _T('Desumidificador'), desc = _T('Usar: coloca no lugar (só coberto). Seca o ar a até 4 m: varal mais rápido e menos praga. Lugar maior precisa de mais de um.'),
        weight = 3.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_estufa_1 = { name = _T('Estufa individual'), desc = _T('Usar: monta no lugar. Cabe 1 vaso e já vem com luz UV.'), weight = 5.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_estufa_6 = { name = _T('Estufa para 6 vasos'), desc = _T('Usar: monta no lugar (3,3 x 2,3 m). Cabem 6 vasos e já vem com luz UV.'), weight = 14.0, stack = false, maxStack = 1, usable = true },
    d11_drogas_galho = { name = _T('Galho de cannabis'), desc = _T('Recém colhido. No varal, escolha Mexer nos galhos e pendure um por um.'), weight = 0.3,
        stack = true, maxStack = 20, metaFields = fieldsGalho },
    d11_drogas_galho_seco = { name = _T('Galho seco'), desc = _T('Usar (com a tesoura no inventário): apara os buds.'), weight = 0.15,
        stack = true, maxStack = 20, usable = true, metaFields = fieldsGalho },
    d11_drogas_tesoura = { name = _T('Tesoura de poda'), desc = _T('Podar a planta no vegetativo (prompt) e aparar o Galho seco.'), weight = 0.2, stack = false, maxStack = 1 },
    d11_drogas_bud = { name = _T('Bud de cannabis'), desc = _T('Deixe no Pote de cura para melhorar; use a Bandeja de bolar para embalar ou bolar.'), weight = 0.01, stack = true,
        maxStack = 100, metaFields = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'qNome', label = _T('Qualidade') },
            { key = 'curaNome', label = _T('Cura') } } },
    d11_drogas_pote = { name = _T('Pote de cura'), desc = _T('Abrir: arraste os buds para dentro e espere. Cabem 100 buds, de qualquer cepa, e cada um cura no seu tempo.'), weight = 0.6,
        stack = false, maxStack = 1, metaFields = { { key = 'conteudo', label = _T('Dentro'), value = _T('Vazio') } } },
    d11_drogas_saquinho = { name = _T('Saquinho zip'), desc = _T('Vazio. Gasta ao embalar na Bandeja de bolar.'), weight = 0.01, stack = true, maxStack = 100 },
    d11_drogas_seda = { name = _T('Seda'), desc = _T('Com piteira. Gasta ao bolar na Bandeja de bolar.'), weight = 0.01, stack = true, maxStack = 100 },
    d11_drogas_saco_1g = { name = _T('Saco de weed (1 g)'), desc = _T('Pronto para vender.'), weight = 0.02, stack = true, maxStack = 50,
        metaFields = fields },
    d11_drogas_saco_35g = { name = _T('Saco de weed (3,5 g)'), desc = _T('Pronto para vender.'), weight = 0.05, stack = true, maxStack = 30,
        metaFields = { { key = 'cepaNome', label = _T('Cepa') }, { key = 'qNome', label = _T('Qualidade') }, { key = 'pesoNome', label = _T('Peso') } } },
    d11_drogas_prensa = { name = _T('Prensa'), desc = _T('Usar: coloca no lugar. Junta 25 buds da mesma cepa em 1 tijolo.'), weight = 12.0, stack = false,
        maxStack = 1, usable = true },
    d11_drogas_tijolo = { name = _T('Tijolo de weed'), desc = _T('25 buds prensados. Só vende no atacado, não na rua.'), weight = 0.25, stack = true, maxStack = 20,
        metaFields = fields },
    d11_drogas_resina_maquina = { name = _T('Máquina de resina'), desc = _T('Usar: coloca no lugar. 10 buds curados (Boa ou Top) da mesma cepa viram até 2 g de resina.'), weight = 6.0,
        stack = false, maxStack = 1, usable = true },
    d11_drogas_separador = { name = _T('Separador de galhos'), desc = _T('Usar: coloca no lugar. Tira os buds de até 10 galhos secos por vez e guarda na bandeja.'), weight = 8.0,
        stack = false, maxStack = 1, usable = true },
    d11_drogas_resina = { name = _T('Resina (1 g)'), desc = _T('Pronta para vender.'), weight = 0.01, stack = true, maxStack = 50, metaFields = fields },
    d11_drogas_baseado = { name = _T('Baseado'), desc = _T('Fumar ou vender.'), weight = 0.01, stack = true, maxStack = 30, metaFields = fields },
}

for _, e in ipairs(C.Estampas) do
    local arte, I = e[1], { name = _T('Bandeja de bolar (%s)'):format(e[2]) }
    C.Itens['d11_drogas_bandeja_' .. arte] = I
    I.desc, I.weight, I.stack, I.maxStack, I.usable = _T('Usar: abre na sua frente, em qualquer lugar. Colocar: fica numa mesa ou no chão e cabe o dobro.'), 0.4, false, 1, true
    I.contextOptions = { { action = 'd11_drogas:por_' .. arte, label = _T('Colocar'), order = 2 } }
end

-- Itens por cepa (spec §23.4, F2): estes 9 existem um por cepa, d11_drogas_<tipo>_<cepa> ("Bud de OG Kush"). Copiam a
-- definicao do item sem cepa acima; a imagem e a foto do tipo na cor da cepa (<tipo>_<cor>.webp, tools/drogas/itens_cepa.py
-- e pecas_build.sh). O item sem cepa fica registrado so para converter: quem tem um (bolso, bau, porta-malas, chao, drop
-- da semente) recebe o da cepa ao entrar no inventario (server/itens.lua, converter).
C.PorCepa = { semente = _T('Semente de %s'), galho = _T('Galho de %s'), galho_seco = _T('Galho seco de %s'), bud = _T('Bud de %s'),
    saco_1g = _T('Saco de %s (1 g)'), saco_35g = _T('Saco de %s (3,5 g)'), tijolo = _T('Tijolo de %s'), resina = _T('Resina de %s (1 g)'),
    baseado = _T('Baseado de %s') }
function Drogas.item(tipo, cepa) return ('d11_drogas_%s_%s'):format(tipo, C.Cepas[cepa] and cepa or 'og_kush') end
-- 'd11_drogas_bud_og_kush' -> 'bud', 'og_kush'; item sem cepa ('d11_drogas_bud') -> 'bud', nil; outro -> nil
function Drogas.itemCepa(nome)
    nome = tostring(nome)
    for _, cepa in ipairs(C.CepaOrdem) do
        local tipo = nome:match('^d11_drogas_(.+)_' .. cepa .. '$')
        if tipo and C.PorCepa[tipo] then return tipo, cepa end
    end
    local tipo = nome:match('^d11_drogas_(.+)$')
    if tipo and C.PorCepa[tipo] then return tipo, nil end
end
-- Modelo do item no chao, na mao e no porta-malas (campo `prop` do item no WHIP). %s = cor da cepa. Os grandes vao na caixa: desmontados.
C.NoChao = {
    bud = 'd11_drogas_bud_%s', galho = 'd11_drogas_galhochao_%s_fresco', galho_seco = 'd11_drogas_galhochao_%s_seco',
    saco_1g = 'd11_drogas_saco1_%s', saco_35g = 'd11_drogas_saco35_%s', resina = 'd11_drogas_resina', tijolo = 'prop_weed_block_01',
    baseado = 'd11_drogas_baseado_%s', semente = 'prop_paper_bag_small', polen = 'prop_paper_bag_small', saquinho = 'prop_paper_bag_small',
    pote = 'd11_drogas_potevidro', vaso = 'd11_drogas_vaso', adubo = 'd11_drogas_adubo_pote', aspersor = 'd11_drogas_irrigador',
    resina_maquina = 'd11_drogas_resina_maquina', separador = 'd11_drogas_separador', reservatorio = 'prop_barrel_02b', regador = 'prop_wateringcan',
    desumidificador = 'v_corp_humidifier', tesoura = 'prop_cs_scissors', fungicida = 'bkr_prop_weed_spray_01a', seda = 'p_cs_papers_02',
    terra_adubada = 'prop_feed_sack_01', lampada = 'prop_cs_cardbox_01', varal = 'prop_cs_cardbox_01',
    prensa = 'prop_cs_cardbox_01', estufa_1 = 'prop_cs_cardbox_01', estufa_6 = 'prop_cs_cardbox_01',
}
for _, e in ipairs(C.Estampas) do C.NoChao['bandeja_' .. e[1]] = 'd11_drogas_bandeja_' .. e[1] end
for tipo, prop in pairs(C.NoChao) do C.Itens['d11_drogas_' .. tipo].prop = prop:format('natur') end
for tipo, nome in pairs(C.PorCepa) do
    local base = C.Itens['d11_drogas_' .. tipo]
    for _, cepa in ipairs(C.CepaOrdem) do
        local item = {}
        for k, v in pairs(base) do item[k] = v end
        item.name = nome:format(C.Cepas[cepa].label)
        item.prop = C.NoChao[tipo]:format(C.Cepas[cepa].cor)
        item.image = ('html/img/items/d11_drogas_%s_%s.webp'):format(tipo, C.Cepas[cepa].cor)
        if tipo == 'semente' then item.desc = C.Cepas[cepa].jeito .. ' ' .. base.desc end
        item.metaFields = {}   -- a cepa ja esta no nome
        for _, f in ipairs(base.metaFields or {}) do if f.key ~= 'cepaNome' then item.metaFields[#item.metaFields + 1] = f end end
        C.Itens[Drogas.item(tipo, cepa)] = item
    end
    base.name, base.usable = base.name .. _T(' (antigo)'), false
    base.desc = _T('Item de antes das cepas separadas: vira o item da cepa dele quando entra no seu inventário.')
end

-- Venda de rua (d11_street_dealing, por enquanto; a venda nova vem na D2). Preco base por unidade.
C.Venda = {
    d11_drogas_saco_1g = { min = 18, max = 30 },
    d11_drogas_resina = { min = 150, max = 200 },
    d11_drogas_saco_35g = { min = 70, max = 100 },
    d11_drogas_baseado = { min = 12, max = 20 },
}
do   -- o preco vale para o item de cada cepa (C.Cepas.preco; o sem cepa vira o da cepa antes de vender)
    local novos = {}
    for item, v in pairs(C.Venda) do
        for _, cepa in ipairs(C.CepaOrdem) do 
            local k = C.Cepas[cepa].preco
            novos[Drogas.item((Drogas.itemCepa(item)), cepa)] = { min = math.floor(v.min * k + 0.5), max = math.floor(v.max * k + 0.5) }
        end
    end
    for item, v in pairs(novos) do C.Venda[item] = v end
end

C.Admin = 'command'   -- ace para /drogasprops e os comandos de teste
