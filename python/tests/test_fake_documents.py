import os
import shutil
import tempfile
import unittest

import fake_poser


class FakeDocumentsTest(unittest.TestCase):
    def setUp(self):
        self.poser = fake_poser.install()
        self.new_scene_calls = []
        self.poser.on_new_scene = lambda: self.new_scene_calls.append(True)
        self.folder = tempfile.mkdtemp(prefix="ex_poser_fake_documents_test_")

    def tearDown(self):
        shutil.rmtree(self.folder, True)

    def test_close_replaces_scene(self):
        path = self.saved_path("a.pz3")
        old = self.poser.Scene()
        self.assertIsNone(self.poser.CloseDocument(1))
        self.assertIsNot(self.poser.Scene(), old)
        self.assertIsNone(self.poser.Scene().DocumentPath())
        self.assertTrue(os.path.exists(path))
        self.assertEqual(len(self.new_scene_calls), 1)

    def test_document_path_none_at_start(self):
        self.assertIsNone(self.poser.Scene().DocumentPath())

    def test_fake_document_calls_in_order(self):
        path = self.saved_path("a.pz3")
        self.poser.OpenDocument(path)
        self.poser.CloseDocument(1)
        self.poser.NewDocument()
        self.poser.RevertDocument()
        self.assertEqual(self.poser.FakeDocumentCalls(), [
            ("SaveDocument", (path,)),
            ("OpenDocument", (path,)),
            ("CloseDocument", (1,)),
            ("NewDocument", ()),
            ("RevertDocument", ()),
        ])

    def test_new_replaces_scene(self):
        old = self.poser.Scene()
        self.assertIsNone(self.poser.NewDocument())
        self.assertIsNot(self.poser.Scene(), old)
        self.assertIsNone(self.poser.Scene().DocumentPath())
        self.assertEqual(len(self.new_scene_calls), 1)

    def test_open_missing_file_raises(self):
        old = self.poser.Scene()
        with self.assertRaises(IOError):
            self.poser.OpenDocument(os.path.join(self.folder, "missing.pz3"))
        self.assertIs(self.poser.Scene(), old)
        self.assertEqual(self.new_scene_calls, [])

    def test_open_sets_path(self):
        path = self.saved_path("a.pz3")
        old = self.poser.Scene()
        self.assertIsNone(self.poser.OpenDocument(path))
        self.assertIsNot(self.poser.Scene(), old)
        self.assertEqual(self.poser.Scene().DocumentPath(), path)
        self.assertEqual(len(self.new_scene_calls), 1)

    def test_revert_never_saved_does_nothing(self):
        old = self.poser.Scene()
        self.assertIsNone(self.poser.RevertDocument())
        self.assertIs(self.poser.Scene(), old)
        self.assertEqual(self.new_scene_calls, [])

    def test_revert_saved_reloads(self):
        path = self.saved_path("a.pz3")
        old = self.poser.Scene()
        self.assertIsNone(self.poser.RevertDocument())
        self.assertIsNot(self.poser.Scene(), old)
        self.assertEqual(self.poser.Scene().DocumentPath(), path)
        self.assertEqual(len(self.new_scene_calls), 1)

    def test_save_as_sets_path_and_writes(self):
        path = os.path.join(self.folder, "a.pz3")
        scene = self.poser.Scene()
        self.assertIsNone(self.poser.SaveDocument(path))
        self.assertTrue(os.path.exists(path))
        self.assertIs(self.poser.Scene(), scene)
        self.assertEqual(scene.DocumentPath(), path)
        self.assertIsNone(self.poser.SaveDocument())
        self.assertEqual(self.new_scene_calls, [])

    def test_save_never_saved_raises(self):
        with self.assertRaises(self.poser.error) as raised:
            self.poser.SaveDocument()
        self.assertEqual(str(raised.exception),
                         "Document has no associated file - try providing a file name.")

    def test_type_errors(self):
        for call in (lambda: self.poser.OpenDocument(1),
                     lambda: self.poser.SaveDocument(1),
                     lambda: self.poser.CloseDocument("1"),
                     lambda: self.poser.CloseDocument(1.0)):
            with self.assertRaises(TypeError):
                call()

    def saved_path(self, name):
        path = os.path.join(self.folder, name)
        self.poser.SaveDocument(path)
        return path
