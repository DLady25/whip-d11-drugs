fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'd11_drogas'
author 'D11'
description 'D11 drugs for WHIP: weed, Bala Gato candy lab and mushrooms, with hands-on 3D scenes. Each one can be turned off.'
version '0.71.0'   -- historico: CHANGELOG.md

-- Spec: WHIP_LEGACY/docs/SPEC-DROGAS-D11.md. Frente: docs/frentes/crime-drogas.md.
-- 0.1.0 (D1): plantar, cuidar, sinais, colher, varal, aparar, pote, embalar. /drogasprops = vitrine de props (admin).
-- 0.17.0 (F2): semente, galho, galho seco, bud, sacos, tijolo, resina e baseado viram um item por cepa (45); os antigos convertem sozinhos.
-- Nada comprado: modelos nossos (stream_enhanced/, tools/drogas/*_build.sh) ou props do GTA; imagens = fotos deles.
-- A covinha (stream_enhanced/d11_drogas_cova_*) e nossa.

dependencies { 'whip_core', 'oxmysql', 'd11_lib', 'd11_lockgames' }
whip_requires '1.0'

shared_scripts {
    '@whip_core/lib/satellite.lua',
    'locales/*.lua',
    'shared/idioma.lua',   -- _T: antes de todos
    'shared/config.lua',
    'shared/planta_pecas.lua',
    'shared/logic.lua',
    'shared/agua.lua',   -- regador de 20 L, pontos de agua e mangueira de abastecimento (spec §25)
    'shared/lab.lua',   -- lab da Bala Gato: config, itens e contas
    'shared/lab_quimica.lua',   -- lab: quimica v2 (aditivos, medidor, cores)
    'shared/lab_forma.lua',   -- lab: quebrar a placa e embalar
    'shared/lab_destila.lua',   -- lab: destilacao (balao, fogareiro a gas, temperatura)
    'shared/lab_gato.lua',   -- Bala Gato: usar, alucinacao e dependencia
    'shared/lab_janelas.lua',   -- lab: janelas das casas do WHIP para o duto (gerado)
    'shared/cog.lua',   -- cogumelos (nivel 3): config, itens e contas
    'shared/ligar.lua',   -- liga e desliga cada droga: depois de todos os itens, antes das lojas
    'shared/lojas.lua',   -- lojas de insumos: ligar, desligar, lugar e precos (depois dos itens)
    'shared/props.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
    'server/itens.lua',
    'server/agua.lua',   -- agua: regador, pontos e mangueira de abastecimento
    'server/lab.lua',
    'server/lab_receita.lua',   -- lab: receitas sorteadas por servidor (segredo, no banco) e papel de teste
    'server/lab_quimica.lua',   -- quimica v2: estoque e cenas
    'server/lab_destila.lua',   -- lab: destilacao no fogareiro
    'server/lab_caderno.lua',   -- lab: caderno do cozinheiro e paginas
    'server/lab_forma.lua',   -- lab: quebrar a placa e embalar
    'server/lab_ar.lua',   -- cheiro, exaustor e duto
    'server/cog.lua',   -- cogumelos (nivel 3): fecundar na mao e prateleira
    'server/cog_viagem.lua',   -- cogumelos: usar os produtos, viagem, mau barato, EMS e calmante
    'server/lab_gato.lua',   -- Bala Gato: usar, dependencia, passar mal
    'server/lab_cardoso.lua',   -- Velho Cardoso: semente do vendedor no NPC Studio (d11_npcs)
    'server/lojas.lua',   -- cria e apaga as lojas de insumos no WHIP
    'server/vitrine.lua',
}

client_scripts {
    '@d11_lib/anchor.lua',
    'client/idioma.lua',   -- dicionario para a tela
    'client/pose.lua',   -- maos livres e animacao em laco: antes do main.lua
    'client/main.lua',
    'client/agua.lua',   -- agua: pontos, cena de despejar e painel de admin
    'client/lab.lua',
    'client/lab_ar.lua',
    'client/tris.lua',   -- teto de triangulos por quadro (antes do lab_liquido e do cog_solo)
    'client/lab_liquido.lua',   -- lab: motor dos liquidos (antes do lab_quimica)
    'client/lab_quimica.lua',   -- quimica v2 com as maos no mundo
    'client/lab_destila.lua',   -- lab: fogareiro, encher o balao e o painel do fogo
    'client/lab_fumaca.lua',   -- lab: a fumaca do fogareiro, da cor do liquido
    'client/lab_fogo.lua',   -- o post-it da receita
    'client/lab_forma.lua',   -- lab: quebrar a placa e embalar
    'client/lab_caderno.lua',   -- lab: caderno 3D
    'client/cog_solo.lua',   -- cogumelos: motor de despejar e molhar (antes do cog_cena)
    'client/cog_cena.lua',   -- cogumelos: cenas 3D de mexer com a mao (fecundar; terra, saco, acomodar, borrifar, medidor e colher no canteiro)
    'client/cog.lua',   -- cogumelos (nivel 3): vagas e painel da prateleira
    'client/lab_vapor.lua',   -- lab: respirar o vapor sem mascara (tosse, tontura, vida)
    'client/lab_gato.lua',   -- Bala Gato: efeito, o gato que so ele ve, abstinencia
    'client/cog_viagem.lua',   -- cogumelos: a viagem (so para quem usou)
    'client/vitrine.lua',
}

ui_page 'web/index.html'

files {
    'web/index.html',
    'web/style.css',
    'web/idioma.js',   -- abre as outras depois do dicionario
    'web/app.js',
    'web/caderno.html',   -- caderno 3D: as folhas (textura viva)...
    'web/caderno_folha.js',
    'web/caderno.js',   -- ... e o mouse, o teclado e o texto
    'web/caderno/*.webp',
    'html/img/items/*.webp',
    'stream_enhanced/d11_drogas_props.ytyp',
    'stream_enhanced/d11_drogas_extra.ytyp',   -- frasco, saquinho e metades da capsula (tools/drogas/cog_extra_build.sh)
}

-- props nossos: covinha (seca/umida/molhada) pote de fertilizante, terra do vaso e estufas (com colisao), feitos por tools/drogas/cova_build.sh
data_file 'DLC_ITYP_REQUEST' 'stream_enhanced/d11_drogas_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream_enhanced/d11_drogas_extra.ytyp'
