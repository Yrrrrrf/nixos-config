-- ~/.config/hypr/hyprland.lua
-- =====================================================================
-- Hyprland 0.55+ Lua Configuration
-- Tokens like @accent_nohash@ are substituted by Nix at build time
-- via the `theme.apply` function in desktop.nix.
-- =====================================================================


--------------------
---- PROGRAMS ------
--------------------

local terminal    = "wezterm"
local fileManager = "cosmic-files"
local menu        = "walker"


------------------
---- MONITORS ----
------------------

local internalOutput = "eDP-1"
local mainWorkspaceCount = 10
local externalWorkspace = "name:Z"
local laptopScratch = "special:magic"
local laptopScratch2 = "special:magic2"

hl.monitor({ output = internalOutput, mode = "2560x1600@165", position = "0x0", scale = 1 })
-- Any external screen (HDMI-A-1 on the dGPU, DP-1..DP-8 via USB-C on the iGPU):
-- pick only from the modes the monitor itself advertises (highest refresh rate),
-- and place it centered above the laptop panel. No hard-coded port or size.
hl.monitor({ output = "",      mode = "highrr",         position = "auto-center-up", scale = 1 })

-- Bind each number explicitly so Hyprland skips it when assigning an output's default.
for i = 1, mainWorkspaceCount do
    hl.workspace_rule({ workspace = tostring(i), monitor = internalOutput, default = i == 1 })
end
hl.workspace_rule({ workspace = laptopScratch, monitor = internalOutput })
hl.workspace_rule({ workspace = laptopScratch2, monitor = internalOutput })


-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE",    "24")
hl.env("HYPRCURSOR_SIZE", "24")


-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("uwsm app -- waybar")
    hl.exec_cmd("uwsm app -- awww-daemon")
    hl.exec_cmd("uwsm app -- hypridle")
    hl.exec_cmd("uwsm app -- dunst")
    hl.exec_cmd("sh -c 'for _ in 1 2 3 4 5; do awww query >/dev/null 2>&1 && break; sleep 0.3; done; awww img --outputs " .. internalOutput .. " @wallpaper@'")
end)


-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in  = 2,
        gaps_out = 4,

        border_size = @borderWidth@,

        col = {
            active_border   = { colors = { "rgb(@accent_nohash@)", "rgb(@accent-alt_nohash@)" }, angle = 45 },
            inactive_border = "rgb(@surface_nohash@)",
        },

        resize_on_border = false,
        allow_tearing    = false,
        layout           = "dwindle",
    },

    decoration = {
        rounding         = @borderRadius_island@,
        active_opacity   = 1.00,
        inactive_opacity = 0.94,

        shadow = {
            enabled      = true,
            range        = 20,
            render_power = 3,
            color        = 0x@bg_nohash@ee,
        },

        blur = {
            enabled          = true,
            size             = 3,
            passes           = 1,
            new_optimizations = true,
            ignore_opacity   = true,
            xray             = true,
        },
    },

    animations = {
        enabled = true,
    },
})

-- Bezier curves
hl.curve("easeOutQuint",   { type = "bezier", points = { {0.23, 1},    {0.32, 1}    } })
hl.curve("easeInOutCubic", { type = "bezier", points = { {0.65, 0.05}, {0.36, 1}    } })
hl.curve("linear",         { type = "bezier", points = { {0, 0},       {1, 1}       } })
hl.curve("almostLinear",   { type = "bezier", points = { {0.5, 0.5},   {0.75, 1.0}  } })
hl.curve("quick",          { type = "bezier", points = { {0.15, 0},    {0.1, 1}     } })

hl.animation({ leaf = "global",        enabled = true, speed = 10,   bezier = "default" })
hl.animation({ leaf = "border",        enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "windows",       enabled = true, speed = 4.79, bezier = "easeOutQuint" })
hl.animation({ leaf = "windowsIn",     enabled = true, speed = 4.1,  bezier = "easeOutQuint", style = "popin 87%" })
hl.animation({ leaf = "windowsOut",    enabled = true, speed = 1.49, bezier = "linear",       style = "popin 87%" })
hl.animation({ leaf = "fadeIn",        enabled = true, speed = 1.73, bezier = "almostLinear" })
hl.animation({ leaf = "fadeOut",       enabled = true, speed = 1.46, bezier = "almostLinear" })
hl.animation({ leaf = "fade",          enabled = true, speed = 3.03, bezier = "quick" })
hl.animation({ leaf = "layers",        enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "layersIn",      enabled = true, speed = 4,    bezier = "easeOutQuint", style = "fade" })
hl.animation({ leaf = "layersOut",     enabled = true, speed = 1.5,  bezier = "linear",       style = "fade" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true, speed = 1.79, bezier = "almostLinear" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" })
hl.animation({ leaf = "workspaces",    enabled = true, speed = 3,    bezier = "easeOutQuint", style = "slide" })


-----------------
---- LAYOUTS ----
-----------------

hl.config({
    dwindle = {
        preserve_split = true,
    },
    master = {
        new_status = "master",
    },
})


----------------
----  MISC  ----
----------------

hl.config({
    misc = {
        force_default_wallpaper = -1,
        disable_hyprland_logo   = true,
    },
    -- Move the cursor into a special workspace when it opens, so
    -- follow_mouse does not pull focus back to the other screen.
    cursor = {
        warp_on_toggle_special = 1,
    },
    binds = {
        window_direction_monitor_fallback = false,
    },
})


---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout  = "us, us",
        kb_variant = ", intl",
        kb_options = "caps:swapescape",

        follow_mouse = true,
        sensitivity  = 0,

        touchpad = {
            natural_scroll = true,
        },
    },
})

