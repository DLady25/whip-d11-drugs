# d11_drogas

Three fictional drugs for a FiveM roleplay server on the **WHIP** framework, played with hands-on 3D scenes instead of progress bars:

- **Weed:** plant, water, prune, harvest, dry, trim, cure, press, make resin, bag and roll. Plants keep growing while the owner is offline.
- **Bala Gato (candy lab):** weigh, mix, distil, set, break and bag. Every server draws its own secret recipes. Smell, exhaust fan, effect and addiction.
- **Mushrooms:** inoculate, grow, mist, harvest, dry, grind, bag and fill capsules. Each variety has its own trip.

All processes are invented for the game. Nothing here is a real recipe.

## Requirements

| Resource | Notes |
|---|---|
| **GTA V Enhanced** server and clients | the models are Enhanced only |
| `whip_core` | tested with 1.6.3 |
| `oxmysql` | tested with MariaDB. MySQL 8 is written for but has not been tested |
| `d11_lib` | included |
| [`d11_lockgames`](https://github.com/DLady25/whip-d11-lockgames) 1.10.0 or newer | our minigames, in their own repository. **Not included**, download it separately |
| `whip_rope` 1.1.0 **with the included patch** | needed for the water hose and the exhaust duct. The official version alone is not enough |

## Install

1. Back up your server and your database.
2. Download [`d11_lockgames`](https://github.com/DLady25/whip-d11-lockgames/releases/latest). Copy it, `d11_lib` and `d11_drogas` into `resources`.
3. Patch `whip_rope`: from your `resources` folder run `patch -p1 < path/to/whip_rope-patch/whip_rope-d11.patch`, then copy the contents of `whip_rope-patch/whip_rope-arquivos-novos` over `whip_rope`.
   See [About the whip_rope patch](#about-the-whip_rope-patch).
4. In `server.cfg`, after `whip_core`, `oxmysql` and `whip_rope`:

```cfg
setr d11_locale en      # or pt-BR
ensure d11_lib
ensure d11_lockgames
ensure d11_drogas
```

5. Restart the server. Tables and items create themselves; there is no SQL to import and no item list to paste.
6. Read [Selling and smoking](#selling-and-smoking) and [Moon Candy](#before-you-open-your-server-moon-candy-chocolate) before you open to players.

## About the whip_rope patch

- It is made for **`whip_rope` 1.1.0 exactly**. On another version it may not apply.
- **Updating `whip_rope` removes it.** Without the patch the drugs still work, but the water hose and the exhaust duct may not. Stay on the patched 1.1.0 until a new version of this package says otherwise.
- It is our whole version of `whip_rope`, so it also adds climbing and swinging on ropes.
- `whip_core` needs no patch.

The patch is temporary. The two things these drugs need are on their way into the official `whip_rope`: changing a rope's length is already in its `main` branch, and frozen hoses are proposed in [WHIPFX/whip_rope#21](https://github.com/WHIPFX/whip_rope/pull/21). Once a release has both, a new version of this package will drop the patch.

## Turn a drug on or off

At the top of `shared/config.lua`:

```lua
C.Drogas = {
    weed = true,
    lab = true,         -- Bala Gato
    cogumelos = true,   -- mushrooms
}
```

`false` removes that drug's items, shop, equipment and effects. Restart the server after a change.

Nothing is deleted from the database: plants and equipment already placed are hidden, and come back when you turn the drug on again. Plants keep ageing by the clock meanwhile, so they may come back dead. Items players already carry stop working while the drug is off, so decide before you open.

Items used by more than one drug (baggies, rolling trays, the sedative) stay while any of those drugs is on.

## Configure

| File | What is in it |
|---|---|
| `shared/config.lua` | drugs on or off, strains, growth times, equipment, bagging, suggested prices |
| `shared/lojas.lua` | supply shops: place, items, prices |
| `shared/agua.lua` | watering can, hose and water points |
| `shared/lab.lua`, `shared/lab_quimica.lua`, `shared/lab_destila.lua`, `shared/lab_forma.lua` | the candy lab |
| `shared/lab_gato.lua` | Bala Gato effect and addiction |
| `shared/cog.lua` | mushrooms: varieties, times, trips |
| `locales/en.lua` | every English text. Copy it to add a language |

## Admin commands

They need the `command` ace.

| Command | What it does |
|---|---|
| `/drogaskit` | weed test kit. Also `lab`, `bala`, `cog`, `bandejas` |
| `/drogasadiantar <minutes>` | moves everything near you forward in time |
| `/drogasloja weed\|cogumelos\|lab` | takes you to a supply shop |
| `/drogasagua` | panel to place water points |
| `/drogasver seca\|encharcado\|praga\|semluz` | shows a sick plant for one minute |
| `/drogasmofo` | puts mold on nearby mushroom beds |
| `/drogasvicio <0-100> <hours>` | sets your addiction, for testing |
| `/drogasreceitas ver rosa\|azul\|lilas\|dourado\|neon` | shows one of this server's secret lab recipes. `/drogasreceitas sortear` draws new ones |
| `/drogasfps <plants>` | measures FPS with that many plants |

## Selling and smoking

**This package makes the drugs. It does not include a dealer, and joints cannot be smoked without a script of yours.** Bala Gato and the mushroom products already have their effects.

Finished products are regular WHIP items, so any selling script that takes items works. `<strain>` is `og_kush`, `purple_haze`, `orange_bud`, `blue_dream` or `dark_cookie`; `<variety>` is `lua`, `roxo`, `prata`, `mortis`, `brasa` or `calice`.

| Product | Item |
|---|---|
| Weed bags | `d11_drogas_saco_1g_<strain>`, `d11_drogas_saco_35g_<strain>` |
| Joint | `d11_drogas_baseado_<strain>` |
| Resin and brick | `d11_drogas_resina_<strain>`, `d11_drogas_tijolo_<strain>` |
| Bala Gato | `d11_drogas_sache` (`cor` in the metadata is the batch color) |
| Mushroom bags | `d11_drogas_cog_pacote1_<variety>`, `d11_drogas_cog_pacote35_<variety>` |
| Moon Pills | `d11_drogas_cog_capsula_<variety>`, `d11_drogas_cog_pacotecap_<variety>` |

Most products carry `q` (quality, 0 to 100) in their metadata. Suggested weed prices are in `C.Venda`, in `shared/config.lua`.

To make joints smokable, register the use in your own resource:

```lua
for _, strain in ipairs({ 'og_kush', 'purple_haze', 'orange_bud', 'blue_dream', 'dark_cookie' }) do
    exports.whip_core:RegisterUseHandler('d11_drogas_baseado_' .. strain, {
        label = 'Smoking...', duration = 5000,
        onComplete = function(source) TriggerClientEvent('my_effects:smoke', source) return true end,
    })
end
```

## Optional resources

Nothing breaks without these: `whip_fuel` (hose look), `d11_police` (smell reports), `d11_ems_calls` (medical calls). `historia = true` in `shared/lojas.lua` needs `d11_npcs` and items from the District 11 server; leave it off.

## Where players get supplies

Out of the box this resource opens three normal WHIP shops, each with its own shopkeeper, and between them they sell every supply the three drugs need. Finished products are never sold.

| Shop | Where | Map icon |
|---|---|---|
| `weed` | open shed by the Senora Freeway, near YouTool | yes |
| `cogumelos` (mushrooms) | concrete storm channel, Mirror Park | yes |
| `lab` (candy lab) | back door of the farm shed, Great Chaparral | no |

Everything is in `shared/lojas.lua`: shopkeeper model, position, map icon, currency, items and prices. Prices are whole numbers. Restart the resource after a change.

**Prices and places are starter values.** Set your own to fit your economy.

You can also move a shop or change its prices in WHIP's own shop panel. Those changes stay until you edit that shop in `shared/lojas.lua`; then the file wins.

### Turn the shops off

- **One shop:** set `ligada = false` in that shop. The shop and its shopkeeper are removed.
- **All shops:** set `ligadas = false` at the top.
- **One item:** delete its line from the shop.

### Use your own sources

With a shop off, give the items any way you like: your own shop, crafting, a job or a drop. They are regular WHIP items:

```lua
-- your own shop
exports.whip_core:EnsureShop('my_grow_shop', {
    name = 'My Grow Shop', mode = 'infinite', npcModel = 'a_m_m_farmer_01',
    x = 0.0, y = 0.0, z = 70.0, heading = 0.0,
    catalog = { d11_drogas_vaso = 20, d11_drogas_semente_og_kush = 25 },
})

-- a reward, a drop or a crafting result
exports.whip_core:AddItem(source, 'd11_drogas_vaso', 1, false, 'my source')
```

Every item in the lists below needs a source, or that part of the drug cannot be played. Only the equipment that makes it easier is optional (for example the greenhouses, the irrigation and the dehumidifier).

### Every supply item

#### `weed`: Grow Supplies

| Item | Name | Price |
|---|---|---|
| `d11_drogas_semente_og_kush` | OG Kush seed | 25 |
| `d11_drogas_semente_purple_haze` | Purple Haze seed | 30 |
| `d11_drogas_semente_orange_bud` | Orange Bud seed | 25 |
| `d11_drogas_semente_blue_dream` | Blue Dream seed | 30 |
| `d11_drogas_semente_dark_cookie` | Dark Cookie seed | 40 |
| `d11_drogas_vaso` | Pot | 20 |
| `d11_drogas_terra_adubada` | Enriched soil | 15 |
| `d11_drogas_adubo` | Fertilizer | 15 |
| `d11_drogas_fungicida` | Fungicide spray | 25 |
| `d11_drogas_regador` | Watering can | 60 |
| `d11_drogas_tesoura` | Pruning scissors | 40 |
| `d11_drogas_lampada` | UV lamp | 250 |
| `d11_drogas_aspersor` | Sprinkler | 300 |
| `d11_drogas_reservatorio` | Water tank | 400 |
| `d11_drogas_estufa_1` | Single grow tent | 600 |
| `d11_drogas_estufa_6` | 6-pot grow tent | 2500 |
| `d11_drogas_varal` | Drying rack | 100 |
| `d11_drogas_desumidificador` | Dehumidifier | 500 |
| `d11_drogas_pote` | Curing jar | 60 |
| `d11_drogas_prensa` | Press | 1500 |
| `d11_drogas_resina_maquina` | Resin machine | 2000 |
| `d11_drogas_separador` | Branch trimmer | 1200 |
| `d11_drogas_saquinho` | Zip baggie | 1 |
| `d11_drogas_seda` | Rolling paper | 1 |
| `d11_drogas_bandeja_<design>` | Rolling tray, 9 designs | 80 |

#### `cogumelos`: Mushroom Supplies

| Item | Name | Price |
|---|---|---|
| `d11_drogas_cog_esporo_lua` | Moon Eye spores | 30 |
| `d11_drogas_cog_esporo_roxo` | Purple Veil spores | 40 |
| `d11_drogas_cog_esporo_prata` | Silver Finger spores | 50 |
| `d11_drogas_cog_esporo_brasa` | Ember Cap spores | 60 |
| `d11_drogas_cog_esporo_calice` | Blue Chalice spores | 70 |
| `d11_drogas_cog_esporo_mortis` | Mortis spores | 90 |
| `d11_drogas_cog_substrato_grao` | Substrate: grain | 25 |
| `d11_drogas_cog_substrato_palha` | Substrate: straw | 25 |
| `d11_drogas_cog_substrato_madeira` | Substrate: wood | 30 |
| `d11_drogas_cog_terra` | Growing soil | 15 |
| `d11_drogas_borrifador` | Spray bottle of water | 40 |
| `d11_drogas_cog_medidor` | Moisture meter | 50 |
| `d11_drogas_cog_prateleira` | Steel shelf | 400 |
| `d11_drogas_cog_canteiros` | Mushroom bed rack | 700 |
| `d11_drogas_cog_secadora` | Mushroom dryer | 900 |
| `d11_drogas_cog_ventilador` | Pedestal fan | 200 |
| `d11_drogas_cog_triturador` | Hand-crank grinder | 250 |
| `d11_drogas_saquinho` | Zip baggie | 1 |
| `d11_drogas_cog_capsula_vazia` | Empty capsule | 1 |
| `d11_drogas_cog_base` | Candy base | 10 |
| `d11_drogas_cog_calmante` | Sedative | 50 |
| `d11_drogas_bandeja_<design>` | Rolling tray, 9 designs | 80 |

#### `lab`: Old Cardoso

| Item | Name | Price |
|---|---|---|
| `d11_drogas_lab_balanca` | Precision scale | 600 |
| `d11_drogas_lab_kit` | Chemistry kit | 900 |
| `d11_drogas_lab_chapa` | Distilling burner | 1200 |
| `d11_drogas_lab_balao` | Distilling flask | 350 |
| `d11_drogas_lab_botijao` | Mini gas canister | 150 |
| `d11_drogas_lab_forma` | Setting tray | 250 |
| `d11_drogas_lab_bequer` | Beaker | 150 |
| `d11_drogas_lab_exaustor` | Portable exhaust fan | 1000 |
| `d11_drogas_lab_filtro` | Carbon filter | 200 |
| `d11_drogas_lab_po` | Gray powder | 450 |
| `d11_drogas_lab_solvente` | Cleaning solvent | 80 |
| `d11_drogas_lab_cat_k7` | K-7 catalyst | 800 |
| `d11_drogas_lab_ad_fixador` | Fixative | 150 |
| `d11_drogas_lab_ad_realce` | Enhancer | 200 |
| `d11_drogas_lab_ad_calmante` | Sedative | 200 |
| `d11_drogas_lab_frasco_azul` | Copper sulfate | 250 |
| `d11_drogas_lab_frasco_ambar` | Ferric chloride | 250 |
| `d11_drogas_lab_frasco_rosa` | Cobalt chloride | 500 |
| `d11_drogas_lab_frasco_neon` | Fluorescein | 1500 |
| `d11_drogas_lab_ampola_azul` | Ampoule of copper sulfate | 160 |
| `d11_drogas_lab_ampola_ambar` | Ampoule of ferric chloride | 160 |
| `d11_drogas_lab_ampola_rosa` | Ampoule of cobalt chloride | 300 |
| `d11_drogas_lab_ampola_neon` | Ampoule of fluorescein | 600 |
| `d11_drogas_lab_receita_rosa` | Recipe: pink | 500 |
| `d11_drogas_lab_receita_azul` | Recipe: blue | 900 |
| `d11_drogas_lab_receita_dourado` | Recipe: golden | 1500 |
| `d11_drogas_lab_caderno` | Cook's notebook | 250 |
| `d11_drogas_lab_papel` | Test paper | 20 |
| `d11_drogas_sache_vazio` | Empty sachet | 10 |
| `d11_drogas_cog_calmante` | Sedative | 50 |

## Before you open your server: Moon Candy (chocolate)

The chocolate items ship **without a way to make them**. They work when used, but nothing in this resource produces them. Pick one:

### Option A: add a recipe to your own crafting system

| | Item | Suggested amount |
|---|---|---|
| Ingredient | `d11_drogas_cog_po_<variety>` (mushroom powder) | 5 |
| Ingredient | `d11_drogas_cog_base` (candy base; sold in the mushroom shop) | 1 |
| Result | `d11_drogas_cog_comestivel_<variety>` (Moon Candy) | 1 |

Make one recipe per variety: `lua`, `roxo`, `prata`, `mortis`, `brasa`, `calice`. Keep the same variety in the powder and in the candy.

The quality of the candy is optional metadata: `q`, from 0 to 100. Without it the candy counts as quality 50. If your crafting system runs a server function when it finishes:

```lua
exports.whip_core:AddItem(source, 'd11_drogas_cog_comestivel_roxo', 1, { q = 80 }, 'crafted Moon Candy')
```

### Option B: turn the chocolate off

In `shared/cog.lua` set:

```lua
doce = false,
```

Then restart the server. The candy and the candy base are no longer registered; everything else keeps working. Do this before players own any of these items.

## Problems

| What you see | Why |
|---|---|
| The resource does not start | `d11_lib` or `d11_lockgames` is missing, or starts after it |
| No water hose or exhaust duct | `whip_rope` was not patched |
| Models are missing | the server or the client is not on GTA V Enhanced |
| An item does nothing when used | see [Selling and smoking](#selling-and-smoking) |

## License

Code and our own models are MIT (`LICENSE`). Some textures and item pictures come from GTA V and are **not** MIT: see `NOTICE.md`. The `whip_rope` patch is LGPL-3.0, like `whip_rope`.
