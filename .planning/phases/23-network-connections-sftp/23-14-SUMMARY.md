---
phase: 23-network-connections-sftp
plan: 14
subsystem: localization
tags: [sftp, localization, stringsdict, plurals, tests]
status: complete

requires:
  - phase: 23-13
    provides: the last of the phase's user-facing strings (servers sidebar, disconnect)
provides:
  - "Seven count strings (uploads, downloads, moves, not-uploaded, quit warning, two delete texts) as stringsdict plurals in all 8 languages"
  - "testPluralKeysMatchAcrossLanguages and testPluralFormsFollowEachLanguagesRules"
  - "testSourceKeysAreInCatalog: fails when a literal passed to L10n/Text/Button/Label/Toggle/Menu/Section/CommandMenu/SidebarSectionGroup/.help has no English catalog key"
affects: [23-15]

plan_head_before: caeaa2cdc7878fe44c165fcd2ac965dcacd4257e
plan_head_after: d5d5090c6f00b472481f5e6d99d3d1a3bebf5680
commits: 2

actuals:
  tokens: 45000
  tasks: 2
  commits: 2

tech-stack:
  added: []
  patterns:
    - "Two-argument plural keys use a positional key format (%1$#@value@) with %1$d and %2$@ inside each form, so word order can change per language"
    - "A count string lives in exactly one place: the .stringsdict. It is removed from .strings so the two cannot drift"

key-files:
  created: []
  modified:
    - Sources/Shark/Resources/{en,ar,es,fr,de,pt-BR,zh-Hans,ja}.lproj/Localizable.stringsdict
    - Sources/Shark/Resources/{en,ar,es,fr,de,pt-BR,zh-Hans,ja}.lproj/Localizable.strings
    - Tests/SharkTests/LocalizationTests.swift

key-decisions:
  - "The seven plural keys were already in every .strings (added by plans 23-08/09/11 as flat strings). They were moved to the .stringsdict and deleted from .strings, so there is one source per key."
  - "ja and zh-Hans carry only an other form; Arabic carries all six categories; en, de, es, fr and pt-BR carry one and other."
  - "The plural test formats with each language's own locale and accepts either Latin or localized digits, since Arabic formats counts in Arabic digits."

requirements-completed: [SFTP-01, SFTP-02, SFTP-03, SFTP-04, SFTP-05]

coverage:
  - id: L1
    description: "Every count string reads correctly for 1, 2 and 5 in all 8 languages, keeps its number and its server name, and is translated outside English"
    requirement: SFTP-05
    verification:
      - kind: test
        ref: "Tests/SharkTests/LocalizationTests.swift#testPluralKeysMatchAcrossLanguages"
        status: pass
    human_judgment: false
  - id: L2
    description: "English singular forms (1 item, 1 file you edited hasn't been uploaded) are right"
    requirement: SFTP-05
    verification:
      - kind: test
        ref: "Tests/SharkTests/LocalizationTests.swift#testPluralFormsFollowEachLanguagesRules"
        status: pass
    human_judgment: false
  - id: L3
    description: "No user-visible literal ships without an English catalog entry, and every language keeps the same keys and format tokens"
    requirement: SFTP-05
    verification:
      - kind: test
        ref: "Tests/SharkTests/LocalizationTests.swift#testSourceKeysAreInCatalog"
        status: pass
      - kind: test
        ref: "Tests/SharkTests/LocalizationTests.swift#testEveryLanguageHasSameResourceKeysAndFormatArguments"
        status: pass
    human_judgment: false
  - id: L4
    description: "Quality of the 7 non-English translations reads naturally to a native speaker"
    requirement: SFTP-05
    verification: []
    human_judgment: true
    rationale: "Wording and tone cannot be asserted by a test; translations were written to match each catalog's existing terminology."

duration: 11 min
completed: 2026-12-04
---

# Phase 23 Plan 14: Localize the SFTP phase Summary

**Server transfer counts, the quit warning and permanent-delete texts are now stringsdict plurals in all 8 languages, and a source scan fails any shown literal missing from the English catalog.**

## Accomplishments

- Added seven plural entries (`Uploading %d items to %@`, `Downloading %d items from %@`, `Moving %d items to %@`, `%d not uploaded`, the quit-with-unsent-changes body, `Delete %d items permanently?`, `Delete %d Items Permanently…`) to all 8 `.stringsdict` files. Two-argument entries use positional specifiers.
- Removed the same seven flat entries from all 8 `.strings` files, which earlier plans had added, so each key has one source.
- `testPluralKeysMatchAcrossLanguages` checks identical key sets, an `other` form everywhere, all six categories in Arabic, and formats each key for 1, 2 and 5 per language (number kept, server name kept, not equal to the English key outside English).
- `testSourceKeysAreInCatalog` scans every `.swift` file under `Sources/Shark`. It found two untranslated strings, both in `FolderIntegrationControls.swift`, which are now translated in all 8 catalogs under a `/* Settings › Folder integration */` block.

## Task Commits

1. Task 1 (tracer): `758c67f` feat(sftp): plural strings for server transfers
2. Task 2: `d5d5090` feat(sftp): translate server strings

Tracer gate: `<verify>` is automated-only and passed end to end (`swift test --filter LocalizationTests`), so expansion continued.

## Verification

- `swift build`: green
- `swift build --disable-default-traits`: green
- `swift test`: 548 tests, 4 skipped, 0 failures
- Acceptance greps: stringsdict contains "not uploaded" (2 matches, one key plus its one form); "Delete %d items permanently?" in 8 of 8 stringsdict; "Trust and connect?" in 8 of 8 `.strings`; "Alternative: use Shark as the file viewer" in en `.strings`.

## Deviations from Plan

**1. [Rule 1 - Bug] Seven plural keys already existed as flat `.strings` entries**
- **Found during:** Task 1
- **Issue:** Plans 23-08/09/11 had put the plural keys in every `.strings` as plain text, so "1 items" style output was possible and the plan's rule "do not add these keys to any .strings file" was already violated.
- **Fix:** Deleted those seven lines from all 8 `.strings` and defined them in the `.stringsdict`, reusing the existing translations for the plural forms.
- **Files modified:** all 8 `Localizable.strings`
- **Commit:** `758c67f`

**2. [Plan expectation] The scan found 2 missing strings, not the whole phase**
- **Found during:** Task 2
- **Issue:** The plan expected the scan to fail on the phase's strings from 23-01 to 23-13. Those plans had already added their strings to all 8 catalogs; only the two pre-existing `FolderIntegrationControls` strings were missing.
- **Fix:** Added those two. The grouping comment is `/* Settings › Folder integration */` rather than `/* Servers (SFTP) */`, because they are not server strings.
- **Commit:** `d5d5090`

**Total deviations:** 2 (1 auto-fixed bug, 1 plan expectation that was already met). **Impact:** none on scope.

## Known Stubs

None.

## Human Verification Items

- Page through a transfer title, the status bar `n not uploaded` and the quit-with-unsent-changes alert with the app language set to Arabic, German and Japanese, and check the wording reads naturally. Not scripted.

## Threat Flags

None. T-23-38 is mitigated: the token-parity test covers `.strings`, and the plural test formats every language with real values.

## Next Phase Readiness

Ready for 23-15.

## Self-Check: PASSED

- Commits `758c67f` and `d5d5090` are ancestors of HEAD.
- `Tests/SharkTests/LocalizationTests.swift` and all 16 resource files exist and lint with `plutil`.
