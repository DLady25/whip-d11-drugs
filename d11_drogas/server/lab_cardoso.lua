-- d11_drogas (servidor): o Velho Cardoso, vendedor ilegal no lab de metanfetamina do Trevor (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §16).
-- Ele e um NPC do NPC Studio (d11_npcs): esta semente cria as 3 lojas e o perfil UMA vez (d11_npcs:SeedNpc). Depois disso tudo
-- (posicao pelo gizmo, falas, precos, produtos) se ajusta no /npcs e esta semente nunca mais mexe.
-- Confianca = variavel do Studio balagato_confianca (0 a 100); encomendas = balagato_enc (0 a 5, a proxima que ele pede).
local CONF, ENC = 'balagato_confianca', 'balagato_enc'

-- posicao aproximada dentro do lab (ajustar no /npcs pelo gizmo; a loja "Conhecido" da o ponto de atendimento, ate 4 m dele)
local POS, H = { x = 1391.5, y = 3608.4, z = 34.9 }, 200.0
local MODELO = 'a_m_o_genstreet_01'

local function loja(nome, itens)
    return { label = _T('Velho Cardoso · ') .. nome, mode = 'shop', payoutTier = 'small', currency = 'dirty', model = MODELO,
        position = POS, heading = H, caixaCoords = POS, caixaHeading = H, items = itens }
end
-- precos em dinheiro sujo (multiplos de $10). PROVISORIOS: o D11 decide no /npcs.
local BASICO = { { name = 'd11_drogas_sache_vazio', price = 10 }, { name = 'd11_drogas_lab_bequer', price = 150 }, { name = 'd11_drogas_lab_filtro', price = 200 },
    { name = 'd11_drogas_lab_kit', price = 900 }, { name = 'd11_drogas_lab_solvente', price = 80 }, { name = 'd11_drogas_lab_ad_fixador', price = 150 }, { name = 'd11_drogas_lab_receita_rosa', price = 500 },
    { name = 'd11_drogas_lab_papel', price = 20 }, { name = 'd11_drogas_lab_caderno', price = 250 } }
