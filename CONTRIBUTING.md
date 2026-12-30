# Contributing

Read [AGENTS.md](AGENTS.md) and [LICENSE](LICENSE). Submit only work you can
license under the terms of its component. Identify third-party sources and
modifications. Include all five translations, tests, and evidence from an
isolated session when changing cursor behavior. Do not commit generated files.

## Before pushing

Follow the mandatory pre-push testing policy in [AGENTS.md](AGENTS.md). Test
the exact revision on the affected platforms before pushing, document results
in the pull request, and stop on failures or unavailable required tests unless
the maintainer explicitly authorizes an unverified revision. Release packaging
is not a substitute for these tests.

The release workflow sets `MOCHIRA_BUILD_ONLY=1` to omit separate regression
checks while retaining build and artifact verification; ordinary local builds
and the standalone Linux test workflow still run tests. Historical tags that
predate this mode must use their original workflow when rebuilding.
