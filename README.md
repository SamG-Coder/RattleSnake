# RattleSnake

RattleSnake is a modular desktop game engine written in Rattle. It targets
Windows x64 and experimentally Linux x86-64. Applications supply their own
entry point, simulation, content and UI layout. The default build runs a
renderer and runtime test. No game is required.

![Aurora rendered with Rattle vertex, fragment and compute programs](screenshots/aurora.png)

[Run the demos](https://github.com/SamG-Coder/RattleSnake-Demos#run-on-windows) · [Write a GPU program](GPU.md) · [Compiler and shader syntax](https://github.com/SamG-Coder/rattle/tree/9ee7c0d42bce1a43aaa8b4c6f6785e23fe3b22b5/rattle/compiler/backend/spirv)

Aurora uses the generic graphics interface to select a backend with shader
and compute support. The three screenshots in this guide are Vulkan captures
from an NVIDIA GeForce RTX 5080. Game and demo code lives in a separate repository.

| Prism | Spire |
| --- | --- |
| ![Prism breaking blocks with collision particles](screenshots/prism.png) | ![Spire showing stacked platforms and a moving slab](screenshots/spire.png) |
| Swept collision, particles and UI | Parented transforms, lighting and camera movement |

See [GPU programming](GPU.md) for writing Rattle shaders and compute kernels
and selecting a backend. The full build requires the Vulkan loader. The
Windows build uses the Vulkan SDK libraries through VULKAN_SDK. Keep
the SDK Bin folder on PATH for spirv-cross-c-shared.dll. Windows x64
supports DirectX 12 through the same [graphics interface](GPU.md).

## Build on Windows

Install Git, Windows LLVM-MinGW with clang.exe on PATH, and WSL with Ubuntu-24.04, Git,
Bash, Python 3, Cargo and Rust. Install the Windows Vulkan SDK. Use a plain clone. Some upstream compiler
filenames are reserved on Windows. Setup checks out the Windows and SPIR-V backends.
The compiler builds AnTT in the Linux filesystem on first use.

```powershell
git clone https://github.com/SamG-Coder/RattleSnake.git RattleSnake-Engine
Set-Location RattleSnake-Engine
./setup.ps1
./verify.ps1
Push-Location out
$run = Start-Process -FilePath ./RattleSnake.exe -ArgumentList '--vulkan','--gpu','--info','--capture' -Wait -PassThru
if ($run.ExitCode) { throw "Renderer test failed with exit code $($run.ExitCode)" }
Get-Content renderer.txt
Pop-Location
```

The default test exits after 480 frames. Run it from the output directory
to keep renderer.txt, renderer.bmp and timings.bin there. Use --bench for
timings or --window-test for a hidden window, event pump and presentation
test. Exit zero indicates success. Exit 23 indicates renderer selection or
initialization failed.

Select `--dx12 --gpu` or `--vulkan --gpu` for hardware rendering. Run
each once with `--window-test` to exercise native presentation and resize.
Use `--capture` separately for an explicit readback.

## Try a shader on Windows

From the engine root after setup, clone the demos alongside the engine
and build Aurora. Keep the demo root as the working directory so it can
read its Rattle shader files.

```powershell
git clone https://github.com/SamG-Coder/RattleSnake-Demos.git ../RattleSnake-Demos
$modules = @(Get-Content engine/sources.txt)
./build.ps1 -Source ($modules + '../RattleSnake-Demos/Aurora.rt') -Name Aurora
Push-Location ../RattleSnake-Demos
Start-Process -FilePath ../RattleSnake-Engine/out/Aurora.exe -ArgumentList '--dx12','--gpu' -WorkingDirectory (Get-Location).Path -Wait
Pop-Location
```

Press Escape to exit. [Edit the fragment shader](https://github.com/SamG-Coder/RattleSnake-Demos#edit-a-shader)
and relaunch the executable to see your change. For an automated capture,
add `-ArgumentList '--test'` to Start-Process.

## Build on Linux x86-64 (experimental)

The pinned compiler uses the same fixed-width scalar definitions on both
hosts, but emits a Windows LLP64 assertion. The commands below check the
Linux LP64 target and use the six scalar declaration lines and the generated
Rattle modules, excluding only that platform assertion. They depend on this
exact compiler revision. Recheck the prelude when upgrading. This is a
portability experiment, not an upstream Linux compiler target.

Use Bash with Git, GCC, Rust, Python 3, libGL, Xlib, libvulkan.so.1 and an X11 display
for OpenGL. In a fresh Linux checkout initialize the compiler with
`git submodule update --init compiler`. WSL can use the existing Windows
sparse checkout after setup. From the engine root run

```bash
set -euo pipefail
test "$(uname -m)" = x86_64
test "$(getconf LONG_BIT)" = 64
mkdir -p out
mapfile -t units < <(tr -d '\r' < engine/sources.txt | sed '/graphics\/dx12\//d; s@platform/windows/@platform/linux/@')
bash compiler/rattle/compiler/backend/windows/build.sh "${units[@]}" tests/renderer.rt
sed -n '7p' out/windows.i | grep -q 'Win64 required'
{ head -n6 out/windows.i; tail -n+8 out/windows.i; } |
  gcc -x c -std=gnu17 -O3 -fvisibility=hidden -fwrapv -fno-strict-aliasing -fno-builtin -Werror=implicit-function-declaration - -o out/renderer-linux -lGL -lX11 -lm -l:libvulkan.so.1
./out/renderer-linux --vulkan --info
./out/renderer-linux --vulkan --window-test
./out/renderer-linux --software
./out/renderer-linux --gl --info
./out/renderer-linux --gl --window-test
```

The existing compiler lowers Rattle to an intermediate representation
compiled by Clang or GCC. All authored engine, UI, platform, and test
implementation is Rattle. Rattle shader files compile directly to SPIR-V.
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
| Drawing | geometry.rt, draw.rt and raster.rt handle camera math, indexed geometry, textured triangles, clipping and the CPU renderer. gpu.rt selects the backend. The vulkan and dx12 directories implement graphics, compute and native swapchains. gl*.rt batch geometry, apply depth and blending state, filter textures and resolve four subpixel samples. |
| UI | canvas.rt, type.rt and ui.rt implement rectangles, radial glow, bitmap text, bounded labels, panels, meters and hit testing. capture.rt writes top-down BMPs. |

Use application or application_with with caller-owned Device storage, next_frame, display_frame
and close_application. Keep the device address stable. Advance simulation
once per step at 1/120 s. For quality rendering, loop over sample_count,
call begin_sample, begin_frame, draw the scene and call end_sample. Draw
the HUD once after resolving. The OpenGL application path accepts --aa for four
rotated samples. It redraws the scene four times and uses GPU copies, with
no CPU readback for normal presentation.

Without shader requirements, the default prefers OpenGL and falls back to software if context creation
fails. --software forces the scanline renderer. --gl requires OpenGL and
allows Mesa software drivers. --gpu rejects known software renderer names.
Use --info with the renderer test to record the actual driver. A name check
alone cannot prove hardware acceleration on every driver.

## GPU resources

Vulkan and DirectX 12 support two frames in flight and persistent indexed
meshes. Use [upload_mesh, draw_mesh and release_mesh](GPU.md#persistent-indexed-meshes)
to reuse geometry across frames. The existing immediate drawing API remains
available on every backend. See [frame synchronization](GPU.md#frames-in-flight)
for operations that wait for pending work.

## Limits and ownership

- One current context per application. Vulkan letterboxes resized windows. DXGI stretches the logical image.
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
