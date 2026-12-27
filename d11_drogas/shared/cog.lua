-- DLC de cogumelos, a "Lua" (nivel 3; spec docs/SPEC-DROGAS-COGUMELOS.md). Config, itens e as contas puras (mesma conta no
-- servidor, que vale, e nos testes: tests/cog_spec.lua). Processo inventado: nada aqui e receita, substancia ou insumo real.
-- TODOS os numeros sao sugestao da spec §19 (o D11 decide): estao aqui para trocar num lugar so.
local C, L = Drogas.Config, Drogas.L
local MIN = 60

C.Cog = {
    ligado = true,   -- false: os itens existem mas nada do nivel 3 funciona
    ordem = { 'lua', 'roxo', 'prata', 'mortis', 'brasa', 'calice' },
    -- rende: multiplica as unidades do canteiro. viagem: minutos (N20). sub: como a variedade se da em cada substrato (§5, P14).
    variedades = {
        lua = { nome = _T('Olho-de-lua'), rende = 1.00, viagem = 10, sub = { palha = 'bom', madeira = 'ok', grao = 'ok' } },
        roxo = { nome = _T('Véu-roxo'), rende = 0.85, viagem = 14, sub = { palha = 'otimo', madeira = 'ruim', grao = 'ok' } },
        prata = { nome = _T('Dedo-de-prata'), rende = 0.65, viagem = 18, sub = { palha = 'ruim', madeira = 'otimo', grao = 'ok' } },
        mortis = { nome = 'Mortis', rende = 0.50, viagem = 8, sub = { palha = 'ruim', madeira = 'otimo', grao = 'ruim' }, zumbis = true },   -- P12
        brasa = { nome = _T('Casco-de-brasa'), rende = 0.90, viagem = 6, sub = { palha = 'ok', madeira = 'ok', grao = 'otimo' } },             -- P13
        calice = { nome = _T('Cálice-azul'), rende = 0.75, viagem = 16, sub = { palha = 'otimo', madeira = 'ok', grao = 'ok' } },             -- P13
    },
    substratos = { 'palha', 'madeira', 'grao' },
    subNome = { palha = _T('palha'), madeira = _T('madeira'), grao = _T('grão') },
    combina = {   -- rende: unidades; tempo: quanto o crescimento demora
        otimo = { rende = 1.15, tempo = 0.85 }, bom = { rende = 1.00, tempo = 1.00 }, ok = { rende = 0.85, tempo = 1.15 }, ruim = { rende = 0.60, tempo = 1.40 },
    },
    fecundar = { minimo = 2, despejar = 2.6 },   -- cena 3D (§22): segundos que a bancada precisa estar aberta antes de valer um saco
    saco = {        -- descanso do saco fecundado (§7, N4 a N6)
        boa = { 12 * MIN, 25 * MIN }, bonus = 20, cedo = 10, tarde = 15,   -- nota: cedo sobe ate `cedo`; na janela `bonus`; depois dela `tarde`
        envelhece = 35 * MIN, perde = MIN,                                 -- passou disso: -1 a cada `perde`
        lixo = 60 * MIN,
        fora = 0.7,                                                        -- fora da prateleira descansa mais devagar
        contamina = { prateleira = 0.005, fora = 0.02 },                   -- chance por minuto
        estagios = { 0.35, 0.85 },                                         -- fracao da janela boa em que o saco vira listrado e depois tomado
    },
    umidade = {     -- §9.1 (N7, N8)
        seca = 40, boa = { 55, 75 }, alta = 90,
        nota = 20, meia = 10,
        naoVinga = 0.5,          -- abaixo de `seca` ao comecar: chance de a teia nao pegar
        devagar = 0.7,           -- 40 a 55: cresce nesse ritmo
        mofoAlta = 3.0,          -- 75 a 90: mofo x
        pragaEncharcada = 3.0,   -- acima de 90: praga x
        rendeEncharcada = 0.7,
        cai = 0.25,              -- pontos por minuto depois de comecar (70 aguenta uma leva; para a segunda tem de remolhar)
        remolhar = 5,            -- nota que custa puxar o andar e borrifar de novo, depois de comecar
        sessao = 120,            -- borrifadas a menos de 2 min uma da outra contam como a mesma puxada (custa a nota uma vez so)
        borrifada = 6,           -- pontos de umidade por borrifada
    },
    acomodar = 10,  -- nota maxima do passo de acomodar (§9 passo 3)
    naoPegou = 10 * MIN,   -- canteiro que comecou seco demais: depois disso da para ver que a teia nao pegou
    cresce = 40 * MIN,   -- teia -> pinos -> botoes -> abertos -> maduros (N9)
    problema = {    -- §10 (N10 a N12)
        chance = { bem = 0.008, mal = 0.06 },   -- por minuto
        sinais = 10 * MIN, grave = 10 * MIN,
        mofo = { arrancar = 0.8, nota = 15 },   -- arrancar o canto: rende x 0,8; chegou em grave: -15 de nota; passou de grave: canteiro perdido
        praga = { rende = 0.7, raio = 3.0 },    -- chegou em grave: rende x 0,7 (e de novo se passar do grave); passa para canteiros a 3 m
        cuidado = 10, porProblema = 5,          -- nota de cuidado: 10 menos 5 por problema que apareceu
    },
    colheita = {    -- §11 (N13)
        levas = { 12, 8, 5 },
        mostra = 12,                            -- quantos cogumelos cabem desenhados na terra do canteiro (L.cogTufoPos)
        botoes = { rende = 0.6 },               -- colher em botoes/abertos: 60% e sem a nota de colheita
        nota = 10, folga = 10 * MIN, passa = 2 * MIN,   -- maduro ha mais de `folga`: -1 a cada `passa`
    },
    fresco = { murcha = 30 * MIN, lixo = 60 * MIN, nota = 10 },   -- N14
    secar = {       -- §12.1 (N15, N16)
        tempo = { fora = 90 * MIN, longe = 45 * MIN, perto = 25 * MIN },
        teto = { fora = 50, longe = 80, perto = 100 },
        nota = 30,
        folga = 15 * MIN, resseca = MIN, maxResseca = 30,   -- so resseca com vento em cima
        lugares = 24,   -- lugares da secadora (3 telas x 4 colunas x 2 filas), um cogumelo em cada
        porPersonagem = 2,
        cone = { perto = 2.0, longe = 4.0, abre = 28.0, alto = 1.3 },   -- metros, meio angulo em graus, e diferenca de altura aceita
    },
    prateleira = { niveis = 3, vagas = 3, porPersonagem = 2 },   -- prateleira de aco, so para os sacos descansarem: o modelo saiu 3 x 3 (N17)
    canteiros = { andares = 3, porPersonagem = 2 },   -- prateleira de canteiros (§23): 3 andares, um canteiro em cada. porPersonagem e sugestao (o D11 decide)
    -- Chocolate (doce de Lua) e a base dele: so os itens, SEM jeito de fazer aqui (pedido do D11, 2026-12-26). O dono do servidor poe uma receita
    -- no sistema de crafting dele, ou desliga com false: os itens nem sao criados. Passo a passo no README.md.
    doce = true,
    rende = { g1 = 1, g35 = 4, saquinho = 5 },   -- quanto entra por unidade: secos (N18; 3,5 g arredonda para 4); saquinho = capsulas (sugestao)
    capsulas = 3,   -- capsulas que 1 po enche (D11, 2026-12-26; antes eram 3 pos por capsula)
    triturar = { porUnidade = 2, travas = 2, cabe = 10 },   -- N19
    borrifador = { usos = 100 },   -- P10; borrifadas por enchida (era 20: o D11 pediu 5 vezes mais). Enche em server/agua.lua
    faixas = { { 85, _T('Lua cheia') }, { 65, _T('Boa') }, { 40, _T('Comum') }, { 0, _T('Fraca') } },   -- §13
}
local K = C.Cog

