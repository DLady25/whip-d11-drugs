-- d11_drogas (servidor): quebrar a placa e embalar os cristais na propria forma (spec §22). O cliente bate e arrasta (client/lab_forma.lua);
-- aqui se conta cada martelada e cada sache, um por um: parar no meio nao perde nada.
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K = C.Lab
local T = S.labT
local VAZIO, CRISTAL = 'd11_drogas_sache_vazio', 'd11_drogas_lab_cristais'

local function saches(src) local n = 0 for _, f in ipairs(W:FindAllItems(src, VAZIO) or {}) do n = n + (tonumber(f.amount) or 0) end return n end
local function manda(src, e, m) TriggerClientEvent('d11_drogas:labForma', src, e.id, m) end
local function metaDe(F) return { lote = F.lote, q = F.q, cor = F.cor, corNome = F.corNome, cont = F.cont or nil } end
local function gravarLote(src, e, F)
    pcall(MySQL.insert.await, 'INSERT INTO `d11_drogas_lotes` (`id`, `char_id`, `x`, `y`, `z`, `q`, `contaminado`, `saches`) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `q` = VALUES(`q`)',
        { F.lote or '?', W:GetCharId(src), e.coords.x, e.coords.y, e.coords.z, F.q, F.cont and 1 or 0, L.labResta(F.cr) })
end

-- Dar o item pode esperar, e nesse meio tempo outro pedido leria a forma velha e sairia cristal a mais (RELEASE-DROGAS B2). So uma
-- entrega por vez em cada forma; o conteudo so muda quando o item chegou, e se falhar nada mudou.
local entregando = setmetatable({}, { __mode = 'k' })   -- [e.lab] = true
local function entregar(F, fn)
    entregando[F] = true
    local ok, err = pcall(fn)
    entregando[F] = nil
    if not ok then error(err, 0) end
end

-- a mesma cena para as duas etapas: acabou de quebrar com sache no bolso, ja emenda no embalar
local function abrir(src, e, fase)
    T.etapa(src, e, function(o)
        local F = e.lab
        o.q = { t = 'forma', fase = fase, n = 0, em = 0 }
        T.mostrar(e.id, { s = src, n = fase })
        manda(src, e, { fase = fase, cor = select(2, S.labCorForma(F)), bat = F.bat, cr = F.cr, saq = saches(src) })
        T.cena(src, o, e, 600)
        if o.q.n > 0 then
            local resta = type(e.lab) == 'table' and L.labResta(e.lab.cr) or 0
            S.notify(src, _T('%d Bala Gato no bolso (lote %s).%s'):format(o.q.n, F.lote or '?', resta > 0 and _T(' Ainda tem %d cristal(is) na bandeja.'):format(resta) or ''), 'success')
        end
    end)
end

function S.labCorForma(F)   -- nota, cor da placa e nome
    if F.cr then return F.q, F.cor, F.corNome end
    return L.labFinal(F.m or {})
end
function S.labQuebrar(src, e)
    local F = e.lab
    if type(F) ~= 'table' or F.cr or L.labForma(F, os.time()) ~= 'pronta' then return S.notify(src, _T('A placa ainda não assentou.'), 'error') end
    abrir(src, e, 'quebrar')
end
function S.labEmbalar(src, e)
    if type(e.lab) ~= 'table' or not e.lab.cr then return S.notify(src, _T('Não tem cristal na forma.'), 'error') end
    if entregando[e.lab] then return S.notify(src, _T('Tem alguém usando.'), 'error') end
    if saches(src) <= 0 then return S.notify(src, _T('Você precisa de sachês vazios no bolso para embalar.'), 'error') end
    abrir(src, e, 'embalar')
end
function S.labPegar(src, e)   -- leva os cristais soltos
    local F = e.lab
    if type(F) ~= 'table' or not F.cr then return end
    if e.usando then return S.notify(src, S.OCUPADO, 'error') end
    if entregando[F] then return S.notify(src, _T('Tem alguém usando.'), 'error') end
    entregar(F, function()
        local n = L.labResta(F.cr)
        if n > 0 and not W:AddItem(src, CRISTAL, n, metaDe(F), _T('pegou da forma (lab)')) then return S.notify(src, _T('Sem espaço no inventário.'), 'error') end
        e.lab = nil
        T.mudou(e)
        S.notify(src, _T('Você pegou %d cristais (%s).'):format(n, F.corNome or '?'), 'success')
    end)
end
-- mudar de lugar (D11, 2026-12-23): leva a forma com o que tiver dentro, sem perder nem parar o tempo de assentar.
-- O cliente mostra o fantasma e a forma so sai de onde esta quando ele confirma. Recolher continua perdendo a calda.
local movendo = {}   -- [src] = { id, ate }
function S.labMover(src, e)
    if e.usando or e.saindo then return S.notify(src, _T('Tem alguém usando.'), 'error') end
    local r = S.usar(src, e, K.mover + 5.0)   -- e dele ate confirmar ou cancelar
    if r ~= true then return S.notify(src, r, 'error') end
    movendo[src] = { id = e.id, ate = os.time() + 120 }
    TriggerClientEvent('d11_drogas:moverEquip', src, e.id, e.tipo)
