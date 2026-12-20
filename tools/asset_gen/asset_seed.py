"""Reproducible per-asset seeds for the offline asset pipeline."""

import hashlib


def stable_seed(name: str, seed: int, modulus: int) -> int:
    """Derive a per-asset seed independent of Python's process hash salt."""
    digest = hashlib.sha256(name.encode("utf-8")).digest()
    return seed + int.from_bytes(digest[:8], "big") % modulus
