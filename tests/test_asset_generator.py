import os
import subprocess
import sys
import unittest

from tools.asset_gen.asset_seed import stable_seed


class StableSeedTests(unittest.TestCase):
    def test_seed_is_stable_across_python_hash_salts(self):
        source = (
            "from tools.asset_gen.asset_seed import stable_seed; "
            "print(stable_seed('biome_overgrown_canopy', 0xB1AC, 100000))"
        )
        values = []
        for hash_seed in ("1", "8675309"):
            env = os.environ.copy()
            env["PYTHONHASHSEED"] = hash_seed
            result = subprocess.run(
                [sys.executable, "-c", source],
                check=True,
                capture_output=True,
                text=True,
                env=env,
            )
            values.append(result.stdout.strip())
        self.assertEqual(values[0], values[1])
        self.assertEqual(int(values[0]), stable_seed("biome_overgrown_canopy", 0xB1AC, 100000))


if __name__ == "__main__":
    unittest.main()
