-- d11_drogas (cliente): cogumelos, as CENAS 3D de mexer com a mao (spec docs/SPEC-DROGAS-COGUMELOS.md §22).
-- Regra do D11 (a mesma do grow e do lab): a interacao e no mundo, o painel e so informacao. Pega-se a peca 3D com o cursor
-- e arrasta-se ate onde ela vai. Aqui:
--   FECUNDAR: usar o substrato abre a bancada na frente do jogador (como a bandeja de bolar): o substrato em saco e um saquinho
--             de esporo por variedade que ele tem no bolso; leva o saquinho em cima do saco e segura para despejar.
--   CANTEIRO: (chamado pelo client/cog.lua, com a camera em volta do andar puxado da prateleira de canteiros, §23) saco de terra,
--             saco fecundado, borrifador e medidor aparecem na frente do andar; arrasta para cima da terra. Acomodar = segurar no
--             bloco e soltar no verde. Colher = puxar o cogumelo para cima. Nao tem tela: guardar o andar comeca o relogio.
-- Tudo vale no servidor (server/cog.lua); aqui so mostra e manda o gesto. Embalar ja e cena: a bandeja de bolar (client/main.lua).
local W = exports.whip_core
local C, L, Pose = Drogas.Config, Drogas.L, Drogas.Pose
local K = C.Cog
local Solo = Drogas.Solo   -- client/cog_solo.lua: a terra e o po que caem, a agua que molha e o jeito dos sacos e do borrifador na mao
DrogasCena = {}
local Cena = DrogasCena
local function cog(nome) return 'd11_drogas_cog_' .. nome end
local RGB = { lua = { 214, 176, 110 }, roxo = { 150, 92, 200 }, prata = { 172, 182, 204 }, mortis = { 112, 138, 70 }, brasa = { 222, 106, 40 }, calice = { 46, 160, 190 } }
local PAPEL, VERDE, CINZA, RUIM = { 238, 234, 222 }, { 60, 220, 140 }, { 150, 158, 172 }, { 226, 86, 70 }
local function som(n) PlaySoundFrontend(-1, n or 'PICK_UP', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true) end

