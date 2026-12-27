-- Bala Gato: usar, alucinacao do gato e dependencia (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §7 e §25). Config e contas puras: a mesma
-- conta no servidor, que vale, e nos testes. Todos os numeros sao PROVISORIOS (sugestoes N11 a N14 da spec).
local C, L = Drogas.Config, Drogas.L

C.Lab.gato = {
    ligado = true,
    -- efeito: segundos pela cor da leva
    dura = { roxo = 540, choque = 600, claro = 450, azul = 600, azulp = 450, dourado = 540, neon = 600, sujo = 360, marrom = 360 },
    sobe = 12,               -- s ate o efeito ficar cheio
    queda = 0.70,            -- desta parte da duracao em diante e a descida (apatia)
    corre = 1.06,            -- corrida na euforia (o folego nao acaba)
    cansa = 1.6,             -- descida e abstinencia: o folego gasta isto vezes mais rapido
    -- dependencia: 0 a 100 por personagem, no banco. O jogador nunca ve o numero, so os sinais
    porUso = 8, porHora = 2, -- sobe por uso, cai por hora (tambem fora do servidor)
    contaminada = 14,        -- a contaminada sobe isto no lugar de porUso
    janela = 180,            -- s: usar de novo antes disso conta em dobro
    -- os 4 estagios: a partir de quanto, quanto do efeito ainda sente, parte da duracao, horas sem usar ate a abstinencia
    estagios = {
        { nome = _T('Curioso'),    de = 0,  forca = 1.00, dura = 1.00 },
        { nome = _T('Habitual'),   de = 25, forca = 0.80, dura = 0.85, falta = 6.0 },
        { nome = _T('Dependente'), de = 50, forca = 0.65, dura = 0.70, falta = 3.0 },
        { nome = _T('Crítico'),    de = 75, forca = 0.55, dura = 0.60, falta = 3.0 },
    },
    -- passar mal: cai, chama o EMS, levanta sozinho ou com o Calmante. Nunca mata
    mal = { critico = 0.10, contaminada = 0.15, depois = { 20, 60 }, caido = 120 },
    estresse = { usar = -12, falta = 2 },   -- so tem efeito se o servidor tiver a barra de estresse; falta = por minuto na abstinencia (Dependente em diante)
    -- tela (filtros do GTA que se revezam)
    cor = { 'PPPink01', 'PPPurple01' }, troca = 18, forcaCor = 0.75, camera = 0.35,
    treme = { 0.0, 0.8, 1.6 }, mirando = 1.8,   -- abstinencia (1 Habitual, 2 Dependente, 3 Critico): tremor da mao; vezes isto mirando
    andar = 'move_m@depressed@a',
    -- o gato (so quem usou ve e ouve). Listas por estagio
    bicho = {
        ped = 'a_c_cat_01', max = { 1, 1, 2, 3 }, cada = { 90, 60, 40, 25 }, vive = { 25, 55 },
        dist = { { 14, 26 }, { 12, 22 }, { 9, 18 }, { 6, 14 } }, dentro = { 2.5, 7 },   -- m de quem usou; dentro de casa
        some = { 4.5, 4.0, 3.5, 3.0 }, mira = 4.0,      -- chegou perto disto ou mirou nele (graus): some
        carro = 0.4, alto = 3.2, longe = 45.0,          -- chance de preferir um teto de carro; altura maxima de muro
        mia = { 10, 24 }, segue = 5.0,                  -- s entre miados; no Critico um segue ate esta distancia
    },
    paranoia = { 45, 100 },   -- s entre passos, sussurros e o celular "vibrando" (Habitual em diante)
}
local K = C.Lab.gato
C.Itens.d11_drogas_sache.usable = true
C.Itens.d11_drogas_sache.desc = _T('Sachê com o gato. Usar: euforia por uns minutos. Vicia.')

--- Quanto sobra da dependencia guardada (nivel na hora `ultimo`) agora
function L.gatoNivel(nivel, ultimo, agora)
    return math.max(0.0, math.min(100.0, nivel) - math.max(0, agora - ultimo) / 3600 * K.porHora)
end
function L.gatoEstagio(nivel)
    local e = 1
    for i, x in ipairs(K.estagios) do if nivel >= x.de then e = i end end
    return e
end
--- Abstinencia: 0 nada, 1 Habitual, 2 Dependente, 3 Critico
function L.gatoFalta(nivel, ultimo, agora)
    local e = L.gatoEstagio(nivel)
    local h = K.estagios[e].falta
    return h and agora - ultimo >= h * 3600 and e - 1 or 0
end
--- Quanto a dependencia sobe com este uso
function L.gatoSobe(cont, repetiu) return (cont and K.contaminada or K.porUso) * (repetiu and 2 or 1) end
--- Chance de passar mal com este uso (as duas causas somam sem passar de 1)
function L.gatoMal(est, cont)
    local a, b = est >= 4 and K.mal.critico or 0.0, cont and K.mal.contaminada or 0.0
    return 1 - (1 - a) * (1 - b)
end
function L.gatoDura(cor, est) return math.floor((K.dura[cor] or K.dura.claro) * K.estagios[est].dura + 0.5) end
--- Fase e forca (0 a 1) aos t s de um efeito de `dur` s: 'alto', 'queda' ou nil = acabou
function L.gatoFase(t, dur)
    if t >= dur then return nil, 0.0 end
    local q = dur * K.queda
    if t < K.sobe then return 'alto', math.max(0.0, t / K.sobe) end
    if t < q then return 'alto', 1.0 - 0.75 * (t - K.sobe) / (q - K.sobe) end
    return 'queda', 0.25 * (1 - (t - q) / (dur - q))
end
