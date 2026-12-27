-- d11_drogas (cliente): o motor de despejar e molhar do canteiro de cogumelos (spec docs/SPEC-DROGAS-COGUMELOS.md §24). So conta e desenha: nao sabe de
-- item nem de servidor. Terra que cai em graos, faz monte onde bate e escorre; agua que molha so onde o jato pega e se espalha; o jeito de cada peca na mao.
-- Tudo em metros, no lugar da bandeja: x = largura, y = para o fundo, z = acima do fundo dela. A previa (tools/drogas/solo_previa.lua) roda este mesmo
-- arquivo, trocando Solo.tri.
local Solo = { cam = { 0.0, -1.0, 1.0 }, luz = 1.0, n = 0, b = { 0.0, 0.0, 0.0, 1.0, 0.0 } }
Drogas.Solo = Solo
local TXD = 'd11_drogas_solo'
local sin, cos, sqrt, exp, abs, max, min, floor, rnd, pi = math.sin, math.cos, math.sqrt, math.exp, math.abs, math.max, math.min, math.floor, math.random, math.pi
local function lim(x, a, b) return x < a and a or x > b and b or x end
local function sobe(x, a, b) local t = lim((x - a) / (b - a), 0.0, 1.0) return t * t * (3.0 - 2.0 * t) end
local function ruido(x, y) return 0.5 * sin(x * 1.7 + sin(y * 2.3 + x * 0.6) * 1.3) + 0.3 * sin(x * 3.9 - y * 2.1 + 1.7) + 0.2 * sin(y * 5.3 + x * 1.1 + 4.0) end   -- -1..1
Solo.sobe = sobe

