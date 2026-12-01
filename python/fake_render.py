"""Fake Poser render settings: the scene's render getter/setter pairs, Render()
and SaveImage().

SceneType mixes in RenderSettings, so the handle table and the strict policy
see these methods on SceneType, as they would inside Poser.

render_folder() stands in for Poser's render folder (RenderCacheLocation()):
one temporary folder per process, made on first use and removed at exit.
"""

import atexit
import os
import shutil
import tempfile
import time

import fake_options

IMAGE_FORMATS = ("bmp", "jpg", "pct", "png", "tif")
_folder = None


class RenderSettings(object):
    def BackgroundColor(self):
        return self._render["background_color"]

    def BackgroundImage(self):
        return self._render["background_image"]

    def BackgroundMovie(self):
        return self._render["background_movie"]

    def CurrentFireFlyOptions(self):
        return self._firefly_options

    def CurrentRenderEngine(self):
        return self._render["engine"]

    def CurrentSuperFlyOptions(self):
        return self._superfly_options

    def FakeLastSaveImage(self):
        """Fake only: the (format, path, compression) of the last SaveImage, or None."""
        return self._fake_last_save_image

    def FakeResolutionUnit(self):
        """Fake only: the unit SetResolution last stored (0 inches, 1 cm)."""
        return self._render["resolution_unit"]

    def ForegroundColor(self):
        return self._render["foreground_color"]

    def GroundColor(self):
        return self._render["ground_color"]

    def GroundShadows(self):
        return self._maybe_none("ground_shadows")

    def OutputRange(self):
        return self._render["output_range"]

    def OutputRes(self):
        return self._render["output_res"]

    def Render(self):
        """Write SetFakeRenderFiles(n) EXR files (default 1) named by the second, as Poser does."""
        for _ in range(self._fake_render_files):
            _write_render(self._render["output_res"])
        return 0

    def RenderAntiAliased(self):
        return self._render["anti_aliased"]

    def RenderBumpMaps(self):
        return self._render["bump_maps"]

    def RenderCastShadows(self):
        return self._maybe_none("cast_shadows")

    def RenderDimAutoscale(self):
        return self._render["dim_autoscale"]

    def RenderIgnoreShaderTrees(self):
        return self._maybe_none("ignore_shader_trees")

    def RenderOnBGColor(self):
        return self._render["on_bg_color"]

    def RenderOnBGPict(self):
        return self._render["on_bg_pict"]

    def RenderOnBlack(self):
        return self._render["on_black"]

    def RenderOverType(self):
        return self._render["over_type"]

    def RenderTextureMaps(self):
        return self._render["texture_maps"]

    def RenderToNewWindow(self):
        return self._render["to_new_window"]

    def Resolution(self):
        return self._render["resolution"]

    def ResolutionScale(self):
        return self._render["resolution_scale"]

    def SaveImage(self, format, path, compression=0):
        if not isinstance(format, str) or not isinstance(path, str):
            raise TypeError("SaveImage takes a format string and a path string")
        if not isinstance(compression, int):
            raise TypeError("SaveImage takes an integer compression")
        if format not in IMAGE_FORMATS:
            raise ValueError("unknown image format: %r" % (format,))
        with open(path, "wb") as f:
            f.write(("fake %s image" % format).encode("ascii"))
        self._fake_last_save_image = (format, path, compression)

    def SetBackgroundColor(self, r, g, b):
        self._set_color("background_color", r, g, b)

    def SetBackgroundImage(self, path):
        self._set_string("background_image", path)

    def SetBackgroundMovie(self, path):
        self._set_string("background_movie", path)

    def SetCurrentRenderEngine(self, engine):
        self._set_int("engine", engine)

    def SetFakeNoneGetters(self, on):
        """Fake only: make the three getters documented as NoneType return None."""
        self._fake_none_getters = bool(on)

    def SetFakeRenderFiles(self, n):
        """Fake only: how many files the next Render() calls write (0 = none)."""
        if not isinstance(n, int) or n < 0:
            raise TypeError("SetFakeRenderFiles takes a whole number >= 0")
        self._fake_render_files = n

    def SetForegroundColor(self, r, g, b):
        self._set_color("foreground_color", r, g, b)

    def SetGroundColor(self, r, g, b):
        self._set_color("ground_color", r, g, b)

    def SetGroundShadows(self, on=1):
        self._set_int("ground_shadows", on)

    def SetOutputRange(self, x, y):
        self._set_pair("output_range", x, y)

    def SetOutputRes(self, x, y):
        self._set_pair("output_res", x, y)

    def SetRenderAntiAliased(self, on=1):
        self._set_int("anti_aliased", on)

    def SetRenderBumpMaps(self, on=1):
        self._set_int("bump_maps", on)

    def SetRenderCastShadows(self, on=1):
        self._set_int("cast_shadows", on)

    def SetRenderDimAutoscale(self, option):
        self._set_int("dim_autoscale", option)

    def SetRenderIgnoreShaderTrees(self, on=1):
        self._set_int("ignore_shader_trees", on)

    def SetRenderOnBGColor(self, on=1):
        self._set_int("on_bg_color", on)

    def SetRenderOnBGPict(self, on=1):
        self._set_int("on_bg_pict", on)

    def SetRenderOnBlack(self, on=1):
        self._set_int("on_black", on)

    def SetRenderOverType(self, value):
        self._set_int("over_type", value)

    def SetRenderTextureMaps(self, on=1):
        self._set_int("texture_maps", on)

    def SetRenderToNewWindow(self, on=1):
        self._set_int("to_new_window", on)

    def SetResolution(self, scale, unit=0):
        if not _is_number(scale) or not isinstance(unit, int):
            raise TypeError("SetResolution takes a number and an integer unit")
        self._render["resolution"] = float(scale)
        self._render["resolution_unit"] = unit

    def SetResolutionScale(self, scale):
        self._set_int("resolution_scale", scale)

    def SetShadowColor(self, r, g, b):
        self._set_color("shadow_color", r, g, b)

    def ShadowColor(self):
        return self._render["shadow_color"]

    def _init_render_settings(self):
        grey = (0.5, 0.5, 0.5)
        self._fake_last_save_image = None
        self._fake_none_getters = False
        self._fake_render_files = 1
        self._firefly_options = fake_options.TempestOptionsType()
        self._superfly_options = fake_options.SuperFlyOptionsType()
        self._render = {
            "anti_aliased": 1, "background_color": grey, "background_image": "",
            "background_movie": "", "bump_maps": 1, "cast_shadows": 1, "dim_autoscale": 0,
            "engine": 1, "foreground_color": grey, "ground_color": grey, "ground_shadows": 1,
            "ignore_shader_trees": 0, "on_bg_color": 1, "on_bg_pict": 0, "on_black": 0,
            "output_range": (0, 29), "output_res": (640, 480), "over_type": 0,
            "resolution": 72.0, "resolution_scale": 0, "resolution_unit": 0,
            "shadow_color": grey, "texture_maps": 1, "to_new_window": 0,
        }

    def _maybe_none(self, key):
        return None if self._fake_none_getters else self._render[key]

    def _set_color(self, key, r, g, b):
        if not all(_is_number(c) for c in (r, g, b)):
            raise TypeError("%s takes three numbers" % key)
        self._render[key] = (float(r), float(g), float(b))

    def _set_int(self, key, value):
        if not isinstance(value, int):
            raise TypeError("%s takes an integer" % key)
        self._render[key] = value

    def _set_pair(self, key, x, y):
        if not isinstance(x, int) or not isinstance(y, int):
            raise TypeError("%s takes two integers" % key)
        self._render[key] = (x, y)

    def _set_string(self, key, value):
        if not isinstance(value, (str, type(u""))):
            raise TypeError("%s takes a string" % key)
        self._render[key] = value


def remove_render_folder():
    """Remove the render folder, if one was made. For exits that skip atexit (os._exit)."""
    global _folder
    if _folder is not None:
        shutil.rmtree(_folder, True)
        _folder = None


def render_folder():
    """The fake render folder: made on first use, removed when the process exits."""
    global _folder
    if _folder is None:
        _folder = tempfile.mkdtemp(prefix="ex_poser_fake_render_")
        atexit.register(remove_render_folder)
    return _folder


def _is_number(value):
    return isinstance(value, (int, float))


def _write_render(output_res):
    """Write one EXR named by the current second; if that name is taken, wait for the next."""
    while True:
        path = os.path.join(render_folder(), time.strftime("%Y-%m-%d_%Hh%Mm%Ss.exr"))
        if not os.path.exists(path):
            break
        time.sleep(1.01 - time.time() % 1)
    with open(path, "wb") as f:
        f.write(("fake exr %dx%d" % output_res).encode("ascii"))
