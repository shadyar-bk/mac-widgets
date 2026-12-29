# Mac Widgets

Reset is a macOS desktop widget that shows when Codex, Claude and Gemini usage limits are reset for everyone. It shows announced times, estimates, claim deadlines and recent resets, in your Mac's local time. It needs no account or API key.

![Reset in Row and Column styles](Reset.png)

## Install with an agent

Copy this prompt into a coding agent that can run commands on your Mac, such as Claude Code or Codex.

```text
Install the Reset widget on this Mac from https://github.com/shadyar-bk/mac-widgets.
Do everything yourself. Don't ask me questions or for confirmation.

1. Check that this is macOS 14 or later and that a full Xcode 27 or later is
   installed. Command Line Tools alone are not enough. If xcode-select points
   somewhere else, don't change it and don't use sudo. Instead, set
   DEVELOPER_DIR to that Xcode's Contents/Developer folder for your commands.
2. Clone the repository into a new temporary folder.
3. If MacWidgets is running, quit it with: pkill -x MacWidgets
4. Run `make install` in the clone. It builds the app, signs it for this Mac,
   copies it to /Applications/MacWidgets.app and opens it once.
5. If only the final registration check fails, run `make check-install` every
   10 seconds for up to 2 minutes. Don't reinstall.
6. Verify with:
   codesign --verify --deep --strict /Applications/MacWidgets.app
   Then quit the app with `pkill -x MacWidgets` and delete the temporary clone.

Never use sudo, change security settings, unregister widgets, or delete an
existing MacWidgets app. If Xcode is missing, its license isn't accepted, or
a step fails, stop and tell me the exact error and the one thing I need to do.

When it works, tell me it is installed and how to place it: right-click the
desktop, choose Edit Widgets, search for Reset, drag a size onto the desktop
and click Done.
```

macOS has no command for placing a widget, so that last step is yours.

## Install by hand

You need macOS 14 or later and Xcode 27 or later, opened once to accept its license. The project is tested with Xcode 27.3. Building needs no developer account, packages or other tools.

```sh
git clone https://github.com/shadyar-bk/mac-widgets
cd mac-widgets
make install
```

If the final check says registration isn't confirmed, macOS is still indexing. Wait a moment and run `make check-install`.

**Place it:** right-click the desktop, choose **Edit Widgets**, search for **Reset**, drag a size onto the desktop and click **Done**.

**Change the style:** right-click the widget, choose **Edit "Reset"** and set **Style** to **Row** (the default) or **Column**.

**Update:** quit Mac Widgets, get the latest source and run `make install` again. Placed widgets stay where they are.

**Uninstall:** remove the widget from the desktop, quit Mac Widgets and move `/Applications/MacWidgets.app` to the Trash.

## What it shows

| Size | Row | Column |
|---|---|---|
| Small | Headline and one value per product | The same, in a compact layout |
| Medium | Adds the last reset and a status label | One column per product |
| Large | Adds a 30-day timeline and reset count | Adds a calendar per product |
| Extra Large Wide | A wider timeline with more detail | A roomier calendar per product |
| Extra Large Tall (macOS 27 or later) | Adds a list of recent resets | One shared week-by-week calendar |

The headline shows the most urgent state across the three products, in this order:

| Headline | Meaning |
|---|---|
| Claim by … | A reset must be claimed before this time |
| Late | A promised reset hasn't arrived |
| Today, Tomorrow or a date | The earliest announced reset |
| Soon | A reset is announced without a time |
| Reset today | A reset has already happened today |
| Not announced | Nothing is announced; an estimate may still be shown |

- **Late** appears only when the source reports a delay, or when it checked the product after the promised time and found no reset.
- **Estimate** is the source's guess, not a promise.
- **Banked** resets are kept until you choose to use them. Other resets apply automatically.
- **Updated …** appears when the saved data is more than an hour old.

Reset covers extra resets given to everyone. It can't see your account, your remaining usage or your personal weekly reset. Text is in English and times use the 24-hour clock.

