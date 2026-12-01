"""Fake Poser renderer options: the objects CurrentFireFlyOptions() and
CurrentSuperFlyOptions() return.

Class names match Poser's (TempestOptionsType, SuperFlyOptionsType) so the
handle table and the strict policy see the same names they would inside Poser.
Each getter/setter pair is generated from a table of {getter: (kind, default)}.
SuperFly's "BoolType" options are flags: they read back 0 or 1, as in Poser.
"""

import copy

_STR = (str, type(u""))

# FireFly: TempestOptionsType
FIREFLY = {
    "AutoValue": ("int", 1), "BucketSize": ("int", 32), "DepthOfField": ("int", 0),
    "Displacement": ("int", 1), "DisplacementBounds": ("float", 0.0),
    "DrawToonOutline": ("int", 0), "FilterSize": ("int", 1), "FilterType": ("int", 0),
    "GIIntensity": ("float", 1.0), "GIMaxError": ("float", 0.1), "GINumBounces": ("int", 1),
    "GINumSamples": ("int", 50), "GIOnlyRender": ("int", 0), "GIPassScale": ("float", 1.0),
    "Gamma": ("float", 2.2), "HDRIOutput": ("int", 0), "Hider": ("int_or_str", 0),
    "Manual": ("int", 0), "MaxError": ("float", 0.1), "MaxRayDepth": ("int", 4),
    "MaxSampleSize": ("float", 1.0), "MaxTextureRes": ("int", 4096),
    "MinShadingRate": ("float", 0.2), "MotionBlur": ("int", 0), "PixelSamples": ("int", 3),
    "RayAccelerator": ("int", 0), "RayTracing": ("int", 1), "RemoveBackfacing": ("int", 0),
    "ShadowOnlyRender": ("int", 0), "Shadows": ("int", 1), "SmoothPolys": ("int", 1),
    "TextureCacheCompression": ("int", 0), "TextureCacheSize": ("int", 512),
    "TextureFiltering": ("int", 1), "ToneExposure": ("float", 1.0), "ToneGain": ("float", 1.0),
    "ToneMapper": ("int", 0), "ToonOutlineStyle": ("int", 0), "UseGI": ("int", 0),
    "UseGamma": ("int", 1), "UseIrradianceCache": ("int", 1), "UseOcclusionCulling": ("int", 1),
    "UseSSS": ("int", 1), "UseTextureCache": ("int", 1),
}

# SuperFly: SuperFlyOptionsType
SUPERFLY = {
    "AOSamples": ("int", 1), "BucketSize": ("int", 32), "ClampDirectSamples": ("float", 0.0),
    "ClampIndirectSamples": ("float", 0.0), "DepthOfField": ("flag", 0),
    "Device": ("str", "CPU"), "DiffuseBounces": ("int", 2), "DiffuseSamples": ("int", 1),
    "FilterGlossy": ("float", 0.0), "GlossyBounces": ("int", 2), "GlossySamples": ("int", 1),
    "MaxBounces": ("int", 8), "MaxTransparentBounces": ("int", 8),
    "MeshLightSamples": ("int", 1), "MinBounces": ("int", 3), "MinTransparentBounces": ("int", 8),
    "MotionBlur": ("flag", 0), "PixelSamples": ("int", 10),
    "ProgressiveRefinement": ("flag", 0), "ReflectiveCaustics": ("flag", 1),
    "RefractiveCaustics": ("flag", 1), "SampleAllLightsDirect": ("flag", 1),
    "SampleAllLightsIndirect": ("flag", 1), "SubsurfaceSamples": ("int", 1),
    "TransmissionBounces": ("int", 8), "TransmissionSamples": ("int", 1),
    "VolumeBounces": ("int", 0), "VolumeSamples": ("int", 1),
}


class _Options(object):
    _table = {}

    def __init__(self):
        self._values = dict((name, default) for name, (_kind, default) in self._table.items())


class TempestOptionsType(_Options):
    _table = FIREFLY

    def __init__(self):
        _Options.__init__(self)
        self._presets = {}

    def FakeTextureCacheSize(self):
        """Fake only: the value SetTextureCacheSize stored, which Poser can't read back."""
        return self._values["TextureCacheSize"]

    def LoadPreset(self, path):
        _check_str("LoadPreset", path)
        if path not in self._presets:
            raise IOError("no preset at %s" % path)
        self._values = copy.deepcopy(self._presets[path])

    def SavePreset(self, path):
        _check_str("SavePreset", path)
        self._presets[path] = copy.deepcopy(self._values)

    def TextureCacheSize(self):
        # Fails in Poser, always (3c-2 findings, probes 4 and 5).
        raise SystemError("<built-in method TextureCacheSize of poser.TempestOptionsType "
                          "object> returned NULL without setting an error")


class SuperFlyOptionsType(_Options):
    _table = SUPERFLY

    def Devices(self):
        return ["CPU"]


def _check(name, kind, value):
    """Returns `value` as stored, or raises TypeError if it isn't of `kind`."""
    is_int = isinstance(value, int) and not isinstance(value, bool)
    if kind == "int" and is_int:
        return value
    if kind == "float" and (is_int or isinstance(value, float)):
        return float(value)
    if kind == "flag" and isinstance(value, int):
        return int(value)  # Poser's "BoolType" flags take a bool or an int and read back 0 or 1
    if kind == "str" and isinstance(value, _STR):
        return value
    if kind == "int_or_str" and (is_int or isinstance(value, _STR)):
        return value
    raise TypeError("Set%s takes a %s, got %r" % (name, kind, value))


def _check_str(name, value):
    if not isinstance(value, _STR):
        raise TypeError("%s takes a string" % name)


def _install(cls):
    for name, (kind, _default) in cls._table.items():
        if name not in cls.__dict__:  # a class may define its own getter
            setattr(cls, name, _make_getter(name))
        setattr(cls, "Set" + name, _make_setter(name, kind))


def _make_getter(name):
    def getter(self):
        return self._values[name]
    getter.__name__ = name
    return getter


def _make_setter(name, kind):
    def setter(self, value):
        self._values[name] = _check(name, kind, value)
    setter.__name__ = "Set" + name
    return setter


_install(TempestOptionsType)
_install(SuperFlyOptionsType)
