-- /drogasprops: so admin (ace "command"). Liga/desliga a vitrine de props no cliente de quem pediu.
RegisterCommand('drogasprops', function(src)
    if src == 0 or not IsPlayerAceAllowed(src, 'command') then return end
    TriggerClientEvent('d11_drogas:vitrine', src)
end, false)

-- /drogasplanta [cor | quantas]: mostra a nossa planta inteira, ou varias maduras para ver o peso (so para quem pediu; de novo apaga).
RegisterCommand('drogasplanta', function(src, args)
    if src == 0 or not IsPlayerAceAllowed(src, Drogas.Config.Admin) then return end
    local n, cor = tonumber(args[1]), nil
    for _, c in pairs(Drogas.Config.Cepas) do if c.cor == args[1] then cor = c.cor end end
    TriggerClientEvent('d11_drogas:compara', src, n and math.max(1, math.min(40, math.floor(n))) or nil, cor)
end, false)

-- /drogasfps [quantas | 0]: mede o FPS sem e com N plantas maduras (50) na frente de quem pediu. So na tela dele: nada vai para o banco. 0 = tira.
RegisterCommand('drogasfps', function(src, args)
    if src == 0 or not IsPlayerAceAllowed(src, Drogas.Config.Admin) then return end
    TriggerClientEvent('d11_drogas:fps', src, math.max(0, math.min(100, math.floor(tonumber(args[1]) or 50))))
end, false)
