-- Lab da Bala Gato: quebrar a placa e embalar (pedidos do D11, 2026-12-23; spec docs/SPEC-DROGAS-NIVEL2-LAB.md §22). Config e contas puras.
-- e.lab da forma: calda/placa { lote, m, ini, bat = golpes por pedaco }; quebrada { lote, m, q, cor, corNome, cont, cr = '2212...' }
-- (cr: quantos cristais de cada pedaco ainda estao na bandeja).
local C, L = Drogas.Config, Drogas.L
local K = C.Lab

K.quebra = {
    golpes = 2,            -- marteladas por pedaco: a 1a racha, a 2a vira cristal
    entre = 320,           -- ms entre marteladas
    alcance = 0.050,       -- m do cursor ate o centro do pedaco mais perto que ainda da para bater
    -- centro de cada pedaco (CACOS do tools/drogas/lab.py); 6 a 10 sao os mesmos girados 180 graus
    pedacos = { { -0.098, 0.064 }, { 0.006, 0.058 }, { 0.102, 0.066 }, { -0.112, 0.006 }, { -0.040, -0.008 } },
    fundo = 0.0032,        -- altura do fundo da bandeja
    camera = { quebrar = { { 0.0, -0.29, 0.385 }, { 0.0, 0.004, 0.01 }, 44.0 }, embalar = { { 0.0, -0.25, 0.42 }, { 0.0, 0.0, 0.01 }, 42.0 } },
}
for i = 1, 5 do local p = K.quebra.pedacos[i] K.quebra.pedacos[i + 5] = { -p[1], -p[2] } end
K.mover = 10.0   -- m: "Mudar de lugar" leva a forma ate aqui de onde ela estava, por vez
K.embala = {
    perto = 2.5,           -- m: usar os cristais do bolso acha uma forma vazia ate aqui
    abertos = 2,           -- saches abertos ao mesmo tempo
    -- na bandeja, vista por quem embala (frente = -y): cristais a esquerda, saches a direita
    cristal = function(i) return -0.118 + 0.050 * ((i - 1) % 3), 0.066 - 0.046 * ((i - 1) // 3) end,
    pilha = { 0.112, 0.022 }, pronto = { 0.056, 0.022 }, vaga = { { 0.056, -0.076 }, { 0.112, -0.076 } },   -- base do sache deitado; ele vai 6 cm para tras
    meia = { 0.025, 0.030 },
}
K.placaRGB = { roxo = { 150, 70, 210 }, choque = { 246, 70, 160 }, claro = { 250, 160, 205 }, sujo = { 186, 120, 140 }, azul = { 96, 186, 250 }, azulp = { 168, 206, 232 },
    dourado = { 240, 168, 44 }, neon = { 96, 246, 60 }, marrom = { 128, 88, 54 } }
for _, a in ipairs({ 'bate', 'ensaca' }) do table.insert(K.quim.acoes, a) end

C.Itens.d11_drogas_lab_cristais.desc = _T('Placa quebrada. Usar perto de uma forma vazia, com sachês vazios no bolso: põe na bandeja para embalar.')
C.Itens.d11_drogas_sache_vazio.desc = _T('Saquinho zip pequeno. Tenha no bolso para embalar os cristais na forma.')

--- Uma martelada no pedaco i -> valeu?, acabou a placa?
function L.labBate(f, i)
    if not K.quebra.pedacos[i] or f.cr then return false, false end
    f.bat = f.bat or { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
    local max = K.quebra.golpes
    if (tonumber(f.bat[i]) or 0) >= max then return false, false end
    f.bat[i] = f.bat[i] + 1
    for k = 1, #K.quebra.pedacos do if f.bat[k] < max then return true, false end end
    return true, true
end
--- n cristais espalhados pelos pedacos: um digito por pedaco (spec §28; antes era so 0 ou 1, e continua valendo)
function L.labCristais(n)
    local t, q = {}, #K.quebra.pedacos
    n = math.max(0, math.min(9 * q, math.floor(n)))
    for i = 1, q do t[i] = i * n // q - (i - 1) * n // q end
    return table.concat(t)
end
function L.labResta(cr) local n = 0 for d in tostring(cr or ''):gmatch('%d') do n = n + tonumber(d) end return n end
--- Tira um cristal do pedaco i da bandeja -> cr novo, ou nil se nao tem mais nenhum la
function L.labTiraCristal(cr, i)
    local n = type(cr) == 'string' and tonumber(cr:sub(i, i)) or 0
    if n < 1 then return nil end
    return cr:sub(1, i - 1) .. (n - 1) .. cr:sub(i + 1)
end
--- Pedaco ou cristal mais perto de x, y (espaco do equipamento) entre os que `serve`
function L.labPedaco(x, y, serve)
    local melhor, md
    for i, p in ipairs(K.quebra.pedacos) do
        local d = (p[1] - x) ^ 2 + (p[2] - y) ^ 2
        if (not serve or serve(i)) and (not md or d < md) then melhor, md = i, d end
    end
    return melhor, md and math.sqrt(md) or 9.0
end
