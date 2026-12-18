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
| Vulkan | --vulkan | Vulkan 1.0 | Vertex and fragment | u32 and f32 | Readback and native blit |
| DirectX 12 | --dx12 | Unavailable | No | No | Unavailable |
| Metal | --metal | Unavailable | No | No | Unavailable |

DirectX 12 and Metal are reserved backend identifiers. Requesting either
returns failure without switching to another API. The standard application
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
clip coordinates. The Vulkan backend performs the camera transform on the
host and supplies vertex color and texture coordinates as additional
attributes. The fragment inputs are material color after texture modulation
and optional pixel coordinates measured from the upper left. The active
program also applies to the UI. The software renderer and OpenGL do not
accept these programs.

## Implementation and limits

The Vulkan module uses SDK-derived 64-bit ABI declarations. It creates a
graphics and compute queue, a synchronous command buffer, host-coherent
staging buffers, RGBA sampling, a BGRA8 color target and D32 depth.
It supports one source texture per frame, up to 262,144 vertices and 8,192
batches. Keep texture pixels valid until frame completion. An exceeded
limit fails the frame. The first implementation transfers the finished image
to the common native presenter. It does not use a Vulkan swapchain. Four
rotated samples are available on OpenGL only. The Vulkan loader is currently
a link dependency of the full build even when using a different backend.

The Windows and Linux renderer tests include non-power-of-two dispatches,
integer and float checks, malformed source, stage mismatches, unsupported
operations, pixel checks and transformed output. Run `--vulkan --info --capture`
and `--vulkan --window-test` separately. The first capture is taken before
the custom shader regression test. Exit 23 indicates device selection failed.
Tests 60 through 67 cover shader and compute errors.
