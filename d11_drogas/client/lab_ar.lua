-- d11_drogas (cliente): o ar do lab (spec docs/SPEC-DROGAS-NIVEL2-LAB.md §3.1, §6.1 e §14). Area de cheiro no chao (rosa, como a
-- grade do desumidificador: so aparece olhando para o exaustor ou levando o duto dele; pedido do D11, 2026-12-23), vapor saindo pela janela, e o prompt
-- "Passar o duto pela janela" nas janelas das casas do d11_casas enquanto o jogador leva a ponta. Quem decide tudo e o servidor
-- (server/lab_ar.lua).
local W = exports.whip_core
local C, L = Drogas.Config, Drogas.L
local D = C.Lab.duto
local Lab = DrogasLab

Lab.duto = nil   -- id do exaustor cujo duto esta na minha mao
RegisterNetEvent('d11_drogas:duto', function(on, id) Lab.duto = on == true and id or nil end)

-- ------------------------------------------------------------------ janelas (o mesmo arquivo que o d11_cortinas le)
local janelas = nil   -- [id] = { p = vector3 (prompt), f = vector3 (ponta fora), h }
local function lerJanelas()
    janelas = {}
    local ok, lista = pcall(json.decode, LoadResourceFile('d11_casas', 'casas/lista.json') or '[]')
    for _, nome in ipairs(ok and type(lista) == 'table' and lista or {}) do
        local okC, c = pcall(json.decode, LoadResourceFile('d11_casas', ('casas/%s_casa.json'):format(nome)) or 'null')
        if okC and type(c) == 'table' and type(c.cortinas) == 'table' then
            for _, j in ipairs(c.cortinas) do
                if type(j.origem) == 'table' then
                    local px, py, pz, fx, fy, fz, h = L.labJanela(j)
                    janelas[c.casa .. ':' .. tostring(j.id)] = { p = vector3(px, py, pz), f = vector3(fx, fy, fz), h = h }
                end
            end
        end
    end
    for casa, js in pairs(C.Lab.janelasWhip or {}) do   -- casas do WHIP (shared/lab_janelas.lua)
        for i, w in ipairs(js) do
            local px, py, pz, fx, fy, fz, h = L.labJanelaWhip(w)
            janelas[casa .. ':' .. i] = { p = vector3(px, py, pz), f = vector3(fx, fy, fz), h = h }
        end
    end
end

-- janelas ja com duto (o que o servidor publica do exaustor: k.j)
local function usadas()
    local t = {}
    for _, e in pairs(Lab.equips()) do
        if e.t == 'lab_exaustor' and e.k and e.k.j then t[e.k.j] = true end
    end
    return t
end

-- um prompt por janela perto, so enquanto leva o duto
local postas = {}
local function tirar(jid) pcall(function() W:RemoveAction('d11_drogas_janela_' .. jid:gsub('[^%w_]', '_')) end) postas[jid] = nil end
local function por(jid, j)
    W:AddAction(D11Anchor.look({
        id = 'd11_drogas_janela_' .. jid:gsub('[^%w_]', '_'), at = { coords = j.p, heading = j.h }, reach = D.alcance,
        label = _T('Janela'), icon = 'search', group = 'd11_drogas',
        canInteract = function() return Lab.duto ~= nil end,
        options = { { id = 'duto', label = _T('Passar o duto pela janela'), icon = 'hands', holdMs = 600,
            canInteract = function() return Lab.duto ~= nil and not usadas()[jid] end,
            onSelect = function() TriggerServerEvent('d11_drogas:labJanela', jid) end } },
    }))
    postas[jid] = true
end
CreateThread(function()
    while true do
        if Lab.duto then
            if not janelas then lerJanelas() end
            local pos = GetEntityCoords(PlayerPedId())
            local quer = {}
            for jid, j in pairs(janelas) do if #(pos - j.p) < 12.0 then quer[jid] = j end end
            for jid in pairs(postas) do if not quer[jid] then tirar(jid) end end
            for jid, j in pairs(quer) do if not postas[jid] then por(jid, j) end end
            Wait(500)
        else
            for jid in pairs(postas) do tirar(jid) end
            Wait(1000)
        end
    end
end)

