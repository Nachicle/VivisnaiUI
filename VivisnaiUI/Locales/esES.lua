-- VivisnaiUI Locale: Español

local ADDON_NAME = "VivisnaiUI"
local VivisnaiUI = _G[ADDON_NAME]

VivisnaiUI:RegisterLocale("esES", {
    -- Main
    ["reset_confirm"] = "Esto borra TODOS los perfiles de VivisnaiUI y las asignaciones por especialización de esta cuenta, y recarga la interfaz.\n\nTodo vuelve a los valores por defecto. No se puede deshacer.",



    -- Settings window
    ["settings_title"] = "VivisnaiUI Ajustes",
    -- General tab
    ["general"] = "General",
    ["theme"] = "Tema",
    ["use_class_color"] = "Usar color de clase",

    -- Profiles tab
    ["profiles"] = "Perfiles",
    ["active_profile"] = "Perfil activo",
    ["create_profile"] = "Crear perfil",
    ["new_profile_name"] = "Nombre del nuevo perfil",
    ["create"] = "Crear",
    ["duplicate_active"] = "Duplicar activo",
    ["rename"] = "Renombrar",
    ["delete_profile_confirm"] = "Eliminar perfil '%s'",
    ["spec_assignments"] = "Asignación por spec",
    ["spec_assign_hint"] = "Asigna un perfil a cada spec. El * marca tu spec actual. Al cambiar de spec se carga su perfil automáticamente.",
    ["share_profile"] = "Compartir perfil",
    ["export_active"] = "Exportar activo",
    ["import"] = "Importar",
    ["export_popup_text"] = "Perfil '%s' - copia esta cadena para compartirlo:",
    ["import_popup_text"] = "Pega una cadena de perfil y acepta para importarlo:",

    -- Anchoring (editor visual en Edit Mode)
    ["match_anchor_width"] = "Igualar ancho con el ancla",
    ["match_anchor_height"] = "Igualar alto con el ancla",

    -- About tab
    ["about_tab_name"] = "Acerca de",
    ["about_why_vivisnaiui"] = "¿Por qué VivisnaiUI?",
    ["about_because"] = "Es cierto que ya existen muchas interfaces para World of Warcraft en circulación. Pero siempre las he encontrado visualmente cargadas, difíciles de usar y con demasiadas opciones de personalización, pudiéndote llevar horas conseguir la configuración perfecta. Así que decidí hacer algo mucho más sencillo: crear mi propia interfaz.",
    ["about_contribute"] = "¿Quieres contribuir?",
    ["about_contribute_desc_before"] = "No hago esto por dinero, simplemente quiero jugar a mi juego favorito con mi interfaz favorita, y me hace mucha ilusión que otras personas también puedan hacerlo.\n\nSin embargo, todo el tiempo que le dedico desarrollar esta interfaz es tiempo que no le dedico al juego. Así que si quieres ayudarme a tener suficiente oro para comprar comida, frascos, pociones y algún que otro encantamiento puedes enviarme tu contribución a ",
    ["about_contribute_desc_after"] = ".\n\n¡O simplemente puedes decirme qué te parece VivisnaiUI!",

    -- Edit Mode
    ["editmode_title"] = "Modo Edición",
    ["editmode_open"] = "Entrar en Modo Edición",
    ["editmode_hint"] = "Arrastra para mover · arrastra un nodo de arista o esquina a otro frame para anclar · clic en una flecha para desanclar · clic abre su config · flechas para ajuste fino (Shift = rejilla, Shift+arrastrar = libre)",
    ["editmode_grid"] = "Rejilla",
    ["editmode_no_selection"] = "Ningún elemento seleccionado — haz clic en uno para editarlo",
    ["editmode_snap"] = "Ajuste",
    ["editmode_on"] = "Sí",
    ["editmode_off"] = "No",
    ["editmode_save"] = "Guardar",
    ["editmode_cancel"] = "Cancelar",
    ["editmode_unsaved_title"] = "Cambios sin guardar",
    ["editmode_unsaved_msg"] = "Tienes cambios sin guardar. ¿Cerrar el Modo Edición sin guardarlos?",
    ["editmode_discard"] = "Cerrar sin guardar",
    ["editmode_keep_editing"] = "Seguir editando",
})
