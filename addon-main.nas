var _addon_version = nil;
var subtitle = nil; # FGSubtitle instance

var main = func(addon) {
    io.load_nasal(addon.basePath ~ "/Nasal/property_evaluator.nas", "property_evaluator");
    io.load_nasal(addon.basePath ~ "/Nasal/aircraft_sound.nas", "aircraft_sound");
    io.load_nasal(addon.basePath ~ "/Nasal/fgsubtitle.nas", "fgsubtitle");

    subtitle = fgsubtitle.FGSubtitle.new();
    subtitle.set_devmode(
        getprop("/addons/by-id/me.container32.FGSubtitle/addon-devel/settings/dev-mode") ?? 0,
    );
    if (getprop("/addons/by-id/me.container32.FGSubtitle/addon-devel/settings/show-subtitle")) {
        subtitle.show_subtitle();
    }

    _addon_version = addon.version.str();
    logprint(LOG_INFO, addon.name, " Add-on initialized from path ", addon.basePath);
};

var unload = func(addon) {
    if (subtitle != nil) {
        subtitle.on_destroy();
        subtitle = nil;
    }

    logprint(LOG_INFO, addon.name, " Add-on unloaded");
};
