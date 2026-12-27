-- d11_drogas (servidor): lab da Bala Gato, processo quimico v2 (spec §19). O cliente mexe nas pecas no mundo (client/lab_quimica.lua)
-- e manda cada acao; quem gasta os itens, soma os ml e da a nota e aqui. Usa a etapa de sempre do server/lab.lua (S.labT).
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K, Z = C.Lab, C.Lab.quim
local T = S.labT

-- receitas ideais, nota da mistura e papel de teste: server/lab_receita.lua

-- ------------------------------------------------------------------ estoque
local function estoqueMl(src, ing)
    local n, tipo = 0, nil
    for i, f in ipairs(K.fontes[ing]) do
        for _, s in ipairs(W:FindAllItems(src, f[1]) or {}) do n, tipo = n + L.qMl(s.metadata, f[2]), tipo or i end
    end
    return math.floor(n * 100 + 0.5) / 100, tipo
end
-- tira ate `q` ml, comecando pela ampola aberta; item que zerou some. -> quanto tirou
local function gastarMl(src, ing, q)
    local falta = q
    for _, f in ipairs(K.fontes[ing]) do
        for _, s in ipairs(W:FindAllItems(src, f[1]) or {}) do
            if falta <= 0.004 then return q end
            local tem = L.qMl(s.metadata, f[2])
            local usa = math.min(tem, falta)
            local m, ok = T.copia(s.metadata), nil
            if tem - usa < 0.1 then ok = T.tirar(src, s, f[1], _T('verteu (lab)'))
            else
                m.ml, m.usos = math.floor((tem - usa) * 100 + 0.5) / 100, nil
                m.usosNome = ('%.0f ml'):format(math.max(1, m.ml))
                ok = W:SetItemMetadata(s.addr, m, { replace = true })
            end
            if ok ~= false then falta = falta - usa end
        end
    end
    return q - math.max(0, falta)
end
local function gotasDe(s) return tonumber((s.metadata or {}).gotas) or Z.gota.gotas end
local function estoqueGotas(src, ad)
    local n = 0
    for _, s in ipairs(W:FindAllItems(src, 'd11_drogas_lab_ad_' .. ad) or {}) do n = n + gotasDe(s) end
    return n
end
local function gastarGotas(src, ad, q)
    local item, falta = 'd11_drogas_lab_ad_' .. ad, math.ceil(q)
    for _, s in ipairs(W:FindAllItems(src, item) or {}) do
        if falta <= 0 then return end
        local tem = gotasDe(s)
        local usa = math.min(tem, falta)
        if tem - usa <= 0 then T.tirar(src, s, item, _T('pingou (lab)'))
        else
            local m = T.copia(s.metadata)
            m.gotas, m.usosNome = tem - usa, _T('%d gotas'):format(tem - usa)
            W:SetItemMetadata(s.addr, m, { replace = true })
        end
        falta = falta - usa
    end
end

-- o po pesado que serve (sem = ainda sem aditivo); o endereco pode mudar durante a cena, entao acha de novo pelo lote
local function pesado(src, lote, sem)
    for _, s in ipairs(W:FindAllItems(src, 'd11_drogas_lab_pesado') or {}) do
        local m = s.metadata or {}
        if (not lote or m.lote == lote) and not (sem and m.ad) then return s end
    end
end
local function vizinho(e, tipo, raio, serve)   -- equipamento `tipo` mais perto de `e`, na mesma altura
    local melhor, md
    for _, o in pairs(S.equipsTodos()) do
        if o.tipo == tipo and o ~= e and not o.saindo and (not serve or serve(o)) then
            local d = o.coords - e.coords
            local h = math.sqrt(d.x * d.x + d.y * d.y)
            if h <= raio and math.abs(d.z) < 0.6 and (not md or h < md) then melhor, md = o, h end
        end
    end
    return melhor
end

-- fica na cena ate o.fim, ou ate largar (longe, morreu, foi algemado ou agarrado, saiu, passou do tempo)
local function cena(src, o, e, seg)
    local ate = GetGameTimer() + seg * 1000
    while not o.fim do
        Wait(100)
        local pos = S.posDe(src)
        if not pos or o.sair or S.impedido(src) or #(pos - e.coords) > 3.5 or GetGameTimer() > ate then return false end
    end
    return true
end
local function manda(src, e, m) TriggerClientEvent('d11_drogas:labQ', src, e.id, m) end
T.cena, T.manda = cena, manda   -- calda antiga (item) na forma: server/lab.lua

