-- Short travel and no overshoot, including rapid keyboard-driven workspace changes.
hl.config({ animations = { enabled = true } })
hl.curve("snap", { type = "bezier", points = { { 0.12, 0.85 }, { 0.16, 1 } } })
hl.curve("snapExit", { type = "bezier", points = { { 0.36, 0 }, { 0.68, 0.5 } } })

hl.animation({ leaf = "windowsIn", speed = 1.7, bezier = "snap", style = "popin 96%", enabled = true })
hl.animation({ leaf = "windowsOut", speed = 1.1, bezier = "snapExit", style = "popin 98%", enabled = true })
hl.animation({ leaf = "windowsMove", speed = 1.5, bezier = "snap", enabled = true })
hl.animation({ leaf = "fade", speed = 1.1, bezier = "snap", enabled = true })
hl.animation({ leaf = "fadeOut", speed = 1, bezier = "snapExit", enabled = true })
hl.animation({ leaf = "border", enabled = false })
hl.animation({ leaf = "workspaces", speed = 1.8, bezier = "snap", style = "slidefade 8%", enabled = true })
hl.animation({ leaf = "specialWorkspace", speed = 1.6, bezier = "snap", style = "slidefadevert 10%", enabled = true })
hl.animation({ leaf = "layers", speed = 1, bezier = "snap", style = "fade", enabled = true })
