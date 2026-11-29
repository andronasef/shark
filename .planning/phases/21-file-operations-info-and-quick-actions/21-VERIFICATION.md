# Phase 21 verification (honest)

Automated: `swift test` 309 pass (copier bytes/cancel/pause/no-overwrite, links, comment xattr round trip, lock toggle, kind summary, rotate/convert/PDF naming and order, failed batch leaves nothing).

Live in the running app (argent):
- TRANSFER-01/02: 12 GB cross-volume copy showed speed and time left; pause held the byte count; cancel left no partial output and kept the source. Resume was covered only by the unit test.
- LINK-01: Make Alias created "name alias". The Option swap to Make Symbolic Link is unit-tested only.
- INFO-01/02: inspector showed Comments, Locked, Open with; a comment typed in the field was written to the real xattr and Locked set the `uchg` flag. Three selected files showed "3 items, 3 bytes", the kinds line and the batch Open with controls.
- QUICK: the item context menu shows Quick Actions for an image.

NOT verified live:
- Change All… (needs the system confirmation and changes the real default app) and batch Open with.
- Every Quick Actions item: argent cannot open a SwiftUI submenu. Their behavior is unit-tested only.
- Markup in Preview is a handoff; Preview's own Markup UI is not Shark's.

Known gaps:
- Moves across volumes still have no progress.
- A multi-selection total counts folders only once their size is known.
- Open with (batch) reports only the first launch error; Change All… lists each failing file.