-- ------------------------------------------------------------------ a viagem (§14; fatia 5). Tudo aqui e sugestao (N20 a N29): mexer a vontade.
K.viagem = {
    fases = { subida = 0.20, pico = 0.50 },   -- parte da duracao; o resto e a descida (§14.1)
    nota = { 0.7, 1.2 },                      -- nota 0 dura 70% dos minutos da variedade; nota 100, 120%
    mole = 120,                               -- s de andar mole depois do fim
    -- por forma: espera = s ate comecar a subir; dura = multiplica a duracao; mau = soma na chance do mau barato
    forma = { seco = {}, pacote1 = {}, pacote35 = { dura = 1.3, mau = 0.10 }, capsula = { mau = -0.05 }, comestivel = { espera = 180, dura = 1.5 } },
    -- mau barato (§14.4): chance conferida a cada `cada` s do pico. O que soma e o que tira:
    mau = { base = 0.10, cada = 30, sozinho = 0.10, acompanhado = -0.10, perto = 5.0, escuro = 0.05, dentro = 0.05, fraca = 0.10, notaFraca = 40, dose = 0.15, teto = 0.60,
        forte = { roxo = 0.05, prata = 0.05, mortis = 0.10, calice = -0.05 },
        passa = 0.50,                 -- com alguem perto, chance de passar a cada conferida
        cair = 0.25, caido = 120 },   -- no mau barato, chance de cair a cada conferida; s no chao (ou ate o calmante)
    calmante = { alcance = 3.0, resto = 0.25 },   -- m ate quem esta surtando; quanto sobra do resto da viagem
    zumbis = { apos = 20, min = 3, max = 5, perto = 10.0, longe = 20.0, some = 60.0, toca = 1.3, ped = 'u_m_y_zombie_01', alfa = 170 },   -- Mortis (§4.1): s depois de entrar no pico
    -- cliente (conferir em jogo): filtros de cor do GTA que se revezam a cada `troca` s, a forca vai a zero entre um e outro
    cor = { lua = { 'drug_flying_base', 'rply_saturation' }, roxo = { 'drug_flying_01', 'spectator6' }, prata = { 'drug_flying_02', 'ChopVision', 'spectator5' },
        mortis = { 'DRUG_gas_huffin', 'hud_def_desat_cold' }, brasa = { 'REDMIST', 'rply_saturation' }, calice = { 'hud_def_desat_cold', 'drug_flying_02' } },
    corMau = 'DeathFailOut', troca = 25, forcaCor = 0.9, camera = 0.5,
    luz = { lua = { 190, 215, 255 }, roxo = { 170, 90, 255 }, prata = { 220, 230, 240 }, mortis = { 120, 255, 140 }, brasa = { 255, 120, 40 }, calice = { 60, 140, 255 } },
    mata = { max = 14, cada = 4, vive = 40, cresce = 3.0, escala = { 5.0, 12.0 }, tras = { 2.0, 7.0 }, lado = 3.5 },   -- cogumelos que nascem atras de quem usou
    olhar = { tempo = 1.5, graus = 6.0, longe = 30.0 },   -- olhou direto: some
    olham = { cada = 3, raio = 15.0, max = 4 },           -- NPCs que viram o rosto
    vulto = { ped = 'ig_priest', dist = 28.0, volta = 8, alfa = 200 },   -- so no mau barato
}

-- ------------------------------------------------------------------ itens
local function itens(t) for k, v in pairs(t) do C.Itens[k] = v end end
local lote = { { key = 'lote', label = _T('Lote') }, { key = 'qNome', label = _T('Qualidade') } }
itens({
    d11_drogas_cog_terra = { name = _T('Terra de cultivo'), desc = _T('Saco de terra: enche um canteiro de cogumelos.'), weight = 2.0, stack = true, maxStack = 10, prop = 'd11_drogas_cog_saco_terra' },
    d11_drogas_cog_saco = { name = _T('Saco fecundado'), desc = _T('Substrato com esporo, descansando. Na prateleira de aço descansa melhor. No ponto, vai para o canteiro.'),
        weight = 1.2, stack = false, maxStack = 1, prop = 'd11_drogas_cog_saco_0',
        metaFields = { { key = 'varNome', label = _T('Variedade') }, { key = 'subNome', label = _T('Substrato') }, { key = 'lote', label = _T('Lote') }, { key = 'estadoNome', label = _T('Estado') } } },
    d11_drogas_cog_canteiros = { name = _T('Prateleira de canteiros'), desc = _T('Usar: monta no lugar (só coberto). 3 canteiros: puxe um andar para mexer nele.'), weight = 14.0, stack = false, maxStack = 1, usable = true, prop = 'd11_drogas_cog_cant_estrutura' },
    d11_drogas_cog_prateleira = { name = _T('Prateleira de aço'), desc = _T('Usar: monta no lugar (só coberto). 9 vagas para o saco fecundado descansar.'), weight = 12.0, stack = false, maxStack = 1, usable = true, prop = 'd11_drogas_cog_prateleira' },
    d11_drogas_cog_secadora = { name = _T('Secadora de cogumelos'), desc = _T('Usar: monta no lugar (só coberto). 24 lugares: cada cogumelo fresco seca no seu.'), weight = 9.0, stack = false, maxStack = 1, usable = true, prop = 'd11_drogas_cog_secadora' },
    d11_drogas_cog_ventilador = { name = _T('Ventilador de pedestal'), desc = _T('Usar: coloca no lugar. Aponte para a secadora: seca mais rápido e melhor.'), weight = 8.0, stack = false, maxStack = 1, usable = true, prop = 'bkr_prop_weed_fan_floor_01a' },
    d11_drogas_cog_medidor = { name = _T('Medidor de umidade'), desc = _T('Espete na terra do canteiro: fica lá mostrando o número. Puxe para tirar.'), weight = 0.3, stack = false, maxStack = 1, prop = 'd11_drogas_cog_medidor' },
    d11_drogas_borrifador = { name = _T('Borrifador com água'), desc = _T('Molha a terra do canteiro. Acabou, encha numa torneira, hidrante, rio, mar ou no Reservatório.'), weight = 0.5, stack = false, maxStack = 1, prop = 'bkr_prop_weed_spray_01a',
        metaFields = { { key = 'usosNome', label = _T('Água'), value = _T('%d borrifadas'):format(K.borrifador.usos) } } },
    d11_drogas_cog_triturador = { name = _T('Triturador de manivela'), desc = _T('Usar: coloca no lugar. Transforma cogumelo seco em pó.'), weight = 6.0, stack = false, maxStack = 1, usable = true, prop = 'd11_drogas_cog_triturador' },
    d11_drogas_cog_capsula_vazia = { name = _T('Cápsula vazia'), desc = _T('Para encher com pó de cogumelo.'), weight = 0.01, stack = true, maxStack = 100, prop = 'd11_drogas_cog_frasco' },
    d11_drogas_cog_calmante = { name = _T('Calmante'), desc = _T('Corta o mau barato de cogumelo. Usar: aplica em quem está surtando ao seu lado, ou em você.'), weight = 0.05, stack = true, maxStack = 10, usable = true },
    d11_drogas_cog_base = { name = _T('Base de doce'), desc = _T('Ingrediente do doce de Lua.'), weight = 0.1, stack = true, maxStack = 20 },
})
for _, s in ipairs(K.substratos) do
    C.Itens['d11_drogas_cog_substrato_' .. s] = { name = _T('Substrato de ') .. K.subNome[s], desc = _T('Saco onde a teia pega. Usar: abre a bancada para despejar um saquinho de esporo.'), weight = 1.0, stack = true, maxStack = 10, usable = true }
