import os
import shutil
import tempfile
import unittest

import fake_poser


class FakeImExportTest(unittest.TestCase):
    def setUp(self):
        self.poser = fake_poser.install()
        self.scene = self.poser.Scene()
        self.im = self.scene.ImExporter()
        self.folder = tempfile.mkdtemp(prefix="ex_poser_fake_imexport_test_")

    def tearDown(self):
        shutil.rmtree(self.folder, True)

    def test_bad_plugin_and_options_raise_type_error(self):
        path = self.file("a.obj")
        with self.assertRaises(TypeError):
            self.im.ImportOptions("obj", 1)
        with self.assertRaises(TypeError):
            self.im.Import("obj", 1, path)
        with self.assertRaises(TypeError):
            self.im.Import("obj", None, path, [1])
        with self.assertRaises(TypeError):
            self.im.Export("obj", None, path, "x")
        with self.assertRaises(TypeError):
            self.im.Import(1, None, path)
        with self.assertRaises(TypeError):
            self.im.Import("obj", None, 1)
        with self.assertRaises(TypeError):
            self.im.Import("zzz", None, 1)
        with self.assertRaises(TypeError):
            self.im.Export("zzz", None, path, "x")

    def test_export_options_and_names(self):
        options = self.im.ExportOptions("obj", None)
        self.assertEqual(options, {21: 100.0, 24: 1})
        options[21] = 5.0
        self.assertEqual(self.im.ExportOptions("obj", None), {21: 100.0, 24: 1})
        self.assertEqual(self.im.ExportOptionString("obj", None, 21), "Percent scale")
        self.assertEqual(self.im.ExportOptionString("obj", None, 24),
                         "Include body names in polygon groups")

    def test_export_writes_one_file_and_records(self):
        path = os.path.join(self.folder, "out.obj")
        self.assertIsNone(self.im.Export("obj", None, path))
        self.assertTrue(os.path.isfile(path))
        self.assertEqual(os.listdir(self.folder), ["out.obj"])
        self.assertEqual(self.poser.FakeImExportCalls(), [("Export", ("obj", None, path))])

    def test_import_adds_current_actor_and_records(self):
        path = self.file("chair.obj")
        self.assertIsNone(self.im.Import("obj", None, path))
        actor = self.scene.CurrentActor()
        self.assertEqual(actor.InternalName(), "chair:1")
        self.assertIn(actor, self.scene.Actors())
        self.assertEqual(self.poser.FakeImExportCalls(), [("Import", ("obj", None, path))])

    def test_import_missing_file_raises_and_adds_nothing(self):
        before = len(self.scene.Actors())
        path = os.path.join(self.folder, "none.obj")
        with self.assertRaises(self.poser.error) as caught:
            self.im.Import("obj", None, path)
        self.assertEqual(str(caught.exception), "Error importing file")
        self.assertEqual(len(self.scene.Actors()), before)
        self.assertEqual(self.poser.FakeImExportCalls(), [("Import", ("obj", None, path))])

    def test_import_options_and_names(self):
        options = self.im.ImportOptions("obj", None)
        self.assertEqual(options, {0: 1, 1: 0, 4: 0.0, 5: 0.0, 6: 0.0})
        options[0] = 9
        self.assertEqual(self.im.ImportOptions("obj", None)[0], 1)
        names = dict((k, self.im.ImportOptionString("obj", None, k)) for k in (0, 1, 4, 5, 6))
        self.assertEqual(names, {0: "Centered", 1: "Place on floor", 4: "OffsetX",
                                 5: "OffsetY", 6: "OffsetZ"})

    def test_import_with_options_records_dict(self):
        class Opts(dict):
            pass

        path = self.file("chair.obj")
        self.im.Import("obj", "plug", path, Opts({0: 0}))
        calls = self.poser.FakeImExportCalls()
        self.assertEqual(calls, [("Import", ("obj", "plug", path, {0: 0}))])
        self.assertIs(type(calls[0][1][3]), dict)

    def test_other_suffix_raises_on_all_methods(self):
        path = self.file("a.fbx")
        calls = [
            lambda: self.im.ImportOptions("fbx", None),
            lambda: self.im.ExportOptions("fbx", None),
            lambda: self.im.ImportOptionString("fbx", None, 0),
            lambda: self.im.ExportOptionString("fbx", None, 21),
            lambda: self.im.Import("fbx", None, path),
            lambda: self.im.Export("fbx", None, path),
        ]
        for call in calls:
            with self.assertRaises(self.poser.error) as caught:
                call()
            self.assertEqual(str(caught.exception), "File suffix string is unrecognized")

    def test_unknown_key_raises(self):
        with self.assertRaises(self.poser.error):
            self.im.ImportOptionString("obj", None, 21)
        with self.assertRaises(self.poser.error):
            self.im.ExportOptionString("obj", None, 0)

    def file(self, name):
        path = os.path.join(self.folder, name)
        with open(path, "w") as f:
            f.write("x")
        return path


if __name__ == "__main__":
    unittest.main()
