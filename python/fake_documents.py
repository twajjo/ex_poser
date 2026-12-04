"""Fake Poser documents: the module's document calls and the scene's DocumentPath().

SceneType mixes in Document, so the handle table and the strict policy see
DocumentPath on SceneType, as they would inside Poser.

install(mod, replace_scene) adds the document calls to the fake `poser` module.
replace_scene(path) makes a new scene with that document path, as opening a
file in Poser does. FakeDocumentCalls() is fake only: it lists every document
call so far as (name, args) tuples, in order.
"""

import os

NO_FILE = "Document has no associated file - try providing a file name."


class Document(object):
    def DocumentPath(self):
        return self._document_path


def install(mod, replace_scene):
    """Add the document calls to the fake `poser` module `mod`."""
    calls = []

    def CloseDocument(discard=0):
        _check_int(discard, "discard")
        calls.append(("CloseDocument", (discard,)))
        replace_scene(None)

    def FakeDocumentCalls():
        return list(calls)

    def NewDocument():
        calls.append(("NewDocument", ()))
        replace_scene(None)

    def OpenDocument(path):
        _check_string(path, "path")
        calls.append(("OpenDocument", (path,)))
        if not os.path.isfile(path):
            raise IOError("No such file: %s" % path)
        replace_scene(path)

    def RevertDocument():
        calls.append(("RevertDocument", ()))
        path = mod.Scene().DocumentPath()
        if path is not None:
            replace_scene(path)

    def SaveDocument(path=None):
        if path is not None:
            _check_string(path, "path")
        calls.append(("SaveDocument", () if path is None else (path,)))
        scene = mod.Scene()
        if path is None:
            path = scene.DocumentPath()
            if path is None:
                raise mod.error(NO_FILE)
        with open(path, "wb") as f:
            f.write(b"fake pz3")
        scene._document_path = path

    mod.CloseDocument, mod.FakeDocumentCalls = CloseDocument, FakeDocumentCalls
    mod.NewDocument, mod.OpenDocument = NewDocument, OpenDocument
    mod.RevertDocument, mod.SaveDocument = RevertDocument, SaveDocument


def _check_int(value, name):
    if isinstance(value, bool) or not isinstance(value, int):
        raise TypeError("%s takes an int" % name)


def _check_string(value, name):
    if not isinstance(value, (str, type(u""))):
        raise TypeError("%s takes a string" % name)
