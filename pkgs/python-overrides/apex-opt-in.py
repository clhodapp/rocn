# SPDX-License-Identifier: MIT
"""apex-opt-in.py <site-packages>: patches an installed apex so that each
of its compiled extensions can come from a separate package:

- apex/op_builder/builder.py imports an extension module that is
  installed, and compiles the extension on first use otherwise;
- apex/__init__.py extends the __path__ of the apex package with the apex
  directories of the other entries of sys.path, where those packages put
  the modules, so that they are found when the packages are separate
  entries of PYTHONPATH as well as in one environment."""
import os
import sys

site = sys.argv[1]


def patch(rel, old, new):
    path = os.path.join(site, rel)
    with open(path) as f:
        text = f.read()
    if text.count(old) != 1:
        sys.exit(f"apex-opt-in: {rel} does not contain {old!r} once")
    with open(path, "w") as f:
        f.write(text.replace(old, new))


patch(
    "apex/op_builder/builder.py",
    "if installed_ops.get(self.name, False):",
    "if importlib.util.find_spec(self.absolute_name()) is not None:",
)
patch("apex/op_builder/builder.py", "\nimport importlib\n", "\nimport importlib\nimport importlib.util\n")
patch(
    "apex/__init__.py",
    "import logging\n",
    "__path__ = __import__('pkgutil').extend_path(__path__, __name__)\nimport logging\n",
)
