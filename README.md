# Omarchy theme extras

Optional helper scripts for the 0xWulf [Omarchy](https://omarchy.org/) themes. The themes work without them.

The scripts live here so that the theme repositories contain only theme files.

| Script | Use |
|---|---|
| `loop.sh` | Turns animated wallpapers [off or on](#turn-animated-wallpapers-on-or-off) |
| `ghostty-theme.sh` | Adds the [Ghostty](https://ghostty.org/) theme of a theme and switches it with the theme |
| `fastfetch-theme.sh` | Adds the pixel-art [Fastfetch](https://github.com/fastfetch-cli/fastfetch) layout of a theme and switches it with the theme |
| `render-intro.sh` | Renders a zoom intro in another size, such as 4K, or from your own wallpaper |
| `play-intro.sh` | Plays an intro video once, to test a new render |
| `animate-loop.py` | Turns a wallpaper into an animated loop with Google Veo 3.1. Drafts cost money |

## Turn animated wallpapers on or off

Copy one of these commands into a terminal. You do not need to download anything first.

**Off** (show the still wallpaper):

```bash
curl -fsSL https://raw.githubusercontent.com/hexawulf/omarchy-theme-extras/main/loop.sh | bash -s off
```

**On** (play the animated wallpaper again):

```bash
curl -fsSL https://raw.githubusercontent.com/hexawulf/omarchy-theme-extras/main/loop.sh | bash -s on
```

The switch works for every Omarchy theme with an animated wallpaper. It stays set after a restart, a theme change, or a theme update. The intro still plays once.

**Power use:** The animated wallpaper plays all the time, like the ones in the stock Omarchy themes. It stops behind a fullscreen window. On a desktop with a GeForce RTX 2080 Ti, the graphics card used about 90 W with the animation and about 50 W with the still wallpaper. Other graphics cards can differ. The [Omarchy manual](https://github.com/omacom/omarchy/blob/HEAD/manual/40-backgrounds.md) says that laptops on battery show the still wallpaper.

To see the current setting, use `bash -s status`. If you have a clone of this repository, run `./loop.sh off`, `./loop.sh on`, or `./loop.sh status`.

The script does not change your themes. It renames the `loops` folder in the copy that Omarchy makes of the active theme, and adds a hook that does the same after each theme change. After a theme change, the animation can play for a moment before it stops.

## Get the scripts

```bash
git clone https://github.com/hexawulf/omarchy-theme-extras.git
cd omarchy-theme-extras
```

Every script has `--help`. The scripts that change something also have `--dry-run`, which prints the actions and changes nothing.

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

### Compact layouts for small screens

Every theme also has a compact layout. It needs 61 columns and 18 rows, so it fits half of a 1366x768 laptop screen. The full layout needs 86 columns and 27 rows.

```bash
./fastfetch-theme.sh install mumen --compact
```

To go back to the full layout, run the same command without `--compact`.

To remove a layout:

```bash
./fastfetch-theme.sh uninstall mumen
```

Kiri-kage is a dark theme with an optional light Ghostty theme. Add `--light` if you use that one. You can use it together with `--compact`.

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

## Animated wallpapers

`animate-loop.py` makes a loop in which the subject of your wallpaper really moves. Veo 3.1 gets the wallpaper as the first and the last frame, so the clip ends where it starts.

You need [uv](https://docs.astral.sh/uv/), `ffmpeg`, a GPU with Vulkan, and a Google Cloud project with billing. The API key must have access to the Agent Platform (Vertex AI) API.

**Every draft costs money.** An 8 second draft with the default settings costs about $0.64. The script shows the estimate and asks before it sends anything. It sends your wallpaper to Google.

```bash
export GEMINI_API_KEY='...' GOOGLE_CLOUD_PROJECT='...'
./animate-loop.py draft wallpaper.jpg --out draft1.mp4 --prompt-file prompt.txt --dry-run
./animate-loop.py draft wallpaper.jpg --out draft1.mp4 --prompt-file prompt.txt
mpv --loop draft1.mp4
```

When you like a draft, make the final video. This step is free and runs on your computer:

```bash
./animate-loop.py finish wallpaper.jpg draft1.mp4 --out loops/wallpaper.mp4
```

It enlarges the clip to 2560x1440 with [Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN), which it downloads once. Then it restores the original texture where nothing moves, and fades the end into the wallpaper. At the end it measures the result. Run `animate-loop.py check` to measure a loop again.

You can join drafts, because each one starts and ends on the wallpaper. For a 4K loop, make the drafts with `--resolution 1080p`:

```bash
./animate-loop.py finish wallpaper.jpg draft1.mp4 draft2.mp4 --out loops/wallpaper.mp4 --res 3840x2160 --crf 28
```

A subject can also leave the picture and come back. Make the first draft with `--open-end`. Save its last frame as a picture, and use that picture as the start of the second draft. End the second draft with `--last-frame wallpaper.jpg`.

If a draft stops before the clip is ready, run `./animate-loop.py fetch draft1.mp4`. This does not cost more.

Omarchy plays a loop from `backgrounds/loops/`. The video must have the same name as the wallpaper.

## Themes

| Theme | Mode | Fastfetch | Intro | Loop |
|---|---|---|---|---|
| [Azure Automaton](https://github.com/hexawulf/omarchy-azure-automaton) | Light | Yes | Zoom | No |
| [Azure Desert](https://github.com/hexawulf/omarchy-azure-desert-theme) | Dark | Yes | Dust gust | Yes |
| [Cinnabar Court](https://github.com/hexawulf/omarchy-cinnabar-court-theme) | Dark | Yes | Zoom | Yes |
| [Duskberth](https://github.com/hexawulf/omarchy-duskberth-theme) | Dark | Yes | Walk-in | Yes |
| [Forgotten Bride](https://github.com/hexawulf/omarchy-forgotten-bride-theme) | Dark | Yes | Zoom | Yes |
| [Frost Echo](https://github.com/hexawulf/omarchy-frost-echo) | Light | Yes | Snow zoom | Yes |
| [Halflight](https://github.com/hexawulf/omarchy-halflight-theme) | Light | Yes | Light gift | Yes |
| [Hearthstride](https://github.com/hexawulf/omarchy-hearthstride-theme) | Light | Yes | Walk-in | Yes |
| [Heron Pointer](https://github.com/hexawulf/omarchy-heron-pointer-theme) | Light | Yes | 4K watercolor | 4K |
| [Jade Encore](https://github.com/hexawulf/omarchy-jade-encore-theme) | Dark | Yes | Lights-up | Yes |
| [Kiri-kage](https://github.com/hexawulf/omarchy-kiri-kage-theme) | Dark | Yes | 4K walk | 4K |
| [Lotus Standby](https://github.com/hexawulf/omarchy-lotus-standby-theme) | Dark | Yes | 4K lantern | 4K |
| [Mercury Sentry](https://github.com/hexawulf/omarchy-mercury-sentry-theme) | Dark | Yes | Zoom | Yes |
| [Mochen](https://github.com/hexawulf/omarchy-mochen-theme) | Light | Yes | Mist | Yes |
| [Mumen](https://github.com/hexawulf/omarchy-mumen-theme) | Light | Yes | Mist | No |
| [Night Broth](https://github.com/hexawulf/omarchy-night-broth-theme) | Dark | Yes | 4K lamp | 4K |
| [Oppacrypt](https://github.com/hexawulf/omarchy-oppacrypt-theme) | Dark | Yes | Zoom | 4K |
| [Oxide Siren](https://github.com/hexawulf/omarchy-oxide-siren-theme) | Dark | Yes | 4K | 4K |
| [Redshift Reverie](https://github.com/hexawulf/omarchy-redshift-reverie-theme) | Light | Yes | Zoom | Yes |
| [Sekigan](https://github.com/hexawulf/omarchy-sekigan-theme) | Light | Yes | 4K walk | 4K |
| [Solitary Vigil](https://github.com/hexawulf/omarchy-solitary-vigil-theme) | Dark | Yes | 4K walk | 4K |
| [Starkeep](https://github.com/hexawulf/omarchy-starkeep-theme) | Light | Yes | Star collecting | Yes |
| [Sumika](https://github.com/hexawulf/omarchy-sumika-theme) | Light | Yes | 4K walk | 4K |
| [Umber Ebb](https://github.com/hexawulf/omarchy-umber-ebb-theme) | Dark | Yes | 4K wake-up | 4K |

`render-intro.sh` makes zoom intros only. The mist intros are finished clips.

## License

Created by **Erling Wulf Weinreich (0xWulf)**, `dev@0xwulf.dev`.
Licensed under the [MIT License](LICENSE).
