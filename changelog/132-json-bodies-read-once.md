### Changed

- `jsonField` and `hasJSONBody` answer much sooner for a large body. A recorded request reads its body as JSON once, however many conditions ask about it, and reads it faster: three `jsonField` conditions on a 100 KB body take about 15 ms, where they took more than 200 ms.