end
-- Por variedade (como os itens por cepa da weed): a variedade vem do item, e cada uma empilha separada.
local POR_VAR = {
    esporo = { _T('Esporo de %s'), _T('Saquinho de esporo. Use o substrato que você quer e despeje o saquinho dentro do saco.'), 0.01, 20, false, false },   -- nao se usa: quem abre a bancada e o substrato
    fresco = { _T('%s fresco'), _T('Recém-colhido. Seque logo: murcha em meia hora.'), 0.02, 50, 'd11_drogas_cog_%s_3' },
    seco = { _T('%s seco'), _T('Embale, triture ou coma.'), 0.01, 50, 'd11_drogas_cog_seco_%s', true },
    po = { _T('Pó de %s'), _T('Cogumelo triturado. Cada um enche %d cápsulas vazias.'):format(K.capsulas), 0.01, 50, 'd11_drogas_cog_po' },
    capsula = { _T('Bala de Lua (%s)'), _T('Cápsula: dose certa.'), 0.01, 50, 'd11_drogas_cog_capsula', true },
    comestivel = { _T('Doce de Lua (%s)'), _T('Demora para subir e dura mais.'), 0.05, 20, 'd11_drogas_cog_comestivel', true },
    pacote1 = { _T('Pacote de Lua 1 g (%s)'), _T('Saquinho com cogumelo seco.'), 0.01, 50, 'd11_drogas_cog_pacote1_%s', true },
    pacote35 = { _T('Pacote de Lua 3,5 g (%s)'), _T('Saquinho com cogumelo seco.'), 0.04, 50, 'd11_drogas_cog_pacote35_%s', true },
    pacotecap = { _T('Saquinho de Balas de Lua (%s)'), _T('5 cápsulas fechadas num saquinho. Usar: abre e devolve as cápsulas.'), 0.05, 20, 'd11_drogas_cog_pacotecap', true },
}
K.porVariedade = { 'esporo', 'fresco', 'seco', 'po', 'capsula', 'pacote1', 'pacote35', 'pacotecap' }
if K.doce then K.porVariedade[#K.porVariedade + 1] = 'comestivel' else C.Itens.d11_drogas_cog_base = nil end
--- Chave do item de uma variedade: Drogas.cogItem('seco', 'roxo') -> 'd11_drogas_cog_seco_roxo'.
function Drogas.cogItem(tipo, var) return ('d11_drogas_cog_%s_%s'):format(tipo, var) end
--- O contrario: 'd11_drogas_cog_seco_roxo' -> 'seco', 'roxo' (nil se nao for item de variedade).
function Drogas.cogDe(item)
    local tipo, var = tostring(item):match('^d11_drogas_cog_(%a+%d*)_(%a+)$')
    if tipo and POR_VAR[tipo] and K.variedades[var] then return tipo, var end
end
for _, tipo in ipairs(K.porVariedade) do
    local d = POR_VAR[tipo]
    for _, var in ipairs(K.ordem) do
        C.Itens[Drogas.cogItem(tipo, var)] = { name = d[1]:format(K.variedades[var].nome), desc = d[2], weight = d[3], stack = true, maxStack = d[4],
            prop = d[5] and d[5]:format(var) or nil, usable = d[6] or nil, metaFields = tipo ~= 'esporo' and lote or nil }
    end
end

-- ------------------------------------------------------------------ equipamentos no mundo (fatia 2)
-- cog = o que e para o nivel 3 (server/cog.lua e client/cog.lua cuidam). manual = nao liga na tomada.
-- Prateleira de aco (tools/drogas/cog.py): origem no chao, no meio; a frente e -y. niveis = topo de cada piso; colunas = meio de cada vaga em x.
-- So guarda saco fecundado (o descanso, §7). Estado = { v = { ['1'..'9'] = { t = 'saco', m, ate } } }.
K.equips = { 'cog_prat', 'cog_cant', 'cog_vent', 'cog_trit', 'cog_sec' }
C.Equip.cog_prat = { item = 'd11_drogas_cog_prateleira', nome = _T('Prateleira de aço'), prop = 'd11_drogas_cog_prateleira', manual = true, cog = 'prat', coberto = true,
    niveis = { 0.20, 0.72, 1.24 }, colunas = { -0.44, 0.0, 0.44 }, frente = -0.33 }
-- Prateleira de canteiros (§23; tools/drogas/cog.py, gaveteiro e gaveta): 3 andares, cada um um canteiro aberto que sai `puxa` m para a frente (-y) num
-- trilho enquanto alguem mexe nele. andares = z do fundo de cada bandeja; terra = topo da terra acima do fundo; meia = meia largura e meia profundidade
-- da terra; alto = a borda da bandeja acima do fundo; desliza = segundos para sair ou voltar; medidor = o canto onde ele fica espetado.
-- Estado = { a = { ['1'..'3'] = { c = canteiro (L.cogMontar) ou nil se sem terra, med = true se tem medidor espetado } } }.
C.Equip.cog_cant = { item = 'd11_drogas_cog_canteiros', nome = _T('Prateleira de canteiros'), prop = 'd11_drogas_cog_cant_estrutura', manual = true, cog = 'cant', coberto = true,
    andares = { 0.20, 0.66, 1.12 }, puxa = 0.40, terra = 0.072, meia = { 0.53, 0.20 }, alto = 0.10, desliza = 0.5,
    medidor = { 0.49, 0.16, 0.042 } }   -- onde o medidor fica espetado: x, y a partir do meio da bandeja, z da ponta das hastes acima do fundo
-- Secadora (tools/drogas/cog.py, SNIV e SVAGAS): 3 telas x 8 lugares, um cogumelo deitado em cada. Estado = { s = { ['1'..'24'] = cogumelo (L.cogSecNovo) } }.
C.Equip.cog_sec = { item = 'd11_drogas_cog_secadora', nome = _T('Secadora de cogumelos'), prop = 'd11_drogas_cog_secadora', manual = true, cog = 'sec', coberto = true,
    niveis = { 0.22, 0.47, 0.72 }, colunas = { -0.225, -0.075, 0.075, 0.225 }, filas = { -0.085, 0.085 }, frente = -0.24, meio = 0.47 }
-- Ventilador: a grade do bkr_prop_weed_fan_floor_01a fica no lado -Y do modelo (o motor em +Y); o vento sai por ela (L.cogVentoDir).
-- mira.g = quanto ele esta girado a mais do que foi posto ("Ajustar a direção", o mesmo passo de mirar da lampada; nao inclina).
-- cabeca = meio da grade no modelo { x, y, z }. Sem `raio`: nao e de area como a lampada.
C.Equip.cog_vent = { item = 'd11_drogas_cog_ventilador', nome = _T('Ventilador de pedestal'), prop = 'bkr_prop_weed_fan_floor_01a', cog = 'vent',
    mira = { g = 0, i = 0 }, maxInclina = 0, alcanceMira = 5.0, cabeca = { 0.0, -0.20, 1.68 } }
-- Triturador (tools/drogas/cog.py, TRX/TRZ/MOEGA/BRACO): maquina de manivela como o separador da weed (client/main.lua Sep, server/itens.lua
-- S.triturar): mesmo painel de escolher, mesma manivela e mesmo minigame. Sai po direto no inventario.
C.Equip.cog_trit = { item = 'd11_drogas_cog_triturador', nome = _T('Triturador de manivela'), manual = true, cog = 'trit',
    prop = 'd11_drogas_cog_triturador', base = 'd11_drogas_cog_triturador_corpo', manivela = 'd11_drogas_cog_triturador_manivela',
    cam = { z = 0.22, dist = 0.85 }, buds = K.triturar.cabe, min = 1, porGalho = K.triturar.porUnidade, travas = K.triturar.travas, perde = 1,
    jogo = 'manivela', susto = 1.0, minimo = 0.8, folga = 10.0,
    lugares = { { 0.58, -0.06, 90.0 }, { 0.08, -0.52, 0.0 } }, punho = { 0.060, 0.132 }, fase = 180.0,
    recua = 0.06, firma = { -0.012, 0.0, 0.320, 0.15 },   -- pulso: `recua` m antes do cabo (a palma e que pega nele); a mao esquerda firma a moega (meio dela e distancia do pulso)
      -- parada, a manivela aponta para baixo
    anim = { mesa = { 'amb@prop_human_bbq@male@base', 'base' }, chao = { 'amb@world_human_gardener_plant@male@base', 'base' } },   -- em pe: a do conserto punha a cara dentro da moega
    eixo = { 0.096, 0.0, 0.205 }, giro = 300.0,
    -- o cogumelo seco cai na moega: comeca `entra` metros acima da boca e desce
    entraProp = 'd11_drogas_cog_seco_%s', furo = { -0.012, 0.0, 0.395 }, entra = 0.07, desce = true, escala = 1.0, ver = 12.0 }

-- ------------------------------------------------------------------ produtos na bandeja de bolar (§12.3)
-- Entram na lista de produtos da bandeja (C.Bandeja.produtos) e usam o fluxo do saquinho: puxar o recipiente, arrastar cada peca
-- para dentro, cheio fecha sozinho. cog = tipo do item que sai; de = o que entra ('seco' | 'po'); buds = quantos por unidade (K.rende).
-- mini = recipiente pequeno (a capsula): medidas proprias, em escala `esc`; abre = { a, b, vao }: as duas metades abertas esperando o po;
-- fonte = o modelo de onde se puxa (sem ele: a caixa de saquinhos); pequeno = saquinho de 1 g com varias pecas.
-- pitadas = 1 peca enche varios recipientes: cada arrastada tira uma pitada do monte, e cada recipiente cheio e uma unidade (rende tem o mesmo numero).
-- peca / vazio / cheio = modelos na bandeja (%s = variedade); reto = o recipiente ja esta deitado (o saquinho da weed precisa deitar).
if C.Bandeja and not K.naBandeja then
    K.naBandeja = true
    local saq = { extra = 'd11_drogas_saquinho', extraNome = _T('Saquinho'), de = 'seco', oque = _T('cogumelos secos'), um1 = _T('Cogumelo seco'), peca = 'd11_drogas_cog_seco_%s', pecaEsc = 2.2,
        onde = _T('um saquinho'), ondeNome = _T('Saquinho'), dica = _T('Puxe os saquinhos e encha do seu jeito') }
    local function prod(t, base) for k, v in pairs(base) do if t[k] == nil then t[k] = v end end table.insert(C.Bandeja.produtos, t) end
    prod({ id = 'cog_pacote1', cog = 'pacote1', nome = _T('Pacote 1 g'), um = _T('pacote'), varios = _T('pacotes'), buds = K.rende.g1, rende = 1, cheio = 'd11_drogas_cog_pacote1_%s' }, saq)
    prod({ id = 'cog_pacote35', cog = 'pacote35', nome = _T('Pacote 3,5 g'), um = _T('pacote'), varios = _T('pacotes'), buds = K.rende.g35, rende = 1, cheio = 'd11_drogas_cog_pacote35_%s' }, saq)
    local po = { de = 'po', oque = _T('pó'), um1 = _T('Pó'), peca = 'd11_drogas_cog_po', pecaEsc = 1.1, reto = true, mini = true }
    prod({ id = 'cog_capsula', cog = 'capsula', nome = _T('Bala de Lua'), um = _T('cápsula'), varios = _T('cápsulas'), buds = 1, rende = K.capsulas, pitadas = K.capsulas, extra = 'd11_drogas_cog_capsula_vazia', extraNome = _T('Cápsula vazia'),
        vazio = 'd11_drogas_cog_capsula', cheio = 'd11_drogas_cog_capsula', onde = _T('uma cápsula'), ondeNome = _T('Cápsula'), dica = _T('Puxe as cápsulas: cada pó enche %d'):format(K.capsulas),
        esc = 1.4, fonte = 'd11_drogas_cog_frasco', abre = { 'd11_drogas_cog_capsula_azul', 'd11_drogas_cog_capsula_branca', 0.0085 } }, po)
    prod({ id = 'cog_pacotecap', cog = 'pacotecap', nome = _T('Saquinho de balas'), um = _T('saquinho'), varios = _T('saquinhos'), buds = K.rende.saquinho, rende = 1, de = 'capsula', oque = _T('cápsulas'), um1 = _T('Cápsula'),
        peca = 'd11_drogas_cog_capsula', pecaEsc = 2.7, pequeno = true, cheio = 'd11_drogas_cog_pacotecap', dica = _T('Puxe os saquinhos e ponha as cápsulas dentro') }, saq)
end

-- ------------------------------------------------------------------ contas puras
-- A viagem (§14). v = { var, forma, q, ini (quando comeca a subir), dur (s), doses, mau, caido (ate quando), calmo }.
-- O servidor guarda em segundos do relogio; o cliente usa a mesma conta com ini = 0 e o tempo que ja passou.
function L.cogViagemNova(tipo, var, q, agora)
    local V, F = K.viagem, K.viagem.forma[tipo]
    if not F or not K.variedades[var] then return nil end
    q = math.max(0, math.min(100, math.floor(tonumber(q) or 50)))
    local k = V.nota[1] + (V.nota[2] - V.nota[1]) * q / 100
    return { var = var, forma = tipo, q = q, ini = agora + (F.espera or 0), dur = math.floor(K.variedades[var].viagem * 60 * k * (F.dura or 1) + 0.5), doses = 1 }
end
--- Em que fase esta e com que forca (0 a 1): 'espera', 'subida', 'pico', 'descida', 'mole' (so o andar); nil = acabou.
function L.cogViagemFase(v, agora)
    local V, t = K.viagem, agora - v.ini
    if t < 0 then return 'espera', 0.0 end
    local s, p = v.dur * V.fases.subida, v.dur * V.fases.pico
    if t < s then return 'subida', 0.25 * t / s end
    if t < s + p then return 'pico', math.min(1.0, 0.25 + 0.75 * (t - s) / (p * 0.15)) end
    if t < v.dur then return 'descida', 1.0 - (t - s - p) / (v.dur - s - p) end
    if t < v.dur + V.mole then return 'mole', 0.0 end
    return nil, 0.0
end
--- Chance do mau barato numa conferida do pico. c = { sozinho, escuro, dentro }.
function L.cogMauChance(v, c)
    local M = K.viagem.mau
    if v.calmo then return 0.0 end
    local x = M.base + (K.viagem.forma[v.forma].mau or 0) + (M.forte[v.var] or 0) + (v.q < M.notaFraca and M.fraca or 0) + (v.doses - 1) * M.dose
        + (c.sozinho and M.sozinho or M.acompanhado) + (c.escuro and M.escuro or 0) + (c.dentro and M.dentro or 0)
    return math.max(0.0, math.min(M.teto, x))
end
--- Calmante: corta o mau barato, levanta e encurta o que falta da viagem. Depois dele o mau barato nao volta.
function L.cogViagemCalmante(v, agora)
    v.mau, v.caido, v.calmo = nil, nil, true
    if agora < v.ini then v.ini = agora end
    local falta = v.ini + v.dur - agora
    if falta > 0 then v.dur = v.dur - math.floor(falta * (1 - K.viagem.calmante.resto)) end
    return v
end

local function limita(x, a, b) return math.max(a, math.min(b, x)) end

--- Lote: 'CG-' + 4 letras/numeros sem os que confundem (0/O, 1/I). rng(a, b) inteiro.
local ABC = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
function L.cogLote(rng)
    local t = {}
    for i = 1, 4 do local k = rng(1, #ABC) t[i] = ABC:sub(k, k) end
    return 'CG-' .. table.concat(t)
end

--- Nome da faixa de qualidade (§13).
function L.cogFaixa(q)
    for _, f in ipairs(K.faixas) do if q >= f[1] then return f[2] end end
    return K.faixas[#K.faixas][2]
end

--- Como a variedade se da no substrato: { rende, tempo }, e o nome ('otimo', 'bom', 'ok', 'ruim').
function L.cogCombina(var, sub)
    local v = K.variedades[var]
    local nome = v and v.sub[sub] or 'ok'
    return K.combina[nome], nome
end

--- Descanso do saco (§7). seg = segundos descansados (ja com o desconto de estar fora da prateleira).
--- -> { estado = 'cedo'|'bom'|'tarde'|'passou'|'lixo', nota = 0..20, estagio = 0|1|2 (modelo cog_saco_N) }
function L.cogSaco(seg)
    local S = K.saco
    local a, b = S.boa[1], S.boa[2]
    local r = { estagio = seg >= a * S.estagios[2] and 2 or seg >= a * S.estagios[1] and 1 or 0 }
    if seg >= S.lixo then r.estado, r.nota = 'lixo', 0
    elseif seg > S.envelhece then r.estado, r.nota = 'passou', math.max(0, S.tarde - math.floor((seg - S.envelhece) / S.perde))
    elseif seg > b then r.estado, r.nota = 'tarde', S.tarde
    elseif seg >= a then r.estado, r.nota = 'bom', S.bonus
    else r.estado, r.nota = 'cedo', math.floor(S.cedo * seg / a) end
    return r
end

--- Quanto o saco descansou: m = { em = fecundado, desc = segundos ja contados, desde = desde quando esta onde esta, prat = bool }.
function L.cogDescansou(m, agora)
    local dt = math.max(0, agora - (m.desde or m.em or agora))
    return (m.desc or 0) + dt * (m.prat and 1 or K.saco.fora)
end

--- Um minuto de risco de contaminar o saco. rnd() em [0, 1).
function L.cogContamina(naPrateleira, rnd)
    return rnd() < (naPrateleira and K.saco.contamina.prateleira or K.saco.contamina.fora)
end

--- O que a umidade (0 a 100) faz (§9.1): tom da terra (modelo cog_terra_N), nota e multiplicadores.
function L.cogUmidade(u)
    local U = K.umidade
    if u < U.seca then return { tom = 0, nota = 0, cresce = U.devagar, mofo = 1, praga = 1, rende = 1, seca = true } end
    if u < U.boa[1] then return { tom = 1, nota = U.meia, cresce = U.devagar, mofo = 1, praga = 1, rende = 1 } end
    if u <= U.boa[2] then return { tom = 2, nota = U.nota, cresce = 1, mofo = 1, praga = 1, rende = 1, boa = true } end
    if u <= U.alta then return { tom = 3, nota = U.meia, cresce = 1, mofo = U.mofoAlta, praga = 1, rende = 1 } end
    return { tom = 4, nota = 0, cresce = 1, mofo = U.mofoAlta, praga = U.pragaEncharcada, rende = U.rendeEncharcada }
end

--- Canteiro ja com o bloco, ainda sem comecar (para os testes; no jogo ele nasce de L.cogMontar e L.cogPorSubstrato). saco = metadata do saco fecundado; descanso = L.cogSaco(...).nota.
function L.cogCanteiro(saco, descanso)
    return { terra = true, var = saco.var, sub = saco.sub, lote = saco.lote, descanso = descanso, acom = 0, u = 0, leva = 1, rende = 1, pen = 0, problemas = 0, cres = 0 }
end

--- Comeca o relogio (o andar voltou para o lugar com o bloco acomodado e a terra molhada: L.cogGuardar). Seca demais pode nao vingar (decide na hora,
--- mas o jogador so ve depois: a teia nao aparece).
function L.cogComecar(c, agora, rnd)
    c.comecou, c.ate = agora, agora
    c.uNota = L.cogUmidade(c.u).nota   -- a nota da umidade e a de quando comecou
    if L.cogUmidade(c.u).seca and rnd() < K.umidade.naoVinga then c.falhou = true end
    return c
end

--- Estagio para o modelo: 0 = so a teia, 1 pinos, 2 botoes, 3 abertos, 4 maduros (cog_cant_<var>_1..4).
function L.cogEstagio(c)
    if not c.comecou or c.falhou then return 0 end
    return math.min(4, math.floor(c.cres / K.cresce * 4 + 1e-9))
end

--- Estado do problema: 'ok' | 'sinais' | 'grave' | 'perdida', e qual ('mofo' | 'praga').
function L.cogEstado(c, agora)
    if c.perdida then return 'perdida', c.perdida end
    local p = c.prob
    if not p then return 'ok' end
    return (agora - p.desde) < K.problema.sinais and 'sinais' or 'grave', p.tipo
end

--- Anda o canteiro que ja comecou ate `agora`, de minuto em minuto (dono offline incluso). luz = fracao de atraso por sol/lampada (0 = escuro).
--- risco = multiplica a chance de mofo e praga. rnd() em [0, 1). Devolve true se mudou algo que os outros precisam ver (estagio ou estado).
function L.cogSimular(c, agora, rnd, luz, risco)
    if not c.comecou or c.perdida or c.falhou then c.ate = agora return false end
    local P = K.problema
    local antes, antesE = L.cogEstagio(c), L.cogEstado(c, c.ate)
    local passos = math.min(7 * 24 * 60, math.floor((agora - c.ate) / MIN))
    local comb = L.cogCombina(c.var, c.sub)
    for _ = 1, passos do
        local t = c.ate + MIN
        local U = L.cogUmidade(c.u)
        if c.cres < K.cresce then
            c.cres = math.min(K.cresce, c.cres + MIN * U.cresce / comb.tempo / (1 + (luz or 0)))
            if c.cres >= K.cresce then c.madura = t end
        end
        c.u = math.max(0, c.u - K.umidade.cai)
        if c.prob then
            local dt = t - c.prob.desde
            if dt >= P.sinais and not c.prob.grave then   -- entrou em grave: a conta chega uma vez
                c.prob.grave = true
                if c.prob.tipo == 'mofo' then c.pen = c.pen + P.mofo.nota else c.rende = c.rende * P.praga.rende end
            end
            if dt >= P.sinais + P.grave then
                if c.prob.tipo == 'mofo' then c.perdida = 'mofo' c.ate = t break end
                c.rende, c.prob.desde, c.prob.grave = c.rende * P.praga.rende, t - P.sinais, true   -- a praga nao mata: segue comendo
            end
        else   -- metade da chance para cada um; umidade alta puxa o mofo, encharcada puxa a praga
            local base = (U.boa and P.chance.bem or P.chance.mal) / 2 * (risco or 1)
            local x = rnd()
            if x < base * U.mofo then c.prob = { tipo = 'mofo', desde = t } c.problemas = c.problemas + 1
            elseif x < base * (U.mofo + U.praga) then c.prob = { tipo = 'praga', desde = t } c.problemas = c.problemas + 1 end
        end
        c.ate = t
    end
    local e = L.cogEstado(c, c.ate)
    return antes ~= L.cogEstagio(c) or antesE ~= e
end

--- Tratar (§10): 'arrancar' (colher) cura o mofo e leva um canto; 'fungicida' cura a praga. -> true, ou false e o motivo.
function L.cogTratar(c, como)
    if c.perdida then return false, 'perdida' end
    if not c.prob then return false, 'nada' end
    if como == 'arrancar' and c.prob.tipo == 'mofo' then c.rende, c.prob = c.rende * K.problema.mofo.arrancar, nil return true end
    if como == 'fungicida' and c.prob.tipo == 'praga' then c.prob = nil return true end
    return false, 'errado'
end

--- Comeca a colheita: quantas unidades e a nota de cada (0 a 70, sem a secagem). nil se ainda nao da (teia/pinos) ou perdeu.
function L.cogColher(c, agora)
    local est = L.cogEstagio(c)
    if c.perdida or c.falhou or est < 2 then return nil end
    local H, V = K.colheita, K.variedades[c.var]
    local n = (H.levas[c.leva] or 0) * V.rende * L.cogCombina(c.var, c.sub).rende * c.rende * L.cogUmidade(c.u).rende
    local nota = 0
    if est < 4 then n = n * H.botoes.rende
    else nota = math.max(0, H.nota - math.max(0, math.floor((agora - (c.madura or agora) - H.folga) / H.passa))) end
    local cuidado = math.max(0, K.problema.cuidado - K.problema.porProblema * c.problemas)
    local q = limita(c.descanso + c.acom + (c.uNota or 0) + cuidado + nota - c.pen, 0, 70)
    return { n = math.max(0, math.floor(n + 0.5)), q = math.floor(q + 0.5) }
end

--- Depois da colheita: proxima leva (volta para a teia) ou acabou o substrato. -> true se ainda tem leva.
function L.cogProximaLeva(c, agora)
    c.leva = c.leva + 1
    if c.leva > #K.colheita.levas then c.acabou = true return false end
    c.cres, c.madura, c.prob, c.ate = 0, nil, nil, agora
    return true
end

--- Fresco fora da secadora: -> 'ok' | 'murcho' | 'lixo', e a nota que perde.
function L.cogFresco(idade)
    local F = K.fresco
    if idade >= F.lixo then return 'lixo', 0 end
    if idade >= F.murcha then return 'murcho', F.nota end
    return 'ok', 0
end

--- Para onde o ventilador sopra, no plano: h = como foi posto, g = o ajuste. A grade e o lado -Y do modelo (a lampada tambem).
function L.cogVentoDir(h, g)
    local a = math.rad((h or 0) + (g or 0))
    return math.sin(a), -math.cos(a)
end
--- O ajuste `g` (0 a 359) que faz o ventilador posto com `h` soprar para o ponto (dx, dy) a partir dele. Em cima dele: fica o `g` que tinha.
function L.cogVentoMira(h, dx, dy, g)
    if dx * dx + dy * dy < 0.01 then return g or 0 end
    return math.floor(math.deg(math.atan(dx, -dy)) - (h or 0) + 0.5) % 360
end
--- Vento na secadora: 'perto' | 'longe' | 'fora'. vent = { x, y, z, h (graus, como foi posto), g (ajuste) }, p = { x, y, z } do meio dela.
function L.cogVento(vent, p)
    local Co = K.secar.cone
    local dx, dy = p.x - vent.x, p.y - vent.y
    local d = math.sqrt(dx * dx + dy * dy)
    if d > Co.longe or math.abs(p.z - vent.z) > Co.alto + 1.0 then return 'fora' end
    if d > 0.05 then
        local fx, fy = L.cogVentoDir(vent.h, vent.g)
        local cos = (dx * fx + dy * fy) / d
        if cos < math.cos(math.rad(Co.abre)) then return 'fora' end
    end
    return d <= Co.perto and 'perto' or 'longe'
end

--- Cogumelo(s) secando. q = nota do fresco (0 a 70), n = quantos (na secadora, sempre 1).
function L.cogBandeja(var, lote, q, n, agora)
    return { var = var, lote = lote, q = q, n = n, prog = 0, teto = 0, passou = 0, ate = agora }
end

--- Anda a secagem `dt` segundos com o vento `modo` ('perto' | 'longe' | 'fora').
function L.cogSecar(b, dt, modo)
    local Sc = K.secar
    if b.prog < 1 then
        local falta = (1 - b.prog) * Sc.tempo[modo]
        local usa = math.min(dt, falta)
        local d = usa / Sc.tempo[modo]
        b.teto, b.prog, dt = b.teto + Sc.teto[modo] * d, b.prog + d, dt - usa
        if b.prog > 1 - 1e-9 then b.prog = 1 end
    end
    if b.prog >= 1 and dt > 0 and modo ~= 'fora' then b.passou = b.passou + dt end
    return b
end

--- Estado da secagem: passo do modelo (0 fresco, 1 murchando, 2 seco), pronto, e a nota final de cada seco (0 a 100).
function L.cogSeco(b)
    local Sc = K.secar
    local resseca = math.min(Sc.maxResseca, math.max(0, math.floor((b.passou - Sc.folga) / Sc.resseca)))
    local q = limita(b.q + Sc.nota * b.teto / 100 - resseca, 0, 100)
    return { passo = b.prog >= 1 and 2 or b.prog >= 0.5 and 1 or 0, pronto = b.prog >= 1, q = math.floor(q + 0.5), ressecou = resseca > 0 }
end

--- Quantas unidades de um produto saem de `n` secos (ou de po de n secos): 'g1' | 'g35' | 'capsula'. -> unidades, sobra.
function L.cogRende(n, forma)
    if forma == 'capsula' then return n * K.capsulas, 0 end
    local k = K.rende[forma]
    return math.floor(n / k), n % k
end

--- Metadata de produto: o que o jogador ve (lote e faixa) e o que o servidor usa (q, var).
function L.cogMeta(var, lote, q)
    return { var = var, varNome = K.variedades[var].nome, lote = lote, q = q, qNome = L.cogFaixa(q) }
end

-- ------------------------------------------------------------------ prateleira de aco (§8): so para o saco descansar. estado = { v = { ['1'..'9'] = vaga } }
-- vaga = { t = 'saco', m = metadata do saco, ate = ate quando ja rolou a contaminacao }
function L.cogVagas() return K.prateleira.niveis * K.prateleira.vagas end

--- Onde fica a vaga i no modelo: x, y, z (m, no eixo da prateleira) e o nivel (1 = o de baixo). Conta da esquerda para a direita, de baixo para cima.
function L.cogVagaPos(i)
    local X, por = C.Equip.cog_prat, K.prateleira.vagas
    local n = (i - 1) // por + 1
    return X.colunas[(i - 1) % por + 1], 0.0, X.niveis[n], n
end

--- O saco contaminou em `seg` segundos? Uma rolada so, com a chance de todos os minutos juntos.
function L.cogContaminou(seg, naPrateleira, rnd)
    local min = math.floor(seg / MIN)
    if min <= 0 then return false end
    local p = naPrateleira and K.saco.contamina.prateleira or K.saco.contamina.fora
    return rnd() < 1 - (1 - p) ^ min
end

--- O saco sai do inventario e entra na vaga: fecha a conta do tempo que ficou fora (descanso mais lento e risco maior).
function L.cogPorSaco(meta, agora, rnd)
    local m = {}
    for k, v in pairs(meta) do m[k] = v end
    local fora = math.max(0, agora - (m.desde or m.em or agora))
    m.desc, m.desde, m.prat = L.cogDescansou(m, agora), agora, true
    if not m.ruim and L.cogContaminou(fora, false, rnd) then m.ruim = true end
    return { t = 'saco', m = m, ate = agora }
end

--- O saco sai da vaga e volta para o inventario: metadata nova.
function L.cogTirarSaco(vaga, agora)
    local m = {}
    for k, v in pairs(vaga.m) do m[k] = v end
    m.desc, m.desde, m.prat = L.cogDescansou(m, agora), agora, nil
    m.estadoNome = m.ruim and _T('Contaminado') or nil
    return m
end

--- O que todos veem de um saco: 's0' cru, 's1' com veios, 's2' tomado, 'sr' contaminado ou velho demais.
function L.cogSacoVista(m, agora)
    if m.ruim then return 'sr' end
    local r = L.cogSaco(L.cogDescansou(m, agora))
    return r.estado == 'lixo' and 'sr' or 's' .. r.estagio
end

--- O que todos veem de uma vaga: '' vazia | 's0' | 's1' | 's2' | 'sr' (L.cogSacoVista).
function L.cogVagaVista(v, agora) return v and v.t == 'saco' and L.cogSacoVista(v.m, agora) or '' end
function L.cogPratVista(cog, agora)
    local t = {}
    for i = 1, L.cogVagas() do t[i] = L.cogVagaVista(cog.v[tostring(i)], agora) end
    return t
end

--- Anda os sacos da prateleira ate `agora` (dono offline incluso): a contaminacao. Devolve true se algo que os outros veem mudou.
function L.cogPratAndar(cog, agora, rnd)
    local mudou = false
    for _, v in pairs(cog.v) do
        if v.t == 'saco' then
            local min = math.floor((agora - (v.ate or agora)) / MIN)
            if min > 0 then
                if not v.m.ruim and L.cogContaminou(min * MIN, true, rnd) then v.m.ruim, mudou = true, true end
                v.ate = (v.ate or agora) + min * MIN
            end
        end
    end
    return mudou
end

--- Quantos sacos na prateleira: { saco, total }.
function L.cogPratConta(cog)
    local n = { saco = 0, total = 0 }
    for _, v in pairs(cog.v) do n[v.t], n.total = (n[v.t] or 0) + 1, n.total + 1 end
    return n
end

-- ------------------------------------------------------------------ prateleira de canteiros (§23): estado = { a = { ['1'..'3'] = andar } }
-- andar = { c = canteiro (L.cogMontar; nil = bandeja sem terra), med = true se o medidor esta espetado na terra }
function L.cogAndares() return K.canteiros.andares end

--- Onde fica o fundo da bandeja do andar i no modelo (1 = o de baixo): x, y, z. Puxada `puxa` metros, ela vem para a frente (-y).
function L.cogAndarPos(i, puxa)
    return 0.0, -(puxa or 0.0), C.Equip.cog_cant.andares[i]
end

-- Onde nascem os 12: em grupos tortos e desiguais, com falhas no meio, como nasce de verdade. { x, y do meio da bandeja, giro, mais novo que os outros
-- (0 ou 1 estagio), quanto ja nasce deitado para x e y, em graus }. A ordem importa: a 2a e a 3a leva mostram so os 8 e os 5 primeiros.
local TUFOS = {
    { -0.300, 0.128, 20, 0, 3, -5 }, { 0.205, -0.118, 205, 0, -4, 6 }, { -0.085, 0.052, 118, 0, 5, 3 }, { 0.425, 0.050, 310, 0, 7, -2 },
    { -0.415, -0.088, 74, 0, -7, 4 }, { 0.040, 0.128, 160, 1, 2, -7 }, { 0.308, -0.062, 33, 1, 8, 3 }, { -0.205, -0.128, 262, 0, -3, 8 },
    { -0.402, 0.066, 341, 1, -8, -3 }, { 0.248, 0.092, 95, 0, -5, -6 }, { 0.032, -0.012, 228, 0, 4, 5 }, { -0.296, 0.012, 187, 1, 6, 6 },
}
--- Onde nasce o cogumelo j (1 a 12) na terra: x, y, giro, quantos estagios mais novo, e o tombo para x e y (graus). andar (1 a 3) espelha o desenho, para
--- as tres bandejas nao saírem iguais. O mesmo desenho das previas (tools/drogas/cog.py, GPTS).
function L.cogTufoPos(j, andar)
    local t = TUFOS[(j - 1) % #TUFOS + 1]
    local ex, ey = andar == 2 and -1 or 1, andar == 3 and -1 or 1
    return t[1] * ex, t[2] * ey, (t[3] + 77.0 * ((andar or 1) - 1)) % 360.0, t[4], t[5] * ex, t[6] * ey
end

-- O mofo nasce num canto livre da terra, longe dos cogumelos e do medidor: { x, y } do meio da mancha em cada andar, e os tres tufos dela
-- { x, y, raio, giro } a partir dali. Canteiro perdido: a mancha tomou a bandeja (MOFO_TUDO).
local MOFO_ONDE = { { 0.430, -0.122 }, { -0.430, -0.122 }, { -0.072, 0.118 } }
local MOFO_TUFOS = { { 0.014, -0.004, 0.056, 0.4 }, { -0.060, -0.020, 0.046, 2.1 }, { -0.020, 0.056, 0.043, 4.4 } }
local MOFO_TUDO = { { -0.44, -0.10, 0.075, 1.0 }, { -0.31, 0.10, 0.090, 2.0 }, { -0.20, -0.07, 0.080, 3.0 }, { -0.07, 0.09, 0.075, 4.0 }, { 0.04, -0.08, 0.095, 5.0 }, { 0.18, 0.08, 0.085, 0.3 },
    { 0.27, -0.10, 0.070, 1.7 }, { 0.40, 0.07, 0.090, 2.9 }, { 0.44, -0.12, 0.060, 4.2 } }
function L.cogMofoTufos(andar, tudo)
    local r, o = {}, MOFO_ONDE[andar] or MOFO_ONDE[1]
    local ex, ey = andar == 2 and -1 or 1, andar == 3 and -1 or 1
    for i, t in ipairs(tudo and MOFO_TUDO or MOFO_TUFOS) do
        r[i] = tudo and { t[1] * ex, t[2] * ey, t[3], t[4] } or { o[1] + t[1] * ex, o[2] + t[2] * ey, t[3], t[4] }
    end
    return r
end

--- O que todos veem de um andar: 'p|m|' e depois '' (bandeja sem terra) ou 'var|estagio|tom|estado|aberta|n', e '|m' no fim quando ha mofo.
--- p = 1: puxado (alguem mexe nele). m = 1: medidor espetado. var '-' = so terra, ainda sem o bloco. aberta 1 = ainda nao comecou (o bloco a vista).
--- n = cogumelos na terra.
function L.cogAndarVista(a, agora, puxado)
    local cab = (puxado and '1' or '0') .. '|' .. (a and a.med and '1' or '0') .. '|'
    local c = a and a.c
    if not c then return cab end
    local est = L.cogEstagio(c)
    local estado, prob = L.cogEstado(c, agora)
    local n = c.colh and (c.colh.n - c.colh.feitos) or (est >= 1 and not c.acabou and L.cogUnidades(c) or 0)
    return cab .. ('%s|%d|%d|%s|%d|%d%s'):format(c.var or '-', est, L.cogUmidade(c.u).tom, estado, c.comecou and 0 or 1, math.min(K.colheita.mostra, n), prob == 'mofo' and '|m' or '')
end
--- Os 3 andares. puxados = { ['1'] = true, ... }: quem esta com cada andar e conta do servidor.
function L.cogCantVista(cog, agora, puxados)
    local t = {}
    for i = 1, L.cogAndares() do
        local k = tostring(i)
        t[i] = L.cogAndarVista(cog.a[k], agora, puxados and puxados[k])
    end
    return t
end
--- Le o que L.cogAndarVista escreveu: { puxado, med, c = nil (sem terra) ou { var (nil = so terra), est, tom, estado, aberta, n, mofo = tem mofo } }.
function L.cogAndarLer(v)
    local p, m, resto = tostring(v):match('^(%d)|(%d)|(.*)$')
    local r = { puxado = p == '1', med = m == '1' }
    local var, est, tom, estado, aberta, n, mofo = (resto or ''):match('^([%a%-]+)|(%d)|(%d)|(%a+)|(%d)|(%d+)(|?m?)$')
    if var then r.c = { var = var ~= '-' and var or nil, est = tonumber(est), tom = tonumber(tom), estado = estado, aberta = aberta == '1', n = tonumber(n), mofo = mofo == '|m' } end
    return r
end

--- Anda os canteiros que ja comecaram ate `agora` (dono offline incluso). true se algo que os outros veem mudou (estagio ou estado).
function L.cogCantAndar(cog, agora, rnd)
    local mudou = false
    for _, a in pairs(cog.a) do
        if a.c and L.cogSimular(a.c, agora, rnd, 0) then mudou = true end
    end
    return mudou
end

--- { terra = canteiros com terra, med = medidores espetados, colher = canteiros que ja da para colher }
function L.cogCantConta(cog, agora)
    local n = { terra = 0, med = 0, colher = 0 }
    for _, a in pairs(cog.a) do
        if a.c then n.terra = n.terra + 1 end
        if a.med then n.med = n.med + 1 end
        if a.c and L.cogPasso(a.c, agora) == 'colher' then n.colher = n.colher + 1 end
    end
    return n
end

--- Uma borrifada: sobe a umidade. Antes de comecar nao custa nada; depois, a nota e cobrada uma vez por puxada (§9.1).
function L.cogBorrifar(c, agora)
    c.u = limita(c.u + K.umidade.borrifada, 0, 100)
    if c.comecou and agora - (c.molhou or -1e9) > K.umidade.sessao then c.pen = c.pen + K.umidade.remolhar end
    c.molhou = agora
    return c
end

-- ------------------------------------------------------------------ paineis: o que o jogador le de cada coisa
local SACO_NOME = { cedo = _T('Descansando'), bom = _T('No ponto'), tarde = _T('Passando do ponto'), passou = _T('Velho'), lixo = _T('Perdido'), ruim = _T('Contaminado') }
local EST_NOME = { [0] = _T('Teia'), _T('Pinos'), _T('Botões'), _T('Abertos'), _T('Maduros') }
local TOM_NOME = { [0] = _T('Seca'), _T('Meio seca'), _T('No ponto'), _T('Úmida demais'), _T('Encharcada') }
local PROB_NOME = { mofo = _T('Mofo'), praga = _T('Praga') }
local TERRA_NOME = { [0] = _T('Terra clara e seca'), _T('Terra meio escura'), _T('Terra escura e fofa'), _T('Terra brilhando de água'), _T('Terra encharcada') }   -- o que se ve, sem medidor

--- Saco (metadata) -> { t, nome, sub, lote, estado, rotulo, pct (0..100 ate o ponto), min (minutos descansados) }.
function L.cogSacoInfo(m, agora)
    local seg = L.cogDescansou(m, agora)
    local r = L.cogSaco(seg)
    local estado = m.ruim and 'ruim' or r.estado
    return { t = 'saco', var = m.var or false, nome = m.varNome or (K.variedades[m.var] or {}).nome or '?', sub = m.subNome or K.subNome[m.sub] or '?', lote = m.lote or '?',
        estado = estado, rotulo = SACO_NOME[estado], pct = math.floor(limita(seg / K.saco.boa[1], 0, 1) * 100 + 0.5), min = math.floor(seg / MIN) }
end

--- Uma vaga da prateleira de aco -> info para o painel (false = vazia).
function L.cogVagaInfo(v, agora)
    if not v or v.t ~= 'saco' then return false end
    return L.cogSacoInfo(v.m, agora)
end
function L.cogPratInfo(cog, agora)
    local t = {}
    for i = 1, L.cogVagas() do t[i] = L.cogVagaInfo(cog.v[tostring(i)], agora) end
    return t
end

--- Canteiro com terra -> o que o painel mostra. medidor = tem um espetado nele: so ai vem o numero da umidade (u, uNome, uBoa).
function L.cogCantInfo(c, agora, medidor)
    local est, U = L.cogEstagio(c), L.cogUmidade(c.u)
    local estado, prob = L.cogEstado(c, agora)
    local passo = L.cogPasso(c, agora)
    local d = { t = 'cant', passo = passo, var = c.var or false, nome = c.var and K.variedades[c.var].nome or false, est = est, estNome = c.comecou and EST_NOME[est] or _T('Preparando'),
        tom = U.tom, tomNome = TERRA_NOME[U.tom], estado = estado, fase = estado, prob = prob or false, probNome = prob and PROB_NOME[prob] or false,
        acom = c.acomFeito == true, molhou = c.molhou ~= nil, colh = c.colh and { n = c.colh.n, feitos = c.colh.feitos } or false, med = medidor == true,
        sub = c.sub and K.subNome[c.sub] or false, lote = c.lote or false, leva = c.leva, levas = #K.colheita.levas,
        pct = math.floor(limita(c.cres / K.cresce, 0, 1) * 100 + 0.5) }
    if passo == 'perdida' and not c.perdida then d.estado, d.probNome = 'perdida', _T('A teia não pegou') end
    if medidor then d.u, d.uNome, d.uBoa = math.floor(c.u + 0.5), TOM_NOME[U.tom], U.boa == true end
    return d
end
--- Um andar -> info para o painel. Bandeja sem terra: { t = 'cant', vazia = true }.
function L.cogAndarInfo(a, agora)
    if a and a.c then return L.cogCantInfo(a.c, agora, a.med == true) end
    return { t = 'cant', vazia = true }
end
function L.cogCantInfos(cog, agora)
    local t = {}
    for i = 1, L.cogAndares() do t[i] = L.cogAndarInfo(cog.a[tostring(i)], agora) end
    return t
end

-- ------------------------------------------------------------------ montar o canteiro (§9, §23.2) e colher (§11)
--- Canteiro que acabou de receber a terra: falta o bloco (saco fecundado), acomodar, molhar e guardar o andar.
function L.cogMontar() return { terra = true, acom = 0, u = 0, leva = 1, rende = 1, pen = 0, problemas = 0, cres = 0 } end

--- O bloco do saco vai para cima da terra: o canteiro ganha variedade, substrato, lote e a nota do descanso. false = saco que nao serve.
function L.cogPorSubstrato(c, m, agora)
    if not m or not K.variedades[m.var] or not K.subNome[m.sub] then return false, 'invalido' end
    local r = L.cogSaco(L.cogDescansou(m, agora))
    if m.ruim or r.estado == 'lixo' then return false, 'ruim' end
    c.var, c.sub, c.lote, c.descanso = m.var, m.sub, m.lote, r.nota
    return true
end

--- Em que pe o canteiro esta: 'subst' (so terra) | 'preparar' (acomodar e molhar; guardar o andar comeca) | 'crescendo' | 'colher' | 'acabou' | 'perdida'.
function L.cogPasso(c, agora)
    if c.perdida then return 'perdida' end
    if c.acabou then return 'acabou' end
    if not c.comecou then return c.var and 'preparar' or 'subst' end
    if c.falhou then return (agora - c.comecou) >= K.naoPegou and 'perdida' or 'crescendo' end
    return (c.colh or L.cogEstagio(c) >= 2) and 'colher' or 'crescendo'
end

--- Pronto para comecar: tem o bloco, foi acomodado, a terra levou agua (uma borrifada que seja) e o relogio ainda nao comecou.
function L.cogPronto(c) return c.var ~= nil and c.acomFeito == true and c.molhou ~= nil and not c.comecou end

--- O andar voltou para o lugar: se o canteiro esta pronto, o relogio comeca (nao tem tela para fechar). -> true se comecou agora.
function L.cogGuardar(c, agora, rnd)
    if not L.cogPronto(c) then return false end
    L.cogComecar(c, agora, rnd)
    return true
end

--- Quantos cogumelos esta leva da se for colhida madura (para desenhar; a conta que vale e a L.cogColher).
function L.cogUnidades(c)
    if not c.var then return 0 end
    local n = (K.colheita.levas[c.leva] or 0) * K.variedades[c.var].rende * L.cogCombina(c.var, c.sub).rende * c.rende * L.cogUmidade(c.u).rende
    return math.max(0, math.floor(n + 0.5))
end

--- A colheita desta leva: comeca no primeiro cogumelo e fica fixa ate o ultimo ({ n, q, feitos, em }). nil = ainda nao da.
function L.cogColheita(c, agora)
    if c.colh then return c.colh end
    local r = L.cogColher(c, agora)
    if not r then return nil end
    c.colh = { n = r.n, q = r.q, feitos = 0, em = agora }
    return c.colh
end

--- Tirou um cogumelo. -> true quando foi o ultimo da leva (e ai `mais` diz se ainda vem outra leva).
function L.cogColheuUm(c, agora)
    local h = c.colh
    h.feitos = h.feitos + 1
    if h.feitos < h.n then return false end
    c.colh = nil
    return true, L.cogProximaLeva(c, agora)
end

-- ------------------------------------------------------------------ secar na secadora (§12.1)
--- Um fresco que vai para a secadora: -> nota com que entra (murcho perde K.fresco.nota), ou nil se ja e lixo.
function L.cogFrescoNota(meta, agora)
    local estado, perde = L.cogFresco(agora - (tonumber(meta.colhido) or agora))
    if estado == 'lixo' then return nil end
    return math.max(0, (tonumber(meta.q) or 0) - perde), estado
end

--- A secadora: cada lugar seca UM cogumelo, com a barra dele. Lotes e variedades podem misturar. O vento vale para a secadora toda.
function L.cogSecLugares() return K.secar.lugares end
--- Onde fica o lugar i (1 a 24; 1 a 8 = tela de baixo: a fila da frente e depois a de tras, da esquerda para a direita) em relacao a secadora: x, y, z do topo da tela.
function L.cogSecPos(i)
    local X = C.Equip.cog_sec
    local n = #X.colunas
    return X.colunas[(i - 1) % n + 1], X.filas[(i - 1) // n % #X.filas + 1], X.niveis[(i - 1) // (n * #X.filas) + 1]
end
--- Um cogumelo fresco (nota q) entrando num lugar.
function L.cogSecNovo(var, lote, q, agora) return L.cogBandeja(var, lote, q, 1, agora) end
--- Anda todos os lugares ate `agora` com o vento `modo`. true se algo que os outros veem mudou (fresco -> murcho -> seco).
function L.cogSecAndar(cog, agora, modo)
    local mudou = false
    modo = modo or 'fora'
    for _, b in pairs(cog.s) do
        local antes = L.cogSeco(b).passo
        L.cogSecar(b, math.max(0, agora - b.ate), modo)
        b.ate = agora
        if L.cogSeco(b).passo ~= antes then mudou = true end
    end
    if cog.vento ~= modo then cog.vento, mudou = modo, true end   -- o ultimo vento que pegou nela (para o painel)
    return mudou
end
--- O que todos veem: 24 campos separados por virgula, '' vazio ou 'var:passo' (0 fresco, 1 murchando, 2 seco).
function L.cogSecVista(cog)
    local t = {}
    for i = 1, K.secar.lugares do
        local b = cog.s[tostring(i)]
        t[i] = b and (b.var .. ':' .. L.cogSeco(b).passo) or ''
    end
    return table.concat(t, ',')
end
--- { total, prontos }
function L.cogSecConta(cog)
    local n = { total = 0, prontos = 0 }
    for _, b in pairs(cog.s) do
        n.total = n.total + 1
        if b.prog >= 1 then n.prontos = n.prontos + 1 end
    end
    return n
end
--- Um lugar -> o que o painel mostra (false = vazio).
function L.cogSecUm(b, modo)
    if not b then return false end
    local s = L.cogSeco(b)
    modo = modo or 'fora'
    return { t = 'sec', var = b.var, nome = K.variedades[b.var].nome, lote = b.lote, pct = math.floor(b.prog * 100 + 0.5),
        pronto = s.pronto, ressecou = s.ressecou, falta = b.prog < 1 and math.ceil((1 - b.prog) * K.secar.tempo[modo]) or 0,
        qNome = s.pronto and L.cogFaixa(s.q) or false,
        resseca = s.pronto and modo ~= 'fora' and not s.ressecou and math.max(0, math.ceil(K.secar.folga - b.passou)) or false }
end
function L.cogSecInfo(cog)
    local t = {}
    for i = 1, K.secar.lugares do t[i] = L.cogSecUm(cog.s[tostring(i)], cog.vento) end
    return t
end
