---
id: no-attribution
name: "No attribution or private refs"
mode: warning
report: platform
---

# No attribution or private refs

Pass if the PR's head branch starts with dependabot/. Otherwise fail if the title, the description, a commit message in the PR or an added line in the diff holds AI or tool attribution: a Co-Authored-By trailer naming Claude, Anthropic or another AI tool, a Claude-Session line, "Generated", "Written", "Created" or "Made" with, by or using Claude Code or another AI tool, any claude.ai/ link (a session, a project or thread, an artifact, a chat or a share), or a claude-projects-attribution HTML comment. Nothing is exempt: a "Requested by" credit line with a project link and the hidden credit comment at the top of the description fail too. Also fail if an added line in a file cites a private planning issue ("planning #" then a number), names a repo ending in -planning, or cites a numbered decision ("decision" then a number); scripts/check-public-text.sh, which holds those patterns, is exempt. The description's Closes, Part of and Plan lines may cite planning issues and plans.
