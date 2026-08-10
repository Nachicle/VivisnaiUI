-- VivisnaiUI Locale: English (default)

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI:RegisterLocale("enUS", {
    -- Main
    ["reset_confirm"] = "This deletes ALL VivisnaiUI profiles and spec assignments on this account, then reloads the UI.\n\nEverything goes back to the built-in defaults. This cannot be undone.",



    -- Settings window
    ["settings_title"] = "VivisnaiUI Settings",
    -- General tab
    ["general"] = "General",
    ["theme"] = "Theme",
    ["use_class_color"] = "Use class color",

    -- Profiles tab
    ["profiles"] = "Profiles",
    ["active_profile"] = "Active profile",
    ["create_profile"] = "Create profile",
    ["new_profile_name"] = "New profile name",
    ["create"] = "Create",
    ["duplicate_active"] = "Duplicate active",
    ["rename"] = "Rename",
    ["delete_profile_confirm"] = "Delete profile '%s'",
    ["spec_assignments"] = "Spec assignments",
    ["spec_assign_hint"] = "Assign a profile to each spec. * marks your current spec. Switching spec loads its profile automatically.",
    ["share_profile"] = "Share profile",
    ["export_active"] = "Export active",
    ["import"] = "Import",
    ["export_popup_text"] = "Profile '%s' - copy this string to share it:",
    ["import_popup_text"] = "Paste a profile string and accept to import it:",

    -- Anchoring (visual editor in Edit Mode)
    ["match_anchor_width"] = "Match anchor width",
    ["match_anchor_height"] = "Match anchor height",

    -- About tab
    ["about_tab_name"] = "About",
    ["about_why_vivisnaiui"] = "Why VivisnaiUI?",
    ["about_because"] = "It's true that there are already plenty of user interfaces for World of Warcraft out there. But I've always found them visually cluttered, hard to use, and packed with too many customization options, where it can take hours to get the perfect setup. So I decided to make something much simpler: build my own interface.",
    ["about_contribute"] = "Want to contribute?",
    ["about_contribute_desc_before"] = "I don't do this for money, I just want to play my favorite game with my favorite interface, and it makes me really happy that other people can enjoy it too.\n\nThat said, all the time I spend developing this interface is time I'm not spending playing the game. So if you'd like to help me afford enough gold for food, flasks, potions and the odd enchant, you can send your contribution to ",
    ["about_contribute_desc_after"] = ".\n\nOr you can simply tell me what you think of VivisnaiUI!",

    -- Edit Mode
    ["editmode_title"] = "Edit Mode",
    ["editmode_open"] = "Enter Edit Mode",
    ["editmode_hint"] = "Drag to move · drag an edge or corner node onto another frame to anchor · click an arrow to detach · click to open its config · arrow keys fine-tune (Shift = grid, Shift-drag = free)",
    ["editmode_grid"] = "Grid",
    ["editmode_no_selection"] = "No element selected — click one to edit it",
    ["editmode_snap"] = "Snap",
    ["editmode_on"] = "On",
    ["editmode_off"] = "Off",
    ["editmode_save"] = "Save",
    ["editmode_cancel"] = "Cancel",
    ["editmode_unsaved_title"] = "Unsaved changes",
    ["editmode_unsaved_msg"] = "You have unsaved changes. Close Edit Mode without saving them?",
    ["editmode_discard"] = "Close without saving",
    ["editmode_keep_editing"] = "Keep editing",
})