-- ------------------------------------------------------------------ largar a ponta em qualquer lugar: mira e aperta G
local function mirado()   -- o ponto que a camera olha, ate D.largar m do jogador; no ar, cai no chao embaixo dele -> ponto, normal
    local ped = PlayerPedId()
    local p, r = GetFinalRenderedCamCoord(), GetFinalRenderedCamRot(2)
    local rx, rz = math.rad(r.x), math.rad(r.z)
    local dir = vector3(-math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx))
    local eu = GetEntityCoords(ped)
    local f = p + dir * (#(p - eu) + D.largar)
    local _, bateu, c, n, ent = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(p.x, p.y, p.z, f.x, f.y, f.z, 1 + 16, ped, 7))
    if bateu == 1 or bateu == true then
        -- em objeto solto so vale a parte de cima (tampo de mesa): no lado de um poste ou guarda-sol a ponta ficava presa no ar (D11, 2026-12-26)
        local solto = ent and ent ~= 0 and GetEntityType(ent) ~= 0
        if #(c - eu) <= D.largar and (not solto or n.z > 0.7) then return c + n * 0.06 end
    end
    local alvo = eu + vector3(dir.x, dir.y, 0.0) * 0.8
    local _, chao, g = GetShapeTestResult(StartExpensiveSynchronousShapeTestLosProbe(alvo.x, alvo.y, alvo.z + 0.3, alvo.x, alvo.y, alvo.z - 2.0, 1 + 16, ped, 7))
    if chao == 1 or chao == true then return g + vector3(0.0, 0.0, 0.08) end
end
CreateThread(function()
    local aviso = false
    while true do
        if Lab.duto and not Lab.eu then
            if not aviso then aviso = true SendNUIMessage({ action = 'labq', on = true, nome = false, guia = { { 'G', _T('Deixar a ponta aqui') } } }) end
            local c = mirado()
            if c then
                DrawMarker(28, c.x, c.y, c.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.07, 0.07, 0.07, 255, 105, 180, 170, false, false, 2, false, nil, nil, false)
                DisableControlAction(0, 47, true)
                if IsDisabledControlJustPressed(0, 47) then
                    TriggerServerEvent('d11_drogas:labPonta', c.x + 0.0, c.y + 0.0, c.z + 0.0, Drogas.cliCoberto(c) and 1 or 0)
                    Wait(600)
                end
            end
            Wait(0)
        else
            if aviso then aviso = false if not Lab.eu then SendNUIMessage({ action = 'labq', on = false }) end end
            Wait(300)
        end
    end
end)

-- ------------------------------------------------------------------ exaustor: pecas e prompts (chamados pelo client/lab.lua)
function Lab.pecasExaustor(e, d, peca)
    peca(e, 'filtro', d.k and d.k.fi and C.Equip.lab_exaustor.filtro or nil, D.filtroPeca)
end
function Lab.opcoesExaustor(id, equipDe)
    local function k() local e = equipDe() return e and e.k or {} end
    local function meu() return Lab.duto ~= nil and tonumber(Lab.duto) == tonumber(id) end
    local function mandar(acao) TriggerServerEvent('d11_drogas:lab', tonumber(id), acao) end
    return {
        { id = 'ligar', label = _T('Ligar'), icon = 'power', holdMs = 0, canInteract = function() return not k().on end, onSelect = function() mandar('ventilar') end },
        { id = 'desligar', label = _T('Desligar'), icon = 'power', holdMs = 0, canInteract = function() return k().on == true end, onSelect = function() mandar('ventilar') end },
        { id = 'filtro', label = _T('Pôr filtro'), icon = 'hands', holdMs = 600, canInteract = function() return not k().fi end, onSelect = function() mandar('filtro') end },
        { id = 'pegar', label = _T('Pegar a ponta do duto'), icon = 'rope', holdMs = 0, canInteract = function() return Lab.duto == nil and not k().j end, onSelect = function() mandar('duto') end },
        { id = 'guardar', label = _T('Guardar o duto'), icon = 'rope', holdMs = 0, canInteract = meu, onSelect = function() mandar('duto') end },
        { id = 'tirar', label = _T('Tirar o duto da janela'), icon = 'rope', holdMs = 800, canInteract = function() return k().j ~= nil end, onSelect = function() mandar('duto') end },
    }
end

-- ------------------------------------------------------------------ cheiro: grade no chao e vapor do lado de fora
local cheiro = {}
AddStateBagChangeHandler('d11DrogasCheiro', 'global', function(_, _, v) cheiro = type(v) == 'table' and v or {} end)
CreateThread(function() Wait(1000) cheiro = GlobalState.d11DrogasCheiro or {} end)

function Lab.cheiro() return cheiro end   -- client/lab_vapor.lua

local grades = {}
-- o exaustor que estou olhando, ou o do duto na minha mao -> id, equipamento
local function exaustorOlhado()
    local id = Lab.duto and tostring(Lab.duto)
    if not id then
        local c = Drogas.cliCartao()
        if not c or c:sub(1, 5) ~= 'equip' then return nil end
        id = c:sub(6)
    end
    local e = Lab.equips()[id]
    if e and e.t == 'lab_exaustor' and e.obj and DoesEntityExist(e.obj) then return tonumber(id), e end
end
-- as areas dele: o cheiro de verdade das fontes que ele pega; sem cheiro agora, a area que uma leva comum teria
local function areasDe(id, e)
    local t, tem = {}, false
    for k, f in pairs(cheiro) do if f.ex == id then t[k], tem = { c = vector3(f.x, f.y, f.z), r = f.r }, true end end
    if not tem then
        local k = e.k or {}
        if k.on and k.j and not janelas then lerJanelas() end
        local j = k.on and (k.j and janelas[k.j] or k.p and { f = vector3(k.p[1], k.p[2], k.p[3]) })
        t['ex' .. id] = { c = j and j.f or GetEntityCoords(e.obj), r = C.Lab.cheiro.mostra * L.labExaustor(k.on, k.fi) }
    end
    return t
