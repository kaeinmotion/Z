#!/bin/sh
set -eu

# The native package contains the compiler, exporter and platform linker wrapper.
# The legacy installer remains available for explicit --from-z recovery.
if [ "$#" -eq 0 ] && [ "${Z_LEGACY_INSTALL:-0}" != 1 ]; then
    case "$(uname -s):$(uname -m)" in
        Darwin:arm64) platform=darwin; arch=arm64 ;;
        Linux:x86_64) platform=linux; arch=x64 ;;
        *) echo "z installer: supported targets are macOS ARM64 and Linux x86-64" >&2; exit 1 ;;
    esac
    prefix=${Z_INSTALL_PREFIX:-"$HOME/.local/share/z"}
    bin_dir=${Z_BIN_DIR:-"$HOME/.local/bin"}
    case "$prefix" in /*) ;; *) prefix=$PWD/$prefix ;; esac
    case "$bin_dir" in /*) ;; *) bin_dir=$PWD/$bin_dir ;; esac
    parent=$(dirname "$prefix")
    mkdir -p "$parent"
    work=$(mktemp -d "${TMPDIR:-/tmp}/z-install.XXXXXX")
    staged=$(mktemp -d "$parent/.z-stage.XXXXXX")
    backup="$parent/.z-backup.$$"
    cleanup_native() {
        rm -rf "$work" "$staged"
        if [ -e "$backup" ] && [ ! -e "$prefix" ]; then
            mv "$backup" "$prefix"
        fi
    }
    trap cleanup_native EXIT
    trap 'exit 1' HUP INT TERM
    complete_native() {
        [ -x "$staged/driver-$arch" ] && [ -x "$staged/zexport" ] &&
            [ -f "$staged/z_native.sh" ] && [ -f "$staged/link_native.sh" ] &&
            [ -f "$staged/stdlib/integers.z" ]
    }
    release=${Z_RELEASE_BASE_URL:-https://github.com/kaeinmotion/Z/releases/download/nightly}
    archive="$work/package.tar.gz"
    if ! { curl -fsSL "$release/z-$platform-$(uname -m).tar.gz" -o "$archive" 2>/dev/null &&
        tar -xzf "$archive" -C "$staged" && complete_native; }; then
        rm -rf "$staged"
        staged=$(mktemp -d "$parent/.z-stage.XXXXXX")
        if [ -n "${Z_SOURCE_ARCHIVE:-}" ]; then
            cp "$Z_SOURCE_ARCHIVE" "$archive"
        else
            curl -fsSL "${Z_SOURCE_URL:-https://github.com/kaeinmotion/Z/archive/refs/heads/main.tar.gz}" -o "$archive"
        fi
        mkdir "$work/source"
        tar -xzf "$archive" -C "$work/source"
        source_root=
        for candidate in "$work/source"/*; do
            if [ -f "$candidate/tools/bootstrap_native.sh" ]; then
                source_root=$candidate
                break
            fi
        done
        if [ -z "$source_root" ]; then
            echo "z installer: source archive is incomplete" >&2
            exit 1
        fi
        (cd "$source_root" && sh tools/bootstrap_native.sh)
        cp "$source_root/.z-native/driver-$arch" "$source_root/.z-native/zexport" "$staged/"
        cp "$source_root/tools/z_native.sh" "$source_root/tools/link_native.sh" "$staged/"
        cp -R "$source_root/stdlib" "$staged/"
        complete_native || { echo "z installer: native build is incomplete" >&2; exit 1; }
    fi
    if [ -e "$prefix" ]; then
        mv "$prefix" "$backup"
    fi
    if ! mv "$staged" "$prefix"; then
        echo "z installer: activation failed" >&2
        exit 1
    fi
    rm -rf "$backup"
    mkdir -p "$bin_dir"
    cat > "$bin_dir/z" <<EOF
#!/bin/sh
Z_NATIVE_HOME='$prefix'
export Z_NATIVE_HOME
exec /bin/sh '$prefix/z_native.sh' "\$@"
EOF
    chmod 755 "$bin_dir/z"
    printf 'Installed z at %s\n' "$prefix"
    case ":${PATH}:" in
        *":${bin_dir}:"*) ;;
        *)
            if [ "${Z_BIN_DIR+x}" = x ]; then
                printf 'Add %s to PATH to run z from any shell.\n' "$bin_dir"
            else
                case ${SHELL:-sh} in
                    */zsh) profile=$HOME/.zshrc ;;
                    */bash) if [ -f "$HOME/.bash_profile" ]; then profile=$HOME/.bash_profile; else profile=$HOME/.bashrc; fi ;;
                    *) profile=$HOME/.profile ;;
                esac
                if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$profile" 2>/dev/null; then
                    printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$profile"
                fi
                printf 'Open a new shell to use z.\n'
            fi ;;
    esac
    exit 0
