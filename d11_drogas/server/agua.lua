-- d11_drogas (servidor): agua (spec §25). O regador guarda litros, enche em pontos de agua ou no reservatorio, e o reservatorio
-- enche pelo regador ou pela mangueira de abastecimento. Carrega depois de main.lua e itens.lua.
local W = exports.whip_core
local C, A, S = Drogas.Config, Drogas.Agua, Drogas.S
local G = C.Agua
local T = C.Equip.tanque
local todos = S.equipsTodos   -- a tabela troca quando o banco carrega: sempre perguntar

-- ------------------------------------------------------------------ regador
local function regadores(src)   -- do mais vazio para o mais cheio
    local t = {}
    for _, x in ipairs(W:FindAllItems(src, G.item) or {}) do t[#t + 1] = { addr = x.addr, l = A.litros(x.metadata) } end
    table.sort(t, function(a, b) return a.l < b.l end)
    return t
end
function S.aguaTem(src)   -- litros somados; quantos regadores
    local t, n = regadores(src), 0.0
    for _, r in ipairs(t) do n = n + r.l end
    return n, #t
end
local function gravar(r, l) return W:SetItemMetadata(r.addr, A.meta(l)) ~= false end
--- Tira ate `l` litros, comecando pelo mais cheio. Devolve quanto saiu.
function S.aguaTirar(src, l)
    local t, saiu = regadores(src), 0.0
    for i = #t, 1, -1 do
        local q = math.min(t[i].l, l - saiu)
        if q <= 0 then break end
        if gravar(t[i], t[i].l - q) then saiu = saiu + q end
    end
    return saiu
end
--- Poe ate `l` litros no mais vazio. Devolve quanto entrou.
function S.aguaPor(src, l)
    local r = regadores(src)[1]
    if not r then return 0.0 end
    local q = math.min(l, G.regador - r.l)
    return q > 0 and gravar(r, r.l + q) and q or 0.0
end

local function cena(src, tipo, c, ms) TriggerClientEvent('d11_drogas:aguaCena', -1, src, tipo and { t = tipo, x = c.x, y = c.y, z = c.z, ms = ms } or false) end
-- Barra com a cena da agua. Devolve quantos litros passaram (cancelou: so o que ja tinha caido).
local function despejar(src, tipo, c, l, texto, alcance, porL)
    local ms, ini = A.dura(l, porL), GetGameTimer()
    cena(src, tipo, c, ms)
    local certo, ok = pcall(S.barra, src, { label = texto, duration = ms, icon = 'water', prop = G.poses[tipo].prop, near = { coords = c, range = alcance } })
    cena(src, nil)
    if not certo then error(ok, 0) end
    return ok and l or A.passou(l, GetGameTimer() - ini, porL)
end

--- Encher o regador num ponto de agua. c = o ponto.
function S.aguaEncher(src, c)
    local r = regadores(src)[1]
    if not r then return S.notify(src, _T('Você precisa de um regador.'), 'error') end
    if G.regador - r.l < 0.1 then return S.notify(src, _T('O regador já está cheio.'), 'info') end
    local p = S.posDe(src)
    local tipo = p and c.z - p.z > -0.35 and 'pia' or 'baixo'
    local q = S.aguaPor(src, despejar(src, tipo, c, G.regador - r.l, _T('Enchendo o regador...'), G.alcance + 0.5))
    if q > 0 then S.notify(src, _T('Regador: %s de %d L.'):format(A.num(select(1, S.aguaTem(src))), (G.regador * select(2, S.aguaTem(src))) // 1), 'success') end
end

-- ------------------------------------------------------------------ borrifador dos cogumelos (as borrifadas ficam no item: server/cog.lua)
-- Enche o mais vazio. max = L que ha para tirar (nil = a vontade). Devolve quantos litros entraram.
local function borrEncher(src, tipo, c, alcance, max)
    local B, cabe = G.borr, C.Cog.borrifador.usos
    local r = S.borrifadores(src)[1]
    if not r then S.notify(src, _T('Você precisa de um borrifador.'), 'error') return 0.0 end
    if r.n >= cabe then S.notify(src, _T('O borrifador já está cheio.'), 'info') return 0.0 end
    local q = despejar(src, tipo, c, math.min((cabe - r.n) / cabe * B.litros, max or B.litros), _T('Enchendo o borrifador...'), alcance, B.porL)
    r = S.borrifadores(src)[1]   -- pode ter mudado durante a barra
    if not r then return 0.0 end
    local n = math.min(cabe - r.n, math.floor(q / B.litros * cabe + 0.5))
    if n <= 0 or not S.borrGravar(r, r.n + n) then return 0.0 end
    S.notify(src, _T('Borrifador: %d de %d borrifadas.'):format(r.n + n, cabe), 'success')
    return n / cabe * B.litros
end
--- Encher o borrifador num ponto de agua.
function S.borrPonto(src, c)
    local p = S.posDe(src)
    borrEncher(src, p and c.z - p.z > -0.35 and 'borr_pia' or 'borr_baixo', c, G.alcance + 0.5)
end

-- ------------------------------------------------------------------ reservatorio
-- Soma (ou tira) litros. As plantas so precisam andar antes quando a irrigacao vai voltar ou parar.
local function somar(e, l)
    local novo = math.max(0.0, math.min(T.litros, e.litros + l)) + 0.0
    if (e.litros >= C.Irriga.litros) ~= (novo >= C.Irriga.litros) then S.mudarEquip(function() e.litros = novo end) else e.litros = novo end
    S.sujar(e)
end
local function falar(src, e) S.notify(src, _T('Reservatório: %d de %d L.'):format(math.floor(e.litros + 0.05), T.litros), 'success') end

--- Encher o reservatorio com a agua do regador.
function S.tanqueEncher(src, e)
    local tem, n = S.aguaTem(src)
    if n == 0 then return S.notify(src, _T('Você precisa de um regador.'), 'error') end
    if T.litros - e.litros < 0.1 then return S.notify(src, _T('O reservatório já está cheio.'), 'info') end
    if tem <= 0 then return S.notify(src, _T('Regador vazio. Encha numa torneira, hidrante, rio ou mar.'), 'error') end
    local q = despejar(src, 'tanque', e.coords, math.min(tem, G.regador, T.litros - e.litros), _T('Enchendo o reservatório...'), 3.0)
    if todos()[e.id] ~= e or e.saindo or q <= 0 then return end
    q = S.aguaTirar(src, math.min(q, T.litros - e.litros))   -- a mangueira pode ter enchido enquanto isso
    if q <= 0 then return end
    somar(e, q)
    falar(src, e)
end
--- Encher o regador com a agua do reservatorio.
function S.tanqueTirar(src, e)
    local r = regadores(src)[1]
    if not r then return S.notify(src, _T('Você precisa de um regador.'), 'error') end
    if G.regador - r.l < 0.1 then return S.notify(src, _T('O regador já está cheio.'), 'info') end
    if e.litros < 0.1 then return S.notify(src, _T('O reservatório está sem água.'), 'error') end
    local q = despejar(src, 'baixo', e.coords, math.min(G.regador - r.l, e.litros), _T('Enchendo o regador...'), 3.0)
    if todos()[e.id] ~= e or e.saindo or q <= 0 then return end
    q = S.aguaPor(src, math.min(q, e.litros))
    if q <= 0 then return end
    somar(e, -q)
    falar(src, e)
end

--- Encher o borrifador com a agua do reservatorio.
function S.tanqueBorr(src, e)
    if e.litros < 0.1 then return S.notify(src, _T('O reservatório está sem água.'), 'error') end
    local q = borrEncher(src, 'borr_baixo', e.coords, 3.0, e.litros)
    if q > 0 and todos()[e.id] == e and not e.saindo then somar(e, -q) end
end

-- ------------------------------------------------------------------ mangueira de abastecimento
-- e.ab = { src, char, lado, a = ponta no reservatorio, c = ponta na agua (ligada), corda, forma }. So na memoria: reiniciou, recolheu.
local leva = {}   -- leva[src] = reservatorio cuja mangueira esta na mao dele
local vigiando, enchendo = false, false
function S.abLeva(src) return leva[src] end
function S.abVista(e) return e.ab and (e.ab.c and 2 or 1) or nil end   -- 1 = na mao de alguem, 2 = enchendo
function S.abDono(e) return e.ab and not e.ab.c and e.ab.src or nil end

local function aviso(src, id) TriggerClientEvent('d11_drogas:abast', src, id or false) end
--- Recolhe a mangueira (na mao ou ligada).
function S.abSolta(e, msg, tipo)
    local ab = e.ab
    if not ab then return end
    e.ab = nil
    if ab.corda then S.corda('RemoveRope', ab.corda) end
    if leva[ab.src] == e then leva[ab.src] = nil aviso(ab.src) end
    S.publicar()
    if msg and W:GetCharId(ab.src) == ab.char then S.notify(ab.src, msg, tipo or 'info') end   -- o numero pode ja ser de outra pessoa
end
function S.abLarga(src) if leva[src] then S.abSolta(leva[src]) end end

local function longe(p, e) return #(p - e.coords) > G.mang.alcance end
local function vigiar()
    if vigiando then return end
    vigiando = true
    CreateThread(function()
        while next(leva) do
            Wait(500)
            for src, e in pairs(leva) do
                local p = S.posDe(src)
                if not p or S.impedido(src) or GetPlayerRoutingBucket(src) ~= 0 or todos()[e.id] ~= e then S.abSolta(e)
                elseif longe(p, e) then S.abSolta(e, _T('A mangueira só chega a %d m: escapou da mão e voltou.'):format(G.mang.alcance // 1), 'error') end
            end
        end
        vigiando = false
    end)
end
local function encher()
    if enchendo then return end
    enchendo = true
    CreateThread(function()
        local algum = true
        while algum do
            Wait(G.mang.passo)
            algum = false
            for _, e in pairs(todos()) do
                if e.ab and e.ab.c then
                    somar(e, G.mang.vazao)
                    if e.litros >= T.litros then S.abSolta(e, _T('Reservatório cheio: a mangueira desligou e se recolheu.'), 'success') else algum = true end
                end
            end
        end
        enchendo = false
    end)
end

--- No reservatorio: puxa, guarda ou desliga a mangueira.
function S.abPuxar(src, e)
    if e.ab then
        if e.ab.c then S.abSolta(e) return S.notify(src, _T('Abastecimento desligado. Reservatório: %d de %d L.'):format(math.floor(e.litros + 0.05), T.litros), 'info') end
        if e.ab.src == src then return S.abSolta(e, _T('Mangueira guardada.')) end
        return S.notify(src, S.OCUPADO, 'error')
    end
    if leva[src] or S.levaMang(src) then return S.notify(src, _T('Você já está levando uma mangueira.'), 'error') end
    if e.saindo then return end
    if T.litros - e.litros < 0.1 then return S.notify(src, _T('O reservatório já está cheio.'), 'info') end
    local p = S.posDe(src)
    if not p then return end
    local a, lado = S.saidaTanque(e, p)
    e.ab = { src = src, char = W:GetCharId(src), lado = lado, a = a,
        corda = S.novaCorda(a, { type = 'held', heldBy = src }, G.mang.corda, src, nil, G.mang.elo) }
    leva[src] = e
    aviso(src, e.id)
    S.publicar()
    vigiar()
    S.notify(src, _T('Leve a ponta até a água (até %d m): torneira, hidrante, rio ou mar.'):format(G.mang.alcance // 1), 'info')
end

--- No ponto de agua, com a mangueira na mao.
function S.abConectar(src, c)
    local e = leva[src]
    if not e then return S.notify(src, _T('Puxe a mangueira de abastecimento num reservatório.'), 'error') end
    if longe(c, e) then return S.notify(src, _T('Longe demais: a mangueira só chega a %d m.'):format(G.mang.alcance // 1), 'error') end
    if not S.barra(src, { label = _T('Conectando a mangueira...'), duration = 1800,
        anim = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flag = 1 }, near = { coords = c, range = G.alcance + 0.5 } }) then return end
    if leva[src] ~= e or todos()[e.id] ~= e or e.saindo or not e.ab then return end
    local ab = e.ab
    leva[src] = nil
    aviso(src)
    ab.c, ab.a, ab.lado = c, S.saidaTanque(e, c)
    if ab.corda then
        S.corda('SetRopeEnd', ab.corda, 'origin', { type = 'fixed', pos = ab.a })
        S.corda('SetRopeEnd', ab.corda, 'tail', { type = 'fixed', pos = c })
        S.corda('SetRopeLength', ab.corda, math.min(G.mang.corda, #(ab.a - c) * 1.15 + 0.8), 3.0)
    end
    S.publicar()
    encher()
    S.notify(src, _T('Mangueira ligada: o reservatório enche sozinho.'), 'success')
end
-- whip_rope reiniciou: as ligadas voltam no mesmo formato; a que estava na mao volta para a mao
function S.abRefaz()
    for _, e in pairs(todos()) do
        local ab = e.ab
        if ab and (not ab.corda or not S.corda('GetRope', ab.corda)) then
            ab.corda = S.novaCorda(ab.a, ab.c and { type = 'fixed', pos = ab.c } or { type = 'held', heldBy = ab.src },
                ab.c and math.min(G.mang.corda, #(ab.a - ab.c) * 1.15 + 0.8) or G.mang.corda, not ab.c and ab.src or nil, ab.forma, G.mang.elo)
        end
    end
end
AddEventHandler('whip_rope:ropeFrozen', function(id, dono, forma)
    if dono ~= GetCurrentResourceName() then return end
    for _, e in pairs(todos()) do if e.ab and e.ab.c and e.ab.corda == id then e.ab.forma = forma end end
end)
AddEventHandler('playerDropped', function() S.abLarga(source) end)

-- ------------------------------------------------------------------ pontos de agua marcados por admin (/drogasagua)
local pontos = {}   -- [id] = { nome, x, y, z, h }
local function lista() local t = {} for id, p in pairs(pontos) do t[#t + 1] = { id = id, nome = p.nome, x = p.x, y = p.y, z = p.z, h = p.h } end table.sort(t, function(a, b) return a.id < b.id end) return t end
local function admin(src) return src ~= 0 and IsPlayerAceAllowed(src, C.Admin) end   -- devolve 1 ou false no jogo, nunca true
local function nomeDe(s) s = tostring(s or ''):gsub('[%c<>]', ''):sub(1, 40) return s:match('%S') and s or _T('Ponto de água') end

local acoesAdmin = {}
function acoesAdmin.lista() return true end
function acoesAdmin.novo(src, d)
    local id = MySQL.insert.await('INSERT INTO `d11_drogas_agua` (`nome`, `x`, `y`, `z`, `h`, `char_id`) VALUES (?, ?, ?, ?, ?, ?)', { d.nome, d.x, d.y, d.z, d.h, W:GetCharId(src) })
    if not id then return false, _T('Não deu para gravar.') end
    pontos[id] = { nome = d.nome, x = d.x, y = d.y, z = d.z, h = d.h }
    return true
end
function acoesAdmin.mover(_, d)
    local p = pontos[d.id]
    if not p then return false, _T('Esse ponto não existe mais.') end
    MySQL.update.await('UPDATE `d11_drogas_agua` SET `x` = ?, `y` = ?, `z` = ?, `h` = ? WHERE `id` = ?', { d.x, d.y, d.z, d.h, d.id })
    p.x, p.y, p.z, p.h = d.x, d.y, d.z, d.h
    return true
end
function acoesAdmin.apagar(_, d)
    if not pontos[d.id] then return false, _T('Esse ponto não existe mais.') end
    MySQL.update.await('DELETE FROM `d11_drogas_agua` WHERE `id` = ?', { d.id })
    pontos[d.id] = nil
    return true
end

-- ------------------------------------------------------------------ eventos
Whip.register(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_agua` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `nome` VARCHAR(80) NOT NULL,
        `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL, `h` DOUBLE NOT NULL DEFAULT 0,
        `char_id` INT NULL, `criado` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)]])
    for _, r in ipairs(MySQL.query.await('SELECT `id`, `nome`, `x`, `y`, `z`, `h` FROM `d11_drogas_agua`') or {}) do
        pontos[r.id] = { nome = r.nome, x = r.x + 0.0, y = r.y + 0.0, z = r.z + 0.0, h = r.h + 0.0 }
    end
    TriggerClientEvent('d11_drogas:aguaPontos', -1, lista())

    -- p > 0 = ponto de admin; 0 = agua do mapa ou torneira, no lugar que o jogo do jogador achou (tem de estar do lado dele)
    Whip.core:SecureEvent('d11_drogas:agua', { rateLimit = 800, params = { { 'acao', 'enum', { 'encher', 'conectar', 'borrifador' } }, { 'p', 'int', 0, 2147483647 },
        { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 } } }, function(src, _, acao, p, x, y, z)
        local por = S.impedido(src)
        if por then return S.notify(src, por, 'error') end
        local q = p > 0 and pontos[p]
        if p > 0 and not q then return S.notify(src, _T('Esse ponto não existe mais.'), 'error') end
        local c = q and vector3(q.x, q.y, q.z) or vector3(x, y, z)
        if not S.perto(src, c, G.alcance) then return S.notify(src, _T('Chegue mais perto.'), 'error') end
        if acao == 'encher' then S.aguaEncher(src, c) elseif acao == 'borrifador' then S.borrPonto(src, c) else S.abConectar(src, c) end
    end)
    Whip.core:SecureCallback('d11_drogas:regador', { rateLimit = 200, burst = 5 }, function(src) return (S.aguaTem(src)) end)
    Whip.core:SecureCallback('d11_drogas:aguaPontos', { rateLimit = 1000, burst = 3 }, function() return lista() end)
    Whip.core:SecureCallback('d11_drogas:aguaAdmin', { rateLimit = 250, burst = 5, params = { { 'acao', 'enum', { 'lista', 'novo', 'mover', 'apagar' } }, { 'id', 'int', 0, 2147483647 },
        { 'nome', 'string', 80 }, { 'x', 'number', -20000, 20000 }, { 'y', 'number', -20000, 20000 }, { 'z', 'number', -500, 3000 }, { 'h', 'number', -720, 720 } } },
        function(src, _, acao, id, nome, x, y, z, h)
            if not admin(src) then return { ok = false, why = _T('Sem permissão.') } end
            local ok, why = acoesAdmin[acao](src, { id = id, nome = nomeDe(nome), x = x + 0.0, y = y + 0.0, z = z + 0.0, h = h % 360.0 })
            if ok and acao ~= 'lista' then TriggerClientEvent('d11_drogas:aguaPontos', -1, lista()) end
            return { ok = ok, why = why, lista = lista() }
        end)
end)
RegisterCommand('drogasagua', function(src) if admin(src) then TriggerClientEvent('d11_drogas:aguaAdmin', src, lista()) end end, false)
