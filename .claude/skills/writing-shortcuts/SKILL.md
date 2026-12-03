---
name: writing-shortcuts
description: Use when writing, reviewing or debugging a Cherri (.cherri) program that the user will run as a Shortcut on their iPhone (iPhone 17 Pro, iOS 27.2, compiled in the Cherri Shortcuts iOS app and signed on its server), as opposed to changing the compiler itself. Holds the playground (v2.4.0) compatibility rules, verified syntax rules, runtime gotchas, cost model, action index, iOS 26/27 coverage gaps, iPhone run surfaces and the write, dual-compile, hand over and device-test loop.
---

# Writing Shortcuts in Cherri for iPhone

Everything marked **verified** was compiled with this repo at commit `79fa95a` (upstream `electrikmilk/cherri` main on 2026-11-30; `version.go` still says v2.4.0, but main is 249 commits past the v2.4.0 release tag) and the plist inspected. Runtime behavior on the device still needs the user to run the Shortcut. The language docs are at `~/cherrilang.org/language/` if cloned, else https://cherrilang.org/language/. Where they disagree with this file, this file reflects the current compiler (the site lags in places, listed under "Docs that are out of date").

## The user's setup

iPhone 17 Pro on **iOS 27.2**, **no Mac**, **system language English** (the user writes to Claude in Polish). Write the texts a Shortcut shows (alerts, menus, reports) in English unless the user asks otherwise. Localised action outputs (`typeOf`, orientation, Focus names, weather conditions, dates) come back in English; never compare them with a hard-coded string, compare two values computed on the device or test for a value. The user compiles in the **Cherri Shortcuts** iOS app (unofficial, by Stefan Hottel, App Store id6823830776, v1.0.5 of 2026-11-22). It compiles **on the device with a bundled Cherri compiler of unstated version** (app 1.0 shipped 2026-10-28, so anything from v2.3.0 to main of about 2026-11-21 is possible), and Export signs on the developer's Mac server with Apple's own `shortcuts sign` (so a successful export means Shortcuts accepted the plist structure). The app's source is not public (github.com/dastefster/cherricuts holds only its website).

**Identified 2026-11-30: the app's compiler behaves as v2.4.0** (probes 1–4 compile, 5–8 fail with v2.4.0's exact messages; the three reported plist sizes, 2127/2683/2120 bytes, differ from v2.4.0's minified XML by the same 3 bytes each, so the relative sizes match exactly). Its earliest possible date is 2026-09-19 (storage and triggers) and its latest 2026-11-07 (before `charger`); v2.4.0 (2026-11-05) is the tag in that range, so keep `TARGET_REF=v2.4.0` and follow the **v2.4.0 rules** in "Playground compatibility" for this user. Includes: both probe 2 and 3 compile to the same size, so the app injects missing standard includes and tolerates explicit ones; keep writing explicit includes so the same file also compiles in the playground and in `playground-check.sh`. Re-run the probes after an app update (its version history is on the App Store page).

**Identifying the app's compiler.** Ask the user to compile each snippet separately in the app (compile only, no export needed) and report OK or the error text, and whether the app's Settings/About shows a Cherri version:

| # | Snippet | If it compiles |
|---|---|---|
| 1 | `alert("test")` | baseline |
| 2 | `const b = getBatteryLevel()` + `show("{b}")` with no include | the app injects standard includes; explicit `#include 'actions/…'` then fails with "already been included", so leave them out |
| 3 | `#include 'actions/device'` + the same two lines | explicit includes needed (the playground behaves like this) |
| 4 | `#include 'actions/storage'` + `storeValue("k", "v")` | ≥ v2.4.0 (2026-11-05); fails on v2.3.0, which also lacks askModel and `#trigger` |
| 5 | `#trigger charger connect` + `alert("x")` | ≥ 2026-11-08 (`e727952`) |
| 6 | `@l = list("a")` + `const c = count(@l) + 1` + `show("{c}")` | ≥ 2026-11-17 (`1cf6755`): `<` in joined conditions and compound assignment fixed |
| 7 | `@l = list("b")` + `addListItem(@l, "c")` | ≥ 2026-11-18 (`e00f25c`): `else if` and key reads on constants fixed, iOS 27 actions present |
| 8 | `#trigger duo open` + `alert("x")` | ≥ 2026-11-21 (`4a71938`) |

Then set `TARGET_REF` for `playground-check.sh` to the matching tag or full commit hash (`git rev-parse <short>`; history is in this repo after `git fetch --shallow-since=2026-11-01 origin main`), record the result here, and relax the compatibility rules that version no longer needs.