hl.device({
    name        = "epic-mouse-v1",
    sensitivity = -0.8,
})


---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"
local exec    = hl.dsp.exec_cmd

-- Prepend the mod key to a chord; hardware keys call hl.bind directly.
local function chord(keys) return mainMod .. " + " .. keys end

-- "Press chord -> run shell command" binds.
local app_binds = {
  ["M"]               = "uwsm stop",
  ["return"]          = terminal,
  ["SHIFT + return"]  = "wezterm start --class floating-term --cwd $HOME/Downloads",
  ["E"]               = "wezterm start --class floating-term -- yazi $HOME/Downloads",
  ["SHIFT + E"]       = fileManager,
  ["space"]           = "uwsm app -- " .. menu,
  ["escape"]          = "layout --change",
  ["ALT + S"]         = "screenshot --region",
  ["ALT + SHIFT + S"] = "screenshot --screen",
  ["ALT + V"]         = 'walker --provider clipboard --placeholder "Clipboard:"',
}
for keys, cmd in pairs(app_binds) do hl.bind(chord(keys), exec(cmd)) end

-- Window / layout actions (dispatchers, not shell commands).
local window_binds = {
  ["W"]         = hl.dsp.window.close(),
  ["V"]         = hl.dsp.window.float({ action = "toggle" }),
  ["SHIFT + J"] = hl.dsp.layout("togglesplit"),
  ["P"]         = hl.dsp.window.pseudo(),
}
for keys, action in pairs(window_binds) do hl.bind(chord(keys), action) end

-- Vim-style focus.
for key, dir in pairs({ h = "left", l = "right", k = "up", j = "down" }) do
  hl.bind(chord(key), hl.dsp.focus({ direction = dir }))
end

-- Arrow-key resize.
local resize = {
  left  = { x = -16, y =   0, relative = true },
  right = { x =  16, y =   0, relative = true },
  up    = { x =   0, y = -16, relative = true },
  down  = { x =   0, y =  16, relative = true },
}
for key, step in pairs(resize) do
  hl.bind(chord(key), hl.dsp.window.resize(step), { repeating = true })
end

local function laptop_monitor()
  local monitor = hl.get_monitor(internalOutput)
  if monitor and monitor.enabled then return monitor end
end

local function external_monitor()
  for _, m in ipairs(hl.get_monitors()) do
    if m.name ~= internalOutput and m.enabled and not m.is_mirror then
      return m
    end
  end
end

local function is_main_workspace(id)
  return id ~= nil and id >= 1 and id <= mainWorkspaceCount
end

for i = 1, mainWorkspaceCount do
  local key = i % 10
  hl.bind(chord(key), function()
    if laptop_monitor() then hl.dispatch(hl.dsp.focus({ workspace = i })) end
  end)
  hl.bind(chord("SHIFT + " .. key), function()
    if laptop_monitor() then hl.dispatch(hl.dsp.window.move({ workspace = i })) end
  end)
end

local function cycle_main_workspace(step)
  local monitor = hl.get_active_monitor()
  if not monitor or monitor.name ~= internalOutput then return end

  local current = monitor.active_workspace
  if not current or not is_main_workspace(current.id) then return end

  for offset = 1, mainWorkspaceCount - 1 do
    local id = (current.id - 1 + step * offset) % mainWorkspaceCount + 1
    if hl.get_workspace(id) then
      hl.dispatch(hl.dsp.focus({ workspace = id }))
      return
    end
  end
end

local function move_windows_to_x(workspace)
  for _, window in ipairs(hl.get_workspace_windows(workspace)) do
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = externalWorkspace, follow = false }))
  end
end

