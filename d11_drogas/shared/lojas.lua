-- d11_drogas: onde se compram os insumos (D11, 2026-12-26). Cada loja e uma loja normal do WHIP com o nosso vendedor (server/lojas.lua).
-- Dono do servidor: `ligada = false` tira a loja e o vendedor; `ligadas = false` tira todas. Ai a origem dos itens e com voce
-- (loja propria, craft, drop): a lista esta no README.md, "Where players get supplies".
-- Lugares marcados pelo D11 em jogo (2026-12-26). z = altura do meio do corpo, como o /vector4 do WHIP copia.
-- Precos em dinheiro inteiro. Valores de partida: cada dono de servidor ajusta os dele.
local C = Drogas.Config
C.Lojas = {
    ligadas = true,
    historia = false,   -- true = o Velho Cardoso antigo, com confianca e encomendas; precisa do d11_npcs e fica no lugar da loja `lab`
    lista = {
        weed = {
            ligada = true, nome = _T('Insumos de cultivo'),
            modelo = 'a_m_m_farmer_01', pos = { x = 2677.91, y = 3499.25, z = 53.30, h = 19.25 },   -- galpao aberto na Senora Fwy, perto da YouTool
            blip = { sprite = 140, cor = 2 },   -- false = sem icone no mapa
            moeda = 'cash',                     -- outro item registrado tambem serve
            abas = {
                { _T('Sementes'), { { 'd11_drogas_semente_og_kush', 25 }, { 'd11_drogas_semente_purple_haze', 30 }, { 'd11_drogas_semente_orange_bud', 25 },
                    { 'd11_drogas_semente_blue_dream', 30 }, { 'd11_drogas_semente_dark_cookie', 40 } } },
                { _T('Cultivo'), { { 'd11_drogas_vaso', 20 }, { 'd11_drogas_terra_adubada', 15 }, { 'd11_drogas_adubo', 15 }, { 'd11_drogas_fungicida', 25 },
                    { 'd11_drogas_regador', 60 }, { 'd11_drogas_tesoura', 40 } } },
                { _T('Equipamento'), { { 'd11_drogas_lampada', 250 }, { 'd11_drogas_aspersor', 300 }, { 'd11_drogas_reservatorio', 400 }, { 'd11_drogas_estufa_1', 600 },
                    { 'd11_drogas_estufa_6', 2500 }, { 'd11_drogas_varal', 100 }, { 'd11_drogas_desumidificador', 500 }, { 'd11_drogas_pote', 60 },
                    { 'd11_drogas_prensa', 1500 }, { 'd11_drogas_resina_maquina', 2000 }, { 'd11_drogas_separador', 1200 } } },
                { _T('Embalagem'), { { 'd11_drogas_saquinho', 1 }, { 'd11_drogas_seda', 1 }, 'bandejas' } },
            },
        },
        cogumelos = {
            ligada = true, nome = _T('Insumos de cogumelos'),
            modelo = 'a_m_m_hillbilly_01', pos = { x = 1084.25, y = -214.40, z = 56.86, h = 27.35 },   -- canal de concreto em Mirror Park
            blip = { sprite = 140, cor = 27 }, moeda = 'cash',
            abas = {
                { _T('Esporos'), { { 'd11_drogas_cog_esporo_lua', 30 }, { 'd11_drogas_cog_esporo_roxo', 40 }, { 'd11_drogas_cog_esporo_prata', 50 },
                    { 'd11_drogas_cog_esporo_brasa', 60 }, { 'd11_drogas_cog_esporo_calice', 70 }, { 'd11_drogas_cog_esporo_mortis', 90 } } },
                { _T('Cultivo'), { { 'd11_drogas_cog_substrato_grao', 25 }, { 'd11_drogas_cog_substrato_palha', 25 }, { 'd11_drogas_cog_substrato_madeira', 30 },
                    { 'd11_drogas_cog_terra', 15 }, { 'd11_drogas_borrifador', 40 }, { 'd11_drogas_cog_medidor', 50 } } },
                { _T('Equipamento'), { { 'd11_drogas_cog_prateleira', 400 }, { 'd11_drogas_cog_canteiros', 700 }, { 'd11_drogas_cog_secadora', 900 },
                    { 'd11_drogas_cog_ventilador', 200 }, { 'd11_drogas_cog_triturador', 250 } } },
                { _T('Embalagem'), { { 'd11_drogas_saquinho', 1 }, { 'd11_drogas_cog_capsula_vazia', 1 }, { 'd11_drogas_cog_base', 10 }, { 'd11_drogas_cog_calmante', 50 }, 'bandejas' } },
            },
        },
        lab = {
            ligada = true, nome = _T('Velho Cardoso'),
            modelo = 'a_m_o_genstreet_01', pos = { x = -50.31, y = 1911.19, z = 195.71, h = 92.72 },   -- porta dos fundos do galpao da fazenda, Great Chaparral
            blip = false, moeda = 'cash',
            abas = {
                { _T('Equipamento'), { { 'd11_drogas_lab_balanca', 600 }, { 'd11_drogas_lab_kit', 900 }, { 'd11_drogas_lab_chapa', 1200 }, { 'd11_drogas_lab_balao', 350 },
                    { 'd11_drogas_lab_botijao', 150 }, { 'd11_drogas_lab_forma', 250 }, { 'd11_drogas_lab_bequer', 150 }, { 'd11_drogas_lab_exaustor', 1000 }, { 'd11_drogas_lab_filtro', 200 } } },
                { _T('Ingredientes'), { { 'd11_drogas_lab_po', 450 }, { 'd11_drogas_lab_solvente', 80 }, { 'd11_drogas_lab_cat_k7', 800 }, { 'd11_drogas_lab_ad_fixador', 150 },
                    { 'd11_drogas_lab_ad_realce', 200 }, { 'd11_drogas_lab_ad_calmante', 200 } } },
                { _T('Cores'), { { 'd11_drogas_lab_frasco_azul', 250 }, { 'd11_drogas_lab_frasco_ambar', 250 }, { 'd11_drogas_lab_frasco_rosa', 500 }, { 'd11_drogas_lab_frasco_neon', 1500 },
                    { 'd11_drogas_lab_ampola_azul', 160 }, { 'd11_drogas_lab_ampola_ambar', 160 }, { 'd11_drogas_lab_ampola_rosa', 300 }, { 'd11_drogas_lab_ampola_neon', 600 } } },
                { _T('Receitas'), { { 'd11_drogas_lab_receita_rosa', 500 }, { 'd11_drogas_lab_receita_azul', 900 }, { 'd11_drogas_lab_receita_dourado', 1500 },
                    { 'd11_drogas_lab_caderno', 250 }, { 'd11_drogas_lab_papel', 20 } } },
                { _T('Embalagem'), { { 'd11_drogas_sache_vazio', 10 }, { 'd11_drogas_cog_calmante', 50 } } },
            },
        },
    },
    bandeja = 80,   -- 'bandejas' na lista acima = uma de cada estampa, por este preco
}