fi

compiler=zbootstrap
from_z=0
case "$#:${1:-}" in
    0:) ;;
    1:--from-z)
        from_z=1
        stage0=${Z_STAGE0:-"$HOME/.local/share/z/zbootstrap"}
        case "$stage0" in
            /*) ;;
            *) stage0=$PWD/$stage0 ;;
        esac
        if [ ! -f "$stage0" ] || [ ! -x "$stage0" ]; then
            echo "z installer: set Z_STAGE0 to a previous zbootstrap executable" >&2
            exit 1
        fi
        ;;
    *) echo "usage: install.sh [--from-z]" >&2; exit 1 ;;
esac

repo=${Z_REPOSITORY:-https://github.com/kaeinmotion/Z.git}
release_base=${Z_RELEASE_BASE_URL:-https://github.com/kaeinmotion/Z/releases/download/nightly}
prefix=${Z_INSTALL_PREFIX:-"${HOME}/.local/share/z"}
bin_dir=${Z_BIN_DIR:-"${HOME}/.local/bin"}
work=$(mktemp -d "${TMPDIR:-/tmp}/z-install.XXXXXX")
prefix_parent=$(dirname "$prefix")
mkdir -p "$prefix_parent"
staged=$(mktemp -d "$prefix_parent/.z-stage.XXXXXX")
backup="$prefix_parent/.z-backup.$$"

cleanup() {
    rm -rf "$work"
    rm -rf "$staged"
    if [ -e "$backup" ] && [ ! -e "$prefix" ]; then
        mv "$backup" "$prefix"
    fi
}
trap cleanup EXIT HUP INT TERM

complete_package() {
    if [ "$from_z" -eq 1 ]; then
        [ -x "$staged/zexport" ] || return 1
    fi
    [ -x "$staged/zbootstrap" ] &&
        [ -f "$staged/runtime/z_rt.h" ] && [ -f "$staged/runtime/z_host.h" ] &&
        [ -f "$staged/runtime/z_host.c" ] && [ -f "$staged/runtime/checks.inc" ]
}

prebuilt=0
platform=
case $(uname -s) in
    Darwin) platform=darwin ;;
    Linux) platform=linux ;;
esac
arch=$(uname -m)
if [ "$from_z" -eq 0 ] && [ -n "$platform" ] && command -v curl >/dev/null 2>&1 && command -v tar >/dev/null 2>&1; then
    archive="$work/z-$platform-$arch.tar.gz"
    if curl -fsSL "$release_base/z-$platform-$arch.tar.gz" -o "$archive" >/dev/null 2>&1 &&
        LC_ALL=C tar -xzf "$archive" -C "$staged" &&
        complete_package; then
        prebuilt=1
    fi
fi

if [ "$prebuilt" -eq 0 ]; then
    stage0=${Z_STAGE0:-"$prefix/zbootstrap"}
    case "$stage0" in
        /*) ;;
        *) stage0=$PWD/$stage0 ;;
    esac
    if [ ! -f "$stage0" ] || [ ! -x "$stage0" ]; then
        echo "z installer: no release or previous Z compiler available; set Z_STAGE0 to a zbootstrap executable" >&2
        exit 1
    fi
    rm -rf "$staged"
    staged=$(mktemp -d "$prefix_parent/.z-stage.XXXXXX")
    for command in git make clang; do
        if ! command -v "$command" >/dev/null 2>&1; then
            printf 'z installer: source build requires %s\n' "$command" >&2
            exit 1
        fi
    done

    git clone --depth 1 "$repo" "$work/source"
    make -C "$work/source" rebuild Z_STAGE0="$stage0"
    install -m 755 "$work/source/zbootstrap" "$staged/zbootstrap"
    install -m 755 "$work/source/zexport" "$staged/zexport"
    cp -R "$work/source/runtime" "$staged/runtime"
fi

if ! complete_package; then
    printf 'z installer: staged installation is incomplete\n' >&2
    exit 1
fi

if [ -e "$prefix" ]; then
    if ! mv "$prefix" "$backup"; then
        printf 'z installer: cannot stage existing installation at %s\n' "$prefix" >&2
        exit 1
    fi
fi
if ! mv "$staged" "$prefix"; then
    if [ -e "$backup" ]; then
        mv "$backup" "$prefix"
    fi
    printf 'z installer: cannot activate staged installation at %s\n' "$prefix" >&2
    exit 1
fi
rm -rf "$backup"
mkdir -p "$bin_dir"

cat > "$bin_dir/z" <<EOF
#!/bin/sh
compiler="$prefix/$compiler"
EOF
cat >> "$bin_dir/z" <<'EOF'
set -eu
if [ "$#" -ge 3 ] && [ "$2" = -o ]; then
    case "$#:${4:-}" in
        3:) json=0 ;;
        4:--json) json=1 ;;
        *) echo "usage: z input.z -o output [--json]" >&2; exit 2 ;;
    esac
    work=$(mktemp -d "${TMPDIR:-/tmp}/z-compile.XXXXXX")
    trap 'rm -rf "$work"' EXIT
    trap 'exit 1' HUP INT TERM
    if [ "$json" -eq 1 ]; then
        if ! "$compiler" "$1" --verify-only --json > "$work/proof.json"; then
            cat "$work/proof.json"
            exit 1
        fi
    fi
    "$compiler" "$1" "$work/program.c" "$3"
    if [ "$json" -eq 1 ]; then
        cat "$work/proof.json"
    fi
    exit
fi
if [ "$#" -eq 4 ] && [ "$2" = --emit-c ] && [ "$4" = --json ]; then
    "$compiler" "$1" --verify-only --json
    exec "$compiler" "$1" --emit-c "$3"
fi
exec "$compiler" "$@"
EOF
chmod 755 "$bin_dir/z"

printf 'Installed z at %s\n' "$prefix"
printf 'Run programs with %s/z <file.z> -o <program> --json\n' "$bin_dir"
case ":${PATH}:" in
    *":${bin_dir}:"*) ;;
    *)
        if [ "${Z_BIN_DIR+x}" = x ]; then
            printf 'Add %s to PATH to run z from any shell.\n' "$bin_dir"
        else
            shell_name=${SHELL:-sh}
            case ${shell_name##*/} in
                zsh) profile=${HOME}/.zshrc ;;
                bash)
                    if [ -f "${HOME}/.bash_profile" ]; then
                        profile=${HOME}/.bash_profile
                    else
                        profile=${HOME}/.bashrc
                    fi
                    ;;
                *) profile=${HOME}/.profile ;;
            esac
            mkdir -p "$(dirname "$profile")"
            if ! grep -Fq 'export PATH="$HOME/.local/bin:$PATH"' "$profile" 2>/dev/null; then
                printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$profile"
            fi
            printf 'Added %s to PATH in %s; open a new shell to use z by name.\n' "$bin_dir" "$profile"
        fi
        ;;
esac
