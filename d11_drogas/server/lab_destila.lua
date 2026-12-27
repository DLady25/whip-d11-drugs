-- d11_drogas (servidor): destilacao da Bala Gato no fogareiro (spec §28; contas em shared/lab_destila.lua). O relogio e a hora real: segue com
-- todo mundo longe e com o servidor desligado (e.lab.t0 = ate onde ja foi contado). A temperatura ideal nunca sai daqui.
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K, D = C.Lab, C.Lab.destila
local T = S.labT
local BAL, BEQ, BOT, MIS, DES = 'd11_drogas_lab_balao', 'd11_drogas_lab_bequer', 'd11_drogas_lab_botijao', 'd11_drogas_lab_mistura', 'd11_drogas_lab_calda'

local function primeiro(src, item) return (W:FindAllItems(src, item) or {})[1] end
local function lab(e) e.lab = type(e.lab) == 'table' and e.lab or {} return e.lab end
local function arruma(e) if type(e.lab) == 'table' and not (e.lab.bot or e.lab.bal or e.lab.beq or e.lab.b or e.lab.m) then e.lab = nil end end
local function vidaDe(s) return math.max(1, tonumber((s.metadata or {}).vida) or 100) end
local function pct(v) return ('%d%%'):format(math.ceil(v)) end
local function metaVida(v) return { vida = math.floor(v * 10 + 0.5) / 10, vidaNome = pct(v) } end
local function metaGas(v) return { gas = math.floor(v * 10 + 0.5) / 10, gasNome = pct(v) } end
local function lista(t) return #t < 2 and (t[1] or '') or table.concat(t, ', ', 1, #t - 1) .. _T(' e ') .. t[#t] end

-- ------------------------------------------------------------------ o relogio
--- Poe a destilacao em dia ate `agora`. -> 'fim' | 'gas' | 'trincou' | nil
function S.labAcerta(e, agora)
    local l = e.lab
    if type(l) ~= 'table' or not l.on or not S.labReceitas then return end
    agora = agora or os.time()
    if not (l.b and l.d and l.bal and l.beq and l.bot) then l.on = nil return end   -- nao deveria: apaga
    local seg = agora - (tonumber(l.t0) or agora)
    if seg <= 0 then return end
    l.t0 = agora
    local fogo = S.labFogoDe(l.b.tom)
    local como = L.dzAnda(l, seg, fogo.temp, fogo.min)
    if not como then return end
    l.on, l.t0 = nil, nil
    if como == 'gas' then return como end   -- o andamento fica: outro botijao e segue
    S.labGastarFiltro(e)
    if como == 'fim' then
        l.m = L.dzFim(l.b, l.d)
        l.bal.vida = math.max(1, l.bal.vida - D.uso.balao)
    else l.bal = nil end
    l.b, l.d = nil, nil
    return como
end
local vista = setmetatable({}, { __mode = 'k' })   -- [e] = o que ja foi publicado
--- O que todo mundo ve no fogareiro. Nunca leva a temperatura ideal.
function S.labVistaChapa(e)
    local l = e.lab
    if type(l) ~= 'table' then return nil end
    local v = { bot = l.bot and true or nil, gas = l.bot and math.ceil(l.bot) or nil, bal = l.bal and true or nil, beq = (l.beq or l.m) and true or nil, tp = l.temp, on = l.on or nil }
    if l.b then
        v.b = { ml = math.max(0, math.floor((tonumber(l.b.ml) or 0) * (1 - l.d.f) + 0.5)), rgb = { l.b.r, l.b.g, l.b.b } }
        v.ml, v.rgb = math.floor((tonumber(l.b.ml) or 0) * l.d.c + 0.5), { L.dzCor(l.b.r, l.b.g, l.b.b) }
        v.pr = math.floor(l.d.f * 100)
        if l.on and S.labReceitas then v.z = select(4, L.dzTrecho(l.temp, S.labFogoDe(l.b.tom).temp)) end
    elseif l.m then v.ml, v.rgb, v.m = l.m.ml or 60, l.m.r and { l.m.r, l.m.g, l.m.b } or { 236, 120, 172 }, true end
    return v