local function configure_external_workspace()
  local external = external_monitor()
  if not external then return end

  hl.workspace_rule({
    workspace = externalWorkspace, monitor = external.name, default = true, persistent = true,
    -- Borderless, square, gapless: apps fill the whole external screen.
    border = false, rounding = false, decorate = false, shadow = false,
    gaps_in = 0, gaps_out = 0,
  })
  local previous = hl.get_active_monitor()
  local workspace = hl.get_workspace(externalWorkspace)
  if workspace and workspace.monitor ~= external then
    hl.dispatch(hl.dsp.workspace.move({ workspace = workspace, monitor = external.name }))
  end
  if not workspace or external.active_workspace ~= workspace then
    hl.dispatch(hl.dsp.focus({ workspace = externalWorkspace }))
  end
  local overlay = external.active_special_workspace
  if overlay then
    hl.dispatch(hl.dsp.focus({ monitor = external.name }))
    hl.dispatch(hl.dsp.workspace.toggle_special(overlay.name:sub(#"special:" + 1)))
  end

  -- Reconcile assignments from the previous config, including an open scratchpad.
  local laptop = laptop_monitor()
  workspace = hl.get_workspace(externalWorkspace)
  for _, old in ipairs(hl.get_workspaces()) do
    if old.monitor == external and old ~= workspace then
      if laptop and (is_main_workspace(old.id) or old.name == laptopScratch or old.name == laptopScratch2) then
        hl.dispatch(hl.dsp.workspace.move({ workspace = old, monitor = laptop.name }))
      elseif not old.special then
        move_windows_to_x(old)
      end
    end
  end
  local legacy = hl.get_workspace("special:scratch")
  if legacy then move_windows_to_x(legacy) end

  if previous and previous ~= hl.get_active_monitor() then
    hl.dispatch(hl.dsp.focus({ monitor = previous.name }))
  end
end

hl.bind(chord("S"), function()
  local laptop = laptop_monitor()
  if not laptop then return end
  hl.dispatch(hl.dsp.focus({ monitor = laptop.name }))
  hl.dispatch(hl.dsp.workspace.toggle_special("magic"))
end)
hl.bind(chord("SHIFT + S"), function()
  if laptop_monitor() then hl.dispatch(hl.dsp.window.move({ workspace = laptopScratch })) end
end)
hl.bind(chord("X"), function()
  local laptop = laptop_monitor()
  if not laptop then return end
  hl.dispatch(hl.dsp.focus({ monitor = laptop.name }))
  hl.dispatch(hl.dsp.workspace.toggle_special("magic2"))
end)
hl.bind(chord("SHIFT + X"), function()
  if laptop_monitor() then hl.dispatch(hl.dsp.window.move({ workspace = laptopScratch2 })) end
end)
hl.bind(chord("Z"), function()
  local external = external_monitor()
  if not external then return end
  local target = external
  if hl.get_active_monitor() == external then target = laptop_monitor() end
  if target then hl.dispatch(hl.dsp.focus({ monitor = target.name })) end
end)
hl.bind(chord("SHIFT + Z"), function()
  if external_monitor() then
    hl.dispatch(hl.dsp.window.move({ workspace = externalWorkspace, follow = false }))
  end
end)

hl.on("config.reloaded", configure_external_workspace)
hl.on("monitor.removed", configure_external_workspace)
hl.on("monitor.added", function(m)
  configure_external_workspace()
  -- Give awww-daemon time to discover the new output.
  local img = (m.name == internalOutput) and "@wallpaper@" or "@wallpaperExternal@"
  pcall(function()
    hl.exec_cmd("sh -c 'sleep 1; awww img --outputs " .. m.name .. " " .. img .. "'")
  end)
end)

-- Mouse: workspace scroll + drag.
hl.bind(chord("mouse_down"), function() cycle_main_workspace(1) end)
hl.bind(chord("mouse_up"),   function() cycle_main_workspace(-1) end)
hl.bind(chord("mouse:272"),  hl.dsp.window.drag(), { mouse = true })
-- hl.bind(chord("mouse:273"), hl.dsp.window.move_resize(), { mouse = true })

for direction, step in pairs({ left = 1, right = -1 }) do
  hl.gesture({ fingers = 3, direction = direction, action = {
    finish = function(event)
      if not event.cancelled then cycle_main_workspace(step) end
    end,
  } })
end

-- Hardware keys: locked + repeating, no mod prefix.
local hw_flags = { locked = true, repeating = true }
for key, cmd in pairs({
  XF86AudioRaiseVolume  = "volume --up",
  XF86AudioLowerVolume  = "volume --down",
  XF86AudioMute         = "volume --mute",
  XF86MonBrightnessUp   = "swayosd-client --brightness raise",
  XF86MonBrightnessDown = "swayosd-client --brightness lower",
  XF86AudioMicMute      = "mic --toggle",
}) do
  hl.bind(key, exec(cmd), hw_flags)
end

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

-- Floating windows: terminals via --class + selected GUI apps
local floatingClass = "^(floating-term|com\\.system76\\.CosmicFiles)$"

hl.window_rule({
    name  = "floating-apps",
    match = { class = floatingClass },
    float = true,
    size  = "1280 720",
    center = true,
})

-- Suppress maximize events
hl.window_rule({
    name           = "suppress-maximize-events",
    match          = { class = ".*" },
    suppress_event = "maximize",
})

-- Fix XWayland drag issues
hl.window_rule({
    name  = "fix-xwayland-drags",
    match = {
        class      = "^$",
        title      = "^$",
        xwayland   = true,
        float      = true,
        fullscreen = false,
        pin        = false,
    },
    no_focus = true,
})

-- Host-specific binds (written by the host's homeExtras).
-- In Lua configs, `source` is gone — each host's homeExtras
-- should require() their own lua file or use hl.bind directly.
-- The file below is written by g14's homeExtras if present:
pcall(require, "host-extras")