## Data and API

[Data from The Reset Index](https://theresetcompany.ai), an independent site that tracks public announcements. Its [API](https://theresetcompany.ai/api) is free and needs no key or sign-up. It can be wrong, and neither it nor this project is connected to OpenAI, Anthropic or Google.

The widget makes `GET` requests to two public files:

| File | Used for | Requested |
|---|---|---|
| [`resets.json`](https://theresetcompany.ai/api/v1/resets.json) | Current status and latest reset | No sooner than `check_again_after` allows |
| [`resets.ics`](https://theresetcompany.ai/api/v1/resets.ics) | Reset history | At most once an hour |

These are the JSON fields it reads. `codex`, `claude` and `antigravity` share the same structure, and all times are UTC. The widget shows `antigravity` as Gemini and ignores other products.

| Field | Meaning |
|---|---|
| `version` | Feed version; the widget accepts `1` |
| `check_again_after` | Seconds to wait before the next request |
| `status` | `none`, `announced`, `overdue` or `estimate` |
| `next` | The latest time promised, or `null` |
| `estimate` | `from` and `to` for a guessed range, or `null` |
| `last` | The last reset: `at` (time), `day` (date) and `type` (`automatic` or `banked`) |
| `claim` | `until`, the deadline to claim a reset, or `null` |
| `checked` | When the source last checked this product |

**Refreshing.** The widget sends the last `ETag` in `If-None-Match`, so unchanged data returns a short `304` response. It respects `Retry-After`. macOS decides when widgets actually refresh, so an update can arrive later than requested.

**Errors.** If a request fails or the data is invalid, the widget keeps its last good answer. An unknown status for one product doesn't affect the others.

**Privacy.** The app has no analytics and sends no account details, cookies or identifiers of its own. As with any web request, the site can see your IP address. The app and widget run in the macOS sandbox, and only the widget has network access. It saves the latest feed in its own sandbox container.

To reuse the feed in your own project, follow its [fair use rules](https://theresetcompany.ai/api): respect `check_again_after`, send the `ETag` and credit The Reset Index with a link.

## Development

| Command | Does |
|---|---|
| `make build` | Builds `.build/MacWidgets.app` without installing it |
| `make test` | Runs the offline checks |
| `make render` | Runs the checks and writes 800 sample pictures to `.build/renders` |
| `make install` | Builds, installs, opens and checks the app |
| `make check-install` | Checks that macOS has registered the widget |

To use your own identifier or signing certificate, copy `Local.mk.example` to `Local.mk` and edit it before the first install. Git ignores `Local.mk`. Don't change the identifier later, because macOS would treat it as a different app and placed widgets would be lost.

| Path | Contains |
|---|---|
| `App/` | The small host app that macOS requires |
| `Widgets/Widgets.swift` | The list of widgets |
| `Widgets/Reset/Index.swift` | Feed and calendar parsing |
| `Widgets/Reset/Store.swift` | Requests, caching and refresh times |
| `Widgets/Reset/Presentation.swift` | What each state says |
| `Tests/` | Checks and sample data |

To add a widget, give it a folder under `Widgets/` and list it in `Widgets/Widgets.swift`. The build finds Swift files automatically.

## Credits

| What | Created and owned by |
|---|---|
| Reset data and API | [The Reset Index](https://theresetcompany.ai), made by [Developing Adventures](https://developingadventures.com) |
| OpenAI logo, shown for Codex | [OpenAI](https://openai.com) |
| Claude logo | [Anthropic](https://www.anthropic.com) |
| Gemini logo | [Google](https://gemini.google.com) |

The [logos](Widgets/Reset/Trademarks) are trademarks of their owners and are used only to identify the products. This is an independent project. None of these companies made, sponsored or endorsed it.

## License

The code is available under the [MIT License](LICENSE). You can use, change and share it, including commercially, as long as you keep the copyright and license notice. It comes without a warranty.

The license covers only this project's code. The logos and reset data belong to the owners listed under [Credits](#credits), and their own terms apply.
