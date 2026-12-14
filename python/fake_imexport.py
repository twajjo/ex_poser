"""Fake Poser import and export: scene.ImExporter() and its six methods.

SceneImExport is mixed into SceneType and ImExporterType is the class
ImExporter() returns, so the handle table sees the same class name as inside
Poser. Only the "obj" suffix is known (probe 0 and 3b).

install(mod) adds FakeImExportCalls(), which is fake only: it lists every
call so far as (name, args) tuples, in order. args holds only the arguments
the caller gave, and options appear as a plain dict.

Fake only: Import adds one actor named after the file, through
SceneLibrary._add_loaded_actor, and Export writes one small text file.
"""

import os

IMPORT_OPTIONS = {0: 1, 1: 0, 4: 0.0, 5: 0.0, 6: 0.0}
IMPORT_NAMES = {0: "Centered", 1: "Place on floor", 4: "OffsetX", 5: "OffsetY", 6: "OffsetZ"}
EXPORT_OPTIONS = {21: 100.0, 24: 1}
EXPORT_NAMES = {21: "Percent scale", 24: "Include body names in polygon groups"}

_UNSET = object()
_calls = []


class ImExporterType(object):
    def __init__(self, scene):
        self._scene = scene

    def Export(self, suffix, plugin, path, options=_UNSET):
        _check_args(suffix, plugin, path, options)
        _record("Export", _given(suffix, plugin, path, options))
        with open(path, "w") as f:
            f.write("fake export")

    def ExportOptions(self, suffix, plugin):
        _check_args(suffix, plugin)
        return dict(EXPORT_OPTIONS)

    def ExportOptionString(self, suffix, plugin, key):
        _check_args(suffix, plugin)
        return _name(EXPORT_NAMES, key)

    def Import(self, suffix, plugin, path, options=_UNSET):
        _check_args(suffix, plugin, path, options)
        _record("Import", _given(suffix, plugin, path, options))
        if not os.path.isfile(path):
            raise _error("Error importing file")
        self._scene._add_loaded_actor(path)

    def ImportOptions(self, suffix, plugin):
        _check_args(suffix, plugin)
        return dict(IMPORT_OPTIONS)

    def ImportOptionString(self, suffix, plugin, key):
        _check_args(suffix, plugin)
        return _name(IMPORT_NAMES, key)


class SceneImExport(object):
    def ImExporter(self):
        return ImExporterType(self)


def install(mod):
    """Add FakeImExportCalls() to the fake `poser` module `mod`."""
    del _calls[:]

    def FakeImExportCalls():
        return list(_calls)

    mod.FakeImExportCalls = FakeImExportCalls


def _check_args(suffix, plugin, path=_UNSET, options=_UNSET):
    """Every type check first, as Poser parses all arguments before it runs."""
    if plugin is not None:
        _check_string(plugin, "plugin")
    _check_string(suffix, "suffix")
    if path is not _UNSET:
        _check_string(path, "path")
    _check_options(options)
    if suffix != "obj":
        raise _error("File suffix string is unrecognized")


def _check_options(options):
    if options is not _UNSET and not isinstance(options, dict):
        raise TypeError("options takes a dict")


def _check_string(value, name):
    if not isinstance(value, (str, type(u""))):
        raise TypeError("%s takes a string" % name)


def _error(message):
    import fake_poser
    return fake_poser.error(message)


def _given(suffix, plugin, path, options):
    """The arguments the caller gave, none filled in; options as a plain dict."""
    args = (suffix, plugin, path)
    return args if options is _UNSET else args + (dict(options),)


def _name(names, key):
    if key not in names:
        # Made up: no probe has seen Poser's message for an unknown key.
        raise _error("Option key is unrecognized")
    return names[key]


def _record(name, args):
    _calls.append((name, args))
