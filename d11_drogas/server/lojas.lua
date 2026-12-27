-- d11_drogas (servidor): as lojas de insumos (shared/lojas.lua), lojas normais do WHIP com o vendedor dele. O WHIP cuida do NPC, do prompt e da tela.
-- A mesma declaracao nao mexe em nada: preco e lugar mudados no painel do WHIP (/whip) ficam. Mudou no arquivo: vale o arquivo.
local W, C = exports.whip_core, Drogas.Config
local function chave(id) return 'd11_drogas_loja_' .. id end

--- Cria as ligadas e apaga as desligadas (so as que este resource criou).
function Drogas.lojasAcertar()
    for id in pairs(C.Lojas.lista) do
        local ok, why
        if Drogas.lojaLigada(id) then ok, why = W:EnsureShop(chave(id), Drogas.loja(id))
        else
            local tem = W:GetShop({ key = chave(id) })
            ok = true
            if tem then ok, why = W:DeleteShop(tem.shopId) end
        end
        if not ok then print(('[d11_drogas] loja %s: %s'):format(id, tostring(why))) end
    end
end
Whip.register(function() CreateThread(Drogas.lojasAcertar) end)

--- /drogasloja weed | cogumelos | lab: leva o admin ate o vendedor (teste)
RegisterCommand('drogasloja', function(src, args)
    if src == 0 or not IsPlayerAceAllowed(src, C.Admin) then return end
    local loja = C.Lojas.lista[args[1] or ''] and W:GetShop({ key = chave(args[1]) })
    if not loja then return Drogas.S.notify(src, _T('Use: /drogasloja weed, cogumelos ou lab (a loja precisa estar ligada).'), 'error') end
    local r = math.rad(loja.heading or 0.0)
    SetEntityCoords(GetPlayerPed(src), loja.x - math.sin(r) * 2.0, loja.y + math.cos(r) * 2.0, loja.z, false, false, false, false)
end, false)
