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
    ["spacing"]                  = "Spacing",
    ["font_size"]                = "Font size",

    -- Border
    ["border"]                   = "Border",
    ["border_thickness"]         = "Border thickness",

    -- Generic per-bar controls (shared by every bar's settings section)
    ["show_bar"]                 = "Show bar",
    ["height"]                   = "Height",
    ["pip_spacing"]              = "Pip spacing",
    ["show_text"]                = "Show text",
    ["text_format"]              = "Text format",
    ["value"]                    = "Value",
    ["percent"]                  = "Percent",
    ["both"]                     = "Both",
})
