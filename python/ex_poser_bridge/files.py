"""Read-only access to the files directly in one folder (Poser's render folder).

Never imports poser or wx: the folder is passed in. Any name that resolves
outside the folder (.., subfolders, other paths, links pointing out) is
refused with PermissionError before anything is opened.
"""

import os

MAX_READ = 16 * 1024 * 1024


def list_folder(folder):
    """The regular files directly in folder, sorted by name: [(name, size, mtime)]."""
    entries = []
    for name in sorted(os.listdir(folder)):
        try:
            path = resolve(folder, name)
        except OSError:
            continue
        st = os.stat(path)
        entries.append((name, st.st_size, int(st.st_mtime)))
    return entries


def read_part(folder, name, offset, length):
    """Up to length bytes of the file from offset, and the file's size: (bytes, total)."""
    with open(resolve(folder, name), "rb") as f:
        total = os.fstat(f.fileno()).st_size
        f.seek(offset)
        return (f.read(length), total)


def resolve(folder, name):
    """The real path of name (a file name or a full path) if it is a regular file in folder."""
    root = os.path.realpath(folder)
    path = os.path.realpath(os.path.join(root, name))
    if os.path.normcase(os.path.dirname(path)) != os.path.normcase(root):
        raise PermissionError("not in the render folder: %r" % (name,))
    if not os.path.exists(path):
        raise FileNotFoundError("no such file in the render folder: %r" % (name,))
    if not os.path.isfile(path):
        raise PermissionError("not a regular file: %r" % (name,))
    return path
