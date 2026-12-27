-- d11_drogas: idioma. O texto em portugues e a propria chave: _T('Regar') devolve o texto do idioma de `setr d11_locale` (en, pt-BR...).
-- Sem traducao, ou fora do FiveM (testes), sai o portugues. Idioma novo: copie locales/en.lua, troque o nome da tabela e traduza o lado direito.
DrogasLocales = DrogasLocales or {}
local lang = GetConvar and GetConvar('d11_locale', 'en') or 'pt-BR'
local dic = lang:sub(1, 2):lower() ~= 'pt' and (DrogasLocales[lang] or DrogasLocales.en) or nil
DrogasLang = dic   -- client/idioma.lua manda para a tela
function _T(s) return dic and dic[s] or s end