end
CreateThread(function()
    local G = Drogas.cliGrade
    while true do
        local id, e = exaustorOlhado()
        local areas = id and areasDe(id, e) or {}
        for k, a in pairs(areas) do
            local g = grades[k] or { obj = 0 }
            grades[k] = g
            local chave = ('%d:%.1f:%.1f'):format(math.floor(a.r * 2), a.c.x, a.c.y)   -- refaz quando o raio muda meio metro ou a fonte muda de lugar
            if (not g.grade or g.grade.k ~= chave) and not g.medindo then G.medir(g, math.max(0.5, a.r), a.c, chave) end
            if g.grade then G.desenhar(g.grade, 255, 90, 170) end
        end
        for k in pairs(grades) do if not areas[k] then grades[k] = nil end end
        Wait(id and 0 or 300)
    end
end)
-- ------------------------------------------------------------------ bocal na ponta do duto
-- O duto e uma corda do whip_rope e terminava na tampa redonda do ultimo gomo. Aqui o bocal (d11_drogas_lab_exaustor_ponta: origem onde a corda
-- termina, boca para +Y) fica no ultimo no da corda, virado para onde o duto chega. k.c = id da corda, publicado pelo servidor. Vale na mao tambem.
local BOCAL = joaat('d11_drogas_lab_exaustor_ponta')
local bocais = {}   -- [id do exaustor] = { obj, n = nos da corda, ate = quando contar de novo }
local function tirarBocal(id)
    local b = bocais[id]
    if b and b.obj and DoesEntityExist(b.obj) then DeleteEntity(b.obj) end
    bocais[id] = nil
end
CreateThread(function()
    while true do
        local perto, tem = false, GetResourceState('whip_rope') == 'started'
        local t = GetGameTimer()
        for id, e in pairs(Lab.equips()) do
            local c = tem and e.t == 'lab_exaustor' and e.k and e.k.c
            local b = bocais[id]
            if c and (not b or b.c ~= c or t >= b.ate) then
                local ok, st = pcall(function() return exports.whip_rope:GetRopeState(c) end)
                local n = ok and type(st) == 'table' and tonumber(st.nodes) or 0
                if n >= 2 then
                    b = b or {}
                    b.c, b.n, b.ate = c, n, t + 500
                    bocais[id] = b
                else
                    tirarBocal(id)
                    b = nil
                end
            elseif not c then
                tirarBocal(id)
                b = nil
            end
            if b then
                local ok, p, q = pcall(function() return exports.whip_rope:GetRopeNode(c, b.n), exports.whip_rope:GetRopeNode(c, b.n - 1) end)
                if ok and type(p) == 'table' and type(q) == 'table' then
                    perto = true
                    if not b.obj or not DoesEntityExist(b.obj) then
                        RequestModel(BOCAL)
                        if HasModelLoaded(BOCAL) then
                            b.obj = CreateObjectNoOffset(BOCAL, p.x, p.y, p.z, false, false, false)
                            SetEntityCollision(b.obj, false, false)
                            FreezeEntityPosition(b.obj, true)
                            SetModelAsNoLongerNeeded(BOCAL)
                        end
                    end
                    if b.obj and DoesEntityExist(b.obj) then
                        local d = vector3(p.x - q.x, p.y - q.y, p.z - q.z)
                        local m = #d
                        if m > 0.001 then
                            d = d / m
                            SetEntityCoordsNoOffset(b.obj, p.x, p.y, p.z, false, false, false)
                            SetEntityRotation(b.obj, math.deg(math.asin(math.max(-1.0, math.min(1.0, d.z)))), 0.0, math.deg(math.atan(-d.x, d.y)), 2, false)
                        end
                        local int = GetInteriorAtCoords(p.x, p.y, p.z)   -- dentro de MLO um prop de script nasce como "rua" e some
                        if int ~= b.int then
                            b.int = int
                            if int ~= 0 and e.obj and DoesEntityExist(e.obj) and GetInteriorFromEntity(e.obj) == int then ForceRoomForEntity(b.obj, int, GetRoomKeyFromEntity(e.obj)) end
                        end
                    end
                else
                    tirarBocal(id)
                end
            end
        end
        for id in pairs(bocais) do if not Lab.equips()[id] then tirarBocal(id) end end
        Wait(perto and 0 or 500)
    end
end)
AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for id in pairs(bocais) do tirarBocal(id) end
end)
-- a fumaca, dentro ou saindo pela janela: client/lab_fumaca.lua

AddEventHandler('onResourceStop', function(r)
    if r ~= GetCurrentResourceName() then return end
    for jid in pairs(postas) do tirar(jid) end
end)
