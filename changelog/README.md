# Changelog entries

Each pull request that changes something worth telling adds its entry here as a file of its own, so two pull requests never change the same lines of [`CHANGELOG.md`](../CHANGELOG.md).

Name the file `<issue number>-<plain words>.md`, such as `31-reset-clears-the-feed.md`, and give it the headings `CHANGELOG.md` uses (Added, Changed, Deprecated, Removed, Fixed, Security), each with a list of entries under it:

```markdown
### Fixed

- A spy's `reset()` finishes the stream its feed left open.
```

Write a breaking change so that the entry says it is breaking. The text moves into `CHANGELOG.md` as it stands, so name a file in backticks instead of linking to it.

The pull request that releases a version runs `python3 scripts/join-changelog.py --release <version>`, which moves every entry under the new version's heading and deletes the files. [`scripts/join-changelog.py`](../scripts/join-changelog.py) holds the exact rules, and the fast checks run its `--check`.
