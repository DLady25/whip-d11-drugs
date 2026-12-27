-- d11_drogas (cliente): entrega o dicionario para as paginas (web/idioma.js pede antes de abrir o resto).
RegisterNUICallback('idioma', function(_, cb) cb({ lang = DrogasLang or false }) end)
