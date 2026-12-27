-- Vitrine de props (so local, nada em rede): cada grupo vira uma fileira na frente do admin, com o nome do modelo
-- escrito em cima. Rodar /drogasprops de novo apaga tudo.
local C = Drogas.Config
local criados = {}   -- { ent, label, grupo }
local ligada = false

local function apagar()
    for _, c in ipairs(criados) do
        if DoesEntityExist(c.ent) then DeleteEntity(c.ent) end
    end
    criados = {}
    ligada = false
end

local function carregar(model)
    local hash = joaat(model)
    if not IsModelInCdimage(hash) then return nil end
    RequestModel(hash)
    local limite = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < limite do Wait(0) end
    return HasModelLoaded(hash) and hash or nil
end

local function texto3d(pos, linha1, linha2)
    local ok, x, y = GetScreenCoordFromWorldCoord(pos.x, pos.y, pos.z)
    if not ok then return end
    SetTextFont(4); SetTextScale(0.0, 0.30); SetTextCentre(true); SetTextOutline()
    SetTextColour(255, 255, 255, 230)
    BeginTextCommandDisplayText('STRING'); AddTextComponentSubstringPlayerName(linha1); EndTextCommandDisplayText(x, y)
    if linha2 then
        SetTextFont(4); SetTextScale(0.0, 0.24); SetTextCentre(true); SetTextOutline()
        SetTextColour(120, 220, 160, 220)
        BeginTextCommandDisplayText('STRING'); AddTextComponentSubstringPlayerName(linha2); EndTextCommandDisplayText(x, y + 0.022)
    end
end

