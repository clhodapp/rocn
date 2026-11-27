# SPDX-License-Identifier: MIT
#
# stage-rest.py <build dir> <artifact output> <stage output>
#
# Copies into <stage output>/tree the files of the stage directories of
# an artifact that the artifact's directories leave out, at their paths
# in the build tree. The stage directories are those that the
# artifact_manifest.txt of each artifact directory names. With the
# artifact, the copy is the whole of each stage directory, as a later
# sub-project of the same TheRock build stage finds it.
import os
import shutil
import sys

build, artifact_out, stage_out = sys.argv[1:]
tree = os.path.join(stage_out, "tree")
os.makedirs(tree, exist_ok=True)

stages = set()
shipped = set()
artifacts = os.path.join(artifact_out, "artifacts")
for name in os.listdir(artifacts):
    artifact = os.path.join(artifacts, name)
    with open(os.path.join(artifact, "artifact_manifest.txt")) as manifest:
        stages.update(line.strip() for line in manifest if line.strip())
    for root, dirs, files in os.walk(artifact):
        for entry in files + [d for d in dirs if os.path.islink(os.path.join(root, d))]:
            shipped.add(os.path.relpath(os.path.join(root, entry), artifact))

for stage in sorted(stages):
    top = os.path.join(build, stage)
    for root, dirs, files in os.walk(top):
        links = [d for d in dirs if os.path.islink(os.path.join(root, d))]
        for entry in files + links:
            path = os.path.join(root, entry)
            rel = os.path.relpath(path, build)
            if rel in shipped:
                continue
            dest = os.path.join(tree, rel)
            os.makedirs(os.path.dirname(dest), exist_ok=True)
            if os.path.islink(path):
                os.symlink(os.readlink(path), dest)
            else:
                shutil.copy2(path, dest)
