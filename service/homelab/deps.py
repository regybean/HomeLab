from dataclasses import dataclass

from homelab.settings import Settings


@dataclass(frozen=True)
class Deps:
    """Everything the Service reaches outside itself. Tests hand in fakes; add adapters here as features land."""

    settings: Settings