end
function S.labMoveu(src, x, y, z, h, coberto)
    local m = movendo[src]
    movendo[src] = nil
    local e = m and m.ate >= os.time() and S.equipsTodos()[m.id]
    if not e then return S.notify(src, _T('Essa forma não está mais aí.'), 'error') end
    if e.usando or e.saindo then return S.notify(src, _T('Tem alguém usando.'), 'error') end
    local c, pos = vector3(x, y, z), S.posDe(src)
    if not pos or S.impedido(src) or GetPlayerRoutingBucket(src) ~= 0 or #(pos - c) > 5.0 or #(e.coords - c) > K.mover then return S.notify(src, _T('Longe demais.'), 'error') end
    if not S.comUso(src, e, function() e.coords, e.h, e.coberto = c, h % 360.0, coberto == 1 end) then return end
    S.soltarUso(src)
    T.mudou(e)
    MySQL.update.await('UPDATE `d11_drogas_equip` SET `x` = ?, `y` = ?, `z` = ?, `h` = ?, `coberto` = ? WHERE `id` = ?', { c.x, c.y, c.z, e.h, e.coberto and 1 or 0, e.id })
end

-- usar os cristais do bolso: voltam para uma forma vazia perto e abre a cena
function S.labUsarCristais(src, _, s)
    local m = s and s.metadata or {}
    if saches(src) <= 0 then S.notify(src, _T('Você precisa de sachês vazios no bolso para embalar.'), 'error') return false end
    local pos, forma, md, ocupada = S.posDe(src), nil, K.embala.perto, false
    for _, o in pairs(S.equipsTodos()) do
        local d = o.tipo == 'lab_forma' and pos and #(o.coords - pos) or 99.0
        if d <= md and not o.lab and not o.usando and not o.saindo then
            local dono = S.usoDono(o)
            if dono and dono ~= src then ocupada = true else forma, md = o, d end
        end
    end
    if not forma and ocupada then S.notify(src, S.OCUPADO, 'error') return false end
    if not forma then S.notify(src, _T('Chegue perto de uma Forma de assentar vazia: é nela que se embala.'), 'error') return false end
    if T.ocupado(src) then return false end
    local por = S.impedido(src)
    if por then S.notify(src, por, 'error') return false end
    local n = math.min(K.destila.cristais[2], math.floor(tonumber(s and s.amount) or 1))
    if n < 1 then return false end
    S.comUso(src, forma, function()   -- tirar do bolso pode esperar: a forma ja e dele
        if not W:RemoveItem(src, CRISTAL, n, { lote = m.lote }, _T('pos na forma (lab)')) then return end
        forma.lab = { lote = m.lote, ini = 0, q = m.q, cor = K.placaRGB[m.cor] and m.cor or 'sujo', corNome = m.corNome, cont = m.cont,
            cr = L.labCristais(n) }
        T.mudou(forma)
        abrir(src, forma, 'embalar')
    end)
    return false
end

-- ------------------------------------------------------------------ o que o cliente manda na cena
function T.acoes.bate(src, e, o, q, _, i)
    local F, t = e.lab, GetGameTimer()
    if q.t ~= 'forma' or q.fase ~= 'quebrar' or type(F) ~= 'table' or t - q.em < K.quebra.entre * 0.6 then return end
    q.em = t
    local valeu, fim = L.labBate(F, i)
    if not valeu then return end
    if fim then
        F.q, F.cor, F.corNome = L.labFinal(F.m or {})
        F.cont = F.m and F.m.cont == true or nil
        F.cr, F.bat = L.labCristais(F.m and tonumber(F.m.rend) or K.leva), nil   -- rend: da destilacao (spec §28); leva de antes = 10
        gravarLote(src, e, F)
        S.labNota(src, F.lote, { res = F.corNome, cor = F.cor })
        local n = saches(src)
        S.notify(src, _T('%d cristais (%s), lote %s.%s'):format(L.labResta(F.cr), F.corNome, F.lote or '?', n <= 0 and _T(' Traga sachês vazios para embalar.') or ''), 'success')
        if n > 0 then
            q.fase = 'embalar'
            T.mostrar(e.id, { s = src, n = 'embalar' })
            manda(src, e, { fase = 'embalar', cor = F.cor, cr = F.cr, saq = n })
        else SetTimeout(1200, function() o.fim = true end) end   -- da tempo de ver o ultimo pedaco cair
    end
    T.mudou(e)
end
local ensacar
function T.acoes.ensaca(src, e, o, q, _, i)
    local F, ate = e.lab, GetGameTimer() + 5000
    while type(F) == 'table' and entregando[F] do   -- um cristal por vez: espera o anterior e confere de novo
        if GetGameTimer() > ate then return manda(src, e, { nao = i, saq = saches(src) }) end
        Wait(0)
    end
    if type(F) ~= 'table' or e.lab ~= F then return end
    entregar(F, function() ensacar(src, e, o, q, i) end)
end
ensacar = function(src, e, o, q, i)
    local F, t = e.lab, GetGameTimer()
    if q.t ~= 'forma' or q.fase ~= 'embalar' or type(F) ~= 'table' then return end
    local function nao(why) if why then S.notify(src, why, 'error') end manda(src, e, { nao = i, saq = saches(src) }) end
    local cr = L.labTiraCristal(F.cr, i)
    if not cr or t - q.em < 250 then return nao() end
    q.em = t
    if not W:RemoveItem(src, VAZIO, 1, false, _T('embalou (lab)')) then return nao(_T('Acabaram os sachês vazios.')) end
    if not W:AddItem(src, 'd11_drogas_sache', 1, metaDe(F), _T('embalou (lab)')) then
        W:AddItem(src, VAZIO, 1, false, 'devolvido')
        return nao(_T('Sem espaço no inventário.'))
    end
    F.cr, q.n = cr, q.n + 1
    local n, resta = saches(src), L.labResta(cr)
    if resta <= 0 then e.lab = nil end
    T.mudou(e)
    manda(src, e, { ok = i, saq = n })
    if resta <= 0 or n <= 0 then
        if resta > 0 then S.notify(src, _T('Acabaram os sachês vazios.'), 'warning') end
        SetTimeout(1100, function() o.fim = true end)
    end
end
