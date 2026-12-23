-- Fade only. The existing battery power policy still takes precedence.
hl.config({ animations = { enabled = true } })
hl.curve("ecoFade", { type = "bezier", points = { { 0.25, 0.5 }, { 0.5, 1 } } })

hl.animation({ leaf = "windows", enabled = false })
hl.animation({ leaf = "border", enabled = false })
hl.animation({ leaf = "fade", speed = 1.2, bezier = "ecoFade", enabled = true })
hl.animation({ leaf = "fadeOut", speed = 0.9, bezier = "ecoFade", enabled = true })
hl.animation({ leaf = "workspaces", speed = 1.3, bezier = "ecoFade", style = "fade", enabled = true })
hl.animation({ leaf = "specialWorkspace", speed = 1.2, bezier = "ecoFade", style = "fade", enabled = true })
hl.animation({ leaf = "layers", speed = 1, bezier = "ecoFade", style = "fade", enabled = true })
