# Origami — The Book of Aesthetics (prototype 0.1)

A 3D hardcover book you can open on your Omarchy desktop. It is written in Ship-Lang and
rendered with Ship's own Vulkan runtime (`Std.Gpu` + `Std.Window`, through Wayland).

![Flicking through Origami: the cover opens and every page turns](docs/flip.gif)

## Install it as an app

> **Building needs:** Ship nightly, plus the patched copy of Ship's GPU runtime in
> `~/.local/share/origami-xdg/ship` (premultiplied-alpha swapchain, wlr-layer-shell surface,
> input region, handle reuse, hidden system cursor; see "On the desktop, not in a window").
> That patched runtime is Ship's code and **is not included in this repo**. Without it the
> book still builds with stock `ship build`, but it opens as an ordinary opaque window.

```bash
cd ~/Work/Origami
./install.sh
```

This builds the app and installs:
- `origami`, `kami` and the `origami-open` launcher in `~/.local/bin`;
- the icon: the book's own front cover;
- a launcher entry in `~/.local/share/applications/origami.desktop`;
- kami's systemd units in `~/.config/systemd/user`.

Open **Origami** from Omarchy's app launcher (`Super + Space`, then type "origami"). The book has no window, so opening Origami again closes it. You can also press **× Close** on any right-hand page, or `Esc` or `q` once you have clicked the book. Run `./install.sh` again after changing the code.

To uninstall:
```bash
systemctl --user disable --now kami.path
rm ~/.local/bin/{origami,kami,origami-open} ~/.local/share/applications/origami.desktop ~/.local/share/icons/hicolor/512x512/apps/origami.png ~/.config/systemd/user/kami.{path,service}
```

## Run it from the workspace

```bash
cd ~/Work/Origami
./build.sh
./bin/origami
```

| Input | Does |
|---|---|
| **OPEN** on the cover | Swing the cover open on the spine hinge |
| **Next Page →**, `→` `Space` `PgDn` | Next leaf (10-strip paper turn) |
| **← Previous**, `←` `PgUp` | Previous leaf |
| A chapter tab on the fore-edge | Turn straight to that chapter |
| Click red-ink controls | Dispatch an action to kami state; the whole book repaints live |
| Click anywhere else | Nothing: only buttons act |
| **× Close** (right-hand pages and contents) | Quit Origami |
| `Home` / `End` | Cover / colophon |
| `Esc` or `q` | Quit |

