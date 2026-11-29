import unittest

import fake_poser


class FakeRenderTest(unittest.TestCase):
    def setUp(self):
        self.poser = fake_poser.install()
        self.scene = self.poser.Scene()

    def test_defaults(self):
        s = self.scene
        self.assertEqual(s.CurrentRenderEngine(), 1)
        self.assertEqual(s.OutputRes(), (640, 480))
        self.assertEqual(s.OutputRange(), (0, 29))
        self.assertEqual(s.Resolution(), 72.0)
        self.assertEqual(s.FakeResolutionUnit(), 0)
        self.assertEqual(s.ResolutionScale(), 0)
        self.assertEqual(s.RenderDimAutoscale(), 0)
        self.assertEqual(s.RenderOverType(), 0)
        self.assertEqual(s.RenderAntiAliased(), 1)
        self.assertEqual(s.RenderBumpMaps(), 1)
        self.assertEqual(s.RenderCastShadows(), 1)
        self.assertEqual(s.RenderIgnoreShaderTrees(), 0)
        self.assertEqual(s.RenderOnBGColor(), 1)
        self.assertEqual(s.RenderOnBGPict(), 0)
        self.assertEqual(s.RenderOnBlack(), 0)
        self.assertEqual(s.RenderTextureMaps(), 1)
        self.assertEqual(s.RenderToNewWindow(), 0)
        self.assertEqual(s.GroundShadows(), 1)
        for getter in (s.BackgroundColor, s.ForegroundColor, s.GroundColor, s.ShadowColor):
            self.assertEqual(getter(), (0.5, 0.5, 0.5))
        self.assertEqual(s.BackgroundImage(), "")
        self.assertEqual(s.BackgroundMovie(), "")

    def test_round_trip(self):
        s = self.scene
        ints = ["RenderAntiAliased", "RenderBumpMaps", "RenderCastShadows", "RenderDimAutoscale",
                "RenderIgnoreShaderTrees", "RenderOnBGColor", "RenderOnBGPict", "RenderOnBlack",
                "RenderOverType", "RenderTextureMaps", "RenderToNewWindow", "GroundShadows",
                "ResolutionScale", "CurrentRenderEngine"]
        for i, name in enumerate(ints):
            getattr(s, "Set" + name)(i + 2)
            self.assertEqual(getattr(s, name)(), i + 2, name)
        for i, name in enumerate(["BackgroundColor", "ForegroundColor", "GroundColor", "ShadowColor"]):
            getattr(s, "Set" + name)(0.1 * i, 0.2, 1)
            self.assertEqual(getattr(s, name)(), (0.1 * i, 0.2, 1.0), name)
        for name in ["OutputRange", "OutputRes"]:
            getattr(s, "Set" + name)(3, 7)
            self.assertEqual(getattr(s, name)(), (3, 7), name)
        for name in ["BackgroundImage", "BackgroundMovie"]:
            getattr(s, "Set" + name)("/tmp/" + name)
            self.assertEqual(getattr(s, name)(), "/tmp/" + name, name)
        s.SetResolution(150)
        self.assertEqual(s.Resolution(), 150.0)

    def test_on_defaults_to_1(self):
        self.scene.SetRenderOnBlack()
        self.assertEqual(self.scene.RenderOnBlack(), 1)

    def test_resolution_unit(self):
        self.scene.SetResolution(2.0, 1)
        self.assertEqual(self.scene.Resolution(), 2.0)
        self.assertEqual(self.scene.FakeResolutionUnit(), 1)

    def test_type_errors(self):
        s = self.scene
        self.assertRaises(TypeError, s.SetRenderOnBlack, None)
        self.assertRaises(TypeError, s.SetRenderOverType, "1")
        self.assertRaises(TypeError, s.SetBackgroundColor, "a", 0, 0)
        self.assertRaises(TypeError, s.SetOutputRes, 1920.0, 1080)
        self.assertRaises(TypeError, s.SetBackgroundImage, None)
        self.assertRaises(TypeError, s.SetResolution, "72")
        self.assertRaises(TypeError, s.SetResolution, 72.0, "cm")

    def test_fake_none_getters(self):
        s = self.scene
        s.SetFakeNoneGetters(1)
        self.assertIsNone(s.RenderCastShadows())
        self.assertIsNone(s.RenderIgnoreShaderTrees())
        self.assertIsNone(s.GroundShadows())
        self.assertEqual(s.RenderAntiAliased(), 1)
        s.SetFakeNoneGetters(0)
        self.assertEqual(s.RenderCastShadows(), 1)


if __name__ == "__main__":
    unittest.main()
