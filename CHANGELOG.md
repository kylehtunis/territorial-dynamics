# Changelog

This project follows [semantic versioning](https://semver.org). The API may change before 1.0.

## 0.1.0 (2026-12-20)

First release.

- `TdGraph`: directed weighted graphs built from an edge list, stored by target.
- `TdState`: helpers to make and inspect states (factionless, or Strong or Weak for each faction).
- `TdModel`: heat-bath `probabilities` for one node, `probabilities_all` for every node, and the sequential sweep `step`, for any number of factions, with per-faction κ, a directed relations matrix, per-node bias, temperature (including a defined T = 0) and an update probability.
- `TdDiagnostics`: `counts`, `total_energy` and the two-faction `order_parameter`.
- `TdRolls`: an optional helper that draws a sweep's order and rolls from a `RandomNumberGenerator`.
- Golden fixtures from the research model (territorial-automaton at `f28633696ec3b5d6acf2a2d39afbbc4ccd02c337`) and the script that generates them.
