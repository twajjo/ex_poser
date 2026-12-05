import os
import shutil
import tempfile
import unittest

import fake_poser


class FakeLibraryTest(unittest.TestCase):
    def setUp(self):
        self.poser = fake_poser.install()
        self.scene = self.poser.Scene()
        self.folder = tempfile.mkdtemp(prefix="ex_poser_fake_library_test_")

    def tearDown(self):
        shutil.rmtree(self.folder, True)

    def test_current_set_at_start(self):
        figure = self.scene.Figures()[0]
        self.assertIs(self.scene.CurrentFigure(), figure)
        self.assertIs(self.scene.CurrentActor(), figure.Actors()[0])

    def test_fake_clear_selection(self):
        self.poser.FakeClearSelection()
        self.assertIsNone(self.scene.CurrentFigure())
        self.assertIsNone(self.scene.CurrentActor())

    def test_fake_library_calls_record_current(self):
        path = self.file("a.pz2")
        self.scene.LoadLibraryPose(path)
        self.poser.FakeClearSelection()
        self.scene.LoadLibraryHand(path, 1)
        self.assertEqual(self.poser.FakeLibraryCalls(), [
            ("LoadLibraryPose", (path,), "figure 1", "hip"),
            ("LoadLibraryHand", (path, 1), None, None)])

    def test_libraries_and_content_root(self):
        libraries = self.poser.Libraries()
        self.assertEqual(len(libraries), 2)
        self.assertTrue(all(isinstance(l, str) for l in libraries))
        self.assertEqual(self.poser.ContentRootLocation(), libraries[0])

    def test_load_figure_adds_and_selects(self):
        self.scene.LoadLibraryFigure(self.file("f.cr2"))
        figure = self.scene.CurrentFigure()
        self.assertEqual((figure.Name(), figure.InternalName()), ("Figure 3", "figure 3"))
        self.assertEqual(len(self.scene.Figures()), 3)
        hip = figure.Actors()[0]
        self.assertEqual((hip.Name(), hip.InternalName(), hip.IsBodyPart()), ("hip", "hip:3", 1))
        self.assertIs(self.scene.CurrentActor(), hip)
        self.assertIs(self.scene.ActorByInternalName("hip:3"), hip)
        self.scene.LoadLibraryFigure(self.file("f.cr2"))
        self.assertEqual(self.scene.CurrentFigure().InternalName(), "figure 4")

    def test_load_hair_parent_is_current_figure(self):
        figure = self.scene.CurrentFigure()
        self.scene.LoadLibraryHair(self.file("Mane.hr2"))
        hair = self.scene.CurrentActor()
        self.assertEqual((hair.Name(), hair.IsBodyPart()), ("Mane", 0))
        self.assertIs(hair.Parent(), figure.Actors()[0])
        self.assertIsNone(self.scene.Actors()[0].Parent())

    def test_load_hair_without_current_figure_has_no_parent(self):
        self.poser.FakeClearSelection()
        self.scene.LoadLibraryHair(self.file("Mane.hr2"))
        hair = self.scene.CurrentActor()
        self.assertEqual(hair.Name(), "Mane")
        self.assertIsNone(hair.Parent())
        self.assertIsNone(self.scene.CurrentFigure())

    def test_load_missing_file_changes_nothing(self):
        figure, actor = self.scene.CurrentFigure(), self.scene.CurrentActor()
        actors, figures = self.scene.Actors(), self.scene.Figures()
        missing = os.path.join(self.folder, "missing.cr2")
        for load in (self.scene.LoadLibraryFigure, self.scene.LoadLibraryProp,
                     self.scene.LoadLibraryHair):
            load(missing)
        self.assertEqual(self.scene.Actors(), actors)
        self.assertEqual(self.scene.Figures(), figures)
        self.assertIs(self.scene.CurrentFigure(), figure)
        self.assertIs(self.scene.CurrentActor(), actor)
        self.assertEqual(len(self.poser.FakeLibraryCalls()), 3)

    def test_load_prop_adds_and_selects(self):
        self.scene.LoadLibraryProp(self.file("Cube.pp2"))
        self.scene.LoadLibraryProp(self.file("Cube.pp2"))
        prop = self.scene.CurrentActor()
        self.assertEqual((prop.Name(), prop.InternalName(), prop.IsBodyPart()), ("Cube", "Cube:2", 0))
        self.assertIs(self.scene.ActorByInternalName("Cube:1").Parent(), None)
        self.assertIs(self.scene.ActorByInternalName("Cube:2"), prop)
        self.assertEqual(self.scene.CurrentFigure().InternalName(), "figure 1")

    def test_material_collection_saves_selected_only(self):
        actor = self.scene.Actors()[0]
        skin = actor.Materials()[0]
        skin.SetSelected(1)
        path = os.path.join(self.folder, "a.mc6")
        actor.LoadMaterialCollection(path)
        actor.SaveMaterialCollection(path)
        with open(path) as f:
            self.assertEqual(f.read(), "Skin\n")
        self.assertTrue(os.path.exists(os.path.join(self.folder, "a.png")))
        skin.SetSelected(0)
        actor.SaveMaterialCollection(path)
        with open(path) as f:
            self.assertEqual(f.read(), "")
        self.assertEqual([c[0] for c in self.poser.FakeLibraryCalls()],
                         ["LoadMaterialCollection", "SaveMaterialCollection", "SaveMaterialCollection"])

    def test_other_loads_record_only(self):
        path = self.file("x.p2")
        actors = self.scene.Actors()
        self.scene.LoadLibraryPose(path)
        self.scene.LoadLibraryHand(path)
        self.scene.LoadLibraryFace(path)
        self.scene.LoadLibraryLight(path)
        self.scene.LoadLibraryCamera(path)
        self.scene.Actors()[0].Materials()[0].LoadMaterialSet(path)
        self.assertEqual([c[0] for c in self.poser.FakeLibraryCalls()], [
            "LoadLibraryPose", "LoadLibraryHand", "LoadLibraryFace", "LoadLibraryLight",
            "LoadLibraryCamera", "LoadMaterialSet"])
        self.assertEqual(self.poser.FakeLibraryCalls()[1][1], (path,))
        self.assertEqual(self.scene.Actors(), actors)

    def test_saves_write_file_and_png(self):
        s = self.scene
        calls = [(s.SaveLibraryFigure, ()), (s.SaveLibraryHair, ()), (s.SaveLibraryProp, ()),
                 (s.SaveLibraryPreview, ()), (s.SaveLibraryHand, (1, 2, 3)),
                 (s.SaveLibraryFace, ()), (s.SaveLibraryLight, (0, 0, 0)),
                 (s.SaveLibraryCamera, (0,)), (s.SaveLibraryPose, ()),
                 (s.SaveLibraryPose, (1, 1, 2, 3))]
        for i, (save, extra) in enumerate(calls):
            path = os.path.join(self.folder, "s%d.xx" % i)
            save(path, *extra)
            self.assertTrue(os.path.isfile(path))
            self.assertTrue(os.path.isfile(os.path.join(self.folder, "s%d.png" % i)))
        material = s.Actors()[0].Materials()[0]
        material.SaveMaterialSet(os.path.join(self.folder, "m.mt5"))
        self.assertTrue(os.path.isfile(os.path.join(self.folder, "m.png")))
        recorded = [(c[0], c[1][1:]) for c in self.poser.FakeLibraryCalls()]
        self.assertEqual(recorded, [
            ("SaveLibraryFigure", ()), ("SaveLibraryHair", ()), ("SaveLibraryProp", ()),
            ("SaveLibraryPreview", ()), ("SaveLibraryHand", (1, 2, 3)),
            ("SaveLibraryFace", ()), ("SaveLibraryLight", (0, 0, 0)),
            ("SaveLibraryCamera", (0,)), ("SaveLibraryPose", ()),
            ("SaveLibraryPose", (1, 1, 2, 3)),
            ("SaveMaterialSet", ())])
        self.assertEqual(self.poser.FakeLibraryCalls()[0][1],
                         (os.path.join(self.folder, "s0.xx"),))

    def test_select_actor_body_part_selects_figure(self):
        head = self.scene.Figures()[1].Actors()[0]
        self.scene.SelectActor(head)
        self.assertIs(self.scene.CurrentActor(), head)
        self.assertEqual(self.scene.CurrentFigure().InternalName(), "figure 2")
        self.scene.SelectActor(self.scene.ActorByInternalName("ball"))
        self.assertEqual(self.scene.CurrentFigure().InternalName(), "figure 2")

    def test_select_figure_keeps_own_actor(self):
        first, second = self.scene.Figures()
        chest = first.Actors()[1]
        self.scene.SelectActor(chest)
        self.scene.SelectFigure(first)
        self.assertIs(self.scene.CurrentActor(), chest)
        self.scene.SelectFigure(second)
        self.assertIs(self.scene.CurrentActor(), second.Actors()[0])
        self.assertIs(self.scene.CurrentFigure(), second)

    def test_type_errors(self):
        s = self.scene
        for call in (lambda: s.LoadLibraryFigure(1), lambda: s.LoadLibraryHand("a", "x"),
                     lambda: s.LoadLibraryHand("a", True), lambda: s.SaveLibraryFigure(None),
                     lambda: s.SaveLibraryHand("a", 1.5), lambda: s.SaveLibraryPose("a", 0, 0, "1"),
                     lambda: s.Actors()[0].SaveMaterialCollection(3),
                     lambda: s.Actors()[0].Materials()[0].LoadMaterialSet(3)):
            with self.assertRaises(TypeError):
                call()
        self.assertEqual(self.poser.FakeLibraryCalls(), [])

    def file(self, name):
        path = os.path.join(self.folder, name)
        with open(path, "w") as f:
            f.write("x")
        return path


if __name__ == "__main__":
    unittest.main()
