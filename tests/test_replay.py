import unittest
from pathlib import Path
from src.replay import replay


class ReplayTests(unittest.TestCase):
    def test_capture_and_pass(self):
        frames = replay(Path('examples/capture.sgf').read_bytes())['frames']
        self.assertEqual(len(frames), 14)
        self.assertEqual(frames[2][0][0], 'w')
        self.assertEqual(frames[3][0][0], '.')
        self.assertEqual(frames[3][1], 9)
        self.assertEqual(frames[12], [frames[11][0], None, 'w'])

    def test_group_setup_and_variation(self):
        frames = replay(b'(;SZ[19]AB[ab][bb]AW[aa][ba](;B[ca])(;B[dd]))')['frames']
        self.assertEqual(frames[0][0][:3], 'ww.')
        self.assertEqual(frames[1][0][:3], '..b')
        self.assertEqual(frames[1][1], 2)

    def test_bad_records(self):
        for data in [b'bad', b'(;GM[2])', b'(;SZ[9];B[aa];W[aa])', b'(;SZ[9];W[zz])']:
            with self.assertRaises((ValueError, IndexError)):
                replay(data)
