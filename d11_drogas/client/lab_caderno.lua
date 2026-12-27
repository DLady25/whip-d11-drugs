-- d11_drogas (cliente): caderno do cozinheiro em 3D (spec §26). O caderno abre na frente de quem le; as folhas sao uma textura viva
-- (web/caderno.html); mouse, teclado e o que vai em cada folha ficam em web/caderno.js; as anotacoes sao do servidor (server/lab_caderno.lua).
local W = exports.whip_core
local C = Drogas.Config
local Lab = DrogasLab
local Pose = Drogas.Pose
local X = C.Lab.caderno
local PRE, TXD, RTXD = 'd11_drogas_lab_caderno_', 'd11_drogas_ta_caderno', 'd11_drogas_caderno_viva'
-- medidas do modelo (tools/drogas/caderno.py): folha, altura do miolo, eixo da lombada e formas da folha que vira
local PW, PH, CAPA, MIOLO, PIVO, NK = 0.148, 0.209, 0.0026, 0.0095, 0.0035, 12
local NU, NV = 15, 9   -- pontos de cada folha que vao para a tela saber onde o mouse esta
local L          -- caderno aberto
local saindo     -- o de antes ainda esta descendo
local tela = Whip.padScreen({ buttons = { 'up', 'down', 'a', 'b', 'x' } })   -- o foco do mouse e do controle e daqui
local function nui(m) m.action = 'caderno' SendNUIMessage(m) end

-- ------------------------------------------------------------------ contas: espaco do caderno (x direita, y topo da folha, z para quem le)
local function giraPed(x, y, z) return vector3(L.c * x - L.s * y, L.s * x + L.c * y, z) end
local function dir(x, y, z) return giraPed(x, y * L.ci - z * L.si, y * L.si + z * L.ci) end
local function mundo(x, y, z) return L.b + dir(x, y, z) end
local function ponto(a, b) return a.x * b.x + a.y * b.y + a.z * b.z end
local function camera()   -- eixos da camera
    local f = L.olha - L.camPos
    f = f / #f
    local r = vector3(f.y, -f.x, 0.0)
    r = r / #r
    local u = vector3(r.y * f.z - r.z * f.y, r.z * f.x - r.x * f.z, r.x * f.y - r.y * f.x)
    local ty = math.tan(math.rad(X.cena.fov) / 2)
    return f, r, u, ty, ty * GetAspectRatio(false)
end
local function naTela(p)
    local f, r, u, ty, tx = camera()
    local v = p - L.camPos
    local prof = ponto(v, f)
    return { 0.5 + ponto(v, r) / (prof * tx) / 2, 0.5 - ponto(v, u) / (prof * ty) / 2 }
end
local function cursor()
    local x, y = GetNuiCursorPosition()
    local w, h = GetActiveScreenResolution()
    return x / math.max(1, w), y / math.max(1, h)
end
--- cursor -> ponto do mundo no plano do caderno, `alto` acima dele
local function noPlano(alto)
    local cx, cy = cursor()
    local f, r, u, ty, tx = camera()
    local d = f + r * ((cx * 2 - 1) * tx) + u * ((1 - cy * 2) * ty)
    local n = dir(0.0, 0.0, 1.0)
    local dn = ponto(d, n)
    if dn > -0.05 then return end
    return L.camPos + d * (ponto(L.b + n * alto - L.camPos, n) / dn)
