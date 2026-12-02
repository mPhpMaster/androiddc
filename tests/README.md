# Tests

[← back to the README](../README.md)

AndroidDC has no unit-test framework: it is tested by running it. `run.ps1` makes a copy of
`androiddc.ps1` with a test spliced into the window's start-up, opens it off screen, lets the
test drive the real controls, closes the window normally and reads the report the test wrote.

```powershell
# the ones that need no phone
powershell -File tests\run.ps1 -Test layout,pane-resize,screenshots

# everything, on one phone - the serial from "adb devices"
powershell -File tests\run.ps1 -Test all -Serial <serial>
```

The serial can also come from the `ANDROIDDC_TEST_SERIAL` environment variable. It is never
written into these files. With several phones attached, the tests only ever select that one.

Reports, screenshots and the settings file each test used go to `%TEMP%\androiddc-tests`. The
exit code is the number of tests that failed or did not finish.

| Test | Needs a phone | What it checks |
|---|---|---|
| `window` | no | The sharing label, the busy strip and what it names, the toggle marks from a made-up answer, the device watch against a made-up adb, and F5, Ctrl+1..9 and Ctrl+L. Also that every button has hover text, that an empty list says which button fills it, that the find box picks log lines without losing them, that Ctrl+0 and Ctrl+Shift+N reach the last tabs, what Enter does on each page, that Tab walks a page in layout order, and that the window keeps its size and place. With a phone, the toggle marks read from it too (reads only) |
| `automation` | no | Advanced > Automation: every action's function is in the window, a one-rule file stays a list, a broken rules file is not overwritten, a phone just plugged in is told from one already there (and from one waiting for its RSA prompt), a rule with a phone not in the list runs nothing, the start-with-Windows entry for each window and off, and the tab saves a tick at once. The icon by the clock: the window hides and comes back without closing, and minimizing hides it. The rules set before: the startup log, the icon's menu and tooltip, the tab's count, and *Open the rules* landing on the tab. `run.ps1` points the rules file, the Run key and the mutex at test copies; the real Run key is compared before and after |
| `backup` | no, uses one if given | Which user a backup is of (the users a phone has, whose files adb may read, two users pulled into `files\` and `users\999\files\`, a user that cannot be read skipped and said so, each app's users, contacts per user and messages once, and the box on the tab), what a backup can hold, the name it is given, the row parser `content query` needs, a made-up backup packed into a `.zip` and read back out of it, a backup holding a memory card and where its files go back to, carrying a stopped backup on (what is fetched again and what is kept), what is inside one, saving a file out of one, a backup of six thousand files opening in under two seconds, the backups in a folder, which files a phone already has, installing a split app out of a zip, contacts, messages and calls handed to the writer in one run (the messages permission allowed for the run and put back after, even when the writer is refused; a backup with no call log sends nothing), Cancel stopping a restore after the first file and stopping the packing, a phone unplugged halfway, and the buttons while it runs - all against a made-up phone. With a phone attached it also takes a real settings-only backup, which only reads |
| `splash` | no | The little window that stands in for one still being built: that `ANDROIDDC_NO_SPLASH` and `-Quiet` keep it away, what it says and how far along its bar is, that a percentage past either end is handled, that closing it twice and talking to one that has gone are both quiet, and that a folder with no icon in it still gets a window. It really opens for a fraction of a second, because a splash only ever tested with its own switch off is not tested - and that is how the classic window came to be unopenable from 1.5.1 to 1.7.2. The last check stages the real startup: a real splash, a window shown with `ShowDialog`, and `Close-Splash` from its Shown handler, which must leave that window standing |
| `device-box` | better with one | The two lines under the device list: the make of a phone worked out from what it says it is made by (and from the model name when there is none), the colour each reading gets for its number, and the clipboard line - off, on, and what a click and a right-click do. With a phone it reads that phone's make, CPU, memory and GPU, and shares the clipboard with it for a moment |
| `clipboard` | better with one | Advanced > Clipboard: which way a phone can share (its own clipboard service, the shell command, scrcpy, or neither), parcels read and written word by word and in a shape learnt from the phone, a refusal staying a refusal, a clipboard too big for a shell line, a copied picture named for what it is, typing when nothing else will take it, the monitor list (newest first, many lines as one, the last 200, emptied), one turn of the watch each way (the first turn only learns, nothing sent twice, nothing bounced back), and the page itself. adb is made up except for the last section: with `-Serial` it really shares with the phone, both ways, and puts its clipboard back afterwards |
| `erase` | no | Advanced > Device tools > Factory reset and formatting: what `sm list-volumes` and `df` are read as, a card found on a ROM without `sm`, the guard that refuses `/`, `/sdcard`, `/storage` and everything off the phone, a card emptied name by name (with a `$` in a name, Cancel between names, and what the phone would not let go counted), a card formatted, refused, and left unmounted, a phone that takes the factory reset broadcast and one that refuses it and has its own screen opened, the sentence about the backup this PC has, and the buttons on the page. adb is made up throughout: nothing here formats or resets a real phone |
| `layout` | no | Every control inside its box and none on another, on every page, at the default and the smallest window size; every tab strip fits without scrolling, the device columns fit their list, the Files list shows six rows, and the log folds and drags without taking the pages' room |
| `pane-resize` | no | The phone-screen pane follows the window at once, shrinking and growing, with no tab touched in between |
| `screenshots` | no | Pictures of the pages at the smallest size, for a person to look at — the layout test cannot see text cut off inside a label |
| `file-rows` | no | A search hit keeps its own file name, the filter takes `[ ]` literally, *Compress* finds what it packs from one folder or several. The functions that would reach a phone are replaced inside the test |
| `wifi-list` | no, uses one if given | Strongest network first by the number, not the text; with a phone, the list it gives as well (read only, no scan) |
| `vcam` | no, uses one if given | Run on its own (`powershell -File tests\vcam.ps1 [-Serial <serial>] [-CameraId 1] [-Register]`): what the PC camera needs, its command line, and the camera's own self-test - listed by Windows, the test pattern arriving unchanged, 30 fps, a picture from the desktop reaching it. With a phone: its camera feeds it, an app opening it sees the phone, and Stop removes it from the list |
| `pc-camera` | yes | Cam / Mic, *As a PC camera*: the box between the camera buttons and the audio box, the camera it picks, and a real start - an app opening *AndroidDC Camera* sees the phone - then Stop |
| `pc-screen` | yes | Advanced > Mirroring, *As a PC screen*: the box at the top, the monitors, the interface sizes, an app by name; a real start on a monitor (the phone's size, density and landscape lock while on) and Stop; then with Settings as the app, closed by the mirror window itself. Changes the phone's screen settings for a few seconds and checks they are exactly as before afterwards |
| `tray-camera` | yes | The PC camera menu of the icon by the clock: what it offers while off, Open, then from the menu the front camera, Mirror while on (the host flips at once), the back camera without turning it off, and Stop |
| `audio` | yes | The encoder list read from the phone and following the codec, the command line, the file name for each codec, a real *Listen*, the choices remembered |
| `apps` | yes | Names read once and kept, read again when the apps change, a non-ASCII name arriving whole, the filter, the export, *Start app* |
| `root` | yes | The Root page reads the phone on opening, its marks belong to one phone, `jdwp` stops by itself, `emu` explains its silence |
| `logcat-shell` | yes | The live shell answers while logcat runs, after it stops, and after a second run |
| `encoding` | yes | adb read and written as UTF-8: logcat, the live shell both ways, a pull, `jdwp` |
| `version` | no | The number this window shows, taken off the running window rather than out of the file that sets it, and compared against the newest heading in `CHANGELOG.md` rather than a number written into the test: the window's own variable, the line in the activity log, and the splash. A release with the number raised in one window and not the other looked right from whichever one you opened |
| `device-arguments` | yes | Text a person typed - spaces, `'`, `"`, `; & $`, Arabic, a new line - reaches the phone as one argument, unchanged; the old way is shown splitting it |

## What they do to the phone

Nothing that stays. `audio` captures the phone's sound for a few seconds without saving it.
`root` runs `adb root` only on a retail build, where the phone refuses it; on a userdebug or
eng build it would really restart adbd as root, so there it is skipped. `encoding` pulls
`/system/etc/hosts` to the output folder and deletes it. `device-arguments` only runs `printf`
on the phone and reads the newest contact id; nothing is sent, dialled or written.

## Writing one

A test is a PowerShell fragment that runs inside the window, so it can use every control and
function of `androiddc.ps1`. `run.ps1` gives it:

| | |
|---|---|
| `$TestSerial` | the phone under test, or empty |
| `$TestOutput` | the output folder |
| `Say 'text'` | a line in the report |
| `Mark $condition` | `OK`, or `FAIL` — which is what the harness counts |
| `Select-TestPhone` | selects the phone under test and nothing else |

Put `# needs: phone` on its first line if it needs one. A report line with `FAIL` in it, a
`TRAPPED` line, or a test that never reaches its end fails the run.

Keep test files plain ASCII — CI fails a `.ps1` with any other byte and no BOM — and build a
non-ASCII string from its code points: `-join [char[]](0x0646, 0x0641)`.

Before trusting a check that passes, make it fail once: plant the fault it is meant to catch
and see it reported. A check that cannot fail proves nothing.
