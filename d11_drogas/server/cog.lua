-- d11_drogas (servidor): DLC de cogumelos, a "Lua" (nivel 3; spec docs/SPEC-DROGAS-COGUMELOS.md). As contas estao em
-- shared/cog.lua (L.cog*), testadas em tests/cog_spec.lua. FATIA 1: fecundar na mao (§7) e o kit de teste.
-- FATIA 2: prateleira de aco, ventilador e triturador no mundo (colocar e recolher sao do server/main.lua e do itens.lua); as 9 vagas da
-- prateleira de aco guardam so saco fecundado, que descansa e contamina la.
-- FATIA 3 (refeita na 0.60.0, spec §23): a PRATELEIRA DE CANTEIROS no lugar da caixa de cultivo. 3 andares, cada um um canteiro aberto; quem mexe
-- puxa o andar (uma trava por jogador, e todos veem o andar sair). Terra, bloco do saco, acomodar, borrifar, medidor espetado, tratar mofo e praga,
-- colher um a um, esvaziar. Nao tem tela: o relogio comeca quando o andar volta para o lugar com o bloco acomodado e a terra molhada.
-- FATIA 4a: secadora (um cogumelo fresco por lugar, cada um com a sua barra; o vento do ventilador acelera; pegar os secos).
local W = exports.whip_core
local C, L, S = Drogas.Config, Drogas.L, Drogas.S
local K = C.Cog

local ocupado = {}
local function sozinho(src, fn)
    if ocupado[src] then return S.notify(src, _T('Termine o que está fazendo.'), 'error') end
    ocupado[src] = true
    CreateThread(function()
        local ok, err = pcall(fn)
        ocupado[src] = nil
        if not ok then print('[d11_drogas] cog: ' .. tostring(err)) end
    end)
end

--- Substrato que o jogador tem: o primeiro da ordem de K.substratos (a escolha por menu entra com o cliente do nivel 3).
local function substratoDe(src)
    for _, s in ipairs(K.substratos) do
        if W:HasItem(src, 'd11_drogas_cog_substrato_' .. s, 1) then return s end
    end
end

--- Metadata do saco fecundado: variedade, substrato, lote e quando (o descanso se conta a partir daqui: L.cogDescansou).
function S.cogSacoNovo(var, sub, agora)
    return { var = var, varNome = K.variedades[var].nome, sub = sub, subNome = K.subNome[sub], lote = L.cogLote(S.rng), em = agora, desde = agora, desc = 0 }
end

