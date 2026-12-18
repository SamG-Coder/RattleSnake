# RattleSnake

RattleSnake is a modular desktop game engine written in Rattle. It targets
Windows x64 and experimentally Linux x86-64. Applications supply their own
entry point, simulation, content and UI layout. The default build runs a
renderer and runtime test. No game is required.

## Build on Windows

Install Git, Windows Clang with MinGW-w64, and WSL with Ubuntu-24.04, Git,
Bash, Python 3, Cargo and Rust. Use a plain clone. Some upstream compiler
filenames are reserved on Windows. Setup checks out only the pinned backend.
The compiler builds AnTT in the Linux filesystem on first use.

```powershell
./setup.ps1
./verify.ps1
./out/RattleSnake.exe --gpu --info --capture
```

The default test exits after 480 frames. Run it from the output directory
to keep renderer.txt, renderer.bmp and timings.bin there. Use --bench for
timings or --window-test for a hidden window, event pump and presentation
test. Exit zero indicates success. Exit 23 indicates renderer selection or
initialization failed.

## Build on Linux x86-64 (experimental)

The pinned compiler uses the same fixed-width scalar definitions on both
hosts, but emits a Windows LLP64 assertion. The commands below check the
Linux LP64 target and use the six scalar declaration lines and the generated
Rattle modules, excluding only that platform assertion. They depend on this
exact compiler revision. Recheck the prelude when upgrading. This is a
portability experiment, not an upstream Linux compiler target.

Use Bash with Git, GCC, Rust, Python 3, libGL, Xlib and an X11 display
for OpenGL. In a fresh Linux checkout initialize the compiler with
`git submodule update --init compiler`. WSL can use the existing Windows
sparse checkout after setup. From the engine root run

```bash
set -euo pipefail
test "$(uname -m)" = x86_64
test "$(getconf LONG_BIT)" = 64
mkdir -p out
mapfile -t units < <(tr -d '\r' < engine/sources.txt | sed 's@platform/windows/@platform/linux/@')
bash compiler/rattle/compiler/backend/windows/build.sh "${units[@]}" tests/renderer.rt
sed -n '7p' out/windows.i | grep -q 'Win64 required'
{ head -n6 out/windows.i; tail -n+8 out/windows.i; } |
  gcc -x c -std=gnu17 -O3 -fvisibility=hidden -fwrapv -fno-strict-aliasing -fno-builtin -Werror=implicit-function-declaration - -o out/renderer-linux -lGL -lX11 -lm
./out/renderer-linux --software
./out/renderer-linux --gl --info
./out/renderer-linux --gl --window-test
```

The existing compiler lowers Rattle to an intermediate representation
compiled by Clang or GCC. All authored engine, UI, platform, and test
implementation is Rattle. There is no custom C host or shader source.
The experimental backend accepts a subset of Rattle. It does not verify
application proofs or enforce raw pointer lifetimes.

## Using the engine

[engine/sources.txt](engine/sources.txt) lists modules in declaration order.
Choose the target platform directory as above and append one Rattle file
with a main function. Keep application logic in a separate project.
[tests/renderer.rt](tests/renderer.rt) demonstrates offscreen rendering.

| Area | Modules and responsibilities |
| --- | --- |
| Platform | Each target supplies system.rt for input, allocation, clocks and files, context.rt for GL context lifetime and display.rt for presentation. Windows uses Win32/WGL. Linux uses X11/GLX. |
| Runtime | app.rt owns the window loop, clock.rt limits catch-up at 120 Hz, collision.rt sweeps boxes and resolves normal velocity, particles.rt owns a bounded particle pool. |
| Scene | world.rt owns generation-checked entity slots and parent transforms. lighting.rt composes transforms, culls boxes and shades faces with a sun, point light, specular term and distance fog. |
| Drawing | geometry.rt, draw.rt and raster.rt handle camera math, indexed geometry, textured triangles, clipping and the CPU renderer. gpu.rt selects the backend. gl*.rt batch geometry, apply depth and blending state, filter textures and resolve four subpixel samples. |
| UI | canvas.rt, type.rt and ui.rt implement rectangles, radial glow, bitmap text, bounded labels, panels, meters and hit testing. capture.rt writes top-down BMPs. |

Use application with caller-owned Device storage, next_frame, display_frame
and close_application. Keep the device address stable. Advance simulation
once per step at 1/120 s. For quality rendering, loop over sample_count,
call begin_sample, begin_frame, draw the scene and call end_sample. Draw
the HUD once after resolving. The application API accepts --aa for four
rotated samples. It redraws the scene four times and uses GPU copies, with
no CPU readback for normal presentation.

The default prefers OpenGL and falls back to software if context creation
fails. --software forces the scanline renderer. --gl requires OpenGL and
allows Mesa software drivers. --gpu rejects known software renderer names.
Use --info with the renderer test to record the actual driver. A name check
alone cannot prove hardware acceleration on every driver.

## Limits and ownership

- One current context per application. Viewports preserve aspect ratio.
  Capture is tested on fixed-size offscreen targets.
- The OpenGL backend uses the desktop compatibility profile. Lighting is
  evaluated per face in Rattle. The GPU transforms, clips, samples, blends
  and rasterizes. The backend caches one texture at a time. Keep source
  pixels stable until the frame ends.
- World slots are bounded. Spawn parents before children and check the
  returned handle. Removing a parent removes its descendants. The current
  world renderer draws boxes. Other meshes use the indexed drawing API.
- Sweeps accept relative displacement and axis-aligned half extents.
  Starting overlaps return a zero normal and need caller depenetration.
- Release owned surfaces, worlds and particle pools once. Copies are
  borrowed views. Do not retain a view after releasing its owner.
- Windows and Linux adapters are distinct native implementations. Other
  platforms require a new adapter and compiler target validation.

## License

[Apache License 2.0](LICENSE). The compiler submodule retains its own license
and notices.
