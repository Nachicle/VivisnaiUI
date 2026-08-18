-- VivisnaiUI_ResourceBars Locale: English (default)
-- Shared (whole-stack) strings only. Bar-specific strings are declared by each
-- bar in Bars/*.lua and registered through RB:RegisterBar.

local VivisnaiUI = _G["VivisnaiUI"]

VivisnaiUI:RegisterLocale("enUS", {
    -- Panel / stack
    ["resource_bars"]            = "Resource Bars",
    ["stack"]                    = "Stack",
    ["section_layout"]           = "Layout",
    ["width"]                    = "Width",
    ["total_height"]             = "Total height",
    ["spacing"]                  = "Spacing",
    ["font_size"]                = "Font size",

    -- Distribution (how the total height is shared between the bars)
    ["distribution"]             = "Distribution",
    ["distribution_hint"]        = "Drag the separators to share the stack's total height between the bars you have shown.",
    ["distribution_empty"]       = "No bars are shown right now.",

    -- Border
    ["border"]                   = "Border",
    ["border_thickness"]         = "Border thickness",

    -- Generic per-bar controls (shared by every bar's settings section)
    ["show_bar"]                 = "Show bar",
    ["pip_spacing"]              = "Pip spacing",
    ["show_text"]                = "Show text",
    ["text_format"]              = "Text format",
    ["value"]                    = "Value",
    ["percent"]                  = "Percent",
    ["both"]                     = "Both",
})
