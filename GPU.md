# RattleSnake graphics and compute

The public entry points live in [interface.rt](engine/graphics/interface.rt)
and [gpu.rt](engine/graphics/gpu.rt). Applications can select requirements
instead of choosing a vendor, window system or driver. Each application owns
one device and one primary render target. All renderers consume the same
drawing calls. The engine is single-threaded.

| Backend | Selection | Rendering | Custom shaders | Compute | Presentation |
| --- | --- | --- | --- | --- | --- |
| Software | --software | Scanline | No | No | Native pixel blit |
| OpenGL | --gl | Compatibility profile | No | No | Buffer swap |
| Vulkan | --vulkan | Vulkan 1.0 | Vertex and fragment | u32 and f32 | Win32 or Xlib FIFO swapchain |
| DirectX 12 | --dx12 | Windows x64 | Vertex and fragment | u32 and f32 | DXGI flip discard |
| Metal | --metal | Unavailable | No | No | Unavailable |

Metal is reserved. Explicitly requesting Metal or requesting DirectX 12
on Linux fails without switching to another API. The standard application
prefers OpenGL and allows CPU fallback. Shader applications can use
`application_with` and `Requirements` to ask for features. Explicit choices
must satisfy those requirements. Use `capabilities(backend_of(screen))` to
inspect the active device. The capability table describes implementations.
Actual driver availability is determined when opening the device. Add --gpu
to reject known software devices. For development on Mesa, --vulkan alone
permits lavapipe. Conflicting API flags fail.

## Start a programmable application

```rattle
let mut device = new_device();
let needs = Requirements { shaders: true, compute: true };
let mut app = application_with(b"Aurora\0".as_ptr(), &mut device, 960, 540, needs);
if app.screen.w == 0 { return 23; }
```

