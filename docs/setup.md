# Setup

Install z with

```sh
curl -fsSL https://raw.githubusercontent.com/kaeinmotion/Z/main/tools/install.sh | sh
```

Supported targets are macOS ARM64 and Linux x86-64. Install Xcode Command
Line Tools on macOS, or GNU binutils and glibc on Linux. The installer uses
a release package when available and otherwise bootstraps from the source
archive. Open a new shell if the installer updates your PATH.

From a source checkout, run `make` to bootstrap the native compiler.
Run `make native-check` for the full native suite. Run
`make native-reference-hardening-check` for additional Python reference
checks. Compile from the checkout with
`sh tools/z_native.sh program.z -o program --json`, or use the installed
`z program.z -o program --json`.

See the [language guide](agent-quickstart.md) for compiling programs.
See [editor support and GitHub discovery](github-discovery.md) for syntax
highlighting and the Linguist registration process.
