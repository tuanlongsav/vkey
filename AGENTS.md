# AGENTS.md

This file provides guidance to coding agents working in this repository.

## Project Overview

vkey is a macOS Vietnamese Input Method Editor (IME) - a native keyboard input system for typing Vietnamese with diacritical marks. It supports Telex and VNI input methods with app-specific input mode memory.

**Current release**: read it, don't trust a number written here — `grep MARKETING_VERSION vkey.xcodeproj/project.pbxproj`, or the top *versioned* entry of [CHANGELOG.md](CHANGELOG.md) (a `## [Chưa phát hành]` section above it holds merged-but-unreleased work). Release process: [RELEASE.md](RELEASE.md).

**Target**: macOS 14+ Sonoma
**Language**: Swift
**Frameworks**: AppKit, SwiftUI

## Build Commands

```bash
# Build (ad-hoc signed, into a scratch derived-data dir)
xcodebuild -project vkey.xcodeproj -scheme vkey -configuration Debug \
  -derivedDataPath /tmp/vkey-dd build \
  CODE_SIGN_IDENTITY="-" CODE_SIGNING_REQUIRED=NO

# Run tests (uses vkey.xctestplan; vkeyUITests is disabled in that plan)
xcodebuild -project vkey.xcodeproj -scheme vkey \
  -destination 'platform=macOS' test
```

Golden snapshot of typing behaviour (`vkeyTests/GoldenTests/TypingGoldenTests.swift` vs
`vkeyTests/Fixtures/typing-golden.tsv`) must match after any Engine/Input refactor. Regenerate
the fixture ONLY when a behaviour change is intended:

```bash
TEST_RUNNER_VKEY_UPDATE_GOLDEN=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
  -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd \
  -only-testing:vkeyTests/TypingGoldenTests test
```

