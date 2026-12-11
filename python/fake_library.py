"""Fake Poser library: content loads and saves, and the current figure and actor.

SceneLibrary is mixed into SceneType, ActorLibrary into ActorType and
MaterialLibrary into MaterialType, so the handle table and the strict policy
see the calls on the same classes as inside Poser.

install(mod) adds Libraries() and ContentRootLocation() to the fake `poser`
module. FakeLibraryCalls() and FakeClearSelection() are fake only: the first
lists every library call so far as (name, args, current_figure_internal,
current_actor_internal) tuples, in order; the second makes both current items
None.

Fake only: LoadLibraryFigure, LoadLibraryProp and LoadLibraryHair record the
call and change nothing when no file is at the path, which stands in for
Poser's search of the library.
"""

import os

LIBRARIES = ["/fake/Runtime/Libraries", "/fake/Extra/Libraries"]

_UNSET = object()
_calls = []
_mod = []


class ActorLibrary(object):
    def LoadMaterialCollection(self, path):
        _check_string(path, "path")
        _record("LoadMaterialCollection", (path,))

    def Parent(self):
        return getattr(self, "_parent", None)

    def SaveMaterialCollection(self, path):
        _check_string(path, "path")
        _record("SaveMaterialCollection", (path,))
        _write(path, "".join(m.Name() + "\n" for m in self.Materials() if m.Selected() == 1))


class MaterialLibrary(object):
    def LoadMaterialSet(self, path):
        _check_string(path, "path")
        _record("LoadMaterialSet", (path,))

    def SaveMaterialSet(self, path):
        _check_string(path, "path")
        _record("SaveMaterialSet", (path,))
        _write(path, "fake material set")