local NX, NY, HX, HY = 26, 10, 0.530, 0.200   -- a malha da terra: pontos e meia medida
local CHEIO = 0.072                            -- topo da terra pronta (C.Equip.cog_cant.terra)
local TOTAL = (NX + 1) * (NY + 1)
Solo.CHEIO = CHEIO
-- quanto a terra escurece com a umidade (0..100): passa pelo meio de cada tom dos modelos cant_terra_0..4 (medido nas texturas)
local ESC = { { 0, 0.0 }, { 40, 0.10 }, { 47, 0.25 }, { 65, 0.40 }, { 82, 0.54 }, { 95, 0.65 }, { 100, 0.67 } }
local TOM = { [0] = 0.0, 0.25, 0.40, 0.54, 0.65 }
local function escuro(u)
    for i = 2, #ESC do
        local a, b = ESC[i - 1], ESC[i]
        if u <= b[1] then return a[2] + (b[2] - a[2]) * max(0.0, (u - a[1]) / (b[1] - a[1])) end
    end
    return ESC[#ESC][2]
end

-- ------------------------------------------------------------------ desenho
local desenha = DrawTexturedPolyWithThreeColours or function(...) Citizen.InvokeNative(0x736D7AA1B750856B, ...) end
--- Uma vez por quadro, antes de desenhar. cam = de onde se olha, c = o fundo da bandeja (vector3), h = o giro dela. false = textura ainda chegando.
function Solo.quadro(cam, c, h)
    local a = math.rad(h or 0.0)
    Solo.b = { c.x, c.y, c.z, cos(a), sin(a) }
    Solo.cam = { cam.x, cam.y, cam.z }
    local t = GetGameTimer()
    if t >= (Solo.prox or 0) then
        Solo.prox = t + 1000
        local dia = lim(sin((GetClockHours() + GetClockMinutes() / 60.0 - 6.0) / 12.0 * pi) * 1.5, 0.0, 1.0)
        Solo.luz = GetInteriorFromEntity(PlayerPedId()) ~= 0 and 0.85 or 0.62 + 0.38 * dia   -- a cena tem luz propria: de noite nao fica preto
        Solo.tem = HasStreamedTextureDictLoaded(TXD)
        if not Solo.tem then RequestStreamedTextureDict(TXD, false) Solo.prox = t + 100 end
    end
    return Solo.tem
end
-- ponto = { x, y, z, r, g, b, a, u, v }, ja no mundo. O jogo so mostra o lado anti-horario: vira aqui para a camera.
function Solo.tri(tex, a, b, c)
    desenha(a[1], a[2], a[3], b[1], b[2], b[3], c[1], c[2], c[3],
        a[4], a[5], a[6], a[7], b[4], b[5], b[6], b[7], c[4], c[5], c[6], c[7], TXD, tex, a[8], a[9], 1.0, b[8], b[9], 1.0, c[8], c[9], 1.0)
end
-- Teto por quadro: o jogo guarda estes triangulos num espaco de tamanho fixo e NAO confere. Passou dele, escreve por cima da memoria e fecha
-- (GTA5_Enhanced.exe+1E67407, 2026-12-26, com ~1500). As cenas que rodaram em jogo pedem ate ~750. O que passar do teto nao aparece.
-- O teto e um so com os liquidos do lab (client/tris.lua).
local function tri(tex, a, b, c)
    if a[7] + b[7] + c[7] < 3 then return end
    if not Drogas.Tris.cabe() then return end
    local ux, uy, uz, vx, vy, vz = b[1] - a[1], b[2] - a[2], b[3] - a[3], c[1] - a[1], c[2] - a[2], c[3] - a[3]
    local m = Solo.cam
    Solo.n = Solo.n + 1
    if (uy * vz - uz * vy) * (m[1] - a[1]) + (uz * vx - ux * vz) * (m[2] - a[2]) + (ux * vy - uy * vx) * (m[3] - a[3]) > 0 then Solo.tri(tex, a, b, c) else Solo.tri(tex, a, c, b) end
end
local function cor8(x) return floor(lim(x * Solo.luz, 0.0, 255.0)) end
local function pt(x, y, z, r, g, b, a, u, v)
    local m = Solo.b
    return { m[1] + x * m[4] - y * m[5], m[2] + x * m[5] + y * m[4], m[3] + z, cor8(r), cor8(g), cor8(b), floor(lim(a, 0.0, 255.0)), u, v }
end
--- Um ponto da bandeja no mundo (x, y, z), e a volta.
function Solo.mundo(x, y, z) local m = Solo.b return m[1] + x * m[4] - y * m[5], m[2] + x * m[5] + y * m[4], m[3] + z end
function Solo.aqui(wx, wy) local m = Solo.b local x, y = wx - m[1], wy - m[2] return x * m[4] + y * m[5], y * m[4] - x * m[5] end
-- plaquinha virada para a camera, girada `g` e esticada na direcao em que anda (gotas)
local function placa(tex, x, y, z, rx, ry, g, r, gg, b, a)
    local m, c = Solo.b, Solo.cam
    local wx, wy = c[1] - m[1], c[2] - m[2]
    local fx, fy, fz = wx * m[4] + wy * m[5] - x, wy * m[4] - wx * m[5] - y, c[3] - m[3] - z
    local n = sqrt(fx * fx + fy * fy + fz * fz)
    fx, fy, fz = fx / n, fy / n, fz / n
    local h = max(1e-6, sqrt(fx * fx + fy * fy))
    local dx, dy = -fy / h, fx / h
    local ux, uy, uz = -fz * dy, fz * dx, fx * dy - fy * dx
    if uz < 0 then ux, uy, uz = -ux, -uy, -uz end
    local cg, sg = cos(g), sin(g)
    local ax, ay, az = (dx * cg + ux * sg) * rx, (dy * cg + uy * sg) * rx, uz * sg * rx
    local bx, by, bz = (ux * cg - dx * sg) * ry, (uy * cg - dy * sg) * ry, uz * cg * ry
    local p1, p2 = pt(x - ax - bx, y - ay - by, z - az - bz, r, gg, b, a, 0, 1), pt(x + ax - bx, y + ay - by, z + az - bz, r, gg, b, a, 1, 1)
    local p3, p4 = pt(x + ax + bx, y + ay + by, z + az + bz, r, gg, b, a, 1, 0), pt(x - ax + bx, y - ay + by, z - az + bz, r, gg, b, a, 0, 0)
    tri(tex, p1, p2, p3) tri(tex, p1, p3, p4)
end

-- ------------------------------------------------------------------ a terra e a agua de um canteiro
local function onde(i, j) return -HX + 2 * HX * i / NX, -HY + 2 * HY * j / NY end
local function indice(i, j) return j * (NX + 1) + i + 1 end
--- vazio = bandeja sem terra (vai encher); senao u = umidade de agora (0..100). tom = o tom do modelo que esta por baixo.
function Solo.novo(vazio, u, tom)
    local e = { h = {}, w = {}, v = {}, g = {}, vazio = vazio == true, tom = tom or 0, alfa = 1.0, u = u or 0.0 }
    for k = 1, TOTAL do e.h[k] = vazio and 0.0 or CHEIO e.w[k] = e.u e.v[k] = e.u end
    return e
end
local function amostra(t, x, y)
    local fi, fj = lim((x + HX) / (2 * HX) * NX, 0.0, NX - 0.001), lim((y + HY) / (2 * HY) * NY, 0.0, NY - 0.001)
    local i, j = floor(fi), floor(fj)
    local a, b, k = fi - i, fj - j, indice(i, j)
    return (t[k] * (1 - a) + t[k + 1] * a) * (1 - b) + (t[k + NX + 1] * (1 - a) + t[k + NX + 2] * a) * b
end
function Solo.altura(e, x, y) return e.piso and e.piso(x, y) or amostra(e.h, x, y) end
function Solo.umidade(e, x, y) return amostra(e.w, x, y) end
local function media(t) local s = 0.0 for k = 1, TOTAL do s = s + t[k] end return s / TOTAL end
function Solo.media(e) return media(e.w), media(e.h) end
-- reparte `q` (soma dos pontos) em volta de (x, y): nada se perde, nem na beira
local function poe(t, x, y, q, raio)
    x, y = lim(x, -HX, HX), lim(y, -HY, HY)
    local i0, j0 = floor((x + HX) / (2 * HX) * NX + 0.5), floor((y + HY) / (2 * HY) * NY + 0.5)
    local ks, ps, s = {}, {}, 0.0
    for j = max(0, j0 - 2), min(NY, j0 + 2) do
        for i = max(0, i0 - 2), min(NX, i0 + 2) do
            local px, py = onde(i, j)
            local p = exp(-((px - x) ^ 2 + (py - y) ^ 2) / (2 * raio * raio))
            ks[#ks + 1], ps[#ps + 1], s = indice(i, j), p, s + p
        end
    end
    for n = 1, #ks do t[ks[n]] = t[ks[n]] + q * ps[n] / s end
end
-- o monte escorrega onde fica ingreme demais; `solta` = deixa correr mais (acomodando no fim)
local PX, PY = 2 * HX / NX, 2 * HY / NY
local function escorre(h, solta)
    local sx, sy = PX * (solta and 0.05 or 0.50), PY * (solta and 0.05 or 0.50)
    for j = 0, NY do
        for i = 0, NX do
            local k = indice(i, j)
            if i < NX then local d = h[k] - h[k + 1] if abs(d) > sx then local q = (abs(d) - sx) * 0.24 * (d > 0 and 1 or -1) h[k], h[k + 1] = h[k] - q, h[k + 1] + q end end
            if j < NY then local d = h[k] - h[k + NX + 1] if abs(d) > sy then local q = (abs(d) - sy) * 0.24 * (d > 0 and 1 or -1) h[k], h[k + NX + 1] = h[k] - q, h[k + NX + 1] + q end end
        end
    end
end
-- a agua caminha devagar de ponto em ponto; a soma nao muda
local function espalha(w, f)
    for j = 0, NY do
        for i = 0, NX do
            local k = indice(i, j)
            if i < NX then local q = (w[k] - w[k + 1]) * f w[k], w[k + 1] = w[k] - q, w[k + 1] + q end
            if j < NY then local q = (w[k] - w[k + NX + 1]) * f w[k], w[k + NX + 1] = w[k] - q, w[k + NX + 1] + q end
        end
    end
end

-- ------------------------------------------------------------------ graos, po, gotas e nevoa
local MAX = 190
local function solta(e, p) if #e.g < MAX then e.g[#e.g + 1] = p return true end end
function Solo.poeira(e, x, y, z, n, forca, cor)
    local f = e.fina or 1.0   -- po fino: nevoa pequena e rala
    for _ = 1, n do
        solta(e, { t = 'nevoa', x = x + (rnd() - 0.5) * 0.06 * f, y = y + (rnd() - 0.5) * 0.06 * f, z = z + 0.008 * f, vx = (rnd() - 0.5) * 0.30 * forca * f, vy = (rnd() - 0.5) * 0.30 * forca * f, vz = 0.10 * rnd() * forca * f,
            r = 0.014 * f, cresce = 0.10 * f, vive = 0.5 + 0.5 * rnd(), i = 0.0, a = 46, cor = cor or { 132, 112, 90 }, g = rnd() * 6.3 })
    end
end
local function graos(e, dt)
    local vivos = {}
    for _, p in ipairs(e.g) do
        p.i = p.i + dt
        local fica = true
        if p.t == 'nevoa' then
            local d = exp(-3.2 * dt)
            p.vx, p.vy, p.vz = p.vx * d, p.vy * d, p.vz * d
            p.r = p.r + p.cresce * dt * (1.0 - 0.6 * p.i / p.vive)
            fica = p.i < p.vive
        else
            p.vz = p.vz - 9.8 * dt
            if p.t == 'gota' then local d = exp(-1.4 * dt) p.vx, p.vy = p.vx * d, p.vy * d end
        end
        p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
        if p.gira then p.g = p.g + p.gira * dt end
        if p.t ~= 'nevoa' then
            if e.dentro and p.z < e.dentro[3] then local d = e.dentro local mx, my = d[4] or 0.0, d[5] or 0.0 p.x, p.y = lim(p.x, mx - d[1], mx + d[1]), lim(p.y, my - d[2], my + d[2]) end   -- bateu na parede: desce por ela
            local z = Solo.altura(e, p.x, p.y)
            if p.z <= z then
                fica = false
                if p.t == 'gota' then
                    if p.m then poe(e.w, p.x, p.y, p.m, 0.030) end
                    if rnd() < 0.5 then solta(e, { t = 'brilho', x = p.x, y = p.y, z = z + 0.010, vx = 0.0, vy = 0.0, vz = 9.8 * dt, r = 0.0028 + 0.0025 * rnd(), i = 0.0, g = 0.0 }) end
                elseif p.t == 'grao' then
                    if p.m then
                        if e.piso then e.caiu = (e.caiu or 0.0) + p.m else poe(e.h, p.x, p.y, p.m, 0.034) end
                        p.m = nil
                    end
                    if not p.quicou and rnd() < 0.40 and abs(p.vz) > 0.5 then   -- quica e rola um pouco para fora do monte
                        p.quicou, fica = true, true
                        p.z, p.vz, p.vx, p.vy = z + 0.002, abs(p.vz) * (0.10 + 0.16 * rnd()), p.vx * 0.4 + (rnd() - 0.5) * 0.5, p.vy * 0.4 + (rnd() - 0.5) * 0.5
                    elseif rnd() < (e.chancePo or 0.05) then Solo.poeira(e, p.x, p.y, z, 1, 1.0, e.corPo) end
                end
            end
        end
        if p.t == 'brilho' then p.z, p.vz, fica = Solo.altura(e, p.x, p.y) + 0.010, 9.8 * dt, p.i < 0.45 end
        if fica then vivos[#vivos + 1] = p end
    end
    e.g = vivos
end
--- Um quadro da conta. servU = a umidade que o servidor garante no minimo (tom que ele publicou), ou nil.
function Solo.passo(e, dt, servU)
    dt = min(dt, 0.05)
    graos(e, dt)
    if e.piso then return end
    if e.vazio then
        if #e.g > 0 or e.nivelando then for _ = 1, e.nivelando and 3 or 4 do escorre(e.h, e.nivelando) end end
        if e.nivelando then   -- acabou o saco: a terra assenta reta
            e.nivelando = e.nivelando + dt
            local k = min(1.0, dt * 5.5)
            for n = 1, TOTAL do e.h[n] = e.h[n] + (CHEIO - e.h[n]) * k end
        end
        return
    end
    if servU then local m = media(e.w) if m < servU then local q = (servU - m) * min(1.0, dt * 1.6) for n = 1, TOTAL do e.w[n] = e.w[n] + q end end end
    espalha(e.w, min(0.12, dt * 0.85))
    local k = 1.0 - exp(-dt * 4.5)   -- a terra demora a mostrar a agua que bebeu
    for n = 1, TOTAL do e.v[n] = e.v[n] + (e.w[n] - e.v[n]) * k end
end

-- triangulo cortado na beira do monte (campo 10 = 0): o pe do monte fica nitido, sem esfumar
local function corta(a, b)
    local k, p = a[10] / (a[10] - b[10]), {}
    for i = 1, 9 do p[i] = a[i] + (b[i] - a[i]) * k end
    for i = 4, 7 do p[i] = floor(p[i]) end
    return p
end
local function ate(a, b, c)
    local na, nb, nc = a[10] > 0, b[10] > 0, c[10] > 0
    if na and nb and nc then return tri('terra', a, b, c) end
    if not (na or nb or nc) then return end
    if nb and not na then a, b, c, na, nb, nc = b, c, a, nb, nc, na elseif nc and not na then a, b, c, na, nb, nc = c, a, b, nc, na, nb end
    if na and nc and not nb then a, b, c, nb, nc = c, a, b, true, false end   -- agora: so `a`, ou `a` e `b`, dentro
    if nb then local p, q = corta(b, c), corta(a, c) tri('terra', a, b, p) tri('terra', a, p, q) else tri('terra', a, corta(a, b), corta(a, c)) end
end
local function chao(e)   -- a terra que esta caindo, com o monte
    local v, h, A = {}, e.h, 255 * e.alfa
    for j = 0, NY do
        for i = 0, NX do
            local k = indice(i, j)
            local x, y = onde(i, j)
            local z = h[k]
            local dx = (h[i < NX and k + 1 or k] - h[i > 0 and k - 1 or k]) / PX
            local dy = (h[j < NY and k + NX + 1 or k] - h[j > 0 and k - NX - 1 or k]) / PY
            local n = 1.0 / sqrt(1.0 + dx * dx + dy * dy)
            local s = 255 * lim(0.34 + 0.64 * n + 0.20 * dx * n + 0.14 * dy * n + 0.05 * ruido(x * 40, y * 40), 0.25, 1.0)
            v[k] = pt(x, y, z + (0.0045 * ruido(x * 31 + 3, y * 29) + 0.002 * ruido(x * 90, y * 80)) * min(1.0, z / 0.02) + 0.001, s, s, s, A, x / 0.25 + 0.5, 1.0 - (y / 0.25 + 0.5))
            v[k][10] = z - 0.0040 - 0.0028 * ruido(x * 17, y * 19)   -- ate onde o monte chega: acima de zero tem terra
        end
    end
    local m = Solo.b
    local cy = (Solo.cam[2] - m[2]) * m[4] - (Solo.cam[1] - m[1]) * m[5]
    local cx = (Solo.cam[1] - m[1]) * m[4] + (Solo.cam[2] - m[2]) * m[5]
    local j0, j1, dj = NY - 1, 0, -1
    if cy > 0 then j0, j1, dj = 0, NY - 1, 1 end   -- do fundo para a frente: um monte tampa o outro
    local i0, i1, di = 0, NX - 1, 1
    if cx < 0 then i0, i1, di = NX - 1, 0, -1 end
    for j = j0, j1, dj do
        for i = i0, i1, di do
            local a, b, c, d = v[indice(i, j)], v[indice(i + 1, j)], v[indice(i + 1, j + 1)], v[indice(i, j + 1)]
            if abs(a[10] - c[10]) < abs(b[10] - d[10]) then ate(a, b, c) ate(a, c, d) else ate(a, b, d) ate(b, c, d) end   -- a diagonal segue o monte
        end
    end
end
local function molhado(e)   -- o que ficou mais escuro que o tom do modelo, ponto a ponto
    local v, base = {}, 1.0 - (TOM[e.tom] or 0.0)
    local algum = false
    for j = 0, NY do
        for i = 0, NX do
            local k = indice(i, j)
            local x, y = onde(i, j)
            local u = e.v[k]
            u = u + 0.22 * min(u, 100 - u) * ruido(x * 26 + 5, y * 30)   -- a mancha nao tem beirada redonda
            local a = lim(1.0 - (1.0 - escuro(lim(u, 0.0, 100.0))) / base, 0.0, 0.9) * 255 * e.alfa
            if a > 2 then algum = true end
            v[k] = pt(x, y, CHEIO + 0.009, 7, 5, 3, a, x / 0.30, y / 0.30)
        end
    end
    if not algum then return end
    for j = 0, NY - 1 do
        for i = 0, NX - 1 do
            local a, b, c, d = v[indice(i, j)], v[indice(i + 1, j)], v[indice(i + 1, j + 1)], v[indice(i, j + 1)]
            if abs(a[7] - c[7]) < abs(b[7] - d[7]) then tri('mancha', a, b, c) tri('mancha', a, c, d) else tri('mancha', a, b, d) tri('mancha', b, c, d) end   -- a diagonal segue a mancha
        end
    end
end
function Solo.desenhar(e)
    if not e.piso then if e.vazio then chao(e) else molhado(e) end end
    if e.covas and not e.vazio then for _, c in ipairs(e.covas) do Solo.cova(c.x, c.y, c.r, c.s, e.alfa) end end
    for _, p in ipairs(e.g) do
        if p.t == 'grao' then local c = p.cor placa('grao', p.x, p.y, p.z, p.r, p.r * p.f, p.g, c[1], c[2], c[3], 255)
        elseif p.t == 'nevoa' then local c = p.cor placa('nevoa', p.x, p.y, p.z, p.r, p.r, p.g, c[1], c[2], c[3], p.a * sobe(p.i, -0.03, 0.04) * (1.0 - p.i / p.vive))
        elseif p.t == 'gota' then placa('gota', p.x, p.y, p.z, p.r, p.r * 2.2, 0.0, 214, 232, 244, 170)
        else placa('gota', p.x, p.y, p.z, p.r, p.r * 0.7, 0.0, 236, 244, 250, 190 * (1.0 - p.i / 0.45)) end
    end
end

-- ------------------------------------------------------------------ o jeito de cada peca na mao
-- s = o estado da peca: { x, y, z } onde ela esta (o meio, como o modelo), a = quanto tombou (graus, para o +x), va = a pressa dela.
local function mola(s, quer, forca, freio, dt)
    for _ = 1, 2 do
        local q = dt / 2
        s.va = s.va + ((quer - s.a) * forca - s.va * freio) * q
        s.a = s.a + s.va * q
    end
end
local function anda(s, x, y, z, dt, pressa)   -- vai para la, macio, e balanca com o proprio peso
    local k = 1.0 - exp(-dt * (pressa or 11.0))
    local ox, oy = s.x, s.y
    s.x, s.y, s.z = s.x + (x - s.x) * k, s.y + (y - s.y) * k, s.z + (z - s.z) * k
    local kv = 1.0 - exp(-dt * 7.0)
    s.vx = (s.vx or 0.0) + ((s.x - ox) / dt - (s.vx or 0.0)) * kv
    s.vy = (s.vy or 0.0) + ((s.y - oy) / dt - (s.vy or 0.0)) * kv
end
local function gira(a, px, pz) local r = math.rad(a) return px * cos(r) + pz * sin(r), -px * sin(r) + pz * cos(r) end
-- cada saco: boca = a borda por onde sai (x, z a partir da origem do modelo), larg = meia largura do jorro, alto = altura da boca sobre o fundo, ate = o tombo
-- do comeco ao fim (graus), tempo = s para esvaziar (sugestao: conferir em jogo). sai = m/s na boca. inteiro = sai o bloco (Solo.bloco), nao graos.
Solo.SACO = {
    terra = { boca = { 0.110, 0.318 }, larg = 0.075, alto = 0.25, ate = { 100.0, 140.0 }, tempo = 4.0, sai = 0.42, graos = 1700, grao = { 0.0032, 0.0135 }, cor = { { 150, 130, 112 }, { 122, 106, 92 }, { 96, 82, 70 }, { 176, 160, 142 } } },
    subst = { boca = { 0.0, 0.252 }, larg = 0.07, alto = 0.27, ate = { 112.0, 118.0 }, tempo = 1.0, sai = 0.42, inteiro = true },
    esporo = { boca = { 0.020, 0.0425 }, larg = 0.010, alto = 0.385, ate = { 104.0, 136.0 }, tempo = 2.6, sai = 0.10, graos = 1000, grao = { 0.0016, 0.0036 }, queda = 0.20 },   -- cor = a da variedade
}
local function cairEm(a, G)   -- onde bate o que sai da boca: a boca (dx, dz) a partir do pe do saco, e o quanto ainda anda caindo
    local bx, bz = gira(a, G.boca[1], G.boca[2])
    local vx, vz = G.sai * sin(math.rad(a)), G.sai * cos(math.rad(a))
    local alto = G.alto - (G.queda or 0.04)
    local t = (vz + sqrt(vz * vz + 19.6 * alto)) / 9.8
    return bx, bz, bx + vx * t
end
--- Saco que se despeja. alvo = { x, y, z } onde a mao esta; sobre = em cima da bandeja; aperta = segurando. G = { boca = { x, z } da borda por onde sai,
--- larg = meia largura do jorro, alto = altura da boca sobre o fundo, tempo = s para esvaziar }. s.caiu = 0..1 ja saiu. Devolve o tombo dos lados (graus).
function Solo.saco(e, s, alvo, sobre, aperta, dt, G)
    dt = max(0.001, min(dt, 0.05))
    s.a, s.va, s.caiu = s.a or 0.0, s.va or 0.0, s.caiu or 0.0
    s.fase = (s.fase or 0.0) + dt
    local vira = sobre and aperta and s.caiu < 1.0
    local quer = vira and G.ate[1] + (G.ate[2] - G.ate[1]) * sobe(s.caiu, 0.1, 1.0) or 0.0
    mola(s, quer, vira and 26.0 or 34.0, vira and 8.5 or 10.5, dt)
    s.a = max(-4.0, s.a)
    -- virando, ele sobe e recua: o que cai bate onde a mao aponta
    local k = sobe(s.a, 5.0, 80.0)
    local _, bz, bate = cairEm(s.a, G)
    anda(s, alvo[1] - bate * k, alvo[2], alvo[3] + (G.alto - bz - alvo[3]) * k, dt, 10.0)
    local vazao = s.caiu < 1.0 and sobe(s.a, G.ate[1] - 26.0, G.ate[1] - 3.0) or 0.0
    s.vazao = vazao
    if vazao > 0.0 and e and not G.inteiro then
        local q = min(1.0 - s.caiu, vazao * dt / G.tempo * (0.75 + 0.5 * abs(sin(s.fase * 7.0))))   -- sai aos trancos
        s.caiu = s.caiu + q
        s.resto = (s.resto or 0.0) + q * (G.graos or 620)
        s.devo = (s.devo or 0.0) + q * (e.piso and 1.0 or TOTAL * CHEIO)
        local n = floor(s.resto)
        s.resto = s.resto - n
        local bx, bz2 = gira(s.a, G.boca[1], G.boca[2])
        local r = math.rad(s.a)
        for i = 1, n do
            local v = G.sai * (0.7 + 0.6 * rnd())
            local cor = G.cor[rnd(#G.cor)]
            local c = 0.75 + 0.35 * rnd()
            local fim = i == n
            if solta(e, { t = 'grao', x = s.x + bx - 0.012 * rnd() * sin(r), y = s.y + (rnd() + rnd() - 1.0) * G.larg, z = s.z + bz2 - 0.012 * rnd() * cos(r), vx = v * sin(r) + (rnd() - 0.5) * 0.24 * G.sai, vy = (rnd() - 0.5) * 0.33 * G.sai,
                vz = v * cos(r), r = G.grao[1] + (G.grao[2] - G.grao[1]) * rnd() ^ 2, f = 0.7 + 0.3 * rnd(), g = rnd() * 6.3, gira = (rnd() - 0.5) * 16.0, i = 0.0, cor = { cor[1] * c, cor[2] * c, cor[3] * c }, m = fim and s.devo or nil }) and fim then s.devo = 0.0 end
        end
        if s.caiu >= 0.9999 then s.caiu = 1.0 if (s.devo or 0) > 0 then if e.piso then e.caiu = (e.caiu or 0.0) + s.devo else poe(e.h, s.x + bate, s.y, s.devo, 0.034) end s.devo = 0.0 end end
    end
    local treme = vazao * (0.8 + 2.2 * sobe(s.caiu, 0.55, 0.95))   -- no fim sacode mais, para soltar o resto
    return lim((s.vy or 0.0) * -13.0, -12.0, 12.0) + treme * 0.6 * sin(s.fase * 23.0), s.a + lim((s.vx or 0.0) * 11.0, -10.0, 10.0) * (1.0 - k) + treme * sin(s.fase * 31.0)
end

--- Saco vazio: ainda virado, a mao o tira de cima e ele some. Devolve 0..1 do quanto ainda se ve (0 = pode apagar). O modelo vem cheio: em pe ele pareceria cheio de novo.
function Solo.tira(s, dt)
    s.sai = (s.sai or 0.0) + dt
    s.a = min(150.0, s.a + 30.0 * dt)
    s.x, s.z = s.x - 0.55 * dt * sobe(s.sai, 0.0, 0.4), s.z + 0.45 * dt * sobe(s.sai, 0.0, 0.4)
    return 1.0 - sobe(s.sai, 0.05, 0.50)
end

--- O bloco do saco fecundado: escorrega para fora da boca, cai e assenta no meio da terra. b.t0 = comecou. Devolve { x, y, z, rol, sx, sz } do MEIO do bloco e se acabou.
local MEIO_B = 0.021   -- meia altura do bloco pronto acima da terra (cog_substrato: 4,6 cm, 6 mm enterrado)
function Solo.bloco(e, b, s, G, dt)
    b.t = (b.t or 0.0) + dt
    if b.fim then return b.p, true end
    if not b.solto then
        b.s, b.vs = b.s or 0.09, min(0.9, (b.vs or 0.0) + 1.9 * dt)
        b.s = b.s + b.vs * dt
        local dx, dz = gira(s.a, 0.0, b.s)
        b.p = { s.x + dx, s.y, s.z + dz, s.a - 90.0, 0.60, 1.55 }
        if rnd() < dt * 40 then local r = math.rad(s.a) solta(e, { t = 'grao', x = b.p[1] + 0.05 * sin(r), y = b.p[2] + (rnd() - 0.5) * 0.14, z = b.p[3], vx = 0.2 * rnd(), vy = 0.0, vz = -0.1, r = 0.003 + 0.004 * rnd(), f = 0.8, g = rnd() * 6, gira = 5.0, i = 0.0, cor = { 176, 146, 96 } }) end
        if b.s > G.boca[2] + 0.085 then
            local r = math.rad(s.a)
            b.solto, b.vx, b.vz = true, b.vs * sin(r), b.vs * cos(r)
        end
        return b.p, false
    end
    local p, chaoZ = b.p, CHEIO + MEIO_B
    if not b.bateu then
        b.vz = b.vz - 9.8 * dt
        local falta = max(0.02, p[3] - chaoZ)
        local t = max(0.02, (b.vz + sqrt(b.vz * b.vz + 19.6 * falta)) / 9.8)
        local k = min(1.0, dt / t)
        p[1], p[2], p[4] = p[1] - p[1] * k, p[2] - p[2] * k, p[4] - p[4] * k
        p[3] = p[3] + b.vz * dt
        if p[3] <= chaoZ + 0.010 then
            b.bateu, p[1], p[2], p[4] = 0.0, 0.0, 0.0, 0.0
            Solo.poeira(e, -0.09, 0.0, CHEIO, 4, 2.0, { 150, 132, 106 }) Solo.poeira(e, 0.09, 0.0, CHEIO, 4, 2.0, { 150, 132, 106 })
            for _ = 1, 26 do
                local a = rnd() * 6.283
                solta(e, { t = 'grao', x = 0.12 * cos(a), y = 0.08 * sin(a), z = CHEIO + 0.03, vx = 0.5 * cos(a) * rnd(), vy = 0.5 * sin(a) * rnd(), vz = 0.3 + 0.5 * rnd(), r = 0.0025 + 0.004 * rnd(), f = 0.8, g = a, gira = 9.0, i = 0.0,
                    cor = rnd() < 0.5 and { 176, 146, 96 } or { 104, 90, 76 } })
            end
        end
        return p, false
    end
    b.bateu = b.bateu + dt   -- amassa, abre para os lados e para
    local q = b.bateu
    p[5] = 1.0 - 0.40 * exp(-q * 11.0) * cos(q * 15.0)
    p[6] = 1.0 + 0.55 * exp(-q * 11.0) * cos(q * 19.0)
    p[3] = CHEIO - 0.004 + (MEIO_B + 0.004) * p[6]
    if q > 0.55 then p[3], p[5], p[6], b.fim = chaoZ, 1.0, 1.0, true end
    return p, b.fim == true
end

--- Borrifador (bkr_prop_weed_spray_01a: o bico fica no +x, do lado do gatilho; medido no modelo). Cai de bico para baixo e o jato bate onde a mao aponta.
--- pode = ha o que molhar ali. O corpo da garrafa fica sempre do lado do
--- meio da bandeja. Devolve os giros dos dois lados, se saiu uma borrifada agora (uma a cada `cada` s segurando) e para que lado ela esta virada (graus).
local BICO, MIRA, ALTO_B, JATO = { 0.0750, 0.1740 }, 58.0, 0.23, 0.28   -- JATO = s que cada borrifada dura
function Solo.borrifador(e, s, alvo, sobre, aperta, dt, cada, pode, agua)
    dt = max(0.001, min(dt, 0.05))
    s.a, s.va = s.a or 0.0, s.va or 0.0
    s.coice = (s.coice or 0.0) * exp(-dt * 9.0)
    mola(s, sobre and MIRA or 0.0, 60.0, 13.0, dt)
    local k = sobe(s.a, 5.0, 50.0)
    if alvo[1] > 0.09 then s.lado = 0.0 elseif alvo[1] < -0.09 then s.lado = 180.0 end
    s.lado = s.lado or 0.0
    s.yaw = s.yaw or s.lado
    s.yaw = s.yaw + (s.lado - s.yaw) * (1.0 - exp(-dt * 8.0))
    local cy, sy = cos(math.rad(s.yaw)), sin(math.rad(s.yaw))
    local bx, bz = gira(s.a, BICO[1], BICO[2])
    local dx, dz = gira(s.a, 1.0, 0.0)
    local t = dz < -0.2 and ALTO_B / -dz or 0.0
    anda(s, alvo[1] - (bx + dx * t) * k * cy, alvo[2] - (bx + dx * t) * k * sy, alvo[3] + (CHEIO + ALTO_B - bz - alvo[3]) * k, dt, 13.0)
    local saiu = false
    s.t = min(cada, (s.t or cada) + dt)
    if sobre and aperta and pode and s.a > MIRA - 12.0 and s.t >= cada then s.t, s.jato, s.coice, saiu = 0.0, 0.0, 1.0, true end
    if s.jato then
        local n0 = floor(s.jato / JATO * 44)
        s.jato = s.jato + dt
        local n1 = min(44, floor(s.jato / JATO * 44))
        local wx, wy, wz = s.x + bx * cy, s.y + bx * sy, s.z + bz
        for i = n0 + 1, n1 do   -- um leque de gotas finas...
            local ang, abre, v = rnd() * 6.283, sqrt(rnd()) * 0.42, 1.5 + 0.7 * rnd()
            local lx, ly = cos(ang) * abre, sin(ang) * abre
            -- de lado (y) e no plano do bico
            local h = (dx - dz * lx) * v
            local p = { t = 'gota', x = wx, y = wy, z = wz, vx = h * cy - ly * v * sy, vy = h * sy + ly * v * cy, vz = (dz + dx * lx) * v, r = 0.0016 + 0.0018 * rnd(), i = 0.0, g = 0.0, m = agua * TOTAL / 44 }
            if not solta(e, p) then poe(e.w, alvo[1] + lx * 0.2, alvo[2] + ly * 0.2, p.m, 0.030) end
            if i % 2 == 0 then   -- ... dentro de uma nevoa
                solta(e, { t = 'nevoa', x = wx, y = wy, z = wz + dz * 0.01, vx = h * 0.62 * cy - ly * 0.5 * v * sy, vy = h * 0.62 * sy + ly * 0.5 * v * cy, vz = (dz + dx * lx * 0.8) * 0.62 * v, r = 0.007, cresce = 0.15, vive = 0.34 + 0.32 * rnd(), i = 0.0, a = 92, cor = { 226, 238, 246 }, g = rnd() * 6.3 })
            end
        end
        if s.jato >= JATO then s.jato = nil end
    end
    local vx, vy = (s.vx or 0.0) * cy + (s.vy or 0.0) * sy, (s.vy or 0.0) * cy - (s.vx or 0.0) * sy
    return lim(vy * -10.0, -10.0, 10.0), s.a - 7.0 * s.coice + lim(vx * 9.0, -10.0, 10.0) * (1.0 - k), saiu, s.yaw
end
--- Ali ja esta encharcado perto do resto: borrifar de novo no mesmo lugar nao adianta, tem de levar para a parte clara.
function Solo.farto(e, x, y) return amostra(e.w, x, y) > max(45.0, media(e.w) + 26.0) end

--- Torroes que se soltam da raiz.
function Solo.torrao(e, x, y, z, n, forca)
    for _ = 1, n do
        local s = 0.7 + 0.5 * rnd()
        solta(e, { t = 'grao', x = x + (rnd() - 0.5) * 0.05, y = y + (rnd() - 0.5) * 0.05, z = z + 0.006 + 0.012 * rnd(), vx = (rnd() - 0.5) * 0.7 * forca, vy = (rnd() - 0.5) * 0.7 * forca, vz = (0.25 + 0.75 * rnd()) * forca,
            r = 0.0022 + 0.0050 * rnd() ^ 2, f = 0.8, i = 0.0, g = rnd() * 6.3, gira = (rnd() - 0.5) * 16.0, cor = { 116 * s, 92 * s, 70 * s } })
    end
end

--- Um cogumelo na mao. p = { x, y, z } onde ele nasce. q = { x, y, z } onde a mao puxa (nil = largou). Preso, ele resiste: deita para o lado da mao,
--- estica, treme, e a raiz estala duas vezes; com forca bastante solta de uma vez, e dali em diante pende da mao. p.lx, p.ly = quanto esta deitado
--- (radianos), p.sx, p.sz = esticado, p.px, p.py, p.pz = o pe dele. Devolve 'estalo' | 'saiu' | 'voltou' (largou antes: assentou) | 'guardou' (foi para a bolsa).
local FORCA, PEGA = 0.115, 0.075   -- m de mao ate soltar; altura em que a mao segura
function Solo.arranca(e, p, q, dt)
    dt = max(0.001, min(dt, 0.05))
    if not p.px then p.px, p.py, p.pz, p.lx, p.ly, p.vlx, p.vly, p.k, p.sx, p.sz, p.i, p.passo = p.x, p.y, p.z, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0 end
    p.i = p.i + dt
    local fato
    local function deita(qx, qy, dura, freio)
        p.vlx = p.vlx + ((qx - p.lx) * dura - p.vlx * freio) * dt
        p.vly = p.vly + ((qy - p.ly) * dura - p.vly * freio) * dt
        p.lx, p.ly = p.lx + p.vlx * dt, p.ly + p.vly * dt
    end
    if not p.solto then
        local dx, dy, dz = 0.0, 0.0, 0.0
        if q then dx, dy, dz = q[1] - p.x, q[2] - p.y, max(0.0, q[3] - p.z - PEGA) end
        local lado = sqrt(dx * dx + dy * dy)
        local quer = min(1.25, (dz + 0.45 * min(lado, 0.12)) / FORCA)
        p.k = p.k + lim(quer - p.k, -9.0 * dt, 2.6 * dt)   -- a raiz nao solta num tranco so
        local d = min(0.42, lado * 4.0) / max(lado, 1e-5)
        deita(dx * d, dy * d, q and 150.0 or 230.0, q and 15.0 or 7.0)
        local tr = p.k > 0.35 and (p.k - 0.35) * 0.030 or 0.0
        p.lx, p.ly = p.lx + sin(p.i * 71.0) * tr, p.ly + sin(p.i * 83.0 + 1.0) * tr
        p.pz = p.z + 0.010 * p.k + 0.004 * p.passo
        p.sz, p.sx = 1.0 + 0.10 * p.k, 1.0 - 0.035 * p.k
        if q and p.passo < 2 and p.k > (p.passo == 0 and 0.42 or 0.74) then
            p.passo, fato = p.passo + 1, 'estalo'
            p.vlx, p.vly = p.vlx + (rnd() - 0.5) * 2.4, p.vly + (rnd() - 0.5) * 2.4
            Solo.torrao(e, p.x, p.y, p.z, 5, 0.7)
        end
        if q and p.k >= 1.0 then
            p.solto, p.i, p.cai, fato = true, 0.0, 0.7, 'saiu'
            p.vx, p.vy, p.vz = 0.0, 0.0, 0.55
            Solo.torrao(e, p.x, p.y, p.z, 26, 1.2)
            Solo.poeira(e, p.x, p.y, p.z, 5, 1.2)
        elseif not q then
            p.passo = p.k < 0.1 and 0 or p.passo
            if p.k < 0.01 and abs(p.lx) + abs(p.ly) < 0.012 and abs(p.vlx) + abs(p.vly) < 0.08 then fato = 'voltou' end
        end
        return fato
    end
    p.sz, p.sx = p.sz + (1.0 - p.sz) * min(1.0, dt * 16.0), p.sx + (1.0 - p.sx) * min(1.0, dt * 16.0)
    if q and not p.indo then   -- na mao: ela segura o talo, o pe balanca embaixo
        local ax, ay, az = (q[1] - p.px) * 95.0 - p.vx * 14.0, (q[2] - p.py) * 95.0 - p.vy * 14.0, (max(q[3] - PEGA, p.z + 0.03) - p.pz) * 95.0 - p.vz * 14.0
        p.vx, p.vy, p.vz = p.vx + ax * dt, p.vy + ay * dt, p.vz + az * dt
        deita(lim(p.vx * 0.55, -0.7, 0.7), lim(p.vy * 0.55, -0.7, 0.7), 110.0, 6.0)
    else   -- largou: vai para a bolsa, na frente de quem mexe
        if not p.indo then p.indo, p.de = 0.0, { p.px, p.py, p.pz } end
        p.indo = p.indo + dt / 0.42
        local k = sobe(p.indo, 0.0, 1.0)
        p.px, p.py = p.de[1] + (p.de[1] * 0.35 - p.de[1]) * k, p.de[2] + (-0.52 - p.de[2]) * k
        p.pz = p.de[3] + (0.02 - p.de[3]) * k + 0.10 * sin(k * pi)
        deita(0.0, -0.9 * k, 90.0, 10.0)
        p.sx = 1.0 - 0.45 * k p.sz = p.sx
        if p.indo >= 1.0 then return 'guardou' end
        return nil
    end
    p.px, p.py, p.pz = p.px + p.vx * dt, p.py + p.vy * dt, p.pz + p.vz * dt
    if p.cai > 0.0 then   -- a terra grudada na raiz vai caindo
        p.cai = p.cai - dt
        if rnd() < dt * 34.0 * p.cai then Solo.torrao(e, p.px, p.py, p.pz - 0.01, 1, 0.25) end
    end
    return nil
end

-- ------------------------------------------------------------------ mofo (§24.2)
-- Uma mancha = tufos { x, y, r = raio, g = giro da textura }. Cada um se arranca com a mao: a beirada descola primeiro, a terra segura, e ele sai
-- inteiro, com terra por baixo. m.ve = 0..1 do tamanho que se ve, m.quer = para onde ele vai (comecando, grave, sumindo).
local ALTO_M, FORCA_M = 0.0150, 0.125   -- a mancha acima da terra; m de mao ate soltar
function Solo.mofo(tufos, quer)
    local m = { t = {}, quer = quer or 1.0, ve = 0.0, i = 0.0 }
    for i, t in ipairs(tufos) do m.t[i] = { x = t[1], y = t[2], r = t[3], g = t[4], s = i * 3.7, k = 0.0, dx = 0.0, dy = -1.0, passo = 0 } end
    return m
end
function Solo.mofoPasso(m, dt)
    m.i = m.i + dt
    m.ve = m.ve + (m.quer - m.ve) * (1.0 - exp(-dt * 3.5))
end
--- O tufo que esta debaixo de (x, y), ou nil.
function Solo.mofoEm(m, x, y)
    local qual, perto = nil, 1.0
    for i, t in ipairs(m.t) do
        local d = sqrt((x - t.x) ^ 2 + (y - t.y) ^ 2) / max(0.022, t.r * m.ve)
        if not t.solto and not t.fora and d < perto then qual, perto = i, d end
    end
    return qual
end
--- A mao no tufo t. q = { x, y, z } onde ela esta (nil = largou). Devolve 'estalo' | 'saiu' | 'voltou' | 'guardou', como o Solo.arranca.
function Solo.mofoArranca(e, m, t, q, dt)
    dt = max(0.001, min(dt, 0.05))
    if not t.solto then
        local quer = 0.0
        if q then
            local dx, dy, dz = q[1] - t.x, q[2] - t.y, max(0.0, q[3] - CHEIO - 0.02)
            local lado = sqrt(dx * dx + dy * dy)
            if lado > 0.012 then
                local a = 1.0 - exp(-dt * 9.0)
                t.dx, t.dy = t.dx + (dx / lado - t.dx) * a, t.dy + (dy / lado - t.dy) * a
                local n = max(1e-4, sqrt(t.dx * t.dx + t.dy * t.dy))
                t.dx, t.dy = t.dx / n, t.dy / n
            end
            quer = min(1.2, (dz + 0.8 * min(lado, 0.10)) / FORCA_M)
        end
        t.k = t.k + lim(quer - t.k, -5.0 * dt, 1.7 * dt)
        if q and t.passo < 2 and t.k > (t.passo == 0 and 0.38 or 0.70) then
            t.passo = t.passo + 1
            Solo.torrao(e, t.x + t.dx * t.r * 0.5, t.y + t.dy * t.r * 0.5, CHEIO, 6, 0.6)
            return 'estalo'
        end
        if q and t.k >= 1.0 then
            t.solto, t.i = true, 0.0
            t.px, t.py, t.pz = t.x + t.dx * 0.030, t.y + t.dy * 0.030, CHEIO + 0.055
            t.vx, t.vy, t.vz, t.lx, t.ly, t.vlx, t.vly, t.cai, t.sx = 0.0, 0.0, 0.5, t.dx * -0.5, t.dy * -0.5, 0.0, 0.0, 0.9, 1.0
            e.covas = e.covas or {}
            e.covas[#e.covas + 1] = { x = t.x, y = t.y, r = t.r * max(0.5, m.ve), s = t.s }
            Solo.torrao(e, t.x, t.y, CHEIO, 24, 1.1)
            Solo.poeira(e, t.x, t.y, CHEIO, 5, 1.0, { 142, 156, 122 })   -- os esporos dele
            return 'saiu'
        end
        if not q then
            if t.k < 0.1 then t.passo = 0 end
            if t.k <= 0.001 then return 'voltou' end
        end
        return nil
    end
    local function deita(qx, qy)
        t.vlx, t.vly = t.vlx + ((qx - t.lx) * 90.0 - t.vlx * 8.0) * dt, t.vly + ((qy - t.ly) * 90.0 - t.vly * 8.0) * dt
        t.lx, t.ly = t.lx + t.vlx * dt, t.ly + t.vly * dt
    end
    if q and not t.indo then
        t.vx, t.vy = t.vx + ((q[1] - t.px) * 95.0 - t.vx * 14.0) * dt, t.vy + ((q[2] - t.py) * 95.0 - t.vy * 14.0) * dt
        t.vz = t.vz + ((max(q[3], CHEIO + 0.05) - t.pz) * 95.0 - t.vz * 14.0) * dt
        t.px, t.py, t.pz = t.px + t.vx * dt, t.py + t.vy * dt, t.pz + t.vz * dt
        deita(lim(t.vx * 0.6, -0.7, 0.7) - 0.16 * t.dx, lim(t.vy * 0.6, -0.7, 0.7) - 0.16 * t.dy)
    else   -- largou: vai embora, para fora da bandeja
        if not t.indo then t.indo, t.de = 0.0, { t.px, t.py, t.pz } end
        t.indo = t.indo + dt / 0.45
        local k = sobe(t.indo, 0.0, 1.0)
        t.px, t.py, t.pz = t.de[1] * (1.0 - 0.5 * k), t.de[2] + (-0.54 - t.de[2]) * k, t.de[3] + (0.0 - t.de[3]) * k + 0.09 * sin(k * pi)
        deita(0.0, -1.0 * k)
        t.sx = 1.0 - 0.5 * k
        if t.indo >= 1.0 then t.fora = true return 'guardou' end
    end
    if t.cai > 0.0 then
        t.cai = t.cai - dt
        if rnd() < dt * 30.0 * t.cai then Solo.torrao(e, t.px, t.py, t.pz - 0.02, 1, 0.25) end
    end
    return nil
end
local RM = { 0.0, 0.34, 0.66, 0.86, 1.0 }
local function tufoMofo(m, t, j, claro)   -- j = 'cima' (o mofo) ou 'baixo' (a terra que vem junto)
    local N, V = (t.solto or t.k > 0.01) and 18 or 12, {}   -- parado: menos triangulos
    local r0 = t.r * (t.solto and t.sx * max(0.5, m.ve) or m.ve)
    local cima = j == 'cima'
    local cl, sl, cm, sm = 1.0, 0.0, 1.0, 0.0
    if t.solto then cl, sl, cm, sm = cos(t.lx), sin(t.lx), cos(t.ly), sin(t.ly) end
    local frente = 1.0 - 2.1 * t.k   -- ate onde ja descolou, da beirada que a mao segura para o outro lado
    for i = 1, #RM do
        V[i] = {}
        for n = 0, N do
            local a = (n % N) / N * 2 * pi
            local ca, sa, q = cos(a), sin(a), RM[i]
            local r = q * r0 * (1.0 + 0.10 * ruido(ca * 2.6 + t.s, sa * 2.6)) * (cima and 1.0 or 0.86)
            local x, y = ca * r, sa * r
            local alto = (0.0035 + 0.0055 * (1.0 - q * q)) * (1.0 + 0.7 * ruido(x * 95 + t.s, y * 95)) * min(1.0, r0 / 0.03)
            local z = cima and alto * (q < 1.0 and 1.0 or 0.2) or -(0.003 + 0.020 * (1.0 - q * q) * (1.0 + 0.5 * ruido(x * 70, y * 70 + t.s)))
            local luz = lim(0.80 + 0.20 * (alto / 0.009) + 0.16 * ruido(x * 95 + t.s + 0.7, y * 95 - 0.7) + 0.10 * (ca * 0.5 + sa * 0.8) * q, 0.45, 1.05)
            if t.solto then
                local x1, z1 = x * cl + z * sl, -x * sl + z * cl
                local y1, z2 = y * cm + z1 * sm, -y * sm + z1 * cm
                x, y, z = t.px + x1, t.py + y1, t.pz + z2
            else
                local w = 0.0
                if t.k > 0.01 then w = sobe((x * t.dx + y * t.dy) / max(0.01, r0), frente, frente + 0.95) end
                local w2 = w * w
                z = CHEIO + ALTO_M + (cima and z or min(0.0, z) * w) + w2 * (0.016 + 0.052 * t.k)
                x, y = t.x + x - t.dx * w2 * 0.014 * t.k, t.y + y - t.dy * w2 * 0.014 * t.k
                if t.k > 0.30 then z = z + w * (t.k - 0.30) * 0.0035 * sin(m.i * 67.0 + n) end   -- treme antes de soltar
            end
            local s = 255 * luz * (cima and claro or 0.62)
            local g = a + t.g
            V[i][n] = pt(x, y, z, s, s, s, 255, 0.5 + cos(g) * q * 0.49, 0.5 + sin(g) * q * 0.49)
        end
    end
    local tex = cima and 'mofo' or 'terra'
    for i = #RM, 2, -1 do for n = 1, N do
        local a, b, c, d = V[i - 1][n - 1], V[i - 1][n], V[i][n], V[i][n - 1]
        if i > 2 then tri(tex, a, b, c) end
        tri(tex, a, c, d)
    end end
end
local FUNDO = 0.0145   -- acima da teia branca do modelo, senao ela aparece por dentro do buraco
local function cova(x, y, r, s, k)   -- a terra que ficou a vista onde ele estava: escura, funda, esfarelada na beirada
    local N, V, A = 16, { {}, {} }, 255 * k
    local meio = pt(x, y, CHEIO + FUNDO, 88, 80, 74, A, 0.5, 0.5)
    local function acaso(i) return (abs(sin(i * 12.9898 + s) * 43758.5453)) % 1.0 end
    for n = 0, N do
        local a = (n % N) / N * 2 * pi
        for i, q in ipairs({ 0.72, 1.0 }) do
            local rr = r * q * 0.86 * (1.0 + 0.16 * ruido(cos(a) * 4.0 + s, sin(a) * 4.0) + 0.10 * ruido(n % N * 2.3 + s, 1.0))
            V[i][n] = pt(x + cos(a) * rr, y + sin(a) * rr, CHEIO + FUNDO, i == 1 and 112 or 128, i == 1 and 104 or 120, i == 1 and 98 or 114, A, 0.5 + cos(a) * q * 0.3, 0.5 + sin(a) * q * 0.3)
        end
    end
    for n = 1, N do
        tri('terra', meio, V[1][n - 1], V[1][n])
        tri('terra', V[1][n - 1], V[2][n - 1], V[2][n]) tri('terra', V[1][n - 1], V[2][n], V[1][n])
    end
    for i = 1, 22 do
        local a, q = acaso(i) * 6.283, 0.35 + 1.15 * acaso(i + 40) ^ 1.3
        local t, c = 0.0016 + 0.0052 * acaso(i + 80) ^ 2, 0.45 + 0.5 * acaso(i + 120)
        placa('grao', x + cos(a) * r * q, y + sin(a) * r * q, CHEIO + FUNDO + 0.0015, t, t * 0.8, a, 112 * c, 88 * c, 66 * c, 255 * k)
    end
end
Solo.cova = cova
--- A mancha de longe, na prateleira, e a que tomou a bandeja: um quadrado deitado por tufo (2 triangulos).
function Solo.mofoChapado(m)
    if m.ve < 0.03 then return end
    for _, t in ipairs(m.t) do
        if not t.solto and not t.fora then
            local r, P = t.r * m.ve * 1.04, {}
            local cg, sg = cos(t.g), sin(t.g)
            for i, q in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do   -- o mesmo giro da textura que o tufo com volume
                P[i] = pt(t.x + (q[1] * cg + q[2] * sg) * r, t.y + (q[2] * cg - q[1] * sg) * r, CHEIO + ALTO_M + 0.005, 240, 240, 240, 255, 0.5 + q[1] * 0.49, 0.5 + q[2] * 0.49)
            end
            tri('mofo', P[1], P[2], P[3]) tri('mofo', P[1], P[3], P[4])
        end
    end
end
--- mao = o tufo debaixo do cursor ou na mao (um pouco mais claro). O que ja se soltou sai por ultimo, por cima de tudo.
function Solo.mofoDesenha(m, mao)
    if m.ve < 0.03 then return end
    if #m.t > 3 then return Solo.mofoChapado(m) end   -- canteiro perdido
    for i, t in ipairs(m.t) do
        if not t.solto and not t.fora then
            if t.k > 0.03 then
                cova(t.x, t.y, t.r * m.ve, t.s, min(1.0, t.k * 2.0))
                tufoMofo(m, t, 'baixo', 1.0)
            end
            tufoMofo(m, t, 'cima', i == mao and 1.16 or 0.98)
        end
    end
    for _, t in ipairs(m.t) do if t.solto and not t.fora then tufoMofo(m, t, 'baixo', 1.0) tufoMofo(m, t, 'cima', 1.05) end end
end

-- O po do esporo em cima do bloco de substrato: alto = topo do bloco acima do fundo do saco (medido no modelo cog_saco_0_aberto), meia = ate onde ha bloco.
Solo.PO = { topo = 0.1265, meia = { 0.093, 0.058 }, raio = 0.047, sobe = 0.024 }
--- Montinho de po (x, y, z = o meio do topo do bloco): k = 0..1 do que ja caiu; some = 0..1 dele assentando no bloco (no fim, antes de o saco fechar).
--- Beirada nitida e graos soltos em volta: esfumado, ele parecia pintado em cima do plastico.
function Solo.monte(x, y, z, k, some, cor)
    some = some or 0.0
    if k <= 0.01 or some >= 1.0 then return end
    local P = Solo.PO
    local N, R, V = 34, { 0.0, 0.30, 0.55, 0.80, 1.0 }, {}
    local rr, hh = P.raio * k ^ 0.45 * (1.0 + 0.25 * some), P.sobe * k ^ 0.60 * (1.0 - some)
    local function soltos(de, para, q0, q1) for i = de, para do   -- os graos que cairam em volta
        if (i - de) / (para - de) <= k then
            local a, q = i * 2.39996, q0 + (q1 - q0) * ((i * 0.6180) % 1.0) ^ 1.6
            local gx, gy = cos(a) * rr * q, sin(a) * rr * q
            if abs(gx) < P.meia[1] and abs(gy) < P.meia[2] then
                local t, c = 0.0011 + 0.0017 * ((i * 0.7549) % 1.0), 0.62 + 0.50 * ((i * 0.5698) % 1.0)
                placa('grao', x + gx, y + gy, z + 0.0020 + hh * max(0.0, 1.0 - q) ^ 1.15, t, t, a, cor[1] * c, cor[2] * c, cor[3] * c, 255 * (1.0 - some))
            end
        end
    end end
    soltos(1, 70, 0.95, 1.70)
    local alfa = 255 * (1.0 - some)
    for j = 1, #R do
        V[j] = {}
        for i = 0, N do
            local a = (i % N) / N * 2 * pi
            local r = R[j] * rr * (1.0 + 0.20 * R[j] * ruido(cos(a) * 3.1, sin(a) * 2.7 + 2.0) + 0.10 * R[j] ^ 3 * ruido(cos(a) * 9.0, sin(a) * 9.0) + 0.07 * R[j] ^ 4 * ruido(i % N * 2.7, 4.0))
            local s = lim(1.02 - 0.30 * R[j] + 0.30 * cos(a - 2.2) * min(1.0, R[j] * 1.6) + 0.09 * ruido((i % N) * 2.1, j * 3.0), 0.45, 1.1)
            V[j][i] = pt(x + cos(a) * r, y + sin(a) * r, z + hh * (1.0 - R[j]) ^ 1.15 * (1.0 + 0.12 * ruido((i % N) * 1.3, j)) + 0.0006, cor[1] * s, cor[2] * s, cor[3] * s, alfa, 0.5 + cos(a) * R[j] * 0.8, 0.5 + sin(a) * R[j] * 0.8)
        end
    end
    for j = #R, 2, -1 do for i = 1, N do local a, b, c, d = V[j - 1][i - 1], V[j - 1][i], V[j][i], V[j][i - 1] tri('po', a, b, c) tri('po', a, c, d) end end
    soltos(71, 150, 0.45, 1.12)   -- em cima da beirada: ela se desfaz em graos
end
