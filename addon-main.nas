var _addon_version = nil;
var _self = caller(0)[0];
var _modules = ["property_evaluator", "aircraft_sound", "fgsubtitle"];

var subtitle = nil; # FGSubtitle instance

var _loadNasal = func(file, module, target_ns) {
    var name = "__temp_ns_" ~ module;
    io.load_nasal(file, name);
    target_ns[module] = globals[name];
    delete(globals, name);
};

var _loadModules = func(basePath, modules, target_ns) {
    foreach (var mod; modules) {
        if (!contains(globals, mod)) {
            _loadNasal(basePath ~ "/Nasal/" ~ mod ~ ".nas", mod, target_ns);
        }
    }
    foreach (var name; modules) {
        foreach (var mod; modules) {
            if (mod != name and !contains(target_ns[name], mod)) {
                target_ns[name][mod] = target_ns[mod];
            }
        }
    }
};

var main = func(addon) {
    _loadModules(addon.basePath, _modules, _self);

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