Autocorrect quality is measured by opt-in suites (skipped unless `TEST_RUNNER_VKEY_MEASURE=1`):
`TypoPhraseMeasurementTests` (hand-picked cases in `vkeyTests/Fixtures/typo-phrases.tsv`, prints
every miss with its top candidates) and `TypoSyntheticMeasurementTests` (top 2-syllable phrases with
deterministically injected errors — duplicate, omitted letter / mark key, swap, adjacent key, extra
key, duplicate + one more — forward and retro, plus "must not change" sets of correct phrases and
English words; report in `/tmp/vkey-typo-synth-measure.txt`). The synthetic suite also reports `dup-lạc-cụm` (repeated key in a word that forms no phrase with
the previous one) and `keep-viết-tắt` (chat abbreviations that must stay). For a pure speed change,
`/tmp/vkey-typo-synth-cases.tsv` must stay identical line by line. `TypoRealTextMeasurementTests` is the independent referee on REAL sentences
(UD_Vietnamese-VTB news text, `vkeyTests/Fixtures/real-sentences.txt` from `Tools/extract_vtb_sentences.py`, not Wikipedia, so it stays fair to Wikipedia-counted models; same error injector `vkeyTests/Helpers/TypoInjection.swift`; forward + retro cases with sentence context, and `keep-câu` = correctly typed sentences that must not change; `VKEY_MEASURE_SENTENCES` sets the sentence count; report `/tmp/vkey-typo-real-measure.txt`, cases `/tmp/vkey-typo-real-cases.tsv`). `TEST_RUNNER_VKEY_MEASURE_OUT_DIR` sends every report / case file to another directory (default `/tmp`) so worktrees can measure side by side. The injector also has `extraMark` (a QWERTY-adjacent key typed right after a mark key, GĐ10). `TypoBookReplayMeasurementTests` (opt-in, `TEST_RUNNER_VKEY_TYPO_BOOK` = one or more `typo-book.json` copies kept OUTSIDE the repo, `:`-separated) retypes every raw → word pair of a real typo book at sentence start, after "tôi" and after "là" (report `/tmp/vkey-typo-book-replay.txt`, personal words, stays in `/tmp`). `TypoPersonalMeasurementTests` (opt-in, needs `TEST_RUNNER_VKEY_PERSONAL_MODEL` = a copy of `stats/models/meaningful-usage.json` kept OUTSIDE the repo; `_PERSONAL_LABEL`, and `_PERSONAL_HABIT_MODEL` to load another machine's habits for the harm check) measures autocorrect on one person's habitual phrases with habits off / on, plus `keep-cụm`; its outputs contain that person's phrases, so they stay in `/tmp`. Run all three before and after touching
`KeySpaceCorrector` / `TypoCorrector` / `CommitPolicy` weights:

```bash
TEST_RUNNER_VKEY_MEASURE=1 xcodebuild -project vkey.xcodeproj -scheme vkey \
  -destination 'platform=macOS' -derivedDataPath /tmp/vkey-dd \
  -only-testing:vkeyTests/TypoPhraseMeasurementTests \
  -only-testing:vkeyTests/TypoSyntheticMeasurementTests \
  -only-testing:vkeyTests/TypoRealTextMeasurementTests test
```

Every test build (every worktree, plus a running Debug vkey) shares the `dev.longht.vkey.dev`
UserDefaults domain, so a test run elsewhere can flip settings under you. The measurement suites
therefore pin every typing-path setting in the process-local argument domain
(`MeasurementTyping.applyMeasurementDefaults` → `PinnedDefaults`, `vkeyTests/Helpers/`) and write
nothing to the shared domain; a new `Defaults` key read on the typing path must be pinned there too.
`SyllableMeasurementTests` pins its own golden-config keys the same way. Ordinary tests that must
change a setting use `DefaultsSnapshot`, which removes a key on restore if it was not stored before,
and tests that need a scratch `UserDefaults` use `InMemoryUserDefaults` (a named suite leaves an
empty `.plist` in `~/Library/Preferences` on every run).

Formatting is manual; there is no formatting build phase in this personal fork.

Releasing is scripted end-to-end — do NOT hand-run the archive/notarize steps:
`Tools/release_build.sh X.Y` (see [RELEASE.md](RELEASE.md)).

## Architecture

### Data Flow
```
Keyboard Event → EventHook (CGEvent tap) → InputProcessor
    → WordBuffer → Engine (Telex/VNI) → TiengVietTransformer.transform()
    → EmitPlan (FocusedFieldClassifier) → ReplacementSender → EventSimulator
```

### Module boundary: `VKeyCore` package vs. `vkey` app

The pure typing core is a **local Swift package**, `Packages/VKeyCore`
(swift-tools 5.10, Swift 5 language mode, `.macOS(.v14)`), linked into the `vkey`
target and visible to `vkeyTests` (`@testable import VKeyCore` next to
`@testable import vkey`). The package may import **only Foundation** — no `AppKit`,
`CoreGraphics` events, `Defaults`, `Bundle.main`, singletons from the app. The
compiler enforces the part that matters most: the package declares no dependencies,
so `import Defaults` / `import vkey` (or any app type) inside it does not compile.
System frameworks (`AppKit`, `SwiftUI`…) are not something SwiftPM can forbid;
`vkeyTests/MigrationAndAppTests/CoreBoundaryTests.swift` fails if any core file
imports anything but Foundation. Settings enter through
parameters (`EngineOptions`, `TypingEnvironment`, `SpellDecisionConfig`, closures
for dictionary lookups); `App/InputSettingsBridge.swift` is where `Defaults` /
`LexiconManager` turn into those values. App code that uses a core type needs
`import VKeyCore`; core API the app calls must be `public` (explicit `public init`
for structs the app constructs — memberwise inits are internal).

Quick check: `swift build --package-path Packages/VKeyCore` builds the core alone.

**`Packages/VKeyCore/Sources/VKeyCore/`**

*Engine/* - Vietnamese typing logic
- `EngineOptions.swift` - Explicit options struct injected into engine operations
- `TiengViet.swift` - Vietnamese syllable model: tone marks (DauThanh), diacritics (DauMu), immutable consonant Tries, vowels
- `TiengVietParser/Transformer/Validator.swift` - parse a syllable, place marks, reject impossible ones (phonotactics)
- `Telex.swift` / `VNI.swift` / `TypingMethod.swift` - Input methods following the `TypingMethod` protocol; `TypingMethods.makeEngine()`
- `QuickTelex.swift` - UniKey-style shorthand for Telex (`cc→ch`…, `f→ph`…, final `g→ng`…), off by default; rewrites only `TiengVietState`, `WordBuffer.keys` stay raw

*Input/* - Word state, diffing & commit decisions
- `TypingEnvironment.swift` - Options + dictionary closures `WordBuffer` needs; built per event by `App/`
- `EmitPlan.swift` - Type-enforced NFC/NFD axis + transport plan invariant (`Replacement.init` stays `fileprivate`)
- `WordBuffer.swift` (+`WordBuffer+Transitions.swift`) - Syllable buffer, recovery mode, snapshot rollback, `dd` toggle
- `TextDiff.swift` - NFC grapheme & NFD scalar diffing + UTF-16 caret step-back
- `AutoCapitalizer.swift` - Sentence-start auto-capitalization state machine
- `MacroExpander.swift` - `Macro` + matching (exact + auto-capitalized variant) & case preservation
- `MacroTextFormat.swift` - UniKey / OpenKey `.txt` macro files (parse, export, merge-skipping-duplicates), format notes cite their sources
- `SpellDecisionEngine.swift` - Keep Vietnamese vs restore English decision logic over a `SpellLexicon`
- `CommitPolicy.swift` - Word-ending evaluation: who may be auto-corrected (`isTypoCorrectionShape`), lazy typo ranking (`LazyBox.swift`) in three tiers — basic, extended, deep — where a full ranking over all tiers wins whenever its top completes a phrase; a cheap staged fix with no context evidence (`k/c` initial spelling, dropped Telex mark double) is overruled by a context-evidenced candidate whose pair score with the previous word is ≥ `cheapFixOverruleGapBits` higher (`tôi` + `koong` → "không"), and a repeated-key / dropped-mark half fix is abandoned (not applied) when the same word plus marks, or a missing-letter variant, is ≥ `halfFixAbstainZipfGap` more frequent (`cũng` + `noii` no longer → "noi"); before that rule, `resolvingHalfFix` weighs the half fix against the same letters plus marks by `TypoCorrector.contextualBits` (zipf·log2 10 + pair PMI ≈ log2 P(word | previous)): ≥ `halfFixPromoteBits` (4) higher with pair ≥ `halfFixPromoteMinPairBits` (1) → promote the marked word, tagged `Candidate.markedByContext` so it counts as context evidence (`kẻ` + `qquaay` → "quấy"); ≥ `halfFixAbstainBits` (1) higher → abstain (`gặp` + `bba`); the same weighing runs against another reading of the same raw keys — an adjacent-key slip for a repeated key (`thoại của thu` + `lajj` → abstain, "lại" over "lạ"; `cô` + `niis` → "nói"), a missing letter for a dropped mark double or a `k/c g/gh ng/ngh` spelling fix (`không dám` + `naanj`, `săn` + `cim` → abstain) — abstaining at ≥ `halfFixRivalAbstainBits` (2), promoting at ≥ 4 like above (GĐ9); a marked word that already dominates the half fix (`isDominatedBase`) is confident against rivals without evidence that are ≥ `dominantMarkedRivalBits` (2) less likely in context, for raw keys ≥ `relaxedRepeatPlusMinKeys` (`cũng` + `noii` → "nói"; `cco` still ambiguous); at sentence start (no left context) the same rule runs on zipf alone over the deep ranking (`ongg` kept, `anhh` → "anh"); a forward ranking that is not confident is re-judged with `evidenceConfidenceMargin` (0.5 instead of `confidenceMargin` 1.0, `TypoCorrector.relaxingEvidenceMargin`) when its top has context evidence and is a guess edit (`KeySpaceEdit.isGuessEdit`: drop / swap / insert mark / adjacent / insert key) or a `repeatPlus` over ≥ `relaxedRepeatPlusMinKeys` (4) raw keys, the typed word is not a real syllable and the raw keys are not an abbreviation shape; the smaller margin applies only against rivals without evidence that are not safe-without-context edits (`tiếp tục` + `teho` → "theo", `đọc` + `vanh` kept); a guess edit is not applied when the typed word is a real syllable that forms a dictionary phrase with the candidate (reduplication first half, "thoai thoải"); after a Vietnamese left context, a guess edit WITHOUT context evidence is applied when it is uncontested (`CommitPolicy.uncontestedGuess` → `TypoCorrector.markingUncontested`, `Candidate.uncontested` counts as `isAutoApplicable`): the full ranking over all three tiers has no evidenced candidate and the top leads the runner-up by `uncontestedGuessGap` (1.5, drop), `uncontestedSwapGap` (0.25, swap of two adjacent keys — GĐ19: its runner-up is usually the much rarer drop-first-key reading, `anof` → "nào" over "ào", `otoi` → "tôi" over "ôi") or `uncontestedInsertGap` (0.75 since GĐ20, insert mark / adjacent / insert key; `uncontestedToneChangeGap` 1.0 when the candidate's tone differs from a tone the user already typed — `lams` "lám" is not "làm", `TypoCorrector.changesTypedTone`), a sole candidate needs zipf ≥ `uncontestedSoleMinZipf`; only for raw keys ≤ `maxInsertKeyKeys`, with a vowel (VNI: or a mark digit), not an abbreviation shape, typed word not a real syllable, unmarked result only from ≥ `uncontestedUnmarkedMinKeys` (4) keys, not for a user-capitalized first letter on the raw-keys path (`unchangedRawTypoDecision`) or in retro; a confident basic-tier guess without evidence does not block it (`khac` → "khác", not "kha"); at sentence start it is left to `retroCorrection` (`nooikj` → "nội", `labgf` → "làng"); `SpellDecision` → `CommitAction`; `retroCorrection` re-ranks a non-word previous word, or one vkey itself auto-corrected on the previous Space, over basic + extended + deep variants with the just-committed word as right context (`TypoCorrector.rank(rightContext:)`) and rewrites both only when confident and the pair forms a phrase, or when the top is an uncontested guess (`uncontestedGuess`, mostly sentence-start words: `molwis` + `veef` → "mới về"; also over a word vkey auto-corrected on its Space — blocking that lost 2 correct cases and saved none); for a word vkey auto-corrected on its Space, retro keeps it when its `contextualBits` with both neighbours beat the retro pick by ≥ `TypoCorrector.retroKeepCorrectionBits` (4; `cuua` → "của" + `tooi` stays "của tôi", not the dictionary phrase "vua tôi"), and, when nothing was accepted and that word was only a half fix (repeated key / `dropDoubledMark`), upgrades it to the same letters plus marks that beat it by ≥ `retroHalfFixUpgradeBits` (4) even without a dictionary phrase (`chhi` → "chi", then `nhaf` → "chỉ nhà") (GĐ11); on a RAW previous word, a dictionary-phrase retro pick gives way to another candidate whose `contextualBits` is ≥ `TypoCorrector.retroRivalBits` (2) higher and whose two-sided `pairScore` is ≥ `retroRivalPairBits` (1.5) higher (`vaoo` + `thanhf` → "vào thành", not "cao thành"; "cái gì" stays) (GĐ13); when nothing was accepted for a word vkey auto-corrected on its Space, the candidate with the highest two-sided `contextualBits` replaces it when it beats it by ≥ `TypoCorrector.retroRecheckBits` (4), even without a dictionary phrase — the mirror of `retroKeepCorrectionBits` — unless the auto-correction was a pure repeated-key fix and the rival a `repeatPlus` (`laixx` → "lại", then `suaats` → "lãi suất"; `chho` + `trar` stays "cho trả") (GĐ14); it also replaces it when the rival beats it by only ≥ `TypoCorrector.retroRecheckLowBits` (1) but its two-sided `pairScore` is ≥ `retroRecheckPairBits` (3) higher, and a `dropDoubledMark` auto-correction is likewise not traded for a `repeatPlus` (`lamff` → "là", then `cachs` → "làm cách"; `saao` + `oong` stays "sao ông") (GĐ15); the keep rule needs only ≥ `TypoCorrector.retroKeepFullCorrectionBits` (1) when the auto-correction was a full fix, not a repeated-key / `dropDoubledMark` half fix (`cuaa` → "của", then `minhf` stays "của mình", not "cha mình"), and a half fix with nothing accepted is replaced by the best `repeatInsert` candidate that beats it by ≥ `retroRepeatInsertBits` (6) with two-sided `pairScore` not lower (`retroRepeatInsertPairBits` 0; `hhi` → "hi", then `nawm` → "hai năm"; `gaa` + `ddinhf` → "gia đình") (GĐ18); `realWordHabitCorrection` lets a REAL word that is out of phrase be fixed when exactly one basic-tier variant forms a dictionary phrase the user habitually types (`TypoCorrector.realWordPhraseCorrection`, cheap pre-check via `PersonalUsage.habitualNext`, same tone/vowel marks only). GĐ10 (from real typing logs of two machines): chat teen-code ending in `k` (`KeySpaceCorrector.looksLikeTeenCodeK`: 3–5 ASCII keys, valid initial, one vowel, final `k` — `hok`, `thik`, `bik`) gets only deterministic fixes (`allowsTeenCodeKFix` / `abstainingOnTeenCodeK`; retro still takes a guess that forms a phrase with the next word); a doubled final Telex tone key that only drops back to a rare word without context evidence (Zipf < `TypoCorrector.toneEscapeMinZipf` 3.5 since GĐ22: `nass` stays "nas", not "ná") is an intentional tone escape, not a repeated key (`abstainingOnRareToneEscape`: `poss` stays "pos", not "pó"); a repeated key inside the initial consonant cluster (`KeySpaceCorrector.hasDoubledInitialConsonant`: `khhach`, `ttre`, VNI `rra6t`; Telex `dd` excluded) after a left context lets `resolvingHalfFix` promote the marked word without the pair floor when it beats the half fix and every rival by ≥ `doubledInitialPromoteBits` / `doubledInitialRivalBits` (3) and the half fix has Zipf < `doubledInitialMaxHalfFixZipf` (5.25 — `mmays` is not "mấy"), and lets `uncontestedGuess` mark a `repeatPlus` whose second step only adds marks as uncontested at gap 1.0, forward and retro (GĐ21: at any repeat position, below). GĐ12: at the very end of `tieredRanking`, a staged basic-tier `initialSpelling` fix without context evidence is abandoned (raw kept for `retroCorrection`) when the full ranking has an `adjacentKey` / `insertKey` / `dropAdjacentExtra` reading whose `contextualBits` is at most `TypoCorrector.initialSpellingRivalBits` (3) below it (`kaf` → not "cà" after `địa đạo`, VNI `kam2` → not "càm"; `kais` → "cái" unchanged). GĐ21: `uncontestedGuess` marks a `repeatPlus` whose second step only adds marks to a repeated-key half fix as uncontested at ANY repeat position, not only the initial consonant (`TypoCorrector.uncontestedRepeatMarkGap` 1.0: `bietts` → "biết", VNI `cacch` → "cách"), and in `retroCorrection` such an uncontested `repeatPlus` equal to the word already shown counts as nothing accepted, so the recheck rules can still replace it (`moiss` → "mọi", then `bieets` → "mới biết"); `dropAdjacentExtra` is uncontested at `uncontestedAdjacentExtraGap` (0.25) instead of `uncontestedInsertGap` (`bansd` → "bán")
- `LeftContext.swift` / `TypoUndoTracker.swift` - Left-context words for autocorrect (+ the previous word when it was *not* a real syllable or was auto-corrected, kept for one word as a retro-correction candidate — also after a `.keepRaw` decision such as a cancel residue autocorrect abandoned; only `.restoreRawEnglish` makes a word ineligible, `InputProcessor.snapshotPendingCommit`); ⌫-undo-after-autocorrect state (a retro correction undoes both words)
- `TypoMissTracker.swift` - Personal typo book feed: a broken word vkey KEPT on Space (`armKept`, restorable when ⌫ brings it back into the buffer, else exactly `shown.count + 1` ⌫ before the first letter) or an undone autocorrection (`armUndone`), then edited / retyped into a real syllable whose raw keys are 1–2 Damerau steps away (`StringDistance.damerauLevenshtein`) → `.missed` / `.wrongCorrection` at the next word end (`InputProcessor+TypoBook`); ⌫ past the word, click, shortcuts cancel. `TrustedTypoPairs` (same file) enters `TypoCorrector.Lookup.trustedTypos`; `CommitPolicy.evaluate` applies a trusted pair before ranking when the typed word is not a real syllable, typo correction is allowed (`allowsTypoCorrection`) and the raw keys are not English (`trustedCorrection`); empty table = old behaviour
- `KeySpaceCorrector.swift` / `TypoCorrector.swift` - One-step key-space variants re-typed through the real engine: basic tier (drop repeated / any key, collapse runs, swap, `k/c g/gh ng/ngh` initial spelling) and, only for non-words after a Vietnamese left context, an extended tier (insert one mark key, QWERTY-adjacent key — `KeyLayout/QwertyNeighbors.swift`) and a deep tier (`deepVariants`: insert one missing letter — only up to `maxInsertKeyKeys` = 8 raw keys —, repeated key + one more extended edit, repeated key + one inserted letter (`repeatInsert`, GĐ16: `hhi` → "hai", `rongg` → "trong"; only when the de-duplicated keys are ≤ `maxRepeatInsertBaseKeys` = 5, weight `TypoCorrector.repeatInsertWeight` -2.5, the inserted letter must keep the de-duplicated word's letters in order — `sse` is not `bse` "bé" —, treated as `repeatPlus` by the retro rules, and a `repeatInsert` rival without context evidence does not block confidence); GĐ17: a confident deterministic repeated-key fix that forms a phrase gives way to the same letters plus marks when that word has context evidence and beats it by ≥ `TypoCorrector.phraseRepeatMarkedBits` (4) and stays confident (`CommitPolicy.promotingMarkedOverPhraseRepeat`: `gia` + `ddinnh` → "đình"), and `resolvingHalfFix` promotes a `repeatInsert` with context evidence that beats a repeated-key half fix by ≥ `repeatInsertRivalPromoteBits` (8) with pair ≥ `halfFixPromoteMinPairBits` (`kinh` + `dannh` → "doanh"); skipped above `maxDeepTierKeys` = 10 raw keys) that may auto-apply only when they complete a phrase. All tiers type variants through one `KeySpaceCorrector.PrefixTyper` (cached `WordBuffer` state per prefix of the raw keys — `WordBuffer` is a value type and `newWord()` clears it, so results equal fresh typing; `testPrefixTyperMatchesFreshTyping`); the deep tier drops a variant as soon as the engine stops processing (`liveBuffer`), which only removes non-syllables. Dropping half of a Telex `aa ee oo dd` pair is `dropDoubledMark`, not a deterministic repeat (it changes the word). Dropping a key that is QWERTY-adjacent to the Telex tone key right before it, after a vowel (`donjk` → "dọn", `luownjhg`), is `dropAdjacentExtra` (GĐ10; weight `TypoCorrector.dropAdjacentExtraWeight` -1.0 vs `dropKey` -1.5, a guess edit, uncontested at `uncontestedAdjacentExtraGap` (0.25 since GĐ21); `QwertyNeighbors.areAdjacent`). Dropping a key QWERTY-adjacent to the LETTER key right before it (`xinm` → "xin", `luisc` → "lúc"; a Telex mark key only before any vowel, `thjam` → "tham") is `dropNeighborExtra` (GĐ22, from the typo books of two machines): weight = `dropKey`, uncontested at `TypoCorrector.uncontestedNeighborExtraGap` (1.25 instead of 1.5), re-checked by retro like `dropKey`; raw keys that look like an abbreviation only because the second key slipped (`KeySpaceCorrector.isAbbreviationOnlyByNeighborSlip`: `lkusc`, `nmos`) may still take it when the word has Zipf ≥ `neighborSlipAbbreviationMinZipf` (4.5 — `gvien` "giáo viên" is not "gien"). A tone key between two consonants that form a valid initial (`pjhast`: p·j·h = ph) does not make the raw keys an abbreviation shape (`looksLikeAbbreviation`). Ranked by edit type + syllable frequency + `PhraseSegmenter` gain; `.correctTypo` only when confident — a repeated-key fix that forms no phrase does not block the same letters plus marks that do (`TypoCorrector.isDominatedBase`: `tta` → "tả" after "mô"). Chat abbreviations (`hqua`, `mng`, `tgian`) are not read as a missing / extra letter (`KeySpaceCorrector.isAbbreviationMisread`, raw-key branch). English words are phrase-fixed only by an inserted mark key after Vietnamese context (ranked without the deep tier, `TypoContext.withoutDeepTier`, also for the final candidate), never when on the instant-restore list. A short ALL-CAPS acronym (`SpellDecisionEngine.isLikelyEnglishAcronym`: `OCR`) is never typo-corrected on the raw-keys path, matching `decide`; tech abbreviations the lexicon package lacks go in `EmbeddedLexiconData.englishWords` (always merged — `ocr` after a Vietnamese word was read as a swap of `cor` → "cỏ")
- `BigramTable.swift` - Read-only adjacent-syllable counts from Wikipedia (`vkey/Resources/autocorrect-bigrams.bin`, built by `Tools/count_bigrams.py`, format documented in the file): PMI of a pair, `.absent` bound when two common syllables never meet, `.unknown` otherwise. Enters ranking through `TypoCorrector.Lookup.bigrams` (empty table = old behaviour). In `TypoCorrector.rank`: PMI above `pairFloorBits` adds to the score (and to confidence only for candidates without a dictionary phrase); a pair that is ≥ 0.3% of the previous word's occurrences and ≥ 100 counts (`collocationMinShare` / `collocationMinCount`, stepped down from 1% × 300 in GĐ4, table in CHANGELOG) is a *corpus collocation* (`Candidate.corpusCollocation`, forward path only; likewise a personal phrase typed ≥ `TypoCorrector.personalEvidenceMinCount` (5) times — `Candidate.personalCollocation`, GĐ10, context stays `.personalPhrase`) — context evidence for guess edits (`hasContextEvidence`) and for `isDominatedBase` (`tôi` + `khongg` → "không"), but never a phrase match for the English path or retro correction; two dictionary phrases are separated only by a PMI gap ≥ `phrasePairGapBits` ("bóng đá" / "bông đá")
- `PhraseSegmenter.swift` - DP segmentation of the last ≤ 3 words + candidate into 2–4 syllable phrases (`autocorrect-phrases.txt`, Wikipedia frequency); a candidate scores its marginal gain, so it gets nothing for overlapping a phrase the previous words already closed. Phrase frequency only reorders two candidates that both complete a phrase
- `VietnameseText.swift` / `StringDistance.swift` / `UnknownSyllablePolicy.swift` - Shared string helpers, tone-placement-invariant `VietnameseSyllableKey` (shared by `SyllableIndex`, `AutocorrectDictionary`, `LexiconManager`, `PersonalUsage`), Levenshtein, unknown-syllable policy

*KeyLayout/* - `KeyboardUS.swift` (key code → character) · `Keys.swift` (`TaskKey`)

**`vkey/` (app target)**

**App/** - Application lifecycle, coordination, settings & migration
- `AppDelegate.swift` / `WindowCoordinator.swift` / `AccessibilityWatchdog.swift` - Lifecycle, window/activation-policy orchestration, trust polling & 2s revocation/tap-health/secure-input watchdog
- `AppState.swift` - Observable state container with Combine publishers for enabled state, typing method, Smart Switch transitions, and per-app input mode memory
- `InputProcessor.swift` (+`InputProcessor+Commit.swift`) - Keyboard event coordinator only: key routing, word lifecycle, wiring `WordBuffer`, `AutoCapitalizer`, `CommitPolicy`, `MacroExpander`, `EmitPlan`, `ReplacementSender`
- `ReplacementSender.swift` - The **single emission point** of the typing path (`EventSimulator.sendReplacement` caller + ⌥⌫ raw-restore retype) and per-app sending strategy; `allowsMultiWordRewrite` gates retro correction (no `axDirect`, no terminals)
- `TypoCorrectionExceptions.swift` - "Chữ không tự sửa" list (Defaults `typo-correction-exceptions`); a raw word enters it only on the SECOND ⌫ undo (first undo → `typo-undo-once`); since GĐ10 an undo is recorded (exceptions, `recordTypoUndo` phrase penalty) only when the restored raw word is then committed unchanged by a word-ending key (`TypoUndoTracker.holdRejection` / `resolveRejection`) — ⌫ again to delete the word, more keys, Esc or a new word drop it
- `InputSettingsBridge.swift` - The one place `Defaults` / `LexiconManager` become pure core values (`TypingEnvironment.current`, `SpellDecisionConfig.currentFromDefaults`, `SpellDecisionEngine.shared`, `TypoCorrector.Lookup.current`)
- `Setting.swift` / `SettingsModels.swift` / `ThemeModels.swift` / `DefaultsDerivedCache.swift` - Persistent settings (incl. `Defaults.Serializable` conformances of core types) & cached derived values
- `UserDataMigration.swift` / `UserDataExport.swift` / `UpgradeBackupPrompt.swift` / `StartupMigrations.swift` - Backup/restore & idempotent startup migrations
- `AppCommands.swift` / `AppIntents.swift` - Shortcuts intents + `vkey://` URL commands (URL gated by `url-scheme-enabled`, off by default); state-changing commands only
- `Updater.swift` - Sparkle wrapper · `FileExportService.swift` - shared `NSSavePanel`/`NSOpenPanel` JSON/text helpers

**Platform/** - macOS system interaction
- `EventHook.swift` - Global CGEvent tap for keyboard interception (requires Accessibility permission); `needsKeystrokeSnapshot` skips the synchronous AX snapshot for ⌘/⌃/⌥ keys and when typing + Smart Switch are both off; per-event toggles come from `HotPathFlags` (cached `Defaults`, `App/Setting.swift`)
- `SecureInputMonitor.swift` / `RemoteInputPolicy.swift` / `ModifierHotkeyTracker.swift` - Secure Input scoping, Screen Sharing / remote-desktop stand-aside, and modifier-only hotkeys (⇧⌥ toggle + single ⌃/⌥ "keep word as typed" tap → `WordBuffer.keepsAsTyped`)
- `EventSimulator.swift` / `AXDirectInjector.swift` - Synthetic CGEvent posting + Accessibility direct value replacement for Spotlight/omnibox
- `AppCompatibilityRegistry.swift` - Single source of truth (callers use it directly, no forwarders) for per-app sending strategies, NFC/NFD classification, terminals, browsers, overlays, remote viewers, and `canonicalAppBundle`
- `Focused.swift` / `AXHelpers.swift` / `FocusContextTracker.swift` - Accessibility API helpers, `FieldKind` (per-keystroke `snapshot` caches the tree walk by focused-element identity for 2 s, cleared by every `refreshAsync`), and coalesced focus tracking
- `HotPathMeter.swift` - Opt-in tap-callback meter (`debug-hot-path-meter`; `notifyutil -p dev.longht.vkey.hotpath.dump` → `/tmp/vkey-hotpath.txt`): callback time, AX messages per key, mid-word axis flips. Measure with it before touching the per-key AX path (`Tools/probe/README.md`, "GĐ3")
- `FocusedFieldClassifier.swift` - App + focused `FieldKind` → NFC/NFD axis and browser-chrome flag of an `EmitPlan`
- `FloatingHUDPanel.swift` / `ToggleHUDWindow.swift` / `NoticeHUDWindow.swift` - Borderless floating HUDs · `AccessibilityPermissionPane.swift` · `InputSourceMonitor.swift`
- `ModifierFormatting.swift` - Canonical macOS modifier glyph formatting (`⌃⌥⇧⌘`, AppKit — kept out of the core)

**Lexicon/** - Embedded word lists (`Resources/syllables.txt`, offline English fallback `Resources/english-common.txt` built by `Tools/clean_english_lexicon.py` via SCOWL + OEWN + wordfreq) + GitHub `lexicon-update.json` fetch path; `AutocorrectDictionary.swift` reads the autocorrect-only data (`Resources/autocorrect-syllables.tsv`, `autocorrect-phrases.txt`, `autocorrect-bigrams.bin` (`Tools/count_bigrams.py`, Wikipedia pair counts, ≤ 1.5 MB, byte-deterministic), built by `Tools/build_autocorrect_dict.py` (underthesea + Kaikki vi/en wiktionary + UD-VTB) → `Tools/count_phrase_freq.py --update-syllables` (bot-filtered Wikipedia frequency + syllable rescue) → `Tools/mine_collocations.py` (NPMI + LLR + Left/Right Branching Entropy + Accessor Variety + C-value; rerun it after the first two)). Phrases + their prefixes live in `CompactPhraseTable` — local package `Packages/VKeyPhraseTable`, always compiled `-O` (`unsafeFlags`) because at Debug `-Onone` the hand-written pointer code was ~45% slower per lookup than the stdlib `Dictionary`; with `-O` it is faster even in Debug (one UTF-8 blob + two open-addressing `UInt32` hash tables, prefixes point into the blob; ~2.5 MB instead of ~6.1 MB heap for `[String: Int]` + `Set<String>`). The app maps the prebuilt `Resources/autocorrect-phrases.bin` read-only (`mmap`, no build at launch, clean pages outside the footprint; header stores the `.txt` size + SHA-256) and builds from `.txt` only when the `.bin` is missing, corrupt or its recorded `.txt` size differs. **After changing `autocorrect-phrases.txt` (or `VietnameseSyllableKey` normalisation, or `hashBytes`) regenerate it:** `TEST_RUNNER_VKEY_UPDATE_PHRASE_BIN=1 xcodebuild … -only-testing:vkeyTests/CompactPhraseTableTests/testBundledBinaryMatchesText test` — that test fails on a stale `.bin`, and `Tools/release_build.sh` refuses to release when the SHA-256 differs. `CompactPhraseTableTests` checks every key of both the built and the mapped table against the old structures. Memory per table: `MemoryFootprintMeasurementTests` (opt-in, `/tmp/vkey-memory-measure.txt`); startup milestones: `App/StartupTrace.swift` (`OSSignposter` + log, category `startup`)
**Stats/** - Local-only usage statistics (`UsageStatistics.swift`, `StatsModels.swift`, `StatsStore.swift`, `PhraseTracker.swift`, `PersonalDictMiner.swift`, `SmartSwitchLearner.swift`). Long-lived models live in `stats/models/`: `meaningful-usage.json` (`MeaningfulUsageModel`) and `typo-book.json` (`TypoBookModel`, personal typo book: per raw → word pair `applied` / `missed` / `undone`, ×0.8 weekly decay, seeded once from the week's `typoCorrectionLog`; a pair with `applied + missed ≥ 3`, at least one `missed` (autocorrections alone never earn trust — a wrong one may be fixed by hand later instead of ⌫) and no undo left is trusted — `UsageStatistics+TypoBook.trustedTypoPairs()`, empty when `statistics-enabled` is off); both are in the backup export (`UserDataExport.typoBook`) only with statistics
**View/** - SwiftUI organized by role: `DesignSystem/`, `MenuBar/`, `Settings/`, `Sheets/`, `HUD/`, `Onboarding/`, `DonateView.swift`
**Marketing/** - `--export-marketing` screenshot exporter (dev tool, Debug builds only)

### Dependencies (Swift Packages)
- **VKeyCore** - local package `Packages/VKeyCore` (see above)
- **VKeyPhraseTable** - local package `Packages/VKeyPhraseTable`: `CompactPhraseTable` only (Foundation/Darwin), built `-O` in every configuration
- **Defaults** - UserDefaults wrapper
- **KeyboardShortcuts** - Shortcut recording/binding
- **LaunchAtLogin** - Auto-start functionality
- **Sparkle** - Silent auto-update; drives `appcast.xml` and the whole release flow

The Settings window is hand-built SwiftUI (`View/Settings/VKSettingsView.swift`),
not the `Settings` package. `vkey` and `vkeyTests` use Xcode `PBXFileSystemSynchronizedRootGroup`, so adding/moving/deleting files syncs automatically without editing `project.pbxproj`; files under `Packages/VKeyCore/Sources/VKeyCore/` are picked up by SwiftPM the same way.

## Working copy location

The maintainer's checkout lives at `/Volumes/DATA/Claude/vkey` (`~/Desktop/Claude`
is a symlink to `/Volumes/DATA/Claude`). It moved there on 2026-08-23, **out of
iCloud Drive**, because syncing it had produced conflicted copies of `.git/index`
itself — five of them, `index 2` … `index 6`, May–June 2026 — plus three under
`.codegraph/`, one a duplicated live SQLite database. That race is gone; the
rules below survive it only as rationale.

Note `getcwd(2)` returns the physical path, so tools see `/Volumes/DATA/Claude/vkey`
even when you `cd` in via the Desktop symlink.

1. **Never point `-derivedDataPath` inside the repo.** Everything documented
   here writes to `/tmp` — `Tools/release_build.sh` uses `/tmp/vkey-<ver>-*`,
   `Tools/capture_marketing.sh` uses `/tmp/vkey-marketing-dd`, and the
   commands above use `/tmp/vkey-dd`. Xcode's GUI builds go to the shared
   `~/Library/Developer/Xcode/DerivedData`, also outside the repo. This is now
   about keeping the repo small, not about sync: an ad-hoc run with a relative
   path once left **637 MB** in `build/`. `.gitignore` does not delete anything —
   anything worth ignoring is worth deleting.

2. **Conflicted copies are legacy.** iCloud named them `<name> <n>`; nothing
   generates them any more, but old ones may still be lying around. To sweep —
   the pattern skips look-alike filenames by requiring the original to exist:

   ```bash
   find . \( -name "* [0-9]" -o -name "* [0-9].*" \
          -o -name "* [0-9][0-9]" -o -name "* [0-9][0-9].*" \) -print0 |
   while IFS= read -r -d '' f; do
     orig=$(printf '%s' "$f" | sed -E 's/ [0-9]{1,2}(\.[^.\/]+)?$/\1/')
     [ -e "$orig" ] && echo "$f"
   done
   ```

   Review the list, then delete. Follow with `git fsck` and `git status` to
   confirm the repo is intact.

## Vietnamese Linguistics Reference

**Telex keys**: s=sắc, f=huyền, r=hỏi, x=ngã, j=nặng, aa=â, oo=ô, ee=ê, aw=ă, ow=ơ, uw=ư, dd=đ

**VNI keys**: 1=sắc, 2=huyền, 3=hỏi, 4=ngã, 5=nặng, 6=circumflex, 7=horn, 8=breve, 9=đ
