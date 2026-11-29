# vkey Architecture Deep Dive

This document provides a comprehensive technical analysis of how vkey, the macOS Vietnamese Input Method Editor (IME), processes keyboard input and transforms it into Vietnamese text with diacritical marks.

## Table of Contents

1. [High-Level Architecture](#high-level-architecture)
2. [Platform Layer](#platform-layer)
3. [Engine Layer](#engine-layer)
4. [Data Flow](#data-flow)
5. [Key Algorithms](#key-algorithms)
6. [Performance Optimizations](#performance-optimizations)
7. [Security Considerations](#security-considerations)
8. [7-Stage Processing Pipeline (2.0)](#7-stage-processing-pipeline-20)
9. [Summary](#summary)

---

## High-Level Architecture

vkey follows a layered architecture that separates platform-specific macOS integrations from the Vietnamese language processing engine:

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                              USER INPUT                                      │
│                           (Physical Keyboard)                                │
└─────────────────────────────────────────────────────────────────────────────┘
                                     │
                                     ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                           PLATFORM LAYER                                     │
│  ┌─────────────────┐  ┌─────────────────┐  ┌─────────────────────────────┐  │
│  │   EventHook     │  │ EventSimulator  │  │       Focused               │  │
│  │ (CGEvent tap)   │  │ (Key injection) │  │ (Accessibility API)         │  │
│  └────────┬────────┘  └────────▲────────┘  └──────────────▲──────────────┘  │
└───────────┼────────────────────┼──────────────────────────┼─────────────────┘
            │                    │                          │
            ▼                    │                          │
┌─────────────────────────────────────────────────────────────────────────────┐
│                           APPLICATION LAYER                                  │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                        InputProcessor                                   │ │
│  │  - Maintains word state (TiengVietState)                               │ │
│  │  - Delegates to typing engine (Telex/VNI)                              │ │
│  │  - Calculates diff and triggers text replacement                       │ │
│  └────────────────────────────────┬───────────────────────────────────────┘ │
└───────────────────────────────────┼─────────────────────────────────────────┘
                                    │
                                    ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                             ENGINE LAYER                                     │
│  ┌───────────────────────────────────────────────────────────────────────┐  │
│  │                        TypingMethod Protocol                           │  │
│  │            ┌────────────────┐    ┌────────────────┐                   │  │
│  │            │     Telex      │    │      VNI       │                   │  │
│  │            │  (s=sắc, w=ư)  │    │  (1=sắc, 7=ư)  │                   │  │
│  │            └───────┬────────┘    └───────┬────────┘                   │  │
│  └────────────────────┼─────────────────────┼────────────────────────────┘  │
│                       │                     │                                │
│                       └──────────┬──────────┘                                │
│                                  ▼                                           │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                       TiengVietState (Immutable)                        │ │
│  │   - chuKhongDau: [Character]  (raw input without diacritics)           │ │
│  │   - dauThanh: DauThanh        (tone mark: sắc, huyền, hỏi, ngã, nặng) │ │
│  │   - dauMu: DauMu              (diacritical: mũ, móc, trăng)           │ │
│  │   - gachD: Bool               (đ stroke)                               │ │
│  └─────────────────────────────────┬──────────────────────────────────────┘ │
│                                    │                                         │
│                                    ▼                                         │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                      TiengVietParser (Pure)                             │ │
│  │   Parses: [Character] → ThanhPhanTieng                                 │ │
│  │   - phuAmDau: Initial consonant cluster (kh, ng, ngh, tr...)          │ │
│  │   - nguyenAm: Vowel cluster (a, oa, uoi, ươi...)                      │ │
│  │   - phuAmCuoi: Final consonant (c, ch, m, n, ng, nh, p, t)            │ │
│  │   - conLai: Remainder (invalid characters)                            │ │
│  └─────────────────────────────────┬──────────────────────────────────────┘ │
│                                    │                                         │
│              ┌─────────────────────┴─────────────────────┐                   │
│              ▼                                           ▼                   │
│  ┌────────────────────────┐               ┌────────────────────────┐        │
│  │  TiengVietValidator    │               │  TiengVietTransformer  │        │
│  │  - needsRecovery()     │               │  - transform()         │        │
│  │  - Vowel+ending rules  │               │  - Apply diacritics    │        │
│  └────────────────────────┘               └────────────────────────┘        │
└─────────────────────────────────────────────────────────────────────────────┘
```

**Boundaries.** `Engine/` and `Input/` are pure Foundation (no `AppKit`, no
`Defaults`, no `LexiconManager.shared`). Everything they need from the outside
world arrives as a value: `EngineOptions`, and for `WordBuffer` a
`TypingEnvironment` (`Input/TypingEnvironment.swift` — options plus the two
dictionary questions). `App/InputSettingsBridge.swift` is the one place that
reads `Defaults` / `LexiconManager` and builds those values;
`InputProcessor` makes one `TypingEnvironment` per event.

---

## Platform Layer

The Platform layer handles all macOS-specific system interactions.

### EventHook.swift

**Purpose**: Intercepts keyboard events at the system level using CGEvent taps.

**Key Mechanisms**:

```swift
// Creates a session-level event tap to intercept keyboard and mouse events
CGEvent.tapCreate(
    tap: .cgSessionEventTap,      // Session-wide interception
    place: .headInsertEventTap,    // Insert at head of event queue
    options: .defaultTap,          // Active tap (can modify/consume events)
    eventsOfInterest: eventMask,   // keyDown, flagsChanged, mouse clicks
    callback: eventTapCallback,
    userInfo: Unmanaged.passUnretained(self).toOpaque()
)
```

**Event Processing Flow**:

1. **Filter non-hardware events**: Only process events from HID system (stateID == 1)
2. **Secure input detection**: Uses private API `CGSIsSecureEventInputSet()` to skip password fields
3. **Delegate to InputProcessor**: For keyDown events when processing is enabled
4. **Mouse click handling**: Clears word buffer on mouse clicks (user may have moved cursor)

```swift
// Security check - skip IME in password fields
if CGSIsSecureEventInputSet() {
    return Unmanaged.passRetained(event)  // Pass through unchanged
}
```

`EventHook` only owns the tap and the callback. The decisions it consults live
in small collaborators next to it:

| File | Role |
|---|---|
| `SecureInputMonitor.swift` | who holds Secure Input, whether it is a background holder, whether to warn or stand aside for a password prompt |
| `RemoteInputPolicy.swift` | Screen Sharing / remote-desktop stand-aside, user-vs-synthetic input source, pre-composed remote text |
| `ModifierHotkeyTracker.swift` | modifier-only hotkeys (arm on press, fire on release if no key was used) |
| `AppCompatibilityRegistry.swift` | per-app sending strategy, NFC/NFD classification, terminals, browsers, overlays, remote viewers, `canonicalAppBundle` |
| `AXDirectInjector.swift` | Accessibility direct value replacement (Spotlight, omnibox) |

### EventSimulator.swift

**Purpose**: Simulates keyboard input to replace typed text with Vietnamese characters.

**Core Algorithm - `TextDiff.calcKeyStrokes`** (`Input/TextDiff.swift`):

```swift
static func calcKeyStrokes(from prevStr: String, to currentStr: String) -> (Int, [Character])
```

This is a diff algorithm that determines:
1. **Number of backspaces** needed to delete the changed portion
2. **Characters to type** to complete the transformation

**Example**:
```
prevStr:    "toi"
currentStr: "tói"  (after pressing 's' for sắc tone)

Common prefix: "t" (length 1)
Backspaces needed: 2 (delete "oi")
Characters to type: ['ó', 'i']
```

**Backspace Delay Handling**:

Some apps (Electron-based, browsers) coalesce rapid keyboard events, causing dropped backspaces:

```swift
// Delay between backspaces for problematic apps
static func sendBackspace(_ count: Int, delayMicroseconds: UInt32 = 0) {
    for i in 1...count {
        backspaceKeyDown.post(tap: .cgSessionEventTap)
        backspaceKeyUp.post(tap: .cgSessionEventTap)
        if delayMicroseconds > 0 && i < count {
            usleep(delayMicroseconds)  // e.g., 1500μs for VS Code
        }
    }
}
```

### Focused.swift

**Purpose**: Queries focused UI elements using macOS Accessibility APIs.

**Key Functions**:
- `element()`: Returns the currently focused AXUIElement
- `snapshot()`: bundle id + role + `FieldKind` in **one** AX round-trip. This is the hot path — it replaced three separate lookups per keystroke
- `fieldKind()`: walks the AX parent chain (capped at 25 levels) to classify the field
- `isSecureField()`: password field detection, so system-wide secure input is attributed to the right app
- `setupAXTimeout()`: caps AX messaging at 100 ms so an unresponsive target app can't stall the tap into being disabled by macOS

**`FieldKind` — the NFC/NFD axis.** How a replacement must be spelled depends on
where the caret is, not only on which app is frontmost:

| Kind | Where | Consequence |
|---|---|---|
| `.webContent` | under an `AXWebArea` (Chromium/Electron page content) | delete/store by scalar → diff in **NFD** |
| `.nativePanel` | inside an `AXSheet` or a dialog-subrole window (`NSSavePanel`) | real AppKit → diff in **NFC** |
| `.windowField` | an ordinary field in the main window | native app: plain text field. Chromium: this is browser chrome, e.g. the omnibox → **NFC + `axDirect`** |
| `.unknown` | AX timed out or the chain broke | keep the per-app default |

The omnibox is the reason `axDirect` exists: its inline autocomplete keeps a
live selection that synthetic backspaces would eat.

**Autocomplete Fix**: Some apps (Safari, Chrome) auto-select suggested text. When replacing text, an extra backspace is needed to clear the selection first.

### The rest of Platform/

Not on the keystroke hot path, but part of the same layer:

| File | Role |
|---|---|
| `ToggleHUDWindow.swift` | the VI/EN capsule in the middle of the screen |
| `NoticeHUDWindow.swift` | transient notices (e.g. the amber clipboard warning) |
| `InputSourceMonitor.swift` | auto-disable when the user switches to another IME |
| `FloatingHUDPanel.swift` | shared borderless floating panel behind the HUDs |
| `FocusContextTracker.swift` | coalesced focus tracking (bundle id + `FieldKind`) |

---

## Engine Layer

The Engine layer contains all Vietnamese language processing logic.

### TiengViet.swift - Data Types and Constants

**Tone Marks (DauThanh)**:
```swift
enum DauThanh: UInt8 {
    case bang = 0    // No tone (ma)
    case sac = 2     // Acute accent (má)
    case huyen = 4   // Grave accent (mà)
    case hoi = 8     // Hook above (mả)
    case nga = 16    // Tilde (mã)
    case nang = 32   // Dot below (mạ)
}
```

**Diacritical Marks (DauMu)**:
```swift
enum DauMu: UInt8 {
    case khongMu = 0  // No diacritical
    case muUp = 2     // Circumflex: a→â, e→ê, o→ô
    case muMoc = 4    // Horn: u→ư, o→ơ
    case muNgua = 8   // Breve: a→ă
}
```

**Syllable Components (ThanhPhanTieng)**:
```swift
struct ThanhPhanTieng {
    var phuAmDau: [Character]    // Initial consonants: ngh, tr, kh...
    var nguyenAm: [Character]    // Vowels: a, oa, uoi, ươi...
    var phuAmCuoi: [Character]   // Final consonants: c, ch, ng, nh...
    var conLai: [Character]      // Invalid remainder
    var viTriDauMu = -1          // Diacritical position
    var viTriDauThanh = -1       // Tone mark position
    var chuaNguyenAmUO = false   // Special "uo" handling flag
}
```

### TiengVietState.swift - Immutable State Container

**Design Pattern**: Immutable state with mutation methods that return new instances.

```swift
struct TiengVietState {
    let chuKhongDau: [Character]  // Raw input
    let dauThanh: DauThanh        // Current tone
    let dauMu: DauMu              // Current diacritical
    let gachD: Bool               // đ stroke flag
    private let _cachedThanhPhan: ThanhPhanTieng?  // Cached parse result
    
    // Mutation returns new state
    func push(_ letter: Character) -> TiengVietState {
        let newChuKhongDau = chuKhongDau + [letter]
        return TiengVietState(
            chuKhongDau: newChuKhongDau,
            dauThanh: dauThanh,
            dauMu: dauMu,
            gachD: gachD,
            cachedThanhPhan: TiengVietParser.parse(newChuKhongDau)
        )
    }
}
```

**Toggle Behavior**: Pressing the same tone/diacritical key twice removes it:
```swift
func withTone(_ tone: DauThanh) -> TiengVietState {
    TiengVietState(
        // ... other fields
        dauThanh: dauThanh == tone ? .bang : tone,  // Toggle off if same
    )
}
```

### TiengVietParser.swift - Syllable Parser

**Pure Function**: No side effects, deterministic output.

**Parsing Algorithm**:
1. Match initial consonant cluster (longest match first)
2. Match vowel cluster (longest match first)
3. Match final consonant
4. Remainder goes to `conLai`

**Special Case - "gi"**:
```swift
// "gi" handling:
// - "gia", "giết" → "gi" is initial consonant, continue parsing vowel
// - "gi" alone → "g" is consonant, "i" is vowel
if matched.lowercased() == "gi" {
    let afterGi = String(remaining.dropFirst(2))
    let hasFollowingVowel = TiengViet.NguyenAm.contains { vowel in
        afterGi.lowercased().hasPrefix(vowel.lowercased())
    }
    if hasFollowingVowel {
        result.phuAmDau = Array(matched)  // "gi" as consonant
    } else {
        result.phuAmDau = [matched.first!]  // "g" as consonant
        result.nguyenAm = [matched.last!]   // "i" as vowel
    }
}
```

### TiengVietTransformer.swift - Character Transformation

**Transformation Order**:
1. Apply đ stroke (d → đ)
2. Apply diacritical mark (mũ/móc/trăng)
3. Apply tone mark

**Diacritical Placement Rules**:
```
Rule 1: "uo" + horn → "ươ" (both vowels get diacritical)
Rule 2: 3 vowels OR 2 vowels + final consonant → place on 2nd vowel
Rule 3: Otherwise → place on first applicable vowel

Examples:
- "tuoi" + horn → "tươi" (both u and o get horn)
- "toai" + tone → "toái" (tone on 2nd vowel 'a')
- "toi" + tone → "tói" (tone on 1st vowel 'o')
```

### TiengVietValidator.swift - Syllable Validation

**Purpose**: Detect invalid Vietnamese syllables and trigger recovery to original input.

**Validation Rules**:
1. **Remainder check**: If `conLai` is non-empty, syllable is invalid
2. **Invalid vowel combinations**: `ae`, `ea`, `ey`, `iy`, `oe`, `uu`, `yi`, `yo`, `yu`
3. **Vowel + final consonant compatibility**:

```swift
static let ValidVowelEndings: [String: Set<String>] = [
    "a": ["c", "ch", "m", "n", "ng", "nh", "p", "t"],
    "ai": [],  // No final consonant allowed
    "ao": [],  // No final consonant allowed
    "uô": ["c", "m", "n", "ng", "p", "t"],
    "ươ": ["c", "m", "n", "ng", "p", "t"],
    // ... more rules
]
```

### Telex.swift & VNI.swift - Input Methods

**TypingMethod Protocol**:
```swift
protocol TypingMethod {
    func shouldStopProcessing(keyStr: String) -> Bool
    func push(char: Character, state: TiengVietState) -> (state: TiengVietState, appliedMark: Bool)
    func pop(state: TiengVietState) -> TiengVietState
}
```

**Telex Key Mappings**:
```
Tone marks:      s=sắc  f=huyền  r=hỏi  x=ngã  j=nặng
Diacriticals:    aa=â   ee=ê     oo=ô   aw=ă   ow=ơ   uw=ư
Special:         dd=đ   w=context-dependent (ơ/ư/ă)
```

**VNI Key Mappings**:
```
Tone marks:      1=sắc  2=huyền  3=hỏi  4=ngã  5=nặng
Diacriticals:    6=mũ(^)  7=móc(horn)  8=trăng(breve)
Special:         9=đ
```

**Stop Processing Detection** (Double-press to cancel) — `Telex.shouldStopProcessing(keyStr:)`.
No regex anywhere: plain suffix tests on the raw key string, in this order.

```swift
// 1. Doubled tone/modifier key — always cancels
if lowerKeyStr.hasSuffix("ss") || ... || lowerKeyStr.hasSuffix("ww") { return true }

// 2. Trailing digit
if let lastChar = lowerKeyStr.last, lastChar.isNumber { return true }

// 3. Doubled vowel / d — only cancels if that letter already appeared earlier,
//    so "aa" in "bàn" vs "aa" in "aa" behave differently
if lowerKeyStr.hasSuffix("aa") { return lowerKeyStr.dropLast(2).contains("a") }
if lowerKeyStr.hasSuffix("oo") { return lowerKeyStr.dropLast(2).contains("o") }
if lowerKeyStr.hasSuffix("ee") { return lowerKeyStr.dropLast(2).contains("e") }
if lowerKeyStr.hasSuffix("dd") { return lowerKeyStr.dropLast(2).hasPrefix("d") }
```

The conditional branch in step 3 is the whole point: `ss`/`ff`/`rr`/`xx`/`jj`
are unconditional escapes (that is what lets you type `staff`, `off`), while
`aa`/`oo`/`ee`/`dd` are the *normal* way to write â/ô/ê/đ and may only cancel
when the base letter is already in the buffer.

---

## Data Flow

### Complete Keystroke Processing Flow

```
┌─────────────────────────────────────────────────────────────────────────────┐
│ User types 'v', 'i', 'e', 't', 's' to produce "việt"                       │
└─────────────────────────────────────────────────────────────────────────────┘

Step 1: 'v' pressed
├── EventHook receives CGEvent
├── InputProcessor.push('v')
├── Telex.push('v', state) → state.push('v')
├── TiengVietState: chuKhongDau=['v'], dauThanh=bang
├── TiengVietParser.parse(['v']) → {phuAmDau:['v'], nguyenAm:[], ...}
├── transformed = "" (no vowel yet)
└── No change, pass event through

Step 2: 'i' pressed
├── InputProcessor.push('i')
├── Telex.push('i', state) → state.push('i')
├── TiengVietState: chuKhongDau=['v','i'], dauThanh=bang
├── Parser: {phuAmDau:['v'], nguyenAm:['i'], ...}
├── transformed = "vi"
└── No change (diff: "" → "vi", but 'i' matches, pass through)

Step 3: 'e' pressed
├── InputProcessor.push('e')
├── Telex.push('e', state) → state.push('e')
├── TiengVietState: chuKhongDau=['v','i','e']
├── Parser: {phuAmDau:['v'], nguyenAm:['i','e'], ...}
├── transformed = "vie"
└── No change needed

Step 4: 't' pressed
├── InputProcessor.push('t')
├── TiengVietState: chuKhongDau=['v','i','e','t']
├── Parser: {phuAmDau:['v'], nguyenAm:['i','e'], phuAmCuoi:['t']}
├── transformed = "viet"
└── No change needed

Step 5: 's' pressed (Telex tone mark)
├── InputProcessor.push('s')
├── Telex.push('s', state) → detects vowel exists
│   └── Returns (state.withTone(.sac), true)
├── TiengVietState: chuKhongDau=['v','i','e','t'], dauThanh=sac
├── TiengVietTransformer.transform():
│   ├── Parse: {nguyenAm:['i','e'], phuAmCuoi:['t']}
│   ├── Tone placement: 2 vowels + final consonant → place on 2nd vowel
│   └── 'e' + sac → 'é'          (no circumflex: 'ee' was never typed)
├── transformed = "viét"
├── calcKeyStrokes("viet", "viét"):
│   ├── Common prefix: "vi" (length 2)
│   ├── Backspaces: 2 (delete "et")
│   └── Type: ['é', 't']
├── EventSimulator.sendBackspace(2)
├── EventSimulator.sendString("ét")
└── Return nil (consume original 's' event)
```

> Getting `việt` needs the circumflex and the nặng tone spelled out —
> `vieejt`. See the round-trip assertion in `vkeyTests/Helpers/TypingTestHarness.swift`:
> `transform_text_telex(for: "toi yeeu vieejt nam") == "toi yêu việt nam"`.

---

## Key Algorithms

### 1. Diff-Based Text Replacement

Instead of replacing the entire word on each keystroke, vkey calculates the minimal diff:

```swift
let (numBackspaces, diffChars) = TextDiff.calcKeyStrokes(
    from: lastTransformed,  // "viet"
    to: transformed         // "viét"
)
// Result: (2, ['é', 't'])
// Only delete "et" and type "ét" - minimal disruption
```

### 2. Cached Parsing

Each `TiengVietState` caches its parsed `ThanhPhanTieng` to avoid redundant parsing:

```swift
private let _cachedThanhPhan: ThanhPhanTieng?

var thanhPhanTieng: ThanhPhanTieng {
    _cachedThanhPhan ?? TiengVietParser.parse(chuKhongDau)
}
```

### 3. Recovery Mode

When input forms an invalid Vietnamese syllable, the engine "recovers" by returning the raw input:

```swift
if wordState.needsRecovery {
    stopProcessing = true
    transformed = String(keys)  // Return raw input, not transformed
}
```

**Example**: Typing "xyz" → validator detects invalid combination → output "xyz" unchanged.

### 4. Previous Word Restoration

On backspace, if the current word is empty, the previous word's state can be restored:

```swift
public func pop() {
    if wordState.isBlank, let prev = previousWordState {
        wordState = prev
        previousWordState = nil
        keys = Array(wordState.chuKhongDau)
        transformed = wordState.transformed
        lastTransformed = transformed
    } else {
        wordState = engine.pop(state: wordState)
        // ...
    }
}
```

---

## Performance Optimizations

### 1. No Regex on the Key Path

`shouldStopProcessing` runs on every keystroke, so it is deliberately built
from `hasSuffix` / `contains` on a short string — no `NSRegularExpression`,
not even a pre-compiled one. The app has no `NSRegularExpression` user at all.

### 2. Longest-Match-First Ordering

Consonant and vowel arrays are ordered by length (longest first) to ensure correct greedy matching:

```swift
static let PhuAmGhep: [String] = [
    "ngh",  // 3 chars - matched before "ng"
    "ng",   // 2 chars - matched before "n"
    "n",    // 1 char
    // ...
]
```

### 3. Per-App Sending Strategy

Apps do not differ by "how long to wait" but by *how the replacement is sent*.
`AppCompatibilityRegistry.appStrategies` maps a bundle-id prefix to a strategy; first
match wins, and anything unlisted uses the default batch strategy.

```swift
static let appStrategies: [AppSendingConfig] = [
    // Office: batch send, but space the backspaces out
    AppSendingConfig(bundlePrefix: "com.microsoft.Word",
                     strategy: .hybrid(backspaceDelayMicroseconds: 1000), name: "Word"),
    // Terminals: one event at a time — batches get reordered or swallowed
    AppSendingConfig(bundlePrefix: "com.apple.Terminal", strategy: .stepByStep, name: "Terminal"),
    AppSendingConfig(bundlePrefix: "dev.warp.Warp",      strategy: .stepByStep, name: "Warp"),
    // ...
]
```

Two traps this table records:

- Bundle-id prefixes must match the *shipping* id. Warp publishes as
  `dev.warp.Warp-Stable` / `-Preview`; the original entry `com.warp.Warp`
  matched nothing, so Warp silently ran the default path for several releases.
- The Chromium omnibox is not handled here at all — it needs `axDirect`
  (write the value through the Accessibility API) because inline autocomplete
  keeps a selection alive that synthetic backspaces would destroy.

### 4. Minimal Event Generation

The system only generates replacement events when necessary:

```swift
// If the only difference is the new character itself, let it pass through
if let firstDiffChar = diffChars.first, diffChars.count == 1 && firstDiffChar == newChar {
    return Unmanaged.passRetained(event)  // No replacement needed
}
```

---

## Security Considerations

### Secure Input Mode Detection

vkey respects macOS secure input mode (password fields):

```swift
@_silgen_name("CGSIsSecureEventInputSet")
func CGSIsSecureEventInputSet() -> Bool

// In event handler:
if isSecureInput {
    return Unmanaged.passRetained(event)  // Pass through, no processing
}
```

### Accessibility Permissions

vkey requires Accessibility permissions to:
1. Install CGEvent tap for keyboard interception
2. Query focused UI elements for autocomplete detection

```swift
func isTrusted(prompt: Bool = true) -> Bool {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt as CFBoolean]
    return AXIsProcessTrustedWithOptions(options as CFDictionary?)
}
```

---

## 7-Stage Processing Pipeline (2.0)

For every keystroke, vkey runs the input through a 7-stage pipeline. Each stage
is a clear boundary in the code — useful as a mental model when debugging or
extending the engine.

```
┌──────────────────────────────────────────────────────────────────────────┐
│                                                                          │
│  Keystroke ──▶ ① CAPTURE ──▶ ② NORMALIZE ──▶ ③ PARSE ──▶ ④ VALIDATE      │
│                                                              │           │
│                                                              ▼           │
│             ⑦ RECOVER ◀── ⑥ COMMIT/LEARN ◀── ⑤ TRANSFORM                 │
│                                                                          │
└──────────────────────────────────────────────────────────────────────────┘
```

| # | Stage         | Responsibility                                              | Primary Code |
|---|---------------|-------------------------------------------------------------|--------------|
| 1 | **Capture**   | Intercept `CGEvent` via CGEventTap; map keycode→char        | `Platform/EventHook.swift`, `KeyLayout/Keys.swift` |
| 2 | **Normalize** | Decode shift/option/cmd; classify as Text vs TaskKey; route Macro/Punctuation/Whitespace; 2.0 (A5) auto-capitalize entry, 2.0 (B2) input-source gate | `App/InputProcessor.swift` (`handleEvent`, `handleTextChar`, `handleTaskKey`) |
| 3 | **Parse**     | Split keys into `phuAmDau` / `nguyenAm` / `phuAmCuoi`       | `Engine/TiengVietParser.swift` |
| 4 | **Validate**  | Check Vowel Inclusion Pairs against the syllable set (7.184 nhúng, 8.928 sau khi nhận gói cập nhật); accept/reject; Free Mark does not skip this stage; with it on, a single syllable is checked only against the tone-input rule (`viPhamThanhNhap`) | `Engine/TiengVietValidator.swift` |
| 5 | **Transform** | Apply tone marks, diacriticals (kiểu cũ/mới in B3)          | `Engine/TiengVietTransformer.swift`, `Telex.swift`, `VNI.swift` |
| 6 | **Commit / Learn** | Spell decision, English-restore, macro expand; stats tracking; emit replacement events | `App/InputProcessor.swift` (`applySpellDecisionOnCommit`), `Input/SpellDecisionEngine.swift`, `Lexicon/`, `Stats/` |
| 7 | **Recover**   | If validate fails or English word matched, fall back to raw input; manage snapshot stack for Esc rollback | `App/InputProcessor.swift` (`WordBuffer.pop`, snapshots) |

**Invariants:**
- Stages 1–2 are platform-coupled (AppKit / CGEvent), 3–5 are pure functions of state, 6–7 are I/O + side effects.
- Stage 5 always produces a `TiengVietState` (never throws); invalid syllables set `needsRecovery=true` which routes the next push to stage 7.
- `Defaults` / `LexiconManager` reads happen only in `App/` (stages 2 and 6). `App/InputSettingsBridge.swift` turns them into pure values — `TypingEnvironment` (engine options + the two dictionary questions), `SpellDecisionConfig`, the macro source — and `InputProcessor` builds one `TypingEnvironment` per event and passes it into `WordBuffer.push/pop/reconstructState`. `Input/` and `Engine/` never read UserDefaults, so they stay side-effect free and testable in isolation.

**Where each concern lives** (all shipped unless noted):
- **Race hardening**: the bug class sits in stage 1 (CGEventTap re-entry) and stage 6 (event injection ordering). Re-entry guards in `EventHook.swift`, ordering hardening in `EventSimulator.swift`.
- **Rust core**: never started. Stages 3–5 are pure functions of state, so they would be the natural first targets if it ever is; stages 1–2 and 6–7 need AppKit and I/O and would stay in Swift.

**App-switch handling** (v4.22): stage 1 resolves the focused bundle id through
`AppCompatibilityRegistry.canonicalAppBundle` before treating it as an app switch — an
app's own helper process (`com.apple.appkit.xpc.openAndSavePanelService`, a
`<bundle>.<suffix>` child) reports as a different app, and on a sandboxed Save
dialog macOS alternates between the two *per keystroke*. `EventHook.setEnabled`
additionally only resets the word buffer when the enabled state actually
changes — Swift's `didSet` fires on re-assignment of an identical value, which
silently wiped the buffer every other keystroke.

---

## Summary

vkey's architecture demonstrates several key design principles:

1. **Separation of Concerns**: Platform-specific code is isolated from language processing logic
2. **Immutability**: State mutations return new instances, ensuring predictability
3. **Pure Functions**: Parser and transformer are side-effect-free
4. **Minimal Intervention**: Only replace characters that actually changed
5. **Graceful Degradation**: Invalid input falls back to raw text (recovery mode)
6. **Performance-First**: Pre-compiled regex, cached parsing, app-specific tuning
7. **Pipeline-Discipline (2.0)**: stages 3–5 are pure; side effects confined to stages 1–2 and 6–7 — enables Rust port (C2) and benchmark instrumentation (C1)
