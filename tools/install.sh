#!/bin/sh
set -eu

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
    rm -rf "$staged"
    staged=$(mktemp -d "$prefix_parent/.z-stage.XXXXXX")
    for command in git make clang; do
        if ! command -v "$command" >/dev/null 2>&1; then
            printf 'z installer: source build requires %s\n' "$command" >&2
            exit 1
        fi
    done

    git clone --depth 1 "$repo" "$work/source"
    if [ "$from_z" -eq 1 ]; then
        make -C "$work/source" rebuild Z_STAGE0="$stage0"
    elif [ -x "${Z_STAGE0:-$prefix/zbootstrap}" ]; then
        make -C "$work/source" rebuild Z_STAGE0="${Z_STAGE0:-$prefix/zbootstrap}"
    elif [ -n "${Z_STAGE0:-}" ]; then
        echo "z installer: Z_STAGE0 is not an executable compiler" >&2
        exit 1
    else
        # Recovery for platforms without a published package or previous Z.
        make -C "$work/source" zbootstrap zexport Z_STAGE0=
    fi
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
