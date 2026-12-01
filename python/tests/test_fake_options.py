import json
import os
import unittest

import fake_poser

API = os.path.join(os.path.dirname(__file__), "..", "..", "priv", "poser_api.json")
NOT_KEYS = {"Devices", "ExtraOutput", "LoadPreset", "SavePreset"}
# Getters that fail in Poser, so the fake fails too (3c-2 findings).
UNREADABLE = {"TextureCacheSize"}
SAMPLE = {"IntType": 5, "FloatType": 1.5, "BoolType": 1, "StringType": "x"}


def _getters(class_name):
    """{getter name: return type} for each getter with a Set<Getter> in Poser's API."""
    with open(API) as f:
        api = json.load(f)
    methods = api["classes"][class_name]["methods"]
    names = {m["name"] for m in methods}
    out = {}
    for m in methods:
        name = m["name"]
        if name in NOT_KEYS or name.startswith("Set") or "Set" + name not in names:
            continue
        signature = m["doc"].splitlines()[-1]
        out[name] = signature[1:signature.index(">")]
    return out


class FakeOptionsTest(unittest.TestCase):
    def setUp(self):
        self.poser = fake_poser.install()
        self.scene = self.poser.Scene()
        self.ff = self.scene.CurrentFireFlyOptions()
        self.sf = self.scene.CurrentSuperFlyOptions()

    def test_class_names(self):
        self.assertEqual(type(self.ff).__name__, "TempestOptionsType")
        self.assertEqual(type(self.sf).__name__, "SuperFlyOptionsType")

    def test_defaults(self):
        self.assertEqual(self.ff.PixelSamples(), 3)
        self.assertEqual(self.ff.Gamma(), 2.2)
        self.assertEqual(self.ff.RayAccelerator(), 0)
        self.assertEqual(self.ff.TextureCacheCompression(), 0)
        self.assertEqual(self.ff.Hider(), 0)
        self.assertEqual(self.sf.PixelSamples(), 10)
        self.assertEqual(self.sf.Device(), "CPU")
        self.assertEqual(self.sf.DepthOfField(), 0)
        self.assertEqual(self.sf.ClampDirectSamples(), 0.0)

    def test_every_api_pair_exists(self):
        self.assertEqual(len(_getters("TempestOptionsType")), 44)
        self.assertEqual(len(_getters("SuperFlyOptionsType")), 28)

    def test_round_trip(self):
        for obj, class_name in ((self.ff, "TempestOptionsType"), (self.sf, "SuperFlyOptionsType")):
            for getter, kind in _getters(class_name).items():
                if getter in UNREADABLE:
                    continue
                getattr(obj, "Set" + getter)(SAMPLE[kind])
                self.assertEqual(getattr(obj, getter)(), SAMPLE[kind], getter)

    def test_texture_cache_size_is_unreadable(self):
        self.ff.SetTextureCacheSize(1024)
        self.assertRaises(SystemError, self.ff.TextureCacheSize)
        self.assertEqual(self.ff.FakeTextureCacheSize(), 1024)

    def test_type_errors(self):
        for call in (lambda: self.ff.SetPixelSamples(True), lambda: self.ff.SetPixelSamples(1.5),
                     lambda: self.ff.SetGamma("2"), lambda: self.sf.SetDepthOfField("1"),
                     lambda: self.sf.SetDevice(3), lambda: self.ff.SetHider(None)):
            self.assertRaises(TypeError, call)

    def test_flag_setter_takes_bool(self):
        # Poser's "BoolType" flags read back as 0 or 1 (findings, probe 6).
        self.sf.SetDepthOfField(True)
        self.assertEqual(self.sf.DepthOfField(), 1)
        self.assertIs(type(self.sf.DepthOfField()), int)
        self.sf.SetDepthOfField(False)
        self.assertEqual(self.sf.DepthOfField(), 0)

    def test_float_setter_takes_int(self):
        self.ff.SetGamma(2)
        self.assertEqual(self.ff.Gamma(), 2.0)
        self.assertIsInstance(self.ff.Gamma(), float)

    def test_hider_int_or_str(self):
        self.ff.SetHider(1)
        self.assertEqual(self.ff.Hider(), 1)
        self.ff.SetHider("raytrace")
        self.assertEqual(self.ff.Hider(), "raytrace")

    def test_devices(self):
        self.assertEqual(self.sf.Devices(), ["CPU"])

    def test_preset_round_trip(self):
        self.ff.SetPixelSamples(6)
        self.ff.SavePreset("C:/presets/final.prp")
        self.ff.SetPixelSamples(2)
        self.ff.LoadPreset("C:/presets/final.prp")
        self.assertEqual(self.ff.PixelSamples(), 6)

    def test_load_unknown_preset_raises(self):
        self.assertRaises(IOError, self.ff.LoadPreset, "C:/presets/none.prp")

    def test_scene_returns_same_instance(self):
        self.assertIs(self.scene.CurrentFireFlyOptions(), self.ff)
        self.assertIs(self.scene.CurrentSuperFlyOptions(), self.sf)


if __name__ == "__main__":
    unittest.main()
