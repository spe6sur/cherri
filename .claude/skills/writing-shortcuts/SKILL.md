---
name: writing-shortcuts
description: Use when writing, reviewing or debugging a Cherri (.cherri) program that the user will run as a Shortcut on their iPhone (iPhone 17 Pro, iOS 26/27), as opposed to changing the compiler itself. Holds the verified syntax rules, runtime gotchas, cost model, action index, iOS 26/27 coverage gaps, iPhone run surfaces and the compile, inspect, sign and deliver loop.
---

# Writing Shortcuts in Cherri for iPhone

Everything marked **verified** was compiled with this repo at commit `79fa95a` (v2.4.0, identical to upstream `electrikmilk/cherri` main on 2026-11-30) and the plist inspected. Runtime behavior on the device still needs the user to run the Shortcut. The language docs are at `~/cherrilang.org/language/` if cloned, else https://cherrilang.org/language/. Where they disagree with this file, this file reflects the current compiler (the site lags in places, listed under "Docs that are out of date").

## The loop for every Shortcut

1. **Write** the program in `shortcuts/<name>.cherri`. `.gitignore` ignores `*.cherri` outside `actions/` and `tests/`; the `!/shortcuts/**/*.cherri` exception keeps user Shortcuts committable.
2. **Compile with `--debug`** (filename must be the first argument):
   ```bash
   go run . shortcuts/name.cherri --skip-sign -d
   python3 -I .claude/skills/writing-shortcuts/scripts/dump-plist.py "Name.plist"
   ```
   Read every action in the dump. Check: action count, that no `nothing`/`setvariable` is unexpected, magic variable names (`CustomOutputName` = the `const` name), `WFWorkflowTypes`, input classes, no-input behavior. `-d` also writes `name_processed.cherri` (source after includes and the function header). Delete the `.plist`, `_processed.cherri` and `_unsigned.shortcut` outputs afterwards; they are gitignored anyway.
3. **Sign.** iOS imports only signed Shortcuts. Unsigned output from Linux cannot be opened on the iPhone.
   - macOS signed into iCloud: `cherri name.cherri` signs natively (`-s=anyone` for "anyone" mode, default is contacts). `--open` imports it.
   - Linux: `--hubsign --routinehub-api-key=KEY` (RoutineHub HubSign; never commit or echo the key) or `--signing-server=URL` (a server running scaxyz/shortcut-signing-server, which itself needs macOS).
   - No Mac and no key: the user pastes the source into https://playground.cherrilang.org in Safari and exports a signed file (the playground signs via HubSign per the README/FAQ). Its compiler version may lag this repo, so prefer only actions that exist in the release it runs, and inline everything (no local `#include` of user files).
   - libshortcutsign/shortcut-sign (0xilis) signs on Linux only with an Apple ID private key and auth data dumped from a jailbroken device or AMFI-disabled Mac. Not a practical route.
4. **Deliver**: AirDrop/iCloud Drive/Files, then tap the file. Contact-signed files import for people in the signer's contacts; use `-s=anyone` when signing on macOS for general sharing.
5. **Device test** using the assertion pattern from `CLAUDE.md` (`alert("❌ FAIL: …")` on mismatch, `show("✅ All tests passed")` at the end). Ask the user for the result, a screenshot of any error, or an iCloud link to the imported Shortcut.

`TestCherriNoSign` only proves the compiler does not crash. Signing proves Shortcuts accepts the plist structure. Only running it on the iPhone proves behavior.

## Hyper-accurate verification without a Mac

The compiler can decompile any shared Shortcut from this container (verified, the iCloud API is reachable):

```bash
go run . --import=https://www.icloud.com/shortcuts/<id>      # writes <name>.cherri, unknown actions become rawAction(...)
go run . --refs=https://www.icloud.com/shortcuts/<id>        # #ref lines for device-bound files/music
```

To get the exact plist of an action Cherri lacks, or to check what Shortcuts itself produces: ask the user to build a tiny Shortcut with just that action on the iPhone, share it (Share → Copy iCloud Link), then `--import` it. The decompiled `rawAction` shows the exact identifier and parameter keys. This is the source of truth; never guess parameter keys for a Shortcut the user will rely on.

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
- Default target is iOS 27.2 (`WFWorkflowClientVersion 5114.0.8.3`). iPhone 17 Pro shipped with iOS 26 and runs iOS 27.x now. Ask which version the user's phone runs; use `#define version 26` if it is not on 27, which turns every v27 action and `else if` into compile errors instead of a broken import.

