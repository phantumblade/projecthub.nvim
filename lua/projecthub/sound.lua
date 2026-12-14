local M = {}

local SOUND_MAP = {
  success = "success",
  delete = "delete",
  connect = "connect",
  checkpoint = "checkpoint",
  snap = "snap",
  toggle = "toggle-on",
  toggle_on = "toggle-on",
  toggle_off = "toggle-off",
  open = "open",
  error = "error",
  select = "select",
  typing = "typing",
  achievement = "achievement",
  star = "achievement",
}

local last_typing_time = 0
local active_typing_job = nil

local SOUND_DIR = (function()
  local src = debug.getinfo(1, "S").source:sub(2)
  return vim.fn.fnamemodify(src, ":h:h:h") .. "/sounds/minimal"
end)()

local sound_file_cache = {}
local function get_sound_file(name)
  local cached = sound_file_cache[name]
  if cached ~= nil then
    return cached or nil
  end
  local base = SOUND_DIR .. "/" .. name
  local resolved = false
  if vim.fn.filereadable(base .. ".wav") == 1 then
    resolved = base .. ".wav"
  elseif vim.fn.filereadable(base .. ".mp3") == 1 then
    resolved = base .. ".mp3"
  end
  sound_file_cache[name] = resolved
  return resolved or nil
end

local cached_platform = nil
local cached_player = nil
local function detect_player()
  if cached_platform ~= nil then
    return cached_platform, cached_player
  end
  if vim.fn.has("mac") == 1 then
    cached_platform, cached_player = "mac", "afplay"
  elseif vim.fn.has("unix") == 1 then
    cached_platform = "unix"
    for _, bin in ipairs({ "pw-play", "paplay", "mpv", "ffplay" }) do
      if vim.fn.executable(bin) == 1 then
        cached_player = bin
        break
      end
    end
  elseif vim.fn.has("win32") == 1 then
    cached_platform = "win32"
    cached_player = (vim.fn.executable("ffplay") == 1) and "ffplay" or "powershell"
  else
    cached_platform, cached_player = "other", nil
  end
  return cached_platform, cached_player
end

--- Riproduce un effetto sonoro in background in modo asincrono (0ms di blocco UI).
--- @param event string Identificatore del suono ("success", "delete", "connect", "checkpoint", "snap", "toggle", "open", "error", "select", "typing", "achievement")
--- @param force? boolean Se true, riproduce anche se sound è disabilitato (usato per toggle_off)
function M.play(event, force)
  local ok, config = pcall(require, "projecthub.config")
  if not force and ok and config.options and config.options.sound and config.options.sound.enabled == false then
    return
  end

  if event == "typing" then
    local now = (vim.uv or vim.loop).now()
    if (now - last_typing_time) < 45 then
      return
    end
    last_typing_time = now

    if active_typing_job then
      pcall(vim.fn.jobstop, active_typing_job)
      active_typing_job = nil
    end
  end

  local sound_name = SOUND_MAP[event] or event
  local sound_path = get_sound_file(sound_name)
  if not sound_path then
    return
  end

  local volume = (ok and config.options and config.options.sound and config.options.sound.volume) or 0.5
  if event == "typing" then
    volume = math.max(0.05, volume * 0.35)
  end

  local platform, player = detect_player()
  if not player then return end

  local cmd = nil
  if platform == "mac" then
    cmd = { "afplay", "-q", "1", "-v", tostring(volume), sound_path }
  elseif platform == "unix" then
    if player == "pw-play" then
      cmd = { "pw-play", "--volume", tostring(volume), sound_path }
    elseif player == "paplay" then
      local pa_vol = math.floor(math.max(0, math.min(65536, volume * 65536)))
      cmd = { "paplay", "--volume=" .. tostring(pa_vol), sound_path }
    elseif player == "mpv" then
      cmd = { "mpv", "--no-video", "--volume=" .. tostring(math.floor(volume * 100)), sound_path }
    elseif player == "ffplay" then
      cmd = { "ffplay", "-nodisp", "-autoexit", "-volume", tostring(math.floor(volume * 100)), sound_path }
    end
  elseif platform == "win32" then
    if player == "ffplay" then
      cmd = { "ffplay", "-nodisp", "-autoexit", "-volume", tostring(math.floor(volume * 100)), sound_path }
    else
      local escaped = sound_path:gsub("'", "''")
      local ps_cmd = string.format("(New-Object Media.SoundPlayer '%s').PlaySync()", escaped)
      cmd = { "powershell", "-NoProfile", "-NonInteractive", "-Command", ps_cmd }
    end
  end

  if cmd then
    local job = vim.fn.jobstart(cmd, { detach = true })
    if event == "typing" and type(job) == "number" and job > 0 then
      active_typing_job = job
    end
  end
end

function M.is_enabled()
  local ok, config = pcall(require, "projecthub.config")
  if ok and config.options and config.options.sound then
    return config.options.sound.enabled ~= false
  end
  return true
end

function M.set_enabled(val)
  local ok, config = pcall(require, "projecthub.config")
  if ok and config.options then
    if not config.options.sound then
      config.options.sound = { volume = 0.40 }
    end
    config.options.sound.enabled = (val == true)
    if config.save_setting then
      config.save_setting("sound_enabled", val == true)
    end
  end
end

--- Abilita o disabilita il sistema sonoro con notifica Toast e feedback coerente.
--- @return boolean Nuovo stato abilitato (true / false)
function M.toggle()
  local current = M.is_enabled()
  local target = not current

  local i18n = require("projecthub.i18n")
  -- require pigro: projecthub.notify richiede questo modulo a sua volta,
  -- e caricarlo in cima al file creerebbe una dipendenza circolare.
  local notify = require("projecthub.notify")
  if target then
    M.set_enabled(true)
    M.play("toggle_on")
    notify.notify(i18n.t("notify_sound_enabled"), nil, "toggle", nil)
  else
    -- Il suono di spegnimento va riprodotto *prima* di disattivare l'audio,
    -- altrimenti si spegne senza farsi sentire.
    M.play("toggle_off", true)
    M.set_enabled(false)
    notify.notify(i18n.t("notify_sound_disabled"), nil, "warn", nil)
  end

  if package.loaded["snacks"] and _G.Snacks and _G.Snacks.dashboard and _G.Snacks.dashboard.update then
    pcall(_G.Snacks.dashboard.update)
  end

  return target
end

return M