The playground (https://playground.cherrilang.org) is the fallback: server-side compile with exactly v2.4.0, signed with HubSign, explicit includes required.

## The loop for every Shortcut

1. **Write** the program in `shortcuts/<name>.cherri`, as a single self-contained file (pasting one file is easiest on a phone). Include lines follow probe 2/3 above; until known, use explicit `#include 'actions/…'` lines. `.gitignore` ignores `*.cherri` outside `actions/` and `tests/`; the `!/shortcuts/**/*.cherri` exception keeps user Shortcuts committable.
2. **Dual-compile and diff** against the user's compiler (`TARGET_REF`, default v2.4.0; built once into `~/.cache/cherri-playground`, about 10 s):
   ```bash
   bash .claude/skills/writing-shortcuts/scripts/playground-check.sh shortcuts/name.cherri
   ```
   The main compiler validates more (key names, unclosed blocks, types); the target is what the user's tool runs. Both must compile, and every line of the plist diff must be in the "harmless" list below. Anything else is a v2.4.0 bug to code around.
3. **Inspect** the main plist with `--debug` when the structure matters (filename must be the first argument):
   ```bash
   go run . shortcuts/name.cherri --skip-sign -d
   python3 -I .claude/skills/writing-shortcuts/scripts/dump-plist.py "Name.plist"
   ```
   Read every action in the dump. Check: action count, that no `nothing`/`setvariable` is unexpected, magic variable names (`CustomOutputName` = the `const` name), `WFWorkflowTypes`, input classes, no-input behavior. `-d` also writes `name_processed.cherri` (source after includes and the function header). Delete the `.plist`, `_processed.cherri` and `_unsigned.shortcut` outputs afterwards; they are gitignored anyway.
4. **Hand over**: commit and push the file, and give the user the full source in a single code block to copy, with a reminder to use the code block's copy button. Use only `//` comments in files for the user: a partial selection that drops the opening `/*` turns the comment into code ("Illegal character" on its first letter, seen on the device), and v2.4.0 also mishandles the character after `*/`. In Cherri Shortcuts they paste it, compile, then Export (signs on the server and opens the share sheet to add it to Shortcuts). In the playground: paste, compile, sign, open the link or QR code.
5. **Device test** using the assertion pattern from `CLAUDE.md` (`alert("❌ FAIL: …")` on mismatch, `show("✅ All tests passed")` at the end). Ask the user for the result, a screenshot of any error, or an iCloud link to the imported Shortcut (then `--import` it to see exactly what Shortcuts stored).

Other signing routes, for reference: on macOS `cherri name.cherri` signs natively (`-s=anyone` for anyone-mode, `--open` imports); on Linux `--hubsign --routinehub-api-key=KEY` (never commit or echo the key) or `--signing-server=URL` (scaxyz/shortcut-signing-server, which itself needs macOS). libshortcutsign/shortcut-sign signs on Linux only with keys dumped from a jailbroken device or AMFI-disabled Mac. iOS imports only signed Shortcuts.

`TestCherriNoSign` only proves the compiler does not crash. Signing proves Shortcuts accepts the plist structure. Only running it on the iPhone proves behavior.

## Hyper-accurate verification without a Mac

The compiler can decompile any shared Shortcut from this container (verified, the iCloud API is reachable):

```bash
go run . --import=https://www.icloud.com/shortcuts/<id>      # writes <name>.cherri, unknown actions become rawAction(...)
go run . --refs=https://www.icloud.com/shortcuts/<id>        # #ref lines for device-bound files/music
```

To get the exact plist of an action Cherri lacks, or to check what Shortcuts itself produces: ask the user to build a tiny Shortcut with just that action on the iPhone, share it (Share → Copy iCloud Link), then `--import` it. The decompiled `rawAction` shows the exact identifier and parameter keys. This is the source of truth; never guess parameter keys for a Shortcut the user will rely on.

The decompiled `.cherri` is lossy: nested plain dictionaries come out empty (`"AppIntentDescriptor": ""`), and actions that share an identifier can be matched to the wrong name (a Shortcut saved on iOS 27.2 with `flashlight` `{"state": 0}` and `{"state": 1, "WFFlashlightLevel": …}` decompiled as `toggleFlashlight`/`flashlightOff`). For exact keys and values read the plist `--import` saves next to it (`<name>_decompile.plist`) with `dump-plist.py --full`.

## Playground compatibility (v2.4.0)

Established by compiling probes with the v2.4.0 binary, diffing against main, and confirming against the live playground (it rejects `#trigger charger` and action calls in expressions with v2.4.0's exact messages). The rest of this file describes main; for this user, these rules win until the app's compiler is identified as newer.

**Silent miscompiles: compile without any error, but the Shortcut is wrong**
- `else if` → the second If is never closed and everything after the chain runs inside it. Write `} else {` + nested `if … { }` + `}`.
- `<` as one of several conditions joined by `&&`/`||` loses its condition code. Use `<=` with an adjusted bound (`@n <= 9`), `<>` between, `>`/`>=` on the other variable, or nested ifs. A lone `<` condition is fine.
- `const r = rawAction(…)` / `@r = rawAction(…)` writes the identifier `is.workflow.actions.rawaction`. Never capture a rawAction directly. Capture it through a block's output instead (identical plists in main and v2.4.0, the rawAction keeps its identifier): `const r = if someNumber >= 0 { rawAction("is.workflow.actions.getcurrentapp", {"ShowWhenRun": false}) }` with an always-true condition. Give the rawAction at least one parameter (an empty one panics); an unused key such as `ShowWhenRun` is ignored by actions without that option. In the Cherri Shortcuts app this is the only way to read an action v2.4.0 lacks, since `action` definitions fail there on recompile. **Works on the device** (iOS 27.2): it returned the foreground app's name.
- Compound assignment with a variable, constant or expression on the right (`@n += @a`, `@n += k`, `@n -= 1 + 1`) becomes a plain assignment (`@n = @a`) or a reference to an action that does not exist. Write `const s = @n + @a` then `@n = s`. Literals (`@n += 1`, `@t += "x"`) and array appends (`@arr += @v`) are fine.
- A key read on a **constant** used as a whole value (`@b = parsed['k']`, `number(cur['k'])`, any argument) is written as a property read (`WFPropertyVariableAggrandizement`), which is empty at runtime. Use `const v = getValue(cur, "k")`. Key reads inside text (`"{parsed['k']}"`) are correct. On an `@variable` they are correct only when it is declared `@x: dictionary` (or holds a dictionary literal): `@x = getDictionary(…)` without the declaration then `@v = @x['k']` is a property read too (caught by the dual compile).
- **An empty dictionary literal is empty at runtime (confirmed on the device):** `const d = {}` and `@d: dictionary` compile to a Dictionary action with no items list, and on iOS 27.2 it outputs nothing (`typeOf` gives ''). `@d = {}` becomes an empty variable. To start an empty dictionary, parse one: `@emptyJSON = '{}'` then `const d = getDictionary(@emptyJSON)`, or start with a real key.
- `splitText(x, "")` writes a custom empty separator instead of Every Character.
- Menu item labels that contain variables are written in v2.4.0's older title format. Keep labels static, or test the menu on the device.

**Results on the device (Cherri Shortcuts app, iOS 27.2, `shortcuts/test-cherri.cherri`, 2026-11-30)** for structures main later changed to match Shortcuts:
- App intent actions are written without `AppIntentDescriptor`: addWeatherLocation appendNote createAlarm createShortcutLink deleteAlarm findConversation findMessage generateImage getAlarms getMultitaskingMode getOrientation magnifierDescribe magnifierPointAndSpeak magnifierReader makeShortcut openNote openShortcut removeWeatherLocation searchShortcuts setStageManagerMultitasking setWindowedMultitasking showControlCenter toggleAlarm transcribeText turnOffAlarm turnOnAlarm. **Work:** `getOrientation()` (returned "Face Up"), `getAlarms()` (returned the user's 1 alarm). **Inconclusive:** `searchShortcuts("Test Cherri")` ran without error but found nothing, even for its own name (the search index or its matching may be the cause). The rest are untested; the editor shows them normally, so they are probably fine, but test one before relying on it.
- Spotlight's **Open Search** (iOS 27.2, read from the user's Shortcut by `--import`): Shortcuts stores `com.apple.Spotlight.SearchSpotlightIntent` with only `{"AppIntentDescriptor": {"TeamIdentifier": "0000000000", "BundleIdentifier": "com.apple.Spotlight", "Name": "Spotlight", "AppIntentIdentifier": "SearchSpotlightIntent"}}`. Cherri has no definition, and the descriptor cannot be written from source (see below), so the app gets `rawAction("com.apple.Spotlight.SearchSpotlightIntent", {"ShowWhenRun": true})` (`shortcuts/latarka-spotlight.cherri`). Whether it opens Spotlight without the descriptor is still to be reported; if not, the user adds Open Search in the Shortcuts editor after importing.
- `run("Name", input)` written with only `WFWorkflowName` **works**: it ran the named Shortcut, passed the input and returned its output.
- Neither compiler can add these missing keys from source: nested dictionaries in `rawAction` parameters and in `action` bodies always become a Dictionary parameter value (`WFDictionaryFieldValue`), never a plain plist dictionary.

**Functions do not work in the app (confirmed on the device, 2026-11-30).** The function header recognises a call by comparing the input's type with the type of an empty dictionary, and v2.4.0's empty dictionary outputs nothing (test 0: `typeOf` of it is '', of a filled dictionary 'Dictionary'). The call therefore reaches the main body: without a guard the Shortcut called itself forever (first run hung on Run Shortcut), with a guard the call returned `copy: {"cherri_functions":1,"arguments":[21],"function":"double"}`, and with an output type (`: number`) the coercion of that text stopped the Shortcut with a Conversion Error. Main fixed the empty dictionary on 2026-11-22. **Never use `function` or stdfunc (`runJS`, `chooseFromVCard`) for this user; use inline code or `copy`/`paste`.** If a Shortcut must run itself (`runSelf`, `run` of its own name), guard right after the header with `if ShortcutInput { … output("…") }`; do not test a text built from the input: `@input = "{ShortcutInput}"` then `if @input` is true with no input (observed).

**Workarounds verified on the device (2026-11-30, Cherri Shortcuts app, iOS 27.2, `shortcuts/cherri-patterns-a.cherri` and `-b.cherri`, then all together in `cherri-patterns-full.cherri`, 11/11 passed):** empty dictionary parsed from `'{}'` + `setValue`; nested `if` inside `else`; `<=` in `&&` conditions and a lone `<`; `const s = @a + @b` then `@a = s`, `+=`/`*=` with literals; `getValue` on a const, inline `"{d['k']}"`, key on an `@x: dictionary` variable; `"{i}"` in a loop, `RepeatIndex`, `for` over a const list; character counts of empty and filled text; `.number` on `getBatteryLevel()` in a condition; `splitText`/`joinText` with explicit separator and glue; array `+=` with a variable and a literal, `getFirstItem`/`getListItem`, `contains` on a list's text; `storeValue`/`getStoredValue`/`deleteStoredValue` and a stored number turned into a typed counter.

**Resolved: "Illegal character" at (1:1) in the app is the app's editor state, not the code.** The combined test failed twice with `Illegal character 'T' (1:1)` and `'B' (1:1)` (first letters of the header comments of `actions/text` and `actions/basic`; the second time the editor showed the code without syntax colouring). Every code cause was ruled out on the device (each include, `device`+`text`, all four includes, a 261-line / 9.5 KB file, `//` comments, 🎉/⚠️, `'{}'`, loops), and the same file, `shortcuts/cherri-patterns-full.cherri`, compiled and passed 11/11 when pasted into a new project. When the app shows that error for code that compiles with `playground-check.sh`, tell the user to paste it into a new, empty project; do not change the code.

**The app keeps compiler state between compiles (seen on the device, 2026-11-30).** A file with one `action` definition failed in the app with "Duplicate declaration of action 'deviceDetailByName()'" while it compiles here: v2.4.0's reset (the test suite's `resetParser`, which the app evidently mirrors) clears `pasteables` and `functions` but not the `actions` map or enumerations, and the app compiles more than once per session (Compile, Export). **So in code for the app do not declare `action`s or `enum`s**; `copy`/`paste` is safe. Without a custom action there is no way to call an action with a value v2.4.0's enum lacks (a captured `rawAction` is miscompiled): use a global's property instead, e.g. `const locked = number(Device['Is Locked'])` for "Device Is Locked" (property name validated by main; **works on the device**, see below).

**What an Action button press can tell about the screen (measured on the device, iOS 27.2, 2026-11-30)**, with `number(Device['Is Locked'])` (shows as Yes/No in text, compares as 1/0) and Get Current App:

| State | Is Locked | Current app |
|---|---|---|
| screen off | Yes | '' |
| Lock Screen after Face ID recognised the user | No | '' |
| Home Screen | No | '' |
| an app open | No | the app's name, e.g. 'Claude' |

So the Lock Screen after Face ID cannot be told apart from the Home Screen with these signals; only "screen off / still locked", "no app in front" and "an app in front" can.

**Action button Shortcut reported working on the device (2026-11-30, iOS 27.2, user's own Shortcut, not in the repo because it holds their addresses):** `number(Device['Is Locked'])` telling locked from unlocked; `getOrientation()` branches ("Portrait", "Face Down", "Face Up"); `flashlightOn(level)`/`flashlightOff()` with a stored on/off flag; `recordAudio` + `saveFile("Folder/Name {stamp}.m4a", …)` into a new subfolder; `showQuickNote()`; a menu with nested menus; `toggleOrientationLock()`; `takeScreenshot()` + `setClipboard`; `openURL("comgooglemaps://?daddr=…")`; `translate(text, "en_GB", "pl_PL")`; `play()`; and **`rawAction("is.workflow.actions.addnewreminder", {"WFCalendarItemTitle": "{@text}"})` adds a reminder when the phone is unlocked**. Adding a reminder or a calendar event from the locked branch (prompt, then `addnewreminder` / `addnewevent`) did not work; the symptom is still to be reported.

**Compile errors or panics that only happen in v2.4.0**
- An action call as an argument (`uppercase(text("x"))`) panics; as an expression operand (`count(@l) + 1`) it errors; an expression as an argument (`number(@b + 1)`) errors. Assign to a `const` first, then pass the const.
- Bare variables in dictionary or array literals are JSON errors. Write `"{@x}"` / `"{c}"` (the value becomes text).
- `splitText(x)` / `joinText(l)` without the separator or glue panic. Always pass it, e.g. `"\n"` (the "same as default" warning is harmless).
- Code right after `*/` on the same line loses its first character. Use `//` comments or end the line after `*/`.
- `list(…)` has no output type, so `if @l contains "a"` fails with "Invalid type ''". Compare text instead (`@all = "{@l}"` then `if @all contains "a"`) or build an `@arr: array`.
- Loop variables as bare values (`number(i)`, `@x = i`) are "Unknown reference" errors in v2.4.0, while main forbids `@i`. The form valid in both: use them only inside text (`"{i}"`); for a value use `RepeatIndex` / `RepeatItem` (these name the outermost loop) or `@s = "{i}"` then `number(@s)`.
- Coercions and key reads are type-checked as the original value: `text(@n.text)` and `text(dict['k'])` error. Interpolate instead: `"{@n}"`, `"{dict['k']}"`.
- A mutable variable assigned from another variable, a coercion or an untyped action has no usable type: `@copy = @count`, `@count = prev.number` or `@count = someConst` then `if @count >= 100` errors (in main too for the last two). Declare first, then assign a typed const: `@count: number`, `const n = number(prev)`, `@count = n`.
- `rawAction(id, {})` and `rawAction(id, nil)` panic. Pass at least one parameter.
- `contactDetail` has no `'Notes'`.

**Actions missing in v2.4.0** (compile error "does not exist"): addListItem prependListItem insertListItem dictionary getSelectedText getCurrentApp getVisibleApps homeLocation workLocation getTravelTime getEthernetDetail getCurrentVPN findVPNs setRingtoneVolume setAlarmVolume setAlertVolume scanCode scanCodeInImage filterNotes appendNoteSection prependNoteSection getDropboxFile selectDropboxFile appendDropboxFile prependDropboxFile favoritePhotos unfavoritePhotos hidePhotos unhidePhotos enhancePhotos unenhancePhotos openPhoto findAlbums deleteAlbums makeRemindersGroup makeRemindersSection deleteRemindersGroups deleteRemindersSections openAlarm openClockTab pauseTimer resumeTimer cancelTimer getCurrentTimerDetail toggleSleepAlarm startStopwatch stopStopwatch lapStopwatch resetStopwatch addWorldClock removeWorldClock getCityTime. Also missing: the `CurrentApp` global and dictionary defaults for `#question`. Use a verified `action` definition in the file if one of these is needed (see "Gaps").

**Different signatures in v2.4.0**: `prompt(prompt, inputType, defaultValue, text ?multiline)` (leave multiline out), `base64Encode(input)` (no line break mode), `createAlarm(name, time, allowsSnooze, repeatWeekdays)` (no open), `getName`/`list` without a declared output type.

**Automation triggers in v2.4.0**: `charging connect|disconnect|both` (not `charger`), `bluetooth`, `wifi`, `stageManager`, `display`, `screenshot`, `battery N` (exact level only, no `>`/`<`). No keyboard, carplay, airplaneMode, lowPowerMode or duo.

**What only main catches** (another reason to compile with both): invalid property keys such as `Device['Model']`, unclosed blocks at the end of the file, coercion type errors.

**Harmless diff lines** (older serialization that the released compiler has always written; main changed them to match Shortcuts exactly, not to fix failures): the function header's `ExtensionInput` carrying `"VariableName": "ShortcutInput"`; an empty dictionary written as `{}`; dictionary items without `WFItemType`; `appendvariable` with an extra `OutputUUID`; static menu items as `{"WFValue": "A"}` with `WFMenuItemAttributedTitle`; `flashlight` with `"state": 1.0`; `WFMathOperand` as a string; whole numbers in `rawAction` parameters and action bodies written as floats (`50.0`, `"Enabled": 1.0`; DNDOn with `1.0` works on the device). Any other difference is suspect.

**If the playground is upgraded**: `#trigger charger connect` stops failing there. Probe it by loading `https://playground.cherrilang.org/` with a cookie jar, then POST JSON `{"active_file": {"id": "file-1", "name": "probe.cherri", "content": "…"}, "files": []}` to `/compile` with headers `X-XSRF-TOKEN` (the URL-decoded `XSRF-TOKEN` cookie), `Accept: application/json` and `X-Requested-With: XMLHttpRequest`. The response is `{"status": "success", "file": …}` or `{"status": "output", "error": true, "output": "<compiler message>"}`. Then rerun the check with `PLAYGROUND_TAG=<new tag>` and update this section.

## Header definitions (verified)

```ruby
#define name Battery Report        // file name / Shortcut name (runSelf and run() use it)
#define color teal                 // red darkorange orange yellow green teal lightblue blue darkblue violet purple pink taupe gray darkgray
#define glyph lightningBolt        // `go run . --glyph=bolt` searches; invalid names are errors
#define inputs text, url, image    // content item types; default: all
#define outputs text               // default: none
#define noinput askfor text        // or: stopwith "message" | getclipboard
#define from sharesheet, onscreen  // menubar quickactions sharesheet notifications sleepmode watch onscreen search spotlight
#define version 27                 // MINIMUM iOS. Newer actions and `else if` become compile ERRORS below their version
#define mac false                  // makes mac-only actions an error (and `true` makes iOS-only ones an error)
```

- Without `#define from`, the Shortcut is shown on Apple Watch and in Search (`Watch`, `WFWorkflowTypeShowInSearch`). Defining `from` replaces that set, so list `watch`/`search` explicitly if still wanted.
- Default target is iOS 27.2 in main (`WFWorkflowClientVersion 5114.0.8.3`) and 27.0 in v2.4.0 (`5037.0.17`). The user's phone runs 27.2, so leave `#define version` out. For a phone on iOS 26, `#define version 26` turns every v27 action and `else if` into compile errors instead of a broken import.

## Language rules that matter (verified)

**Values and naming**
- `const x = …` is a magic variable: 1 action, named `x` in the Shortcuts editor. `@x = …` adds a Set Variable (literal: 2 actions). Use `const` unless the value is reassigned or appended to.
- Declarations are not free: `@t: text`, `@n: number`, `@b: bool`, `@d: dictionary` each emit 2 actions (default value + Set Variable); `@a: array`, `@x`, `@x = nil` emit `nothing` + an empty Set Variable.
- Mutable variables need `@` everywhere, including inside text: `"{@name}"`. Constants, loop variables and globals do not: `"{name}"`, `"{i}"`, `"{ShortcutInput}"`.
- **Loop variables are constants.** `repeat i for 5 { … "{i}" … }`, `for item in @list { … item … }`. Writing `{@i}` is an error in main ("Repeat item 'i' is constant"); v2.4.0 accepts both, so always write `{i}`. Each loop emits a Set Variable for its variable every iteration.
- Parameters typed `variable` (e.g. the input of `run`, `quicklook`, `share`) reject text literals ("Invalid value of text for variable argument"). Pass a const: `const t = text("x")` then `run("Name", t)`.
- Raw text `'…'` has no interpolation (use it for regex). Text `"…"` interpolates `{…}` and `\n \t \" \\`.
- Dictionary/array literals are JSON. Bare variables inside them become references (`{"a": @x, "b": someConst}`), as do action calls (`{"t": text("x")}`). Raw text is not allowed inside them.
- A key read cannot be a constant: `const v = dict['k']` → "Type variable values cannot be constants". Use `const v = getValue(dict, "k")`, `@v = dict['k']`, or `const n = number(dict['k'])`.
- `@x = dict['k'].number` keeps the dictionary's inferred type, so passing `@x` to a `number` parameter fails type checking. Use `const x = number(dict['k'])`.
- Property reads: `Device['System Version']`, `CurrentDate['Time']`, `someConst['Page URL'].webpage`. Valid `Device` keys: OS, Name, Is Locked, Device Type, Device Is Watch, Device Model, Device Hostname, System Version, System Build Number, Screen Width, Screen Height, Current Volume, Current Brightness, Current Appearance. Invalid keys are compile errors that list the valid ones.
- Globals: `ShortcutInput`, `CurrentDate`, `Clipboard`, `Device`, `CurrentApp`, `Ask` (as an argument: `alert(Ask: 'Prompt?')`), `RepeatItem`, `RepeatIndex`.
- Coercion suffixes: `.text .number .date .url .image .file .contact .dictionary .location …` (any content item: installedapp app article bool contact date display email eventattendee folder file image itunes location maplink media photomedia place pdf phonenumber richtext webpage text dictionary number url vcard window).

**Expressions**
- `+ - * / %`, parentheses, variables, constants and action calls as operands: `const n = count(@items) + 1`, `@x *= count(@items)`. One operation → Math action; more → Calculate Expression. Expressions work as arguments, array/dict items, repeat counts and condition operands.

**Conditions**
- `== != > >= < <= contains !contains beginsWith endsWith <> (between: if @n <> 1 10) isToday`, has value `if @x`, no value `if !@x`.
- **Observed on iOS 27.2:** "has any value" is true for a text variable holding empty text (e.g. `"{ShortcutInput}"` with no input, or `"{someAction}"` that returned nothing). To test for empty text count it: `const n = count(@text, "Characters")` then `if n > 0`. To test for items use `count(list) > 0`, and for the Shortcut's input test the global itself: `if ShortcutInput`.
- `&&` or `||` (not mixed) compile to one native If with multiple conditions.
- `else if` compiles to iOS 27's native "Otherwise If" (one End If) in main only. It is a compile error with `#define version` below 27, and **silently broken on the playground** (see Playground compatibility); nest `if` inside `else` there.
- The left operand must be a variable/const/global or an expression, never a literal (`if 5 == 5` panics). Its type must be text, number, bool, date or an action with a declared type.
- Action outputs without a declared type (`: text` etc.) have type `''` and cannot be compared directly ("Invalid type '' for conditional"). Many everyday actions are like this (`getBatteryLevel`, `getDeviceDetail`, `getCurrentWeather`, …; check with `--action=`). Coerce on the left side: `if level.number < 20` (an aggrandizement, no extra action) or wrap at creation: `const level = number(getBatteryLevel())` (one extra action). Container readers return a generic variable at runtime: `getValue getFirstItem getLastItem getListItem getRandomItem base64Decode downloadURL`. Compare `result.text` or `"{result}"`.
- `contains` works on text and lists, not dictionary keys (use `getValue` + `if !v`).

**Control flow output**
- `const r = if … { action() } else { action() }`, `const r = menu "Prompt" { item "A": action() … }`, `const r = repeat i for 3 { action() }`, `const r = for x in @l { action() }`. Every branch must end in an action; for a literal use `text("…")`. `r` has type `''`: use `"{r}"`.
- Cherri appends `nothing()` to every block end so blocks do not hold output in memory.

**Menus and lists**
- `menu "Prompt" { item "🌡 Label": … }`: labels can contain variables and emoji. `chooseFromList(list, "Prompt", selectMultiple)`.
- `list("a", "b")` is immutable (no `+=`). Use `@arr: array` + `@arr += x` to build a list, or the v27 `addListItem/prependListItem/insertListItem(@list, item[, index])`.
- Indexes are 1-based (`getListItem(@l, 1)`; `repeat` index starts at 1).
- **Compiler bug (main and v2.4.0):** `for x in list("a", "b") { }` (an action call as the iterable) panics. Assign it first: `const l = list(…)` then `for x in l`.

**Functions**
- `function f(text a, number b = 2, text ?c): text { … output("{…}") }`. Arguments are mutable variables inside: `@a`. Outer variables are not visible (compile error).
- Cost model (measured from compiled plists): using any function adds a dispatch header of ~20 actions at the top of the Shortcut, plus ~4 per function, ~5 per argument (read, default, coerce, two Set Variables) and the body. One function with one argument cost 31 actions; two functions with three arguments in total cost 45. Each call is Dictionary + Run Shortcut (this Shortcut started again as a new instance, so slower than inline actions) + a Text coercion when assigned.
- Prefer inline code or `copy name { … }` / `paste name` (pure source pasting, zero overhead) for small reuse. `paste` must start at column 1, even inside an `if` or a menu item: an indented `paste` is "Illegal character 'p'" (main and v2.4.0, verified). Inside a `copy` block use `@variables`, not `const`, when it is pasted more than once (a const cannot be defined twice). Use functions for big repeated blocks or recursion.
- `#include 'stdfunc'` gives `runJS(script)` and `chooseFromVCard(items, prompt)`; both are functions, so they pull in the header.
- The first `comment('…')` is hoisted above the function header (use it for contact/instructions).

**Includes**
- Basic actions need no include. Every other category needs `#include 'actions/<category>'`; the compiler error names the exact include. The test suite auto-injects them, single-file compiles do not.
- `#include 'path.cherri'` for user files (relative to the including file; each file once).

**Import questions**
- `#question id "Prompt" "Default"` then use `id` as exactly one action argument (not inline text). For a stored value: `const v = text(id)`; for a dictionary: `#question cfg "…" {"url": ""}` + `const c = dictionary(cfg)`.

**Automations (`#trigger`, iOS 27+)**
- Embedded in the Shortcut; the user must enable each automation after import (Notify/confirmation settings are not stored). Several `#trigger` lines OR together.
- Supported in main (the playground supports fewer, see Playground compatibility): `wifi joined|disconnected|both`, `bluetooth|display|charger|keyboard|carplay connect|disconnect|both`, `stageManager|airplaneMode|lowPowerMode on|off|both`, `screenshot photos, files, clipboard`, `battery 30` / `battery >50` / `battery <20`, `duo open|closed|either`.
- Not supported in Cherri (set up in the app): time of day, alarm, sleep, arrive/leave, email, message, transaction, NFC, app open/close, Focus, workout, sound recognition, notification (new in 27).

**Raw actions and definitions**
- `rawAction("is.workflow.actions.x", {"Key": "value", "Var": "${@var}"})`; `"${@v}"` passes a variable as a whole value (for parameters that accept only a variable), `"text {@v}"` is interpolated text. Output can be captured: `const r = rawAction(…)`.
- Reusable: `action 'identifier' name(type arg: 'PlistKey', …): outType { "FixedKey": value }`. Use `enum` for fixed values, `#Enum` for quantity units. App intents: `app Name 'bundle.id' { 'IntentName' }` then `action #Name.IntentName name(…)`.
- **Compiler bug (main and v2.4.0):** the line right after an `action` definition without a `{ }` body is silently dropped (verified: an `alert` after it vanished from the plist). Always leave a blank line after an action definition.
- **Focus actions (confirmed on the device, iOS 27.2, 2026-11-30):** `DNDOn()` turns Do Not Disturb on, `DNDOff()` and `setFocusMode()` turn it off, `toggleFocusMode()` toggles it; `getFocusMode()` returns "Do Not Disturb" or empty text. Shortcuts shows `setFocusMode()` as "Turn Do Not Disturb Off": despite its doc it cannot turn a Focus on, and its `until` arguments do not change that. To turn a Focus on use `DNDOn()` (Do Not Disturb only) or `toggleFocusMode()`.

## Runtime gotchas (Shortcuts behavior)

- An action whose main input parameter is empty implicitly receives the previous action's output. Cherri inserts `nothing()` before empty Set Variable; in `rawAction`s and when ordering actions yourself, add `nothing()` where implicit input would be wrong.
- `getDictionary(text)` parses JSON; nested values need `getDictionary(getValue(…))` again before key reads.
- `downloadURL`/`jsonRequest`/`formRequest`/`fileRequest`: headers and body must be dictionary literals (`dictionary!`), values may interpolate. Response type is generic: `getDictionary(resp)` for JSON.
- Number formatting: `"{x}"` of a float can show many decimals; use `formatNumber(x, 2)` or `round(x, "Hundredths")`.
- `showNotification` does not stop; `alert` waits (OK only); `confirm` has Cancel which stops the Shortcut.
- `output(...)` returns to the caller (Siri, Action button, Run Shortcut, widgets) and stops. `mustOutput(x, "response")` speaks/shows `response` when there is no caller. `outputOrClipboard` copies when there is no caller.
- Persistent data across runs (iOS 27): `storeValue(key, value[, global])`, `getStoredValue`, `deleteStoredValue`. On iOS 26 use a file; paths are relative to iCloud Drive/Shortcuts: `saveFile("myapp/state.json", state, true)`, then `const f = getFile("myapp/state.json", nil, false)` (no error when missing) and `getDictionary(f)` (verified to compile).
- `askModel` (iOS 27 "Use Model", Apple Intelligence cloud), `askProModel`, `askDeviceModel` (on-device, works offline on the A19 Pro), `askChatGPT` (needs ChatGPT extension enabled). `resultType` "Text|Number|Date|Boolean|List|Dictionary" makes the model return that type. `allowSearch` (web knowledge) exists on cloud models only. On iOS 26 these names differ: `askLLM(prompt, "Private Cloud Compute")`/`askCloudLLM` are the 26-only variants.

## iPhone 17 Pro run surfaces

- **Action button**: Settings → Action Button → Shortcut. Runs with no input (`ShortcutInput` empty), so give the Shortcut a menu or a sensible default. A `menu` is a good Action button pattern.
- **Control Center / Lock Screen controls**: add a "Shortcut" control. **Back Tap**: Settings → Accessibility → Touch → Back Tap. **Siri**: the Shortcut name is the phrase; `output`/`mustOutput` text is spoken. **Spotlight**: `#define from search, spotlight`; Spotlight input arrives as `ShortcutInput`.
- **Camera Control** launches camera-capable apps and Visual Intelligence; it does not run arbitrary Shortcuts (not verified on iOS 27, check Settings → Camera → Camera Control).
- **Share sheet**: `#define from sharesheet` + `#define inputs …`; on-screen content: `onscreen`.
- **Widgets**: actions that need UI (Quick Look, camera, microphone, pickers, `Ask`, compose sheets, file pickers) open the Shortcuts app; memory is tight, keep widget Shortcuts small.
- **Locked device**: actions that open an app, HomeKit locks/doors and file access may need unlocking. Automations run without asking only when enabled per automation.
- **Settings the user may need** (Settings → Apps → Shortcuts → Advanced; Private Sharing is on the Shortcuts settings page itself): Allow Running Scripts (Run JavaScript on Webpage, SSH), Allow Sharing Large Amounts of Data, Private Sharing (to import Shortcuts from others).
- Apple Intelligence is available on the iPhone 17 Pro (A19 Pro). Use the on-device model for privacy/offline, cloud for quality.

## Action index (by include)

Signatures: `go run . --action=name` (prints arguments, enums, defaults, version and platform limits). `go run . --action=` with an empty value prints everything (~7000 lines); grep it. `--docs=<category>` currently crashes (`Unknown type 'worldClockCity'`), use `--action=`.

- **basic** (no include): stop, nothing, comment, typeOf, getObjectOfClass, show, quicklook, output, outputOrClipboard, mustOutput, contentGraph, count, alert, confirm, showNotification, prompt, number, formatNumber, getNumbers, randomNumber, text, wait, waitToReturn, search, dictionary, getDictionary, getKeys, getValues, getValue, setValue, getName, setName, chooseFromList, getFirstItem, getLastItem, getRandomItem, getListItem, getListItems, addListItem, prependListItem, insertListItem, list, run, runSelf; builtins rawAction, makeVCard, embedFile
- **a11y**: setBackgroundSound, setBackgroundSoundsVolume, setTextSize, setSoundRecognition, magnifierDescribe, magnifierReader, magnifierPointAndSpeak, set/toggle + BackgroundSounds, MediaBackgroundSounds, AutoAnswerCalls, ClassicInvert, ClosedCaptionsSDH, ColorFilters, Contrast, LEDFlash, LeftRightBalance, LiveCaptions, MonoAudio, ReduceMotion, ReduceTransparency, SmartInvert, SwitchControl, VoiceControl, WhitePoint, Zoom
- **calendar**: addCalendar, showInCalendar, editEvent, getEventDetail, removeEvents, openRemindersList, addQuickReminder, removeReminders, makeRemindersGroup, makeRemindersSection, deleteRemindersGroups, deleteRemindersSections, createAlarm, getAlarms, deleteAlarm, turnOnAlarm, turnOffAlarm, toggleAlarm, openAlarm, startTimer, pauseTimer, resumeTimer, cancelTimer, getCurrentTimerDetail, toggleSleepAlarm, start/stop/lap/resetStopwatch, addWorldClock, removeWorldClock, getCityTime, openClockTab, getDates, date, adjustDate, getHolidayDate, currentDate, formatDate, formatTime, formatTimestamp
- **contacts**: getContacts, filterContacts, getContactDetail, selectContact, call, facetimeCall, getPhoneNumbers, selectPhoneNumber, getEmails, selectEmailAddress, removeContactDetail, newContact, updateContact, emailAddress, phoneNumber
- **crypto**: base64Encode, base64Decode, hash
- **device**: getDeviceDetail, getCurrentApp, getVisibleApps, getOnScreenContent, getSelectedText, getOrientation, lockScreen, shutdown, reboot, vibrate, flashlightOn, flashlightOff, toggleFlashlight, showControlCenter, set/toggleLowPowerMode, getBatteryLevel, connectedToCharger, isCharging, getChargeLimit, getDeviceUsage, set/toggle + AirplaneMode, Bluetooth, Wifi, CellularData, OrientationLock, Hotspot, setBrightness, setVolume, setRingtoneVolume, setAlarmVolume, setAlertVolume, searchPasswords, dismissSiri, returnToHomescreen, openApp, hideApp, quitApp, killApp, splitApps, hideAllApps, quitAllApps, killAllApps
- **documents**: makeArchive, extractArchive, addToBooks, markup, getFileLink, appendToFile, prependToFile, createFolder, deleteFiles, selectFile, selectFolder, getFile, getFileFromFolder, openFile, getParentDirectory, file, getFileDetail, getSelectedFiles, getFolderContents, reveal, rename, saveFilePrompt, saveFile, fileSize, labelFile, filterFiles, openNote, appendNote, appendNoteSection, prependNoteSection, filterNotes, showQuickNote, print, convertToUSDZ
- **dropbox**: getDropboxFile, selectDropboxFile, saveToDropbox, saveToDropboxPrompt, appendDropboxFile, prependDropboxFile
- **images**: combineImages, cropImage, flipImage, maskImage, customImageMask, overlayImage, customImageOverlay, resizeImage, resizeImageByPercent, resizeImageByLongestEdge, removeBackground, rotateMedia, convertImage, convertToJPEG, stripImageMetadata, getImageDetail, makeImageFromRichText, extractImageText, getImages, makeGIF, addToGIF, makeVideoFromGIF, getImageFrames
- **intelligence**: askModel, askProModel, askDeviceModel, askChatGPT, askCloudLLM/askLLM (iOS 26 only), adjustTextTone, generateList, generateTable, generateProofread, generateRewrite, generateSummary, generateKeyPoints, generateImage
- **location**: location, currentLocation, homeLocation, workLocation, getCurrentLocation, getTravelTime, getLocationDetail, getAddresses, streetAddress, openInMaps, getMapsLink, getHalfwayPoint, getCurrentWeather, getWeatherForecast, getWeatherDetail, addWeatherLocation, removeWeatherLocation
- **math**: calculate, statistic, round, ceil, floor, measurement, convertMeasurement
- **media**: searchAppStore, showIniTunes, recordAudio, encodeAudio, playSound, startShazam, getShazamDetail, takePhoto, takeVideo, takeScreenshot, searchPodcasts, getPodcastDetail, getPodcasts, playPodcast, stripMediaMetadata, setMetadata, encodeVideo, trimVideo, searchVoiceMemos
- **music**: getCurrentSong, addToMusic, selectMusic, playMusic, getMusicDetail, play, pause, togglePlayPause, skipBack, skipFwd, seek, playNext, playLater, clearUpNext, addToPlaylist, getPlaylistSongs
- **network**: getWifiDetail, getCellularDetail, getEthernetDetail, getCurrentVPN, findVPNs, connectToServer, runSSHScript, getExternalIP, getLocalIP, isOnline, getHotspotPassword, setHotspotPassword
- **pdf**: makePDF, optimizePDF, splitPDF, makeImageFromPDFPage, getPDFText
- **photos**: favoritePhotos, unfavoritePhotos, hidePhotos, unhidePhotos, enhancePhotos, unenhancePhotos, openPhoto, deleteAlbums, findAlbums, createAlbum, renameAlbum, searchPhotos, deletePhotos, getLastImport, getLatestBursts, getLatestLivePhotos, getLatestScreenshots, getLatestPhotos, getLatestVideos, removeFromAlbum, savePhoto, selectPhotos
- **settings**: DNDOn, DNDOff, toggleDND, getFocusMode, setFocusMode, toggleFocusMode, getMultitaskingMode, lightMode, darkMode, toggleAppearance, setWallpaper, getAllWallpapers, getWallpaper, set/toggle + NightShift, TrueTone, StageManager
- **sharing**: share, getClipboard, setClipboard, sendEmail, sendMessage, findEmail, findMessage, findConversation, airdrop, setAirdropReceiving, makeQRCode, scanCode, scanCodeInImage
- **shortcuts**: getShortcuts, getShortcutDetail, searchShortcuts, makeShortcut, createShortcutLink, openShortcut
- **storage** (v27): storeValue, getStoredValue, deleteStoredValue
- **text**: makeHTML, getRichTextFromHTML, makeMarkdown, getRichTextFromMarkdown, listen, getTextFromImage, getEmojiName, getText, makeSpokenAudio, define, speak, transcribeText, uppercase, lowercase, capitalize, capitalizeAll, titleCase, alternatingCase, correctSpelling, replaceText, trimWhitespace, matchText, getMatchGroup, getMatchGroups, containsText, splitText, joinText
- **translation**: translate, detectLanguage
- **web**: openURL, expandURL, getURLs, getURLDetail, getURLHeaders, urlEncode, urlDecode, openXCallbackURL, openCustomXCallbackURL, getCurrentURL, showWebpage, runJavaScriptOnWebpage, getWebPageDetail, searchWeb, getWebpageContents, getGifs, searchGiphy, getArticle, getArticleDetail, getRSS, getRSSFeeds, downloadURL, formRequest, jsonRequest, fileRequest, url, addToReadingList
- **mac** (macOS only, error on iOS with `#define mac false`): getApps, makeDiskImage, makeSizedDiskImage, startScreensaver, sleep, displaySleep, takeInteractiveScreenshot, moveWindow, resizeWindow, runShellScript, runAppleScript, runJSAutomation, getWindows

## Gaps: Shortcuts actions Cherri does not have

Common actions with no Cherri definition (checked against `actions/` and `actions_std.go`): Add New Reminder, Find Reminders, Get Upcoming Reminders, Add New Event, Find Calendar Events, Get Upcoming Events, Create Note, Find Photos, Log Health Sample, Find Health Samples, Log Workout, Control Home/Home scenes, Get Time Between Dates, Convert Time Zone, Continue in Shortcuts App, Set Playback Destination, Open Visual Intelligence, Launch Measure, Stocks, Sports, Freeform, Create New Memory, Set Battery Charge Limit (26.4), Open Search (Spotlight; plist above), and the iOS 27 Messages actions (Send Tapback, Mark as Read, Delete Messages, Delete Conversations, Open Inbox, Search in Messages app) and Reminders Edit List. Third-party app actions are never in the library.

To use one: get its plist by `--import` of a one-action Shortcut the user builds (see above), then write a `rawAction` or an `action` definition. Candidate keys from ScPL's Shortcuts 2.2 (iOS 12) data, a starting point only and **not verified on iOS 26/27**:

- `is.workflow.actions.addnewreminder`: WFCalendarItemTitle, WFCalendarItemCalendar, WFCalendarItemNotes, WFCalendarItemAlert, WFAlertTrigger (At Time | At Location), WFAlertCustomTime, WFAlertLocation, WFAlertLocationProximity (Enter | Leave), WFAlertLocationRadius
- `is.workflow.actions.addnewevent`: WFCalendarItemTitle, WFCalendarItemLocation, WFCalendarItemCalendar, WFCalendarItemStartDate, WFCalendarItemEndDate, WFCalendarItemAllDay, WFCalendarItemNotes, WFAlertTime (At time of event | 5 minutes before | 15 minutes before | 30 minutes before | 1 hour before | 2 hours before | 1 day before | 2 days before | 1 week before | Custom), WFAlertCustomTime
- `is.workflow.actions.getupcomingevents`: WFGetUpcomingItemCalendar, WFGetUpcomingItemCount, WFDateSpecifier (Any Day | Today | Tomorrow | Specified Day), WFSpecifiedDate. `getupcomingreminders`: WFGetUpcomingItemCalendar, WFGetUpcomingItemCount
- `is.workflow.actions.gettimebetweendates`: WFInput, WFTimeUntilReferenceDate (Right Now | Other), WFTimeUntilCustomDate, WFTimeUntilUnit (Total Time | Seconds | Minutes | Hours | Days | Weeks | Months | Years)
- `is.workflow.actions.health.quantity.log`: WFQuantitySampleType, WFQuantitySampleQuantity, WFQuantitySampleDate; `health.workout.log`: WFWorkoutReadableActivityType, WFWorkoutDate, WFWorkoutDuration, WFWorkoutCaloriesQuantity, WFWorkoutDistanceQuantity
- `filter.reminders`, `filter.calendarevents`, `filter.photos`, `filter.health.quantity`: content filters (`WFContentItemFilter`, sort/limit keys like the `filterNotes` definition). Build these in the app and import; the filter structure is not hand-writable reliably.

For the playground, put the confirmed `action` definition at the top of the Shortcut's own file (followed by a blank line), never a captured `rawAction`. In the Cherri Shortcuts app a definition fails on the second compile of a session, so there use an uncaptured `rawAction` or wait for the app to update its compiler. When a definition is confirmed, also consider adding it to `actions/<category>.cherri` with a test (see `CLAUDE.md` "Action definitions"), so it becomes standard.

## Docs that are out of date (cherrilang.org vs this compiler)

The site mostly documents the v2.4.0 release, which is what the playground runs, so where it differs from main it is often right for the playground (triggers, `{@i}`). Main differs in:

- Loop variables: docs show `"{@i}"`; the compiler requires `"{i}"`.
- Automations: docs say `#trigger charging`; the compiler uses `charger`, and also has keyboard, carplay, airplaneMode, lowPowerMode, duo and `battery >N`/`<N`.
- Features the docs mark "Future release" are implemented in main (not on the playground): action calls in expressions, compound assignment with variables/expressions/calls, expressions as arguments, app intents, `formRequest` file fields.

## Template

Playground-safe (checked with `playground-check.sh`: both compilers, identical plists):

```ruby
#define name My Shortcut
#define color blue
#define glyph lightningBolt

#include 'actions/device'

comment('What this does, who to contact')

const level = getBatteryLevel()
const charging = isCharging()

// <= instead of < because this condition is joined with &&
const summary = if level.number <= 19 && charging == false {
    text("🔋 {level}% – plug in")
} else {
    text("🔋 {level}%")
}

mustOutput("{summary}", "{summary}")
```

A fuller example, also playground-safe (network JSON, persistent storage, menu, nested conditions). The only diff lines are the harmless menu format:

```ruby
#define name Pogoda Licznik
#define color teal
#define glyph lightningBolt

#include 'actions/web'
#include 'actions/storage'
#include 'actions/device'
#include 'actions/math'

// Weather from Open-Meteo and a run counter kept in Shortcut storage (iOS 27)
const url = "https://api.open-meteo.com/v1/forecast?latitude=52.23&longitude=21.01&current=temperature_2m"
const resp = downloadURL(url)
const json = getDictionary(resp)
const current = getValue(json, "current")
const cur = getDictionary(current)
const tempRaw = getValue(cur, "temperature_2m")
const temp = number(tempRaw)
const rounded = round(temp)

const prev = getStoredValue("runs")
@count: number
const prevNumber = number(prev)
@count = prevNumber
@count += 1
storeValue("runs", "{@count}")

const choice = menu "Co pokazać?" {
    item "🌡 Temperatura":
        text("{rounded}°C")
    item "🔁 Licznik":
        text("Uruchomień: {@count}")
}

if temp <= 0 {
    vibrate()
} else {
    if @count >= 100 {
        vibrate()
    }
}

mustOutput("{choice}", "{choice}")
```

Before handing a Shortcut to the user: `playground-check.sh` passes with only harmless diff lines, no warnings you cannot explain, plist dump reviewed, no action from the v2.4.0 missing list, every action that needs the user's data or a permission is noted for them, and signing/delivery path stated.