local function carregar(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local ate = GetGameTimer() + 3000
    while not HasModelLoaded(hash) and GetGameTimer() < ate do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end
-- objeto so meu, sem colisao, na sala de `junto` (prop de script em MLO nasce "na rua")
local function criar(model, p, giro, junto)
    local h = carregar(model)
    if not h then print('[d11_drogas] modelo nao carregou: ' .. tostring(model)) return nil end
    local o = CreateObjectNoOffset(h, p.x, p.y, p.z, false, false, false)
    SetModelAsNoLongerNeeded(h)
    SetEntityCollision(o, false, false)
    FreezeEntityPosition(o, true)
    local int = junto and GetInteriorFromEntity(junto) or 0
    if int ~= 0 then ForceRoomForEntity(o, int, GetRoomKeyFromEntity(junto)) end
    SetEntityRotation(o, 0.0, 0.0, giro or 0.0, 2, false)
    return o
end
local function apagar(o) if o and DoesEntityExist(o) then DeleteEntity(o) end end

-- DrawPoly so aparece de um lado: desenha dos dois
local function tri(a, b, c, cor, alfa)
    DrawPoly(a.x, a.y, a.z, b.x, b.y, b.z, c.x, c.y, c.z, cor[1], cor[2], cor[3], alfa)
    DrawPoly(a.x, a.y, a.z, c.x, c.y, c.z, b.x, b.y, b.z, cor[1], cor[2], cor[3], alfa)
end
local function disco(c, r, cor, alfa, de, ate)   -- disco deitado (ou fatia dele, de..ate em 0..1)
    local n = 18
    local k0, k1 = math.floor((de or 0.0) * n + 0.5), math.floor((ate or 1.0) * n + 0.5)
    for k = k0, k1 - 1 do
        local a, b = k / n * 2 * math.pi, (k + 1) / n * 2 * math.pi
        tri(c, c + vector3(math.cos(a) * r, math.sin(a) * r, 0.0), c + vector3(math.cos(b) * r, math.sin(b) * r, 0.0), cor, alfa)
    end
end
local function anel(c, r0, r1, cor, alfa, ate)   -- anel deitado, cheio ate `ate` (0..1)
    local n = 28
    for k = 0, math.floor((ate or 1.0) * n + 0.5) - 1 do
        local a, b = k / n * 2 * math.pi, (k + 1) / n * 2 * math.pi
        local a0, a1 = c + vector3(math.sin(a) * r0, math.cos(a) * r0, 0.0), c + vector3(math.sin(a) * r1, math.cos(a) * r1, 0.0)
        local b0, b1 = c + vector3(math.sin(b) * r0, math.cos(b) * r0, 0.0), c + vector3(math.sin(b) * r1, math.cos(b) * r1, 0.0)
        tri(a0, a1, b1, cor, alfa)
        tri(a0, b1, b0, cor, alfa)
    end
end
-- Rotulos: o texto nativo some junto com o HUD (as telas escondem o HUD), entao o nome das pecas e o passo sao desenhados pela
-- NUI, no ponto da tela onde o objeto esta. texto() junta os do quadro; rotulos() manda os do quadro anterior (so se mudaram).
local ROT, rotUlt = {}, ''
local function texto(p, s, cor, tam)   -- pouca letra, perto do objeto; tam > 0.4 = o passo, grande
    local ok, x, y = GetScreenCoordFromWorldCoord(p.x, p.y, p.z)
    if not ok then return end
    ROT[#ROT + 1] = { x = math.floor(x * 1000 + 0.5) / 10, y = math.floor(math.max(0.04, y) * 1000 + 0.5) / 10, t = s, c = cor and ('rgb(%d,%d,%d)'):format(cor[1], cor[2], cor[3]) or '', g = (tam or 0.0) > 0.4 }
end
local function rotulos(limpa)
    local l = limpa and {} or ROT
    ROT = {}
    local k = json.encode(l)
    if k ~= rotUlt then
        rotUlt = k
        SendNUIMessage({ action = 'rot', l = l })
    end
end
local function barulho(som) SendNUIMessage({ action = 'som', som = som }) end   -- 'terra' | 'spray' | 'bloco' (web/app.js)
local function noMundo(x, y, z) return vector3(Solo.mundo(x, y, z)) end   -- do lugar da bandeja (Solo.quadro) para o mundo
-- a peca na pose que o motor deu: s = onde esta, no lugar da bandeja; pi e ro = os dois tombos
local function posar(o, s, pi, ro, giro)
    local p = noMundo(s.x, s.y, s.z)
    if o and DoesEntityExist(o) then
        SetEntityCoordsNoOffset(o, p.x, p.y, p.z, false, false, false)
        SetEntityRotation(o, pi, ro, giro, 2, false)
    end
    return p
end
local function luz(p) DrawLightWithRange(p.x, p.y, p.z, 255, 240, 214, 2.4, 2.2) end   -- a bancada sempre iluminada: lugar escuro nao esconde as pecas
-- ------------------------------------------------------------------ FECUNDAR (do bolso, na frente do jogador)
-- Medidas em metros, no chao da bancada: x = direita, y = para longe do jogador. A bancada e a bandeja de tela, atravessada.
-- O substrato aparece em saco; cada esporo do bolso e um saquinho deitado na frente. Pega-se um, leva-se em cima do saco e
-- segura-se: ele vira e o po cai aos poucos (soltar para; continua de onde parou). Acabou o po, o saco esta fecundado.
local F = { frente = 0.62, alto = -0.02, saco = { 0.0, 0.07, 0.034 }, meia = { 0.115, 0.085 }, boca = 0.305, bloco = Solo.PO.topo, assenta = 700, fila = -0.165, passo = 0.082, deita = 0.040,
    pega = { 0.036, 0.048 }, leva = 0.40, cam = { tras = 0.86, sobe = 0.98, mira = 0.15, fov = 42.0 } }   -- camera longe o bastante para caber o saco inteiro e o saquinho na mao
local fec = nil   -- { b, st = { sub, subNome, blocos, esporos = { { var, nome, n } } }, objs, mao, var, p (0..1 que ja caiu no saco), solo = o po no ar, s = o saquinho na mao (Solo.saco), tirou, espera }
local function fSolo()   -- o po que cai dentro do saco
    local e = Solo.novo()
    e.chancePo, e.fina = 0.05, 0.35
    local topo, D, P = F.saco[3] + F.bloco, F.saco, Solo.PO
    e.dentro = { P.meia[1], P.meia[2], D[3] + 0.21, D[1], D[2] }   -- da boca para baixo, o plastico segura
    e.piso = function(x, y)   -- o bloco, com o montinho que ja se formou
        local k = math.min(1.0, e.caiu or 0.0)
        local r = math.sqrt((x - D[1]) ^ 2 + (y - D[2]) ^ 2) / (P.raio * math.max(0.05, k) ^ 0.45)
        return topo + (r < 1.0 and P.sobe * k ^ 0.60 * (1.0 - r) or 0.0)
    end
    return e
end
local function fSaquinho(cor)   -- o jeito do saquinho de esporo, com a cor da variedade
    local claro = { math.min(255, cor[1] * 1.35), math.min(255, cor[2] * 1.35), math.min(255, cor[3] * 1.35) }
    return setmetatable({ cor = { claro, cor }, tempo = K.fecundar.despejar }, { __index = Solo.SACO.esporo })
end
local function fMundo(x, y, z) local gx, gy = L.girar(x, y, fec.b.h) return vector3(fec.b.x + gx, fec.b.y + gy, fec.b.z + (z or 0.0)) end
local function fCursor(eu, z)   -- onde o cursor esta, na bancada, na altura z
    local wx, wy = L.cursorNoPlano(eu.camPos, eu.camAlvo, F.cam.fov, GetAspectRatio(false), GetDisabledControlNormal(0, 239), GetDisabledControlNormal(0, 240), fec.b.z + z)
    if not wx then return 9.0, 9.0 end
    return L.girar(wx - fec.b.x, wy - fec.b.y, -fec.b.h)
end
local function fCasa(i) return (i - (#fec.st.esporos + 1) / 2) * F.passo, F.fila end
local function fDica()
    local st, t = fec.st, nil
    if fec.espera then t = _T('Fechando o saco...')
    elseif fec.mao then t = _T('Segure em cima do saco para despejar')
    elseif fec.var then t = _T('Pegue o saquinho de novo e termine de despejar')
    else t = _T('Pegue um saquinho de esporo e leve até o saco') end
    fec.dez = math.floor((fec.p or 0.0) * 10)
    SendNUIMessage({ action = 'insp', on = true, pad = false, tema = C.Tema, ajuda = { t }, total = fec.var and 10 or nil, feitos = fec.var and fec.dez or nil,
        fim = _T('Substrato de %s: %d · <kbd>Esc</kbd> sai (nada se perde)'):format(st.subNome, st.blocos) })
end
local function fFila()   -- um saquinho deitado por variedade que ele tem
    for k, o in pairs(fec.objs) do
        if type(k) == 'number' then apagar(o) fec.objs[k] = nil end
    end
    for i, e in ipairs(fec.st.esporos) do
        local cx, cy = fCasa(i)
        local o = criar(cog('esporo_' .. e.var), fMundo(cx, cy, F.deita), fec.b.h, PlayerPedId())
        if o then SetEntityRotation(o, -90.0, 0.0, fec.b.h, 2, false) end
        fec.objs[i] = o
    end
end
local function fLargar()
    apagar(fec.objs.mao)
    if fec.s then fec.tirou = fec.s.caiu end
    fec.objs.mao, fec.mao, fec.s = nil, nil, nil
end
local function fFechar()
    if not fec then return end
    for _, o in pairs(fec.objs) do apagar(o) end
    fec = nil
    rotulos(true)
    W:SetScreenOpen(false, 'fecundar')
    TriggerServerEvent('d11_drogas:cogFecundou', 'sair')
    if Drogas.cliTela.eu() and Drogas.cliTela.eu().fecundar then Drogas.cliTela.fechar() end
end
local function fQuadro(dt)
    local T, eu, ped = Drogas.cliTela, Drogas.cliTela.eu(), PlayerPedId()
    if not eu or not eu.fecundar or IsEntityDead(ped) or #(GetEntityCoords(ped) - vector3(fec.b.x, fec.b.y, fec.b.z)) > 1.6 then return false end
    if not T.controles() then return false end
    rotulos()
    luz(fMundo(0.0, 0.0, 0.85))
    local tem = Solo.quadro(eu.camPos, vector3(fec.b.x, fec.b.y, fec.b.z), fec.b.h)
    SetMouseCursorActiveThisFrame()   -- tela do tipo `maq`: o cursor e o Esc sao por nossa conta
    if IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 202) then return false end
    SetEntityLocallyInvisible(ped)
    local st = fec.st
    local aperta = IsDisabledControlPressed(0, 24)
    local x0, y0 = fCursor(eu, F.deita)   -- na bandeja, para pegar
    local x1, y1 = fCursor(eu, F.leva)    -- na altura em que o saquinho anda na mao
    local cor = RGB[fec.var] or CINZA

    -- os saquinhos do bolso
    local sob = nil
    for i, e in ipairs(st.esporos) do
        local cx, cy = fCasa(i)
        local livre = not fec.mao and not fec.espera and (not fec.var or fec.var == e.var)
        local perto = livre and math.abs(x0 - cx) < F.pega[1] and math.abs(y0 - cy) < F.pega[2]
        if perto then sob = i end
        local resta = e.n - (fec.mao == i and 1 or 0)
        local o = fec.objs[i]
        if o then
            SetEntityVisible(o, resta > 0, false)
            local p = fMundo(cx, cy, F.deita + (perto and 0.012 or 0.0))   -- o que esta embaixo do cursor levanta um pouco
            SetEntityCoordsNoOffset(o, p.x, p.y, p.z, false, false, false)
        end
        texto(fMundo(cx, cy - 0.060, F.deita), ('%s · %d'):format(e.nome, resta), perto and VERDE or (fec.var and fec.var ~= e.var and CINZA) or nil)
    end
    if not fec.mao and sob and aperta and not fec.solto then
        local e = st.esporos[sob]
        fec.mao, fec.s = sob, { x = x1, y = y1, z = F.deita, caiu = fec.tirou or 0.0 }
        fec.objs.mao = criar(cog('esporo_' .. e.var), fMundo(x1, y1, F.deita), fec.b.h, ped)
        som()
        fDica()
    end
    fec.solto = aperta and not fec.mao and true or nil   -- so pega de novo depois de soltar o botao

    -- na mao: em cima do saco ele vira e despeja enquanto segurar; o po cai no meio do bloco e faz um montinho
    if fec.mao and not fec.espera then
        local e = st.esporos[fec.mao]
        local emCima = math.abs(x1 - F.saco[1]) < F.meia[1] and math.abs(y1 - F.saco[2]) < F.meia[2]
        local ax, ay = x1, y1
        if emCima then ax, ay = F.saco[1] + (x1 - F.saco[1]) * 0.35, F.saco[2] + (y1 - F.saco[2]) * 0.35 end   -- a mao mira no meio da boca
        fec.solo.corPo = RGB[e.var] or CINZA
        local pi, ro = Solo.saco(fec.solo, fec.s, { ax, ay, F.leva }, emCima, aperta, dt, fSaquinho(RGB[e.var] or CINZA))
        posar(fec.objs.mao, fec.s, pi, ro, fec.b.h)
        if (fec.s.vazao or 0.0) > 0.0 and not fec.var then fec.var = e.var cor = RGB[e.var] or CINZA end
        if not emCima then anel(fMundo(F.saco[1], F.saco[2], F.saco[3] + F.boca), 0.118, 0.128, PAPEL, 120) end
        if not aperta then
            fLargar()
            fDica()
        end
    end
    -- o que ja caiu: o montinho em cima do bloco
    Solo.passo(fec.solo, dt)
    fec.p = math.min(1.0, fec.solo.caiu or 0.0)
    if fec.p > 0.999 then fec.p = 1.0 end
    if tem then
        if not fec.fechou then Solo.monte(F.saco[1], F.saco[2], F.saco[3] + F.bloco, fec.p, fec.fecha and (GetGameTimer() - fec.fecha) / F.assenta or 0.0, cor) end
        Solo.desenhar(fec.solo)
    end
    if fec.var and math.floor(fec.p * 10) ~= fec.dez and not fec.espera then barulho('po') fDica() end
    if fec.var and fec.p >= 1.0 and not fec.espera then
        fec.espera = GetGameTimer() + 4000
        fec.fecha = GetGameTimer()
        fLargar()
        fDica()
        TriggerServerEvent('d11_drogas:cogFecundou', fec.var)
    end
    if fec.fecha and not fec.fechou and GetGameTimer() - fec.fecha >= F.assenta then   -- o po assentou no bloco: o saco fecha
        fec.fechou = true
        apagar(fec.objs.saco)
        fec.objs.saco = criar(cog('saco_0'), fMundo(F.saco[1], F.saco[2], F.saco[3]), fec.b.h, ped)
        som('SELECT')
    end
    if fec.espera and GetGameTimer() > fec.espera then return false end   -- o servidor nao respondeu (a resposta fecha a bancada antes disso)
    return true
end
-- O servidor manda quando o jogador usa o substrato (ou o esporo) e depois de cada saco feito. st = false: acabou.
RegisterNetEvent('d11_drogas:cogFecundar', function(st)
    if fec then
        if type(st) ~= 'table' or #st.esporos == 0 then   -- feito (um esporo por substrato): o saco pronto fica um instante a vista
            local este = fec
            return SetTimeout(F.assenta + 900, function() if fec == este then fFechar() end end)
        end
        fLargar()
        fec.st, fec.var, fec.p, fec.espera, fec.tirou, fec.solo = st, nil, 0.0, nil, 0.0, fSolo()
        fec.fecha, fec.fechou = nil, nil
        fFila()
        return fDica()
    end
    if type(st) ~= 'table' then return end
    CreateThread(function()
        local T, ped = Drogas.cliTela, PlayerPedId()
        if W:IsInventoryOpen() then
            W:CloseInventory()
            local ate = GetGameTimer() + 1500
            while W:IsInventoryOpen() and GetGameTimer() < ate do Wait(50) end
        end
        local function nao(why) W:Notify(why, 'error') TriggerServerEvent('d11_drogas:cogFecundou', 'sair') end
        if IsPedInAnyVehicle(ped, false) or IsEntityDead(ped) or IsPedSwimming(ped) then return nao(_T('Agora não. Fique parado e fora do veículo.')) end
        if not Pose.livre() then return TriggerServerEvent('d11_drogas:cogFecundou', 'sair') end   -- algemado, agarrado: ela mesma avisa
        local c, f = GetEntityCoords(ped), GetEntityForwardVector(ped)
        local z = c.z + F.alto
        local raio = StartExpensiveSynchronousShapeTestLosProbe(c.x, c.y, z + 0.10, c.x + f.x * 0.85, c.y + f.y * 0.85, z + 0.10, 17, ped, 4)
        local _, bateu = GetShapeTestResult(raio)
        if bateu == 1 or bateu == true then return nao(_T('Sem espaço na sua frente. Vire para um lugar livre.')) end
        local eu = { id = 0, fecundar = true, maq = true, alvos = {}, sobre = {}, fila = {} }   -- maq: o main.lua nao busca cartao de planta para ela
        if not T.abrir(eu) then return nao(_T('Termine o que está fazendo.')) end
        ClearPedTasks(ped)
        eu.pose = Pose.comecar(nil, Pose.MEXER.pe)   -- a bancada e so minha; os outros veem o corpo trabalhando
        fec = { b = { x = c.x + f.x * F.frente, y = c.y + f.y * F.frente, z = z, h = GetEntityHeading(ped) + 0.0 }, st = st, objs = {}, p = 0.0, tirou = 0.0, solo = fSolo() }
        fec.objs.mesa = criar(cog('bandeja'), fMundo(0.0, 0.0, 0.0), fec.b.h + 90.0, ped)
        fec.objs.saco = criar(cog('saco_0_aberto'), fMundo(F.saco[1], F.saco[2], F.saco[3]), fec.b.h, ped)   -- de boca aberta, para o po cair dentro
        fFila()
        local alvo = fMundo(0.0, -0.02, F.cam.mira)
        local pos = fMundo(0.0, -F.cam.tras, F.cam.sobe)
        W:SetScreenOpen(true, 'fecundar')   -- tela aberta para o WHIP: some o HUD (vida, mapa, logo) enquanto a bancada esta na frente
        eu.cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(eu.cam, pos.x, pos.y, pos.z)
        PointCamAtCoord(eu.cam, alvo.x, alvo.y, alvo.z)
        SetCamFov(eu.cam, F.cam.fov)
        eu.camPos, eu.camAlvo = pos, alvo
        RenderScriptCams(true, true, 500, true, true)
        fDica()
        local ant = GetGameTimer()
        while fec and T.eu() == eu do
            local t = GetGameTimer()
            local ok, vivo = pcall(fQuadro, (t - ant) / 1000.0)
            ant = t
            if not ok then print('[d11_drogas] fecundar: ' .. tostring(vivo)) end
            if not ok or not vivo then break end
            Wait(0)
        end
        fFechar()
    end)
end)
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() or not fec then return end
    for _, o in pairs(fec.objs) do apagar(o) end
end)

-- ------------------------------------------------------------------ CANTEIRO: o andar puxado, as pecas do bolso na frente dele, e a mao
-- client/cog.lua chama: Cena.cantQuadro(e, eu, o, d, dt, pronto) a cada quadro com a prateleira de canteiros aberta (e = o equipamento;
-- o, d = raio do cursor; pronto = o andar eu.det esta todo para fora e ja e meu), Cena.cantMouse(eu, aperta) quando o botao muda fora
-- do painel, e Cena.cantFim(eu) quando fecha. eu.cx = { passo, vazia, acom, molhou, med } vem do painel (o que o canteiro pede agora);
-- eu.ms[i] = { u, nome, boa } = o numero do medidor espetado no andar i; eu.bolso = { terra, borr, med, sacos = { { qual, var, estado } } }.
local XC = C.Equip.cog_cant
local X = { lado = 0.30, perto = XC.meia[2] + 0.26, sobe = 0.10, pega = 0.085, meia = XC.meia, acom = 3.0, borrifa = 0.70, blocoMeio = 0.081 }   -- blocoMeio: o meio do cog_substrato acima da origem dele
local MED_ALTO = 0.31   -- o topo do medidor fica a 0,26 m da ponta das hastes (encurtadas na 0.66.2): o numero vai logo acima
local TERROSO = { 132, 110, 84 }
local SACO = { cedo = 'saco_1', bom = 'saco_2', tarde = 'saco_2', passou = 'saco_2', ruim = 'saco_ruim', lixo = 'saco_ruim' }   -- estado do saco (L.cogSacoInfo) -> modelo
local function alturaNoRaio(o, d, z) if d.z > -0.02 then return nil end local t = (z - o.z) / d.z return o + d * t end
local function longeDoRaio(o, d, p) local v = p - o local t = v.x * d.x + v.y * d.y + v.z * d.z return #(v - d * t), t end

-- onde o andar puxado esta: o meio do fundo da bandeja, o giro dela, u = para a frente (de onde o jogador mexe), r = o -x da bandeja.
-- A frente e fixa (a da prateleira): a camera gira em volta e as pecas nao saem do lugar.
local function andarBase(e, eu)
    local x, y, z = L.cogAndarPos(eu.det, e.sl and e.sl[eu.det] or XC.puxa)
    local a = math.rad(eu.yaw0)
    local f = vector3(math.cos(a), math.sin(a), 0.0)
    return GetOffsetFromEntityInWorldCoords(e.obj, x, y, z), e.h or 0.0, f, vector3(f.y, -f.x, 0.0)
end
local function naTerra(c, giro, p, folga)
    local x, y = L.girar(p.x - c.x, p.y - c.y, -giro)
    return math.abs(x) < X.meia[1] + (folga or 0.0) and math.abs(y) < X.meia[2] + (folga or 0.0)
end
-- que pecas o canteiro pede agora (so as que o jogador tem)
local function andarQuer(eu, s)
    local cx, b, q = eu.cx, eu.bolso or {}, {}
    if not cx or s.manda and (cx.vazia or cx.passo == 'subst') and s.manda == (cx.vazia and 'terra' or 'subst') then return q end   -- acabou de despejar: espera o servidor antes de dar outro saco
    local borr = b.borr and { k = 'borr', model = 'bkr_prop_weed_spray_01a', borr = true, meio = 0.12, raio = 0.10, nome = _T('Borrifador · %d'):format(b.borr) } or nil
    if cx.vazia then
        if (b.terra or 0) > 0 then q[#q + 1] = { k = 'terra', model = cog('saco_terra'), acao = 'terra', despeja = true, meio = 0.16, raio = 0.17, jeito = Solo.SACO.terra, nome = _T('Saco de terra · %d'):format(b.terra) } end   -- o saco de estopa (cog_saco_terra, o mesmo da foto do item)
    elseif cx.passo == 'subst' then
        for i, s in ipairs(b.sacos or {}) do
            if i <= 3 then q[#q + 1] = { k = 'saco' .. s.qual, model = cog((SACO[s.estado] or 'saco_0') .. '_aberto'), acao = 'subst', despeja = true, qual = s.qual, jeito = Solo.SACO.subst, meio = 0.12, raio = 0.11, nome = s.nome .. ' · ' .. s.rotulo, ruim = s.estado == 'ruim' or s.estado == 'lixo' } end
        end
    elseif cx.passo == 'preparar' then   -- um passo de cada vez: primeiro acomodar (sem peca nenhuma), depois borrifar
        if cx.acom then q[#q + 1] = borr end
    elseif cx.passo == 'crescendo' or cx.passo == 'colher' then q[#q + 1] = borr end
    if not cx.vazia and not cx.med and b.med and not (eu.cena and eu.cena.indo) then q[#q + 1] = { k = 'med', model = cog('medidor'), med = true, meio = 0.20, raio = 0.10, nome = _T('Medidor · espete na terra') } end   -- origem na ponta das hastes
    for _, x in ipairs(q) do x.dz = 0.08 - x.meio end   -- o meio de cada peca fica na mesma altura, onde a mao anda
    return q
end
local function andarDica(eu)
    local cx, t = eu.cx, nil
    if not cx then return end
    local b = eu.bolso or {}
    if cx.vazia then t = (b.terra or 0) > 0 and _T('Passo 1 · Segure o saco e leve de ponta a ponta para espalhar a terra') or _T('Você precisa de Terra de cultivo')
    elseif cx.passo == 'subst' then t = #(b.sacos or {}) > 0 and _T('Passo 2 · Segure o saco em cima do canteiro até despejar tudo') or _T('Você precisa de um Saco fecundado')
    elseif cx.passo == 'preparar' then
        if not cx.acom then t = _T('Passo 3 · Segure o clique no bloco e solte quando o anel ficar verde')
        elseif not cx.molhou then t = b.borr == 0 and _T('Borrifador vazio · Encha numa torneira, hidrante, rio, mar ou no Reservatório') or b.borr and _T('Passo 4 · Borrife as partes claras até a terra ficar escura e fofa') or _T('Você precisa de um Borrifador com água')
        else t = _T('Pronto · Guarde o andar (Esc) para começar a crescer') end
    elseif (cx.passo == 'crescendo' or cx.passo == 'colher') and eu.cena and eu.cena.temMofo then t = _T('Mofo · Segure a mancha verde e puxe até soltar da terra')
    elseif cx.passo == 'crescendo' then t = b.borr and _T('Borrife quando a terra secar') or nil
    elseif cx.passo == 'colher' then t = _T('Segure o cogumelo e puxe até a raiz soltar')
    elseif cx.passo == 'perdida' then t = _T('Perdido · Esvazie pelo painel')
    elseif cx.passo == 'acabou' then t = _T('O substrato acabou · Esvazie pelo painel') end
    eu.cenaPasso = t   -- escrito grande em cima do canteiro (Cena.cantQuadro); as teclas da camera ficam no rodape do painel
end
-- ------------------------------------------------------------------ mofo: a mancha no canto da terra, que todos veem, e a mao que arranca (§24.2)
-- e.mofo[andar] = a mancha (Solo.mofo), a mesma na prateleira e na cena. Os tufos ja arrancados ficam nela ate o servidor confirmar.
local function mofoDe(e, i)
    local c = e.ca and e.ca[i] and e.ca[i].c
    local quer = c and c.mofo and (c.estado == 'sinais' and 0.72 or 1.0) or 0.0
    local tudo = c ~= nil and c.mofo and c.estado == 'perdida'
    e.mofo = e.mofo or {}
    local m = e.mofo[i]
    if m and quer > 0.0 and (m.tudo ~= tudo or m.mandou and GetGameTimer() - m.mandou > 6000) then m = nil end   -- tomou tudo, ou o servidor nao aceitou: volta
    if not m and quer > 0.0 then
        m = Solo.mofo(L.cogMofoTufos(i, tudo), quer)
        m.tudo = tudo
    end
    if m then
        m.quer = quer
        if quer == 0.0 and m.ve < 0.03 then m = nil end
    end
    e.mofo[i] = m
    return m
end
CreateThread(function()   -- na prateleira, para quem esta por perto (o andar que eu puxei e a cena que desenha)
    while true do
        local espera = 1000
        local eu, cam = Drogas.cliTela.eu(), GetFinalRenderedCamCoord()
        for id, e in pairs(Drogas.cliEquips()) do
            if e.ca and e.obj and DoesEntityExist(e.obj) and #(GetEntityCoords(e.obj) - cam) < 6.0 then
                for i = 1, L.cogAndares() do
                    local minha = eu and eu.cena and eu.id == id and eu.det == i
                    local m = not minha and mofoDe(e, i)
                    if m then
                        espera = 0
                        local b, q = Solo.b, Solo.cam
                        local x, y, z = L.cogAndarPos(i, e.sl and e.sl[i] or 0.0)
                        if Solo.quadro(cam, GetOffsetFromEntityInWorldCoords(e.obj, x, y, z), e.h or 0.0) then
                            Solo.mofoPasso(m, GetFrameTime())
                            Solo.mofoChapado(m)
                        end
                        Solo.b, Solo.cam = b, q   -- a cena da mao pode estar no meio do quadro dela
                    end
                end
            end
        end
        Wait(espera)
    end
end)
-- a mancha da agua fica no andar que volta para o lugar, e se desfaz enquanto o modelo no tom certo aparece (client/cog.lua)
local U_TOM = { [0] = 0.0, 42.0, 58.0, 80.0, 94.0 }   -- umidade que se supoe em cada tom, sem medidor
local U_MIN = { [0] = 0.0, 40.0, 55.0, 75.0, 90.0 }   -- o minimo que o tom garante (L.cogUmidade)
local function despede(e, eu, i, solo)
    e.uSei = e.uSei or {}
    e.uSei[i] = { u = Solo.media(solo), tom = e.ca and e.ca[i] and e.ca[i].c and e.ca[i].c.tom }
    if e.tomFixo then e.tomFixo[i] = nil end
    local det, t0 = { det = i, yaw0 = eu.yaw0 }, GetGameTimer()
    CreateThread(function()
        while GetGameTimer() - t0 < 1400 and e.obj and DoesEntityExist(e.obj) do
            local c, giro = andarBase(e, det)
            if Solo.quadro(GetFinalRenderedCamCoord(), c, giro) then
                solo.alfa = 1.0 - (GetGameTimer() - t0) / 1400
                Solo.passo(solo, GetFrameTime())
                Solo.desenhar(solo)
            end
            Wait(0)
        end
    end)
end
-- a mao larga tudo: as pecas do bolso somem e o cogumelo meio puxado volta para a terra. Os numeros dos medidores continuam.
local function cenaFim(e, eu)
    local s = eu.cena
    if not s then return end
    for _, p in pairs(s.p) do apagar(p.obj) end
    if s.indo then apagar(s.indo.obj) end
    for _, x in ipairs(s.saindo) do apagar(x.obj) apagar(x.bloco) end
    local terra = e and e.pecas and e.pecas['a' .. s.vaga .. 'terra']
    if terra and DoesEntityExist(terra.obj) then SetEntityVisible(terra.obj, true, false) end
    if e and s.solo and not s.solo.vazio then despede(e, eu, s.vaga, s.solo) end
    if s.luzM then Drogas.cliTela.contorno(s.luzM, false) end
    if s.luzMed then Drogas.cliTela.contorno(s.luzMed, false) end
    if s.puxa then s.volta.mao = s.puxa end   -- o que ja saiu e meu; o que nao saiu volta para a terra
    for _, p in pairs(s.volta) do
        if p.solto then apagar(p.obj) elseif e and DoesEntityExist(p.obj) then Drogas.cogTomba(p.obj, e.h or 0.0, p.g, p.tx, p.ty) end
    end
    if e and next(s.volta) then DrogasCog.acertarAndar(e, s.vaga) end
    local mofo = e and e.mofo and e.mofo[s.vaga]
    if mofo and not mofo.mandou then   -- parou no meio: o que ele arrancou nao conta, a mancha continua la
        for _, t in ipairs(mofo.t) do t.solto, t.fora, t.indo, t.k, t.passo = nil, nil, nil, 0.0, 0 end
    end
    eu.cena, eu.cenaPasso = nil, nil
end
function Cena.cantFim(eu)
    cenaFim(Drogas.cliEquips()[eu.id], eu)
    rotulos(true)
end
function Cena.cantMouse(eu, aperta) eu.aperta = aperta == true end
local function mandar(eu, acao, qual)
    if #eu.fila < 12 then eu.fila[#eu.fila + 1] = { n = eu.det, acao = acao, qual = qual or 0 } end
end
local function medidorDe(e, i) local p = e.pecas and e.pecas['a' .. i .. 'med'] return p and DoesEntityExist(p.obj) and p.obj or nil end

-- a terra do andar puxado: vazia (o saco enche), pronta (a agua molha) e a passagem de uma para a outra
local function soloQuadro(e, eu, s, dt)
    local n, ca = eu.det, e.ca and e.ca[eu.det] and e.ca[eu.det].c
    local peca = e.pecas and e.pecas['a' .. n .. 'terra']
    peca = peca and DoesEntityExist(peca.obj) and peca.obj or nil
    local t = GetGameTimer()
    if s.manda and t > s.mandaAte then s.manda = nil if s.solo and s.solo.vazio then s.solo = nil end end   -- o servidor nao aceitou: volta como estava
    if not s.solo or not s.solo.vazio and not ca then   -- entrou agora, ou esvaziou
        if ca then
            local sei = e.uSei and e.uSei[n]
            s.solo = Solo.novo(false, sei and sei.tom == ca.tom and sei.u or U_TOM[ca.tom], ca.tom)
            e.tomFixo = e.tomFixo or {}
            e.tomFixo[n] = ca.tom
        else
            if e.tomFixo then e.tomFixo[n] = nil end
            if e.uSei then e.uSei[n] = nil end
            s.solo = Solo.novo(true)
        end
        s.solo.dentro = { XC.meia[1], XC.meia[2], XC.alto }
    end
    local g = s.solo
    if g.vazio then
        if g.cheio and not g.nivelando and #g.g == 0 then g.nivelando = 0.0 end
        local pronta = ca and peca and g.nivelando and g.nivelando > 0.9
        if peca and not pronta then SetEntityVisible(peca, false, false) end   -- a do servidor so aparece quando a minha assentou
        if pronta then
            SetEntityVisible(peca, true, false)
            if s.manda == 'terra' then s.manda = nil end
            g.alfa = g.alfa - dt / 0.6   -- a minha se desfaz em cima dela
            if g.alfa <= 0.0 then
                s.solo = Solo.novo(false, U_TOM[ca.tom], ca.tom)
                s.solo.dentro = g.dentro
                e.tomFixo = e.tomFixo or {}
                e.tomFixo[n] = ca.tom
            end
        end
    end
    local passa = not s.solo.vazio and ca and ca.tom or nil
    if passa and passa < s.solo.tom then s.solo.tom = passa end   -- secou
    Solo.passo(s.solo, dt, passa and passa > s.solo.tom and U_MIN[passa] or nil)
end
-- o saco que acabou sai de cima e some; o bloco escorrega dele, cai e assenta
local function saindoQuadro(e, eu, s, giro, dt)
    for i = #s.saindo, 1, -1 do
        local x = s.saindo[i]
        local acabou = true
        if x.obj then
            local ve = 1.0
            if not x.b or x.b.solto then ve = Solo.tira(x.s, dt) end
            posar(x.obj, x.s, 0.0, x.s.a, giro)
            if ve <= 0.02 then apagar(x.obj) x.obj = nil elseif ve < 1.0 then SetEntityAlpha(x.obj, math.floor(255 * ve), false) end
            acabou = x.obj == nil
        end
        if x.b then
            local p, fim = Solo.bloco(s.solo, x.b, x.s, Solo.SACO.subst, dt)
            local servidor = e.pecas and e.pecas['a' .. s.vaga .. 'bloco']
            servidor = servidor and DoesEntityExist(servidor.obj) and servidor.obj or nil
            if x.b.bateu and not x.foi then
                x.foi = GetGameTimer()
                mandar(eu, 'subst', x.qual)
                barulho('bloco')
            end
            if servidor then SetEntityVisible(servidor, fim, false) end
            if fim and (servidor or GetGameTimer() - x.foi > 3500) then
                apagar(x.bloco)
                x.b, x.bloco = nil, nil
                if s.manda == 'subst' then s.manda = nil end
            elseif x.bloco and DoesEntityExist(x.bloco) then   -- eixos do bloco: x tombado, y da bandeja, z; esticados
                local a = math.rad(p[4])
                local o0 = noMundo(0.0, 0.0, 0.0)
                local vx, vy = noMundo(math.cos(a), 0.0, -math.sin(a)) - o0, noMundo(0.0, 1.0, 0.0) - o0
                local vz = noMundo(math.sin(a), 0.0, math.cos(a)) - o0
                local q = noMundo(p[1], p[2], p[3]) - vz * (X.blocoMeio * p[6])
                vx, vy, vz = vx * p[5], vy * p[5], vz * p[6]
                SetEntityMatrix(x.bloco, vy.x, vy.y, vy.z, vx.x, vx.y, vx.z, vz.x, vz.y, vz.z, q.x, q.y, q.z)
            end
            acabou = acabou and not x.b
        end
        if acabou then table.remove(s.saindo, i) end
    end
end

-- um cogumelo sendo puxado (q = onde a mao esta) ou largado (q = nil). true = acabou: assentou de volta na terra, ou foi para a bolsa
local function cogumelo(e, eu, s, p, q, giro, dt)
    if not DoesEntityExist(p.obj) then return true end
    local fato = Solo.arranca(s.solo, p.p, q, dt)
    if fato == 'estalo' then barulho('estalo')
    elseif fato == 'saiu' then   -- saiu da terra: o da terra some (client/cog.lua guarda quais sairam) e quem fica na mao e uma copia
        barulho('raiz')
        local model = e.pecas and e.pecas['a' .. eu.det .. 'm' .. p.j]
        local copia = model and criar(model.m, p.casa, giro + p.g, e.obj)
        SetEntityVisible(p.obj, false, false)
        local pre = 'a' .. eu.det .. 'm'
        e.fora = e.fora or {}
        local f = e.fora[pre] or { n = 0, j = {}, de = e.nVisto and e.nVisto[pre] or K.colheita.mostra }
        e.fora[pre] = f
        f.j[p.j], f.n, f.t = true, f.n + 1, GetGameTimer()
        mandar(eu, 'colher')
        p.obj, p.solto = copia, true
        if not copia then return true end
    elseif fato == 'guardou' then
        apagar(p.obj)
        som('SELECT')
        return true
    end
    local a = p.p
    local solta = a.solto and 0.0 or 1.0   -- fora da terra ele se endireita: o tombo de nascenca fica para tras
    p.tomba = (p.tomba or 1.0) + (solta - (p.tomba or 1.0)) * math.min(1.0, dt * 8.0)
    Drogas.cogTomba(p.obj, giro, p.g, p.tx * p.tomba + math.deg(a.lx), p.ty * p.tomba + math.deg(a.ly), a.sx, a.sz, noMundo(a.px, a.py, a.pz))
    if fato == 'voltou' then
        Drogas.cogTomba(p.obj, giro, p.g, p.tx, p.ty, 1.0, 1.0, p.casa)
        return true
    end
end

-- A mao no mofo. Devolve true enquanto ela esta ocupada com ele (o resto da cena espera).
local function mofoQuadro(e, eu, s, o, d, c, u, aperta, livre, dt)
    local m, cx = mofoDe(e, eu.det), eu.cx or {}
    s.temMofo = m ~= nil and m.quer > 0.0 and not m.tudo and not m.mandou
    if not m then s.arr = nil return false end
    Solo.mofoPasso(m, dt)
    local sob
    if s.temMofo and not s.arr and livre and (cx.passo == 'crescendo' or cx.passo == 'colher') then
        local p = alturaNoRaio(o, d, c.z + XC.terra + 0.015)
        if p then
            local lx, ly = Solo.aqui(p.x, p.y)
            sob = Solo.mofoEm(m, lx, ly)
        end
        if sob and aperta and not s.solto then s.arr = m.t[sob] som() end
    end
    local restam = 0
    for i, t in ipairs(m.t) do
        local q
        if t == s.arr then
            sob = i
            if aperta then   -- o cursor no plano de pe que passa pelo tufo, de frente para a camera
                local v = eu.camPos - c
                local n = math.sqrt(v.x * v.x + v.y * v.y)
                local uc = n > 0.01 and vector3(v.x / n, v.y / n, 0.0) or u
                local casa = noMundo(t.x, t.y, 0.0)
                local den = d.x * uc.x + d.y * uc.y
                local k = math.abs(den) > 0.01 and ((casa.x - o.x) * uc.x + (casa.y - o.y) * uc.y) / den or -1.0
                if k > 0.0 then
                    local w = o + d * k
                    local lx, ly = Solo.aqui(w.x, w.y)
                    t.q = { math.max(-0.60, math.min(0.60, lx)), math.max(-0.35, math.min(0.35, ly)), math.min(0.36, w.z - c.z) }
                end
                q = t.q
            else s.arr, t.q = nil, nil end
        end
        if q or t.k > 0.0 or t.solto then
            if not t.fora then
                local fato = Solo.mofoArranca(s.solo, m, t, q, dt)
                if fato == 'estalo' then barulho('estalo') elseif fato == 'saiu' then barulho('raiz') elseif fato == 'guardou' then som('NAV_UP_DOWN') end
            end
        end
        if not t.solto then restam = restam + 1 end
    end
    if restam == 0 and s.temMofo then   -- o ultimo saiu da terra: o canto esta limpo
        m.mandou, s.temMofo = GetGameTimer(), false
        mandar(eu, 'limpar')
    end
    s.mofoSob = sob
    return s.arr ~= nil or sob ~= nil
end

local function andarQuadro(e, eu, o, d, dt)
    local s = eu.cena
    if not s then s = { p = {}, saindo = {}, volta = {}, vaga = eu.det } eu.cena = s end
    if s.vaga ~= eu.det then return cenaFim(e, eu) end
    local c, giro, u, r = andarBase(e, eu)
    luz(c + u * 0.30 + vector3(0.0, 0.0, 0.60))
    local tem = Solo.quadro(eu.camPos, c, giro)
    soloQuadro(e, eu, s, dt)
    andarDica(eu)
    if s.farto then eu.cenaPasso = _T('Aqui já está molhado · Leve para a parte clara') end
    s.farto = nil
    if eu.cenaPasso then texto(c + vector3(0.0, 0.0, 0.50), eu.cenaPasso, nil, 0.46) end
    -- as pecas que o canteiro pede, enfileiradas na frente da bandeja: cria as que faltam, apaga as que sobraram
    local quer, vivo = andarQuer(eu, s), {}
    for i, q in ipairs(quer) do
        vivo[q.k] = true
        local p = s.p[q.k]
        local casa = c + u * X.perto + r * ((i - (#quer + 1) / 2) * X.lado) + vector3(0.0, 0.0, X.sobe + (q.dz or 0.0))
        if not p then
            p = { q = q, pos = casa }
            s.p[q.k] = p
            p.obj = criar(q.model, casa, giro, e.obj)
        end
        p.q, p.casa = q, casa
        local lx, ly = Solo.aqui(casa.x, casa.y)
        p.aqui = { lx, ly, casa.z - c.z }
        if (q.jeito or q.borr) and not p.s then p.s = { x = lx, y = ly, z = casa.z - c.z } end
    end
    for k, p in pairs(s.p) do
        if not vivo[k] then
            apagar(p.obj)
            s.p[k] = nil
            if s.mao == p then s.mao = nil end
        end
    end
    local aperta = eu.aperta and not eu.noPainel
    local topo = c.z + XC.alto
    local cur = alturaNoRaio(o, d, topo + 0.06)   -- onde a mao anda: um palmo acima da borda da bandeja
    local sobre = cur and naTerra(c, giro, cur, 0.04)
    local meio = vector3(c.x, c.y, topo + 0.01)

    -- peca debaixo do cursor
    local sob, melhor = nil, 9.0
    if not s.mao and not s.puxa and not s.acom then
        for _, p in pairs(s.p) do
            local dist = longeDoRaio(o, d, p.pos + vector3(0.0, 0.0, p.q.meio))
            if dist < (p.q.raio or X.pega) and dist < melhor then sob, melhor = p, dist end
        end
    end
    if sob ~= s.luz then
        if s.luz then Drogas.cliTela.contorno(s.luz.obj, false) end
        if sob then Drogas.cliTela.contorno(sob.obj, true) end
        s.luz = sob
    end
    for _, p in pairs(s.p) do
        texto(p == s.mao and c + u * (X.meia[2] + 0.14) or p.pos + vector3(0.0, 0.0, p.q.meio + 0.15), p.q.nome, p.q.ruim and RUIM or ((p == sob or p == s.mao) and VERDE) or nil)   -- o nome fica sempre a vista; na mao, embaixo da bandeja: em cima ele tampava o passo
    end
    if sob and aperta and not s.solto then s.mao = sob som() end
    local noMofo = not s.solo.vazio and mofoQuadro(e, eu, s, o, d, c, u, aperta, not sob and not s.mao and not s.puxa and not s.acom, dt)

    -- arrastando
    local m = s.mao
    if m then
        local chao = (m.q.jeito or m.q.borr) and alturaNoRaio(o, d, c.z + XC.terra)   -- saco e borrifador: o que cai bate na terra debaixo do cursor
        if chao then
            sobre = naTerra(c, giro, chao, 0.04)
            local lx, ly = Solo.aqui(chao.x, chao.y)
            local alvo = { lx, ly, m.q.borr and 0.27 or sobre and 0.16 or 0.10 }
            local pi, ro, yaw
            if m.q.borr then
                local bx, by = math.max(-X.meia[1], math.min(X.meia[1], lx)), math.max(-X.meia[2], math.min(X.meia[2], ly))
                local farto, saiu = sobre and not s.solo.vazio and Solo.farto(s.solo, bx, by), nil
                pi, ro, saiu, yaw = Solo.borrifador(s.solo, m.s, alvo, sobre, aperta, dt, X.borrifa, not farto and ((eu.bolso or {}).borr or 0) > 0, K.umidade.borrifada)
                s.farto = farto and aperta or nil
                if saiu then mandar(eu, 'borrifar') barulho('spray') end
            else
                if m.q.jeito.inteiro and sobre then alvo[1], alvo[2] = 0.0, 0.0 end   -- o bloco cai no meio
                pi, ro = Solo.saco(s.solo, m.s, alvo, sobre, aperta, dt, m.q.jeito)
                if (m.s.vazao or 0.0) > 0.3 and not m.q.jeito.inteiro and GetGameTimer() > (s.somEm or 0) then s.somEm = GetGameTimer() + 170 barulho('terra') end
                local solta = m.q.jeito.inteiro and m.s.a > m.q.jeito.ate[1] - 6.0
                if solta or (m.s.caiu or 0.0) >= 1.0 then   -- vazio (ou o bloco comecou a escorregar): dali em diante vai sozinho
                    s.manda, s.mandaAte = m.q.acao, GetGameTimer() + 5000
                    s.saindo[#s.saindo + 1] = { obj = m.obj, s = m.s, qual = m.q.qual, b = solta and {} or nil, bloco = solta and criar(cog('substrato'), m.pos, giro, e.obj) or nil }
                    Drogas.cliTela.contorno(m.obj, false)
                    s.p[m.q.k] = nil
                    if s.luz == m then s.luz = nil end
                    if m.q.acao == 'terra' then
                        s.solo.cheio = true
                        mandar(eu, 'terra')
                        if eu.bolso then eu.bolso.terra = math.max(0, (eu.bolso.terra or 1) - 1) end
                    elseif eu.bolso then eu.bolso.sacos = {} end   -- a lista de verdade volta do servidor
                    s.mao, m = nil, nil
                end
            end
            if m then m.pos = posar(m.obj, m.s, pi, ro, giro + (yaw or 0.0)) end
        else
            local quer2 = cur and (cur + vector3(0.0, 0.0, m.q.dz or 0.0)) or m.casa
            m.pos = m.pos + (quer2 - m.pos) * math.min(1.0, dt * 14.0)
            if sobre then anel(meio, 0.16, 0.175, VERDE, 210) end
        end
        if m and not aperta and m.q.med and sobre then   -- medidor: soltou em cima da terra, fica espetado no canto (sai do bolso; puxar devolve)
            local em = GetOffsetFromEntityInWorldCoords(e.obj, XC.medidor[1], -XC.puxa + XC.medidor[2], XC.andares[eu.det] + XC.medidor[3])
            SetEntityCoordsNoOffset(m.obj, em.x, em.y, em.z, false, false, false)
            Drogas.cliTela.contorno(m.obj, false)
            if s.indo then apagar(s.indo.obj) end
            s.indo = { obj = m.obj, ate = GetGameTimer() + 3000 }   -- fica a vista ate o do servidor aparecer no lugar dele
            s.p[m.q.k], s.mao, s.luz, m = nil, nil, nil, nil
            if eu.bolso then eu.bolso.med = false end   -- o bolso de verdade volta do servidor
            mandar(eu, 'medidor')
            som('SELECT')
        end
        if m and not aperta then
            if not m.s then m.pos = m.casa end
            s.mao = nil
        end
    end
    for _, p in pairs(s.p) do
        if p.obj and DoesEntityExist(p.obj) then
            if p.s then   -- solto: volta para o lugar dele, desvirando
                if p ~= s.mao then
                    local pi, ro, _, yaw
                    if p.q.borr then pi, ro, _, yaw = Solo.borrifador(s.solo, p.s, p.aqui, false, false, dt, X.borrifa, false, 0)
                    else pi, ro = Solo.saco(nil, p.s, p.aqui, false, false, dt, p.q.jeito) end
                    p.pos = posar(p.obj, p.s, pi, ro, giro + (yaw or 0.0))
                end
            else
                if p ~= s.mao then p.pos = p.pos + (p.casa - p.pos) * math.min(1.0, dt * 10.0) end
                SetEntityCoordsNoOffset(p.obj, p.pos.x, p.pos.y, p.pos.z, false, false, false)
            end
        end
    end
    saindoQuadro(e, eu, s, giro, dt)
    if tem then
        Solo.desenhar(s.solo)
        local mofo = e.mofo and e.mofo[eu.det]
        if mofo and not s.solo.vazio then Solo.mofoDesenha(mofo, s.mofoSob) end
    end

    local cx = eu.cx or {}
    -- medidor espetado (o de verdade, que todos veem): clicar nele puxa de volta para o bolso
    local espetado = medidorDe(e, eu.det)
    if s.indo and (espetado or GetGameTimer() > s.indo.ate) then apagar(s.indo.obj) s.indo = nil end
    local noMed = espetado and not noMofo and not m and not s.puxa and not s.acom and longeDoRaio(o, d, GetEntityCoords(espetado) + vector3(0.0, 0.0, 0.18)) < 0.08 and espetado or nil
    if noMed ~= s.luzMed then
        if s.luzMed then Drogas.cliTela.contorno(s.luzMed, false) end
        if noMed then Drogas.cliTela.contorno(noMed, true) end
        s.luzMed = noMed
    end
    if noMed then texto(GetEntityCoords(noMed) + vector3(0.0, 0.0, MED_ALTO + 0.09), _T('Clique para tirar'), VERDE) end
    if noMed and aperta and not s.solto then
        mandar(eu, 'tirarmed')   -- o servidor tira a peca e devolve o item (sem espaco no bolso, ele fica)
        som()
        s.solto = true
        return
    end
    -- acomodar: segurar em cima do bloco; o anel enche, verde na hora de soltar (85% a 100% de 3 s = nota 10)
    if cx.passo == 'preparar' and not cx.acom and not m then
        local bloco = vector3(c.x, c.y, c.z + XC.terra + 0.06)
        if not s.acom and aperta and not s.solto and sobre then s.acom = 0.0 end
        if s.acom then
            s.acom = s.acom + dt
            local k = s.acom / X.acom
            local cor = k > 1.0 and RUIM or k >= 0.85 and VERDE or CINZA
            anel(bloco, 0.075, 0.095, { 40, 44, 54 }, 170)
            anel(bloco, 0.075, 0.095, cor, 240, math.min(1.0, k / 1.4))
            if not aperta or k >= 1.4 then
                local nota = k < 0.85 and math.floor(10 * k / 0.85 + 0.5) or k <= 1.0 and 10 or math.max(3, math.floor(10 - (k - 1.0) * 17 + 0.5))
                mandar(eu, 'acomodar', nota)
                som(nota >= 8 and 'SELECT' or 'NAV_UP_DOWN')
                s.acom, cx.acom = nil, true
            end
        elseif sobre then anel(bloco, 0.075, 0.095, PAPEL, 150) end
    end
    -- colher: pegar um cogumelo e puxar para cima
    if cx.passo == 'colher' and not m and not s.acom and not (noMofo and not s.puxa) then
        local pre = 'a' .. eu.det .. 'm'
        local vc = eu.camPos - c   -- o plano de puxar fica de frente para a camera, onde quer que ela esteja
        local nc = math.sqrt(vc.x * vc.x + vc.y * vc.y)
        local uc = nc > 0.01 and vector3(vc.x / nc, vc.y / nc, 0.0) or u
        if not s.puxa then
            local qual, perto = nil, 0.07
            for j = 1, K.colheita.mostra do
                local pc = e.pecas and e.pecas[pre .. j]
                if pc and DoesEntityExist(pc.obj) and IsEntityVisible(pc.obj) then
                    local dist = s.volta[j] and 9.0 or longeDoRaio(o, d, GetEntityCoords(pc.obj) + vector3(0.0, 0.0, 0.06))
                    if dist < perto then qual, perto = j, dist end
                end
            end
            local alvo = qual and e.pecas[pre .. qual].obj or nil
            if alvo ~= s.luzM then
                if s.luzM then Drogas.cliTela.contorno(s.luzM, false) end
                if alvo then Drogas.cliTela.contorno(alvo, true) end
                s.luzM = alvo
            end
            if alvo and aperta and not s.solto then 
                local casa = GetEntityCoords(alvo)
                local lx, ly = Solo.aqui(casa.x, casa.y)
                local _, _, g, _, tx, ty = L.cogTufoPos(qual, eu.det)
                s.puxa = { j = qual, obj = alvo, casa = casa, g = g, tx = tx, ty = ty, p = { x = lx, y = ly, z = casa.z - c.z } }
                Drogas.cliTela.contorno(alvo, false)
                s.luzM = nil
                som()
            end
        else
            local p = s.puxa
            -- o cursor no plano de pe que passa pelo cogumelo, de frente para a camera
            local den = d.x * uc.x + d.y * uc.y
            local t = math.abs(den) > 0.01 and ((p.casa.x - o.x) * uc.x + (p.casa.y - o.y) * uc.y) / den or nil
            if t and t > 0 then
                local w = o + d * t
                local lx, ly = Solo.aqui(w.x, w.y)
                p.q = { math.max(-0.60, math.min(0.60, lx)), math.max(-0.35, math.min(0.35, ly)), math.min(0.36, w.z - c.z) }
            end
            if not aperta or not DoesEntityExist(p.obj) then   -- largou: o que saiu vai para a bolsa, o que nao saiu balanca e assenta
                p.q = nil
                s.volta[p.solto and 'm' .. GetGameTimer() or p.j] = p
                s.puxa = nil
            else cogumelo(e, eu, s, p, p.q, giro, dt) end
        end
    elseif s.luzM then Drogas.cliTela.contorno(s.luzM, false) s.luzM = nil end
    local acabou = {}
    for k, p in pairs(s.volta) do if cogumelo(e, eu, s, p, nil, giro, dt) then acabou[#acabou + 1] = k end end
    for _, k in ipairs(acabou) do s.volta[k] = nil end
    s.solto = aperta and not s.mao and not s.puxa and not s.acom and not s.arr and true or nil
end

function Cena.cantQuadro(e, eu, o, d, dt, pronto)
    rotulos()
    for i = 1, L.cogAndares() do   -- o numero em cima de cada medidor espetado: a umidade so aparece aqui
        local med, n = medidorDe(e, i), eu.ms and eu.ms[i]
        if med and n and IsEntityVisible(med) then
            texto(GetEntityCoords(med) + vector3(0.0, 0.0, MED_ALTO), ('%d%% · %s'):format(n.u, n.nome), n.boa and VERDE or RUIM, eu.det == i and 0.42 or nil)
        end
    end
    if pronto then andarQuadro(e, eu, o, d, dt) else cenaFim(e, eu) end
end
