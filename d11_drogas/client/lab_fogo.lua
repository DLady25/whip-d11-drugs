-- d11_drogas (cliente): o post-it da receita (D11, 2026-12-23). O fogo e o fogareiro: client/lab_destila.lua.
local W = exports.whip_core
local Lab = DrogasLab

-- ------------------------------------------------------------------ post-it da receita, abaixo do radar. Usar o papel de novo guarda.
local P = nil   -- { qual, r, item }: item = o papel que tem que continuar no bolso (false = nenhum)
RegisterNetEvent('d11_drogas:postit', function(qual, r, item)
    if (P and P.qual == qual) or type(r) ~= 'table' then P = nil return end
    local p = { qual = qual, r = r, item = item }
    P = p
    CreateThread(function()
        local visto, confere = nil, GetGameTimer() + 3000
        while P == p do
            local mostra = not IsPauseMenuActive() and not W:IsInventoryOpen() and not Lab.caderno
            if mostra ~= visto then visto = mostra SendNUIMessage({ action = 'postit', on = mostra, r = mostra and p.r or nil }) end
            if p.item and GetGameTimer() > confere then   -- jogou o papel fora: some
                confere = GetGameTimer() + 3000
                if (tonumber((W:GetItemCount(p.item))) or 0) < 1 then P = nil break end
            end
            Wait(250)
        end
        if not P then SendNUIMessage({ action = 'postit', on = false }) end
    end)
end)
