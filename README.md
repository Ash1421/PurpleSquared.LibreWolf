# PurpleSquared

A dark purple, **zero border-radius** theme for [LibreWolf](https://librewolf.net/)
and Firefox. Solid backgrounds, square corners, purple accents — the same palette
as the [PurpleSquared Flow Launcher theme](https://github.com/Ash1421/PurpleSquared.FlowLauncher).

![PurpleSquared on about:preferences](preview-preferences.png)

## Install

### One-liner (PowerShell)

```powershell
irm https://raw.githubusercontent.com/Ash1421/PurpleSquared.LibreWolf/main/install.ps1 | iex
```

Restart the browser afterwards.

### Manual

1. Download [`chrome/userChrome.css`](chrome/userChrome.css) and
   [`chrome/userContent.css`](chrome/userContent.css).
2. Copy them into your profile's `chrome` folder:

   ```
   %APPDATA%\librewolf\Profiles\<your-profile>\chrome\
   ```

   Find it in `about:profiles` → **Open Folder** next to *Root Directory*.
3. In `about:config`, make sure this is `true`:

   ```
   toolkit.legacyUserProfileCustomizations.stylesheets
   ```

   LibreWolf already enables it; Firefox needs it set by hand.
4. Restart the browser.

### From a clone

```powershell
git clone https://github.com/Ash1421/PurpleSquared.LibreWolf.git
cd PurpleSquared.LibreWolf
.\install.ps1
```

`install.ps1` finds your default profile through `profiles.ini`, backs up any
existing `chrome\*.css`, copies the theme, and enables the stylesheets pref.

| Option | What it does |
| --- | --- |
| `-ProfilePath <path or name>` | Install into a specific profile |
| `-Force` | Replace existing CSS that differs from the theme |
| `-Uninstall` | Restore the newest backup (or remove the theme files) |
| `-BrowserPath <dir>` | Use a non-default data folder |

## Palette

| Role              | Colour    |
| ----------------- | --------- |
| Background        | `#0F0F0F` |
| Surface           | `#1B1823` |
| Surface (raised)  | `#241F30` |
| Border            | `#3A3350` |
| Text              | `#EAE3F7` |
| Text (secondary)  | `#C7B8E0` |
| Text (muted)      | `#8F87A3` |
| Accent            | `#A866FF` |
| Accent (hover)    | `#C79BFF` |

## What it changes

**`userChrome.css`** — the browser UI:

- Hides the tab bar (`#TabsToolbar`) and the sidebar header.
- Zero border-radius on every element.
- Toolbar, URL bar, search bar, sidebar and toolbox: `#0F0F0F`, with `#3A3350`
  borders and an `#A866FF` focus ring on the URL bar.

**`userContent.css`** — `about:` pages:

- New tab, settings, add-ons and other `about:` pages use the dark purple palette.
- Overrides the `--color-*`, `--background-color-*`, `--border-color` and table
  variables that Firefox's design system reads.
- Hides the **Personalize** button on the new tab page.

![PurpleSquared on about:newtab](preview-newtab.png)

## Notes

- The tab bar is hidden by design. Tabs still work — switch with `Ctrl+Tab` and
  close with `Ctrl+W`.
- Tested with LibreWolf **161** on Windows 11.
- If the theme doesn't appear, check that `toolkit.legacyUserProfileCustomizations.stylesheets`
  is `true` and that the files sit directly in `chrome\`, not in a subfolder.

## Uninstall

```powershell
.\install.ps1 -Uninstall
```

That restores the newest `chrome\backup-*` folder. If there is no backup, it
removes `userChrome.css` / `userContent.css` only when they still match the
theme, so a locally edited copy is never deleted.

Manually: delete the two files from `chrome\` and restart the browser.

## License

[GPL-3.0](LICENSE) © Ash1421
