"""Verify that backface culling cannot open cracks in the note rings."""
from collections import Counter
from pathlib import Path
import unittest


class MeshTest(unittest.TestCase):
    def test_closed_rings(self):
        root = Path(__file__).resolve().parents[1] / "meshes"
        for name in ("square", "squircle", "thinnersquirclemesh"):
            with self.subTest(mesh=name):
                points = []
                edges = Counter()
                for line in (root / (name + ".obj")).read_text().splitlines():
                    if line.startswith("v "):
                        points.append(tuple(map(float, line.split()[1:])))
                    if not line.startswith("f "):
                        continue
                    # The OBJ can have duplicate vertices at UV seams.
                    face = [points[int(ref.split("/")[0]) - 1] for ref in line.split()[1:]]
                    for a, b in zip(face, face[1:] + face[:1]):
                        self.assertNotEqual(a, b)
                        edges[a, b] += 1
                self.assertTrue(edges)
                for (a, b), count in edges.items():
                    self.assertEqual((count, edges[b, a]), (1, 1), (a, b))


if __name__ == "__main__":
    unittest.main()
