-- UserConfigs/UserDecorations.conf
-- Colours: wallust ($color12/$color10/...) replaced by caelestia's generated scheme
-- (~/.config/hypr/scheme/current.lua, rewritten by `caelestia scheme`/wallpaper changes).
local ok, scheme = pcall(require, "scheme.current")
if not ok or type(scheme) ~= "table" then
    -- Last wallust palette, used until caelestia writes its first scheme
    scheme = { primary = "8AA3AB", outline = "D77156", onSurface = "E1E3E4", surfaceContainer = "393B3C" }
end

local function rgb(hex) return "rgb(" .. hex .. ")" end
local active_border = scheme.primary
local scheme_file = io.open(os.getenv("HOME") .. "/.local/state/caelestia/scheme.json", "r")
if scheme_file then
    local data = scheme_file:read("*a")
    scheme_file:close()
    local primary = data:match('"primary"%s*:%s*"(%x%x%x%x%x%x)"')
    if primary then scheme.primary = primary end
    active_border = data:match('"primaryFixed"%s*:%s*"(%x%x%x%x%x%x)"') or scheme.primary
end

hl.config({
    general = {
        border_size = 4,
        gaps_in     = 4,
        gaps_out    = 8,
        col = {
            active_border   = rgb(active_border),
            inactive_border = rgb(scheme.outline),
        },
    },
    decoration = {
        rounding           = 10,
        active_opacity     = 1.0,
        inactive_opacity   = 1.0,
        fullscreen_opacity = 1.0,
        dim_inactive       = true,
        dim_strength       = 0.1,
        dim_special        = 0.8,
        shadow = {
            enabled        = true,
            range          = 3,
            render_power   = 1,
            color          = rgb(scheme.primary),
            color_inactive = rgb(scheme.outline),
        },
        blur = {
            enabled           = true,
            size              = 3,
            passes            = 1, -- Leave GPU headroom for Caelestia across three monitors.
            new_optimizations = true,
            xray              = false,
            ignore_opacity    = false,
            special           = false,
            popups            = true,
        },
    },
    group = {
        col = {
            border_active = rgb(scheme.onSurface),
        },
        groupbar = {
            col = {
                active = rgb(scheme.surfaceContainer),
            },
        },
    },
})

-- UserConfigs/UserSettings.conf border override (sourced after decorations before)
hl.config({
    general = {
        border_size = 4,
        col = {
            inactive_border = "rgba(595959aa)",
        },
    },
})