--- A declaracao da loja para o EnsureShop do WHIP. Item desligado (ex.: base de doce) fica de fora.
function Drogas.loja(id)
    local l, cat, abas, lugar, n = C.Lojas.lista[id], {}, {}, {}, 0
    for i, aba in ipairs(l.abas) do
        abas[i] = aba[1]
        local itens = {}
        for _, x in ipairs(aba[2]) do
            if x == 'bandejas' then for _, e in ipairs(C.Estampas) do itens[#itens + 1] = { 'd11_drogas_bandeja_' .. e[1], C.Lojas.bandeja } end
            else itens[#itens + 1] = x end
        end
        for _, x in ipairs(itens) do
            if C.Itens[x[1]] then n = n + 1 cat[x[1]], lugar[x[1]] = x[2], { category = aba[1], order = n } end
        end
    end
    return { name = l.nome, mode = 'infinite', npcModel = l.modelo, x = l.pos.x, y = l.pos.y, z = l.pos.z, heading = l.pos.h,
        blipSprite = l.blip and l.blip.sprite or nil, blipColor = l.blip and l.blip.cor or nil, catalog = cat,
        settings = { currency = l.moeda ~= 'cash' and l.moeda or nil, categories = abas, layout = lugar } }
end
--- a loja `id` deve existir? (o nome da loja e o da droga em C.Drogas)
function Drogas.lojaLigada(id) return C.Drogas[id] and C.Lojas.ligadas and C.Lojas.lista[id].ligada and not (id == 'lab' and C.Lojas.historia) and true or false end
