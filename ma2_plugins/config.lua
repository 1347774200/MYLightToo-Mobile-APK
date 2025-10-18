local config = {}

-- Default attribute catalogue describing how presets should be created for
-- each attribute category supported by the QuickPresetCreator plugin.
config.attribute_catalogue = {
    Color = {
        pool = 4,
        default_count = 10,
        default_prefix = "Color",
        keywords = { "color", "rgb", "cmy", "ctc", "hue", "saturation" }
    },
    Gobo = {
        pool = 3,
        default_count = 10,
        default_prefix = "Gobo",
        keywords = { "gobo", "pattern", "wheel" }
    },
    Beam = {
        pool = 5,
        default_count = 10,
        default_prefix = "Beam",
        keywords = { "beam", "iris", "zoom", "frost", "edge", "prism" }
    },
    Dimmer = {
        pool = 1,
        default_count = 10,
        default_prefix = "Dimmer",
        keywords = { "dimmer", "intensity", "master" }
    },
    Position = {
        pool = 2,
        default_count = 10,
        default_prefix = "Position",
        keywords = { "pan", "tilt", "position" }
    },
    Focus = {
        pool = 6,
        default_count = 10,
        default_prefix = "Focus",
        keywords = { "focus", "zoom", "shaper" }
    },
    Shutter = {
        pool = 7,
        default_count = 6,
        default_prefix = "Shutter",
        keywords = { "shutter", "strobe" }
    }
}

-- General defaults
config.name_format = "%s_%02d"
config.default_preset_count = 10
config.min_preset_count = 1
config.max_preset_count = 20
config.default_pool_start_index = 1
config.auto_fill_defaults = false
config.log_prefix = "[QuickPresetCreator] "
config.allow_overwrite = false

return config
