"""Synthetic fixtures only. Run python3 -B -m unittest discover -s tools -p test_posas.py"""
import io
import tempfile
import unittest
import zipfile
from datetime import datetime, timezone
from pathlib import Path
from unittest.mock import patch

import posas

ROW = "075089;Tuglie;999;4;5;9"


def fixture(row=ROW, year=2026):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as z:
        z.writestr(posas.stem(year)+".csv",
                   f"Popolazione residente per età, sesso e stato civile al 1° gennaio {year}\n"
                   "Codice comune;Comune;Età;Totale maschi;Totale femmine;Totale\n"+row)
    return buf.getvalue()


class Update(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)/"index.json"
        self.now = datetime(2027, 1, 2, tzinfo=timezone.utc)
        self.old = posas.extract(fixture(), 2026, self.now)
        posas.publish(self.old, self.path)
        self.original = self.path.read_bytes()

    def test_bad_input(self):
        for row in ("", ROW+"\n"+ROW, ROW[:-1], ROW[:-1]+"0", ROW[1:],
                    ROW.replace("999", "0"), ROW+";", ROW.replace("Tuglie","Altro")):
            with self.subTest(row=row), self.assertRaises(ValueError):
                posas.publish(posas.extract(fixture(row), 2026, self.now), self.path)
        with self.assertRaises(zipfile.BadZipFile):
            posas.extract(b"error", 2026, self.now)
        with self.assertRaises(ValueError):
            posas.extract(fixture(), 2027, self.now)
        self.assertEqual(self.original, self.path.read_bytes())

    def test_revision(self):
        changed = posas.extract(fixture(ROW.replace("4;5;9","3;5;8")), 2026, self.now)
        with self.assertRaises(ValueError):
            posas.publish(changed, self.path)
        self.assertEqual(self.original, self.path.read_bytes())
        posas.publish(changed, self.path, revision=True)
        self.assertNotEqual(self.original, self.path.read_bytes())

    def test_update(self):
        posas.publish(posas.extract(fixture(), 2026, self.now.replace(day=3)), self.path)
        self.assertEqual(self.original, self.path.read_bytes())
        new = posas.extract(fixture(year=2027), 2027, self.now)
        with patch("os.replace", side_effect=OSError), self.assertRaises(OSError):
            posas.publish(new, self.path)
        self.assertEqual(self.original, self.path.read_bytes())
        posas.publish(new, self.path)
        with self.assertRaises(ValueError):
            posas.publish(self.old, self.path, revision=True)

    def test_fetch_failure(self):
        with patch("urllib.request.urlopen", side_effect=TimeoutError), self.assertRaises(TimeoutError):
            posas.refresh(2026, target=self.path)
        self.assertEqual(self.original, self.path.read_bytes())

    def test_schema_and_staleness(self):
        bad = bytearray(fixture())
        bad[bad.index(b"Totale")] = 0
        with self.assertRaises(zipfile.BadZipFile):
            posas.extract(bad, 2026, self.now)
        self.assertTrue(posas.extract(fixture(), 2026, self.now.replace(month=4))["075089"]["stale"])
