-- d11_drogas: aplica o liga/desliga de cada droga (C.Drogas, no alto do shared/config.lua). Carrega depois de todos os itens e antes das lojas.
-- Droga desligada: os itens dela nao sao registrados, a loja nao abre, os equipamentos e plantas dela nao aparecem no mundo e os comandos avisam.
-- Nada e apagado do banco: religar traz tudo de volta como estava.
local C = Drogas.Config
-- itens que nao seguem o comeco do nome: quem usa. O item existe se QUALQUER uma destas estiver ligada
local DE = {
    d11_drogas_saquinho = { 'weed', 'cogumelos' }, d11_drogas_borrifador = { 'cogumelos' }, d11_drogas_cog_calmante = { 'cogumelos', 'lab' },
    d11_drogas_sache = { 'lab' }, d11_drogas_sache_vazio = { 'lab' },
}
--- De que drogas e este item -> lista ('weed', 'lab', 'cogumelos')
function Drogas.itemDe(item)
    if DE[item] then return DE[item] end
    if item:find('^d11_drogas_bandeja_') then return { 'weed', 'cogumelos' } end
    return { item:find('^d11_drogas_lab_') and 'lab' or item:find('^d11_drogas_cog_') and 'cogumelos' or 'weed' }
end
local fora = {}
for item in pairs(C.Itens) do
    local usa = false
    for _, d in ipairs(Drogas.itemDe(item)) do usa = usa or C.Drogas[d] end
    if not usa then fora[#fora + 1] = item end
end
for _, item in ipairs(fora) do C.Itens[item] = nil end
C.Cog.ligado = C.Cog.ligado and C.Drogas.cogumelos
C.Lab.gato.ligado = C.Lab.gato.ligado and C.Drogas.lab