-- ------------------------------------------------------------------ 1b. Aditivos: conta-gotas na balanca (uma dosagem por leva)
function S.labAditivar(src, e)
    local f = pesado(src, nil, true)
    if not f then return S.notify(src, pesado(src) and _T('Esse pó já levou aditivo: é uma dosagem só.') or _T('Pese o pó primeiro.'), 'error') end
    if not vizinho(e, 'lab_kit', Z.kitPerto, function(o) return S.labKitUsos(o) > 0 end) then return S.notify(src, _T('O conta-gotas é do Kit de química: ponha o kit perto da balança.'), 'error') end
    local est, tem = {}, false
    for _, a in ipairs(K.aditivos) do est[a] = estoqueGotas(src, a) tem = tem or est[a] > 0 end
    if not tem then return S.notify(src, _T('Você não tem aditivo (fixador, realce ou calmante).'), 'error') end
    T.etapa(src, e, function(o)
        local lote = f.metadata and f.metadata.lote
        o.q = { t = 'aditivo', n = {}, est = est, erros = 0 }
        local ad = {}
        for _, a in ipairs(K.aditivos) do if est[a] > 0 then ad[#ad + 1] = a end end
        T.mostrar(e.id, { s = src, n = 'aditivo', ad = ad })   -- ad = os frascos que os outros veem no suporte
        manda(src, e, { cena = 'aditivo', est = est })
        cena(src, o, e, 240)
        -- fechou ou largou: o que pingou, pingou
        local total, txt = 0, {}
        for _, a in ipairs(K.aditivos) do
            local n = o.q.n[a] or 0
            if n > 0 then
                total = total + n
                gastarGotas(src, a, n)
                txt[#txt + 1] = ('%s %s'):format(K.nomes[a], (('%.1f'):format(n):gsub('%.0$', ''):gsub('%.', _T(','))))
            end
        end
        if total <= 0 then return S.notify(src, _T('Você não pingou nada.'), 'info') end
        local s = pesado(src, lote, true)
        if not s then return S.notify(src, _T('Cadê o pó pesado?'), 'error') end
        local m = T.copia(s.metadata)
        m.ad, m.errG = o.q.n, o.q.erros
        W:SetItemMetadata(s.addr, m, { replace = true })
        S.notify(src, _T('Dosagem fechada (gotas): ') .. table.concat(txt, ', ') .. _T('. Leve ao Kit de química.'), 'success')
    end)
end

-- ------------------------------------------------------------------ 2. Medir, verter e mexer (kit de quimica)
local function estado(src, e, o, extra)
    local q = o.q
    local m = { med = L.qLimpo(q.med), beq = L.qLimpo(q.beq), po = q.po, mex = q.mex, est = {}, pap = S.labPapeis(src) }
    for _, i in ipairs(K.liquidos) do m.est[i] = estoqueMl(src, i) end
    for k, v in pairs(extra or {}) do m[k] = v end
    manda(src, e, m)
    local r, g, b = L.qMix(q.beq, q.po and not q.mex)
    T.mostrar(e.id, { s = src, n = 'misturar', po = q.po or nil, ml = math.floor(L.qTotal(q.beq)), cor = { r, g, b } })   -- o que os outros veem
end

-- o kit gasta 1 a cada mistura pronta (e.lab.usos no mundo, metadata `usos` na mao; sem nada = novo). Acabou: os vidros riscaram.
function S.labKitUsos(e) return type(e.lab) == 'table' and tonumber(e.lab.usos) or K.usos.kit end
local function gastarKit(src, e)
    e.lab = type(e.lab) == 'table' and e.lab or {}
    e.lab.usos = math.max(0, S.labKitUsos(e) - 1)
    T.mudou(e)
    if e.lab.usos <= 0 then S.notify(src, _T('Os vidros do kit riscaram de vez. Para a próxima leva, só com outro kit.'), 'warning')
    elseif e.lab.usos <= 3 then S.notify(src, _T('O kit já está gasto: aguenta mais %d leva(s).'):format(e.lab.usos), 'warning') end
end
--- Pos no mundo: tira do bolso o mesmo kit que ele usou (o gasto continua gasto) -> tirou?
function S.labTirarKit(src, usos)
    for _, s in ipairs(W:FindAllItems(src, 'd11_drogas_lab_kit') or {}) do
        if tonumber((s.metadata or {}).usos) == usos then return T.tirar(src, s, 'd11_drogas_lab_kit', _T('montou equipamento')) end
    end
    return false
end
--- Recolheu: metadata do item (false = novo), ou nil se o kit acabou e vai para o lixo
function S.labKitMeta(e)
    local n = S.labKitUsos(e)
    if n <= 0 then return nil end
    return n < K.usos.kit and { usos = n, usosNome = _T('%d leva(s)'):format(n) } or false
end

function S.labMisturar(src, e)
    if not S.labPronto(src) then return end
    if S.labKitUsos(e) <= 0 then return S.notify(src, _T('Os vidros desse kit estão riscados. Precisa de outro.'), 'error') end
    local f = pesado(src)
    if not f then return S.notify(src, _T('Traga o pó pesado da balança.'), 'error') end
    if not W:HasItem(src, 'd11_drogas_lab_bequer', 1) then return S.notify(src, _T('Precisa de um béquer.'), 'error') end
    local cor, est, vem = false, {}, {}
    for _, i in ipairs(K.liquidos) do est[i], vem[i] = estoqueMl(src, i) end
    for _, c in ipairs(K.pigmentos) do cor = cor or est[c] > 0 end
    if not cor then return S.notify(src, _T('Precisa de pelo menos um pigmento (ampola ou frasco).'), 'error') end
    if est.solvente + est.k7 <= 0 then return S.notify(src, _T('Precisa de solvente de limpeza.'), 'error') end
    T.etapa(src, e, function(o)
        local m0 = T.copia(f.metadata)
        o.q = { t = 'misturar', lote = m0.lote, med = {}, beq = {}, est = est, tv = GetGameTimer(), ad = m0.ad or {}, dito = {} }
        T.mostrar(e.id, { s = src, n = 'misturar' })
        manda(src, e, { cena = 'misturar', est = est, vem = vem, pap = S.labPapeis(src) })
        local fim = cena(src, o, e, Z.tempo)
        local q = o.q
        if not fim then
            return S.notify(src, q.po and _T('Você largou a mistura: ela se perdeu.') or _T('Você parou. O pó continua com você.'), q.po and 'error' or 'info')
        end
        gastarKit(src, e)
        local tom, med, adp = S.labAvaliar(q.beq, m0.ad)
        local r, g, b = L.qMix(q.beq, false)
        local chance = math.min(0.5, (tonumber(m0.errG) or 0) * Z.gota.contamina)
        local ing = { ml = L.qLimpo(q.beq), ad = m0.ad or {} }   -- o que entrou: para o caderno e o papel de teste
        local m = { ing = json.encode(ing), lote = m0.lote, pesar = m0.pesar, adp = adp, med = med, mex = q.mex or nil, tom = tom, ml = math.floor(L.qTotal(q.beq) + 0.5), calma = m0.ad and m0.ad.calmante or nil,
            r = r, g = g, b = b, t = os.time(), cont = S.rng(1, 1000) <= math.floor(chance * 1000) or nil }
        if not W:AddItem(src, 'd11_drogas_lab_mistura', 1, m, _T('misturou (lab)')) then
            return S.notify(src, _T('Sem espaço no inventário: a mistura se perdeu.'), 'error')
        end
        S.labNota(src, m.lote, { ml = ing.ml, ad = ing.ad, papel = q.papel }, true)
        S.notify(src, _T('Mistura pronta (lote %s). Encha o balão do fogareiro antes que esfrie.'):format(m.lote or '?'), 'success')
    end)
end

-- ------------------------------------------------------------------ o que o cliente manda durante a cena
local A = {}
T.acoes = A   -- server/lab_forma.lua poe as dele
function A.gota(src, e, o, q, ad)   -- apertou o bulbo: sorteia a tecla e o tempo
    if q.t ~= 'aditivo' or not q.est[ad] then return end
    if q.g and GetGameTimer() - q.g.t0 < q.g.ms * Z.gota.cai + 3000 then return end
    if (q.est[ad] - (q.n[ad] or 0)) <= 0 or (q.n[ad] or 0) >= Z.gota.max then return manda(src, e, { seca = ad }) end
    local G = Z.gota
    q.g = { ad = ad, t0 = GetGameTimer(), ms = S.rng(G.ms[1], G.ms[2]), tecla = G.teclas[S.rng(1, #G.teclas)] }
    manda(src, e, { tecla = q.g.tecla, ms = q.g.ms })
end
function A.gotaR(src, e, o, q, tecla, v)
    local g = q.g
    if q.t ~= 'aditivo' or not g then return end
    q.g = nil
    local real = (GetGameTimer() - g.t0) / g.ms
    local k = math.min(v / 1000, real + 0.10)   -- nao da para dizer que esperou mais do que esperou
    local certa = nil
    if tecla ~= '-' then certa = tecla == g.tecla end
    local tipo, n = L.qGota(certa, k)
    q.n[g.ad] = math.min(q.est[g.ad], (q.n[g.ad] or 0) + n)
    if tipo ~= 'ok' then q.erros = q.erros + 1 end
    manda(src, e, { caiu = tipo, ad = g.ad, n = q.n })
end
function A.fechar(_, _, o, q) if q.t == 'aditivo' then o.fim = true end end
function A.po(src, e, o, q)
    if q.t ~= 'misturar' or q.po then return end
    local s = pesado(src, q.lote)
    if not s or not T.tirar(src, s, 'd11_drogas_lab_pesado', _T('misturou (lab)')) then return manda(src, e, { semPo = true }) end
    q.po = true
    estado(src, e, o)
end
function A.verter(src, e, o, q, ing, v)
    if q.t ~= 'misturar' or not Z.fluxo[ing] or ing == 'medidor' then return end
    local agora = GetGameTimer()
    local ml = math.min(v / 100, Z.fluxo[ing] * ((agora - q.tv) / 1000 + 0.4))   -- nao verte mais rapido que a garrafa
    q.tv = agora
    ml = gastarMl(src, ing, math.min(ml, (estoqueMl(src, ing))))
    estado(src, e, o, { vazou = L.qVerter(q.med, ing, ml) or nil })
end
function A.passar(src, e, o, q, _, v)
    if q.t ~= 'misturar' then return end
    if L.qPassar(q.med, q.beq, v / 100) > 0 then q.mex = nil end
    q.tv = GetGameTimer()
    estado(src, e, o)
end
function A.lavar(src, e, o, q)
    if q.t ~= 'misturar' or L.qTotal(q.med) <= 0 or (estoqueMl(src, 'solvente')) < Z.lavar then return estado(src, e, o) end
    gastarMl(src, 'solvente', Z.lavar)
    q.med = {}
    estado(src, e, o)
end
function A.mexer(src, e, o, q)
    if q.t ~= 'misturar' or not q.po or L.qTotal(q.beq) <= 0 then return end
    if GetGameTimer() - q.tv < 1200 then return estado(src, e, o) end   -- 5 voltas nao cabem nisso
    q.mex = true
    estado(src, e, o)
end
function A.papel(src, e, o, q)   -- pinga uma gota numa tira: fala o que esta mais longe da receita
    if q.t ~= 'misturar' or not q.po or L.qTotal(q.beq) < 1 or GetGameTimer() - (q.papT or -9999) < 1200 then return estado(src, e, o) end
    q.papT = GetGameTimer()
    local txt = S.labTestar(src, q.beq, q.ad, q.dito)
    q.papel = txt or q.papel
    estado(src, e, o, { papel = txt, tinta = txt and { L.qMix(q.beq) } or nil })
end
-- arrumar a mesa: fica guardado no kit (todos veem e vale na proxima leva). `a` = peca:altura em mm
function A.mesa(_, e, _, q, a, v)
    local nome, alt = a:match('^(%w+):(%-?%d+)$')
    if q.t ~= 'misturar' or not nome then return end
    local x, y = L.qDoPonto(v)
    if L.qMesa(nome, x, y) then return end
    e.lab = type(e.lab) == 'table' and e.lab or {}
    e.lab.pos = e.lab.pos or {}
    e.lab.pos[nome] = { x, y, math.max(-130, math.min(130, tonumber(alt))) / 1000 }
    T.mudou(e)
end
function A.guardar(_, e, _, q, nome)   -- de volta para a maleta, so vazio
    if q.t ~= 'misturar' or not K.daMaleta[nome] or type(e.lab) ~= 'table' or not e.lab.pos then return end
    if nome == 'bequer' and (q.po or L.qTotal(q.beq) > 0) or nome == 'medidor' and L.qTotal(q.med) > 0 then return end
    e.lab.pos[nome] = nil
    T.mudou(e)
end
function A.pronto(_, _, o, q) if q.t == 'misturar' and q.po and L.qTotal(q.beq) >= 1 then o.fim = true end end
function A.virou(_, _, o, q) if q.t == 'virar' and GetGameTimer() - o.ini > 1500 then o.fim = true end end
function A.sair(_, _, o) o.sair = true end

function S.labQ(src, id, acao, a, v)
    local o = T.esperando[src]
    if not o or o.id ~= id or not o.q or o.fim or o.sair then return end
    if S.impedido(src) then o.sair = true return end   -- algemado entre uma conferida e outra da cena
    local e = S.equipsTodos()[id]
    if e and A[acao] then A[acao](src, e, o, o.q, a, v) end
end
