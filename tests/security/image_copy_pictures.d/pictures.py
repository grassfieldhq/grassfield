#!/usr/bin/env python3
"""The image helper's reading of pictures (shell/services/image-copy.py; S2-19, S2-20): a photo that says it is to be turned by a quarter
has the shape it is seen in, a picture that is not whole yet is refused, not kept as an empty one. The last case runs rsvg-convert."""
import importlib.util
import os
import shutil
import struct
import sys
import unittest
import zlib

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.."))
spec = importlib.util.spec_from_file_location("image_copy", os.path.join(ROOT, "shell/services/image-copy.py"))
helper = importlib.util.module_from_spec(spec)
argv, sys.argv = sys.argv, ["image-copy.py"]
spec.loader.exec_module(helper)
sys.argv = argv


def jpeg(width, height, orientation=None, order=">", first=b""):
    """The headers of a JPEG: its APP segments and its frame, as much as raster() reads."""
    exif = b""
    if orientation is not None:
        entries = [(0x010F, 2, 4, b"abc\0"), (0x0112, 3, 1, struct.pack(order + "HH", orientation, 0))]
        body = struct.pack(order + "H", len(entries)) + b"".join(struct.pack(order + "HHI", t, k, n) + v for t, k, n, v in entries) + bytes(4)
        tiff = (b"MM\0*" if order == ">" else b"II*\0") + struct.pack(order + "I", 8) + body
        exif = b"\xff\xe1" + struct.pack(">H", len(tiff) + 8) + b"Exif\0\0" + tiff
    return b"\xff\xd8" + first + exif + b"\xff\xc0" + struct.pack(">HBHH", 17, 8, height, width) + bytes(30)


def png(width, height, pixel):
    raw = b"".join(b"\0" + bytes(pixel) * width for _ in range(height))
    chunk = lambda kind, data: struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 0)) + chunk(b"IEND", b""))


class Pictures(unittest.TestCase):
    def test_a_photo_taken_upright_keeps_its_shape(self):
        for order in "<>":
            for orientation in range(1, 9):
                want = (300, 400) if orientation >= 5 else (400, 300)
                self.assertEqual(helper.raster(jpeg(400, 300, orientation, order)), ("image/jpeg",) + want, (order, orientation))
        self.assertEqual(helper.raster(jpeg(400, 300)), ("image/jpeg", 400, 300))
        app0 = b"\xff\xe0" + struct.pack(">H", 16) + b"JFIF\0" + bytes(9)
        self.assertEqual(helper.raster(jpeg(400, 300, 6, first=app0)), ("image/jpeg", 300, 400), "after a JFIF segment")

    def test_a_broken_exif_changes_nothing(self):
        for segment in (b"", b"Exif\0\0", b"Exif\0\0MM\0*", b"Exif\0\0MM\0*\xff\xff\xff\xff", b"Exif\0\0II*\0\x08\0\0\0\xff\xff" + bytes(9), b"http://ns.adobe.com/xap/1.0/\0"):
            self.assertEqual(helper.exif_orientation(segment), 1, segment)
        self.assertEqual(helper.raster(jpeg(400, 300, 0)), ("image/jpeg", 400, 300))
        self.assertEqual(helper.raster(jpeg(400, 300, 9000)), ("image/jpeg", 400, 300))

    def test_an_empty_picture_is_told_from_a_dark_one(self):
        self.assertTrue(helper.blank(png(8, 8, (0, 0, 0, 0))))
        self.assertFalse(helper.blank(png(8, 8, (0, 0, 0, 255))))
        self.assertFalse(helper.blank(b"not a png"))

    @unittest.skipUnless(shutil.which("rsvg-convert"), "no rsvg-convert")
    def test_a_picture_still_being_written_is_refused(self):
        whole = png(200, 100, (200, 30, 30, 255))
        made = helper.normalize(whole)
        self.assertIsNotNone(made)
        self.assertEqual(struct.unpack(">II", made[16:24]), (200, 100))
        self.assertIsNone(helper.normalize(whole[:60]))


if __name__ == "__main__":
    unittest.main()
