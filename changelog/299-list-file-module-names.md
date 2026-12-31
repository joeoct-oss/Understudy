### Fixed

- A line of `understudy-spies.txt` whose first word isn't a module's name, such as `Domain-Core`, now stops the build at that line with the name to write, `Domain_Core`. The plugin used to write spies that import `Domain-Core`, which failed with errors in the written files.
