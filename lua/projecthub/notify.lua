-- Notifiche di ProjectHub: un solo posto in cui vivono icona, livello,
-- colori e suono di ogni tipo di avviso, così tutto ciò che il plugin
-- comunica ha lo stesso aspetto — dashboard, cambio lingua o stelle GitHub.
--
-- I gruppi di evidenziazione passati in `hl` vengono onorati dai notifier
-- che li supportano (snacks.nvim fra questi); con vim.notify nudo restano
-- il testo e il livello, esattamente come per ogni altra notifica.

local sound = require("projecthub.sound")

local M = {}

local last_accent = "#E3B341"

--- Colore d'accento dei traguardi. Definito qui e non collegato a un gruppo
--- del tema, così l'oro resta oro qualunque colorscheme sia in uso.
function M.set_accent(color)
  last_accent = color or "#E3B341"
  vim.api.nvim_set_hl(0, "ProjectsAchievement", { fg = last_accent, bold = true })
end

M.set_accent()

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("ProjectHubNotifyHl", { clear = true }),
  callback = function()
    M.set_accent(last_accent)
  end,
})


M.themes = {
  success = {
    level = vim.log.levels.INFO,
    icon = "\u{f012c} ",
    hl = { border = "DiagnosticOk", title = "DiagnosticOk", icon = "DiagnosticOk" },
  },
  delete = {
    level = vim.log.levels.WARN,
    icon = "\u{f0a79} ",
    hl = { border = "DiagnosticError", title = "DiagnosticError", icon = "DiagnosticError" },
  },
  connect = {
    level = vim.log.levels.INFO,
    icon = "\u{f06d2} ",
    hl = { border = "DiagnosticInfo", title = "DiagnosticInfo", icon = "DiagnosticInfo" },
  },
  checkpoint = {
    level = vim.log.levels.INFO,
    icon = "\u{f082e} ",
    hl = { border = "DiagnosticWarn", title = "DiagnosticWarn", icon = "DiagnosticWarn" },
  },
  snap = {
    level = vim.log.levels.INFO,
    icon = "\u{f02a2} ",
    hl = { border = "DiagnosticHint", title = "DiagnosticHint", icon = "DiagnosticHint" },
  },
  toggle = {
    level = vim.log.levels.INFO,
    icon = "\u{f075a} ",
    hl = { border = "DiagnosticInfo", title = "DiagnosticInfo", icon = "DiagnosticInfo" },
  },
  open = {
    level = vim.log.levels.INFO,
    icon = "\u{f059f} ",
    hl = { border = "DiagnosticInfo", title = "DiagnosticInfo", icon = "DiagnosticInfo" },
  },
  warn = {
    level = vim.log.levels.WARN,
    icon = "\u{f0028} ",
    hl = { border = "DiagnosticWarn", title = "DiagnosticWarn", icon = "DiagnosticWarn" },
  },
  -- Traguardo raggiunto: oro fisso in ogni tema, perché una stella ricevuta
  -- non deve confondersi con un normale avviso informativo.
  achievement = {
    level = vim.log.levels.INFO,
    icon = "\u{f0669} ", -- nf-md-trophy, come tutte le altre icone di notifica
    hl = { border = "ProjectsAchievement", title = "ProjectsAchievement", icon = "ProjectsAchievement" },
  },
  error = {
    level = vim.log.levels.ERROR,
    icon = "\u{f0156} ",
    hl = { border = "DiagnosticError", title = "DiagnosticError", icon = "DiagnosticError" },
  },
}

function M.notify(title_text, msg_text, theme_name, sound_ev)
  if sound_ev then
    sound.play(sound_ev)
  end
  local theme = M.themes[theme_name or "success"] or M.themes.success
  local full_msg = title_text or ""
  if msg_text and msg_text ~= "" and msg_text ~= full_msg then
    full_msg = (full_msg ~= "") and (full_msg .. "\n" .. msg_text) or msg_text
  end

  vim.notify(full_msg, theme.level, {
    title = "ProjectHub",
    icon = theme.icon,
    hl = theme.hl,
  })
end

--- Ordine di presentazione dei temi nell'anteprima: prima gli esiti
--- positivi, poi le azioni, infine gli avvisi.
M.preview_order = {
  "success", "achievement", "checkpoint", "connect",
  "snap", "toggle", "open", "delete", "warn", "error",
}

--- Mostra una notifica per ogni tema, così si vedono tutti affiancati.
--- @param with_sound? boolean riproduce anche il suono associato a ciascun tema
function M.preview(with_sound)
  local i18n = require("projecthub.i18n")
  local sounds = {
    success = "success", achievement = "achievement", checkpoint = "checkpoint",
    connect = "connect", snap = "snap", toggle = "toggle", open = "open",
    delete = "delete", warn = "error", error = "error",
  }
  -- Chiedere l'anteprima *con* i suoni è una richiesta esplicita di ascolto:
  -- va onorata anche ad audio disattivato, altrimenti il comando risponde
  -- con un silenzio indistinguibile da un guasto. Si avvisa però che il
  -- resto del plugin resta muto, per non lasciare il dubbio.
  local muted = with_sound and not sound.is_enabled()
  if muted then
    M.notify(i18n.t("notify_preview_muted"), i18n.t("notify_preview_muted_hint"), "warn", nil)
  end

  local offset = muted and 1 or 0
  for i, name in ipairs(M.preview_order) do
    vim.defer_fn(function()
      if with_sound then
        sound.play(sounds[name], true) -- force: scavalca il mute, solo qui
      end
      M.notify(
        string.format(i18n.t("notify_preview_title"), name),
        i18n.t("notify_preview_body_" .. name) or "",
        name,
        nil
      )
    end, (i - 1 + offset) * (with_sound and 900 or 260))
  end
end

return M
