"""Fake Poser MovieMaker: scene.MovieMaker() and its settings.

SceneMovieMaker is mixed into SceneType and MovieMakerType is the class
MovieMaker() returns, so the handle table sees the same class name as inside
Poser. Defaults and behaviour follow the 3c-7 probes.
"""

import re

FORMATS = [
    "MP4 (H.264-AAC)", "iPhone Movie (480x320)", "iPhone 4 Movie (960x640)",
    "iPhone 5 Movie (1136x640)", "iPad Movie (1024x768)", "iPad HD Movie (1280x1024)",
    "Android Movie (480x360)", "Android HD Movie (1280x1024)", "AVI (MJPEG)", "AVI (DV)",
    "AVI (Uncompressed)", "WMV/ASF (Medium Quality)", "WMV/ASF (High Quality)",
    "WMV/ASF (uncompressed)",
]


class MovieMakerType(object):
    def __init__(self):
        self._antialias = 1
        self._auto_delete_frames = 1
        self._auto_make_movie = 1
        self._auto_open_folder = 0
        self._auto_play_movie = 1
        self._end_frame = 29
        self._format = 0
        self._fake_last_render_images = None
        self._frame_options = (30, 1)
        self._motion_blur = (0, 0.5)
        self._renderer = 0
        self._res_scale = 1.0
        self._start_frame = 0

    def Antialias(self):
        return self._antialias

    def FakeLastRenderImages(self):
        """Fake only: the arguments the caller gave the last RenderImages, or None."""
        return self._fake_last_render_images

    def FakeOutputResScale(self):
        """Fake only: the value SetOutputResScale stored, which Poser can't read back."""
        return self._res_scale

    def FrameOptions(self):
        return self._frame_options

    def GetAutoDeleteFrames(self):
        return self._auto_delete_frames

    def GetAutoMakeMovie(self):
        return self._auto_make_movie

    def GetAutoOpenFolder(self):
        return self._auto_open_folder

    def GetAutoPlayMovie(self):
        return self._auto_play_movie

    def MotionBlur(self):
        return self._motion_blur

    def MovieFormat(self):
        return self._format

    def MovieRenderer(self):
        return self._renderer

    def OutputEndFrame(self):
        return self._end_frame

    def OutputFormats(self):
        return list(FORMATS)

    def OutputStartFrame(self):
        return self._start_frame

    def RenderImages(self, path, compression=None):
        """Write one small file per frame, numbered from 1 as Poser does (probe 2).

        The fake ignores the frame increment and the auto settings.
        """
        if not isinstance(path, str):
            raise TypeError("RenderImages takes a path string, got %r" % (path,))
        given = (path,)
        if compression is not None:
            given += (_int("RenderImages", compression),)
        base, suffix = re.match(r"(.+)_[0-9]+(\.[a-z]+)$", path).groups()
        for frame in range(self._start_frame, self._end_frame + 1):
            with open("%s_%04d%s" % (base, frame + 1, suffix), "w") as f:
                f.write("fake frame")
        self._fake_last_render_images = given
        return 1

    def SetAntialias(self, on=1):
        self._antialias = _int("SetAntialias", on)

    def SetAutoDeleteFrames(self, active):
        self._auto_delete_frames = _int("SetAutoDeleteFrames", active)

    def SetAutoMakeMovie(self, active):
        self._auto_make_movie = _int("SetAutoMakeMovie", active)

    def SetAutoOpenFolder(self, active):
        self._auto_open_folder = _int("SetAutoOpenFolder", active)

    def SetAutoPlayMovie(self, active):
        self._auto_play_movie = _int("SetAutoPlayMovie", active)

    def SetFrameOptions(self, rate, increment):
        self._frame_options = (_int("SetFrameOptions", rate), _int("SetFrameOptions", increment))

    def SetMotionBlur(self, on=1, amount=0.5):
        on, amount = _int("SetMotionBlur", on), _float("SetMotionBlur", amount)
        # Turning blur off ignores the amount, as in Poser (probe 1).
        self._motion_blur = (on, amount if on else self._motion_blur[1])

    def SetMovieFormat(self, index):
        self._format = _int("SetMovieFormat", index)

    def SetMovieRenderer(self, renderer):
        self._renderer = _int("SetMovieRenderer", renderer)

    def SetOutputEndFrame(self, frame):
        self._end_frame = _int("SetOutputEndFrame", frame)

    def SetOutputResScale(self, scale):
        self._res_scale = _float("SetOutputResScale", scale)

    def SetOutputStartFrame(self, frame):
        self._start_frame = _int("SetOutputStartFrame", frame)


class SceneMovieMaker(object):
    def MovieMaker(self):
        return self._movie_maker

    def _init_movie_maker(self):
        self._movie_maker = MovieMakerType()


def _float(name, value):
    if not isinstance(value, (int, float)):
        raise TypeError("%s takes a number, got %r" % (name, value))
    return float(value)


def _int(name, value):
    """`value` as an int. A bool is accepted and stored as 0 or 1, as Poser reads it back."""
    if not isinstance(value, int):
        raise TypeError("%s takes an integer, got %r" % (name, value))
    return int(value)