class SceneLibrary(object):
    def CurrentActor(self):
        return self._current_actor

    def CurrentFigure(self):
        return self._current_figure

    def LoadLibraryCamera(self, path):
        self._record_load("LoadLibraryCamera", path)

    def LoadLibraryFace(self, path):
        self._record_load("LoadLibraryFace", path)

    def LoadLibraryFigure(self, path):
        _check_string(path, "path")
        _record("LoadLibraryFigure", (path,))
        if not os.path.isfile(path):
            return
        import fake_poser
        taken = set(f.InternalName() for f in self._figures)
        n = 1
        while "figure %d" % n in taken:
            n += 1
        hip = fake_poser.ActorType("hip", internal="hip:%d" % n, scene_frame=self.Frame)
        hip._scene = self
        figure = fake_poser.FigureType("Figure %d" % n, [hip], internal="figure %d" % n)
        self._figures.append(figure)
        self._actors.append(hip)
        self._current_figure, self._current_actor = figure, hip

    def LoadLibraryHair(self, path):
        _check_string(path, "path")
        _record("LoadLibraryHair", (path,))
        hair = self._add_loaded_actor(path)
        figure = self._current_figure
        if hair is not None and figure is not None and figure.Actors():
            hair._parent = figure.Actors()[0]

    def LoadLibraryHand(self, path, leftHand=_UNSET):
        _check_string(path, "path")
        if leftHand is not _UNSET:
            _check_int(leftHand, "leftHand")
        _record("LoadLibraryHand", _given(path, leftHand))

    def LoadLibraryLight(self, path):
        self._record_load("LoadLibraryLight", path)

    def LoadLibraryPose(self, path):
        self._record_load("LoadLibraryPose", path)

    def LoadLibraryProp(self, path):
        _check_string(path, "path")
        _record("LoadLibraryProp", (path,))
        self._add_loaded_actor(path)

    def SaveLibraryCamera(self, path, multiFrame=_UNSET, startFrame=_UNSET, endFrame=_UNSET):
        self._save_frames("SaveLibraryCamera", path, multiFrame, startFrame, endFrame)

    def SaveLibraryFace(self, path, multiFrame=_UNSET, startFrame=_UNSET, endFrame=_UNSET):
        self._save_frames("SaveLibraryFace", path, multiFrame, startFrame, endFrame)

    def SaveLibraryFigure(self, path):
        self._save_one("SaveLibraryFigure", path)

    def SaveLibraryHair(self, path):
        self._save_one("SaveLibraryHair", path)

    def SaveLibraryHand(self, path, multiFrame=_UNSET, startFrame=_UNSET, endFrame=_UNSET):
        self._save_frames("SaveLibraryHand", path, multiFrame, startFrame, endFrame)

    def SaveLibraryLight(self, path, multiFrame=_UNSET, startFrame=_UNSET, endFrame=_UNSET):
        self._save_frames("SaveLibraryLight", path, multiFrame, startFrame, endFrame)

    def SaveLibraryPose(self, path, includeMorphTargets=_UNSET, multiFrame=_UNSET, startFrame=_UNSET, endFrame=_UNSET):
        _check_string(path, "path")
        for name, value in (("includeMorphTargets", includeMorphTargets), ("multiFrame", multiFrame),
                            ("startFrame", startFrame), ("endFrame", endFrame)):
            if value is not _UNSET:
                _check_int(value, name)
        _record("SaveLibraryPose",
                _given(path, includeMorphTargets, multiFrame, startFrame, endFrame))
        _write(path, "fake library file")

    def SaveLibraryPreview(self, path):
        self._save_one("SaveLibraryPreview", path)

    def SaveLibraryProp(self, path):
        self._save_one("SaveLibraryProp", path)

    def SelectActor(self, actor):
        self._current_actor = actor
        if actor.IsBodyPart():
            for f in self._figures:
                if actor in f.Actors():
                    self._current_figure = f
                    break

    def SelectFigure(self, figure):
        self._current_figure = figure
        # A guess: Poser's rule for the current actor here is unsettled.
        # Probes 8, 9 and 11 saw the current actor stay on a prop
        # (SkullcapFem) after SelectFigure; see Selection's moduledoc.
        actors = figure.Actors()
        if self._current_actor not in actors:
            self._current_actor = actors[0] if actors else None

    def _add_loaded_actor(self, path):
        import fake_poser
        if not os.path.isfile(path):
            return None
        name = os.path.splitext(os.path.basename(path))[0]
        taken = set(a.InternalName() for a in self._actors)
        n = 1
        while "%s:%d" % (name, n) in taken:
            n += 1
        actor = fake_poser.ActorType(name, internal="%s:%d" % (name, n),
                                     scene_frame=self.Frame, body_part=False)
        actor._scene = self
        self._actors.append(actor)
        self._current_actor = actor
        return actor

    def _init_library(self):
        self._current_figure = self._figures[0]
        self._current_actor = self._figures[0].Actors()[0]

    def _record_load(self, name, path):
        _check_string(path, "path")
        _record(name, (path,))

    def _save_frames(self, name, path, multi_frame, start_frame, end_frame):
        _check_string(path, "path")
        for label, value in (("multiFrame", multi_frame), ("startFrame", start_frame),
                             ("endFrame", end_frame)):
            if value is not _UNSET:
                _check_int(value, label)
        _record(name, _given(path, multi_frame, start_frame, end_frame))
        _write(path, "fake library file")

    def _save_one(self, name, path):
        _check_string(path, "path")
        _record(name, (path,))
        _write(path, "fake library file")


def install(mod):
    """Add the library calls to the fake `poser` module `mod`."""
    del _calls[:]
    _mod[:] = [mod]

    def ContentRootLocation():
        return LIBRARIES[0]

    def FakeClearSelection():
        scene = mod.Scene()
        scene._current_figure = scene._current_actor = None

    def FakeLibraryCalls():
        return list(_calls)

    def Libraries():
        return list(LIBRARIES)

    mod.ContentRootLocation, mod.FakeClearSelection = ContentRootLocation, FakeClearSelection
    mod.FakeLibraryCalls, mod.Libraries = FakeLibraryCalls, Libraries


def _given(path, *optional):
    """The path and the optional arguments the caller gave, none filled in."""
    return (path,) + tuple(v for v in optional if v is not _UNSET)


def _check_int(value, name):
    if isinstance(value, bool) or not isinstance(value, int):
        raise TypeError("%s takes an int" % name)


def _check_string(value, name):
    if not isinstance(value, (str, type(u""))):
        raise TypeError("%s takes a string" % name)


def _record(name, args):
    scene = _mod[0].Scene()
    figure, actor = scene._current_figure, scene._current_actor
    _calls.append((name, args, None if figure is None else figure.InternalName(),
                   None if actor is None else actor.InternalName()))


def _write(path, text):
    with open(path, "w") as f:
        f.write(text)
    with open(os.path.splitext(path)[0] + ".png", "wb") as f:
        f.write(b"fake png")
