# Sourced by scripts/build.sh and Tests/harnesses/test-sdk-version.sh: SWIFT_SDK_ARGS, the `swift build` arguments that give
# the link step the macOS SDK as -isysroot. Xcode 27.2's Swift driver passes the SDK to clang as --sysroot, and clang
# reads the SDK's version only from -isysroot (or SDKROOT, which Swift Build doesn't pass on), so ld recorded the
# deployment target (14.0) as the SDK and AppKit gave Pesto macOS 14's windows: 0.1.59's flat, small traffic lights on
# macOS 26 (bug-876). scripts/check-sdk-version.sh catches a binary that still says otherwise.
MACOS_SDK="$(xcrun --sdk macosx --show-sdk-path)"
SWIFT_SDK_ARGS=(-Xswiftc -Xclang-linker -Xswiftc -isysroot -Xswiftc -Xclang-linker -Xswiftc "$MACOS_SDK")

# Compiled modules record the folder they were built in, so a moved or copied checkout can't reuse them
# ("PCH was compiled with module cache path ..."). Each checkout path gets a cache of its own.
PESTO_MODULE_CACHE="$PWD/build/ModuleCache-$(printf %s "$PWD" | shasum | cut -c1-8)"
export CLANG_MODULE_CACHE_PATH="$PESTO_MODULE_CACHE" SWIFTPM_MODULECACHE_OVERRIDE="$PESTO_MODULE_CACHE"