local function mais(lista, extra) local t = {} for _, v in ipairs(lista) do t[#t + 1] = v end for _, v in ipairs(extra) do t[#t + 1] = v end return t end
local LOJAS = {
    n1 = loja(_T('Conhecido'), BASICO),
    n2 = loja(_T('Freguês'), mais(BASICO, { { name = 'd11_drogas_lab_po', price = 600 }, { name = 'd11_drogas_lab_frasco_ambar', price = 300 },
        { name = 'd11_drogas_lab_ad_realce', price = 250 }, { name = 'd11_drogas_lab_ad_calmante', price = 250 }, { name = 'd11_drogas_lab_ampola_rosa', price = 350 }, { name = 'd11_drogas_lab_ampola_azul', price = 200 },
        { name = 'd11_drogas_lab_receita_azul', price = 900 } })),
    n3 = loja(_T('Sócio'), mais(BASICO, { { name = 'd11_drogas_lab_po', price = 450 }, { name = 'd11_drogas_lab_frasco_ambar', price = 250 },
        { name = 'd11_drogas_lab_ad_realce', price = 200 }, { name = 'd11_drogas_lab_ad_calmante', price = 200 }, { name = 'd11_drogas_lab_ampola_rosa', price = 300 }, { name = 'd11_drogas_lab_ampola_azul', price = 160 },
        { name = 'd11_drogas_lab_cat_k7', price = 800 }, { name = 'd11_drogas_lab_receita_dourado', price = 1500 } })),
}

local function cond(kind, key, op, value) return { kind = kind, key = key, op = op, value = value } end
local function conf(op, v) return cond('variable', CONF, op, v) end
local function resp(label, next, action, extra)
    local r = { label = label, next = next or '', action = action or 'none', flag = '', requiresFlag = '' }
    for k, v in pairs(extra or {}) do r[k] = v end
    return r
end
local function fala(id, texto, respostas) return { id = id, text = texto, replies = respostas } end
local function decide(id, conds, sim, nao) return { id = id, kind = 'decision', text = '', replies = {}, conditions = conds, match = 'all', yes = sim, no = nao } end

-- encomendas: cada uma uma vez por personagem, uma abre a proxima (balagato_enc)
local ENCOMENDAS = {
    { pede = _T('Meu sobrinho coleciona jogo velho. Me arruma 3 Coleção de jogos e a gente conversa.'), itens = { { item = 'stolen_books', amount = 3 } }, ganha = 10,
      depois = _T('Tá bom, tá bom. Você é de confiança, então escuta: o frasco azul você mesmo faz numa bancada de misturas, com pesticida. Agora já te vendo béquer, filtro e sachê.') },
    { pede = _T('Preciso de 2 Terra Profanada. De cemitério, de madrugada. Não pergunta pra quê.'), itens = { { item = 'd12_graveyard_soil', amount = 2 } }, ganha = 10,
      depois = _T('Essa terra é boa. Volta que eu tenho mais serviço.') },
    { pede = _T('Quero um Console de Videogame. Desses que saem de caixa trancada, não de loja.'), itens = { { item = 'console', amount = 1 } }, ganha = 10,
      depois = _T('Agora sim. Já te vendo o pó cinza e o frasco âmbar. Pouco por vez, que isso chama atenção.') },
    { pede = _T('Me traz um Whisky e uma Vodka. Velho também tem sede.'), itens = { { item = 'whiskey', amount = 1 }, { item = 'vodka', amount = 1 } }, ganha = 10,
      depois = _T('Saúde. Pergunta das dicas que agora eu conto mais.') },
    { pede = _T('Quero ver se você cozinha mesmo: 10 Bala Gato, embaladas.'), itens = { { item = 'd11_drogas_sache', amount = 10 } }, ganha = 20,
      depois = _T('É, você sabe o que faz. A partir de hoje é sócio: preço de sócio e todas as dicas.') },
}

local dialogo = {
    fala('start', _T('Tá perdido? Aqui não é a loja de bebida. Fala baixo.'), {
        resp(_T('Ver o que você tem.'), '', 'shop', { conditions = { conf('gte', 10), conf('lt', 30) }, match = 'all' }),
        resp(_T('Ver o que você tem.'), '', 'shop', { shopId = '@n2', conditions = { conf('gte', 30), conf('lt', 60) }, match = 'all' }),
        resp(_T('Ver o que você tem.'), '', 'shop', { shopId = '@n3', conditions = { conf('gte', 60) }, match = 'all' }),
        resp(_T('Tem algum serviço pra mim?'), 'enc0'),
        resp(_T('Alguma dica?'), 'dicas', 'none', { conditions = { conf('gte', 10) }, match = 'all' }),
        resp(_T('Até mais.'), '', 'close'),
    }),
    fala('dicas', _T('Dica custa confiança, não dinheiro. O que você quer saber?'), {
        resp(_T('Como arrumo o frasco azul?'), 'dica_azul', 'none', { conditions = { conf('gte', 10) }, match = 'all' }),
        resp(_T('E o frasco rosa?'), 'dica_rosa', 'none', { conditions = { conf('gte', 30) }, match = 'all' }),
        resp(_T('Como eu monto os equipamentos?'), 'dica_equip', 'none', { conditions = { conf('gte', 60) }, match = 'all' }),
        resp(_T('Voltar.'), 'start'),
    }),
    fala('dica_azul', _T('O azul ninguém vende pronto. Você faz numa bancada de misturas: um vidro, um plástico pra tampa e um spray de pesticida. Quem tem bancada tem azul.'), { resp(_T('Voltar.'), 'dicas') }),
    fala('dica_rosa', _T('O rosa é raro. Chega container de química no porto, cheio de tambor sem rótulo. Quem corta esse container acha rosa e mais pó.'), { resp(_T('Voltar.'), 'dicas') }),
    fala('dica_equip', _T('Balança, fogareiro, balão, forma, exaustor... tudo sai de metal, vidro e peça eletrônica numa mesa de ferramentas, na fazenda, nas docas ou numa bancada sua. A balança de cozinha roubada serve de base pra de precisão.'), { resp(_T('Voltar.'), 'dicas') }),
    fala('acabou', _T('Por enquanto não tenho mais nada pra você. Continua cozinhando.'), { resp(_T('Voltar.'), 'start') }),
    fala('valeu', _T('Volta quando tiver o que eu pedi.'), { resp(_T('Voltar.'), 'start') }),
}
-- cadeia de decisao: enc0 confere balagato_enc == 0 -> pedido 1, senao enc1 ... ; tudo feito -> acabou
for i, e in ipairs(ENCOMENDAS) do
    dialogo[#dialogo + 1] = decide('enc' .. (i - 1), { cond('variable', ENC, 'eq', i - 1) }, 'pede' .. i, i < #ENCOMENDAS and ('enc' .. i) or 'acabou')
    local condicoes = {}
    for _, it in ipairs(e.itens) do condicoes[#condicoes + 1] = cond('item', it.item, 'gte', it.amount) end
    dialogo[#dialogo + 1] = fala('pede' .. i, e.pede, {
        resp(_T('Tá aqui.'), 'feito' .. i, 'items', { take = e.itens, give = {}, onceKey = 'balagato_encomenda' .. i,
            conditions = condicoes, match = 'all',
            effects = { { kind = 'add', key = CONF, value = e.ganha }, { kind = 'set', key = ENC, value = i } } }),
        resp(_T('Ainda não tenho.'), 'valeu'),
    })
    dialogo[#dialogo + 1] = fala('feito' .. i, e.depois, { resp(_T('Valeu.'), 'start') })
end

local PERFIL = {
    id = 'd11_drogas_cardoso', revision = 0, name = _T('Velho Cardoso'), model = MODELO, position = POS, heading = H,
    persistent = true, enabled = true, duration = 60, bucket = 0, shopId = '@n1', behavior = 'statue',
    scenario = 'WORLD_HUMAN_SMOKING', animDict = '', animClip = '', voice = '', chatter = 'none', greet = true, weapon = 'WEAPON_UNARMED',
    sight = 20, cone = 45, peripheral = 6, hearing = 15, reaction = 1.5, leash = 40, investigate = 15, cooldown = 0, squad = '',
    excludedJobs = { 'police', 'ambulance' }, targetJobs = {}, pin = '', keyItem = '', accessJobs = {}, minigame = false, requiresFlag = '',
    components = {}, props = {}, agenda = { enabled = false, clock = 'game', slots = {} }, routes = {}, dialogue = dialogo,
}
Drogas.Cardoso = { perfil = PERFIL, lojas = LOJAS }   -- tests/cardoso_spec.lua

-- so com `historia = true` em shared/lojas.lua; o normal e a loja `lab` de la, com vendedor deste resource (D11, 2026-12-26)
CreateThread(function()
    if not (Drogas.Config.Drogas.lab and Drogas.Config.Lojas.ligadas and Drogas.Config.Lojas.historia) then return end
    for _ = 1, 60 do
        Wait(5000)
        if GetResourceState('d11_npcs') == 'started' then
            local ok, feito, why = pcall(function() return exports.d11_npcs:SeedNpc({ key = 'd11_drogas_cardoso', profile = PERFIL, shops = LOJAS }) end)
            if ok and feito then return end
            if not ok or why ~= 'aguarde' then print('[d11_drogas] Velho Cardoso: ' .. tostring(ok and why or feito)) return end
        end
    end
end)
