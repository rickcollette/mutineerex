"""Unit tests for the build-time WFC screen and snapshot contracts."""

import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))

import wfc_screen  # noqa: E402


class WfcScreenTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(os.path.join(ROOT, "text", "WFC.ata.txt"),
                  encoding="ascii") as source:
            cls.payload = wfc_screen.build_template(source.read())

    def test_exact_screen_size_and_fields(self):
        self.assertEqual(len(self.payload), 960)
        self.assertEqual(len(wfc_screen.FIELDS), 14)
        for field in wfc_screen.FIELDS.values():
            self.assertLessEqual(field.column + field.width, 40)
            self.assertLess(field.row, 24)

    def test_fixed_offsets(self):
        expected = {
            "date": (207, 10), "time": (224, 8),
            "calls": (248, 7), "users": (265, 6),
            "messages": (407, 6), "bases": (425, 2),
            "file_areas": (453, 2), "next_job": (468, 5),
            "last_caller": (494, 25), "modem": (648, 10),
            "carrier_watch": (673, 3), "timeout": (690, 6),
            "rings": (705, 3), "status": (889, 30),
        }
        self.assertEqual(
            {name: (field.offset, field.width)
             for name, field in wfc_screen.FIELDS.items()}, expected)

    def test_title_and_status_are_inverse(self):
        self.assertTrue(all(value & 0x80 for value in self.payload[41:79]))
        self.assertTrue(all(value & 0x80 for value in self.payload[881:919]))

    def test_snapshot_header(self):
        view = wfc_screen.VIEW_HEADER + self.payload
        self.assertTrue(wfc_screen.validate_view(view))
        self.assertFalse(wfc_screen.validate_view(view[:-1]))
        self.assertFalse(wfc_screen.validate_view(b"BAD!" + view[4:]))

    def test_counter_formatting(self):
        self.assertEqual(wfc_screen.counter(0, 6), "000000")
        self.assertEqual(wfc_screen.counter(851, 7), "0000851")
        self.assertEqual(wfc_screen.counter(999999, 6), "999999")
        self.assertEqual(wfc_screen.counter(1000000, 6), "99999+")
        self.assertEqual(wfc_screen.counter(None, 6), "------")

    def test_text_is_bounded_and_padded(self):
        screen = bytearray(self.payload)
        wfc_screen.patch_text(screen, "last_caller", "A" * 40)
        field = wfc_screen.FIELDS["last_caller"]
        self.assertEqual(screen[field.offset:field.offset + field.width],
                         bytes((33,)) * field.width)
        wfc_screen.patch_text(screen, "carrier_watch", "ON")
        watch = wfc_screen.FIELDS["carrier_watch"]
        self.assertEqual(screen[watch.offset:watch.offset + watch.width],
                         bytes((47, 46, 0)))


if __name__ == "__main__":
    unittest.main()
