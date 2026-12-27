-- d11_drogas (cliente): o motor dos liquidos do lab (spec §27). So conta e desenha triangulos com textura; nao sabe de receita nem de servidor.
-- O nivel fica reto quando o vidro inclina, balanca quando ele se move, faz onda onde algo cai e redemoinho quando se mexe. A luz e a grossura
-- do liquido vao na cor de cada ponto. A mesma conta roda na previa (tools/drogas/liquido_previa.lua), trocando Liq.tri.
local Liq = { cam = { 0.0, -1.0, 1.0 }, luz = 1.0, n = 0 }
Drogas.Liq = Liq
local TXD = 'd11_drogas_liquido'
local sin, cos, sqrt, exp, abs, max, min, pi = math.sin, math.cos, math.sqrt, math.exp, math.abs, math.max, math.min, math.pi
local function lim(x, a, b) return x < a and a or x > b and b or x end
-- a textura chega pelo stream; a luz do jogo nao pega nestes triangulos: escurece pelo relogio na rua, um pouco dentro de casa
local desenha = DrawTexturedPolyWithThreeColours or function(...) Citizen.InvokeNative(0x736D7AA1B750856B, ...) end
--- Uma vez por quadro, antes de desenhar. cam = vector3 de onde se olha. false = textura ainda chegando
function Liq.quadro(cam)
    Liq.cam[1], Liq.cam[2], Liq.cam[3] = cam.x, cam.y, cam.z
    local t = GetGameTimer()
    if t >= (Liq.prox or 0) then
        Liq.prox = t + 1000
        local dia = max(0.0, min(1.0, sin((GetClockHours() + GetClockMinutes() / 60.0 - 6.0) / 12.0 * pi) * 1.5))
        Liq.luz = GetInteriorFromEntity(PlayerPedId()) ~= 0 and 0.88 or 0.35 + 0.65 * dia
        Liq.tem = HasStreamedTextureDictLoaded(TXD)
        if not Liq.tem then RequestStreamedTextureDict(TXD, false) Liq.prox = t + 100 end
    end
    return Liq.tem
end
local function sobe(x, a, b) local t = lim((x - a) / (b - a), 0.0, 1.0) return t * t * (3.0 - 2.0 * t) end
local function ruido(x, y) return 0.5 * sin(x * 1.7 + sin(y * 2.3 + x * 0.6) * 1.3) + 0.3 * sin(x * 3.9 - y * 2.1 + 1.7) + 0.2 * sin(y * 5.3 + x * 1.1 + 4.0) end   -- -1..1

-- ponto = { x, y, z, r, g, b, a, u, v }. O jogo so mostra o lado anti-horario: vira aqui para a camera.
local Tris = Drogas.Tris   -- client/tris.lua: o teto por quadro
function Liq.tri(tex, a, b, c)
    if not Tris.cabe() then return end
    desenha(a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3],
        a[4], a[5], a[6], a[7], b[4], b[5], b[6], b[7], c[4], c[5], c[6], c[7], TXD, tex, a[8], a[9], 1.0, b[8], b[9], 1.0, c[8], c[9], 1.0)
end
local function tri(tex, a, b, c)
    if a[7] + b[7] + c[7] < 3 then return end
    local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
    local m = Liq.cam
    Liq.n = Liq.n + 1
    if (uy * vz - uz * vy) * (m[1] - a[1]) + (uz * vx - ux * vz) * (m[2] - a[2]) + (ux * vy - uy * vx) * (m[3] - a[3]) > 0 then Liq.tri(tex, a, b, c) else Liq.tri(tex, a, c, b) end
end
local function quad(tex, a, b, c, d) tri(tex, a, b, c) tri(tex, a, c, d) end   -- em volta
local function cor8(x) return math.floor(lim(x * Liq.luz, 0.0, 255.0)) end
local function pt(x, y, z, r, g, b, a, u, v) return { x, y, z, cor8(r), cor8(g), cor8(b), math.floor(lim(a, 0.0, 255.0)), u, v } end
--- traz o ponto `mm` milimetros para a camera, na linha do olhar: na tela fica no mesmo lugar, mas a camada nao disputa com a de baixo (piscava)
local function frente(q, mm)
    local dx, dy, dz = Liq.cam[1] - q[1], Liq.cam[2] - q[2], Liq.cam[3] - q[3]
    local n = sqrt(dx * dx + dy * dy + dz * dz)
    local f = min(0.5, mm * 0.001 * (0.6 + 0.6 * n) / max(1e-6, n))   -- mais longe, mais folga
    q[1], q[2], q[3] = q[1] + dx * f, q[2] + dy * f, q[3] + dz * f
    return q
end
local function funda(c, k)   -- luz que atravessou k de liquido: mais grosso, cor mais fechada e viva
    return 255.0 * (max(c[1], 4) / 255.0) ^ k, 255.0 * (max(c[2], 4) / 255.0) ^ k, 255.0 * (max(c[3], 4) / 255.0) ^ k