-- §7 e §22: fecundar e uma cena 3D (client/cog_cena.lua). Usar o substrato (o que ele quer; o esporo nao se usa) abre a bancada na frente do jogador com
-- o substrato em saco e os saquinhos de esporo que ele tem; ele leva um saquinho em cima do saco e despeja. So no fim o servidor gasta 1 + 1 e entrega o saco.
local fecundando = {}   -- [src] = { sub, desde } enquanto a bancada esta aberta
local function bancada(src, sub)   -- o que a cena mostra agora; false = nao da mais
    local blocos = 0
    for _, f in ipairs(W:FindAllItems(src, 'd11_drogas_cog_substrato_' .. sub) or {}) do blocos = blocos + (tonumber(f.amount) or 1) end
    local esporos = {}
    for _, var in ipairs(K.ordem) do
        local n = 0
        for _, f in ipairs(W:FindAllItems(src, Drogas.cogItem('esporo', var)) or {}) do n = n + (tonumber(f.amount) or 1) end
        if n > 0 then esporos[#esporos + 1] = { var = var, nome = K.variedades[var].nome, n = n } end
    end
    if blocos < 1 or #esporos == 0 then return false end
    return { sub = sub, subNome = K.subNome[sub], blocos = blocos, esporos = esporos }
end
local function fecundar(sub)   -- sub = nil: usou um esporo, vale o primeiro substrato que tiver
    return function(src)
        if not K.ligado then return false end
        local s = sub or substratoDe(src)
        if not s then S.notify(src, _T('Você precisa de um substrato (palha, madeira ou grão).'), 'error') return false end
        local st = bancada(src, s)
        if not st then S.notify(src, _T('Você precisa de um esporo para fecundar o substrato.'), 'error') return false end
        local por = S.impedido(src)
        if por then S.notify(src, por, 'error') return false end
        -- bancada que ficou aberta (deslogou no meio): 5 s depois, usar de novo abre outra. Nada foi gasto.
        if (fecundando[src] and S.agora() - fecundando[src].desde < 5) or ocupado[src] then S.notify(src, _T('Termine o que está fazendo.'), 'error') return false end
        fecundando[src] = { sub = s, desde = S.agora() }
        TriggerClientEvent('d11_drogas:cogFecundar', src, st)
        return false   -- o item so sai no fim da cena
    end
end
--- Evento d11_drogas:cogFecundou: var = a variedade despejada no saco, ou 'sair' (fechou a bancada).
function S.cogFecundou(src, var)
    local f = fecundando[src]
    if not f then return end
    if var == 'sair' or not K.variedades[var] then fecundando[src] = nil return end
    if S.agora() - f.desde < K.fecundar.minimo then return end   -- ninguem despeja tao rapido
    local por = S.impedido(src)
    if por then   -- caiu ou foi algemado no ultimo instante: nada se gasta
        fecundando[src] = nil
        S.notify(src, por, 'error')
        return TriggerClientEvent('d11_drogas:cogFecundar', src, false)
    end
    sozinho(src, function()
        local esporo, bloco = Drogas.cogItem('esporo', var), 'd11_drogas_cog_substrato_' .. f.sub
        local function fim(msg, tipo)
            if msg then S.notify(src, msg, tipo or 'error') end
            if fecundando[src] == f then fecundando[src] = nil end   -- um esporo por substrato: despejou, acabou. Para outro saco, usa outro substrato
            TriggerClientEvent('d11_drogas:cogFecundar', src, false)
        end
        if not W:RemoveItem(src, esporo, 1, false, 'fecundou') then return fim(_T('Cadê o esporo?')) end
        if not W:RemoveItem(src, bloco, 1, false, 'fecundou') then
            W:AddItem(src, esporo, 1, false, 'devolvido')
            return fim(_T('Cadê o substrato?'))
        end
        if not W:AddItem(src, 'd11_drogas_cog_saco', 1, S.cogSacoNovo(var, f.sub, S.agora()), _T('fecundou substrato')) then
            W:AddItem(src, esporo, 1, false, 'devolvido')
            W:AddItem(src, bloco, 1, false, 'devolvido')
            return fim(_T('Sem espaço para o saco.'))
        end
        fim(_T('Saco fecundado: %s em %s. Deixe descansar.'):format(K.variedades[var].nome, K.subNome[f.sub]), 'success')
    end)
end
--- Os borrifadores do jogador, do mais vazio para o mais cheio: { addr, m = metadata, n = borrifadas }.
function S.borrifadores(src)
    local t = {}
    for _, f in ipairs(W:FindAllItems(src, 'd11_drogas_borrifador') or {}) do
        local m = f.metadata or {}
        t[#t + 1] = { addr = f.addr, m = m, n = math.max(0, math.min(K.borrifador.usos, tonumber(m.usos) or K.borrifador.usos)) }
    end
    table.sort(t, function(a, b) return a.n < b.n end)
    return t
end
function S.borrGravar(b, n)
    local m = {}
    for k, v in pairs(b.m) do m[k] = v end
    m.usos, m.usosNome = n, n > 0 and _T('%d borrifadas'):format(n) or _T('Vazio')
    return b.addr ~= nil and W:SetItemMetadata(b.addr, m, { replace = true }) ~= false
end
--- O que o jogador tem para o canteiro alem dos sacos (as pecas que aparecem ao lado do andar puxado): terra, agua no borrifador e medidor.
function S.cogBolso(src)
    local terra = 0
    for _, f in ipairs(W:FindAllItems(src, 'd11_drogas_cog_terra') or {}) do terra = terra + (tonumber(f.amount) or 1) end
    local bs, borr = S.borrifadores(src), false
    for _, b in ipairs(bs) do borr = (borr or 0) + b.n end
    return { terra = terra, borr = borr, med = W:HasItem(src, 'd11_drogas_cog_medidor', 1) == true }
end

--- /drogaskit cog: o que da para testar hoje (fecundar) e os itens das proximas fatias.
function S.cogKit(src)
    local kit = { { 'd11_drogas_cog_terra', 4 }, { 'd11_drogas_cog_canteiros', 1 }, { 'd11_drogas_cog_prateleira', 1 }, { 'd11_drogas_cog_secadora', 1 },
        { 'd11_drogas_cog_ventilador', 1 }, { 'd11_drogas_cog_medidor', 1 }, { 'd11_drogas_borrifador', 1 }, { 'd11_drogas_cog_triturador', 1 },
        { 'd11_drogas_cog_capsula_vazia', 20 }, { 'd11_drogas_cog_calmante', 3 }, { 'd11_drogas_saquinho', 10 } }
    for _, s in ipairs(K.substratos) do kit[#kit + 1] = { 'd11_drogas_cog_substrato_' .. s, 3 } end
    for _, v in ipairs(K.ordem) do kit[#kit + 1] = { Drogas.cogItem('esporo', v), 2 } end
    if K.doce then kit[#kit + 1] = { 'd11_drogas_cog_base', 5 } end
    for _, k in ipairs(kit) do
        if C.Itens[k[1]].stack then W:AddItem(src, k[1], k[2], false, 'drogaskit cog (teste)')
        else for _ = 1, k[2] do W:AddItem(src, k[1], 1, false, 'drogaskit cog (teste)') end end
    end
    -- fatia 5: um de cada produto para provar a viagem (Olho-de-lua e Mortis, a dos zumbis)
    for _, var in ipairs({ 'lua', 'mortis' }) do
        for _, tipo in ipairs({ 'pacote1', 'capsula', K.doce and 'comestivel' or nil }) do W:AddItem(src, Drogas.cogItem(tipo, var), 2, L.cogMeta(var, 'CG-KIT', 70), 'drogaskit cog (teste)') end
    end
    -- a bandeja: secos para o triturador, po para as capsulas, capsulas prontas para o saquinho
    for _, x in ipairs({ { 'seco', 10 }, { 'po', 20 }, { 'capsula', 10 } }) do W:AddItem(src, Drogas.cogItem(x[1], 'roxo'), x[2], L.cogMeta('roxo', 'CG-KIT', 80), 'drogaskit cog (teste)') end
    S.notify(src, _T('Kit dos cogumelos entregue.'), 'success')
end

-- ------------------------------------------------------------------ fatia 2: prateleira de aco (§8) e prateleira de canteiros (§23)
local function estado(e)   -- prateleira de aco: o que esta nas vagas (so saco)
    e.cog = type(e.cog) == 'table' and e.cog or {}
    e.cog.v = type(e.cog.v) == 'table' and e.cog.v or {}
    for k, v in pairs(e.cog.v) do if v.t ~= 'saco' then e.cog.v[k] = nil end end   -- ate a 0.37 a vaga aceitava bandeja de secar e ate a 0.59 caixa de cultivo: sairam (secadora e prateleira de canteiros)
    return e.cog
end
local function secEst(e)   -- a secadora: cog.s['1'..'24'] = o cogumelo de cada lugar
    e.cog = type(e.cog) == 'table' and e.cog or {}
    e.cog.s = type(e.cog.s) == 'table' and e.cog.s or {}
    return e.cog
end
local function cantEst(e)   -- prateleira de canteiros: cog.a['1'..'3'] = { c = canteiro (nil = sem terra), med = medidor espetado }
    e.cog = type(e.cog) == 'table' and e.cog or {}
    e.cog.a = type(e.cog.a) == 'table' and e.cog.a or {}
    return e.cog
end
local function andarDe(e, k)   -- o andar k (nasce na primeira vez que mexem nele)
    local cog = cantEst(e)
    cog.a[k] = type(cog.a[k]) == 'table' and cog.a[k] or {}
    return cog.a[k]
end
local function mudou(e) S.sujar(e) S.publicar() S.salvar() end

-- A prateleira de canteiros e de um jogador por vez, e ele puxa um andar de cada vez. Uma trava por jogador: travas[src] = { id, k }.
-- Enquanto a trava vale, todos veem o andar puxado para a frente. Quando ela cai (guardou, saiu de perto, caiu, foi algemado, saiu do jogo)
-- o andar volta para o lugar e, se o canteiro esta pronto (bloco acomodado e terra molhada), o relogio comeca: L.cogGuardar.
local OCUPADA = S.OCUPADO
local travas = {}
local function largar(src, calado)
    local t = travas[src]
    travas[src] = nil
    if not t then return end
    local e = S.equipsTodos()[t.id]
    if not e or C.Equip[e.tipo].cog ~= 'cant' then return end
    local a = cantEst(e).a[t.k]
    local comecou = a ~= nil and a.c ~= nil and L.cogGuardar(a.c, S.agora(), S.rng)
    mudou(e)   -- todos veem o andar voltar
    if comecou and not calado then S.notify(src, _T('Andar guardado. Agora é esperar e ficar de olho.'), 'success') end
end
local function vale(quem, e)   -- a trava de `quem` nesse equipamento ainda vale? (pode mexer e esta perto)
    local p = S.posDe(quem)
    return p ~= nil and GetPlayerRoutingBucket(quem) == 0 and #(p - e.coords) <= C.Equip.alcance + 2.5 and not S.impedido(quem)
end
local function outroMexe(src, e)
    local dono = src and S.usoDono(e)   -- so com a tela aberta tambem conta
    if dono and dono ~= src then return true end
    for outro, t in pairs(travas) do
        if outro ~= src and t.id == e.id then
            if vale(outro, e) then return true end
            largar(outro, true)
        end
    end
    return false
end
local function minha(src, e, k) local t = travas[src] return t ~= nil and t.id == e.id and t.k == k end
local function puxados(e)   -- { ['2'] = true }: os andares que alguem esta mexendo
    local t = {}
    for _, x in pairs(travas) do if x.id == e.id then t[x.k] = true end end
    return t
end

function S.cogVista(e)   -- o que todos veem (server/main.lua, publicar)
    local k = C.Equip[e.tipo].cog
    if k == 'prat' then return L.cogPratVista(estado(e), S.agora()) end
    if k == 'sec' then return L.cogSecVista(secEst(e)) end
    if k == 'cant' then return L.cogCantVista(cantEst(e), S.agora(), puxados(e)) end
end
function S.cogCartao(e, d, src)
    d.cog = C.Equip[e.tipo].cog
    if d.cog == 'trit' then d.buds, d.usando = C.Equip.cog_trit.buds, e.usando == true end
    if d.cog == 'sec' then   -- anda ate agora para as barras e o vento estarem em dia
        local cog = secEst(e)
        if L.cogSecAndar(cog, S.agora(), S.cogVento(e)) then S.sujar(e) S.publicar() end
        d.conta, d.cabe, d.vento, d.itens = L.cogSecConta(cog), L.cogSecLugares(), cog.vento, L.cogSecInfo(cog)
    elseif d.cog == 'prat' then
        if L.cogPratAndar(estado(e), S.agora(), S.rng) then S.sujar(e) S.publicar() end
        d.conta, d.cabe, d.itens = L.cogPratConta(estado(e)), L.cogVagas(), L.cogPratInfo(estado(e), S.agora())
    elseif d.cog == 'cant' then   -- os andares, de baixo para cima. O numero da umidade so vem do andar que tem medidor espetado
        local cog, agora = cantEst(e), S.agora()
        if L.cogCantAndar(cog, agora, S.rng) then S.sujar(e) S.publicar() end
        d.conta, d.cabe, d.itens = L.cogCantConta(cog, agora), L.cogAndares(), L.cogCantInfos(cog, agora)
        for _, x in ipairs(d.itens) do x.outro = src ~= nil and outroMexe(src, e) end   -- outro jogador esta nessa prateleira
    end
end

function S.cogOcupado(e)   -- o que impede recolher (mensagem) ou nil
    local k = C.Equip[e.tipo].cog
    if k == 'prat' and L.cogPratConta(estado(e)).total > 0 then return _T('Esvazie a prateleira antes.') end
    if k == 'cant' then
        if outroMexe(nil, e) then return OCUPADA end
        local n = L.cogCantConta(cantEst(e), S.agora())
        if n.med > 0 then return _T('Tire os medidores dos canteiros antes.') end
        if n.terra > 0 then return _T('Esvazie os canteiros antes.') end
    end
    if k == 'sec' and L.cogSecConta(secEst(e)).total > 0 then return _T('Tire os cogumelos da secadora antes.') end
end
local LIMITE = { cog_prat = { function() return K.prateleira.porPersonagem end, _T('prateleiras') }, cog_sec = { function() return K.secar.porPersonagem end, _T('secadoras') },
    cog_cant = { function() return K.canteiros.porPersonagem end, _T('prateleiras de canteiros') } }
function S.cogPodeColocar(src, tipo)
    if not K.ligado then return false, _T('Ainda não dá para usar isso.') end
    local lim = LIMITE[tipo]
    if not lim then return true end
    local char, n = W:GetCharId(src), 0
    for _, e in pairs(S.equipsTodos()) do if e.tipo == tipo and e.char == char then n = n + 1 end end
    if n >= lim[1]() then return false, _T('Você já tem %d %s montadas.'):format(n, lim[2]) end
    return true
end
function S.cogColocou(tipo)
    if tipo == 'cog_prat' then return _T('Prateleira montada: %d vagas para o saco fecundado descansar.'):format(L.cogVagas()) end
    if tipo == 'cog_cant' then return _T('Prateleira de canteiros montada: %d andares. Puxe um andar para mexer nele.'):format(L.cogAndares()) end
    if tipo == 'cog_vent' then return _T('Ventilador no lugar e ligado.') end
    if tipo == 'cog_trit' then return _T('Triturador no lugar. Passe os cogumelos secos para virar pó.') end
    if tipo == 'cog_sec' then return _T('Secadora montada: %d lugares, um cogumelo em cada. Com o ventilador apontado seca mais rápido.'):format(L.cogSecLugares()) end
    return C.Equip[tipo].nome .. _T(' no lugar.')
end

local SO_PRAT = { saco = true, tirar = true }   -- so na prateleira de aco
local SO_SEC = { por = true, encher = true, pegar = true, todos = true, jogar = true }   -- so na secadora
local function tipoDa(acao) return SO_PRAT[acao] and 'prat' or SO_SEC[acao] and 'sec' or 'cant' end   -- o resto e da prateleira de canteiros
local function pratPerto(src, id, acao)
    local e = S.equipsTodos()[id]
    if not e or C.Equip[e.tipo].cog ~= tipoDa(acao) then return nil, _T('Isso não existe mais.') end
    local p = S.posDe(src)
    if not p or GetPlayerRoutingBucket(src) ~= 0 or #(p - e.coords) > C.Equip.alcance + 1.5 then return nil, _T('Chegue mais perto.') end
    return e
end
local function tirarItem(src, f, item, motivo)   -- o mesmo slot que foi lido, nao qualquer um com o mesmo nome
    if f and f.addr then return W:StoreTake(f.addr, 1, { item = item, reason = motivo }) and true or false end
    return W:RemoveItem(src, item, 1, false, motivo)
end

local acoesVaga = {}
function acoesVaga.saco(src, e, k, qual)   -- qual = numero do saco na lista do painel (S.cogLista)
    local f = (W:FindAllItems(src, 'd11_drogas_cog_saco') or {})[qual or 1]
    if not f then return S.notify(src, _T('Você precisa de um Saco fecundado.'), 'error') end
    local vaga = L.cogPorSaco(f.metadata or {}, S.agora(), S.rng)
    if not vaga.m.var or not K.variedades[vaga.m.var] then return S.notify(src, _T('Esse saco não serve.'), 'error') end
    if not tirarItem(src, f, 'd11_drogas_cog_saco', _T('saco na prateleira')) then return end
    local cog = estado(e)
    if S.equipsTodos()[e.id] ~= e or cog.v[k] then   -- recolheram, ou outro jogador ocupou a vaga antes
        W:AddItem(src, 'd11_drogas_cog_saco', 1, f.metadata or false, _T('saco devolvido'))
        return S.notify(src, _T('Essa vaga já foi ocupada.'), 'error')
    end
    cog.v[k] = vaga
    mudou(e)
    S.notify(src, _T('Saco na prateleira. Aqui ele descansa melhor.'), 'success')
end
function acoesVaga.tirar(src, e, k)
    local cog = estado(e)
    local v = cog.v[k]
    if not v then return end
    cog.v[k] = nil   -- sai antes de entregar: dois jogadores ao mesmo tempo, so um leva
    if not W:AddItem(src, 'd11_drogas_cog_saco', 1, L.cogTirarSaco(v, S.agora()), _T('saco da prateleira')) then
        if not cog.v[k] then cog.v[k] = v end
        return S.notify(src, _T('Sem espaço no inventário.'), 'error')
    end
    mudou(e)
end
-- ------------------------------------------------------------------ fatia 3: montar o canteiro (§9, §23.2), tratar (§10) e colher (§11)
-- o canteiro (com terra) do andar k, ja andado ate agora; nil e avisa se nao tem. perdidoServe: vale mesmo perdido (medidor)
local function canteiroDe(src, e, k, perdidoServe)
    local a = cantEst(e).a[k]
    if not a or not a.c then S.notify(src, _T('Ponha a terra primeiro.'), 'error') return nil end
    L.cogSimular(a.c, S.agora(), S.rng, 0)
    if not perdidoServe and L.cogPasso(a.c, S.agora()) == 'perdida' then S.notify(src, _T('Esse canteiro está perdido: esvazie.'), 'error') return nil end
    return a.c, a
end

function acoesVaga.terra(src, e, k)
    local a = andarDe(e, k)
    if a.c then return S.notify(src, _T('Esse canteiro já tem terra.'), 'error') end
    if not W:RemoveItem(src, 'd11_drogas_cog_terra', 1, false, _T('terra no canteiro')) then return S.notify(src, _T('Você precisa de Terra de cultivo.'), 'error') end
    if a.c or S.equipsTodos()[e.id] ~= e then return W:AddItem(src, 'd11_drogas_cog_terra', 1, false, _T('terra devolvida')) end
    a.c = L.cogMontar()
    mudou(e)
end
function acoesVaga.subst(src, e, k, qual)
    local c = canteiroDe(src, e, k)
    if not c then return end
    if c.var then return S.notify(src, _T('Esse canteiro já tem substrato.'), 'error') end
    local f = (W:FindAllItems(src, 'd11_drogas_cog_saco') or {})[qual or 1]
    if not f then return S.notify(src, _T('Você precisa de um Saco fecundado.'), 'error') end
    local ok, why = L.cogPorSubstrato(c, f.metadata or {}, S.agora())
    if not ok then return S.notify(src, why == 'ruim' and _T('Esse saco está contaminado ou velho demais: não serve.') or _T('Esse saco não serve.'), 'error') end
    if not tirarItem(src, f, 'd11_drogas_cog_saco', _T('saco no canteiro')) then
        c.var, c.sub, c.lote, c.descanso = nil, nil, nil, nil
        return
    end
    mudou(e)
end
function acoesVaga.acomodar(src, e, k, nota)
    local c = canteiroDe(src, e, k)
    if not c then return end
    if not c.var or c.comecou then return S.notify(src, _T('Agora não dá para acomodar.'), 'error') end
    if c.acomFeito then return S.notify(src, _T('Já está acomodado.'), 'info') end
    c.acom, c.acomFeito = math.max(0, math.min(K.acomodar, nota or 0)), true
    mudou(e)
end
function acoesVaga.borrifar(src, e, k)
    local c = canteiroDe(src, e, k)
    if not c then return end
    local bs, f = S.borrifadores(src), nil
    if #bs == 0 then return S.notify(src, _T('Você precisa de um Borrifador com água.'), 'error') end
    for i = #bs, 1, -1 do if bs[i].n > 0 then f = bs[i] end end   -- o que esta mais perto de acabar
    if not f then return S.notify(src, _T('Borrifador vazio. Encha numa torneira, hidrante, rio, mar ou no Reservatório.'), 'error') end
    if not S.borrGravar(f, f.n - 1) then return S.notify(src, _T('Não deu para usar o borrifador. Tente de novo.'), 'error') end
    L.cogBorrifar(c, S.agora())
    mudou(e)
    TriggerClientEvent('d11_drogas:cogTerra', src, e.id, tonumber(k), L.cogAndarInfo(cantEst(e).a[k], S.agora()))   -- a umidade de agora, a cada jato: o cartao so volta quando a mao para
end
function acoesVaga.limpar(src, e, k)
    local c = canteiroDe(src, e, k)
    if not c then return end
    if not c.prob then return S.notify(src, _T('Não tem nada para limpar.'), 'info') end
    if c.prob.tipo == 'praga' then
        if not W:RemoveItem(src, 'd11_drogas_fungicida', 1, false, _T('tratou praga do canteiro')) then return S.notify(src, _T('Você precisa de um Spray fungicida.'), 'error') end
        L.cogTratar(c, 'fungicida')
        S.notify(src, _T('Praga tratada.'), 'success')
    else
        L.cogTratar(c, 'arrancar')
        S.notify(src, _T('Você arrancou o canto mofado. O canteiro vai render menos.'), 'success')
    end
    mudou(e)
end
-- Dar o cogumelo pode esperar; se nesse meio tempo o andar trocar de mao, o outro leria a conta velha e sairia um a mais (RELEASE-DROGAS
-- B2). So uma entrega por vez em cada canteiro; a conta so anda quando o item chegou.
local colhendo = setmetatable({}, { __mode = 'k' })   -- [canteiro] = true
local colher
function acoesVaga.colher(src, e, k)
    local c = canteiroDe(src, e, k)
    if not c then return end
    if colhendo[c] then return S.notify(src, OCUPADA, 'error') end
    colhendo[c] = true
    local ok, err = pcall(colher, src, e, c)
    colhendo[c] = nil
    if not ok then error(err, 0) end
end
colher = function(src, e, c)
    local agora = S.agora()
    if L.cogPasso(c, agora) ~= 'colher' then return S.notify(src, _T('Ainda não dá para colher.'), 'error') end
    local h = L.cogColheita(c, agora)
    if not h then return end
    if h.n > 0 then
        local meta = L.cogMeta(c.var, c.lote, h.q)
        meta.colhido = h.em   -- o fresco murcha a partir daqui (igual na leva toda, para empilhar)
        if not W:AddItem(src, Drogas.cogItem('fresco', c.var), 1, meta, _T('colheu cogumelo')) then return S.notify(src, _T('Sem espaço no inventário.'), 'error') end
    else h.feitos = -1 end   -- leva que nao deu nada: so vira a pagina
    local nome = K.variedades[c.var].nome
    local fim, mais = L.cogColheuUm(c, agora)
    if fim then
        S.notify(src, h.n == 0 and _T('Essa leva não deu nada.') or mais and _T('Leva colhida: %d de %s. O canteiro volta para a teia.'):format(h.n, nome)
            or _T('Última leva colhida: %d de %s. O substrato acabou: esvazie o canteiro.'):format(h.n, nome), h.n == 0 and 'error' or 'success')
    end
    mudou(e)
end
function acoesVaga.esvaziar(src, e, k)   -- joga fora o que tem dentro: a bandeja volta sem terra
    local a = cantEst(e).a[k]
    if not a or not a.c then return end
    if colhendo[a.c] then return S.notify(src, OCUPADA, 'error') end
    if a.med then return S.notify(src, _T('Tire o medidor antes de esvaziar.'), 'error') end
    a.c = nil
    mudou(e)
    S.notify(src, _T('Canteiro esvaziado.'), 'success')
end
-- O medidor fica espetado na terra (sai do bolso) e mostra o numero para quem abre a prateleira; puxar devolve.
function acoesVaga.medidor(src, e, k)
    local c, a = canteiroDe(src, e, k, true)
    if not c then return end
    if a.med then return S.notify(src, _T('Esse canteiro já tem um medidor.'), 'info') end
    if not W:RemoveItem(src, 'd11_drogas_cog_medidor', 1, false, _T('medidor no canteiro')) then return S.notify(src, _T('Você precisa de um Medidor de umidade.'), 'error') end
    if a.med or not a.c or S.equipsTodos()[e.id] ~= e then return W:AddItem(src, 'd11_drogas_cog_medidor', 1, false, _T('medidor devolvido')) end
    a.med = true
    mudou(e)
end
function acoesVaga.tirarmed(src, e, k)
    local a = cantEst(e).a[k]
    if not a or not a.med then return end
    a.med = nil   -- sai antes de entregar: dois ao mesmo tempo, so um leva
    if not W:AddItem(src, 'd11_drogas_cog_medidor', 1, false, _T('medidor do canteiro')) then
        a.med = true
        return S.notify(src, _T('Sem espaço no inventário.'), 'error')
    end
    mudou(e)
end

-- ------------------------------------------------------------------ fatia 4: secar na secadora (§12.1)
-- vento na secadora: o melhor entre os ventiladores ligados que pegam nela (mais de um nao acelera)
function S.cogVento(e)
    local p = { x = e.coords.x, y = e.coords.y, z = e.coords.z + C.Equip.cog_sec.meio }
    local melhor = 'fora'
    for _, v in pairs(S.equipsTodos()) do
        if v.tipo == 'cog_vent' and v.ligado then
            local m = L.cogVento({ x = v.coords.x, y = v.coords.y, z = v.coords.z, h = v.h or 0, g = v.mira and v.mira.g or 0 }, p)
            if m == 'perto' then return 'perto' end
            if m == 'longe' then melhor = 'longe' end
        end
    end
    return melhor
end
--- "Ajustar a direção" do ventilador (evento d11_drogas:mirar, o mesmo da lampada). As secadoras andam ate agora com o vento de antes.
function S.cogMirar(src, e, g)
    if e.tipo ~= 'cog_vent' or not e.mira or e.mira.g == g then return end
    local t, secs = S.agora(), {}
    for _, o in pairs(S.equipsTodos()) do
        if o.tipo == 'cog_sec' then
            secs[#secs + 1] = o
            if L.cogSecAndar(secEst(o), t, S.cogVento(o)) then S.sujar(o) end
        end
    end
    e.mira = { g = g, i = 0 }
    S.sujar(e)
    local perto, longe = 0, 0
    for _, o in ipairs(secs) do
        local m = e.ligado and L.cogVento({ x = e.coords.x, y = e.coords.y, z = e.coords.z, h = e.h or 0, g = g }, { x = o.coords.x, y = o.coords.y, z = o.coords.z + C.Equip.cog_sec.meio }) or 'fora'
        if m == 'perto' then perto = perto + 1 elseif m == 'longe' then longe = longe + 1 end
        if L.cogSecAndar(secEst(o), t, S.cogVento(o)) then S.sujar(o) end   -- o vento novo ja aparece no painel dela
    end
    S.publicar()
    if not e.ligado then return S.notify(src, _T('Ventilador apontado. Ele está desligado.'), 'info') end
    if perto + longe == 0 then return S.notify(src, _T('Ventilador apontado. Nenhuma secadora no vento.'), 'info') end
    S.notify(src, perto > 0 and _T('Ventilador apontado: %d secadora(s) com vento forte.'):format(perto) or _T('Ventilador apontado: %d secadora(s) com vento fraco. Chegue mais perto para secar mais rápido.'):format(longe), 'success')
end
local function secAndada(e)   -- a secadora, andada ate agora
    local cog = secEst(e)
    L.cogSecAndar(cog, S.agora(), S.cogVento(e))
    return cog
end
-- os montes de cogumelo fresco do jogador, na ordem da lista do painel
local function frescos(src)
    local t = {}
    for _, var in ipairs(K.ordem) do
        local item = Drogas.cogItem('fresco', var)
        for _, f in ipairs(W:FindAllItems(src, item) or {}) do t[#t + 1] = { f = f, var = var, item = item } end
    end
    return t
end
-- um cogumelo do monte `qual` em cada lugar de `lugares` que estiver vazio (ate acabar o monte)
local function porFrescos(src, e, lugares, qual)
    local x = frescos(src)[qual or 1]
    if not x then return S.notify(src, _T('Você não tem cogumelo fresco.'), 'error') end
    local m, agora = x.f.metadata or {}, S.agora()
    local q, como = L.cogFrescoNota(m, agora)
    if not q then return S.notify(src, _T('Esses cogumelos murcharam demais: não servem mais.'), 'error') end
    local cog, livres = secAndada(e), {}
    for _, k in ipairs(lugares) do if not cog.s[k] then livres[#livres + 1] = k end end
    local n = math.min(#livres, tonumber(x.f.amount) or 1)
    if n == 0 then return S.notify(src, #lugares == 1 and _T('Esse lugar já está ocupado.') or _T('A secadora está cheia.'), 'error') end
    local ok
    if x.f.addr then ok = W:StoreTake(x.f.addr, n, { item = x.item, reason = _T('fresco na secadora') }) else ok = W:RemoveItem(src, x.item, n, false, _T('fresco na secadora')) end
    if not ok then return S.notify(src, _T('Não deu para pôr os cogumelos.'), 'error') end
    local volta = 0   -- recolheram a secadora, ou outro jogador ocupou o lugar antes: o cogumelo volta
    for j = 1, n do
        local k = livres[j]
        if S.equipsTodos()[e.id] ~= e or cog.s[k] then volta = volta + 1 else cog.s[k] = L.cogSecNovo(x.var, m.lote or '?', q, agora) end
    end
    if volta > 0 then W:AddItem(src, x.item, volta, x.f.metadata or false, _T('fresco devolvido')) end
    if volta == n then return S.notify(src, _T('Esse lugar já foi ocupado.'), 'error') end
    mudou(e)
    if como == 'murcho' then S.notify(src, _T('Estava murcho: vai secar com nota menor.'), 'info') end
end
local acoesSec = {}
function acoesSec.por(src, e, k, qual) porFrescos(src, e, { k }, qual) end
function acoesSec.encher(src, e, _, qual)
    local t = {}
    for i = 1, L.cogSecLugares() do t[i] = tostring(i) end
    porFrescos(src, e, t, qual)
end
function acoesSec.pegar(src, e, k)
    local cog = secAndada(e)
    local b = cog.s[k]
    if not b then return end
    local s = L.cogSeco(b)
    if not s.pronto then return S.notify(src, _T('Ainda não secou.'), 'error') end
    cog.s[k] = nil   -- sai antes de entregar: dois ao mesmo tempo, so um leva
    if not W:AddItem(src, Drogas.cogItem('seco', b.var), 1, L.cogMeta(b.var, b.lote, s.q), _T('seco da secadora')) then
        if not cog.s[k] then cog.s[k] = b end
        return S.notify(src, _T('Sem espaço no inventário.'), 'error')
    end
    mudou(e)
    S.notify(src, _T('%s seco: qualidade %s.%s'):format(K.variedades[b.var].nome, L.cogFaixa(s.q), s.ressecou and _T(' Ressecou um pouco.') or ''), 'success')
end
function acoesSec.todos(src, e)   -- todos os que ja secaram, juntando os iguais (variedade, lote e nota) num monte so
    local cog, g, ordem = secAndada(e), {}, {}
    for i = 1, L.cogSecLugares() do
        local k = tostring(i)
        local b = cog.s[k]
        local s = b and L.cogSeco(b)
        if s and s.pronto then
            local nome = ('%s|%s|%d'):format(b.var, b.lote, s.q)
            if not g[nome] then g[nome] = { var = b.var, lote = b.lote, q = s.q, ks = {}, bs = {} } ordem[#ordem + 1] = nome end
            g[nome].ks[#g[nome].ks + 1], g[nome].bs[#g[nome].bs + 1] = k, b
            cog.s[k] = nil
        end
    end
    if #ordem == 0 then return S.notify(src, _T('Nenhum secou ainda.'), 'error') end
    local n, cheio = 0, false
    for _, nome in ipairs(ordem) do
        local x = g[nome]
        if not cheio and W:AddItem(src, Drogas.cogItem('seco', x.var), #x.ks, L.cogMeta(x.var, x.lote, x.q), _T('secos da secadora')) then n = n + #x.ks
        else
            cheio = true
            for j, k in ipairs(x.ks) do if not cog.s[k] then cog.s[k] = x.bs[j] end end
        end
    end
    mudou(e)
    S.notify(src, cheio and (n > 0 and _T('Pegou %d. Sem espaço para o resto.'):format(n) or _T('Sem espaço no inventário.')) or _T('Pegou %d cogumelo(s) seco(s).'):format(n), cheio and 'error' or 'success')
end
function acoesSec.jogar(src, e, k)   -- tirar antes de secar: perde (como o galho verde no cavalete)
    local cog = secAndada(e)
    if not cog.s[k] then return end
    cog.s[k] = nil
    mudou(e)
    S.notify(src, _T('Cogumelo jogado fora.'), 'info')
end

--- O que o jogador tem para por na prateleira de aco e no canteiro (cada saco numa linha) e na secadora (os montes de fresco).
function S.cogLista(src)
    local t, agora = {}, S.agora()
    for i, f in ipairs(W:FindAllItems(src, 'd11_drogas_cog_saco') or {}) do
        local d = L.cogSacoInfo(f.metadata or {}, agora)
        d.qual, d.acao, d.qtd = i, 'saco', 1
        t[#t + 1] = d
    end
    for i, x in ipairs(frescos(src)) do   -- para a secadora
        local m = x.f.metadata or {}
        local q, como = L.cogFrescoNota(m, agora)
        t[#t + 1] = { t = 'fresco', acao = 'por', qual = i, var = x.var, nome = K.variedades[x.var].nome, lote = m.lote or '?', qtd = tonumber(x.f.amount) or 1,
            rotulo = not q and _T('Estragou') or como == 'murcho' and _T('Murcho') or _T('Fresco'), estado = not q and 'lixo' or como }
    end
    return t
end

--- Callback d11_drogas:cogTravar: o jogador puxou o andar i da prateleira de canteiros. true = e dele (e todos veem o andar sair); texto = por que nao.
function S.cogTravar(src, id, i)
    if not K.ligado or i < 1 or i > L.cogAndares() then return _T('Isso não existe mais.') end
    local por = S.impedido(src)
    if por then return por end
    local e, why = pratPerto(src, id, 'terra')
    if not e then return why end
    local k = tostring(i)
    if outroMexe(src, e) then return OCUPADA end
    if minha(src, e, k) then return true end
    largar(src)   -- trocou de andar sem guardar: o outro volta para o lugar
    travas[src] = { id = e.id, k = k }
    S.sujar(e) S.publicar()
    return true
end
function S.cogSolta(src) largar(src) end   -- evento d11_drogas:cogSolta: guardou o andar

function S.cogVaga(src, id, acao, i, qual)   -- evento d11_drogas:cog
    local fn, de = acoesVaga[acao] or acoesSec[acao], tipoDa(acao)
    if not K.ligado or not fn or i < 1 or i > (de == 'sec' and L.cogSecLugares() or de == 'cant' and L.cogAndares() or L.cogVagas()) then return end
    local preso = S.impedido(src)
    if preso then return S.notify(src, preso, 'error') end
    local e, why = pratPerto(src, id, acao)
    if not e then return S.notify(src, why, 'error') end
    local k = tostring(i)
    if de == 'cant' then   -- no canteiro so mexe quem esta com o andar puxado
        if outroMexe(src, e) then return S.notify(src, OCUPADA, 'error') end
        if not minha(src, e, k) then return S.notify(src, _T('Puxe o andar primeiro.'), 'error') end
    end
    if acao == 'saco' and estado(e).v[k] then return S.notify(src, _T('Essa vaga já está ocupada.'), 'error') end
    sozinho(src, function() S.comUso(src, e, function() fn(src, e, k, qual and qual > 0 and qual or nil) end) end)
end

--- Um minuto de relogio em tudo (contaminacao dos sacos, canteiros, secadoras). O que mudou de cara vai para todos.
function S.cogRelogio()
    local t, algum = S.agora(), false
    for src, x in pairs(travas) do   -- trava que nao vale mais (saiu de perto sem guardar, caiu, foi algemado): o andar volta
        local e = S.equipsTodos()[x.id]
        if not e or not vale(src, e) then largar(src, true) end
    end
    for _, e in pairs(S.equipsTodos()) do
        local k = C.Equip[e.tipo].cog
        if k == 'prat' and L.cogPratAndar(estado(e), t, S.rng) then S.sujar(e) algum = true end
        if k == 'sec' and L.cogSecAndar(secEst(e), t, S.cogVento(e)) then S.sujar(e) algum = true end
        if k == 'cant' and L.cogCantAndar(cantEst(e), t, S.rng) then S.sujar(e) algum = true end
    end
    if algum then S.publicar() end
    return algum
end

--- /drogasmofo (teste, admin): poe mofo nos canteiros que estao crescendo a ate 10 m. -> quantos.
function S.cogMofo(c)
    local n, t = 0, S.agora()
    for _, e in pairs(S.equipsTodos()) do
        if C.Equip[e.tipo].cog == 'cant' and #(e.coords - c) <= 10.0 then
            for _, a in pairs(cantEst(e).a) do
                local x = a.c
                if x and x.comecou and not x.prob and not x.perdida and not x.acabou then
                    x.prob, x.problemas, n = { tipo = 'mofo', desde = t }, x.problemas + 1, n + 1
                end
            end
            S.sujar(e)
        end
    end
    if n > 0 then S.publicar() end
    return n
end
--- /drogasadiantar (teste, admin): saco na vaga, canteiro e secadora num raio de 30 m. Nao sorteia contaminacao, mofo nem praga novos;
--- o problema que ja existe anda. O que esta no bolso nao muda. -> quantos adiantou.
function S.cogAdiantar(c, seg)
    local t, n = S.agora(), 0
    local function semAzar() return 0.999 end
    local function canteiro(x)
        for _, k in ipairs({ 'comecou', 'ate', 'madura', 'molhou' }) do if x[k] then x[k] = x[k] - seg end end
        if x.prob then x.prob.desde = x.prob.desde - seg end
        L.cogSimular(x, t, semAzar, 0)
        n = n + 1
    end
    for _, e in pairs(S.equipsTodos()) do
        local k = C.Equip[e.tipo].cog
        if k and #(e.coords - c) <= 30.0 then
            if k == 'prat' then
                for _, v in pairs(estado(e).v) do
                    if v.t == 'saco' then v.m.desc = (v.m.desc or 0) + seg n = n + 1 end
                end
            elseif k == 'cant' then
                for _, a in pairs(cantEst(e).a) do if a.c then canteiro(a.c) end end
            elseif k == 'sec' then
                for _, b in pairs(secEst(e).s) do b.ate = b.ate - seg n = n + 1 end
                L.cogSecAndar(e.cog, t, S.cogVento(e))
            end
            S.sujar(e)
        end
    end
    return n
end

local rodando = false
Whip.register(function()
    for _, s in ipairs(K.substratos) do W:RegisterUseHandler('d11_drogas_cog_substrato_' .. s, fecundar(s)) end
    Whip.core:SecureEvent('d11_drogas:cogFecundou', { rateLimit = 500, burst = 2, whileDead = true, params = { { 'var', 'string', 12 } } }, function(src, _, var) S.cogFecundou(src, var) end)
    Whip.core:SecureCallback('d11_drogas:cogBolso', { rateLimit = 300, burst = 4 }, function(src) return K.ligado and S.cogBolso(src) or {} end)
    Whip.core:SecureEvent('d11_drogas:cog', {
        rateLimit = 600, params = { { 'id', 'id', 1, 2147483647 }, { 'acao', 'enum', { 'saco', 'tirar', 'terra', 'subst', 'acomodar', 'borrifar', 'limpar', 'colher', 'esvaziar', 'medidor', 'tirarmed', 'por', 'encher', 'pegar', 'todos', 'jogar' } }, { 'vaga', 'int', 1, 24 }, { 'qual', 'int', 0, 500 } },
    }, function(src, _, id, acao, vaga, qual) S.cogVaga(src, id, acao, vaga, qual) end)
    Whip.core:SecureCallback('d11_drogas:cogTravar', { rateLimit = 300, burst = 4, params = { { 'id', 'id', 1, 2147483647 }, { 'vaga', 'int', 1, 3 } } },
        function(src, _, id, vaga) return S.cogTravar(src, id, vaga) end)
    Whip.core:SecureEvent('d11_drogas:cogSolta', { rateLimit = 50, burst = 4, whileDead = true }, function(src) S.cogSolta(src) end)
    Whip.core:SecureCallback('d11_drogas:cogLista', { rateLimit = 300, burst = 4 }, function(src) return K.ligado and S.cogLista(src) or {} end)
    S.cogRelogio()   -- o que passou com o servidor desligado
    if rodando then return end
    rodando = true
    CreateThread(function()
        while true do
            Wait(60000)
            local ok, err = pcall(S.cogRelogio)   -- o server/main.lua grava os sujos no relogio dele
            if not ok then print('[d11_drogas] cog relogio: ' .. tostring(err)) end
        end
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    ocupado[src], fecundando[src] = nil, nil
    largar(src, true)   -- o andar que ele puxou volta para o lugar
end)
