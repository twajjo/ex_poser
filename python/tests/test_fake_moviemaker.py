import os
import shutil
import tempfile
import unittest

import fake_poser


class FakeMovieMakerTest(unittest.TestCase):
    def setUp(self):
        self.scene = fake_poser.install().Scene()
        self.mm = self.scene.MovieMaker()

    def test_class_name(self):
        self.assertEqual(type(self.mm).__name__, "MovieMakerType")

    def test_defaults(self):
        # As probe 0 read them in Poser.
        self.assertEqual(self.mm.Antialias(), 1)
        self.assertEqual(self.mm.FrameOptions(), (30, 1))
        self.assertEqual(self.mm.MotionBlur(), (0, 0.5))
        self.assertEqual(self.mm.MovieFormat(), 0)
        self.assertEqual(self.mm.MovieRenderer(), 0)
        self.assertEqual((self.mm.OutputStartFrame(), self.mm.OutputEndFrame()), (0, 29))
        self.assertEqual(self.mm.GetAutoDeleteFrames(), 1)
        self.assertEqual(self.mm.GetAutoMakeMovie(), 1)
        self.assertEqual(self.mm.GetAutoOpenFolder(), 0)
        self.assertEqual(self.mm.GetAutoPlayMovie(), 1)

    def test_auto_flag_takes_bool_and_reads_int(self):
        self.mm.SetAutoMakeMovie(False)
        self.assertEqual(self.mm.GetAutoMakeMovie(), 0)
        self.assertIs(type(self.mm.GetAutoMakeMovie()), int)

    def test_frame_options_round_trip(self):
        self.mm.SetFrameOptions(24, 2)
        self.assertEqual(self.mm.FrameOptions(), (24, 2))

    def test_int_settings_round_trip(self):
        for name in ("MovieFormat", "MovieRenderer", "OutputEndFrame", "OutputStartFrame"):
            getattr(self.mm, "Set" + name)(3)
            self.assertEqual(getattr(self.mm, name)(), 3, name)

    def test_motion_blur_off_keeps_the_amount(self):
        # Probe 1: SetMotionBlur(0, amount) turns blur off and ignores the amount.
        self.mm.SetMotionBlur(1, 0.25)
        self.mm.SetMotionBlur(0, 0.5)
        self.assertEqual(self.mm.MotionBlur(), (0, 0.25))

    def test_output_formats(self):
        self.assertEqual(len(self.mm.OutputFormats()), 14)
        self.assertEqual(self.mm.OutputFormats()[0], "MP4 (H.264-AAC)")

    def test_output_res_scale_is_stored(self):
        self.mm.SetOutputResScale(0.5)
        self.assertEqual(self.mm.FakeOutputResScale(), 0.5)

    def test_render_images_writes_frames_numbered_from_1(self):
        # Probe 2: API frames 0 and 1 became _0001 and _0002.
        folder = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, folder)
        self.mm.SetOutputEndFrame(1)
        path = os.path.join(folder, "shot_0000.png")
        self.assertEqual(self.mm.RenderImages(path), 1)
        self.assertEqual(sorted(os.listdir(folder)), ["shot_0001.png", "shot_0002.png"])
        self.assertEqual(self.mm.FakeLastRenderImages(), (path,))

    def test_settings_stay_with_the_scene(self):
        self.mm.SetOutputEndFrame(1)
        self.assertEqual(self.scene.MovieMaker().OutputEndFrame(), 1)

    def test_type_errors(self):
        for call in (lambda: self.mm.SetMovieFormat("0"), lambda: self.mm.SetOutputEndFrame(1.5),
                     lambda: self.mm.SetFrameOptions(24, "2"), lambda: self.mm.SetMotionBlur(1, "x"),
                     lambda: self.mm.SetOutputResScale("1"), lambda: self.mm.RenderImages(1),
                     lambda: self.mm.RenderImages("a_0000.jpg", "high")):
            self.assertRaises(TypeError, call)


if __name__ == "__main__":
    unittest.main()