See [Aurora.rt](https://github.com/SamG-Coder/RattleSnake-Demos/blob/main/Aurora.rt)
for the complete lifetime from opening a window to releasing the application.

## Write a kernel

```rattle
fn compute(i: f32, value: f32) -> f32 {
    return sqrt(value) + i * 0.5;
}
```

Load a source file with `shader_file` or compile a NUL-terminated source
with `shader_source`. Check the returned word count. Zero means failure and
the error field gives the parser byte offset. The host interface accepts
Rattle source. The pinned [Rattle GPU compiler](https://github.com/SamG-Coder/rattle/blob/9ee7c0d42bce1a43aaa8b4c6f6785e23fe3b22b5/rattle/compiler/backend/spirv/README.md)
currently emits SPIR-V. Use trusted source and pass only compiler-produced
modules to the graphics API.

Call `dispatch_f32` or `dispatch_u32` between frames with a writable,
contiguous array of 1 to 65,535 elements. The function validates the stage,
element type and count. The caller guarantees the pointer is valid for the
entire count. Dispatch is synchronous and replaces each element in place.
A kernel can read its own index and input value. Cross-element access,
shared memory and synchronization within a workgroup are not implemented.

## Write graphics shaders

```rattle
fn vertex(x: f32, y: f32, z: f32, w: f32) -> Vec4 {
    return vec4(x, y, z, w);
}
```

```rattle
fn fragment(r: f32, g: f32, b: f32, a: f32, x: f32, y: f32) -> Vec4 {
    let stripe = 0.5 + 0.5 * sin(x * 0.08);
    return vec4(b, g * stripe, r, a);
}
```

Use `set_shaders` before beginning the frame. It installs both graphics
stages atomically. Release the modules with `release_gpu` after binding.
For compute, release after the last dispatch. Vertex inputs are homogeneous
clip coordinates. The shared draw stream performs the camera transform on the
host and supplies vertex color and texture coordinates as additional
attributes. The fragment inputs are material color after texture modulation
and optional pixel coordinates measured from the upper left. The active
program also applies to the UI. The software renderer and OpenGL do not
accept these programs.

## Native presentation

Use the same `begin_frame` and `display_frame` calls on both backends.
The interactive path keeps color data on the GPU. The automated path
calls `finish_frame(screen,true)` to skip presentation. To inspect pixels,
call `read_frame(screen)` after a completed frame or use `snapshot`.
Compute dispatches separately return the requested results to the caller.
`swapchain_presents(screen)` counts accepted Vulkan and DXGI presents,
excluding offscreen frames. It does not measure when an image reaches the monitor.

- [Vulkan](engine/graphics/vulkan/swapchain.rt) creates a surface for a
  window and selects a graphics and compute queue with presentation support.
  A GPU blit fits the logical target into the drawable and clears any borders.
  A resize or out-of-date surface triggers swapchain recreation. Zero-size
  windows skip presentation. The offscreen path needs no window extensions.
- [DirectX 12](engine/graphics/dx12/draw.rt) uses a direct queue, a fence
  and a two-buffer DXGI swapchain. A GPU copy moves the logical color target
  to the current back buffer. DXGI stretches it to the window on resize.
  [The shader module](engine/graphics/dx12/shader.rt) takes Rattle-generated
  SPIR-V, translates it to temporary HLSL in memory with SPIRV-Cross and
  calls D3DCompile for shader model 5 bytecode. Author all shaders in Rattle.
  Windows Automation provides the native COM calling convention.

## Frames in flight

Vulkan and DirectX 12 use two frame slots. Each owns command recording
state, dynamic vertex and transform storage, a texture upload buffer,
texture descriptors, a color target and depth storage. Vulkan also keeps
an acquire semaphore per slot and a presentation semaphore per swapchain
image. DirectX 12 uses a monotonically increasing fence value per submission.

`finish_frame` submits work. The next `begin_frame` waits only when it
needs to reuse a slot whose GPU work is unfinished. The driver may still
throttle swapchain acquisition or presentation. `queued_frames(screen)`
counts submissions the CPU has yet to retire, including work the GPU may
already have completed. It is useful for tests, not a GPU utilization metric.

Explicit readback waits for the latest submitted image. Shader replacement,
synchronous compute, mesh upload and mesh release also drain pending frames.
Schedule resource changes outside the draw loop. Swapchain recreation and
shutdown can wait for the device.

## Persistent indexed meshes

The [mesh API](engine/graphics/mesh.rt) stores vertices and 32-bit indices
together in a device-local Vulkan buffer or a DirectX 12 default heap.
Upload once between frames. The CPU arrays must be readable during upload
and may be freed immediately afterwards. The material is fixed at upload.
For a textured material the texture surface is borrowed and must stay valid
until release. Textures still follow the normal per-frame upload path.

```rattle
// During loading, given an indexed Mesh and a programmable surface.
let handle = upload_mesh(screen,mesh,solid(0x3286dc));
if handle.owner == 0 { return false; }

// Inside a frame, reuse the same geometry with two different transforms.
begin_frame(screen,camera,0x101628);
if !draw_mesh(screen,handle,left) || !draw_mesh(screen,handle,right) { return false; }
if !finish_frame(screen,false) { return false; }

// During unloading, before closing the device.
return release_mesh(screen,handle);
```

Call the unsafe upload function from an unsafe block or function.
`draw_mesh` sends one 64-byte object-to-clip matrix per draw and issues
an indexed GPU draw. The [vertex adapter](engine/graphics/mesh_shader.rt)
adds four instance-rate inputs to the pinned Rattle compiler's SPIR-V.
It applies the transform before a custom vertex shader sees its usual clip
coordinates. Existing immediate draws use the identity matrix. Updating the
compiler's vertex ABI requires checking this adapter.

Query `capabilities(backend_of(screen)).persistent_meshes` before upload.
Use the existing `indexed` path for software and OpenGL. Handles belong to
one live device. Releasing a mesh invalidates its copies. Closing the device
also frees any remaining meshes. The limit is 1,024 live handles per device.

## Implementation and limits

Both backends use BGRA8 color and D32 depth. Each frame supports one
source texture, 262,144 immediate vertices and 8,192 total draw batches.
Persistent geometry does not consume immediate vertex capacity. Each
`draw_mesh` consumes one batch. Immediate texture pixels must remain valid
until `finish_frame` returns. Check the result of every draw and submission.
Four rotated samples are available on OpenGL only.

The full build links the Vulkan loader. On Windows it also imports DirectX 12,
DXGI, D3DCompiler_47, OleAut32 and the Vulkan SDK's `spirv-cross-c-shared.dll`.
Keep the SDK Bin directory on PATH even when selecting another backend.

## Verification

Run the renderer from the output directory. On Windows use `--dx12` or
`--vulkan`. Linux supports the Vulkan commands.

```powershell
./RattleSnake.exe --vulkan --gpu --info --capture
./RattleSnake.exe --vulkan --gpu --window-test
./RattleSnake.exe --dx12 --gpu --info --capture
./RattleSnake.exe --dx12 --gpu --window-test
```

The window test resizes twice, checks actual presentations and verifies the
CPU image stays unchanged until an explicit read. The capture test checks
pixels, malformed shaders, stage mismatches, transformed output and integer
and float compute. It saves the image before the custom shader test.
Exit 23 indicates device selection failed. Codes 50 through 56 cover the
window and presentation checks. Codes 60 through 67 cover shader and compute
errors. Codes 80 through 90 cover mesh and queue checks. Add `--dx-debug` on Windows with Graphics Tools installed to check
DirectX 12 errors during submission. The first error is saved to
`dx12-error.txt` when the working directory is writable.