-- 'd11_drogas_pe_f7_blue|sf' = a planta com esses cortes (letras do d.k em shared/config.lua) -> corpo + camadas
local function partes(nome)
    local model, k = nome:match('^([^|]+)|?(.*)$')
    local sexo, i = model:match('^d11_drogas_pe_([fm])(%d)')
    if not sexo then return { model } end
    local suf, quais = Drogas.camadas({ i = tonumber(i), o = sexo == 'm', k = k })
    local t = { model .. suf }
    for _, c in ipairs(quais) do t[#t + 1] = model .. '_k' .. c end
    return t
end

local function montar(lista, vao)
    vao = vao or 1.4
    local ped = PlayerPedId()
    local base = GetEntityCoords(ped)
    local frente = GetEntityForwardVector(ped)
    local direita = vector3(frente.y, -frente.x, 0.0)
    local faltando = {}
    for g, grupo in ipairs(lista or DrogasVitrine) do
        local linha = base + frente * (2.5 + (g - 1) * math.max(2.2, vao))
        local n = #grupo.props
        for i, model in ipairs(grupo.props) do
            local pos = linha + direita * ((i - (n + 1) / 2) * vao)
            local pecas = partes(model)
            local hash = carregar(pecas[1])
            if hash then
                local ent = CreateObjectNoOffset(hash, pos.x, pos.y, pos.z + 0.5, false, false, false)
                SetEntityHeading(ent, GetEntityHeading(ped) + 180.0)
                PlaceObjectOnGroundProperly(ent)
                if model:find('d11_drogas_galho', 1, true) then local p = GetEntityCoords(ent) SetEntityCoordsNoOffset(ent, p.x, p.y, linha.z + 0.6, false, false, false) end
                FreezeEntityPosition(ent, true)
                SetEntityCollision(ent, false, false)
                SetModelAsNoLongerNeeded(hash)
                criados[#criados + 1] = { ent = ent, label = model, grupo = (i == 1) and grupo.grupo or nil }
                local p = GetEntityCoords(ent)
                for k = 2, #pecas do
                    local x = carregar(pecas[k])
                    local o = x and CreateObjectNoOffset(x, p.x, p.y, p.z, false, false, false)
                    if o then
                        SetEntityHeading(o, GetEntityHeading(ped) + 180.0)
                        FreezeEntityPosition(o, true)
                        SetEntityCollision(o, false, false)
                        SetModelAsNoLongerNeeded(x)
                        criados[#criados + 1] = { ent = o }
                    else faltando[#faltando + 1] = pecas[k] end
                end
            else
                faltando[#faltando + 1] = model
            end
        end
    end
    ligada = true
    if #faltando > 0 then
        print(('[d11_drogas] vitrine: %d modelos nao carregaram: %s'):format(#faltando, table.concat(faltando, ', ')))
    end
    CreateThread(function()
        while ligada do
            local me = GetEntityCoords(PlayerPedId())
            for _, c in ipairs(criados) do
                if c.label and DoesEntityExist(c.ent) then
                    local p = GetEntityCoords(c.ent)
                    if #(p - me) < 14.0 then
                        local _, maxv = GetModelDimensions(GetEntityModel(c.ent))
                        texto3d(vector3(p.x, p.y, p.z + maxv.z + 0.25), c.label, c.grupo)
                    end
                end
            end
            Wait(0)
        end
    end)
end

RegisterNetEvent('d11_drogas:vitrine', function()
    if ligada then apagar() else montar() end
end)

-- /drogasplanta [cor]: a planta em todas as fases, macho, problemas, cepas e pecas; quantas = so maduras, em fileiras de 5, para ver o peso
RegisterNetEvent('d11_drogas:compara', function(quantas, cor)
    if ligada then apagar() return end
    local M, cores, lista = Drogas.modeloPlanta, {}, {}
    for _, k in ipairs(C.CepaOrdem) do cores[#cores + 1] = C.Cepas[k].cor end
    if quantas then
        for i = 0, quantas - 1 do
            local g = i // 5 + 1
            lista[g] = lista[g] or { props = {} }
            table.insert(lista[g].props, M(cores[i % 5 + 1], 7))
        end
        montar(lista, 1.6)
        return
    end
    cor = cor or 'natur'
    local fases, cepas, pecas = {}, {}, { C.Props.vaso }
    for i = 1, 7 do fases[i] = M(cor, i) end
    for i, c in ipairs(cores) do cepas[i] = M(c, 7) end
    for _, x in ipairs({ 'folha_' .. cor, 'flor_' .. cor, 'galho_' .. cor .. '_fresco', 'galho_' .. cor .. '_seco' }) do pecas[#pecas + 1] = 'd11_drogas_' .. x end
    montar({
        { grupo = 'pecas', props = pecas },
        { grupo = 'femea, fase por fase', props = fases },
        { grupo = 'cortes: podada, sem ponta, desfolhada, colhendo', props = { M(cor, 3) .. '|s', M(cor, 4) .. '|s', M(cor, 5) .. '|st', M(cor, 7) .. '|st', M(cor, 7) .. '|stf',
            M(cor, 7) .. '|stfn0', M(cor, 7) .. '|stfn01', M(cor, 7) .. '|stfn012' } },
        { grupo = 'macho e mortas', props = { M(cor, 5, true), M(cor, 6, true), C.Props.morta[1][1], C.Props.morta[2][1] } },
        { grupo = 'grave', props = { M(cor, 6, false, 'seca'), M(cor, 6, false, 'encharcado'), M(cor, 6, false, 'praga'), M(cor, 6, false, 'semluz') } },
        { grupo = 'cepas', props = cepas },
    }, 2.0)
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() then apagar() end
end)

-- /drogasfps: plantas de mentira no MESMO caminho das de verdade (evento d11_drogas:mundo -> client/main.lua: cova, camadas, prompt, terra), so aqui.
-- O numero delas nao existe no servidor: nao regam, nao colhem e nao salvam.
local Fps = { BASE = 900000, FICA = 300000, vez = 0, ids = {} }
function Fps.tirar()
    if #Fps.ids == 0 then return end
    local p = {}
    for _, id in ipairs(Fps.ids) do p[id] = false end
    Fps.ids = {}
    TriggerEvent('d11_drogas:mundo', { p = p })
end
function Fps.medir(seg)   -- FPS medio e o quadro mais demorado (ms)
    local ini, n, pior, antes = GetGameTimer(), 0, 0, GetGameTimer()
    while GetGameTimer() - ini < seg * 1000 do
        Wait(0)
        local t = GetGameTimer()
        n, pior, antes = n + 1, math.max(pior, t - antes), t
    end
    return n * 1000 / (GetGameTimer() - ini), pior
end
function Fps.carregou(limite)   -- espera os objetos pararem de nascer
    local ate, n, parado = GetGameTimer() + limite, -1, 0
    while GetGameTimer() < ate and parado < 4 do
        Wait(500)
        local x = #GetGamePool('CObject')
        parado = x == n and parado + 1 or 0
        n = x
    end
end
function Fps.plantar(n)   -- fileiras de 5 na frente, 1,6 m entre elas, todas as cepas
    local ped, p = PlayerPedId(), {}
    local base, frente, h = GetEntityCoords(ped), GetEntityForwardVector(ped), GetEntityHeading(ped)
    for i = 0, n - 1 do
        local a, l = 3.0 + (i // 5) * 1.6, (i % 5 - 2) * 1.6
        local x, y = base.x + frente.x * a + frente.y * l, base.y + frente.y * a - frente.x * l
        local ok, z = GetGroundZFor_3dCoord(x, y, base.z + 1.5, false)
        local id = tostring(Fps.BASE + i)
        Fps.ids[#Fps.ids + 1] = id
        p[id] = { x = x, y = y, z = ok and z or base.z - 1.0, h = (h + i * 47.0) % 360.0, c = C.Cepas[C.CepaOrdem[i % #C.CepaOrdem + 1]].cor, i = #C.Props.alt, s = 1.0, a = 2, m = false }
    end
    TriggerEvent('d11_drogas:mundo', { p = p })
end
RegisterNetEvent('d11_drogas:fps', function(n)
    local W = exports.whip_core
    Fps.vez = Fps.vez + 1
    local eu = Fps.vez
    local tinha = #Fps.ids > 0
    Fps.tirar()
    if n == 0 then return W:Notify(_T('Plantas de teste retiradas.'), 'info') end
    W:Notify(_T('Medindo o FPS sem as plantas. Fique parado, olhando para a frente.'), 'info')
    Wait(tinha and 4000 or 1500)
    local f0, p0 = Fps.medir(5)
    if Fps.vez ~= eu then return end
    Fps.plantar(n)
    Fps.carregou(30000)
    if Fps.vez ~= eu then return end
    W:Notify(_T('Medindo com %d plantas. Continue parado.'):format(n), 'info')
    local f1, p1 = Fps.medir(5)
    if Fps.vez ~= eu then return end
    local txt = _T('%d plantas: de %d para %d FPS. Pior quadro: de %d para %d ms.'):format(n, math.floor(f0 + 0.5), math.floor(f1 + 0.5), p0, p1)
    W:Notify(txt, f1 >= f0 * 0.85 and 'success' or 'warning')
    TriggerEvent('chat:addMessage', { args = { 'd11_drogas', txt } })
    print('[d11_drogas] ' .. txt)
    SetTimeout(Fps.FICA, function() if Fps.vez == eu then Fps.tirar() end end)
end)
