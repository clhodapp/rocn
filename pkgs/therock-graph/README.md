# therock-graph

TheRock's sub-project graph, from a configure of the whole TheRock tree
with every artifact enabled. The configure declares the sub-projects and
builds none of them. The output holds two files that TheRock writes:

- `artifact_subprojects.json`, the sub-projects of each artifact;
- `therock_consumer_graph.json`, the sub-projects that build against
  each sub-project.

`src/rocn-deps` reads them to write `sources/artifact-deps.json`, the
artifacts each artifact builds against.
