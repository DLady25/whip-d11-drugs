-- d11_drogas: agua (spec §25). Regador de 20 L que esvazia, pontos de agua e a mangueira de abastecimento do reservatorio.
local C = Drogas.Config
C.Agua = {
    regador = 20.0,        -- L que cabem no regador
    porLitro = 17.5,       -- % de agua que 1 L poe na planta (2 L = 35%)
    seco = 0.03,           -- menos que isto (L) = vazio
    prepara = 1200,        -- ms ate a agua comecar: chegar no lugar e levantar o regador
    porL = 200,            -- ms por litro (regador cheio = 4 s)
    alcance = 3.0,         -- m entre o jogador e o ponto de agua
    item = 'd11_drogas_regador',
    mang = { alcance = 20.0, corda = 21.5, elo = 0.4, vazao = 2.0, passo = 1000 },   -- mangueira de abastecimento: m, m, m por elo, L por passo, ms
    -- Torneiras, pias e hidrantes do jogo, medidos no modelo: { onde fica a placa (x, y, z), para onde ela olha }. Nunca no centro.
    modelos = {
        prop_fire_hydrant_1 = { 0.0, -0.24, 0.62, 180.0 }, prop_fire_hydrant_2 = { 0.0, -0.24, 0.62, 180.0 },
        prop_fire_hydrant_2_l1 = { 0.0, -0.28, 0.62, 180.0 }, prop_fire_hydrant_4 = { 0.0, -0.24, 0.62, 180.0 },
        prop_sink_02 = { 0.0, -0.57, 0.12, 180.0 }, prop_sink_04 = { 0.0, -0.37, 0.98, 180.0 }, prop_sink_05 = { 0.0, -0.40, 0.06, 180.0 },
        prop_sink_06 = { 0.0, -0.26, 0.92, 180.0 }, prop_ff_sink_02 = { 0.0, -0.43, 0.95, 180.0 }, prop_bar_sink_01 = { 0.0, -0.50, 0.95, 180.0 },
        v_res_mbsink = { 0.0, -0.24, 0.10, 180.0 }, v_res_m_sinkunit = { 0.0, -0.81, 0.95, 180.0 },
        v_ind_sinkequip = { 0.0, -0.48, 0.98, 180.0 }, v_ind_sinkhand = { 0.0, -0.34, 0.98, 180.0 },
        prop_ld_faucet = { 0.0, -0.15, 0.70, 180.0 }, prop_w_fountain_01 = { 0.0, -0.55, 0.18, 180.0 }, prop_trough1 = { -0.37, 0.0, 0.42, 90.0 },
    },
    -- Animacoes do proprio jogo e como o regador fica na mao em cada uma (medido no esqueleto: tools/drogas/agua_pose.py; ordem de giro 2).
    poses = {
        tanque = { dict = 'anim@scripted@player@freemode@ig4_chem_pour@male@', clip = 'action', flag = 2, de = 0.27, ate = 0.55, dura = 5833, frente = 0.95, lado = 0.22, derrama = true,
            prop = { model = 'prop_wateringcan', bone = 28422, offset = { 0.319, 0.288, -0.057 }, rot = { -36.675, 129.067, -60.948 } } },
        pia = { dict = 'timetable@gardener@filling_can', clip = 'gar_ig_5_filling_can', flag = 1,
            prop = { model = 'prop_wateringcan', bone = 60309, offset = { 0.096, -0.164, 0.294 }, rot = { -147.358, 3.321, 36.425 } } },
        baixo = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1,
            prop = { model = 'prop_wateringcan', bone = 28422, offset = { 0.012, 0.118, -0.042 }, rot = { -46.764, 51.27, -134.49 } } },
        borr_pia = { dict = 'timetable@gardener@filling_can', clip = 'gar_ig_5_filling_can', flag = 1,
            prop = { model = 'bkr_prop_weed_spray_01a', bone = 60309, offset = { 0.035, -0.061, 0.109 }, rot = { -147.215, -1.485, 27.367 } } },
        borr_baixo = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1,
            prop = { model = 'bkr_prop_weed_spray_01a', bone = 60309, offset = { -0.079, 0.010, 0.073 }, rot = { 175.291, -2.454, -3.021 } } },
        planta = { dict = 'weapons@misc@jerrycan@', clip = 'fire', flag = 1,
            prop = { model = 'prop_wateringcan', bone = 28422, offset = { -0.082, 0.354, -0.04 }, rot = { -59.871, -77.918, 113.9 } } },
    },
    -- Borrifador do canteiro de cogumelos: enche nos mesmos lugares. litros = quanto cabe (o que sai do reservatorio), porL = ms por litro.
    borr = { item = 'd11_drogas_borrifador', litros = 1.0, porL = 2300 },
    bico = { 0.35, 0.0, 0.16 },   -- ponta do bico no modelo do regador
}
C.NaMao.regar.prop = C.Agua.poses.planta.prop

local A = {}
Drogas.Agua = A
function A.num(l)   -- 20 -> "20", 12.5 -> "12,5"
    local s = ('%.1f'):format(l or 0):gsub('%.0$', ''):gsub('%.', _T(','))
    return s
end
--- Litros no regador; sem metadata (os de antes da 0.63.0) = vazio.
function A.litros(m)
    local l = type(m) == 'table' and tonumber(m.agua) or 0
    if l ~= l or l < C.Agua.seco then return 0.0 end
    return math.min(C.Agua.regador, l) + 0.0
end
function A.meta(l)
    l = l < C.Agua.seco and 0.0 or math.min(C.Agua.regador, math.floor(l * 1000 + 0.5) / 1000)
    return { agua = l, aguaNome = _T('%s de %d L'):format(A.num(l), C.Agua.regador // 1) }
end
function A.dura(l, porL) return math.floor(C.Agua.prepara + l * (porL or C.Agua.porL) + 0.5) end
--- Quanto passou ate o momento `ms` da barra (cancelou no meio: vale o que ja caiu).
function A.passou(l, ms, porL) return math.max(0.0, math.min(l, (ms - C.Agua.prepara) / (porL or C.Agua.porL))) end
