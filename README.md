# RattleSnake

RattleSnake is a native Win64 software rendering engine written in Rattle.
The canyon racing demo runs at 1280 × 720 and includes a deterministic replay.

## Build on Windows

Install Git, a Windows Clang toolchain with MinGW-w64 libraries, and WSL with
Ubuntu-24.04, Git, Bash, Python 3, Cargo and Rust. The first build compiles
AnTT in WSL. Run these commands in PowerShell.

```powershell
git clone https://github.com/SamG-Coder/RattleSnake.git
cd RattleSnake
./setup.ps1
./build.ps1
./out/RattleSnake.exe
```

Use a plain clone. Recursive checkout can fail on Windows because some files
in the [Rattle compiler](https://github.com/SamG-Coder/rattle) have reserved
names. Setup checks out only the pinned Windows backend. The build extracts
the remaining compiler sources into the Linux filesystem. Run setup again
after a compiler pin change. Both setup and build accept a -Distro argument.

## Drive and test

Use WASD or the arrow keys to accelerate, brake and steer. Hold Space to
boost. P pauses, R restarts and Escape exits.

Run `./verify.ps1` to compile and run the backend smoke test, build the
engine and benchmark 480 frames. Timings go to `out/timings.bin`.

The source list is in `engine/sources.txt`. Graphics, runtime and Win64
platform code are separate from the racing demo in `engine/demo`.

## License

[Apache License 2.0](LICENSE). The compiler submodule retains its own
license and notices.