## Language rules that matter (verified)

**Values and naming**
- `const x = …` is a magic variable: 1 action, named `x` in the Shortcuts editor. `@x = …` adds a Set Variable (literal: 2 actions). Use `const` unless the value is reassigned or appended to.
- Declarations are not free: `@t: text`, `@n: number`, `@b: bool`, `@d: dictionary` each emit 2 actions (default value + Set Variable); `@a: array`, `@x`, `@x = nil` emit `nothing` + an empty Set Variable.
- Mutable variables need `@` everywhere, including inside text: `"{@name}"`. Constants, loop variables and globals do not: `"{name}"`, `"{i}"`, `"{ShortcutInput}"`.
- **Loop variables are constants.** `repeat i for 5 { … "{i}" … }`, `for item in @list { … item … }`. Writing `{@i}` is an error ("Repeat item 'i' is constant"). Each loop emits a Set Variable for its variable every iteration.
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
- `&&` or `||` (not mixed) compile to one native If with multiple conditions.
- `else if` compiles to iOS 27's native "Otherwise If" (one End If). It is a compile error with `#define version` below 27; nest `if` inside `else` there.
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
- **Compiler bug:** `for x in list("a", "b") { }` (an action call as the iterable) panics. Assign it first: `const l = list(…)` then `for x in l`.

**Functions**
- `function f(text a, number b = 2, text ?c): text { … output("{…}") }`. Arguments are mutable variables inside: `@a`. Outer variables are not visible (compile error).
- Cost model (measured from compiled plists): using any function adds a dispatch header of ~20 actions at the top of the Shortcut, plus ~4 per function, ~5 per argument (read, default, coerce, two Set Variables) and the body. One function with one argument cost 31 actions; two functions with three arguments in total cost 45. Each call is Dictionary + Run Shortcut (this Shortcut started again as a new instance, so slower than inline actions) + a Text coercion when assigned.
- Prefer inline code or `copy name { … }` / `paste name` (pure source pasting, zero overhead) for small reuse. Use functions for big repeated blocks or recursion.
- `#include 'stdfunc'` gives `runJS(script)` and `chooseFromVCard(items, prompt)`; both are functions, so they pull in the header.
- The first `comment('…')` is hoisted above the function header (use it for contact/instructions).

**Includes**
- Basic actions need no include. Every other category needs `#include 'actions/<category>'`; the compiler error names the exact include. The test suite auto-injects them, single-file compiles do not.
- `#include 'path.cherri'` for user files (relative to the including file; each file once).

**Import questions**
- `#question id "Prompt" "Default"` then use `id` as exactly one action argument (not inline text). For a stored value: `const v = text(id)`; for a dictionary: `#question cfg "…" {"url": ""}` + `const c = dictionary(cfg)`.

**Automations (`#trigger`, iOS 27+)**
- Embedded in the Shortcut; the user must enable each automation after import (Notify/confirmation settings are not stored). Several `#trigger` lines OR together.
- Supported: `wifi joined|disconnected|both`, `bluetooth|display|charger|keyboard|carplay connect|disconnect|both`, `stageManager|airplaneMode|lowPowerMode on|off|both`, `screenshot photos, files, clipboard`, `battery 30` / `battery >50` / `battery <20`, `duo open|closed|either`.
- Not supported in Cherri (set up in the app): time of day, alarm, sleep, arrive/leave, email, message, transaction, NFC, app open/close, Focus, workout, sound recognition, notification (new in 27).

**Raw actions and definitions**
- `rawAction("is.workflow.actions.x", {"Key": "value", "Var": "${@var}"})`; `"${@v}"` passes a variable as a whole value (for parameters that accept only a variable), `"text {@v}"` is interpolated text. Output can be captured: `const r = rawAction(…)`.
- Reusable: `action 'identifier' name(type arg: 'PlistKey', …): outType { "FixedKey": value }`. Use `enum` for fixed values, `#Enum` for quantity units. App intents: `app Name 'bundle.id' { 'IntentName' }` then `action #Name.IntentName name(…)`.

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

