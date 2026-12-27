-- d11_drogas (servidor): caderno do cozinheiro e paginas (spec §26). O caderno no bolso anota sozinho cada leva: o que entrou, a temperatura
-- e a cor que saiu. Ao lado de cada receita e nas folhas livres o jogador escreve o que quiser. As anotacoes sao DO CADERNO (metadata `cad`), nao do personagem: quem levar o caderno leva as receitas.
local W = exports.whip_core
local L, S = Drogas.L, Drogas.S
local X = Drogas.Config.Lab.caderno
local CADERNO, PAGINA = 'd11_drogas_lab_caderno', 'd11_drogas_lab_pagina'
local ABC = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'

local function metaNova()
    local t = {}
    for i = 1, 10 do local k = S.rng(1, #ABC) t[i] = ABC:sub(k, k) end
    return { cad = table.concat(t), folhas = X.folhas, folhasNome = tostring(X.folhas) }
end
local function dele(src)   -- cadernos no bolso; um sem numero ganha o seu agora (na loja nao: a prateleira daria o mesmo numero a todos)
    local t = {}
    for _, s in ipairs(W:FindAllItems(src, CADERNO) or {}) do
        local m = S.labT.copia(s.metadata)
        if type(m.cad) ~= 'string' then
            for k, v in pairs(metaNova()) do m[k] = v end
            if W:SetItemMetadata(s.addr, m, { replace = true }) == false then m = nil end
        end
        if m then t[#t + 1] = { cad = m.cad, m = m, addr = s.addr } end
    end
    return t
end
local function ler(txt) local ok, d = pcall(json.decode, txt) return ok and type(d) == 'table' and d or {} end

--- Anota na leva `lote`. nova = primeira anotacao dela (so num caderno); senao completa a que ja existe nos cadernos do bolso.
function S.labNota(src, lote, campos, nova)
    if not lote then return end
    CreateThread(function()
        local ok, err = pcall(function()
            for _, c in ipairs(dele(src)) do
                if nova then
                    local n = tonumber((MySQL.query.await('SELECT COUNT(*) AS n FROM `d11_drogas_caderno` WHERE `cad` = ?', { c.cad })[1] or {}).n) or 0
                    if n >= X.notas then   -- cheio: sai a mais velha sem nome
                        MySQL.query.await('DELETE FROM `d11_drogas_caderno` WHERE `cad` = ? AND `nome` IS NULL ORDER BY `id` LIMIT 1', { c.cad })
                        n = tonumber((MySQL.query.await('SELECT COUNT(*) AS n FROM `d11_drogas_caderno` WHERE `cad` = ?', { c.cad })[1] or {}).n) or 0
                    end
                    if n >= X.notas then S.notify(src, _T('O caderno está cheio: risque alguma anotação.'), 'warning')
                    else return MySQL.query.await('INSERT INTO `d11_drogas_caderno` (`cad`, `lote`, `dados`) VALUES (?, ?, ?)', { c.cad, lote, json.encode(campos) }) end
                else
                    local l = (MySQL.query.await('SELECT `id`, `dados` FROM `d11_drogas_caderno` WHERE `cad` = ? AND `lote` = ? ORDER BY `id` DESC LIMIT 1', { c.cad, lote }) or {})[1]
                    if l then
                        local d = ler(l.dados)
                        for k, v in pairs(campos) do d[k] = v end
                        MySQL.query.await('UPDATE `d11_drogas_caderno` SET `dados` = ? WHERE `id` = ?', { json.encode(d), l.id })
                    end
                end
            end
        end)
        if not ok then print('[d11_drogas] caderno: ' .. tostring(err)) end
    end)
end

local function titulo(l) return l.nome or (_T('Lote ') .. l.lote) end
local function livresDe(cad) return MySQL.query.await('SELECT `id`, `txt` FROM `d11_drogas_caderno_folhas` WHERE `cad` = ? ORDER BY `id` LIMIT ' .. X.livres, { cad }) or {} end
local function mostrar(src, c, abre, ir)
    local notas = {}
    for i, l in ipairs(MySQL.query.await('SELECT `id`, `lote`, `nome`, `dados`, DATE_FORMAT(`feito_em`, \'%d/%m %H:%i\') AS `dia` FROM `d11_drogas_caderno` WHERE `cad` = ? ORDER BY `id` DESC LIMIT ' .. X.notas, { c.cad }) or {}) do
        local d = ler(l.dados)
        local r = S.labEscrever(titulo(l), d)
        r.id, r.lote, r.dia, r.papel, r.placa, r.nome, r.obs = l.id, l.lote, l.dia, d.papel, d.cor, l.nome, d.obs
        notas[i] = r
    end
    TriggerClientEvent('d11_drogas:caderno', src, { abre = abre, folhas = tonumber(c.m.folhas) or 0, notas = notas, livres = livresDe(c.cad), cad = c.cad, ir = ir })
end
local function usarCaderno(src, _, s)
    local todos = dele(src)
    local c = todos[1]
    for _, x in ipairs(todos) do if s and (s.metadata or {}).cad == x.cad then c = x end end
    if c then CreateThread(function() mostrar(src, c, true) end) end
    return false
end
local function usarPagina(src, _, s)
    local m = s and s.metadata or {}
    local d = ler(m.dados or '{}')
    if not d.ml then S.notify(src, _T('A página está em branco.'), 'info') return false end
    local r = S.labEscrever(m.titulo or _T('Página'), d)
    r.obs = d.obs
    S.labPostit(src, 'pagina:' .. tostring(m.titulo) .. tostring(m.lote), r, PAGINA)
    return false
end

--- Nome escrito pelo jogador: uma linha, sem sinais de codigo, no maximo X.letras letras. Vazio = nil
function S.labNome(txt)
    txt = tostring(txt or ''):gsub('[%c<>&"`\\]', ''):gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
    if txt == '' or not utf8.len(txt) then return nil end
    if utf8.len(txt) > X.letras then txt = txt:sub(1, utf8.offset(txt, X.letras + 1) - 1) end
    return txt
end
--- Texto livre: uma linha por paragrafo, cada um comeca com o jeito dele (0 azul, 1 vermelho, 2 riscado, 3 os dois). Vazio = nil
function S.labTexto(txt)
    local t, letras = {}, 0
    for p in (tostring(txt or '') .. '\n'):gmatch('([^\n]*)\n') do
        if #t >= X.linhas then break end
        local jeito, resto = p:match('^([0-3])(.*)$')
        resto = (resto or p):gsub('%c', ' '):gsub('[\240-\247][\128-\191]*', '')   -- letra de 4 bytes (emoji) nao entra no banco
        local n = utf8.len(resto)
        if not n then resto, n = '', 0 end
        if letras + n > X.texto then resto = resto:sub(1, utf8.offset(resto, X.texto - letras + 1) - 1) n = X.texto - letras end
        letras = letras + n
        t[#t + 1] = (jeito or '0') .. resto
    end
    while t[#t] and #t[#t] == 1 do t[#t] = nil end
    return t[1] and table.concat(t, '\n') or nil
end
local F = {}
function F.seguir(src, _, l) S.labPostit(src, 'nota:' .. l.id, S.labEscrever(titulo(l), ler(l.dados)), CADERNO) return true end
function F.nome(_, _, l, txt) MySQL.query.await('UPDATE `d11_drogas_caderno` SET `nome` = ? WHERE `id` = ?', { S.labNome(txt), l.id }) end
function F.riscar(_, _, l) MySQL.query.await('DELETE FROM `d11_drogas_caderno` WHERE `id` = ?', { l.id }) end
function F.texto(_, _, l, txt) MySQL.query.await('UPDATE `d11_drogas_caderno` SET `dados` = JSON_SET(`dados`, \'$.obs\', ?) WHERE `id` = ?', { S.labTexto(txt) or '', l.id }) return true end
function F.copiar(src, c, l, txt)   -- passa a limpo numa folha solta: item para vender, trocar ou perder
    local resta = (tonumber(c.m.folhas) or 0) - 1
    if resta < 0 then return S.notify(src, _T('Acabaram as folhas soltas deste caderno.'), 'error') end
    local d = ler(l.dados)
    c.m.folhas, c.m.folhasNome = resta, tostring(resta)
    if W:SetItemMetadata(c.addr, c.m, { replace = true }) == false then return end
    local ok = W:AddItem(src, PAGINA, 1, { titulo = titulo(l), lote = l.lote, dados = json.encode({ ml = d.ml, ad = d.ad, ferv = d.ferv, temp = d.temp, min = d.min, res = d.res, obs = txt == 'notas' and d.obs or nil }) }, _T('copiou receita (lab)'))
    if ok then return S.notify(src, _T('Página copiada: está no bolso.'), 'success') end
    c.m.folhas, c.m.folhasNome = resta + 1, tostring(resta + 1)
    W:SetItemMetadata(c.addr, c.m, { replace = true })
    S.notify(src, _T('Sem espaço no inventário.'), 'error')
end
-- folhas livres: so texto. id = o da folha (0 na nova)
local LIVRE = {}
function LIVRE.nova(src, c)
    if #livresDe(c.cad) >= X.livres then return S.notify(src, _T('Não tem mais folha livre neste caderno.'), 'error') end
    return { ir = tonumber(MySQL.insert.await('INSERT INTO `d11_drogas_caderno_folhas` (`cad`, `txt`) VALUES (?, ?)', { c.cad, '' })) }
end
function LIVRE.livre(_, c, id, txt) MySQL.query.await('UPDATE `d11_drogas_caderno_folhas` SET `txt` = ? WHERE `id` = ? AND `cad` = ?', { S.labTexto(txt) or '', id, c.cad }) return true end
function LIVRE.tirar(_, c, id) MySQL.query.await('DELETE FROM `d11_drogas_caderno_folhas` WHERE `id` = ? AND `cad` = ?', { id, c.cad }) end
-- na mao de quem le, para os outros verem
local lendo = {}
local function naMao(src, on)
    if (lendo[src] or false) == on then return end
    lendo[src] = on or nil
    if on then W:HoldProps(src, { X.prop }, 'caderno') else W:DropHeldProps(src, 'caderno') end
end
AddEventHandler('playerDropped', function() lendo[source] = nil end)

local ocupado = {}
function S.labCaderno(src, cad, acao, id, txt)
    if not F[acao] and not LIVRE[acao] then return end
    for _ = 1, 40 do if not ocupado[src] then break end Wait(50) end   -- a acao de antes ainda esta no banco
    if ocupado[src] then return end
    ocupado[src] = true
    local ok, err = pcall(function()
        local c
        for _, x in ipairs(dele(src)) do if x.cad == cad then c = x end end
        if not c then return TriggerClientEvent('d11_drogas:caderno', src, false) end   -- o caderno saiu do bolso
        if LIVRE[acao] then
            local r = LIVRE[acao](src, c, id, txt)
            if r == true then return end
            return mostrar(src, c, nil, r and r.ir)
        end
        local l = (MySQL.query.await('SELECT `id`, `lote`, `nome`, `dados` FROM `d11_drogas_caderno` WHERE `id` = ? AND `cad` = ?', { id, cad }) or {})[1]
        if l and F[acao](src, c, l, txt) then return end
        mostrar(src, c)
    end)
    ocupado[src] = nil
    if not ok then print('[d11_drogas] caderno ' .. acao .. ': ' .. tostring(err)) end
end

Whip.register(function()
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_caderno` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `cad` VARCHAR(12) NOT NULL, `lote` VARCHAR(16) NOT NULL, `nome` VARCHAR(96) NULL,
        `dados` TEXT NOT NULL, `feito_em` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP, KEY `cad` (`cad`, `lote`))]])
    MySQL.query.await([[CREATE TABLE IF NOT EXISTS `d11_drogas_caderno_folhas` (
        `id` INT NOT NULL AUTO_INCREMENT PRIMARY KEY, `cad` VARCHAR(12) NOT NULL, `txt` TEXT NOT NULL, KEY `cad` (`cad`))]])
    Whip.core:RegisterUseHandler(CADERNO, usarCaderno)
    Whip.core:RegisterUseHandler(PAGINA, usarPagina)
    Whip.core:RegisterUseHandler('d11_drogas_lab_papel', function(src) return S.labUsarPapel(src) end)
    Whip.core:SecureEvent('d11_drogas:cadMao', { rateLimit = 300, burst = 4, whileDead = true, params = { { 'on', 'bool' } } }, function(src, _, on)
        naMao(src, on == true and not S.impedido(src) and W:HasItem(src, CADERNO, 1) == true)
    end)
    Whip.core:SecureEvent('d11_drogas:cadAcao', { rateLimit = 300, burst = 4, whileDead = true,   -- caiu escrevendo: o texto ainda e guardado
        params = { { 'cad', 'string', 12 }, { 'acao', 'enum', { 'seguir', 'nome', 'riscar', 'copiar', 'texto', 'nova', 'livre', 'tirar' } }, { 'id', 'id', 1, 2147483647 }, { 'txt', 'string', 2200 } } },
        function(src, _, cad, acao, id, txt) if S.impedido(src) and acao ~= 'texto' and acao ~= 'livre' then return end S.labCaderno(src, cad, acao, id, txt) end)
end)
