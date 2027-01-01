### Fixed

- When `GenerateSpiesPlugin` can't read a file, its error now names the file. A source file that isn't UTF-8 is an error at that file, with the advice to save it as UTF-8; one that can't be read for another reason gives the system's reason. An `understudy-spies.txt` that isn't UTF-8 gets the same advice, and one that starts with a byte order mark reads from its first line on every platform.
