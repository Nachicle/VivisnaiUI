-- VivisnaiUI_ResourceBars Locale: Español
-- Shared (whole-stack) strings only. Bar-specific strings are declared by each
-- bar in Bars/*.lua and registered through RB:RegisterBar.

local VivisnaiUI = _G["VivisnaiUI"]

VivisnaiUI:RegisterLocale("esES", {
    -- Panel / stack
    ["resource_bars"]            = "Barras de recurso",
    ["stack"]                    = "Pila",
    ["section_layout"]           = "Disposición",
    ["width"]                    = "Ancho",
    ["total_height"]             = "Alto total",
    ["spacing"]                  = "Espaciado",
    ["font_size"]                = "Tamaño de fuente",

    -- Distribución (cómo se reparte el alto total entre las barras)
    ["distribution"]             = "Distribución",
    ["distribution_hint"]        = "Arrastra los separadores para repartir el alto total de la pila entre las barras que tengas visibles.",
    ["distribution_empty"]       = "Ahora mismo no hay ninguna barra visible.",

    -- Borde
    ["border"]                   = "Borde",
    ["border_thickness"]         = "Grosor del borde",

    -- Controles genéricos por barra (compartidos por la sección de cada barra)
    ["show_bar"]                 = "Mostrar barra",
    ["pip_spacing"]              = "Espaciado de píldoras",
    ["show_text"]                = "Mostrar texto",
    ["text_format"]              = "Formato del texto",
    ["value"]                    = "Valor",
    ["percent"]                  = "Porcentaje",
    ["both"]                     = "Ambos",
})
