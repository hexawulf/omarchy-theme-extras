# Omarchy theme extras

Optional helper scripts for the 0xWulf [Omarchy](https://omarchy.org/) themes. The themes work without them.

The scripts live here so that the theme repositories contain only theme files.

| Script | Use |
|---|---|
| `ghostty-theme.sh` | Adds the [Ghostty](https://ghostty.org/) theme of a theme and switches it with the theme |
| `fastfetch-theme.sh` | Adds the pixel-art [Fastfetch](https://github.com/fastfetch-cli/fastfetch) layout of a theme and switches it with the theme |
| `render-intro.sh` | Renders a zoom intro in another size, such as 4K, or from your own wallpaper |
| `play-intro.sh` | Plays an intro video once, to test a new render |

## Get the scripts

```bash
git clone https://github.com/hexawulf/omarchy-theme-extras.git
cd omarchy-theme-extras
```

Every script has `--help` and `--dry-run`. A dry run prints the actions and changes nothing.

## Ghostty themes

```bash
./ghostty-theme.sh install mumen --dry-run
./ghostty-theme.sh install mumen
```

The script copies the theme file to `~/.config/ghostty/themes/` and adds an Omarchy hook. Ghostty uses the file while the theme is active. With other themes it uses the colors that Omarchy generates.

If you already have a `20-ghostty-theme` hook with a theme list, the script adds one entry to it. It makes a backup before it changes your hook or your Ghostty config.

To remove a Ghostty theme:

```bash
./ghostty-theme.sh uninstall mumen
```

## Fastfetch layouts

```bash
./fastfetch-theme.sh install mumen --dry-run
./fastfetch-theme.sh install mumen
```

The script copies the layout to `~/.config/fastfetch/themes/` and adds an Omarchy hook. Fastfetch uses the layout while the theme is active. With other themes it goes back to your own layout, which the script keeps as `default.jsonc`.

The files come from the installed theme. If you installed the theme from the Omarchy Marketplace, the script downloads them from GitHub.

To remove a layout:

```bash
./fastfetch-theme.sh uninstall mumen
```

Kiri-kage is a dark theme with an optional light Ghostty theme. Add `--light` if you use that one.

The layouts need a Nerd Font and a terminal with true color.

## Zoom intros

The themes already include a 2560x1440 intro. Render it again only if you want another size:

```bash
./render-intro.sh oppacrypt --res 3840x2160
```

This replaces the video in the installed theme. To get the original back, run this command in the theme folder:

```bash
git checkout -- backgrounds/intros
```

You can also use your own wallpaper:

```bash
./render-intro.sh --input wallpaper.jpg --out intro.mp4 --focus 0.6,0.5
./play-intro.sh intro.mp4
```

`--focus` sets the point that the video zooms out from. The script needs `ffmpeg`.

## Themes

| Theme | Mode | Fastfetch | Intro |
|---|---|---|---|
| [Azure Automaton](https://github.com/hexawulf/omarchy-azure-automaton) | Light | Yes | Zoom |
| [Frost Echo](https://github.com/hexawulf/omarchy-frost-echo) | Light | Yes | Zoom |
| [Kiri-kage](https://github.com/hexawulf/omarchy-kiri-kage-theme) | Dark | Yes | Mist |
| [Mochen](https://github.com/hexawulf/omarchy-mochen-theme) | Light | Yes | Mist |
| [Mumen](https://github.com/hexawulf/omarchy-mumen-theme) | Light | Yes | Mist |
| [Oppacrypt](https://github.com/hexawulf/omarchy-oppacrypt-theme) | Dark | Yes | Zoom |
| [Redshift Reverie](https://github.com/hexawulf/omarchy-redshift-reverie-theme) | Light | Yes | Zoom |
| [Sekigan](https://github.com/hexawulf/omarchy-sekigan-theme) | Light | Yes | Mist |
| [Sumika](https://github.com/hexawulf/omarchy-sumika-theme) | Light | Yes | Mist |

`render-intro.sh` makes zoom intros only. The mist intros are finished clips.

## License

Created by **Erling Wulf Weinreich (0xWulf)**, `dev@0xwulf.dev`.
Licensed under the [MIT License](LICENSE).
