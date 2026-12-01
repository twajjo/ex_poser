import os
import shutil
import tempfile
import unittest

from ex_poser_bridge import files


class FilesTest(unittest.TestCase):
    def setUp(self):
        self.base = tempfile.mkdtemp()
        self.folder = os.path.join(self.base, "cache")
        os.mkdir(self.folder)
        os.mkdir(os.path.join(self.folder, "sub"))
        _write(os.path.join(self.folder, "b.exr"), b"0123456789")
        _write(os.path.join(self.folder, "a.exr"), b"abc")
        _write(os.path.join(self.folder, "sub", "x.exr"), b"inner")
        self.outside = os.path.join(self.base, "outside.txt")
        _write(self.outside, b"secret")
        os.symlink(self.outside, os.path.join(self.folder, "link.exr"))

    def tearDown(self):
        shutil.rmtree(self.base)

    def test_accepts_full_path_inside(self):
        full = os.path.join(self.folder, "a.exr")
        self.assertEqual(files.read_part(self.folder, full, 0, 10), (b"abc", 3))

    def test_list_sorted_regular_files_only(self):
        entries = files.list_folder(self.folder)
        self.assertEqual([entry[0] for entry in entries], ["a.exr", "b.exr"])
        name, size, mtime = entries[1]
        self.assertEqual(size, 10)
        self.assertIs(type(mtime), int)

    def test_missing_file_not_found(self):
        with self.assertRaises(FileNotFoundError):
            files.read_part(self.folder, "nope.exr", 0, 1)

    def test_read_part(self):
        self.assertEqual(files.read_part(self.folder, "b.exr", 2, 3), (b"234", 10))
        self.assertEqual(files.read_part(self.folder, "b.exr", 8, 5), (b"89", 10))
        self.assertEqual(files.read_part(self.folder, "b.exr", 20, 5), (b"", 10))

    def test_refuses_outside(self):
        for name in ["../outside.txt", "sub/x.exr", self.outside, "link.exr", "sub"]:
            with self.assertRaises(PermissionError, msg=name):
                files.read_part(self.folder, name, 0, 1)


def _write(path, data):
    with open(path, "wb") as f:
        f.write(data)


if __name__ == "__main__":
    unittest.main()
