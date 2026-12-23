# Nalanda in Blood

Nalanda written again, entirely in [Blood](https://blood-lang.org/) 0.0.19: the library, formats, conversion, Kobo
support, HTTP and OPDS server, and a desktop app on Blood's `ui` package. It calls no Rust. It is here for comparison;
the packages we release still contain the Rune app in `crates/`.

Both versions open the same calibre libraries and share `~/.config/nalanda/settings.json`. Don't edit one library from
both at once.

| Package | What it holds |
| --- | --- |
| `nalanda` | Library, metadata, reader content, EPUB writing, conversion, Kobo, settings |
| `server` | JSON API and OPDS feed, the same routes and wire types as `nalanda-server` |
| `desktop` | The desktop app |
| `vendor` | Blood's `bsqlite`, patched, and `ui`, unchanged. Each `VENDORED.md` says why |

## Build and run

You need Blood 0.0.19. The desktop app also needs Clang 19 or newer, a Vulkan driver, `wgpu-native` v29 in `/usr/local`,
and the development packages for Wayland, XCB, xkbcommon, FreeType, HarfBuzz and Fontconfig. It has been built and run on
Debian 13 (x86_64, Wayland) and on macOS 27 (Apple silicon), where it needs Xcode instead of those packages.

```sh
cd blood
blood test nalanda && blood test server && blood test desktop
blood build nalanda_desktop.main -o /tmp/nalanda-blood && /tmp/nalanda-blood [FILES...]
blood build nalanda_server.main -o /tmp/nalanda-server-blood && /tmp/nalanda-server-blood --library ~/Nalanda\ Library
```

`NALANDA_LIBRARY` picks the library for one run, and `NALANDA_BIND` the address of the app's content server.

## Blood launches faster and uses less memory; scrolling is a tie

| Median of 7 paired runs | Rune | Blood |
| --- | --- | --- |
| Launch to first frame mapped | 309 ms | **217 ms** (−30%) |
| Memory (RSS), 4 s after launch | 282 MB | **226 MB** (−20%) |
| Memory (RSS) after the scroll | 365 MB | **296 MB** (−19%) |
| CPU over 10 s idle | **0 ms** | 10 ms |
| CPU while scrolling the same distance (5.5 s window) | 28.6 s | 29.7 s |
| Release binary | 54 MB | 10.6 MB, plus the 9.3 MB `libwgpu_native.so` |

**These numbers come from software rendering.** The machine was an 8-core cloud VM (Xeon, 2.6 GHz) with no GPU, so they
can't be compared with the GTX 1070 Ti results in [`crates/nalanda-desktop`](../crates/nalanda-desktop/README.md), and a
GPU may change the order.

- Scrolling kept about five cores busy drawing in both apps, so its CPU time mostly measures the software renderer. In two
  separate runs that counted frames, Rune drew 91 and 107 and Blood 96 and 120, at 245 to 290 ms of CPU per frame.
- Blood launched faster in every pair of runs (200–249 ms against 235–388 ms) and used less memory in every pair.
- CPU time is counted in steps of 10 ms, so the idle figures are one step apart.

Both apps showed the same 2,000-book library in the light theme at 1280×820 points, scale 2, and stopped on the same
rows. To reproduce, set up the library and the headless sway as `crates/nalanda-desktop/README.md` describes, then:

```sh
NALANDA_LIBRARY=/path/to/lib2000 python3 crates/nalanda-desktop/bench/bench.py 7 \
  "rune=277=exec target/release/nalanda" "blood=312=exec /tmp/nalanda-blood"
```

## On a Mac, Blood uses about 30% less memory; launch is a tie

| Median of 7 paired runs (range) | Rune | Blood |
| --- | --- | --- |
| Launch to first painted frame | 182 ms (163–195) | 179 ms (164–185) |
| Launch to covers on screen | 213 ms (180–232) | 213 ms (197–218) |
| Memory footprint, 4 s after launch | 148 MB (142–161) | **103 MB** (89–104, −31%) |
| Memory footprint after the scroll | 261 MB (257–265) | **177 MB** (176–178, −32%) |
| CPU over 10 s idle | **3.7 ms** (3.5–3.9) | 5.6 ms (5.4–6.0) |
| CPU while scrolling the same distance (5.5 s window) | 3.51 s (3.46–3.55) | **3.36 s** (3.17–3.39, −4%) |
| Release binary | 39.3 MB | 8.9 MB |

The machine was a virtual Mac (Apple M6, 6 cores, 14 GB, macOS 27.3.1) drawing with Metal on its virtual GPU, so real
hardware may differ. Both apps showed the same 2,000-book library in a 1280×800-point screen at scale 2 and scrolled
12,000 points in 4 s.

- Launch is timed from captured screen frames, because macOS can show a window before the app has drawn in it.
- Footprint is what Activity Monitor calls Memory. By resident size, the figure the Linux table uses, Rune took 169 MB
  after launch and 261 MB after the scroll, and Blood 117 and 191 MB.
- CPU covers the app's own process, not the GPU or the window server.
- A warm-up run of each app is discarded, so this is not a first launch after a restart.

To reproduce, set both apps to the light theme, allow the terminal to record the screen and control the computer, then:

```sh
swiftc -O crates/nalanda-desktop/bench/macbench.swift -o /tmp/macbench
NALANDA_LIBRARY=/path/to/lib2000 /tmp/macbench 7 /tmp rune=target/release/nalanda blood=/tmp/nalanda-blood
```

## What differs from the Rune app

- You type the path of a book, folder or library. Blood's `ui` has no file dialogs, and dropped files aren't accepted.
- The "Auto" theme is always light, because `ui` can't ask the desktop for its preference on Linux.
- Quotes in the reader aren't italic, and line spacing can't be set.
- The description is edited on one line, where `↵` stands for a line break.
- Wrapped titles on blank covers are left-aligned.
- The reader builds the whole chapter instead of the visible part. A chapter of 6,000 paragraphs still scrolled.
- On macOS, the toolbar keeps room for the window buttons in full screen too, and Kobo devices aren't found.
- The mouse wheel does nothing until the pointer has moved over the window once.
