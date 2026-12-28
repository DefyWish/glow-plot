# GlowPlot · 辉光绘图工作站

**A scientific plotting and molecular playback workstation for macOS.**

[Download for Apple Silicon](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-0.5.0-arm64.zip) · [Watch the 32-second walkthrough](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-0.5.0-Demo.mp4) · [Orbit example files](https://github.com/DefyWish/glow-plot/releases/download/v0.5.0/GlowPlot-Orbit-0.5.0.zip) · [中文手册](README.zh-CN.md)

![Three synthetic trajectories on the green phosphor display](docs/comparison.jpg)

Open a structure, compare up to three trajectories and plot the measurements without leaving the console. The main screen renders your data. The round scope follows the selected measurement. Turn the knobs or flip the switches with your mouse or trackpad. Press ⌘L to switch the panel labels between Chinese and English.

## First run

On an Apple Silicon Mac with macOS 14 or later, unzip the release and move GlowPlot.app to Applications. The binary is ad hoc signed and has no Apple notarization ticket. If macOS blocks it, see [Apple’s guide](https://support.apple.com/102445) or build from source below.

Press **⌘P**, or type `reel green` and press Return. Orbit plays three variations of a six-chain helix array with the **Relay-03** soundtrack. The coordinates are synthetic animations generated from geometric functions. The same file readers handle Orbit and imported data.

## Molecular playback

Drop files onto the main screen, use **⌘O** to select them together, or type commands into the built-in prompt. Quote paths containing spaces. To follow the walkthrough, start from the initial directory and enter each command separately.

```text
cd Orbit
open Coil.pdb
md Coil.pdb A.xtc B.dcd C.xtc
frame 201
metrics Run.csv
open Run.csv
plot line A C
export console Plot.png
```

The plot shows the first run’s contact count against frame number. The exported CSV and PNG are in `~/GlowPlot/Orbit`. Use `pwd` to check the current directory. **Esc** leaves playback and returns to your worksheet.

![A single DCD run, with chain callouts and a synchronized scope](docs/solo.jpg)

| Files | Display |
| --- | --- |
| PDB or ENT | One structure, or multiple models with the same atom order |
| PDB plus XTC or DCD | Backbone traces with chain labels, contact counts and radius of gyration |
| XTC or DCD alone | Unconnected coordinates and equal-weight radius of gyration |
| Two or three trajectories | Synchronized views sharing the same scales and frame controls |

Use one matching PDB for all runs. The atom count and order must match, including any solvent in the trajectory. Only the count can be checked automatically. Runs must have equal frame counts. Frames synchronize **by index**. Choose comparable sampling intervals. XTC time appears in the CSV in ps. DCD time is left unspecified.

| Control | Action |
| --- | --- |
| Space or Return | Pause, resume or replay |
| ← → / ↑ ↓ | Step 1 / 10 displayed frames |
| Home / End | Jump to the first / last frame |
| 1, 2, 3 / 0 | Inspect one run / compare all |
| Drag, [ or ] | Turn the structure |
| `spin off`, `spin on` | Stop or resume automatic camera rotation |
| `frame 201` | Seek using a one-based source frame number |
| Ctrl+G / ⌘8 | Change phosphor / glass |
| ⌘9 / ⌘G | Export PNG / toggle grid |
| ⌘S or `metrics run.csv` | Save per-frame measurements during playback |
| Esc | Cancel a pending import or leave playback |

From macOS Terminal, the installed app also accepts paths directly.

```sh
open -na /Applications/GlowPlot.app --args --reel green
open -na /Applications/GlowPlot.app --args --md "$HOME/GlowPlot/Orbit/Coil.pdb" "$HOME/GlowPlot/Orbit/A.xtc"
```

### How to read the measurements

GlowPlot selects one Cα per protein residue and P sites for common nucleic acids. If no anchors are found, the display falls back to a point cloud. Callouts show PDB chain identifiers for up to eight chains. The camera centers each frame. Rotation and the smooth strokes between sites affect only the display.

**Contacts** counts unordered pairs of displayed backbone sites within 0.8 nm. Pairs up to three positions apart on the same chain are omitted. **Rg** is the root mean square distance of those sites to their centroid, in nm, with equal weights. In point-cloud mode, Rg uses every atom. Distances use the supplied coordinates. For periodic simulations, make the molecules whole and assemble the complex before import.

For long binary trajectories, the reader keeps up to 3,000 evenly spaced frames and four million displayed positions per run. It preserves the endpoints and source frame numbers. Seeking selects the nearest retained frame. Each frame can display up to 200,000 sites. Standard XTC and 32-bit coordinate DCD records in either byte order are supported. The latter are interpreted in ångströms.

## Scientific plotting

![Violin plots on the amber console](docs/plots.jpg)

Import CSV or TSV, press **Ctrl+F** and use the arrow keys to browse 20 chart types. Try `open Groups.csv` followed by `plot violin`. For a calibration curve use `open BCA_standard.csv`, `plot scatter A B` and `fit linear`. Save with `save study.glow` or export with `export raw result.png`. The project file stores the worksheet and chart settings. Trajectories stay in their original files.

## Build and test

The app uses Swift, AppKit, Metal and Accelerate. The XTC decoder is included. No Python interpreter or package manager is needed to run GlowPlot.

Install the Xcode Command Line Tools, then run these commands in a macOS session with a display and Metal.

```sh
./build.sh -O -whole-module-optimization
build.noindex/GlowPlot.app/Contents/MacOS/GlowPlot --verify
```

The verification suite uses an isolated directory. It checks data import, fitting, statistics, plotting, controls, trajectory measurements and export. [Tools/make_demo.py](Tools/make_demo.py) uses NumPy and MDTraj only to regenerate the examples.

To render the walkthrough locally, run the following from the source directory. The first command creates silent video with the interactive renderer. The second adds the bundled soundtrack and requires FFmpeg.

```sh
build.noindex/GlowPlot.app/Contents/MacOS/GlowPlot --record-demo Orbit.mp4
ffmpeg -i Orbit.mp4 -i Resources/Relay-03.wav -map 0:v -map 1:a -c:v copy -c:a aac -b:a 224k -movflags +faststart GlowPlot-Demo.mp4
```

## License

GlowPlot 0.5.0 is source available under [MIT + NO CLAUDE 1.0](LICENSE) (`LicenseRef-MITNC-1.0`). Section 2 excludes Anthropic and the other parties defined there. Fonts and xdrfile retain their own licenses. See [NOTICE](NOTICE).
