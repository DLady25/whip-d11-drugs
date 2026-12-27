-- Candidatos a prop nativo (GTA) para cada etapa da weed. Todos estao no catalogo de props do whip_core
-- (whip_core/server/prop_catalog_seed*.lua), ou seja, existem no jogo. A escolha final fica no config da D1.
-- Os grupos "D11" sao os nossos (stream_enhanced/).
local function porCor(...)
    local t = {}
    for _, nome in ipairs({ ... }) do
        for _, cor in ipairs({ 'natur', 'maroon', 'sunny', 'blue', 'romance' }) do t[#t + 1] = 'd11_drogas_' .. nome:format(cor) end
    end
    return t
end

local function lab(...)
    local t = {}
    for _, n in ipairs({ ... }) do t[#t + 1] = 'd11_drogas_lab_' .. n end
    return t
end

DrogasVitrine = {
    { grupo = 'D11: cavalete e lampada', props = { 'd11_drogas_cavalete', 'd11_drogas_lampada' } },
    { grupo = 'D11: pote', props = porCor('potevidro_%s') },
    { grupo = 'D11: saquinhos (1 g e 3,5 g)', props = porCor('saco1_%s', 'saco35_%s') },
    { grupo = 'D11: planta madura', props = porCor('pe_f7_%s') },
    { grupo = 'D11: galho fresco e seco', props = porCor('galho_%s_fresco', 'galho_%s_seco') },
    { grupo = 'D11 lab: equipamentos inteiros', props = lab('balanca', 'forma') },
    { grupo = 'D11 lab: destilacao', props = { 'd11_drogas_destila_fogareiro', 'd11_drogas_destila_balao', 'd11_drogas_destila_vapor', 'd11_drogas_destila_botijao', 'd11_drogas_destila_mang_gas', 'd11_drogas_destila_visor', 'd11_drogas_destila_chama1', 'd11_drogas_destila_chama2', 'd11_drogas_destila_chama3' } },
    { grupo = 'D11 lab: corpos e pecas', props = lab('forma_corpo', 'balanca_visor', 'barquinha', 'po4', 'espatula', 'martelinho') },
    { grupo = 'D11 lab: vidro e liquidos', props = lab('bequer', 'bequer_trincado', 'bequer_rosa', 'bastao') },
    { grupo = 'D11 lab: forma e itens', props = lab('forma_calda', 'forma_placa_roxo', 'forma_placa_choque', 'forma_placa_claro', 'forma_placa_sujo', 'forma_placa_azul', 'forma_placa_azulp', 'forma_placa_dourado', 'forma_placa_neon', 'forma_placa_marrom',
        'saco_po', 'sache', 'sache_vazio', 'sache_aberto', 'cristal_a', 'cristal_b', 'cristal_c') },
    { grupo = 'D11 lab: placa quebrada e embalar', props = lab('caco1_azul', 'caco2_azul', 'caco3_azul', 'caco4_azul', 'caco5_azul', 'cristais_roxo', 'cristais_choque', 'cristais_azul', 'cristais_dourado', 'cristais_neon', 'sache_roxo', 'sache_choque', 'sache_azul', 'sache_dourado', 'sache_neon', 'martelinho') },
    { grupo = 'D11 lab: exaustor e duto', props = lab('exaustor', 'exaustor_corpo', 'filtro', 'exaustor_ponta', 'duto_seg', 'duto_seg_ns') },
    { grupo = 'D11 lab: quimica, kit e aditivos', props = lab('kit', 'kit_corpo', 'kit_fechado', 'proveta', 'ad_suporte', 'contagotas', 'cg_gelo', 'cg_coral', 'cg_lilas', 'ad_fixador', 'ad_realce', 'ad_calmante') },
    { grupo = 'D11 lab: quimica, reagentes', props = lab('ampola_rosa', 'ampola_azul', 'ampola_ambar', 'ampola_neon', 'reag_rosa', 'reag_azul', 'reag_ambar', 'reag_neon', 'galao', 'k7', 'funil') },
    { grupo = 'Planta no chao (rua)', props = {
        'h4_prop_weed_01_plant', 'prop_weed_02', 'prop_weed_01', 'h4_prop_weed_groundcover_01' } },
    { grupo = 'Planta no vaso (estagios)', props = {
        'bkr_prop_weed_01_small_01a', 'bkr_prop_weed_01_small_01b', 'bkr_prop_weed_01_small_01c',
        'bkr_prop_weed_med_01a', 'bkr_prop_weed_med_01b', 'bkr_prop_weed_lrg_01a', 'bkr_prop_weed_lrg_01b' } },
    { grupo = 'Vasos', props = {
        'bkr_prop_weed_bucket_01a', 'bkr_prop_weed_bucket_01b', 'bkr_prop_weed_bucket_01c', 'bkr_prop_weed_bucket_01d',
        'bkr_prop_weed_bucket_open_01a', 'h4_prop_h4_pot_01a', 'h4_prop_h4_pot_01b', 'v_med_p_planter' } },
    { grupo = 'Luz, ar e cuidado', props = {
        'bkr_prop_grow_lamp_02a', 'bkr_prop_grow_lamp_02b', 'bkr_prop_weed_fan_floor_01a', 'v_corp_humidifier',
        'prop_wateringcan', 'prop_cs_fertilizer', 'bkr_prop_weed_spray_01a', 'prop_sprayer', 'prop_cs_trowel' } },
    { grupo = 'Galho colhido / seco', props = {
        'bkr_prop_weed_dry_01a', 'bkr_prop_weed_dry_02a', 'bkr_prop_weed_dry_02b', 'h4_prop_h4_weed_dry_01a',
        'bkr_prop_weed_leaf_01a', 'bkr_prop_weed_leaf_dry_01a' } },
    { grupo = 'Varal / rack', props = {
        'bkr_prop_weed_drying_01a', 'bkr_prop_weed_drying_02a', 'prop_clothes_rail_01', 'prop_clothes_rail_02',
        'v_club_rack' } },
    { grupo = 'Mesa e buds', props = {
        'bkr_prop_weed_table_01a', 'bkr_prop_weed_table_01b', 'prop_cs_scissors', 'bkr_prop_weed_scales_01a',
        'bkr_prop_weed_scales_01b', 'v_res_m_kscales', 'bkr_prop_weed_bud_01a', 'bkr_prop_weed_bud_01b',
        'bkr_prop_weed_bud_02a', 'bkr_prop_weed_bud_02b', 'bkr_prop_weed_bud_pruned_01a' } },
    { grupo = 'Pote de cura', props = {
        'apa_mp_h_acc_jar_02', 'apa_mp_h_acc_jar_03', 'apa_mp_h_acc_jar_04', 'hei_heist_acc_jar_01',
        'hei_heist_acc_jar_02', 'm25_2_prop_m52_jar_02', 'm25_2_prop_m52_jar_04', 'v_res_foodjara' } },
    { grupo = 'Prensa e tijolo', props = { 'bkr_prop_coke_press_01aa', 'bkr_prop_coke_press_01b', 'prop_weed_block_01', 'm24_1_prop_m41_weed_block_01a' } },
    { grupo = 'Embalagem e fumo', props = {
        'bkr_prop_weed_smallbag_01a', 'bkr_prop_weed_bag_01a', 'prop_weed_bottle', 'p_cs_joint_01', 'p_cs_joint_02',
        'prop_sh_joint_01', 'prop_player_gasmask', 'v_ret_gc_gasmask' } },
}
