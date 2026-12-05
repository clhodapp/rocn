# SPDX-License-Identifier: MIT
"""Prints torch/_rocm_init.py as TheRock's build_prod_wheels.py writes it on
Linux (get_rocm_init_contents): rocm_sdk.initialize_process with the
libraries of its LINUX_LIBRARY_PRELOADS, read from that file, and the
version of the installed ROCm Python packages.

Usage: python rocm-init.py <TheRock's build_prod_wheels.py>
"""

import ast
import subprocess
import sys
import textwrap
from pathlib import Path

tree = ast.parse(Path(sys.argv[1]).read_text())
preloads = next(
    ast.literal_eval(node.value)
    for node in tree.body
    if isinstance(node, ast.Assign)
    and any(getattr(t, "id", None) == "LINUX_LIBRARY_PRELOADS" for t in node.targets)
)
version = subprocess.check_output([sys.executable, "-m", "rocm_sdk", "version"], text=True).strip()
formatted = ", ".join(f"'{s}'" for s in preloads)
print(
    textwrap.dedent(
        f"""
        def initialize():
            import rocm_sdk
            rocm_sdk.initialize_process(
                preload_shortnames=[{formatted}],
                check_version='{version}')
        """
    ),
    end="",
)