end
local function mistura(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
--- nuvem de fumaca virada para a camera, girada `ang` (client/lab_fumaca.lua)
function Liq.nuvem(x, y, z, s, ang, c, a)
    local m = Liq.cam
    local fx, fy, fz = m[1] - x, m[2] - y, m[3] - z
    local n = max(1e-6, sqrt(fx * fx + fy * fy + fz * fz))
    fx, fy, fz = fx / n, fy / n, fz / n
    local h = max(1e-6, sqrt(fx * fx + fy * fy))
    local dx, dy = -fy / h, fx / h
    local ux, uy, uz = -fz * dy, fz * dx, fx * dy - fy * dx
    local ca, sa, l = cos(ang) * s, sin(ang) * s, 0.12
    local r, g, b = c[1] + (255 - c[1]) * l, c[2] + (255 - c[2]) * l, c[3] + (255 - c[3]) * l
    local function q(i, j, u, v) local A, B = i * ca - j * sa, i * sa + j * ca return pt(x + dx * A + ux * B, y + dy * A + uy * B, z + uz * B, r, g, b, 255 * a, u, v) end
    quad('fumaca', q(-1, -1, 0, 1), q(1, -1, 1, 1), q(1, 1, 1, 0), q(-1, 1, 0, 0))
end
--- plaquinha virada para a camera
local function placa(tex, x, y, z, rx, rz, r, g, b, a)
    local m = Liq.cam
    local fx, fy, fz = m[1] - x, m[2] - y, m[3] - z
    local n = sqrt(fx * fx + fy * fy + fz * fz)
    fx, fy, fz = fx / n, fy / n, fz / n
    local h = max(1e-6, sqrt(fx * fx + fy * fy))
    local dx, dy = -fy / h, fx / h
    local ux, uy, uz = -fz * dy, fz * dx, fx * dy - fy * dx
    if uz < 0 then ux, uy, uz = -ux, -uy, -uz end
    quad(tex, pt(x - dx * rx - ux * rz, y - dy * rx - uy * rz, z - uz * rz, r, g, b, a, 0, 1), pt(x + dx * rx - ux * rz, y + dy * rx - uy * rz, z - uz * rz, r, g, b, a, 1, 1),
        pt(x + dx * rx + ux * rz, y + dy * rx + uy * rz, z + uz * rz, r, g, b, a, 1, 0), pt(x - dx * rx + ux * rz, y - dy * rx + uy * rz, z + uz * rz, r, g, b, a, 0, 0))
end

-- ------------------------------------------------------------------ vidro com liquido
--- eixos do vidro: em pe em (x, y, z), girado h graus e inclinado rol graus para o lado +x dele
function Liq.eixos(x, y, z, h, rol)
    local ch, sh, ca, sa = cos(math.rad(h or 0.0)), sin(math.rad(h or 0.0)), cos(math.rad(rol or 0.0)), sin(math.rad(rol or 0.0))
    return { o = { x, y, z }, u = { ca * ch, ca * sh, -sa }, v = { -sh, ch, 0.0 }, w = { sa * ch, sa * sh, ca } }
end
-- quantos pontos cada vidro leva: o medidor e fino (2 cm), nao precisa dos mesmos do bequer. Os dois aparecem juntos e tem de caber no teto
local GROSSO = { np = 10, nt = 12, lin = { 0.0, 0.07, 0.45, 0.88, 1.0 }, anel = { 0.0, 0.45, 0.86, 1.0 }, luz = { 2, 3, 5 }, bolhas = 9, cupulas = 18 }
local FINO = { np = 8, nt = 10, lin = { 0.0, 0.10, 0.55, 1.0 }, anel = { 0.0, 0.80, 1.0 }, luz = { 2, 3, 4 }, bolhas = 4, cupulas = 6 }
function Liq.vaso(r, z0, alto) return { q = r < 0.02 and FINO or GROSSO, r = r, z0 = z0, alto = alto, t = 0.0, sx = 0.0, sy = 0.0, vx = 0.0, vy = 0.0, ondas = {}, bolhas = {}, cupulas = {}, giro = 0.0, ang = 0.0, espuma = 0.0, mexido = 0.0 } end
-- Onda nova: nasce do zero (entra em 0,06 s). Passou de 5, a mais velha nao some de uma vez: apaga em 0,08 s (`fim`). Antes ela era tirada ainda com um quinto
-- da forca e a nova ja nascia inteira: a cada fio que batia (0,085 s) a face de cima dava um salto de altura e de brilho (a "flicada" do D11, 2026-12-26).
function Liq.onda(e, x, y, amp)
    local vivas = 0
    for _, o in ipairs(e.ondas) do if not o.fim then vivas = vivas + 1 end end
    for _, o in ipairs(e.ondas) do
        if vivas <= 4 then break end
        if not o.fim then o.fim = o.t + 0.08 vivas = vivas - 1 end
    end
    e.ondas[#e.ondas + 1] = { x = x, y = y, a = amp, t = 0.0 }
end

local AN, AR = 10, { 0.35, 0.75, 1.0 }   -- amostras para achar o nivel
local function superficie(e, x, y)   -- altura do liquido em (x, y), sem o nivel
    local r = e.r
    local d2 = (x * x + y * y) / (r * r)
    local h, raso = e.gx * x + e.gy * y, e.raso or 1.0   -- raso: pouca altura, pouca onda (senao abre buraco e pisca)
    if e.giro > 0.2 then local a = raso * min(0.34 * e.alto, e.giro * e.giro * r * r / 22.0) h = h + a * (d2 - 0.5) - a * 0.7 * exp(-d2 * 9.0) end
    for _, o in ipairs(e.ondas) do
        local d = sqrt((x - o.x) ^ 2 + (y - o.y) ^ 2) / r
        local frente = o.t * 5.5
        local viva = sobe(o.t, 0.0, 0.06) * (o.fim and 1.0 - sobe(o.t, o.fim - 0.08, o.fim) or 1.0)
        h = h + (e.raso or 1.0) * o.a * viva * sin((d - frente) * 14.0) * exp(-abs(d - frente) * 2.2 - o.t * 3.6)
    end
    if e.ferve and e.ferve > 0 then h = h + raso * e.ferve * r * 0.085 * ruido(x / r * 3.6 + sin(e.t * 5.0) * 1.4, y / r * 3.6 + e.t * 6.0) end
    return h + raso * r * 0.006 * ruido(x / r * 2.0 + e.t * 1.3, y / r * 2.0 - e.t)
end
local function altura(e, x, y) return lim(e.nivel + superficie(e, x, y), 0.0, e.alto) end

--- Um quadro da fisica. M = eixos; h = altura do liquido com o vidro em pe; cor = a da mistura; o = { op = 0..1 opaco, giro, ferve, entra = cor que esta caindo, onde = { x, y } }
function Liq.passo(e, M, h, cor, dt, o)
    o = o or {}
    e.t, e.M, e.h, e.op, e.dt = e.t + dt, M, h, o.op or 0.92, dt
    e.raso = lim(h / (e.r * 0.22), 0.0, 1.0)
    local w = max(0.13, M.w[3])
    local gx, gy = lim(-M.u[3] / w, -7.0, 7.0), lim(-M.v[3] / w, -7.0, 7.0)
    local p = { M.o[1] + M.w[1] * h * 0.5, M.o[2] + M.w[2] * h * 0.5, M.o[3] }
    if e.p and dt > 0 then
        local v = { (p[1] - e.p[1]) / dt, (p[2] - e.p[2]) / dt }
        if e.v then
            local ax, ay = lim((v[1] - e.v[1]) / dt, -9.0, 9.0), lim((v[2] - e.v[2]) / dt, -9.0, 9.0)
            local W2 = min(420.0, 18.0 / e.r)
            local ex, ey = -(ax * M.u[1] + ay * M.u[2]) / 9.8, -(ax * M.v[1] + ay * M.v[2]) / 9.8
            e.sx, e.sy = e.sx - lim(gx - e.g0x, -0.5, 0.5) * 0.45, e.sy - lim(gy - e.g0y, -0.5, 0.5) * 0.45   -- o liquido demora a acompanhar o vidro
            for _ = 1, 3 do
                local q = dt / 3
                e.vx, e.vy = e.vx + (-(e.sx - ex) * W2 - 5.0 * e.vx) * q, e.vy + (-(e.sy - ey) * W2 - 5.0 * e.vy) * q
                e.sx, e.sy = lim(e.sx + e.vx * q, -0.55, 0.55), lim(e.sy + e.vy * q, -0.55, 0.55)
            end
        end
        e.v = v
    end
    e.p, e.g0x, e.g0y = p, gx, gy
    e.gx, e.gy = gx + e.sx, gy + e.sy
    e.giro = e.giro + ((o.giro or 0.0) - e.giro) * min(1.0, dt * ((o.giro or 0.0) > e.giro and 2.2 or 0.9))
    e.ang, e.ferve = e.ang + e.giro * dt * (o.sent or 1), (e.ferve or 0.0) + ((o.ferve or 0.0) - (e.ferve or 0.0)) * min(1.0, dt * 2.0)
    for i = #e.ondas, 1, -1 do local q = e.ondas[i] q.t = q.t + dt if q.t > (q.fim or 1.3) then table.remove(e.ondas, i) end end
    -- cor: a que cai entra em fios e so depois vira a cor da mistura
    if o.entra then e.fio, e.fioK = o.entra, min(1.0, (e.fioK or 0.0) + dt * 2.5) else e.fioK = (e.fioK or 0.0) * exp(-dt * (0.45 + e.giro * 0.35)) end
    e.cor = e.cor and mistura(e.cor, cor, min(1.0, dt * (0.9 + e.giro * 0.5))) or { cor[1], cor[2], cor[3] }
    e.espuma = max(0.0, e.espuma - dt * 0.10)
    if o.onde and (e.cai or 0.0) < e.t then   -- onde o fio bate: ondas, ar que afunda e bolhinhas na beira
        e.cai = e.t + 0.085
        Liq.onda(e, o.onde[1], o.onde[2], e.r * (0.035 + 0.02 * math.random()))
        e.espuma = min(1.0, e.espuma + 0.03)
        for _ = 1, 2 do e.bolhas[#e.bolhas + 1] = { a = math.random() * 6.28, f = 0.45 + math.random() * 0.4, r = e.r * (0.018 + 0.035 * math.random()), v = 0.35, d = math.random() } end
    end
    -- fervura: nascem no fundo, crescem subindo e viram cupula na superficie
    if e.ferve > 0.02 and #e.bolhas < 40 * e.ferve + 3 and math.random() < dt * 95 * e.ferve then
        e.bolhas[#e.bolhas + 1] = { a = math.random() * 6.28, f = 0.0, r = e.r * (0.018 + 0.060 * math.random() ^ 2 * (0.4 + e.ferve)), v = -0.9 - math.random(), d = math.random() }
    end
    for i = #e.bolhas, 1, -1 do
        local b = e.bolhas[i]
        if b.v > 0 then b.v = b.v - dt * 1.6 if b.v <= 0 then b.v = -0.25 end end   -- o ar que afundou volta a subir
        b.f = b.f - b.v * dt * (b.v < 0 and 1.0 or 1.0)
        b.a = b.a + sin(e.t * 9 + b.d * 20) * dt * 0.5
        b.r = b.r * (1.0 + (b.v < 0 and 0.5 or 0.0) * dt)
        if b.f >= 1.0 then
            table.remove(e.bolhas, i)
            if #e.cupulas < e.q.cupulas then local q = sqrt(b.d) * 0.93 e.cupulas[#e.cupulas + 1] = { x = cos(b.a) * q, y = sin(b.a) * q, r = min(e.r * 0.115, b.r * (1.2 + e.ferve * math.random())), t = 0.0, vive = 0.18 + math.random() * (e.ferve > 0.1 and 0.5 or 1.4) } end
        elseif b.f < 0.0 then b.f = 0.0 end
    end
    for i = #e.cupulas, 1, -1 do local q = e.cupulas[i] q.t = q.t + dt if q.t > q.vive then if e.ferve > 0.1 then Liq.onda(e, q.x * e.r, q.y * e.r, q.r * 0.16) end table.remove(e.cupulas, i) end end
    -- nivel: o volume nao muda, por mais torto que esteja
    local a, b, S = -8.0 * e.r, e.alto + 8.0 * e.r, {}
    for i = 1, AN do for _, q in ipairs(AR) do local t = i / AN * 2 * pi S[#S + 1] = { superficie(e, cos(t) * e.r * q, sin(t) * e.r * q), q } end end
    for _ = 1, 16 do
        local m, s, W = (a + b) / 2, 0.0, 0.0
        for _, q in ipairs(S) do s, W = s + lim(m + q[1], 0.0, e.alto) * q[2], W + q[2] end
        if s / W < h then a = m else b = m end
    end
    e.nivel = (a + b) / 2
end

--- Desenha. longe = so o corpo e o topo, com menos pontos (o lab dos outros)
function Liq.desenhar(e, longe)
    if not e.M or e.h < 0.0004 then return end
    local M, r, op = e.M, e.r, e.op
    local LIN, ANEL = e.q.lin, e.q.anel
    local o, U, V, W = M.o, M.u, M.v, M.w
    local cx, cy, cz = Liq.cam[1] - o[1], Liq.cam[2] - o[2], Liq.cam[3] - o[3]
    local lx, ly, lz = cx * U[1] + cy * U[2] + cz * U[3], cx * V[1] + cy * V[2] + cz * V[3], cx * W[1] + cy * W[2] + cz * W[3]   -- camera no espaco do vidro
    local function p(x, y, z, R, G, B, A, u, v)
        z = z + e.z0
        return pt(o[1] + U[1] * x + V[1] * y + W[1] * z, o[2] + U[2] * x + V[2] * y + W[2] * z, o[3] + U[3] * x + V[3] * y + W[3] * z, R, G, B, A, u, v)
    end
    local az, dist = math.atan(ly, lx), max(r * 1.2, sqrt(lx * lx + ly * ly))
    local meio = math.acos(min(0.99, r / dist))
    local NP, fk = longe and min(10, e.q.np) or e.q.np, e.fioK or 0.0
    local cor, fio = e.cor, e.fio
    -- parede: a parte que a camera ve, da esquerda para a direita
    local G, F, H, BE = {}, {}, {}, {}
    for i = 0, NP do
        local s = i / NP * 2 - 1
        local a = az + meio * s
        local ca, sa = cos(a), sin(a)
        local h = altura(e, ca * r, sa * r)
        local grosso = cos(meio * s)   -- quanto liquido ha atras deste ponto
        G[i], F[i], H[i] = {}, {}, {}
        for j, f in ipairs(LIN) do
            local z = h * f
            if f == 1.0 then z = min(e.alto, h + r * 0.022) end   -- o alto da parede acompanha a beira levantada da superficie (senao sobra um vao entre os dois)
            local rr = f == 0.0 and r * (1.0 - 0.05 * sobe(h, 0.0, 0.006)) or r
            local R, Gg, B = funda(cor, 0.62 + (0.62 + 0.30 * (1.0 - f)) * grosso)
            local k = 0.93 + 0.30 * sobe(s, -0.2, 0.85) * grosso + 0.10 * exp(-((s + 0.45) / 0.25) ^ 2)   -- a luz entra pela esquerda e se junta do outro lado
            k = k * (1.0 - 0.42 * sobe(abs(s), 0.86, 1.0)) + 0.16 * exp(-z / (r * 0.10)) + 0.20 * exp(-max(0.0, h - z) / (r * 0.05))
            local A = 255.0 * (op + (1.0 - op) * (0.35 * (1.0 - grosso) + 0.25 * sobe(abs(s), 0.80, 1.0)))
            if e.po and e.po > 0 then   -- po no fundo, ainda sem mexer
                local q = e.po * (1.0 - sobe(z, r * 0.10, r * (0.30 + 0.12 * ruido(a * 3.0, 1.0))))
                R, Gg, B, A = R + (128 - R) * q, Gg + (128 - Gg) * q, B + (132 - B) * q, A + (255 - A) * q
            end
            G[i][j] = p(ca * rr, sa * rr, z, R * k, Gg * k, B * k, A, i / NP, z / r * 0.5)
            if fk > 0.10 and fio then
                local ff = fk * (0.35 + 0.65 * sobe(f, 0.0, 0.6)) * (0.4 + 0.6 * grosso) * 235
                F[i][j] = frente(p(ca * rr, sa * rr, z, fio[1] * k, fio[2] * k, fio[3] * k, ff, a / pi + e.ang * 0.22, z / r * 0.42 - e.t * 0.05 + 0.10 * sin(a * 2 + e.ang)), 0.5)
            end
            H[i][j] = frente(p(ca * rr, sa * rr, z, 255, 255, 255, 170 * sobe(h, 0.002, 0.010) * sobe(f, 0.0, 0.05) * (1.0 - 0.7 * sobe(f, 0.96, 1.0)), i / NP, 1.0 - f), 4.0)   -- o brilho fica na frente do vidro
        end
        local t = G[i][#LIN]
        BE[i] = p(ca * r * 0.80, sa * r * 0.80, max(0.0, altura(e, ca * r * 0.80, sa * r * 0.80) - 0.0003), t[4], t[5], t[6], t[7], t[8], t[9])
    end
    for i = 1, NP do for j = 2, #LIN do quad('corpo', G[i - 1][j - 1], G[i][j - 1], G[i][j], G[i - 1][j]) end end
    -- beirada: a parede tem mais lados que a superficie, e entre a quina de uma e a da outra aparecia o fundo (o "vao" do D11, 2026-12-26).
    -- Uma aba da cor do alto da parede entra por baixo da superficie e tampa esse vao.
    for i = 1, NP do quad('corpo', G[i - 1][#LIN], G[i][#LIN], BE[i], BE[i - 1]) end
    if not longe then
        if fk > 0.10 and fio then for i = 1, NP do for j = 2, #LIN do quad('fios', F[i - 1][j - 1], F[i][j - 1], F[i][j], F[i - 1][j]) end end end
        local cabem = e.q.bolhas
        for _, b in ipairs(e.bolhas) do   -- bolhas vistas atraves do vidro
            local s = ((b.a - az + pi) % (2 * pi) - pi)
            if abs(s) < meio * 0.80 and cabem > 0 then
                cabem = cabem - 1
                local rr = r * 0.985
                local h = altura(e, cos(b.a) * r, sin(b.a) * r)
                if h > b.r * 2 then local q = p(cos(b.a) * rr * 1.03, sin(b.a) * rr * 1.03, lim(h * b.f, b.r, h - b.r * 0.6), 0, 0, 0, 0, 0, 0) placa('bolha', q[1], q[2], q[3], b.r, b.r, min(255, cor[1] + 90), min(255, cor[2] + 90), min(255, cor[3] + 90), 190) end
            end
        end
        local b1, b2, b3 = e.q.luz[1], e.q.luz[2], e.q.luz[3]
        for i = 1, NP do quad('luz', H[i - 1][b1], H[i][b1], H[i][b2], H[i - 1][b2]) quad('luz', H[i - 1][b2], H[i][b2], H[i][b3], H[i - 1][b3]) end
    end
    -- superficie
    if lz < e.z0 + e.nivel - r and M.w[3] > 0.5 then return end
    local NT = longe and min(12, e.q.nt) or e.q.nt
    local T, X, E, Y = {}, {}, {}, {}
    local dx, dy = cos(az), sin(az)
    if not e.sn or e.snN ~= NT then e.sn, e.snN = {}, NT end
    local calma = min(1.0, (e.dt or 0.016) * 7.0)
    for j, q in ipairs(ANEL) do
        T[j], X[j], E[j], Y[j] = {}, {}, {}, {}
        for i = 0, NT do
            local a = i / NT * 2 * pi
            local x, y = cos(a) * q * r, sin(a) * q * r
            local h = altura(e, x, y)
            local d = r * 0.05
            local nx, ny = superficie(e, x - d, y) - superficie(e, x + d, y), superficie(e, x, y - d) - superficie(e, x, y + d)
            nx, ny = nx / (2 * d) + e.gx, ny / (2 * d) + e.gy   -- so o que mexe: ondas e redemoinho
            -- a luz acompanha a inclinacao com atraso: a onda do fio passa por cada ponto umas 12 vezes por segundo e, sem isso, o brilho de cima
            -- saltava a cada quadro (a "flicada" enchendo ou pingando, D11 2026-12-26). A altura da onda continua igual; so a luz fica calma.
            local sn = e.sn[j * 64 + i]
            if sn then sn[1], sn[2] = sn[1] + (nx - sn[1]) * calma, sn[2] + (ny - sn[2]) * calma else sn = { nx, ny } e.sn[j * 64 + i] = sn end
            nx, ny = sn[1], sn[2]
            local perto = (x * dx + y * dy) / r   -- 1 = lado da camera
            local k = 1.05 + lim(-nx * 0.9 * (dx + dy) + ny * 1.1, -0.45, 0.65) - 0.12 * perto
            if j == #ANEL then k = k + 0.30 h = min(e.alto, h + r * 0.022) elseif j == #ANEL - 1 then k = k - 0.10 end   -- o liquido sobe um pouco na beira do vidro
            local R, Gg, B = funda(cor, 0.80 + 0.30 * op)
            local seco = sobe(h, 0.00002, 0.0004)
            T[j][i] = frente(p(x, y, h, R * k + 8, Gg * k + 8, B * k + 8, 255 * min(1.0, op + 0.08) * seco, 0.5 + x / r * 0.5, 0.5 + y / r * 0.5), 0.4)
            if fk > 0.10 and fio then
                local g = a + e.ang * (1.35 - q) * 0.9
                X[j][i] = frente(p(x, y, h, fio[1] * k, fio[2] * k, fio[3] * k, 225 * fk * seco, 0.5 + cos(g) * q * 0.55, 0.5 + sin(g) * q * 0.55 + e.t * 0.03), 0.9)
            end
            E[j][i] = frente(p(x, y, h, 255, 255, 255, 175 * seco, lim(0.5 + (x * -dy + y * dx) / r * 0.46 + nx * 0.16, 0.0, 1.0), lim(0.5 + perto * 0.46 + ny * 0.16, 0.0, 1.0)), 1.4)
            Y[j][i] = frente(p(x, y, h, min(255, cor[1] + 95), min(255, cor[2] + 95), min(255, cor[3] + 95), 235 * seco * lim((e.espuma + e.ferve * 0.9) * (1.35 + 0.5 * ruido(a * 2.0 + e.t * 0.8, q * 3.0)) - (1.0 - q) * 1.7, 0.0, 1.0), x / r * 1.3 + 0.05 * e.ang, y / r * 1.3), 1.9)
        end
    end
    local function disco(tex, g) for j = 2, #ANEL do for i = 1, NT do local a, b, c, d = g[j - 1][i - 1], g[j - 1][i], g[j][i], g[j][i - 1] if a and (T[j][i][7] > 0 or T[j - 1][i][7] > 0) then if j > 2 then tri(tex, a, b, c) end tri(tex, a, c, d) end end end end
    disco('branco', T)
    if longe then return end
    if fk > 0.10 and fio then disco('fios', X) end
    disco('topo', E)
    if e.espuma > 0.02 or e.ferve > 0.05 then disco('espuma', Y) end
    for _, q in ipairs(e.cupulas) do
        local x, y = q.x * r, q.y * r
        local cresce, fim = sobe(q.t, 0.0, 0.10), sobe(q.t, q.vive - 0.07, q.vive)
        local rr = q.r * (0.5 + 0.5 * cresce + 0.35 * fim)
        local c = p(x, y, altura(e, x, y) + rr * 0.35, 0, 0, 0, 0, 0, 0)
        placa('gota', c[1], c[2], c[3] - rr * 0.25, rr * 0.96, rr * 0.62, cor[1], cor[2], cor[3], 150 * (1.0 - fim))   -- pele da cor do liquido, com o aro claro por cima
        placa('bolha', c[1], c[2], c[3] - rr * 0.2, rr, rr * 0.70, min(255, cor[1] + 70), min(255, cor[2] + 70), min(255, cor[3] + 70), 210 * (1.0 - fim))
    end
end

-- ------------------------------------------------------------------ balao (bola de vidro; spec §28)
--- e = estado (tabela vazia no comeco); x, y, z = meio da bola no mundo; R = raio por dentro; h = nivel a partir do fundo dela; o = { op, ferve }
function Liq.bola(e, x, y, z, R, h, cor, dt, o, longe)
    e.t, e.bolhas = (e.t or 0.0) + dt, e.bolhas or {}
    e.ferve = (e.ferve or 0.0) + ((o.ferve or 0.0) - (e.ferve or 0.0)) * min(1.0, dt * 2.0)
    e.cor = e.cor and mistura(e.cor, cor, min(1.0, dt * 1.5)) or { cor[1], cor[2], cor[3] }
    if h < 0.0006 then e.bolhas = {} return end
    cor = e.cor
    local op, topo, fv = o.op or 0.92, min(R * 0.98, h - R), e.ferve
    local cx, cy = Liq.cam[1] - x, Liq.cam[2] - y
    local az, rs = math.atan(cy, cx), sqrt(R * R - topo * topo)
    local NP, NZ, fim = longe and 8 or 12, longe and 3 or 5, math.asin(topo / R)
    local raso = lim(h / (R * 0.30), 0.0, 1.0)
    local function onda(a, q) return raso * (fv * R * 0.07 * ruido(cos(a) * q * 3.6 + sin(e.t * 5.0) * 1.4, sin(a) * q * 3.6 + e.t * 6.0) + R * 0.004 * ruido(cos(a) * q * 2.0 + e.t, sin(a) * q * 2.0 - e.t)) end
    -- parede: o lado da camera, do fundo ate o nivel
    local ant
    for i = 0, NP do
        local s = i / NP * 2 - 1
        local a = az + s * 1.40
        local ca, sa, grosso, L = cos(a), sin(a), cos(s * 1.40), {}
        for j = 0, NZ do
            local f = j / NZ
            local fi = -pi / 2 + (fim + pi / 2) * f
            local r, q = R * 0.985 * cos(fi), R * 0.985 * sin(fi) + (j == NZ and onda(a, 1.0) or 0.0)
            local cr, cg, cb = funda(cor, 0.62 + (0.45 + 0.45 * (1.0 - f)) * grosso)
            local k = 0.93 + 0.30 * sobe(s, -0.2, 0.85) * grosso + 0.16 * exp(-((s + 0.45) / 0.25) ^ 2) + 0.18 * sobe(f, 0.80, 1.0) - 0.30 * sobe(abs(s), 0.80, 1.0)
            L[j] = pt(x + ca * r, y + sa * r, z + q, cr * k, cg * k, cb * k, 255 * op, i / NP, f * 0.5)
        end
        if ant then for j = 1, NZ do quad('corpo', ant[j - 1], L[j - 1], L[j], ant[j]) end end
        ant = L
    end
    -- superficie
    local AN2, NT, T, E, Y = longe and { 0.0, 1.0 } or { 0.0, 0.62, 1.0 }, longe and 8 or 12, {}, {}, {}
    local dx, dy = cos(az), sin(az)
    for j, q in ipairs(AN2) do
        T[j], E[j], Y[j] = {}, {}, {}
        for i = 0, NT do
            local a = i / NT * 2 * pi
            local px, py, pz = cos(a) * q * rs, sin(a) * q * rs, topo + onda(a, q) + (j == #AN2 and R * 0.015 or 0.0)
            local perto = (px * dx + py * dy) / rs
            local cr, cg, cb = funda(cor, 0.80 + 0.30 * op)
            local k = 1.05 - 0.12 * perto + (j == #AN2 and 0.25 or 0.0)
            T[j][i] = frente(pt(x + px, y + py, z + pz, cr * k + 8, cg * k + 8, cb * k + 8, 255 * min(1.0, op + 0.08), 0.5 + cos(a) * q * 0.5, 0.5 + sin(a) * q * 0.5), 0.4)
            E[j][i] = frente(pt(x + px, y + py, z + pz, 255, 255, 255, 170, lim(0.5 + (px * -dy + py * dx) / rs * 0.46, 0.0, 1.0), lim(0.5 + perto * 0.46, 0.0, 1.0)), 1.1)
            Y[j][i] = frente(pt(x + px, y + py, z + pz, min(255, cor[1] + 95), min(255, cor[2] + 95), min(255, cor[3] + 95), 235 * lim(fv * (1.2 + 0.5 * ruido(a * 2.0 + e.t * 0.8, q * 3.0)) - (1.0 - q) * 0.9, 0.0, 1.0), cos(a) * q * 1.3, sin(a) * q * 1.3), 1.6)
        end
    end
    local function disco(tex, g) for j = 2, #AN2 do for i = 1, NT do if j > 2 then tri(tex, g[j - 1][i - 1], g[j - 1][i], g[j][i]) end tri(tex, g[j - 1][i - 1], g[j][i], g[j][i - 1]) end end end
    disco('branco', T)
    if longe then return end
    disco('topo', E)
    if fv > 0.05 then disco('espuma', Y) end
    -- bolhas subindo pela parede da frente e estourando em cima
    if #e.bolhas < 10 and math.random() < dt * 30 * fv then e.bolhas[#e.bolhas + 1] = { s = math.random() * 1.8 - 0.9, f = 0.0, v = 0.9 + math.random(), r = R * (0.020 + 0.045 * math.random()) } end
    for i = #e.bolhas, 1, -1 do
        local b = e.bolhas[i]
        b.f = b.f + b.v * dt
        if b.f >= 1.0 then table.remove(e.bolhas, i)
        else
            local fi = -pi / 2 + (fim + pi / 2) * (0.25 + 0.75 * b.f)
            local r, a = R * 0.96 * cos(fi), az + b.s
            placa('bolha', x + cos(a) * r, y + sin(a) * r, z + R * sin(fi), b.r, b.r, min(255, cor[1] + 90), min(255, cor[2] + 90), min(255, cor[3] + 90), 190)
        end
    end
end

--- Refaz o desenho `f(estado, dt)` so de `cada` em `cada` ms e, no meio, repete os mesmos triangulos. tab[id] guarda; novo() = estado inicial
function Liq.visto(tab, id, cada, novo, f)
    local t = GetGameTimer()
    local g = tab[id]
    if not g then g = { v = novo(), t = t - math.max(1, cada), l = {} } tab[id] = g end
    if t - g.t >= cada then
        local l, antes = {}, Liq.tri
        Liq.tri = function(tex, a, b, c) l[#l + 1] = { tex, a, b, c } end
        local ok, err = pcall(f, g.v, math.min(0.1, (t - g.t) / 1000))
        Liq.tri = antes
        if not ok then print('[d11_drogas] liquido: ' .. tostring(err)) end
        g.l, g.t = l, t
    end
    for _, x in ipairs(g.l) do Liq.tri(x[1], x[2], x[3], x[4]) end
    return g.v
end

-- ------------------------------------------------------------------ fio que cai, pingos e gota
-- Bocas medidas nos modelos (metros, corte pelo meio, o lado que verte = +x). dentro = a parede de dentro ate a beirada; fora = beirada de fora;
-- g = grossura do fio; corpo = contorno do vidro, para nao encostar no outro; min = inclinacao minima para o fio nao bater no proprio recipiente
Liq.BOCAS = {
    ampola = { min = 72.0, g = 0.0010, dentro = { { 0.0024, 0.0570 }, { 0.0025, 0.0594 }, { 0.0030, 0.0599 } }, fora = 0.0037, h = 0.0600, corpo = { { 0.0103, 0.0 }, { 0.0103, 0.0460 }, { 0.0045, 0.0566 }, { 0.0037, 0.0600 }, { -0.0037, 0.0600 }, { -0.0045, 0.0566 }, { -0.0103, 0.0460 }, { -0.0103, 0.0 } } },
    reag = { min = 78.0, g = 0.0021, dentro = { { 0.0089, 0.0840 }, { 0.0090, 0.0950 }, { 0.0095, 0.0973 } }, fora = 0.0124, h = 0.0978, corpo = { { 0.0252, 0.0 }, { 0.0252, 0.0640 }, { 0.0125, 0.0830 }, { 0.0125, 0.0978 }, { -0.0125, 0.0978 }, { -0.0125, 0.0830 }, { -0.0252, 0.0640 }, { -0.0252, 0.0 } } },
    k7 = { min = 84.0, g = 0.0021, dentro = { { 0.0142, 0.0895 }, { 0.0143, 0.0980 }, { 0.0150, 0.1001 } }, fora = 0.0175, h = 0.1005, corpo = { { 0.0292, 0.0 }, { 0.0292, 0.0740 }, { 0.0180, 0.0870 }, { 0.0177, 0.1005 }, { -0.0177, 0.1005 }, { -0.0180, 0.0870 }, { -0.0292, 0.0740 }, { -0.0292, 0.0 } } },
    solvente = { g = 0.0021, min = 86.0, dentro = { { 0.0290, 0.1688 }, { 0.0360, 0.1688 } }, fora = 0.0397, h = 0.1688, corpo = { { 0.0527, 0.0 }, { 0.0527, 0.1658 }, { 0.0397, 0.1688 }, { -0.0060, 0.1910 }, { -0.0420, 0.1910 }, { -0.0527, 0.1658 }, { -0.0527, 0.0 } } },
    medidor = { min = 70.0, g = 0.0026, dentro = { { 0.0145, 0.1100 }, { 0.0147, 0.1270 }, { 0.0160, 0.1330 }, { 0.0178, 0.1360 }, { 0.0189, 0.1377 } }, fora = 0.0208, h = 0.1380, corpo = { { 0.0340, 0.0 }, { 0.0340, 0.0120 }, { 0.0167, 0.0160 }, { 0.0167, 0.1100 }, { 0.0230, 0.1150 }, { 0.0230, 0.1260 }, { 0.0208, 0.1380 }, { -0.0170, 0.1380 }, { -0.0230, 0.1260 }, { -0.0230, 0.1150 }, { -0.0167, 0.1100 }, { -0.0167, 0.0160 }, { -0.0340, 0.0120 }, { -0.0340, 0.0 } } },
    bequer = { g = 0.0046, dentro = { { 0.0488, 0.0820 }, { 0.0501, 0.1000 }, { 0.0505, 0.1070 }, { 0.0507, 0.1100 }, { 0.0515, 0.1117 } }, fora = 0.0553, h = 0.1120, corpo = { { 0.0455, 0.0 }, { 0.0510, 0.1000 }, { 0.0553, 0.1120 }, { -0.0480, 0.1120 }, { -0.0455, 0.0 } } },
}
--- De onde o fio se solta, a partir da origem do recipiente inclinado: frente, altura
function Liq.solta(B, rol, grosso)
    local c, s = cos(math.rad(rol)), sin(math.rad(rol))
    return max(B.fora * c + B.h * s, B.dentro[#B.dentro][1] * c + B.h * s) + grosso * 1.45, -B.fora * s + B.h * c + grosso * 0.3
end
--- Onde por a origem do recipiente (frente, altura) para o fio cair em x = 0 na altura z do alvo. alvo = { r = raio, h = topo, sobe = passa por cima em vez de esperar ao lado }.
--- Em pe ele espera ao lado do alvo, sem encostar, e chega conforme inclina. 3o retorno = quanto ainda falta chegar.
function Liq.pousar(B, rol, grosso, z, alvo, folga)
    local fx, fz = Liq.solta(B, rol, grosso)
    local ox, oz = -fx, z - fz
    local c, s, P = cos(math.rad(rol)), sin(math.rad(rol)), {}
    for i, q in ipairs(B.corpo) do P[i] = { ox + q[1] * c + q[2] * s, oz - q[1] * s + q[2] * c } end
    local baixo, chao = 9.0, alvo.sobe and alvo.h + folga or alvo.chao   -- nao entra na mesa
    for _, q in ipairs(P) do baixo = min(baixo, q[2]) end
    if chao and baixo < chao then
        oz = oz + chao - baixo
        for _, q in ipairs(P) do q[2] = q[2] + chao - baixo end
    end
    if alvo.sobe then return ox, oz, 0.0 end
    local topo, frente = alvo.h + folga * 0.5, -9.0   -- a parte do corpo abaixo do topo do alvo nao pode passar da beirada dele
    for i, a in ipairs(P) do
        local b = P[i % #P + 1]
        if a[2] <= topo then frente = max(frente, a[1]) end
        if (a[2] - topo) * (b[2] - topo) < 0 then frente = max(frente, a[1] + (b[1] - a[1]) * (topo - a[2]) / (b[2] - a[2])) end
    end
    local falta = max(0.0, frente + alvo.r + folga)
    return ox - falta, oz, falta
end
--- j = estado do fio (tabela vazia no comeco). M = eixos do recipiente e B = a boca dele (Liq.BOCAS); chao = z onde bate; vaz 0..1 = quanto sai agora;
--- grosso = raio na boca; o = { visc = 0..1 }. Escorre pela parede de dentro, passa por cima da beirada e so entao cai. Devolve true quando esta batendo la embaixo.
function Liq.jorro(j, M, B, chao, vaz, grosso, cor, op, dt, o)
    local visc = o and o.visc or 0.0
    local g = 9.8 * (1.0 - 0.45 * visc)
    local o0, U, V, W = M.o, M.u, M.v, M.w
    local fx, fy = V[2], -V[1]   -- para onde ele esta virado
    local rol = math.deg(math.atan(-U[3], W[3]))
    local sx, sz = Liq.solta(B, rol, grosso)
    local de = { o0[1] + fx * sx, o0[2] + fy * sx, o0[3] + sz }
    j.t = (j.t or 0.0) + dt
    j.vaz = (j.vaz or 0.0) + (vaz - (j.vaz or 0.0)) * min(1.0, dt * 14.0)
    if vaz > 0.01 then
        if not j.frente or j.cauda then j.frente, j.vf, j.cauda, j.sai = 0.0, 0.12, nil, 0.0 end
        j.sai = min(1.0, j.sai + dt / 0.10)   -- primeiro corre ate a beirada
        local queda = max(0.001, de[3] - chao)
        if j.sai >= 1.0 then if j.frente < queda then j.vf = j.vf + g * dt j.frente = min(queda, j.frente + j.vf * dt) else j.frente = queda end end
        j.de, j.cor, j.gota, j.seca = de, cor, nil, 0.0
    elseif j.frente then   -- fechou: o resto de dentro escorre e a ponta de cima cai atras
        j.seca = min(1.0, (j.seca or 0.0) + dt / 0.12)
        if j.seca >= 1.0 then
            if not j.cauda then j.cauda, j.vc, j.gota = 0.0, 0.05, { r = grosso * 0.55, t = 0.0 } end
            j.vc = j.vc + g * dt * (1.0 - 0.3 * visc)
            j.cauda = j.cauda + j.vc * dt
        end
    end
    local queda = j.de and max(0.001, j.de[3] - chao) or 1.0
    if j.frente then
        if j.cauda or (j.seca or 0.0) > 0 then j.frente = queda end
        local L = {}   -- { x, y, z, meia largura, alfa }
        local w0 = grosso * (0.35 + 0.65 * max(0.25, j.vaz))
        if (j.seca or 0.0) < 1.0 and vaz + j.vaz > 0.02 then   -- dentro do gargalo: deitado na parede, um raio para dentro dela
            local q, C = {}, {}
            for i, d in ipairs(B.dentro) do q[i] = d end
            q[#q + 1] = { B.fora - 0.0008, B.h }
            for i, d in ipairs(q) do
                local a, b = q[max(1, i - 1)], q[min(#q, i + 1)]
                local tx, tz = b[1] - a[1], b[2] - a[2]
                local n = max(1e-6, sqrt(tx * tx + tz * tz))
                local f = w0 * (i >= #q - 1 and 1.85 or 1.7)
                local x, z = d[1] - tz / n * f, d[2] + tx / n * f
                C[i] = { o0[1] + U[1] * x + W[1] * z, o0[2] + U[2] * x + W[2] * z, o0[3] + U[3] * x + W[3] * z }
            end
            C[#C + 1] = { de[1], de[2], de[3] }
            C[#C + 1] = { de[1], de[2], de[3] - grosso * 1.5 }
            for _ = 1, 2 do   -- arredonda a dobra
                local D = { C[1] }
                for i = 1, #C - 1 do
                    local a, b = C[i], C[i + 1]
                    for _, f in ipairs { 0.25, 0.75 } do if not (i == 1 and f == 0.25) and not (i == #C - 1 and f == 0.75) then D[#D + 1] = { a[1] + (b[1] - a[1]) * f, a[2] + (b[2] - a[2]) * f, a[3] + (b[3] - a[3]) * f } end end
                end
                D[#D + 1] = C[#C]
                C = D
            end
            local n = #C
            local ini, fim = 1 + math.floor((n - 1) * (j.seca or 0.0) + 0.5), 1 + math.floor((n - 1) * (j.sai or 1.0) + 0.5)
            if j.frente < grosso * 1.5 and j.sai >= 1.0 then fim = n end
            for i = ini, fim do local c = C[i] L[#L + 1] = { c[1], c[2], c[3], w0 * (i == fim and j.sai < 1.0 and 0.5 or 1.0), sobe((i - ini) / max(1, n - 1), -0.02, 0.30) } end
        end
        local dentro = #L
        local a, b, ini = max(j.cauda or 0.0, dentro > 0 and grosso * 1.5 or 0.0), j.frente, j.de
        if b > a + 0.0005 then
            local mx, my = Liq.cam[1] - ini[1], Liq.cam[2] - ini[2]
            local n = max(1e-6, sqrt(mx * mx + my * my))
            local dx, dy = -my / n, mx / n
            local NS = max(3, min(10, math.floor((b - a) / 0.009)))
            for i = dentro > 0 and 1 or 0, NS do
                local s = a + (b - a) * i / NS
                local v0 = 0.22
                local w = w0 * sqrt(v0 / sqrt(v0 * v0 + 2 * g * s)) * (1.0 + (0.10 + 0.22 * (1 - visc)) * min(1.0, s / 0.05) * sin(s * 330.0 - j.t * 55.0) * 0.6)
                if i == NS and b < queda then w = w * 1.5 elseif j.cauda and i == 0 then w = w * 0.3 elseif i == NS then w = w * (1.6 + visc) end
                local balanco = 0.0009 * sobe(s, 0.01, 0.07) * sin(j.t * 7.0 + s * 40.0) + visc * grosso * 0.9 * sobe(s, queda * 0.72, queda) * sin(j.t * 13.0)
                local sai = 0.008 * sqrt(max(0.0, 2 * s / g))
                L[#L + 1] = { ini[1] + fx * sai + dx * balanco, ini[2] + fy * sai + dy * balanco, ini[3] - s, w, 1.0 }
            end
        end
        local ant, comp, lx, ly, lz = nil, 0.0, nil, nil, nil
        local A = 255 * min(1.0, op + 0.10)
        for i, p in ipairs(L) do   -- a fita acompanha o caminho e fica sempre de frente para a camera
            local a1, b1 = L[max(1, i - 1)], L[min(#L, i + 1)]
            local tx, ty, tz = b1[1] - a1[1], b1[2] - a1[2], b1[3] - a1[3]
            local cx, cy, cz = Liq.cam[1] - p[1], Liq.cam[2] - p[2], Liq.cam[3] - p[3]
            local nx, ny, nz = ty * cz - tz * cy, tz * cx - tx * cz, tx * cy - ty * cx
            local n = sqrt(nx * nx + ny * ny + nz * nz)
            if n > 1e-9 then lx, ly, lz = nx / n, ny / n, nz / n end
            if i > 1 then local q = L[i - 1] comp = comp + sqrt((p[1] - q[1]) ^ 2 + (p[2] - q[2]) ^ 2 + (p[3] - q[3]) ^ 2) end
            if lx then
                local w, v = p[4], comp * 14.0 - j.t * 1.6
                local e = pt(p[1] + lx * w, p[2] + ly * w, p[3] + lz * w, j.cor[1], j.cor[2], j.cor[3], A * p[5], 0.0, v)
                local d = pt(p[1] - lx * w, p[2] - ly * w, p[3] - lz * w, j.cor[1], j.cor[2], j.cor[3], A * p[5], 1.0, v)
                if ant then quad('fio', e, d, ant[2], ant[1]) end
                ant = { e, d }
            end
        end
        if j.cauda and j.cauda >= queda then j.frente, j.cauda = nil, nil end
    end
    if j.gota then   -- a ultima gota: incha na beirada e cai
        local q = j.gota
        q.t = q.t + dt
        if q.t < 0.30 then Liq.gota(de[1], de[2], de[3], q.r * sobe(q.t, 0.0, 0.28), q.t / 0.30, cor, op) else Liq.pingo(j, { de[1], de[2], de[3] - q.r * 2 }, { 0.0, 0.0, -0.1 }, q.r, cor, chao) j.gota = nil end
    end
    return j.frente == queda and not j.cauda, de
end
--- pingo solto: cai e some no `chao`. dono = qualquer tabela; Liq.pingos cuida de todos os dela. bate = funcao chamada quando chega
function Liq.pingo(dono, pos, vel, r, cor, chao, bate)
    dono.pingos = dono.pingos or {}
    if #dono.pingos < 24 then table.insert(dono.pingos, { p = pos, v = vel, r = r, cor = cor, chao = chao, bate = bate, t = 0.0 }) end
end
function Liq.pingos(dono, dt, op)
    for i = #(dono.pingos or {}), 1, -1 do
        local q = dono.pingos[i]
        q.t = q.t + dt
        q.v[3] = q.v[3] - 9.8 * dt
        for k = 1, 3 do q.p[k] = q.p[k] + q.v[k] * dt end
        if q.p[3] <= q.chao and q.v[3] < 0 then table.remove(dono.pingos, i) if q.bate then q.bate(q) end
        else
            local e = 1.0 + 0.16 * sin(q.t * 70.0) * exp(-q.t * 7.0) + min(0.35, -q.v[3] * 0.10)
            placa('gota', q.p[1], q.p[2], q.p[3], q.r / sqrt(max(0.5, e)), q.r * e, q.cor[1], q.cor[2], q.cor[3], 255 * min(1.0, (op or 0.9) + 0.1))
        end
    end
end
--- respingo: n pingos saindo de um ponto
function Liq.respingo(dono, x, y, z, n, forca, cor, raio)
    for _ = 1, n do
        local a, f = math.random() * 6.28, forca * (0.5 + 0.5 * math.random())
        Liq.pingo(dono, { x, y, z + 0.001 }, { cos(a) * f * 0.35, sin(a) * f * 0.35, f }, raio * (0.5 + 0.6 * math.random()), cor, z - 0.001)
    end
end
--- gota pendurada: (x, y, z) = a ponta de onde ela sai; k 0..1 = de recem nascida a quase caindo (afina o pescoco)
function Liq.gota(x, y, z, r, k, cor, op)
    if r < 0.0002 then return end
    local mx, my = Liq.cam[1] - x, Liq.cam[2] - y
    local n = max(1e-6, sqrt(mx * mx + my * my))
    local dx, dy, ant = -my / n, mx / n, nil
    local alto, trem = r * (1.7 + 1.1 * k * k), 1.0 + 0.03 * sin(k * 60.0)
    for i = 0, 12 do
        local f = sin(i / 12 * pi / 2)   -- mais pontos embaixo, onde ela e redonda
        local bola = sqrt(max(0.0, 1.0 - ((f * alto - (alto - r)) / r) ^ 2))
        local meio = 1.0 - r / alto   -- altura do meio da barriga
        local pescoco = 0.50 - 0.30 * k * k * sobe(f, 0.0, meio * 0.4)
        local w = r * (f < meio and pescoco + (1.0 - pescoco) * sobe(f, meio * (0.10 + 0.45 * k), meio) or bola) * trem
        local L = pt(x - dx * w, y - dy * w, z - f * alto, cor[1], cor[2], cor[3], 255 * min(1.0, op + 0.12), 0.0, f)
        local R = pt(x + dx * w, y + dy * w, z - f * alto, cor[1], cor[2], cor[3], 255 * min(1.0, op + 0.12), 1.0, f)
        if ant then quad('fio', L, R, ant[2], ant[1]) end
        ant = { L, R }
    end
end

-- ------------------------------------------------------------------ poca na forma: escorre de onde o fio cai ate encostar nas bordas
function Liq.poca(x, y, cheia, cx, cy)   -- meia largura, meio fundo, altura cheia, onde o fio cai
    local e = { x = x, y = y, cheia = cheia, cx = cx or 0.0, cy = cy or 0.0, t = 0.0, a = {}, ondas = {} }
    for i = 0, 19 do e.a[#e.a + 1] = i / 20 * 2 * pi end
    for _, c in ipairs { { x, y }, { -x, y }, { -x, -y }, { x, -y } } do e.a[#e.a + 1] = math.atan(c[2] - e.cy, c[1] - e.cx) % (2 * pi) end   -- os cantos
    table.sort(e.a)
    e.w = {}
    for i, a in ipairs(e.a) do
        local ca, sa = cos(a), sin(a)
        e.w[i] = min(ca > 1e-6 and (x - e.cx) / ca or ca < -1e-6 and (-x - e.cx) / ca or 9.0, sa > 1e-6 and (y - e.cy) / sa or sa < -1e-6 and (-y - e.cy) / sa or 9.0)
    end
    return e
end
local PF = { 0.0, 0.10, 0.28, 0.62, 0.90, 1.0 }
--- k = 0..1 do volume; caindo = o fio esta batendo; frio = 0..1 (assentou: perde o brilho)
function Liq.pocaDesenhar(e, M, z0, k, cor, dt, caindo, frio, longe)
    if k < 0.004 then return end
    e.t, frio = e.t + dt, frio or 0.0
    e.bate = (e.bate or 0.0) + ((caindo and 1.0 or 0.0) - (e.bate or 0.0)) * min(1.0, dt * 8.0)
    local n, vol = #e.a, k * e.cheia * 4 * e.x * e.y
    local T = max(0.0058, k * e.cheia)
    local function raio(i, R) return R * (1.0 + 0.13 * ruido(e.a[i] * 1.6, 2.0) + 0.05 * ruido(e.a[i] * 4.0, e.t * 0.25)) end
    local a, b = 0.0, 0.9
    for _ = 1, 16 do   -- ate onde ja escorreu com este volume
        local R, s = (a + b) / 2, 0.0
        for i = 1, n do
            local j = i % n + 1
            local r1, r2 = min(raio(i, R), e.w[i]), min(raio(j, R), e.w[j])
            local livre = raio(i, R) < e.w[i] and 0.90 or 1.0
            s = s + 0.5 * r1 * r2 * sin((e.a[j] - e.a[i]) % (2 * pi)) * T * livre
        end
        if s < vol then a = R else b = R end
    end
    local R = (a + b) / 2
    local o, U, V, W = M.o, M.u, M.v, M.w
    local function p(x, y, z, r, g, bl, A, u, v) z = z + z0 return pt(o[1] + U[1] * x + V[1] * y + W[1] * z, o[2] + U[2] * x + V[2] * y + W[2] * z, o[3] + U[3] * x + V[3] * y + W[3] * z, r, g, bl, A, u, v) end
    local G, E = {}, {}
    for i = 1, n + 1 do
        local q = (i - 1) % n + 1
        local ang, quer = e.a[q], raio(q, R)
        local rr, toca = min(quer, e.w[q]), sobe(quer - e.w[q], -0.012, 0.010)
        G[i], E[i] = {}, {}
        for j, f in ipairs(PF) do
            local d = rr * f
            local x, y = e.cx + cos(ang) * d, e.cy + sin(ang) * d
            local perfil = sqrt(max(0.0, 1.0 - (max(0.0, f - 0.80) / 0.20) ^ 2))
            local h = T * (perfil + (1.0 - perfil) * toca)
            local anda = sin(d * 190.0 - e.t * 17.0) * exp(-d * 15.0)
            h = h + e.bate * (0.0042 * exp(-(d / 0.017) ^ 2) + 0.0008 * anda) + 0.0003 * ruido(x * 40 + e.t * 0.6, y * 40) * (1.0 - frio)
            local fino = 1.0 - h / T
            local r, g, bl = funda(cor, 0.95 + 0.22 * lim(h / e.cheia, 0.0, 1.0) - 0.30 * fino)
            local s = 1.0 + 0.10 * ruido(x * 22, y * 22 + 3) + e.bate * 0.10 * anda - 0.22 * sobe(f, 0.90, 0.99) * (1.0 - toca) + 0.10 * toca * sobe(f, 0.9, 1.0) - 0.06 * frio
            G[i][j] = p(x, y, h, r * s, g * s, bl * s, 250 - 80 * fino * (1.0 - toca), x * 6, y * 6)
            local wx, wy = o[1] + U[1] * x + V[1] * y, o[2] + U[2] * x + V[2] * y
            E[i][j] = frente(p(x, y, h, 255, 255, 255, (165 - 115 * frio) * perfil, lim(0.5 + (wx - o[1]) * 3.0 - (Liq.cam[1] - o[1]) * 0.45 + 0.02 * ruido(x * 35, y * 35 + e.t * 0.7) + anda * e.bate * 0.05, 0.0, 1.0),
                lim(0.42 + (wy - o[2]) * -3.0 + 0.02 * ruido(y * 35, x * 35 - e.t * 0.6), 0.0, 1.0)), 0.8)
        end
    end
    for _, c in ipairs(longe and { { 'corpo', G } } or { { 'corpo', G }, { 'topo', E } }) do
        local g = c[2]
        for i = 1, n do for j = 2, #PF do if j > 2 then tri(c[1], g[i][j - 1], g[i + 1][j - 1], g[i + 1][j]) end tri(c[1], g[i][j - 1], g[i + 1][j], g[i][j]) end end
    end
end