end
local function altura(u) return CAPA + MIOLO * (1 - math.exp(-u / 0.06)) * 1.03 - 0.0016 * u ^ 3 + 0.0006 end
local function telas()   -- onde cada folha e cada peca caiu na tela
    local m = { ev = 'telas', nu = NU, nv = NV }
    for q, l in pairs({ E = -1, D = 1 }) do
        local t = {}
        for i = 0, NU - 1 do
            local u = i / (NU - 1)
            local d = l > 0 and u or 1 - u   -- distancia da lombada
            for j = 0, NV - 1 do t[#t + 1] = naTela(mundo(l * d * PW, PH / 2 - PH * j / (NV - 1), altura(d))) end
        end
        m[q] = t
    end
    local function quadro(x, y, w, h, z1, z2)
        return { naTela(mundo(x - w / 2, y + h / 2, z1)), naTela(mundo(x + w / 2, y + h / 2, z1)), naTela(mundo(x + w / 2, y - h / 2, z2)), naTela(mundo(x - w / 2, y - h / 2, z2)) }
    end
    m.postit = quadro(-PW + 0.031, -PH / 2 - 0.008, 0.050, 0.050, altura(0.8), altura(0.8) + 0.007)
    m.folha = quadro(-PW / 2 - 0.004, 0.010, PW + 0.010, PH + 0.004, CAPA, CAPA)
    m.fita = quadro(0.010, -PH / 2 - 0.022, 0.014, 0.044, CAPA, CAPA - 0.022)
    nui(m)
end

-- ------------------------------------------------------------------ pecas
local function criar(eu, nome)
    local h = joaat(PRE .. nome)
    if not HasModelLoaded(h) then return end
    local o = CreateObjectNoOffset(h, eu.b.x, eu.b.y, eu.b.z, false, false, false)
    SetEntityCollision(o, false, false)
    FreezeEntityPosition(o, true)
    SetEntityVisible(o, false, false)
    local ped = PlayerPedId()
    local int = GetInteriorFromEntity(ped)
    if int ~= 0 then ForceRoomForEntity(o, int, GetRoomKeyFromEntity(ped)) end
    eu.obj[#eu.obj + 1] = o
    return o
end
local function por(o, p, roll, solta)
    SetEntityCoordsNoOffset(o, p.x, p.y, p.z, false, false, false)
    SetEntityRotation(o, X.cena.inclina + (solta or 0.0), roll or 0.0, L.h, 2, false)
end
local function modelos()
    local t = { 'aberto', 'postit', 'folha' }
    for i = 0, NK do t[#t + 1] = ('f%02d'):format(i) t[#t + 1] = ('t%02d'):format(i) end
    return t
end
local function soltar(eu)   -- devolve tudo
    for _, o in ipairs(eu.obj) do if DoesEntityExist(o) then DeleteEntity(o) end end
    eu.obj = {}
    if eu.dui then
        RemoveReplaceTexture(TXD, TXD)
        DestroyDui(eu.dui)
        eu.dui = nil
    end
    SetStreamedTextureDictAsNoLongerNeeded(TXD)
    for _, n in ipairs(modelos()) do SetModelAsNoLongerNeeded(joaat(PRE .. n)) end
    if eu.cam then DestroyCam(eu.cam, false) eu.cam = nil end
end
local function carregar(eu)   -- modelos e a textura viva; false = nao deu
    local ate = GetGameTimer() + 8000
    for _, n in ipairs(modelos()) do
        if not IsModelInCdimage(joaat(PRE .. n)) then return false end
        RequestModel(joaat(PRE .. n))
    end
    for _, n in ipairs(modelos()) do
        while not HasModelLoaded(joaat(PRE .. n)) do
            if L ~= eu or GetGameTimer() > ate then return false end
            Wait(0)
        end
    end
    W:LoadTextureDict(TXD, 3000)
    if L ~= eu or not HasStreamedTextureDictLoaded(TXD) then return false end
    eu.dui = CreateDui(('nui://%s/web/caderno.html'):format(GetCurrentResourceName()), 1536, 2172)
    while not IsDuiAvailable(eu.dui) do
        if L ~= eu or GetGameTimer() > ate then return false end
        Wait(20)
    end
    CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd(RTXD), 'folhas', GetDuiHandle(eu.dui))
    AddReplaceTexture(TXD, TXD, RTXD, 'folhas')
    while not eu.pronto and GetGameTimer() < ate do   -- papeis e letra carregados
        if L ~= eu then return false end
        Wait(20)
    end
    return L == eu
end

-- ------------------------------------------------------------------ a folha que vira. k: 0 = deitada na direita, 1 = na esquerda
local function chegou(k) nui({ ev = 'chegou', k = k }) end
local function folhaEm(v, k)
    local i = math.floor(k * NK + 0.5)
    local o = (v.ir and L.vai or L.volta)[i]
    if v.o ~= o then
        if v.o then SetEntityVisible(v.o, false, false) end
        v.o = o
        if o then SetEntityVisible(o, true, false) end
    end
    v.k = k
    if not o then return end
    local p = mundo(0.0, 0.0, PIVO)
    if v.voa then p = p + dir(0.30 * v.voa, -0.06 * v.voa, 0.16 * v.voa) - vector3(0.0, 0.0, 0.45 * v.voa * v.voa) end
    por(o, p, -180.0 * (k - i / NK) + (v.voa or 0.0) * 40.0)
end
local VIRA = {}
function VIRA.poe(m)
    if L.v and L.v.o then SetEntityVisible(L.v.o, false, false) end
    L.v = { ir = m.ir == true, modo = 'para' }
    folhaEm(L.v, L.v.ir and 0.0 or 1.0)
end
function VIRA.vai(_, fim)
    local v = L.v
    if not v then return end
    v.modo, v.de, v.fim, v.t = 'vai', v.k, fim or (v.ir and 1.0 or 0.0), 0.0
    v.dur = 0.18 + 0.42 * math.abs(v.fim - v.k)
end
function VIRA.mouse()
    if not L.v then return end
    local x, y = cursor()
    L.v.modo, L.v.x, L.v.y = 'mouse', x, y
end
function VIRA.solta()
    local v = L.v
    if not v or v.modo ~= 'mouse' then return end
    local x, y = cursor()
    local foi = v.ir and v.k or 1.0 - v.k
    local clique = math.abs(x - v.x) + math.abs(y - v.y) < 0.025   -- so clicou na ponta: vira inteira
    VIRA.vai(nil, (clique or foi > 0.42) == v.ir and 1.0 or 0.0)
end
function VIRA.arranca()
    if L.v then L.v.modo, L.v.t = 'arranca', 0.0 end
end
function VIRA.tira()
    if L.v and L.v.o then SetEntityVisible(L.v.o, false, false) end
    L.v = nil
end
local function virando(dt)
    local v = L.v
    if v.modo == 'vai' then
        v.t = math.min(1.0, v.t + dt / v.dur)
        folhaEm(v, v.de + (v.fim - v.de) * v.t * v.t * (3 - 2 * v.t))
        if v.t >= 1.0 then v.modo = 'para' chegou(math.floor(v.fim + 0.5)) end
    elseif v.modo == 'mouse' then
        local p = noPlano(PIVO)
        if not p then return end
        local x = ponto(p - L.b, dir(1.0, 0.0, 0.0)) / PW
        local k = math.acos(math.max(-1.0, math.min(1.0, x))) / math.pi
        folhaEm(v, v.k + (k - v.k) * math.min(1.0, dt * 14))
    elseif v.modo == 'arranca' then
        v.t = math.min(1.0, v.t + dt / 0.6)
        v.voa = math.max(0.0, v.t * 1.4 - 0.4) ^ 2
        folhaEm(v, math.min(0.22, v.t * 0.55))
        if v.t >= 1.0 then v.modo = 'para' chegou(1) end
    end
end

-- ------------------------------------------------------------------ post-it ou folha solta na mao
local function mao(dt)
    local m = L.mao
    if m.foi == nil then
        local p = noPlano(0.045)
        if p then m.p = m.p and m.p + (p - m.p) * math.min(1.0, dt * 18) or p end
    else
        m.t = m.t + dt / 0.28
        if m.t >= 1.0 then SetEntityVisible(m.o, false, false) L.mao = nil return end
        m.p = m.foi and m.p + giraPed(-0.75 * dt, -0.35 * dt, -0.75 * dt) or m.p + (m.casa - m.p) * math.min(1.0, dt * 14)   -- guardou, ou volta ao lugar
    end
    if m.p then por(m.o, m.p, 0.0, -6.0) SetEntityVisible(m.o, true, false) end
end

-- ------------------------------------------------------------------ abrir e fechar
local function fechar()
    local eu = L
    if not eu then return end
    L, Lab.caderno = nil, nil
    saindo = eu
    TriggerServerEvent('d11_drogas:cadMao', false)
    tela:close()
    W:SetScreenOpen(false, 'caderno')
    Pose.fim(eu.pose)
    nui({ on = false })
    if eu.cam then RenderScriptCams(false, true, 350, true, true) end
    CreateThread(function()
        local de = GetGameTimer()
        while eu.livro and GetGameTimer() - de < 260 do   -- desce enquanto a camera volta
            local z = ((GetGameTimer() - de) / 260) ^ 2 * 0.30
            for _, o in ipairs(eu.obj) do if DoesEntityExist(o) then local p = GetEntityCoords(o) SetEntityCoordsNoOffset(o, p.x, p.y, p.z - (z - (eu.z or 0.0)), false, false, false) end end
            eu.z = z
            SetEntityLocallyInvisible(PlayerPedId())
            DisableControlAction(0, 199, true) DisableControlAction(0, 200, true)
            Wait(0)
        end
        soltar(eu)
        saindo = nil
        local ate = GetGameTimer() + 300   -- o Esc que fecha nao abre a pausa
        while GetGameTimer() < ate do DisableControlAction(0, 199, true) DisableControlAction(0, 200, true) Wait(0) end
    end)
end
local function mostrar()   -- as folhas ja estao pintadas: o caderno sobe na frente do jogador
    local eu, Z = L, X.cena
    if not eu or eu.livro or not eu.carregou then return end
    eu.livro = criar(eu, 'aberto')
    eu.vai, eu.volta = {}, {}
    for i = 0, NK do eu.vai[i], eu.volta[i] = criar(eu, ('f%02d'):format(i)), criar(eu, ('t%02d'):format(i)) end
    eu.pecas = { postit = criar(eu, 'postit'), folha = criar(eu, 'folha') }
    if not eu.livro then return fechar() end
    eu.cam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA', eu.camPos.x, eu.camPos.y, eu.camPos.z, 0.0, 0.0, 0.0, Z.fov, false, 2)
    PointCamAtCoord(eu.cam, eu.olha.x, eu.olha.y, eu.olha.z)
    SetCamNearClip(eu.cam, 0.05)
    SetCamActive(eu.cam, true)
    RenderScriptCams(true, true, 450, true, true)
    local h = GetClockHours()
    local luz = (GetInteriorFromEntity(PlayerPedId()) ~= 0 or h >= 19 or h < 7) and Z.luz or Z.luz * 0.2   -- no claro quase nada
    local t0, antes, colados, confere = GetGameTimer(), GetGameTimer(), {}, 0
    local lampada = mundo(0.02, 0.10, 0.34)
    while L == eu do
        local agora, ped = GetGameTimer(), PlayerPedId()
        local dt = math.min(0.05, (agora - antes) / 1000)
        antes = agora
        SetEntityLocallyInvisible(ped)
        if agora > confere then   -- o que esta preso no corpo some junto, so aqui
            confere, colados = agora + 300, {}
            for _, o in ipairs(GetGamePool('CObject')) do if IsEntityAttachedToEntity(o, ped) then colados[#colados + 1] = o end end
        end
        for _, o in ipairs(colados) do if DoesEntityExist(o) then SetEntityLocallyInvisible(o) end end
        DrawLightWithRange(lampada.x, lampada.y, lampada.z, 255, 236, 206, 1.1, luz)
        if not eu.subiu then
            local t = math.min(1.0, (agora - t0) / 420)
            local e = (1 - t) ^ 3
            por(eu.livro, eu.b + giraPed(0.0, -0.05 * e, -0.26 * e), 0.0, -22.0 * e)
            SetEntityVisible(eu.livro, true, false)
            if t >= 1.0 then eu.subiu = true telas() end
        end
        if eu.v then virando(dt) end
        if eu.mao then mao(dt) end
        Wait(0)
    end
end
--- Usou pela mochila: fecha o inventario antes, senao ele fica na frente e leva o mouse junto quando fecha depois.
local guardando = false
local function guardarMochila()   -- false = ja tem outro abrir esperando
    if guardando then return false end
    if not W:IsInventoryOpen() then return true end
    guardando = true
    W:CloseInventory()
    local ate = GetGameTimer() + 1500
    while W:IsInventoryOpen() and GetGameTimer() < ate do Wait(50) end
    Wait(150)   -- o foco da NUI solta no quadro seguinte
    guardando = false
    return true
end
local function abrir(d)
    if L or Lab.eu or not Pose.livre() or not guardarMochila() then return end
    if L or Lab.eu or not Pose.livre() then return end   -- chegou depois de fechar, ou no meio de uma cena
    local ped, Z = PlayerPedId(), X.cena
    local h, inc = GetEntityHeading(ped), math.rad(Z.inclina)
    local eu = { obj = {}, h = h, c = math.cos(math.rad(h)), s = math.sin(math.rad(h)), ci = math.cos(inc), si = math.sin(inc) }
    L, Lab.caderno = eu, true
    eu.b = GetEntityCoords(ped) + giraPed(0.0, Z.frente, Z.alto)
    eu.camPos = eu.b + giraPed(Z.cam[1], Z.cam[2], Z.cam[3])
    eu.olha = eu.b + giraPed(Z.olha[1], Z.olha[2], Z.olha[3])
    W:SetScreenOpen(true, 'caderno')
    eu.pose = Pose.comecar(nil, X.anim, 49)
    TriggerServerEvent('d11_drogas:cadMao', true)
    nui({ on = true, abriu = true, pad = tela:open(), cad = d.cad, notas = d.notas, livres = d.livres, folhas = d.folhas, limite = { linhas = X.linhas, texto = X.texto, livres = X.livres, nome = X.letras } })
    CreateThread(function()   -- caiu, foi algemado ou fechou de outro jeito: nao deixa o mouse preso
        while L == eu do
            DisableControlAction(0, 199, true) DisableControlAction(0, 200, true)
            if Pose.impedido() then return fechar() end
            Wait(0)
        end
    end)
    CreateThread(function()
        while saindo do Wait(0) end
        if L ~= eu then return end
        if carregar(eu) then eu.carregou = true return nui({ ev = 'pronto' }) end
        if L ~= eu then if saindo ~= eu then soltar(eu) end return end
        W:Notify(_T('O caderno não abriu. Tente de novo.'), 'error')
        fechar()
    end)
end
RegisterNetEvent('d11_drogas:caderno', function(d)
    if type(d) ~= 'table' then return fechar() end
    if not L then if d.abre then abrir(d) end return end
    nui({ on = true, cad = d.cad, notas = d.notas, livres = d.livres, folhas = d.folhas, ir = d.ir })
end)

RegisterNUICallback('cadFolha', function(m, cb)   -- da textura viva
    cb({})
    if not L or type(m) ~= 'table' then return end
    if m.pronto then L.pronto = true elseif m.pintou then nui({ ev = 'pintou', id = m.pintou }) end
end)
local ACOES = { seguir = true, nome = true, riscar = true, copiar = true, texto = true, nova = true, livre = true, tirar = true }
RegisterNUICallback('caderno', function(m, cb)
    cb({})
    if type(m) ~= 'table' then return end
    if m.acao then   -- vale tambem logo depois de fechar: o texto escrito por ultimo. O servidor confere se o caderno e dele.
        local id = math.tointeger(tonumber(m.id))
        if ACOES[m.acao] and id and type(m.cad) == 'string' then TriggerServerEvent('d11_drogas:cadAcao', m.cad, m.acao, id, m.txt ~= nil and m.txt ~= '' and tostring(m.txt) or '-') end
        return
    end
    if not L then return end
    if m.sair then return fechar() end
    if m.digita ~= nil then return tela:typing(m.digita == true) end
    if type(m.folha) == 'string' then if L.dui then SendDuiMessage(L.dui, m.folha) end return end
    if m.mostra then return CreateThread(mostrar) end
    if m.telas then if L.subiu then telas() end return end
    if m.vira and L.vai and VIRA[m.vira] then return VIRA[m.vira](m) end
    if m.pega and L.pecas and L.pecas[m.pega] then
        if L.mao then SetEntityVisible(L.mao.o, false, false) end
        L.mao = { o = L.pecas[m.pega], casa = mundo(m.pega == 'postit' and -PW + 0.031 or -PW / 2, m.pega == 'postit' and -PH / 2 - 0.008 or 0.0, 0.012) }
    elseif m.larga ~= nil and L.mao then
        L.mao.foi, L.mao.t = m.larga == true and L.mao.p ~= nil, L.mao.p and 0.0 or 1.0
    end
end)
AddEventHandler('whip_core:player:died', fechar)
AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    local eu = L or saindo
    if L then tela:close() W:SetScreenOpen(false, 'caderno') end
    if eu then RenderScriptCams(false, false, 0, true, true) soltar(eu) end
end)
