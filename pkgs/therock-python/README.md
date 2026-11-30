# therock-python

The Python environment that TheRock's build tools run in: TheRock's
`requirements.txt`, which `src/rocn-update` copies into `sources/`, built
by pip-purifier from `locks/pip.json`. The Python is 3.12, the version
TheRock's CI image puts on `PATH`.