end
local function chaveDe(e)
    local v = S.labVistaChapa(e)
    return v and ('%s %s %s %s'):format(v.b and v.b.ml, v.ml, v.gas and v.gas // 5, v.z) or ''
end
local function mudou(e) vista[e] = chaveDe(e) T.mudou(e) end
local function avisa(e, como)   -- acabou sozinho: quem esta perto ve e fica sabendo
    if como == 'trincou' then
        local v = { fim = 'trincou' }
        T.mostrar(e.id, v)
        SetTimeout(8000, function() if S.labVendo()[tostring(e.id)] == v then T.mostrar(e.id, nil) end end)
    end
    for _, p in ipairs(GetPlayers()) do
        local src = tonumber(p)
        local pos = S.posDe(src)
        if pos and #(pos - e.coords) <= 12.0 and GetPlayerRoutingBucket(src) == 0 then
            if como == 'fim' then S.notify(src, _T('O balão secou: o destilado está pronto no béquer.'), 'success')
            elseif como == 'gas' then S.notify(src, _T('O gás acabou e o fogo apagou. Troque o botijão para continuar.'), 'warning')
            else S.notify(src, _T('Fogo demais: a mistura subiu e o balão trincou! Perdeu a leva e o balão.'), 'error') TriggerClientEvent('d11_drogas:labTosse', src) end
        end
    end
end
local function acerta(e, agora)   -- com aviso e publicacao
    local como = S.labAcerta(e, agora)
    if como then mudou(e) avisa(e, como) return como end
    if vista[e] ~= chaveDe(e) then mudou(e) end
end
function S.labDestilaPasso(agora)
    for _, e in pairs(S.equipsTodos()) do
        if e.tipo == 'lab_chapa' and type(e.lab) == 'table' and e.lab.on then acerta(e, agora) end
    end
end
CreateThread(function()
    while true do
        Wait(D.passo * 1000)
        local ok, err = pcall(S.labDestilaPasso)
        if not ok then print('[d11_drogas] destila: ' .. tostring(err)) end
    end
end)
--- Teste (admin): adianta o que esta no fogo e o que assenta na forma, a ate 30 m -> quantos
function S.labAdiantar(c, seg)
    local n = 0
    for _, e in pairs(S.equipsTodos()) do
        local l = e.lab
        if type(l) == 'table' and #(e.coords - c) <= 30.0 then
            if e.tipo == 'lab_chapa' and l.on and l.t0 then l.t0 = l.t0 - seg n = n + 1 acerta(e) mudou(e)
            elseif e.tipo == 'lab_forma' and l.ini and not l.cr then l.ini = l.ini - seg n = n + 1 T.mudou(e) end
        end
    end
    return n
end

-- ------------------------------------------------------------------ montar e desmontar
local function aceso(src, e)
    if type(e.lab) == 'table' and e.lab.on then S.notify(src, _T('Apague o fogo antes.'), 'error') return true end
end
local function mexe(src, e, rotulo, fn)   -- uma etapa com barra: `fn` confere tudo de novo depois dela
    T.etapa(src, e, function(o)
        T.mostrar(e.id, { s = src, n = 'montar' })
        if not S.barra(src, { label = rotulo, duration = 1500, canCancel = true, anim = { dict = K.anim.mesa[1], clip = K.anim.mesa[2], flag = 1 }, near = { coords = e.coords, range = 3.5 } }) or o.sair or e.saindo then return end
        local pos = S.posDe(src)
        if not pos or S.impedido(src) or #(pos - e.coords) > 3.5 then return end
        fn(o)
    end)
end
function S.labGas(src, e)   -- liga um botijao, ou troca o que esta la
    if aceso(src, e) then return end
    if not primeiro(src, BOT) then return S.notify(src, _T('Você precisa de um mini botijão de gás.'), 'error') end
    mexe(src, e, _T('Ligando o botijão...'), function()
        local s = primeiro(src, BOT)
        if aceso(src, e) or not s then return end
        local gas, velho = tonumber((s.metadata or {}).gas) or 100, type(e.lab) == 'table' and e.lab.bot or nil
        if not T.tirar(src, s, BOT, _T('ligou no fogareiro (lab)')) then return end
        if velho and velho > 0.5 and not W:AddItem(src, BOT, 1, metaGas(velho), _T('tirou do fogareiro (lab)')) then
            W:AddItem(src, BOT, 1, metaGas(gas), 'devolvido')
            return S.notify(src, _T('Sem espaço no inventário para o botijão que está ligado.'), 'error')
        end
        lab(e).bot = gas
        mudou(e)
        S.notify(src, _T('Botijão ligado: %d%% de gás.'):format(math.ceil(gas)), 'success')
    end)
end
function S.labMontar(src, e)   -- poe o balao e o bequer que faltam
    if aceso(src, e) then return end
    local l = type(e.lab) == 'table' and e.lab or {}
    local falta = {}
    if not l.bal and not primeiro(src, BAL) then falta[#falta + 1] = _T('balão') end
    if not l.beq and not primeiro(src, BEQ) then falta[#falta + 1] = _T('béquer') end
    if #falta > 0 then return S.notify(src, _T('Falta no bolso: %s.'):format(lista(falta)), 'error') end
    mexe(src, e, _T('Montando o fogareiro...'), function()
        for campo, item in pairs({ bal = BAL, beq = BEQ }) do
            local s = not (type(e.lab) == 'table' and e.lab[campo]) and primeiro(src, item)
            if s then
                local vida = vidaDe(s)
                if T.tirar(src, s, item, _T('montou (lab)')) then lab(e)[campo] = { vida = vida } end
            end
        end
        mudou(e)
        S.notify(src, e.lab and e.lab.bot and _T('Fogareiro montado. Encha o balão com a mistura.') or _T('Fogareiro montado. Falta ligar o botijão de gás.'), 'success')
    end)
end
function S.labDesmontar(src, e)
    if aceso(src, e) then return end
    local l = e.lab
    if type(l) ~= 'table' then return end
    if l.b then return S.notify(src, _T('O balão ainda tem mistura: termine a destilação antes.'), 'error') end
    if l.m then return S.notify(src, _T('Recolha o destilado antes.'), 'error') end
    mexe(src, e, _T('Desmontando...'), function()
        if e.lab ~= l or l.on or l.b or l.m then return end
        local cheio = false
        for campo, x in pairs({ bal = { BAL, metaVida }, beq = { BEQ, metaVida }, bot = { BOT, metaGas } }) do
            local v = l[campo]
            if v then
                v = type(v) == 'table' and v.vida or v
                l[campo] = nil   -- sai antes de entregar; nao coube, volta
                if v > 0.5 and not W:AddItem(src, x[1], 1, x[2](v), _T('desmontou (lab)')) then l[campo] = campo == 'bot' and v or { vida = v } cheio = true end
            end
        end
        arruma(e)
        mudou(e)
        S.notify(src, cheio and _T('Não coube tudo no inventário: o resto ficou no fogareiro.') or _T('Peças guardadas no bolso.'), cheio and 'warning' or 'success')
    end)
end
function S.labColetar(src, e)   -- o destilado vai para o bolso dentro do bequer
    local l = e.lab
    if type(l) ~= 'table' or not l.m then return S.notify(src, _T('Ainda não tem destilado pronto.'), 'error') end
    mexe(src, e, _T('Recolhendo o destilado...'), function()
        local m = e.lab == l and l.m
        if not m then return end
        local d, velha = T.copia(m), not m.temp
        d.t = os.time()
        if l.beq then d.beq = math.max(1, math.floor(l.beq.vida - D.uso.bequer + 0.5)) end
        l.m = nil
        if not W:AddItem(src, DES, 1, d, _T('destilou (lab)')) then l.m = m return S.notify(src, _T('Sem espaço no inventário.'), 'error') end
        l.beq = nil
        arruma(e)
        mudou(e)
        if velha then return S.notify(src, _T('Destilado no bolso. Despeje na forma antes que esfrie.'), 'success') end   -- calda de antes da destilacao
        S.labNota(src, m.lote, { temp = m.temp, min = m.min })
        local dif = m.temp - S.labFogoDe(m.tom).temp
        local dica = dif < -D.folga and _T('Fogo mais baixo que o ideal.') or dif > D.folga and _T('Fogo mais alto que o ideal.') or _T('No ponto da receita!')
        S.notify(src, _T('%s Média de %d °C em %d min (lote %s): %d cristais. Despeje na forma antes que esfrie.'):format(dica, m.temp, m.min, m.lote or '?', m.rend), math.abs(dif) <= 8 and 'success' or 'warning', 9000)
    end)
end
--- O que impede recolher o fogareiro (mensagem) ou nil
function S.labChapaOcupada(e)
    local l = e.lab
    if type(l) ~= 'table' or not next(l) then return nil end
    if l.on then return _T('Apague o fogo antes.') end
    if l.m then return _T('Recolha o destilado antes.') end
    if l.b then return _T('O balão ainda tem mistura: termine a destilação antes.') end
    if l.bot or l.bal or l.beq then return _T('Desmonte o fogareiro antes: tem peça nele.') end
end
--- Para o cheiro e o vapor (server/lab_ar.lua): nil (apagado) | 'under' | 'in' | 'over'
function S.labEvapora(e)
    local l = e.lab
    if type(l) ~= 'table' or not l.on or not l.b or not S.labReceitas then return nil end
    return (select(4, L.dzTrecho(l.temp, S.labFogoDe(l.b.tom).temp)))
end
function S.labCartaoChapa(e, d)
    local v = S.labVistaChapa(e) or {}
    d.dz = { on = v.on == true, temp = v.tp or D.comeca, gas = v.gas or false, pr = v.pr or false, m = v.m == true, falta = not v.on and not v.m and L.dzFalta(type(e.lab) == 'table' and e.lab or {}) or {} }
end

-- ------------------------------------------------------------------ encher o balao (cena: client/lab_destila.lua)
function S.labEncher(src, e)
    if not S.labPronto(src) or aceso(src, e) then return end
    local l = type(e.lab) == 'table' and e.lab or {}
    if l.m then return S.notify(src, _T('Recolha o destilado antes.'), 'error') end
    if l.b then return S.notify(src, _T('O balão já tem mistura.'), 'error') end
    if not (l.bal and l.beq) then return S.notify(src, _T('Monte o balão e o béquer no fogareiro antes.'), 'error') end
    local f = primeiro(src, MIS)
    if not f then return S.notify(src, _T('Traga a mistura do Kit de química.'), 'error') end
    T.etapa(src, e, function(o)
        local m0 = T.copia(f.metadata)
        if not m0.tom then m0.r, m0.g, m0.b, m0.ml = 236, 120, 172, 60 end   -- mistura de antes da quimica v2
        local ml = math.max(1, tonumber(m0.ml) or 40)
        o.q = { t = 'encher' }
        T.mostrar(e.id, { s = src, n = 'encher' })
        TriggerClientEvent('d11_drogas:labBalao', src, e.id, { cor = { m0.r, m0.g, m0.b }, ml = ml })
        if not T.cena(src, o, e, 150) or not o.q.parte then return S.notify(src, _T('Você parou. A mistura continua com você.'), 'info') end
        if type(e.lab) ~= 'table' or e.lab.b or not e.lab.bal then return end
        local s   -- o endereco pode ter mudado: acha a mesma pelo lote
        for _, x in ipairs(W:FindAllItems(src, MIS) or {}) do if not s and (x.metadata or {}).lote == m0.lote then s = x end end
        if not s or not T.tirar(src, s, MIS, _T('encheu o balão (lab)')) then return S.notify(src, _T('Cadê a mistura?'), 'error') end
        local parte = o.q.parte
        m0.frio = (tonumber(m0.frio) or 0) + L.labEsfriou(K.esfria, m0.t, os.time())
        m0.t, m0.cheio, m0.ml, m0.ferv = nil, parte, math.max(1, math.floor(ml * parte + 0.5)), nil
        e.lab.b, e.lab.d, e.lab.temp = m0, L.dzNovo(), e.lab.temp or D.comeca
        mudou(e)
        local perdeu = math.floor(ml * (1 - parte) + 0.5)
        S.notify(src, perdeu >= 2 and _T('Balão cheio, mas %d ml caíram fora: vai render menos.'):format(perdeu) or _T('Balão cheio, sem derramar. Acenda o fogo.'), perdeu >= 2 and 'warning' or 'success')
    end)
end
function T.acoes.encheu(_, _, o, q, _, v)
    if q.t ~= 'encher' or GetGameTimer() - o.ini < D.minEnche then return end
    q.parte = math.max(0.05, math.min(1.0, v / 1000))
    o.fim = true
end

-- ------------------------------------------------------------------ o painel do fogo
function S.labFogo(src, e)
    if not S.labPronto(src) then return end
    if type(e.lab) == 'table' and e.lab.m then return S.notify(src, _T('Recolha o destilado antes.'), 'error') end
    T.etapa(src, e, function(o)
        local l = lab(e)
        l.temp = l.temp or D.comeca
        o.q = { t = 'fogo' }
        T.mostrar(e.id, { s = src, n = 'fogo' })
        TriggerClientEvent('d11_drogas:labPainel', src, e.id, { temp = l.temp })
        T.cena(src, o, e, 600)
        if e.lab == l and o.q.mudou then mudou(e) end
        arruma(e)
    end)
end
function T.acoes.temp(_, e, _, q, _, v)
    local l = e.lab
    if q.t ~= 'fogo' or type(l) ~= 'table' or v < D.temp[1] or v > D.temp[2] then return end
    if l.on and acerta(e) then return end   -- fecha a conta do trecho na temperatura velha
    l.temp, q.mudou = v, true
    mudou(e)
end
function T.acoes.acende(src, e, _, q)
    local l = e.lab
    if q.t ~= 'fogo' or type(l) ~= 'table' or l.on then return end
    local falta = L.dzFalta(l)
    if #falta > 0 then return S.notify(src, _T('Não acende. Falta: %s.'):format(lista(falta)), 'error') end
    l.on, l.t0 = true, os.time()
    mudou(e)
    S.labCheiroRoupa(src)
end
function T.acoes.apaga(_, e, _, q)
    local l = e.lab
    if q.t ~= 'fogo' or type(l) ~= 'table' or not l.on or acerta(e) then return end
    l.on, l.t0 = nil, nil
    mudou(e)
end