`./bin/origami --shot DIR` renders the test poses in `docs/shots/` offscreen, and writes `DIR/audit.txt`. `./bin/origami --flip DIR` renders every frame of the book opening and flicking through each page; `docs/flip.gif` is made from those frames. The audit clicks every control on every spread through the real 3D path (it projects each control's centre to the screen, then ray-casts the click back) and checks that the right thing happens, including the closed cover and every chapter tab. The latest run passed all 151 controls.
That includes a scripted 3D click on "Try" for Aizome on p. 05.

## On the desktop, not in a window

The book is a **Wayland layer surface** (wlr-layer-shell), not a window: it covers the
monitor transparently, above your windows, and only the book's own outline takes the
mouse. Everywhere else, clicks and scrolling go straight to the desktop and apps
underneath. It casts a soft, offset shadow onto whatever is behind it, so it reads as
lifted off the desktop. Keyboard focus only moves to the book after you click it.

- `ORIGAMI_LAYER=bottom ./bin/origami` puts it under your windows (on the wallpaper);
  `overlay` puts it above everything. The default is `top`.
- `ORIGAMI_WINDOW=1 ./bin/origami` opens it as an ordinary frameless window instead
  (the Hyprland rule for `origami` at the end of `~/.config/hypr/hyprland.lua` serves this mode).

To stop Hyprland fading the book in and out (which shows a see-through ghost of the cover over your windows), add this to `~/.config/hypr/hyprland.lua`:

```lua
hl.layer_rule({ match = { namespace = "^origami$" }, no_anim = true, animation = "none" })
```

This needs a **patched copy of Ship's GPU runtime** in `~/.local/share/origami-xdg/ship`
(your normal Ship install is untouched), which `build.sh` builds against. The patch:
premultiplied-alpha swapchain, the layer surface, an input region the book sets every
frame through `Surface.input` (`apps/book/surface_bridge.c`), app_id `origami`, and reuse
of freed GPU handles (stock Ship fails after 1024 creates, which the animated cover hit
within seconds).

## Sticky notes that work, and the book's own cursor

- **Sticky 03 (p. 02)** has draggable ink sliders for outer gap, inner gap and corner
  radius. Dragging previews the change on your live desktop straight away, by talking to
  Hyprland's own IPC socket from Ship (`Hypr` module, `Std.Net.Unix`). Nothing is written to
  `~/.config`; `hyprctl reload` puts your saved values back. Offscreen `--shot` renders
  never touch Hyprland.
- **Cursor:** over the book the system pointer is hidden and the book draws its own
  pen in the 3D scene (its nib is the pointer), so it sits on the paper with everything else.
- **Keyboard:** a click on the book takes the keyboard (exclusive), so `Esc` quits the book
  and never reaches the window behind it. When the pointer leaves the book, keys go back to
  the desktop, so you can type in other windows while the book is open. This lives in the
  patched runtime (`origami_kbd_mode` in `ship_window_linux.h`).
- **No battery, no battery pages.** On a machine with no battery in `/sys/class/power_supply`
  (a desktop), page 9 becomes the lock screen and page 10 motion only; the Battery bar module
  and the "pause on battery" switch are hidden.
- **The Bar.** The preview is a real bar for the chosen profile: workspaces, clock and the
  status modules switched on in sticky 02.

## kami, applying the book's settings (systemd, on save only)

`bin/kami` is a second Ship program in the same codebase (`KamiD.kami`). **It is not a daemon.** It runs only when the book saves changed settings:

1. The book saves `$XDG_RUNTIME_DIR/kami/state.ship` (tmpfs, never `~/.config`), but only when a setting has actually changed, and for a slider only when you let go of it. Turning pages or leaving the book open saves nothing.
2. `kami.path`, a systemd path unit, notices the save and starts `kami.service` once.
3. kami compares the saved settings with `applied.ship`, its record of what it last applied, and sends only the differences to Hyprland. Then it updates the record and exits.

```bash
systemctl --user status kami.path   # the watcher; on with the graphical session
kami status                         # bin/kami status: what was last applied
kami get                            # the saved settings
kami apply                          # apply now, by hand
journalctl --user -u kami           # one entry per save
systemctl --user disable --now kami.path   # stop applying; the book still saves
```

The units are `systemd/kami.path` and `systemd/kami.service`. `install.sh` copies them into `~/.config/systemd/user/`, and the service runs `~/.local/bin/kami`. The service runs sandboxed: the filesystem is read-only except kami's own runtime directory, there are no new privileges, and it is capped at `MemoryMax=32M`.

### kami keeps the app up to date

`install.sh` also turns on `kami-sync.timer`. Three minutes after login, and then every hour, it runs `kami sync`:
1. The first time, kami clones Origami-Reshipped into `~/.local/share/origami-reshipped/src`. This clone is separate from any working copy.
2. Each run fetches `main` from GitHub. If there's a newer commit, kami fast-forwards the clone, runs its `install.sh`, and the new version installs itself.
3. If the build fails, the installed app is left as it was. An open book keeps running the old version until you reopen it.

Commands:
- Check for an update now: `systemctl --user start kami-sync.service`. Read the result with `journalctl --user -u kami-sync.service`.
- Turn automatic updates off: `systemctl --user disable --now kami-sync.timer`.

Building needs `ship` and the patched runtime on this machine (see "Install it as an app").

### Turning kami off

Every right-hand page has a **KAMI** switch in its footer, and the kami card on p. 11 has another. With it off, the book still saves your settings, but kami doesn't touch the desktop: it starts, sees the switch is off, and exits. When you switch it back on, kami applies everything that changed while it was off.

### The display matrix (p. 01)

When the book opens, it asks Hyprland for your displays (`monitors`), so p. 01 shows the real ones, never sample data.
- **The matrix.** Each display is drawn as a paper tile on a grid, to scale, where it sits: its mode divided by its scale, turned on its side for 90° and 270°.
- **Arranging.** Drag a tile to move that display. As in ShaddickDev/Origami's DisplayArranger, it lands touching a side of another display, slides along it, and lines up with its edges when they come close. It never overlaps another display. The layout is then shifted so it starts at 0,0.
- **Mode.** Click a tile to select it, then pick:
  - a resolution (Hyprland's preferred one first), which picks its fastest refresh rate;
  - a refresh rate, one per whole Hz;
  - a scale, from 1× to 3×; only the steps that give whole logical pixels are shown (`Disp.whole`);
  - a rotation of 0°, 90°, 180° or 270°.
- **Keep or revert.** kami applies each change live. The book then asks "Keep these display settings?" and puts the old layout back after 12 s unless you click **Keep**. A revert is applied without asking again.
- **Nothing is saved.** Changes stay in Hyprland's RAM; `monitors.lua` is never written, and `hyprctl reload` restores it.

### What kami actions

| Book setting | Where | What kami does on Hyprland (in RAM) |
|---|---|---|
| Outer gap, inner gap, corner radius | p. 02 sticky, p. 04 | `general.gaps_out`, `general.gaps_in`, `decoration.rounding` |
| Tiling / Scrolling / Floating | p. 02 | `o.workspace_mode` on the focused workspace, the same call Omarchy's layout toggle makes (not saved) |
| Snap (Off vs. the rest) | p. 02 | `general.snap.enabled` |
| Focus follows mouse | p. 02 | `input.follow_mouse` |
| Matte / Frosted / Liquid | p. 04 | blur on or off; active and inactive opacity 1/1, 1/0.92, 0.9/0.82 |
| Reduced motion | p. 10 | `animations.enabled` |
| Worn paper stock | p. 05 | window border colours from the stock's red and faint inks |
| Display matrix: position, resolution, refresh, scale, rotation | p. 01 | `hl.monitor` for each display that changed, the same call Omarchy's scaling command makes (not saved) |

The bar and its modules, the drawers, plugins, spotlight, the flyout, favourites, battery and lock styles are **recorded but not actioned**. Applying them would mean writing Omarchy's shell config. kami only sends what changed since `applied.ship`, so if you change something outside the book, kami won't notice it. `hyprctl reload` restores everything.

Hyprland changes stay in RAM; `hyprctl reload` puts your config values back.

## What is real in this prototype

- **Pure Ship rendering path.** Pages, glyph atlas and scene are built in Ship. Fonts are
  rasterized by `Std.Font` from the system TTFs, and drawn by Ship's Vulkan runtime.
  Shaders are WGSL strings held in Ship (`Shaders.page`, `Shaders.scene`).
- **One shared 3D space.** The spine sits on the z axis at x = 0. The cover is a rigid board
  rotating on the hinge axis. Page blocks have real thickness that moves leaf by leaf.
- **A bound book.** Seen from above, the hinge comes mostly from shading:
  - A soft gutter valley falls on the pages, the endpapers and the page edges, with a faint highlight on each page's shoulder.
  - The pages dip only slightly into the binding (`BinderHinge3D.sag`).
  - The two page blocks meet at the spine, each with a page-edge face toward the gutter.
  - The leather spine is rounded and flattens as the cover opens. It wears the gold bands and the "O · VOL. I" label, so the front board shows only the cover;.
  - The boards overhang the pages by only a thin square, as on a real hardcover.
  - Every sheet shows at the fore-edge: each leaf of a resting stack reaches a little past the one above it (`BinderHinge3D.fan`).
  - **Chapter tabs.** Each chapter has a coloured tab, numbered I–VI, on its own leaf. The tab moves to the left stack once you pass it. Click a tab to turn straight to that chapter (`Book.tab_hit`).
  Clicks and slider drags ray-cast onto the curled surface (`Book.curl_hit`).
- **10-strip paper turn** (`BinderHinge3D.solve_real_paper_turn`). The strips are chained
  from the spine, and the fore-edge leads, so the sheet curls. UVs are locked per strip, so
  the printed text bends with the paper. Front and back are separate textures, picked by
  facing.
- **All 16 page faces stay mounted** as GPU textures. Pages never go blank while turning.
- **Two-ink system** (blue = information, red = action), sticky notes 01–03, four paper
  stocks, light/dark, and the colophon with the single signature.
- **Click picking in 3D.** A camera ray hits the page plane, the hit is mapped to page
  pixels, then to the widget's hit region.
- **kami state.** Every action goes through `Kami.apply`. The state is persisted as Ship
  s-expressions to `$XDG_RUNTIME_DIR/kami/state.ship` (tmpfs; `~/.config` is never touched).
- **Real readouts on p. 11.** The book discovers installed Omarchy plugins from
  `~/.config/omarchy/plugins`, and shows its own measured RSS from `/proc/self/statm`.

## Not done yet (honest gaps)

- **Only Hyprland settings are applied.** The bar, modules and other shell settings are
  recorded on purpose and never applied (see "What kami actions").
- **Memory is far over target.** The book measured **~110 MiB RSS** in the window. That is
  the Vulkan driver plus 16 page textures. kami itself takes about 3 MiB and runs only for a moment after each save.
- **Idle CPU is about 12–19%.** The scene redraws every vsync frame, and the cover redraws
  its rotating prism each frame.
- **Layer-shell lives in a patched runtime**, not upstream Ship; a Ship nightly update won't carry it.
- **Some controls are only shown.** The AI prompter, hotkey deck and spotlight are drawn,
  but they don't do anything yet.
- **The colophon credits follow the master plan** (`teej_tv`, Omarchy, @ShaddickDev). The
  Gemini guide says `teej_dv` / `dhh` / `LukeTBG`, so confirm which is right.

## Code map (`apps/book`, a Ship CAD codebase; edit with `ship edit`, not a text editor)

| Module | Role |
|---|---|
| `Origami` | entry: fonts, plugin discovery, window or `--shot` |
| `Book` | GPU resources, frame loop, turn animation, ray picking |
| `BinderHinge3D` | boards, curled page blocks, spine, headbands, ribbon, cover hinge, 10-strip solver |
| `Disp` | display matrix: parse `hyprctl monitors`, layout spec, whole-pixel scales, snapping, `hl.monitor` |
| `Geo` | vectors, camera, mesh emission |
| `Pages` | content of the cover, endpapers, contents, pp. 01–12 |
| `Ui` | ink widgets: pills, toggles, steppers, sticky notes, swatches |
| `Paint` / `Ink` | 2D page painter and the glyph atlas |
| `Theme` | the four paper stocks |
| `Kami` | state, actions (`apply`) and encoding |
| `Sys` | env, files, RSS, state persistence |
| `Shaders` | WGSL for the page painter and the 3D scene |
