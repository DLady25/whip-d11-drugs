-- d11_drogas (cliente): a fumaca do fogareiro, da cor do liquido (D11, 2026-12-26; spec §28). Desenhada com o motor dos liquidos porque as
-- fumacas prontas do jogo nao pegam cor de forma confiavel. Sem estado: cada nuvem sai do relogio. O servidor diz de onde sai, a cor, a forca e
-- quanto o exaustor deixa passar (GlobalState.d11DrogasCheiro: v, g, c, r, fora, ex). Com o duto, ela sai la fora e nada fica na sala.
local C = Drogas.Config
local V, F = C.Lab.vapor, C.Lab.vapor.fumaca
local FURO = C.Lab.destila.pecas.fumaca
local Lab, Liq, Tris = DrogasLab, Drogas.Liq, Drogas.Tris

local function sobe(x, a, b) local t = math.max(0.0, math.min(1.0, (x - a) / (b - a))) return t * t * (3.0 - 2.0 * t) end
local function sorte(i, n) local x = math.sin(i * 12.9898 + n * 78.233) * 43758.5453 return x - math.floor(x) end   -- 0..1, sempre igual para (i, n)

--- As nuvens de uma fonte agora -> { { x, y, z, tamanho, giro, alfa }, ... } (metros a partir da saida). puxa = { x, y } ate o exaustor ligado
function Lab.nuvens(t, forte, sobra, raio, puxa, quantas, naCena)
    local X, l = forte and F.forte or F.fraca, {}
    local k = 0.40 + 0.60 * sobra   -- exaustor, filtro e Calmante deixam a coluna menor e mais rala
    for i = 1, quantas do
        local volta = t / X.vida + i / quantas
        local n, a = math.floor(volta), volta % 1.0
        local ang, lado = sorte(i, n) * 6.283, (0.03 + 0.22 * a) * X.abre * (0.4 + 0.6 * sorte(i, n + 50))
        local vento = 0.10 * a * math.sin(t * 0.35 + a * 2.5)
        local x, y, z = math.cos(ang) * lado + vento, math.sin(ang) * lado + vento * 0.6, X.alto * k * a ^ 0.80
        if puxa then local p = a ^ 1.4 x, y, z = x * (1 - p * 0.6) + puxa[1] * p, y * (1 - p * 0.6) + puxa[2] * p, z * (1 - 0.65 * p) end
        l[#l + 1] = { x, y, z, (X.nasce + (X.cresce - X.nasce) * a ^ 0.75) * k, ang + t * (sorte(i, n + 9) - 0.5) * 0.9, X.alfa * (0.35 + 0.65 * sobra) * sobe(a, 0.0, 0.10) * (1.0 - a) ^ 1.25 }
    end
    -- nevoa parada na area que faz mal: some quando o que sobra ja nao faz (exaustor com filtro)
    if not naCena and (forte and V.forte or V.fraco) * sobra >= V.leve then
        local R = math.min(F.nevoa.max, math.max(V.minimo, raio * V.area))
        for i = 1, F.nevoa.n do
            local volta = t / F.nevoa.vida + i / F.nevoa.n
            local n, a = math.floor(volta), volta % 1.0
            local ang, d = sorte(i, n + 200) * 6.283, R * (0.15 + 0.75 * sorte(i, n + 300))
            l[#l + 1] = { math.cos(ang + a * 0.4) * d, math.sin(ang + a * 0.4) * d, -0.45 + 1.1 * sorte(i, n + 400) + 0.25 * a, F.nevoa.tamanho * (0.8 + 0.4 * a), ang + a * 0.6,
                F.nevoa.alfa * (forte and 1.8 or 1.0) * sobra * math.sin(a * math.pi) }
        end
    end
    return l
end

local function saida(id, f)   -- de onde ela sai no mundo
    if f.fora then return vector3(f.x, f.y, f.z) end
    local e = Lab.equips()[id]
    if e and e.obj and DoesEntityExist(e.obj) then return GetOffsetFromEntityInWorldCoords(e.obj, FURO[1], FURO[2], FURO[3]), e end
    return vector3(f.x, f.y, f.z + FURO[3])
end
local function desenhar(id, f, cam, t)
    local o = saida(id, f)
    local dist = #(cam - o)
    if dist > F.longe then return end
    local forte, sobra = f.v == 2, tonumber(f.g) or 1.0
    local puxa
    if f.ex and sobra < 1.0 and not f.fora then
        local x = Lab.equips()[tostring(f.ex)]
        if x and x.k and x.k.on and x.obj and DoesEntityExist(x.obj) then local d = GetEntityCoords(x.obj) - o puxa = { d.x, d.y } end
    end
    local naCena = Lab.eu ~= nil
    local n = (naCena or dist > 14.0) and F.poucas or F.nuvens
    local l = Lab.nuvens(t / 1000.0, forte, sobra, f.r or 0.0, puxa, n, naCena or dist > 25.0)
    for _, q in ipairs(l) do q[1], q[2], q[3] = o.x + q[1], o.y + q[2], o.z + q[3] q.d = (cam.x - q[1]) ^ 2 + (cam.y - q[2]) ^ 2 + (cam.z - q[3]) ^ 2 end
    table.sort(l, function(a, b) return a.d > b.d end)   -- de tras para a frente
    local c = type(f.c) == 'table' and f.c or F.cor
    for _, q in ipairs(l) do
        local a = q[6] * sobe(math.sqrt(q.d), 0.25, 0.95) * (naCena and 0.6 or 1.0)   -- colada na camera nao tampa a tela
        if a > 0.012 and Tris.n < Tris.TETO - F.reserva then Liq.nuvem(q[1], q[2], q[3], q[4], q[5], c, a) end   -- os liquidos passam na frente no teto
    end
end
CreateThread(function()
    while true do
        local tem, cam = false, nil
        for id, f in pairs(Lab.cheiro()) do
            if f.v then
                cam = cam or GetFinalRenderedCamCoord()
                if #(cam - vector3(f.x, f.y, f.z)) < F.longe + 2.0 then
                    if tem or Liq.quadro(cam) then
                        local ok, err = pcall(desenhar, id, f, cam, GetGameTimer())
                        if not ok then print('[d11_drogas] fumaca: ' .. tostring(err)) end
                    end
                    tem = true
                end
            end
        end
        Wait(tem and 0 or 500)
    end
end)