Common actions with no Cherri definition (checked against `actions/` and `actions_std.go`): Add New Reminder, Find Reminders, Get Upcoming Reminders, Add New Event, Find Calendar Events, Get Upcoming Events, Create Note, Find Photos, Log Health Sample, Find Health Samples, Log Workout, Control Home/Home scenes, Get Time Between Dates, Convert Time Zone, Continue in Shortcuts App, Set Playback Destination, Open Visual Intelligence, Launch Measure, Stocks, Sports, Freeform, Create New Memory, Set Battery Charge Limit (26.4), and the iOS 27 Messages actions (Send Tapback, Mark as Read, Delete Messages, Delete Conversations, Open Inbox, Search in Messages app) and Reminders Edit List. Third-party app actions are never in the library.

To use one: get its plist by `--import` of a one-action Shortcut the user builds (see above), then write a `rawAction` or an `action` definition. Candidate keys from ScPL's Shortcuts 2.2 (iOS 12) data, a starting point only and **not verified on iOS 26/27**:

- `is.workflow.actions.addnewreminder`: WFCalendarItemTitle, WFCalendarItemCalendar, WFCalendarItemNotes, WFCalendarItemAlert, WFAlertTrigger (At Time | At Location), WFAlertCustomTime, WFAlertLocation, WFAlertLocationProximity (Enter | Leave), WFAlertLocationRadius
- `is.workflow.actions.addnewevent`: WFCalendarItemTitle, WFCalendarItemLocation, WFCalendarItemCalendar, WFCalendarItemStartDate, WFCalendarItemEndDate, WFCalendarItemAllDay, WFCalendarItemNotes, WFAlertTime (At time of event | 5 minutes before | 15 minutes before | 30 minutes before | 1 hour before | 2 hours before | 1 day before | 2 days before | 1 week before | Custom), WFAlertCustomTime
- `is.workflow.actions.getupcomingevents`: WFGetUpcomingItemCalendar, WFGetUpcomingItemCount, WFDateSpecifier (Any Day | Today | Tomorrow | Specified Day), WFSpecifiedDate. `getupcomingreminders`: WFGetUpcomingItemCalendar, WFGetUpcomingItemCount
- `is.workflow.actions.gettimebetweendates`: WFInput, WFTimeUntilReferenceDate (Right Now | Other), WFTimeUntilCustomDate, WFTimeUntilUnit (Total Time | Seconds | Minutes | Hours | Days | Weeks | Months | Years)
- `is.workflow.actions.health.quantity.log`: WFQuantitySampleType, WFQuantitySampleQuantity, WFQuantitySampleDate; `health.workout.log`: WFWorkoutReadableActivityType, WFWorkoutDate, WFWorkoutDuration, WFWorkoutCaloriesQuantity, WFWorkoutDistanceQuantity
- `filter.reminders`, `filter.calendarevents`, `filter.photos`, `filter.health.quantity`: content filters (`WFContentItemFilter`, sort/limit keys like the `filterNotes` definition). Build these in the app and import; the filter structure is not hand-writable reliably.

When a definition is confirmed, consider adding it to `actions/<category>.cherri` with a test (see `CLAUDE.md` "Action definitions"), so it becomes standard.

## Docs that are out of date (cherrilang.org vs this compiler)

- Loop variables: docs show `"{@i}"`; the compiler requires `"{i}"`.
- Automations: docs say `#trigger charging`; the compiler uses `charger`, and also has keyboard, carplay, airplaneMode, lowPowerMode, duo and `battery >N`/`<N`.
- Features the docs mark "Future release" are implemented: action calls in expressions, compound assignment with variables/expressions/calls, expressions as arguments, app intents, `formRequest` file fields.

## Template

```ruby
#define name My Shortcut
#define color blue
#define glyph lightningBolt
#define noinput stopwith "Nothing to do"
#define version 27

#include 'actions/device'

comment('What this does, who to contact')

const level = getBatteryLevel()
const charging = isCharging()

const summary = if level.number < 20 && charging == false {
    text("🔋 {level}% – plug in")
} else {
    text("🔋 {level}%")
}

mustOutput("{summary}", "{summary}")
```

Before handing a Shortcut to the user: compiled with `-d` without warnings you cannot explain, plist dump reviewed, minimum version matches the phone, every action that needs the user's data or a permission is noted for them, and signing/delivery path stated.
