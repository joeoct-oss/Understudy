### Changed

- After an edit to a test, the spy plugin reads the test target in a few hundredths of a second, where 500 test files took a second and a half. It looks for spies the target declares by hand, and now parses only the files that may declare one.
