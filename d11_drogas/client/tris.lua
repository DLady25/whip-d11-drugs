-- d11_drogas (cliente): quantos triangulos com textura cabem num quadro. Carrega antes de client/lab_liquido.lua e client/cog_solo.lua.
-- Teto por quadro, um so para tudo que desenha assim (client/lab_liquido.lua e client/cog_solo.lua): o jogo guarda estes triangulos num espaco de tamanho fixo e nao
-- confere. Passou, ele fecha (GTA5_Enhanced.exe+1E67407). Despejar o cobalto pedia 1.156 e a calda na forma 2.110; o teto e so a rede.
Drogas.Tris = Drogas.Tris or { TETO = 800, n = 0, quando = -1 }
local Tris = Drogas.Tris
function Tris.cabe()
    local t = GetGameTimer()
    if t ~= Tris.quando then Tris.quando, Tris.n = t, 0 end
    if Tris.n >= Tris.TETO then return false end
    Tris.n = Tris.n + 1
    return true
end
