# Changelog entries

Each pull request that changes something worth telling adds its entry here as a file of its own, so two pull requests never change the same lines of [`CHANGELOG.md`](../CHANGELOG.md).

A file such as `31-reset-clears-the-feed.md`, named for its issue, holds the entry under one of the headings `CHANGELOG.md` uses:

```markdown
### Fixed

- A spy's `reset()` finishes the stream its feed left open.
```

Write a breaking change so that the entry says it is breaking. The text moves into `CHANGELOG.md` as it stands.

The pull request that releases a version runs `python3 scripts/join-changelog.py --release <version>`, which moves every entry under the new version's heading and deletes the files. [`scripts/join-changelog.py`](../scripts/join-changelog.py) holds the rules for the file's name, headings and links, and the fast checks run its `--check`.
